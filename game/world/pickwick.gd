extends RefCounted
## Pickwick shopping center, Augusta St at Wilmont Ln. Local +X follows the
## row toward Mauldin, +Z faces the forecourt. See docs/PICKWICK.md.
const SHAPES = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const ORIGIN := Vector2(1965.2, 4187.5)
const ALONG := Vector2(.63505616, .77246597)
const OUT := Vector2(-.77246597, .63505616)
const FRAME := Basis(Vector3(ALONG.x, 0., ALONG.y), Vector3.UP, Vector3(OUT.x, 0., OUT.y))
const DOOR := 11.35
const FRONT := -1.95
# The surveyed outline includes the projecting canopy. Keep the actual
# walk under it clear of walls. Three contiguous boxes follow the rear step.
# Left, right, back, front, roof height.
const WINGS := [[-28.55,-10.55,-25.95,-2.85,5.15], [-10.55,-.4,-21.4,-2.85,5.15],
	[-.4,26.95,-27.3,FRONT,5.56]]
const BRICK := Color("a34d36a0")
const MILK := Color("fff2d4")
const METAL := Color("423933")
const GLASS := Color("31515d65")
const GOLD := Color("e2b162")
const RED := Color("bb3b36")

static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG*x + OUT*z

static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, w._at(ORIGIN, w.Y.main_walk))

static func reserve(w):
	var pose := _pose(w)
	for wing in WINGS:
		var l: float = wing[0]
		var r: float = wing[1]
		var b: float = wing[2]
		var f: float = wing[3]
		var h: float = wing[4]
		w._index_poly(PackedVector2Array([site(l,b),site(r,b),site(r,f),site(l,f)]))
		var solid := BoxShape3D.new()
		solid.size = Vector3(r-l, h+5., f-b)
		w._collide(solid, pose.translated_local(Vector3((l+r)*.5,(h-5.)*.5,(b+f)*.5)))
	# Same ground registration as the Main St walk. Preserve the two mapped
	# sidewalks along Augusta, including the one between the verge and stalls.
	var apron := PackedVector2Array([site(-28.55,-2.85),site(-.4,-2.85),site(-.4,FRONT),
		site(26.95,FRONT),site(26.95,1.73),site(-28.55,1.73)])
	w._polys("plaza", [apron], w.Y.main_walk, w.COL.road)
	w._cw_add(site(-28.55,-.56),site(26.95,-.56),2.29,"zone")

static func forecourt() -> Dictionary:
	# Surveyed apron trimmed to the game's sidewalk. Only seed parked cars
	# away from the full width of the path to the double doors and menu.
	var cars := []
	for x: float in [-24., -12., -9., 0., 18., 24.]:
		var p := site(x,5.25)
		cars.append([p.x,p.y,(-OUT).angle()])
	for x: float in [-27.,-21.,-18.,20.]:
		var p := site(x,18.65)
		cars.append([p.x,p.y,OUT.angle()])
	return {"k":"lot","cars":cars,"ring":[site(-39.06,9.),site(-30.55,9.),site(-30.55,-1.1),
		site(-28.55,-1.1),site(-28.55,1.72),site(26.95,1.72),site(26.95,-1.95),
		site(30.8,-1.95),site(30.8,21.86),site(-30.65,23.79),site(-35.,17.55),site(-39.06,17.55)]}

static func _wall(st: SurfaceTool, a: Vector2, b: Vector2, top: float, tint: Color, bottom := -5.):
	var p := Vector3(a.x, bottom, a.y)
	var q := Vector3(b.x, bottom, b.y)
	var up := Vector3.UP * (top-bottom)
	var u := a.distance_to(b)
	SHAPES.quad(st,p,q,q+up,p+up,tint,[Vector2(0,bottom),Vector2(u,bottom),Vector2(u,top),Vector2(0,top)])

static func _shell(st: SurfaceTool):
	for wing in WINGS:
		var l: float = wing[0]
		var r: float = wing[1]
		var b: float = wing[2]
		var f: float = wing[3]
		var h: float = wing[4]
		var tint := BRICK if f == FRONT else Color("924e3da0")
		_wall(st,Vector2(l,f),Vector2(r,f),h,tint)
		_wall(st,Vector2(r,b),Vector2(l,b),h,tint)
		SHAPES.quad(st,Vector3(l,h,f),Vector3(r,h,f),Vector3(r,h,b),Vector3(l,h,b),
			Color("ada491") if f == FRONT else Color("d0ccc1"))
	# Exposed returns only, including the small change in roof elevation.
	_wall(st,Vector2(-28.55,-25.95),Vector2(-28.55,-2.85),5.15,BRICK)
	_wall(st,Vector2(-10.55,-21.4),Vector2(-10.55,-25.95),5.15,BRICK)
	_wall(st,Vector2(-.4,-27.3),Vector2(-.4,-21.4),5.56,BRICK)
	_wall(st,Vector2(-.4,-21.4),Vector2(-.4,-2.85),5.56,BRICK,5.15)
	_wall(st,Vector2(-.4,-2.85),Vector2(-.4,FRONT),5.56,BRICK)
	_wall(st,Vector2(26.95,FRONT),Vector2(26.95,-27.3),5.56,BRICK)
	for unit in [Vector3(-19.,5.15,-22.),Vector3(-14.,5.15,-19.),Vector3(6.,5.56,-19.),
			Vector3(14.,5.56,-14.),Vector3(20.,5.56,-9.),Vector3(23.,5.56,-23.)]:
		SHAPES.box(st,unit+Vector3.UP*.28,Vector3(1.5,.56,1.26),Color("a29b8d"))
		SHAPES.box(st,unit+Vector3.UP*.60,Vector3(1.56,.1,1.33),Color("dedaca"))
		SHAPES.box(st,unit+Vector3.UP*.67,Vector3(.82,.08,.82),Color("565454"))

static func _canopy(st: SurfaceTool, l: float, r: float, f: float, h: float, depth: float):
	var x := (l+r)*.5
	var face := f+depth
	SHAPES.box(st,Vector3(x,h,f),Vector3(r-l,.16,.32),MILK)
	SHAPES.box(st,Vector3(x,3.53,face-depth*.5),Vector3(r-l,.38,depth),Color("b2a086"))
	SHAPES.box(st,Vector3(x,3.73,face),Vector3(r-l,.12,.19),MILK)
	SHAPES.box(st,Vector3(x,3.42,face),Vector3(r-l,.40,.13),Color("d1c3a6"))
	SHAPES.box(st,Vector3(x,3.44,face+.073),Vector3(r-l,.04,.025),Color("887464"))
	SHAPES.box(st,Vector3(x,3.22,face),Vector3(r-l,.085,.17),Color("705944"))
	for i in floori((r-l)/4.):
		SHAPES.box(st,Vector3(l+2.+i*4.,3.325,face-.88),Vector3(1.25,.06,.27),Color("ffe4ae31"))

static func _pane(st: SurfaceTool, x: float, y: float, f: float, width: float, height: float, tint: Color):
	var a := Vector3(x-width*.5,y-height*.5,f)
	var u := Vector3.RIGHT*width
	var v := Vector3.UP*height
	SHAPES.quad(st,a,a+u,a+u+v,a+v,tint)

static func _window(st: SurfaceTool, l: float, r: float, f: float, bottom: float, panes: int, tint: Color):
	var top := 3.21
	var stride := (r-l)/panes
	_pane(st,(l+r)*.5,(top+bottom)*.5,f+.04,r-l,top-bottom,tint)
	# Groups of reflected highlights, broken by the mullions. The shade
	# is rolled partway down over the pharmacy's display windows.
	for i in range(0,panes,3):
		var x := l+stride*i
		var p := Vector3(x+stride*.04,bottom+.06,f+.058)
		var u := Vector3.RIGHT*stride*.21
		var d := Vector3(stride*.58,top-bottom-.12,0.)
		SHAPES.quad(st,p,p+u,p+u+d,p+d,Color("56778465"))
		p += Vector3.RIGHT*stride*.29
		SHAPES.quad(st,p,p+u*.33,p+u*.33+d,p+d,Color("67859065"))
	_pane(st,(l+r)*.5,top-.195,f+.068,r-l,.39,Color("283b4165"))
	if tint == GLASS:
		_pane(st,(l+r)*.5,2.72,f+.071,r-l,.36,Color("b7a276"))
		for j in 4:
			_pane(st,(l+r)*.5,2.58+j*.085,f+.082,r-l,.022,Color("897659"))
	for i in panes+1:
		SHAPES.box(st,Vector3(l+i*stride,(top+bottom)*.5,f+.09),Vector3(.075,top-bottom,.14),METAL)
	SHAPES.box(st,Vector3((l+r)*.5,bottom,f+.10),Vector3(r-l+.12,.11,.23),Color("dcc8a0"))

static func _door(st: SurfaceTool, x: float, f: float, y: float, double_door: bool):
	var width := 1.9 if double_door else 1.12
	_pane(st,x,1.48+y,f+.047,width,3.3,Color("243d4565"))
	for side in [-1.,1.]:
		SHAPES.box(st,Vector3(x+side*width*.5,1.48+y,f+.11),Vector3(.085,3.34,.16),METAL)
	for rail in [.075,1.04,2.45]:
		SHAPES.box(st,Vector3(x,rail+y,f+.13),Vector3(width,.092,.11),Color("9b8769"))
	if double_door:
		SHAPES.box(st,Vector3(x,1.2+y,f+.12),Vector3(.09,2.46,.17),METAL)
		for i in 6:
			SHAPES.box(st,Vector3(x+(i-2.5)*.285,1.2+y,f+.083),Vector3(.024,2.37,.032),Color("6a5a49"))
		for offset in [-.43,.43]:
			var mid := Vector3(x+offset,1.74+y,f+.112)
			for j in 4:
				var a := Vector2.from_angle(j*PI*.5)
				var b := Vector2.from_angle((j+1)*PI*.5)
				SHAPES.beam(st,mid+Vector3(a.x*.19,a.y*.27,0.),mid+Vector3(b.x*.19,b.y*.27,0.),.031,GOLD)
	for side in ([-1.,1.] if double_door else [1.]):
		SHAPES.box(st,Vector3(x+side*.26,1.07+y,f+.21),Vector3(.42,.072,.074),MILK)

static func _label(root: Node3D, words: String, at: Vector3, width: float, font: Font, far: float):
	var label := Label3D.new()
	label.text = words
	label.font = font
	label.font_size = 96
	label.pixel_size = width / font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x
	label.position = at
	label.modulate = MILK
	label.outline_modulate = Color("562e25")
	label.outline_size = 5
	label.double_sided = false
	label.visibility_range_end = far
	root.add_child(label)

static func _counter(st: SurfaceTool):
	# A small original soda-window display. Three fluted glasses with ice
	# cream, straws and cherries on the glass.
	var f := FRONT+.1
	for i in 3:
		var x := 1.08+i*1.43
		var a := Vector3(x,1.51,f)
		var tint: Color = [Color("ee936c"),Color("f7cc82"),Color("98d1ba")][i]
		SHAPES.beam(st,a+Vector3(0.,.28,0.),a+Vector3(.15,.85,0.),.054,RED)
		SHAPES.quad(st,a+Vector3(-.09,0.,.04),a+Vector3(.09,0.,.04),
			a+Vector3(.185,.42,.04),a+Vector3(-.185,.42,.04),tint)
		_pane(st,x,1.49,f+.04,.29,.046,MILK)
		_pane(st,x,1.91,f+.06,.43,.072,MILK)
		for scoop in [[-.09,.53,.115,MILK],[.08,.52,.12,MILK],[.0,.62,.094,MILK],[-.03,.74,.053,RED]]:
			var mid := a+Vector3(scoop[0],scoop[1],.035+scoop[0]*.09)
			for j in 4:
				var half := Vector3.RIGHT*float(scoop[2])
				var p := half.rotated(Vector3.BACK,j*PI*.5)
				SHAPES.quad(st,mid,mid+p,mid+p.rotated(Vector3.BACK,PI*.25),
					mid+p.rotated(Vector3.BACK,PI*.5),scoop[3])

static func _shops(st: SurfaceTool, root: Node3D):
	_canopy(st,-.4,26.95,FRONT,5.56,2.43)
	_canopy(st,-28.55,-.4,-2.85,5.15,1.72)
	# Tall brick kick wall, long ribbon of glass, brass-trimmed double door
	# at the right. The existing menu stands by its right-hand sidelight.
	_window(st,.35,10.38,FRONT,1.39,7,GLASS)
	_window(st,12.34,13.26,FRONT,1.39,1,GLASS)
	_door(st,DOOR,FRONT,.12,true)
	_label(root,"PICKWICK PHARMACY",Vector3(6.8,4.68,FRONT+.14),13.01,FONTS.heading(),210.)
	_label(root,"3219",Vector3(DOOR,2.73,FRONT+.19),.54,FONTS.bold(),48.)
	_counter(st)
	SHAPES.box(st,Vector3(7.50,1.98,FRONT+.205),Vector3(4.97,.71,.09),RED)
	for h in [1.68,2.28]:
		_pane(st,7.5,h,FRONT+.26,4.88,.03,GOLD)
	_label(root,"SODA FOUNTAIN",Vector3(7.5,1.98,FRONT+.29),4.25,FONTS.caps(),82.)
	# County site-address points locate three bays toward Wilmont and
	# two toward Mauldin. Their trim and displays are interpretations.
	for bay in [[-28.15,-17.72,-2.85,-.22,"558178"],[-17.18,-9.92,-2.85,-.17,"c19661"],
			[-9.42,-.89,-2.85,-.07,"56868d"],[14.04,18.34,FRONT,.21,"78855e"],[18.95,26.4,FRONT,.33,"cb652f"]]:
		var l: float = bay[0]
		var r: float = bay[1]
		var f: float = bay[2]
		var y: float = bay[3]
		var trim := Color(bay[4])
		var x := (l+r)*.5
		_door(st,l+.63,f,y,false)
		_window(st,l+1.23,r,f,.62+y,roundi((r-l-1.23)/1.42),Color("45647065"))
		SHAPES.box(st,Vector3(x,2.93,f+.17),Vector3(r-l,.61,.24),trim)
		SHAPES.box(st,Vector3(x,2.64,f+.27),Vector3(r-l,.065,.14),MILK)
		# Low display shelves, stacks of parcels and little pendant lights.
		var shelf := (l+1.23+r)*.5
		_pane(st,shelf,.9+y,f+.079,r-l-1.24,.09,Color("967455"))
		for i in floori((r-l-1.7)/.66):
			var shade := (i*7+int(absf(l)))%5
			if shade == 0: continue
			var height := .1+.073*shade
			_pane(st,l+1.68+i*.66,.94+y+height*.5,f+.104,.49,height,trim.lightened(.11*(shade%3)))
		for i in floori((r-l-1.4)/2.2):
			var at := l+2.41+i*2.2
			_pane(st,at,2.4,f+.074,.032,.47,METAL)
			_pane(st,at,2.19,f+.079,.21,.12,Color("ffce7a31"))

static func _stripe(st: SurfaceTool, w, pose: Transform3D, x: float, start: float, finish: float):
	var prev: Vector3 = pose.affine_inverse() * w._at(site(x,start),w.PARKING_LIFT+.026)
	var side := Vector3.RIGHT*.055
	for i in 6:
		var z := lerpf(start,finish,(i+1.)/6.)
		var p: Vector3 = pose.affine_inverse() * w._at(site(x,z),w.PARKING_LIFT+.026)
		SHAPES.quad(st,prev-side,p-side,p+side,prev+side,Color("e5dcca"))
		prev = p

static func build(w):
	var root := Node3D.new()
	root.name = "Pickwick"
	root.transform = _pose(w)
	w.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st)
	SHAPES.emit(root,st,"ShopRow",mat,900.)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shops(st,root)
	# Close the exposed vertical edge between the two draped surfaces.
	var lip: Vector3 = root.transform.affine_inverse()*w._at(site(-28.55,1.73),w.Y.main_walk)
	for i in 56:
		var x := minf(-27.55+i,26.95)
		var next: Vector3 = root.transform.affine_inverse()*w._at(site(x,1.73),w.Y.main_walk)
		SHAPES.quad(st,lip-Vector3.UP*.15,next-Vector3.UP*.15,next,lip,Color("ab9980"))
		lip = next
	for i in 18:
		var x := -25.5+i*3.
		if x < 9. or x > 14.: _stripe(st,w,root.transform,x,2.35,7.5)
	for x in [-28.5,-25.5,-22.5,-19.5,-16.5,-13.5,-10.5,12.5,15.5,18.5,21.5,24.5,27.5]:
		_stripe(st,w,root.transform,x,16.05,21.35)
	SHAPES.emit(root,st,"Frontage",mat,255.)
