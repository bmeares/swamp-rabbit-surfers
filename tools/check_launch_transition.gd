extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var deadline := Time.get_ticks_msec() + 120000
	while main.menus == null or main.menus.title_ui == null:
		await process_frame
	main.begin(true)
	while main.begin_pending and Time.get_ticks_msec() < deadline:
		await process_frame
	if not main.world_ready or main.begin_pending or main.me() == null or not main.get_node("World").visible or root.disable_3d:
		push_error("Launch transition did not finish")
		quit(1)
		return
	print("LAUNCH TRANSITION PASS: early New Game waits for world and local collision, then enters play")
	quit()
