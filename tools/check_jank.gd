# Collision audit for places a rider can reach. Run from game/ with an isolated XDG_DATA_HOME.
# -- --report=PATH writes ranked, machine-readable coordinates for the review gallery.
extends SceneTree

const STEP := 2.0
const RAY_UP := 3.0
const RAY_DOWN := 3.0
const MAX_GAP := 0.35
const MESH_CELL := 8.0
var offenders := []
var worst := []
var counts := {}
var samples := 0
var world: Node3D
var _falls_cells := {}
var player_drops := []
var fingerprint_start := {}
var coverage := {}

func _initialize():
	fingerprint_start = _fingerprint()
	var args: Array = Array(OS.get_cmdline_user_args())
	if not args.any(func(a): return a.begins_with("--probe=")):
		var pending := FileAccess.open(_report_path(), FileAccess.WRITE)
		if pending:
			pending.store_string(JSON.stringify({"schema": 2, "complete": false, "run_state": "in_progress", "fingerprint_start": fingerprint_start}))
	world = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var start := Time.get_ticks_msec()
	# A loaded collider is essential: the audit must never silently measure an unloaded region.
	world.stream([Vector2.ZERO], -1)
	world.terrain.stream(Vector2.ZERO)
	for i in 5:
		await physics_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe="):
			await _collision_probe(arg.trim_prefix("--probe="))
			quit(0)
			return
	_falls_grid()
	await _main_st_grid()
	await _bridge_decks()
	if not "--narrow" in OS.get_cmdline_user_args():
		await _road_trail_sweep()
		_building_footprints()
	await _falls_drop_probe()
	_offenders_write()
	print("JANK samples=%d offenders=%d by_type=%s ms=%d" % [samples, offenders.size(), counts, Time.get_ticks_msec() - start])
	var complete: bool = coverage.get("road_sweep_complete", false) and coverage.has("extruded_building_footprints") and player_drops.size() == 4
	print("FAIL" if not complete or not offenders.is_empty() else "PASS")
	quit(int(not complete or not offenders.is_empty()))

func _fingerprint() -> Dictionary:
	var files := {}
	for path in ["res://../tools/check_jank.gd", "res://world/world_builder.gd", "res://world/terrain.gd", "res://assets/v3/falls_core.glb", "res://data/world.json", "res://data/heightmap_4m.bin"]:
		files[path] = FileAccess.get_md5(path) if FileAccess.file_exists(path) else "missing"
	return {"godot": Engine.get_version_info().get("string", ""),
		"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine"), "files_md5": files}

func _report_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			return arg.trim_prefix("--report=")
	return "user://jank.json"

func _sample(kind: String, id: String, p: Vector2, expected: float, tolerance := MAX_GAP):
	samples += 1
	if not is_finite(p.x) or not is_finite(p.y) or not is_finite(expected):
		_record(kind, id, p, expected, NAN, "nonfinite", 1000.0)
		return
	var from := Vector3(p.x, expected + RAY_UP, p.y)
	var to := Vector3(p.x, expected - RAY_DOWN, p.y)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		_record(kind, id, p, expected, NAN, "missing_collider", RAY_DOWN)
		return
	var actual: float = hit.position.y
	var delta := actual - expected
	if delta > tolerance:
		# A bridge over a path or the water is not a ground failure when its ground is walkable below.
		var low_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + tolerance, p.y), to))
		if low_hit and absf(float(low_hit.position.y) - expected) <= tolerance:
			return
	if absf(delta) > tolerance:
		_record(kind, id, p, expected, actual, "high_collider" if delta > 0 else "fall_through", absf(delta), hit.collider)

func _record(kind: String, id: String, p: Vector2, expected: float, actual: float, issue: String, severity: float, collider: Object = null):
	counts[issue] = int(counts.get(issue, 0)) + 1
	var record := {"type": kind, "id": id, "x": p.x, "z": p.y,
			"drawn_y": expected if is_finite(expected) else null,
			"collider_y": actual if is_finite(actual) else null,
			"issue": issue, "severity_m": severity,
			"collider": str(collider.get_path()) if collider is Node and collider.is_inside_tree() else ""}
	if world._in_falls(p):
		var mesh_y: float = _falls_visual_y(p)
		record["falls_mesh_y"] = mesh_y if is_finite(mesh_y) else null
		record["terrain_y"] = world.terrain.height(p.x, p.y)
		record["surface_y"] = world.surface_y(p)
	if offenders.size() < 2000:
		offenders.append(record)
	if worst.size() < 20:
		worst.append(record)
	else:
		var smallest := 0
		for i in range(1, worst.size()):
			if float(worst[i].severity_m) < float(worst[smallest].severity_m):
				smallest = i
			if severity > float(worst[smallest].severity_m):
				worst[smallest] = record
	return record

func _falls_grid():
	if world.falls == null:
		_record("falls_park", "missing", Vector2.ZERO, 0.0, NAN, "missing_feature", 1000.0)
		return
	_falls_index()
	var xf: Transform3D = world.falls
	var half: Vector2 = world.FALLS_HALF
	for x in range(-int(half.x), int(half.x) + 1, int(STEP)):
		for z in range(-int(half.y), int(half.y) + 1, int(STEP)):
			var q: Vector3 = xf * Vector3(x, 0, z)
			var p := Vector2(q.x, q.z)
			var y: float = _falls_visual_y(p)
			if is_finite(y):
				_sample("falls_park", "falls_%d_%d" % [x, z], p, y, 0.05)

func _main_st_grid():
	var c: Vector2 = world.landmarks_xz.get("main_street", Vector2.INF)
	if c == Vector2.INF:
		return
	var line_no := 0
	var last_focus := Vector2.INF
	for pass_data in world._passes:
		if pass_data[0] != "main_st":
			continue
		for line: PackedVector2Array in pass_data[1]:
			if line.size() < 2:
				continue
			for i in line.size() - 1:
				var a: Vector2 = line[i]
				var b: Vector2 = line[i + 1]
				if (a + b).distance_to(c * 2.0) > 1700.0:
					continue
				var n := maxi(1, ceili(a.distance_to(b) / STEP))
				var side: Vector2 = (b - a).normalized().orthogonal()
				for j in n + 1:
					var mid := a.lerp(b, float(j) / n)
					if last_focus == Vector2.INF or mid.distance_to(last_focus) > 64.0:
						last_focus = mid
						world.terrain.cam.global_position = Vector3(mid.x, world.terrain.height(mid.x, mid.y), mid.y)
						world.terrain.stream(mid)
						world.update_colliders([world.terrain.cam.global_position])
						for frame in 3:
							await physics_frame
					for offset: float in [-7.0, -5.0, -3.0, -1.0, 1.0, 3.0, 5.0, 7.0]:
						var p: Vector2 = mid + side * offset
						_sample("main_street", "main_%d_%d_%d_%d" % [line_no, i, j, roundi(offset)], p, world.ground_y(p))
			line_no += 1

func _bridge_decks():
	for i in world.trail_bridges.size():
		var b: Array = world.trail_bridges[i]
		var centre: Vector2 = b[4]
		world.terrain.cam.global_position = Vector3(centre.x, world.terrain.height(centre.x, centre.y), centre.y)
		world.terrain.stream(centre)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 3:
			await physics_frame
		var along: Vector2 = b[5]
		for d in range(-int(b[1] / 2.0), int(b[1] / 2.0) + 1, int(STEP)):
			var p := centre + along * d
			_sample("trail_bridge", "truss_%d_%d" % [i, d], p, world.deck_y(p) + world.Y.trail)

# Every generated road/trail segment, at <=8 m longitudinal spacing and three
# across-width positions. Group samples by 128 m cell: Terrain3D's dynamic
# physics shape follows a small radius around its camera, so a larger bucket
# would invent missing-collider reports at its far corners.
func _road_trail_sweep():
	const BUCKET := 128.0
	var cells := {}
	var segment_count := 0
	var patch_count := 0
	var line_no := 0
	for pass_data in world._passes:
		var kind: String = pass_data[0]
		if not (kind.begins_with("roads_") or kind in ["trail", "main_st"]):
			continue
		var lines: Array = pass_data[1]
		if not pass_data[2] is PackedFloat32Array:
			for li in lines.size():
				var polygon: PackedVector2Array = lines[li]
				if polygon.size() < 3: continue
				patch_count += 1
				var centre := Vector2.ZERO
				for q in polygon: centre += q
				centre /= polygon.size()
				var points: Array = [centre]
				for i in polygon.size(): points.append((polygon[i] + polygon[(i + 1) % polygon.size()]) * 0.5)
				for j in points.size():
					var p: Vector2 = points[j]
					var key := Vector2i((p / BUCKET).floor())
					cells.get_or_add(key, []).append([kind, "patch_%d_%d" % [patch_count, j], p, world.surface_y(p) + float(pass_data[3])])
			continue
		if kind == "main_st": continue  # denser 2 m Main St grid above
		var widths: PackedFloat32Array = pass_data[2]
		for li in lines.size():
			var line: PackedVector2Array = lines[li]
			var half_width: float = widths[li] * 0.5
			for si in line.size() - 1:
				var a: Vector2 = line[si]
				var b: Vector2 = line[si + 1]
				var length := a.distance_to(b)
				if length < 0.01: continue
				segment_count += 1
				var side := (b - a).orthogonal() / length
				var steps := maxi(1, ceili(length / (4.0 if kind == "trail" else 8.0)))
				var prior_y := NAN
				for j in steps + 1:
					var mid := a.lerp(b, float(j) / steps)
					var centre_y: float = world.ground_y(mid)
					if is_finite(prior_y) and is_finite(centre_y):
						var grade: float = absf(centre_y - prior_y) / (length / steps)
						if grade > 0.12 and kind != "trail":
							var excess_m := (grade - 0.12) * (length / steps)
							var rec: Dictionary = _record(kind, "grade_%d_%d_%d" % [line_no, si, j], mid, prior_y, centre_y, "road_grade_over_12pct", excess_m)
							rec["grade_pct"] = grade * 100.0
							rec["segment_run_m"] = length / steps
					prior_y = centre_y
					for offset in [-half_width * 0.7, 0.0, half_width * 0.7]:
						var p: Vector2 = mid + side * offset
						var key := Vector2i((p / BUCKET).floor())
						cells.get_or_add(key, []).append([kind, "%d_%d_%d_%.1f" % [line_no, si, j, offset], p, world.ground_y(p)])
			line_no += 1
	print("JANK_ROAD_PLAN segments=%d patches=%d cells=%d" % [segment_count, patch_count, cells.size()])
	coverage["road_trail_segments"] = segment_count
	coverage["road_junction_patches"] = patch_count
	coverage["road_trail_cells"] = cells.size()
	var planned := 0
	for cell in cells.values(): planned += cell.size()
	coverage["road_trail_samples_planned"] = planned
	coverage["road_trail_samples_visited"] = 0
	coverage["road_trail_cells_visited"] = 0
	coverage["road_sweep_complete"] = false
	var max_cells := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--road-cells="): max_cells = int(arg.trim_prefix("--road-cells="))
	var keys: Array = cells.keys()
	keys.sort_custom(func(a, b): return a.x < b.x if a.x != b.x else a.y < b.y)
	var swept_cells := 0
	for key: Vector2i in keys:
		var at := Vector2(key) * BUCKET + Vector2.ONE * (BUCKET * 0.5)
		world.terrain.cam.global_position = Vector3(at.x, world.terrain.height(at.x, at.y), at.y)
		world.terrain.stream(at)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 3: await physics_frame
		for e in cells[key]:
			_sample(e[0], e[1], e[2], e[3])
			coverage["road_trail_samples_visited"] += 1
		cells.erase(key)
		swept_cells += 1
		coverage["road_trail_cells_visited"] = swept_cells
		if swept_cells % 25 == 0:
			print("JANK_ROAD_PROGRESS %d/%d cells samples=%d offenders=%s" % [swept_cells, keys.size(), samples, counts])
		if max_cells > 0 and swept_cells >= max_cells:
			return
	coverage["road_sweep_complete"] = true

# Extruded footprint walls start 0.3 m below the lowest corner. A vertical
# terrain range above 0.2 m therefore buries a wall by over 0.5 m somewhere;
# these lots need graded pads (or a local foundation) to meet WP0.
func _building_footprints():
	var tested := 0
	for tile in world._bspecs:
		var spec: Dictionary = world._bspecs[tile]
		if not spec.has("off"): continue
		var off: PackedInt32Array = spec.off
		var pts: PackedVector2Array = spec.pts
		for i in off.size() - 1:
			var lo := INF
			var hi := -INF
			var at := Vector2.ZERO
			var count := off[i + 1] - off[i]
			if count == 0: continue
			for j in range(off[i], off[i + 1]):
				var p: Vector2 = pts[j]
				var y: float = world.terrain.height(p.x, p.y)
				lo = minf(lo, y)
				hi = maxf(hi, y)
				at += p
			tested += 1
			if hi - lo + 0.3 > 0.5:
				_record("building_footprint", "box_%s_%d" % [tile, i], at / count, hi,
					lo - 0.3, "building_buried_over_0.5m", hi - lo + 0.3)
	print("JANK_BUILDINGS boxes=%d" % tested)
	coverage["extruded_building_footprints"] = tested

# Physical player-sized capsule, released onto the four baseline low spots. It uses the player's
# 0.35 m radius / 1.8 m height and move_and_slide(), so a visual-grid mismatch alone cannot pass as fall-through.
func _falls_drop_probe():
	world.terrain.cam.global_position = Vector3.ZERO
	world.terrain.stream(Vector2.ZERO)
	for frame in 4:
		await physics_frame
	var spots := [Vector2(24, 0), Vector2(-24, 0), Vector2(-22, 8), Vector2(22, 8)]
	for local in spots:
		var q: Vector3 = world.falls * Vector3(local.x, 0, local.y)
		var p := Vector2(q.x, q.z)
		var expected: float = _falls_visual_y(p)
		if not is_finite(expected):
			_record("player_drop", "nonfinite", p, expected, NAN, "nonfinite", 1000.0)
			continue
		var rider := CharacterBody3D.new()
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.35
		shape.height = 1.8
		col.shape = shape
		rider.add_child(col)
		root.add_child(rider)
		rider.global_position = Vector3(p.x, expected + 2.9, p.y)
		for frame in 90:
			rider.velocity = Vector3(0, maxf(-20.0, rider.velocity.y - 9.8 / 60.0), 0)
			rider.move_and_slide()
			await physics_frame
		var foot := rider.global_position.y - shape.height / 2.0
		var gap := foot - expected
		var coarse := _capsule_support(p, shape.radius, 0.02)
		var support := _capsule_support(p, shape.radius, 0.01)
		var support_gap: float = foot - float(support.y)
		player_drops.append({"local_xz": [local.x, local.y], "x": p.x, "z": p.y,
			"drawn_y": expected, "foot_y": foot, "centre_gap_m": gap,
			"geometric_support_y_1cm": support.y, "contact_xz_1cm": [support.at.x, support.at.y],
			"support_gap_m": support_gap, "support_convergence_2cm_to_1cm_m": absf(float(support.y) - float(coarse.y))})
		print("PLAYER_DROP local=%s drawn_y=%.4f foot_y=%.4f centre_gap_m=%.4f support_y=%.4f support_gap_m=%.4f contact=%s" % [local, expected, foot, gap, support.y, support_gap, support.at])
		if absf(support_gap) > 0.05:
			_record("player_drop", "falls_%d_%d" % [int(local.x), int(local.y)], p, expected, foot,
				"player_fall_through" if support_gap < 0.0 else "player_above_surface", absf(support_gap))
		rider.queue_free()
		await physics_frame

# The bottom of a radius-r capsule lands above the triangle directly below its
# centre on slopes. Numerically sample the rendered triangles under the
# hemisphere and report convergence between 2 cm and 1 cm lattices.
func _capsule_support(p: Vector2, radius: float, sample_step: float) -> Dictionary:
	var best := -INF
	var contact := p
	var extent := ceili(radius / sample_step)
	for xi in range(-extent, extent + 1):
		for zi in range(-extent, extent + 1):
			var offset := Vector2(xi, zi) * sample_step
			var dist2 := offset.length_squared()
			if dist2 > radius * radius: continue
			var q := p + offset
			var y := _falls_visual_y(q)
			if not is_finite(y): continue
			var required_foot := y + sqrt(maxf(0.0, radius * radius - dist2)) - radius
			if required_foot > best:
				best = required_foot
				contact = q
	return {"y": best, "at": contact}

func _collision_probe(mode: String):
	print("PROBE_ENGINE ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var disabled := 0
	for id in ["falls_park", "liberty_bridge"]:
		for s: CollisionShape3D in world.landmarks[id].find_children("*", "CollisionShape3D", true, false):
			if s.shape is ConcavePolygonShape3D:
				var faces: PackedVector3Array = s.shape.get_faces()
				var nonfinite := 0
				var degenerate := 0
				for i in range(0, faces.size() - 2, 3):
					var a := faces[i]
					var b := faces[i + 1]
					var c := faces[i + 2]
					if not a.is_finite() or not b.is_finite() or not c.is_finite():
						nonfinite += 1
					elif (b - a).cross(c - a).length_squared() < 1e-12:
						degenerate += 1
				print("PROBE_SHAPE %s/%s faces=%d nonfinite=%d degenerate=%d" % [id, s.name, faces.size() / 3, nonfinite, degenerate])
	if mode == "terrain_off":
		world.terrain.t3d.collision_mode = 0
	elif mode == "falls_off":
		for id in ["falls_park", "liberty_bridge"]:
			for s: CollisionShape3D in world.landmarks[id].find_children("*", "CollisionShape3D", true, false):
				s.disabled = true
				disabled += 1
	for frame in 3:
		await physics_frame
	if mode == "road":
		for p in [Vector2(-57.1039, 10.4362), Vector2(-67.7892, 4.6206), Vector2(-60.9441, 2.3591)]:
			print("PROBE_ROAD p=%s falls_mesh_y=%.3f falls_grid_y=%.3f terrain_y=%.3f surface_y=%.3f deck_y=%.3f" % [p, _falls_visual_y(p), world.falls_y(p), world.terrain.height(p.x, p.y), world.surface_y(p), world.deck_y(p)])
			_sample("main_street", "road_probe", p, world.surface_y(p) + world.Y.roads)
		print("PROBE result=", offenders)
		return
	for local in [Vector2(24, 0), Vector2(-24, 0), Vector2(-22, 8), Vector2(22, 8)]:
		var q: Vector3 = world.falls * Vector3(local.x, 0, local.y)
		var p := Vector2(q.x, q.z)
		var exact := _falls_visual_y(p)
		print("PROBE mode=%s disabled_shapes=%d local=%s p=%s grid_y=%.3f mesh_y=%.3f terrain_y=%.3f" % [mode, disabled, local, p, world.falls_y(p), exact, world.terrain.height(p.x, p.y)])
		_sample("probe", mode, p, exact, 0.5)
	print("PROBE result=", offenders)

func _falls_visual_y(p: Vector2) -> float:
	if _falls_cells.is_empty():
		_falls_index()
	var key := Vector2i((p / MESH_CELL).floor())
	var best := -INF
	for tri: Array in _falls_cells.get(key, []):
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var c2 := Vector2(c.x, c.z)
		var area := (b2 - a2).cross(c2 - a2)
		if absf(area) < 1e-8:
			continue
		var wb := (p - a2).cross(c2 - a2) / area
		var wc := (b2 - a2).cross(p - a2) / area
		if wb < -1e-5 or wc < -1e-5 or wb + wc > 1.00001:
			continue
		best = maxf(best, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return best

func _falls_index():
	var m: MeshInstance3D = world.landmarks.falls_park.find_child("falls_park_terrain", true, false)
	if m == null:
		return
	var faces: PackedVector3Array = m.mesh.get_faces()
	for i in range(0, faces.size() - 2, 3):
		var a: Vector3 = m.global_transform * faces[i]
		var b: Vector3 = m.global_transform * faces[i + 1]
		var c: Vector3 = m.global_transform * faces[i + 2]
		var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
		var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
		var lk := Vector2i((lo / MESH_CELL).floor())
		var hk := Vector2i((hi / MESH_CELL).floor())
		for x in range(lk.x, hk.x + 1):
			for z in range(lk.y, hk.y + 1):
				_falls_cells.get_or_add(Vector2i(x, z), []).append([a, b, c])

func _offenders_write():
	offenders.sort_custom(func(a, b): return a.severity_m > b.severity_m)
	worst.sort_custom(func(a, b): return a.severity_m > b.severity_m)
	var top := worst.duplicate()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var source: Dictionary = parsed if parsed is Dictionary else {}
	var inventory := {"road_lines": source.get("roads", []).size(), "trail_lines": source.get("trail", []).size(),
		"park_polygons": source.get("parks", []).size(), "water_polygons": source.get("water", []).size(),
		"landmarks": world.landmarks.size(), "trail_bridges": world.trail_bridges.size()}
	var gallery := []
	for e in top:
		var py: float = float(e.drawn_y) if e.drawn_y != null else world.terrain.height(float(e.x), float(e.z))
		gallery.append({"id": e.id, "issue": e.issue, "severity_m": e.severity_m,
			"eye": [float(e.x) + 8.0, py + 6.0, float(e.z) + 8.0],
			"target": [e.x, py + 1.0, e.z]})
	var total: int = counts.values().reduce(func(a, b): return a + b, 0)
	var tested := ["falls_park_visible_mesh_2m", "main_street_ribbon_2m", "srt_truss_deck_centreline_2m", "player_capsule_drop_4"]
	if coverage.has("road_trail_segments"):
		tested.append("all_road_trail_segments_8m_roads_4m_trail_three_across")
		tested.append("all_extruded_building_footprints_vertices")
	var complete: bool = coverage.get("road_sweep_complete", false) and coverage.has("extruded_building_footprints") and player_drops.size() == 4
	var report := {"schema": 2, "complete": complete, "fingerprint_start": fingerprint_start, "fingerprint_end": _fingerprint(),
		"samples": samples, "offender_count": total,
		"offenders_truncated": total > offenders.size(),
		"counts": counts, "inventory": inventory, "coverage": coverage, "tested": tested,
		"worst20": top, "gallery_poses": gallery, "player_drops": player_drops, "offenders": offenders}
	var path := _report_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "\t"))
		print("JANK_REPORT ", path)
	else:
		push_error("Cannot write jank report: " + path)
