#!/usr/bin/env python3
"""Package the Deck-tested Linux export and export signed Android and macOS b11."""
from pathlib import Path
import concurrent.futures, hashlib, json, os, shutil, subprocess, sys, tarfile, zipfile
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/b11-release'
QA = ROOT / 'build/b11-qa'
controller = json.loads((QA / 'deck-controller.json').read_text())
assert controller['okay'] and controller['checks'] >= 25, 'Finish Deck controller testing first'
with (OUT / 'linux/swamp_rabbit_surfers.pck').open('rb') as tested_pack:
    assert hashlib.file_digest(tested_pack, 'sha256').hexdigest() == controller['pck_sha256'], 'Linux PCK changed after Deck testing'
env = dict(os.environ, XDG_CONFIG_HOME='/tmp/srs-b11-config', XDG_CACHE_HOME='/tmp/srs-b11-cache')
settings_source = Path('/tmp/srs-b10-config/godot/editor_settings-4.7.tres')
if not settings_source.exists(): settings_source = Path.home() / '.config/godot/editor_settings-4.7.tres'
settings_dest = Path(env['XDG_CONFIG_HOME']) / 'godot/editor_settings-4.7.tres'
settings_dest.parent.mkdir(parents=True, exist_ok=True)
shutil.copy2(settings_source, settings_dest)
def run(args, log, cwd=ROOT):
    with (QA / log).open('w') as f:
        subprocess.run(args, cwd=cwd, env=env, stdout=f, stderr=subprocess.STDOUT, check=True, timeout=600)
run(['python3', 'tools/refresh_b7_android_stage.py'], 'android-refresh.log')
stage = Path('/tmp/srs-b5-android-stage')
props = Path.home() / 'projects/trail-counter/app-native/keystore.properties'
values = dict(line.split('=', 1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent / 'sra-upload.keystore'), GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'], GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
for platform in ['android', 'macos', 'steamdeck']:
    (OUT / platform).mkdir(parents=True, exist_ok=True)
def android():
    run(['godot', '--headless', '--path', str(stage), '--import'], 'android-import.log')
    raw = OUT / 'android/swamp_rabbit_surfers_b11-raw.apk'
    final = OUT / 'android/swamp_rabbit_surfers_b11.apk'
    run(['godot', '--headless', '--path', str(stage), '--export-release', 'Android', str(raw)], 'android-export.log')
    run(['python3', 'assets-src/shrink/repack_apk.py', str(raw), str(final)], 'android-signature.log')
    run(['python3', 'tools/check_b9_assets.py', str(stage), str(final)], 'android-assets.log')
    run(['python3', 'tools/check_pack_required.py', 'game', str(final)], 'android-required.log')
    run(['python3', 'tools/check_pack_load.py', str(final), '--android'], 'android-pack-load.log')
    raw.unlink()
    raw.with_suffix(raw.suffix + '.idsig').unlink(missing_ok=True)
def macos():
    archive_path = OUT / 'macos/swamp_rabbit_surfers_b11-macos.zip'
    run(['godot', '--headless', '--path', 'game', '--export-release', 'macOS', str(archive_path)], 'macos-export.log')
    with zipfile.ZipFile(archive_path) as archive:
        assert archive.testzip() is None
        pack_name = next(name for name in archive.namelist() if name.endswith('.pck'))
        pack = QA / 'macos-shipping.pck'
        pack.write_bytes(archive.read(pack_name))
    run(['python3', 'tools/check_b9_assets.py', 'game', str(pack)], 'macos-assets.log')
    run(['python3', 'tools/check_pack_required.py', 'game', str(pack)], 'macos-required.log')
    run(['python3', 'tools/check_pack_load.py', str(pack)], 'macos-pack-load.log')
    pack.unlink()
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    futures = [pool.submit(android)]
    mac_verified = '--resume' in sys.argv and (QA / 'macos-pack-load.log').exists() and 'PACK_LOAD PASS' in (QA / 'macos-pack-load.log').read_text() and (OUT / 'macos/swamp_rabbit_surfers_b11-macos.zip').exists()
    if not mac_verified: futures.append(pool.submit(macos))
    for future in futures: future.result()
run(['python3', 'tools/check_b9_assets.py', 'game', str(OUT / 'linux/swamp_rabbit_surfers.pck')], 'linux-assets.log')
run(['python3', 'tools/check_pack_required.py', 'game', str(OUT / 'linux/swamp_rabbit_surfers.pck')], 'linux-required.log')
run(['python3', 'tools/check_pack_load.py', str(OUT / 'linux/swamp_rabbit_surfers.pck')], 'linux-pack-load.log')
native = ['swamp_rabbit_surfers.x86_64', 'swamp_rabbit_surfers.pck', 'libterrain.linux.release.x86_64.so']
linux_archive = OUT / 'linux/swamp_rabbit_surfers_b11-linux-x86_64.tar.gz'
with tarfile.open(linux_archive, 'w:gz') as archive:
    for name in native: archive.add(OUT / 'linux' / name, arcname=name)
staging = OUT / 'steamdeck/SwampRabbitSurfers-b11'
staging.mkdir(exist_ok=True)
for name in native: shutil.copy2(OUT / 'linux' / name, staging / name)
for name in ['launch.sh', 'launch-safe.sh']: shutil.copy2(ROOT / 'tools/steamdeck' / name, staging / name)
shutil.copy2(ROOT / 'game/icon.png', staging / 'icon.png')
(staging / 'README.txt').write_text('''Swamp Rabbit Surfers build 11 (2.0.5), native Linux x86-64

Extract all files together. Add launch.sh to Steam as a Non-Steam Game.
Use a Gamepad Steam Input layout. Native Linux; no Proton required.
The first normal b11 Deck launch selects optimized Ultra. Later saved quality choices are respected.
1280x800, native UI, FSR 600p with Auto resolution, 60 FPS cap.
Deck Ultra retains detailed assets, SSAO, SSR, volumetric fog and DOF, uses sky indirect lighting and shorter shadows.
Measured daytime city route: b10.1 Ultra 11.4 FPS; b11 32-34 FPS. This does not establish sustained 60 FPS.

Left stick move; right stick look; A jump; X use; L3 sprint; Y tap/hold vehicle picker.
Start pause/resume; A select; B back. Back/View opens the map; right stick pans; LB/RB zoom.
D-pad up quests, down taxi, left Three Parks Loop. R3 Photo Mode; B exits.
B descends with jetpack/dives in water/deploys paraglider while falling. RB hammock.
Photo: LB/RB zoom, Y grid, D-pad grade/frame, RT postcard.
Keyboard and touch controls are also supported.

launch-safe.sh uses Mobile/Low for diagnosis and preserves saves.
Logs: ~/.local/state/swamp-rabbit-surfers/deck-*.log.
Linux executable, PCK and Terrain3D library are identical to the b11 Linux package.
''')
def digest(p):
    with p.open('rb') as f: return hashlib.file_digest(f, 'sha256').hexdigest()
(staging / 'SHA256SUMS').write_text(''.join(digest(p) + '  ' + p.name + '\n' for p in sorted(staging.iterdir()) if p.is_file() and p.name != "SHA256SUMS"))
deck_archive = OUT / 'steamdeck/swamp_rabbit_surfers_b11-steamdeck-x86_64.tar.gz'
with tarfile.open(deck_archive, 'w:gz') as archive: archive.add(staging, arcname=staging.name)
files = [OUT / 'android/swamp_rabbit_surfers_b11.apk', OUT / 'macos/swamp_rabbit_surfers_b11-macos.zip', linux_archive, deck_archive]
(OUT / 'SHA256SUMS').write_text(''.join(digest(p) + '  ' + str(p.relative_to(OUT)) + '\n' for p in files))
print('B11_RELEASE PASS Android signed, macOS packaged, Linux/Deck share tested native files; dependency checks passed.')
