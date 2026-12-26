extends SceneTree
var checks:=0
var failures:=0
var helper: Script
var metadata: Dictionary
var seed_quality := "Ultra"
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("CITY_TILE83 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func config(root_name: String) -> Dictionary:
 var files: Dictionary = helper.payload(seed_quality)
 return {"archive":files.archive,"manifest":files.manifest,"bootstrap":helper.BOOTSTRAP,"root":"user://"+root_name,"version":str(ProjectSettings.get_setting("application/config/version","")),"quality":seed_quality,"density":1.0,"cache_format":metadata.cache_format,"inputs":metadata.tile_signature_files.duplicate()}
func apply_seed(settings: Dictionary) -> Dictionary:
 var out: Dictionary={};helper._seed(settings,out);return out
func json_file(name: String,value: Dictionary) -> String:
 var path:="user://"+name+".json";FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(value));return path
## Why the shipped payload would be rejected: live sources whose md5 differs from the manifest, a different archive digest
## or tile signature (the same checks city_tile_seed._seed makes before publishing anything).
func stale_inputs(settings: Dictionary) -> Array:
 var out: Array=[]
 for source: String in metadata.get("source_files",{}):
  if FileAccess.file_exists(source) and FileAccess.get_md5(source)!=metadata.source_files[source]:out.append("source changed since the bake: "+source)
 if FileAccess.get_sha256(settings.archive)!=metadata.get("archive_sha256",""):out.append("archive digest differs from its manifest")
 if metadata.get("tile_signature_files",[])!=settings.inputs:out.append("tile signature inputs differ")
 return out
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--quality="):seed_quality=arg.trim_prefix("--quality=")
 helper=load("res://world/city_tile_seed.gd");metadata=JSON.parse_string(FileAccess.get_file_as_string(helper.payload(seed_quality).manifest))
 var bootstrap: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(helper.BOOTSTRAP))
 var current_inputs: Array=load("res://world/world_builder.gd").get_script_constant_map().CACHE_DATA
 var expected_tiles: int=metadata.entries.keys().filter(func(name):return str(name).ends_with(".txt")).size()
 var expected_arrays: int=metadata.entries.keys().filter(func(name):return str(name).ends_with(".arr")).size()
 check(metadata.source_files==bootstrap.files and metadata.tile_signature_files==current_inputs,"seed records full current geometry provenance and exact ordered tile signature")
 var good:=config("seed-good");var result:=apply_seed(good)
 check(result.status=="ready" and result.tiles==expected_tiles and result.written==metadata.entries.size(),"fresh seed publishes every complete archived tile")
 if result.status!="ready" or not result.has("key"):
  # Every later case needs the published folder. A rejected shipped payload is a data problem (usually a rebake
  # in progress or sources edited after it), not a reason to hang: say which input disagrees and stop.
  print("CITY_TILE83 shipped %s payload rejected (%s): %s"%[seed_quality,str(result.get("status","")),str(stale_inputs(good))])
  print("CITY_TILE83_RESULT checks=",checks," failures=",failures);quit(1);return
 var folder: String=str(good.root).path_join(result.key);var snapshots: Dictionary={}
 for name: String in metadata.entries:
  var path:=folder.path_join(name);check(FileAccess.get_sha256(path)==metadata.entries[name].sha256,"original array/manifest bytes retained: "+name);snapshots[name]=[FileAccess.get_sha256(path),FileAccess.get_modified_time(path)]
 check(FileAccess.get_file_as_string(folder.path_join("tier.cfg")).begins_with(seed_quality+"\n"),"current cache has exact quality/data marker")
 var again:=apply_seed(good)
 check(again.status=="ready" and again.written==0 and again.tiles==0,"repeat leaves existing complete runtime tiles untouched")
 var unchanged:=true
 for name: String in snapshots:
  var path:=folder.path_join(name);unchanged=unchanged and snapshots[name]==[FileAccess.get_sha256(path),FileAccess.get_modified_time(path)]
 check(unchanged,"repeat preserves every existing byte and timestamp")
 var altered:=metadata.duplicate(true);altered.source_files[altered.source_files.keys()[0]]="00000000000000000000000000000000"
 var stale:=config("seed-stale");stale.manifest=json_file("stale-seed",altered);result=apply_seed(stale)
 check(result.status=="rejected" and result.written==0,"stale full-source fingerprint rejects before any array write")
 altered=metadata.duplicate(true);altered.entries.erase(altered.entries.keys()[0]);var incomplete:=config("seed-incomplete");incomplete.manifest=json_file("incomplete-seed",altered);result=apply_seed(incomplete)
 check(result.status=="rejected" and result.written==0,"missing archive-entry inventory rejects before publication")
 altered=metadata.duplicate(true);altered.entries[altered.entries.keys()[0]].sha256="0000000000000000000000000000000000000000000000000000000000000000"
 var bad_entry:=config("seed-bad-entry");bad_entry.manifest=json_file("bad-entry-seed",altered);result=apply_seed(bad_entry)
 check(result.status=="rejected" and result.written==0,"individual entry digest mismatch rejects despite an intact archive")
 if metadata.has("shared_entries"):
  var shared_name: String=metadata.shared_entries[0]
  altered=metadata.duplicate(true);altered.entries[shared_name].sha256="0".repeat(64)
  var bad_shared:=config("seed-bad-shared");bad_shared.manifest=json_file("bad-shared",altered);result=apply_seed(bad_shared)
  check(result.status=="rejected" and result.written==0,"shared array must match the original High digest")
  altered=metadata.duplicate(true);altered.shared_entries.pop_back()
  bad_shared.manifest=json_file("missing-shared",altered);result=apply_seed(bad_shared)
  check(result.status=="rejected" and result.written==0,"missing shared entry rejects before publication")
 var bad_archive:=config("seed-bad-archive");bad_archive.archive="user://bad-archive.bin"
 var bytes:=FileAccess.get_file_as_bytes(good.archive);bytes.append(1);FileAccess.open(bad_archive.archive,FileAccess.WRITE).store_buffer(bytes);result=apply_seed(bad_archive)
 check(result.status=="rejected" and result.written==0,"archive digest corruption rejects before publication")
 var low:=config("seed-low");low.quality="Low";result=apply_seed(low)
 check(result.status=="rejected" and result.written==0,seed_quality+" payload never seeds Low quality")
 var other:=config("seed-other-quality");other.quality="High" if seed_quality=="Ultra" else "Ultra";result=apply_seed(other)
 check(result.status=="rejected" and result.written==0,"High and Ultra payloads cannot be exchanged")
 check(helper.payload("Low").is_empty() and helper.payload("Basic").is_empty(),"unbaked qualities keep ordinary runtime generation")
 var updated:=config("seed-new-version");updated.version=str(updated.version)+"-qa-next";result=apply_seed(updated)
 var updated_key: String=result.key
 check(result.status=="ready" and result.key!=again.key and result.tiles==expected_tiles,"new application version derives a new exact cache key without rebaking arrays")
 # A valid runtime array may contain additional metadata. Do not overwrite it.
 var mesh_name: String=metadata.entries.keys().filter(func(name):return str(name).ends_with(".arr"))[0]
 var mesh_path:=folder.path_join(mesh_name)
 var file:=FileAccess.open_compressed(mesh_path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD);var data: Dictionary=file.get_var();file.close();data.fixture_preserved=true
 file=FileAccess.open_compressed(mesh_path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD);file.store_var(data);file.close();var own_digest:=FileAccess.get_sha256(mesh_path);result=apply_seed(good)
 check(result.status=="ready" and FileAccess.get_sha256(mesh_path)==own_digest,"existing complete valid runtime cache is preserved even when its bytes differ")
 # These are portable Variant surface arrays, not GPU or driver cache objects.
 var valid:=true;var arrays_read:=0
 var reader: Script=load("res://world/world_builder.gd")
 for name: String in metadata.entries:
  if not name.ends_with(".arr"):continue
  var path:=str(updated.root).path_join(updated_key).path_join(name)
  file=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD);var value: Variant=file.get_var();file.close()
  valid=valid and value is Dictionary and value.get("v")==2 and value.get("arrays") is Array and value.arrays.size()==Mesh.ARRAY_MAX
  if value is Dictionary and value.get("arrays") is Array:
   var vertices: Variant=value.arrays[Mesh.ARRAY_VERTEX];valid=valid and vertices is PackedVector3Array and not vertices.is_empty()
   for point: Vector3 in vertices:valid=valid and point.is_finite()
  if arrays_read<2:
   var mesh: Mesh=reader._cache_read(path);valid=valid and mesh!=null and mesh.get_surface_count()==1
  arrays_read+=1
 check(valid and arrays_read==expected_arrays,"every archived array decodes as finite portable v2 mesh data; actual runtime reader rebuilds meshes")
 var asynchronous:=config("seed-worker");var worker_result: Dictionary={};var frames:=0
 var task:=WorkerThreadPool.add_task(helper._seed.bind(asynchronous,worker_result),false,"QA Party seed worker")
 while not WorkerThreadPool.is_task_completed(task):frames+=1;await process_frame
 WorkerThreadPool.wait_for_task_completion(task)
 check(worker_result.status=="ready" and worker_result.tiles==expected_tiles and frames>0,"real background seed completes while the SceneTree continues processing frames")
 print("CITY_TILE83_RESULT checks=",checks," failures=",failures);quit(failures)
