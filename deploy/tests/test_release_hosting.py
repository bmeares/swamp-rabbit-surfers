#!/usr/bin/env python3
"""Unit tests for tools/release_hosting.py and the deploy_hsna.py command line (offline).

    python3 deploy/tests/test_release_hosting.py [-v]

The real-archive tests read /mnt/data_pool/greenville/update and build/poinsett/channels when
present (read only) and are skipped otherwise.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path[:0] = [str(HERE), str(ROOT/'tools')]

import release_mocks as mocks  # noqa: E402
import release_hosting as rh  # noqa: E402
import landing_page  # noqa: E402

ARCHIVE = Path('/mnt/data_pool/greenville/update')
LIVE = ROOT/'build/poinsett/channels'
KEY = Path.home()/'.config/swamp-rabbit-surfers/update-signing.pem'


class DesktopLinks(unittest.TestCase):
    def test_mac_full_download_is_scoped_to_its_release(self):
        for version, edition in landing_page.MAC_EDITIONS.items():
            with self.subTest(version=version):
                self.mac_links(version, edition)

    def mac_links(self, version, edition):
        small = rh.ORIGIN + f'releases/{version}/swamp_rabbit_surfers-{version}-macos.zip'
        full = rh.ORIGIN + f'installers/{edition}/swamp_rabbit_surfers-{version}-macos-universal.zip'
        page = landing_page.render(version, '', {'macos': small})
        self.assertIn(f'href="{full}" aria-label="Download for macOS"', page)
        self.assertIn(f'href="{small}"', page)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            landing_page.write(root, root/'site', version, '', {'macos': small})
            for alias in ['mac', 'mac15']:
                shortcut = (root/'site'/alias/'index.html').read_text()
                self.assertIn(f'content="0;url={full}"', shortcut)
                self.assertIn(f'href="{full}" download', shortcut)
                self.assertNotIn('Extract All', shortcut)
            new = small.replace(version, '9.9.9')
            landing_page.write(root, root/'site', '9.9.9', '', {'macos': new})
            for alias in ['mac', 'mac15']:
                shortcut = (root/'site'/alias/'index.html').read_text()
                self.assertIn(f'content="0;url={new}"', shortcut)
                self.assertNotIn(version, shortcut)
            landing_page.write(root, root/'site', '9.9.9', '', {})
            self.assertIn('content="0;url=/"', (root/'site/mac/index.html').read_text())

    def test_shortcuts_reject_other_origins(self):
        for platform in ('windows', 'macos'):
            for url in [None, 'https://other.test/game.zip', rh.ORIGIN + 'game.apk']:
                self.assertIn('content="0;url=/"', landing_page.desktop_shortcut('1.0.0', url, platform))


class Fixture(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix='hsna-release-unit-', dir=ROOT/'build'))
        cls.signing, cls.public = mocks.signing_keys(cls.tmp)
        cls.archive = mocks.build_archive(cls.tmp/'archive', cls.signing)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def inventory(self, archive=None):
        return rh.inventory(archive or self.archive, self.signing, public_key=self.public)


class Paths(unittest.TestCase):
    def test_tags(self):
        self.assertEqual(rh.tag_for('releases/2.62.8/linux-content.pck'), ('update-2.62.8', 'linux-content.pck'))
        self.assertEqual(rh.tag_for('installers/2.38.0-steam1/x.zip'), ('installers-2.38.0-steam1', 'x.zip'))
        for bad in ('releases/2.62/x', 'releases/2.62.8/../x', 'releases/2.62.8/.x', 'releases/2.62.8/a/b',
                    'legacy-update/stable.json', 'releases/2.62.8/a b'):
            with self.assertRaises(rh.ReleaseError, msg=bad):
                rh.tag_for(bad)
        self.assertEqual(rh.directory_for('installers-2.38.0-steam1'), 'installers/2.38.0-steam1')

    def test_asset_url_allowlist(self):
        good = 'https://release-assets.githubusercontent.com/github-production-release-asset/1/x?sig=a%2B&se=1'
        self.assertTrue(rh.ASSET_URL.match(good))
        self.assertTrue(rh.ASSET_URL.match('https://objects.githubusercontent.com/x'))
        for bad in ('https://release-assets.githubusercontent.com.evil.test/x', 'http://objects.githubusercontent.com/x',
                    'https://evil.test/https://objects.githubusercontent.com/', 'https://objects.githubusercontent.com/a b',
                    'https://user@objects.githubusercontent.com/x', 'https://objects.githubusercontent.com:444/x'):
            self.assertFalse(rh.ASSET_URL.match(bad), bad)

    def test_asset_problems(self):
        files = {'a.zip': (3, 'aa'), 'b.zip': (4, 'bb')}
        release = {'assets': [{'name': 'a.zip', 'size': 3, 'state': 'uploaded', 'digest': 'sha256:aa'},
                              {'name': 'b.zip', 'size': 4, 'state': 'uploaded', 'digest': 'sha256:XX'},
                              {'name': 'c.zip', 'size': 1, 'state': 'uploaded', 'digest': 'sha256:cc'}]}
        self.assertEqual(rh.asset_problems(release, files),
                         ['b.zip: digest sha256:XX, archive sha256:bb', 'c.zip: on GitHub but not in the archive directory'])
        self.assertEqual(rh.asset_problems(None, files), ['release does not exist'])
        release['assets'][0]['state'] = 'starter'
        self.assertIn('a.zip: state starter', rh.asset_problems(release, files))
        release['assets'][0].update(state='uploaded', digest=None)
        self.assertIn('a.zip: digest None, archive sha256:aa', rh.asset_problems(release, files))


class Inventory(Fixture):
    def test_inventory_and_resign(self):
        inv = self.inventory()
        self.assertEqual(sorted(inv.channels), ['stable-abi3.json', 'stable.json'])
        self.assertNotIn('bmeares.com', inv.channels['stable.json'])
        self.assertEqual(inv.channels['stable-abi3.json'], (self.archive/'stable-abi3.json').read_text())
        self.assertEqual(rh.verify_envelope(inv.channels['stable.json'], self.public)['version'], '1.0.0')
        self.assertEqual(sorted(inv.tags), ['installers-1.0.0-steam1', 'update-1.0.0', 'update-1.1.0'])
        self.assertEqual(len(inv.tags['update-1.0.0']), 7)   # every file of the directory goes to GitHub
        # Re-signing is deterministic.
        self.assertEqual(self.inventory().channels, inv.channels)

    def test_resign_needs_key(self):
        with self.assertRaisesRegex(rh.ReleaseError, 'signing key'):
            rh.inventory(self.archive, None, public_key=self.public)

    def copy(self):
        target = self.tmp/f'copy-{self.id().rsplit(".", 1)[-1]}'
        shutil.copytree(self.archive, target)
        return target

    def test_tampered_archive_refused(self):
        archive = self.copy()
        (archive/'releases/1.1.0/linux-from-1.0.0.patch.zip').write_bytes(b'tampered')
        with self.assertRaisesRegex(rh.ReleaseError, 'SHA256SUMS|signed size'):
            self.inventory(archive)

    def test_bad_signature_refused(self):
        archive = self.copy()
        envelope = json.loads((archive/'stable-abi3.json').read_text())
        envelope['payload'] = envelope['payload'].replace('"notes":"test"', '"notes":"evil"')
        (archive/'stable-abi3.json').write_text(json.dumps(envelope))
        with self.assertRaisesRegex(rh.ReleaseError, 'signature'):
            self.inventory(archive)

    def test_urls_outside_update_refused(self):
        archive = self.copy()
        payload = rh.verify_envelope((archive/'stable-abi3.json').read_text(), self.public)
        payload['installers']['linux'] = 'https://swamprabbitsurfers.com/legacy-update/x.tar.gz'
        (archive/'stable-abi3.json').write_text(mocks.sign(payload, self.signing))
        with self.assertRaisesRegex(rh.ReleaseError, 'does not serve'):
            self.inventory(archive)

    def test_missing_referenced_file_refused(self):
        archive = self.copy()
        (archive/'releases/1.1.0/android-content.zip').unlink()
        sums = archive/'releases/1.1.0/SHA256SUMS'
        sums.write_text(''.join(l + '\n' for l in sums.read_text().splitlines() if 'android-content' not in l))
        with self.assertRaisesRegex(rh.ReleaseError, 'missing'):
            self.inventory(archive)

    def test_local_policy(self):
        inv = self.inventory()
        local = rh.local_files(inv, small_max=100_000, budget=1 << 20)
        metadata = {p for p in local if p.rsplit('/', 1)[1] in rh.METADATA}
        self.assertEqual(len(metadata), 3 + 3)   # manifest+SHA256SUMS x2, revision+SHA256SUMS
        self.assertEqual(set(local) - metadata, {'releases/1.0.0/linux-from-0.9.0.patch.zip',
                                                 'releases/1.1.0/linux-from-1.0.0.patch.zip',
                                                 'installers/1.0.0-steam1/swamp_rabbit_surfers-steam-artwork.zip'})
        # A tight budget prefers the newest ABI's files.
        meta_bytes = sum(local[p] for p in metadata)
        tight = rh.local_files(inv, small_max=100_000, budget=meta_bytes + 60_000)
        self.assertEqual(set(tight) - metadata, {'releases/1.1.0/linux-from-1.0.0.patch.zip'})
        with self.assertRaisesRegex(rh.ReleaseError, 'budget'):
            rh.local_files(inv, budget=10)


class CommandLine(Fixture):
    def run_tool(self, *args, expect=0):
        result = subprocess.run([sys.executable, str(ROOT/'tools/deploy_hsna.py'), *args], capture_output=True,
                                text=True, env={**os.environ, 'PATH': os.environ['PATH']})
        self.assertEqual(result.returncode, expect, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def common(self):
        return ['--root', str(self.archive), '--key', str(self.signing), '--public-key', str(self.public),
                '--cache', str(self.tmp/'cache.json'), '--work', str(self.tmp/'work'), '--host', '',
                '--remote-root', str(self.tmp/'remote')]

    def test_no_legacy_invocation(self):
        out = self.run_tool(expect=2)
        self.assertIn('required', out)
        self.run_tool('--web-build', 'build/current-web-godot', expect=2)

    def test_godot_web_publishing_retired(self):
        args = [*self.common(), '--execute', '--notified-bennett', 'unit test notice']
        self.run_tool('web', '--web-build', 'build/current-web-godot', *args, expect=2)
        result = subprocess.run(['bash', str(ROOT/'tools/deploy_godot_web.sh'), *args],
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('retired', result.stderr)
        self.assertFalse((self.tmp/'remote').exists())

    def test_plan_offline(self):
        out = self.run_tool('plan', *self.common(), '--small-max', '100000')
        plan = json.loads((self.tmp/'work/plan.json').read_text())
        self.assertEqual(plan['referenced_artifacts'], 12)   # 5 per release + 2 installer files
        self.assertIn('releases/1.1.0/linux-content.pck', plan['served_from_github'])
        self.assertIn('hsna keeps', out)

    def test_trail_release_is_isolated_and_reversible(self):
        build = self.tmp/'trail-web'
        for name in ('index.html', 'assets/view-1.js', 'assets/index-1.js', 'ride/forest.hdr',
                     'ride/cyclist.glb', 'ride/bike.glb', 'ride/CREDITS.txt', 'local.log',
                     'ride/city/atlas.bin', 'ride/city/search.bin', 'ride/falls/ground.bin',
                     'ride/falls/park.glb', 'ride/downtown/city.json', 'ride/grove/grove.json',
                     'ride/sights/srt_truss_bridge_30m.glb', 'ride/hd/rock-color.webp', 'ride/hd/sky.webp',
                     'ride/photos/falls.webp'):
            path = build/name
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_text(name)
            path.chmod(0o600)
        root = self.tmp/'trail-remote'
        args = ['trail', '--web-build', str(build), '--work', str(self.tmp/'trail-work'),
                '--host', '', '--remote-root', str(root)]
        self.assertIn('DRY RUN', self.run_tool(*args))
        self.assertIn('tell Bennett', self.run_tool(*args, '--execute', expect=1))
        self.assertFalse(root.exists())
        (root/'site').mkdir(parents=True)
        (root/'site/index.html').write_text('landing')
        (root/'play').symlink_to('play-releases/old')
        live = root/'site/new'
        args.extend(['--execute', '--notified-bennett', 'unit test notice'])
        self.run_tool(*args)
        audit = [json.loads(line) for line in (self.tmp/'trail-work/audit.log').read_text().splitlines()]
        self.assertEqual(audit[-1]['notified_bennett'], 'unit test notice')
        self.assertTrue(live.is_symlink())
        self.assertFalse((live/'local.log').exists())
        self.assertEqual((live/'ride/bike.glb').stat().st_mode & 0o777, 0o644)
        previous = live.resolve()
        (build/'index.html').write_text('second')
        self.run_tool(*args)
        self.assertEqual((live/'index.html').read_text(), 'second')
        self.assertEqual((previous/'index.html').read_text(), 'index.html')
        self.assertEqual((root/'site/index.html').read_text(), 'landing')
        self.assertEqual(str((root/'play').readlink()), 'play-releases/old')


@unittest.skipUnless((ARCHIVE/'stable-abi6.json').is_file() and (LIVE/'stable-abi6.json').is_file()
                     and KEY.is_file(), 'real archive, live snapshot or signing key absent')
class RealArchive(unittest.TestCase):
    """The tooling against the production archive (read only) and the live channel snapshot."""

    @classmethod
    def setUpClass(cls):
        cls.inv = rh.inventory(ARCHIVE, KEY, rh.HashCache(ROOT/'build/hsna-release/hash-cache.json'))

    def latest_abi7(self):
        # The immutable original manifests are independent of the mutable channels.
        manifests = (ARCHIVE/'releases').glob('*/manifest.json')
        candidates = (m for m in manifests if json.loads(json.loads(m.read_text())['payload']).get('abi') == 7)
        return max(candidates, key=lambda m: tuple(map(int, m.parent.name.split('.'))))

    def installer_manifest(self):
        # A revision replaces installer pointers on every older channel. Later game
        # releases refresh the top-level links but retain that revision on older ABIs.
        legacy = self.inv.payloads['stable-abi6.json']
        if 'installer_revision' not in legacy:
            return None
        url = legacy['installer_files']['linux']['url']
        tag, _ = rh.tag_for(url.removeprefix(rh.ORIGIN))
        path = self.inv.directory(tag) / 'manifest.json'
        revision = rh.verify_envelope(path.read_text())
        self.assertEqual(tag, f"installers-{revision['version']}-{revision['installer_revision']}")
        return revision

    @staticmethod
    def apply_installers(payload, revision):
        for field in ('installer_revision', 'installer_files', 'steam_artwork'):
            payload[field] = revision[field]
        for platform, data in payload['platforms'].items():
            data['installer'] = revision['installers'][platform]

    def test_channels_preserve_migration_snapshot(self):
        # LIVE was captured at the GitHub migration. Upgrading the engine changes
        # only the fresh-install notice and installer pointers on older channels.
        versions = {'stable.json': '2.19.1', 'stable-abi3.json': '2.33.0', 'stable-abi4.json': '2.61.0',
                    'stable-abi5.json': '2.62.6', 'stable-abi6.json': '2.62.8'}
        current = self.inv.payloads.get('stable-abi7.json')
        revision = self.installer_manifest()
        for name in versions:
            original = (LIVE/name).read_text()
            if not current:
                self.assertEqual(self.inv.channels[name], original, name)
                continue
            expected = rh.verify_envelope(original)
            if revision:
                self.apply_installers(expected, revision)
            links = current['installers']
            expected.update(installer_abi=7, installers=links, message={
                'id': 'fresh-install-abi7', 'severity': 'critical', 'link_label': 'Download',
                'text': 'A new version of Swamp Rabbit Surfers needs a fresh install. Download it and '
                        'install it over this one (your slots are kept), then open it.',
                'url': 'https://swamprabbitsurfers.com/', 'urls': links})
            self.assertEqual(rh.verify_envelope(self.inv.channels[name]), expected, name)
        if current:
            self.assertEqual(current['abi'], 7)
            manifest = self.latest_abi7()
            versions['stable-abi7.json'] = manifest.parent.name
            if current.get('installer_revision'):
                self.assertEqual(current, revision)
                expected = rh.verify_envelope(manifest.read_text())
                self.assertEqual(expected['installers']['android'], revision['installers']['android'])
                self.apply_installers(expected, revision)
                expected['installers'] = revision['installers']
                self.assertEqual(current, expected)
            else:
                self.assertEqual(self.inv.channels['stable-abi7.json'], manifest.read_text())
        self.assertEqual({n: p['version'] for n, p in self.inv.payloads.items()}, versions)

    def test_urls_match_live_list(self):
        live = {u.strip().split('/update/', 1)[1] for u in (LIVE/'urls').read_text().split() if u.strip()}
        self.assertEqual(len(live), 117)
        if 'stable-abi7.json' in self.inv.channels:
            revision = self.installer_manifest()
            if revision:
                live = {p for p in live if p.endswith(('-content.pck', '-content.zip', '.patch.zip'))}
                self.assertEqual(len(live), 99)  # All original game payloads and patches survive.
                live.update(url.removeprefix(rh.ORIGIN) for url in revision['installers'].values())
                live.add(revision['steam_artwork']['url'].removeprefix(rh.ORIGIN))
            else:
                live.remove('releases/2.62.8/swamp_rabbit_surfers-2.62.8-windows.zip')
            manifest = self.inv.payloads['stable-abi7.json']
            live.update(url.removeprefix(rh.ORIGIN) for url, _, _ in rh.referenced_urls(manifest))
            if not revision:
                self.assertEqual(len(live), 124 + sum(len(p.get('patches', [])) for p in manifest['platforms'].values()))
            version = manifest['version']
            edition = landing_page.MAC_EDITIONS.get(version)
            if edition:
                extra = f'installers/{edition}/swamp_rabbit_surfers-{version}-macos-universal.zip'
                live.add(extra)
                self.assertFalse(self.inv.artifacts[extra].declared)
                self.assertNotIn(extra, rh.local_files(self.inv))
        self.assertEqual(set(self.inv.artifacts), live)

    def test_github_limits_and_budget(self):
        for tag, files in self.inv.tags.items():
            self.assertLess(len(files), 1000, tag)
            for name, (size, _) in files.items():
                self.assertLess(size, 2 << 30, f'{tag}/{name}')
        local = rh.local_files(self.inv)
        self.assertLessEqual(sum(local.values()), 256 << 20)
        revision = self.installer_manifest()
        directory = (f"installers/{revision['version']}-{revision['installer_revision']}"
                     if revision else 'installers/2.38.0-steam1')
        for path in ('releases/2.62.8/manifest.json', 'releases/2.62.8/SHA256SUMS',
                     'releases/2.62.8/linux-from-2.62.7.patch.zip', f'{directory}/SHA256SUMS'):
            self.assertIn(path, local)
        self.assertTrue(all(size <= 16 << 20 for p, size in local.items() if p.rsplit('/', 1)[1] not in rh.METADATA))
        apk = (revision['installers']['android'].removeprefix(rh.ORIGIN) if revision else
               'releases/2.38.0/swamp_rabbit_surfers-2.38.0.apk')
        self.assertIn(apk, set(self.inv.artifacts) - set(local))


if __name__ == '__main__':
    unittest.main()
