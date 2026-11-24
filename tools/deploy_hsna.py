#!/usr/bin/env python3
"""Publish active signed updates, downloads and optionally a Godot web export to hsna.

Signing stays on this machine. Run after publish_updates.py; the 125 GB historical archive
is deliberately excluded. Assets arrive before channels and the landing page are replaced.
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
from urllib.parse import urlsplit
import landing_page

ROOT = Path(__file__).resolve().parents[1]
OLD = 'https://bmeares.com/greenville/'
NEW = 'https://swamprabbitsurfers.com/'
REMOTE = '/srv/swamp-rabbit-surfers'
LAST_LEGACY_ABI = 5


def run(*args):
    subprocess.run(args, check=True)


def signed_for(raw, origin, key):
    envelope = json.loads(raw)
    with tempfile.TemporaryDirectory() as directory:
        signature = Path(directory) / 'signature'
        signature.write_bytes(base64.b64decode(envelope['signature']))
        subprocess.run(['openssl', 'dgst', '-sha256', '-verify', str(ROOT/'game/update/public.pem'),
                        '-signature', str(signature)], input=envelope['payload'].encode(), check=True,
                       stdout=subprocess.DEVNULL)
    canonical = envelope['payload'].replace(OLD, NEW)
    payload = json.loads(canonical)
    if origin == OLD:
        legacy = json.loads(canonical.replace(NEW, OLD))
        if payload.get('installer_abi', 0) > payload['abi']:
            # Old launchers pin their content URLs. The reinstall buttons open in a browser.
            for field in ('installers', 'message'):
                if field in payload:
                    legacy[field] = payload[field]
        payload = legacy
    text = json.dumps(payload, separators=(',', ':'), sort_keys=True)
    if text == envelope['payload']:
        return raw
    signature = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', str(key)],
                               input=text.encode(), capture_output=True, check=True).stdout
    return json.dumps({'payload': text, 'signature': base64.b64encode(signature).decode()},
                      separators=(',', ':')) + '\n'


def artifact_paths(value):
    if isinstance(value, dict):
        for child in value.values():
            yield from artifact_paths(child)
    elif isinstance(value, list):
        for child in value:
            yield from artifact_paths(child)
    elif isinstance(value, str) and value.startswith((OLD+'update/', NEW+'update/')):
        path = urlsplit(value).path.split('/update/', 1)[1]
        if '..' in Path(path).parts:
            raise ValueError(path)
        yield path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='bmeares@hsna')
    parser.add_argument('--root', type=Path, default=Path('/mnt/data_pool/greenville/update'))
    parser.add_argument('--key', type=Path, default=Path.home()/'.config/swamp-rabbit-surfers/update-signing.pem')
    parser.add_argument('--web-build', type=Path, help='completed threaded export; publishes an atomic release')
    args = parser.parse_args()
    (ROOT/'build').mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='hsna-deploy-', dir=ROOT/'build') as directory:
        stage = Path(directory)
        for folder in ('update', 'legacy-channels', 'assets'):
            (stage/folder).mkdir()
        paths = set()
        for channel in args.root.glob('stable*.json'):
            raw = channel.read_text()
            payload = json.loads(json.loads(raw)['payload'])
            paths.update(artifact_paths(payload))
            (stage/'update'/channel.name).write_text(signed_for(raw, NEW, args.key))
            if payload['abi'] <= LAST_LEGACY_ABI:
                (stage/'legacy-channels'/channel.name).write_text(signed_for(raw, OLD, args.key))
        if not paths:
            raise SystemExit('No active channel artifacts found')
        # Native installers also fetch this sidecar to verify the archive.
        # It is implicit in the installer protocol, rather than a signed URL.
        for name in tuple(paths):
            checksums = str(Path(name).parent/'SHA256SUMS')
            if (args.root/checksums).is_file():
                paths.add(checksums)
        for metadata in args.root.glob('abi*.json'):
            shutil.copy2(metadata, stage/'update'/metadata.name)
        duplicates = {}
        for name in sorted(paths):
            source = args.root/name
            with source.open('rb') as stream:
                digest = hashlib.file_digest(stream, 'sha256').hexdigest()
            dest = stage/'assets'/name
            dest.parent.mkdir(parents=True, exist_ok=True)
            try:
                os.link(duplicates.get(digest, source), dest)
            except OSError:
                shutil.copy2(duplicates.get(digest, source), dest)
            duplicates[digest] = dest
        landing_page.write(stage/'update', stage/'site')
        # No --delete: preserve older releases for rollback and in-flight downloads.
        run('rsync', '-rltHz', '--compress-choice=zstd', '--info=stats2', str(stage/'assets')+'/',
            f'{args.host}:{REMOTE}/update/')
        for folder in ('legacy-channels', 'update', 'site'):
            run('rsync', '-rt', '--delay-updates', str(stage/folder)+'/', f'{args.host}:{REMOTE}/{folder}/')
        if args.web_build:
            build = args.web_build.resolve()
            for name in ('index.html', 'index.js', 'index.wasm', 'index.pck'):
                if not (build/name).is_file():
                    raise SystemExit(f'Missing {build/name}')
            import datetime
            label = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')
            dest = f'{REMOTE}/play-releases/{label}'
            run('ssh', args.host, f'mkdir -p {shlex.quote(dest)}')
            run('rsync', '-rtz', '--exclude=*.br', '--include=index.*', '--exclude=*', str(build)+'/', f'{args.host}:{dest}/')
            run('ssh', args.host, f'set -e; cd {REMOTE}; '
                f'if [ -d play ] && [ ! -L play ]; then mv play play-before-atomic-releases; fi; '
                f'ln -sfn play-releases/{label} play.next; mv -Tf play.next play')
    print('Published https://swamprabbitsurfers.com/')


if __name__ == '__main__':
    main()
