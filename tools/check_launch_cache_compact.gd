extends SceneTree
# Isolated regression: inputs live only in temporary user://; checks never touch shipped caches.
var fails:=0
func _initialize(): call_deferred("run")
func ok(on: bool, message: String):
 print(("PASS " if on else "FAIL ")+message)
 if not on: fails+=1
func write_blob(path: String, value, compact := false):
 var bytes:=var_to_bytes(value)
 var file:=FileAccess.open(path,FileAccess.WRITE)
 if compact: file.store_32(0)
 file.store_32(bytes.size())
 file.store_buffer(bytes.compress(FileAccess.COMPRESSION_ZSTD))
 file.close()
func snapshot(directory: String) -> Dictionary:
 var result: Dictionary={}
 for name in DirAccess.get_files_at(directory): result[name]=FileAccess.get_file_as_bytes(directory.path_join(name)).hex_encode()
 return result
func invoke(directory: String, extra: Array=[]) -> Dictionary:
 var output: Array=[]
 var args: Array=["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://../tools/compact_launch_cache.gd","--","--write","--no-shipped","--directory="+directory]
 args.append_array(extra)
 var status:=OS.execute(OS.get_executable_path(),PackedStringArray(args),output,true)
 return {"status":status,"output":"\n".join(output)}
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var data: Dictionary={"ver":1,"state":{"tiles":[1,2,3]},"objs":[],"journal":[],"rng":[2,3]}
 for kind in ["malformed","missing_part","corrupt_part","missing_field","count_mismatch"]:
  var directory: String=OS.get_user_data_dir().path_join("compact-"+kind)
  DirAccess.make_dir_recursive_absolute(directory)
  write_blob(directory.path_join("valid.bin"),data)
  var name: String="0".repeat(64)+".bsc"
  var refs: Dictionary={"state":{"tiles":name},"parts":{"ver":name,"objs":name,"journal":name,"rng":name}}
  if kind=="malformed": write_blob(directory.path_join("bad.bin"),{"state":{}},true)
  elif kind=="missing_field": write_blob(directory.path_join("bad.bin"),{"state":{},"parts":{}},true)
  elif kind in ["missing_part","corrupt_part"]:
   write_blob(directory.path_join("bad.bin"),refs,true)
   if kind=="corrupt_part": write_blob(directory.path_join(name),["wrong hash"])
  var before:=snapshot(directory)
  var result:=invoke(directory,["--expected=4"] if kind=="count_mismatch" else [])
  ok(result.status!=0 and result.output.contains("COMPACT_CACHE FAIL"),kind+" fails closed")
  ok(snapshot(directory)==before,kind+" leaves every input unchanged")
 var directory: String=OS.get_user_data_dir().path_join("compact-valid")
 DirAccess.make_dir_recursive_absolute(directory)
 write_blob(directory.path_join("valid.bin"),data)
 var result:=invoke(directory,["--expected=1"])
 ok(result.status==0 and result.output.contains("verified=1"),"valid raw cache compacts")
 var before:=snapshot(directory)
 result=invoke(directory,["--expected=1","--check-only"])
 ok(result.status==0 and snapshot(directory)==before,"read-only preflight validates retained compact parts")
 result=invoke(directory,["--expected=1"])
 ok(result.status==0 and snapshot(directory)==before,"recompacting reused cache preserves referenced chunks")
 print("LAUNCH_CACHE_COMPACT_CHECK ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
