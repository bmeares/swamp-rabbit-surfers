extends SceneTree
var host: Node
func _initialize():call_deferred("run")
func capture(file:String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("../build/b21-qa/"+file+".png")
	print("CAPTURE ",file)
func shape(w:int,h:int):
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(w,h))
	root.size=Vector2i(w,h)
func run():
	shape(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	host=load("res://main.tscn").instantiate();root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d=false
	host.get_node("World").hide()
	var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
	var life=host.lifestyle
	life.shop();life.panel.category="Accessories";life.panel.refresh();life.panel.index=1;life.panel.refresh()
	await capture("helmet-store-deck")
	life.close_panel();await process_frame
	shape(720,1280)
	life.show_panel("Room to Grow · Alta Vista", "Which opening plan puts children first? Help Tina create a safe, welcoming daycare for every family in the neighborhood.")
	for text in ["Safe play space, trained carers and clear pickup arrangements", "Unsupervised rooms", "Traffic through the play area"]:life.button(text,func():pass)
	await capture("daycare-portrait")
	life.close_panel();await process_frame
	host.save.quests={"q_mary_parade":{"step":0,"n":0.0}}
	life.start_story_parade("skates")
	life.panel.elapsed=5.7;life.outdoor_stage.elapsed=4.5
	await capture("parade-portrait")
	shape(1280,800)
	life.panel.elapsed=6;life.panel.strike("twirl")
	await capture("parade-deck")
	life.end_story_concert();life.close_panel();await process_frame
	# Neutral studio, both front appearance and full silhouettes, no world cost.
	host.get_node("World").hide();host.content.hide();p.hide()
	var studio:=Node3D.new();root.add_child(studio);studio.position=Vector3(0,6000,0)
	life.guide.hide()
	for node in host.get_children():
		if node.get_script()==host.HUD: node.hide()
	var cam:=Camera3D.new();studio.add_child(cam);cam.position=Vector3(0,1.5,-5.3);cam.look_at(studio.global_position+Vector3(0,1,0));cam.make_current()
	var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("203d34");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_energy=1;env.ambient_light_color=Color.WHITE;cam.environment=env
	var light:=DirectionalLight3D.new();light.rotation=Vector3(-.7,.3,0);studio.add_child(light)
	var i:=0
	for id in ["shannon_lavrine","steve_eager","knox_white","tima_belge","mary_mcgowan"]:
		var body:Node3D=host.content.npc_body(host.content.npc(id))
		if body.has_meta("lod1"):body.get_meta("lod1").free()
		studio.add_child(body);body.position.x=(i-2)*1.35;i+=1
	await capture("story-npcs")
	host.queue_free();studio.queue_free();await process_frame;quit()
