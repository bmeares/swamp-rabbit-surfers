# Test the exact south-border misses from a frozen Falls-only jank report.
# Reads collision; creates no support geometry or persistent game state.
extends SceneTree

func _ray(p: Vector2, expected: float) -> Dictionary:
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + 3.0, p.y),
			Vector3(p.x, expected - 3.0, p.y)))
	if hit.is_empty():
		return {"hit": false}
	var collider: Object = hit.get("collider")
	return {"hit": true, "y": float(hit.position.y),
		"delta_expected_m": float(hit.position.y) - expected,
		"owner": str(collider.get_path()) if collider is Node else str(collider)}

func _initialize() -> void:
	var source := ""
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source="): source = arg.trim_prefix("--source=")
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	var prior = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not prior is Dictionary or output.is_empty():
		print("FALLS_SOUTH_PROBE FAIL source/out missing")
		quit(1)
		return
	var sites := []
	for o in prior.offenders:
		if o.issue == "missing_collider" and str(o.id).begins_with("falls_") and str(o.id).ends_with("_-40"):
			sites.append(o)
	if sites.size() != 12:
		print("FALLS_SOUTH_PROBE FAIL expected 12 sites, got ", sites.size())
		quit(1)
		return
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var focus := Vector2(0.0, 95.0)
	world.terrain.cam.global_position = Vector3(focus.x, world.terrain.height(focus.x, focus.y) + 2.0, focus.y)
	world.terrain.stream(focus)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 8:
		await physics_frame
	var local_x: Vector2 = Vector2(world.falls.basis.x.x, world.falls.basis.x.z).normalized()
	var local_z: Vector2 = Vector2(world.falls.basis.z.x, world.falls.basis.z.z).normalized()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	var rows := []
	var supported := 0
	for item in sites:
		var p := Vector2(float(item.x), float(item.z))
		var expected := float(item.drawn_y)
		var ray_results := {"exact": _ray(p, expected),
			"inside_1cm": _ray(p + local_z * 0.01, expected),
			"outside_1cm": _ray(p - local_z * 0.01, expected),
			"along_plus_1cm": _ray(p + local_x * 0.01, expected),
			"along_minus_1cm": _ray(p - local_x * 0.01, expected)}
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis(), Vector3(p.x, expected + 0.87, p.y))
		var overlaps: Array[Dictionary] = root.get_world_3d().direct_space_state.intersect_shape(query, 32)
		var owners := []
		for overlap in overlaps:
			var collider: Object = overlap.get("collider")
			owners.append(str(collider.get_path()) if collider is Node else str(collider))
		var near_hit := false
		for key in ["inside_1cm", "outside_1cm", "along_plus_1cm", "along_minus_1cm"]:
			var r: Dictionary = ray_results[key]
			if r.hit and absf(float(r.delta_expected_m)) <= 0.05:
				near_hit = true
		var physical := near_hit and not owners.is_empty()
		if physical: supported += 1
		rows.append({"id": item.id, "xz": [p.x, p.y], "expected_y": expected,
			"rays": ray_results, "capsule_overlap_owners": owners, "physical_neighbor_support": physical})
	var result := {"schema": 1, "sites": sites.size(), "physically_supported": supported,
		"camera": [world.terrain.cam.global_position.x, world.terrain.cam.global_position.y, world.terrain.cam.global_position.z],
		"rows": rows}
	FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify(result, "\t") + "\n")
	print("FALLS_SOUTH_PROBE sites=%d supported=%d report=%s" % [sites.size(), supported, output])
	quit(int(supported != sites.size()))
