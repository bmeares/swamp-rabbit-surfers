# Source-hashed grade and physical-owner survey for the V13 overlook approach.
extends SceneTree

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var corridors := [
		{"id":"upper_gis260_to_bridge","from":Vector2(-62.7,81.0),"to":Vector2(-51.6127,86.945)},
		{"id":"bridge_bank_to_v13_hairpin","from":Vector2(-51.6127,86.945),"to":Vector2(-33.3,96.7)},
		{"id":"v13_hairpin_to_terrace","from":Vector2(-33.3,96.7),"to":Vector2(-22.6,82.4)},
		{"id":"north_upper_to_core","from":Vector2(-26.1,48.9),"to":Vector2(-25.0,59.0)},
		{"id":"north_bank_to_terrace","from":Vector2(-25.0,59.0),"to":Vector2(-22.6,82.4)},
		{"id":"terrace_to_granite_shelf","from":Vector2(-22.6,82.4),"to":Vector2(-13.0,74.0)},
	]
	var camera := Vector3(-24.0,8.0,66.0)
	world.terrain.cam.global_position = camera
	world.terrain.stream(Vector2(camera.x,camera.z))
	world.update_colliders([camera])
	var tile := Vector2i(floori(camera.x/world.TILE),floori(camera.z/world.TILE))
	if not world._built.has(tile): world._build_tile(tile)
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var rows := []
	for corridor: Dictionary in corridors:
		var from: Vector2 = corridor.from
		var to: Vector2 = corridor.to
		for i in 21:
			var center := from.lerp(to,float(i)/20.0)
			var tangent := (to-from).normalized()
			var side := Vector2(-tangent.y,tangent.x)
			for across in [-2.0,0.0,2.0]:
				var p: Vector2 = center+side*across
				var ground: float = world.ground_y(p)
				var fy: float = world.falls_y(p)
				var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,ground+8.0,p.y),
					Vector3(p.x,ground-8.0,p.y))
				ray.collision_mask = 1
				var hit := root.get_world_3d().direct_space_state.intersect_ray(ray)
				rows.append({"corridor":corridor.id,"i":i,"across":across,"xz":[p.x,p.y],"ground_y":ground,
					"falls_y":fy if is_finite(fy) else null,
					"first_y":hit.position.y if hit else null,
					"owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if not output.is_empty():
		var f := FileAccess.open(output,FileAccess.WRITE)
		f.store_string(JSON.stringify({"corridors":["upper_gis260_to_bridge","bridge_bank_to_v13_hairpin","v13_hairpin_to_terrace","north_upper_to_core","north_bank_to_terrace","terrace_to_granite_shelf"],"rows":rows})+"\n")
		f.close()
	for row in rows:
		if row.across == 0.0:
			print("FALLS_OVERLOOK_GRADE %s" % [row])
	quit()
