extends SceneTree
## Sample possible shelters and signs against the current street network.
## godot --headless --path game -s ../tools/probe_greenlink_clearance.gd -- --report=/absolute/path.json
const TERRACE = preload("res://world/court_terrace.gd")

var w: Node3D
var occupied := {}

func _initialize():
	run.call_deferred()

func cell(q: Vector2) -> Vector2i:
	return Vector2i((q / 8.0).floor())

func occupy(p: Vector2, r: float):
	var lo := cell(p - Vector2.ONE * (r + 1.0))
	var hi := cell(p + Vector2.ONE * (r + 1.0))
	for i in range(lo.x, hi.x + 1):
		for j in range(lo.y, hi.y + 1):
			occupied.get_or_add(Vector2i(i, j), []).append([p, r])

func build_occupied():
	var sizes := {"bench": 1.25, "picnic_table": 1.8, "lamp_post_main_st": 0.4, "lamp_post_cobra": 0.45,
		"planter": 0.95, "fire_hydrant": 0.5, "trash_bin": 0.55, "historical_marker": 0.65,
		"bike_rack": 1.25, "park_sign": 1.5, "little_free_library": 0.85}
	for k in sizes:
		for pose: Transform3D in w.props.get(k, []):
			occupy(Vector2(pose.origin.x, pose.origin.z), sizes[k])
	for key in w._parked:
		for block in w._parked[key]:
			for kind in w._parked[key][block]:
				for pose: Transform3D in w._parked[key][block][kind][0]:
					for z: float in [-1.44, 0.0, 1.44]:
						var pt: Vector3 = pose * (Vector3.BACK * z)
						occupy(Vector2(pt.x, pt.z), 1.35)
	for q in w._market_sites:
		occupy(q, 3.0)
	for spot in w.KITCHENS:
		occupy(spot[0], 4.2)
	for key in TERRACE.COUNTERS:
		occupy(TERRACE.COUNTERS[key][0], 1.8)

func pt_clear(q: Vector2, r: float) -> bool:
	if w.in_carriageway(q, r) or w._on_trail(q):
		return false
	if w._in_river_water(q, r) or w._in_pond(q):
		return false
	if not w._poly_at(q).is_empty() or w._under_landmark(q):
		return false
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if not w._poly_at(q + dir * r).is_empty():
			return false
		if w._on_trail(q + dir * (r + 0.5)):
			return false
	for index in w.trees_near(q, r + 1.2):
		if q.distance_squared_to(w.tree_spots[index]) < (r + 0.65) * (r + 0.65):
			return false
	for item in occupied.get(cell(q), []):
		if q.distance_to(item[0]) < item[1] + r:
			return false
	return true

func box_clear(origin: Vector2, right: Vector2, back: Vector2, dx: float, dz: float, half_w: float, half_d: float, max_slope := 0.45) -> Dictionary:
	var c := origin + right * dx + back * dz
	var y0: float = w.terrain.height(c.x, c.y)
	var min_y := y0
	var max_y := y0
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			var p := c + right * (sx * half_w) + back * (sz * half_d)
			if not pt_clear(p, 0.45):
				return {"ok": false}
			var py: float = w.terrain.height(p.x, p.y)
			min_y = minf(min_y, py)
			max_y = maxf(max_y, py)
	# Also verify clear boarding approach directly in front of the structure
	for sx: float in [-0.7, 0.0, 0.7]:
		var front_p := c + right * (sx * half_w) - back * (half_d + 0.75)
		if not w._poly_at(front_p).is_empty() or w._under_landmark(front_p) or w._in_river_water(front_p, 0.4):
			return {"ok": false}
	var drop := max_y - min_y
	if drop > max_slope:
		return {"ok": false}
	return {"ok": true, "dx": snappedf(dx, 0.05), "dz": snappedf(dz, 0.05), "slope": snappedf(drop, 0.01)}

func find_slot(origin: Vector2, right: Vector2, back: Vector2, half_w: float, half_d: float, dx_list: Array, dz_list: Array, max_slope := 0.45) -> Dictionary:
	for dz: float in dz_list:
		for dx: float in dx_list:
			var res := box_clear(origin, right, back, dx, dz, half_w, half_d, max_slope)
			if res.ok:
				return res
	return {"ok": false}

func run():
	var report := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report=arg.trim_prefix("--report=")
	if report.is_empty():
		push_error("Specify --report=<output file>")
		quit(2)
		return
	seed(1906)
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var access: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json"))
	w = load("res://world/world_builder.gd").new()
	w.force_quality = "High"
	w.prepared_boot = true
	root.add_child(w)
	w._bc_late_step(1e9)
	w.trees_near(Vector2.ZERO, 1.0)
	build_occupied()

	var out := {}
	var sh_ok := 0
	var be_ok := 0
	var sol_ok := 0
	var pad_ok := 0
	for r in places.routes:
		var pts := PackedVector2Array()
		for pt in r.pts:
			pts.append(Vector2(pt[0], pt[1]))
		var cum := PackedFloat32Array([0.0])
		for i in pts.size() - 1:
			cum.append(cum[i] + pts[i].distance_to(pts[i + 1]))
		for stop_idx in r.stops.size():
			var key := "%s_%d" % [r.id, stop_idx]
			var row: Array = access.stops.get(key, [])
			if row.size() == 1:
				continue
			var at := Vector2(row[0], row[1])
			var s_val: float = float(r.stops[stop_idx][0])
			var stop_i := clampi(cum.bsearch(s_val) - 1, 0, pts.size() - 2)
			var along: Vector2 = (pts[stop_i + 1] - pts[stop_i]).normalized()
			var side := Vector2(-along.y, along.x)
			var toward := -side
			var basis := Basis.looking_at(Vector3(toward.x, 0.0, toward.y), Vector3.UP)
			var right := Vector2(basis.x.x, basis.x.z).normalized()
			var back := Vector2(basis.z.x, basis.z.z).normalized()

			# Test shelter slot (3.2m wide x 1.5m deep, placed slightly offset along curb and back from sign)
			var sh := find_slot(at, right, back, 1.65, 0.80,
				[-2.4, 2.4, -3.2, 3.2, -1.8, 1.8, -4.0, 4.0],
				[1.35, 1.85, 2.35, 0.95, 2.85], 0.42)
			# Test classic bench slot (2.0m wide x 0.75m deep)
			var be := find_slot(at, right, back, 1.05, 0.42,
				[-1.8, 1.8, -2.5, 2.5, -1.3, 1.3, -3.2, 3.2],
				[1.05, 1.45, 1.90, 0.70, 2.40], 0.45)
			# Test SolStop solar bench slot (1.3m wide x 0.65m deep)
			var sol := find_slot(at, right, back, 0.75, 0.40,
				[-1.6, 1.6, -2.2, 2.2, -1.1, 1.1, -2.8, 2.8],
				[0.95, 1.35, 1.80, 0.65, 2.20], 0.45)
			# Check if on sidewalk already
			var walks: Array = w._walk_segs_near(at, 6.0)
			var walk_d := 99.0
			for sg in walks:
				walk_d = minf(walk_d, at.distance_to(Geometry2D.get_closest_point_to_segment(at, sg[0], sg[1])) - sg[2])
			# Check pad clearance directly around sign
			var pad := box_clear(at, right, back, 0.0, 0.55, 0.85, 0.65, 0.35)
			if sh.ok: sh_ok += 1
			if be.ok: be_ok += 1
			if sol.ok: sol_ok += 1
			if pad.ok: pad_ok += 1
			out[key] = {
				"walk_d": snappedf(walk_d, 0.05),
				"shelter": sh,
				"bench": be,
				"solstop": sol,
				"pad": pad.ok,
				"slope_sign": snappedf(absf(w.terrain.height(at.x + back.x, at.y + back.y) - w.terrain.height(at.x, at.y)), 0.02),
			}
	var f := FileAccess.open(report, FileAccess.WRITE)
	if not f:
		push_error("Could not open " + report)
		quit(2)
		return
	var audit := {"stops":out, "access_sha256":FileAccess.get_sha256("res://data/content/street_access.json"),
		"routes_sha256":FileAccess.get_sha256("res://data/places.json")}
	f.store_string(JSON.stringify(audit))
	f.close()
	print("AUDIT DONE stops=%d shelter_clear=%d bench_clear=%d solstop_clear=%d pad_clear=%d" % [out.size(), sh_ok, be_ok, sol_ok, pad_ok])
	w.queue_free()
	await process_frame
	quit(0)
