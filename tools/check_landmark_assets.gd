extends SceneTree
func _initialize():
	var plaza=load("res://world/downtown_plaza_details.gd")
	assert(plaza != null)
	var builder=load("res://world/world_builder.gd")
	assert(builder != null)
	var manifest=JSON.parse_string(FileAccess.get_file_as_string("res://data/v3_hero_facades.json"))
	var count:=0
	for e in manifest.entries:
		if e.id in ["westin_poinsett","chamber_commerce","m_judson","poinsett_plaza","wells_fargo_place","wells_fargo_center"]:
			var scene=load(e.model)
			assert(scene != null)
			var instance=scene.instantiate()
			assert(instance.find_children("*","MeshInstance3D",true,false).size()>0)
			instance.free()
			count+=1
	assert(count==6)
	print("PASS: 6 landmark assets and runtime scripts load")
	quit()
