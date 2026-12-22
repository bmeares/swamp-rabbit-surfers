extends SceneTree
## Photograph the shipped Greenville world with the gameplay camera and player.
## godot --path game -s ../tools/render_postcards.gd -- --out=/tmp/srs [--scout] [--unity] [--seasons]

var city
var season := "spring"
var light
var camera: Camera3D
var out := ""
var rider_anchor := Vector2(.707,.874)
var foreground: Node3D
var flowers: MeshInstance3D
var args := OS.get_cmdline_user_args()

func _initialize():
	# This photo rig has no Main.ground(). Standalone event previews would
	# place December's parade at the default test elevation (sea level).
	if root.has_node("Events"):
		root.get_node("Events").set_process(false)
		root.get_node("Events").root3d.hide()
	run.call_deferred()

func floor_at(x: float, z: float, height: float) -> Vector3:
	return Vector3(x, city.surface_y(Vector2(x,z)) + height, z)

func air(x: float, z: float, height: float) -> Vector3:
	return Vector3(x, city.terrain.height(x,z) + height, z)

func shoot(tag: String, at: Vector3, target: Vector3, fov: float, hour: float, cyclist := 0.0):
	if foreground: foreground.free()
	foreground=Node3D.new()
	root.add_child(foreground)
	light.load_state({"hour": hour, "frozen": true, "season": season})
	camera.fov = fov
	camera.global_position = at
	camera.look_at(target)
	light.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.sun.directional_shadow_max_distance = 134.
	light.sun.directional_shadow_split_1 = .058
	light.sun.directional_shadow_split_2 = .19
	light.sun.directional_shadow_split_3 = .46
	light.sun.shadow_opacity=.86
	light.sun.light_angular_distance=.65
	# A slightly longer exposure in the shade, using the same spring sky
	# and sunset grade as the game. Keep the background gently out of focus.
	var sky: Environment=light.world_env.environment.duplicate()
	sky.ambient_light_energy*=.68
	sky.adjustment_saturation=1.18
	sky.adjustment_contrast=1.14
	sky.ssao_enabled = true
	sky.ssao_intensity=2.4
	sky.ssao_radius=1.49
	sky.fog_density*=1.6
	sky.ssr_enabled=false
	camera.environment=sky
	var lens: CameraAttributesPractical=light.world_env.camera_attributes.duplicate()
	lens.dof_blur_far_enabled=cyclist>0.
	lens.dof_blur_far_distance=8.
	lens.dof_blur_far_transition=40.
	lens.dof_blur_amount=.018
	camera.attributes=lens
	light.sun.light_energy*=1.13
	if cyclist>0.: stage_ride(cyclist)
	if "--rides" in args or "--portraits" in args or ("--scout" not in args and "--seasons" not in args): overhang(cyclist>0.)
	root.disable_3d = false
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if "--seasons" in args: frame.resize(320,200,Image.INTERPOLATE_LANCZOS)
	var result := frame.save_png(out.path_join(tag + ".png"))
	print("POSTCARD ", tag, " at ", at, " to ", target, " ", frame.get_size())
	assert(result == OK)

func overhang(has_rider: bool):
	if flowers: flowers.free()
	var bush=preload("res://../tools/reedy_plants.gd").new(1188)
	# Small boughs away from the lens. Leave the bridge and the observation
	# tower readable across the open middle of the sky.
	for factor in [-1.,1.]:
		var x: Vector3 = Vector3.RIGHT*factor
		var y := Vector3.UP
		var z := Vector3.BACK
		var extent := .328 if factor>0 else .633
		for i in 6:
			var corner := x*1.93+y*(.64+.07*i)-z*.17
			var b := x*(1.56-extent*i/6.)+y*(.924+.097*i)
			if i==1: b=y*.735+x*1.632
			bush.dogwood(corner-z*i*.074,b-z*i*.053,.033+i*.0036,2)
		for i in 5:
			var tip := x*(1.53+i*.19)-y*1.195+z*.071
			bush.meadow(tip,.26+i*.053,13,7,i%4)
	if not has_rider:
		for i in 6:
			bush.meadow(Vector3(-1.45+.54*i,-1.23,-.05),.316,9,4,i%4)
	flowers=MeshInstance3D.new()
	flowers.mesh=bush.finish()
	flowers.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(flowers)
	if "--library" in args:
		# Keep the dogwoods in the corners on both the narrow cover and
		# Steam's 3.1:1 canvas, away from the rider and the bridge cables.
		flowers.scale.x = float(root.size.x)/root.size.y/1.6
	var depth := 2.85
	flowers.position.z=-depth
	flowers.scale *= depth*tan(deg_to_rad(camera.fov*.5))

func stage_ride(distance: float):
	var forward := -camera.global_basis.z
	var screen := Vector2(root.size)*rider_anchor
	var ray := camera.project_ray_normal(screen)
	var floor_pos := camera.position+ray*distance/ray.dot(forward)
	var axis := Basis().looking_at(Vector3(forward.x,0.,forward.z),Vector3.UP)
	foreground.global_transform=Transform3D(axis,floor_pos)
	var kit = load("res://sunday/workshop.gd").new()
	foreground.add_child(kit)
	kit.finish_type=.30
	for i in 56:
		var x := -8.+i*.238
		kit.box(Vector3(x,-.049,0),Vector3(.235,.096,4.45),Color(["af7541","ad7043","c58549","b17642"][i%4]).srgb_to_linear())
	kit.finish_type=1.
	var timber := Color("714129").srgb_to_linear()
	kit.box(Vector3(0.,.036,-1.94),Vector3(22.,.095,.17),timber)
	for x in [-8.,-5.25,-2.5,.25,3.,5.75]:
		kit.box(Vector3(x,.4,-1.94),Vector3(.153,1.1,.16),timber)
	for y in [.45,.915]:
		kit.box(Vector3(0.,y,-1.94),Vector3(22.,.102,.117),timber)
	# Troughs hang from the rear of the wood rail. Leave a wide, clear
	# opening in front of the cascade, between the two middle posts.
	var shrubs=preload("res://../tools/reedy_plants.gd").new(521)
	for i in [-2,-1,0,1]:
		if i==-1 and "--unity" not in args: continue
		var x: float = .25+(i+.5)*2.75
		kit.box(Vector3(x,.412,-2.171),Vector3(2.43,.327,.372),Color("385148").srgb_to_linear())
		kit.box(Vector3(x,.565,-2.167),Vector3(2.49,.052,.415),Color("41675b").srgb_to_linear())
		kit.box(Vector3(x,.523,-2.16),Vector3(2.451,.027,.419),Color("eaac51").srgb_to_linear())
		for j in [-1,1]:
			kit.box(Vector3(x+j*.91,.366,-2.163),Vector3(.052,.282,.447),timber)
		for j in 10:
			shrubs.meadow(Vector3(x-1.067+j*.229,.559,-2.195),.306+.174*absf(sin(j*4.03)),11,6,(j/3+i*2+5)%5)
	kit.finish()
	var artist := Node3D.new()
	foreground.add_child(artist)
	artist.basis=Basis.looking_at(Vector3(1,0,.208) if "--unity" in args else Vector3(.672,0.,.74),Vector3.UP)
	var Player=load("res://player/player.gd")
	var player=Player.new()
	player.name="2"
	player.appearance=Player.normalize({"build":"female","skin_tone":2,"hair":"bun","hair_colour":1,
			"face":"freckles","outfit":"rainshell","helmet_colour":1})
	player.mode="bike"
	artist.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.rider_anim.play("pedal")
	player.rider_anim.seek(.425 if "--unity" in args else .17,true)
	player.rider_anim.pause()
	player._post_visual(.016)
	player._animate(.016)
	player.rider_anim.pause()
	var head: int=player.rider_skel.find_bone("head")
	if head>=0:
		var current: Quaternion=player.rider_skel.get_bone_pose_rotation(head)
		player.rider_skel.set_bone_pose_rotation(head,current*Quaternion(Vector3.UP,-.24 if "--unity" in args else -.36))
	var edge := MeshInstance3D.new()
	edge.mesh=shrubs.finish()
	foreground.add_child(edge)
	var fill := OmniLight3D.new()
	foreground.add_child(fill)
	fill.position=Vector3(.85,2.6,1.7)
	fill.light_color=Color("ffe0b5")
	fill.light_energy=1.90
	fill.omni_range=4.9
	fill.omni_attenuation=1.2
	print("BIKE ",player.appearance," at ",floor_pos, " ground ",city.surface_y(Vector2(floor_pos.x,floor_pos.z)))

# Capture these at the target aspect ratio from the real scene. Steam
# applies a separate transparent logo to the hero after installation.
func library():
	for dims in [Vector2i(1200,1800),Vector2i(1840,860),Vector2i(3840,1240)]:
		root.size = dims
		for i in 4: await process_frame
		match dims.x:
			1200:
				rider_anchor = Vector2(.48,.907)
				await shoot("cover", Vector3(8.,-8.32,140.),Vector3(3.,-4.85,90.),48.,15.9,4.39)
				if "--options" in args:
					await shoot("cover_low",Vector3(10.,-7.47,137.),Vector3(7.,-5.8,90.),51.,15.95,4.09)
					await shoot("cover_sun",Vector3(12.,-9.8,134.),Vector3(5.,-4.55,90.),49.,9.75,4.13)
			1840:
				rider_anchor = Vector2(.728,.895)
				await shoot("capsule",Vector3(8.,-8.32,140.),Vector3(3.,-4.85,90.),48.,15.9,3.73)
			3840:
				rider_anchor = Vector2(.783,.919)
				await shoot("banner",Vector3(8.,-8.32,140.),Vector3(3.,-4.85,90.),48.,15.9,3.66)
				if "--options" in args:
					await shoot("banner_park",Vector3(9.,-7.9,131.),Vector3(8.,-6.65,84.),48.,15.9)

func scout_unity():
	await shoot("tower",floor_at(-1147.6,-629.9,1.8),floor_at(-1129.8,-607.1,10.),57.,16.35)
	await shoot("observation",air(-1150.,-640.,22.),air(-1129.,-607.,0.),51.,16.35)
	await shoot("bridges",floor_at(-1003.9,-662.8,1.8),floor_at(-1033.9,-644.9,3.),47.,15.)
	await shoot("play",floor_at(-945.2,-732.8,2.1),floor_at(-935.4,-759.2,1.6),50.,16.)
	await shoot("lawn",floor_at(-1069.8,-721.5,2.),floor_at(-1130.,-700.,3.),47.,16.)
	await shoot("full",air(-1172.,-660.,8.5),air(-1129.8,-607.1,21.),43.,17.)
	await shoot("aerial",air(-1156.,-842.,119.),air(-1100.,-704.,0.),60.,15.)
	await shoot("park",air(-1080.,-682.,2.),air(-1130.,-607.,14.),42.,14.)
	await shoot("river",air(-1100.,-698.,5.),air(-1130.,-607.,13.),37.,9.8)
	await shoot("trail",air(-1115.,-681.,2.),air(-1130.,-607.,13.),43.,16.)
	await shoot("ridge",air(-1202.,-589.,2.),air(-1130.,-607.,12.),52.,9.7)
	await shoot("west",air(-1190.,-624.,2.),air(-1130.,-607.,13.),45.,9.7)

func scout_falls():
	await shoot("deck",floor_at(-14.,104.,1.8),floor_at(21.,75.6,-2.),52.,15.)
	await shoot("below",floor_at(14.,128.,1.8),floor_at(21.,75.6,2.),52.,15.)
	await shoot("drone",air(-45.,165.,42.),air(18.,78.,0.),48.,16.5)
	await shoot("dji",air(40.,150.,30.),air(0.,80.,0.),46.,16.5)
	await shoot("bridge",air(5.,120.,22.),air(5.,85.,-8.),48.,15.)
	await shoot("lawn",floor_at(-70.,100.,1.8),floor_at(0.,95.6,4.),46.,15.)
	await shoot("south",floor_at(60.,160.,2.),floor_at(0.,95.6,3.),51.,15.)
	await shoot("plunge",floor_at(-5.,112.,1.6),floor_at(-10.,88.,0.),56.,15.)
	await shoot("liberty",air(8.,140.,6.),air(0.,90.,12.),51.,15.5)
	await shoot("upland",air(-58.,146.,18.),air(0.,94.,8.),43.,14.)
	await shoot("crown",air(58.,145.,16.),air(0.,94.,6.),43.,16.)
	await shoot("cafe",air(12.,20.,8.),air(0.,110.,4.),42.,16.)

func run():
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,800) if "--scout" in args else Vector2i(2560,1600)
	root.disable_3d = true
	light = load("res://world/env.gd").new()
	root.add_child(light)
	light.apply("Ultra")
	light.load_state({"season":"spring","hour":15.5,"frozen":true})
	root.msaa_3d = Viewport.MSAA_4X
	camera = Camera3D.new()
	root.add_child(camera)
	camera.far = 730.
	camera.near = .10
	var p := Vector2(-1127.,-656.) if "--unity" in args else Vector2(11.,110.)
	city = load("res://world/world_builder.gd").new()
	city.name = "World"
	city.stream_focus = p
	city.force_quality = "Ultra"
	city.set_detail_bubble(p, 210.)
	root.add_child(city)
	city.set_quality("Ultra")
	city.apply_season("spring")
	city.terrain.stream(p)
	var tile := Vector2i(floori(p.x/city.TILE),floori(p.y/city.TILE))
	if not city._built.has(tile): city._build_tile(tile)
	city.stream([p],120.)
	city._dt_stream([p],true)
	if root.has_node("Crowd"): root.get_node("Crowd").hide()
	if "--seasons" in args:
		for k in ["spring","summer","fall","winter"]:
			season=k
			city.apply_season(k)
			city._terrain_snow(.36 if k=="winter" else 0.)
			var hour: float = {"spring":10.25,"summer":16.55,"fall":14.75,"winter":12.7}[k]
			await shoot(k,Vector3(12.,-8.9,127.),Vector3(9.,-5.4,84.),55.,hour)
	elif "--library" in args:
		await library()
	elif "--portraits" in args or "--scout" not in args:
		if "--unity" in args:
			await shoot("poppy",Vector3(-1172.,10.15,-660.),Vector3(-1134.3,16.8,-607.1),50.,16.25,4.09)
			await shoot("oak",Vector3(-1201.,10.25,-591.),Vector3(-1130.,19.5,-610.),47.,15.25,4.23)
			await shoot("birch",Vector3(-1192.,9.76,-611.),Vector3(-1130.,20.,-609.),49.,14.8,4.14)
			await shoot("crossing",Vector3(-1004.,10.8,-663.),Vector3(-1030.,12.65,-643.),45.,14.2,4.36)
			await shoot("tower",Vector3(-1180.,11.,-661.),Vector3(-1133.8,15.7,-607.1),49.,15.3,4.)
		else:
			await shoot("liberty",Vector3(8.,-7.9,136.),Vector3(6.,-6.72,84.),52.,16.45)
			await shoot("cataract",Vector3(7.,-7.8,133.),Vector3(6.,-6.,83.),51.,16.85)
			await shoot("stream",Vector3(9.,-7.9,131.),Vector3(8.,-6.65,84.),48.,15.9)
			await shoot("lilies",Vector3(11.,-7.35,132.),Vector3(9.,-6.35,84.),52.,16.3)
			await shoot("tour",Vector3(8.,-8.32,140.),Vector3(4.,-4.44,90.),48.,15.9,3.96)
			await shoot("sky",Vector3(8.,-7.97,139.),Vector3(5.,-3.41,90.),50.,16.28,3.77)
			await shoot("spring",Vector3(10.,-7.47,137.),Vector3(7.,-5.8,90.),51.,15.95,3.83)
			await shoot("reedy",Vector3(8.,-8.32,140.),Vector3(3.,-4.85,90.),48.,15.9,4.21)
	elif "--rides" in args:
		if "--unity" in args:
			await shoot("lawn",Vector3(-1191.,8.98,-624.),Vector3(-1129.8,14.1,-607.1),45.,10.8,4.35)
			await shoot("flowers",Vector3(-1172.,10.25,-660.),Vector3(-1129.8,16.1,-607.1),50.,16.8,4.8)
			await shoot("green",Vector3(-1201.,10.25,-591.),Vector3(-1129.8,20.,-607.1),47.,15.25,4.)
			await shoot("trees",Vector3(-1115.,10.85,-681.),Vector3(-1137.,18.,-607.1),45.,15.,4.5)
			await shoot("commons",Vector3(-1004.,11.,-663.),Vector3(-1031.,12.,-645.),46.,13.8,4.1)
		else:
			await shoot("liberty",Vector3(8.,-7.9,136.),Vector3(6.,-6.72,84.),52.,16.45)
			await shoot("spire",Vector3(-1.,-7.,128.),Vector3(6.,-5.86,84.),50.,15.5)
			await shoot("falls",Vector3(12.,-8.9,127.),Vector3(9.,-5.4,84.),55.,16.75)
			await shoot("sun",Vector3(8.,-7.6,138.),Vector3(5.,-3.5,90.),52.,17.3,3.82)
			await shoot("sunday",Vector3(12.,-9.8,134.),Vector3(5.,-4.55,90.),49.,9.75,4.15)
			await shoot("below",Vector3(10.,-8.6,135.),Vector3(7.,-5.8,84.),47.,16.3)
			await shoot("pool",Vector3(12.,-7.8,109.),Vector3(9.,-8.4,81.),47.,16.3)
			await shoot("below2",Vector3(5.,-11.5,121.),Vector3(8.,-6.,84.),46.,9.4)
			await shoot("bridge",Vector3(-4.,1.,131.),Vector3(11.,-11.4,85.),44.,16.3)
			await shoot("south",Vector3(-19.,-6.4,139.),Vector3(6.,-7.,83.),41.,16.3)
			await shoot("a",Vector3(8.,-8.32,140.),Vector3(1.,-3.8,90.),48.,15.9,4.35)
			await shoot("b",Vector3(-9.,-6.4,130.),Vector3(9.,-6.2,85.),43.,16.7,4.8)
			await shoot("c",Vector3(-4.,-8.1,116.),Vector3(13.,-5.8,85.),48.,16.1,4.05)
			await shoot("d",Vector3(15.,-9.1,125.),Vector3(12.,-6.,84.),46.,10.5,4.57)
			await shoot("e",Vector3(23.,-8.42,137.),Vector3(7.,-4.95,85.),43.,15.95,4.5)
	elif "--unity" in args: await scout_unity()
	else: await scout_falls()
	quit()
