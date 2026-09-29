# CPU triangle/physics owner at the final Falls trail terminal grazing view.
extends SceneTree

func _distance(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b-a
	var e2 := c-a
	var p := d.cross(e2)
	var det := e1.dot(p)
	if absf(det) < 0.000001: return INF
	var t := o-a
	var u := t.dot(p)/det
	if u < 0.0 or u > 1.0: return INF
	var q := t.cross(e1)
	var v := d.dot(q)/det
	if v < 0.0 or u+v > 1.0: return INF
	var distance := e2.dot(q)/det
	return distance if distance > 0.01 else INF

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var eye_xz := Vector2(63,64)
	var target_xz := Vector2(57,59)
	var eye := Vector3(eye_xz.x,world.ground_y(eye_xz)+1.8,eye_xz.y)
	var target := Vector3(target_xz.x,world.ground_y(target_xz)+0.05,target_xz.y)
	world.stream([eye_xz],-1)
	world.terrain.stream(eye_xz)
	world.terrain.cam.global_position = eye
	world.update_colliders([eye])
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0: break
	for frame in 5: await physics_frame
	var forward := (target-eye).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var scale := tan(deg_to_rad(55.0)*0.5)/360.0
	var meshes := world.find_children("*","MeshInstance3D",true,false)
	for pixel in [Vector2(390,560),Vector2(400,570),Vector2(414,580),Vector2(420,590),Vector2(450,570),Vector2(350,550)]:
		var dir: Vector3 = (forward + right*((pixel.x+0.5-640.0)*scale)
			+up*((360.0-pixel.y-0.5)*scale)).normalized()
		var visible := []
		for node in meshes:
			var m: MeshInstance3D = node
			if m.mesh == null or not m.is_visible_in_tree(): continue
			var inv := m.global_transform.affine_inverse()
			var local_eye := inv*eye
			var local_dir := inv.basis*dir
			if not m.mesh.get_aabb().intersects_ray(local_eye,local_dir): continue
			var faces := m.mesh.get_faces()
			var best := INF
			var normal_y := NAN
			for i in range(0,faces.size()-2,3):
				var hit := _distance(local_eye,local_dir,faces[i],faces[i+1],faces[i+2])
				if hit < best:
					best = hit
					var a: Vector3 = m.global_transform*faces[i]
					var b: Vector3 = m.global_transform*faces[i+1]
					var c: Vector3 = m.global_transform*faces[i+2]
					normal_y = (b-a).cross(c-a).normalized().y
			if is_finite(best):
				visible.append({"path":str(m.get_path()),"distance_m":best,
					"at":eye+dir*best,"normal_y":normal_y})
		visible.sort_custom(func(a,b):return a.distance_m < b.distance_m)
		var hit := root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(eye,eye+dir*200.0))
		print("FALLS_TERMINAL_PIXEL pixel=%s eye=%s target=%s meshes=%s collider=%s collider_at=%s" % [
			pixel,eye,target,visible.slice(0,5),
			str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
			str(hit.get("position","none"))])
	quit()
