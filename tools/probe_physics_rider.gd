# Compare the same scripted bicycle input at different physics tick rates.
# Run on the same source/cache with --physics-ticks=60 or 30.
extends SceneTree

var ticks := 60
var interpolate := false

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--physics-ticks="):
			ticks = int(arg.trim_prefix("--physics-ticks="))
		elif arg == "--physics-interpolation":
			interpolate = true
	Engine.physics_ticks_per_second = ticks
	Engine.max_physics_steps_per_frame = 3 if ticks == 30 else 8
	physics_interpolation = interpolate
	call_deferred("run")

func run():
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	while main.get_node_or_null("World") == null:
		await process_frame
	var p: CharacterBody3D = main.me()
	p.global_position = main.ground(Vector2(-1081.0,-734.5))+Vector3.UP*0.7
	p.rotation.y = 0.0
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.mode = "bike"
	p.parked = false
	p.free_play = true
	p.visual.visible = true
	for i in ticks: await physics_frame
	var start: Vector3 = p.global_position
	Input.action_press("move_forward")
	for i in int(ticks*2.0): await physics_frame
	var straight: Vector3 = p.global_position
	Input.action_press("move_left")
	for i in int(ticks*1.5): await physics_frame
	Input.action_release("move_left")
	Input.action_release("move_forward")
	var finish: Vector3 = p.global_position
	print("RIDER ticks=%d interpolation=%s start=%s straight=%s finish=%s yaw_deg=%.3f speed=%.3f straight_m=%.3f turn_m=%.3f" % [
		ticks,interpolate,start,straight,finish,rad_to_deg(p.rotation.y),p.speed,
		start.distance_to(straight),straight.distance_to(finish)])
	quit()
