# Diagnose exact-grid Terrain3D ray misses with nearby rays and a player-sized capsule.
# Bounded probe, not a citywide coverage claim.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	for entry in [
		["park16", Vector2(-8.0, -1674.0)],
		["park40", Vector2(2730.0, 28.0)],
		["road1511", Vector2(-392.299987792969, 28.0)],
	]:
		var label: String = entry[0]
		var p: Vector2 = entry[1]
		var expected: float = world.terrain.height(p.x, p.y)
		world.terrain.cam.global_position = Vector3(p.x, expected + 2.0, p.y)
		world.terrain.stream(p)
		world.terrain.t3d.get_collision().update(true)
		for frame in 8:
			await physics_frame
		var rays := []
		for offset in [Vector2.ZERO, Vector2(0.05, 0), Vector2(-0.05, 0),
			Vector2(0, 0.05), Vector2(0, -0.05), Vector2(0.05, 0.05),
			Vector2(-0.05, -0.05)]:
			var q: Vector2 = p + offset
			var h: float = world.terrain.height(q.x, q.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 20.0, q.y),
					Vector3(q.x, h - 20.0, q.y)))
			rays.append({"offset": offset, "hit_y": hit.position.y if not hit.is_empty() else null,
				"height_delta_m": float(hit.position.y) - h if not hit.is_empty() else null,
				"collider": str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform = Transform3D(Basis(), Vector3(p.x, expected + 0.65, p.y))
		var overlaps: Array[Dictionary] = root.get_world_3d().direct_space_state.intersect_shape(query, 32)
		var names := []
		for overlap in overlaps:
			names.append(str(overlap.collider.get_path()) if overlap.get("collider") is Node else "unknown")
		print("MISSING_CAPSULE %s at=%s expected=%.6f rays=%s capsule_overlaps=%s" % [
			label, p, expected, rays, names])
	quit()
