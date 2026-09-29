# Read-only ownership probe for the frozen Main-tile rendered walkable residuals.
extends SceneTree

const TILE := Vector2i(1, -5)
const WANTED := {"streets_s4x-19_1_-5": [1118, 1119],
	"streets_s4x-20_1_-5": [1214, 1215],
	"streets_s5x-17_1_-5": [467, 629]}

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var at: Vector2 = (Vector2(TILE) + Vector2.ONE * 0.5) * world.TILE
	world.terrain.cam.global_position = Vector3(at.x, world.terrain.height(at.x, at.y), at.y)
	world.terrain.stream(at)
	world._build_tile(TILE)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 4:
		await physics_frame
	var tile: Node3D = world.tiles.get(TILE)
	for node in tile.get_children():
		if not node is MeshInstance3D or not WANTED.has(str(node.name)):
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		for tri_no in WANTED[str(node.name)]:
			var tri: Array[Vector3] = []
			for vi in 3:
				var vertex_id: int = indices[tri_no * 3 + vi] if not indices.is_empty() else tri_no * 3 + vi
				tri.append(node.global_transform * vertices[vertex_id])
			var edge_lengths := [tri[0].distance_to(tri[1]), tri[1].distance_to(tri[2]), tri[2].distance_to(tri[0])]
			var samples := []
			var positions: Array = [tri[0], tri[1], tri[2], (tri[0] + tri[1]) * 0.5,
				(tri[1] + tri[2]) * 0.5, (tri[2] + tri[0]) * 0.5,
				(tri[0] + tri[1] + tri[2]) / 3.0]
			for role in positions.size():
				var q: Vector3 = positions[role]
				var p := Vector2(q.x, q.z)
				var grid: Vector2 = (p - world.terrain.origin) / world.terrain.px
				var cell := Vector2i(floori(grid.x), floori(grid.y))
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(p.x, q.y + 3.0, p.y), Vector3(p.x, q.y - 3.0, p.y)))
				samples.append({"role": role, "point": q, "grid_cell": cell,
					"grid_fraction": grid - Vector2(cell), "surface_y": world.surface_y(p),
					"physical_y": hit.position.y if hit else null,
					"raw_residual_m": q.y - float(hit.position.y) if hit else null})
			print("JANK_TRI_OWNER name=%s tri=%d vertices=%s edges_m=%s vertex_samples=%s" % [node.name, tri_no, tri, edge_lengths, samples])
	quit()
