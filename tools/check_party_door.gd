extends SceneTree
## The way from the title into Party Mode and back, on the real scenes: who presses is the first guest, the title comes up
## normally again (no film, no question, music, working controllers), a story starts after it, a party after that, several times,
## without anything growing, and neither saves nor settings are touched.
##   godot [--headless] --path game -s ../tools/check_party_door.gd -- [--rounds=3] [--no-story] [--party] --no-opening
## With --party on the command line the game must go straight to the party, once.
const QUIET := ["Interact", "Crowd", "Weather", "Events", "Bench", "ControllerUI", "Audio"]
var fails := 0
var rows := []

func _initialize():
	root.size = Vector2i(1280, 800)
	run.call_deferred()

func check(ok: bool, what: String):
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok: fails += 1

func arg(n: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.substr(n.length() + 3)
	return or_else

func nap(s: float): await create_timer(s, true, false, true).timeout

func until(f: Callable, secs := 60.0) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await process_frame
	return false

func scene_is(path: String) -> bool: return current_scene != null and current_scene.scene_file_path == path

func at_title() -> bool: return scene_is("res://main.tscn") and current_scene.menus != null and is_instance_valid(current_scene.menus.title_ui)

func pad(b: int, device: int):
	for on in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = device; e.button_index = b; e.pressed = on
		Input.parse_input_event(e)
		await nap(.08)

func press_key(k: int):
	for on in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k; e.physical_keycode = k; e.pressed = on
		Input.parse_input_event(e)
		await nap(.08)

# everything a story or the settings own on the disk
func disk() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("user://"):
		if not f.begins_with("party_"): out[f] = FileAccess.get_md5("user://" + f)
	return out

func window_look() -> Dictionary:
	var v := root.get_viewport()
	return {"taa": v.use_taa, "occlusion": v.use_occlusion_culling, "lamps": v.positional_shadow_atlas_size, "aa": v.screen_space_aa,
		"scale": v.scaling_3d_scale, "mode": v.scaling_3d_mode, "off": v.disable_3d,
		"edges": [v.msaa_3d, v.mesh_lod_threshold] if DisplayServer.get_name() != "headless" else [],  # world/env.gd, only with a picture
		"ticks": Engine.physics_ticks_per_second, "steps": Engine.max_physics_steps_per_frame, "smooth": physics_interpolation, "time": Engine.time_scale, "paused": paused,
		"helpers": QUIET.map(func(n): return root.get_node(n).process_mode if root.has_node(n) else -1)}

func weigh(what: String) -> Dictionary:
	for i in 30: await process_frame
	var r := {"at": what, "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), "resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"mb": snappedf(OS.get_static_memory_usage() / 1048576.0, .1)}
	rows.append(r)
	print("WEIGHT ", r)
	return r

func party_and_back(device: int, look: Dictionary, n: int):
	var files := disk()
	var t := Time.get_ticks_msec()
	var b: Button = current_scene.menus.title_ui.find_child("PartyMode", true, false)
	check(b != null, "round %d: the title has its button" % n)
	if b == null: return
	if not b.is_visible_in_tree(): current_scene.menus.title_ui.find_child("Play", true, false).pressed.emit(); await nap(.4)
	for i in 40:              # on a busy computer the page may still be setting its own focus
		b.grab_focus()
		await nap(.05)
		if i > 3 and root.gui_get_focus_owner() == b: break
	if device >= 0: await pad(JOY_BUTTON_A, device)
	elif device == -1: await press_key(KEY_ENTER)
	else:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT; e.position = b.get_global_rect().get_center(); e.global_position = e.position
		for on in [true, false]: e.pressed = on; root.push_input(e.duplicate(), true); await nap(.05)
	var got := await until(func(): return scene_is("res://games/show.tscn"), 30)
	check(got, "round %d: the party opens (%d ms)" % [n, Time.get_ticks_msec() - t])
	if not got: print("STUCK focus=", root.gui_get_focus_owner(), " leaving=", current_scene.get("leaving") if current_scene else null, " rider=", current_scene.me() if current_scene and current_scene.has_method("me") else null, " door=", root.has_node("PartyDoor"))
	if not got: return
	check(load("res://games/lobby.gd").opener == device or current_scene.seats.any(func(s): return s.device == device), "round %d: whoever pressed is the first guest (device %d)" % [n, device])
	check(not root.has_node("Main"), "round %d: the city is gone" % n)
	await until(func(): return not root.has_node("PartyDoor"), 5)
	check(not root.has_node("PartyDoor"), "round %d: the door has closed behind them" % n)
	var left := []
	for h in ["Crowd", "Events", "Weather", "Interact"]:
		if root.has_node(h): left.append_array(root.get_node(h).find_children("*", "GeometryInstance3D", true, false).filter(func(g): return g.is_visible_in_tree()).map(func(g): return str(g.get_path())))
	check(left.is_empty(), "round %d: nobody of the city stands in the party %s" % [n, str(left.slice(0, 5))])
	await nap(1.5)
	await weigh("party %d" % n)
	current_scene.leave()
	t = Time.get_ticks_msec()
	check(await until(at_title, 60), "round %d: the title is back (%d ms)" % [n, Time.get_ticks_msec() - t])
	await nap(1.5)
	is_title("round %d" % n, look)
	check(disk() == files, "round %d: saves and settings are untouched" % n)

func is_title(what: String, look: Dictionary):
	var m := current_scene
	check(m.me() == null and not m.has_node("World") and not m.begin_pending and not m.leaving, what + ": a title at rest")
	check(not (m.cutscenes and m.cutscenes.active()) and not m.menus.title_ui.has_node("ModeChoice"), what + ": no film and no question")
	check(root.gui_get_focus_owner() != null, what + ": a controller finds a button (%s)" % str(root.gui_get_focus_owner()))
	if not look.is_empty():
		var now := window_look()
		var other := look.keys().filter(func(k): return look[k] != now[k])
		check(other.is_empty(), what + ": the window looks as before %s" % str(other.map(func(k): return [k, look[k], now[k]])))
	var music: Node = root.get_node("Audio").get("music")
	print("MUSIC ", music, " ", music.get("cur") if music else "")

func run():
	change_scene_to_file("res://main.tscn")
	var straight := "--party" in OS.get_cmdline_user_args()
	if straight:
		check(await until(func(): return scene_is("res://games/show.tscn"), 40), "--party goes straight to the party (%d ms)" % Time.get_ticks_msec())
		await until(func(): return not root.has_node("PartyDoor"), 5)
		await nap(2)
		current_scene.leave()
	check(await until(at_title, 60), "the title is there")
	await nap(2.5)
	is_title("title", {})
	var look := window_look()
	print("LOOK ", look)
	await weigh("title")
	var devices := [0, -1, -9, 3, 0, 0]
	var rounds := int(arg("rounds", "3"))
	for i in rounds:
		await party_and_back(devices[i % devices.size()], look, i + 1)
		if not at_title(): break
		await weigh("title %d" % (i + 1))
	if rounds >= 3:
		var a: Dictionary = rows.filter(func(r): return r.at == "title 1")[0]
		var z: Dictionary = rows.filter(func(r): return r.at == "title %d" % rounds)[0]
		var per := float(z.objects - a.objects) / (rounds - 1)
		check(per < 60 and z.orphans <= a.orphans, "nothing grows: %+.0f objects, %+d orphans a visit" % [per, z.orphans - a.orphans])
	if "--no-story" not in OS.get_cmdline_user_args() and at_title():
		current_scene.menus.start_new_game(1, "story", 0, load("res://player/player.gd").normalize({}))
		check(await until(func(): return current_scene and current_scene.get("world_ready") and current_scene.me() != null and not current_scene.begin_pending, 150), "a story starts after the parties")
		await nap(2)
		await weigh("story")
		current_scene.begin_party(0)
		check(not current_scene.leaving, "no party out of a running game")
		current_scene.to_title()
		check(await until(func(): return at_title() and current_scene.me() == null, 60), "back on the title from the story")
		await nap(3)
		print("LOOK ", window_look())
		await weigh("title after story")
		await party_and_back(0, {}, 9)
		await weigh("title after story and party")
	print("PARTY_DOOR %s failures=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
