# Inventory the actual placed house-kit and landmark anchors for WP4. This is
# read-only; it does not install pads or change the terrain/building transforms.
extends SceneTree

func _initialize():
	var paths := ["res://world/world_builder.gd", "res://world/terrain.gd",
		"res://world/foundations.gd", "res://assets/v2/buildings/house_catalog.json",
		"res://data/buildings.bin", "res://data/landmarks.json", "res://data/world.json"]
	var start := _fingerprint(paths)
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var planner = load("res://world/foundations.gd")
	var sites := []
	var counts := {"house_kits": 0, "landmark_rects": 0,
		"grade": 0, "skirt": 0, "terrace": 0, "raised_small_pad": 0,
		"apron_geometry_rejected": 0, "street_buffer_hits": 0,
		"apron_street_buffer_sites": 0}
	for id in world.kits:
		if not str(id).begins_with("house_"):
			continue
		var body := _house_body(world, str(id))
		if body == Vector2.ZERO:
			continue
		for index in world.kits[id].size():
			var xf: Transform3D = world.kits[id][index]
			var poly := _footprint(xf, body)
			var entry := _house_entry(world, str(id), xf, body)
			var site: Dictionary = _site(planner, world, "house", "%s_%d" % [id, index],
				poly, xf.origin.y, entry)
			sites.append(site)
			_accumulate(counts, site)
			counts.house_kits += 1
	for index in world.lm_rects.size():
		var entry: Array = world.lm_rects[index]
		var xf: Transform3D = entry[0]
		var rect: Rect2 = entry[1]
		var local := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)])
		var poly := PackedVector2Array()
		for q in local:
			var v: Vector3 = xf * Vector3(q.x, 0.0, q.y)
			poly.append(Vector2(v.x, v.z))
		var at: Vector2 = (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25
		var site: Dictionary = _site(planner, world, "landmark", "landmark_rect_%d" % index,
			poly, xf.origin.y, at)
		sites.append(site)
		_accumulate(counts, site)
		counts.landmark_rects += 1
	var carriageways := []
	for i in int(world._cw_tab.size() / 5):
		var o: int = i * 5
		var kind: String = world._cw_kinds[world._cw_ki[i]]
		if kind == "zone":
			continue
		carriageways.append({"a": [world._cw_tab[o], world._cw_tab[o + 1]],
			"b": [world._cw_tab[o + 2], world._cw_tab[o + 3]],
			"half_width_m": world._cw_tab[o + 4], "kind": kind})
	var boxes := []
	for tile in world._bspecs:
		var spec: Dictionary = world._bspecs[tile]
		if not spec.has("off"):
			continue
		for i in spec.off.size() - 1:
			var poly: PackedVector2Array = spec.pts.slice(spec.off[i], spec.off[i + 1])
			if poly.size() >= 3:
				boxes.append({"id": "box_%s_%d" % [tile, i],
					"polygon_xz": Array(poly).map(func(p): return [p.x, p.y])})
	var end := _fingerprint(paths)
	var report := {"schema": 1, "complete": start == end,
		"meaning_of_complete": "placed house-kit and landmark-anchor inventory only; no foundation repairs installed",
		"fingerprint_start": start, "fingerprint_end": end,
		"counts": counts, "sites": sites, "carriageways": carriageways,
		"box_footprints": boxes}
	var path := "user://foundation_anchors.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			path = arg.trim_prefix("--report=")
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		push_error("Cannot write foundation anchor report: " + path)
		quit(1)
		return
	out.store_string(JSON.stringify(report))
	print("FOUNDATION_ANCHORS complete=%s counts=%s report=%s" % [report.complete, counts, path])
	quit(int(not report.complete))

func _fingerprint(paths: Array) -> Dictionary:
	var files := {}
	for p in paths:
		files[p] = FileAccess.get_md5(p) if FileAccess.file_exists(p) else "missing"
	return files

func _house_body(world: Node3D, id: String) -> Vector2:
	if world.house_catalog.has(id):
		var dims: Array = world.house_catalog[id].body_footprint_m
		return Vector2(float(dims[0]), float(dims[1]))
	var generic: String = id.trim_suffix("_alt")
	if world.HOUSE.has(generic):
		var shell: Vector3 = world.HOUSE[generic]
		return Vector2(shell.x, shell.z)
	return Vector2.ZERO

func _footprint(xf: Transform3D, size: Vector2) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for q in [Vector2(-size.x, -size.y), Vector2(size.x, -size.y),
			Vector2(size.x, size.y), Vector2(-size.x, size.y)]:
		var p: Vector3 = xf * Vector3(q.x * 0.5, 0.0, q.y * 0.5)
		poly.append(Vector2(p.x, p.z))
	return poly

func _house_entry(world: Node3D, id: String, xf: Transform3D, body: Vector2) -> Vector2:
	var marker = world.kit_markers.get(id, {}).get("entrance")
	var local := Vector3(0.0, 0.0, -body.y * 0.5)
	if marker is Array and marker.size() >= 3:
		local = Vector3(float(marker[0]), float(marker[1]), float(marker[2]))
	var at: Vector3 = xf * local
	return Vector2(at.x, at.z)

func _site(planner, world: Node3D, kind: String, id: String,
		poly: PackedVector2Array, current_anchor_y: float, entry: Vector2) -> Dictionary:
	var plan: Dictionary = planner.make_sampled(poly, func(x: float, z: float): return world.terrain.height(x, z))
	var issue: String = planner.patch_geometry_issue(poly, 1.5)
	var max_burial := 0.0
	var max_gap := 0.0
	var protected_hits := 0
	var apron_street_hits := 0
	var samples := 0
	var signed_area := 0.0
	for i in poly.size():
		signed_area += poly[i].cross(poly[(i + 1) % poly.size()])
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var edge: Vector2 = b - a
		var outward: Vector2 = Vector2(edge.y, -edge.x).normalized() * signf(signed_area)
		var steps := maxi(1, ceili(a.distance_to(b)))
		for j in steps + 1:
			var p: Vector2 = a.lerp(b, float(j) / steps)
			var delta: float = world.terrain.height(p.x, p.y) - current_anchor_y
			max_burial = maxf(max_burial, delta)
			max_gap = maxf(max_gap, -delta)
			protected_hits += int(world._on_street(p))
			for apron_distance in [0.5, 1.0, 1.5]:
				apron_street_hits += int(world._on_street(p + outward * apron_distance))
			samples += 1
	return {"kind": kind, "id": id, "polygon_xz": Array(poly).map(func(p): return [p.x, p.y]),
		"entry_xz": [entry.x, entry.y], "entry_terrain_y": world.terrain.height(entry.x, entry.y),
		"current_anchor_y": current_anchor_y, "current_perimeter_burial_m": max_burial,
		"current_perimeter_gap_m": max_gap, "perimeter_samples": samples,
		"plan_rule": plan.rule, "plan_span_m": plan.span_m, "plan_pad_y": plan.pad_y,
		"plan_pads": plan.terrace_pads, "plan_area_m2": plan.footprint_area_m2,
		"interior_samples": plan.interior_sample_count, "apron_geometry_issue": issue,
		"street_buffer_hits_on_footprint": protected_hits,
		"street_buffer_hits_on_1p5m_apron": apron_street_hits,
		"protected_check_limit": "street carriageway samples only; trail and neighbour buffers unresolved"}

func _accumulate(counts: Dictionary, site: Dictionary):
	counts[site.plan_rule] = int(counts.get(site.plan_rule, 0)) + 1
	counts.apron_geometry_rejected += int(not site.apron_geometry_issue.is_empty())
	counts.street_buffer_hits += int(site.street_buffer_hits_on_footprint > 0)
	counts.apron_street_buffer_sites += int(site.street_buffer_hits_on_1p5m_apron > 0)
