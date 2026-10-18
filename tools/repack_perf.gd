extends SceneTree
# Reuse a frozen release pack's payloads, replacing only diagnostic scripts.
func _initialize():
	var args:=OS.get_cmdline_user_args()
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not ProjectSettings.load_resource_pack(spec.base): quit(1); return
	var packer:=PCKPacker.new()
	if packer.pck_start(spec.output)!=OK: quit(1); return
	for path: String in spec.files:
		var source: String=spec.replacements.get(path,"res://"+path)
		if packer.add_file("res://"+path,source)!=OK: push_error(path); quit(1); return
	for path: String in spec.replacements:
		if path not in spec.files:
			if packer.add_file("res://"+path,spec.replacements[path])!=OK: quit(1); return
	if packer.flush()!=OK: quit(1); return
	print("PERF_REPACK PASS ",spec.output); quit()
