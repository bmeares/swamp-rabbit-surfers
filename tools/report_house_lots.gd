# Enumerate source footprints that actually became residential house kits.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world._fb_open()  # the world frees decoded source footprints after build
	var planner = load("res://world/foundations.gd")
	var include_all := "--all" in OS.get_cmdline_user_args()
	var lots := []
	var total := 0
	var placed_grid := {}
	for module: String in world.kits:
		if not module.begins_with("house_"):
			continue
		for xf: Transform3D in world.kits[module]:
			var p := Vector2(xf.origin.x, xf.origin.z)
			placed_grid.get_or_add(Vector2i((p / 16.0).floor()), []).append([p, module, xf.origin.y])
	print("HOUSE_MODULES source=%d modules=%d cells=%d counts=%s" % [world._fb_n(), world.kits.size(), placed_grid.size(), world.house_counts])
	for i in world._fb_n():
		var b: Dictionary = world._fbd(i)
		var poly: PackedVector2Array = b.pts
		if poly.size() < 3:
			continue
		var centre := Vector2.ZERO
		for p in poly:
			centre += p
		centre /= poly.size()
		var nearest := INF
		var house_module := ""
		var current_floor_y := NAN
		var cell := Vector2i((centre / 16.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for e in placed_grid.get(cell + Vector2i(dx, dz), []):
					var distance: float = e[0].distance_to(centre)
					if distance < nearest:
						nearest = distance
						house_module = e[1]
						current_floor_y = e[2]
		if nearest > 8.0:
			continue
		total += 1
		var heights := PackedFloat32Array()
		for q in poly:
			heights.append(world.terrain.height(q.x, q.y))
		var lo := INF
		var hi := -INF
		var perimeter_samples := 0
		for j in poly.size():
			var a: Vector2 = poly[j]
			var c: Vector2 = poly[(j + 1) % poly.size()]
			var steps := maxi(1, ceili(a.distance_to(c)))
			for k in steps + 1:
				var q := a.lerp(c, float(k) / steps)
				var y: float = world.terrain.height(q.x, q.y)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				perimeter_samples += 1
		if hi - lo < 4.0 and not include_all:
			continue
		var street := _nearest_street(world, centre)
		var plan: Dictionary = planner.make(poly, heights, street.get("line", PackedVector2Array()))
		var buried := 0.0
		var exposed := 0.0
		var actual_buried := 0.0
		var actual_exposed := 0.0
		var buried_at := poly[0]
		var exposed_at := poly[0]
		for j in poly.size():
			var a: Vector2 = poly[j]
			var c: Vector2 = poly[(j + 1) % poly.size()]
			var steps := maxi(1, ceili(a.distance_to(c)))
			for k in steps + 1:
				var q := a.lerp(c, float(k) / steps)
				var delta: float = world.terrain.height(q.x, q.y) - float(plan.pad_y)
				var actual_delta: float = world.terrain.height(q.x, q.y) - current_floor_y
				actual_buried = maxf(actual_buried, actual_delta)
				actual_exposed = maxf(actual_exposed, -actual_delta)
				if delta > buried:
					buried = delta
					buried_at = q
				if -delta > exposed:
					exposed = -delta
					exposed_at = q
		var area := 0.0
		for j in poly.size():
			area += poly[j].cross(poly[(j + 1) % poly.size()])
		area = absf(area) * 0.5
		lots.append({"id": "house_source_%d" % i, "source_index": i,
			"house_module": house_module, "module_offset_m": nearest,
			"current_floor_y": current_floor_y,
			"centre": [centre.x, centre.y], "span_m": hi - lo,
			"lo_y": lo, "hi_y": hi, "area_m2": area,
			"street_distance_m": street.get("distance", null), "pad_y": plan.pad_y,
			"entrance_y": plan.entrance_y, "rule_number": 2 if plan.rule == "grade" else (3 if plan.rule == "skirt" else 4),
			"perimeter_1m": {"samples": perimeter_samples,
				"max_buried_depth_m": buried, "max_buried_at": [buried_at.x, buried_at.y],
				"max_exposed_gap_m": exposed, "max_exposed_at": [exposed_at.x, exposed_at.y]},
			"perimeter_current_floor_1m": {"max_buried_depth_m": actual_buried,
				"max_exposed_gap_m": actual_exposed},
			"type": b.get("type", ""), "perimeter_samples": perimeter_samples,
			"polygon_xz": Array(poly).map(func(q): return [q.x, q.y])})
	lots.sort_custom(func(a, b): return a.span_m > b.span_m)
	var report := {"schema": 1, "complete": true, "placed_house_count": total,
		"candidates_span_ge_4m": lots,
		"source_md5": FileAccess.get_md5("res://data/buildings.bin"),
		"terrain_md5": FileAccess.get_md5("res://world/terrain.gd")}
	var path := "user://house_lots.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			path = arg.trim_prefix("--report=")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report))
		print("HOUSE_LOTS placed=%d span_ge_4=%d report=%s" % [total, lots.size(), path])
		quit(0)
	else:
		push_error("Cannot write house lot report")
		quit(2)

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
