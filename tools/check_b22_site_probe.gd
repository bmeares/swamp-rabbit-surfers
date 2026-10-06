extends SceneTree
func _initialize():call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Low")
	var w=load("res://world/world_builder.gd").new();root.add_child(w);await process_frame
	w.stream([Vector2(-38,-27),Vector2(150,-725)],-1)
	for i in 300:
		await process_frame
		if i>30 and w.stream_pending()==0:break
	for m in w.find_children("*","MultiMeshInstance3D",true,false):
		if not "tree" in str(m.name) and not "nature" in str(m.name):continue
		for i in m.multimesh.instance_count:
			var p:Vector3=m.global_transform*m.multimesh.get_instance_transform(i).origin
			if Vector2(p.x,p.z).distance_to(Vector2(-38,-27))<50:print("TREE ",m.get_path()," ",i," ",p," lower=",w.surface_y(Vector2(p.x,p.z),true)," normal=",w.surface_y(Vector2(p.x,p.z)))
	for m in w.find_children("*","MeshInstance3D",true,false):
		if "tree" in str(m.name).to_lower():
			var p:Vector3=m.global_transform*m.get_aabb().get_center()
			if Vector2(p.x,p.z).distance_to(Vector2(-38,-27))<50:print("SINGLE ",m.get_path()," ",p)
	w.queue_free();await process_frame;quit()
