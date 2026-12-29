# Ensure the reachable vista ring actually blocks traversal at a west-edge tree.
# Run: godot --headless --path game -s ../tools/check_vista_ring_contact.gd
extends SceneTree

func _initialize():
	var at := Vector2(-2958.0, -342.0)
	var terrain: Node3D = load("res://world/terrain.gd").new()
	terrain.focus0 = at
	terrain.radius = 750.0
	root.add_child(terrain)
	for frame in 12:
		await physics_frame
	var vista: Node3D = terrain.get_node("NorthVista")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.global_position = Vector3(at.x, terrain.height(at.x, at.y) + 20.0, at.y)
	camera.make_current()
	# Sector contents come from the asynchronous decoder. A fixed frame
	# count can sample an empty index before the first tree is ready.
	var deadline := Time.get_ticks_msec() + 30000
	while vista._ring_near.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if vista._ring_near.is_empty():
		push_error("Vista ring trunk data did not load")
		quit(1)
		return
	var closest := Vector2.INF
	var nearest := INF
	var key := Vector2i.ZERO
	for sector_key in vista._ring_near:
		for point: Vector2 in vista._ring_near[sector_key]:
			var distance := point.distance_to(at)
			if distance < nearest:
				nearest = distance
				closest = point
				key = sector_key
	for frame in 80:
		await process_frame
		if vista._ring_active.has(key):
			break
	if not vista._ring_active.has(key):
		print("VISTA_RING debug nearest=%.1f key=%s camera=%s active=%d queue=%d" % [nearest, key, camera.global_position, vista._ring_active.size(), vista._ring_queue.size()])
		push_error("Near vista ring sector never streamed")
		quit(1)
		return
	await physics_frame
	var body: StaticBody3D = vista._ring_active[key].get_node("vista_ring_trunks")
	var y: float = terrain.height(closest.x, closest.y)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(closest.x, y + 10.0, closest.y), Vector3(closest.x, y + 1.0, closest.y))
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(ray)
	var passed: bool = not hit.is_empty() and hit.collider == body
	print("VISTA_RING west_near_distance=%.1f sector_shapes=%d named_trunk_hit=%s %s" % [nearest, body.get_child_count(), passed, "PASS" if passed else "FAIL"])
	quit(0 if passed else 1)
