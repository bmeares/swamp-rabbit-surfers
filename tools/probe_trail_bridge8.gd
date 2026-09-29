# Exact contact footprint around the two residual SRT bridge 8 drops.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var b: Array = world.trail_bridges[8]
	var node: Node3D = world.landmarks.get("srt_bridge_8")
	print("BRIDGE8 span=%s centre=%s along=%s transform=%s node=%s" % [
		b[1], b[4], b[5], b[0], node.get_path() if node else "none"])
	if node:
		for cs: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
			print("BRIDGE8_SHAPE path=%s shape=%s global=%s disabled=%s" % [
				cs.get_path(), cs.shape.get_class() if cs.shape else "none",
				cs.global_transform.origin, cs.disabled])
			if cs.shape is ConcavePolygonShape3D:
				var lo := Vector3.INF
				var hi := -Vector3.INF
				var faces: PackedVector3Array = cs.shape.get_faces()
				for v in faces:
					var wv: Vector3 = b[0].affine_inverse() * (cs.global_transform * v)
					lo = lo.min(wv)
					hi = hi.max(wv)
				print("BRIDGE8_DECK_BOUNDS local_lo=%s local_hi=%s triangles=%d" % [lo, hi, faces.size() / 3])
	for p in [Vector2(-1817.55261230469, -2061.92749023438),
		Vector2(-1816.1572265625, -2061.81420898438)]:
		var expected: float = world.ground_y(p)
		world.terrain.cam.global_position = Vector3(p.x, expected + 2.0, p.y)
		world.terrain.stream(p)
		for frame in 6:
			await physics_frame
		var local: Vector3 = b[0].affine_inverse() * Vector3(p.x, b[0].origin.y, p.y)
		print("BRIDGE8_POINT at=%s local=%s expected=%.6f terrain=%.6f on_bridge=%d" % [
			p, local, expected, world.terrain.height(p.x, p.y), world._on_bridge(p, 2.1)])
		for da in [-1.0, -0.5, -0.25, 0.0, 0.25, 0.5, 1.0]:
			var row := []
			for ds in [-0.5, 0.0, 0.5]:
				var q: Vector2 = p + b[5] * da + b[5].orthogonal() * ds
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(q.x, expected + 3.0, q.y),
						Vector3(q.x, expected - 3.0, q.y)))
				row.append({"side": ds, "at": q, "bridge": world._on_bridge(q, 2.1),
					"deck": world.deck_y(q), "terrain": world.terrain.height(q.x, q.y),
					"hit_y": hit.position.y if not hit.is_empty() else null,
					"collider": str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
			print("BRIDGE8_ROW at=%s along_shift=%.2f row=%s" % [p, da, row])
	for lx in [-24.0, -20.0, -18.0, -16.0, -15.5, -15.05, -15.0, -14.95,
		14.9, 14.95, 15.0, 15.05, 15.5, 16.0, 18.0, 20.0, 24.0]:
		for lz in [0.0, 1.4]:
			var q3: Vector3 = b[0] * Vector3(lx, 0.0, lz)
			var q := Vector2(q3.x, q3.z)
			world.terrain.cam.global_position = Vector3(q.x, world.terrain.height(q.x, q.y) + 2.0, q.y)
			world.terrain.stream(q)
			for frame in 3:
				await physics_frame
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, 20, q.y), Vector3(q.x, -20, q.y)))
			print("BRIDGE8_END local=(%.2f,%.2f) world=%s deck_y=%.6f terrain_y=%.6f ground_y=%.6f lift=%.6f bridge=%d hit_y=%s collider=%s" % [
				lx, lz, q, world.deck_y(q), world.terrain.height(q.x, q.y), world.ground_y(q), world.lift_at(q),
				world._on_bridge(q, 2.1), str(hit.position.y) if hit else "none",
				str(hit.collider.get_path()) if hit.get("collider") is Node else "none"])
	quit()
