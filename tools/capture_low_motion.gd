# Two 60 fps Low-tier motion strips for visual review of rider/camera and street life.
# Run with a visible renderer and --fixed-fps 60; JPGs are assembled into MP4 later.
extends SceneTree

const FRAMES := 180
var out := "../build/low-motion"
var actors_only := false

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--actors-only":
			actors_only = true
	load("res://world/env.gd").save_quality("Low")
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("run")

func capture(prefix: String):
	var drawn_first := -1
	var drawn_last := -1
	var physics_first := Engine.get_physics_frames()
	for i in FRAMES:
		await RenderingServer.frame_post_draw
		var drawn := Engine.get_frames_drawn()
		if drawn_first < 0: drawn_first = drawn
		if drawn_last >= 0 and drawn <= drawn_last:
			push_error("duplicate render frame in %s: %d" % [prefix, drawn])
			quit(1)
			return
		drawn_last = drawn
		var img: Image = root.get_viewport().get_texture().get_image()
		var file := "%s/%s_%04d.jpg" % [out, prefix, i]
		var err := img.save_jpg(file, 0.88)
		if err != OK:
			push_error("capture failed %s: %s" % [file, err])
			quit(1)
			return
	print("MOTION capture=%s frames=%d drawn=%d..%d physics=%d..%d" % [prefix, FRAMES,
		drawn_first, drawn_last, physics_first, Engine.get_physics_frames()])

func run():
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	while main.get_node_or_null("World") == null or main.me() == null:
		await process_frame
	main.menus.hide_title()
	main.env.set_season("fall")
	main.env.set_hour(12.5)
	var p: CharacterBody3D = main.me()
	var at := Vector2(186.0, -560.0)
	var toward := Vector2(149.2, -461.6)
	var heading := (toward - at).normalized()
	p.global_position = main.ground(at) + Vector3.UP * 0.7
	p.rotation.y = atan2(-heading.x, -heading.y)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.mode = "bike"
	p.parked = false
	p.free_play = true
	p.visual.visible = true
	p.cam.current = true
	var w: Node = main.get_node("World")
	for i in 240: await process_frame
	var deadline := Time.get_ticks_msec() + 25000
	while w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	print("MOTION start source=%s ticks=%d cap=%d interpolation=%s pending=%d" % [
		main.env.quality, Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame,
		physics_interpolation, w.stream_pending()])
	if main.env.quality != "Low" or Engine.physics_ticks_per_second != 30 or not physics_interpolation:
		push_error("Low physics mode not active")
		quit(1)
		return
	if not actors_only:
		Input.action_press("move_forward")
		await capture("bike")
		Input.action_release("move_forward")
	var crowd: Node = root.get_node("Crowd")
	crowd.fixed = {"hour": 18.5, "day": 2, "season": "spring"}
	crowd.census(true)
	var walkers: Array = crowd.agents.filter(func(a): return a.type == "ped" and a.kind == "sidewalk" and a.v > 0.5)
	if walkers.is_empty():
		push_error("No moving pedestrian in downtown census")
		quit(1)
		return
	walkers.sort_custom(func(a, b): return a.xz.distance_squared_to(at) < b.xz.distance_squared_to(at))
	var chosen: Dictionary = walkers[0]
	p.global_position = main.ground(chosen.xz) + Vector3(3.0, 0.7, 2.0)
	for i in 45: await physics_frame
	print("MOTION npc target=%s node=%s player=%s" % [chosen.xz, chosen.node != null, p.global_position])
	if chosen.node == null:
		push_error("Moving NPC did not instantiate near player")
		quit(1)
		return
	var street_cam := Camera3D.new()
	street_cam.fov = 60.0
	root.add_child(street_cam)
	var npc: Node3D = chosen.node
	var npc_pos: Vector3 = npc.global_position
	var toward_street: Vector2 = (at - chosen.xz).normalized()
	street_cam.global_position = npc_pos + Vector3(toward_street.x * 5.0, 2.3, toward_street.y * 5.0)
	street_cam.look_at(npc_pos + Vector3.UP * 1.0)
	street_cam.current = true
	for i in 5: await process_frame
	await capture("npc")
	p.global_position = main.ground(Vector2(186.0, -560.0)) + Vector3.UP * 0.7
	crowd.traffic.census(true, Vector2(p.global_position.x, p.global_position.z))
	for i in 45: await physics_frame
	var cars: Array = crowd.traffic.cars.filter(func(c): return c.node != null and c.v > 0.1)
	print("MOTION traffic total=%d nodes=%d moving_nodes=%d player=%s" % [crowd.traffic.cars.size(),
		crowd.traffic.cars.filter(func(c): return c.node != null).size(), cars.size(), p.global_position])
	if cars.is_empty():
		push_error("No moving car model in downtown census")
		quit(1)
		return
	cars.sort_custom(func(a, b): return a.v > b.v)
	var car: Node3D = cars[0].node
	var car_pos: Vector3 = car.global_position
	street_cam.global_position = car_pos + Vector3(8.0, 3.0, 8.0)
	street_cam.look_at(car_pos + Vector3.UP * 1.0)
	for i in 5: await process_frame
	await capture("traffic")
	print("MOTION PASS frames=%d output=%s" % [FRAMES * (2 if actors_only else 3), out])
	quit(0)
