# Title -> Continue -> pause menu -> quit to title, headless: the title has its five items over the built
# world (no title camera without a GPU), the loading screen shows a tips.json tip, Continue spawns the
# rider, Esc pauses, the Midnight preset + freeze hold the clock, the season picker re-tints foliage and
# survives save/load, lamps light near the rider at 23:00 but not at 12:00, windows only at night,
# Quit to title removes the rider. Backs up and restores user://save.json.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_ui.gd
extends SceneTree

var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await process_frame

func tap(action: String):
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)
	await process_frame

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	FileAccess.open("user://save.json", FileAccess.WRITE).store_string(JSON.stringify({"bucks": 5, "owned": [], "found": []}))
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tips: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips.map(func(t): return t.text)
	var load_tip: String = main.menus.get_node("Loading/Tip").text.get_slice("\n\n", 1) if main.menus.has_node("Loading/Tip") else ""
	ok("loading", tips.has(load_tip), "tip: " + load_tip.left(60))
	var t := 0
	while main.menus.title_ui == null and t < 600:
		await process_frame
		t += 1
	var items: Array = main.menus.title_ui.find_children("*", "Button", true, false).filter(func(b): return b.get_class() == "Button").map(func(b): return b.text) if main.menus.title_ui else []
	ok("title", items == ["Continue", "New Game", "Wardrobe", "Settings", "Quit"] and main.me() == null and main.env.hour == 18.5,
		"items %s over the built world, golden hour %.1f, title camera=%s (headless: none)" % [items, main.env.hour, main.menus.title_cam])
	var vfr: Transform3D = main.get_node("World").landmarks.liberty_bridge.global_transform
	var want_at: Vector3 = vfr * Vector3(-7, 1.75, 1)
	var exp_up: float = main.env.world_env.environment.tonemap_exposure
	ok("vista", main.menus.cam_base.origin.distance_to(want_at) < 0.01 and main.menus.vista.get("camera", {}).get("vertical_fov_degrees") == 38 and main.menus._base_exposure > 0.0 and exp_up > main.menus._base_exposure and main.env.season == "fall",
		"title pose from menu_vista.json at %s (want %s), FOV 38, exposure %.2f -> %.2f, %s %.1f h" % [main.menus.cam_base.origin.snappedf(0.01), want_at.snappedf(0.01), main.menus._base_exposure, exp_up, main.env.season, main.env.hour])
	main.menus.title_ui.find_child("Continue", true, false).pressed.emit()
	t = 0
	while main.me() == null and t < 600:
		await process_frame
		t += 1
	await frames(70)
	var p: Node3D = main.me()
	ok("continue", p != null and main.menus.title_ui == null and not main.menus.has_node("Loading"), "rider spawned=%s title gone=%s" % [p != null, main.menus.title_ui == null])
	await tap("pause")
	ok("pause", paused and main.menus.pause_ui != null, "paused=%s menu=%s" % [paused, main.menus.pause_ui != null])
	main.menus.pause_ui.find_child("Midnight", true, false).pressed.emit()
	main.menus.freeze.button_pressed = true
	var h0: float = main.env.hour
	paused = false  # the clock would run if unpaused: frozen must hold it
	await frames(120)
	ok("time", h0 == 0.0 and main.env.hour == 0.0 and main.env.frozen, "Midnight preset -> %.2f, frozen after 120 frames -> %.2f" % [h0, main.env.hour])
	paused = true
	main.menus.season_pick.select(3)
	main.menus.season_pick.item_selected.emit(3)
	var rm: ShaderMaterial = main.get_node("World").foliage_mats.get("res://assets/v2/foliage/red_maple_mature.glb")
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var env2: Node3D = load("res://world/env.gd").new()
	env2.load_state(saved.get("time"))
	ok("season", main.env.season == "winter" and rm.get_shader_parameter("thin") > 0.0 and env2.season == "winter" and env2.frozen,
		"winter: red maple thin=%.2f; save.json time=%s -> reloaded season=%s" % [rm.get_shader_parameter("thin"), saved.get("time"), env2.season])
	env2.free()
	main.menus.close_pause()
	# night lighting around the rider on the Liberty Bridge
	p.global_position = main.lm.liberty_bridge + Vector3.UP
	var w: Node3D = main.get_node("World")
	main.env.set_hour(23.0)
	await frames(20)  # the lamp pool re-targets every 0.25 s
	var lit_night: int = w.lit_lamps
	var win_night := w.find_children("buildings_*", "MeshInstance3D", true, false).filter(func(g): return g.material_overlay != null).size()
	main.env.set_hour(12.0)
	await frames(3)
	ok("night", lit_night > 0 and w.lit_lamps == 0 and win_night > 0 and not w.night_on and main.env.night == 0.0,
		"lamps lit near the bridge 23:00=%d 12:00=%d; window overlays at night=%d, by day night uniform=%.1f" % [lit_night, w.lit_lamps, win_night, main.env.night])
	main.to_title()
	await frames(2)
	ok("to_title", main.me() == null and main.menus.title_ui != null, "rider removed, title back")
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
