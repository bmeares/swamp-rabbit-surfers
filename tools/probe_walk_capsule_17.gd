# Fable 0046: physically drop a player capsule at each historically unsupported
# Main-tile raised-walk sample, and compare its foot with today's visible top.
extends SceneTree

const TILE := Vector2i(1, -5)
const BASELINE := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-road-mesh-main-shared1-inset3.json"
const REPORT := "res://../.claude/mailbox/game-v3-build/evidence/codex-wp0-walk-capsule17-floor.json"

func _initialize():
	var baseline := JSON.parse_string(FileAccess.get_file_as_string(BASELINE)) as Dictionary
	var sites: Array = baseline.coverage.rendered_walk_edge_unsupported_examples
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var focus: Vector2 = (Vector2(TILE) + Vector2.ONE * 0.5) * float(world.TILE)
	world.terrain.cam.global_position = Vector3(focus.x, world.terrain.height(focus.x, focus.y), focus.y)
	world.terrain.stream(focus)
	if not world._built.has(TILE):
		world._build_tile(TILE)
	world.update_colliders([world.terrain.cam.global_position])
	for i in 5:
		await physics_frame
	var tile: Node3D = world.tiles.get(TILE)
	var out := []
	var riders := []
	for site in sites:
		var p := Vector2(float(site.x), float(site.z))
		var visual := _visible_top(world, tile, p)
		var target_y: float = float(visual.get("y", NAN))
		if not is_finite(target_y):
			target_y = world.terrain.height(p.x, p.y) + 0.025
			visual = {"y": target_y, "owner": "no_rendered_street_triangle_at_exact_xz",
				"kind_alpha": "none", "height_source": "terrain_plus_0.025"}
		var rider := CharacterBody3D.new()
		rider.collision_layer = 2
		rider.collision_mask = 1
		var col := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		shape.radius = 0.35
		shape.height = 1.8
		col.shape = shape
		rider.add_child(col)
		root.add_child(rider)
		rider.global_position = Vector3(p.x, target_y + 2.9, p.y)
		riders.append({"body": rider, "site": site, "point": p, "visual": visual,
			"target_y": target_y})
	for frame in 120:
		for item in riders:
			var rider: CharacterBody3D = item.body
			rider.velocity = Vector3(0, maxf(-20.0, rider.velocity.y - 9.8 / 60.0), 0)
			rider.move_and_slide()
		await physics_frame
	for item in riders:
		var rider: CharacterBody3D = item.body
		var site: Dictionary = item.site
		var p: Vector2 = item.point
		var visual: Dictionary = item.visual
		var target_y: float = item.target_y
		var foot := rider.global_position.y - 0.9
		var hit := root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, target_y + 0.5, p.y),
				Vector3(p.x, target_y - 3.0, p.y)))
		var floor_collision: KinematicCollision3D = null
		for ci in rider.get_slide_collision_count():
			var candidate: KinematicCollision3D = rider.get_slide_collision(ci)
			if candidate.get_normal().dot(Vector3.UP) > 0.5:
				floor_collision = candidate
				break
		var floor_owner := str(floor_collision.get_collider().get_path()) if floor_collision != null and floor_collision.get_collider() is Node else "none"
		var rec := {"id": site.id, "x": p.x, "z": p.y,
			"baseline_visual_y": site.drawn_y, "current_visual": visual,
			"foot_y": foot, "foot_minus_current_visual_m": foot - target_y,
			"on_floor": rider.is_on_floor(),
			"floor_owner": floor_owner,
			"floor_contact": floor_collision.get_position() if floor_collision != null else null,
			"first_ray_owner": str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
			"first_ray_y": hit.position.y if hit else null}
		out.append(rec)
		print("WALK_CAPSULE %s" % JSON.stringify(rec))
		rider.queue_free()
	var summary := {"schema": 1, "tile": [TILE.x, TILE.y], "sites": out,
		"count": out.size(), "within_5cm": out.filter(func(r): return r.on_floor and absf(r.foot_minus_current_visual_m) <= 0.05).size(),
		"sinking": out.filter(func(r): return r.foot_minus_current_visual_m < -0.05).size()}
	var file := FileAccess.open(REPORT, FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "\t"))
	print("WALK_CAPSULE_SUMMARY count=%d within_5cm=%d sinking=%d" % [summary.count, summary.within_5cm, summary.sinking])
	quit(int(summary.sinking > 0))

func _visible_top(world: Node3D, tile: Node3D, p: Vector2) -> Dictionary:
	var top := {"y": -INF, "owner": "none", "kind": "none"}
	for child in tile.get_children():
		if not child is MeshInstance3D or child.mesh == null or world.kind_of(str(child.name)) != "streets":
			continue
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var face_count: int = (ids.size() if not ids.is_empty() else verts.size()) / 3
		for ti in face_count:
			var i0: int = ids[ti * 3] if not ids.is_empty() else ti * 3
			var i1: int = ids[ti * 3 + 1] if not ids.is_empty() else ti * 3 + 1
			var i2: int = ids[ti * 3 + 2] if not ids.is_empty() else ti * 3 + 2
			var a: Vector3 = child.global_transform * verts[i0]
			var b: Vector3 = child.global_transform * verts[i1]
			var c: Vector3 = child.global_transform * verts[i2]
			var av := Vector2(a.x, a.z)
			var bv := Vector2(b.x, b.z)
			var cv := Vector2(c.x, c.z)
			var area: float = (bv - av).cross(cv - av)
			if absf(area) < 1e-8:
				continue
			var wb: float = (p - av).cross(cv - av) / area
			var wc: float = (bv - av).cross(p - av) / area
			if wb < -1e-6 or wc < -1e-6 or wb + wc > 1.000001:
				continue
			var y: float = a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc
			if y > float(top.y):
				var kind := "unknown"
				if not colors.is_empty():
					kind = str(colors[i0].a)
				top = {"y": y, "owner": str(child.name), "triangle": ti, "kind_alpha": kind}
	return top
