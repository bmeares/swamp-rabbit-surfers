extends SceneTree
## Counter specials, rendered straight from Godot geometry. This runs offline
## so navigating the menu never has to load a 3D scene or compile a shader.
## --out=/tmp/plates puts the renders outside the game. --write refreshes them.
const COLOUR = preload("res://sunday/workshop.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const CHINA := "fff4d9"
const BORDER := "33776b"
const CUP := "d75237"
const HONEY := "ffb029"
const BERRY := "bd3748"
const PEACH := "ff9749"
const TOMATO := "e83c23"
const FROSTING := "ffe4ab"
const FLESH := "fff1cf"
const BREAD := "d9772f"
const CRUST := "a1431f"
const TOAST := "f09c43"
const COCOA := "603125"
const COFFEE := "391912"
const CREAM := "fff8e9"
const BLUE := "3c3961"
const KALE := "337547"
const LIME := "a3bb39"
const GREENS := ["45863d","98be38","567634","79ad42"]
const DRINKS := ["latte","coffee","cocoa","cold_brew","tea","lemonade","shake","soda","bubble","smoothie","horchata"]
var studio: SubViewport
var camera: Camera3D
var scene: Node3D
var kit := COLOUR.new()
var rng := RandomNumberGenerator.new()
var colours := {}
var meshes := {}
var xf := Transform3D.IDENTITY
var lift := .32
var spread := 2.25
var dir := ""
const MENU = preload("res://ui/lunch_art.gd")

class CounterModel extends Node:
	var PLAYER = load("res://player/player.gd")
	var save: Dictionary = {}
	var main: Node

func bread_bag():
	var sack := MeshInstance3D.new()
	sack.mesh=preload("res://world/market/bread_bag.res")
	scene.add_child(sack)
	lift=.345
	spread=.97

func ride(key: String):
	var sample := CounterModel.new()
	sample.main = sample
	var mode := key.trim_prefix("ride_")
	var outfits := {"bike":"cycling","ebike":"furman","skates":"skater","trishaw":"casual"}
	sample.save = {"appearance":{"outfit":outfits[mode],"build":"female" if mode in ["bike","skates"] else "male", "helmet_colour":{"bike":3,"ebike":5,"skates":2,"trishaw":1}[mode], "skin_tone": 1 if mode=="bike" else 4}}
	var view := preload("res://ui/gear_preview.gd").build(sample,{"kind":"vehicle","value":mode,"id":mode})
	scene.add_child(view.model)
	sample.free()
	for anim: AnimationPlayer in view.model.find_children("*","AnimationPlayer",true,false):
		if anim.has_animation(view.clip):
			anim.play(view.clip)
			anim.advance(.365 if mode=='skates' else .11)
			anim.pause()
	scene.rotation.y = PI
	spread = {"bike":2.39,"ebike":2.49,"skates":2.286,"trishaw":3.22}[mode]
	lift = {"bike":.99,"ebike":.984,"skates":1.043,"trishaw":.842}[mode]

func _initialize():
	main.call_deferred()

func main():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): dir=arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only=arg.trim_prefix("--only=")
		if arg=="--write": dir="res://ui/lunch"
	if dir=="" or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	root.disable_3d = true
	studio=SubViewport.new()
	studio.size=Vector2i(552,552)
	studio.transparent_bg=true
	studio.world_3d=World3D.new()
	studio.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	studio.msaa_3d=Viewport.MSAA_4X
	root.add_child(studio)
	var env := Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("ffeacd")
	env.ambient_light_energy=.442
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.TRANSPARENT
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	studio.world_3d.environment=env
	for light in [[Vector3(3.,-5.,-2.4),.918,"ffedda"],[Vector3(-1.,-1.,2.5),.292,"fffbec"],[Vector3(-2.,-.7,-3.),.146,"d3ebff"]]:
		var sun := DirectionalLight3D.new()
		studio.add_child(sun)
		sun.look_at(light[0])
		sun.light_energy=light[1]
		sun.light_color=Color(light[2])
		if light[1]>.9:
			sun.shadow_enabled=true
			sun.directional_shadow_max_distance=13.
			sun.shadow_bias=.024
			sun.shadow_normal_bias=.64
			sun.shadow_blur=2.
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.far=22.
	studio.add_child(camera)
	camera.current=true
	var fail := 0
	var dishes := MENU.PLATES.keys()
	for key in MENU.GIFTS.values():
		if key not in dishes: dishes.append(key)
	dishes.append_array(["bread_bag","ride_bike","ride_ebike","ride_skates","ride_trishaw"])
	for name in dishes:
		if only!="" and not name in only.split(","): continue
		rng.seed=1734+name.hash()
		scene=Node3D.new()
		studio.add_child(scene)
		lift=.3
		spread=2.23
		xf=Transform3D.IDENTITY
		if name.begins_with("ride_"): ride(name)
		elif name in DRINKS: drink(name)
		else: call(name)
		camera.position=((Vector3(3.92,1.48,3.427) if name=="ride_skates" else Vector3(4.29,1.76,2.428)) if name.begins_with("ride_") else (Vector3(2.15,2.08,5.64) if name=="bread_bag" else Vector3(2.,4.46,5.44)))+Y*lift
		camera.look_at(Y*lift+Z*.32 if name=='ride_trishaw' else Y*lift)
		camera.size=spread
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		var plate:=studio.get_texture().get_image()
		var bounds:=plate.get_used_rect()
		if not Rect2i(5,5,542,542).encloses(bounds) or bounds.size.x<176 or bounds.size.y<142:
			push_error(name+" plate clipped "+str(bounds))
			fail+=1
		plate.fix_alpha_edges()
		plate.resize(276,276,Image.INTERPOLATE_LANCZOS)
		if plate.save_webp(dir.path_join(name+".webp"),true,.927)!=OK: fail+=1
		print("LUNCH ",name," ",bounds," pieces=",scene.get_child_count())
		scene.free()
	kit.free()
	print("LUNCH DONE failures=",fail)
	quit(0 if not fail else 1)

func piece(m: Mesh, p: Vector3, size: Vector3, ink: String, turn:=Basis.IDENTITY):
	if not colours.has(ink):
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(ink)
		mat.roughness=.786
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		colours[ink]=mat
	var item := MeshInstance3D.new()
	item.mesh=m
	item.material_override=colours[ink]
	item.transform=xf*Transform3D(turn.scaled_local(size),p)
	scene.add_child(item)

func egg(p: Vector3, radius: Vector3, ink: String, turn:=Basis.IDENTITY):
	piece(kit._shape("round"),p,radius,ink,turn)

func block(p: Vector3, size: Vector3, ink: String, turn:=Basis.IDENTITY):
	piece(kit._shape("box"),p,size,ink,turn)

func cake_layer(p: Vector3, r:float,h:float,ink:String,top:float=-1.,turn:=Basis.IDENTITY,n:=32):
	var key := Vector2(r if top<0. else top/r,n)
	if top<0: key.x=1.
	if not meshes.has(key):
		var ring := CylinderMesh.new()
		ring.top_radius=key.x
		ring.bottom_radius=1.
		ring.radial_segments=n
		ring.height=1.
		ring.rings=0
		meshes[key]=ring
	piece(meshes[key],p,Vector3(r,h,r),ink,turn)

func pipe(points:Array, r:float, ink:String, end:=1.):
	var radii := []
	radii.resize(points.size())
	radii.fill(r)
	radii[-1]=r*end
	var shaped=kit.sweep(points,radii,Color.WHITE,1.,3,9)
	piece(shaped.mesh,Vector3.ZERO,Vector3.ONE,ink)
	shaped.free()

func ring(at: Vector3, r:float, half:float, ink:String, turn:=Basis.IDENTITY):
	var key := Vector2(half/r,0)
	if not meshes.has(key):
		var tube := TorusMesh.new()
		tube.inner_radius=1.-key.x
		tube.outer_radius=1.+key.x
		tube.rings=48
		tube.ring_segments=10
		meshes[key]=tube
	piece(meshes[key],at,Vector3.ONE*r,ink,turn)

func pick(choices:Array):
	return choices[rng.randi()%choices.size()]

func around(r:float) -> Vector3:
	return X.rotated(Y,rng.randf()*TAU)*r*sqrt(rng.randf())

func plate(radius:=.982):
	cake_layer(Y*.043,radius*.76,.086,CHINA,radius)
	cake_layer(Y*.097,radius,.027,CHINA)
	ring(Y*.111,radius*.946,.021,BORDER)
	ring(Y*.113,radius*.876,.009,HONEY)
	ring(Y*.079,radius*.983,.032,CHINA)
	cake_layer(Y*.105,radius*.758,.01,"e7cdae")

func bowl(tone:=BORDER):
	plate()
	cake_layer(Y*.172,.507,.142,CHINA)
	cake_layer(Y*.393,.472,.407,tone,.854)
	ring(Y*.558,.811,.029,HONEY)
	ring(Y*.604,.838,.036,CHINA)
	cake_layer(Y*.603,.824,.023,CHINA)
	lift=.365

func leaf(p:Vector3, a:float, r:=1.,col:=KALE):
	var rot:=Basis(Y,a)*Basis(Z,.35)
	egg(p,Vector3(.172,.038,.085)*r,col,rot)
	egg(p+Y*.028*r,Vector3(.142,.018,.013)*r,LIME,rot)

func berries(p:Vector3):
	egg(p+Vector3(0,.062,.01),Vector3(.138,.145,.118),BERRY)
	var top := p+Y*.176
	for i in 4: leaf(top,i*1.46,.474)
	for k in range(1,4): egg(p+Vector3((k-2)*.054,.046,.122),Vector3(.008,.017,.012),FROSTING)
	for d in [Vector3(-.091,.033,.13),Vector3(.168,.017,.04),Vector3(.139,.02,-.132)]:
		egg(p+d,Vector3.ONE*.076,BLUE)
		cake_layer(p+d+Y*.073,.032,.012,"706793")

func pizza():
	plate()
	cake_layer(Y*.198,.814,.158,TOAST)
	ring(Y*.251,.754,.09,BREAD)
	cake_layer(Y*.26,.728,.073,TOMATO)
	cake_layer(Y*.284,.68,.061,"ffca65")
	for i in 8: egg(X.rotated(Y,i*TAU/8)*.575+Y*.293,Vector3(.13,.043,.157),HONEY)
	for i in 11:
		var t:=TAU*(i/8. if i<8 else i/3.+.045)
		var a:= X.rotated(Y,t)*(.562 if i<8 else .239)
		cake_layer(a+Y*.325,.114,.031,"cf3b29")
		egg(a+Y*.342+around(.066),Vector3(.04,.006,.028),PEACH)
		if i%2: leaf(a.rotated(Y,.44)*.68+Y*.353,t,.77)
	for i in 22: egg(around(.649)+Y*.342,Vector3(.012,.009,.024),pick([BREAD,CREAM,BERRY]))
	lift=.213

func salad():
	bowl("c85e35")
	for i in 46:
		var p:=around(.701)
		var a:=rng.randf_range(-.62,.62)
		egg(p+Y*(.79-.3*p.length_squared()),Vector3(.172,.105,.265),pick(GREENS),Basis(Y,i*1.62)*Basis(X,a))
	for i in 19:
		var p:=around(.678)
		p.y=.903-.31*p.length_squared()
		if i%3==0: egg(p,Vector3.ONE*.102,TOMATO)
		elif i%3==1: block(p,Vector3(.132,.11,.144),TOAST,Basis(Y,i))
		else:
			var rot:=Basis(X,.39)
			cake_layer(p,.122,.05,KALE,-1.,rot)
			cake_layer(p+rot.y*.029,.098,.014,"cdf08a",-1.,rot)
	for i in 13:
		var p:=around(.662)
		block(p+Y*(.976-.378*p.length_squared()),Vector3(.169,.019,.057),CHINA,Basis(Y,i*1.32))

func calzone():
	plate()
	for i in range(-12,13):
		var t:=i/12.
		var y:float=sqrt(1.-t*t)
		var x:=t*.764
		egg(Vector3(x,.209,.131),Vector3(.121,.066+y*.233,.156+y*.227),TOAST)
		egg(Vector3(x,.227,.242+y*.231),Vector3(.107,.098,.111),BREAD,Basis(Y,.55))
	for j in range(-1,2):
		egg(Vector3(j*.227,.488-absf(j)*.013,.13),Vector3(.038,.036,.162),CRUST,Basis(Y,.35))
	cake_layer(Vector3(-.247,.241,-.494),.201,.242,CHINA,.255)
	cake_layer(Vector3(-.247,.362,-.494),.215,.016,TOMATO)
	leaf(Vector3(.347,.226,-.342),.44)
	leaf(Vector3(.554,.193,-.318),2.7)

func pancakes():
	plate()
	for i in 5:
		var at:=around(.046)+Y*(.185+i*.12)
		cake_layer(at,.598,.124,BREAD)
		ring(at,.581,.062,FROSTING)
		cake_layer(at+Y*.064,.544,.036,TOAST)
	egg(Y*.754,Vector3(.522,.042,.543),"c3651e")
	for a:float in [.93,1.17,1.814,4.25,5.88]:
		var n:=Z.rotated(Y,a)
		pipe([Y*.774+n*.435,Y*.759+n*.621,Y*.695+n*.66,Y*rng.randf_range(.33,.552)+n*.663],.034,"c76621",.24)
	block(Y*.822-X*.082,Vector3(.274,.077,.267),HONEY,Basis(Y,-.13))
	berries(Y*.82+Vector3(.13,0.,-.21))
	lift=.449

func burger():
	plate()
	egg(Y*.264,Vector3(.616,.146,.616),BREAD)
	cake_layer(Y*.35,.598,.096,TOAST)
	for k in 12:
		egg(X.rotated(Y,.524*k)*.421+Y*(.394+.034*(k%2)),Vector3(.3,.096,.233),pick(GREENS),Basis(Y,k*1.56))
	cake_layer(Y*.547,.588,.213,COCOA)
	ring(Y*.587,.548,.083,"793820")
	block(Y*.666,Vector3(1.043,.048,1.043),HONEY,Basis(Y,.31))
	for i in 3: cake_layer(X.rotated(Y,i*2.094)*.242+Y*.754,.364,.124,TOMATO)
	ring(Y*.836,.436,.062,CREAM)
	egg(Y*.946,Vector3(.639,.33,.639),TOAST)
	for i in 30:
		var at:=around(.538)
		egg(at+Y*(.956+.33*sqrt(1.-at.length_squared()/.41)),Vector3(.038,.016,.019),FROSTING,Basis(Y,i))
	lift=.554

func cherry(p: Vector3):
	egg(p,Vector3.ONE*.106,TOMATO)
	pipe([p,Y*.132+p+X*.053,p+Vector3(.146,.174,.012)],.017,KALE,.3)

func swirl(p: Vector3, tint := CREAM):
	var base := p
	for j in 11:
		var a:=TAU*.22*j
		egg(base+Y*.038*j+X.rotated(Y,a)*(.151-.014*j),Vector3(.143-.008*j,.094,.134-.007*j),tint)

func drink(kind:String):
	if kind in ["coffee","latte","cocoa"]:
		plate(.844)
		var tint:=CUP if kind=="latte" else BORDER if kind=="coffee" else "d89840"
		cake_layer(Y*.176,.346,.094,tint)
		cake_layer(Y*.438,.363,.533,tint,.586)
		pipe([X*.462+Y*.587,X*.76+Y*.603,X*.753+Y*.401,X*.404+Y*.272],.069,tint)
		ring(Y*.718,.559,.039,CHINA)
		cake_layer(Y*.726,.532,.031,COFFEE if kind=="coffee" else "ac582d")
		if kind=="latte":
			# Rosetta in the foam.
			ring(Y*.744,.479,.021,"eaac6d")
			for i in 4:
				for s in [-1.,1.]:
					egg(Vector3(s*(.124-.013*i),.75,-.242+.129*i),Vector3(.194-i*.025,.017,.074),CREAM,Basis(Y,.434*s))
			pipe([Vector3(0,.758,.347),Y*.756,Vector3(0,.756,-.283)],.018,CREAM)
		elif kind=="cocoa":
			swirl(Y*.784)
			cherry(Y*1.213)
		else:
			ring(Y*.744,.46,.023,"ac714b")
			var spot:=Vector3(-.1,.751,.286)
			for i in 5:
				egg(spot+around(.06),Vector3(1.,.43,1.)*rng.randf_range(.024,.068),"dfaa68")
		spread=1.98
		lift=.415
		return
	var tint: String={"tea":"c2722a","lemonade":"ffcf51","hibiscus":"da355c","shake":"fcac9b","smoothie":"db5270","cold_brew":"70361c",
		"soda":"d2431b","horchata":"f0c993","bubble":"ac7e54"}[kind]
	var milk:=kind=="shake"
	cake_layer(Y*.622,.316,1.224,tint,.467)
	ring(Y*.056,.307,.034,"ecdfb7")
	ring(Y*1.23,.46,.023,"fef0db")
	for i in 5:
		var angle:=.613+i*.245
		if i in [1,2,3]: continue
		pipe([X.rotated(Y,-angle)*.36+Y*.287,X.rotated(Y,-angle)*.448+Y*1.053],.013,Color(tint).lightened(.454).to_html(false))
	var straw:=Vector3(.185,.893,-.146)
	for i in 7:
		var tilt:=Basis(Z,-.27)
		cake_layer(straw+tilt.y*(.115*i),.043,.117,CUP if i%2 else CREAM,-1.,tilt,10)
	if milk or kind=="smoothie":
		swirl(Y*1.27)
		cherry(Vector3(.083,1.678,0))
	elif kind=="bubble":
		for i in 22:
			var pt:=Z.rotated(Y,TAU*i/11.)
			egg(pt*.307+Y*(.106+(i%2)*.13),Vector3.ONE*.052,COFFEE)
	else:
		for i in 5: block(around(.314)+Y*1.233,Vector3.ONE*.17,Color(tint).lightened(.41).to_html(false),Basis(Y,i)*Basis(X,.26))
	if kind in ["tea","lemonade","soda","hibiscus"]:
		var rot:=Basis(X,1.01)*Basis(Y,.1)
		var lemon:=Vector3(-.339,1.255,.233)
		cake_layer(lemon,.228,.073,HONEY,-1.,rot)
		cake_layer(lemon+rot.y*.041,.202,.024,"ffec8e",-1.,rot)
		for i in 4: block(lemon+rot.y*.058,Vector3(.023,.011,.393),CHINA,rot*Basis(Y,i*PI/4))
	if kind in ["shake","cold_brew","soda"]:
		var turn:=Basis(Y,.36)*Basis(X,1.692)
		var point:=Vector3(.142,.669,.382)
		cake_layer(point,.223,.026,CHINA,-1.,turn)
		for side in [-1.,1.]:
			egg(point+turn.y*.023+turn.x*.067*side,Vector3(.046,.021,.095),CUP,turn)
	spread=2.033
	lift=.788

# The bakery case.
func chips(p: Vector3, radius:=.358, ink:=COCOA):
	for i in 17:
		var at := around(radius)
		var rot := Basis(Y,3.9*i)*Basis(Z,rng.randf_range(-.24,.39))
		cake_layer(p+at-Y*.12*at.length_squared(),.053,.053,ink,.019,rot,6)

func cookie():
	plate()
	for i in 3:
		var p:=X.rotated(Y,TAU*i/3.)*.365+Y*(.168+.067*i)
		egg(p,Vector3(.455,.089,.46),BREAD)
		egg(p+Y*.025,Vector3(.437,.087,.445),"e6984e")
		chips(p+Y*.105)

func muffin():
	plate(.874)
	cake_layer(Y*.41,.389,.561,COCOA,.542)
	for i in 23:
		var normal:=Basis(Y,TAU*i/23.)*Basis(Z,.23)
		cake_layer(Y*.403+normal.z*.457,.044,.545,"9d5137",.08,normal*Basis(X,.25),6)
	egg(Y*.699,Vector3(.615,.366,.615),TOAST)
	for i in 20:
		var p:=around(.531)
		var pt:=p+Y*(1.056-p.length_squared()*.623)
		egg(pt,Vector3.ONE*.081,BLUE)
		egg(pt+Y*.044+Z*.047,Vector3(.039,.023,.031),"8172a6")
	lift=.464

func croissant():
	plate()
	for i in range(-6,7):
		var a:=i*.22
		var cap:=1.-absf(a)*.579
		var p:=Vector3(.701*sin(a),.143+cap*.264,.45-.635*cos(a))
		var turn:=Basis(Y,-a)*Basis(Z,-a*.27)
		cake_layer(p,.147*cap+.057,.292*cap+.156,TOAST,.096,turn*Basis(Z,PI/2),12)
		egg(p,Vector3(.174,.298,.383)*cap+Vector3(.069,.016,.017),TOAST if i%2==0 else BREAD,turn)
		egg(p+Y*.037,Vector3(.112,.289,.385)*cap+Vector3(.024,.015,.015),"e98733",turn)
	berries(Vector3(.23,.19,.413))

func bread():
	plate()
	egg(Y*.373,Vector3(.825,.399,.58),"bd6225")
	for j in range(-2,3):
		var point:=Vector3(j*.244,.78-.82*pow(j*.244,2),-.031)
		var turn:=Basis(Y,.42)*Basis(X,.17)*Basis(Z,-.2*j)
		egg(point,Vector3(.049,.019,.293),FROSTING,turn)
	for i in 37:
		var p:=around(.569)
		egg(p+Y*(.407+.382*sqrt(maxf(0.,1.-p.x*p.x/.694-p.z*p.z/.337))),Vector3(.019,.013,.026),TOAST)
	lift=.332

func rolls():
	plate()
	for i in 6:
		var pos:=X.rotated(Y,i*TAU/5.)*(0. if i==5 else .48)+Y*(.566 if i==5 else .27)
		egg(pos,Vector3(.32,.189,.297),"d9792a")
		for k in 3:
			egg(pos+Y*.119+X.rotated(Y,k*2.09)*.14,Vector3(.165,.125,.173),TOAST)
		for j in 6: egg(pos+Y*.218+around(.203),Vector3(.036,.014,.019),pick([BORDER,FROSTING,KALE]),Basis(Y,j*.66))

func bagel():
	plate()
	ring(Y*.256,.445,.193,BREAD)
	ring(Y*.37,.428,.174,CREAM)
	ring(Y*.523,.443,.21,"ce6a26")
	for i in 86:
		var n:=X.rotated(Y,TAU*i/86.)
		var a:=rng.randf_range(-.935,.935)
		egg(n*(.44+.216*sin(a))+Y*(.523+.21*cos(a)),Vector3(.017,.029,.041),pick([COCOA,FROSTING,CREAM,COFFEE]),Basis(Y,i*.88))

func icing(p:Vector3,r:float,ink:String):
	cake_layer(p,r,.071,ink)
	ring(p,r-.053,.068,ink)
	for i in 18:
		var n:=X.rotated(Y,i*TAU/18.)
		var h:=rng.randf_range(.045,.146)
		egg(p+n*(r-.027)-Y*(h-.057),Vector3(.069,h,.073),ink)

func cake(col:=FROSTING,fudge:=BERRY):
	plate()
	for i in 3:
		cake_layer(Y*(.214+.222*i),.598,.198,col)
		cake_layer(Y*(.323+.222*i),.588,.055,CREAM)
	icing(Y*.79,.622,fudge)
	for i in 8:
		var p:=X.rotated(Y,i*PI/4)*.483+Y*.884
		egg(p,Vector3(.113,.097,.103),CHINA)
		egg(p+Y*.074,Vector3(.078,.067,.078),CREAM)
	berries(Y*.927)
	lift=.511

func cake_chocolate():
	cake("7f3e2a",COFFEE)

func cinnamon():
	plate()
	cake_layer(Y*.311,.596,.314,TOAST)
	var rolls:=[]
	var cream:=[]
	for i in 72:
		var n:=X.rotated(Y,i*.318)
		rolls.append(n*i*.0087+Y*(.581-.0017*i))
		cream.append(n*i*.0084+Y*(.636-.0014*i))
	pipe(rolls,.098,"944123")
	pipe(cream,.062,CREAM,.43)
	for i in 5:
		var d:=X.rotated(Y,i*1.27)*.633
		pipe([d*.7+Y*.62,d+Y*.55,d*1.07+Y*.392],.044,CHINA,.24)

func biscuit():
	plate()
	for i in 3:
		var center:=X.rotated(Y,2.094*i+.6)*.373
		if i==2: center=Y*.401+X*.057
		for j in 4:
			var p:=center+Y*(.183+.103*j)
			cake_layer(p,.359,.117,FROSTING,.365)
			ring(p,.336,.057,"eb9c45")
		egg(center+Y*.544,Vector3(.375,.084,.381),TOAST)
		for k in 14: egg(center+Y*.611+around(.31),Vector3(.024,.017,.022),FROSTING)
	block(Y*1.046,Vector3(.262,.058,.237),HONEY)
	lift=.451

func waffle():
	plate()
	var pos:=Vector3.ZERO
	for i in 2:
		var a:=.23 if i==0 else -.127
		var rotation:=Basis(Y,a)
		pos=Vector3(-.026+.085*i,.201+.184*i,-.058*i)
		block(pos,Vector3(1.138,.124,1.132),BREAD,rotation)
		for j in range(-3,4):
			block(pos+rotation.x*.183*j+Y*.084,Vector3(.063,.078,1.143),TOAST,rotation)
			block(pos+rotation.z*.183*j+Y*.084,Vector3(1.14,.078,.062),TOAST,rotation)
	berries(pos+Y*.176-X*.277)
	berries(pos+Y*.16+X*.308-Z*.245)
	block(pos+Y*.164,Vector3(.245,.1,.25),HONEY,Basis(Y,.15))

func dip(point:Vector3,colour:=TOMATO):
	cake_layer(point+Y*.224,.168,.231,CHINA,.226)
	ring(point+Y*.34,.223,.016,BORDER)
	cake_layer(point+Y*.343,.205,.014,colour)
	egg(point+Y*.351,Vector3(.128,.037,.128),colour)

func fries(ink:=HONEY):
	plate()
	for i in 24:
		var turn:=Basis(Y,rng.randf_range(-.778,.464))*Basis(X,rng.randf_range(-.17,.17))
		var p:=Vector3(rng.randf_range(-.41,.44),.162+i*.012,.15)
		var height:=rng.randf_range(.76,1.17)
		block(p,Vector3(.114,.106,height),pick([ink,TOAST,ink,"fbcb60"]),turn)
		for s:float in [-1.,1.]:
			block(p+turn.z*(height*.5+.005)*s,Vector3(.105,.097,.018),TOAST,turn)
	dip(Vector3(-.246,0,-.533))

func pretzel():
	plate()
	var strand:=[]
	for p:Vector3 in [
			Vector3(.41,.307,.382),Vector3(.089,.377,-.083),Vector3(-.419,.277,-.398),
			Vector3(-.769,.253,-.211),Vector3(-.753,.253,.168),Vector3(-.442,.245,.43),
			Vector3(0.,.234,.498),Vector3(.442,.245,.43),Vector3(.753,.256,.168),
			Vector3(.769,.253,-.211),Vector3(.419,.253,-.398),Vector3(-.07,.216,-.081),
			Vector3(-.429,.377,.364)]:
		strand.append(p)
		for i in 3: block(p+around(.079)+Y*.109,Vector3.ONE*.043,CHINA,Basis(Y,i))
	pipe(strand,.118,"c76726")
	dip(Vector3(.001,0.,-.613),HONEY)

func sandwich(cheese:=false):
	plate()
	var rotation:=Basis(Y,-.036)
	for i in (2 if cheese else 3):
		var p:=Y*(.194+i*.305)
		block(p,Vector3(1.102,.157,1.098),BREAD,rotation)
		block(p+Y*.073,Vector3(1.029,.046,1.02),FROSTING,rotation)
		if i==2 or cheese and i==1: break
		if cheese:
			for j in 5:
				for k in 5:
					egg(Vector3((j-2)*.229,.35,(k-2)*.233),Vector3(.157,.106,.152),pick([TOAST,HONEY,"f68936"]))
			continue
		if i==0:
			for j in 13:
				var turn:=Basis(Y,TAU*j/13)
				egg(p+Y*.118+turn.x*.482,Vector3(.249,.082,.18),pick(GREENS),turn)
			cake_layer(p+Y*.199,.546,.094,TOMATO)
		else:
			for j in 4:
				egg(p+Y*.132+X.rotated(Y,j*PI/2.)*.293,Vector3(.337,.057,.32),"cf7152")
			block(p+Y*.222,Vector3(1.133,.045,1.113),HONEY,Basis(Y,.13))
	var top:=Y*(.596 if cheese else .902)
	egg(top+Y*.017,Vector3(.135,.117,.131),KALE)
	cake_layer(top+Y*.062,.019,.394,BREAD)
	egg(top+Y*.114+Z*.064,Vector3(.042,.036,.041),TOMATO)
	lift=.49

func pimento():
	sandwich(true)

func toast():
	plate()
	block(Y*.214,Vector3(1.063,.174,1.26),BREAD)
	block(Y*.303,Vector3(.979,.068,1.17),FROSTING)
	for i in 9:
		egg(Vector3(0.,.391,.442-i*.106),Vector3(.411,.073,.131),pick(["94b339","aabd48"]),Basis(X,.345))
	egg(Y*.455,Vector3(.367,.072,.352),CREAM)
	egg(Y*.536,Vector3(.197,.087,.189),HONEY)
	for k in 18: block(around(.482)+Y*.48,Vector3(.033,.022,.038),pick([CUP,COCOA]),Basis(Y,k))

func loaded(chip:=true):
	plate()
	for j in 66:
		var at:=around(.69)
		at.y=.464-.612*at.length_squared()
		cake_layer(at,.19,.057,pick([HONEY,TOAST,"fec760"]),-1.,Basis(Y,j)*Basis(Z,sin(j*.57)*.812),3 if chip else 9)
	if chip:
		for j in 27:
			var pt:=around(.578)
			pt.y=.592-.605*pt.length_squared()
			if j%3==0:
				ring(pt,.083,.032,KALE,Basis(Y,j)*Basis(Z,.432))
			else: block(pt,Vector3(.126,.091,.098),pick([TOMATO,"e8772d","7f4e31",FROSTING]),Basis(Y,j))
		egg(Y*.635,Vector3(.193,.082,.197),CREAM)
		leaf(Y*.72,.592)
	else: dip(Vector3(.173,0,-.524),HONEY)

func chips_dip():
	loaded(false)

func fried(kind:="wings"):
	plate()
	var n:= 5 if kind=="wings" else 4
	var colours:= ["99432a","9d3721","b24925"] if kind=="wings" else ["e1882e","be6021","e99b44"]
	for i in n:
		var rot:=Basis(Y,i*TAU/n+.419)
		var at:=rot.x*.357+Y*(.346+i*.013)
		if kind in ["chicken","wings"]:
			var tip:=at+rot.x*.419
			cake_layer(tip,.065,.235,CHINA,-1.,rot*Basis(Z,PI/2))
			for j in [-1.,1.]:
				egg(tip+rot.x*.114+rot.z*.062*j,Vector3(.079,.079,.089),CHINA)
		egg(at,Vector3(.38,.176,.226),pick(colours),rot)
		for k in 23:
			var offset:=around(1.)
			var pos:=rot*(offset*Vector3(.345,0.,.182)+Y*.185*sqrt(1.-offset.length_squared()))
			egg(at+pos,Vector3(.068,.067,.062),pick(colours),rot)
	dip(Vector3(-.125,0,-.58),CHINA if kind=="wings" else TOMATO)
	for j in 3: leaf(Vector3(-.595,.223,-.1*j),j)

func chicken():
	fried("chicken")

func tenders():
	fried("tenders")

func plate_of_balls(peanuts:=false):
	if peanuts: bowl()
	else: plate()
	for i in (31 if peanuts else 7):
		var at:=around(.642) if peanuts else X.rotated(Y,i*PI/3)*.475
		at.y=(.846-.418*at.length_squared()) if peanuts else .362
		if i==6 and not peanuts: at=Y*.662
		var radius:=.116 if peanuts else .235
		egg(at,Vector3.ONE*radius,pick(["94501f",BREAD,"cb6935"]))
		if peanuts:
			egg(at+X.rotated(Y,i*.746)*.134,Vector3.ONE*.106,"b96b36")
		else:
			for k in 10:
				var n:=around(.174)
				n.y=sqrt(.231*.231-n.length_squared())
				egg(at+n,Vector3.ONE*.022,TOAST)
	if not peanuts: leaf(Y*.859,.231)

func peanuts():
	plate_of_balls(true)

func corn():
	plate()
	for i in 2:
		var rot:=Basis(Y,-.392)
		var at:=Vector3(.601*i-.296,.368,.456*i-.239)
		for j in 13:
			for k in 12:
				var p:=at+rot.z*(j-6)*.092+rot*Y.rotated(Z,TAU*k/12)*.187
				egg(p,Vector3(.073,.066,.062),pick([HONEY,HONEY,"ffc935",TOAST]))
				if k in [0,1,2,10,11] and rng.randf()<.6: block(p+Y*.064,Vector3.ONE*.045,pick([CREAM,KALE,CUP]),rot)
		cake_layer(at+rot.z*.687,.054,.324,BREAD,-1.,rot*Basis(X,PI/2))

func dog():
	plate()
	for z in [-.387,.389]:
		for i in [-1.,1.]:
			egg(Vector3(0,.325,z+i*.174),Vector3(.738,.214,.202),TOAST)
		egg(Vector3(0,.42,z),Vector3(.839,.146,.148),CRUST)
		var mustard:=[]
		for j in range(-12,13): mustard.append(Vector3(j*.044,.559-.0009*j*j,z+.081*cos(j*1.14)))
		pipe(mustard,.038,HONEY)
		for i in 6: egg(Vector3((i-2.5)*.162,.516,z+.065),Vector3(.026,.018,.036),KALE)

# Street food and pasta.
func taco():
	plate()
	for i in range(-1,2):
		var dir:=Basis(Y,-.32)
		var p:=dir.x*.494*i+Y*.225
		for side:float in [-1.,1.]:
			var rot:=dir*Basis(Z,PI*.5-.275*side)
			cake_layer(p+Y*.16+dir.x*.149*side,.413,.05,"ffcc68",-1.,rot)
		for k in 6:
			var q:=p+dir.z*(k-2.5)*.126
			egg(q+Y*.244,Vector3(.134,.174,.148),pick([COCOA,CRUST]))
			egg(q+Y*.368,Vector3(.142,.087,.096),pick(GREENS),dir)
			for n in 2:
				block(q+Y*.434+around(.083),Vector3(.076,.067,.074),pick([TOMATO,TOMATO,CHINA,HONEY]),dir*Basis(Y,k*1.436))
	lift=.333

func wrap():
	plate()
	for i in [-1.,1.]:
		var rot:=Basis(Y,i*.433)*Basis(X,.239)
		var p:=Vector3(i*.298,.411,-.08)
		cake_layer(p,.306,1.122,FROSTING,.28,rot*Basis(X,-PI*.5))
		ring(p+rot.z*.561,.278,.031,"e2a264",rot*Basis(X,PI*.5))
		cake_layer(p+rot.z*.574,.261,.036,COCOA,-1.,rot*Basis(X,PI*.5))
		for k in 9:
			var end:=rot*X.rotated(Z,k*2.37)
			egg(p+rot.z*.608+end*.186,Vector3(.084,.093,.091),pick([KALE,LIME,TOMATO,CRUST]))
		for k in 4:
			block(p+rot.y*.293+rot.z*(.108-.157*k),Vector3(.263,.01,.043),BREAD,rot)
	egg(Y*.241+Z*.49,Vector3(.14,.142,.137),LIME)
	lift=.36

func crepe(sweet:=true):
	plate()
	for i in 3:
		var turn:=Basis(Y,i*.54-.114)
		var p:=turn*Vector3(.146,.191+i*.066,-.038)
		cake_layer(p,.609,.109,"e9953d",.552,turn,3)
		cake_layer(p+Y*.076,.573,.06,FROSTING,.526,turn,3)
	if sweet:
		for i in 6:
			var v:=X*(.138*i-.349)+Y*.439
			pipe([v-Z*.186-X*.17,v,v+Z*.169+X*.17],.018,COCOA)
		berries(Vector3(-.324,.426,.332))
		berries(Vector3(-.562,.32,.172))
		swirl(Vector3(-.47,.26,-.263))
	else:
		for k in 4: leaf(Vector3(-.516,.259,k*.203-.328),k*.79)
		for k in 3: egg(Vector3(-.429,.369,k*.207-.215),Vector3.ONE*.103,TOMATO)
		dip(Vector3(.029,0.,-.653))

func savory():
	crepe(false)

func pasta(sauce:=TOMATO):
	bowl()
	cake_layer(Y*.623,.8,.045,sauce)
	for k in 45:
		var v:=around(.568)
		var turn:=Basis(Y,k*.812)*Basis(Z,rng.randf_range(-.463,.483))
		ring(v+Y*(.842-.496*v.length_squared()),rng.randf_range(.131,.248),.033,pick(["fbc163",FROSTING,"f9a047"]),turn)
	for k in 4:
		var v:=X.rotated(Y,k*1.571+.463)*.371
		egg(v+Y*.838,Vector3(.24,.092,.237),sauce)
		egg(v+Y*.898,Vector3(.175,.169,.172),COCOA)
	for k in 18: block(around(.646)+Y*.955,Vector3(.103,.016,.023),CHINA,Basis(Y,k))
	for k in 3: leaf(Y*.991,2.09*k)

func lasagna():
	plate()
	for j in 3:
		var p:=Y*(.179+j*.143)
		block(p,Vector3(1.181,.087,.874),TOAST)
		block(p+Y*.074,Vector3(1.163,.089,.875),CUP)
		for i in range(-6,7): egg(p+Z*.446+X*.091*i,Vector3(.058,.059,.061),FROSTING)
	for i in 24:
		var p:=around(.492)*Vector3(1.1,1.,.675)
		egg(p+Y*.597,Vector3(.157,.053,.142),pick([TOAST,FROSTING,FROSTING]))
	for k in 3: leaf(Y*.679,2.09*k)

func flatbread():
	plate()
	for k in 3:
		var origin:=around(.107)+Y*(.169+k*.076)
		egg(origin,Vector3(.682,.084,.635),FROSTING)
		for j in 29:
			var p:=around(.635)
			egg(origin+p+Y*.067,Vector3(.069,.021,.074),pick([TOAST,TOAST,BREAD,"fcba69"]))
	for j in 7: leaf(around(.524)+Y*.409,j,.41)
	dip(Vector3(-.2,0,-.574),CUP)

func kebabs():
	plate()
	for i in range(-1,2):
		var rot:=Basis(Y,.754+i*.107)
		var p:=rot.z*.391*i+Y*.357
		cake_layer(p,.026,1.696,BREAD,-1.,rot*Basis(Z,PI*.5))
		for j in range(-4,5):
			var v:=p+rot.x*.151*j
			var cube:=j%2==0
			if cube:
				block(v,Vector3(.174,.24,.261),pick([COCOA,CRUST,"bd552b"]),rot*Basis(X,j*.37))
				block(v+Y*.143,Vector3(.027,.017,.181),COFFEE,rot)
			else: egg(v,Vector3(.074,.168,.159),pick([KALE,TOMATO,HONEY,CUP]),rot)
	leaf(Vector3(-.485,.21,-.443),.09)

func grits(grain:=FROSTING):
	bowl("b34e3c")
	cake_layer(Y*.618,.812,.057,grain)
	for j in 87:
		var p:=around(.723)
		var h:=.726-.16*p.length_squared()
		egg(p+Y*h,Vector3(.086,.031,.078),pick([grain,CHINA,"fcd899"]))
	for i in 5:
		var rot:=Basis(Y,i*TAU/5.)
		var p:=rot.x*.434+Y*.798
		var arc:=[]
		for j in 8:
			var v:=p+rot*X.rotated(Y,j*.612)*.132
			arc.append(v)
			if j in [2,5]: egg(v+Y*.072,Vector3(.05,.015,.044),FROSTING)
		pipe(arc,.082,"f08354",.221)
		egg(arc[7],Vector3(.109,.081,.06),CUP,rot)
	for i in 28: block(around(.602)+Y*.889,Vector3(.065,.018,.023),KALE,Basis(Y,i*1.07))
	for i in 4: leaf(Y*.91,i*1.57)
	lift=.415

func hot_spuds():
	plate()
	egg(Y*.386,Vector3(.724,.309,.541),"90542c")
	for z in [-.195,.225]:
		egg(Y*.492+Z*z,Vector3(.674,.202,.289),BREAD)
		egg(Y*.522+Z*z*.879,Vector3(.619,.226,.242),FROSTING)
	swirl(Y*.657)
	for k in 48:
		var p:=around(.486)
		var v:=p*Vector3(1.12,1,.646)+Y*(.781-.376*p.length_squared())
		block(v,Vector3(.124,.041,.049),pick([COCOA,KALE,"ffd662"]),Basis(Y,k))
	lift=.446

# Noodle house, soup bowls and rice dishes
func noodle_bowl(pad:=false):
	bowl(BORDER if not pad else "995033")
	cake_layer(Y*.625,.812,.026,"99512a" if not pad else TOAST)
	for i in 29:
		var p:=around(.455)+Y*rng.randf_range(.636,.705)
		ring(p,.203,.022,pick([FROSTING,"ffdb8b"]),Basis(Y,i)*Basis(Z,i*.012))
	if pad:
		for i in 56:
			var v:=around(.641)
			block(v+Y*(.744-.036*v.length()),Vector3(.109,.035,.041),pick([KALE,HONEY,FROSTING,BREAD]),Basis(Y,i*.79))
		for i in 7:
			var p:=X.rotated(Y,i*.894)
			egg(Y*.811+p*.496,Vector3(.123,.061,.075),PEACH,Basis(Y,i*.894))
	else:
		for i in 3:
			block(Vector3(.195*i-.249,.813,-.54),Vector3(.269,.56,.021),"223e30",Basis(Y,i*.24)*Basis(X,-.37))
		for i in 2:
			var base:=Vector3(-.411+i*.364,.744,.292+i*.055)
			egg(base,Vector3(.192,.139,.246),CHINA)
			egg(base+Y*.118,Vector3(.116,.056,.133),HONEY)
		for i in 3:
			var base:=Vector3(.339+i*.096,.714+i*.017,.243-.221*i)
			egg(base,Vector3(.245,.061,.157),"a44d32",Basis(Y,-.39))
			egg(base+Y*.031,Vector3(.197,.031,.112),"e08762",Basis(Y,-.39))
		for i in 31:
			ring(Y*.779+around(.225)-X*.148,.047,.016,pick([KALE,LIME]),Basis(Y,i*1.48)*Basis(X,.31))
	for i in 2:
		var start := Vector3(-.21,.761,-.222-i*.156)
		var end := Vector3(.938,.998,-.416-i*.159)
		pipe([start,end],.032,"7d4328",1.34)
		pipe([end.lerp(start,.173),end],.038,TOMATO)
	lift=.442

func ramen():
	noodle_bowl()

func pad_thai():
	noodle_bowl(true)

func soup(kind:="miso"):
	bowl("8f3223" if kind=="miso" else BORDER)
	cake_layer(Y*.617,.807,.03,{"miso":"ae562b","chowder":"f0c680","onion":"894025","curry":"a49335"}[kind])
	match kind:
		"onion":
			for k in 13: ring(around(.501)+Y*.628,.191,.028,FROSTING)
			for j in range(-1,2):
				var p:=Vector3(j*.298,.708,j*.139)
				block(p,Vector3(.351,.094,.567),BREAD,Basis(Y,-.174))
				egg(p+Y*.061,Vector3(.203,.053,.326),HONEY)
		_:
			for i in 24:
				var p:=around(.719)+Y*.637
				if i%3==0:
					block(p,Vector3(.175,.139,.142),CREAM if kind!="curry" else "e5804e",Basis(Y,i*2.46))
				elif i%3==1:
					block(p,Vector3(.164,.036,.192),"2d532d" if kind=="miso" else PEACH,Basis(Y,i*.61))
				else:
					ring(p,.076,.018,KALE,Basis(Y,i)*Basis(X,.49))
	for j in 9: egg(around(.534)+Y*.65,Vector3(.018,.017,.011),FROSTING)
	leaf(Y*.718,.85)

func chowder():
	soup("chowder")
func curry():
	soup("curry")
func onion():
	soup("onion")

func rice(kind:="fried"):
	bowl()
	var colour: String = FROSTING if kind in ["fried","chicken","bibimbap"] else "e7af32"
	egg(Y*.599,Vector3(.8,.313,.8),colour)
	for i in 121:
		var p:=around(.737)
		p.y=.61+.315*sqrt(1.-p.length_squared()/.684)
		egg(p,Vector3(.069,.041,.037),pick([colour,colour,CHINA,colour,TOAST]) if i%5 else pick([KALE,TOAST,BREAD]),Basis(Y,i*2.177))
	match kind:
		"bibimbap","fried":
			if kind=="bibimbap":
				for j in 5:
					for i in 16:
						var n:=X.rotated(Y,(j+rng.randf()*.83)*TAU/5.)
						var off:=n*rng.randf_range(.247,.687)
						off.y=.987-.291*off.length()
						egg(off,Vector3(.164,.075,.07),[COCOA,TOAST,KALE,"bf5b34",FROSTING][j],Basis(Y,j*.431+i*.128))
				egg(Y*.984,Vector3(.301,.072,.322),CREAM)
				egg(Y*1.038,Vector3(.154,.095,.166),HONEY)
		"chicken","beans":
			for i in 24:
				var n:=around(.631)
				n.x=absf(n.x)-.03
				var p:=n+Y*(1.011-.493*n.length_squared())
				if kind=="chicken": block(p,Vector3(.17,.148,.178),pick(["b0441e",BREAD,"d46c24"]),Basis(Y,i*.537))
				else: egg(p,Vector3(.137,.048,.071),pick(["602a21","79331d","84361b"]),Basis(Y,i*.417))
	for j in 8: block(around(.427)+Y*.969,Vector3(.047,.035,.09),KALE,Basis(Y,j))
	lift=.454
func bibimbap():
	rice("bibimbap")
func tso():
	rice("chicken")
func rice_beans():
	rice("beans")

func sushi(nigiri:=false):
	plate()
	if nigiri:
		for i in range(-1,2):
			var p:=X*.433*i+Y*.237
			egg(p,Vector3(.222,.142,.48),CHINA)
			egg(p+Y*.109,Vector3(.239,.115,.591),"f17141")
			for j in range(-2,3):
				var at:=p+Vector3(.023,.228-.166*pow(.069+j*.186,2),.062+j*.186)
				egg(at,Vector3(.189,.01,.019),"ffbe86",Basis(Y,.365))
	else:
		for i in 7:
			var p:=X.rotated(Y,i*1.047)*(.501 if i<6 else 0.)+Y*.295
			cake_layer(p,.221,.371,"213832")
			cake_layer(p+Y*.053,.199,.282,CHINA)
			cake_layer(p+Y*.162,.106,.075,TOMATO)
			for k in 3:
				block(p+Y*.204+X.rotated(Y,2.094*k)*.069,Vector3(.091,.035,.088),[KALE,PEACH,LIME][k],Basis(Y,k))
	egg(Vector3(-.212,.169,-.742),Vector3(.171,.109,.122),LIME)
	for i in 4: egg(Vector3(.42-i*.044,.19,.622+i*.045),Vector3(.11,.047,.098),"f08b6a",Basis(Z,-.692))

func nigiri():
	sushi(true)

func dumplings():
	plate()
	for i in 6:
		var turn:=Basis(Y,i*PI/3.)
		var pos:=turn.x*.562+Y*.227
		egg(pos,Vector3(.175,.189,.302),FROSTING,turn)
		for k in range(-3,4):
			var p:=pos+turn.z*k*.062+Y*(.213-.012*k*k)
			egg(p,Vector3(.063,.101,.043),CHINA,turn*Basis(Y,.644))
	dip(Vector3.ZERO,COFFEE)
	for j in 4: ring(around(.149)+Y*.376,.036,.013,KALE)

func spring_rolls():
	plate()
	for j in 4:
		var a:=Basis(Y,.617)
		var p:=a.x*(j-1.5)*.282+Y*.261
		cake_layer(p,.139,1.094,TOAST,-1.,a*Basis(X,PI*.5),11)
		for k:float in [-1.,1.]:
			cake_layer(p+a.z*.549*k,.113,.02,BREAD,-1.,a*Basis(X,PI*.5))
			egg(p+a.z*.568*k,Vector3(.067,.037,.067),KALE)
	dip(Vector3(-.48,0,.389),TOMATO)
	leaf(Vector3(-.531,.18,.171),2.)

func edamame():
	bowl()
	for i in 28:
		var rot:=Basis(Y,i*1.104)*Basis(X,.18)
		var at:=around(.537)+Y*(.622+.009*i)
		egg(at,Vector3(.327,.056,.086),KALE,rot)
		for k in range(-1,2):
			egg(at+rot.x*.161*k+Y*.029,Vector3(.102,.063,.072),pick(["8fb349","7eae36","639734"]),rot)

# Ice-cream counter and market basket.
func icecream():
	cake_layer(Y*.606,.027,1.159,TOAST,.422)
	for i in 14:
		for turn:float in [-1.,1.]:
			var pattern:=[]
			for j in 9:
				var t:=j/8.
				pattern.append(Y*(.079+1.061*t)+X.rotated(Y,i*TAU/14.+turn*t*1.327)*(.044+.369*t))
			pipe(pattern,.011,BREAD)
	ring(Y*1.136,.381,.061,"f6b458")
	scoop(Y*1.29,"f89375")
	scoop(Y*1.846-X*.127,FROSTING,.877)
	cherry(Y*2.307-X*.138)
	spread=2.43
	lift=1.276

func scoop(p:Vector3, tone:String, sc:=1.):
	egg(p,Vector3(.47,.453,.47)*sc,tone)
	for j in 13:
		var pos:=p+X.rotated(Y,TAU*j/13)*.383*sc-Y*.125*sc
		egg(pos,Vector3.ONE*rng.randf_range(.085,.108)*sc,tone)
	for j in 21:
		var n:=around(.426)
		n.y=sqrt(.456*.456-n.length_squared())
		egg(p+n*sc,Vector3(.043,.031,.044)*sc,Color(tone).darkened(.06).to_html(false))

func sundae():
	plate(.785)
	cake_layer(Y*.396,.292,.554,BORDER,.56)
	ring(Y*.682,.54,.043,CHINA)
	for j in 3: scoop(X.rotated(Y,TAU*j/3)*.287+Y*.787,[FROSTING,"f4878a","804639"][j],.705)
	icing(Y*.987,.409,COCOA)
	swirl(Y*1.119)
	cherry(Y*1.527)
	for j in 17:
		block(around(.249)+Y*1.234,Vector3(.073,.021,.032),pick([BERRY,HONEY,PEACH,KALE]),Basis(Y,j))
	lift=.742
	spread=2.321

func peaches():
	bowl("b55439")
	for i in 6:
		var pos:=X.rotated(Y,TAU*i/5.)*(.475 if i<5 else 0.)+Y*(.761 if i<5 else .987)
		for j in [-1.,1.]:
			egg(pos+X.rotated(Y,i*.733)*.098*j,Vector3(.225,.288,.275),pick(["e96632","ff9d40","e8702f"]),Basis(Y,i*.733))
		leaf(pos+Y*.279,-.443+i*1.133,.815)
	lift=.548

func custard(pudding:=true):
	plate(.862)
	cake_layer(Y*.337,.551,.476,"ce622d",.681)
	ring(Y*.578,.665,.063,CHINA)
	cake_layer(Y*.59,.619,.03,"ffcb70" if pudding else "c37828")
	if pudding:
		for k in 8:
			var at:=X.rotated(Y,TAU*k/8.)*.456+Y*.628
			var rot:=Basis(Y,k*.873)*Basis(Z,.241)
			cake_layer(at,.148,.069,FROSTING,-1.,rot)
			cake_layer(at+rot.y*.04,.107,.02,"ebbd78",-1.,rot)
			egg(at+rot.y*.055,Vector3(.024,.01,.026),BREAD)
		swirl(Y*.703)
		berries(Y*.712+Vector3(.168,0,.188))
	else:
		for k in 56:
			egg(around(.576)+Y*.603,Vector3(.047,.008,.038),pick([CRUST,BREAD,TOAST]))
		berries(Y*.688)
	lift=.453

func brulee():
	custard(false)

func pie():
	plate()
	cake_layer(Y*.248,.612,.229,TOAST,.797)
	ring(Y*.366,.743,.074,BREAD)
	cake_layer(Y*.367,.689,.024,"a54d1c")
	for k in 27:
		var turn:=Basis(Y,TAU*k/27.)
		egg(turn.x*.751+Y*.381,Vector3(.073,.083,.11),TOAST,turn)
	for j in 3:
		for k in (6+j*4):
			var rot:=Basis(Y,k*TAU/(6.+j*4.)+.3*j)
			var at:=rot.x*(.185*j+.162)+Y*.405
			egg(at,Vector3(.096,.043,.07),COCOA,rot)
			egg(at+Y*.034,Vector3(.092,.029,.063),CRUST,rot)
			egg(at+Y*.06,Vector3(.085,.011,.012),"783314",rot)
	swirl(Y*.456)
	lift=.361

func tiramisu():
	plate()
	for i in 3:
		var p:=Y*(.168+i*.196)
		block(p,Vector3(1.123,.107,.855),"783722")
		block(p+Y*.108,Vector3(1.112,.126,.862),FROSTING)
	for i in 7:
		for j in 5:
			egg(Vector3((i-3)*.157,.75,(j-2)*.17),Vector3(.103,.085,.101),CHINA)
			egg(Vector3((i-3)*.157,.796,(j-2)*.17),Vector3(.096,.055,.089),COCOA)
	for i in 2: leaf(Y*.853,.576+i*2.927)
	lift=.391

func gift():
	var pos:=Y*.451
	block(pos,Vector3(1.086,.892,1.066),BORDER)
	block(Y*.943,Vector3(1.16,.223,1.138),"4a9b7e")
	block(Y*.461,Vector3(.201,.951,1.092),HONEY)
	block(Y*.461,Vector3(1.115,.951,.201),HONEY)
	block(Y*.954,Vector3(.221,.229,1.153),HONEY)
	block(Y*.948,Vector3(1.171,.232,.21),HONEY)
	for s:float in [-1.,1.]:
		pipe([Y*1.131,Vector3(.36*s,1.443,-.08),Vector3(.441*s,1.247,.034),Vector3(0.,1.131,.083)],.064,HONEY)
		pipe([Y*1.132,Vector3(s*.154,1.11,.23),Vector3(s*.325,1.106,.529),Vector3(s*.325,.776,.603)],.056,PEACH)
	egg(Y*1.132,Vector3(.129,.132,.13),HONEY)
	var card:=Basis(X,.1)*Basis(Z,-.264)
	block(Vector3(.272,.649,.572),Vector3(.245,.343,.037),CHINA,card)
	egg(Vector3(.258,.68,.594),Vector3(.067,.072,.025),TOMATO,card)
	lift=.647

func flowers():
	for i in 11:
		var rot:=Basis(Y,TAU*i/7)
		var p:=rot.x*(.443 if i<7 else .153)+Y*(.956 if i<7 else 1.265)
		pipe([rot.x*.149,p*.42,p],.031,BORDER)
		leaf(p*.671+rot.x*.138,i*.877,1.421)
		var turn:=Basis(Y,i*.71)*Basis(Z,-.77)
		var tone: String = [TOMATO,FROSTING,"e47575",HONEY,"b54564"][i%5]
		for k in 8:
			var j:=turn*Basis(Y,k*TAU/8)
			egg(p+j.x*.188,Vector3(.154,.072,.09),tone,j)
		egg(p+turn.y*.046,Vector3(.154,.084,.128),COCOA,turn)
	ring(Y*.377,.094,.053,CUP)
	egg(Y*.385+Z*.116,Vector3(.187,.091,.084),TOMATO)
	lift=.773

func steak():
	plate()
	var rot:=Basis(Y,-.355)
	for i in [-1.,1.]:
		var p:Vector3=rot.x*i*.219+Y*.241+Z*.126
		egg(p,Vector3(.503,.176,.383),"ae5731",rot)
		egg(p+Y*.038,Vector3(.486,.157,.329),COCOA,rot)
	for i in range(-3,4):
		var p:=rot.x*i*.166+Y*(.453-.012*i*i)+Z*.127
		egg(p,Vector3(.021,.014,.227),COFFEE,rot*Basis(Y,.123))
	for k in 4:
		var p:=Vector3(-.247+k*.224,.228,-.43)
		egg(p,Vector3(.14,.107,.138),pick([KALE,TOMATO,LIME]))
	leaf(Vector3(-.342,.409,.263),.549)
	leaf(Vector3(-.428,.412,.205),-.33)

func tapas():
	plate()
	for k in 5:
		var v:=X.rotated(Y,.31*k)*.541+Y*.185
		cake_layer(v,.207,.046,"ab3421")
		cake_layer(v+Y*.025,.18,.022,"da6950")
		for j in 6: egg(v+Y*.038+around(.14),Vector3(.029,.016,.023),FROSTING)
	for j in range(-1,2):
		block(Vector3(.201*j-.056,.245,.425),Vector3(.189,.237,.35),HONEY,Basis(Y,.179))
	for k in 12:
		var p:=X.rotated(Y,1.662+k*.153)*.61+Y*(.166+.007*k)
		cake_layer(p,.182,.042,TOAST,-1.,Basis(Y,k)*Basis(Z,.331))
	for k in 15: egg(Y*.29+around(.236),Vector3(.103,.107,.11),pick(["422d51","64552a",KALE]))
	leaf(Vector3(-.433,.29,.317),.131)

func hummus():
	bowl("478271")
	cake_layer(Y*.617,.815,.049,"f7c790")
	for i in 3: ring(Y*.66,.233+.18*i,.09,"eebb7a")
	cake_layer(Y*.665,.416,.033,HONEY)
	for i in 12: egg(around(.398)+Y*.748,Vector3(.071,.079,.092),TOAST)
	for j in 3: leaf(Y*.833,j*2.094)
	for i in 37: egg(X.rotated(Y,rng.randf()*TAU)*rng.randf_range(.53,.666)+Y*.747,Vector3(.016,.013,.011),pick([CRUST,BREAD,KALE]))

func oysters():
	plate()
	cake_layer(Y*.174,.792,.128,"d3d4cd")
	for j in 7:
		var rot:=Basis(Y,j*TAU/7)
		var p:=rot.x*.562+Y*.263
		egg(p,Vector3(.347,.096,.182),"636478",rot)
		egg(p+Y*.056,Vector3(.324,.078,.158),CHINA,rot)
		egg(p+Y*.092,Vector3(.207,.052,.109),"e3ac88",rot)
		egg(p+Y*.131,Vector3(.032,.024,.039),TOMATO)
	cake_layer(Y*.3,.235,.095,HONEY)
	cake_layer(Y*.352,.191,.025,"fff7ac")
	for k in 4: block(Y*.367,Vector3(.392,.021,.023),CHINA,Basis(Y,PI*k/4))
	leaf(X*.19+Y*.39,.521)

func fritter():
	plate()
	for i in 4:
		var center:=X.rotated(Y,i*PI*.5+.67)*.437+Y*(.22+i*.024)
		cake_layer(center,.318,.228,BREAD)
		cake_layer(center+Y*.104,.313,.039,TOAST)
		for j in 36:
			egg(center+Y*.121+around(.291),Vector3(.038,.032,.033),pick([FROSTING,TOAST,BREAD,"df8a2f"]))
	dip(Vector3.ZERO,CREAM)
	leaf(Y*.446,.571)

func mac():
	bowl("b34027")
	egg(Y*.604,Vector3(.814,.224,.816),"f7a93c")
	for i in 54:
		var p:=around(.728)
		p.y=.879-.411*p.length_squared()
		var line:=[]
		for j in 4: line.append(p+X.rotated(Y,j*.869+i*1.47)*.082)
		pipe(line,.047,pick([TOAST,HONEY,"ffcd55"]))
	for i in 26: egg(around(.611)+Y*.882,Vector3(.025,.018,.029),pick([CRUST,TOAST,FROSTING]))

func churros():
	plate()
	for i in range(-2,3):
		var rot:=Basis(Y,.492+i*.109)
		var p:=rot.x*i*.198+Y*.214
		for j in 7:
			cake_layer(p+rot*X.rotated(Z,j*TAU/7)*.068,.059,1.094,"bf612a" if j%3==1 else BREAD,-1.,rot*Basis(X,PI*.5))
		for k in 16: egg(p+rot.z*rng.randf_range(-.507,.507)+Y*.104+around(.054),Vector3.ONE*.012,FROSTING)
	dip(Vector3(-.454,0,.492),COCOA)

func baklava():
	plate()
	for z in [-.351,.043,.417]:
		for x in [-.43,0.,.43]:
			var p:=Vector3(x,.221,z)
			var turn:=Basis(Y,.285)
			block(p,Vector3(.419,.214,.37),BREAD,turn)
			block(p+Y*.097,Vector3(.42,.063,.371),"766028",turn)
			block(p+Y*.163,Vector3(.414,.117,.367),TOAST,turn)
			for i in 14: block(p+Y*.225+around(.106),Vector3.ONE*.047,pick([LIME,"6f7e2d","b9843b"]),Basis(Y,i))

func strudel():
	plate()
	for i in range(-2,3):
		var p:=Vector3(i*.266,.262,0.)
		egg(p,Vector3(.163,.217,.41),TOAST)
		for j in 5: egg(p+Z*(j-2)*.132+Y*.174,Vector3(.091,.067,.093),FROSTING)
	for i in 3: egg(Vector3(.627,.241,.163-.151*i),Vector3(.049,.085,.067),COCOA)
	berries(Vector3(-.229,.214,.52))

# Saturday Market. The jar lids carry the color of their stall. Each tag
# and lid motif needs to stay legible down to the little inventory size.
func _preserves(glass: String, fruit: String, check: String):
	lift=.7
	spread=2.08
	cake_layer(Y*.118,.445,.135,glass,.544)
	ring(Y*.091,.445,.038,CHINA)
	cake_layer(Y*.61,.542,.888,glass)
	cake_layer(Y*1.112,.542,.133,glass,.43)
	cake_layer(Y*1.204,.422,.089,check)
	ring(Y*1.229,.429,.028,FROSTING)
	# Soft octagonal folds in the fabric seal.
	cake_layer(Y*1.257,.578,.236,check,.496,Basis.IDENTITY,16)
	for k in 16:
		var b:=Basis(Y,TAU*k/16.)
		egg(b.z*.53+Y*1.185,Vector3(.12,.136,.057),check,b*Basis(X,-.281))
		block(b.z*.498+Y*1.271,Vector3(.034,.224,.062),FROSTING,b*Basis(X,-.256))
	for i in range(-2,3):
		for b in [Basis.IDENTITY, Basis(Y,PI/2.)]:
			var d:=.168*i
			block(b.x*d+Y*1.379,Vector3(.056,.011,2.*sqrt(.234-d*d)),FROSTING,b)
	ring(Y*1.276,.511,.03,COFFEE)
	cake_layer(Y*.55,.549,.493,CHINA)
	for h in [.327,.776]: ring(Y*h,.548,.021,check)
	var turn:=Basis(Y,.34)
	for side in [-1.,1.]:
		var e:Vector3=turn*Vector3(side*.062,.602,.556)
		egg(e,Vector3(.116,.155,.056),fruit,turn*Basis(Z,-side*.236))
		leaf(e+Y*.161+turn.x*.021*side,-.37,.517)
		var a:float=.657*side+.34
		egg(Z.rotated(Y,a)*.54+Y*.59,Vector3(.046,.044,.032),check)
	for j in range(2):
		var a:float=1.165+j*.133
		var d:=Z.rotated(Y,-a)
		pipe([d*.55+Y*.819,d*.548+Y*1.018,d*.49+Y*1.097],.016,FROSTING)
		pipe([d*.55+Y*.21,d*.549+Y*.301],.015,CHINA)

func honey():
	_preserves("d47c10","ef9715","e99527")
	var turn:=Basis(Y,.25)*Basis(Z,.6)
	var tip:=Vector3(.58,.647,.512)
	pipe([tip-turn.y*.583,tip],.041,TOAST)
	for i in 5:
		cake_layer(tip+turn.y*.06*i,.134-.014*absf(i-2),.047,BREAD,-1.,turn)

func pickles():
	_preserves("698238","789934","468769")
	for k in 6:
		var b:=Basis(Y,k*.68-1.22)
		cake_layer(b.z*.502+Y*.926,.107,.071,LIME,-1.,b*Basis(X,1.62))

func jam():
	_preserves("832640","a22a50","c64446")
	lift=.585
	spread=2.155
	berries(Vector3(-.307,.114,.55))
	berries(Vector3(.036,.096,.735))

func honeytoast(berry:=false):
	plate()
	for i in 2:
		var b:=Basis(Y,.24-i*.57)
		var p:=Vector3(i*.31-.178,.193+i*.208,i*-.14+.13)
		egg(p,Vector3(.673,.157,.448),BREAD,b)
		egg(p+Y*.066,Vector3(.632,.119,.415),FROSTING,b)
		egg(p+Y*.121,Vector3(.541,.11,.353),"972b51" if berry else CREAM,b)
		if i==0: continue
		if berry:
			for k in 3:
				var f:=p+b.x*(k-1)*.303+Y*.251
				for j in 7:
					egg(f+X.rotated(Y,TAU*j/7.)*.09,Vector3.ONE*.087,pick(["4b2443","552852","392643"]))
				egg(f+Y*.092,Vector3.ONE*.107,BLUE)
			leaf(p+Y*.349+Z*.136,-.374,.687)
		else:
			for j in range(-1,2):
				for k in range(-2,3):
					var f:=p+Y*.259+b*Vector3(k*.137,0.,(j+.5*abs(k%2))*.156)
					cake_layer(f,.097,.137,"ffbf3e",-1.,b,6)
					cake_layer(f+Y*.068,.078,.021,"d57012",-1.,b,6)
			for m in [-1.,1.]:
				var tip:Vector3=p+b.x*m*.412
				pipe([tip+Y*.28,tip+Y*.163+b.z*.207,tip+Y*.026+b.z*.367],.042,HONEY)
	berries(Vector3(-.412,.183,.376))
	lift=.405

func jamtoast():
	honeytoast(true)

func jamroll():
	plate()
	for j in 2:
		var p:=Vector3(.766*j-.383,.242,.185-j*.363)
		for n in 2:
			var layer:=p+Y*n*.299+Z*n*-.045
			cake_layer(layer,.377,.166,TOAST,.413)
			ring(layer+Y*.046,.383,.048,FROSTING)
			egg(layer+Y*.094,Vector3(.396,.113,.403),TOAST)
		cake_layer(p+Y*.167,.413,.107,BERRY)
		for k in 7:
			egg(p+X.rotated(Y,k*.91)*.362+Y*.14,Vector3(.095,.069,.094),BERRY)
		berries(p+Y*.503)
	leaf(Vector3(.39,.167,.53),.259)
	lift=.397

func shortbread():
	plate()
	for k in 5:
		var p:=X.rotated(Y,k*TAU/5.)*.471+Y*(.185+.046*k)
		cake_layer(p,.349,.119,BREAD)
		cake_layer(p+Y*.034,.344,.107,FROSTING)
		var a:=Basis(Y,k*.785)
		pipe([p-a.z*.242+Y*.082,p+Y*.093,p+a.z*.223+Y*.082],.014,KALE)
		for j in 4:
			for d in [-1.,1.]:
				var q:Vector3=p+a.z*(.044-j*.065)+a.x*.059*d+Y*.103
				egg(q,Vector3(.086,.033,.041),pick(["a079b8","855c9c","ad82cb"]),a*Basis(Y,.34*d))

func dill():
	plate(.926)
	for k in 3:
		var b:=Basis(Y,.251*k-.622)
		var p:=X*(k-1)*.35+Y*(.267+.113*k)
		egg(p,Vector3(.193,.161,.697),"557535",b)
		egg(p+Y*.089,Vector3(.19,.123,.675),"c4cf65",b)
		for j in range(-4,5):
			egg(p+b.z*.118*j+b.x*.039*(j%2)+Y*(.214-.0038*j*j),Vector3(.026,.018,.055),FROSTING,b)
	leaf(Vector3(-.46,.362,.476),.388)

func chips_dill():
	bowl("578559")
	for j in 3:
		for n in 12-j*4:
			var b:=Basis(Y,j*.65+TAU*n/(12.-4.*j))*Basis(X,.192-j*.104)*Basis(Z,.391)
			var p:=b.z*(.585-.231*j)+Y*(.717+.094*j)
			cake_layer(p,.213,.058,"497038",-1.,b)
			cake_layer(p+b.y*.032,.185,.029,pick(["adbf4f","ccd15b","aaca65"]),-1.,b)
			for k in 3:
				var u:=b*Basis(Y,k*TAU/3.)
				egg(p+u.y*.051+u.x*.074,Vector3(.054,.013,.022),FROSTING,u)
	leaf(Y*.977,.182)
	lift=.476

func cheeseboard():
	cake_layer(Y*.124,.953,.155,CRUST)
	cake_layer(Y*.211,.95,.057,TOAST)
	ring(Y*.239,.899,.011,CRUST)
	for j in 6:
		var b:=Basis(Y,j*.328+.3)
		var p:=b.x*.56+Y*.294
		cake_layer(p,.202,.099,CHINA,-1.,b*Basis(Z,.434),8)
		for k in 4:
			egg(p+b.z*(k-1.5)*.061+Y*.053,Vector3.ONE*.018,TOAST)
	for j in 3:
		var b:=Basis(Y,.106+j*.071)
		var p:=Vector3(-.588+j*.202,.431,-.235)
		block(p,Vector3(.199,.38,.417),HONEY,b)
		for k in 3: egg(p+Y*.189+around(.085),Vector3(.029,.016,.03),"d7731e")
	for j in 3:
		var p:=Vector3(.259-j*.181,.328+j*.042,.35)
		cake_layer(p,.39,.151,FROSTING,-1.,Basis(Y,.1*j+.443),3)
	for k in 21:
		var p:=Vector3(-.559,.353+k*.01,.327)+around(.228)
		egg(p,Vector3(.091,.101,.089),pick([BLUE,"532749","743255"]))
	leaf(Vector3(-.543,.618,.145),.627,1.04)

func hibiscus():
	drink("hibiscus")
	var p:=Vector3(.261,1.32,.348)
	for k in 5:
		var b:=Basis(X,.545)*Basis(Y,k*TAU/5.)
		egg(p+b.x*.104,Vector3(.144,.035,.096),"dc4160" if k%2 else "ff7383",b)
	egg(p+Y*.051,Vector3.ONE*.067,HONEY)
