# Reproduce the rendered-walk checker ray at three frozen Main-tile sites.
extends SceneTree

const TILE := Vector2i(1, -5)
const SITES := [
	{"mesh": "streets_s6x-17_1_-5", "tri": 147, "sample": 6, "label": "main_walk_centroid_1"},
	{"mesh": "streets_s6x-18_1_-5", "tri": 873, "sample": 6, "label": "main_walk_centroid_2"},
	{"mesh": "streets_s5x-17_1_-5", "tri": 1108, "sample": 6, "label": "main_walk_centroid_3"},
	{"mesh": "streets_s6x-20_1_-5", "tri": 6, "sample": 3, "label": "lower_main_microtriangle"},
]

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var at: Vector2 = (Vector2(TILE) + Vector2.ONE * 0.5) * world.TILE
	world.terrain.cam.global_position = Vector3(at.x, world.terrain.height(at.x, at.y), at.y)
	world.terrain.stream(at)
	var was_built: bool = world._built.has(TILE)
	if not was_built:
		world._build_tile(TILE)
	world.update_colliders([world.terrain.cam.global_position])
	var tile: Node3D = world.tiles.get(TILE)
	for frame_no in range(1, 7):
		await physics_frame
		if frame_no < 3:
			continue
		for site in SITES:
			_probe_site(world, tile, site, frame_no)
	quit()

func _probe_site(world: Node3D, tile: Node3D, site: Dictionary, frame_no: int):
	var mesh: MeshInstance3D = tile.get_node_or_null(site.mesh)
	if mesh == null:
		print("KERB_EXACT missing_mesh label=%s mesh=%s" % [site.label, site.mesh])
		return
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var tri: Array[Vector3] = []
	for vi in 3:
		var vertex_id: int = indices[int(site.tri) * 3 + vi] if not indices.is_empty() else int(site.tri) * 3 + vi
		tri.append(mesh.global_transform * vertices[vertex_id])
	var positions: Array = [tri[0], tri[1], tri[2], (tri[0] + tri[1]) * 0.5,
		(tri[1] + tri[2]) * 0.5, (tri[2] + tri[0]) * 0.5,
		(tri[0] + tri[1] + tri[2]) / 3.0]
	var q: Vector3 = positions[int(site.sample)]
	var p := Vector2(q.x, q.z)
	var expected_base: float = world.surface_y(p, false)
	var from := Vector3(p.x, maxf(q.y, expected_base) + 0.35, p.y)
	var to := Vector3(p.x, minf(q.y, expected_base) - 3.0, p.y)
	var exact: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to))
	var owner := str(exact.collider.get_path()) if exact.get("collider") is Node else "none"
	var physical_y: float = exact.position.y if exact else NAN
	var top_visual := _visible_top(world, tile, p)
	var top_query: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(p.x, q.y + 0.5, p.y), Vector3(p.x, q.y - 3.0, p.y)))
	var under_query := PhysicsRayQueryParameters3D.create(
		Vector3(p.x, maxf(q.y, expected_base) + 0.5, p.y),
		Vector3(p.x, minf(q.y, expected_base) - 3.0, p.y))
	var walk_body: StaticBody3D = tile.get_node_or_null("walkable_sidewalk")
	if walk_body:
		under_query.exclude = [walk_body.get_rid()]
	var under_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(under_query)
	print("KERB_EXACT label=%s frame=%d was_built=%s mesh=%s tri=%d sample=%d p=%s q_y=%.7f surface_y=%.7f from=%s to=%s owner=%s hit_y=%.7f gap=%.7f alternate_owner=%s alternate_y=%s top_visible=%s" % [
		site.label, frame_no, world._built.has(TILE), site.mesh, site.tri, site.sample, p,
		q.y, expected_base, from, to, owner, physical_y, q.y - physical_y,
		str(top_query.collider.get_path()) if top_query.get("collider") is Node else "none",
		str(top_query.position.y) if top_query else "none", top_visual])
	if frame_no == 3:
		print("KERB_CLIP_CONTEXT label=%s point=%s road=%s visible_tri=%s collider_face=%s under_walk_owner=%s under_walk_y=%s rendered_minus_under_m=%s tri_planar_area_m2=%.9f tri_edge_lengths_m=%s" % [
			site.label, p, _road_clip_context(world, p), tri,
			_collider_face_match(tile, tri),
			str(under_hit.collider.get_path()) if under_hit.get("collider") is Node else "none",
			str(under_hit.position.y) if under_hit else "none",
			str(q.y - float(under_hit.position.y)) if under_hit else "none",
			absf((Vector2(tri[1].x, tri[1].z) - Vector2(tri[0].x, tri[0].z)).cross(
				Vector2(tri[2].x, tri[2].z) - Vector2(tri[0].x, tri[0].z))) * 0.5,
			[tri[0].distance_to(tri[1]), tri[1].distance_to(tri[2]), tri[2].distance_to(tri[0])]])
	if frame_no == 3:
		for offset in [Vector2(-0.02, 0), Vector2(-0.01, 0), Vector2.ZERO,
				Vector2(0.01, 0), Vector2(0.02, 0), Vector2(0, -0.02), Vector2(0, -0.01),
				Vector2(0, 0.01), Vector2(0, 0.02)]:
			var o: Vector2 = p + offset
			var h: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(o.x, from.y, o.y), Vector3(o.x, to.y, o.y)))
			print("KERB_OFFSET label=%s offset=%s owner=%s hit_y=%s" % [site.label, offset,
				str(h.collider.get_path()) if h.get("collider") is Node else "none",
				str(h.position.y) if h else "none"])

func _visible_top(world: Node3D, tile: Node3D, p: Vector2) -> Dictionary:
	var top := {"y": -INF}
	for child in tile.get_children():
		if not child is MeshInstance3D or child.mesh == null or world.kind_of(str(child.name)) != "streets":
			continue
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var face_count: int = (ids.size() if not ids.is_empty() else verts.size()) / 3
		for ti in face_count:
			var vi0: int = ids[ti * 3] if not ids.is_empty() else ti * 3
			var vi1: int = ids[ti * 3 + 1] if not ids.is_empty() else ti * 3 + 1
			var vi2: int = ids[ti * 3 + 2] if not ids.is_empty() else ti * 3 + 2
			var a: Vector3 = child.global_transform * verts[vi0]
			var b: Vector3 = child.global_transform * verts[vi1]
			var c: Vector3 = child.global_transform * verts[vi2]
			var av := Vector2(a.x, a.z)
			var bv := Vector2(b.x, b.z)
			var cv := Vector2(c.x, c.z)
			var area: float = (bv - av).cross(cv - av)
			if absf(area) < 1e-8:
				continue
			var wb: float = (p - av).cross(cv - av) / area
			var wc: float = (bv - av).cross(p - av) / area
			if wb < -1e-6 or wc < -1e-6 or wb + wc > 1.000001:
				continue
			var y: float = a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc
			if y > float(top.y):
				var kind_id: int = roundi(colours[vi0].a * 255.0)
				top = {"mesh": str(child.name), "tri": ti, "kind": world.STREET_KINDS[kind_id],
					"y": y, "vertices": [a, b, c]}
	return top

func _road_clip_context(world: Node3D, p: Vector2) -> Dictionary:
	var nearest := []
	var seen := {}
	var cell: Vector2i = world._gcell(p)
	for x in range(cell.x - 1, cell.x + 2):
		for z in range(cell.y - 1, cell.y + 2):
			for i: int in world._cw_indices(Vector2i(x, z)):
				if seen.has(i):
					continue
				seen[i] = true
				var o := i * 5
				var a := Vector2(world._cw_tab[o], world._cw_tab[o + 1])
				var b := Vector2(world._cw_tab[o + 2], world._cw_tab[o + 3])
				var r: float = world._cw_tab[o + 4]
				var distance: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				nearest.append({"index": i, "a": a, "b": b, "radius": r,
					"kind": world._cw_kinds[world._cw_ki[i]], "distance": distance,
					"inside_capsule": distance < r, "margin": distance - r})
	nearest.sort_custom(func(a, b): return a.distance < b.distance)
	var clips: Array = world._walk_clips_for(Rect2(p - Vector2.ONE * 0.02, Vector2.ONE * 0.04))
	var inside := 0
	for poly in clips:
		inside += int(Geometry2D.is_point_in_polygon(p, poly))
	var shared := []
	var seen_polys := {}
	for x in range(cell.x - 1, cell.x + 2):
		for z in range(cell.y - 1, cell.y + 2):
			for index: int in world._walk_road_indices(Vector2i(x, z)):
				if seen_polys.has(index):
					continue
				seen_polys[index] = true
				var poly: PackedVector2Array = world._walk_road_poly(index)
				var edge_distance := INF
				for k in poly.size():
					edge_distance = minf(edge_distance,
						p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()])))
				if edge_distance < 0.5:
					shared.append({"id": index, "inside": Geometry2D.is_point_in_polygon(p, poly),
						"edge_distance": edge_distance, "vertices": Array(poly)})
	shared.sort_custom(func(a, b): return a.edge_distance < b.edge_distance)
	var source_outline := []
	for pass_rec in world._passes:
		if pass_rec[0] != "main_st":
			continue
		for li in pass_rec[1].size():
			var line: PackedVector2Array = pass_rec[1][li]
			for si in line.size() - 1:
				var a: Vector2 = line[si]
				var b: Vector2 = line[si + 1]
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 9.0:
					var hw: float = pass_rec[2][li] * 0.5
					var ja: Array = world._join(line, si, hw)
					var jb: Array = world._join(line, si + 1, hw)
					source_outline.append({"pass_line": li, "segment": si, "a": a, "b": b,
						"four_outline_vertices": PackedVector2Array([ja[2], jb[0], jb[1], ja[3]])})
	return {"packed": world._packed, "on_street": world._on_street(p),
		"nearest": nearest.slice(0, 10), "clip_polygons_at_point": clips.size(),
		"clip_polygons_containing_point": inside,
		"shared_polygons_within_0p5m": shared.slice(0, 5),
		"source_outline": source_outline.slice(0, 5)}

func _collider_face_match(tile: Node3D, tri: Array[Vector3]) -> Dictionary:
	var body: StaticBody3D = tile.get_node_or_null("walkable_sidewalk")
	if body == null:
		return {"body": "missing"}
	var shape_node: CollisionShape3D = body.get_child(0)
	if shape_node == null or not shape_node.shape is ConcavePolygonShape3D:
		return {"shape": "missing"}
	var faces: PackedVector3Array = shape_node.shape.get_faces()
	var wanted := [_vertex_key(tri[0]), _vertex_key(tri[1]), _vertex_key(tri[2])]
	wanted.sort()
	var all_vertices := {}
	var exact := false
	for i in range(0, faces.size() - 2, 3):
		var keys := []
		for j in 3:
			var k: String = _vertex_key(body.global_transform * faces[i + j])
			keys.append(k)
			if k in wanted:
				all_vertices[k] = true
		keys.sort()
		if keys == wanted:
			exact = true
	return {"body": str(body.get_path()), "layer": body.collision_layer,
		"faces": faces.size() / 3, "visual_vertices_in_shape": all_vertices.size(),
		"exact_top_triangle_in_shape": exact}

func _vertex_key(v: Vector3) -> String:
	return "%d:%d:%d" % [roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0)]
