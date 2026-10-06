#!/usr/bin/env python3
"""Export the reviewed b10 working tree. Signing credentials stay in the child environment."""
from pathlib import Path
import os, subprocess, concurrent.futures, re, tarfile, hashlib, zipfile
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'build/b10-release'; QA=ROOT/'build/b10-qa'
env=dict(os.environ, XDG_CONFIG_HOME='/tmp/srs-b10-config', XDG_CACHE_HOME='/tmp/srs-b10-cache')
def run(args, log, cwd=ROOT):
 with (QA/log).open('w') as f:
  subprocess.run(args,cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=360)
run(['godot','--headless','--path','game','--import'],'release-import.log')
run(['python3','tools/refresh_b7_android_stage.py'],'android-refresh.log')
stage=Path('/tmp/srs-b5-android-stage')
# Only newly refreshed artwork needs revised phone imports; keep existing audio/mesh caps.
for source in (ROOT/'game/ui/loading').glob('b9_*.png.import'):
 dest=stage/'ui/loading'/source.name
 if dest.exists():dest.unlink()
 text=source.read_text()
 text=re.sub(r'^compress/mode=.*$', 'compress/mode=1',text,flags=re.M)
 text=re.sub(r'^compress/lossy_quality=.*$', 'compress/lossy_quality=0.8',text,flags=re.M)
 text=re.sub(r'^process/size_limit=.*$', 'process/size_limit=1280',text,flags=re.M)
 text=re.sub(r'^mipmaps/generate=.*$', 'mipmaps/generate=false',text,flags=re.M)
 dest.write_text(text)
props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
values=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=values['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=values['STORE_PASSWORD'])
for platform in ['android','linux','macos']:(OUT/platform).mkdir(parents=True,exist_ok=True)
def android():
 run(['godot','--headless','--path',str(stage),'--import'],'android-final-import.log')
 raw=OUT/'android/swamp_rabbit_surfers_b10-raw.apk'
 final=OUT/'android/swamp_rabbit_surfers_b10.apk'
 run(['godot','--headless','--path',str(stage),'--export-release','Android',str(raw)],'android-export.log')
 run(['python3','assets-src/shrink/repack_apk.py',str(raw),str(final)],'android-signature.log')
 run(['python3','tools/check_b9_assets.py',str(stage),str(final)],'android-assets.log')
 run(['python3','tools/check_pack_required.py','game',str(final)],'android-required.log')
 run(['python3','tools/check_pack_load.py',str(final),'--android'],'android-pack-load.log')
 raw.unlink()
 raw.with_suffix(raw.suffix+'.idsig').unlink(missing_ok=True)
def desktop():
 exe=OUT/'linux/swamp_rabbit_surfers.x86_64'
 run(['godot','--headless','--path','game','--export-release','Linux',str(exe)],'linux-export.log')
 run(['python3','tools/check_b9_assets.py','game',str(exe.with_suffix('.pck'))],'linux-assets.log')
 run(['python3','tools/check_pack_required.py','game',str(exe.with_suffix('.pck'))],'linux-required.log')
 run(['python3','tools/check_pack_load.py',str(exe.with_suffix('.pck'))],'linux-pack-load.log')
 with tarfile.open(OUT/'linux/swamp_rabbit_surfers_b10-linux-x86_64.tar.gz','w:gz') as archive:
  for name in ['swamp_rabbit_surfers.x86_64','swamp_rabbit_surfers.pck','libterrain.linux.release.x86_64.so']:archive.add(OUT/'linux'/name,arcname=name)
 run(['godot','--headless','--path','game','--export-release','macOS',str(OUT/'macos/swamp_rabbit_surfers.zip')],'macos-export.log')
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
 results=[pool.submit(android),pool.submit(desktop)]
 for result in results:result.result()
with zipfile.ZipFile(OUT/'macos/swamp_rabbit_surfers.zip') as archive:
 assert archive.testzip() is None
 pack_name=next(name for name in archive.namelist() if name.endswith('.pck'))
 mac_pack=QA/'macos-shipping.pck'
 mac_pack.write_bytes(archive.read(pack_name))
 run(['python3','tools/check_b9_assets.py','game',str(mac_pack)],'macos-assets.log')
 run(['python3','tools/check_pack_required.py','game',str(mac_pack)],'macos-required.log')
 run(['python3','tools/check_pack_load.py',str(mac_pack)],'macos-pack-load.log')
 mac_pack.unlink()
with tarfile.open(OUT/'linux/swamp_rabbit_surfers_b10-linux-x86_64.tar.gz') as archive:
 for member in archive.getmembers():
  assert hashlib.sha256(archive.extractfile(member).read()).digest()==hashlib.sha256((OUT/'linux'/member.name).read_bytes()).digest()
files=['android/swamp_rabbit_surfers_b10.apk','linux/swamp_rabbit_surfers_b10-linux-x86_64.tar.gz','macos/swamp_rabbit_surfers.zip']
(OUT/'SHA256SUMS').write_text(''.join(hashlib.sha256((OUT/name).read_bytes()).hexdigest()+'  '+name+'\n' for name in files))
# Pruning runs after the mounted-package checks outside this exporter.
print('b10 native packages exported and required inventories verified.')
