extends SceneTree
func _initialize(): call_deferred("run")
func capture(name: String):
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b19-qa/"+name+".png")
func run():
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host.save.new_slot = true
	host.save.quests = {}
	host.save.done = []
	host.save.story_completed = []
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	host.get_node("World").visible = true
	var p: Node = host.me()
	for i in 30: await physics_frame
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	var mike: Node3D = host.content.npcs.main_st_mike
	p.cam.global_position = p.position + Vector3(4,3.2,5)
	p.cam.look_at(mike.position+Vector3.UP)
	p.cam.make_current()
	await capture("mission-deck")
	root.size = Vector2i(720,1280)
	await capture("mission-portrait")
	host.save.done = ["q_mike_pizza"]
	host.save.story_completed = ["q_mike_pizza"]
	host.save.quests = {}
	host.content.spawn_npcs()
	p.position = host.content.npcs.steve_eager.position + Vector3(0,0,2)
	host.content.start_quest("q_steve_concert")
	await process_frame
	await capture("concert-portrait")
	host.lifestyle.end_story_concert()
	host.lifestyle.close_panel()
	root.size = Vector2i(1280,800)
	await process_frame
	host.lifestyle.start_story_concert("q_steve_concert")
	await capture("concert-deck")
	host.lifestyle.end_story_concert()
	await process_frame
	print("B19_RENDER COMPLETE")
	quit()
