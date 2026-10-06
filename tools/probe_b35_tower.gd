extends SceneTree
# b35 integration: which nodes draw / collide the Falls Tower near the rider (double geometry probe).
var main: Node
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	await process_frame
	var at: Vector3 = main.ground(Vector2(60.0, -50.0))
	await main.teleport(at + Vector3.UP * 0.3, true)
	for i in 240: await physics_frame
	var c := Vector2(51.057, -87.309)
	print("TOWER rider at ", main.me().global_position)
	for n in main.find_children("*", "CollisionObject3D", true, false):
		var g: Vector3 = (n as Node3D).global_position
		if Vector2(g.x, g.z).distance_to(c) < 3.0:
			print("TOWER body ", n.get_path(), " layer ", n.collision_layer)
	for m in main.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null: continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		if bb.size.y > 40.0 and Vector2(bb.get_center().x, bb.get_center().z).distance_to(c) < 25.0:
			print("TOWER mesh ", mi.get_path(), " aabb ", bb, " vis ", mi.is_visible_in_tree(), " range ", mi.visibility_range_begin, "-", mi.visibility_range_end)
	var r: Node3D = load("res://assets/v3/heroes/falls_tower.glb").instantiate()
	for m in r.find_children("*", "MeshInstance3D", true, false):
		print("TOWER glb mesh ", m.name, " aabb ", (m as MeshInstance3D).get_aabb(), " surfaces ", m.mesh.get_surface_count(), " xf ", m.transform.origin)
	r.free()
	var sp: PhysicsDirectSpaceState3D = main.me().get_world_3d().direct_space_state
	for x in [-14.0, -8.0, 0.0, 8.0, 14.0]:
		var line := ""
		for z in [-14.0, -8.0, 0.0, 8.0, 14.0]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(51.057 + x, 120, -87.309 + z), Vector3(51.057 + x, 0, -87.309 + z))
			var h := sp.intersect_ray(q)
			line += ("%.1f " % h.position.y) if not h.is_empty() else "- "
		print("TOWER roof ray x%+.0f: %s" % [x, line])
	quit(0)
