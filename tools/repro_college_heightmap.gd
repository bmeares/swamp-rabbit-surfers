# Blank-world reproduction from the exact PhysicsServer shape dumped by
# probe_terrain_collision_cells.gd. No Terrain3D, world builder, or support mesh.
extends SceneTree

const DUMP := "res://../.claude/mailbox/game-v3-build/evidence/codex-college-shape42.json"
const SITES := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-road-mesh-10tile-boundary48.json"
var GroundRay: Script  # b39 fixup: runtime load() (a preload compiles ground_ray -> passive_cam before the ControllerUI autoload exists)

func _ray(p: Vector2, offset: Vector2 = Vector2.ZERO, tilt := false) -> Dictionary:
	var start := Vector3(p.x + offset.x, 174.0, p.y + offset.y)
	var end := Vector3(p.x + offset.x + (2.6 if tilt else 0.0), -126.0, p.y + offset.y)
	return root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, end))

func _initialize():
	GroundRay = load("res://world/ground_ray.gd")
	var dump: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DUMP))
	var heights := PackedFloat32Array(dump.heights)
	var data := {"width": int(dump.width), "depth": int(dump.depth),
		"min_height": float(dump.min_height), "max_height": float(dump.max_height),
		"heights": heights}
	var bx: Array = dump.basis
	var o: Array = dump.origin
	var xf := Transform3D(Basis(Vector3(bx[0][0], bx[0][1], bx[0][2]),
		Vector3(bx[1][0], bx[1][1], bx[1][2]),
		Vector3(bx[2][0], bx[2][1], bx[2][2])), Vector3(o[0], o[1], o[2]))
	var ps := PhysicsServer3D
	var shape := ps.heightmap_shape_create()
	ps.shape_set_data(shape, data)
	var body := ps.body_create()
	ps.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	ps.body_set_space(body, root.get_world_3d().space)
	ps.body_set_collision_layer(body, 1)
	ps.body_add_shape(body, shape, xf)
	for frame in 3:
		await physics_frame
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SITES))
	var total := 0
	var regular := 0
	var one_cm := 0
	var tilted := 0
	var helper_hits := 0
	for site in report.offenders:
		if site.type != "roads_primary" or site.issue != "rendered_walk_missing_collider":
			continue
		total += 1
		var p := Vector2(float(site.x), float(site.z))
		regular += int(not _ray(p).is_empty())
		one_cm += int(not _ray(p, Vector2(0.01, 0.01)).is_empty())
		tilted += int(not _ray(p, Vector2.ZERO, true).is_empty())
		helper_hits += int(not GroundRay.intersect(root.get_world_3d().direct_space_state,
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 174.0, p.y), Vector3(p.x, -126.0, p.y))).is_empty())
	var grid := []
	for z in range(-1140, -1080, 12):
		for x in range(-60, 0, 12):
			var p := Vector2(x, z)
			grid.append({"x": x, "z": z, "hit": not _ray(p).is_empty()})
	print("COLLEGE_STANDALONE_RAYS sites=%d hits=%d offset_1cm_hits=%d tilted_hits=%d helper_hits=%d grid=%s" % [total, regular, one_cm, tilted, helper_hits, JSON.stringify(grid)])
	var balls := []
	for p in [Vector2(-24, -1112), Vector2(-16, -1108), Vector2(-48, -1112)]:
		var ball := RigidBody3D.new()
		ball.name = "drop_%d_%d" % [p.x, p.y]
		ball.position = Vector3(p.x, 34.0, p.y)
		ball.gravity_scale = 1.0
		var collider := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.3
		collider.shape = sphere
		ball.add_child(collider)
		root.add_child(ball)
		balls.append(ball)
	for frame in 125:
		await physics_frame
	for ball in balls:
		print("COLLEGE_STANDALONE_DROP %s y=%.5f" % [ball.name, ball.global_position.y])
		ball.queue_free()
	balls.clear()
	for frame in 3:
		await physics_frame
	for p in [Vector2(-24, -1112), Vector2(-16, -1108)]:
		var rider := RigidBody3D.new()
		rider.name = "capsule_%d_%d" % [p.x, p.y]
		rider.position = Vector3(p.x, 34.0, p.y)
		var rider_collider := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.4
		capsule.height = 1.8
		rider_collider.shape = capsule
		rider.add_child(rider_collider)
		root.add_child(rider)
		balls.append(rider)
	for frame in 125:
		await physics_frame
	for ball in balls:
		print("COLLEGE_STANDALONE_DROP %s y=%.5f" % [ball.name, ball.global_position.y])
		ball.queue_free()
	balls.clear()
	for frame in 3:
		await physics_frame
	var capsule_sites := []
	var seen := {}
	for site in report.offenders:
		if site.type != "roads_primary" or site.issue != "rendered_walk_missing_collider":
			continue
		var p := Vector2(float(site.x), float(site.z))
		var key := "%0.3f,%0.3f" % [p.x, p.y]
		if not seen.has(key):
			seen[key] = true
			capsule_sites.append(p)
		if capsule_sites.size() == 10:
			break
	var capsule_table := []
	for p in capsule_sites:
		var reference: Dictionary = _ray(p, Vector2(0.01, 0.01))
		var expected: float = float(reference.position.y)
		var capsule_body := RigidBody3D.new()
		capsule_body.position = Vector3(p.x, expected + 6.0, p.y)
		var capsule_col := CollisionShape3D.new()
		var capsule_shape := CapsuleShape3D.new()
		capsule_shape.radius = 0.4
		capsule_shape.height = 1.8
		capsule_col.shape = capsule_shape
		capsule_body.add_child(capsule_col)
		root.add_child(capsule_body)
		for frame in 125:
			await physics_frame
		var bottom: float = capsule_body.global_position.y - 0.9
		capsule_table.append({"x": p.x, "z": p.y, "expected_y": expected, "capsule_bottom_y": bottom, "delta_m": bottom - expected})
		capsule_body.queue_free()
		for frame in 3:
			await physics_frame
	print("COLLEGE_STANDALONE_CAPSULE_10 " + JSON.stringify(capsule_table))
	ps.free_rid(body)
	ps.free_rid(shape)
	quit()
