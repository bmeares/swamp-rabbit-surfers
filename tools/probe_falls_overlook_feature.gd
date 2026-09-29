# Read-only first-hit/grade inventory of the authored V13 overlook and stairs.
extends SceneTree

func _first(world: Node3D, p: Vector2) -> Dictionary:
	var y: float = world.ground_y(p)
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,y+8.0,p.y),Vector3(p.x,y-8.0,p.y))
	query.collision_mask = 1
	var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
	return {"xz":[p.x,p.y],"ground_y":y,"first_y":hit.position.y if hit else null,
		"owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none"}

func _initialize() -> void:
	var spacing := 0.12
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--spacing="):
			spacing = maxf(0.01,float(arg.trim_prefix("--spacing=")))
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var feature: Dictionary = plan.features.filter(func(f):return f.id == "paul_b_ellis_overlook")[0]
	var camera := Vector3(-24.0,4.0,75.0)
	world.terrain.cam.global_position = camera
	world.terrain.stream(Vector2(camera.x,camera.z))
	world.update_colliders([camera])
	var tile := Vector2i(floori(camera.x/world.TILE),floori(camera.z/world.TILE))
	if not world._built.has(tile): world._build_tile(tile)
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var rows := []
	var raw: Array = feature.approach_xz
	for i in range(raw.size()-1):
		var a := Vector2(float(raw[i][0]),float(raw[i][1]))
		var b := Vector2(float(raw[i+1][0]),float(raw[i+1][1]))
		var n := maxi(1,ceili(a.distance_to(b)/spacing))
		for j in n:
			var row := _first(world,a.lerp(b,float(j)/n))
			row.segment = i
			row.step = j
			rows.append(row)
	rows.append(_first(world,Vector2(float(raw[-1][0]),float(raw[-1][1]))))
	var pad_rows := []
	for p in [Vector2(-19.0,83.0),Vector2(-19.2,84.5),Vector2(-20.0,82.3),
		Vector2(-19.7,85.2),Vector2(-18.4,83.3),Vector2(-21.0,82.7)]:
		pad_rows.append(_first(world,p))
	var shelf := []
	for p in [Vector2(-16,77),Vector2(-14,75),Vector2(-13,74)]:
		shelf.append(_first(world,p))
	var wall_start := Vector3(-18.9,pad_rows[0].first_y+0.32,81.8)
	var wall_end := Vector3(-16.8,wall_start.y,81.8)
	var wall_query := PhysicsRayQueryParameters3D.create(wall_start,wall_end)
	wall_query.collision_mask = 1
	var wall_hit := root.get_world_3d().direct_space_state.intersect_ray(wall_query)
	var wall_row := {"from":wall_start,"to":wall_end,
		"owner":str(wall_hit.collider.get_path()) if wall_hit.get("collider") is Node else "none",
		"at":wall_hit.position if wall_hit else null}
	var named := world.find_children("Ellis_*","Node3D",true,false)
	var histogram := {}
	for row in rows:
		var label: String = row.owner.get_slice("/",-2)
		histogram[label] = int(histogram.get(label,0))+1
	var report := {"spacing_m":spacing,"feature_count":named.size(),"approach_rows":rows,"approach_first_hit_histogram":histogram,
		"pad_rows":pad_rows,"shelf_rows":shelf,"wall_row":wall_row}
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		file.store_string(JSON.stringify(report)+"\n")
		file.close()
	print("FALLS_OVERLOOK_FEATURE count=%d approach=%d wall=%s" % [named.size(),rows.size(),wall_row])
	quit()
