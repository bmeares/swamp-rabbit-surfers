extends SceneTree
# RETIRED 2026-10-06 (b39 release): stale after b39 CAST: invented givers removed; superseded by check_b39_cast.
var host: Node
var assertions := 0
var failures := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	assertions += 1
	print("B27_LAYOUT ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func settle():
	for frame in 8: await process_frame

func shot(name: String):
	await settle()
	var panel = host.lifestyle.panel
	var module = host.world_missions
	var view := root.get_visible_rect()
	check(view.encloses(panel.get_global_rect()), name + " panel fits viewport")
	check(view.encloses(module.submit_button.get_global_rect()), name + " completion button fits viewport")
	check(not module.submit_button.get_global_rect().intersects(panel.close.get_global_rect()), name + " actions never overlap")
	check(panel.scroll.size.y >= 100, name + " keeps usable workspace")
	check(module.layout_game.cells[0].size.x >= 44 and module.layout_game.cells[0].size.y >= 44, name + " tile targets are at least 44 logical pixels")
	check(module.layout_game.cells[0].get_parent().size.x <= panel.scroll.size.x, name + " full grid fits available width")
	for cell in module.session.spec.get("blocked", []):
		check(module.layout_game.cells[int(cell)].text == "River", name + " fixed river remains labeled")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b27-worldqa/" + name + ".png")

func tap_control(control: Control):
	host.lifestyle.panel.scroll.ensure_control_visible(control)
	await settle()
	var position := control.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 2
	down.pressed = true
	down.position = position
	root.push_input(down, true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 2
	up.position = position
	root.push_input(up, true)
	await settle()

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	host.save.done = ["q_mike_pizza", "q_world_cleveland_pollinators"]
	host.save.story_completed = []
	host.save.quests = {}
	host.econ[1] = host.save
	host.me().set_physics_process(false)
	host.content.set_physics_process(false)
	host.world_missions.set_process(false)
	host.lifestyle.director.set_process(false)
	root.disable_3d = true
	var module = host.world_missions
	for shape in [Vector2i(720,1280), Vector2i(1280,720)]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(shape)
		root.size = shape
		await settle()
		for spec in [["q_knox_district",0,"commons"],["q_tima_daycare",0,"play-space"]]:
			host.save.quests = {spec[0]: {"step":spec[1],"n":0}}
			module._open_activity(spec[0],spec[1])
			await shot("layout-%s-%dx%d" % [spec[2],shape.x,shape.y])
			await tap_control(module.layout_game.pieces[1])
			check(module.session.layout_selected == module.session.spec.pieces[1].id, "touch selects a model piece")
			await tap_control(module.layout_game.cells[6])
			check(int(module.session.layout_positions.get(module.session.spec.pieces[1].id,-1)) == 6, "touch places selected piece on real tile")
			await shot("layout-%s-grid-%dx%d" % [spec[2],shape.x,shape.y])
			host.lifestyle.panel.scroll.scroll_vertical = 100000
			await shot("layout-%s-goals-%dx%d" % [spec[2],shape.x,shape.y])
			host.lifestyle.close_panel()
			await process_frame
		# Both differently shaped district boards reuse the same touchable workspace.
		host.save.free_play = true
		for id in ["q_knox_district","q_world_reedy_field_notes"]:
			host.me().position = module.district_destination(id,0)
			module.open_district_activity(id,0)
			await shot("layout-club-%s-%dx%d" % [id,shape.x,shape.y])
			host.lifestyle.close_panel()
			await process_frame
		host.save.free_play = false
	# Check conditional opening choices through actual dialogue, including progress.
	host.save.quests = {}
	host.content.spawn_npcs()
	host.content.open_talk("nell_calder")
	check(host.content.talk.get_child(1).text.contains("wildlife photo album"), "Nell offers available field assignment immediately")
	check(host.content.talk.get_child_count() == 4, "opening conversation stays at three choices")
	host.content.choose(0)
	check(host.content.talk.get_child(1).text.contains("field assignment"), "opening offer leads straight to clear acceptance")
	host.content.choose(0)
	check(host.save.quests.has("q_world_reedy_field_notes"), "real dialogue choice starts new field assignment")
	host.content.show_node("start")
	check(host.content.talk.get_child(1).text.contains("Help me"), "opening slot becomes guidance during field assignment")
	host.content.close_talk()
	# Rotation of an already-open layout keeps a usable grid and adaptive footer.
	host.save.quests = {"q_knox_district":{"step":0,"n":0}}
	module._open_activity("q_knox_district",0)
	for shape in [Vector2i(720,1280), Vector2i(1280,720)]:
		DisplayServer.window_set_size(shape)
		root.size = shape
		await shot("layout-rotated-%dx%d" % [shape.x,shape.y])
		check(module.submit_button.get_parent().vertical == (shape.y > shape.x), "footer follows live rotation")
	print("B27_LAYOUT COMPLETE assertions=",assertions," failures=",failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
