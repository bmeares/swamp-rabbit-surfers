extends SceneTree
## Exercise the imported name plates, including nonzero source rows. Check
## every vertex against the intended tile without texture wraparound.
const BASE := "res://assets/v2/props/"
var failed := 0
var count := 0

func _initialize():
	var world = load("res://world/world_builder.gd").new()
	var parks = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")).parks
	for model in ["park_sign","park_sign_county","neighborhood_sign"]:
		var path: String = BASE + model + ".glb"
		var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.NAME_ATLAS[model]))
		var cells := {}
		for c in atlas.cells: cells[int(c.id)] = c
		var keys: Dictionary = atlas.get("name_to_cell",{})
		if model == "neighborhood_sign":
			for c in atlas.cells: keys[c.profile_key] = c.id
		else:
			for pk in parks:
				if not keys.has(pk.name):
					failed += 1
					print("SIGNS missing ",pk.name)
		var glb: PackedScene = load(path)
		var expected := Vector2(atlas.cell_uv_size[0], atlas.cell_uv_size[1])
		for key in keys:
			var item: Node3D = glb.instantiate()
			world._name_cell(item,path,key)
			var nameplate := item.find_child("sign",true,false) as MeshInstance3D
			if not nameplate: nameplate = item.find_child("name",true,false)
			var cell: Dictionary = cells[int(keys[key])]
			var at := Vector2(cell.uv_offset[0], cell.uv_offset[1])
			var ok := nameplate and nameplate.material_override is BaseMaterial3D
			if ok:
				var offset: Vector3 = nameplate.get_active_material(0).uv1_offset
				var bounds := Rect2(at, expected).grow(.0001)
				var uvs: PackedVector2Array = nameplate.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
				ok = uvs.size() >= 4
				for uv in uvs:
					if not bounds.has_point(uv + Vector2(offset.x,offset.y)):
						ok = false
						break
			if not ok:
				print("SIGNS wrong ",model," ",key," expected ",at)
				failed += 1
			count += 1
			item.free()
	world.free()
	print("SIGNS ",parks.size()," mapped entrances, ",count," imported labels, ",failed," failures")
	quit(int(failed>0))
