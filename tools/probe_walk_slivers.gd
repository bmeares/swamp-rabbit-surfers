# Two Fable 0046 road-clip sidewalk slivers. Run only on a frozen builder/terrain.
extends SceneTree

const TILE := Vector2i(1, -5)
const SITES := [
	{"id": "streets_s6x-19_1_-5_1632_4", "p": Vector2(387.169006347656, -1082.56640625)},
	{"id": "streets_s6x-19_1_-5_1669_5", "p": Vector2(395.676208496094, -1106.65966796875)},
]

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var focus: Vector2 = (Vector2(TILE) + Vector2.ONE * 0.5) * float(world.TILE)
	world.terrain.cam.global_position = Vector3(focus.x, world.terrain.height(focus.x, focus.y), focus.y)
	world.terrain.stream(focus)
	if not world._built.has(TILE):
		world._build_tile(TILE)
	world.update_colliders([world.terrain.cam.global_position])
	for i in 4:
		await physics_frame
	var tile: Node3D = world.tiles.get(TILE)
	for site in SITES:
		var p: Vector2 = site.p
		var candidates := []
		for mesh in tile.get_children():
			if not mesh is MeshInstance3D or mesh.mesh == null or world.kind_of(str(mesh.name)) != "streets":
				continue
			var arrays: Array = mesh.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var face_count: int = (indices.size() if not indices.is_empty() else vertices.size()) / 3
			for tri_no in face_count:
				var ids := []
				var tri := []
				for vi in 3:
					var index: int = indices[tri_no * 3 + vi] if not indices.is_empty() else tri_no * 3 + vi
					ids.append(index)
					tri.append(mesh.global_transform * vertices[index])
				var kind_id: int = roundi(colors[ids[0]].a * 255.0) if not colors.is_empty() else -1
				if kind_id < 0 or kind_id >= world.STREET_KINDS.size() or world.STREET_KINDS[kind_id] != "sidewalk":
					continue
				var edge_dist := INF
				for edge in 3:
					var a: Vector3 = tri[edge]
					var b: Vector3 = tri[(edge + 1) % 3]
					edge_dist = minf(edge_dist, p.distance_to((Vector2(a.x, a.z) + Vector2(b.x, b.z)) * 0.5))
				if edge_dist > 0.02:
					continue
				var a2 := Vector2(tri[0].x, tri[0].z)
				var b2 := Vector2(tri[1].x, tri[1].z)
				var c2 := Vector2(tri[2].x, tri[2].z)
				var lengths := [a2.distance_to(b2), b2.distance_to(c2), c2.distance_to(a2)]
				var area: float = absf((b2 - a2).cross(c2 - a2)) * 0.5
				var max_length: float = maxf(maxf(lengths[0], lengths[1]), lengths[2])
				candidates.append({"mesh": str(mesh.name), "triangle": tri_no,
					"vertices": tri, "area_m2": area, "edge_lengths_xz_m": lengths,
					"minimum_altitude_m": 2.0 * area / max_length if max_length > 0.0 else 0.0,
					"edge_midpoint_distance_m": edge_dist})
		candidates.sort_custom(func(a, b): return a.edge_midpoint_distance_m < b.edge_midpoint_distance_m)
		if candidates.size() > 8:
			candidates.resize(8)
		var y: float = float(candidates[0].vertices[0].y) if not candidates.is_empty() else world.terrain.height(p.x, p.y)
		var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 0.5, p.y), Vector3(p.x, y - 3.0, p.y))
		var physical: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		var walk_body: StaticBody3D = tile.get_node_or_null("walkable_sidewalk")
		if walk_body:
			query.exclude = [walk_body.get_rid()]
		var below: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		print("WALK_SLIVER %s" % JSON.stringify({"id": site.id, "x": p.x, "z": p.y,
			"candidates": candidates,
			"first_owner": str(physical.collider.get_path()) if physical.get("collider") is Node else "none",
			"first_y": physical.position.y if physical else null,
			"under_walk_owner": str(below.collider.get_path()) if below.get("collider") is Node else "none",
			"under_walk_y": below.position.y if below else null}))
	quit()
