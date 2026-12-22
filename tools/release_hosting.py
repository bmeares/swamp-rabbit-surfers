#!/usr/bin/env python3
"""Where Swamp Rabbit Surfers release artifacts live, and proof that every published URL works.

Every file in <archive>/releases/<version>/ is an asset of the public GitHub release
update-<version> (installers/<revision>/ of installers-<revision>), with the same basename and bytes.
hsna keeps the signed channels, each release's manifest.json and SHA256SUMS, and small files such
as patches within a byte budget. nginx on hsna serves a local file when it has one and otherwise
fetches the GitHub asset server side (deploy/swamprabbitsurfers-https.conf), because installed
clients refuse redirects. Used by tools/deploy_hsna.py; nothing here changes a remote host.
"""
import base64
import concurrent.futures
from dataclasses import dataclass, field
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import socket
import ssl
import subprocess
import tempfile
from urllib.parse import quote, urlsplit

from landing_page import mac_download

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = 'https://swamprabbitsurfers.com/update/'
OLD_ORIGIN = 'https://bmeares.com/greenville/'
REPO = 'bmeares/swamp-rabbit-surfers'
PUBLIC_KEY = ROOT/'game/update/public.pem'
USER_AGENT = 'swamprabbitsurfers.com-release-verifier'
# The same patterns are in deploy/swamprabbitsurfers-https.conf; test_release_proxy checks they agree.
RELEASE_PATH = re.compile(r'releases/([0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4})/([A-Za-z0-9][A-Za-z0-9._-]{0,127})')
INSTALLER_PATH = re.compile(r'installers/([0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}-[a-z0-9]{1,16})/([A-Za-z0-9][A-Za-z0-9._-]{0,127})')
ASSET_URL = re.compile(r'^https://(?:release-assets|objects)\.githubusercontent\.com/[!-~]+$')
REDIRECTS = (301, 302, 303, 307, 308)
# Files hsna always keeps for each referenced release directory, whatever their size.
METADATA = ('manifest.json', 'SHA256SUMS', 'revision.json')
MiB = 1 << 20


class ReleaseError(Exception):
    """A check failed; nothing further may be published."""


def tag_for(path):
    """(tag, asset name) of an artifact path relative to /update/, or ReleaseError."""
    match = RELEASE_PATH.fullmatch(path)
    if match:
        return f'update-{match[1]}', match[2]
    match = INSTALLER_PATH.fullmatch(path)
    if match:
        return f'installers-{match[1]}', match[2]
    raise ReleaseError(f'{path}: not a releases/<version>/<file> or installers/<revision>/<file> path')


def directory_for(tag):
    kind, _, name = tag.partition('-')
    return {'update': 'releases', 'installers': 'installers'}[kind] + '/' + name


def download_url(tag, name, repo=REPO):
    return f'https://github.com/{repo}/releases/download/{tag}/{quote(name)}'


# --- signatures ---------------------------------------------------------------------------------

def verify_envelope(text, public_key=PUBLIC_KEY):
    """Return the payload of a signed channel/manifest envelope, or raise ReleaseError."""
    envelope = json.loads(text)
    with tempfile.NamedTemporaryFile() as signature:
        signature.write(base64.b64decode(envelope['signature']))
        signature.flush()
        result = subprocess.run(['openssl', 'dgst', '-sha256', '-verify', str(public_key), '-signature',
                                 signature.name], input=envelope['payload'].encode(), capture_output=True)
    if result.returncode:
        raise ReleaseError('signature does not verify')
    return json.loads(envelope['payload'])


def canonical_channel(text, key, public_key=PUBLIC_KEY):
    """The channel served by hsna. Historical archive channels still name the old origin; their
    payload text is rewritten to the canonical origin and re-signed. RSA PKCS#1 v1.5 signatures are
    deterministic, so an unchanged archive reproduces the live bytes exactly."""
    verify_envelope(text, public_key)
    payload = json.loads(text)['payload']
    canonical = payload.replace(OLD_ORIGIN, ORIGIN.removesuffix('update/'))
    if canonical == payload:
        return text
    if key is None or not Path(key).is_file():
        raise ReleaseError('channel names the old origin and needs the signing key to be re-signed')
    signature = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(key)], input=canonical.encode(),
                               capture_output=True, check=True).stdout
    out = json.dumps({'payload': canonical, 'signature': base64.b64encode(signature).decode()},
                     separators=(',', ':')) + '\n'
    verify_envelope(out, public_key)
    return out


# --- hashing ------------------------------------------------------------------------------------

class HashCache:
    """sha256 of archive files keyed by (device, inode, size, mtime); the archive is never written."""

    def __init__(self, path=None):
        self.path = Path(path) if path else None
        self.entries = {}
        if self.path and self.path.is_file():
            self.entries = json.loads(self.path.read_text())

    def digest(self, path):
        stat = Path(path).stat()
        key = f'{stat.st_dev}:{stat.st_ino}:{stat.st_size}:{stat.st_mtime_ns}'
        name = str(Path(path).resolve())
        cached = self.entries.get(name)
        if cached and cached[0] == key:
            return cached[1]
        with open(path, 'rb') as stream:
            value = hashlib.file_digest(stream, 'sha256').hexdigest()
        self.entries[name] = [key, value]
        return value

    def save(self):
        if self.path:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            temporary = self.path.with_suffix('.next')
            temporary.write_text(json.dumps(self.entries, indent=0, sort_keys=True))
            temporary.replace(self.path)


def read_sums(path):
    sums = {}
    for line in Path(path).read_text().splitlines():
        if line.strip():
            value, name = line.split(maxsplit=1)
            sums[name.lstrip('*')] = value
    return sums


# --- inventory ----------------------------------------------------------------------------------

@dataclass
class Artifact:
    path: str
    bytes: int = 0
    sha256: str = ''
    channels: set = field(default_factory=set)
    declared: bool = False      # bytes/sha256 are part of a signed channel


@dataclass
class Inventory:
    archive: Path
    channels: dict              # name -> canonical signed text served by hsna
    payloads: dict              # name -> payload
    artifacts: dict             # path -> Artifact referenced by any channel
    tags: dict                  # tag -> {name: (bytes, sha256)} every file of the archive directory
    metadata: list              # archive files copied verbatim beside the channels (abi*.json)
    public_key: Path = PUBLIC_KEY

    def directory(self, tag):
        return self.archive/directory_for(tag)


def referenced_urls(value):
    """(url, bytes, sha256) of every canonical update URL in a payload."""
    if isinstance(value, dict):
        url = value.get('url')
        if isinstance(url, str) and url.startswith(ORIGIN):
            yield url, value.get('bytes'), value.get('sha256')
        for key, child in value.items():
            if key != 'url':
                yield from referenced_urls(child)
    elif isinstance(value, list):
        for child in value:
            yield from referenced_urls(child)
    elif isinstance(value, str) and value.startswith(ORIGIN):
        yield value, None, None


def foreign_urls(value):
    """https URLs that are neither the site root nor under the canonical /update/ origin."""
    if isinstance(value, dict):
        value = list(value.values())
    if isinstance(value, list):
        for child in value:
            yield from foreign_urls(child)
    elif isinstance(value, str) and value.startswith(('https://', 'http://')):
        if value != ORIGIN.removesuffix('update/') and not value.startswith(ORIGIN):
            yield value


def inventory(archive, key=None, cache=None, public_key=PUBLIC_KEY, verify_archive=True):
    """Read the archive's stable*.json channels and every file they depend on. Verifies channel
    signatures, archive bytes against the signed sizes/hashes and each directory's SHA256SUMS."""
    archive = Path(archive)
    cache = cache or HashCache()
    channels, payloads, artifacts = {}, {}, {}
    for path in sorted(archive.glob('stable*.json')):
        text = canonical_channel(path.read_text(), key, public_key)
        payload = json.loads(json.loads(text)['payload'])
        if OLD_ORIGIN in json.loads(text)['payload']:
            raise ReleaseError(f'{path.name} still names {OLD_ORIGIN}')
        channels[path.name], payloads[path.name] = text, payload
        foreign = sorted(set(foreign_urls(payload)))
        if foreign:
            raise ReleaseError(f'{path.name} names URLs hsna does not serve: {foreign[:5]}')
        # Include the website's full Mac download in the same archive checks,
        # GitHub upload, promotion gate and live probes as the small launcher.
        # Its SHA256SUMS belongs to the installer revision. Leave the channel
        # signature and native boundary of the small launcher untouched.
        urls = list(referenced_urls(payload))
        mac = payload.get('installers', {}).get('macos')
        full = mac_download(payload.get('version'), mac)
        if full and full != mac:
            urls.append((full, None, None))
        for url, size, sha in urls:
            relative = urlsplit(url).path.split('/update/', 1)[1]
            if urlsplit(url).query or urlsplit(url).fragment:
                raise ReleaseError(f'{path.name}: {url} has a query or fragment')
            tag_for(relative)
            item = artifacts.setdefault(relative, Artifact(relative))
            item.channels.add(path.name)
            if size is not None or sha is not None:
                if item.declared and (item.bytes, item.sha256) != (size, sha):
                    raise ReleaseError(f'{relative}: channels disagree on its size or sha256')
                item.bytes, item.sha256, item.declared = size, sha, True
    if not channels:
        raise ReleaseError(f'no stable*.json channels in {archive}')
    tags = {}
    for relative in sorted(artifacts):
        tag, _ = tag_for(relative)
        if tag in tags:
            continue
        directory = archive/directory_for(tag)
        files = sorted(p for p in directory.iterdir() if p.is_file() and not p.name.startswith('.'))
        if any(p.name.startswith('.') or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]{0,127}', p.name)
               for p in files):
            raise ReleaseError(f'{directory}: a file name GitHub or nginx would not preserve')
        tags[tag] = {p.name: (p.stat().st_size, cache.digest(p) if verify_archive else '') for p in files}
        if verify_archive and (directory/'SHA256SUMS').is_file():
            for name, value in read_sums(directory/'SHA256SUMS').items():
                if tags[tag].get(name, (0, None))[1] != value:
                    raise ReleaseError(f'{directory/name}: does not match SHA256SUMS')
    for relative, item in artifacts.items():
        tag, name = tag_for(relative)
        if name not in tags[tag]:
            raise ReleaseError(f'{relative}: referenced by {sorted(item.channels)} but missing from {archive}')
        size, sha = tags[tag][name]
        if item.declared and (item.bytes != size or (verify_archive and item.sha256 != sha)):
            raise ReleaseError(f'{relative}: archive file does not match its signed size/sha256')
        item.bytes, item.sha256 = size, sha or item.sha256
    metadata = sorted(p.name for p in archive.glob('abi*.json'))
    cache.save()
    return Inventory(archive, channels, payloads, artifacts, tags, metadata, Path(public_key))


# --- what hsna keeps ----------------------------------------------------------------------------

def local_files(inv, small_max=16*MiB, budget=256*MiB):
    """Relative paths hsna keeps: channel directories' metadata, then channel-referenced files no
    larger than small_max, newest ABI channel first, smallest first, while the total fits budget."""
    chosen, total = {}, 0
    for tag, files in sorted(inv.tags.items()):
        for name in METADATA:
            if name in files:
                chosen[f'{directory_for(tag)}/{name}'] = files[name][0]
                total += files[name][0]
    if total > budget:
        raise ReleaseError(f'release metadata alone ({total} bytes) exceeds the hsna budget ({budget})')

    def priority(item):
        abi = max(inv.payloads[name].get('abi', 0) for name in item.channels)
        return (-abi, item.bytes, item.path)

    for item in sorted(inv.artifacts.values(), key=priority):
        if item.path in chosen or item.bytes > small_max:
            continue
        if total + item.bytes > budget:
            continue
        chosen[item.path] = item.bytes
        total += item.bytes
    return dict(sorted(chosen.items()))


def plan(inv, small_max=16*MiB, budget=256*MiB):
    local = local_files(inv, small_max, budget)
    tags = {}
    for tag, files in inv.tags.items():
        tags[tag] = {'directory': directory_for(tag), 'assets': len(files),
                     'bytes': sum(size for size, _ in files.values())}
    referenced = sum(item.bytes for item in inv.artifacts.values())
    return {
        'channels': {name: {'version': p.get('version'), 'abi': p.get('abi'), 'bytes': len(inv.channels[name])}
                     for name, p in inv.payloads.items()},
        'referenced_artifacts': len(inv.artifacts),
        'referenced_bytes': referenced,
        'github_releases': tags,
        'github_bytes': sum(t['bytes'] for t in tags.values()),
        'hsna_local_files': local,
        'hsna_local_bytes': sum(local.values()),
        'served_from_github': sorted(p for p in inv.artifacts if p not in local),
        'small_max': small_max,
        'budget': budget,
    }


# --- HTTPS without redirects --------------------------------------------------------------------

@dataclass
class Network:
    """resolve maps 'host' or 'host:port' to (address, port), for offline tests; cafile overrides trust."""
    resolve: dict = field(default_factory=dict)
    cafile: str = None
    timeout: float = 60

    def request(self, url, method='HEAD', headers=None, sink=None, limit=1 << 20):
        """One request, never following a redirect. Returns (status, headers, body). The body is
        kept up to limit bytes; with sink, every chunk is passed to it instead."""
        parts = urlsplit(url)
        if parts.scheme != 'https':
            raise ReleaseError(f'{url}: not https')
        host, port = parts.hostname, parts.port or 443
        context = ssl.create_default_context(cafile=self.cafile)
        address = self.resolve.get(f'{host}:{port}') or self.resolve.get(host) or (host, port)
        connection = http.client.HTTPSConnection(host, port, context=context, timeout=self.timeout)
        connection.sock = context.wrap_socket(socket.create_connection(address, timeout=self.timeout),
                                              server_hostname=host)
        try:
            target = (parts.path or '/') + (f'?{parts.query}' if parts.query else '')
            connection.request(method, target, headers={'User-Agent': USER_AGENT, **(headers or {})})
            response = connection.getresponse()
            got = {k.lower(): v for k, v in response.getheaders()}
            body = b''
            if method != 'HEAD':
                while chunk := response.read(1 << 20):
                    if sink:
                        sink(chunk)
                    elif len(body) < limit:
                        body += chunk[:limit - len(body)]
            return response.status, got, body
        finally:
            connection.close()

    def github_asset(self, tag, name, method='HEAD', headers=None, sink=None, repo=REPO, limit=1 << 20):
        """Fetch a public release asset the way nginx does: one redirect, only to GitHub's asset hosts."""
        status, got, _ = self.request(download_url(tag, name, repo), 'HEAD' if method == 'HEAD' else 'GET',
                                      limit=0)
        if status not in REDIRECTS:
            return status, got, b''
        location = got.get('location', '')
        if not ASSET_URL.match(location):
            raise ReleaseError(f'{tag}/{name}: GitHub redirected outside its asset hosts')
        status, got, body = self.request(location, method, headers, sink, limit)
        if status in REDIRECTS:
            raise ReleaseError(f'{tag}/{name}: asset host redirected again')
        return status, got, body


def head_range_checks(net, fetch, path, size, first):
    """Problems with HEAD and a two-byte Range of one URL; fetch(method, headers) -> response."""
    problems = []
    status, got, _ = fetch('HEAD', None)
    if status != 200 or 'location' in got or int(got.get('content-length', -1)) != size:
        problems.append(f'{path}: HEAD {status} length {got.get("content-length")} (expected 200, {size})')
    if size >= 2:
        status, got, body = fetch('GET', {'Range': 'bytes=0-1'})
        if status != 206 or got.get('content-range') != f'bytes 0-1/{size}' or body != first:
            problems.append(f'{path}: Range {status} {got.get("content-range")} (expected 206 bytes 0-1/{size})')
    return problems


def full_digest(fetch):
    digest, seen = hashlib.sha256(), [0]

    def sink(chunk):
        digest.update(chunk)
        seen[0] += len(chunk)
    status, got, _ = fetch('GET', None, sink)
    return status, seen[0], digest.hexdigest()


def check_public(inv, base=ORIGIN, net=None, channels=None, artifacts=True, full=False, workers=4):
    """Problems serving the inventory from base without redirects: the given channels' bytes and
    signatures, then HEAD, a byte range and optionally the full sha256 of every referenced artifact."""
    net = net or Network()
    problems = []
    for name, text in sorted((channels or {}).items()):
        status, got, body = net.request(base + name, 'GET', {'Cache-Control': 'no-cache'})
        if status != 200:
            problems.append(f'{name}: HTTP {status}')
            continue
        if body != text.encode():
            problems.append(f'{name}: served bytes differ from the staged channel')
        try:
            verify_envelope(body, inv.public_key)
        except (ReleaseError, ValueError, KeyError):
            problems.append(f'{name}: served channel does not verify')

    def one(item):
        tag, name = tag_for(item.path)
        with open(inv.directory(tag)/name, 'rb') as stream:
            first = stream.read(2)

        def fetch(method, headers, sink=None):
            return net.request(base + item.path, method, headers, sink)
        try:
            found = head_range_checks(net, fetch, item.path, item.bytes, first)
        except OSError as error:
            return [f'{item.path}: {error}']
        if full and not found:
            status, size, sha = full_digest(fetch)
            if (status, size, sha) != (200, item.bytes, item.sha256):
                found.append(f'{item.path}: full GET {status} {size} bytes sha256 {sha}')
        return found
    if artifacts:
        with concurrent.futures.ThreadPoolExecutor(workers) as pool:
            for found in pool.map(one, sorted(inv.artifacts.values(), key=lambda a: a.path)):
                problems.extend(found)
    return problems


# --- GitHub -------------------------------------------------------------------------------------

class GitHub:
    """Release state through the gh CLI (its stored login; the token never passes through here)."""

    def __init__(self, repo=REPO, gh='gh', log=print):
        self.repo, self.gh, self.log = repo, gh, log

    def _run(self, *args, capture=True):
        result = subprocess.run([self.gh, *args], capture_output=capture, text=True)
        if result.returncode:
            raise ReleaseError(f'gh {args[0]} {args[1] if len(args) > 1 else ""} failed: '
                               f'{(result.stderr or "").strip()[:400]}')
        return result.stdout

    def releases(self):
        jq = ('.[] | {id, tag_name, draft, prerelease, immutable, '
              'assets: [.assets[] | {id, name, size, state, digest}]}')
        out = self._run('api', '--paginate', f'repos/{self.repo}/releases?per_page=100', '--jq', jq)
        return {r['tag_name']: r for r in map(json.loads, filter(None, out.splitlines()))}

    def create_draft(self, tag, title, notes):
        self._run('release', 'create', tag, '--repo', self.repo, '--draft', '--title', title, '--notes', notes)

    def upload(self, tag, path):
        self._run('release', 'upload', tag, str(path), '--repo', self.repo)

    def publish(self, release_id, latest=False):
        self._run('api', '--method', 'PATCH', f'repos/{self.repo}/releases/{release_id}',
                  '-F', 'draft=false', '-f', f'make_latest={"true" if latest else "false"}')


def asset_problems(release, files):
    """Differences between a GitHub release's assets and the archive directory's files."""
    if release is None:
        return ['release does not exist']
    problems = []
    assets = {a['name']: a for a in release['assets']}
    for name, (size, sha) in sorted(files.items()):
        asset = assets.get(name)
        if asset is None:
            problems.append(f'{name}: missing')
        elif asset.get('state') != 'uploaded':
            problems.append(f'{name}: state {asset.get("state")}')
        elif asset['size'] != size:
            problems.append(f'{name}: {asset["size"]} bytes, archive has {size}')
        elif asset.get('digest') != f'sha256:{sha}':
            problems.append(f'{name}: digest {asset.get("digest")}, archive sha256:{sha}')
    for name in sorted(set(assets) - set(files)):
        problems.append(f'{name}: on GitHub but not in the archive directory')
    return problems


def check_github_public(inv, tag, net=None, full=False, repo=REPO, workers=4):
    """Fetch each asset of tag anonymously through GitHub's redirect, as nginx will."""
    net = net or Network()
    directory = inv.directory(tag)

    def one(item):
        name, (size, sha) = item
        with open(directory/name, 'rb') as stream:
            first = stream.read(2)

        def fetch(method, headers, sink=None):
            return net.github_asset(tag, name, method, headers, sink, repo)
        try:
            found = head_range_checks(net, fetch, f'{tag}/{name}', size, first)
            if full and not found:
                status, got_size, got_sha = full_digest(fetch)
                if (status, got_size, got_sha) != (200, size, sha):
                    found.append(f'{tag}/{name}: full GET {status} {got_size} bytes sha256 {got_sha}')
        except (ReleaseError, OSError) as error:
            found = [f'{tag}/{name}: {error}']
        return found
    problems = []
    with concurrent.futures.ThreadPoolExecutor(workers) as pool:
        for found in pool.map(one, sorted(inv.tags[tag].items())):
            problems.extend(found)
    return problems


def release_notes(tag, files):
    directory = directory_for(tag)
    mac = re.fullmatch(r'installers-(\d+\.\d+\.\d+)-mac\d+', tag)
    if mac:
        return (f'Swamp Rabbit Surfers {mac[1]} for Intel and Apple silicon. This full download '
                f'includes the same game data as the {mac[1]} release, plus a Terrain3D library '
                'built for macOS 11 on Intel and macOS 13 on Apple silicon. These are the '
                'binary deployment targets. Hardware testing is still in progress.\n\n'
                'Unzip the app and move it to Applications. The app is ad hoc signed '
                'and has no Apple notarization. Check the ZIP against SHA256SUMS.')
    return (f'Swamp Rabbit Surfers update artifacts, served to installed games from '
            f'{ORIGIN}{directory}/. Files are byte-identical to that directory; check them with '
            f'SHA256SUMS. Channels and manifests are signed; the signing key is not in this repository.\n\n'
            f'{len(files)} files, {sum(s for s, _ in files.values())} bytes.')


def environment_network():
    """Network honouring SRS_RESOLVE='host=addr:port,...' and SRS_CAFILE, used only by tests."""
    resolve = {}
    for item in filter(None, os.environ.get('SRS_RESOLVE', '').split(',')):
        host, _, target = item.partition('=')
        address, _, port = target.rpartition(':')
        resolve[host] = (address, int(port))
    return Network(resolve, os.environ.get('SRS_CAFILE') or None)
