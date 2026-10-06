extends SceneTree
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Low")
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var houses := []
	for id in w.kits:
		if not str(id).begins_with("house_"): continue
		var md: Dictionary = w.house_catalog.get(id,{})
		if md.is_empty(): continue
		for xf: Transform3D in w.kits[id]:
			var door: Vector3 = xf * Vector3(0,0,float(md.visual_bounds_godot_m[0][2])-1.8)
			if door.x > 400 and door.x < 1150 and door.z > 500 and door.z < 1400:
				houses.append({"id":id,"door":[door.x,door.y,door.z],"distance":Vector2(door.x,door.z).distance_to(Vector2(600,700))})
	houses.sort_custom(func(a,b):return a.distance<b.distance)
	print("DAYCARE_HOUSES ",JSON.stringify(houses.slice(0,12)))
	quit()
