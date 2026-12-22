extends SceneTree
func _initialize():
	call_deferred("run")

func run():
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1200)
	root.msaa_3d = Viewport.MSAA_4X
	var ride = load("res://sunday/ride.gd").new()
	root.add_child(ride)
	for face in ride.find_children("Face","MeshInstance3D",true,false):
		face.material_override.set_shader_parameter("portrait",true)
	for s in ride.valley.stops: print(s.id," ",s.d," ",s.root)
	if "--play-menu" in OS.get_cmdline_user_args():
		ride.set_process(false)
		ride.heading = -1
		ride.update_view(0)
		var focus: Vector3 = ride.bike.position + Vector3.UP * .96
		var cam: Camera3D = ride.camera
		cam.fov = 38.
		cam.environment.adjustment_contrast = 1.19
		cam.environment.adjustment_saturation = 1.26
		cam.environment.ambient_light_energy = .42
		for row in [
				["bridge", Vector3(-2.18,1.12,3.25),Vector3(-1.12,.09,-.82)],
				["water", Vector3(-.85,.65,4.09),Vector3(-1.04,.046,-.36)],
				["spring", Vector3(1.76,1.16,3.9),Vector3(-1.25,.11,.46)],
				["sun", Vector3(2.86,.538,2.9),Vector3(-.95,.04,.54)],
				["title", Vector3(2.66,.926,3.9),Vector3(-.98,.04,.5)],
				["glass", Vector3(2.08,.882,4.15),Vector3(-.95,.04,.46)],
				["arch", Vector3(.72,.64,4.13),Vector3(-.96,.053,.065)],
			]:
			cam.position = focus+row[1]
			cam.look_at(focus+row[2])
			ride.bounce.position = focus+(cam.position-focus).normalized()*1.86+Vector3.UP*1.43
			for f in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].trim_prefix("--out=")+"/"+row[0]+".png")
		quit()
		return
	var title_only := "--title-only" in OS.get_cmdline_user_args()
	for spot in ["title","bridge","main","park","cafe"]:
		if spot!="title" and title_only: break
		if spot == "bridge": ride.active = true
		if spot == "main": ride.d = ride.valley.stops[3].d-4
		if spot == "park": ride.d = ride.valley.stops[8].d-5
		if spot == "cafe": ride.d = ride.valley.length-6
		ride.update_view(0)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].trim_prefix("--out=")+"/"+spot+".png")
	quit()
