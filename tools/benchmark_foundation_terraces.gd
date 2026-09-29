# Three real steep-lot contour geometries, installed only in this isolated check.
extends SceneTree

func _initialize():
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://../.claude/mailbox/game-v3-build/evidence/codex-wp4-terrace-contour-polygons.json"))
	assert(source.get("complete", false) and source.patches.size() == 42)
	var specs := []
	var by_lot := {}
	for raw in source.patches:
		var polygon := PackedVector2Array()
		for q in raw.polygon:
			polygon.append(Vector2(float(q[0]), float(q[1])))
		var spec := {"polygon": polygon, "pad_y": float(raw.pad_y), "apron_m": 0.0,
			"sample_xz": Vector2(float(raw.sample_xz[0]), float(raw.sample_xz[1]))}
		specs.append(spec)
		by_lot.get_or_add(str(raw.lot_id), []).append(spec)
	var terrain = load("res://world/terrain.gd").new()
	terrain.focus0 = Vector2(788, -3245)
	terrain.radius = 1400.0
	root.add_child(terrain)
	await process_frame
	var t0 := Time.get_ticks_msec()
	terrain.install_foundation_patches(specs)
	var install_ms := Time.get_ticks_msec() - t0
	var checks := []
	var all_good := true
	for id in ["house_source_1942", "box_(7, 5)_1", "box_(-4, 11)_1"]:
		var group: Array = by_lot[id]
		var first: Dictionary = group[0]
		var at: Vector2 = first.sample_xz
		var before := Time.get_ticks_msec()
		terrain.cam.global_position = Vector3(at.x, 0, at.y)
		terrain.stream(at + Vector2(65, 0))
		for i in 4:
			await physics_frame
		terrain.t3d.get_collision().update(true)
		for i in 4:
			await physics_frame
		var stream_ms := Time.get_ticks_msec() - before
		var expected: float = terrain.height(at.x, at.y)
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(at.x, expected + 20, at.y),
				Vector3(at.x, expected - 20, at.y)))
		var contact_delta := absf(float(hit.position.y) - expected) if not hit.is_empty() else INF
		var skirt_max := 0.0
		for spec in group:
			var outline: PackedVector2Array = spec.polygon
			for j in outline.size():
				var a: Vector2 = outline[j]
				var b: Vector2 = outline[(j + 1) % outline.size()]
				var n := maxi(1, ceili(a.distance_to(b)))
				for k in n:
					var q := a.lerp(b, float(k) / n)
					skirt_max = maxf(skirt_max, float(spec.pad_y) - terrain._base_height(q.x, q.y))
		var tris := 0
		for faces in terrain._foundation_faces.values():
			tris += faces.size() / 3
		var row := {"lot": id, "sample_at": at, "pad_y": first.pad_y,
			"expected_y": expected, "hit_y": float(hit.position.y) if not hit.is_empty() else null,
			"hit_path": str(hit.collider.get_path()) if not hit.is_empty() else "none",
			"components": group.size(), "active_region_bodies": terrain._foundation_nodes.size(),
			"active_regions": terrain._foundation_nodes.keys(),
			"active_triangles": tris, "stream_ms": stream_ms, "contact_delta_m": contact_delta,
			"max_perimeter_skirt_m": skirt_max}
		checks.append(row)
		all_good = all_good and contact_delta <= 0.05 and skirt_max <= 3.0
	print("FOUNDATION_TERRACE contour_patches=%d spec_regions=%d spec_cells=%d install_ms=%d checks=%s" % [
		specs.size(), terrain._foundation_specs.size(), terrain._foundation_specs_cells.size(), install_ms, checks])
	if all_good:
		print("FOUNDATION_TERRACE PASS")
		quit(0)
	else:
		print("FOUNDATION_TERRACE FAIL")
		quit(1)
