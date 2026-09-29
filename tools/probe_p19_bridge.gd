# Read-only rendered/physical S Main white-arch bridge cross-section.
extends SceneTree

const ROAD := [
	Vector2(-14.26,-60.96), Vector2(-15.98,-58.68), Vector2(-17.70,-56.40),
	Vector2(-19.33,-54.07), Vector2(-20.97,-51.73), Vector2(-22.60,-49.40),
	Vector2(-24.20,-47.13), Vector2(-25.80,-44.87), Vector2(-27.40,-42.60),
	Vector2(-29.02,-40.31), Vector2(-30.63,-38.02), Vector2(-32.25,-35.72),
]

func _height_at(mesh: MeshInstance3D, p: Vector2) -> float:
	var box: AABB = mesh.global_transform*mesh.mesh.get_aabb()
	if p.x < box.position.x-0.01 or p.x > box.end.x+0.01 or p.y < box.position.z-0.01 or p.y > box.end.z+0.01:
		return -INF
	var highest := -INF
	for surface in mesh.mesh.get_surface_count():
		var faces: PackedVector3Array = mesh.mesh.get_faces() if mesh.mesh.get_surface_count() == 1 else PackedVector3Array()
		if faces.is_empty():
			var arr: Array = mesh.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				faces = verts
			else:
				for index in indices: faces.append(verts[index])
		for i in range(0,faces.size()-2,3):
			var a: Vector3 = mesh.global_transform*faces[i]
			var b: Vector3 = mesh.global_transform*faces[i+1]
			var c: Vector3 = mesh.global_transform*faces[i+2]
			var aa := Vector2(a.x,a.z)
			var bb := Vector2(b.x,b.z)
			var cc := Vector2(c.x,c.z)
			var area := (bb-aa).cross(cc-aa)
			if absf(area) < 1e-7: continue
			var wb := (p-aa).cross(cc-aa)/area
			var wc := (bb-aa).cross(p-aa)/area
			if wb < -1e-5 or wc < -1e-5 or wb+wc > 1.00001: continue
			highest = maxf(highest,a.y*(1.0-wb-wc)+b.y*wb+c.y*wc)
	return highest

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var center := Vector2(-23.1,-48.6)
	world.terrain.cam.global_position = Vector3(center.x,world.ground_y(center)+3.0,center.y)
	world.terrain.stream(center)
	world.stream([center],-1.0)
	world.update_colliders([world.terrain.cam.global_position])
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var meshes := []
	for m: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
		if m.mesh and (m.name.begins_with("streets_") or m.name == "road_deck"):
			meshes.append(m)
	var rows := []
	for p in ROAD:
		var rendered := []
		for m: MeshInstance3D in meshes:
			var y := _height_at(m,p)
			if is_finite(y): rendered.append({"name":str(m.get_path()),"y":y})
		rendered.sort_custom(func(a,b): return a.y > b.y)
		var expected: float = world.surface_y(p)+float(world.Y.roads)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,expected+12,p.y),Vector3(p.x,expected-12,p.y))
		ray.collision_mask = 1
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(ray)
		rows.append({"xz":[p.x,p.y],"surface_y":expected,"ground_y":world.ground_y(p),
			"rendered":rendered,"first_y":hit.position.y if hit else null,
			"first_owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
	var report := {"rows":rows,"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(report,"\t"))
	print("P19_BRIDGE rows=%d builder=%s" % [rows.size(),report.builder_sha256])
	quit(0)
