extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var planner = load("res://world/foundations.gd")
	var lots := []
	var histogram := {"0_to_1_5m": 0, "1_5_to_6m": 0, "over_6m": 0}
	for tile in world._bspecs:
		var spec: Dictionary = world._bspecs[tile]
		if not spec.has("off"):
			continue
		var off: PackedInt32Array = spec.off
		var pts: PackedVector2Array = spec.pts
		var building_heights: PackedFloat32Array = spec.h
		for i in off.size() - 1:
			var poly := pts.slice(off[i], off[i + 1])
			if poly.size() < 3:
				continue
			var heights := PackedFloat32Array()
			var centre := Vector2.ZERO
			for p in poly:
				heights.append(world.terrain.height(p.x, p.y))
				centre += p
			centre /= poly.size()
			var street := _nearest_street(world, centre)
			var plan: Dictionary = planner.make(poly, heights, street.get("line", PackedVector2Array()))
			var perimeter: Dictionary = _perimeter_metrics(world, poly, float(plan.pad_y))
			var current_floor_y: float = float(plan.lowest_y) - 0.3  # world_builder._box() base
			var before_perimeter: Dictionary = _perimeter_metrics(world, poly, current_floor_y)
			var bucket := "0_to_1_5m" if plan.span_m <= 1.5 else ("1_5_to_6m" if plan.span_m <= 6.0 else "over_6m")
			histogram[bucket] += 1
			var e: int = plan.street_edge
			var entrance := (poly[e] + poly[(e + 1) % poly.size()]) * 0.5 if e >= 0 else centre
			lots.append({"id": "box_%s_%d" % [tile, i], "tile": [tile.x, tile.y],
				"building_height_m": building_heights[i],
				"polygon_xz": Array(poly).map(func(q): return [q.x, q.y]),
				"centre": [centre.x, centre.y], "entrance": [entrance.x, entrance.y],
				"street_distance_m": street.get("distance", null), "span_m": plan.span_m,
				"current_floor_y": current_floor_y,
				"rule": plan.rule, "pad_y": plan.pad_y, "entrance_y": plan.entrance_y,
				"entrance_terrain_y": world.terrain.height(entrance.x, entrance.y),
				"lo_y": plan.lowest_y, "hi_y": plan.highest_y, "area_m2": plan.footprint_area_m2,
				"street_edge": e, "vertices": poly.size(),
				"rule_number": 2 if plan.rule == "grade" else (3 if plan.rule == "skirt" else 4),
				"perimeter_1m": perimeter, "perimeter_current_floor_1m": before_perimeter})
	lots.sort_custom(func(a, b): return a.span_m > b.span_m)
	var report := {"schema": 2, "complete": true, "lots": lots, "histogram": histogram,
		"source_md5": FileAccess.get_md5("res://data/buildings.bin"),
		"terrain_md5": FileAccess.get_md5("res://world/terrain.gd"),
		"planner_md5": FileAccess.get_md5("res://world/foundations.gd")}
	var path := "user://foundation_lots.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			path = arg.trim_prefix("--report=")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Cannot write foundation lot report: " + path)
		quit(1)
		return
	f.store_string(JSON.stringify(report))
	print("FOUNDATION_LOTS total=%d histogram=%s report=%s" % [lots.size(), histogram, path])
	quit(0)

func _nearest_street(world: Node3D, centre: Vector2) -> Dictionary:
	var best := INF
	var line := PackedVector2Array()
	var cell: Vector2i = world._cell(centre)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for seg in world._sg(cell + Vector2i(dx, dz)):
				if seg[3]:
					continue
				var d := centre.distance_to(Geometry2D.get_closest_point_to_segment(centre, seg[0], seg[1]))
				if d < best:
					best = d
					line = PackedVector2Array([seg[0], seg[1]])
	return {"line": line, "distance": best if is_finite(best) else null}

func _perimeter_metrics(world: Node3D, poly: PackedVector2Array, pad_y: float) -> Dictionary:
	var buried := 0.0
	var exposed := 0.0
	var buried_at := poly[0]
	var exposed_at := poly[0]
	var samples := 0
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var steps := maxi(1, ceili(a.distance_to(b)))
		for j in steps + 1:
			var p := a.lerp(b, float(j) / steps)
			var delta: float = world.terrain.height(p.x, p.y) - pad_y
			if delta > buried:
				buried = delta
				buried_at = p
			if -delta > exposed:
				exposed = -delta
				exposed_at = p
			samples += 1
	return {"samples": samples, "max_buried_depth_m": buried,
		"max_buried_at": [buried_at.x, buried_at.y],
		"max_exposed_gap_m": exposed,
		"max_exposed_at": [exposed_at.x, exposed_at.y]}
