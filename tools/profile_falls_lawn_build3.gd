# One pinned, warm Falls lawn profile on rog. Visibility changes are diagnostic
# within the same launch; they do not modify the game source or collisions.
extends SceneTree

const EYE_XZ := Vector2(58.0, 62.0)
const LOOK_XZ := Vector2(8.0, 30.0)
const FRAMES := 90
var out := ""
var main: Node
var world: Node3D
var player: Node3D
var control_no_player_physics := false
var baseline_only := false
var legacy_baseline_only := false

func _frames(n: int) -> void:
	for i in n: await process_frame

func _sample(label: String) -> Dictionary:
	await _frames(10)
	var dt := []
	var process_ms := []
	var physics_ms := []
	var draws := []
	var tris := []
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		dt.append(float(now-last)/1000.0)
		last = now
		process_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS))*1000.0)
		physics_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))*1000.0)
		draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		tris.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	dt.sort()
	var mean := 0.0
	var proc_mean := 0.0
	var phys_mean := 0.0
	var draws_mean := 0.0
	var tris_mean := 0.0
	for x in dt: mean += x/FRAMES
	for x in process_ms: proc_mean += x/FRAMES
	for x in physics_ms: phys_mean += x/FRAMES
	for x in draws: draws_mean += x/FRAMES
	for x in tris: tris_mean += x/FRAMES
	var row := {"label":label,"frames":FRAMES,"mean_ms":mean,"fps":1000.0/mean,
		"p95_ms":dt[int(FRAMES*0.95)],"process_ms":proc_mean,"physics_ms":phys_mean,
		"draws":draws_mean,"primitives":tris_mean,"stream_pending":world.stream_pending(),
		"player_xyz":[player.global_position.x,player.global_position.y,player.global_position.z],
		"player_finite":player.global_position.is_finite(),
		"velocity_finite":player.velocity.is_finite(),
		"detail_radius_m":main.get("detail_radius_m")}
	print("FALLS_BUILD3 ",JSON.stringify(row))
	return row

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg == "--control-no-player-physics": control_no_player_physics = true
		if arg == "--baseline-only": baseline_only = true
		if arg == "--legacy-baseline-only": legacy_baseline_only = true
	if out.is_empty(): out = ProjectSettings.globalize_path("res://../build/falls-build3-profile")
	DirAccess.make_dir_recursive_absolute(out)
	var env_script = load("res://world/env.gd")
	env_script.save_quality("Low")
	if env_script.has_method("save_render_resolution"):
		env_script.save_render_resolution("Auto")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280,720))
	root.content_scale_size = Vector2i(1280,720)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var attempts := 0
	while (main.menus == null or main.menus.title_ui == null) and attempts < 30000:
		await process_frame
		attempts += 1
	if attempts == 30000: quit(2); return
	await main.begin(false)
	player = main.me()
	world = main.get_node("World")
	if control_no_player_physics:
		player.set_physics_process(false)
	main.env.load_state({"season":"fall","hour":12.5,"frozen":true})
	player.parked = false
	player.mode = "walk"
	player.speed = 0.0
	player.velocity = Vector3.ZERO
	var ground: Vector3 = main.ground(EYE_XZ)
	print("FALLS_POSE_GROUND ",ground," finite=",ground.is_finite())
	player.global_position = ground+Vector3.UP*0.1
	var eye: Vector3 = main.ground(EYE_XZ)+Vector3.UP*1.7
	var look: Vector3 = main.ground(LOOK_XZ)+Vector3.UP*3.0
	player.cam.global_transform = Transform3D(Basis.looking_at(look-eye,Vector3.UP),eye)
	player.cam.make_current()
	if player.visual: player.visual.visible = false
	var deadline := Time.get_ticks_msec()+90000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if world.stream_pending() == 0 and world._glb_req.is_empty() and world._dt_fill_q.is_empty() and world._save_q.is_empty(): break
	await _frames(90)
	var rows := []
	rows.append(await _sample("baseline"))
	root.get_viewport().get_texture().get_image().save_png(out.path_join("before.png"))
	if legacy_baseline_only:
		var legacy := {"pose_eye_xz":[EYE_XZ.x,EYE_XZ.y],"rows":rows,"player_physics":true,
			"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
			"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
			"player_sha256":FileAccess.get_sha256("res://player/player.gd")}
		var lf := FileAccess.open(out.path_join("profile.json"),FileAccess.WRITE)
		lf.store_string(JSON.stringify(legacy,"\t"))
		lf.close()
		quit()
		return
	if control_no_player_physics:
		var control := {"pose_eye_xz":[EYE_XZ.x,EYE_XZ.y],"rows":rows,
			"player_physics":false,"ground_finite":ground.is_finite()}
		var cf := FileAccess.open(out.path_join("profile.json"),FileAccess.WRITE)
		cf.store_string(JSON.stringify(control,"\t"))
		cf.close()
		quit()
		return
	if baseline_only:
		var exception_on_walk: bool = player._falls_hole_terrain_rid.is_valid()
		var walk_start: Vector3 = player.global_position
		player.rotation.y = atan2(-4.0,-5.0)
		Input.action_press("move_forward")
		for i in 30: await physics_frame
		Input.action_release("move_forward")
		var walk_end: Vector3 = player.global_position
		var exception_after_walk: bool = player._falls_hole_terrain_rid.is_valid()
		var ordinary := Vector2(186.0,-560.0)
		player.global_position = main.ground(ordinary)+Vector3.UP*0.1
		player.velocity = Vector3.ZERO
		for i in 5: await physics_frame
		var exception_cleared: bool = not player._falls_hole_terrain_rid.is_valid()
		var checked := {"pose_eye_xz":[EYE_XZ.x,EYE_XZ.y],"rows":rows,"player_physics":true,
			"ground_finite":ground.is_finite(),"exception_on_walk":exception_on_walk,
			"walk_distance_m":Vector2(walk_start.x,walk_start.z).distance_to(Vector2(walk_end.x,walk_end.z)),
			"walk_end_finite":walk_end.is_finite(),"exception_after_walk":exception_after_walk,
			"exception_cleared_on_ordinary_ground":exception_cleared,
			"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
			"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
			"player_sha256":FileAccess.get_sha256("res://player/player.gd")}
		var bf := FileAccess.open(out.path_join("profile.json"),FileAccess.WRITE)
		bf.store_string(JSON.stringify(checked,"\t"))
		bf.close()
		print("FALLS_BUILD3_CHECK ",JSON.stringify(checked))
		quit(0 if exception_on_walk and exception_after_walk and exception_cleared and walk_end.is_finite() else 2)
		return
	var district: Node3D = world.find_child("FallsDistrict",true,false)
	if district:
		district.visible = false
		rows.append(await _sample("district_hidden"))
		district.visible = true
	var core: Node3D = world.get_node_or_null("falls_park")
	if core:
		var water: Node3D = core.find_child("water",true,false)
		if water:
			water.visible = false
			rows.append(await _sample("core_water_hidden"))
			water.visible = true
		core.visible = false
		rows.append(await _sample("core_hidden"))
		core.visible = true
	world.set_process(false)
	rows.append(await _sample("world_process_off"))
	world.set_process(true)
	var report := {"pose_eye_xz":[EYE_XZ.x,EYE_XZ.y],"pose_look_xz":[LOOK_XZ.x,LOOK_XZ.y],
		"quality":"Low","render_resolution":"Auto","output_px":[1280,720],"rows":rows,
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json")}
	var f := FileAccess.open(out.path_join("profile.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t"))
	f.close()
	quit()
