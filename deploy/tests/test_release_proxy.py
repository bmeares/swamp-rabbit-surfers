#!/usr/bin/env python3
"""Run the checked-in nginx site configuration offline, with the release publisher, against mocks.

    python3 deploy/tests/test_release_proxy.py [-v]

The test re-executes itself in a private user + network namespace (unshare -rn), where it may
bind 127.0.0.53:53 and port 443. Inside: a DNS server answering github.com and GitHub's asset hosts,
TLS mocks of github.com and release-assets.githubusercontent.com signed by a test CA, an untrusted
objects.githubusercontent.com, a relay, and nginx using deploy/swamprabbitsurfers-{http,https}.conf
with only certificate, CA bundle, log and /srv paths substituted. Nothing can reach the internet.
"""
import hashlib
import http.client
import json
import os
from pathlib import Path
import shutil
import socket
import ssl
import subprocess
import sys
import tempfile
import time
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path[:0] = [str(HERE), str(ROOT/'tools')]

import release_mocks as mocks  # noqa: E402
import release_hosting  # noqa: E402

SITE = 'swamprabbitsurfers.com'
S = {}  # shared fixture state


def nginx_config(tmp):
    replace = {
        '/etc/letsencrypt/swamprabbitsurfers.com/fullchain.cer': str(tmp/'pki'/f'{SITE}.pem'),
        '/etc/letsencrypt/swamprabbitsurfers.com/swamprabbitsurfers.com.key': str(tmp/'pki'/f'{SITE}.key'),
        '/etc/ssl/certs/ca-certificates.crt': str(tmp/'pki'/'ca.pem'),
        '/var/log/nginx/': str(tmp/'logs') + '/',
        '/var/www/letsencrypt': str(tmp/'acme'),
        '/srv/swamp-rabbit-surfers': str(tmp/'srv'),
        # The mocks of GitHub use 127.0.0.2-5:443, so nginx's IPv4 listeners take 127.0.0.1 only.
        'listen 443 ssl;': 'listen 127.0.0.1:443 ssl;',
        'listen 80;': 'listen 127.0.0.1:80;',
    }
    (tmp/'sites').mkdir()
    for name in ('swamprabbitsurfers-http.conf', 'swamprabbitsurfers-https.conf'):
        text = (Path(os.environ.get('SRS_DEPLOY_DIR', ROOT/'deploy'))/name).read_text()
        for old, new in replace.items():
            text = text.replace(old, new)
        (tmp/'sites'/name).write_text(text)
    temp = tmp/'temp'
    for name in ('body', 'proxy', 'fastcgi', 'uwsgi', 'scgi'):
        (temp/name).mkdir(parents=True)
    (tmp/'logs').mkdir()
    # The http block mirrors Ubuntu's nginx.conf defaults that matter here (gzip on, mime types).
    (tmp/'nginx.conf').write_text(f'''
user root root;
worker_processes 1;
pid {tmp}/nginx.pid;
error_log {tmp}/logs/error.log info;
events {{ worker_connections 256; }}
http {{
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    sendfile on;
    gzip on;
    client_body_temp_path {temp}/body;
    proxy_temp_path {temp}/proxy;
    fastcgi_temp_path {temp}/fastcgi;
    uwsgi_temp_path {temp}/uwsgi;
    scgi_temp_path {temp}/scgi;
    access_log {tmp}/logs/access.log;
    include {tmp}/sites/*.conf;
}}
''')


def setUpModule():
    tmp = Path(tempfile.mkdtemp(prefix='hsna-release-proxy-', dir=ROOT/'build'))
    S['tmp'] = tmp
    try:
        start(tmp)
    except BaseException:
        tearDownModule()
        raise


def start(tmp):
    pki = tmp/'pki'
    pki.mkdir()
    S['ca'] = mocks.make_ca(pki)
    mocks.make_ca(pki, 'rogue')
    mocks.make_cert(pki, SITE, alt=[f'www.{SITE}'])     # acme.sh issues apex + www together
    for host in ('github.com', 'release-assets.githubusercontent.com', 'evil.test'):
        mocks.make_cert(pki, host)
    mocks.make_cert(pki, 'objects.githubusercontent.com', ca='rogue')
    mocks.DNS({'github.com': '127.0.0.2', 'release-assets.githubusercontent.com': '127.0.0.3',
               'objects.githubusercontent.com': '127.0.0.4', 'evil.test': '127.0.0.5',
               'release-assets.githubusercontent.com.evil.test': '127.0.0.5'}).start()
    store = tmp/'github-store'
    world = mocks.World(store, tmp/'gh-state.json')
    S['world'] = world
    pem = lambda host: (pki/f'{host}.pem', pki/f'{host}.key')  # noqa: E731
    mocks.serve(mocks.TLSServer(('127.0.0.2', 443), mocks.github_handler(world), *pem('github.com')))
    mocks.serve(mocks.TLSServer(('127.0.0.3', 443), mocks.asset_handler(world),
                                *pem('release-assets.githubusercontent.com')))
    mocks.serve(mocks.TLSServer(('127.0.0.4', 443), mocks.asset_handler(world),
                                *pem('objects.githubusercontent.com')))
    mocks.serve(mocks.TLSServer(('127.0.0.5', 443), mocks.asset_handler(world), *pem('evil.test')))
    S['relay'] = []
    mocks.serve(mocks.TLSServer(('127.0.0.1', 8770), mocks.relay_handler(S['relay'])))
    # Release assets on "GitHub" and the files hsna already holds.
    srv = tmp/'srv'
    S['assets'] = assets = {
        ('update-2.62.8', 'linux-content.pck'): os.urandom(1_048_577),
        ('update-2.62.8', 'manifest.json'): b'{"github":"copy"}\n',
        ('update-2.62.8', 'big.pck'): os.urandom(48 << 20),
        ('installers-2.38.0-steam1', 'swamp_rabbit_surfers-2.38.0-windows.zip'): os.urandom(300_001),
    }
    for (tag, name), data in assets.items():
        (store/tag).mkdir(parents=True, exist_ok=True)
        (store/tag/name).write_bytes(data)
    (srv/'update/releases/2.62.8').mkdir(parents=True)
    (srv/'update/releases/2.62.8/manifest.json').write_bytes(b'{"hsna":"local"}\n')
    (srv/'update/releases/2.62.8/.manifest.json.Xy12').write_bytes(b'partial')
    (srv/'update/stable-abi6.json').write_bytes(b'{"payload":"x","signature":"y"}\n')
    (srv/'legacy-channels').mkdir()
    (srv/'legacy-channels/stable.json').write_text('kept\n')
    (srv/'site').mkdir()
    (srv/'site/index.html').write_text('<!doctype html>home\n')
    (srv/'play-releases/20261125T192459Z').mkdir(parents=True)
    (srv/'play-releases/20261125T192459Z/index.html').write_text('<!doctype html>play\n')
    (srv/'play').symlink_to('play-releases/20261125T192459Z')
    (srv/'play/index.wasm').write_bytes(b'old engine')
    (srv/'trail-releases/test').mkdir(parents=True)
    (srv/'trail-releases/test/index.html').write_text('test site')
    (srv/'site/new').symlink_to('../trail-releases/test')
    (tmp/'acme/.well-known/acme-challenge').mkdir(parents=True)
    (tmp/'acme/.well-known/acme-challenge/token123').write_text('token123.thumb\n')
    nginx_config(tmp)
    nginx = ['nginx', '-c', str(tmp/'nginx.conf'), '-p', str(tmp), '-e', str(tmp/'logs/error.log')]
    S['nginx'] = nginx
    subprocess.run([*nginx, '-t'], check=True, capture_output=True)
    subprocess.run(nginx, check=True)
    S['net'] = release_hosting.Network({SITE: ('127.0.0.1', 443), f'www.{SITE}': ('127.0.0.1', 443)},
                                       str(S['ca']), timeout=20)


def tearDownModule():
    tmp = S.get('tmp')
    if tmp and (tmp/'nginx.pid').exists():
        subprocess.run([*S['nginx'], '-s', 'stop'])
        time.sleep(0.3)
    if tmp and not os.environ.get('SRS_KEEP'):
        shutil.rmtree(tmp, ignore_errors=True)
    elif tmp:
        print(f'kept {tmp}')


def get(path, method='GET', headers=None, limit=1 << 30):
    return S['net'].request(f'https://{SITE}{path}', method, headers, limit=limit)


def open_temp_files(temp):
    """Files under temp held open by any process here, including unlinked ones."""
    found = []
    for fd in Path('/proc').glob('[0-9]*/fd/*'):
        try:
            target = os.readlink(fd)
        except OSError:
            continue
        if target.startswith(str(temp)):
            found.append(target)
    return found


def upstream_requests(since):
    return S['world'].requests[since:]


class Proxy(unittest.TestCase):
    def setUp(self):
        self.mark = len(S['world'].requests)

    def test_local_file_first(self):
        status, headers, body = get('/update/releases/2.62.8/manifest.json')
        self.assertEqual((status, body), (200, b'{"hsna":"local"}\n'))
        self.assertEqual(upstream_requests(self.mark), [])
        status, _, body = get('/update/stable-abi6.json')
        self.assertEqual(status, 200)

    def test_github_fallback_full_body(self):
        data = S['assets'][('update-2.62.8', 'linux-content.pck')]
        status, headers, body = get('/update/releases/2.62.8/linux-content.pck')
        self.assertEqual(status, 200)
        self.assertEqual(hashlib.sha256(body).digest(), hashlib.sha256(data).digest())
        self.assertEqual(int(headers['content-length']), len(data))
        self.assertNotIn('transfer-encoding', headers)
        self.assertNotIn('location', headers)
        hosts = [r['host'] for r in upstream_requests(self.mark)]
        self.assertEqual(hosts, ['github.com', 'release-assets.githubusercontent.com'])

    def test_head(self):
        data = S['assets'][('update-2.62.8', 'linux-content.pck')]
        status, headers, body = get('/update/releases/2.62.8/linux-content.pck', 'HEAD')
        self.assertEqual((status, int(headers['content-length']), body), (200, len(data), b''))
        self.assertEqual([r['method'] for r in upstream_requests(self.mark)], ['HEAD', 'HEAD'])

    def test_ranges(self):
        data = S['assets'][('update-2.62.8', 'linux-content.pck')]
        url = '/update/releases/2.62.8/linux-content.pck'
        for spec, start, end in (('bytes=10-19', 10, 19), ('bytes=-5', len(data) - 5, len(data) - 1),
                                 ('bytes=1048570-', 1048570, len(data) - 1)):
            status, headers, body = get(url, headers={'Range': spec})
            self.assertEqual(status, 206, spec)
            self.assertEqual(headers['content-range'], f'bytes {start}-{end}/{len(data)}')
            self.assertEqual(body, data[start:end + 1])
            sent = upstream_requests(self.mark)[-1]['headers']
            self.assertEqual(sent.get('range'), None if spec.startswith('bytes=-') else spec)
        status, headers, _ = get(url, headers={'Range': f'bytes={len(data) + 10}-'})
        self.assertEqual(status, 416)
        status, headers, body = get(url, 'HEAD', {'Range': 'bytes=0-1'})
        self.assertEqual((status, headers['content-range']), (206, f'bytes 0-1/{len(data)}'))

    def test_installers_path(self):
        data = S['assets'][('installers-2.38.0-steam1', 'swamp_rabbit_surfers-2.38.0-windows.zip')]
        status, _, body = get('/update/installers/2.38.0-steam1/swamp_rabbit_surfers-2.38.0-windows.zip')
        self.assertEqual((status, body), (200, data))
        self.assertIn('/releases/download/installers-2.38.0-steam1/', upstream_requests(self.mark)[0]['path'])

    def test_missing_asset_is_plain_404(self):
        status, headers, body = get('/update/releases/2.62.8/nope.pck')
        self.assertEqual(status, 404)
        self.assertNotIn('location', headers)
        self.assertNotIn(b'Not Found', body.replace(b'404 Not Found', b''))

    def test_client_headers_do_not_reach_github(self):
        headers = {'Cookie': 'session=secret', 'Authorization': 'Bearer secret', 'X-Forwarded-For': '10.1.2.3',
                   'Referer': 'https://example.test/', 'Accept-Encoding': 'gzip', 'X-Custom': 'secret',
                   'If-None-Match': '"abc"'}
        status, got, body = get('/update/releases/2.62.8/linux-content.pck?token=secret', headers=headers)
        self.assertEqual(status, 200)
        self.assertEqual(body, S['assets'][('update-2.62.8', 'linux-content.pck')])
        for request in upstream_requests(self.mark):
            sent = request['headers']
            self.assertEqual(set(sent) - {'host', 'user-agent', 'connection', 'range', 'if-range'}, set(), request)
            self.assertNotIn('secret', json.dumps(request))
            self.assertEqual(sent['user-agent'], 'swamprabbitsurfers.com-release-proxy')
        self.assertTrue(upstream_requests(self.mark)[0]['path'].endswith('/linux-content.pck'))
        # Upstream cookies, Azure headers and X-Accel-* never reach the client; ours appear once.
        for name in ('set-cookie', 'x-ms-request-id', 'x-accel-redirect', 'content-encoding'):
            self.assertNotIn(name, got)
        self.assertEqual(got['cache-control'], 'no-cache')
        self.assertEqual(got['strict-transport-security'], 'max-age=31536000')

    def test_redirect_destinations_are_restricted(self):
        for version in ('9.9.1', '9.9.2', '9.9.3', '9.9.4', '9.9.5'):
            mark = len(S['world'].requests)
            status, headers, _ = get(f'/update/releases/{version}/file.pck')
            self.assertEqual(status, 502, version)
            self.assertNotIn('location', headers)
            hosts = [r['host'] for r in upstream_requests(mark)]
            if version in ('9.9.1', '9.9.4'):
                self.assertEqual(hosts, ['github.com'], version)   # never contacted
            if version == '9.9.2':
                self.assertEqual(hosts, ['github.com'], version)   # TLS to the rogue host failed

    def test_methods_and_paths(self):
        for method in ('POST', 'PUT', 'DELETE'):
            status, _, _ = get('/update/releases/2.62.8/linux-content.pck', method)
            self.assertEqual(status, 403, method)
        for path in ('/update/releases/2.62.8/.manifest.json.Xy12', '/update/releases/2.62/x.pck',
                     '/update/releases/2.62.8/sub/x.pck', '/update/releases/2.62.8/%2e%2e%2fstable-abi6.json',
                     '/update/releases/', '/update/other/x.pck'):
            status, _, _ = get(path)
            self.assertIn(status, (400, 404), path)
        self.assertEqual(upstream_requests(self.mark), [])
        self.assertEqual(get('/update/releases/2.62.8/../../stable-abi6.json')[0], 200)

    def test_large_download_streams_without_temp_files(self):
        data = S['assets'][('update-2.62.8', 'big.pck')]
        context = ssl.create_default_context(cafile=str(S['ca']))
        connection = http.client.HTTPSConnection(SITE, 443, context=context, timeout=30)
        connection.sock = context.wrap_socket(socket.create_connection(('127.0.0.1', 443)), server_hostname=SITE)
        connection.request('GET', '/update/releases/2.62.8/big.pck')
        response = connection.getresponse()
        self.assertEqual((response.status, int(response.getheader('Content-Length'))), (200, len(data)))
        temp = S['tmp']/'temp'/'proxy'
        digest, seen_temp = hashlib.sha256(), []
        while chunk := response.read(1 << 20):
            digest.update(chunk)
            seen_temp.extend(p for p in temp.rglob('*') if p.is_file())
            seen_temp.extend(open_temp_files(temp))
            time.sleep(float(os.environ.get("SRS_SLOW", "0.1")))  # a slow client: nginx must not spool to disk
        connection.close()
        self.assertEqual(digest.digest(), hashlib.sha256(data).digest())
        self.assertEqual(seen_temp, [])
        log = (S['tmp']/'logs/error.log').read_text()
        self.assertNotIn('buffered to a temporary file', log)

    def test_http2_with_curl(self):
        data = S['assets'][('update-2.62.8', 'linux-content.pck')]
        out = S['tmp']/'curl.out'
        result = subprocess.run(['curl', '-sS', '--http2', '--max-redirs', '0', '-D', '-', '-o', str(out),
                                 '--resolve', f'{SITE}:443:127.0.0.1', '--cacert', str(S['ca']),
                                 f'https://{SITE}/update/releases/2.62.8/linux-content.pck'],
                                capture_output=True, text=True, check=True)
        self.assertTrue(result.stdout.startswith('HTTP/2 200'), result.stdout)
        self.assertEqual(out.read_bytes(), data)

    def test_browser_bookmarks_and_retired_assets(self):
        for path in ('/play', '/play/', '/play/index.html', '/v2', '/v2/', '/v2/index.html',
                     '/greenville/v2/', '/greenville/play', '/greenville/play/index.html'):
            for query in ('', '?source=bookmark'):
                status, headers, _ = get(path + query)
                self.assertEqual((status, headers.get('location')), (302, f'https://{SITE}/{query}'), path)
                self.assertEqual(headers['cache-control'], 'no-cache')
        for path in ('/play/index.js', '/play/index.pck.gz', '/play/index.wasm',
                     '/play/index.service.worker.js', '/greenville/index.wasm', '/greenville/play/index.pck'):
            status, headers, _ = get(path)
            self.assertEqual(status, 410, path)
            self.assertNotIn('location', headers)
        self.assertEqual(upstream_requests(self.mark), [])

    def test_unlinked_site_is_separate(self):
        self.assertEqual(get('/new')[0], 301)
        status, headers, body = get('/new/')
        self.assertEqual((status, body), (200, b'test site'))
        self.assertEqual(headers['x-robots-tag'], 'noindex')
        self.assertNotIn('x-robots-tag', get('/')[1])
        self.assertNotIn('x-robots-tag', get('/update/stable-abi6.json')[1])

    def test_site_relay_and_redirects_preserved(self):
        status, headers, body = get('/relay/health')
        self.assertEqual((status, body), (200, b'{"ok":true}'))
        self.assertEqual(S['relay'][-1]['path'], '/health')
        self.assertEqual(get('/relay')[0], 308)
        self.assertEqual(get('/')[0], 200)
        self.assertEqual(get('/update/')[0], 308)
        status, headers, _ = S['net'].request(f'https://www.{SITE}/update/x', 'GET')
        self.assertEqual((status, headers['location']), (308, f'https://{SITE}/update/x'))
        connection = http.client.HTTPConnection('127.0.0.1', 80, timeout=10)
        connection.request('GET', '/.well-known/acme-challenge/token123', headers={'Host': SITE})
        response = connection.getresponse()
        self.assertEqual((response.status, response.read()), (200, b'token123.thumb\n'))
        connection.request('GET', '/update/stable.json', headers={'Host': SITE})
        response = connection.getresponse()
        response.read()
        self.assertEqual((response.status, response.getheader('Location')),
                         (308, f'https://{SITE}/update/stable.json'))

    def test_patterns_match_publisher(self):
        text = (ROOT/'deploy/swamprabbitsurfers-https.conf').read_text()
        nginx_release = text.split('location ~ "^/update/releases/', 1)[1].split('$"', 1)[0]
        python_release = release_hosting.RELEASE_PATH.pattern.removeprefix('releases/')
        self.assertEqual(nginx_release.replace('(?<srs_version>', '(').replace('(?<srs_asset>', '('),
                         python_release)
        nginx_installer = text.split('location ~ "^/update/installers/', 1)[1].split('$"', 1)[0]
        self.assertEqual(nginx_installer.replace('(?<srs_revision>', '(').replace('(?<srs_asset>', '('),
                         release_hosting.INSTALLER_PATH.pattern.removeprefix('installers/'))
        self.assertIn(release_hosting.ASSET_URL.pattern.strip('^$'), text.replace('\\.', '\\.'))


class Publish(unittest.TestCase):
    """deploy_hsna.py end to end: fake gh, mock GitHub, a local copy of hsna served by this nginx."""

    @classmethod
    def setUpClass(cls):
        tmp = S['tmp']
        cls.keys = tmp/'keys'
        cls.keys.mkdir()
        cls.signing, cls.public = mocks.signing_keys(cls.keys)
        cls.archive = mocks.build_archive(tmp/'archive', cls.signing)
        subprocess.run(['chmod', '-R', 'a-w', str(cls.archive)], check=True)
        cls.log = tmp/'gh.log'
        cls.env = {**os.environ, 'FAKE_GH_STATE': str(tmp/'gh-state.json'), 'FAKE_GH_STORE': str(tmp/'github-store'),
                   'FAKE_GH_LOG': str(cls.log), 'SRS_CAFILE': str(S['ca']),
                   'SRS_RESOLVE': f'{SITE}=127.0.0.1:443,github.com=127.0.0.2:443,'
                                  'release-assets.githubusercontent.com=127.0.0.3:443'}

    def deploy(self, *args, expect=0, env=None):
        command = [sys.executable, str(ROOT/'tools/deploy_hsna.py'), *args[:1],
                   '--root', str(self.archive), '--key', str(self.signing), '--public-key', str(self.public),
                   '--cache', str(S['tmp']/'hash-cache.json'), '--work', str(S['tmp']/'work'),
                   '--gh', str(HERE/'fake_gh.py'), '--host', '', '--remote-root', str(S['tmp']/'srv'),
                   '--small-max', '262144', '--budget', '1048576', '--min-free', '0', *args[1:]]
        result = subprocess.run(command, capture_output=True, text=True, env=env or self.env)
        self.assertEqual(result.returncode, expect, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def gh_calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def tree(self):
        srv = S['tmp']/'srv'
        return {str(p.relative_to(srv)): (hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else 'dir')
                for p in sorted(srv.rglob('*')) if not p.is_symlink()}

    def test_publish_flow(self):
        out = self.deploy('plan')
        self.assertIn('github update-1.0.0: 7 assets', out)
        self.assertIn('github installers-1.0.0-steam1: 4 assets', out)
        before = self.tree()

        # Dry run: reads GitHub, changes nothing.
        out = self.deploy('github')
        self.assertIn('DRY RUN', out)
        self.assertTrue(all(c[:2] == ['api', '--paginate'] for c in self.gh_calls()), self.gh_calls())
        # --execute alone is refused: Bennett must be told first.
        out = self.deploy('github', '--execute', expect=1)
        self.assertIn('tell Bennett', out)
        self.assertTrue(all(c[:2] == ['api', '--paginate'] for c in self.gh_calls()))

        # Promotion is refused while GitHub lacks the assets.
        out = self.deploy('promote', '--execute', '--notified-bennett', 'test: told Bennett', expect=1)
        self.assertIn('release does not exist', out)
        self.assertEqual(self.tree(), before)

        # An interrupted upload is reported and never clobbered or deleted.
        env = {**self.env, 'FAKE_GH_FAIL_UPLOAD': 'linux-content.pck'}
        out = self.deploy('github', '--tag', 'update-1.1.0', '--execute', '--notified-bennett',
                          'test: told Bennett', expect=1, env=env)
        out = self.deploy('github', '--tag', 'update-1.1.0', expect=1)
        self.assertIn('state starter', out)
        self.assertIn('never overwritten', out)
        state = json.loads((S['tmp']/'gh-state.json').read_text())
        bad = next(a for a in state['releases']['update-1.1.0']['assets'] if a['name'] == 'linux-content.pck')
        state['releases']['update-1.1.0']['assets'].remove(bad)      # the reviewer removes it by hand
        (S['tmp']/'gh-state.json').write_text(json.dumps(state))
        (S['tmp']/'github-store/update-1.1.0/linux-content.pck').unlink()

        out = self.deploy('github', '--execute', '--notified-bennett', 'test: told Bennett')
        self.assertIn('OK update-1.0.0', out)
        self.assertIn('OK update-1.1.0', out)
        self.assertIn('OK installers-1.0.0-steam1', out)
        state = json.loads((S['tmp']/'gh-state.json').read_text())
        self.assertTrue(all(not r['draft'] and r['make_latest'] == 'false' for r in state['releases'].values()))
        for tag, release in state['releases'].items():
            directory = self.archive/release_hosting.directory_for(tag)
            for asset in release['assets']:
                self.assertEqual((S['tmp']/'github-store'/tag/asset['name']).read_bytes(),
                                 (directory/asset['name']).read_bytes())
        self.assertFalse(any(c[:2] == ['release', 'delete'] or '--clobber' in c for c in self.gh_calls()))
        self.deploy('verify', '--full')

        # A wrong small file already on hsna stops promotion before any channel changes.
        srv = S['tmp']/'srv'
        wrong = srv/'update/releases/1.1.0/linux-from-1.0.0.patch.zip'
        wrong.parent.mkdir(parents=True)
        wrong.write_bytes(b'corrupt')
        big_existing = srv/'update/releases/1.0.0/linux-content.pck'
        big_existing.parent.mkdir(parents=True)
        shutil.copyfile(self.archive/'releases/1.0.0/linux-content.pck', big_existing)
        before = self.tree()
        out = self.deploy('promote')
        self.assertIn('DRY RUN', out)
        self.assertEqual(self.tree(), before)
        out = self.deploy('promote', '--execute', '--notified-bennett', 'test: told Bennett', expect=1)
        self.assertIn('linux-from-1.0.0.patch.zip', out)
        self.assertFalse((srv/'update/stable-abi3.json').exists())
        self.assertEqual(wrong.read_bytes(), b'corrupt')
        wrong.unlink()                                               # the reviewer fixes it by hand

        out = self.deploy('promote', '--execute', '--notified-bennett', 'test: told Bennett')
        self.assertIn('Promoted 2 channels', out)
        self.assertEqual(get('/new/')[2], b'test site')
        self.assertEqual((srv/'play/index.wasm').read_bytes(), b'old engine')
        self.assertNotRegex(get('/')[2], rb'/(?:play|new|v2)/')
        backups = sorted((srv/'release-meta').glob('channels-*'))
        # Only the fixture's pre-existing channel was live; it is saved, and (never pruned) still served.
        self.assertEqual([p.name for p in backups[-1].iterdir()], ['stable-abi6.json'])
        self.assertEqual((backups[-1]/'stable-abi6.json').read_bytes(), b'{"payload":"x","signature":"y"}\n')
        self.assertTrue((srv/'update/stable-abi6.json').is_file())
        # Channels: abi3 verbatim; the ABI 2 channel re-signed for the canonical origin.
        self.assertEqual((srv/'update/stable-abi3.json').read_text(), (self.archive/'stable-abi3.json').read_text())
        abi2 = (srv/'update/stable.json').read_text()
        self.assertNotIn('bmeares.com', abi2)
        release_hosting.verify_envelope(abi2, self.public)
        # Small files only; the existing big file and legacy tree are untouched; nothing deleted.
        local = {p.relative_to(srv).as_posix(): p.stat().st_size for p in (srv/'update').rglob('*') if p.is_file()}
        for path, size in local.items():
            if path.startswith(('update/releases/1.', 'update/installers/')) and path != 'update/releases/1.0.0/linux-content.pck':
                self.assertLessEqual(size, 262144, path)
        self.assertIn('update/releases/1.1.0/manifest.json', local)
        self.assertIn('update/releases/1.1.0/android-from-1.0.0.patch.zip', local)
        self.assertNotIn('update/releases/1.1.0/linux-content.pck', local)
        self.assertEqual((srv/'legacy-channels/stable.json').read_text(), 'kept\n')
        for path, value in before.items():
            self.assertIn(path, self.tree(), path)
        # A phone-friendly address for a Windows PC. The generated shortcut follows
        # the promoted channel, including installers hosted in a separate revision.
        status, headers, _ = get('/win')
        self.assertEqual(status, 301)
        self.assertTrue(headers['location'].endswith('/win/'))
        status, _, page = get('/win/')
        self.assertEqual(status, 200)
        zip_path = '/update/installers/1.0.0-steam1/swamp_rabbit_surfers-1.0.0-windows.zip'
        url = f'https://{SITE}{zip_path}'
        self.assertIn(f'content="0;url={url}"'.encode(), page)
        self.assertIn(f'href="{url}" download'.encode(), page)
        self.assertEqual(get(zip_path, 'HEAD')[0], 200)
        # This synthetic release has no Mac installer. Its short links must
        # return to the download page, never the previous release's ZIP.
        for shortcut in ('/mac', '/mac15'):
            self.assertEqual(get(shortcut)[0], 301)
            status, _, page = get(shortcut + '/')
            self.assertEqual(status, 200)
            self.assertIn(b'content="0;url=/"', page)
        # Everything referenced is served without redirects, big files through GitHub.
        out = self.deploy('check-live', '--full')
        self.assertIn('OK https://swamprabbitsurfers.com/update/', out)
        self.assertTrue((S['tmp']/'work/audit.log').read_text().count('test: told Bennett') >= 3)
        # A second promotion is a no-op for content.
        snapshot = self.tree()
        self.deploy('promote', '--execute', '--notified-bennett', 'test: told Bennett')
        self.assertEqual({k: v for k, v in self.tree().items() if not k.startswith(('site/', 'release-meta/'))},
                         {k: v for k, v in snapshot.items() if not k.startswith(('site/', 'release-meta/'))})
        backup = sorted((srv/'release-meta').glob('channels-*'))[-1]
        self.assertEqual((backup/'stable.json').read_text(), (srv/'update/stable.json').read_text())

        # A GitHub asset going missing blocks the next promotion.
        missing = S['tmp']/'github-store/update-1.1.0/swamp_rabbit_surfers-1.1.0-linux.tar.gz'
        saved = missing.read_bytes()
        missing.unlink()
        out = self.deploy('promote', '--execute', '--notified-bennett', 'test: told Bennett', expect=1)
        self.assertIn('Refusing to promote', out)
        missing.write_bytes(saved)


def main():
    if os.environ.get('SRS_NETNS') != '1':
        if shutil.which('nginx') is None or shutil.which('unshare') is None:
            print('SKIP: nginx and unshare are required')
            return
        env = {**os.environ, 'SRS_NETNS': '1'}
        env.pop('TMUX', None)
        env.pop('TMUX_PANE', None)
        os.execvpe('unshare', ['unshare', '-rn', sys.executable, __file__, *sys.argv[1:]], env)
    subprocess.run(['ip', 'link', 'set', 'lo', 'up'], check=True)
    unittest.main()


if __name__ == '__main__':
    main()
