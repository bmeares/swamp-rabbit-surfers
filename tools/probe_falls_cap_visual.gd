# Exact visible-triangle owner in Fable #116 Mac sidewalk-cap camera.
extends SceneTree

func _ray_triangle(origin: Vector3, dir: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var p := dir.cross(e2)
	var det := e1.dot(p)
	if absf(det) < 0.000001:
		return INF
	var inv := 1.0 / det
	var t := origin - a
	var u := t.dot(p) * inv
	if u < 0.0 or u > 1.0:
		return INF
	var q := t.cross(e1)
	var v := dir.dot(q) * inv
	if v < 0.0 or u + v > 1.0:
		return INF
	var distance := e2.dot(q) * inv
	return distance if distance > 0.01 else INF

func _initialize():
	var oblique := "--oblique" in OS.get_cmdline_user_args()
	var mode := "park42" if "--park42" in OS.get_cmdline_user_args() else "falls"
	var narrow := "--core21b-narrow" in OS.get_cmdline_user_args()
	var shards := "--core21b-shards" in OS.get_cmdline_user_args()
	var behind := "--core21b-behind" in OS.get_cmdline_user_args()
	var core22 := "--core22" in OS.get_cmdline_user_args()
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var eye_xz := Vector2(75, 80) if oblique else Vector2(73, 78)
	var look_xz := Vector2(61, 68) if oblique else Vector2(66, 74)
	var eye_height := 5.0 if oblique else 2.0
	var fov := 60.0 if oblique else 50.0
	var eye: Vector3 = world.ground_y(eye_xz) * Vector3.UP + Vector3(eye_xz.x, eye_height, eye_xz.y)
	var target: Vector3 = world.ground_y(look_xz) * Vector3.UP + Vector3(look_xz.x, 0.4, look_xz.y)
	world.stream([eye_xz], -1)
	world.terrain.stream(eye_xz)
	world.terrain.cam.global_position = eye
	world.update_colliders([eye])
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	for frame in 5:
		await physics_frame
	var forward: Vector3 = (target - eye).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	var scale := tan(deg_to_rad(fov) * 0.5) / 360.0
	var meshes: Array = world.find_children("*", "MeshInstance3D", true, false)
	if mode == "park42":
		world.stream([eye_xz, look_xz], -1)
		meshes = world.find_children("*", "MeshInstance3D", true, false)
		print("PARK42_MESH_COUNT meshes=%d built_tiles=%d pending=%d deferred_tiles=%d" % [
			meshes.size(), world._built.size(), world.stream_pending(), world._later.size()])
		for node in meshes:
			var m: MeshInstance3D = node
			if m.mesh == null:
				continue
			var box: AABB = m.mesh.get_aabb()
			var center: Vector3 = m.global_transform * box.get_center()
			if Vector2(center.x, center.z).distance_to(eye_xz) < 120.0 or ("roads" in str(m.get_path()) or "trail" in str(m.get_path())) and Vector2(center.x, center.z).distance_to(eye_xz) < 400.0:
				print("PARK42_NEAR_MESH path=%s center=%s box=%s faces=%d" % [
					m.get_path(), center, box, m.mesh.get_faces().size()])
			if m.name == "trail_s-22x-16_-6_-4":
				var worst: Array = []
				for v in m.mesh.get_faces():
					var wv: Vector3 = m.global_transform * v
					var q := Vector2(wv.x, wv.z)
					var terrain_y: float = world.terrain.height(q.x, q.y)
					var delta: float = wv.y - terrain_y
					worst.append([delta, wv, terrain_y, world.surface_y(q, true)])
				worst.sort_custom(func(a, b): return a[0] > b[0])
				print("PARK42_TRAIL_VERTEX_WORST %s" % [worst.slice(0, 12)])
	var pixels := [Vector2(600,480),Vector2(700,410)] if oblique else [
		Vector2(145,315),Vector2(468,220),Vector2(560,390)]
	for path_xz in [Vector2(65.563984,73.976398),Vector2(64.75975,72.14522),
		Vector2(62.5,67.0),Vector2(60.37019,63.61416),Vector2(58.6,60.8)]:
		var path_at := Vector3(path_xz.x,world.surface_y(path_xz)+0.055,path_xz.y)
		var relative := path_at-eye
		var depth := relative.dot(forward)
		if depth <= 0.0:
			continue
		var pixel := Vector2(640.0+relative.dot(right)/(depth*scale),
			360.0-relative.dot(up)/(depth*scale))
		print("PATH_SCREEN oblique=%s xz=%s world_y=%.5f pixel=%s depth=%.3f" % [
			oblique,path_xz,path_at.y,pixel,depth])
		if pixel.x >= 0.0 and pixel.x < 1280.0 and pixel.y >= 0.0 and pixel.y < 720.0:
			pixels.append(pixel)
	for pixel in pixels:
		var dir: Vector3 = (forward + right * ((pixel.x + 0.5 - 640.0) * scale)
			+ up * ((360.0 - pixel.y - 0.5) * scale)).normalized()
		var visible: Array = []
		for node in meshes:
			var m: MeshInstance3D = node
			if m.mesh == null or not m.is_visible_in_tree():
				continue
			var inverse := m.global_transform.affine_inverse()
			var local_eye: Vector3 = inverse * eye
			var local_dir: Vector3 = inverse.basis * dir
			if not m.mesh.get_aabb().intersects_ray(local_eye, local_dir):
				continue
			var faces: PackedVector3Array = m.mesh.get_faces()
			var best := INF
			var best_vertices := PackedVector3Array()
			for i in range(0, faces.size() - 2, 3):
				var distance := _ray_triangle(local_eye, local_dir,
					faces[i], faces[i + 1], faces[i + 2])
				if distance < best:
					best = distance
					best_vertices = PackedVector3Array([m.global_transform * faces[i],
						m.global_transform * faces[i + 1], m.global_transform * faces[i + 2]])
			if is_finite(best):
				var vertices := []
				for v in best_vertices:
					var local: Vector3 = world.falls.affine_inverse() * v
					var edge: Vector3 = world.falls * Vector3(local.x, 0.0, 40.0)
					vertices.append({"world": v, "local": local,
						"dem_y": world.terrain.height(v.x, v.z),
						"core_edge_y": world.falls_y(Vector2(edge.x, edge.z))})
				visible.append({"distance_m": best, "world": eye + dir * best,
					"path": str(m.get_path()), "material": str(m.material_override),
					"albedo": m.material_override.albedo_color if m.material_override is StandardMaterial3D else null,
					"triangle": vertices})
		visible.sort_custom(func(a, b): return a.distance_m < b.distance_m)
		var collision := root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(eye, eye + dir * 500.0))
		print("SCREEN_MESH mode=%s pixel=%s eye=%s target=%s dir=%s visible=%s collider=%s collider_at=%s" % [
			mode, pixel, eye, target, dir, visible.slice(0, 8),
			str(collision.collider.get_path()) if collision.get("collider") is Node else "none",
			str(collision.get("position", "none"))])
		if behind and not collision.is_empty():
			var query := PhysicsRayQueryParameters3D.create(eye, eye + dir * 500.0)
			query.exclude = [collision.rid]
			var back_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
			print("SCREEN_BEHIND pixel=%s first=%s back=%s back_at=%s" % [
				pixel, str(collision.collider.get_path()) if collision.get("collider") is Node else "none",
				str(back_hit.collider.get_path()) if back_hit.get("collider") is Node else "none",
				str(back_hit.get("position", "none"))])
	if mode == "falls":
		var contacts := [Vector2(20, 45), Vector2(25, 50), Vector2(18, 53), Vector2(18, 56)] if core22 else ([Vector2(26.9756, 57.5573)] if narrow or shards or behind else [Vector2(20, 45),
			Vector2(25, 50), Vector2(18, 53), Vector2(18, 56),
			Vector2(26.9756, 57.5573), Vector2(32.476, 58.5966)])
		for p in contacts:
			var hit := root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, 20, p.y), Vector3(p.x, -30, p.y)))
			print("TOP_CONTACT at=%s dem_y=%.6f falls_y=%.6f collider=%s collider_at=%s" % [
				p, world.terrain.height(p.x, p.y), world.falls_y(p),
				str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
				str(hit.get("position", "none"))])
	quit()
