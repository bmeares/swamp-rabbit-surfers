# Parses game/export_presets.cfg and asserts 4 presets, each including *.json and *.bin (heightmap).
extends SceneTree

func _initialize():
	var c := ConfigFile.new()
	var err := c.load("res://export_presets.cfg")
	var names := []
	for sct in c.get_sections():
		if not sct.ends_with("options") and c.get_value(sct, "include_filter", "") == "*.json,*.bin":
			names.append(c.get_value(sct, "name"))
	print("presets=%s parse_err=%d" % [names, err])
	var ok := err == OK and names.size() == 4
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
