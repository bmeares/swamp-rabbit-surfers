# Read-only raised-walk visual/collider ownership probe at the frozen Main-tile misses.
extends SceneTree

const TILE := Vector2i(1, -5)
const POINTS := [Vector2(340.295837402344, -1041.67431640625),
	Vector2(367.112823486328, -1082.45629882812),
	Vector2(423.324523925781, -1184.67541503906)]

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
	for p in POINTS:
		var visible := []
		for node in tile.get_children():
			if not node is MeshInstance3D or world.kind_of(str(node.name)) != "streets" or node.mesh == null:
				continue
			var body: StaticBody3D = node.get_node_or_null("walkable_sidewalk")
			var shape_faces := {}
			var face_count := 0
			if body and body.get_child_count() > 0:
				var cs: CollisionShape3D = body.get_child(0)
				if cs.shape is ConcavePolygonShape3D:
					var fv: PackedVector3Array = cs.shape.get_faces()
					face_count = fv.size() / 3
					for v in fv:
						shape_faces[_vertex_key(v)] = true
			var arrays: Array = node.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var inds: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var count: int = (inds.size() if not inds.is_empty() else verts.size()) / 3
			for tri_no in count:
				var ids := []
				var q := []
				for vi in 3:
					var id: int = inds[tri_no * 3 + vi] if not inds.is_empty() else tri_no * 3 + vi
					ids.append(id)
					q.append(node.global_transform * verts[id])
				var a := Vector2(q[0].x,q[0].z)
				var b := Vector2(q[1].x,q[1].z)
				var c := Vector2(q[2].x,q[2].z)
				var area: float = (b-a).cross(c-a)
				if absf(area) < 1e-8:
					continue
				var wb: float = (p-a).cross(c-a)/area
				var wc: float = (b-a).cross(p-a)/area
				if wb < -1e-5 or wc < -1e-5 or wb+wc > 1.00001:
					continue
				var kind_id: int = roundi(colors[ids[0]].a * 255.0)
				var kind: String = world.STREET_KINDS[kind_id] if kind_id >= 0 and kind_id < world.STREET_KINDS.size() else "invalid"
				var y: float = q[0].y * (1-wb-wc) + q[1].y * wb + q[2].y * wc
				var in_shape := true
				for vi in 3:
					in_shape = in_shape and shape_faces.has(_vertex_key(verts[ids[vi]]))
				visible.append({"node": str(node.get_path()), "tri": tri_no, "kind": kind,
					"alpha": colors[ids[0]].a, "y": y, "vertices": q,
					"body": str(body.get_path()) if body else "none",
					"body_layer": body.collision_layer if body else -1,
					"body_inside_tree": body.is_inside_tree() if body else false,
					"body_shape_faces": face_count, "vertices_in_body_shape": in_shape})
		visible.sort_custom(func(a,b): return a.y > b.y)
		print("KERB_VISIBLE point=%s count=%d top=%s" % [p, visible.size(), visible.slice(0, 12)])
		var top_y: float = visible[0].y if not visible.is_empty() else world.terrain.height(p.x,p.y)
		for offset in [Vector2.ZERO, Vector2(0.01,0), Vector2(-0.01,0), Vector2(0,0.01), Vector2(0,-0.01), Vector2(0.02,0), Vector2(-0.02,0), Vector2(0,0.02), Vector2(0,-0.02)]:
			var q: Vector2 = p+offset
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(q.x,top_y+0.5,q.y),Vector3(q.x,top_y-3.0,q.y)))
			print("KERB_RAY point=%s offset=%s owner=%s y=%s top_minus_hit=%s" % [p,offset,
				str(hit.collider.get_path()) if hit and hit.get("collider") is Node else "none",
				str(hit.position.y) if hit else "none",
				str(top_y-float(hit.position.y)) if hit else "none"])
	quit()

func _vertex_key(v: Vector3) -> String:
	return "%d:%d:%d" % [roundi(v.x*1000.0),roundi(v.y*1000.0),roundi(v.z*1000.0)]
