# Recheck every outside-Falls collider screen with the terrain region and dynamic
# collision focus at the exact point. A cleared screen is recorded per point.
extends SceneTree

const RAY_UP := 3.0
const RAY_DOWN := 3.0
const TOLERANCE := 0.35

var world: Node3D

func _initialize():
	var source := ""
	var output := "user://jank_retest.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source="):
			source = arg.trim_prefix("--source=")
		elif arg.begins_with("--report="):
			output = arg.trim_prefix("--report=")
	if source.is_empty() or not FileAccess.file_exists(source):
		push_error("Missing --source=<full jank report>")
		quit(2)
		return
	var input = JSON.parse_string(FileAccess.get_file_as_string(source))
	var scoped_source: bool = "--allow-scoped-source" in OS.get_cmdline_user_args() and input is Dictionary and input.get("coverage", {}).get("road_sweep_complete", false) and input.get("coverage", {}).get("park_sweep_complete", false) and input.get("fingerprint_start") == input.get("fingerprint_end")
	if not input is Dictionary or (input.get("complete", false) != true and not scoped_source):
		push_error("Jank source must be a completed scoped coverage report")
		quit(2)
		return
	var fingerprint_start := _fingerprint()
	var current_surface := "--current-surface" in OS.get_cmdline_user_args()
	world = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.set_process(false)
	world.set_physics_process(false)
	world.pump_budget_ms = 10000.0
	# Load the same surrounding tiles and trail decks as a rider. The 32 m
	# buckets below group samples and are not the world's 256 m tile keys.
	world.tier = world.tier.duplicate()
	world.tier.stream = 180.0
	var groups := {}
	for item in input.offenders:
		if not item.issue in ["fall_through", "high_collider", "missing_collider"]:
			continue
		var p := Vector2(float(item.x), float(item.z))
		var key := Vector2i((p / 32.0).floor())
		groups.get_or_add(key, []).append(item)
	var keys: Array = groups.keys()
	keys.sort_custom(func(a, b): return a.x < b.x if a.x != b.x else a.y < b.y)
	var records := []
	var counts := {}
	var visited := 0
	var cells_done := 0
	for key: Vector2i in keys:
		# A 32 m cell keeps every point within 23 m of the active dynamic
		# Terrain3D collider focus, while only paying physics-settle once.
		var at := Vector2(key) * 32.0 + Vector2.ONE * 16.0
		world.terrain.cam.global_position = Vector3(at.x, world.terrain.height(at.x, at.y) + 2.0, at.y)
		world.terrain.stream(at)
		world.stream([at], -1)
		world._walk_step(10000.0)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 4:
			await physics_frame
		for item: Dictionary in groups[key]:
			var p := Vector2(float(item.x), float(item.z))
			var source_expected: float = float(item.drawn_y)
			var expected: float = source_expected
			if current_surface:
				if item.type == "park" or item.type == "landmark_pad":
					expected = world.surface_y(p)
				elif str(item.type).begins_with("roads_") and str(item.type).ends_with("_deck"):
					var top: float = world.bridge_deck_top(p)
					if is_finite(top): expected = top
				elif str(item.type).begins_with("roads_") or item.type in ["trail", "main_street"]:
					expected = world.ground_y(p)
			var reg: Vector2i = Vector2i((p / world.terrain._reg_m).floor())
			var loaded: bool = world.terrain.t3d.data.has_region(reg)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + RAY_UP, p.y),
					Vector3(p.x, expected - RAY_DOWN, p.y)))
			var actual: float = float(hit.position.y) if not hit.is_empty() else NAN
			var result := "region_unloaded" if not loaded else "missing_collider" if hit.is_empty() else \
				"high_collider" if actual - expected > TOLERANCE else \
				"fall_through" if expected - actual > TOLERANCE else "cleared"
			if loaded and result == "high_collider":
				var low: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + TOLERANCE, p.y),
						Vector3(p.x, expected - RAY_DOWN, p.y)))
				if low and absf(float(low.position.y) - expected) <= TOLERANCE:
					result = "cleared_ground_below_overlay"
			var rec := {"id": item.id, "type": item.type, "x": p.x, "z": p.y,
				"original_issue": item.issue, "retest_result": result, "region": [reg.x, reg.y],
				"region_loaded": loaded, "expected_y": expected, "source_expected_y": source_expected,
				"collider_y": actual if is_finite(actual) else null,
				"delta_y": actual - expected if is_finite(actual) else null,
				"collider": str(hit.collider.get_path()) if hit.get("collider") is Node else ""}
			records.append(rec)
			counts[result] = int(counts.get(result, 0)) + 1
			visited += 1
		groups.erase(key)
		cells_done += 1
		if cells_done % 100 == 0:
			print("JANK_RETEST_PROGRESS %d/%d points %s" % [visited, input.counts.get("fall_through", 0) + input.counts.get("high_collider", 0) + input.counts.get("missing_collider", 0), counts])
	var fingerprint_end := _fingerprint()
	var result := {"schema": 2, "complete": records.size() == int(input.counts.get("fall_through", 0)) + int(input.counts.get("high_collider", 0)) + int(input.counts.get("missing_collider", 0)) and fingerprint_start == fingerprint_end,
		"expected_mode": "current_surface" if current_surface else "source_report",
		"fingerprint_start": fingerprint_start, "fingerprint_end": fingerprint_end,
		"source_report_md5": FileAccess.get_md5(source), "source_scope": input.scope,
		"counts": counts, "points": records}
	var f := FileAccess.open(output, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result))
		print("JANK_RETEST_REPORT %s complete=%s counts=%s" % [output, result.complete, counts])
		quit(0 if result.complete else 1)
	else:
		push_error("Cannot write retest report")
		quit(2)

func _fingerprint() -> Dictionary:
	var files := {}
	for path in ["res://../tools/retest_jank.gd", "res://world/world_builder.gd",
			"res://world/terrain.gd", "res://world/raised_roads.gd", "res://data/world.json",
			"res://data/buildings.bin", "res://data/heightmap_4m.bin"]:
		files[path] = FileAccess.get_md5(path) if FileAccess.file_exists(path) else "missing"
	return {"godot": Engine.get_version_info().get("string", ""), "files_md5": files}
