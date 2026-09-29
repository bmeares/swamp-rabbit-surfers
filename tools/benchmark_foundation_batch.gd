# Dense 256 m tile prototype cost; no citywide patch installation.
extends SceneTree

func _initialize():
	var src: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://../.claude/mailbox/game-v3-build/evidence/codex-wp4-dense94-specs.json"))
	assert(src is Dictionary and src.get("complete", false) and src.specs.size() == 94)
	var specs := []
	for raw in src.specs:
		var polygon := PackedVector2Array()
		for q in raw.polygon:
			polygon.append(Vector2(float(q[0]), float(q[1])))
		specs.append({"polygon": polygon, "pad_y": float(raw.pad_y)})
	var terrain = load("res://world/terrain.gd").new()
	var focus := Vector2(1152, -1920)
	terrain.focus0 = focus
	terrain.radius = 1400.0
	root.add_child(terrain)
	await process_frame
	var mem0 := OS.get_static_memory_usage()
	var start := Time.get_ticks_msec()
	terrain.install_foundation_patches(specs)
	var install_ms := Time.get_ticks_msec() - start
	var tris := 0
	for faces in terrain._foundation_faces.values():
		tris += faces.size() / 3
	var first_bodies: int = terrain._foundation_nodes.size()
	var mem_delta_mb := float(OS.get_static_memory_usage() - mem0) / 1048576.0
	var far := focus + Vector2(3200, 0)
	var stream_start := Time.get_ticks_msec()
	terrain.stream(far)
	var dropped: int = terrain._foundation_nodes.size()
	await physics_frame  # let queued collision bodies actually leave the space
	terrain.stream(focus)
	await physics_frame
	await physics_frame
	var rebuild_ms := Time.get_ticks_msec() - stream_start
	var rebuilt: int = terrain._foundation_nodes.size()
	var first_poly: PackedVector2Array = specs[0].polygon
	var ids := Geometry2D.triangulate_polygon(first_poly)
	var at: Vector2 = (first_poly[ids[0]] + first_poly[ids[1]] + first_poly[ids[2]]) / 3.0
	var expected: float = terrain.height(at.x, at.y)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(at.x, expected + 20, at.y), Vector3(at.x, expected - 20, at.y)))
	var contact_delta := absf(float(hit.position.y) - expected) if not hit.is_empty() else INF
	print("FOUNDATION_BATCH dense_lots=94 apron_rejected=%d regions=%d tris=%d install_ms=%d noisy_memory_delta_mb=%.2f first_bodies=%d dropped_bodies=%d rebuilt_bodies=%d stream_out_in_ms=%d contact_delta_m=%.5f" % [
		terrain._foundation_apron_rejections.size(),
		terrain._foundation_faces.size(), tris, install_ms, mem_delta_mb, first_bodies,
		dropped, rebuilt, rebuild_ms, contact_delta])
	if first_bodies > 0 and dropped == 0 and rebuilt == first_bodies and tris > 0 and contact_delta <= 0.05:
		print("FOUNDATION_BATCH PASS")
		quit(0)
	else:
		print("FOUNDATION_BATCH FAIL")
		quit(1)
