extends SceneTree
## tools/run_check.sh --fps check_rider_walls
## Exercise the same capsule and contacts used on the street, with a thin facade.
var failures := 0
var bumps := 0

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	print("RIDER_WALL ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func box(at: Vector3, size: Vector3):
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	root.add_child(body)

func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	box(Vector3(0, -.5, 0), Vector3(40, 1, 40))
	box(Vector3(0, 3, -1), Vector3(20, 6, .08))
	var rider = load("res://../tools/rider_fixture.gd").Human.new()
	rider.name = "1"
	root.add_child(rider)
	rider.mode = "bike"
	rider.wall_hit.connect(func(_pace): bumps += 1)
	var crowd := root.get_node("Crowd")
	crowd.agents.clear()
	crowd.agents.append({"type": "walker", "xz": Vector2(0, .05), "gy": 0., "hidden": false})
	await physics_frame
	await physics_frame
	rider.position = Vector3(0, .01, 0)
	rider._push_out()
	check(rider.position.z < -.5 and rider.position.z > -.62, "a crowd shove stops at the facade (%s)" % rider.position)
	crowd.agents.clear()
	rider.position = Vector3(0, .01, 2)
	rider.mode = "bike"
	for i in 90:
		await physics_frame
		rider.speed = minf(12., rider.speed + .15) if i > 0 else 12.
		var start: Vector3 = rider.position
		rider.velocity = Vector3(0, -.4, -rider.speed)
		rider._move_with_curb_step(1./60., rider.is_on_floor())
		rider._wall_bump(absf(start.z - rider.position.z) * 60., 1./60.)
	check(rider.position.z > -.62 and rider.position.z < -.55, "sustained throttle stays outside")
	check(bumps == 1, "one controller bump per impact (got %d)" % bumps)
	check(absf(rider.speed) < .5, "a stopped bike sheds its speed")
	for i in 6:
		await physics_frame
		rider.velocity = Vector3(0, -.4, 4)
		rider._move_with_curb_step(1./60., true)
		rider._wall_bump(4., 1./60.)
	check(rider.position.z > -.3, "backing away works immediately")
	rider.position = Vector3(0, 1.48, 0)
	rider.contact.ride_key = "moving"
	rider.on_roof = true
	rider.contact._list_frame = Engine.get_physics_frames()
	rider.contact._list = [{"key": "moving", "xz": Vector2(0, -2), "yaw": 0., "base": 0., "top": 1.48}]
	rider.contact.carry(1./60.)
	check(rider.position.z > -.62 and not rider.on_roof, "a moving roof cannot carry the rider through a wall")
	quit(1 if failures else 0)
