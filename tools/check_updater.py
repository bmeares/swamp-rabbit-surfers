#!/usr/bin/env python3
"""Isolated release-binary tests of signed downloads, mounting and boot recovery.
No production save data, signing key, manifest or nginx files are changed.
"""
from build_content_patch import build as build_patch
import base64,hashlib,http.server,json,os,shutil,subprocess,tempfile,threading,zipfile,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
import sys,re
ABI=int(re.search(r'const ABI := (\d+)',(ROOT/'game/update/updater.gd').read_text())[1])
ENGINE_STRING='4.8-stable (official)'
CH='stable.json' if ABI<=2 else f'stable-abi{ABI}.json'  # the channel this client reads
LEGACY_REV='639b115'  # 2.19.0: the last ABI-2 bootstrap (updater.gd) in players' launchers
def published(root=Path('/mnt/data_pool/greenville/update')):
 """b40, read-only: every patch in the newest published release, applied to its real base pack, must rebuild the
 exact signed pack (what a client that skipped releases receives); older bases are listed as full downloads."""
 def payload(p):return json.loads(json.loads(p.read_text())['payload'])
 releases={payload(m)['version']:m.parent for m in (root/'releases').glob('*/manifest.json')}
 key=lambda v:tuple(map(int,v.split('.')))
 latest=max(releases,key=key);top=payload(releases[latest]/'manifest.json')
 def sha(p):
  with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
 for platform,item in sorted(top['platforms'].items()):
  pack=releases[latest]/item['url'].rsplit('/',1)[-1]
  assert pack.stat().st_size==item['bytes'] and sha(pack)==item['sha256'],pack
  for patch in item.get('patches',[]):
   old=payload(releases[patch['from_version']]/'manifest.json')['platforms'][platform]
   basefile=releases[patch['from_version']]/old['url'].rsplit('/',1)[-1]
   pf=releases[latest]/patch['url'].rsplit('/',1)[-1]
   assert pf.stat().st_size==patch['bytes'] and sha(pf)==patch['sha256'] and old['sha256']==patch['base_sha256'],pf
   with zipfile.ZipFile(pf) as z:recipe=json.loads(z.read('recipe.json'));data=z.read('data.bin')
   assert recipe['target_sha256']==item['sha256'] and recipe['base_sha256']==patch['base_sha256']
   h=hashlib.sha256()
   with basefile.open('rb') as f:
    for kind,offset,size in recipe['ops']:
     if kind==1:h.update(data[offset:offset+size]);continue
     f.seek(offset)
     while size>0:
      block=f.read(min(size,1<<20));assert block;h.update(block);size-=len(block)
   assert h.hexdigest()==item['sha256'],f'{pf} does not rebuild {pack.name}'
   print(f"PUBLISHED_PATCH OK {platform} {patch['from_version']} -> {latest}: {patch['bytes']} of {item['bytes']} bytes",flush=True)
  covered={p['from_version'] for p in item.get('patches',[])}
  full=sorted((v for v in releases if v!=latest and v not in covered and payload(releases[v]/'manifest.json').get('abi')==top['abi']),key=key)
  print(f"PUBLISHED_COVERAGE {platform}: patch from {sorted(covered,key=key)}; verified full download from {full[0] if full else '-'}..{full[-1] if full else '-'} ({len(full)} releases)",flush=True)
 # Channels: stable.json must stay an ABI-2 manifest the 2.19.0 bootstrap accepts (schema 1, abi 2, valid platforms,
 # signed with the bundled key); stable-abi<N>.json carry abi N. Extra banner fields are allowed (old clients ignore them).
 for ch in sorted(root.glob('stable*.json')):
  env=json.loads(ch.read_text());p=json.loads(env['payload'])
  with tempfile.NamedTemporaryFile() as sig:
   sig.write(base64.b64decode(env['signature']));sig.flush()
   subprocess.run(['openssl','dgst','-sha256','-verify',str(ROOT/'game/update/public.pem'),'-signature',sig.name],input=env['payload'].encode(),check=True,capture_output=True)
  want=2 if ch.name=='stable.json' else int(ch.name.removeprefix('stable-abi').removesuffix('.json'))
  assert p.get('schema')==1 and p.get('abi')==want and isinstance(p.get('platforms'),dict) and len(ch.read_text())<=131072,ch
  for platform,item in p['platforms'].items():
   f=releases[p['version']]/item['url'].rsplit('/',1)[-1];assert f.stat().st_size==item['bytes'],f
  msg=p.get('message') or {}
  print(f"PUBLISHED_CHANNEL OK {ch.name}: {p['version']} abi {p['abi']} installer_abi {p.get('installer_abi','-')} message {msg.get('id','-')}",flush=True)
 print(f'PUBLISHED PASS {latest}',flush=True)
if '--published' in sys.argv:
 published();sys.exit(0)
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
 source,count=re.subn(r'(?m)^const BASE := "https://swamprabbitsurfers\.com/update/"$', f'const BASE := "{base}"', (ROOT/'game/update/updater.gd').read_text())
 assert count==1, 'Native updater must use the canonical release host.'
 source=source.replace('request.timeout = 8', 'request.timeout = 0.2 if \"--slow-check\" in OS.get_cmdline_user_args() else 8')
 (project/'update/updater.gd').write_text(source)
 shutil.copy2(ROOT/'game/update/patcher.gd',project/'update/patcher.gd')
 (project/'project.godot').write_text('[application]\nconfig/name="Updater isolated test"\nconfig/version="2.3.0"\nrun/main_scene="res://main.tscn"\n[autoload]\nGameUpdate="*res://update/updater.gd"\nControllerUI="*res://controller_stub.gd"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 (project/'export_presets.cfg').write_text('[preset.0]\nname="Linux"\nplatform="Linux"\nrunnable=true\nexport_filter="all_resources"\ninclude_filter="*.pem,*.txt"\n[preset.0.options]\nbinary_format/architecture="x86_64"\n')
 (project/'controller_stub.gd').write_text('extends Node\nvar screens = 0\nfunc focus_screen(root):\n screens += 1\n')
 (project/'bulk.txt').write_bytes(os.urandom(200000))
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = "bundled"\n')
 (project/'main.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://main.gd" id="1"]\n[node name="Probe" type="Node"]\nscript=ExtResource("1")\n')
 (project/'main.gd').write_text('''extends Node
const MARKER = preload("res://marker.gd")
func _ready():
 var args = OS.get_cmdline_user_args()
 var u = get_node("/root/GameUpdate")
 print("BOOT ",u.running," ",MARKER.VALUE," NOTICE ",u.notice," ISSUE ",u.get("launch_issue"))
 if "--unhealthy" in args:
  get_tree().quit()
  return
 var patcher = load("res://update/patcher.gd").new()
 u.add_child(patcher)
 print("CACHES ",patcher.caches_cleared)
 u.mark_healthy()
 if "--wants-repair" in args: print("WANTS_REPAIR ",patcher.wants_repair())
 if "--banner" in args or "--check-banner" in args:  # the launch banner (ABI-3 bootstrap, or the ABI-2 farewell patcher)
  if "--check-banner" in args:
   u.check_now()
   while u.checking: await get_tree().process_frame
  u.open_menu(Theme.new(), 1.0)
  await get_tree().create_timer(0.7).timeout
  var b = u.panel.find_child("LaunchBanner", true, false)
  if b == null:
   print("BANNER none | ",u.status.replace("\n"," "))
  else:
   var names = []
   for x in b.find_children("*","Button",true,false): names.append(str(x.name))
   print("BANNER ",b.get_meta("banner_id","")," | ",b.find_child("Text",true,false).text," | ",",".join(names)," | ",u.status.replace("\n"," "))
   if "--dismiss" in args:
    var id = b.get_meta("banner_id","")
    b.find_child("Dismiss",true,false).pressed.emit()
    await get_tree().create_timer(0.7).timeout
    var after = u.panel.find_child("LaunchBanner", true, false)
    print("DISMISSED ",after == null or after.get_meta("banner_id","") != id)
   if "--retry" in args:
    b.find_child("Retry",true,false).pressed.emit()
    print("RETRY ",u.ready_to_restart)
  get_tree().quit(); return
 if "--repair" in args:
  if "--via-ui" in args:  # the real panel: the Repair button the patcher adds, pressed twice (confirm step)
   u.open_menu(Theme.new(), 1.0)
   for i in 3: await get_tree().process_frame
   var rb = u.panel.find_child("RepairGameData", true, false)
   if rb == null or not rb.visible or rb.disabled or rb.get_index() != u.cancel_button.get_index() + 1:
    print("FAIL repair button ",rb);get_tree().quit(1);return
   print("REPAIR_BUTTON ",rb.text)
   rb.pressed.emit()
   await get_tree().process_frame
   print("ARMED ",patcher.repair_armed," ",rb.text)
   rb.pressed.emit()
  else:
   patcher.press_repair()
   print("ARMED ",patcher.repair_armed)
   patcher.press_repair()
  while patcher.repair_waiting or patcher.repairing or u.checking:
   if "--cancel-repair" in args and patcher.repairing and u.phase == "download": patcher.cancel()
   await get_tree().process_frame
  print("REPAIR ","OK" if u.ready_to_restart else "FAILED"," MARK ",FileAccess.file_exists(u.DIR+"repair_caches")," | ",u.status.replace("\n"," "))
  get_tree().quit(); return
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
    print("PATCH_SELECTED ",patcher.candidate().get("from_version",""))
    patcher.download()
   elif "--want-full" in args:
    if not patcher.candidate().is_empty():
     print("FAIL unexpected patch ",patcher.candidate());get_tree().quit(1);return
    print("FULL_SELECTED")
    patcher.download()
   else: u.download()
   if "--cancel" in args:
    u.cancel_download()
    if FileAccess.file_exists(u.ACTIVE):
     print("FAIL cancel"); get_tree().quit(1); return
    print("CANCELED")
   else:
    while u.checking or patcher.applying or patcher.downloading: await get_tree().process_frame
    if "--patch" in args and not patcher.attempted: print("FELL_BACK")  # fallback() clears it before the full download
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
  # The headless editor now and then exits with 1 after its work (4.8: "singleton" is null in is_cmdline_mode). Imports and
  # exports get another try for that; a start of the probe itself never does.
  for attempt in range(3 if cmd[0]=='godot' else 1):
   result=subprocess.run(cmd,text=True,capture_output=True,timeout=90,env=dict(os.environ,XDG_DATA_HOME=str(root/'userdata')))
   if result.returncode==0:break
  assert result.returncode==0,(result.stdout,result.stderr)
  assert 'SCRIPT ERROR' not in result.stderr,result.stderr
  return result.stdout
 def export(target):return run(['godot','--headless','--path',str(project),'--export-pack','Linux',str(target)])
 run(['godot','--headless','--path',str(project),'--import'])
 bundled=root/'probe.pck';export(bundled)
 executable=root/'probe.x86_64';shutil.copy2(BINARY,executable)
 for companion in ['icudt_godot.dat']:
  if (BINARY.parent/companion).exists():shutil.copy2(BINARY.parent/companion,root/companion)
 www=root/'www';(www/'releases/test').mkdir(parents=True)
 # ABI 3: the update adds a class_name the bundled registry never had; the mounted pack's class list must resolve it.
 (project/'fresh_class.gd').write_text('extends RefCounted\nclass_name FreshUpdateClass\nconst V = "updated"\n')
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = FreshUpdateClass.V\n')
 run(['godot','--headless','--path',str(project),'--import'])
 pack=www/'releases/test/content.pck';export(pack)
 payload={'schema':1,'abi':ABI,'engine':ENGINE_STRING,'version':'2.3.1','platforms':{'linux':{'url':base+'releases/test/content.pck','bytes':pack.stat().st_size,'sha256':hashlib.sha256(pack.read_bytes()).hexdigest()}},'notes':'Fixture'}
 raw=json.dumps(payload)
 signature=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
 manifest=json.dumps({'payload':raw,'signature':base64.b64encode(signature).decode()})
 (www/CH).write_text(manifest)
 def launch(*args):
  out=run([str(executable),'--headless','--',*args]);print(out.strip(),flush=True);return out
 updates=root/f'userdata/godot/app_userdata/Updater isolated test/updates{ABI}'
 # A fresh installer removes incompatible older packs, preserving unrelated files and slots.
 legacy_dirs=[root/f'userdata/godot/app_userdata/Updater isolated test/updates{old_abi}' for old_abi in range(2,ABI)]
 for legacy in legacy_dirs:
  legacy.mkdir(parents=True)
  (legacy/('a'*64+'.zip')).write_bytes(b'old pack');(legacy/'active.json').write_text('{}');(legacy/'keep.txt').write_text('x')
 assert '2.3.0 bundled' in launch('--cancel')
 for legacy in legacy_dirs:
  assert not (legacy/('a'*64+'.zip')).exists() and not (legacy/'active.json').exists() and (legacy/'keep.txt').exists(),'legacy cleanup: '+str(legacy)
 assert 'DOWNLOADED' in launch('--download')
 assert '2.3.1 updated' in launch()
 assert '2.3.1 updated' in launch('--unhealthy')
 # No previous pack (first download): one automatic retry of the same verified pack...
 out=launch('--unhealthy');assert '2.3.1 updated' in out and 'ISSUE retry' in out,out
 kept=list(updates.glob('*.pck'));assert kept
 # ...then the bundled game, the pack KEPT (ABI 2 deleted it silently) and the banner with Try again.
 out=launch('--banner');assert '2.3.0 bundled' in out and 'ISSUE failed' in out and 'BANNER launch:2.3.1' in out and 'did not reach the title' in out and 'Retry' in out,out
 assert all(p.exists() for p in kept) and (updates/'failed.json').exists(),'the failed pack must be kept'
 out=launch('--banner','--retry');assert 'RETRY true' in out,out
 assert '2.3.1 updated' in launch()
 launch('--restore');assert '2.3.0 bundled' in launch()
 (www/CH).write_text(manifest.replace('2.3.1','2.3.2'))
 assert 'REJECTED_SIGNATURE' in launch('--tampered')
 (www/CH).write_text(manifest)
 assert 'DOWNLOADED' in launch('--download')
 for p in updates.glob('*.pck'):p.write_bytes(b'corrupt')
 assert '2.3.0 bundled' in launch()
 assert 'DOWNLOADED' in launch('--download')
 assert '2.3.1 updated' in launch('--restore')
 assert '2.3.0 bundled' in launch()
 def publish(data):
  raw=json.dumps(data)
  sig=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
  text=json.dumps({'payload':raw,'signature':base64.b64encode(sig).decode()})
  (www/CH).write_text(text)
  return text
 payload['abi']=999;publish(payload)
 assert 'REJECTED_ABI' in launch('--incompatible')
 payload['abi']=ABI;payload['platforms']['linux']['sha256']='0'*64;publish(payload)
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
 # b40: a client that skipped releases, a patch whose output fails the manifest hash, and Repair game data.
 v1,v2=old_pack,pack
 (project/'marker.gd').write_text('extends RefCounted\nconst VALUE = "skipped"\n')
 run(['godot','--headless','--path',str(project),'--import'])
 v3=www/'releases/test/v3.zip';export(v3)
 def entry(p,patches=()):return {'url':base+'releases/test/'+p.name,'bytes':p.stat().st_size,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'patches':list(patches)}
 def release(version,p,patches=()):return {'schema':1,'abi':ABI,'engine':payload['engine'],'version':version,'notes':'Fixture','platforms':{'linux':entry(p,patches)}}
 def patch_from(b,t,name,version):
  d=build_patch(b,t,www/'releases/test'/name);d.update(url=base+'releases/test/'+name,from_version=version)
  assert d['bytes']<t.stat().st_size,d
  return d
 p2=patch_from(v2,v3,'v3-from-2.3.2.patch.zip','2.3.2');p1=patch_from(v1,v3,'v3-from-2.3.1.patch.zip','2.3.1')
 wrong=patch_from(v1,v2,'v3-wrong-target.patch.zip','2.3.1')  # a real patch from 2.3.1, but it builds 2.3.2, not 2.3.3
 env1=publish(release('2.3.1',v1))
 launch('--restore');assert '2.3.0 bundled' in launch()
 assert 'DOWNLOADED' in launch('--download');assert '2.3.1 updated' in launch()
 def rewind():  # back to the 2.3.1 download (kept as the previous pack) without the network
  (updates/'active.json').write_text(env1);assert '2.3.1 updated' in launch()
 # 2.3.1 -> 2.3.3 with only a 2.3.2 patch published: the verified full download, never a partial pack.
 publish(release('2.3.3',v3,[p2]))
 out=launch('--download','--want-full');assert 'FULL_SELECTED' in out and 'DOWNLOADED' in out,out
 assert '2.3.3 skipped' in launch()
 # Cumulative patches: the patch from the release the client actually has.
 rewind();publish(release('2.3.3',v3,[p2,p1]))
 out=launch('--download','--patch');assert 'PATCH_SELECTED 2.3.1' in out and 'DOWNLOADED' in out and 'FELL_BACK' not in out,out
 assert '2.3.3 skipped' in launch()
 # A patch whose reconstruction does not match the manifest hash: the full download instead, never activated.
 rewind();publish(release('2.3.3',v3,[wrong]))
 out=launch('--download','--patch');assert 'PATCH_SELECTED 2.3.1' in out and 'FELL_BACK' in out and 'DOWNLOADED' in out,out
 assert '2.3.3 skipped' in launch()
 # Repair while up to date: full re-download, hash-verified swap, world caches cleared on the next launch only.
 publish(release('2.3.3',v3,[p2,p1]))
 data=root/'userdata/godot/app_userdata/Updater isolated test'
 for f in ['cache/tiles/0123456789abcdef0123456789abcdef/0_0_streets.arr','cache/tiles/0123456789abcdef0123456789abcdef/0_0.txt','cache/build/x.bin']:
  (data/f).parent.mkdir(parents=True,exist_ok=True);(data/f).write_text('stale')
 (data/'slot_keep.json').write_text('{}')
 out=launch('--repair','--via-ui');assert 'REPAIR_BUTTON Repair game data' in out and 'ARMED true Confirm' in out and 'REPAIR OK' in out and 'MARK true' in out,out
 assert (data/'cache/build/x.bin').exists(),'caches must survive until the repaired pack is in use'
 out=launch();assert '2.3.3 skipped' in out and 'CACHES 3' in out,out
 assert not any(p.is_file() for p in (data/'cache').rglob('*')) and (data/'slot_keep.json').exists()
 assert 'CACHES -1' in launch()
 # Repair against a pack that fails its hash: the installed pack stays active.
 before=(updates/'active.json').read_text()
 bad=release('2.3.3',v3);bad['platforms']['linux']['sha256']='0'*64;publish(bad)
 out=launch('--repair');assert 'REPAIR FAILED' in out and 'MARK false' in out,out
 assert (updates/'active.json').read_text()==before and '2.3.3 skipped' in launch()
 # Cancelled repair: nothing changes.
 publish(release('2.3.3',v3));slow.set()
 out=launch('--repair','--cancel-repair');slow.clear()
 assert 'REPAIR FAILED' in out and 'canceled' in out and not (updates/'download.part').exists(),out
 assert (updates/'active.json').read_text()==before and '2.3.3 skipped' in launch()
 # A pack that fails the launch check: bundled game, Repair offered, Repair restores the verified pack.
 for p in updates.glob('*.zip'):p.write_bytes(b'corrupt')
 out=launch('--wants-repair','--repair');assert '2.3.0 bundled' in out and 'incomplete' in out and 'WANTS_REPAIR true' in out and 'REPAIR OK' in out,out
 assert '2.3.3 skipped' in launch()
 # Rollback with a previous pack: the previous one runs, the new pack is kept, Try again selects it again.
 launch('--restore');assert '2.3.0 bundled' in launch()
 publish(release('2.3.1',v1));assert 'DOWNLOADED' in launch('--download')
 publish(release('2.3.3',v3));out=launch('--download','--want-full');assert 'DOWNLOADED' in out,out
 assert '2.3.3 skipped' in launch('--unhealthy')
 out=launch('--banner');assert '2.3.1 updated' in out and 'ISSUE rollback' in out and 'BANNER launch:2.3.3:rollback' in out and 'Repair' in out and 'Retry' in out,out
 assert (updates/'failed.json').exists() and (updates/(hashlib.sha256(v3.read_bytes()).hexdigest()+'.zip')).exists()
 assert 'WANTS_REPAIR true' in launch('--wants-repair')
 out=launch('--banner','--retry');assert 'RETRY true' in out,out
 assert '2.3.3 skipped' in launch() and not (updates/'failed.json').exists()
 # Signed channel messages (launch banner).
 msg=release('2.3.3',v3);msg['message']={'id':'m1','text':'Hello from the channel','severity':'info','urls':{'linux':'https://example.org/linux'}};publish(msg)
 out=launch('--check-banner','--dismiss');assert 'BANNER msg:m1 | Hello from the channel | Link,Dismiss' in out and 'DISMISSED true' in out,out
 out=launch('--banner');assert 'BANNER none' in out,out  # info: the dismissal persists
 msg['message']={'id':'m2','text':'Only for ABI 2 clients','abis':[2]};publish(msg)
 assert 'BANNER none' in launch('--check-banner')
 msg['message']={'id':'m3','text':'Warn linux','severity':'warning','platforms':['linux'],'max_version':'2.3.3','url':'http://insecure.example'};publish(msg)
 out=launch('--check-banner');assert 'BANNER msg:m3 | Warn linux | Dismiss' in out,out  # http link dropped
 # A release this client cannot use (another ABI) still tells it what to do; critical returns next launch, offline.
 other=release('2.4.0',v3);other['abi']=ABI+1;other['installers']={'linux':'https://example.org/abi-next'};publish(other)
 out=launch('--check-banner');assert f'BANNER installer-abi-{ABI+1}' in out and 'fresh install' in out and 'Link,Dismiss' in out and 'newer app' in out,out
 out=launch('--banner','--dismiss');assert 'DISMISSED true' in out,out
 assert f'BANNER installer-abi-{ABI+1}' in launch('--banner')
 # Forward compat on a usable channel: installer_abi above ours.
 fut=release('2.3.3',v3);fut['installer_abi']=ABI+1;publish(fut)
 out=launch('--check-banner');assert f'BANNER installer-abi-{ABI+1}' in out and 'up to date' in out,out
 # A tampered message is never shown (the last verified channel stays cached).
 plain=publish(release('2.3.3',v3));assert 'BANNER none' in launch('--check-banner')
 msg['message']={'id':'m4','text':'Signed text','severity':'critical'};text=publish(msg)
 (www/CH).write_text(text.replace('Signed text','Forged text'))
 out=launch('--check-banner');assert 'BANNER none' in out and 'signature' in out,out
 (www/CH).write_text(plain)
 slow.set()
 assert "NONBLOCKING_TIMEOUT" in launch("--slow-check")
 slow.clear()
 # Old (ABI-2) clients: the legacy stable.json carrying the new banner fields still verifies, downloads and activates
 # with the real 2.19.0 bootstrap, and the 2.19.1 farewell patcher shows the fresh-install banner.
 farewell=Path(os.environ.get('SRS_FAREWELL_PATCHER','/mnt/data_pool/srs-scratch/b40/abi3/farewell/game/update/patcher.gd'))
 lp=root/'legacy_project';shutil.copytree(project,lp,ignore=shutil.ignore_patterns('.godot'))
 old=subprocess.run(['git','show',LEGACY_REV+':game/update/updater.gd'],cwd=ROOT,capture_output=True,text=True,check=True).stdout
 assert 'const ABI := 2' in old
 (lp/'update/updater.gd').write_text(old.replace('https://bmeares.com/greenville/update/',base))
 assert farewell.exists(),f'build the farewell snapshot first (or set SRS_FAREWELL_PATCHER): {farewell}'
 shutil.copy2(farewell,lp/'update/patcher.gd')
 (lp/'project.godot').write_text((lp/'project.godot').read_text().replace('Updater isolated test','Updater legacy test'))
 (lp/'marker.gd').write_text('extends RefCounted\nconst VALUE = "legacy-bundled"\n')
 run(['godot','--headless','--path',str(lp),'--import'])
 run(['godot','--headless','--path',str(lp),'--export-pack','Linux',str(root/'legacy.pck')])
 shutil.copy2(BINARY,root/'legacy.x86_64')
 (lp/'marker.gd').write_text('extends RefCounted\nconst VALUE = "legacy-updated"\n')
 run(['godot','--headless','--path',str(lp),'--import'])
 lpack=www/'releases/test/legacy.pck';run(['godot','--headless','--path',str(lp),'--export-pack','Linux',str(lpack)])
 lpay={'schema':1,'abi':2,'engine':payload['engine'],'version':'2.3.1','notes':'Farewell','platforms':{'linux':entry(lpack)},
       'installer_abi':ABI,'installers':{'linux':'https://example.org/abi3-linux'},
       'message':{'id':f'fresh-install-abi{ABI}','severity':'critical','text':'A new version of Swamp Rabbit Surfers needs a fresh install.','urls':{'linux':'https://example.org/abi3-linux'},'link_label':'Download'}}
 raw=json.dumps(lpay);sig=subprocess.run(['openssl','dgst','-sha256','-sign',str(key)],input=raw.encode(),capture_output=True,check=True).stdout
 (www/'stable.json').write_text(json.dumps({'payload':raw,'signature':base64.b64encode(sig).decode()}))
 def legacy_launch(*args):
  out=run([str(root/'legacy.x86_64'),'--headless','--',*args]);print(out.strip(),flush=True);return out
 out=legacy_launch('--download');assert 'BOOT 2.3.0 legacy-bundled' in out and 'DOWNLOADED' in out,out
 assert 'BOOT 2.3.1 legacy-updated' in legacy_launch()
 out=legacy_launch('--check-banner');assert 'needs a fresh install' in out and 'Link,Dismiss' in out and 'up to date' in out,out
 out=legacy_launch('--banner');assert 'needs a fresh install' in out,out  # cached for offline launches
 server.shutdown()
 print(f'UPDATER PASS (ABI {ABI}, channel {CH}): legacy updates2 cleanup, new class_name in an update, kept pack + retry / rollback banner with Try again and Repair, signed messages (targeting, dismiss, critical, offline cache, tampered), banner on an ABI mismatch and installer_abi, legacy ABI-2 client + farewell banner, signed HTTP download, cancellation, skipped-version full + cumulative patch, patch hash-mismatch fallback, repair (ok / bad hash / cancel / launch-check offer, caches cleared next launch), preload override on next boot, repeat boot, failed-boot recovery, tampered signature, corrupt pack, manual restore, ABI gate, download hash rejection, ZIP overlay, nonblocking timeout',flush=True)
