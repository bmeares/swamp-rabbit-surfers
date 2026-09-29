# S Main St over the SRT at RiverPlace (-38.4,-27.0): the trail passes under a street-level deck slab.
# Run: godot --headless --path game -s ../tools/probe_s_main_underpass.gd
# PASS: a ray down from 10 m above the trail hits the slab at street level; a capsule walked along the trail polyline is
# never blocked; rays down along S Main St through the slot land on the street level.
extends SceneTree

var world: Node3D
var fails := 0

func _fail(msg: String) -> void:
	fails += 1
	print("S_MAIN_UNDERPASS FAIL ", msg)

func _initialize() -> void:
	world = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	for i in 4:
		await physics_frame
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json"))
	var u: Dictionary = doc.underpasses.main_st_srt
	var c := Vector2(float(u.crossing[0]), float(u.crossing[1]))
	var space := root.get_world_3d().direct_space_state
	# 1. ray down from 10 m above the trail
	var ty: float = world.surface_y(c, true)
	var street: float = world.surface_y(c)
	var q := PhysicsRayQueryParameters3D.create(Vector3(c.x, ty + 10.0, c.y), Vector3(c.x, ty - 5.0, c.y))
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		_fail("ray hit nothing")
	else:
		print("S_MAIN_UNDERPASS ray hit y=%.2f street=%.2f trail=%.2f (%s)" % [hit.position.y, street, ty, hit.collider.name])
		if absf(hit.position.y - street) > 0.15 or not str(hit.collider.name).begins_with("S_Main_underpass"):
			_fail("ray did not land on the slab at street level")
	# 2. capsule along the trail polyline
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	var blocked := 0
	var n := 0
	var min_head := INF
	var poly: Array = u.trail_polyline
	for i in poly.size() - 1:
		var a := Vector2(float(poly[i][0]), float(poly[i][1]))
		var b := Vector2(float(poly[i + 1][0]), float(poly[i + 1][1]))
		var steps := int(a.distance_to(b) / 0.5)
		for j in steps:
			var p := a.lerp(b, float(j) / float(steps))
			var gy: float = world.ground_y(p, true)
			var qq := PhysicsShapeQueryParameters3D.new()
			qq.shape = cap
			qq.transform = Transform3D(Basis(), Vector3(p.x, gy + 0.85 + 0.6, p.y))  # rider height incl. a bike above the trail
			qq.margin = 0.0
			n += 1
			var hits := space.intersect_shape(qq, 4)
			if not hits.is_empty():
				blocked += 1
				if blocked <= 5:
					print("S_MAIN_UNDERPASS blocked at ", p, " by ", hits[0].collider.name, " ground=", gy)
			var up := PhysicsRayQueryParameters3D.create(Vector3(p.x, gy + 0.5, p.y), Vector3(p.x, gy + 12.0, p.y))
			var uh := space.intersect_ray(up)
			if not uh.is_empty():
				min_head = minf(min_head, uh.position.y - gy)
	print("S_MAIN_UNDERPASS capsule samples=%d blocked=%d min_headroom_over_trail=%.2f" % [n, blocked, min_head])
	if blocked > 0:
		_fail("capsule blocked %d/%d" % [blocked, n])
	if min_head < 3.0:
		_fail("headroom %.2f < 3 m" % min_head)
	# 3. a car path along S Main St through the slot: supported (top-down ray lands at the street level)
	var axis := Vector2(-113.0, 152.0).normalized()
	var unsupported := 0
	var worst := 0.0
	for k in range(-30, 31):
		var p := c + axis * float(k)
		var sy: float = world.surface_y(p)
		var r := PhysicsRayQueryParameters3D.create(Vector3(p.x, sy + 8.0, p.y), Vector3(p.x, sy - 3.0, p.y))
		var h := space.intersect_ray(r)
		if h.is_empty() or absf(h.position.y - sy) > 0.3:
			unsupported += 1
		else:
			worst = maxf(worst, absf(h.position.y - sy))
	print("S_MAIN_UNDERPASS street samples=61 unsupported=%d worst_dev=%.2f" % [unsupported, worst])
	if unsupported > 0:
		_fail("street unsupported at %d samples" % unsupported)
	print("PASS" if fails == 0 else "FAIL")
	quit(0 if fails == 0 else 1)
