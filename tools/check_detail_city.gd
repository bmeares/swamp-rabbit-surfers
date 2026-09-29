# #143 full-world visual bubble transition without changing the collider stream.
extends SceneTree

const CENTER := Vector2.ZERO

func _snapshot(world: Node3D) -> Dictionary:
	var detail := 0
	var examples := []
	var col_shapes := 0
	var lod1 := 0
	for tile in world.tiles.values():
		for node in tile.get_children():
			if node.is_in_group("detail_bubble_visual"):
				detail += 1
				if examples.size() < 8: examples.append(node.name)
		for body: CollisionObject3D in tile.find_children("*", "CollisionObject3D", true, false):
			for shape in body.find_children("*", "CollisionShape3D", true, false): col_shapes += 1
	for entry in world.dt_shown.values():
		if not is_instance_valid(entry[1]): continue
		for m: MeshInstance3D in entry[1].find_children("*", "MeshInstance3D", true, false):
			if m.name.ends_with("_lod1"): lod1 += 1
	return {"fine_multimeshes":detail,"fine_examples":examples,"fine_registry_tiles":world._detail_mm_calls.size(),
		"fine_live_tiles":world._detail_mm_live.size(),"downtown_detail_tiles":world.dt_detail_shown.size(),
		"downtown_lod1_meshes":lod1,"tile_collision_shapes":col_shapes,
		"collider_data_tiles":world._cols.size(),"built_tiles":world._built.size()}

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.set_detail_bubble(CENTER, 150.0)
	root.add_child(world)
	await process_frame
	world.stream([CENTER], -1.0)
	var foot := _snapshot(world)
	world.set_detail_bubble(CENTER, 0.0)
	world.stream([CENTER], -1.0)
	var flight := _snapshot(world)
	world.set_detail_bubble(CENTER, 150.0)
	world.stream([CENTER], -1.0)
	var return_foot := _snapshot(world)
	var valid: bool = foot.fine_multimeshes > 0 and foot.downtown_detail_tiles > 0 \
		and flight.fine_multimeshes == 0 and flight.downtown_detail_tiles == 0 \
		and return_foot.fine_multimeshes == foot.fine_multimeshes \
		and return_foot.downtown_detail_tiles == foot.downtown_detail_tiles \
		and foot.tile_collision_shapes == flight.tile_collision_shapes \
		and foot.collider_data_tiles == flight.collider_data_tiles \
		and foot.downtown_lod1_meshes == flight.downtown_lod1_meshes
	var report := {"pass":valid,"foot":foot,"flight":flight,"return_foot":return_foot,
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd")}
	print("DETAIL_CITY %s %s" % ["PASS" if valid else "FAIL",JSON.stringify(report)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(report,"\t"))
	world.free()
	quit(0 if valid else 1)
