# Fable #121: physical stop plate and attached closed/open bus door, Metal stills.
extends SceneTree

var out := "../build/fable121"

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	load("res://world/env.gd").save_quality("Low")
	DirAccess.make_dir_recursive_absolute(out)
	call_deferred("run")

func _shot(name: String):
	await RenderingServer.frame_post_draw
	var err := root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	if err != OK: push_error("capture %s failed: %d" % [name, err])

func _hide_layers():
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false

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
	RenderingServer.frame_pre_draw.connect(_hide_layers)
	main.env.set_season("fall")
	main.env.set_hour(12.5)
	var p: CharacterBody3D = main.me()
	p.global_position = main.ground(Vector2(38.0, -506.0)) + Vector3.UP * 0.7
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.mode = "bike"
	p.parked = true
	p.free_play = true
	p.visual.visible = false
	var w: Node = main.get_node("World")
	for i in 240: await process_frame
	var deadline := Time.get_ticks_msec() + 25000
	while w.stream_pending() > 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	# This is a visual check, and a cold isolated Mac cache may still have
	# distant tiles queued. Record the count with each capture rather than
	# treating unrelated background streaming as a bus-pose failure.
	print("FABLE121 pre_shot_stream_pending=", w.stream_pending())
	var content: Node = main.content
	content.set_physics_process(false)
	var best := INF
	var bus: Dictionary = {}
	var stop_s := 0.0
	for b in content.buses:
		for stop in b.route.stops:
			var pt: Array = content._pt(b.pts, b.cum, stop[0])
			var d := Vector2(pt[0], pt[1]).distance_to(Vector2(35.0, -505.0))
			if d < best:
				best = d
				bus = b
				stop_s = stop[0]
	if bus.is_empty() or bus.skel == null:
		push_error("No modeled bus at reference stop")
		quit(1)
		return
	bus.s = stop_s
	# A positive pause prevents _bus_tick from snapping this late-route stop
	# back to the first stop before it poses the bus. <=0.5 s keeps the door shut.
	bus.pause = 0.1
	bus.door_angle = 0.0
	bus.near = true # manual teleport bypasses the normal distance-culling refresh
	content._bus_tick(0.0)
	var stop_pos: Array = content._pt(bus.pts, bus.cum, stop_s)
	var sign: Node3D = null
	var sign_distance := INF
	for n in content.find_children("BusStop_%s*" % bus.route.id, "Node3D", false, false):
		var d: float = Vector2(n.global_position.x,n.global_position.z).distance_to(Vector2(stop_pos[0],stop_pos[1]))
		if d < sign_distance:
			sign_distance = d
			sign = n
	if sign == null:
		push_error("Reference stop plate is absent")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.fov = 60.0
	root.add_child(camera)
	camera.current = true
	camera.global_position = sign.global_transform * Vector3(-2.0, 2.0, 4.0)
	camera.look_at(sign.global_position + Vector3.UP * 2.1)
	for i in 5: await process_frame
	await _shot("stop_plate")
	print("FABLE121_POSE stop=%s sign=%s sign_distance=%.2f camera=%s bus=%s pause=%.3f" % [
		Vector2(stop_pos[0],stop_pos[1]),sign.global_position,sign_distance,camera.global_position,bus.node.global_position,bus.pause])
	camera.global_position = bus.node.global_transform * Vector3(7.0, 2.5, -8.5)
	var door_target: Vector3 = bus.node.global_transform * Vector3(1.0, 1.7, -3.5)
	camera.look_at(door_target)
	print("FABLE121_DOOR_CAMERA camera=%s target=%s bus=%s tiles=%d" % [
		camera.global_position,door_target,bus.node.global_position,w.tiles.size()])
	for i in 3: await process_frame
	await _shot("door_closed")
	bus.pause = 5.0
	content._bus_tick(0.4)
	for i in 3: await process_frame
	await _shot("door_open")
	print("FABLE121 route=%s stop_s=%.2f stop_distance=%.2f door_angle=%.3f sign_plate=0.45x0.60 y=2.2 output=1280x720 pending=%d" % [
		bus.route.id, stop_s, best, bus.door_angle, w.stream_pending()])
	quit(0)
