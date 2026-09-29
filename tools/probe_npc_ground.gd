# Build the normal title, start a new game, and collect --profile-ground output.
extends SceneTree

func _initialize():
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var deadline := Time.get_ticks_msec() + 120000
	while (main.menus == null or main.menus.title_ui == null) and Time.get_ticks_msec() < deadline:
		await process_frame
	if main.menus == null or main.menus.title_ui == null:
		print("NPC_GROUND_PROBE FAIL title timeout")
		quit(1)
		return
	for frame in 120:
		await physics_frame
	var content: Node = main.content
	print("NPC_GROUND_PROBE title=%s content=%s npc_count=%s diagnostic_count=%s" % [
		main.menus.title_ui != null, content != null, content.npcs.size() if content else -1,
		content._ground_diag_count if content else -1])
	quit(0 if main.menus.title_ui != null and content != null else 1)
