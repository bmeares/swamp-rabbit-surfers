# Narrow physical and visible contact guard for the SRT bridge 8 approach.
extends SceneTree

func _mesh_top(mesh: MeshInstance3D, p: Vector2) -> float:
	var top := -INF
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for k in range(0, faces.size() - 2, 3):
		var a: Vector3 = mesh.global_transform * faces[k]
		var b: Vector3 = mesh.global_transform * faces[k + 1]
		var c: Vector3 = mesh.global_transform * faces[k + 2]
		var aa := Vector2(a.x, a.z)
		var bb := Vector2(b.x, b.z)
		var cc := Vector2(c.x, c.z)
		var area: float = (bb - aa).cross(cc - aa)
		if absf(area) < 1e-8:
			continue
		var wb: float = (p - aa).cross(cc - aa) / area
		var wc: float = (bb - aa).cross(p - aa) / area
		if wb < -0.00001 or wc < -0.00001 or wb + wc > 1.00001:
			continue
		top = maxf(top, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return top

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var b: Array = world.trail_bridges[8]
	var node: Node3D = world.landmarks.get("srt_bridge_8")
	var approach: MeshInstance3D = node.get_node_or_null("bridge8_supported_approaches")
	if approach == null or approach.mesh == null:
		print("BRIDGE8_APPROACH FAIL missing visible mesh")
		quit(1)
		return
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	var failures := []
	var count := 0
	var max_delta := 0.0
	for local_x in [-24.0, -23.95, -22.0, -20.0, -18.0, -16.0, -15.5, -15.05, -15.0, -14.95,
		14.95, 15.0, 15.05, 15.5, 16.0, 18.0, 20.0, 22.0, 23.95, 24.0]:
		for local_z in [-1.4, 0.0, 1.4]:
			var q3: Vector3 = b[0] * Vector3(local_x, 0.0, local_z)
			var p := Vector2(q3.x, q3.z)
			world.terrain.cam.global_position = Vector3(p.x, 8.0, p.y)
			world.terrain.stream(p)
			world.update_colliders([world.terrain.cam.global_position])
			for frame in 3:
				await physics_frame
			var visual := _mesh_top(approach, p)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, 20.0, p.y), Vector3(p.x, -20.0, p.y)))
			var physical: float = float(hit.position.y) if hit else NAN
			var target: float = visual if is_finite(visual) else physical
			query.transform = Transform3D(Basis(), Vector3(p.x, target + 0.87, p.y))
			var overlaps: Array[Dictionary] = root.get_world_3d().direct_space_state.intersect_shape(query, 32)
			var support := overlaps.any(func(item): return item.get("collider") is StaticBody3D or item.get("collider") == world.terrain.t3d)
			var delta: float = absf(physical - visual) if is_finite(visual) and is_finite(physical) else INF
			if is_finite(delta):
				max_delta = maxf(max_delta, delta)
			if not is_finite(physical) or not support or is_finite(visual) and delta > 0.05:
				failures.append({"local_x": local_x, "local_z": local_z, "visual": visual,
					"physical": physical, "support": support, "collider": str(hit.get("collider", ""))})
			print("BRIDGE8_CONTACT local=(%.2f,%.2f) world=%s visual_y=%s physical_y=%s delta_m=%s capsule_supported=%s collider=%s" % [
				local_x, local_z, p, str(visual), str(physical), str(delta), str(support),
				str(hit.collider.get_path()) if hit.get("collider") is Node else "none"])
			count += 1
	print("BRIDGE8_APPROACH checked=%d max_visible_physical_delta_m=%.6f failures=%d %s" % [
		count, max_delta, failures.size(), "PASS" if failures.is_empty() else "FAIL"])
	if not failures.is_empty():
		print("BRIDGE8_FAILURES ", failures)
	quit(0 if failures.is_empty() else 1)
