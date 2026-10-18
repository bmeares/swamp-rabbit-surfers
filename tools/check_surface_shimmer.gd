extends SceneTree
# Small native GPU fixture: moving subpixel road paint and night windows.
# Also runs in a standalone project containing the production shaders/globals.
var output := "/tmp/srs-surface-shimmer"

func _initialize(): call_deferred("run")

func viewport() -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(320, 256)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 1.0
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	view.add_child(env)
	return view

func road(view: SubViewport, reference := false):
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(-4,0,0),Vector3(4,0,-400),Vector3(4,0,0),Vector3(-4,0,0),Vector3(-4,0,-400),Vector3(4,0,-400)]:
		mesh.set_color(Color(0,2.0/255.0,1.0/255.0,0))
		mesh.set_normal(Vector3.UP)
		mesh.set_uv(Vector2(-v.z,(v.x+4.0)/8.0))
		mesh.set_uv2(Vector2(1,8))
		mesh.add_vertex(v)
	var node := MeshInstance3D.new()
	node.mesh = mesh.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/reference_road.gdshader" if reference and ResourceLoader.exists("res://world/reference_road.gdshader") else "res://world/road.gdshader")
	var image := Image.create_empty(512,512,false,Image.FORMAT_RGBA8)
	image.fill(Color(0.38,0.38,0.38))
	image.generate_mipmaps()
	mat.set_shader_parameter("atlas",ImageTexture.create_from_image(image))
	node.material_override = mat
	view.add_child(node)

func windows(view: SubViewport, reference := false):
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(400,400,1)
	node.mesh = box
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color(0.08,0.08,0.08)
	node.material_override = wall
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/reference_windows.gdshader" if reference and ResourceLoader.exists("res://world/reference_windows.gdshader") else "res://world/windows.gdshader")
	node.material_overlay = mat
	view.add_child(node)

func run():
	if DisplayServer.get_name() == "headless":
		quit(77)
		return
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(output)
	RenderingServer.global_shader_parameter_set("night",1.0)
	var result := {}
	for kind in ["road","windows"]:
		var view := viewport()
		var reference := viewport()
		reference.size = view.size * 4
		if kind == "road": road(view)
		else: windows(view)
		if kind == "road": road(reference,true)
		else: windows(reference,true)
		var cam := Camera3D.new()
		view.add_child(cam)
		cam.far = 2000
		cam.make_current()
		var ref_cam := Camera3D.new()
		reference.add_child(ref_cam)
		ref_cam.far = cam.far
		ref_cam.make_current()
		var samples := []
		var squared_error := 0.0
		var pixel_count := 0
		for i in 16:
			var shift := float(i)/15.0
			if kind == "road": cam.look_at_from_position(Vector3(shift*0.3,1.7,0),Vector3(shift*0.3,0,-100))
			else: cam.look_at_from_position(Vector3(shift*3.0,0,100),Vector3(shift*3.0,0,0))
			ref_cam.transform = cam.transform
			# Let asynchronous shader preparation finish before sampling the first
			# frame; a newly created viewport can otherwise save a blank image.
			if i == 0:
				for warmup in 32: await process_frame
			for frame in 2: await process_frame
			await RenderingServer.frame_post_draw
			var pixels := view.get_texture().get_image()
			var truth := reference.get_texture().get_image()
			var energy := 0.0
			for y in range(126,146) if kind == "road" else range(64,192):
				for x in range(128,192) if kind == "road" else range(64,256):
					var c := pixels.get_pixel(x,y)
					energy += maxf(0.0,c.r-c.b)
					var expected := Color(0,0,0)
					for sy in 4:
						for sx in 4: expected += truth.get_pixel(x*4+sx,y*4+sy).srgb_to_linear()/16.0
					var actual := c.srgb_to_linear()
					squared_error += pow((actual.r-actual.b)-(expected.r-expected.b),2)
					pixel_count += 1
			samples.append(energy)
			if i == 0: pixels.save_png(output.path_join(kind+".png"))
		var mean := 0.0
		for value in samples: mean += value/samples.size()
		if mean <= 0.0:
			push_error("No visible test surface: "+kind)
			quit(1)
			return
		var variance := 0.0
		for value in samples: variance += pow(value-mean,2)/samples.size()
		result[kind] = {"mean":mean,"cv":sqrt(variance)/maxf(mean,0.0001),"reference_rms":sqrt(squared_error/pixel_count),"samples":samples}
		view.queue_free()
		reference.queue_free()
		await process_frame
	FileAccess.open(output.path_join("result.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("SURFACE_SHIMMER ",JSON.stringify(result))
	quit()
