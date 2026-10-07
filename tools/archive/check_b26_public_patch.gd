extends SceneTree
func _initialize():
 var c=JSON.parse_string(FileAccess.get_file_as_string("/tmp/srs-b26-patch-case.json"))
 var ok:bool=load("res://update/patcher.gd").reconstruct(c.patch,c.base,"/tmp/srs-b26-android-reconstructed.zip",c.meta,c.target)
 print("PUBLIC_ANDROID_PATCH ","PASS" if ok else "FAIL")
 DirAccess.remove_absolute("/tmp/srs-b26-android-reconstructed.zip")
 quit(0 if ok else 1)
