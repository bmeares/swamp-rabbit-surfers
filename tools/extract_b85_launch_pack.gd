extends SceneTree
# Isolated QA staging only: copy resources out of an immutable review PCK.
var copied:=0
var destination:=""
func _initialize():call_deferred("run")
func copy_directory(path: String):
 var directory:=DirAccess.open(path)
 if directory==null:return
 directory.include_hidden=true
 for name in directory.get_directories():copy_directory(path.path_join(name))
 for name in directory.get_files():
  if name=="project.binary":continue
  var source:=path.path_join(name);var target:=destination.path_join(source.trim_prefix("res://"))
  DirAccess.make_dir_recursive_absolute(target.get_base_dir())
  var file:=FileAccess.open(target,FileAccess.WRITE)
  if file==null:push_error("Cannot stage "+target);quit(1);return
  file.store_buffer(FileAccess.get_file_as_bytes(source));file.close();copied+=1
func run():
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--destination="):destination=argument.trim_prefix("--destination=")
 if destination=="":quit(64);return
 copy_directory("res://")
 print("LAUNCH85_EXTRACT files=",copied," destination=",destination)
 quit(0)
