#!/usr/bin/env python3
"""Repackage Steam artwork and setup helpers without changing game content or published releases.

Prepare locally with --build b66 --revision steam1. Review the archives, then
publish that prepared revision with the same arguments plus --publish.
"""
import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import tarfile
import tempfile
import zipfile

import landing_page
from publish_updates import BASE, ROOT, channel_name, digest, read_payload, sign, verify
from steam_assets import ART_SOURCE, DECK, INSTALLER, add_to_zip, stage as stage_art


def original_files(archive):
    """Hash every original game file, preserving the app/code signature boundary."""
    if archive.name.endswith('.tar.gz'):
        with tarfile.open(archive) as source:
            return {p.name: hashlib.sha256(source.extractfile(p).read()).hexdigest()
                    for p in source.getmembers() if p.isfile() and '/Steam/' not in p.name}
    with zipfile.ZipFile(archive) as source:
        return {p.filename: hashlib.sha256(source.read(p)).hexdigest()
                for p in source.infolist() if not p.is_dir()
                and not p.filename.startswith('Steam/') and '/Steam/' not in p.filename}


def artwork_zip(destination):
    with tempfile.TemporaryDirectory(prefix='srs-artwork-') as temporary:
        folder = stage_art(Path(temporary))
        with zipfile.ZipFile(destination, 'w', zipfile.ZIP_DEFLATED) as out:
            for p in sorted(folder.iterdir()): out.write(p, 'Steam/' + p.name)


def prepare(args, payload, out):
    assert not out.exists(), f'Prepared revision already exists: {out}'
    source = args.root / 'releases' / payload['version']
    verify((source / 'manifest.json').read_text())
    original = read_payload(source / 'manifest.json')
    assert original['version'] == payload['version']
    checksums = {name: sha for sha, name in
                 (line.split(maxsplit=1) for line in (source / 'SHA256SUMS').read_text().splitlines())}
    out.mkdir(parents=True)
    records = {}
    for platform in ['linux', 'macos', 'windows']:
        archive = source / original['installers'][platform].rsplit('/', 1)[-1]
        assert digest(archive) == checksums[archive.name], archive
        target = out / archive.name
        before = original_files(archive)
        if platform == 'linux':
            with tempfile.TemporaryDirectory(prefix='srs-installer-art-') as temporary:
                work = Path(temporary)
                with tarfile.open(archive) as src: src.extractall(work, filter='data')
                roots = [p for p in work.iterdir() if p.is_dir()]
                assert len(roots) == 1
                stage_art(roots[0], linux_version=payload['version'])
                # The only setup files outside Steam/ are the Linux entry point and guide.
                before[f'{roots[0].name}/{INSTALLER}'] = digest(DECK / INSTALLER)
                guide = (DECK / 'README.txt').read_text(encoding='utf-8').format(version=payload['version'])
                before[f'{roots[0].name}/README.txt'] = hashlib.sha256(guide.encode()).hexdigest()
                with tarfile.open(target, 'w:gz') as dst: dst.add(roots[0], arcname=roots[0].name)
        else:
            shutil.copy2(archive, target)
            add_to_zip(target, 'SwampRabbitSurfers/' if platform == 'windows' else '')
        assert original_files(target) == before, f'Unexpected game file changes: {platform}'
        records[platform] = {'file': target.name, 'bytes': target.stat().st_size, 'sha256': digest(target)}
        print(f'INSTALLER_REVISION PASS {platform}: original game files unchanged', flush=True)
    art = out / 'swamp_rabbit_surfers-steam-artwork.zip'
    artwork_zip(art)
    record = {'version': payload['version'], 'abi': payload['abi'], 'revision': args.revision,
              'base_installers': payload['installers'], 'platforms': payload['platforms'],
              'files': records, 'artwork': {'file': art.name, 'bytes': art.stat().st_size, 'sha256': digest(art)},
              'sources': {p: digest(ROOT / p) for p in ['tools/deck_steam.py', 'tools/steam_assets.py',
                                                        f'tools/steamdeck/{INSTALLER}', 'tools/steamdeck/install.sh',
                                                        'tools/steamdeck/README.txt',
                                                        str(ART_SOURCE.relative_to(ROOT) / 'manifest.json')]}}
    (out / 'revision.json').write_text(json.dumps(record, indent=2) + '\n')
    (out / 'SHA256SUMS').write_text(''.join(f'{digest(p)}  {p.name}\n'
                                          for p in sorted(out.iterdir()) if p.is_file()))
    print('INSTALLER_REVISION PREPARED', out, flush=True)


def publish(args, payload, out):
    record = json.loads((out / 'revision.json').read_text())
    assert record['version'] == payload['version'] and record['abi'] == payload['abi']
    assert record['revision'] == args.revision
    assert record['base_installers'] == payload['installers'] and record['platforms'] == payload['platforms']
    for name, sha in record['sources'].items(): assert digest(ROOT / name) == sha, name
    for item in list(record['files'].values()) + [record['artwork']]:
        p = out / item['file']
        assert p.stat().st_size == item['bytes'] and digest(p) == item['sha256'], p
    relative = f'installers/{payload["version"]}-{args.revision}'
    destination = args.root / relative
    assert not destination.exists(), f'Installer revisions are immutable: {destination}'
    revised = copy.deepcopy(payload)
    for platform, item in record['files'].items():
        url = BASE + relative + '/' + item['file']
        revised['installers'][platform] = url
        if platform in revised['platforms']: revised['platforms'][platform]['installer'] = url
    art = record['artwork']
    revised['steam_artwork'] = {'url': BASE + relative + '/' + art['file'],
                              'bytes': art['bytes'], 'sha256': art['sha256']}
    revised['installer_revision'] = args.revision
    revised['installer_files'] = {platform: {'url': revised['installers'][platform],
                                           'bytes': item['bytes'], 'sha256': item['sha256']}
                                 for platform, item in record['files'].items()}
    envelope = sign(revised, args.key)
    verify(envelope)
    staging = args.root / f'.staging-installers-{os.getpid()}'
    assert not staging.exists()
    channels = []
    # Prepare and verify all signatures before exposing any revised download links.
    for path in sorted(args.root.glob('stable*.json')):
        verify(path.read_text())
        old = read_payload(path)
        if old['abi'] == payload['abi']:
            assert old == payload
            channels.append((path, envelope))
        elif old['abi'] < payload['abi']:
            old['installer_abi'] = payload['abi']
            old['installers'] = revised['installers']
            for platform, item in old.get('platforms', {}).items():
                if platform in revised['installers']:
                    item['installer'] = revised['installers'][platform]
            for field in ['steam_artwork', 'installer_files', 'installer_revision']:
                old[field] = revised[field]
            if isinstance(old.get('message'), dict): old['message']['urls'] = revised['installers']
            signed = sign(old, args.key)
            verify(signed)
            channels.append((path, signed))
    try:
        shutil.copytree(out, staging)
        (staging / 'manifest.json').write_text(envelope)
        with (staging / 'SHA256SUMS').open('a') as checksums:
            checksums.write(f'{digest(staging / "manifest.json")}  manifest.json\n')
        for p in staging.iterdir(): p.chmod(0o644)
        staging.chmod(0o755)
        destination.parent.mkdir(exist_ok=True)
        staging.rename(destination)
        landing_page.write(args.root, args.site, revised['version'], revised['notes'],
                           revised['installers'], revised['steam_artwork'])
        for path, signed in channels:
            temp = path.with_name(path.name + '.next')
            temp.write_text(signed)
            temp.replace(path)
    finally:
        if staging.exists(): shutil.rmtree(staging)
    print('INSTALLER_REVISION PUBLISHED', relative, 'game version/content unchanged', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--build', required=True)
    parser.add_argument('--revision', required=True)
    parser.add_argument('--root', type=Path, default=Path('/mnt/data_pool/greenville/update'))
    parser.add_argument('--site', type=Path, default=Path('/mnt/data_pool/greenville/site'))
    parser.add_argument('--key', type=Path, default=Path.home() / '.config/swamp-rabbit-surfers/update-signing.pem')
    parser.add_argument('--publish', action='store_true')
    args = parser.parse_args()
    assert re.fullmatch(r'b\d+', args.build) and re.fullmatch(r'[a-z][a-z0-9-]{0,30}', args.revision)
    abi = int(re.search(r'const ABI := (\d+)', (ROOT / 'game/update/updater.gd').read_text())[1])
    path = args.root / channel_name(abi)
    verify(path.read_text())
    payload = read_payload(path)
    version = re.search(r'config/version="([^"]+)"', (ROOT / 'game/project.godot').read_text())[1]
    assert payload['version'] == version
    out = ROOT / f'build/{args.build}-installers-{args.revision}'
    (publish if args.publish else prepare)(args, payload, out)


if __name__ == '__main__': main()
