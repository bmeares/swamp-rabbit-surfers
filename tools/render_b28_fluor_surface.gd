extends SceneTree
func _initialize(): call_deferred("run")
func run():
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280,720))
	root.size = Vector2i(1280,720)
	root.disable_3d = false
	var stage := Node3D.new()
	root.add_child(stage)
	var stadium: Node3D = load("res://assets/v2/landmarks/fluor_field.glb").instantiate()
	stage.add_child(stadium)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(4,4,51)
	camera.near = .5
	camera.far = 220
	camera.fov = 62
	camera.look_at(Vector3(0,1.2,33))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8daab5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff0d5")
	env.ambient_light_energy = .85
	camera.environment = env
	camera.make_current()
	for variant in ["normal","no-lod","flat"]:
		var field: MeshInstance3D = stadium.find_child("playing_surface",true,false)
		if variant != "normal": field.lod_bias = 128
		if variant == "flat":
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("467038")
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			field.material_override = material
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b28-batting-qa/surface-"+variant+".png")
	quit()
