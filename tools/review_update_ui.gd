extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	root.size = Vector2i(1280, 800)
	var updater: Node = root.get_node("GameUpdate")
	updater.status = "Version 2.3.1 is available · 416 MB\nImproved missions, smoother paths, and more ways to enjoy Greenville.\nApplies when you reopen the game. Your game slots are preserved."
	updater.manifest = {"version":"2.3.1"}
	host.menus.open_updates()
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b40/updater"))
	root.get_texture().get_image().save_png("res://../build/b40/updater/updates-deck.png")
	for size in [Vector2i(1280,800), Vector2i(720,1280)]:
		root.size = size
		updater.close_menu()
		await process_frame
		host.menus.open_updates()
		for i in 5: await process_frame
		var repair: Button = updater.panel.find_child("RepairGameData", true, false)
		assert(repair != null and repair.visible and not repair.disabled, "b40: Repair game data button missing")
		for button in updater.panel.find_children("*", "Button", true, false):
			if button.visible:
				assert(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(button.get_global_rect()), "Update button off screen: " + button.text)
		var ctl: Node = root.get_node("ControllerUI")
		ctl.focus_screen(updater.panel)
		assert(ctl.screen() == updater.panel)
		for button in updater.panel.find_children("*", "Button", true, false):
			if button.visible and not button.disabled:
				assert(updater.panel.is_ancestor_of(button.get_node(button.focus_neighbor_bottom)))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b40/updater/updates-portrait.png")
	# b40: Repair asks first (keyboard / pad / touch all press the same Button), then shows its explanation.
	var rb: Button = updater.panel.find_child("RepairGameData", true, false)
	var patcher: Node = updater.get_node("PatchTransport")
	rb.pressed.emit()
	await process_frame
	assert(patcher.repair_armed and rb.text.begins_with("Confirm") and updater.status.contains("Repair downloads"), "b40: repair confirm step")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b40/updater/updates-repair-confirm.png")
	updater.close_menu()
	print("UPDATE_UI PASS: Deck / portrait bounds, modal focus containment, Repair button + confirm step")
	quit()
