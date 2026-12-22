extends "res://../tools/render_postcards.gd"
## Party programme photos. Real city tiles, costumes, bicycles and rubber ducks
## photographed with close lenses so each event is legible at a thumb's width.
## godot --path game -s ../tools/render_festival.gd -- --out=/tmp/party
const W := preload("res://sunday/workshop.gd")
const Ducks := preload("res://party/duck_derby_duck.gd")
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
	camera.far=510.
	camera.near=.05
	city=load("res://world/world_builder.gd").new()
	city.name="World"
	city.force_quality="Ultra"
	var lawn:=Vector2(-1008,-800)
	city.stream_focus=lawn
	root.add_child(city)
	city.set_quality("Ultra")
	city.apply_season("spring")
	if root.has_node("Crowd"): root.get_node("Crowd").hide()
	await arrive(lawn)
	await soccer()
	await foam()
	await bounce()
	await fort()
	await arrive(Vector2(9,116))
	await derby()
	await arrive(Vector2(114,-360))
	await cup()
	await chase()
	root.disable_3d=true
	foreground.queue_free()
	city.queue_free()
	for i in 3: await process_frame
	quit()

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

func photograph(tag:String):
	studio.finish()
	root.disable_3d=false
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if not mini: img.save_png(out.path_join(tag+"-full.png"))
	img.resize(640,400,Image.INTERPOLATE_LANCZOS)
	assert(img.save_png(out.path_join(tag+".png"))==OK)
	print("FESTIVAL ",tag," at ",camera.position)

func actor(p:Vector3,turn:float,variant:String,clip:String,beat:float,skin:int,lean:=.0,bike:=false):
	var gear=load("res://player/gear_visuals.gd")
	var suit:Dictionary=gear.item("party_costume_"+variant) if variant!="" else {}
	var a:={"build":"female" if sitter%2 else "male","skin_tone":skin,"hair":["pony","crop","bun","bob"][sitter%4],
		"hair_colour":sitter%3,"face":"freckles" if sitter%2 else "oval","outfit":"rainshell" if sitter%2 else "cycling","helmet_colour":sitter%4}
	if suit:
		a.gear={"costume":suit.id,"head":suit.hat}
		a.outfit=suit.outfit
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

func field():
	studio.finish_type=.14
	for i in 18: stripe(0.,-.332,6.-1.25*i,46.,.66,1.25,Color("91b347") if i%2 else Color("83ae41"))
	studio.finish_type=1.0
	string_flags(Vector3(-8,4.25,-6.7),Vector3(8,4.25,-6.7),18)

func ball_at(c:Vector3,r:float):
	studio.ball(c,Vector3.ONE*r,CREAM.srgb_to_linear())
	var phi:=(1.+sqrt(5.))*.5
	for i in [-1.,1.]:
		for j in [-1.,1.]:
			for t in [Vector3(0,i,j*phi),Vector3(j*phi,0,i),Vector3(i,j*phi,0)]:
				var d:Vector3=Basis(U,.26)*Basis(R,-.33)*t.normalized()
				var tangent:=d.cross(Vector3(.2,.5,.7)).normalized()
				var normal:=d.cross(tangent).normalized()
				studio.ball(c+d*r*.964,Vector3(.289,.287,.065)*r,NAVY.srgb_to_linear(),Basis(tangent,normal,d))

func soccer():
	set_scene(floor_at(-1008,-800,.4),Vector3(-.6,0,.8),Vector3(0,.89,4.88),U*1.21,37.,15.5)
	field()
	stripe(-1.6,.003,0,.103,.008,18.,CREAM)
	stripe(0.,.003,-3.,21.,.008,.113,CREAM)
	var white:=CREAM.srgb_to_linear()
	for s in [-1,1]: studio.rod(Vector3(s*2.78,0,-4.62),Vector3(s*2.78,2.37,-4.62),.068,white)
	studio.rod(Vector3(-2.8,2.37,-4.62),Vector3(2.8,2.37,-4.62),.068,white)
	for j in 10: stripe(0.,j*.24,-5.26,5.58,.015,.015,CREAM)
	for j in 23: stripe(-2.75+.25*j,1.16,-5.26,.015,2.33,.015,CREAM)
	actor(Vector3(-1.21,.016,0),.9,"hero","run",.18,3,-.115)
	actor(Vector3(1.21,.018,-.53),-.68,"frog","run",.66,1,.083)
	ball_at(Vector3(.02,.62,.802),.617)
	await photograph("soccer")

func foam():
	set_scene(floor_at(-1011,-797,.51),Vector3(.44,0,.8),Vector3(0,1.5,4.33),U*1.21,38.,15.9)
	field()
	for a in [-1,1]:
		for i in 3:
			stripe(a*2.36,.565+.23*i,-3.-1.4*i,1.73,1.12+.46*i,1.1,JADE if a>0 else GOLD)
			stripe(a*2.36,.97+.46*i,-3.-1.4*i,1.82,.098,1.13,CREAM)
	actor(Vector3(-.79,0,.056),.41,"space","run",.42,2,-.23)
	actor(Vector3(1.1,.077,-.419),-.64,"robot","jump",.36,4,.34)
	stripe(-1.95,.412,.627,1.46,.829,.82,BLUE)
	stripe(1.68,.263,.723,1.73,.538,.82,PINK)
	for row in [[Vector3(-.29,1.09,1.45),PINK],[Vector3(.12,1.18,.71),GOLD],[Vector3(.41,1.21,.4),PINK],[Vector3(.698,1.25,-.1),GOLD]]:
		studio.ball(row[0],Vector3(.179,.164,.174),row[1].srgb_to_linear())
	await photograph("shootout")

func bounce():
	set_scene(floor_at(-1017,-808,.71),Vector3(.62,0,.78),Vector3(0,2.3,5.78),U*1.794,39.,14.2)
	field()
	for row in [[-1.34,0.,BLUE],[1.34,-.6,GOLD]]:
		var p:=Vector3(row[0],.262,row[1])
		studio.rod(p-U*.21,p,1.23,NAVY.srgb_to_linear())
		studio.part("ring",p,Vector3(1.32,1.65,1.32),row[2].srgb_to_linear())
		studio.part("ring",p+U*.011,Vector3(.447,.22,.447),CREAM.srgb_to_linear())
	actor(Vector3(-1.43,.39,.19),.68,"duck","jump",.48,1,-.277)
	actor(Vector3(1.17,.798,-.06),-.419,"firefly","jump",.36,3,.21)
	await photograph("platform_climb")

func fort():
	set_scene(floor_at(-1002,-811,.46),Vector3(.82,0,-.68),Vector3(0,1.33,4.16),U*1.025,37.,14.56)
	field()
	for s in [-1,1]:
		for i in 4:
			var h:=2.48 if i%2 else 1.71
			stripe(s*(i*1.06+.63),h*.5,-2.9,1.046,h,.97,BLUE if s<0 else RED)
			stripe(s*(i*1.06+.63),h-.088,-2.9,1.061,.17,1.015,CREAM)
	for i in 4:
		studio.ball(Vector3(.926+(i%2)*.728,.193+.353*floorf(i/2),.615),Vector3(.418,.243,.362),Color("d2ac72").srgb_to_linear())
	actor(Vector3(-.676,.03,.18),.56,"slugger","run",.73,2,-.099)
	actor(Vector3(.704,.01,-.694),-.632,"mechanic","run",.12,4,.134)
	var p:=Vector3(.027,.861,1.19)
	studio.ball(p,Vector3.ONE*.325,CREAM.srgb_to_linear())
	for s in [-1,1]:
		for j in 7:
			var v:=Vector3((.334+.031*(j-3)*(j-3))*s,.209*(j-3),1).normalized()
			var seam:=Basis(Z,.469)*v
			studio.ball(p+seam*.323,Vector3(.043,.012,.016),RED.srgb_to_linear(),Basis(Z,.5+.358*s))
			if j>0:
				var v0:=Vector3((.334+.031*(j-4)*(j-4))*s,.209*(j-4),1).normalized()
				studio.rod(p+seam*.324,p+Basis(Z,.469)*v0*.324,.008,RED.srgb_to_linear())
	await photograph("baseball")

func derby():
	set_scene(Vector3(5,-9.8,125),Vector3(.068,0,-1),Vector3(0.,1.21,4.43),U*.659,35.,15.8)
	# The derby extends the city's narrow river to the full race width.
	var river:=MeshInstance3D.new()
	var sheet:=PlaneMesh.new()
	sheet.size=Vector2(14,25)
	river.mesh=sheet
	river.material_override=city._water_mat()
	river.position=Vector3(0,.017,-6)
	foreground.add_child(river)
	var duck_mats:=Ducks.material()
	camera.attributes.dof_blur_far_distance=6.
	camera.attributes.dof_blur_amount=.063
	var locations:=[Vector3(-.36,0,.258),Vector3(1.34,0,-1.28),Vector3(-2.04,0,-1.53),Vector3(-.39,0,-3.27),Vector3(3.19,0,-3.63)]
	for i in locations.size():
		var d:=MeshInstance3D.new()
		d.mesh=Ducks.mesh(i,i%2)
		d.material_override=duck_mats
		d.position=locations[i]-U*.026
		d.rotation=Vector3(0.,PI+[.58,-.44,.49,-.16,-.64][i],sin(i*1.7)*.025)
		foreground.add_child(d)
		for side in [-1,1]:
			for j in 13:
				var t:=j/12.
				var q:=Vector3(side*(.463+.457*t),.049+sin(t*PI)*.061,-.37+1.59*t)
				studio.ball(d.transform*q,Vector3(.111,.026,.174)*(1.-.54*t),Color("e3fbef").srgb_to_linear())
				if j%4==1:
					studio.ball(d.transform*(q+Vector3(.18*side,.09+.22*sin(t*PI),.11)),Vector3(.026,.039,.031),Color("c0eee9").srgb_to_linear())
	await photograph("duck_derby")

func cup():
	set_scene(floor_at(109,-350,.06),Vector3(.4,0,-1.),Vector3(0,1.05,4.81),U*1.12,34.,16.0)
	for i in range(-7,8):
		for j in 2:
			stripe(.51*i,.047,-1.62-.51*j,.51,.03,.51,NAVY if (i+j)%2 else CREAM)
	string_flags(Vector3(-5.5,4.,-3.1),Vector3(5.5,4.,-3.1),16)
	actor(Vector3(-.63,0,0),.86,"","pedal",.26,1,-.05,true)
	actor(Vector3(.995,.02,-1.13),.625,"","pedal",.64,4,.07,true)
	await photograph("greenville_race")

func chase():
	set_scene(floor_at(113,-365,.07),Vector3(-1,0,-.69),Vector3(0,1.13,4.27),U*1.115,38.,18.7)
	actor(Vector3(.98,0,.135),-.78,"firefly","run",.29,2,.197)
	actor(Vector3(-.894,.02,-1.327),.56,"mechanic","run",.68,1,-.124)
	var lantern:=OmniLight3D.new()
	lantern.position=Vector3(.34,1.4,1.7)
	lantern.light_color=GOLD
	lantern.light_energy=2.8
	lantern.omni_range=4.1
	foreground.add_child(lantern)
	await photograph("manhunt")
