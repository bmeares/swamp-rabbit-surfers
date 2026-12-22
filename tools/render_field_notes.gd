extends SceneTree
## Render the field guide and activity miniatures from game assets.
## godot --path game -s ../tools/render_field_notes.gd -- --out=/tmp/guide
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
	root.size = Vector2i(896,896)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.transparent_bg = true
	# Give the global effects one frame to initialize before the first
	# study and isolate the still life from the outdoor particle layers.
	for layer in root.get_children():
		if layer is Node3D: layer.hide()
	for i in 3: await process_frame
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
		light.light_cull_mask=0xfffff
		light.layers=1|1<<2
		light.light_energy = .59 if angle.y>0 else .63

	if not "--wildlife" in OS.get_cmdline_user_args():
		await activities(camera,out)
	if "--outings" in OS.get_cmdline_user_args():
		quit()
		return
	for record in load("res://world/wildlife.gd").SPECIES:
		var key:String = record.id
		var kind:String = {"turtle":"turtle_on_log"}.get(key,key)
		var animal:Node3D = load("res://assets/v2/wildlife/%s.glb"%kind).instantiate() if key!="dog" else two_dogs()
		root.add_child(animal)
		var clip := animal.find_children("*","AnimationPlayer",true,false)
		if clip:
			var player:AnimationPlayer=clip[0]
			print("ANIMAL ",key," ",player.get_animation_list())
			for pose in ["sit","alert","idle","perch","stand","swim","flutter","fly","nibble"]:
				if player.has_animation(pose):
					player.play(pose)
					player.seek(.18,true)
					player.pause()
					break
		await process_frame
		var box:=AABB()
		for mesh in animal.find_children("*","MeshInstance3D",true,false):
			var a:AABB=mesh.global_transform*mesh.get_aabb()
			box=a if not box.has_volume() else box.merge(a)
		print("SIZE ",key," ",box)
		var focus:=box.get_center()
		var radius:=maxf(box.size.length(),.13)
		camera.size = radius*1.17
		var from := Vector3(-.5,.2,-1.) if key=="dog" else Vector3(.85,1.2 if key.begins_with("butterfly") else .32,-.71)
		camera.position = focus + from.normalized() * maxf(.6,radius*2.)
		camera.look_at(focus)
		await photograph(camera,out,key)
		animal.free()
	quit()

# The hound, and next to it the state dog that its page tells about.
func two_dogs() -> Node3D:
	var both := Node3D.new()
	for row in [["dog",Vector3(-.14,0,-.02),.02],["dog_boykin",Vector3(.17,0,.05),.30]]:
		var dog:Node3D = load("res://assets/v2/wildlife/%s.glb"%row[0]).instantiate()
		both.add_child(dog)
		dog.position = row[1]
		dog.rotation.y = row[2]
		var player:AnimationPlayer = dog.find_children("*","AnimationPlayer",true,false)[0]
		player.play("sit")
		player.seek(.3,true)
		player.pause()
	return both

func photograph(camera:Camera3D,out:String,key:String):
	for tries in 6:
		await process_frame
		await RenderingServer.frame_post_draw
		var pic:=root.get_texture().get_image()
		pic.convert(Image.FORMAT_RGBA8)
		var rect:=pic.get_used_rect()
		if not rect.has_area():
			camera.size *= 2.0
			continue
		if not Rect2i(Vector2i.ONE*4,pic.get_size()-Vector2i.ONE*8).encloses(rect):
			camera.size *= 1.38
			continue
		var cut:=pic.get_region(rect)
		var scale:=296./maxf(rect.size.x,rect.size.y)
		cut.fix_alpha_edges()
		cut.resize(roundi(rect.size.x*scale),roundi(rect.size.y*scale),Image.INTERPOLATE_LANCZOS)
		var result:=Image.create_empty(320,320,false,Image.FORMAT_RGBA8)
		result.blit_rect(cut,Rect2i(Vector2i.ZERO,cut.get_size()),(result.get_size()-cut.get_size())/2)
		result.fix_alpha_edges()
		result.resize(232,232,Image.INTERPOLATE_BILINEAR)
		if result.save_png(out.path_join(key+".png")) == OK: return
		break
	push_error("Empty or clipped field guide render " + key)
	quit(1)

func activities(camera:Camera3D,out:String):
	for key in ["campus","mouse","chimes","river_ride","trolley","architecture","zoo","walk","flyball","food","coffee","festival","garden"]:
		if "--campus" in OS.get_cmdline_user_args() and key!="campus":continue
		if "--mary" in OS.get_cmdline_user_args() and key!="river_ride": continue
		if "--chimes" in OS.get_cmdline_user_args() and key!="chimes": continue
		if "--shoes" in OS.get_cmdline_user_args() and key!="walk": continue
		var item:Node3D
		var span:=3.1
		var center:=Vector3.ZERO
		var eye:=Vector3(-.526,.422,1.)
		match key:
			"river_ride":
				item = load("res://content/river_cyclist.gd").new()
				var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"))
				var mary = data.npcs.filter(func(n): return n.id=="mary_mcgowan").front()
				item.build(load("res://content/content.gd").npc_body(mary))
				center = Vector3(0.,1.,-.04)
				eye = Vector3(-1.34,.38,-1.)
				span = 2.56
			"mouse":
				item=Node3D.new()
				var troupe=load("res://world/main_mice.gd")
				var family:Node=load(troupe.MODEL).instantiate()
				var mouse:=MeshInstance3D.new()
				mouse.mesh=family.find_child("mouse_1",true,false).mesh
				item.add_child(mouse)
				mouse.scale=Vector3.ONE*troupe.HUNT_SCALE
				center=mouse.mesh.get_aabb().get_center()*troupe.HUNT_SCALE
				span=mouse.mesh.get_aabb().size.length()*troupe.HUNT_SCALE*1.4
				family.free()
				eye=Vector3(.863,.56,-1.)
			"trolley","architecture","campus":
				var site: String="vehicles/trolley" if key=="trolley" else "landmarks/lanneau_norwood_funderburk_house"
				if key=="campus":site="landmarks/hughes_main_library"
				item=load("res://assets/v2/"+site+".glb").instantiate()
				eye = Vector3(1.18,.419,-.724) if key=="trolley" else Vector3(.52,.38,-1.)
				var bounds:=AABB()
				for node in item.find_children("*","MeshInstance3D",true,false):
					var b:AABB=node.transform*node.mesh.get_aabb()
					bounds=b if not bounds.has_volume() else bounds.merge(b)
				center=bounds.get_center()
				span=bounds.size.length()*1.14
				if key=="campus":
					eye=Vector3(.49,.556,-1.)
					camera.cull_mask=1<<2
					for m in item.find_children("*","MeshInstance3D",true,false): m.layers=1<<2
			_:
				item=load("res://../tools/field_models.gd").new()
				item.build(key)
				if key == "chimes":
					eye=Vector3(-.428,1.42,1.)
					span=2.989
					center=Vector3(0.,.118,.112)
				if key == "walk": eye=Vector3(.746,.77,1.)
				if key == "zoo": eye=Vector3(.511,.183,1.)
				if key == "food":eye=Vector3(.361,1.21,1.)
				if key == "coffee":eye=Vector3(-.268,.861,1.)
				if key == "flyball":eye=Vector3(.035,.145,1.)
				if key == "garden":eye=Vector3(.388,.341,1.)
		root.add_child(item)
		if key=="river_ride":
			for i in 45: item.ride(.02,.088,-.054,.47)
		camera.size=span
		camera.position=center+eye.normalized()*span*1.24
		camera.look_at(center)
		await photograph(camera,out,key)
		camera.cull_mask=0xfffff
		item.free()
