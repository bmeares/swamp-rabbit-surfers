# Visible trail-ribbon joins at both ends of the authored bridge 8 approach.
extends SceneTree

func _top(mesh: MeshInstance3D, p: Vector2) -> float:
	var best := -INF
	var f: PackedVector3Array = mesh.mesh.get_faces()
	for k in range(0, f.size() - 2, 3):
		var a: Vector3 = mesh.global_transform * f[k]
		var b: Vector3 = mesh.global_transform * f[k + 1]
		var c: Vector3 = mesh.global_transform * f[k + 2]
		var aa := Vector2(a.x, a.z)
		var bb := Vector2(b.x, b.z)
		var cc := Vector2(c.x, c.z)
		var area: float = (bb - aa).cross(cc - aa)
		if absf(area) < 1e-8:
			continue
		var wb: float = (p - aa).cross(cc - aa) / area
		var wc: float = (bb - aa).cross(p - aa) / area
		if wb >= -0.00001 and wc >= -0.00001 and wb + wc <= 1.00001:
			best = maxf(best, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return best

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var b: Array = world.trail_bridges[8]
	var centre: Vector2 = b[4]
	world.terrain.cam.global_position = Vector3(centre.x, 8.0, centre.y)
	world.stream([centre], -1)
	world.terrain.stream(centre)
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	world.stream([centre], -1)
	var meshes: Array = world.find_children("*", "MeshInstance3D", true, false)
	var trail_meshes := meshes.filter(func(m): return "trail" in m.name)
	print("BRIDGE8_RIBBON_STREAM tiles=%d pending=%d meshes=%d trail_meshes=%s" % [
		world._built.size(), world.stream_pending(), meshes.size(), trail_meshes.map(func(m): return m.name)])
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	var cq := PhysicsShapeQueryParameters3D.new()
	cq.shape = capsule
	for local_x in [-36.0, -30.0, -28.05, -28.0, -27.95, -26.0, -24.5, -24.05, -24.0, -23.95, -23.5,
		-15.05, -15.0, -14.95, 14.95, 15.0, 15.05, 23.5, 23.95, 24.0, 24.05, 24.5, 26.0, 27.95, 28.0, 28.05, 30.0, 36.0]:
		for local_z in [0.0, 1.4]:
			var q3: Vector3 = b[0] * Vector3(local_x, 0.0, local_z)
			var p := Vector2(q3.x, q3.z)
			var top := []
			for node in meshes:
				var mesh: MeshInstance3D = node
				if mesh.mesh == null or not mesh.is_visible_in_tree() or not ("trail" in mesh.name or "bridge8_supported" in mesh.name):
					continue
				var y := _top(mesh, p)
				if is_finite(y):
					top.append({"name": mesh.name, "y": y})
			top.sort_custom(func(a, b): return a.y > b.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, 20.0, p.y), Vector3(p.x, -20.0, p.y)))
			var top_y: float = float(top[0].y) if not top.is_empty() else NAN
			cq.transform = Transform3D(Basis(), Vector3(p.x, top_y + 0.87, p.y))
			var overlaps: Array = root.get_world_3d().direct_space_state.intersect_shape(cq, 32) if is_finite(top_y) else []
			var supported := overlaps.any(func(item): return item.get("collider") is StaticBody3D or item.get("collider") == world.terrain.t3d)
			print("BRIDGE8_RIBBON local=(%.2f,%.2f) terrain=%.6f ground_y=%.6f top=%s physical_y=%s visible_gap_m=%s capsule_supported=%s collider=%s" % [
				local_x, local_z, world.terrain.height(p.x, p.y), world.ground_y(p), top.slice(0, 6),
				str(hit.position.y) if hit else "none",
				str(top_y - float(hit.position.y)) if is_finite(top_y) and hit else "none", str(supported),
				str(hit.collider.get_path()) if hit.get("collider") is Node else "none"])
	quit()
