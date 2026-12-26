#!/usr/bin/env python3
"""Check actual scene dependency paths, then instantiate landmark/hero/house/tree assets in an isolated mounted export.
Usage: python3 tools/check_pack_load.py PACK [--android]
The original source project is never mounted: missing dependencies cannot be supplied from the checkout.
"""
import argparse,json,os,subprocess,tempfile,zipfile
from pathlib import Path
from pack_report import pck_entries
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('pack',type=Path);parser.add_argument('--android',action='store_true');args=parser.parse_args()
pack=args.pack.resolve()
if args.android:
 with zipfile.ZipFile(pack) as archive:
  entries=[(name.removeprefix('assets/'),0) for name in archive.namelist() if name.startswith('assets/')]
else:entries=pck_entries(str(pack))
scenes=sorted(path.removesuffix('.import') for path,size in entries if path.endswith('.glb.import'))
assert scenes, 'No imported scenes discovered'
with tempfile.TemporaryDirectory(prefix='srs-pack-load-') as directory:
 root=Path(directory)
 (root/'project.godot').write_text('[application]\nconfig/name="Pack dependency probe"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
 mounted=pack
 if args.android:
  mounted=root/'android-assets.zip'
  with zipfile.ZipFile(pack) as source, zipfile.ZipFile(mounted,'w') as target:
   for entry in source.infolist():
    if entry.filename.startswith('assets/') and not entry.is_dir():target.writestr(entry.filename.removeprefix('assets/'),source.read(entry))
 (root/'probe.json').write_text(json.dumps({'pack':str(mounted),'scenes':scenes,'instantiate':not args.android}))
 (root/'probe.gd').write_text('''extends SceneTree
func _initialize():
 call_deferred("run")
func run():
 var config = JSON.parse_string(FileAccess.get_file_as_string("res://probe.json"))
 if not ProjectSettings.load_resource_pack(config.pack, false):
  push_error("Cannot mount package")
  quit(1)
  return
 if FileAccess.file_exists("res://data/search_index.json.bin"):
  var reader = load("res://packed_json.gd")
  var fields := {"search_index":"entries", "story_routes":"points"}
  for name in fields:
   var path := "res://data/%s.json" % name
   var raw: PackedByteArray = reader.read(path)
   var decoded = JSON.parse_string(raw.get_string_from_utf8())
   if not decoded is Dictionary or decoded.get(fields[name], []).is_empty():
    print("PACK_LOAD FAIL invalid compact data ", path)
    quit(1)
    return
 var missing := []
 var checked := {}
 var pending: Array = config.scenes.duplicate()
 while not pending.is_empty():
  var path: String = pending.pop_back()
  if checked.has(path): continue
  checked[path] = true
  for dep in ResourceLoader.get_dependencies("res://"+path):
   var parts: PackedStringArray = dep.split("::")
   var resolved: String = parts[-1] if parts.size()>1 else dep
   if resolved.begins_with("uid://"):
    resolved = ResourceUID.get_id_path(ResourceUID.text_to_id(resolved))
   if not resolved.begins_with("res://"): continue
   if not ResourceLoader.exists(resolved):
    missing.append({"scene":path,"dependency":resolved})
   elif not checked.has(resolved.trim_prefix("res://")):
    pending.append(resolved.trim_prefix("res://"))
 if not missing.is_empty():
  print("PACK_LOAD FAIL missing=",JSON.stringify(missing))
  quit(1)
  return
 var loaded := 0
 for path in config.scenes:
  if not config.instantiate:break # Android dependency closure; GPU format execution needs its device.
  if not (path.begins_with("assets/v2/landmarks/") or path.begins_with("assets/v3/heroes/") or path.begins_with("assets/v2/foliage/") or path.begins_with("assets/v2/buildings/house_craftsman")):continue
  var scene = ResourceLoader.load("res://"+path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
  if not scene is PackedScene:
   print("PACK_LOAD FAIL load=",path)
   quit(1)
   return
  var instance = scene.instantiate()
  if instance == null:
   print("PACK_LOAD FAIL instantiate=",path)
   quit(1)
   return
  instance.free()
  loaded += 1
 print("PACK_LOAD PASS scene_roots=",config.scenes.size()," dependency_resources=",checked.size()," instantiated=",loaded)
 quit(0)
''')
 result=subprocess.run(['godot','--headless','--path',str(root),'--script','probe.gd'],timeout=180, env=dict(os.environ,XDG_DATA_HOME=str(root/'userdata')))
 raise SystemExit(result.returncode)
