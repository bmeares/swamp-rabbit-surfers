extends SceneTree
func _initialize(): call_deferred("run")
func capture(file):
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/b20-qa/"+file+".png")
func run():
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host.save.quests = {}; host.save.story_completed = []; host.save.done = []
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	host.get_node("World").visible = true
	var p = host.me()
	p.set_physics_process(false)
	p.cam.make_current()
	host.lifestyle.shop()
	await capture("store-deck")
	root.size = Vector2i(720,1280)
	await capture("store-portrait")
	host.lifestyle.close_panel()
	host.content.open_talk("main_st_mike")
	await capture("conversation-portrait")
	host.content.close_talk()
	root.size = Vector2i(1280,800)
	host.save.quests.q_steve_concert = {"step":0,"n":0}
	host.lifestyle.start_story_concert("q_steve_concert")
	host.lifestyle.begin_story_song()
	host.lifestyle.backing.seek(30)
	await capture("concert-deck")
	root.size = Vector2i(720,1280)
	await capture("concert-portrait")
	host.lifestyle.end_story_concert()
	host.lifestyle.close_panel()
	var entry = host.lifestyle.store_entry()
	var at: Vector3 = host.ground(Vector2(entry.x,entry.z))
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP*2)
	print("REEDY_ENTRANCE ground=",at," support=",p.get_world_3d().direct_space_state.intersect_ray(ray))
	print("B20 RENDER COMPLETE")
	quit()
