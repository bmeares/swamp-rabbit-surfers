#!/usr/bin/env python3
"""Export the reviewed working tree; isolate userdata and stage Android from a fresh copy."""
from pathlib import Path
import argparse, hashlib, json, os, re, shutil, subprocess, tarfile, tempfile, zipfile
ROOT = Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--build',default='b17')
args=parser.parse_args()
assert re.fullmatch(r'b[0-9]+',args.build), 'Use a build label such as b17'
VERSION=re.search(r'config/version="([^"]+)"',(ROOT/'game/project.godot').read_text()).group(1)
OUT=ROOT/f'build/{args.build}-release'
QA=ROOT/f'build/{args.build}-qa'
QA.mkdir(parents=True,exist_ok=True)
STAGE=Path(f'/tmp/srs-{args.build}-android-stage')
for platform in ['linux','android','macos','windows']: (OUT/platform).mkdir(parents=True, exist_ok=True)
env = dict(os.environ, XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{args.build}-export-'), JAVA_HOME='/usr/lib/jvm/java-25-openjdk')
gd = Path(env['XDG_DATA_HOME'])/'godot';gd.mkdir()
(gd/'export_templates').symlink_to(Path.home()/'.local/share/godot/export_templates',target_is_directory=True)
def run(command, name, timeout=1800):
    print(name, flush=True)
    with (QA/name).open('w') as log: subprocess.run(command,cwd=ROOT,env=env,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=timeout)
# Recheck manifest against source before any platform export.
source_files=['game/project.godot','game/export_presets.cfg','game/update/updater.gd','game/update/public.pem']
provenance={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest() for name in source_files}
manifest=json.loads((ROOT/'game/data/bootstrap/manifest.json').read_text())
for name, digest in manifest['files'].items():
    path=ROOT/'game'/name.removeprefix('res://')
    assert (hashlib.md5(path.read_bytes()).hexdigest() if path.exists() else '-') == digest, name
run(['godot','--headless','--path','game','--import'],'release-import.log')
run(['godot','--headless','--path','game','--export-release','Linux',str(OUT/'linux/swamp_rabbit_surfers.x86_64')],'linux-export.log')
run(['godot','--headless','--path','game','--export-release','macOS',str(OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip')],'macos-export.log')
run(['godot','--headless','--path','game','--export-release','Windows',str(OUT/'windows/swamp_rabbit_surfers.exe')],'windows-export.log')
# b39: Windows is a full (exe + pck) download, not a small launcher: updater.gd's platform_id() has no
# windows entry and changing it would move the update ABI boundary. It cannot be run on this box.
pe=subprocess.run(['file','-b',str(OUT/'windows/swamp_rabbit_surfers.exe')],capture_output=True,text=True,check=True).stdout
assert 'PE32+' in pe and 'x86-64' in pe, pe
run(['python3','tools/check_pack_required.py','game',str(OUT/'windows/swamp_rabbit_surfers.pck')],'windows-required.log')
run(['python3','tools/check_pack_load.py',str(OUT/'windows/swamp_rabbit_surfers.pck')],'windows-pack-load.log')
(OUT/'windows/README.txt').write_text(f'Swamp Rabbit Surfers {VERSION} for Windows (64-bit)\r\nExtract the whole folder, then run swamp_rabbit_surfers.exe. Keep the .pck and .dll files next to the .exe.\r\nSix independent Story / Free Play slots. Saves live in %APPDATA%\\Godot\\app_userdata\\Swamp Rabbit Surfers.\r\nThis edition does not update itself: download new versions from https://bmeares.com/greenville/update/\r\nThe build is unsigned, so Windows SmartScreen may ask you to confirm (More info, Run anyway).\r\nWindows hardware validation is pending.\r\n')
win_zip=OUT/f'swamp_rabbit_surfers-{VERSION}-windows.zip'
with zipfile.ZipFile(win_zip,'w',zipfile.ZIP_DEFLATED,compresslevel=6) as z:
    for f in sorted((OUT/'windows').iterdir()):
        if f.is_file():z.write(f,'SwampRabbitSurfers/'+f.name)
with zipfile.ZipFile(win_zip) as z:assert z.testzip() is None and any(n.endswith('.exe') for n in z.namelist()) and any(n.endswith('.pck') for n in z.namelist())
run(['python3','assets-src/shrink/android_variant.py','--stage',str(STAGE),'--src',str(ROOT/'game')],'android-stage.log')
run(['godot','--headless','--path',str(STAGE),'--import'],'android-import.log')
props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
values=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
raw=OUT/'android/raw.apk';apk=OUT/f'android/swamp_rabbit_surfers-{VERSION}.apk'
run(['godot','--headless','--path',str(STAGE),'--export-release','Android',str(raw)],'android-export.log')
run(['python3','assets-src/shrink/repack_apk.py',str(raw),str(apk)],'android-signature.log')
run(['python3','tools/check_b9_assets.py',str(STAGE),str(apk)],'android-assets.log')
run(['python3','tools/check_pack_required.py','game',str(apk)],'android-required.log')
run(['python3','tools/check_pack_load.py',str(apk),'--android'],'android-pack-load.log')
run(['python3','tools/check_pack_required.py','game',str(OUT/'linux/swamp_rabbit_surfers.pck')],'linux-required.log')
run([str(OUT/'linux/swamp_rabbit_surfers.x86_64'),'--headless','--quit-after','3'],'linux-smoke.log',120)
for file in [raw,raw.with_suffix('.apk.idsig')]:file.unlink(missing_ok=True)
for name in ['launch.sh','launch-safe.sh']:shutil.copy2(ROOT/'tools/steamdeck'/name, OUT/'linux'/name)
(OUT/'linux/README.txt').write_text(f'Swamp Rabbit Surfers {VERSION}\nRun ./launch.sh. Steam Deck: ./launch.sh --deck-basic\nSix independent Story / Free Play slots; legacy saves are preserved.\nStart: pause. X: use. LB: mission map. D-pad right / L3: Actions.\nmacOS and Android hardware validation is pending; see the accompanying checkpoint.\n')
archive=OUT/f'swamp_rabbit_surfers-{VERSION}-linux.tar.gz'
with tarfile.open(archive,'w:gz') as tar:tar.add(OUT/'linux',arcname='SwampRabbitSurfers')
for archive_path in [apk,OUT/f'macos/swamp_rabbit_surfers-{VERSION}-macos.zip']:
    with zipfile.ZipFile(archive_path) as z:assert z.testzip() is None
for name,digest in provenance.items():assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==digest, 'Source changed during export: '+name
(OUT/'release-source.json').write_text(json.dumps(provenance,indent=2)+'\n')
files=[p for p in OUT.rglob('*') if p.is_file() and p.name!='SHA256SUMS']
(OUT/'SHA256SUMS').write_text(''.join(f'{hashlib.file_digest(p.open("rb"),"sha256").hexdigest()}  {p.relative_to(OUT)}\n' for p in sorted(files)))
print(args.build, VERSION, 'packages and checksums complete',flush=True)
