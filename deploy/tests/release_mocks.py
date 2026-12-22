"""Offline stand-ins for the release path: a private CA, DNS, github.com, GitHub's asset host,
the relay, a fake gh CLI state and a small signed release archive. Used by the deploy tests."""
import base64
import hashlib
import http.server
import json
import os
from pathlib import Path
import secrets
import socket
import socketserver
import ssl
import struct
import subprocess
import threading
import time
from urllib.parse import parse_qs, unquote, urlsplit

REPO = 'bmeares/swamp-rabbit-surfers'
OLD = 'https://bmeares.com/greenville/update/'
NEW = 'https://swamprabbitsurfers.com/update/'


def openssl(*args, cwd=None):
    subprocess.run(['openssl', *args], cwd=cwd, check=True, capture_output=True)


def make_ca(directory, name='ca'):
    directory = Path(directory)
    openssl('req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes',
            '-keyout', f'{name}.key', '-out', f'{name}.pem', '-days', '2', '-subj', f'/CN=SRS test {name}',
            '-addext', 'basicConstraints=critical,CA:TRUE', '-addext', 'keyUsage=critical,keyCertSign',
            cwd=directory)
    return directory/f'{name}.pem'


def make_cert(directory, host, ca='ca', alt=()):
    directory = Path(directory)
    names = ','.join(f'DNS:{name}' for name in (host, *alt))
    (directory/f'{host}.ext').write_text(f'subjectAltName={names}\nbasicConstraints=CA:FALSE\n'
                                         'extendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\n'
                                         'authorityKeyIdentifier=keyid,issuer\n')
    openssl('req', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-keyout',
            f'{host}.key', '-out', f'{host}.csr', '-subj', f'/CN={host}', cwd=directory)
    openssl('x509', '-req', '-in', f'{host}.csr', '-CA', f'{ca}.pem', '-CAkey', f'{ca}.key',
            '-CAcreateserial', '-out', f'{host}.pem', '-days', '2', '-extfile', f'{host}.ext', cwd=directory)
    return directory/f'{host}.pem', directory/f'{host}.key'


class DNS(threading.Thread):
    """A records for a fixed map; NXDOMAIN for anything else (so nothing leaves the sandbox)."""

    def __init__(self, records, address=('127.0.0.53', 53)):
        super().__init__(daemon=True)
        self.records, self.queries = records, []
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(address)

    def run(self):
        while True:
            data, peer = self.sock.recvfrom(512)
            offset, labels = 12, []
            while data[offset]:
                labels.append(data[offset + 1:offset + 1 + data[offset]].decode())
                offset += 1 + data[offset]
            qtype = struct.unpack('>H', data[offset + 1:offset + 3])[0]
            question = data[12:offset + 5]
            name = '.'.join(labels).lower()
            self.queries.append((name, qtype))
            address = self.records.get(name)
            answers = b''
            if address and qtype == 1:
                answers = b'\xc0\x0c' + struct.pack('>HHIH', 1, 1, 30, 4) + socket.inet_aton(address)
            flags = 0x8180 if address else 0x8183
            header = data[:2] + struct.pack('>HHHHH', flags, 1, 1 if answers else 0, 0, 0)
            self.sock.sendto(header + question + answers, peer)


class TLSServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, address, handler, cert=None, key=None):
        super().__init__(address, handler)
        if cert:
            context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            context.load_cert_chain(cert, key)
            self.socket = context.wrap_socket(self.socket, server_side=True)

    def handle_error(self, request, client_address):
        pass


def serve(server):
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


class World:
    """Shared state of the mock GitHub: published assets, signed-URL tokens and every request seen."""

    def __init__(self, store, state=None):
        self.store, self.state = Path(store), Path(state) if state else None
        self.tokens, self.requests, self.lock = {}, [], threading.Lock()
        self.throttle = 0.0

    def published(self, tag):
        if not self.state or not self.state.is_file():
            return True
        release = json.loads(self.state.read_text())['releases'].get(tag)
        return release is None or not release['draft']

    def record(self, host, handler):
        with self.lock:
            self.requests.append({'host': host, 'method': handler.command, 'path': handler.path,
                                  'headers': {k.lower(): v for k, v in handler.headers.items()}})


def github_handler(world):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def log_message(self, *args):
            pass

        def do_HEAD(self):
            self.answer()

        def do_GET(self):
            self.answer()

        def reply(self, status, headers=(), body=b''):
            self.send_response(status)
            # Live GitHub redirects carried 5,731 bytes of headers during
            # rollout. Include enough CSP data to outgrow both nginx defaults.
            if status == 302:
                self.send_header('Content-Security-Policy',
                                 'default-src ' + 'https://assets.example.test ' * 330)
            for key, value in headers:
                self.send_header(key, value)
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Set-Cookie', 'logged_in=no; Path=/; secure')
            self.end_headers()
            if self.command != 'HEAD':
                self.wfile.write(body)

        def answer(self):
            world.record('github.com', self)
            parts = urlsplit(self.path).path.split('/')
            # /<owner>/<repo>/releases/download/<tag>/<name>
            if len(parts) != 7 or '/'.join(parts[1:3]) != REPO or parts[3:5] != ['releases', 'download']:
                return self.reply(404, body=b'Not Found')
            tag, name = parts[5], unquote(parts[6])
            asset = 'https://release-assets.githubusercontent.com/github-production-release-asset/1'
            special = {
                'update-9.9.1': 'https://evil.test/steal',
                'update-9.9.2': 'https://objects.githubusercontent.com/github-production-release-asset/2/x?sig=1',
                'update-9.9.4': 'https://release-assets.githubusercontent.com.evil.test/x',
            }
            if tag in special:
                return self.reply(302, [('Location', special[tag])])
            if tag in ('update-9.9.3', 'update-9.9.5'):
                return self.reply(302, [('Location', f'{asset}/{tag}?sig=abc')])
            path = world.store/tag/name
            if not path.is_file() or not world.published(tag):
                return self.reply(404, body=b'Not Found')
            token = secrets.token_hex(8)
            world.tokens[token] = path
            location = (f'{asset}/{token}?sp=r&sv=2018-11-09&sig=AbC%2Bd%3D&rscd=attachment%3B+filename%3D'
                        f'{name}&rsct=application%2Foctet-stream')
            self.reply(302, [('Location', location), ('Cache-Control', 'no-cache')])
    return Handler


def asset_handler(world):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def log_message(self, *args):
            pass

        def do_HEAD(self):
            self.answer()

        def do_GET(self):
            self.answer()

        def answer(self):
            world.record('release-assets.githubusercontent.com', self)
            parts = urlsplit(self.path)
            token = parts.path.rsplit('/', 1)[-1]
            if token == 'update-9.9.3':
                self.send_response(302)
                self.send_header('Location', 'https://release-assets.githubusercontent.com/again')
                self.send_header('Content-Length', '0')
                return self.end_headers()
            path = world.tokens.get(token)
            if token == 'update-9.9.5' or path is None or 'sig' not in parse_qs(parts.query):
                body = b'<Error>AuthenticationFailed</Error>'
                self.send_response(403)
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                return self.wfile.write(body) if self.command != 'HEAD' else None
            size = path.stat().st_size
            start, end, status = 0, size - 1, 200
            spec = self.headers.get('Range')
            # Match the GitHub asset host, which rejects suffix-only requests.
            if spec and spec.lower().startswith('bytes=-'):
                return self.send_error(501)
            if spec and spec.startswith('bytes=') and ',' not in spec:
                first, _, last = spec[6:].partition('-')
                if first == '':
                    start, end = max(0, size - int(last)), size - 1
                else:
                    start, end = int(first), min(int(last), size - 1) if last else size - 1
                if start >= size or start > end:
                    self.send_response(416)
                    self.send_header('Content-Range', f'bytes */{size}')
                    self.send_header('Content-Length', '0')
                    return self.end_headers()
                status = 206
            self.send_response(status)
            self.send_header('Content-Type', 'application/octet-stream')
            self.send_header('Content-Disposition', f'attachment; filename={path.name}')
            self.send_header('Accept-Ranges', 'bytes')
            self.send_header('ETag', '"0x8DF' + hashlib.sha256(str(path).encode()).hexdigest()[:12].upper() + '"')
            self.send_header('Last-Modified', 'Thu, 10 Dec 2026 22:12:50 GMT')
            self.send_header('Set-Cookie', 'tracker=1')
            self.send_header('x-ms-request-id', 'abc-123')
            self.send_header('X-Accel-Redirect', '/update/stable.json')
            self.send_header('Cache-Control', 'max-age=999')
            if status == 206:
                self.send_header('Content-Range', f'bytes {start}-{end}/{size}')
            self.send_header('Content-Length', str(end - start + 1))
            self.end_headers()
            if self.command == 'HEAD':
                return
            with path.open('rb') as stream:
                stream.seek(start)
                left = end - start + 1
                while left:
                    chunk = stream.read(min(left, 1 << 16))
                    self.wfile.write(chunk)
                    left -= len(chunk)
                    if world.throttle:
                        time.sleep(world.throttle)
    return Handler


def relay_handler(seen):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def log_message(self, *args):
            pass

        def do_GET(self):
            seen.append({'path': self.path, 'headers': dict(self.headers.items())})
            body = b'{"ok":true}'
            self.send_response(200)
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
    return Handler


# --- a small signed release archive ----------------------------------------------------------------

def signing_keys(directory):
    directory = Path(directory)
    openssl('genrsa', '-out', 'signing.pem', '2048', cwd=directory)
    openssl('rsa', '-in', 'signing.pem', '-pubout', '-out', 'public.pem', cwd=directory)
    return directory/'signing.pem', directory/'public.pem'


def sign(payload, key):
    raw = json.dumps(payload, separators=(',', ':'), sort_keys=True)
    signature = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(key)], input=raw.encode(),
                               capture_output=True, check=True).stdout
    return json.dumps({'payload': raw, 'signature': base64.b64encode(signature).decode()},
                      separators=(',', ':')) + '\n'


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def write_release(directory, files, manifest=None):
    directory.mkdir(parents=True)
    for name, data in files.items():
        (directory/name).write_bytes(data)
    if manifest is not None:
        (directory/'manifest.json').write_text(manifest)
    (directory/'SHA256SUMS').write_text(''.join(f'{digest(p)}  {p.name}\n' for p in sorted(directory.iterdir())
                                                if p.name != 'SHA256SUMS'))


def build_archive(root, key):
    """releases/1.0.0 (ABI 2, old-origin channel), releases/1.1.0 (ABI 3) and installers/1.0.0-steam1."""
    root = Path(root)
    rand = lambda n: os.urandom(n)  # noqa: E731
    installers = root/'installers/1.0.0-steam1'
    write_release(installers, {'swamp_rabbit_surfers-1.0.0-windows.zip': rand(1_200_000),
                               'swamp_rabbit_surfers-steam-artwork.zip': rand(90_000),
                               'revision.json': b'{"revision":"steam1"}\n'})
    channels = {}
    for version, abi, origin, base in (('1.0.0', 2, OLD, '0.9.0'), ('1.1.0', 3, NEW, '1.0.0')):
        directory = root/'releases'/version
        files = {'linux-content.pck': rand(3_000_000), 'android-content.zip': rand(2_000_000),
                 f'linux-from-{base}.patch.zip': rand(60_000), f'android-from-{base}.patch.zip': rand(120_000),
                 f'swamp_rabbit_surfers-{version}-linux.tar.gz': rand(1_500_000)}
        url = lambda name: f'{origin}releases/{version}/{name}'  # noqa: E731
        platforms = {}
        for platform, pack in (('linux', 'linux-content.pck'), ('android', 'android-content.zip')):
            patch = f'{platform}-from-{base}.patch.zip'
            platforms[platform] = {
                'url': url(pack), 'bytes': len(files[pack]), 'sha256': hashlib.sha256(files[pack]).hexdigest(),
                'installer': url(f'swamp_rabbit_surfers-{version}-linux.tar.gz'),
                'patches': [{'url': url(patch), 'bytes': len(files[patch]),
                             'sha256': hashlib.sha256(files[patch]).hexdigest(), 'from_version': base,
                             'base_bytes': 1, 'base_sha256': '0' * 64, 'format': 'srs-copy-v1'}]}
        payload = {'schema': 1, 'version': version, 'abi': abi, 'engine': 'test', 'notes': 'test',
                   'platforms': platforms, 'installer_abi': 3,
                   'installers': {'linux': url(f'swamp_rabbit_surfers-{version}-linux.tar.gz'),
                                  'windows': f'{origin}installers/1.0.0-steam1/swamp_rabbit_surfers-1.0.0-windows.zip'},
                   'steam_artwork': {'url': f'{origin}installers/1.0.0-steam1/swamp_rabbit_surfers-steam-artwork.zip',
                                     'bytes': 90_000,
                                     'sha256': digest(installers/'swamp_rabbit_surfers-steam-artwork.zip')}}
        envelope = sign(payload, key)
        write_release(directory, files, envelope)
        channels['stable.json' if abi == 2 else f'stable-abi{abi}.json'] = envelope
    for name, text in channels.items():
        (root/name).write_text(text)
    (root/'abi-2.json').write_text('{"engine":"test"}\n')
    (root/'abi-3.json').write_text('{"engine":"test"}\n')
    return root
