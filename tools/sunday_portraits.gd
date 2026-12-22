extends SceneTree
## Render conversation and journal stamps straight from the game's dressed
## character models. Run on a display with the mobile renderer and -- --out=...
## Review the sheet before copying the images into res://sunday/portraits/.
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
	root.size = Vector2i(384,384)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.transparent_bg = true
	root.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("ffe9dc")
	camera.environment.ambient_light_energy = .82
	for angle in [Vector3(-41,146,0),Vector3(-26,-35,0)]:
		var light := DirectionalLight3D.new()
		root.add_child(light)
		light.rotation_degrees = angle
		light.light_color = Color("fff0d8")
		light.light_energy = .88 if angle.y>0 else .92
	var people: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var frame = load("res://ui/conversation.gd").new()
	var town = load("res://content/content.gd")
	var sunday: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://sunday/greenville.json")).people
	# Hold the eyes open for the shutter. This material is local to the tool.
	var photo := ShaderMaterial.new()
	photo.shader = Shader.new()
	photo.shader.code = FileAccess.get_file_as_string("res://assets/characters/kit.gdshader").replace(",TIME,",",-1.,")
	var ids := {}
	for npc: Dictionary in people:
		var id: String = npc.id
		assert(not ids.has(id))
		ids[id] = true
		if sunday.has(id):
			var neighbor = preload("res://sunday/neighbors.gd").new()
			root.add_child(neighbor)
			neighbor.make(sunday[id])
			neighbor.expression_mat.set_shader_parameter("portrait",true)
			camera.size = 1.22
			camera.position = Vector3(-.76,1.83,3.2)
			camera.look_at(Vector3(0,1.486,0))
			await process_frame
			await RenderingServer.frame_post_draw
			if make_stamp(root.get_texture().get_image()).save_png(out.path_join(id+".png")) != OK:
				quit(1)
				return
			neighbor.free()
			continue
		var model: Node3D = town.npc_body(npc)
		for mi: MeshInstance3D in model.find_children("kit_body","MeshInstance3D",true,false):
			mi.material_override = photo
		var actor := Node3D.new()
		root.add_child(actor)
		actor.add_child(model)
		if model.has_meta("lod1"): actor.add_child(model.get_meta("lod1"))
		var ap: AnimationPlayer = model.get_meta("anim", null)
		if ap and ap.has_animation("idle"):
			ap.play("idle")
			ap.seek(.44, true)
			ap.pause()
		await process_frame
		var at: Vector3 = frame._speaker_head(actor) - Vector3.UP * .032
		camera.size = .704 if npc.age_band == "child" else .84
		camera.position = at + Vector3(.55,.27,-3.0)
		camera.look_at(at)
		await process_frame
		await RenderingServer.frame_post_draw
		var pic := root.get_texture().get_image()
		var stamp := make_stamp(pic)
		if stamp.save_png(out.path_join(id+".png")) != OK:
			quit(1)
			return
		actor.free()
	frame.free()
	print("PORTRAITS rendered=",ids.size())
	quit()

func make_stamp(pic: Image) -> Image:
	pic.convert(Image.FORMAT_RGBA8)
	var center := Vector2(pic.get_size())*.5
	for y in pic.get_height():
		for x in pic.get_width():
			var d := (Vector2(x+.5,y+.5)-center).length()/center.x
			var color := Color("ffdc8c").lerp(Color("ffa46e"),d*.51).blend(pic.get_pixel(x,y))
			if d>.94: color = Color("fff1cb")
			if d>1: color = Color.TRANSPARENT
			pic.set_pixel(x,y,color)
	pic.resize(128,128,Image.INTERPOLATE_LANCZOS)
	return pic
