#!/usr/bin/env python3
"""Exercise installer-only publication with temporary archives and a fresh RSA trust root."""
from argparse import Namespace
from copy import deepcopy
from io import BytesIO, StringIO
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch
import base64
import hashlib
import json
import subprocess
import tarfile
import tempfile
import zipfile

import publish_installer_revision as publisher


def tree_hashes(directory):
    return {str(p.relative_to(directory)): publisher.digest(p)
            for p in directory.rglob('*') if p.is_file()}


def archive_zip(path, files):
    with zipfile.ZipFile(path, 'w') as archive:
        for name, data in files.items():
            entry = zipfile.ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100755 << 16 if '/MacOS/' in name else 0o100644 << 16
            archive.writestr(entry, data)


def rejected(call, label):
    try:
        call()
    except (AssertionError, subprocess.CalledProcessError):
        return
    raise AssertionError(label + ' was accepted')


with tempfile.TemporaryDirectory(prefix='srs-installer-revision-check-') as temporary:
    directory = Path(temporary)
    root, site = directory / 'update', directory / 'site'
    root.mkdir()
    key, public = directory / 'fixture-private.pem', directory / 'fixture-public.pem'
    subprocess.run(['openssl', 'genpkey', '-algorithm', 'RSA', '-pkeyopt', 'rsa_keygen_bits:2048', '-out', str(key)],
                   check=True, capture_output=True)
    subprocess.run(['openssl', 'pkey', '-in', str(key), '-pubout', '-out', str(public)], check=True, capture_output=True)
    verifications = []

    def verify(envelope):
        raw = json.loads(envelope)
        signature = directory / 'fixture-signature.bin'
        signature.write_bytes(base64.b64decode(raw['signature'], validate=True))
        subprocess.run(['openssl', 'dgst', '-sha256', '-verify', str(public), '-signature', str(signature)],
                       input=raw['payload'].encode(), check=True, capture_output=True)
        verifications.append(hashlib.sha256(envelope.encode()).hexdigest())

    version, abi = '2.38.0', 4
    release = root / 'releases' / version
    release.mkdir(parents=True)
    linux = release / 'tiny-linux.tar.gz'
    with tarfile.open(linux, 'w:gz') as archive:
        for name, data in {
            'SwampRabbitSurfers/launch.sh': b'#!/bin/sh\nexec ./game\n',
            'SwampRabbitSurfers/README.txt': b'Old setup guide',
            'SwampRabbitSurfers/game': b'native-linux-executable',
            'SwampRabbitSurfers/game.pck': b'original-linux-bootstrap-pack',
            'SwampRabbitSurfers/Steam/portrait.png': b'old artwork',
        }.items():
            entry = tarfile.TarInfo(name)
            entry.size = len(data)
            entry.mode = 0o755 if name.endswith(('launch.sh', '/game')) else 0o644
            archive.addfile(entry, BytesIO(data))
    mac = release / 'tiny-macos.zip'
    archive_zip(mac, {
        'Swamp Rabbit Surfers.app/Contents/MacOS/Surfers': b'original-native-MachO',
        'Swamp Rabbit Surfers.app/Contents/Resources/game.pck': b'original-mac-bootstrap-pack',
        'Swamp Rabbit Surfers.app/Contents/_CodeSignature/CodeResources': b'original-codesign-resource-envelope',
        'Steam/portrait.png': b'old artwork',
    })
    windows = release / 'tiny-windows.zip'
    archive_zip(windows, {
        'SwampRabbitSurfers/swamp_rabbit_surfers.exe': b'original-native-PE',
        'SwampRabbitSurfers/game.pck': b'original-windows-full-content',
        'SwampRabbitSurfers/Steam/portrait.png': b'old artwork',
    })
    android = release / 'unchanged-android.apk'
    android.write_bytes(b'original-android-installer')
    installers = {name: publisher.BASE + f'releases/{version}/' + path.name
                  for name, path in [('linux', linux), ('macos', mac), ('windows', windows), ('android', android)]}
    platforms = {}
    for name in ('linux', 'macos', 'android'):
        content = release / (name + '-content.pck')
        content.write_bytes((name + ' immutable content').encode())
        platforms[name] = {'url': publisher.BASE + f'releases/{version}/' + content.name,
                           'bytes': content.stat().st_size, 'sha256': publisher.digest(content),
                           'installer': installers[name],
                           'patches': [{'from_version': '2.37.0', 'url': publisher.BASE + f'patches/{name}.zip',
                                        'bytes': 37, 'sha256': 'a' * 64}]}
    payload = {'schema': 1, 'version': version, 'abi': abi, 'engine': '4.8.beta1.fixture',
               'notes': 'Original release notes.', 'platforms': platforms, 'installers': installers,
               'installer_abi': abi, 'custom_content_field': {'keep': [1, 2, 3]}}
    original_payload = deepcopy(payload)
    (release / 'manifest.json').write_text(publisher.sign(payload, key))
    (release / 'SHA256SUMS').write_text(''.join(f'{publisher.digest(p)}  {p.name}\n' for p in sorted(release.iterdir()) if p.is_file()))
    channels = {}
    for channel_abi, channel_version in [(2, '2.30.0'), (3, '2.34.0'), (4, version), (5, '2.39.0')]:
        old = deepcopy(payload)
        old.update(abi=channel_abi, version=channel_version)
        if channel_abi < abi:
            old['notes'] = 'Old ABI release notes must remain unchanged.'
            old['engine'] = 'older-engine-' + str(channel_abi)
            old['steam_artwork'] = {'url': 'https://example.invalid/old-art.zip', 'bytes': 1, 'sha256': 'c' * 64}
            old['installer_revision'] = 'old-art'
            old['installer_files'] = {'linux': {'url': 'https://example.invalid/old-installer', 'bytes': 2, 'sha256': 'd' * 64}}
            old['message'] = {'id': 'keep-message-id', 'severity': 'critical', 'text': 'Fresh install required.',
                              'url': 'https://bmeares.com/greenville/', 'urls': deepcopy(installers)}
            for data in old['platforms'].values():
                data['url'] = data['url'].replace(version, channel_version)
                data['sha256'] = ('b' if channel_abi == 2 else 'c') * 64
        path = root / publisher.channel_name(channel_abi)
        path.write_text(publisher.sign(old, key))
        channels[path] = deepcopy(old)
    args = Namespace(root=root, site=site, key=key, revision='steam1', build='b0')
    out = directory / 'prepared'
    immutable_before = tree_hashes(release)
    non_art_before = {p.name: publisher.original_files(p) for p in (linux, mac, windows)}

    with patch.object(publisher, 'verify', verify), redirect_stdout(StringIO()):
        publisher.prepare(args, payload, out)
        assert tree_hashes(release) == immutable_before
        assert payload == original_payload
        record = json.loads((out / 'revision.json').read_text())
        for name, before in non_art_before.items():
            after = publisher.original_files(out / name)
            if name == linux.name:
                assert after.pop('SwampRabbitSurfers/' + publisher.INSTALLER) == publisher.digest(publisher.DECK / publisher.INSTALLER)
                assert after.pop('SwampRabbitSurfers/README.txt') != before.pop('SwampRabbitSurfers/README.txt')
            assert after == before
        with tarfile.open(out / linux.name) as archive:
            assert archive.getmember('SwampRabbitSurfers/launch.sh').mode & 0o111
            assert archive.getmember('SwampRabbitSurfers/' + publisher.INSTALLER).mode & 0o111
            assert archive.getmember('SwampRabbitSurfers/Steam/install.sh').mode & 0o111
            assert b'Non-Steam' in archive.extractfile('SwampRabbitSurfers/README.txt').read()
        with zipfile.ZipFile(mac) as before, zipfile.ZipFile(out / mac.name) as after:
            for entry in before.infolist():
                if not entry.filename.startswith('Steam/'):
                    assert after.getinfo(entry.filename).external_attr == entry.external_attr
        for item in [*record['files'].values(), record['artwork']]:
            assert publisher.digest(out / item['file']) == item['sha256']
            assert (out / item['file']).stat().st_size == item['bytes']
        with zipfile.ZipFile(out / record['artwork']['file']) as art:
            assert 'Steam/add_to_steam.py' in art.namelist()
            assert json.loads(art.read('Steam/logo-position.json'))['logoPosition']['pinnedPosition'] == 'CenterCenter'
        rejected(lambda: publisher.prepare(args, payload, out), 'repeated preparation')

        # Every guard must fail before exposing links or changing signed channels.
        before = tree_hashes(root)
        archived = out / linux.name
        valid_archive = archived.read_bytes()
        archived.write_bytes(valid_archive + b'tampered')
        rejected(lambda: publisher.publish(args, payload, out), 'tampered prepared archive')
        assert tree_hashes(root) == before
        archived.write_bytes(valid_archive)
        mismatched = Namespace(**vars(args))
        mismatched.revision = 'steam2'
        rejected(lambda: publisher.publish(mismatched, payload, out), 'revision-name mismatch')
        assert tree_hashes(root) == before
        legacy_path = root / publisher.channel_name(2)
        valid_signature = legacy_path.read_text()
        envelope = json.loads(valid_signature)
        envelope['payload'] += ' '
        legacy_path.write_text(json.dumps(envelope))
        tampered_before = tree_hashes(root)
        rejected(lambda: publisher.publish(args, payload, out), 'invalid legacy channel signature')
        assert tree_hashes(root) == tampered_before
        legacy_path.write_text(valid_signature)

        publisher.publish(args, payload, out)
        assert payload == original_payload
        assert tree_hashes(release) == immutable_before
        destination = root / f'installers/{version}-steam1'
        assert destination.is_dir()
        revised = publisher.read_payload(destination / 'manifest.json')
        verify((destination / 'manifest.json').read_text())
        assert revised['version'] == version and revised['abi'] == abi
        assert revised['engine'] == payload['engine'] and revised['notes'] == payload['notes']
        for platform, original in payload['platforms'].items():
            assert {k: v for k, v in revised['platforms'][platform].items() if k != 'installer'} == {
                k: v for k, v in original.items() if k != 'installer'}
        for platform, item in revised['installer_files'].items():
            assert item['url'] == revised['installers'][platform]
            assert item['url'].startswith(publisher.BASE + f'installers/{version}-steam1/')
            target = destination / item['url'].rsplit('/', 1)[-1]
            assert target.stat().st_size == item['bytes'] and publisher.digest(target) == item['sha256']
        assert revised['installers']['android'] == payload['installers']['android']
        art = revised['steam_artwork']
        art_path = destination / art['url'].rsplit('/', 1)[-1]
        assert art_path.stat().st_size == art['bytes'] and publisher.digest(art_path) == art['sha256']
        for path, old in channels.items():
            verify(path.read_text())
            current = publisher.read_payload(path)
            if old['abi'] > abi:
                assert current == old
                continue
            if old['abi'] == abi:
                assert current == revised
                continue
            for field in ('version', 'abi', 'engine', 'notes', 'schema', 'custom_content_field'):
                assert current[field] == old[field]
            for platform, original in old['platforms'].items():
                assert {k: v for k, v in current['platforms'][platform].items() if k != 'installer'} == {
                    k: v for k, v in original.items() if k != 'installer'}
                assert current['platforms'][platform]['installer'] == revised['installers'][platform]
            assert current['installers'] == revised['installers']
            assert current['installer_abi'] == abi
            for field in ('steam_artwork', 'installer_files', 'installer_revision'):
                assert current[field] == revised[field]
            assert current['message']['urls'] == revised['installers']
            assert {k: v for k, v in current['message'].items() if k != 'urls'} == {
                k: v for k, v in old['message'].items() if k != 'urls'}
        html = (site / 'index.html').read_text()
        assert revised['steam_artwork']['url'] in html
        assert all(url in html for url in revised['installers'].values())
        before = tree_hashes(root)
        rejected(lambda: publisher.publish(args, payload, out), 'repeated publication')
        assert tree_hashes(root) == before
        assert not list(root.glob('.staging-installers-*'))
        assert len(verifications) >= 10

print('INSTALLER_REVISION_CHECK PASS real RSA signatures; immutable game files/releases; archive modes; preserved current/legacy content; updated installer/art URLs and hashes; bad hash/signature/revision and repeat publication rejected')
