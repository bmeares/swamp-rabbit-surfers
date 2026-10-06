extends SceneTree
func _initialize():
	var failed:=0
	var worker=load("res://update/patcher.gd")
	for case in JSON.parse_string(FileAccess.get_file_as_string("/tmp/srs-b22-patch-cases.json")):
		var ok:bool=worker.reconstruct(case.patch,case.base,"/tmp/srs-b22-reconstructed.pck",case.meta,case.target)
		print("PATCH ","PASS " if ok==case.ok else "FAIL ",case.label)
		if ok!=case.ok:failed+=1
	DirAccess.remove_absolute("/tmp/srs-b22-reconstructed.pck")
	quit(1 if failed else 0)
