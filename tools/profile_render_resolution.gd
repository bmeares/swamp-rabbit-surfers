# P21 same-process Main Street Low benchmark at 1280x720 output. The 3D
# viewport alone changes resolution; the camera, source and UI stay fixed.
# From game/: godot --path . --resolution 1280x720 -s ../tools/profile_render_resolution.gd -- --out=/abs/path
extends SceneTree

var out := ""
var main: Node
var rider: Node3D
var world: Node3D

func _frames(count: int) -> void:
	for i in count: await process_frame

func _idle() -> bool:
	return world.stream_pending() == 0 and world._glb_req.is_empty() and world._dt_fill_q.is_empty() and world._save_q.is_empty()

func _settle() -> bool:
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if _idle(): break
	await _frames(90)
	return _idle()

func _pose() -> void:
	main.env.load_state({"season": "fall", "hour": 12.5, "frozen": true})
	var a := Vector2(186.0, -560.0)
	var eye: Vector3 = main.ground(a + Vector2(4.5, 0.0)) + Vector3.UP * 1.7
	var look: Vector3 = main.ground(Vector2(149.2, -461.6)) + Vector3.UP * 4.0
	var f: Vector2 = Vector2(look.x - eye.x, look.z - eye.z).normalized()
	rider.parked = true
	rider.mode = "walk"
	rider.speed = 0.0
	rider.velocity = Vector3.ZERO
	rider.global_position = main.ground(a + Vector2(-f.y, f.x) * 6.0) + Vector3.UP * 0.1
	if rider.visual: rider.visual.visible = false
	rider.cam.fov = 65.0
	rider.cam.global_transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	rider.cam.make_current()

func _measure(choice: String) -> Dictionary:
	main.env.set_render_resolution(choice)
	await _frames(45)
	var settled: bool = await _settle()
	var vp := root.get_viewport()
	var dts: Array[float] = []
	var draws := 0.0
	var primitives := 0.0
	var last := Time.get_ticks_usec()
	for i in 180:
		await process_frame
		var now := Time.get_ticks_usec()
		dts.append(float(now - last) / 1000.0)
		last = now
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	dts.sort()
	var mean_ms := 0.0
	for dt in dts: mean_ms += dt / dts.size()
	var p95_ms: float = dts[mini(dts.size() - 1, int(dts.size() * 0.95))]
	var image: Image = vp.get_texture().get_image()
	var png_path := out.path_join("main_street_%s.png" % choice.to_lower())
	var image_rc: int = image.save_png(png_path)
	var result := {"choice": choice, "frames": dts.size(), "fps_mean": snappedf(1000.0 / mean_ms, 0.1),
		"fps_p95_frame": snappedf(1000.0 / p95_ms, 0.1), "mean_ms": snappedf(mean_ms, 0.01), "p95_ms": snappedf(p95_ms, 0.01),
		"mean_draws": snappedf(draws / dts.size(), 1.0), "mean_primitives": snappedf(primitives / dts.size(), 1.0),
		"window_px": [main.get_window().size.x, main.get_window().size.y], "image_px": [image.get_width(), image.get_height()],
		"internal_h": snappedf(main.get_window().size.y * vp.scaling_3d_scale, 1.0),
		"scale": snappedf(vp.scaling_3d_scale, 0.0001), "mode": vp.scaling_3d_mode, "idle": settled and _idle(),
		"stream_pending": world.stream_pending(), "png_rc": image_rc}
	print("P21_PROFILE ", JSON.stringify(result))
	return result

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out.is_empty(): out = ProjectSettings.globalize_path("res://").path_join("../build/p21-render-resolution")
	DirAccess.make_dir_recursive_absolute(out)
	var env_script = load("res://world/env.gd")
	env_script.save_quality("Low")
	env_script.save_render_resolution("Auto")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.content_scale_size = Vector2i(1280, 720)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var deadline := Time.get_ticks_msec() + 120000
	while (main.menus == null or main.menus.title_ui == null) and Time.get_ticks_msec() < deadline:
		await process_frame
	if main.menus == null or main.menus.title_ui == null:
		printerr("P21_PROFILE_FAIL title timeout")
		quit(2)
		return
	await main.begin(false)
	rider = main.me()
	world = main.get_node("World")
	if rider == null or rider.cam == null:
		printerr("P21_PROFILE_FAIL rider/camera missing")
		quit(2)
		return
	_pose()
	var results := []
	for choice in ["Auto", "720p", "480p"]:
		results.append(await _measure(choice))
	# The parked photo pose intentionally fades the play HUD. Show the real
	# pause Settings selector for a separate native-UI legibility still.
	main.menus.open_pause()
	await _frames(4)
	var selector: Control = main.menus.pause_ui.find_child("RenderResolution", true, false) as Control
	if selector: selector.grab_focus()  # ScrollContainer follows focus to Display
	await _frames(8)
	var ui_image: Image = root.get_viewport().get_texture().get_image()
	var ui_rc: int = ui_image.save_png(out.path_join("main_street_480p_settings_ui.png"))
	var ui_visible: bool = selector != null and selector.is_visible_in_tree() and selector.get_global_rect().intersects(Rect2(Vector2.ZERO, root.content_scale_size))
	print("P21_UI choice=480p selector_visible=%s logical_canvas=%s image_px=%s png_rc=%d" % [
		ui_visible, root.content_scale_size, ui_image.get_size(), ui_rc])
	var output := {"source_pose": "render_stills.main_street_day", "quality": "Low", "output_requested": [1280, 720],
		"window_mode": DisplayServer.window_get_mode(), "vsync": DisplayServer.window_get_vsync_mode(),
		"renderer": RenderingServer.get_current_rendering_method(), "results": results,
		"ui_settings": {"selector_visible": ui_visible, "image_px": [ui_image.get_width(), ui_image.get_height()], "png_rc": ui_rc}}
	FileAccess.open(out.path_join("p21-profile.json"), FileAccess.WRITE).store_string(JSON.stringify(output, "\t"))
	var ok := results.all(func(row): return row.idle and row.png_rc == OK and row.image_px == row.window_px)
	ok = ok and ui_visible and ui_rc == OK and [ui_image.get_width(), ui_image.get_height()] == results[-1].window_px
	print("P21_PROFILE_RESULT %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
