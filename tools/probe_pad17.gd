# Diagnose the one persistent landmark-pad high contact.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var p := Vector2(-1174.51403808594, -769.990356445312)
	var entry: Array = world.lm_rects[17]
	var xf: Transform3D = entry[0]
	var rect: Rect2 = entry[1]
	world.terrain.cam.global_position = Vector3(p.x, 6.0, p.y)
	world.terrain.stream(p)
	world.update_colliders([world.terrain.cam.global_position])
	for frame in 6:
		await physics_frame
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(p.x, 20.0, p.y), Vector3(p.x, -20.0, p.y)))
	var owners := []
	for key in world.landmarks:
		var node: Node3D = world.landmarks[key]
		if Vector2(node.global_position.x, node.global_position.z).distance_to(Vector2(xf.origin.x, xf.origin.z)) < 15.0:
			owners.append({"id": key, "path": str(node.get_path()), "origin": node.global_position})
	print("PAD17_4 p=%s xf=%s rect=%s terrain=%.9f surface=%.9f ground=%.9f falls=%.9f deck=%.9f downtown_deck=%.9f downtown_deck_count=%d berm=%.9f hit_y=%s collider=%s owners=%s" % [
		p, xf, rect, world.terrain.height(p.x, p.y), world.surface_y(p), world.ground_y(p),
		world.falls_y(p), world.deck_y(p), world.deck_top(p), world.dt_decks.size(), world.berm_y(p), str(hit.position.y) if hit else "none",
		str(hit.collider.get_path()) if hit.get("collider") is Node else "none", owners])
	quit()
