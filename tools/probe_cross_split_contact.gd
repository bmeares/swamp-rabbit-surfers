# Fixed-point render/physics evidence for the Main 64 m street-group seam.
extends SceneTree

const TILE := Vector2i(1,-5)
const POINT := Vector2(258.399993896484,-1106.5)

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var focus := (Vector2(TILE)+Vector2.ONE*0.5)*float(world.TILE)
	world.terrain.cam.global_position = Vector3(focus.x,world.terrain.height(focus.x,focus.y),focus.y)
	world.terrain.stream(focus)
	if not world._built.has(TILE):
		world._build_tile(TILE)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 5:
		await physics_frame
	var tile: Node3D = world.tiles[TILE]
	var visible := []
	for node in tile.get_children():
		if not node is MeshInstance3D or node.mesh == null or not str(node.name).begins_with("streets"):
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var count := indices.size() if not indices.is_empty() else verts.size()
		for i in range(0,count-2,3):
			var ia: int = indices[i] if not indices.is_empty() else i
			if world.STREET_KINDS[roundi(colors[ia].a*255.0)] != "sidewalk":
				continue
			var tri := []
			for j in 3:
				var vi: int = indices[i+j] if not indices.is_empty() else i+j
				tri.append(node.global_transform*verts[vi])
			var a := Vector2(tri[0].x,tri[0].z)
			var b := Vector2(tri[1].x,tri[1].z)
			var c := Vector2(tri[2].x,tri[2].z)
			var area := (b-a).cross(c-a)
			if absf(area) < 0.0000001:
				continue
			var wb := (POINT-a).cross(c-a)/area
			var wc := (b-a).cross(POINT-a)/area
			if wb < -0.0000001 or wc < -0.0000001 or wb+wc > 1.0000001:
				continue
			var y: float = tri[0].y*(1.0-wb-wc)+tri[1].y*wb+tri[2].y*wc
			visible.append({"mesh":str(node.name),"triangle":i/3,"y":y,"vertices":tri})
	visible.sort_custom(func(a,b): return a.y > b.y)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(POINT.x,25.0,POINT.y),Vector3(POINT.x,0.0,POINT.y)))
	var result := {"xz":POINT,"visible":visible.slice(0,4),
		"first_owner":str(hit.collider.name) if hit.get("collider") is Node else "none",
		"first_y":hit.position.y if hit else null,
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(result,"\t"))
	print("CROSS_SPLIT_CONTACT "+JSON.stringify(result))
	quit()
