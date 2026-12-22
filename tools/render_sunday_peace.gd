# Godot 4.8. Run against a disposable project copy after import, with a
# fresh XDG_DATA_HOME. Pass an existing absolute output directory after --.
# Captures the normal game, its streamed landmark, pooled lights and terrain.
extends SceneTree

var dest = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else ""
var camera = Camera3D.new()
var pc: Transform3D
var host

func _initialize():
	run.call_deferred()

func shot(tag, eye, look, lens):
	camera.fov=lens
	camera.look_at_from_position(pc*eye,pc*look)
	camera.reset_physics_interpolation()
	# The host loop is paused to keep the rider in frame. Forward the same
	# night factor as main._process_body after each camera or hour change.
	host.get_node("World").apply_night(host.env.night, camera.global_position)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	print(tag," ",pc*eye," facing ",pc*look)
	if root.get_texture().get_image().save_png(dest.path_join(tag+".png")) != OK:
		quit(4)

func run():
	if not dest.is_absolute_path() or not DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	for i in 8: await process_frame
	host.save.new_slot=true
	host.save.position=[-54.2,11.0,-274.0]
	host.save.free_play=true
	host.save.calendar_month=4
	host.save.time={"hour":10.167,"season":"spring","day":0}
	await host.begin(false)
	if not is_instance_valid(host.me()):
		push_error("Could not finish loading the game")
		quit(5)
		return
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1280,800)
	var wm=host.get_node("World")
	pc=wm.landmarks.peace_center.global_transform
	print("PEACE ",pc)
	for z in [-35,-32,-30,-26,-24,-22,-19,-18,-12,0,14,26,33]:
		var line=[]
		for x in [-35,-33,-29,-24,-19,-14,-9.5,-5,0,10,19,25,29,33,36]:
			var g = pc*Vector3(x,0,z)
			line.append("%.2f" % [wm.terrain.height(g.x,g.z)-pc.origin.y])
		print("PEACE z=",z," ",line)
	var p=pc*Vector3(-17,0,-40)
	var q=Vector2(p.x,p.z)
	await host.teleport(host.ground(q,true)+Vector3.UP*.08,true)
	wm.stream([q],148.)
	wm._dt_stream([q],true)
	for i in 32: await process_frame
	var found := false
	var counts = []
	for body in wm.landmarks.peace_center.find_children("*", "CollisionShape3D", true, false):
		if body.shape is ConcavePolygonShape3D:
			counts.append(body.shape.get_faces().size())
	counts.sort()
	print("PEACE collision vertex counts ", counts)
	for vis in wm.landmarks.peace_center.find_children("*", "MeshInstance3D", true, false):
		if vis.name == "peace_center":
			found = true
			print("PEACE visible ",vis.get_aabb()," material ",vis.get_active_material(0))
			assert(vis.get_aabb().size.is_equal_approx(Vector3(74,27.692,70)))
			assert(vis.mesh.get_surface_count()==1)
			assert(vis.get_active_material(0).vertex_color_use_as_albedo)
	if not found or counts != [6,36,36,1140]:
		push_error("Expected a loaded Peace Center with four collision meshes")
		quit(3)
		return
	host.set_process(false)
	host.set_physics_process(false)
	var bike=host.me()
	bike.set_physics_process(false)
	for l in root.find_children("*","CanvasLayer",true,false):
		l.set_process(false)
		l.hide()
	root.add_child(camera)
	camera.process_mode=Node.PROCESS_MODE_ALWAYS
	camera.current=true
	camera.far=600.
	host.env.frozen=true
	host.env.set_hour(11.4)
	await shot("far",Vector3(-25,39,-101),Vector3(0,7,-7),30)
	await shot("ride",Vector3(-18,4.2,-47),Vector3(-10,7,-16),58)
	bike.hide()
	await shot("main",Vector3(13,4,-54),Vector3(0,10,-11),49)
	await shot("entry",Vector3(-16,2.9,-27),Vector3(-9.5,3,-18),48)
	await shot("approach",Vector3(-31,3,-40),Vector3(-6,8,-12),48)
	await shot("riverside",Vector3(-62,10,38),Vector3(0,8,2),32)
	await shot("walk",Vector3(-35,1.7,22),Vector3(-24,4,4),58)
	await shot("terrace",Vector3(-55,1,-10),Vector3(-20,7,5),51)
	await shot("lawn",Vector3(-9,10,60),Vector3(0,8,23),47)
	await shot("stage",Vector3(-17,3,44),Vector3(0,6,24),48)
	await shot("posters",Vector3(3,3.1,-27.5),Vector3(3,3.1,-18),49)
	await shot("riverwide",Vector3(-75,24,26),Vector3(-12,8,6),38)
	await shot("boxoffice",Vector3(-33,1.8,1),Vector3(-25,1.8,-2),44)
	await shot("seats",Vector3(-22,2.3,-28),Vector3(-19,1.34,-24),56)
	await shot("roof",Vector3(48,64,-55),Vector3(0,4,0),55)
	host.env.set_hour(21.1)
	for i in 12: await process_frame
	await shot("night",Vector3(-19,4,-40),Vector3(-4,8,-13),52)
	await shot("doors",Vector3(-12,2.3,-24),Vector3(-9.5,2.2,-18),56)
	await shot("evening",Vector3(-48,3,40),Vector3(-15,8,4),47)
	host.queue_free()
	camera.queue_free()
	for i in 3: await process_frame
	quit()
