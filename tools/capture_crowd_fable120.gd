# Fixed-camera A/B for Fable #120: the same corner walker and Greenlink stop.
# Run twice on the same frozen builder, first with pre-fix Crowd/Content source.
extends SceneTree

const FRAMES := 120
var out := "../build/fable120"

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	load("res://world/env.gd").save_quality("Low")
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("run")

func _frame(path: String):
	await RenderingServer.frame_post_draw
	var image_: Image = root.get_viewport().get_texture().get_image()
	var err := image_.save_jpg(path, 0.88)
	if err != OK: push_error("capture %s failed: %s" % [path, err])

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
	var corner := Vector2(322.3, -648.6)
	p.global_position = main.ground(corner + Vector2(3.0, 2.0)) + Vector3.UP * 0.7
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.mode = "bike"
	p.parked = true
	p.free_play = true
	p.visual.visible = false
	var w: Node = main.get_node("World")
	for i in 240: await process_frame
	var deadline := Time.get_ticks_msec() + 25000
	while w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	if Engine.physics_ticks_per_second != 30 or not physics_interpolation or w.stream_pending() != 0:
		push_error("Low tier or stream settle failed")
		quit(1)
		return
	var crowd: Node = root.get_node("Crowd")
	crowd.fixed = {"hour": 18.5, "day": 2, "season": "spring"}
	crowd.clear()
	crowd._census_t = 999.0 # keep the exact same single walker in both captures
	var li := -1
	for i in crowd.lines.sidewalk.size():
		var l: Dictionary = crowd.lines.sidewalk[i]
		if l.len > 3.3 and l.len < 3.8 and l.pts[0].distance_to(Vector2(322.1, -647.0)) < 0.2:
			li = i
			break
	if li < 0:
		push_error("reference corner sidewalk not found")
		quit(1)
		return
	var line: Dictionary = crowd.lines.sidewalk[li]
	var a: Dictionary = crowd._agent("ped", "sidewalk", corner)
	a.kind = "sidewalk"; a.li = li; a.s = 2.0; a.dir = 1
	a.v0 = 1.3; a.v = 1.3; a.lane = 0.35
	var f: Vector2 = (line.pts[1] - line.pts[0]).normalized()
	a.xz = line.pts[0].lerp(line.pts[1], a.s / line.len) + Vector2(-f.y, f.x) * a.lane
	a.yaw = atan2(-f.x, -f.y)
	for i in 2: await physics_frame
	if a.node == null:
		push_error("corner walker visual did not instantiate")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.fov = 60.0
	root.add_child(camera)
	camera.global_position = main.ground(Vector2(318.14, -645.90)) + Vector3.UP * 2.46
	camera.look_at(main.ground(corner) + Vector3.UP * 1.16)
	camera.current = true
	for i in 5: await process_frame
	var first := -1
	var last := -1
	var max_step := 0.0
	var max_yaw := 0.0
	var prior: Vector2 = a.xz
	var prior_yaw: float = a.yaw
	var min_gap := INF
	var pole := Vector2(322.5, -648.7)
	var nearby_props := []
	var prop_radius := {"lamp_post":0.15, "lamp_post_main_st":0.15, "lamp_post_cobra":0.15,
		"traffic_signal":0.18, "stop_sign":0.16, "gallery_sign":0.3,
		"sidewalk_planter":0.55, "fire_hydrant":0.23, "bike_rack":0.6,
		"trash_can":0.35, "trail_sign":0.25}
	for id in w.props:
		for xf: Transform3D in w.props[id]:
			var q := Vector2(xf.origin.x, xf.origin.z)
			if q.distance_to(corner) < 5.0:
				nearby_props.append({"id":id,"xz":q,"radius":prop_radius.get(id,0.2),"gap":INF})
	var walker_path := []
	for i in FRAMES:
		await _frame("%s/npc_%04d.jpg" % [out, i])
		var drawn := Engine.get_frames_drawn()
		if first < 0: first = drawn
		if last >= 0 and drawn <= last:
			push_error("duplicate rendered frame")
			quit(1)
			return
		last = drawn
		max_step = maxf(max_step, a.xz.distance_to(prior))
		max_yaw = maxf(max_yaw, absf(wrapf(a.yaw - prior_yaw, -PI, PI)))
		min_gap = minf(min_gap, a.xz.distance_to(pole) - 0.15 - 0.2)
		walker_path.append([i,a.xz.x,a.xz.y])
		for prop in nearby_props:
			prop.gap = minf(prop.gap,a.xz.distance_to(prop.xz) - prop.radius - 0.2)
		prior = a.xz; prior_yaw = a.yaw
	var probe := FileAccess.open("%s/furniture-probe.json" % out,FileAccess.WRITE)
	probe.store_string(JSON.stringify({"walker_xz":walker_path,"nearby_props":nearby_props},"\t"))
	probe.close()
	print("FABLE120 npc li=%d frames=%d drawn=%d..%d max_step=%.3f max_yaw=%.3f pole_gap=%.3f end_li=%d end_xz=%s" % [
		li, FRAMES, first, last, max_step, max_yaw, min_gap, a.li, a.xz])
	# Exact same fixed viewpoint in both source variants. This terminal's giant
	# billboard stop labels are the separate bus return in the baseline.
	p.global_position = main.ground(Vector2(38.0, -506.0)) + Vector3.UP * 0.7
	camera.global_position = main.ground(Vector2(43.0, -518.0)) + Vector3.UP * 3.5
	camera.look_at(main.ground(Vector2(35.0, -505.0)) + Vector3.UP * 2.5)
	for i in 50: await process_frame
	await _frame("%s/bus_stop.jpg" % out)
	print("FABLE120 bus_still=%s/bus_stop.jpg source=Low ticks=%d pending=%d" % [out,
		Engine.physics_ticks_per_second, w.stream_pending()])
	quit(0)
