#!/usr/bin/env python3
"""Export the reviewed working tree; isolate userdata and stage Android from a fresh copy."""
from pathlib import Path
import argparse, concurrent.futures, hashlib, json, os, re, shutil, subprocess, tarfile, tempfile, zipfile
from check_engine import check_engine
check_engine()
from prepare_macos_template import prepare
prepare()
from steam_assets import stage as stage_steam, add_to_zip as zip_steam
from compact_release_data import check_desktop_pack, stage_desktop, stage_linux_seed
ROOT = Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--build',default='b17')
args=parser.parse_args()
assert re.fullmatch(r'b[0-9]+',args.build), 'Use a build label such as b17'
VERSION=re.search(r'config/version="([^"]+)"',(ROOT/'game/project.godot').read_text()).group(1)
OUT=ROOT/f'build/{args.build}-release'
if (OUT/'launcher-source.json').exists() or (OUT/'content').exists():
    raise SystemExit('This release has already been split into launchers and content. Use a fresh build label or remove its generated split output before rebuilding; retaining it could publish stale game content.')
QA=ROOT/f'build/{args.build}-qa'
QA.mkdir(parents=True,exist_ok=True)
STAGE=Path(os.environ.get('SRS_ANDROID_STAGE', f'/tmp/srs-{args.build}-android-stage'))
for platform in ['linux','android','macos','windows']: (OUT/platform).mkdir(parents=True, exist_ok=True)
env = dict(os.environ, XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{args.build}-export-'), JAVA_HOME='/usr/lib/jvm/java-25-openjdk')
gd = Path(env['XDG_DATA_HOME'])/'godot';gd.mkdir()
(gd/'export_templates').symlink_to(Path(os.environ.get('XDG_DATA_HOME', Path.home()/'.local/share'))/'godot/export_templates',target_is_directory=True)
def run(command, name, timeout=1800, env=env):
    print(name, flush=True)
    with (QA/name).open('w') as log: subprocess.run(command,cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=timeout)
# Recheck manifest against source before any platform export.
run(['python3','tools/refresh_launch_cache_version.py','--write'],'launch-cache-version.log')
source_files=['game/project.godot','game/export_presets.cfg','game/update/updater.gd','game/update/public.pem']
provenance={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest() for name in source_files}
manifest=json.loads((ROOT/'game/data/bootstrap/manifest.json').read_text())
for name, digest in manifest['files'].items():
    path=ROOT/'game'/name.removeprefix('res://')
    assert (hashlib.md5(path.read_bytes()).hexdigest() if path.exists() else '-') == digest, name
run(['godot','--headless','--path','game','--script','../tools/bake_prepared_city.gd','--','--check'],'prepared-city.log')
run(['godot','--headless','--path','game','--script','../tools/bake_downtown_far.gd','--','--check'],'downtown-far.log')
run(['python3','-B','tools/dedupe_textures.py','--check'],'shared-textures.log')  # a redrawn atlas must not dress the other buildings that shared it
run(['godot','--headless','--path','game','--import'],'release-import.log')
run(['python3','tools/configure_texture_streaming.py','--write'],'texture-streaming.log')
run(['godot','--headless','--path','game','--import'],'streaming-import.log')
# Android exports from its own staged project dir (STAGE) with its own user dir, in a worker thread, while the desktop
# presets share a second isolated copy with compact city tiles and JSON. Neither stage rewrites the original bakes.
android_env=dict(env, XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{args.build}-android-'))
(Path(android_env['XDG_DATA_HOME'])/'godot').mkdir()
(Path(android_env['XDG_DATA_HOME'])/'godot/export_templates').symlink_to(Path(os.environ.get('XDG_DATA_HOME', Path.home()/'.local/share'))/'godot/export_templates',target_is_directory=True)
if STAGE.exists():shutil.rmtree(STAGE)
subprocess.run(['cp','-a',str(ROOT/'game'),str(STAGE)],check=True)
raw=OUT/'android/raw.apk';apk=OUT/f'android/swamp_rabbit_surfers-{VERSION}.apk'
def android():
    e=android_env
    run(['python3','assets-src/shrink/android_variant.py','--stage',str(STAGE),'--src',str(ROOT/'game'),'--no-copy'],'android-stage.log',env=e)
    run(['godot','--headless','--path',str(STAGE),'--import'],'android-import.log',env=e)
    props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
    values=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
    # The keystore variables go into the Android env copy only.
    e.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
    run(['godot','--headless','--path',str(STAGE),'--export-release','Android',str(raw)],'android-export.log',env=e)
    run(['python3','assets-src/shrink/repack_apk.py',str(raw),str(apk)],'android-signature.log',env=e)
    run(['python3','tools/check_b9_assets.py',str(STAGE),str(apk)],'android-assets.log',env=e)
    run(['python3','tools/check_b9_art_pack.py',str(STAGE),str(apk)],'android-art.log',env=e)
    run(['python3','tools/check_pack_required.py','game',str(apk)],'android-required.log',env=e)
    run(['python3','tools/check_pack_load.py',str(apk),'--android'],'android-pack-load.log',env=e)
pool=concurrent.futures.ThreadPoolExecutor(max_workers=1)
android_job=pool.submit(android)
desktop_tmp=tempfile.TemporaryDirectory(prefix=f'srs-{args.build}-desktop-')
desktop=Path(desktop_tmp.name)/'game'
try:
    stage_desktop(ROOT/'game',desktop)
    run(['godot','--headless','--path',str(desktop),'--export-release','Linux',str(OUT/'linux/swamp_rabbit_surfers.x86_64')],'linux-export.log')
    run(['godot','--headless','--path',str(desktop),'--export-release','macOS',str(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip')],'macos-export.log')
    run(['godot','--headless','--path',str(desktop),'--export-release','Windows',str(OUT/'windows/swamp_rabbit_surfers.exe')],'windows-export.log')
    for platform in ('linux','windows'):
        check_desktop_pack(desktop, OUT/platform/'swamp_rabbit_surfers.pck')
    with zipfile.ZipFile(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip') as mac:
        mac_pack, = (name for name in mac.namelist() if name.endswith('.pck'))
        check_desktop_pack(desktop, Path(mac.extract(mac_pack,desktop_tmp.name)))
    run(['python3','tools/check_b9_art_pack.py',str(desktop),str(OUT/'linux/swamp_rabbit_surfers.pck')],'linux-art.log')
    # An interrupted export can leave a large temporary pack beside the final
    # one. Never carry that partial pack into a resumed Windows release zip.
    for temporary in (OUT/'windows').glob('swamp_rabbit_surfers.pck-*'): temporary.unlink()
    # b39: Windows is a full (exe + pck) download, not a small launcher: updater.gd's platform_id() has no
    # windows entry and changing it would move the update ABI boundary. It cannot be run on this box.
    pe=subprocess.run(['file','-b',str(OUT/'windows/swamp_rabbit_surfers.exe')],capture_output=True,text=True,check=True).stdout
    assert 'PE32+' in pe and 'x86-64' in pe, pe
    run(['python3','tools/check_pack_required.py','game',str(OUT/'windows/swamp_rabbit_surfers.pck'),'Windows'],'windows-required.log')
    run(['python3','tools/check_pack_load.py',str(OUT/'windows/swamp_rabbit_surfers.pck')],'windows-pack-load.log')
    (OUT/'windows/README.txt').write_text(f'Swamp Rabbit Surfers {VERSION} for Windows (64-bit)\r\nExtract the whole folder, then run swamp_rabbit_surfers.exe. Keep the .pck and .dll files next to the .exe.\r\nSix independent Story / Free Play slots. Saves live in %APPDATA%\\Godot\\app_userdata\\Swamp Rabbit Surfers.\r\nThis edition does not update itself: download new versions from https://swamprabbitsurfers.com/update/\r\nThe build is unsigned, so Windows SmartScreen may ask you to confirm (More info, Run anyway).\r\nWindows hardware validation is pending.\r\n')
    stage_steam(OUT/'windows')
    zip_steam(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip')
    run(['python3','tools/check_macos_export.py',str(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip')],'macos-release-engine.log')
    win_zip=OUT/f'swamp_rabbit_surfers-{VERSION}-windows.zip'
    with zipfile.ZipFile(win_zip,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for f in sorted((OUT/'windows').rglob('*')):
            if f.is_file():z.write(f,'SwampRabbitSurfers/'+f.relative_to(OUT/'windows').as_posix())
    with zipfile.ZipFile(win_zip) as z:assert z.testzip() is None and any(n.endswith('.exe') for n in z.namelist()) and any(n.endswith('.pck') for n in z.namelist())
    run(['python3','tools/check_pack_required.py','game',str(OUT/'linux/swamp_rabbit_surfers.pck')],'linux-required.log')
    run([str(OUT/'linux/swamp_rabbit_surfers.x86_64'),'--headless','--quit-after','3'],'linux-smoke.log',120)
finally:
    # Always join the Android worker: a desktop failure waits for it (no orphaned export), and an Android failure
    # (CalledProcessError) is re-raised here, before packaging. If both fail, the desktop error propagates.
    pool.shutdown(wait=True)
    desktop_tmp.cleanup()
android_job.result()
for file in [raw,raw.with_suffix('.apk.idsig')]:file.unlink(missing_ok=True)
for name in ['launch.sh','launch-safe.sh']:shutil.copy2(ROOT/'tools/steamdeck'/name, OUT/'linux'/name)
(OUT/'linux/README.txt').write_text(f'Swamp Rabbit Surfers {VERSION}\nRun ./launch.sh. Steam Deck: ./launch.sh --deck-basic\nSix independent Story / Free Play slots; legacy saves are preserved.\nStart: pause. X: use. LB: mission map. D-pad right / L3: Actions.\nSee the accompanying release checkpoint for platform validation details.\n')
stage_steam(OUT/'linux')
stage_linux_seed(OUT/'linux')
archive=OUT/f'swamp_rabbit_surfers-{VERSION}-linux.tar.gz'
with tarfile.open(archive,'w:gz') as tar:tar.add(OUT/'linux',arcname='SwampRabbitSurfers')
for archive_path in [apk,OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip']:
    with zipfile.ZipFile(archive_path) as z:assert z.testzip() is None
for name,digest in provenance.items():assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest, 'Source changed during export: '+name
(OUT/'release-source.json').write_text(json.dumps(provenance,indent=2)+'\n')
files=[p for p in OUT.rglob('*') if p.is_file() and p.name!='SHA256SUMS']
(OUT/'SHA256SUMS').write_text(''.join(f'{hashlib.file_digest(p.open("rb"),"sha256").hexdigest()}  {p.relative_to(OUT)}\n' for p in sorted(files)))
print(args.build, VERSION, 'packages and checksums complete',flush=True)
