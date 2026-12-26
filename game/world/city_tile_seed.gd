extends RefCounted
# Portable CPU mesh arrays only. Never contains shaders, GPU binaries or new geometry.
const ARCHIVE:="res://data/performance/city_tiles.bin"
const MANIFEST:="res://data/performance/city_tiles.json"
const HIGH_ARCHIVE:="res://data/performance/city_tiles_high.bin"
const HIGH_MANIFEST:="res://data/performance/city_tiles_high.json"
const BOOTSTRAP:="res://data/bootstrap/manifest.json"

static func payload(quality: String) -> Dictionary:
 if quality=="Ultra":return {"archive":ARCHIVE,"manifest":MANIFEST}
 if quality=="High":return {"archive":HIGH_ARCHIVE,"manifest":HIGH_MANIFEST}
 return {}

static func run(tree: SceneTree,quality: String) -> Dictionary:
 var files:=payload(quality)
 if files.is_empty() or OS.has_feature("web") or OS.has_feature("mobile") or DisplayServer.get_name()=="headless" or "--no-tile-cache" in OS.get_cmdline_user_args():return {"status":"not_applicable"}
 var script: Script=load("res://world/world_builder.gd")
 var constants:=script.get_script_constant_map()
 var config: Dictionary={"archive":files.archive,"manifest":files.manifest,"bootstrap":BOOTSTRAP,"root":"user://cache/tiles","version":str(ProjectSettings.get_setting("application/config/version","")),"quality":quality,"density":1.0,"cache_format":str(constants.CACHE_VER),"inputs":constants.CACHE_DATA.duplicate()}
 var result: Dictionary={}
 var began:=Time.get_ticks_msec()
 var task:=WorkerThreadPool.add_task(_seed.bind(config,result),false,"Portable city tile cache seed")
 while not WorkerThreadPool.is_task_completed(task):await tree.process_frame
 WorkerThreadPool.wait_for_task_completion(task)
 result.elapsed_ms=Time.get_ticks_msec()-began
 print("CITY_TILE_SEED ",JSON.stringify(result))
 return result

static func _sha(bytes: PackedByteArray) -> String:
 var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(bytes);return hash.finish().hex_encode()

static func _atomic(path: String,bytes: PackedByteArray) -> bool:
 var temporary:=path+".city-seed.tmp"
 var file:=FileAccess.open(temporary,FileAccess.WRITE)
 if file==null:return false
 file.store_buffer(bytes);file.flush();var ok: bool=file.get_error()==OK;file.close()
 if ok:ok=DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(path))==OK
 if not ok:DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
 return ok

static func _load_entries(path: String,entries: Dictionary,payloads: Dictionary,shared: Array=[]) -> bool:
 var zip:=ZIPReader.new()
 if zip.open(path)!=OK:return false
 var names:=zip.get_files() if shared.is_empty() else PackedStringArray(shared)
 var pattern:=RegEx.new();pattern.compile("^-?[0-9]+_-?[0-9]+(_[a-z][a-z0-9_]*(\\+-?[0-9]+\\+-?[0-9]+)?)?\\.(arr|txt)$")
 for name: String in names:
  if payloads.has(name) or not entries.has(name) or pattern.search(name)==null:zip.close();return false
  var expected: Variant=entries[name]
  if not expected is Dictionary:zip.close();return false
  var bytes:=zip.read_file(name)
  if bytes.size()!=int(expected.get("bytes",-1)) or _sha(bytes)!=str(expected.get("sha256","")):zip.close();return false
  payloads[name]=bytes
 zip.close()
 return true

static func _seed(config: Dictionary,result: Dictionary):
 result.status="rejected";result.written=0;result.preserved=0;result.tiles=0
 if not FileAccess.file_exists(config.archive) or not FileAccess.file_exists(config.manifest):result.status="unavailable";return
 var metadata: Variant=JSON.parse_string(FileAccess.get_file_as_string(config.manifest))
 var bootstrap: Variant=JSON.parse_string(FileAccess.get_file_as_string(config.bootstrap))
 if not metadata is Dictionary or not bootstrap is Dictionary:return
 var shared: Variant=metadata.get("shared_entries",[])
 if not shared is Array:return
 if metadata.get("schema")==2:
  if config.quality!="High" or shared.is_empty() or not FileAccess.file_exists(ARCHIVE):return
 elif metadata.get("schema")!=1 or not shared.is_empty():return
 if metadata.get("quality")!=config.quality or metadata.get("density")!=config.density or metadata.get("cache_format")!=config.cache_format:return
 var hashes: Variant=metadata.get("source_files")
 if not hashes is Dictionary or hashes.is_empty() or hashes!=bootstrap.get("files",{}):return
 if metadata.get("tile_signature_files",[])!=config.inputs:return
 var verified_md5: Dictionary={}
 for source: String in hashes:
  if FileAccess.file_exists(source):
   var digest:=FileAccess.get_md5(source)
   if digest!=hashes[source]:return
   verified_md5[source]=digest
 var entries: Variant=metadata.get("entries")
 if not entries is Dictionary or entries.is_empty():return
 if FileAccess.get_sha256(config.archive)!=metadata.get("archive_sha256",""):return
 var tail:=""
 for source: String in config.inputs:
  if verified_md5.has(source):tail+="|"+verified_md5[source]
  else:tail+="|"+(FileAccess.get_md5(source) if FileAccess.file_exists(source) else "-")
 var key: String=("%s|%s|%s|%.2f" % [config.cache_format,config.version,config.quality,config.density]+tail).md5_text()
 var mark: String=config.quality+"\n"+(str(config.cache_format)+"|"+str(config.version)+tail).md5_text()
 var folder: String=str(config.root).path_join(key)
 result.key=key
 var stamp:=folder.path_join("tier.cfg")
 if FileAccess.file_exists(stamp):
  if FileAccess.get_file_as_string(stamp)!=mark:return
  var all_present:=true
  var existing_tiles:=0
  for name: String in entries:
   if not FileAccess.file_exists(folder.path_join(name)):
    all_present=false
    break
   if name.ends_with(".txt"):existing_tiles+=1
  if all_present and existing_tiles>0:
   result.preserved=existing_tiles
   result.status="ready"
   return
 var payloads: Dictionary={}
 if not _load_entries(config.archive,entries,payloads):return
 # Desktop High also uses byte-identical entries from the Ultra archive. Read
 # only those members and verify each against the original High bake's hash.
 if not shared.is_empty() and not _load_entries(ARCHIVE,entries,payloads,shared):return
 if payloads.size()!=entries.size():return
 var manifests: Dictionary={}
 var kind_pattern:=RegEx.new();kind_pattern.compile("^[a-z][a-z0-9_]*(\\+-?[0-9]+\\+-?[0-9]+)?$")
 for name: String in payloads:
  if not name.ends_with(".txt"):continue
  var arrays: Array=[]
  for line: String in payloads[name].get_string_from_utf8().split("\n",false):
   var fields:=line.split("|")
   if fields.size()!=3 or kind_pattern.search(fields[0])==null:return
   var mesh:=name.trim_suffix(".txt")+"_"+fields[0]+".arr"
   if not payloads.has(mesh):return
   arrays.append(mesh)
  if arrays.is_empty():return
  manifests[name]=arrays
 if manifests.is_empty():return
 if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))!=OK:return
 # Arrays are published before their tile manifest. Existing complete runtime
 # tiles retain their bytes; missing tiles never see a partial seed manifest.
 for name: String in manifests:
  var target:=folder.path_join(name)
  if FileAccess.file_exists(target):result.preserved+=1;continue
  var complete:=true
  for mesh: String in manifests[name]:
   var path:=folder.path_join(mesh)
   if FileAccess.file_exists(path):
    if FileAccess.get_sha256(path)!=entries[mesh].sha256:complete=false;break
    result.preserved+=1
   elif _atomic(path,payloads[mesh]):result.written+=1
   else:complete=false;break
  if complete and _atomic(target,payloads[name]):result.written+=1;result.tiles+=1
 if not FileAccess.file_exists(stamp) and not _atomic(stamp,mark.to_utf8_buffer()):return
 result.status="ready"
