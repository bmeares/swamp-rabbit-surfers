# North-of-survey vista must render and collide at the same height, without
# an edge seam. Run: godot --headless --path game -s ../tools/check_north_vista.gd
extends SceneTree

func _initialize():
	var terrain: Node3D = load("res://world/terrain.gd").new()
	terrain.focus0 = Vector2(-5682.0, -15261.0)
	terrain.radius = 1300.0
	root.add_child(terrain)
	for frame in 12:
		await physics_frame
	var vista: Node3D = terrain.get_node("NorthVista")
	var trunks: StaticBody3D = vista.get_node("north_forest_trunk_collision")
	var trunk_count := trunks.get_child_count()
	var trunk_ok := trunk_count > 0
	if trunk_ok:
		var spot: Vector3 = trunks.get_child(0).global_position
		var trunk_query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 5.0, spot - Vector3.UP * 3.0)
		var trunk_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(trunk_query)
		trunk_ok = not trunk_hit.is_empty() and trunk_hit.collider == trunks
	print("NORTH_VISTA near_trunk_colliders=%d %s" % [trunk_count, "PASS" if trunk_ok else "FAIL"])
	for ridge in vista.get_children():
		if ridge.name.begins_with("blue_ridge_band_"):
			var mesh: ArrayMesh = ridge.mesh
			print("NORTH_VISTA ridge=", ridge.name, " vertices=", mesh.surface_get_array_len(0), " aabb=", mesh.get_aabb())
	var x := -5682.17
	var edge: float = terrain.origin.y
	var samples := [edge + 8.0, edge, edge - 8.0, edge - 64.0, edge - 256.0, edge - 496.0]
	var failed := not trunk_ok
	for z in samples:
		terrain.cam.global_position = Vector3(x, 0.0, z)
		for frame in 4:
			await physics_frame
		var expected: float = terrain.height(x, z)
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, expected + 15.0, z), Vector3(x, expected - 15.0, z))
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		var actual: float = hit.position.y if hit else NAN
		var delta := actual - expected
		print("NORTH_VISTA z=%.1f height=%.3f collider=%.3f delta=%.3f" % [z, expected, actual, delta])
		if not hit or absf(delta) > 0.05:
			failed = true
	var seam := absf(terrain.height(x, edge - 0.001) - terrain.height(x, edge + 0.001))
	print("NORTH_VISTA seam=%.5f %s" % [seam, "FAIL" if failed or seam > 0.01 else "PASS"])
	quit(int(failed or seam > 0.01))
