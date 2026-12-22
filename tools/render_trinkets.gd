extends SceneTree
## Bake the six collection models at 256 px, ready to place on paper.
func _initialize():
	render.call_deferred()

func render():
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		push_error("Provide --out and a rendered viewport.")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(512,512)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.transparent_bg = true
	root.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("ffe9dc")
	camera.environment.ambient_light_energy = .58
	for angle in [Vector3(-41,146,0),Vector3(-26,-35,0)]:
		var light := DirectionalLight3D.new()
		root.add_child(light)
		light.rotation_degrees = angle
		light.light_color = Color("fff0d8")
		light.light_energy = .59 if angle.y>0 else .63
	var trinkets = preload("res://ui/trinkets.gd")
	for key in trinkets.DIVIDERS.values():
		var item: Node3D = trinkets.new()
		item.assemble(key)
		root.add_child(item)
		camera.size = 2.24 if key == "bicycle" else 1.97
		camera.position = Vector3(-.84 if key != "rabbit" else .45, 1.48 if key == "hat" else .81,3.0)
		camera.look_at(Vector3.ZERO)
		await process_frame
		await RenderingServer.frame_post_draw
		var pic := root.get_texture().get_image()
		pic.convert(Image.FORMAT_RGBA8)
		pic.resize(256,256,Image.INTERPOLATE_BILINEAR)
		pic.fix_alpha_edges()
		if pic.save_png(out.path_join(str(key)+".png")) != OK:
			quit(1)
			return
		item.free()
	print("Rendered all six collection dividers.")
	quit()
