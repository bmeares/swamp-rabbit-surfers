extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var world: Node3D=load("res://world/world_builder.gd").new()
	world.force_quality="Low"
	root.add_child(world)
	for child in world.get_children():
		if not child is FallsDistrict: continue
		for pf in child.bench_profiles:
			if pf.id in ["gis_18_0","gis_19_0","gis_272_0","gis_441_0"]:
				print("PROFILE ",pf.id," P=",pf.P," h=",pf.h)
		for mesh in child.find_children("Eugenia*","MeshInstance3D",false,false):
			print("BRIDGE ",mesh.name," bounds=",mesh.get_aabb())
	quit()
