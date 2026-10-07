extends SceneTree
var host:Node
func _initialize():call_deferred("run")
func capture(name:String):
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("../build/b22-qa/"+name+".png")
	print("CAPTURE ",name)
func run():
	DisplayServer.window_set_size(Vector2i(720,1280));root.size=Vector2i(720,1280)
	load("res://world/env.gd").save_quality("Basic")
	host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
	host._offline();await process_frame;host.menus.hide_title();root.disable_3d=false
	var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
	var life=host.lifestyle
	host.save.quests={"q_steve_concert":{"step":0,"n":0}}
	life.start_story_concert("q_steve_concert");life.set_process(false);life.backing.stop();life.concert_time=33
	await capture("concert-holds-portrait")
	life.end_story_concert();life.close_panel();await process_frame
	host.save.quests={"q_mary_parade":{"step":0,"n":0}}
	life.start_story_parade("skates");life.panel.set_process(false);life.panel.elapsed=18;life.panel._process(0)
	await capture("parade-variety-portrait")
	DisplayServer.window_set_size(Vector2i(1280,800));root.size=Vector2i(1280,800)
	await capture("parade-variety-deck")
	life.end_story_concert();life.close_panel();await process_frame
	var w=host.get_node("World");w.show();host.content.show()
	life.guide.hide()
	for node in host.get_children():
		if node.get_script()==host.HUD:node.set_process(false);node.hide()
	var cam:=Camera3D.new();host.add_child(cam);cam.make_current()
	for site in [["one-city-plaza",Vector2(195,-708),Vector3(90,70,70)],["underpass-tree",Vector2(-27.2,-20.6),Vector3(16,8,18)]]:
		var focus:Vector2=site[1];w.stream([focus],-1);w.terrain.stream(focus)
		p.position=host.ground(focus);p.set_physics_process(false);p.hide()
		var aim:Vector3=w._plant_at(focus)+Vector3.UP*2
		cam.position=aim+site[2];cam.look_at(aim)
		for i in 100:await process_frame
		await capture(site[0])
	host.queue_free();await process_frame;quit()
