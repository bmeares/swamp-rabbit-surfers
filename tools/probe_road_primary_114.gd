# Exact 114 road-primary missing-collider evaluations from frozen ten-tile WP0.
extends SceneTree

const TILE := Vector2i(-1, -5)
const BASELINE := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-road-mesh-10tile-boundary48.json"

func _initialize():
	var report := JSON.parse_string(FileAccess.get_file_as_string(BASELINE)) as Dictionary
	var sites := []
	for offender in report.offenders:
		if offender.type == "roads_primary" and offender.issue == "rendered_walk_missing_collider":
			sites.append(offender)
	assert(sites.size() == 114)
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var tile_focus: Vector2 = (Vector2(TILE) + Vector2.ONE * 0.5) * float(world.TILE)
	var site_focus := Vector2(float(sites[0].x), float(sites[0].z))
	for stage in ["tile_center", "site_center", "forced_collision_rebuild"]:
		var focus: Vector2 = tile_focus if stage == "tile_center" else site_focus
		world.terrain.cam.global_position = Vector3(focus.x, world.terrain.height(focus.x, focus.y) + 2.0, focus.y)
		world.terrain.stream(focus)
		if not world._built.has(TILE):
			world._build_tile(TILE)
		world.update_colliders([world.terrain.cam.global_position])
		if stage == "forced_collision_rebuild":
			world.terrain.t3d.get_collision().update(true)
		for frame in 6:
			await physics_frame
		var missing := []
		var owners := {}
		var sample_hits := []
		for i in sites.size():
			var site: Dictionary = sites[i]
			var p := Vector2(float(site.x), float(site.z))
			var expected: float = world.surface_y(p, false)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, maxf(float(site.drawn_y), expected) + 0.35, p.y),
					Vector3(p.x, minf(float(site.drawn_y), expected) - 3.0, p.y)))
			var owner := str(hit.collider.get_path()) if hit.get("collider") is Node else "none"
			owners[owner] = int(owners.get(owner, 0)) + 1
			if hit.is_empty():
				missing.append(site.id)
			if i in [0, 28, 57, 85, 113]:
				sample_hits.append({"id": site.id, "x": p.x, "z": p.y,
					"drawn_y": site.drawn_y, "expected_y": expected,
					"owner": owner, "hit_y": hit.position.y if hit else null,
					"region_loaded": world.terrain.t3d.data.has_region(Vector2i((p / world.terrain._reg_m).floor()))})
		print("ROAD_PRIMARY_114 %s" % JSON.stringify({"stage": stage, "focus": focus,
			"tested": sites.size(), "missing": missing.size(), "owners": owners,
			"missing_ids_first10": missing.slice(0, 10), "sample_hits": sample_hits}))
	quit()
