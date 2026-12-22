#!/usr/bin/env python3
"""Split a verified full release into immutable native launchers and platform content packs.
The cold-start pack contains autoload/class registry shims. On subsequent launches
GameUpdate mounts verified content before Godot resolves the remaining autoloads.
"""
from pathlib import Path
import argparse,hashlib,json,os,re,shutil,subprocess,tarfile,tempfile,zipfile
from check_engine import check_engine
check_engine()
from prepare_macos_template import prepare
prepare()
from steam_assets import stage as stage_steam, add_to_zip as zip_steam
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--build',required=True);a=p.parse_args()
assert re.fullmatch('b[0-9]+',a.build)
out=ROOT/f'build/{a.build}-release';qa=ROOT/f'build/{a.build}-qa';game=ROOT/'game'
version=re.search(r'config/version="([^"]+)"',(game/'project.godot').read_text())[1]
content=out/'content';content.mkdir(exist_ok=True)
assert not (out/'launcher-source.json').exists(),'Already split; rebuild full release first.'
shutil.copy2(out/'linux/swamp_rabbit_surfers.pck',content/'linux-content.pck')
mac=out/f'macos/swamp_rabbit_surfers-{version}-macos.zip';apk=out/f'android/swamp_rabbit_surfers-{version}.apk'
with zipfile.ZipFile(mac) as z:
 names=[n for n in z.namelist() if n.endswith('.pck')];assert len(names)==1
 with z.open(names[0]) as src,(content/'macos-content.pck').open('wb') as dst:shutil.copyfileobj(src,dst)
with zipfile.ZipFile(apk) as z,zipfile.ZipFile(content/'android-content.zip','w',zipfile.ZIP_DEFLATED,compresslevel=6) as dest:
 for n in z.namelist():
  if n.startswith('assets/') and not n.endswith('/'):dest.writestr(n[7:],z.read(n))
stage=Path(tempfile.mkdtemp(prefix=f'srs-{a.build}-launcher-'))
for folder in ['addons','launcher','update']:shutil.copytree(game/folder,stage/folder)
# First install shares the city panorama, type and navigation colours with the
# game. Package only this style's dependencies, independent of the city pack.
style=['ui/ui_fonts.gd','ui/icons.gd','ui/palette.gd']
style += [str(path.relative_to(game)) for path in sorted((game/'ui/fonts').rglob('*'))
          if path.is_file() and (path.suffix in ('.ttf','.txt') or path.name.endswith('.ttf.import'))]
for component in style:
 (stage/component).parent.mkdir(parents=True,exist_ok=True)
 shutil.copy2(game/component,stage/component)
# The launcher IS the installed app, so it needs every icon the presets name (ABI 2 copied only icon.png: Android
# fell back to Godot's default adaptive background and the Godot-logo monochrome icon).
for icon in sorted(set(re.findall(r'"res://(icon[^"]*\.png)"',(game/'export_presets.cfg').read_text()))|{'icon.png'}):
 for f in [icon,icon+'.import']:
  if (game/f).exists():shutil.copy2(game/f,stage/f)
settings=(game/'project.godot').read_text().replace('run/main_scene="res://main.tscn"','run/main_scene="res://launcher/main.tscn"')
# ABI 3: the launcher keeps the boot splash (ABI 2 blanked it), so the first frame is the game's own still.
splash=re.search(r'boot_splash/image="res://([^"]*)"',settings)
if splash and (game/splash[1]).exists():
 for f in [splash[1],splash[1]+'.import']:(stage/f).parent.mkdir(parents=True,exist_ok=True);shutil.copy2(game/f,stage/f)
else:settings=re.sub(r'boot_splash/image="[^"]*"','boot_splash/image=""',settings)
settings+='\n[launcher]\n\ndownload_only=true\n'
(stage/'project.godot').write_text(settings)
shutil.copy2(game/'export_presets.cfg',stage/'export_presets.cfg')
for path in re.findall(r'="\*res://([^"]+)"',settings.split('[autoload]',1)[1].split('\n[',1)[0]):
 if path=='update/updater.gd':continue
 f=stage/path;f.parent.mkdir(parents=True,exist_ok=True);f.write_text('extends Node\n')
for source in game.rglob('*.gd'):
 if 'addons' in source.parts:continue
 text=source.read_text();c=re.search(r'^class_name (\w+)',text,re.M)
 if not c:continue
 base=re.search(r'^extends (\w+)',text,re.M)
 f=stage/source.relative_to(game);f.parent.mkdir(parents=True,exist_ok=True)
 parent_type=base[1] if base else 'RefCounted'
 f.write_text(f'extends {parent_type}\nclass_name {c[1]}\n')
env=dict(os.environ,XDG_DATA_HOME=tempfile.mkdtemp(prefix=f'srs-{a.build}-launcher-export-'),JAVA_HOME='/usr/lib/jvm/java-25-openjdk')
gd=Path(env['XDG_DATA_HOME'])/'godot';gd.mkdir();(gd/'export_templates').symlink_to(Path(os.environ.get('XDG_DATA_HOME', Path.home()/'.local/share'))/'godot/export_templates')
props=Path.home()/'projects/trail-counter/app-native/keystore.properties'
v=dict(line.split('=',1) for line in props.read_text().splitlines() if '=' in line and not line.startswith('#'))
env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(props.parent/'sra-upload.keystore'),GODOT_ANDROID_KEYSTORE_RELEASE_USER=v['KEY_ALIAS'],GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=v['STORE_PASSWORD'])
def run(cmd,label):
 print(label,flush=True)
 with (qa/label).open('w') as log:subprocess.run(cmd,env=env,cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=900)
run(['godot','--headless','--path',str(stage),'--import'],'launcher-import.log')
for platform,target in [('Linux',out/'linux/swamp_rabbit_surfers.x86_64'),('macOS',mac),('Android',out/'android/launcher-raw.apk')]:
 run(['godot','--headless','--path',str(stage),'--export-release',platform,str(target)],'launcher-'+platform+'.log')
run(['python','assets-src/shrink/repack_apk.py',str(out/'android/launcher-raw.apk'),str(apk)],'launcher-signature.log')
(out/'android/launcher-raw.apk').unlink()
(out/'android/launcher-raw.apk.idsig').unlink(missing_ok=True)
stage_steam(out/'linux')
zip_steam(mac)
run(['python3','tools/check_macos_export.py',str(mac)],'launcher-macOS-verify.log')
with tarfile.open(out/f'swamp_rabbit_surfers-{version}-linux.tar.gz','w:gz') as z:z.add(out/'linux',arcname='SwampRabbitSurfers')
for f in [mac,apk]:
 with zipfile.ZipFile(f) as z:assert z.testzip() is None
sources=['game/launcher/main.gd','game/launcher/main.tscn','game/launcher/first_ride.gd','tools/build_small_launchers.py']+['game/'+path for path in style if not path.endswith('.import')]
(out/'launcher-source.json').write_text(json.dumps({n:hashlib.sha256((ROOT/n).read_bytes()).hexdigest() for n in sources},indent=2)+'\n')
files=sorted(p for p in out.rglob('*') if p.is_file() and p.name!='SHA256SUMS')
(out/'SHA256SUMS').write_text(''.join(f'{hashlib.file_digest(p.open("rb"),"sha256").hexdigest()}  {p.relative_to(out)}\n' for p in files))
print('SMALL_LAUNCHERS PASS',json.dumps({'stage':str(stage),'apk_bytes':apk.stat().st_size,'linux_bootstrap_bytes':(out/'linux/swamp_rabbit_surfers.pck').stat().st_size}),flush=True)
