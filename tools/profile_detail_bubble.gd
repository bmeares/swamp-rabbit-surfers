# Paired Low GPU profile for the central detail bubble. Runs the real main scene
# at two eye-level poses and two moving player modes with the same source/camera.
# From game/: godot --path . --resolution 1280x720 -s ../tools/profile_detail_bubble.gd -- --out=/abs/path
extends SceneTree

var out := ""
var main: Node
var p: Node3D
var world: Node3D

func _frames(n: int) -> void:
	for _i in n:
		await process_frame

func _settle() -> void:
	var deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if world.stream_pending() == 0 and world._glb_req.is_empty() and world._dt_fill_q.is_empty() and world._save_q.is_empty():
			break
	await _frames(90)

func _pose(xz: Vector2, look_xz: Vector2) -> void:
	p.parked = false
	p.mode = "walk"
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.global_position = main.ground(xz) + Vector3.UP * 0.1
	var eye: Vector3 = main.ground(xz) + Vector3.UP * 1.7
	var look: Vector3 = main.ground(look_xz) + Vector3.UP * 3.0
	p.cam.global_transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	p.cam.make_current()
	if p.visual:
		p.visual.visible = false

func _measure(name: String, frames_n: int) -> Dictionary:
	var dts: Array = []
	var draws: Array = []
	var primitives: Array = []
	var radii: Array = []
	var speeds: Array = []
	var start: Vector3 = p.global_position
	var last := Time.get_ticks_usec()
	for _i in frames_n:
		await process_frame
		var now := Time.get_ticks_usec()
		dts.append((now - last) / 1000.0)
		last = now
		draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		radii.append(float(main.get("detail_radius_m")) if main.get("detail_radius_m") != null else -1.0)
		speeds.append(float(p.speed))
	dts.sort()
	var mean_dt := 0.0
	var mean_draws := 0.0
	var mean_primitives := 0.0
	for v in dts:
		mean_dt += float(v) / frames_n
	for v in draws:
		mean_draws += float(v) / frames_n
	for v in primitives:
		mean_primitives += float(v) / frames_n
	var result := {"scenario": name, "frames": frames_n,
		"fps": snappedf(1000.0 / mean_dt, 0.1),
		"mean_ms": snappedf(mean_dt, 0.01),
		"p95_ms": snappedf(dts[mini(dts.size() - 1, int(dts.size() * 0.95))], 0.01),
		"mean_draws": snappedf(mean_draws, 1.0),
		"mean_primitives": snappedf(mean_primitives, 1.0),
		"radius_start_m": radii[0], "radius_end_m": radii[-1],
		"radius_min_m": radii.min(), "radius_max_m": radii.max(),
		"speed_start_mps": speeds[0], "speed_end_mps": speeds[-1],
		"distance_m": snappedf(start.distance_to(p.global_position), 0.1),
		"stream_pending": world.stream_pending()}
	print("DETAIL_PROFILE ", JSON.stringify(result))
	var image: Image = root.get_viewport().get_texture().get_image()
	image.save_png(out.path_join(name + ".png"))
	return result

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if out.is_empty():
		out = ProjectSettings.globalize_path("res://").path_join("../build/detail-profile")
	DirAccess.make_dir_recursive_absolute(out)
	var env_script = load("res://world/env.gd")
	env_script.save_quality("Low")
	if env_script.has_method("save_render_resolution"):
		env_script.save_render_resolution("Auto")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.content_scale_size = Vector2i(1280, 720)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var n := 0
	while (main.menus == null or main.menus.title_ui == null) and n < 30000:
		await process_frame
		n += 1
	if n == 30000:
		printerr("DETAIL_PROFILE_FAIL title timeout")
		quit(2)
		return
	await main.begin(false)
	p = main.me()
	world = main.get_node("World")
	if p == null:
		printerr("DETAIL_PROFILE_FAIL player missing")
		quit(2)
		return
	main.env.load_state({"season": "fall", "hour": 12.5, "frozen": true})
	var results := []
	_pose(Vector2(186.0, -560.0), Vector2(149.2, -461.6))
	await _settle()
	results.append(await _measure("main_foot", 180))
	_pose(Vector2(58.0, 62.0), Vector2(8.0, 30.0))
	await _settle()
	results.append(await _measure("falls_foot", 180))
	p.global_position = main.ground(Vector2(186.0, -560.0)) + Vector3.UP * 0.2
	p.rotation.y = atan2(36.8, -98.4)
	p.mode = "bike"
	p.parked = true
	if p.visual:
		p.visual.visible = true
	await _settle()
	p.parked = false
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(45)
	results.append(await _measure("main_fast_bike", 300))
	Input.action_release("move_forward")
	Input.action_release("sprint")
	p.global_position = main.ground(Vector2(165.0, -500.0)) + Vector3.UP * 30.0
	p.mode = "jetpack"
	p.parked = true
	p.free_play = true
	await _settle()
	p.parked = false
	Input.action_press("move_forward")
	Input.action_press("jump")
	await _frames(45)
	results.append(await _measure("downtown_jetpack", 300))
	Input.action_release("move_forward")
	Input.action_release("jump")
	var file := FileAccess.open(out.path_join("detail-profile.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"results": results}, "\t"))
	file.close()
	quit()
