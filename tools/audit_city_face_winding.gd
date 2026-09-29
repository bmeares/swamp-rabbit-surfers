# Bounded read-only geometric winding inventory for generated City surfaces.
# Run from the repository root with --path game --script ABSOLUTE_PATH --
# --tile-offset=N --tile-count=N --report=/absolute/path.json.
extends SceneTree

func _initialize() -> void:
	var offset := 0
	var limit := 1
	var report_path := ""
	var only_tile := Vector2i(2147483647,2147483647)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tile-offset="):
			offset = maxi(0,int(arg.trim_prefix("--tile-offset=")))
		elif arg.begins_with("--tile-count="):
			limit = maxi(1,int(arg.trim_prefix("--tile-count=")))
		elif arg.begins_with("--report="):
			report_path = arg.trim_prefix("--report=")
		elif arg.begins_with("--tile="):
			var parts := arg.trim_prefix("--tile=").split(",")
			if parts.size() == 2:
				only_tile = Vector2i(int(parts[0]),int(parts[1]))
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var keys: Array = world._later.keys()
	keys.sort_custom(func(a,b): return a.x < b.x if a.x != b.x else a.y < b.y)
	var planned := keys.size()
	if only_tile != Vector2i(2147483647,2147483647):
		keys = [only_tile]
		offset = 0
		limit = 1
	var result := {"tile_offset":offset,"tile_count_requested":limit,"tiles_planned":planned,
		"only_tile":[only_tile.x,only_tile.y] if only_tile != Vector2i(2147483647,2147483647) else null,
		"tiles_attempted":0,"tiles_empty":0,"tiles_visited":0,"triangles":0,"positive_cross_y":0,"negative_cross_y":0,
		"vertical_or_near_vertical":0,"degenerate":0,"by_kind":{},"examples_positive":[],"examples_negative":[],
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
		"terrain_sha256":FileAccess.get_sha256("res://world/terrain.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json")}
	for index in range(offset,mini(offset+limit,keys.size())):
		var key: Vector2i = keys[index]
		result.tiles_attempted += 1
		var at := (Vector2(key)+Vector2.ONE*0.5)*float(world.TILE)
		world.terrain.cam.global_position = Vector3(at.x,world.terrain.height(at.x,at.y),at.y)
		world.terrain.stream(at)
		if not world._built.has(key):
			world._build_tile(key)
		var tile: Node3D = world.tiles.get(key)
		if tile == null:
			result.tiles_empty += 1
			world._free_tile(key)
			continue
		result.tiles_visited += 1
		for node in tile.get_children():
			if not node is MeshInstance3D or node.mesh == null:
				continue
			var group: String = world.kind_of(str(node.name))
			if group not in ["streets","trail","shoulder"]:
				continue
			var arrays: Array = node.mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			var count := indices.size() if not indices.is_empty() else vertices.size()
			for i in range(0,count-2,3):
				var ia: int = indices[i] if not indices.is_empty() else i
				var kind := group
				if group == "streets":
					if colors.is_empty():
						kind = "street_missing_kind"
					else:
						var kind_i := roundi(colors[ia].a*255.0)
						kind = world.STREET_KINDS[kind_i] if kind_i >= 0 and kind_i < world.STREET_KINDS.size() else "street_invalid_kind"
				var ib: int = indices[i+1] if not indices.is_empty() else i+1
				var ic: int = indices[i+2] if not indices.is_empty() else i+2
				var a: Vector3 = node.global_transform*vertices[ia]
				var b: Vector3 = node.global_transform*vertices[ib]
				var c: Vector3 = node.global_transform*vertices[ic]
				var cr := (b-a).cross(c-a)
				var sign_name := ""
				if not cr.is_finite() or cr.length_squared() < 0.000000000001:
					sign_name = "degenerate"
				else:
					var normal_y := cr.normalized().y
					if normal_y > 0.01:
						sign_name = "positive_cross_y"
					elif normal_y < -0.01:
						sign_name = "negative_cross_y"
					else:
						sign_name = "vertical_or_near_vertical"
				result.triangles += 1
				result[sign_name] += 1
				var by_kind: Dictionary = result.by_kind
				if not by_kind.has(kind):
					by_kind[kind] = {"triangles":0,"positive_cross_y":0,"negative_cross_y":0,"vertical_or_near_vertical":0,"degenerate":0}
				by_kind[kind].triangles += 1
				by_kind[kind][sign_name] += 1
				if sign_name in ["positive_cross_y","negative_cross_y"]:
					var examples: Array = result.examples_positive if sign_name == "positive_cross_y" else result.examples_negative
					if examples.size() < 16:
						examples.append({"tile":[key.x,key.y],"mesh":str(node.name),"triangle":i/3,"kind":kind,
							"normal_y":cr.normalized().y,"vertices":[a,b,c]})
		world._free_tile(key)
		if result.tiles_visited % 10 == 0:
			print("CITY_WINDING_PROGRESS %d/%d triangles=%d" % [result.tiles_visited,limit,result.triangles])
	if report_path != "":
		var f := FileAccess.open(report_path,FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(result,"\t"))
	print("CITY_WINDING_RESULT tiles=%d/%d triangles=%d positive=%d negative=%d vertical=%d degenerate=%d" % [
		result.tiles_visited,keys.size(),result.triangles,result.positive_cross_y,result.negative_cross_y,
		result.vertical_or_near_vertical,result.degenerate])
	quit()
