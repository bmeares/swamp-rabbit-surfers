# Measure a real streamed downtown street mesh and the cost/contact of an
# optional collider made from precisely those rendered triangles.
extends SceneTree

const POINT := Vector2(425.236480712891, -1206.72387695312)

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.stream([POINT], -1)
	world.terrain.stream(POINT)
	world.terrain.cam.global_position = Vector3(POINT.x, 20.0, POINT.y)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	for frame in 5:
		await physics_frame
	var t: Node3D = world.terrain
	var u: float = clampf((POINT.x - t.origin.x) / t.px, 0.0, t.img.get_width() - 1.001)
	var v: float = clampf((POINT.y - t.origin.y) / t.px, 0.0, t.img.get_height() - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var nw: float = t.img.get_pixel(i, j).r
	var ne: float = t.img.get_pixel(i + 1, j).r
	var sw: float = t.img.get_pixel(i, j + 1).r
	var se: float = t.img.get_pixel(i + 1, j + 1).r
	var bilinear: float = lerpf(lerpf(nw, ne, fu), lerpf(sw, se, fu), fv)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(POINT.x, 50.0, POINT.y), Vector3(POINT.x, -50.0, POINT.y)))
	print("MAIN_SOURCE at=%s grid=(%d,%d) fractions=(%.9f,%.9f) four=(%.9f,%.9f,%.9f,%.9f) old_bilinear=%.9f current_triangle=%.9f surface=%.9f ground=%.9f lift=%.9f physical=%.9f collider=%s" % [
		POINT, i, j, fu, fv, nw, ne, sw, se, bilinear, t.height(POINT.x, POINT.y),
		world.surface_y(POINT), world.ground_y(POINT), world.lift_at(POINT),
		float(hit.position.y) if hit else NAN, str(hit.collider.get_path()) if hit.get("collider") is Node else "none"])
	var candidates := []
	var nearby := []
	for node in world.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		if mesh.mesh == null:
			continue
		var centre: Vector3 = mesh.global_transform * mesh.mesh.get_aabb().get_center()
		if Vector2(centre.x, centre.z).distance_to(POINT) < 100.0:
			nearby.append({"path": str(mesh.get_path()), "faces": mesh.mesh.get_faces().size() / 3,
				"visible": mesh.is_visible_in_tree(), "centre": centre})
		if not mesh.is_visible_in_tree():
			continue
		if not ("street" in mesh.name or "road" in mesh.name or "main" in mesh.name or "walk" in mesh.name or "sidewalk" in mesh.name):
			continue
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
			var wb: float = (POINT - aa).cross(cc - aa) / area
			var wc: float = (bb - aa).cross(POINT - aa) / area
			if wb < -0.00001 or wc < -0.00001 or wb + wc > 1.00001:
				continue
			var y := a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc
			candidates.append({"mesh": str(mesh.get_path()), "y": y, "vertices": [a, b, c],
				"weights": [1.0 - wb - wc, wb, wc]})
	candidates.sort_custom(func(a, b): return a.y > b.y)
	print("MAIN_NEARBY count=%d list=%s" % [nearby.size(), nearby.slice(0, 100)])
	var street_nodes: Array[MeshInstance3D] = []
	var street_triangles := 0
	for node in world.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		if str(m.get_path()).contains("/tile_1_-5/") and m.name.begins_with("streets") and m.mesh:
			street_nodes.append(m)
			street_triangles += m.mesh.get_faces().size()/3
	var tile_started := Time.get_ticks_usec()
	var tile_faces := 0
	var tile_shapes: Array = []
	for m in street_nodes:
		var shape := m.mesh.create_trimesh_shape()
		tile_shapes.append(shape)
		tile_faces += shape.get_faces().size()/3
	var tile_created := Time.get_ticks_usec()
	print("ROAD_TILE_BENCH tile=(1,-5) street_meshes=%d render_triangles=%d collision_triangles=%d shape_build_us=%d face_payload_bytes=%d" % [
		street_nodes.size(),street_triangles,tile_faces,tile_created-tile_started,tile_faces*36])
	var walk_bodies := world.find_children("walkable_sidewalk", "StaticBody3D", true, false)
	var walk_shapes := 0
	var walk_faces := 0
	for body in walk_bodies:
		for child in body.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				walk_shapes += 1
				walk_faces += child.shape.get_faces().size()/3
	print("WALK_COLLIDER_BENCH bodies=%d shapes=%d faces=%d payload_bytes=%d" % [walk_bodies.size(),walk_shapes,walk_faces,walk_faces*36])
	for q in [Vector2(284.96518,-1214.96509),Vector2(433.83325,-1203.99414),POINT]:
		var wh: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(q.x,50.0,q.y),Vector3(q.x,-50.0,q.y)))
		print("WALK_CONTACT at=%s terrain=%.6f physical=%.6f owner=%s" % [q,t.height(q.x,q.y),float(wh.position.y) if wh else NAN,
			str(wh.collider.get_path()) if wh.get("collider") is Node else "none"])
	print("MAIN_RENDERED_TRIANGLES count=%d list=%s" % [candidates.size(), candidates.slice(0, 12)])
	var residual := INF
	if not candidates.is_empty() and hit:
		residual = absf(float(candidates[0].y) - float(hit.position.y) - float(world.lift_at(POINT)))
		var verts: Array = candidates[0].vertices
		var positions: Array = [Vector3(POINT.x, float(candidates[0].y), POINT.y),
			(verts[0] + verts[1] + verts[2]) / 3.0,
			(verts[0] + verts[1]) / 2.0, (verts[1] + verts[2]) / 2.0,
			(verts[2] + verts[0]) / 2.0]
		for n in positions.size():
			var q3: Vector3 = positions[n]
			var q := Vector2(q3.x, q3.z)
			var surface: float = world.surface_y(q)
			var lift: float = world.lift_at(q)
			var phit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x, 50.0, q.y), Vector3(q.x, -50.0, q.y)))
			print("MAIN_TRI_SAMPLE role=%s at=%s rendered_y=%.9f surface_y=%.9f lift_y=%.9f residual_m=%.9f physical_y=%s" % [
				["frozen", "centroid", "edge_ab", "edge_bc", "edge_ca"][n], q, q3.y, surface, lift,
				q3.y - surface - lift, str(phit.position.y) if phit else "none"])
		print("MAIN_TRI_EDGES_M %s" % [[verts[0].distance_to(verts[1]),
			verts[1].distance_to(verts[2]), verts[2].distance_to(verts[0])]])
	print("MAIN_VISIBLE_CONTACT residual_after_intentional_lift_m=%s threshold_m=0.05 %s" % [
		str(residual), "PASS" if residual <= 0.05 else "FAIL"])
	if not candidates.is_empty():
		var chosen: MeshInstance3D = null
		for node in world.find_children("*", "MeshInstance3D", true, false):
			if str(node.get_path()) == str(candidates[0].mesh):
				chosen = node
				break
		if chosen:
			var face_count: int = chosen.mesh.get_faces().size() / 3
			var before_bytes := OS.get_static_memory_usage()
			var started := Time.get_ticks_usec()
			var shape := chosen.mesh.create_trimesh_shape()
			var created := Time.get_ticks_usec()
			var shape_bytes := OS.get_static_memory_usage()
			var body := StaticBody3D.new()
			body.name = "road_mesh_collision_benchmark"
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			world.add_child(body)
			body.global_transform = chosen.global_transform
			for frame in 3:
				await physics_frame
			var active := Time.get_ticks_usec()
			var hit_road: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(POINT.x,50.0,POINT.y),Vector3(POINT.x,-50.0,POINT.y)))
			print("ROAD_COLLIDER_BENCH mesh=%s triangles=%d shape_faces=%d shape_us=%d activate_us=%d static_mem_before=%d static_mem_shape=%d face_payload_bytes=%d ray_owner=%s ray_y=%.9f rendered_y=%.9f delta_m=%.9f" % [
				chosen.name,face_count,shape.get_faces().size()/3,created-started,active-created,
				before_bytes,shape_bytes,shape.get_faces().size()*12,
				str(hit_road.collider.get_path()) if hit_road.get("collider") is Node else "none",
				float(hit_road.position.y) if hit_road else NAN,
				float(candidates[0].y),
				float(hit_road.position.y)-float(candidates[0].y) if hit_road else NAN])
	quit(1 if "--assert-visible" in OS.get_cmdline_user_args() and residual > 0.05 else 0)
