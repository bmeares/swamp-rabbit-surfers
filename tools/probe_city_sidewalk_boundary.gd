# Exact emitted City sidewalk edge at the west Falls core plane, for path joins.
extends SceneTree

const JOIN := Vector2(65.563984,73.976398)
const TILE := Vector2i(0,0)

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.terrain.cam.global_position = Vector3(JOIN.x,10.0,JOIN.y)
	world.terrain.stream(JOIN)
	if not world._built.has(TILE):
		world._build_tile(TILE)
	var tile: Node3D = world.tiles[TILE]
	var found := {}
	for node in tile.get_children():
		if not node is MeshInstance3D or node.mesh == null or not str(node.name).begins_with("streets"):
			continue
		var arrays: Array = node.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var count := indices.size() if not indices.is_empty() else vertices.size()
		for i in range(0,count-2,3):
			var ia: int = indices[i] if not indices.is_empty() else i
			if world.STREET_KINDS[roundi(colors[ia].a*255.0)] != "sidewalk":
				continue
			for j in 3:
				var vi: int = indices[i+j] if not indices.is_empty() else i+j
				var p: Vector3 = node.global_transform*vertices[vi]
				var local: Vector3 = world.falls.affine_inverse()*Vector3(p.x,0.0,p.z)
				if absf(local.x+62.0) > 0.01 or absf(local.z-29.9437) > 3.5:
					continue
				var key := "%d,%d,%d" % [roundi(p.x*1000.0),roundi(p.y*1000.0),roundi(p.z*1000.0)]
				found[key] = {"world":p,"local_xz":Vector2(local.x,local.z),"mesh":str(node.name),"triangle":i/3,
					"surface_y":world.surface_y(Vector2(p.x,p.z))}
	var points: Array = found.values()
	points.sort_custom(func(a,b): return a.local_xz.y < b.local_xz.y)
	var out := {"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json"),
		"join":JOIN,"boundary_vertices":points}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(out,"\t"))
	print("CITY_SIDEWALK_BOUNDARY "+JSON.stringify(out))
	quit()
