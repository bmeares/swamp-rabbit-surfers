extends SceneTree
const PLAYER = preload("res://player/player.gd")

func _initialize():
	call_deferred("run")

func add_box(parent: Node3D, pos: Vector3, size: Vector3):
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

func run():
	var world := Node3D.new()
	root.add_child(world)
	add_box(world, Vector3(0,-0.1,0), Vector3(12,0.2,12))
	add_box(world, Vector3(0,0.075,-1.8), Vector3(3,0.15,2.4))
	for mode in ["bike", "ebike"]:
		var p: CharacterBody3D = PLAYER.new()
		p.mode = mode
		p.parked = true
		world.add_child(p)
		for frame in 6: await physics_frame
		var start_z := p.global_position.z
		for frame in 36:
			p.velocity = Vector3(0,0,-5)
			p._move_with_curb_step(1.0 / 60.0, true)
		var progress := start_z - p.global_position.z
		if progress < 1.5 or p.global_position.y < 0.12 or p.global_position.y > 0.17:
			push_error("0.15 m curb traversal failed for " + mode)
			quit(1)
			return
		p.global_position = Vector3(0,0.15,-2.5)
		add_box(world, Vector3(0,0.45,-3.25), Vector3(3,0.9,0.5))
		var wall_start := p.global_position.z
		for frame in 60:
			p.velocity = Vector3(0,0,-5)
			p._move_with_curb_step(1.0 / 60.0, true)
		var wall_progress := wall_start - p.global_position.z
		if p.global_position.y > 0.17 or wall_progress > 0.75:
			push_error("step helper climbed taller wall for %s (progress %.3f, foot %.3f)" % [mode, wall_progress, p.global_position.y])
			quit(1)
			return
		print("CURB_OK ", mode, " step=", progress, " wall=", wall_progress, " foot_y=", p.global_position.y)
		p.queue_free()
		await process_frame
	quit()
