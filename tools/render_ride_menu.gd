extends "res://../tools/render_festival.gd"
## Full-bleed Play pages photographed in the Godot city. Reserve the left
## third of each frame for the controls. No scene loads on menu navigation.
## godot --path game -s ../tools/render_ride_menu.gd -- --out=/tmp/menu
func run():
	for a in args:
		if a.begins_with("--out="): out=a.trim_prefix("--out=")
	mini = "--proof" in args
	if out=="" or DisplayServer.get_name()=="headless": quit(2);return
	DirAccess.make_dir_recursive_absolute(out)
	player_script=load("res://player/player.gd")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,800) if mini else Vector2i(2560,1600)
	root.disable_3d=true
	root.msaa_3d=Viewport.MSAA_4X
	light=load("res://world/env.gd").new()
	root.add_child(light)
	light.apply("Ultra")
	camera=Camera3D.new()
	root.add_child(camera)
	camera.far=485.
	camera.near=.05
	city=load("res://world/world_builder.gd").new()
	city.name="World"
	city.force_quality="Ultra"
	city.stream_focus=Vector2(138,-598)
	root.add_child(city)
	city.set_quality("Ultra")
	city.apply_season("spring")
	if root.has_node("Crowd"): root.get_node("Crowd").hide()
	await arrive(Vector2(138,-598))
	await pizzeria()
	if not "--shop" in args:
		await arrive(Vector2(114,-360))
		await race()
		await arrive(Vector2(9,116))
		await rubber_ducks()
	root.disable_3d=true
	foreground.queue_free()
	city.queue_free()
	for i in 3: await process_frame
	quit()

func shot_set(tag: String, shots: Array):
	if tag != "river": studio.finish()
	root.disable_3d=false
	for i in shots.size():
		var pos: Vector3=shots[i][0]
		var aim: Vector3=shots[i][1]
		camera.near = .05
		camera.position=foreground.to_global(pos)
		camera.look_at(foreground.to_global(aim))
		camera.fov=shots[i][2]
		camera.attributes.dof_blur_far_distance=pos.distance_to(aim)+1.5
		camera.attributes.dof_blur_amount=.059
		for frame in 9: await process_frame
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if not mini: img.resize(1920,1200,Image.INTERPOLATE_LANCZOS)
		assert(img.save_png(out.path_join("%s%d.png"%[tag,i]))==OK)
		print("MENU PHOTO ",tag,i)
	root.disable_3d=true

func stamp(words:String, p:Vector3, h: float, serif := false):
	var sign:=Label3D.new()
	sign.text=words
	var fonts=preload("res://ui/ui_fonts.gd")
	sign.font=fonts.heading() if serif else fonts.bold()
	sign.pixel_size=h/96.
	sign.font_size=96
	sign.position=p
	sign.modulate=CREAM
	sign.outline_size=0
	foreground.add_child(sign)

func pizzeria():
	var target:=floor_at(138.205,-597.914,.149)
	var forward:Vector3 = Basis(U,2.77731)*Vector3.FORWARD
	set_scene(target,forward,Vector3(.42,1.48,7.49),Vector3(0.,1.42,1.37),27.,15.6)
	var shop:=MeshInstance3D.new()
	shop.mesh=load("res://world/market/pizzeria.res")
	foreground.add_child(shop)
	stamp("Belladina’s",Vector3(0,3.914,.225),.477,true)
	stamp("P I Z Z E R I A",Vector3(0,3.162,.228),.241)
	stamp("OPEN",Vector3(-.432,1.591,.33),.15)
	var mike:=preload("res://sunday/neighbors.gd").new()
	foreground.add_child(mike)
	var cast: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://sunday/greenville.json")).people
	mike.make(cast.main_st_mike)
	mike.position=Vector3(.282,.05,1.272)
	mike.rotation.y=.439
	mike.head_pivot.rotation=Vector3(.053,.138,-.061)
	mike.expression_mat.set_shader_parameter("portrait",true)
	# The takeaway pizza on Mike's outdoor counter.
	var center:=Vector3(.29,0,1.962)
	var wood:=Color("aa6035").srgb_to_linear()
	studio.box(center+U*.742,Vector3(1.44,.112,.586),wood)
	for side in [-1,1]:
		studio.box(center+R*.595*side+U*.306,Vector3(.095,.784,.411),wood)
	studio.box(center+U*.925,Vector3(1.23,.236,.513),Color("f0c481").srgb_to_linear())
	for i in 3:
		var p: Vector3=center+Vector3(-.314,-.065+i*.095,.023)
		studio.box(p+U*.915,Vector3(.62,.096,.546),Color("fff0c8").srgb_to_linear())
		studio.box(p+U*.965,Vector3(.634,.028,.56),Color("c13725").srgb_to_linear())
		for j in 9: studio.box(p+Vector3(-.281+.071*j,.921,.279),Vector3(.036,.044,.012),Color("b03529").srgb_to_linear())
	studio.ball(center+Vector3(.344,1.142,.04),Vector3(.256,.183,.232),Color("428553").srgb_to_linear())
	for j in 9:
		var p: Vector3 = center+Vector3(.35+cos(j*2.4)*.184,1.192+(j%3)*.044,.054+sin(j*2.4)*.163)
		studio.ball(p,Vector3(.078,.079,.079),Color("e1532d").srgb_to_linear())
	sitter=1
	actor(Vector3(1.884,.06,2.186),-1.11,"","pedal",.26,2,.02,true)
	# The street tree between the lens and the shop still casts its shadow.
	# Keep every other instance for the street and river shots below.
	var street := {}
	for node in city.find_children("*", "MultiMeshInstance3D", true, false):
		if node.visible and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			street[node] = node.cast_shadow
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	await shot_set("story",[
		[Vector3(.46,1.616,6.586),Vector3(.028,1.204,1.401),32.],
		[Vector3(-.6,1.71,7.197),Vector3(.021,1.224,1.468),33.],
		[Vector3(2.6,1.114,6.99),Vector3(-.193,1.342,1.344),30.],
		[Vector3(1.15,1.428,7.32),Vector3(.017,1.935,1.368),42.],
		[Vector3(1.15,1.428,7.66),Vector3(-.415,1.826,1.368),42.],
		[Vector3(.56,1.34,7.79),Vector3(-.47,1.88,1.48),41.6],
		[Vector3(-2.2,1.291,6.712),Vector3(.04,1.086,1.63),31.]])

	for node in street:
		if is_instance_valid(node): node.cast_shadow = street[node]

func race():
	set_scene(floor_at(109,-350,.06),Vector3(.4,0,-1.),Vector3(0,1.05,4.81),U*1.12,34.,16.0)
	for i in range(-9,8):
		for j in 2:
			stripe(.51*i,.047,-1.62-.51*j,.51,.03,.51,NAVY if (i+j)%2 else CREAM)
	string_flags(Vector3(-6.5,3.7,-3.1),Vector3(4.8,3.75,-3.1),16)
	sitter=1
	actor(Vector3(-.63,0,0),.86,"","pedal",.26,1,-.05,true)
	actor(Vector3(.995,.02,-1.13),.625,"","pedal",.64,4,.07,true)
	await shot_set("party",[
		[Vector3(-1.18,1.07,4.97),Vector3(-.89,1.091,0.),34.],
		[Vector3(-1.47,.794,5.503),Vector3(-1.05,1.18,-.3),29.5],
		[Vector3(-.148,.784,5.305),Vector3(-.972,1.086,-.23),29.48]])

func rubber_ducks():
	await derby()
	await shot_set("river",[
		[Vector3(-1.89,.755,4.1),Vector3(-1.9,.385,0.),41.],
		[Vector3(-.79,.94,4.76),Vector3(-1.47,.735,-.24),35.1]])
