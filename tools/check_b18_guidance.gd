extends SceneTree
func _initialize(): call_deferred("run")
func run():
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	var p: Node = host.me()
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	host.save.quests = {}
	host.save.done = []
	host.save.story_completed = ["q_mike_pizza"]
	assert(host.content.mission_text().contains("Steve"))
	assert(host.content.story_marks()[0].label.contains("Steve"), "Completed repeatable chapter stole the destination")
	var guide: Node
	for child in host.lifestyle.get_children():
		if child.get_script() == load("res://ui/mission_guide.gd"): guide = child
	assert(guide != null)
	guide.timer = 0
	guide._process(1)
	assert(guide.card.visible and guide.waypoint.visible)
	assert(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(guide.waypoint.get_global_rect()))
	host.menus.open_pause()
	guide._process(1)
	assert(not guide.card.visible and not guide.waypoint.visible, "Mission HUD must yield to menus")
	host.menus.open_updates()
	assert(root.get_node("ControllerUI").screen() == root.get_node("GameUpdate").panel)
	root.get_node("GameUpdate").close_menu()
	host.menus.close_pause()
	for q in host.content.data.quests.values():
		if q.get("story", false): host.save.story_completed.append(q.id)
	assert(host.content.story_marks().is_empty(), "Finished story must not send players to old chapters")
	print("B18_GUIDANCE PASS: permanent completion, next giver, visible waypoint, viewport bounds, modal hiding, update modal focus")
	quit()
