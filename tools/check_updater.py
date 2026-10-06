#!/usr/bin/env python3
"""Isolated release-binary tests of signed downloads, mounting and boot recovery.
No production save data, signing key, manifest or nginx files are changed.
"""
from build_content_patch import build as build_patch
import base64,hashlib,http.server,json,os,shutil,subprocess,tempfile,threading,zipfile,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
releases=sorted((ROOT/'build').glob('b*-release/linux/swamp_rabbit_surfers.x86_64'), key=lambda p: int(p.parents[1].name.split('-')[0][1:]))
assert releases, 'Build a Linux release before running the updater fixture.'
BINARY=releases[-1]
assert BINARY.exists()
with tempfile.TemporaryDirectory(prefix='srs-update-test-') as directory:
 root=Path(directory); project=root/'project';project.mkdir();(project/'update').mkdir()
 slow=threading.Event()
 class Handler(http.server.SimpleHTTPRequestHandler):
  def __init__(self,*a,**kw):super().__init__(*a,directory=str(root/'www'),**kw)
  def do_GET(self):
   if slow.is_set():time.sleep(1)
   try:super().do_GET()
   except (BrokenPipeError,ConnectionResetError):pass
  def log_message(self,*args):pass
 server=http.server.ThreadingHTTPServer(('127.0.0.1',0),Handler)
 threading.Thread(target=server.serve_forever,daemon=True).start()
 base=f'http://127.0.0.1:{server.server_port}/'
 key=root/'private.pem'
 subprocess.run(['openssl','genpkey','-algorithm','RSA','-pkeyopt','rsa_keygen_bits:2048','-out',str(key)],check=True,capture_output=True)
 subprocess.run(['openssl','pkey','-in',str(key),'-pubout','-out',str(project/'update/public.pem')],check=True,capture_output=True)
 source=(ROOT/'game/update/updater.gd').read_text().replace('https://bmeares.com/greenville/update/',base)
 source=source.replace('request.timeout = 8', 'request.timeout = 0.2 if \"--slow-check\" in OS.get_cmdline_user_args() else 8')
 (project/'update/updater.gd').write_text(source)
 shutil.copy2(ROOT/'game/update/patcher.gd',project/'update/patcher.gd')
 (project/'project.godot').write_text('[application]\nconfig/name="Updater isolated test"\nconfig/version="2.3.0"\nrun/main_scene="res://main.tscn"\n[autoload]\nGameUpdate="*res://update/updater.gd"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 (project/'export_presets.cfg').write_text('[preset.0]\nname="Linux"\nplatform="Linux"\nrunnable=true\nexport_filter="all_resources"\ninclude_filter="*.pem,*.txt"\n[preset.0.options]\nbinary_format/architecture="x86_64"\n')
 (project/'bulk.txt').write_bytes(os.urandom(200000))
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = "bundled"\n')
 (project/'main.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://main.gd" id="1"]\n[node name="Probe" type="Node"]\nscript=ExtResource("1")\n')
 (project/'main.gd').write_text('''extends Node
const MARKER = preload("res://marker.gd")
func _ready():
 var args = OS.get_cmdline_user_args()
 var u = get_node("/root/GameUpdate")
 print("BOOT ",u.running," ",MARKER.VALUE," NOTICE ",u.notice)
 if "--unhealthy" in args:
  get_tree().quit()
  return
 var patcher = load("res://update/patcher.gd").new()
 u.add_child(patcher)
 u.mark_healthy()
 if "--slow-check" in args:
  Engine.max_fps = 120
  u.check_now()
  var frames = 0
  while u.checking:
   frames += 1
   await get_tree().process_frame
  if frames < 5 or not u.status.contains("unavailable"):
   print("FAIL blocking timeout ",frames," ",u.status); get_tree().quit(1); return
  print("NONBLOCKING_TIMEOUT frames=",frames)
  get_tree().quit(); return
 if "--download" in args or "--tampered" in args or "--cancel" in args or "--bad-hash" in args or "--incompatible" in args:
  u.check_now()
  while u.checking: await get_tree().process_frame
  if "--incompatible" in args:
   if not (u.manifest.is_empty() and u.status.contains("newer app")):
    print("FAIL compatibility ",u.status); get_tree().quit(1); return
   print("REJECTED_ABI")
  elif "--tampered" in args:
   if not (u.manifest.is_empty() and u.status.contains("signature")):
    print("FAIL signature ",u.status); get_tree().quit(1); return
   print("REJECTED_SIGNATURE")
  else:
   if u.manifest.is_empty():
    print("FAIL manifest ",u.status); get_tree().quit(1); return
   if "--patch" in args:
    if patcher.candidate().is_empty():
     print("FAIL no patch candidate");get_tree().quit(1);return
    print("PATCH_SELECTED")
    patcher.download()
   else: u.download()
   if "--cancel" in args:
    u.cancel_download()
    if FileAccess.file_exists(u.ACTIVE):
     print("FAIL cancel"); get_tree().quit(1); return
    print("CANCELED")
   else:
    while u.checking: await get_tree().process_frame
    if "--bad-hash" in args:
     if u.ready_to_restart or FileAccess.file_exists(u.ACTIVE):
      print("FAIL hash activation"); get_tree().quit(1); return
     print("REJECTED_HASH")
     get_tree().quit(); return
    if not u.ready_to_restart:
     print("FAIL download ",u.status); get_tree().quit(1); return
    print("DOWNLOADED")
 if "--restore" in args: u.restore_bundled()
 get_tree().quit()
''')
 def run(cmd):
  result=subprocess.run(cmd,text=True,capture_output=True,timeout=90,env=dict(os.environ,XDG_DATA_HOME=str(root/'userdata')))
  assert result.returncode==0,(result.stdout,result.stderr)
  assert 'SCRIPT ERROR' not in result.stderr,result.stderr
  return result.stdout
 def export(target):return run(['godot','--headless','--path',str(project),'--export-pack','Linux',str(target)])
 run(['godot','--headless','--path',str(project),'--import'])
 bundled=root/'probe.pck';export(bundled)
 executable=root/'probe.x86_64';shutil.copy2(BINARY,executable)
 www=root/'www';(www/'releases/test').mkdir(parents=True)
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = "updated"\n')
 run(['godot','--headless','--path',str(project),'--import'])
 pack=www/'releases/test/content.pck';export(pack)
 payload={'schema':1,'abi':2,'engine':'4.7.2-stable (official)','version':'2.3.1','platforms':{'linux':{'url':base+'releases/test/content.pck','bytes':pack.stat().st_size,'sha256':hashlib.sha256(pack.read_bytes()).hexdigest()}},'notes':'Fixture'}
 raw=json.dumps(payload)
 signature=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
 manifest=json.dumps({'payload':raw,'signature':base64.b64encode(signature).decode()})
 (www/'stable.json').write_text(manifest)
 def launch(*args):
  out=run([str(executable),'--headless','--',*args]);print(out.strip(),flush=True);return out
 assert '2.3.0 bundled' in launch('--cancel')
 assert 'DOWNLOADED' in launch('--download')
 assert '2.3.1 updated' in launch()
 assert '2.3.1 updated' in launch('--unhealthy')
 assert '2.3.0 bundled' in launch()
 (www/'stable.json').write_text(manifest.replace('2.3.1','2.3.2'))
 assert 'REJECTED_SIGNATURE' in launch('--tampered')
 (www/'stable.json').write_text(manifest)
 assert 'DOWNLOADED' in launch('--download')
 updates=root/'userdata/godot/app_userdata/Updater isolated test/updates2'
 for p in updates.glob('*.pck'):p.write_bytes(b'corrupt')
 assert '2.3.0 bundled' in launch()
 assert 'DOWNLOADED' in launch('--download')
 assert '2.3.1 updated' in launch('--restore')
 assert '2.3.0 bundled' in launch()
 def publish(data):
  raw=json.dumps(data)
  sig=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
  (www/'stable.json').write_text(json.dumps({'payload':raw,'signature':base64.b64encode(sig).decode()}))
 payload['abi']=999;publish(payload)
 assert 'REJECTED_ABI' in launch('--incompatible')
 payload['abi']=2;payload['platforms']['linux']['sha256']='0'*64;publish(payload)
 assert 'REJECTED_HASH' in launch('--bad-hash')
 pack=www/'releases/test/content.zip';export(pack)
 payload['platforms']['linux']={'url':base+'releases/test/content.zip','bytes':pack.stat().st_size,'sha256':hashlib.sha256(pack.read_bytes()).hexdigest()}
 publish(payload)
 assert 'DOWNLOADED' in launch('--download')
 assert '2.3.1 updated' in launch()
 # Exercise patch transport through real HTTP and native atomic activation.
 old_pack=pack
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = "patched"\n')
 run(['godot','--headless','--path',str(project),'--import'])
 pack=www/'releases/test/next.zip';export(pack)
 patch=www/'releases/test/next.patch.zip';description=build_patch(old_pack,pack,patch)
 description['url']=base+'releases/test/next.patch.zip'
 # Small fixture ZIPs can have a recipe larger than their target. Add unchanged
 # realistic bulk before the patch scenario instead of bypassing size checks.
 if description['bytes'] < pack.stat().st_size:
  payload['version']='2.3.2'
  payload['platforms']['linux']={'url':base+'releases/test/next.zip','bytes':pack.stat().st_size,'sha256':hashlib.sha256(pack.read_bytes()).hexdigest(),'patches':[description]}
  publish(payload)
  assert 'PATCH_SELECTED' in launch('--download','--patch')
  assert '2.3.2 patched' in launch()
  # Rewind activation only in this isolated fixture to exercise corrupt patch fallback.
  (updates/'active.json').unlink()
  description['sha256']='0'*64;publish(payload)
  assert 'PATCH_SELECTED' in launch('--download','--patch')
  assert '2.3.2 patched' in launch()
 else:raise AssertionError('Patch fixture must exercise a smaller real patch')
 slow.set()
 assert "NONBLOCKING_TIMEOUT" in launch("--slow-check")
 server.shutdown()
 print('UPDATER PASS: signed HTTP download, cancellation, preload override on next boot, repeat boot, failed-boot recovery, tampered signature, corrupt pack, manual restore, ABI gate, download hash rejection, ZIP overlay, nonblocking timeout',flush=True)
