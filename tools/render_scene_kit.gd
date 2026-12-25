extends "res://../tools/render_postcards.gd"
## Photographs of staged scenes on real city tiles, with close lenses: the base of render_ride_menu.gd.
const W := preload("res://sunday/workshop.gd")
const U := Vector3.UP
const R := Vector3.RIGHT
const Z := Vector3.BACK
const CREAM := Color("fff3d5")
const NAVY := Color("233344")
const PINK := Color("ed765a")
const BLUE := Color("2273bc")
const GOLD := Color("ffb63a")
const RED := Color("db4333")
const JADE := Color("319e91")
const VIOLET := Color("7055a2")
var player_script: Script
var studio
var sitter := 1
var mini := false

func arrive(point:Vector2):
	root.disable_3d=true
	city.stream_focus=point
	city.set_detail_bubble(point,210.)
	city.terrain.stream(point)
	var tile:=Vector2i(floori(point.x/city.TILE),floori(point.y/city.TILE))
	if not city._built.has(tile): city._build_tile(tile)
	city.stream([point],120.)
	city._dt_stream([point],true)
	for i in 3: await process_frame

func set_scene(where:Vector3, facing:Vector3, eye:Vector3, aim:Vector3, lens:float, hour:=15.25):
	if is_instance_valid(foreground): foreground.free()
	foreground=Node3D.new()
	root.add_child(foreground)
	foreground.global_transform=Transform3D(Basis.looking_at(facing,U),where)
	studio=W.new()
	foreground.add_child(studio)
	camera.position=foreground.to_global(eye)
	camera.look_at(foreground.to_global(aim))
	camera.fov=lens
	light.load_state({"hour":hour,"frozen":true,"season":"spring"})
	light.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	light.sun.directional_shadow_max_distance=118.
	light.sun.directional_shadow_split_1=.064
	light.sun.light_angular_distance=1.4
	light.sun.shadow_opacity=.81
	var sky: Environment=light.world_env.environment.duplicate()
	sky.ambient_light_energy*=.74
	sky.adjustment_saturation=1.18
	sky.adjustment_contrast=1.13
	sky.ssao_enabled=true
	sky.ssao_intensity=2.
	sky.ssao_radius=1.19
	sky.ssr_enabled=false
	sky.fog_density*=1.3
	camera.environment=sky
	var lens_settings:CameraAttributesPractical=light.world_env.camera_attributes.duplicate()
	lens_settings.dof_blur_far_enabled=true
	lens_settings.dof_blur_far_distance=eye.distance_to(aim)+1.
	lens_settings.dof_blur_far_transition=19.
	lens_settings.dof_blur_amount=.039
	camera.attributes=lens_settings
	var bounce_light:=OmniLight3D.new()
	bounce_light.position=Vector3(1.4,3.5,2.43)
	bounce_light.omni_range=8.5
	bounce_light.light_energy=3.1 if hour<18. else 5.6
	bounce_light.light_color=Color("ffebcb")
	foreground.add_child(bounce_light)

func actor(p:Vector3,turn:float,clip:String,beat:float,skin:int,lean:=.0,bike:=false):
	var a:={"build":"female" if sitter%2 else "male","skin_tone":skin,"hair":["pony","crop","bun","bob"][sitter%4],
		"hair_colour":sitter%3,"face":"freckles" if sitter%2 else "oval","outfit":"rainshell" if sitter%2 else "cycling","helmet_colour":sitter%4}
	var frame:=Node3D.new()
	foreground.add_child(frame)
	frame.transform=Transform3D(Basis(Z,lean)*Basis(U,PI+turn),p)
	var player=player_script.new()
	sitter+=1
	player.name=str(sitter)
	player.appearance=player_script.normalize(a)
	player.mode="bike" if bike else "walk"
	frame.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.speed=7.
	player.motion_hint=Vector2(0,1)
	player._post_visual(.016)
	player._animate(.016)
	var anim:AnimationPlayer=player.rider_anim
	if not anim.has_animation(clip):
		clip="motion/"+clip
	if not anim.has_animation(clip):
		print("MISSING ",clip," ",anim.get_animation_list())
		clip="idle"
	anim.play(clip,0.)
	anim.seek(beat*anim.get_animation(clip).length,true)
	anim.pause()
	var sk:Skeleton3D=player.rider_skel
	if clip.ends_with("jump"):
		# Spread the arms and pull up one foot on the way over the pad.
		for side in ["L","R"]:
			var shoulder:=sk.find_bone("upper_arm."+side)
			var elbow:=sk.find_bone("forearm."+side)
			var upper:=sk.get_bone_global_pose(shoulder)
			var tip:=sk.get_bone_global_pose(elbow)
			var dir:=(tip.origin-upper.origin).normalized()
			var spread:=Vector3(signf(upper.origin.x),.29 if side=="L" else .63,-.12).normalized()
			upper.basis=Basis(Quaternion(dir,spread))*upper.basis
			sk.set_bone_global_pose(shoulder,upper)
		var shin:=sk.find_bone("shin.R")
		var lower:=sk.get_bone_global_pose(shin)
		lower.basis=Basis(R,-.77)*lower.basis
		sk.set_bone_global_pose(shin,lower)
	var h:=sk.find_bone("head")
	sk.set_bone_pose_rotation(h,sk.get_bone_pose_rotation(h)*Quaternion(U,-turn*.44))
	player.reset_physics_interpolation()
	return frame

func stripe(x0:float,y:float,z0:float,w:float,h:float,d:float,color:Color):
	studio.box(Vector3(x0,y,z0),Vector3(w,h,d),color.srgb_to_linear())

func string_flags(a:Vector3,b:Vector3,n:int):
	var last:=a
	for i in n:
		var f:=float(i+1)/n
		var next:=a.lerp(b,f)-U*1.42*f*(1.-f)
		studio.rod(last,next,.014,NAVY.srgb_to_linear())
		var pin:=(last+next)*.5
		var color:Color=[GOLD,CREAM,PINK,BLUE][i%4]
		studio.rod(pin,pin+Vector3(.06,-.49,.025),.211,color.srgb_to_linear(),true)
		last=next
	for end in [a,b]:
		studio.rod(end,end-U*4.4,.07,CREAM.srgb_to_linear())
		studio.ball(end,Vector3.ONE*.117,GOLD.srgb_to_linear())
