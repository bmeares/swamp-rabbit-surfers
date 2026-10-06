# Collision audit for places a rider can reach. Run from game/ with an isolated XDG_DATA_HOME.
# -- --report=PATH writes ranked, machine-readable coordinates for the review gallery.
extends SceneTree

class SwimContext:
	extends Node
	var world: Node3D
	var main: RefCounted

class MainContext:
	extends RefCounted
	var wj: Dictionary

const STEP := 2.0
const RAY_UP := 3.0
const RAY_DOWN := 3.0
const MAX_GAP := 0.35
const MESH_CELL := 8.0
const RAISED_WALK_KINDS := ["sidewalk", "main_walk", "bulbout"]
var offenders := []
var worst := []
var counts := {}
var samples := 0
var world: Node3D
var _falls_cells := {}
var player_drops := []
var fingerprint_start := {}
var coverage := {}
var audit_scope := "whole_world"
var exclusion_rect := Rect2()
var known_hills := []
var known_hill_ids := {}
var _edge_capsule: CapsuleShape3D
var cleared_edge_fallback := []
var vertical_only_miss := []  # ray traversal failure with exact-height terrain and physical body contact
var mesh_only := false
var city_only := false
var core_only := false

func _initialize():
	if "--falls-only" in OS.get_cmdline_user_args(): audit_scope = "falls_park_surface_and_capsule"
	city_only = "--city-only" in OS.get_cmdline_user_args()
	core_only = "--narrow" in OS.get_cmdline_user_args()
	_load_known_hills()
	if "--outside-falls" in OS.get_cmdline_user_args():
		audit_scope = "outside_falls_district_plus_50m"
		exclusion_rect = _district_exclusion_rect()
	mesh_only = "--mesh-only" in OS.get_cmdline_user_args()
	if mesh_only:
		assert(audit_scope == "outside_falls_district_plus_50m")
		audit_scope += "_rendered_walk_mesh"
	fingerprint_start = _fingerprint()
	var args: Array = Array(OS.get_cmdline_user_args())
	if not args.any(func(a): return a.begins_with("--probe=")):
		var pending := FileAccess.open(_report_path(), FileAccess.WRITE)
		if pending:
			pending.store_string(JSON.stringify({"schema": 3, "complete": false, "run_state": "in_progress",
				"scope": {"id": audit_scope}, "fingerprint_start": fingerprint_start}))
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
			if arg.trim_prefix("--probe=") == "vertical_only_114":
				var vertical_pass: bool = await _vertical_only_114_probe()
				quit(int(not vertical_pass))
				return
			if arg.trim_prefix("--probe=") == "edge_missing":
				var probe_pass: bool = await _edge_missing_probe()
				quit(int(not probe_pass))
				return
			await _collision_probe(arg.trim_prefix("--probe="))
			quit(0)
			return
	if mesh_only:
		await _road_mesh_sweep()
		_offenders_write()
		var mesh_complete: bool = _coverage_complete() and _source_valid()
		print("JANK_MESH samples=%d offenders=%d tiles=%d/%d triangles=%d failed_evaluations=%d fallback=%d" % [
			samples, counts.values().reduce(func(a, b): return a + b, 0),
			coverage.get("rendered_walk_tiles_visited", 0), coverage.get("rendered_walk_tiles_planned", 0),
			coverage.get("rendered_walk_triangles_visited", 0),
			coverage.get("rendered_walk_failed_sample_evaluations", 0), cleared_edge_fallback.size()])
		print("PASS" if mesh_complete and offenders.is_empty() and _edge_fallback_policy_pass() else "FAIL")
		quit(int(not mesh_complete or not offenders.is_empty() or not _edge_fallback_policy_pass()))
		return
	if "--grade-only" in OS.get_cmdline_user_args():
		await _road_trail_sweep()
		_offenders_write()
		quit(int(not offenders.is_empty()))
		return
	if "--water-only" in OS.get_cmdline_user_args():
		_water_volume_sweep()
		_offenders_write()
		quit(int(not offenders.is_empty()))
		return
	if "--falls-drops-only" in OS.get_cmdline_user_args():
		_falls_index()
		await _falls_drop_probe()
		_offenders_write()
		quit(int(not offenders.is_empty()))
		return
	if "--falls-only" in OS.get_cmdline_user_args():
		_falls_grid()
		await _falls_drop_probe()
		_offenders_write()
		quit(int(not offenders.is_empty()))
		return
	if audit_scope == "whole_world":
		_falls_grid()
	_offenders_write() # Keep partial evidence even if a later broad sweep is interrupted.
	await _main_st_grid()
	await _bridge_decks()
	if audit_scope == "whole_world":
		await _core_bridge_probe()
	_offenders_write()
	if not "--narrow" in OS.get_cmdline_user_args():
		await _road_trail_sweep()
		_offenders_write()
		await _park_grid_sweep()
		await _landmark_pad_sweep()
		_water_volume_sweep()
		_building_footprints()
	if audit_scope == "whole_world":
		await _falls_drop_probe()
	_offenders_write()
	print("JANK samples=%d offenders=%d by_type=%s ms=%d" % [samples, offenders.size(), counts, Time.get_ticks_msec() - start])
	var complete: bool = _coverage_complete() and _source_valid()
	print("FAIL" if not complete or not offenders.is_empty() or not _edge_fallback_policy_pass() else "PASS")
	quit(int(not complete or not offenders.is_empty() or not _edge_fallback_policy_pass()))

func _fingerprint() -> Dictionary:
	var files := {}
	for path in ["res://../tools/check_jank.gd", "res://world/world_builder.gd", "res://world/terrain.gd", "res://world/raised_roads.gd",
			"res://world/falls_district.gd", "res://world/foundations.gd", "res://assets/v3/falls_core.glb",
			"res://data/falls_district.json",
			"res://data/world.json", "res://data/buildings.bin", "res://data/landmarks.json",
			"res://data/known_hills.json",
			"res://data/heightmap_4m.bin"]:
		files[path] = FileAccess.get_md5(path) if FileAccess.file_exists(path) else "missing"
	return {"godot": Engine.get_version_info().get("string", ""),
		"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine"), "files_md5": files}

func _district_exclusion_rect() -> Rect2:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var lo := Vector2.INF
	var hi := -Vector2.INF
	if data is Dictionary:
		for line in data.get("paths", []):
			for q in line.get("pts", []):
				var p := Vector2(float(q[0]), float(q[1]))
				lo = lo.min(p)
				hi = hi.max(p)
		for feature in data.get("features", []):
			if feature.has("xz"):
				var p := Vector2(float(feature.xz[0]), float(feature.xz[1]))
				lo = lo.min(p)
				hi = hi.max(p)
	if not lo.is_finite() or not hi.is_finite():
		push_error("Falls district bounds unavailable; outside-Falls audit cannot run")
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	return Rect2(lo - Vector2.ONE * 50.0, hi - lo + Vector2.ONE * 100.0)

func _excluded(p: Vector2) -> bool:
	if city_only and (absf(p.x) > 1700.0 or p.y < -1800.0 or p.y > 1300.0): return true
	return audit_scope != "whole_world" and exclusion_rect.has_point(p)

func _source_valid() -> bool:
	var ended: Dictionary = _fingerprint()
	if audit_scope == "whole_world":
		return ended == fingerprint_start
	if ended.godot != fingerprint_start.godot or ended.physics_engine != fingerprint_start.physics_engine:
		return false
	for path in ["res://../tools/check_jank.gd", "res://world/world_builder.gd", "res://world/terrain.gd", "res://world/raised_roads.gd",
			"res://world/foundations.gd", "res://data/world.json", "res://data/buildings.bin",
			"res://data/landmarks.json", "res://data/known_hills.json", "res://data/heightmap_4m.bin"]:
		if ended.files_md5[path] != fingerprint_start.files_md5[path]:
			return false
	return true

func _load_known_hills():
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/known_hills.json"))
	if not parsed is Dictionary or parsed.get("schema", 0) != 1:
		push_error("Known hills list is missing or invalid")
		return
	known_hills = parsed.get("reviewed_exceptions", [])
	for entry in known_hills:
		if not entry is Dictionary or str(entry.get("street_name", "")).is_empty() or \
			str(entry.get("evidence", "")).is_empty() or not entry.get("segment_ids", []) is Array or \
			float(entry.get("measured_max_grade_pct", 0.0)) <= 12.0:
			push_error("Invalid known hill exception: " + str(entry))
			continue
		for id in entry.segment_ids:
			known_hill_ids[str(id)] = entry

func _report_path() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			return arg.trim_prefix("--report=")
	return "user://jank.json"

func _sample(kind: String, id: String, p: Vector2, expected: float, tolerance := MAX_GAP):
	if _excluded(p):
		coverage["samples_excluded_by_scope"] = int(coverage.get("samples_excluded_by_scope", 0)) + 1
		return
	samples += 1
	if not is_finite(p.x) or not is_finite(p.y) or not is_finite(expected):
		_record(kind, id, p, expected, NAN, "nonfinite", 1000.0)
		return
	var from := Vector3(p.x, expected + RAY_UP, p.y)
	var to := Vector3(p.x, expected - RAY_DOWN, p.y)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		var vertical_evidence := {}
		if _vertical_only_supported(p, from, to, expected, vertical_evidence):
			vertical_only_miss.append({"type": kind, "id": id, "x": p.x, "z": p.y,
				"drawn_y": expected, "evidence": vertical_evidence})
			return
		# Terrain3D's trimesh raycast can miss exactly on a 4 m triangle edge.
		# Count that as supported only when a real rider-sized capsule intersects
		# the terrain and an opposite pair of 5 cm rays matches its height.
		var contact_expected: float = expected - float(world.lift_at(p)) if kind == "main_street" or kind == "trail" or kind.begins_with("roads_") else expected
		var evidence := {}
		if _edge_capsule_supported(p, contact_expected, evidence):
			coverage["ray_edge_capsule_confirmed"] = int(coverage.get("ray_edge_capsule_confirmed", 0)) + 1
			cleared_edge_fallback.append({"result": "cleared_edge_fallback", "type": kind, "id": id,
				"x": p.x, "z": p.y, "drawn_expected_y": expected, "contact_expected_y": contact_expected,
				"evidence": evidence})
			return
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

func _vertical_only_supported(p: Vector2, from: Vector3, to: Vector3, drawn_y: float, evidence: Dictionary) -> bool:
	if world.terrain.t3d == null or world._in_falls(p):
		return false
	var terrain_y: float = world.terrain.height(p.x, p.y)
	if not is_finite(terrain_y):
		return false
	var ray_y := NAN
	var matched_shift := Vector3.ZERO
	for shift in [Vector3(0.01, 0.0, 0.01), Vector3(-0.01, 0.0, -0.01),
			Vector3(0.01, 0.0, -0.01), Vector3(-0.01, 0.0, 0.01)]:
		var ray: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from + shift, to + shift))
		if ray.is_empty() or ray.get("collider") != world.terrain.t3d:
			continue
		var candidate_y: float = float(ray.position.y)
		if absf(candidate_y - terrain_y) <= 0.05 and absf(drawn_y - candidate_y) <= 0.05:
			ray_y = candidate_y
			matched_shift = shift
			break
	if not is_finite(ray_y):
		return false
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis(), Vector3(p.x, terrain_y + 0.20, p.y))
	var overlaps: Array[Dictionary] = root.get_world_3d().direct_space_state.intersect_shape(query, 32)
	if not overlaps.any(func(item): return item.get("collider") == world.terrain.t3d):
		return false
	evidence["offset_m"] = [matched_shift.x, matched_shift.z]
	evidence["offset_ray_y"] = ray_y
	evidence["terrain_y"] = terrain_y
	evidence["terrain_shape_overlap"] = true
	evidence["sphere_radius_m"] = 0.25
	return true

func _vertical_only_114_probe() -> bool:
	var source := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-road-mesh-10tile-boundary48.json"
	var report: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var sites := []
	for item in report.offenders:
		if item.type == "roads_primary" and item.issue == "rendered_walk_missing_collider":
			sites.append(item)
	if sites.size() != 114:
		print("VERTICAL_ONLY_114 FAIL source_count=", sites.size())
		return false
	var focus := Vector2(-16.0, -1106.0)
	world.terrain.cam.global_position = Vector3(focus.x, world.terrain.height(focus.x, focus.y) + 2.0, focus.y)
	world.terrain.stream(focus)
	world._build_tile(Vector2i(-1, -5))
	world.update_colliders([world.terrain.cam.global_position])
	world.terrain.t3d.get_collision().update(true)
	for frame in 10:
		await physics_frame
	var vertical_miss := 0
	var classified := 0
	var failure_examples := []
	for site in sites:
		var p := Vector2(float(site.x), float(site.z))
		var expected: float = world.surface_y(p, false)
		var from := Vector3(p.x, maxf(float(site.drawn_y), expected) + 0.35, p.y)
		var to := Vector3(p.x, minf(float(site.drawn_y), expected) - 3.0, p.y)
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		if hit.is_empty():
			vertical_miss += 1
		var evidence := {}
		if hit.is_empty() and _vertical_only_supported(p, from, to, float(site.drawn_y), evidence):
			classified += 1
		elif failure_examples.size() < 10:
			failure_examples.append({"x": p.x, "z": p.y, "drawn_y": site.drawn_y,
				"terrain_y": world.terrain.height(p.x, p.y), "hit": hit.get("position", "none")})
	print("VERTICAL_ONLY_114 %s" % JSON.stringify({"source": source, "vertical_miss": vertical_miss,
		"classified": classified, "failed": sites.size() - classified, "examples": failure_examples}))
	return vertical_miss == 114 and classified == 114

func _edge_capsule_supported(p: Vector2, expected: float, evidence := {}) -> bool:
	if world.terrain.t3d == null or world._in_falls(p):
		return false
	if _edge_capsule == null:
		_edge_capsule = CapsuleShape3D.new()
		_edge_capsule.radius = 0.35
		_edge_capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _edge_capsule
	# Bottom is 3 cm below the expected contact height. This proves the
	# rider-sized shape can make contact inside the required +/-5 cm band.
	query.transform = Transform3D(Basis(), Vector3(p.x, expected + 0.87, p.y))
	var overlaps: Array[Dictionary] = root.get_world_3d().direct_space_state.intersect_shape(query, 32)
	if not overlaps.any(func(item): return item.get("collider") == world.terrain.t3d):
		return false
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		var both := true
		var offsets := []
		for sign in [-1.0, 1.0]:
			var q: Vector2 = p + axis * sign * 0.05
			var terrain_y: float = world.terrain.height(q.x, q.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, expected + RAY_UP, q.y),
					Vector3(q.x, expected - RAY_DOWN, q.y)))
			if hit.is_empty() or hit.get("collider") != world.terrain.t3d or \
					absf(float(hit.position.y) - terrain_y) > 0.05 or \
					absf(float(hit.position.y) - expected) > 0.05:
				both = false
				break
			offsets.append({"x": q.x, "z": q.y, "collider_y": float(hit.position.y),
				"terrain_y": terrain_y, "delta_expected_m": float(hit.position.y) - expected})
		if both:
			evidence["capsule_radius_m"] = 0.35
			evidence["capsule_height_m"] = 1.8
			evidence["capsule_bottom_y"] = expected - 0.03
			evidence["terrain_overlap"] = true
			evidence["offset_axis"] = [axis.x, axis.y]
			evidence["offset_rays"] = offsets
			return true
	return false

func _edge_missing_probe() -> bool:
	var source := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-park42-after-retest-6811.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--edge-source="):
			source = arg.trim_prefix("--edge-source=")
	var report = JSON.parse_string(FileAccess.get_file_as_string(source))
	if not report is Dictionary or not report.get("complete", false):
		print("EDGE_MISSING_PROBE FAIL invalid_source=", source)
		return false
	var failures := []
	var checked := 0
	for item in report.get("points", []):
		if item.get("retest_result") != "missing_collider":
			continue
		checked += 1
		var p := Vector2(float(item.x), float(item.z))
		var expected := float(item.expected_y)
		world.terrain.cam.global_position = Vector3(p.x, expected + 2.0, p.y)
		world.terrain.stream(p)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 5:
			await physics_frame
		var contact_expected: float = expected - float(world.lift_at(p)) if item.type == "main_street" or item.type == "trail" or str(item.type).begins_with("roads_") else expected
		if not _edge_capsule_supported(p, contact_expected):
			failures.append({"id": item.id, "at": p, "expected": expected})
	var passed := checked == 56 and failures.is_empty()
	print("EDGE_MISSING_PROBE checked=%d capsule_and_opposite_ray_supported=%d failures=%s source=%s %s" % [
		checked, checked - failures.size(), failures, source, "PASS" if passed else "FAIL"])
	return passed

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
	coverage["falls_capsule_grid_samples"] = 0
	var xf: Transform3D = world.falls
	var half: Vector2 = world.FALLS_HALF
	for x in range(-int(half.x), int(half.x) + 1, int(STEP)):
		for z in range(-int(half.y), int(half.y) + 1, int(STEP)):
			var q: Vector3 = xf * Vector3(x, 0, z)
			var p := Vector2(q.x, q.z)
			var y: float = _falls_visual_y(p)
			if is_finite(y):
				_sample("falls_park", "falls_%d_%d" % [x, z], p, y, 0.05)
				if "--fast-falls" not in OS.get_cmdline_user_args(): _capsule_grid_sample("falls_%d_%d" % [x, z], p, y)

# The exact rendered contact point for a radius-0.35 m capsule is found from a
# 2 cm lattice. Raycast at that contact, then compare the collider height with
# the rendered triangle there. The four physical drops separately verify the
# engine's actual capsule response; casting a shape at every grid point floods
# Godot's concave-shape normalizer and is prohibitively expensive.
func _capsule_grid_sample(id: String, p: Vector2, centre_y: float):
	coverage["falls_capsule_grid_samples"] += 1
	var support: Dictionary = _capsule_support(p, 0.35, 0.02)
	if not is_finite(float(support.y)):
		_record("falls_capsule_grid", id, p, centre_y, NAN, "capsule_missing_visual_support", 2.5)
		return
	var contact: Vector2 = support.at
	var visual_contact: float = _falls_visual_y(contact)
	var from := Vector3(contact.x, visual_contact + 0.35, contact.y)
	var to := Vector3(contact.x, visual_contact - 3.0, contact.y)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
	if hit.is_empty():
		_record("falls_capsule_grid", id, contact, visual_contact, NAN, "capsule_contact_missing_collider", 3.0)
		return
	var foot: float = float(hit.position.y) + float(support.y) - visual_contact
	var gap: float = foot - float(support.y)
	var collider: Object = hit.get("collider")
	if gap > 0.05 and collider is Node and "liberty_bridge" in str(collider.get_path()):
		var below: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(contact.x, visual_contact + 0.05, contact.y), to))
		if not below.is_empty() and absf(float(below.position.y) - visual_contact) <= 0.05:
			coverage["falls_grid_bridge_overlay_points"] = int(coverage.get("falls_grid_bridge_overlay_points", 0)) + 1
			return
	if gap > 0.05 and _paired_visible_overlay_matches(collider, contact, float(hit.position.y)):
		var mesh_name: String = "granite_ledges" if str(collider.name).begins_with("rock_") else str(collider.get_parent().name) if "gazebo" in str(collider.get_parent().name) else str(collider.get_parent().get_child(collider.get_index() - 1).name)
		var by_mesh: Dictionary = coverage.get("falls_grid_walk_overlay_by_mesh", {})
		by_mesh[mesh_name] = int(by_mesh.get(mesh_name, 0)) + 1
		coverage["falls_grid_walk_overlay_by_mesh"] = by_mesh
		coverage["falls_grid_walk_overlay_confirmed"] = int(coverage.get("falls_grid_walk_overlay_confirmed", 0)) + 1
		return
	if absf(gap) > 0.05:
		var rec: Dictionary = _record("falls_capsule_grid", id, p, support.y, foot,
			"capsule_below_support" if gap < 0.0 else "capsule_above_support", absf(gap))
		rec["contact_xz_2cm"] = [contact.x, contact.y]
		if collider is Node:
			var parent: Node = collider.get_parent()
			var ix: int = collider.get_index()
			if ix > 0 and parent.get_child(ix - 1) is MeshInstance3D:
				rec["paired_visible_mesh"] = str(parent.get_child(ix - 1).name)

# Falls has raised walk surfaces above its core terrain. Only classify a higher
# hit as a legitimate overlay when the exact collider is paired with a visible
# mesh and an independently interpolated triangle of that mesh matches its top.
func _paired_visible_overlay_matches(collider: Object, p: Vector2, hit_y: float) -> bool:
	if not collider is CollisionObject3D: return false
	var candidates: Array[MeshInstance3D] = []
	var ix: int = collider.get_index()
	if collider.get_parent() is MeshInstance3D:
		candidates.append(collider.get_parent())
	if str(collider.name).begins_with("rock_"):
		var rock: MeshInstance3D = world.landmarks.falls_park.find_child("granite_ledges", true, false)
		if rock: candidates.append(rock)
	elif ix > 0 and collider.get_parent().get_child(ix - 1) is MeshInstance3D:
		candidates.append(collider.get_parent().get_child(ix - 1))
	if "gazebo" in str(collider.get_parent().name):
		for child in collider.get_parent().find_children("*", "MeshInstance3D", true, false):
			if child not in candidates: candidates.append(child)
	for m: MeshInstance3D in candidates:
		if not m.is_visible_in_tree() or m.mesh == null: continue
		var faces: PackedVector3Array = m.mesh.get_faces()
		for i in range(0, faces.size() - 2, 3):
			var a: Vector3 = m.global_transform * faces[i]
			var b: Vector3 = m.global_transform * faces[i + 1]
			var c: Vector3 = m.global_transform * faces[i + 2]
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
			var visual_y := a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc
			if absf(visual_y - hit_y) <= 0.05:
				return true
	return false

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
			# deck_y() intentionally excludes the exact physical deck edge. Sample
			# 5 cm inside it; approach support is checked separately at bridge 8.
			var inside_d: float = clampf(float(d), -float(b[1]) * 0.5 + 0.05,
				float(b[1]) * 0.5 - 0.05)
			var p := centre + along * inside_d
			_sample("trail_bridge", "truss_%d_%d" % [i, d], p, world.deck_y(p) + world.Y.trail)

# Core7's new authored crossing near world (0, 95), sampled across its width
# and approaches so a centre-only hit cannot hide a floating edge or seam.
func _core_bridge_probe():
	var centre := Vector2(0.0, 95.0)
	var obsolete := 0
	for deck in world.dt_decks:
		if deck[0].get("slug", "") == "dt_m0006_p0106":
			obsolete += 1
	if world.find_child("deck_dt_m0006_p0106", true, false) != null:
		obsolete += 1
	coverage["obsolete_liberty_bridge_decks"] = obsolete
	if obsolete > 0:
		_record("core_bridge", "dt_m0006_p0106", centre, 0.0, float(obsolete), "obsolete_bridge_present", float(obsolete))
	world.terrain.cam.global_position = Vector3(centre.x, world.terrain.height(centre.x, centre.y), centre.y)
	world.terrain.stream(centre)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 3:
		await physics_frame
	coverage["core_bridge_probe_points"] = 0
	for dx in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		for dz in [-8.0, 0.0, 8.0]:
			var p := centre + Vector2(dx, dz)
			_sample("core_bridge", "bridge_%.0f_%.0f" % [dx, dz], p, world.ground_y(p), 0.35)
			coverage["core_bridge_probe_points"] += 1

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
					if _excluded(p):
						coverage["road_plan_points_excluded"] = int(coverage.get("road_plan_points_excluded", 0)) + 1
						continue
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
						if grade > 0.12 and kind != "trail" and not _excluded(mid):
							var excess_m := (grade - 0.12) * (length / steps)
							var grade_id := "grade_%d_%d_%d" % [line_no, si, j]
							var reviewed: Dictionary = known_hill_ids.get(grade_id, {})
							if not reviewed.is_empty() and grade * 100.0 <= float(reviewed.measured_max_grade_pct) + 0.01:
								coverage["road_grade_reviewed_exceptions_applied"] = int(coverage.get("road_grade_reviewed_exceptions_applied", 0)) + 1
							else:
								var rec: Dictionary = _record(kind, grade_id, mid, prior_y, centre_y, "road_grade_over_12pct", excess_m)
								rec["grade_pct"] = grade * 100.0
								rec["segment_run_m"] = length / steps
					prior_y = centre_y
					for offset in [-half_width * 0.7, 0.0, half_width * 0.7]:
						var p: Vector2 = mid + side * offset
						if _excluded(p):
							coverage["road_plan_points_excluded"] = int(coverage.get("road_plan_points_excluded", 0)) + 1
							continue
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

# Independent visual check of the actual emitted walkable ribbons. A tile is
# built and released in isolation, so the audit covers cached as well as freshly
# generated meshes without retaining citywide geometry. Every triangle gets
# its vertices, edge midpoints and centroid checked against loaded physics.
func _road_mesh_sweep():
	var keys: Array = world._later.keys()
	keys.sort_custom(func(a, b): return a.x < b.x if a.x != b.x else a.y < b.y)
	coverage["rendered_walk_tiles_planned"] = keys.size()
	coverage["rendered_walk_tiles_visited"] = 0
	coverage["rendered_walk_triangles_visited"] = 0
	coverage["rendered_walk_samples_visited"] = 0
	coverage["rendered_walk_failed_sample_evaluations"] = 0
	coverage["rendered_walk_contact_owners_by_kind"] = {}
	coverage["rendered_walk_collider_bodies"] = 0
	coverage["rendered_walk_collider_triangles"] = 0
	coverage["rendered_walk_collider_raw_face_bytes"] = 0
	coverage["rendered_walk_collider_by_tile"] = {}
	coverage["rendered_walk_edge_supported_diagnostic_count"] = 0
	coverage["rendered_walk_edge_supported_diagnostic_by_kind"] = {}
	coverage["rendered_walk_edge_unsupported_examples"] = []
	coverage["rendered_walk_raised_missing_points"] = []
	coverage["interior_edge_cleared"] = []
	coverage["interior_edge_rejected_count"] = 0
	coverage["interior_edge_rejected_examples"] = []
	coverage["interior_edge_extra_rays"] = 0
	coverage["one_sided_edge_topology"] = {"true_visible_boundary": 0,
		"partial_overlap_within_5mm": 0, "near_match_within_1p5mm": 0,
		"same_face_1mm_named_contact": 0,
		"same_face_1mm_missing_contact": 0, "within_2mm_road_clip": 0,
		"boundary_inset_2cm_named_contact": 0,
		"boundary_inset_2cm_missing_contact": 0,
		"lawn_building_side_face_present": 0,
		"lawn_building_side_face_missing": 0,
		"by_kind": {}, "examples": []}
	coverage["kerb_inset"] = []
	coverage["kerb_inset_extra_rays"] = 0
	coverage["kerb_inset_unavailable_count"] = 0
	coverage["kerb_inset_unavailable"] = []
	coverage["rendered_walk_lower_overlap_count"] = 0
	coverage["rendered_walk_lower_overlap_points"] = []
	coverage["rendered_walk_samples_excluded"] = 0
	coverage["rendered_walk_mesh_sweep_complete"] = false
	coverage["rendered_walk_offender_cap"] = 2000
	var only_key := Vector2i(2147483647, 2147483647)
	var near_key := Vector2i(2147483647, 2147483647)
	var tile_limit := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mesh-tile="):
			var parts: PackedStringArray = arg.trim_prefix("--mesh-tile=").split(",")
			if parts.size() == 2:
				only_key = Vector2i(int(parts[0]), int(parts[1]))
		if arg.begins_with("--mesh-tiles="):
			tile_limit = int(arg.trim_prefix("--mesh-tiles="))
		if arg.begins_with("--mesh-near="):
			var parts: PackedStringArray = arg.trim_prefix("--mesh-near=").split(",")
			if parts.size() == 2:
				near_key = Vector2i(int(parts[0]), int(parts[1]))
	if near_key != Vector2i(2147483647, 2147483647):
		keys.sort_custom(func(a, b):
			var da: int = (a - near_key).length_squared()
			var db: int = (b - near_key).length_squared()
			return da < db if da != db else (a.x < b.x if a.x != b.x else a.y < b.y))
	var scanned := 0
	for key: Vector2i in keys:
		if only_key != Vector2i(2147483647, 2147483647) and key != only_key:
			continue
		var at: Vector2 = (Vector2(key) + Vector2.ONE * 0.5) * world.TILE
		world.terrain.cam.global_position = Vector3(at.x, world.terrain.height(at.x, at.y), at.y)
		world.terrain.stream(at)
		var was_built: bool = world._built.has(key)
		if not was_built:
			world._build_tile(key)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 3:
			await physics_frame
		var tile: Node3D = world.tiles.get(key)
		if tile:
			var raised_edges: Dictionary = _raised_edge_index(tile)
			var collider_stats: Dictionary = _walk_collider_stats(tile)
			coverage["rendered_walk_collider_bodies"] += int(collider_stats.bodies)
			coverage["rendered_walk_collider_triangles"] += int(collider_stats.triangles)
			coverage["rendered_walk_collider_raw_face_bytes"] += int(collider_stats.raw_face_bytes)
			coverage["rendered_walk_collider_by_tile"]["%d,%d" % [key.x, key.y]] = collider_stats
			if int(collider_stats.bodies) > 1:
				_record_mesh_issue("walkable_sidewalk", "tile_%d_%d" % [key.x, key.y], at,
					NAN, NAN, "multiple_walk_collider_bodies", float(collider_stats.bodies))
			for node in tile.get_children():
				if not node is MeshInstance3D or node.mesh == null:
					continue
				var group: String = world.kind_of(str(node.name))
				if group != "streets" and group != "trail" and group != "shoulder":
					continue
				var arrays: Array = node.mesh.surface_get_arrays(0)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
				var face_count: int = (indices.size() if not indices.is_empty() else vertices.size()) / 3
				for tri_no in face_count:
					var tri := []
					var vertex_ids := []
					for vi in 3:
						var vertex_id: int = indices[tri_no * 3 + vi] if not indices.is_empty() else tri_no * 3 + vi
						vertex_ids.append(vertex_id)
						tri.append(node.global_transform * vertices[vertex_id])
					var kind := group
					if group == "streets":
						if colours.is_empty():
							_record_mesh_issue("road_mesh", "%s_%d" % [node.name, tri_no],
								Vector2(tri[0].x, tri[0].z), tri[0].y, NAN, "missing_street_vertex_kind", 1.0)
							continue
						var kind_id: int = roundi(colours[vertex_ids[0]].a * 255.0)
						if kind_id < 0 or kind_id >= world.STREET_KINDS.size():
							_record_mesh_issue("road_mesh", "%s_%d" % [node.name, tri_no],
								Vector2(tri[0].x, tri[0].z), tri[0].y, NAN, "invalid_street_vertex_kind", 1.0)
							continue
						kind = world.STREET_KINDS[kind_id]
					var under: bool = kind == "trail" or kind == "shoulder"
					var lifts := []
					for vertex: Vector3 in tri:
						lifts.append(vertex.y - world.surface_y(Vector2(vertex.x, vertex.z), under))
					if str(node.name) == "streets_s4x-20_1_-5" and tri_no == 483:
						print("JANK_MESH_WORST_TRI vertices=%s edge_lengths_m=%s vertex_render_minus_surface_m=%s expected_sidewalk_lift_m=%s" % [
							tri, [tri[0].distance_to(tri[1]), tri[1].distance_to(tri[2]), tri[2].distance_to(tri[0])],
							lifts, str(world.Y.sidewalk)])
					var positions: Array = [tri[0], tri[1], tri[2], (tri[0] + tri[1]) * 0.5,
						(tri[1] + tri[2]) * 0.5, (tri[2] + tri[0]) * 0.5,
						(tri[0] + tri[1] + tri[2]) / 3.0]
					var nominal_lifts := [lifts[0], lifts[1], lifts[2],
						(lifts[0] + lifts[1]) * 0.5, (lifts[1] + lifts[2]) * 0.5,
						(lifts[2] + lifts[0]) * 0.5, (lifts[0] + lifts[1] + lifts[2]) / 3.0]
					coverage["rendered_walk_triangles_visited"] += 1
					for si in positions.size():
						var q: Vector3 = positions[si]
						var p := Vector2(q.x, q.z)
						if _excluded(p):
							coverage["rendered_walk_samples_excluded"] += 1
							continue
						samples += 1
						coverage["rendered_walk_samples_visited"] += 1
						var expected_base: float = world.surface_y(p, under)
						var nominal_lift: float = float(nominal_lifts[si])
						var from := Vector3(p.x, maxf(q.y, expected_base) + 0.35, p.y)
						var to := Vector3(p.x, minf(q.y, expected_base) - 3.0, p.y)
						var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
							PhysicsRayQueryParameters3D.create(from, to))
						var id := "%s_%d_%d" % [node.name, tri_no, si]
						var first_name: String = str(hit.collider.name) if hit.get("collider") is Node else "none"
						var first_gap: float = q.y - float(hit.position.y) if not hit.is_empty() else INF
						var raised_edge_failure: bool = kind in RAISED_WALK_KINDS and \
							(hit.is_empty() or not first_name.begins_with("walkable_sidewalk") or absf(first_gap) > 0.05)
						var road_edge_failure: bool = group == "streets" and kind not in RAISED_WALK_KINDS and \
							first_name.begins_with("walkable_sidewalk") and first_gap < -0.05
						if si < 6 and (raised_edge_failure or road_edge_failure):
							var inset: Dictionary = _kerb_inset_sample(tri, q, road_edge_failure)
							if inset.get("near_kerb", false):
								if inset.get("valid", false):
									var original := q
									q = inset.point
									p = Vector2(q.x, q.z)
									expected_base = world.surface_y(p, under)
									var lift_tri := [Vector3(tri[0].x, lifts[0], tri[0].z),
										Vector3(tri[1].x, lifts[1], tri[1].z), Vector3(tri[2].x, lifts[2], tri[2].z)]
									nominal_lift = _triangle_height_at(lift_tri, p)
									from = Vector3(p.x, maxf(q.y, expected_base) + 0.35, p.y)
									to = Vector3(p.x, minf(q.y, expected_base) - 3.0, p.y)
									hit = root.get_world_3d().direct_space_state.intersect_ray(
										PhysicsRayQueryParameters3D.create(from, to))
									coverage["kerb_inset_extra_rays"] += 1
									coverage["kerb_inset"].append({"id": id, "kind": kind,
										"original_xz": [original.x, original.z], "sample_xz": [q.x, q.z],
										"distance_m": p.distance_to(Vector2(original.x, original.z)),
										"first_owner": first_name, "first_gap_m": first_gap,
										"sample_owner": str(hit.collider.name) if hit.get("collider") is Node else "none"})
								else:
									coverage["kerb_inset_unavailable_count"] += 1
									var unavailable: Array = coverage["kerb_inset_unavailable"]
									if unavailable.size() < 64:
										unavailable.append({"id": id, "kind": kind, "x": q.x, "z": q.z,
											"reason": inset.get("reason", "unknown")})
						if kind in RAISED_WALK_KINDS and si in [3, 4, 5] and \
								(hit.is_empty() or not (hit.get("collider") is Node and
								str(hit.collider.name).begins_with("walkable_sidewalk")) or
								absf(q.y - float(hit.position.y)) > 0.05):
							var interior: Dictionary = _interior_edge_support(raised_edges, tri, si, q)
							if str(interior.get("reason", "")).begins_with("shared_visible_edge_count_1"):
								_record_one_sided_edge(interior, id, kind, q)
							if interior.get("valid", false):
								coverage["interior_edge_cleared"].append({"id": id, "kind": kind,
									"x": q.x, "z": q.z, "evidence": interior})
								cleared_edge_fallback.append({"result": interior.get("clearance", "cleared_interior_walk_edge"),
									"type": kind, "id": id, "x": q.x, "z": q.z, "evidence": interior})
								continue
							coverage["interior_edge_rejected_count"] += 1
							var edge_rejected: Array = coverage["interior_edge_rejected_examples"]
							if edge_rejected.size() < 64:
								edge_rejected.append({"id": id, "kind": kind, "x": q.x, "z": q.z,
									"reason": interior.get("reason", "unknown")})
						if hit.is_empty():
							var vertical_evidence := {}
							if _vertical_only_supported(p, from, to, q.y, vertical_evidence):
								vertical_only_miss.append({"type": kind, "id": id, "x": p.x, "z": p.y,
									"drawn_y": q.y, "evidence": vertical_evidence})
								coverage["rendered_walk_vertical_only_miss"] = int(coverage.get("rendered_walk_vertical_only_miss", 0)) + 1
								continue
							_record_mesh_issue(kind, id, p, q.y, NAN, "rendered_walk_missing_collider", 3.0)
							coverage["rendered_walk_failed_sample_evaluations"] += 1
							continue
						var physical_y: float = float(hit.position.y)
						var collider_name: String = str(hit.collider.name) if hit.get("collider") is Node else "non_node"
						var owners: Dictionary = coverage["rendered_walk_contact_owners_by_kind"]
						var owner_key := "%s:%s" % [kind, "walkable_sidewalk" if collider_name.begins_with("walkable_sidewalk") else collider_name]
						owners[owner_key] = int(owners.get(owner_key, 0)) + 1
						# Acceptance uses the literal rendered-to-contact distance. The
						# old 16–20 cm decorative lift is not an exception to the 5 cm
						# rider/visual match. Keep nominal lift only to diagnose shape
						# interpolation independently of that global offset.
						var physical_gap: float = q.y - physical_y
						var failed := false
						if kind in RAISED_WALK_KINDS and not collider_name.begins_with("walkable_sidewalk"):
							failed = true
							_record_mesh_issue(kind, id, p, q.y, physical_y,
								"rendered_walk_wrong_collider", absf(physical_gap), collider_name)
							var raised_missing: Array = coverage["rendered_walk_raised_missing_points"]
							if raised_missing.size() < 2000:
								var nearest_edge: Dictionary = _nearest_clip_edge(p)
								var plane_a := Vector2(tri[0].x, tri[0].z)
								var plane_b := Vector2(tri[1].x, tri[1].z)
								var plane_c := Vector2(tri[2].x, tri[2].z)
								raised_missing.append({"id": id, "kind": kind,
									"sample_role": ["vertex_a", "vertex_b", "vertex_c", "edge_ab",
										"edge_bc", "edge_ca", "centroid"][si],
									"x": p.x, "z": p.y, "gap_m": physical_gap,
									"clip_edge_distance_m": nearest_edge.distance,
									"inside_road_clip": nearest_edge.inside,
									"triangle_area_m2": absf((plane_b - plane_a).cross(plane_c - plane_a)) * 0.5})
							# This is provenance only: an edge hit at a nearby point does
							# not clear the exact rendered-to-physical mismatch. Source
							# clipping and welded top/collider coverage remain required.
							if _raised_edge_support(tri, q):
								coverage["rendered_walk_edge_supported_diagnostic_count"] += 1
								var edge_by_kind: Dictionary = coverage["rendered_walk_edge_supported_diagnostic_by_kind"]
								edge_by_kind[kind] = int(edge_by_kind.get(kind, 0)) + 1
							else:
								var unsupported: Array = coverage["rendered_walk_edge_unsupported_examples"]
								if unsupported.size() < 64:
									unsupported.append({"id": id, "kind": kind, "x": p.x, "z": p.y,
										"drawn_y": q.y, "physical_y": physical_y,
										"first_collider": collider_name})
						if absf(physical_gap) > 0.05:
							failed = true
							_record_mesh_issue(kind, id, p, q.y, physical_y,
								"rendered_walk_above_physical" if physical_gap > 0.0 else "rendered_walk_below_physical",
								absf(physical_gap), collider_name)
							if group == "streets" and kind not in RAISED_WALK_KINDS and \
								physical_gap < -0.05 and collider_name.begins_with("walkable_sidewalk"):
								coverage["rendered_walk_lower_overlap_count"] += 1
								var overlap_points: Array = coverage["rendered_walk_lower_overlap_points"]
								if overlap_points.size() < 2000:
									var clip_edge: Dictionary = _nearest_clip_edge(p)
									overlap_points.append({"id": id, "kind": kind,
										"sample_role": ["vertex_a", "vertex_b", "vertex_c", "edge_ab",
											"edge_bc", "edge_ca", "centroid"][si],
										"x": p.x, "z": p.y, "gap_m": physical_gap,
										"clip_edge_distance_m": clip_edge.distance,
										"inside_road_clip": clip_edge.inside})
						var analytic_gap: float = q.y - nominal_lift - expected_base
						if absf(analytic_gap) > 0.05:
							failed = true
							coverage["rendered_walk_analytic_disagreements"] = int(coverage.get("rendered_walk_analytic_disagreements", 0)) + 1
							_record_mesh_issue(kind, id, p, q.y, expected_base,
								"rendered_walk_terrain_seam", absf(analytic_gap))
						var shape_gap: float = physical_gap - nominal_lift
						if absf(shape_gap) > 0.05:
							coverage["rendered_walk_shape_residuals_over_5cm"] = int(coverage.get("rendered_walk_shape_residuals_over_5cm", 0)) + 1
							var shape_by_kind: Dictionary = coverage.get("rendered_walk_shape_residuals_by_kind", {})
							shape_by_kind[kind] = int(shape_by_kind.get(kind, 0)) + 1
							coverage["rendered_walk_shape_residuals_by_kind"] = shape_by_kind
						if failed:
							coverage["rendered_walk_failed_sample_evaluations"] += 1
		if not was_built:
			world._free_tile(key)
		scanned += 1
		coverage["rendered_walk_tiles_visited"] = scanned
		if scanned % 25 == 0:
			print("JANK_MESH_PROGRESS %d/%d tiles triangles=%d samples=%d offenders=%s" % [
				scanned, keys.size(), coverage["rendered_walk_triangles_visited"], samples, counts])
		if only_key != Vector2i(2147483647, 2147483647) or tile_limit > 0 and scanned >= tile_limit:
			return
	coverage["rendered_walk_mesh_sweep_complete"] = true

func _walk_collider_stats(tile: Node3D) -> Dictionary:
	var bodies := 0
	var triangles := 0
	for node in tile.find_children("*", "StaticBody3D", true, false):
		if not str(node.name).begins_with("walkable_sidewalk"):
			continue
		bodies += 1
		for child in node.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				triangles += int(child.shape.get_faces().size() / 3)
	var raw_bytes := triangles * 3 * 12  # PackedVector3Array face coordinates only; no engine allocator overhead.
	return {"bodies": bodies, "triangles": triangles,
		"raw_face_bytes": raw_bytes, "raw_face_mb": float(raw_bytes) / 1048576.0}

func _raised_edge_index(tile: Node3D) -> Dictionary:
	var index := {}
	var coarse := {}
	var spatial := {}
	var edges := []
	for node in tile.get_children():
		if not node is MeshInstance3D or node.mesh == null or world.kind_of(str(node.name)) != "streets":
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if colors.size() != vertices.size():
			continue
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var face_count: int = (indices.size() if not indices.is_empty() else vertices.size()) / 3
		for tri_no in face_count:
			var ids := []
			var tri := []
			for vi in 3:
				var vertex_id: int = indices[tri_no * 3 + vi] if not indices.is_empty() else tri_no * 3 + vi
				ids.append(vertex_id)
				tri.append(node.global_transform * vertices[vertex_id])
			var kind_id: int = roundi(colors[ids[0]].a * 255.0)
			if kind_id < 0 or kind_id >= world.STREET_KINDS.size() or \
					world.STREET_KINDS[kind_id] not in RAISED_WALK_KINDS:
				continue
			for edge_no in 3:
				var edge_key: String = _raised_edge_key(tri[edge_no], tri[(edge_no + 1) % 3])
				index.get_or_add(edge_key, []).append({"tri": tri, "edge_no": edge_no,
					"owner": "%s_%d" % [node.name, tri_no]})
				var a: Vector3 = tri[edge_no]
				var b: Vector3 = tri[(edge_no + 1) % 3]
				var mid := (a + b) * 0.5
				var bin_key := Vector2i(roundi(mid.x * 100.0), roundi(mid.z * 100.0))
				coarse.get_or_add(bin_key, []).append({"a": a, "b": b,
					"owner": "%s_%d" % [node.name, tri_no]})
				var edge_record := {"a": a, "b": b, "tri": tri, "edge_no": edge_no,
					"owner": "%s_%d" % [node.name, tri_no]}
				var edge_id: int = edges.size()
				edges.append(edge_record)
				var lo_x := floori(minf(a.x, b.x) / 2.0)
				var hi_x := floori(maxf(a.x, b.x) / 2.0)
				var lo_z := floori(minf(a.z, b.z) / 2.0)
				var hi_z := floori(maxf(a.z, b.z) / 2.0)
				for gx in range(lo_x, hi_x + 1):
					for gz in range(lo_z, hi_z + 1):
						spatial.get_or_add(Vector2i(gx, gz), []).append(edge_id)
	index["__coarse_edges__"] = coarse
	index["__spatial_edges__"] = spatial
	index["__edge_records__"] = edges
	index["__walk_side_faces__"] = _walk_side_faces(tile)
	return index

func _walk_side_faces(tile: Node3D) -> Dictionary:
	var spatial := {}
	for body in tile.find_children("walkable_sidewalk", "StaticBody3D", true, false):
		for child in body.get_children():
			if not child is CollisionShape3D or not child.shape is ConcavePolygonShape3D:
				continue
			var faces: PackedVector3Array = child.shape.get_faces()
			for fi in range(0, faces.size(), 3):
				var tri := [body.global_transform * faces[fi], body.global_transform * faces[fi + 1],
					body.global_transform * faces[fi + 2]]
				var top_y: float = maxf(maxf(tri[0].y, tri[1].y), tri[2].y)
				var bottom_y: float = minf(minf(tri[0].y, tri[1].y), tri[2].y)
				if top_y - bottom_y < 0.08:
					continue
				var xs := [tri[0].x, tri[1].x, tri[2].x]
				var zs := [tri[0].z, tri[1].z, tri[2].z]
				var planar_area: float = absf((Vector2(xs[1], zs[1]) - Vector2(xs[0], zs[0])).cross(
					Vector2(xs[2], zs[2]) - Vector2(xs[0], zs[0]))) * 0.5
				if planar_area > 0.002:
					continue
				var longest := -INF
				var a := Vector2.ZERO
				var b := Vector2.ZERO
				for ei in 3:
					var av := Vector2(xs[ei], zs[ei])
					var bv := Vector2(xs[(ei + 1) % 3], zs[(ei + 1) % 3])
					if av.distance_squared_to(bv) > longest:
						longest = av.distance_squared_to(bv)
						a = av
						b = bv
				# Retain real short kerb faces for the exact side-triangle test below.
				# The query already rejects an edge under 1 mm and still checks the
				# rendered boundary point, 1 cm XZ reach and physical 5 cm gap.
				if longest < 0.000001:
					continue
				var rec := {"a": a, "b": b, "tri": tri, "top_y": top_y, "bottom_y": bottom_y,
					"body": str(body.get_path())}
				for gx in range(floori(minf(a.x, b.x) / 2.0), floori(maxf(a.x, b.x) / 2.0) + 1):
					for gz in range(floori(minf(a.y, b.y) / 2.0), floori(maxf(a.y, b.y) / 2.0) + 1):
						spatial.get_or_add(Vector2i(gx, gz), []).append(rec)
	return spatial

func _raised_edge_key(a: Vector3, b: Vector3) -> String:
	var ka := "%d:%d:%d" % [roundi(a.x * 1000.0), roundi(a.y * 1000.0), roundi(a.z * 1000.0)]
	var kb := "%d:%d:%d" % [roundi(b.x * 1000.0), roundi(b.y * 1000.0), roundi(b.z * 1000.0)]
	return ka + "|" + kb if ka < kb else kb + "|" + ka

func _interior_edge_support(index: Dictionary, tri: Array, sample_index: int, q: Vector3) -> Dictionary:
	var edge_no: int = sample_index - 3
	var edge_key: String = _raised_edge_key(tri[edge_no], tri[(edge_no + 1) % 3])
	var adjacent: Array = index.get(edge_key, [])
	if adjacent.size() != 2:
		var result := {"valid": false, "reason": "shared_visible_edge_count_%d" % adjacent.size()}
		if adjacent.size() == 1:
			var a3: Vector3 = tri[edge_no]
			var b3: Vector3 = tri[(edge_no + 1) % 3]
			var mid3 := (a3 + b3) * 0.5
			var bin_key := Vector2i(roundi(mid3.x * 100.0), roundi(mid3.z * 100.0))
			var coarse: Dictionary = index["__coarse_edges__"]
			var near := 0
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for edge in coarse.get(bin_key + Vector2i(dx, dz), []):
						if edge.owner == adjacent[0].owner:
							continue
						if (a3.distance_to(edge.a) <= 0.0015 and b3.distance_to(edge.b) <= 0.0015) or \
								(a3.distance_to(edge.b) <= 0.0015 and b3.distance_to(edge.a) <= 0.0015):
							near += 1
			result["near_match_count"] = near
			var overlaps: Dictionary = _partial_walk_edge_overlaps(index, a3, b3,
				str(adjacent[0].owner), tri, edge_no)
			result["partial_overlap_count"] = overlaps.count
			if int(overlaps.count) > 0:
				result["partial_overlap_examples"] = overlaps.examples
			var p3 := Vector2(q.x, q.z)
			var edge2 := Vector2(b3.x - a3.x, b3.z - a3.z)
			if edge2.length_squared() > 1e-8:
				var normal3 := Vector2(-edge2.y, edge2.x).normalized()
				var opposite: Vector3 = tri[(edge_no + 2) % 3]
				if normal3.dot(Vector2(opposite.x, opposite.z) - p3) < 0.0:
					normal3 = -normal3
				var at3: Vector2 = p3 + normal3 * 0.001
				var visible3: float = _triangle_height_at(tri, at3)
				if is_finite(visible3):
					var hit3: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
						PhysicsRayQueryParameters3D.create(Vector3(at3.x, visible3 + 0.35, at3.y),
							Vector3(at3.x, visible3 - 3.0, at3.y)))
					coverage["interior_edge_extra_rays"] += 1
					var owner3 := str(hit3.collider.name) if hit3.get("collider") is Node else "none"
					result["same_face_1mm_named"] = owner3.begins_with("walkable_sidewalk") and \
						absf(visible3 - float(hit3.position.y)) <= 0.05
					result["same_face_1mm_owner"] = owner3
					result["same_face_1mm_gap_m"] = visible3 - float(hit3.position.y) if hit3 else null
				var clip: Dictionary = _nearest_clip_edge(p3)
				result["road_clip_edge_distance_m"] = clip.distance
				var at2: Vector2 = p3 + normal3 * 0.02
				var visual2: float = _triangle_height_at(tri, at2)
				if is_finite(visual2):
					var hit2: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
						PhysicsRayQueryParameters3D.create(Vector3(at2.x, visual2 + 0.35, at2.y),
							Vector3(at2.x, visual2 - 3.0, at2.y)))
					coverage["interior_edge_extra_rays"] += 1
					var owner2 := str(hit2.collider.name) if hit2.get("collider") is Node else "none"
					result["boundary_inset_2cm_named"] = owner2.begins_with("walkable_sidewalk") and \
						absf(visual2 - float(hit2.position.y)) <= 0.05
					result["boundary_inset_2cm_owner"] = owner2
					result["boundary_inset_2cm_gap_m"] = visual2 - float(hit2.position.y) if hit2 else null
					result["boundary_inset_2cm_xz"] = [at2.x, at2.y]
				if float(clip.distance) > 0.002:
					result["boundary_side_face_present"] = _walk_side_face_at(index, p3, q.y)
				else:
					result["boundary_side_face_present"] = true  # Street kerb, not lawn/building side.
				if int(result["partial_overlap_count"]) == 0 and bool(result.get("boundary_inset_2cm_named", false)) and \
						bool(result["boundary_side_face_present"]):
					result["valid"] = true
					result["clearance"] = "cleared_boundary_inset"
		return result
	var p := Vector2(q.x, q.z)
	var a := Vector2(tri[edge_no].x, tri[edge_no].z)
	var b := Vector2(tri[(edge_no + 1) % 3].x, tri[(edge_no + 1) % 3].z)
	var edge := b - a
	if edge.length_squared() < 1e-8:
		return {"valid": false, "reason": "degenerate_shared_edge"}
	var normal := Vector2(-edge.y, edge.x).normalized()
	var directions := []
	var contacts := []
	for side in adjacent:
		var other: Vector3 = side.tri[(int(side.edge_no) + 2) % 3]
		var inward: Vector2 = normal if normal.dot(Vector2(other.x, other.z) - p) > 0.0 else -normal
		directions.append(inward)
		var at: Vector2 = p + inward * 0.001
		var visual_y: float = _triangle_height_at(side.tri, at)
		if not is_finite(visual_y) or absf(visual_y - q.y) > 0.05:
			return {"valid": false, "reason": "one_millimetre_sample_outside_visible_face"}
		var from := Vector3(at.x, visual_y + 0.35, at.y)
		var to := Vector3(at.x, minf(visual_y, world.surface_y(at, false)) - 3.0, at.y)
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to))
		coverage["interior_edge_extra_rays"] += 1
		var owner: String = str(hit.collider.name) if hit.get("collider") is Node else "none"
		var gap: float = visual_y - float(hit.position.y) if not hit.is_empty() else INF
		contacts.append({"visible_triangle": side.owner, "x": at.x, "z": at.y,
			"inset_m": p.distance_to(at), "visible_y": visual_y,
			"first_owner": owner, "first_y": float(hit.position.y) if not hit.is_empty() else null,
			"gap_m": gap})
		if not owner.begins_with("walkable_sidewalk") or absf(gap) > 0.05:
			return {"valid": false, "reason": "one_side_missing_named_contact", "contacts": contacts}
	if directions[0].dot(directions[1]) > -0.9:
		return {"valid": false, "reason": "adjacent_faces_not_on_opposite_sides", "contacts": contacts}
	return {"valid": true, "shared_edge": edge_key, "contacts": contacts}

func _partial_walk_edge_overlaps(index: Dictionary, a3: Vector3, b3: Vector3,
		source_owner: String, source_tri: Array, source_edge_no: int) -> Dictionary:
	var a := Vector2(a3.x, a3.z)
	var b := Vector2(b3.x, b3.z)
	var ab := b - a
	var length: float = ab.length()
	if length <= 0.005:
		return {"count": 0, "examples": []}
	var direction: Vector2 = ab / length
	var spatial: Dictionary = index["__spatial_edges__"]
	var edges: Array = index["__edge_records__"]
	var seen := {}
	var count := 0
	var examples := []
	for gx in range(floori(minf(a.x, b.x) / 2.0), floori(maxf(a.x, b.x) / 2.0) + 1):
		for gz in range(floori(minf(a.y, b.y) / 2.0), floori(maxf(a.y, b.y) / 2.0) + 1):
			for edge_id in spatial.get(Vector2i(gx, gz), []):
				if seen.has(edge_id):
					continue
				seen[edge_id] = true
				var edge: Dictionary = edges[edge_id]
				if str(edge.owner) == source_owner:
					continue
				var c := Vector2(edge.a.x, edge.a.z)
				var d := Vector2(edge.b.x, edge.b.z)
				if absf(direction.cross(c - a)) > 0.005 or absf(direction.cross(d - a)) > 0.005:
					continue
				var c_along: float = direction.dot(c - a)
				var d_along: float = direction.dot(d - a)
				var overlap_lo: float = maxf(0.0, minf(c_along, d_along))
				var overlap_hi: float = minf(length, maxf(c_along, d_along))
				var overlap: float = overlap_hi - overlap_lo
				if overlap <= 0.005 or absf(d_along - c_along) <= 1e-8:
					continue
				var source_lo_y: float = a3.y + (b3.y - a3.y) * overlap_lo / length
				var source_hi_y: float = a3.y + (b3.y - a3.y) * overlap_hi / length
				var other_lo_y: float = edge.a.y + (edge.b.y - edge.a.y) * (overlap_lo - c_along) / (d_along - c_along)
				var other_hi_y: float = edge.a.y + (edge.b.y - edge.a.y) * (overlap_hi - c_along) / (d_along - c_along)
				var gap_lo: float = source_lo_y - other_lo_y
				var gap_hi: float = source_hi_y - other_hi_y
				var close_length := 0.0
				if absf(gap_hi - gap_lo) <= 1e-10:
					close_length = overlap if absf(gap_lo) <= 0.005 else 0.0
				else:
					var lower_at: float = overlap_lo + (-0.005 - gap_lo) * overlap / (gap_hi - gap_lo)
					var upper_at: float = overlap_lo + (0.005 - gap_lo) * overlap / (gap_hi - gap_lo)
					close_length = maxf(0.0, minf(overlap_hi, maxf(lower_at, upper_at)) -
						maxf(overlap_lo, minf(lower_at, upper_at)))
				if close_length > 0.005:
					count += 1
					if examples.size() < 3:
						var overlap_mid: float = (overlap_lo + overlap_hi) * 0.5
						var overlap_point: Vector2 = a + direction * overlap_mid
						examples.append({"source_owner": source_owner, "source_edge": [a3, b3],
							"other_owner": edge.owner, "other_edge": [edge.a, edge.b],
							"overlap_m": overlap, "height_qualified_overlap_m": close_length,
							"height_gap_at_overlap_mid_m": (gap_lo + gap_hi) * 0.5,
							"source_face_contact": _walk_face_inset_contact_from_tri(source_tri, source_edge_no, overlap_point),
							"other_face_contact": _walk_face_inset_contact_from_tri(edge.tri, int(edge.edge_no), overlap_point),
							"other_endpoint_line_distances_m": [absf(direction.cross(c - a)),
								absf(direction.cross(d - a))]})
	return {"count": count, "examples": examples}

func _walk_face_inset_contact_from_tri(tri: Array, edge_no: int, p: Vector2) -> Dictionary:
	var a: Vector3 = tri[edge_no]
	var b: Vector3 = tri[(edge_no + 1) % 3]
	var other: Vector3 = tri[(edge_no + 2) % 3]
	var edge := Vector2(b.x - a.x, b.z - a.z)
	if edge.length_squared() <= 1e-8:
		return {"named": false, "reason": "degenerate_edge"}
	var normal := Vector2(-edge.y, edge.x).normalized()
	if normal.dot(Vector2(other.x, other.z) - p) < 0.0:
		normal = -normal
	var at: Vector2 = p + normal * 0.001
	var visible_y: float = _triangle_height_at(tri, at)
	if not is_finite(visible_y):
		return {"named": false, "reason": "one_mm_outside_face"}
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(at.x, visible_y + 0.35, at.y),
			Vector3(at.x, visible_y - 3.0, at.y)))
	coverage["interior_edge_extra_rays"] += 1
	var owner := str(hit.collider.name) if hit.get("collider") is Node else "none"
	var gap: float = visible_y - float(hit.position.y) if hit else INF
	return {"named": owner.begins_with("walkable_sidewalk") and absf(gap) <= 0.05,
		"owner": owner, "gap_m": gap, "x": at.x, "z": at.y, "visible_y": visible_y}

func _walk_side_face_at(index: Dictionary, p: Vector2, top_y: float) -> bool:
	var spatial: Dictionary = index["__walk_side_faces__"]
	var cell := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for face in spatial.get(cell + Vector2i(dx, dz), []):
				if float(face.top_y) < top_y - 0.08 or float(face.bottom_y) > top_y - 0.075:
					continue
				var edge: Vector2 = face.b - face.a
				if edge.length_squared() < 1e-6 or p.distance_to(Geometry2D.get_closest_point_to_segment(p, face.a, face.b)) > 0.01:
					continue
				var direction: Vector2 = edge.normalized()
				var tri: Array = face.tri
				var projected := []
				for v: Vector3 in tri:
					projected.append(Vector2(direction.dot(Vector2(v.x, v.z) - face.a), v.y))
				var sample := Vector2(direction.dot(p - face.a), top_y - 0.075)
				if _point_in_triangle_2d(sample, projected[0], projected[1], projected[2]):
					return true
	return false

func _point_in_triangle_2d(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var area: float = (b - a).cross(c - a)
	if absf(area) < 1e-8:
		return false
	var u: float = (p - a).cross(c - a) / area
	var v: float = (b - a).cross(p - a) / area
	return u >= -1e-5 and v >= -1e-5 and u + v <= 1.00001

func _record_one_sided_edge(interior: Dictionary, id: String, kind: String, q: Vector3):
	var topo: Dictionary = coverage["one_sided_edge_topology"]
	var class_key := "partial_overlap_within_5mm" if int(interior.get("partial_overlap_count", 0)) > 0 else "true_visible_boundary"
	topo[class_key] = int(topo[class_key]) + 1
	if int(interior.get("near_match_count", 0)) > 0:
		topo["near_match_within_1p5mm"] = int(topo["near_match_within_1p5mm"]) + 1
	var support_key := "same_face_1mm_named_contact" if bool(interior.get("same_face_1mm_named", false)) else "same_face_1mm_missing_contact"
	topo[support_key] = int(topo[support_key]) + 1
	var inset_key := "boundary_inset_2cm_named_contact" if bool(interior.get("boundary_inset_2cm_named", false)) else "boundary_inset_2cm_missing_contact"
	topo[inset_key] = int(topo[inset_key]) + 1
	if float(interior.get("road_clip_edge_distance_m", INF)) <= 0.002:
		topo["within_2mm_road_clip"] = int(topo["within_2mm_road_clip"]) + 1
	else:
		var face_key := "lawn_building_side_face_present" if bool(interior.get("boundary_side_face_present", false)) else "lawn_building_side_face_missing"
		topo[face_key] = int(topo[face_key]) + 1
	var by_kind: Dictionary = topo["by_kind"]
	by_kind[kind] = int(by_kind.get(kind, 0)) + 1
	var examples: Array = topo["examples"]
	if examples.size() < 512:
		examples.append({"id": id, "kind": kind, "x": q.x, "z": q.z,
			"class": class_key, "diagnostic": interior})

func _raised_edge_support(tri: Array, q: Vector3) -> bool:
	for offset in [Vector2(-0.01, 0.0), Vector2(0.01, 0.0),
			Vector2(0.0, -0.01), Vector2(0.0, 0.01)]:
		var p: Vector2 = Vector2(q.x, q.z) + offset
		var visual_y: float = _triangle_height_at(tri, p)
		if not is_finite(visual_y) or absf(visual_y - q.y) > 0.05:
			continue
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(
				Vector3(p.x, visual_y + 0.5, p.y), Vector3(p.x, visual_y - 3.0, p.y)))
		if hit.get("collider") is Node and str(hit.collider.name).begins_with("walkable_sidewalk") \
				and absf(float(hit.position.y) - visual_y) <= 0.05:
			return true
	return false

func _triangle_height_at(tri: Array, p: Vector2) -> float:
	var a: Vector3 = tri[0]
	var b: Vector3 = tri[1]
	var c: Vector3 = tri[2]
	var av := Vector2(a.x, a.z)
	var bv := Vector2(b.x, b.z)
	var cv := Vector2(c.x, c.z)
	var area: float = (bv - av).cross(cv - av)
	if absf(area) < 1e-8:
		return NAN
	var wb: float = (p - av).cross(cv - av) / area
	var wc: float = (bv - av).cross(p - av) / area
	if wb < -1e-6 or wc < -1e-6 or wb + wc > 1.000001:
		return NAN
	return a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc

# A ray at the vertical kerb boundary has two valid contact heights. The road
# emitter and walk clip share these polygons; only such boundary samples may
# move 2 cm into the same visible walk triangle. Narrow slivers that cannot
# contain a full inset remain failures and are reported separately.
func _kerb_inset_sample(tri: Array, q: Vector3, into_road: bool) -> Dictionary:
	var p := Vector2(q.x, q.z)
	var centroid := (Vector2(tri[0].x, tri[0].z) + Vector2(tri[1].x, tri[1].z) +
		Vector2(tri[2].x, tri[2].z)) / 3.0
	var clips: Array = world._walk_clips_for(Rect2(p - Vector2.ONE * 0.05, Vector2.ONE * 0.1))
	var near := false
	for poly in clips:
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(closest) > 0.002:
				continue
			near = true
			var edge: Vector2 = b - a
			if edge.length_squared() < 1e-8:
				continue
			var inward: Vector2 = Vector2(-edge.y, edge.x).normalized()
			if inward.dot(centroid - p) < 0.0:
				inward = -inward
			var directions := [inward]
			if centroid.distance_to(p) >= 0.02:
				directions.append((centroid - p).normalized())
			for direction: Vector2 in directions:
				var candidate: Vector2 = p + direction * 0.02
				var y: float = _triangle_height_at(tri, candidate)
				if not is_finite(y):
					continue
				var inside_road := false
				for road_poly in clips:
					if Geometry2D.is_point_in_polygon(candidate, road_poly):
						inside_road = true
						break
				if inside_road != into_road:
					continue
				return {"near_kerb": true, "valid": true, "point": Vector3(candidate.x, y, candidate.y)}
	return {"near_kerb": near, "valid": false,
		"reason": "triangle_too_narrow_or_wrong_side_of_kerb"}

func _nearest_clip_edge(p: Vector2) -> Dictionary:
	var clips: Array = world._walk_clips_for(Rect2(p - Vector2.ONE, Vector2.ONE * 2.0))
	var nearest := INF
	var inside := false
	for poly in clips:
		inside = inside or Geometry2D.is_point_in_polygon(p, poly)
		for i in poly.size():
			nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(
				p, poly[i], poly[(i + 1) % poly.size()])))
	return {"distance": nearest, "inside": inside}

func _record_mesh_issue(kind: String, id: String, p: Vector2, drawn: float, physical: float,
		issue: String, severity: float, collider_name := ""):
	var by_kind: Dictionary = coverage.get("rendered_walk_screens_by_kind", {})
	var key := "%s:%s" % [kind, issue]
	by_kind[key] = int(by_kind.get(key, 0)) + 1
	coverage["rendered_walk_screens_by_kind"] = by_kind
	var worst_kind: Dictionary = coverage.get("rendered_walk_worst_by_kind", {})
	if severity > float(worst_kind.get(key, {}).get("severity_m", -1.0)):
		worst_kind[key] = {"id": id, "x": p.x, "z": p.y,
			"drawn_y": drawn if is_finite(drawn) else null,
			"collider_y": physical if is_finite(physical) else null,
			"severity_m": severity, "collider": collider_name}
		coverage["rendered_walk_worst_by_kind"] = worst_kind
	if offenders.size() < 2000:
		_record(kind, id, p, drawn, physical, issue, severity)
		if not offenders.is_empty():
			offenders[-1]["collider"] = collider_name
	else:
		counts[issue] = int(counts.get(issue, 0)) + 1
		coverage["rendered_walk_offenders_beyond_cap"] = int(coverage.get("rendered_walk_offenders_beyond_cap", 0)) + 1
		var rec := {"type": kind, "id": id, "x": p.x, "z": p.y,
			"drawn_y": drawn if is_finite(drawn) else null,
			"collider_y": physical if is_finite(physical) else null,
			"issue": issue, "severity_m": severity, "collider": collider_name}
		if worst.size() < 20:
			worst.append(rec)
		else:
			var smallest := 0
			for i in range(1, worst.size()):
				if float(worst[i].severity_m) < float(worst[smallest].severity_m):
					smallest = i
			if severity > float(worst[smallest].severity_m):
				worst[smallest] = rec

# Terrain parks are painted on the heightfield, so their drawn walkable surface
# is world.surface_y(). The Falls mesh is sampled separately at the same pitch.
# Keep this sweep streaming: the citywide park grid is too large to retain as a
# second point inventory beside the road/trail plan.
func _park_grid_sweep():
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var parks: Array = parsed.get("parks", []) if parsed is Dictionary else []
	var planned := 0
	for raw in parks:
		var poly := PackedVector2Array()
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for q in raw:
			var p := Vector2(float(q[0]), float(q[1]))
			poly.append(p)
			lo = lo.min(p)
			hi = hi.max(p)
		if poly.size() < 3:
			continue
		for xi in range(ceili(lo.x / STEP), floori(hi.x / STEP) + 1):
			for zi in range(ceili(lo.y / STEP), floori(hi.y / STEP) + 1):
				var p := Vector2(xi * STEP, zi * STEP)
				if not _excluded(p) and Geometry2D.is_point_in_polygon(p, poly):
					planned += 1
	coverage["park_polygons_planned"] = parks.size()
	coverage["park_polygons_visited"] = 0
	coverage["park_grid_samples_planned"] = planned
	coverage["park_grid_samples_visited"] = 0
	coverage["park_sweep_complete"] = false
	var max_polygons := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park-polygons="):
			max_polygons = int(arg.trim_prefix("--park-polygons="))
	var last_focus := Vector2.INF
	for pi in parks.size():
		var poly := PackedVector2Array()
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for q in parks[pi]:
			var p := Vector2(float(q[0]), float(q[1]))
			poly.append(p)
			lo = lo.min(p)
			hi = hi.max(p)
		if poly.size() >= 3:
			for xi in range(ceili(lo.x / STEP), floori(hi.x / STEP) + 1):
				for zi in range(ceili(lo.y / STEP), floori(hi.y / STEP) + 1):
					var p := Vector2(xi * STEP, zi * STEP)
					if not Geometry2D.is_point_in_polygon(p, poly):
						continue
					if _excluded(p):
						coverage["park_grid_points_excluded"] = int(coverage.get("park_grid_points_excluded", 0)) + 1
						continue
					if last_focus == Vector2.INF or p.distance_to(last_focus) > 64.0:
						last_focus = p
						world.terrain.cam.global_position = Vector3(p.x, world.terrain.height(p.x, p.y), p.y)
						world.terrain.stream(p)
						world.update_colliders([world.terrain.cam.global_position])
						for frame in 3:
							await physics_frame
					var expected: float = _falls_visual_y(p) if world._in_falls(p) else NAN
					if not is_finite(expected):
						expected = world.surface_y(p)
					_sample("park", "park_%d_%d_%d" % [pi, xi, zi], p, expected, 0.05)
					coverage["park_grid_samples_visited"] += 1
		coverage["park_polygons_visited"] = pi + 1
		print("JANK_PARK_PROGRESS %d/%d polygons samples=%d" % [pi + 1, parks.size(), coverage.park_grid_samples_visited])
		if max_polygons > 0 and pi + 1 >= max_polygons:
			return
	coverage["park_sweep_complete"] = true

func _landmark_pad_sweep():
	coverage["landmark_pads_planned"] = world.lm_rects.size()
	coverage["landmark_pads_visited"] = 0
	coverage["landmark_sweep_complete"] = false
	for i in world.lm_rects.size():
		var entry: Array = world.lm_rects[i]
		var xf: Transform3D = entry[0]
		var r: Rect2 = entry[1]
		var local_points := [r.get_center(), r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for j in local_points.size():
			var local: Vector2 = local_points[j]
			var q: Vector3 = xf * Vector3(local.x, 0.0, local.y)
			var p := Vector2(q.x, q.z)
			if _excluded(p):
				coverage["landmark_pad_points_excluded"] = int(coverage.get("landmark_pad_points_excluded", 0)) + 1
				continue
			world.terrain.cam.global_position = Vector3(p.x, world.terrain.height(p.x, p.y), p.y)
			world.terrain.stream(p)
			world.update_colliders([world.terrain.cam.global_position])
			for frame in 3:
				await physics_frame
			var y: float = world.surface_y(p)
			_sample("landmark_pad", "pad_%d_%d" % [i, j], p, y)
			if world._on_street(p):
				_record("landmark_pad", "pad_%d_%d" % [i, j], p, y, y, "landmark_pad_on_street_screen", 0.0)
		coverage["landmark_pads_visited"] = i + 1
	coverage["landmark_sweep_complete"] = true

func _water_volume_sweep():
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var source: Dictionary = parsed if parsed is Dictionary else {}
	var ctx := SwimContext.new()
	ctx.world = world
	ctx.main = MainContext.new()
	ctx.main.wj = source
	root.add_child(ctx)
	var swim: Node = load("res://interact/swim.gd").new()
	swim.ix = ctx
	root.add_child(swim)
	swim.bind()
	var polygons: Array = source.get("water", [])
	coverage["water_polygons_planned"] = polygons.size()
	coverage["water_polygons_visited"] = 0
	coverage["water_river_segments_planned"] = 0
	coverage["water_river_segments_visited"] = 0
	coverage["water_sweep_complete"] = false
	for i in polygons.size():
		var poly := PackedVector2Array()
		for q in polygons[i]: poly.append(Vector2(float(q[0]), float(q[1])))
		if poly.size() < 3:
			_record("water", "polygon_%d" % i, Vector2.ZERO, 0.0, NAN, "invalid_water_polygon", 1.0)
			continue
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.size() < 3:
			_record("water", "polygon_%d" % i, poly[0], 0.0, NAN, "invalid_water_polygon", 1.0)
			continue
		var p: Vector2 = (poly[tris[0]] + poly[tris[1]] + poly[tris[2]]) / 3.0
		if _excluded(p):
			coverage["water_polygon_points_excluded"] = int(coverage.get("water_polygon_points_excluded", 0)) + 1
			coverage["water_polygons_visited"] = i + 1
			continue
		var result: Dictionary = swim.water_at(p)
		if result.get("kind", "none") == "none":
			_record("water", "polygon_%d" % i, p, 0.0, NAN, "missing_swim_volume", 1.0)
		coverage["water_polygons_visited"] = i + 1
	for line in source.get("river", []):
		coverage["water_river_segments_planned"] += maxi(0, line.size() - 1)
	for li in source.get("river", []).size():
		var line: Array = source.river[li]
		for si in line.size() - 1:
			var a := Vector2(float(line[si][0]), float(line[si][1]))
			var b := Vector2(float(line[si + 1][0]), float(line[si + 1][1]))
			var p := (a + b) * 0.5
			if _excluded(p):
				coverage["water_river_points_excluded"] = int(coverage.get("water_river_points_excluded", 0)) + 1
				coverage["water_river_segments_visited"] += 1
				continue
			var result: Dictionary = swim.water_at(p)
			if result.get("kind", "none") == "none":
				_record("water", "river_%d_%d" % [li, si], p, 0.0, NAN, "missing_swim_volume", 1.0)
			coverage["water_river_segments_visited"] += 1
	coverage["water_sweep_complete"] = true
	swim.queue_free()
	ctx.queue_free()

# Extruded footprint walls start 0.3 m below the lowest corner. A vertical
# terrain range above 0.2 m therefore buries a wall by over 0.5 m somewhere;
# these lots need graded pads (or a local foundation) to meet WP0.
func _building_footprints():
	var tested := 0
	var spans := {"0_to_1_5m": 0, "1_5_to_6m": 0, "over_6m": 0}
	for tile in world._bspecs:
		var spec: Dictionary = world._bspecs[tile]
		if not spec.has("off"): continue
		var off: PackedInt32Array = spec.off
		var pts: PackedVector2Array = spec.pts
		for i in off.size() - 1:
			var excluded := false
			for j in range(off[i], off[i + 1]):
				if _excluded(pts[j]):
					excluded = true
					break
			if excluded:
				coverage["building_footprints_excluded"] = int(coverage.get("building_footprints_excluded", 0)) + 1
				continue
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
			var span := hi - lo
			if span <= 1.5:
				spans["0_to_1_5m"] += 1
			elif span <= 6.0:
				spans["1_5_to_6m"] += 1
			else:
				spans["over_6m"] += 1
			if hi - lo + 0.3 > 0.5:
				_record("building_footprint", "box_%s_%d" % [tile, i], at / count, hi,
					lo - 0.3, "building_buried_over_0.5m", hi - lo + 0.3)
	print("JANK_BUILDINGS boxes=%d" % tested)
	coverage["extruded_building_footprints"] = tested
	coverage["foundation_span_histogram"] = spans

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
	if mode == "remaining_falls":
		_falls_index()
		for p in [Vector2(-7.54545164,90.605545), Vector2(-4.737764,99.124382), Vector2(-5.646925,135.170731)]:
			var expected := _falls_visual_y(p)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,expected+.35,p.y), Vector3(p.x,expected-3,p.y)))
			print("REMAINING_FALLS ",p," terrain=",expected," hit=",hit.get("position")," owner=",hit.collider.get_path() if hit else "none"," visible_overlay=",_paired_visible_overlay_matches(hit.get("collider"),p,float(hit.position.y)) if hit else false)
		return
	print("PROBE_ENGINE ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	if mode == "trunk_x16":
		var p := Vector2(-16.0, -844.25732421875)
		world.terrain.cam.global_position = Vector3(p.x, 25.0, p.y)
		world.terrain.stream(p)
		world.stream([p], -1)
		for i in 5:
			await physics_frame
		var drawn_y := 17.1404056549072
		var terrain_y: float = world.terrain.height(p.x, p.y)
		for shift in [Vector2.ZERO, Vector2(0.01, 0.01), Vector2(-0.01, -0.01), Vector2(0.05, 0.05)]:
			var q: Vector2 = p + shift
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, drawn_y + 0.35, q.y),
					Vector3(q.x, drawn_y - 3.0, q.y)))
			print("PROBE_TRUNK xz=%s drawn_y=%.6f terrain_y=%.6f lift=%.6f hit_y=%s collider=%s" % [
				q, drawn_y, terrain_y, world.lift_at(q), str(hit.get("position", Vector3.INF)),
				str(hit.collider.name) if hit.get("collider") is Node else "none"])
		return
	if mode == "road_mesh_inventory":
		var key := Vector2i(1, -5)
		print("PROBE_MESH_TILES authored=%d built=%d key_present=%s" % [
			world._later.size(), world._built.size(), world._later.has(key)])
		var start_us := Time.get_ticks_usec()
		var was_built: bool = world._built.has(key)
		if not was_built:
			world._build_tile(key)
		print("PROBE_MESH_BUILD key=%s ms=%.2f children=%d" % [key,
			float(Time.get_ticks_usec() - start_us) / 1000.0, world.tiles[key].get_child_count()])
		for node in world.tiles[key].get_children():
			if node is MeshInstance3D and node.mesh:
				var kind: String = world.kind_of(str(node.name))
				if kind == "streets" or kind == "trail" or kind == "main_st" or kind.begins_with("roads_"):
					var arrays: Array = node.mesh.surface_get_arrays(0)
					var colour_count: int = arrays[Mesh.ARRAY_COLOR].size() if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else 0
					var index_count: int = arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else 0
					print("PROBE_MESH_NODE name=%s kind=%s faces=%d vertices=%d colours=%d indices=%d" % [
						node.name, kind, node.mesh.get_faces().size() / 3,
						arrays[Mesh.ARRAY_VERTEX].size(), colour_count, index_count])
		if not was_built:
			world._free_tile(key)
		return
	if mode in ["upstream_join", "stone_terrace", "lawn_wedge"]:
		_probe_upstream_join(mode)
		return
	if mode == "upstream_heights":
		for lx in [-20.0, -25.0, -30.0]:
			for lz in [40.0, 43.0, 46.0, 50.0]:
				var q: Vector3 = world.falls * Vector3(lx, 0.0, lz)
				var p := Vector2(q.x, q.z)
				var edge_q: Vector3 = world.falls * Vector3(lx, 0.0, 40.0)
				var edge_p := Vector2(edge_q.x, edge_q.z)
				print("PROBE_UPSTREAM_HEIGHT local=(%.1f,%.1f) world=%s dem_y=%.5f core_edge_y=%.5f core_grid_y=%s" % [
					lx, lz, p, world.terrain.height(p.x, p.y), _falls_visual_y(edge_p), str(world.falls_y(edge_p))])
		return
	if mode == "trail_residual":
		for p in [Vector2(-2005.8, -3060.0), Vector2(-1816.2, -2061.8),
			Vector2(-1378.4, -1015.1), Vector2(-830.3, -499.3),
			Vector2(1110.7, 132.7), Vector2(1690.1, 885.8), Vector2(2041.5, 2029.6)]:
			var sy: float = world.surface_y(p)
			var gy: float = world.ground_y(p)
			var dy: float = world.deck_y(p)
			var lift: float = world.lift_at(p)
			world.terrain.cam.global_position = Vector3(p.x, sy + 2.0, p.y)
			world.terrain.stream(p)
			world.update_colliders([world.terrain.cam.global_position])
			for frame in 4:
				await physics_frame
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, gy + 3.0, p.y),
					Vector3(p.x, gy - 3.0, p.y)))
			var hit_y: float = float(hit.position.y) if not hit.is_empty() else NAN
			print("PROBE_TRAIL at=%s terrain=%.4f surface=%.4f deck=%s lift=%.4f ground=%.4f delta_ground_terrain=%.4f physical=%s evaluator_minus_physical=%s bridge=%s" % [
				p, world.terrain.height(p.x, p.y), sy, str(dy), lift, gy,
				gy - world.terrain.height(p.x, p.y), str(hit_y), str(gy - hit_y),
				str(world._on_bridge(p, 2.1))])
		return
	if mode == "edge":
		for entry in [["south", Vector2(6.0, -40.0), Vector2(0.0, 1.0)],
				["side", Vector2(62.0, 0.0), Vector2(-1.0, 0.0)]]:
			var local: Vector2 = entry[1]
			var inward: Vector2 = entry[2]
			for shift in [-0.05, 0.0, 0.05]:
				var at: Vector2 = local + inward * shift
				var q: Vector3 = world.falls * Vector3(at.x, 0.0, at.y)
				var p := Vector2(q.x, q.z)
				var y: float = _falls_visual_y(p)
				if not is_finite(y):
					var inward_q: Vector3 = world.falls * Vector3(local.x + inward.x * 0.1, 0.0, local.y + inward.y * 0.1)
					y = _falls_visual_y(Vector2(inward_q.x, inward_q.z))
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(p.x, y + 10.0, p.y), Vector3(p.x, y - 3.0, p.y)))
				print("PROBE_EDGE %s local=%s shift_inward=%.2f p=%s mesh_y=%.5f hit_y=%s collider=%s" % [
					entry[0], local, shift, p, y, str(hit.get("position", "none")),
					str(hit.collider.get_path()) if hit.get("collider") is Node else "none"])
		return
	if mode == "contact":
		for p in [Vector2(-45.31, 72.48), Vector2(-43.6, 74.73), Vector2(55.83, 143.24),
				Vector2(-11.5085334777832, 133.775680541992)]:
			var y: float = _falls_visual_y(p)
			var starts: Array = [3.0, 10.0, 30.0] if p.x < -10.0 and p.x > -12.0 else [0.35, 0.05]
			for low: float in starts:
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
					Vector3(p.x, y + low, p.y), Vector3(p.x, y - 3.0, p.y)))
				print("PROBE_CONTACT p=%s mesh_y=%.4f from_above=%.2f hit=%s collider=%s layer=%s" % [p, y, low,
					str(hit.get("position", "none")), str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
					str(hit.collider.collision_layer) if hit.get("collider") is CollisionObject3D else "none"])
		return
	if mode == "falls_contact_top":
		for p in [Vector2(-58.5368194580078, 108.952201843262),
				Vector2(-63.0345840454102, 112.336585998535),
				Vector2(-52.4410934448242, 79.4825057983398)]:
			var y: float = _falls_visual_y(p)
			for height in [0.05, 0.35, 3.0]:
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(p.x, y + height, p.y),
						Vector3(p.x, y - 3.0, p.y)))
				print("PROBE_FALLS_CONTACT p=%s visible_y=%.6f ray_up=%.2f hit_y=%s collider=%s layer=%s" % [
					p, y, height, str(hit.position.y) if not hit.is_empty() else "none",
					str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
					str(hit.collider.collision_layer) if hit.get("collider") is CollisionObject3D else "none"])
				if height == 0.35 and hit.get("collider") is Node:
					var body: Node = hit.collider
					var parent: Node = body.get_parent()
					var ix: int = body.get_index()
					var nearby := []
					for ni in range(maxi(0, ix - 2), mini(parent.get_child_count(), ix + 2)):
						var sibling: Node = parent.get_child(ni)
						nearby.append({"name": sibling.name, "type": sibling.get_class(),
							"position": sibling.global_position if sibling is Node3D else null})
					print("PROBE_FALLS_OWNER parent=%s siblings=%s" % [parent.get_path(), nearby])
		return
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

func _probe_upstream_join(mode: String):
	var meshes: Array = world.find_children("*", "MeshInstance3D", true, false)
	if mode == "stone_terrace":
		var terrace: MeshInstance3D = world.find_child("stone_garden_terrace", true, false)
		print("PROBE_TERRACE_NODE path=%s visible=%s in_tree=%s mesh=%s faces=%s" % [
			str(terrace.get_path()) if terrace else "none", str(terrace.visible) if terrace else "none",
			str(terrace.is_visible_in_tree()) if terrace else "none", str(terrace.mesh) if terrace else "none",
			str(terrace.mesh.get_faces().size() / 3) if terrace and terrace.mesh else "none"])
	var locals := [Vector2(-6, 40), Vector2(-3, 40), Vector2(0, 40), Vector2(3, 40),
		Vector2(6, 40), Vector2(0, 43), Vector2(0, 47)]
	if mode == "lawn_wedge":
		locals.clear()
		for point in [Vector2(5, 45), Vector2(10, 45), Vector2(15, 45), Vector2(20, 45),
			Vector2(25, 45), Vector2(30, 45), Vector2(25, 50), Vector2(30, 50),
			Vector2(18, 51), Vector2(18, 53), Vector2(18, 56), Vector2(10, 54), Vector2(20, 55), Vector2(30, 55),
			Vector2(35, 55), Vector2(40, 55), Vector2(25, 60), Vector2(35, 65)]:
			var v: Vector3 = world.falls.affine_inverse() * Vector3(point.x, 0, point.y)
			locals.append(Vector2(v.x, v.z))
	if mode == "stone_terrace":
		locals.clear()
		for point in [Vector2(-49.4, 81), Vector2(-55, 84), Vector2(-52, 81), Vector2(-49.4, 84)]:
			var v: Vector3 = world.falls.affine_inverse() * Vector3(point.x, 0, point.y)
			locals.append(Vector2(v.x, v.z))
	for local in locals:
		var q: Vector3 = world.falls * Vector3(local.x, 0, local.y)
		var p := Vector2(q.x, q.z)
		var visual: Array = []
		for node in meshes:
			var m: MeshInstance3D = node
			if m.mesh == null or not m.visible:
				continue
			var bb: AABB = m.mesh.get_aabb()
			var bounds := Rect2(Vector2.INF, Vector2.ZERO)
			var lo := Vector2.INF
			var hi := -Vector2.INF
			for xi in [0.0, 1.0]:
				for yi in [0.0, 1.0]:
					for zi in [0.0, 1.0]:
						var v: Vector3 = m.global_transform * (bb.position + bb.size * Vector3(xi, yi, zi))
						lo = lo.min(Vector2(v.x, v.z))
						hi = hi.max(Vector2(v.x, v.z))
			bounds = Rect2(lo, hi - lo)
			if not bounds.grow(0.01).has_point(p):
				continue
			var faces: PackedVector3Array = m.mesh.get_faces()
			var top := -INF
			var top_normal_y := NAN
			for i in range(0, faces.size() - 2, 3):
				var a: Vector3 = m.global_transform * faces[i]
				var b: Vector3 = m.global_transform * faces[i + 1]
				var c: Vector3 = m.global_transform * faces[i + 2]
				if not a.is_finite() or not b.is_finite() or not c.is_finite():
					continue
				var a2 := Vector2(a.x, a.z)
				var b2 := Vector2(b.x, b.z)
				var c2 := Vector2(c.x, c.z)
				var area := (b2 - a2).cross(c2 - a2)
				if absf(area) < 1e-8:
					continue
				var wb := (p - a2).cross(c2 - a2) / area
				var wc := (b2 - a2).cross(p - a2) / area
				if wb >= -1e-5 and wc >= -1e-5 and wb + wc <= 1.00001:
					var y := a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc
					if y > top:
						top = y
						top_normal_y = (b - a).cross(c - a).normalized().y
			if is_finite(top):
				visual.append({"y": top, "normal_y": top_normal_y, "path": str(m.get_path())})
		visual.sort_custom(func(a, b): return a.y > b.y)
		var collisions: Array = []
		var excluded: Array[RID] = []
		for i in 6:
			var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, 50, p.y), Vector3(p.x, -100, p.y))
			query.exclude = excluded
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty():
				break
			collisions.append({"y": hit.position.y, "path": str(hit.collider.get_path())})
			excluded.append(hit.rid)
		var below_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, -100, p.y), Vector3(p.x, 50, p.y)))
		print("PROBE_JOIN mode=%s local=%s world=%s terrain_y=%.4f falls_y=%.4f surface_y=%.4f visual=%s collisions=%s" % [
			mode, local, p, world.terrain.height(p.x, p.y), world.falls_y(p), world.surface_y(p),
			visual.slice(0, 12), collisions])
		if mode == "stone_terrace":
			print("PROBE_TERRACE_BACK p=%s below_hit=%s path=%s" % [p,
				str(below_hit.get("position", "none")),
				str(below_hit.collider.get_path()) if below_hit.get("collider") is Node else "none"])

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
	var tested := ["rendered_walk_mesh_vertices_edge_midpoints_centroids"] if mesh_only else \
		["main_street_ribbon_2m", "srt_truss_deck_centreline_2m"]
	if audit_scope == "whole_world" and not mesh_only:
		tested.append_array(["falls_park_visible_mesh_2m", "falls_capsule_contact_grid_2m",
			"core_bridge_probe_15", "player_capsule_drop_4"])
	if not mesh_only and coverage.has("road_trail_segments"):
		tested.append("all_road_trail_segments_8m_roads_4m_trail_three_across")
		tested.append("all_extruded_building_footprints_vertices")
	if not mesh_only and coverage.has("park_polygons_planned"):
		tested.append("all_park_polygons_2m_grid")
	if not mesh_only and coverage.has("landmark_pads_planned"):
		tested.append("all_landmark_pad_centres_and_corners")
	if not mesh_only and coverage.has("water_polygons_planned"):
		tested.append("all_water_polygon_and_river_segment_swim_volumes")
	var end_fingerprint := _fingerprint()
	var valid_source := _source_valid()
	var complete: bool = _coverage_complete() and valid_source
	var scoped := {"id": audit_scope, "meaning_of_complete": "all checks in named geographic scope visited",
		"whole_world_complete": complete if audit_scope == "whole_world" and not city_only and not core_only else false,
		"excluded_bounds_world_xz": [exclusion_rect.position.x, exclusion_rect.position.y,
			exclusion_rect.end.x, exclusion_rect.end.y] if audit_scope != "whole_world" else [],
		"excluded_dependency_paths": ["res://assets/v3/falls_core.glb", "res://world/falls_district.gd",
			"res://data/falls_district.json"] if audit_scope != "whole_world" else [],
		"stable_dependency_fingerprints_match": valid_source,
		"all_fingerprints_match": end_fingerprint == fingerprint_start}
	var report := {"schema": 4, "complete": complete, "city_only": city_only, "core_only": core_only, "scope": scoped,
		"fingerprint_start": fingerprint_start, "fingerprint_end": end_fingerprint,
		"road_grade_policy": {"maximum_fraction": 0.12, "known_hill_exceptions": known_hills,
			"known_hill_file": "res://data/known_hills.json",
			"unreviewed_over_limit_intervals_are_offenders": true},
		"samples": samples, "offender_count": total,
		"cleared_edge_fallback": cleared_edge_fallback,
		"vertical_only_miss": vertical_only_miss,
		"edge_fallback_policy": {"maximum_fraction": 0.01,
			"count": cleared_edge_fallback.size(), "sample_count": samples,
			"fraction": float(cleared_edge_fallback.size()) / maxf(1.0, float(samples)),
			"pass": _edge_fallback_policy_pass()},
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

func _edge_fallback_policy_pass() -> bool:
	return cleared_edge_fallback.size() <= int(floorf(float(samples) * 0.01))

func _coverage_complete() -> bool:
	if "--falls-only" in OS.get_cmdline_user_args():
		return samples > 0 and player_drops.size() == 4
	if mesh_only:
		return coverage.get("rendered_walk_mesh_sweep_complete", false) and \
			coverage.get("rendered_walk_tiles_visited", -1) == coverage.get("rendered_walk_tiles_planned", -2)
	if core_only: return coverage.get("falls_capsule_grid_samples", 0) > 0 and coverage.get("core_bridge_probe_points", 0) == 15 and player_drops.size() == 4
	var citywide: bool = coverage.get("road_sweep_complete", false) and coverage.get("park_sweep_complete", false) \
		and coverage.get("landmark_sweep_complete", false) and coverage.get("water_sweep_complete", false) \
		and coverage.has("extruded_building_footprints")
	if audit_scope != "whole_world":
		return citywide and exclusion_rect.size.length_squared() > 0.0
	return citywide and coverage.get("falls_capsule_grid_samples", 0) > 0 \
		and coverage.get("falls_capsule_grid_samples", 0) > 0 and player_drops.size() == 4
