# b36 FIXES: compile the scripts FIXES touches with the project's autoloads present (run: godot --headless --path game -s ../tools/b36_parse.gd).
extends SceneTree
func _initialize():
	var bad := 0
	for f in ["res://ui/collection_screen.gd", "res://ui/map_screen.gd", "res://ui/map_overlay.gd", "res://ui/menus.gd", "res://ui/mission_guide.gd",
			"res://crowd/traffic.gd", "res://crowd/crowd.gd", "res://crowd/trolley.gd", "res://world/falls_tower_roof.gd", "res://world/world_builder.gd",
			"res://world/falls_district.gd", "res://world/terrain.gd", "res://main.gd", "res://player/player.gd", "res://net/net.gd", "res://ui/hud.gd",
			"res://world/landmark_skirts.gd", "res://ui/controller_ui.gd"] + Array(OS.get_cmdline_user_args()):
		if not ResourceLoader.exists(f): continue
		var s = load(f)
		var ok: bool = s != null and s.can_instantiate()
		print(("OK   " if ok else "FAIL ") + f)
		if not ok: bad += 1
	quit(bad)
