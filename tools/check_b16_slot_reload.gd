extends SceneTree
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var first: Node = load("res://main.tscn").instantiate()
	root.add_child(first)
	current_scene = first
	await process_frame
	first._offline()
	first.menus.hide_title()
	await process_frame
	var destination: Vector3 = first.content.place("story:mikes_pizza")
	first.me().position = destination + Vector3(3, 1, 0)
	first.save.bucks = 123
	first.save_time()
	first.to_title()
	assert(first.create_slot(2, "free"))
	var fresh = JSON.parse_string(FileAccess.get_file_as_string("user://slot_2.json"))
	fresh.position = first.save.position.duplicate()
	fresh.found = ["park:Unity Park"] # Exclude a legitimate discovery bonus from the wallet isolation assertion.
	FileAccess.open("user://slot_2.json", FileAccess.WRITE).store_string(JSON.stringify(fresh))
	first.select_slot(2)
	await process_frame
	await process_frame
	var deadline := Time.get_ticks_msec() + 150000
	while (not is_instance_valid(current_scene) or current_scene.begin_pending or current_scene.me() == null) and Time.get_ticks_msec() < deadline:
		await process_frame
	var second: Node = current_scene
	assert(second != first and second.world_ready and second.me() != null)
	assert(second.free_play() and second.save.bucks == second.STARTER_BUCKS)
	assert(second.SAVE == "user://slot_2.json")
	assert(Vector2(second.me().position.x, second.me().position.z).distance_to(Vector2(destination.x + 3, destination.z)) < 3, "Continue restores the saved location")
	for i in 30: await process_frame
	print("SLOT_RELOAD PASS: fresh world, Free Play mode, isolated wallet, live autoloads")
	quit()
