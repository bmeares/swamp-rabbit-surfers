extends SceneTree
var host: Node
var failures := 0
var assertions := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	assertions += 1
	print("B24_WORLD_LAYOUT ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func shot(name: String):
	for frame in 5: await process_frame
	var panel = host.lifestyle.panel
	print("B24_WORLD_RECT ", name, " view=", root.get_visible_rect(), " panel=", panel.get_global_rect(), " minimum=", panel.get_combined_minimum_size(), " scroll=", panel.scroll.size)
	check(root.get_visible_rect().encloses(panel.get_global_rect()), name + " panel fits viewport")
	if host.world_missions.submit_button:
		check(panel.get_global_rect().encloses(host.world_missions.submit_button.get_global_rect()), name + " submit remains visible")
		check(root.get_visible_rect().encloses(host.world_missions.submit_button.get_global_rect()), name + " submit fits the actual viewport")
		check(not host.world_missions.submit_button.get_global_rect().intersects(panel.close.get_global_rect()), name + " primary and Close do not overlap")
	check(panel.scroll.size.y > 70, name + " keeps usable scroll area")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b24-worldqa/" + name + ".png")

func drag_activity(name: String):
	var scroll = host.lifestyle.panel.scroll
	var before: Array = host.world_missions.session.get("selected", []).duplicate()
	var start: Vector2 = scroll.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 7
	down.pressed = true
	down.position = start
	root.push_input(down, true)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = start - Vector2(0, 130)
	drag.relative = Vector2(0, -130)
	root.push_input(drag, true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 7
	up.position = drag.position
	root.push_input(up, true)
	await process_frame
	check(scroll.scroll_vertical > 0 and host.world_missions.session.get("selected", []) == before, name + " touch drag scrolls without selecting an item")

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	host.save.story_completed = ["q_mike_pizza"]
	host.save.done = ["q_mike_pizza"]
	host.save.quests = {}
	host.econ[1] = host.save
	host.me().set_physics_process(false)
	host.content.set_physics_process(false)
	host.world_missions.set_process(false)
	host.lifestyle.director.set_process(false)
	root.disable_3d = true
	for shape in [Vector2i(720,1280), Vector2i(1280,720)]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(shape)
		root.size = shape
		for frame in 3: await process_frame
		for spec in [["q_world_unity_welcome",0,"plan"],["q_world_west_end_print",2,"stencil"],["q_world_furman_echoes",1,"echo"]]:
			host.save.quests[spec[0]] = {"step":spec[1],"n":0}
			host.world_missions._open_activity(spec[0],spec[1])
			if spec[2] == "plan": host.world_missions._toggle_supply(0)
			if spec[2] == "stencil": host.world_missions._hint_stencil()
			await shot("activity-%s-%dx%d" % [spec[2],shape.x,shape.y])
			if spec[2] == "plan": await drag_activity("plan-%dx%d" % [shape.x,shape.y])
			# Scroll all the way: pinned status and primary action remain on screen.
			host.lifestyle.panel.scroll.scroll_vertical = 100000
			await shot("activity-%s-bottom-%dx%d" % [spec[2],shape.x,shape.y])
			host.lifestyle.close_panel()
			await process_frame
		host.save.tracked_world_mission = "q_world_unity_welcome"
		host.world_missions.open_help()
		await shot("mission-checklist-%dx%d" % [shape.x,shape.y])
		host.world_missions.open_board()
		await shot("world-board-%dx%d" % [shape.x,shape.y])
		host.lifestyle.close_panel()
		await process_frame
	# Rotation must relayout an already-open activity, not only fresh panels.
	host.save.quests.q_world_unity_welcome = {"step":0,"n":0}
	host.world_missions._open_activity("q_world_unity_welcome",0)
	for shape in [Vector2i(720,1280),Vector2i(1280,720)]:
		DisplayServer.window_set_size(shape)
		root.size = shape
		await shot("activity-rotated-plan-%dx%d" % [shape.x,shape.y])
		check(host.world_missions.submit_button.get_parent().vertical == (shape.y > shape.x), "open-panel footer follows rotation " + str(shape))
	print("B24_WORLD_LAYOUT COMPLETE assertions=",assertions," failures=",failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
