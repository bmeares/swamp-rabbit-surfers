extends SceneTree
func _initialize():
	var world=load("res://world/world_builder.gd").new()
	world.dt_hero_skins={"dt_p0088_m0416":[{"id":"westin_poinsett","style":"hotel","model":"res://assets/v3/heroes/westin_poinsett.glb","height_m":55.89}]}
	for path in ["res://assets/v2/downtown/dt_p0088_m0416.glb","res://assets/v2/downtown/dt_p0088_m0416_lod1.glb","res://assets/v3/heroes/westin_poinsett.glb"]:
		var node=load(path).instantiate()
		print(path," ROOT ",node.get_class()," mesh_children ",node.find_children("*","MeshInstance3D",true,false).size())
		world._dt_hero_base({"slug":"dt_p0088_m0416"},node)
		for m in node.find_children("*","MeshInstance3D",true,false):print("MESH ",m.name," bounds ",m.mesh.get_aabb()," material ",m.material_override)
		node.free()
	world.free()
	quit()
