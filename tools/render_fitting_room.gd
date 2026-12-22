extends SceneTree
## The bike shop is lit, modeled and photographed in Godot. The wall stays still,
## so only the turntable and the changeable rider need a live viewport on Deck.
## godot --path game -s ../tools/render_fitting_room.gd -- --out=/tmp/shop

const W = preload("res://sunday/workshop.gd")
const Cycle = preload("res://sunday/cycle.gd")
const U := Vector3.UP
const R := Vector3.RIGHT
const F := Vector3.BACK
const OAK := "90502e"
const GOLD := "e9a547"
const PINE := "195046"
const PAPER := "f8deb0"
var room = W.new()
var rng := RandomNumberGenerator.new()

func _initialize():
	# This photo rig has no Main.ground(). Standalone event previews would
	# place December's parade at the default test elevation (sea level).
	if root.has_node("Events"):
		root.get_node("Events").set_process(false)
		root.get_node("Events").root3d.hide()
	run.call_deferred()

func block(x,y,z,w,h,d,col):
	room.box(Vector3(x,y,z), Vector3(w,h,d), col)

func planks():
	# Vary the length of the boards and finish their edges with a thin bevel.
	for row in 28:
		var z := row*.148 - 1.6
		var x := -4.15 - rng.randf_range(0.,1.5)
		while x<4:
			var length := rng.randf_range(1.15,2.1)
			var paint := Color(["bf7641","bd713c","c17a47","b4703d","c88448"][rng.randi()%5])
			room.finish_type = .3
			block(x+length*.5,-.027,z,length-.005,.052,.145,paint)
			room.finish_type = 1.
			block(x+length*.5,-.002,z+.072,length-.002,.002,.002,paint.lightened(.15))
			for side in [-1,1]:
				for a in [.034,length-.034]:
					room.ball(Vector3(x+a,-.001,z+.043*side),Vector3(.003,.001,.003),"885734")
			x += length
	block(0,-.065,0,9,.044,5,"593822")

func wall():
	# Plaster wall and a segmental wood window overlooking the trail.
	const AX = 2.85
	const AY = 1.78
	const RAD = .733
	const GLASS = -1.505
	block(-1.049,1.85,-1.63,6.33,4,.2,"edc28b")
	block(4.,1.85,-1.63,.837,4,.2,"edc28b")
	block(AX,.21,-1.63,1.47,.48,.19,"edc28b")
	for i in 80:
		var x := (2.*i+1)/80.-1.
		var y := AY+sqrt(1.-x*x)*RAD
		block(AX+x*RAD,(y+3.6)*.5,-1.63,RAD/40.+.001,3.6-y,.19,"edc28b")
	for band in [[0.,.139,"864221"],[-.044,.033,"ffbb63"],[-.066,.027,"583d29"],[.066,.025,"b97138"]]:
		var radius := RAD+float(band[0])
		for i in 42:
			var a := PI*i/42
			var b := PI*(i+1)/42
			var offset := Vector3(AX,AY,GLASS+float(band[0]))
			var p := offset + Vector3(cos(a)*radius,sin(a)*radius,0)
			var q := offset + Vector3(cos(b)*radius,sin(b)*radius,0)
			room.box((p+q)*.5,Vector3(p.distance_to(q)+.006,band[1],.18),band[2],Basis(F,(a+b)*.5+PI/2))
		for side in [-1,1]:
			block(AX+side*radius,(AY+.43)*.5,GLASS+float(band[0]),band[1],AY-.43,.18,band[2])
	for x in [-1,0,1]:
		var top := AY+sqrt(RAD*RAD-pow(x*.327,2))
		block(AX+x*.327,(top+.44)*.5,GLASS,.037,top-.44,.067,PINE)
	for y in [.84,1.31,AY]:
		block(AX,y,GLASS,1.35,.047,.075,PINE)
	block(AX,.416,GLASS+.04,1.78,.084,.32,OAK)
	block(AX,.455,GLASS+.06,1.812,.025,.34,"df9950")
	# Tongue and groove skirting, a picture rail and old mill posts.
	block(-1,.214,-1.502,6.34,.429,.06,"663c23")
	for i in 45:
		block(-4.08+i*.14,.215,-1.468,.136,.41,.037,["90532f","945830","8c4f2d"][i%3])
	for y in [.044,.376,.424]:
		block(-1,y,-1.442,6.25,.045,.091,OAK if y<.42 else "b77942")
	for y in [2.61,2.69,2.81]:
		block(0,y,-1.481,8,.096,.185,"804225" if y>2.68 else "b97239")
	for px in [-2.44,-.165]:
		room.finish_type=.32
		block(px,1.5,-1.348,.168,3,.24,OAK)
		room.finish_type=1.
		block(px+.073,1.5,-1.223,.025,3,.024,"b8713b")
		for y in [.21,2.36]:
			block(px,y,-1.348,.201,.108,.257,"673c2a")
			for x in [-.062,.062]: room.ball(Vector3(px+x,y,-1.213),Vector3(.012,.012,.009),GOLD)
	for i in 46:
		var a := i*2.4
		var p := Vector3(2.88+cos(a)*2.75,rng.randf_range(-.1,1.5),-4.-absf(sin(a))*1.8)
		room.finish_type=.5
		room.puff(p,Vector3(.56,.6,.59),["668339","a3c64a","79a64b","4c813a"][i%4])
		room.part("leaves",p+F*.24,Vector3(.61,.73,.68),"9bb44a")
	room.finish_type=1.

func pot(p: Vector3, length: float, ceramic: String):
	room.origin = Transform3D(Basis.IDENTITY,p)
	room.rod(U*.02,U*.15,.105,ceramic)
	room.rod(U*.142,U*.171,.119,"e39a57")
	room.rod(U*.164,U*.176,.098,"4a3722")
	for i in 12:
		var ray := Vector3(cos(2.4*i),0,sin(2.4*i))
		var prev := U*.168
		var n := 4 + rng.randi_range(0,7)
		var l := rng.randf_range(.34,1.)
		for j in n:
			var t := float(j+1)/n
			var q := U*(.208+.076*sin(t*PI*1.4)-length*l*t*t)+ray*(.03+.23*sin(t*1.85))
			room.rod(prev,q,.004,"587137")
			prev = q
			var dir := Basis(U, i*.4)*Basis(F,.4+rng.randf_range(-1.1,.85))
			room.ball(q,Vector3(.045,.062,.017),["538339","7c9e37","386241","969f38","456e32"][(i+j)%5],dir)
	room.origin = Transform3D.IDENTITY

func details():
	# A rack of wool jerseys with rolled cuffs.
	block(-1.28,2.165,-1.265,2.12,.076,.458,OAK)
	block(-1.28,2.185,-1.027,2.133,.025,.012,"df934d")
	room.rod(Vector3(-2.3,1.965,-1.12),Vector3(-.25,1.965,-1.12),.019,GOLD)
	for i in 6:
		var color: String = ["d75d38","e69724","769137","3e7360","bf4626","2b8076"][i]
		room.origin = Transform3D(Basis(U,-.7),Vector3(-2.18+i*.31,1.955,-1.11))
		room.rod(U*.031,-U*.13,.009,GOLD)
		for sign_x in [-1,1]:
			var offset: Vector3 = R*.275*sign_x
			room.rod(-U*.092,offset-U*.187,.018,"9c4f30")
			room.rod(-U*.158,offset-U*.25,.073,color)
			room.rod(offset*.88-U*.24,offset-U*.25,.077,PAPER)
		room.ball(-U*.474,Vector3(.207,.39,.098),color)
		room.box(-U*.521,Vector3(.364,.62,.125),color)
	room.origin=Transform3D.IDENTITY
	pot(Vector3(-.38,2.204,-1.21),.635,PINE)
	pot(Vector3(-2.,2.204,-1.24),.804,"a03e20")
	pot(Vector3(2.26,.477,-1.37),.37,"c3592d")
	pot(Vector3(1.95,2.749,-1.236),.43,"9d4a23")
	# Wall clock with brass rim, cream enamel dial and two acorn hands.
	var hub := Vector3(.259,2.086,-1.445)
	for band in [[.208,.08,OAK],[.18,.09,GOLD],[.165,.099,PAPER]]:
		room.part("ring",hub+F*(band[1]-.047),Vector3.ONE*band[0],band[2],Basis(R,PI/2))
	var clock = W.new()
	room.add_child(clock)
	clock.position = hub+F*.052
	clock.rotation.x = PI/2
	clock.sew([[-.025,.18,.18,0],[.008,.18,.18,0],[.009,.001,.001,0]],PAPER,64)
	for i in 12:
		room.ball(hub+F*.069+U.rotated(F,i*PI/6)*.144, Vector3(.008,.013,.006),OAK,Basis(F,i*PI/6))
	for a in [-1.14,1.02]:
		room.rod(hub+F*.072,hub+F*.072+U.rotated(F,a)*(.12 if a<0 else .09),.009,PINE)
	room.ball(hub+F*.085,Vector3.ONE*.014,GOLD)
	var cycle := Cycle.new()
	root.add_child(cycle)
	cycle.bicycle("19877b",false)
	cycle.rotation.y = 1.66
	cycle.position = Vector3(2.92,.01,-.38)

func run():
	var dest := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): dest = a.trim_prefix("--out=")
	if dest.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(dest)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920,1200)
	root.msaa_3d = Viewport.MSAA_4X
	rng.seed = 864
	root.add_child(room)
	planks()
	wall()
	details()
	room.finish()
	# Instance colors are raw numeric attributes. Convert the shop paint
	# swatches to linear light before rendering through the city's lens.
	for item: MultiMeshInstance3D in root.find_children("*","MultiMeshInstance3D",true,false):
		var mesh := item.multimesh
		if not mesh or not mesh.use_colors: continue
		for index in mesh.instance_count:
			mesh.set_instance_color(index,mesh.get_instance_color(index).srgb_to_linear())
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("ffedbd")
	e.background_energy_multiplier=2.25
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("ffe5ce")
	e.ambient_light_energy = .76
	e.ssao_enabled = true
	e.ssao_radius = .36
	e.ssao_intensity = 2.0
	e.glow_enabled = true
	e.glow_intensity = .41
	e.tonemap_mode=Environment.TONE_MAPPER_AGX
	e.adjustment_enabled=true
	e.adjustment_saturation=1.20
	e.adjustment_contrast=1.09
	env.environment=e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.look_at(Vector3(-1.,-.86,1.))
	sun.light_energy = 4.6
	sun.light_color = Color("ffdda2")
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 13.
	sun.light_angular_distance = 1.2
	var key := OmniLight3D.new()
	root.add_child(key)
	key.position=Vector3(1.54,2.21,.30)
	key.light_color = Color("ffe2af")
	key.omni_range = 4.3
	key.omni_attenuation = 1.4
	key.light_energy = 2.15
	key.shadow_enabled = true
	key.light_size = .45
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position=Vector3(0,1.83,6.28)
	cam.look_at(Vector3(0,1.147,0))
	cam.fov=26.
	cam.far=22.
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var photo := root.get_texture().get_image()
	var result := photo.save_png(dest.path_join("bike_shop.png"))
	assert(result==OK)
	quit()
