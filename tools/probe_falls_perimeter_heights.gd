# Read-only diagnostic for the Falls core/perimeter visual and collision seam.
extends SceneTree

func _mesh_y(mesh: MeshInstance3D, p: Vector2) -> float:
	var best := -INF
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for i in range(0, faces.size() - 2, 3):
		var a: Vector3 = mesh.global_transform * faces[i]
		var b: Vector3 = mesh.global_transform * faces[i + 1]
		var c: Vector3 = mesh.global_transform * faces[i + 2]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var c2 := Vector2(c.x, c.z)
		var area := (b2 - a2).cross(c2 - a2)
		if absf(area) < 1e-8:
			continue
		var wb := (p - a2).cross(c2 - a2) / area
		var wc := (b2 - a2).cross(p - a2) / area
		if wb < -1e-5 or wc < -1e-5 or wb + wc > 1.00001:
			continue
		best = maxf(best, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return best if is_finite(best) else NAN

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if output.is_empty():
		push_error("FALLS_PERIMETER_PROBE requires --out=PATH")
		quit(2)
		return
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.terrain.cam.global_position = Vector3(0.0, world.terrain.height(0.0, 95.0) + 2.0, 95.0)
	world.terrain.stream(Vector2(0.0, 95.0))
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 8: await physics_frame
	var core: MeshInstance3D = world.landmarks.falls_park.find_child("falls_park_terrain", true, false)
	var bank: MeshInstance3D = world.find_child("planted_bank_perimeter", true, false)
	if core == null or bank == null:
		push_error("FALLS_PERIMETER_PROBE core or bank mesh unavailable")
		quit(1)
		return
	var rows := []
	for local in [Vector2(50.0, -40.0), Vector2(51.0, -40.0), Vector2(52.0, -40.0),
		Vector2(52.0, -39.99), Vector2(52.0, -39.95), Vector2(52.0, -40.01),
		Vector2(53.0, -40.0), Vector2(54.0, -40.0), Vector2(-62.0, -34.0),
		Vector2(-62.0, -40.0), Vector2(-62.0, 40.0),
		Vector2(62.0, -40.0), Vector2(62.0, 40.0)]:
		var p3: Vector3 = world.falls * Vector3(local.x, 0.0, local.y)
		var p := Vector2(p3.x, p3.z)
		var core_y := _mesh_y(core, p)
		var bank_y := _mesh_y(bank, p)
		var top_y: float = world.terrain.height(p.x, p.y)
		if is_finite(core_y): top_y = maxf(top_y, core_y)
		if is_finite(bank_y): top_y = maxf(top_y, bank_y)
		var from := Vector3(p.x, top_y + 3.0, p.y)
		var ray: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0))
		rows.append({"local_xz": [local.x, local.y], "world_xz": [p.x, p.y],
			"core_mesh_y": core_y if is_finite(core_y) else null,
			"bank_mesh_y": bank_y if is_finite(bank_y) else null,
			"falls_grid_y": world.falls_y(p),
			"terrain_y": world.terrain.height(p.x, p.y),
			"ray_y": ray.position.y if ray else null,
			"ray_owner": str(ray.collider.get_path()) if ray and ray.collider is Node else ""})
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema": 1, "rows": rows}, "\t") + "\n")
	file.close()
	print("FALLS_PERIMETER_PROBE rows=", rows.size(), " report=", output)
	quit(0)
