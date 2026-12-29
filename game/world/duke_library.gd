extends RefCounted
## Furman, James Buchanan Duke Library. Local +Z faces the fountains.
## The origin bisects the two long sides of the mapped Joseph Vaughn Plaza
## at the portico. The 1956 building steps down to an arc on the lake side.
const M = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const SOURCE := "osm/way/59433912" # buildings.json #436
const ORIGIN := Vector2(-3432.81,-8759.61)
const ALONG := Vector2(.57357644,-.81915204)
const OUT := Vector2(.81915204,.57357644)
const FRAME := Basis(Vector3(ALONG.x,0,ALONG.y),Vector3.UP,Vector3(OUT.x,0,OUT.y))
const BRICK := Color("9b4530a0")
const WALK := Color("a95740a0")
const STONE := Color("f4e3c4")
const TRIM := Color("fff2d9")
const SHADE := Color("b89c7d")
const SLATE := Color("303e51")
const GLASS := Color("34556865")
const IRON := Color("303039")
const GOLD := Color("efbd5e")
const PURPLE := Color("593593")
const DOOR := -12.8
const DECK := 1.02
const PIER := [-10.5,-6.3,-2.1,2.1,6.3,10.5]
const FIGURE := Vector3(7.25,0,15.35)
# x bounds, z bounds, eave. Narrow gabled stacks flank the reading room.
const WINGS := [[-35.8,-25.,-82.4,-8.,5.95],[24.65,35.3,-82.,-5.2,5.95]]
const BOW := [Vector2(-19.6,-84.8),Vector2(-15.2,-86.7),Vector2(-10.4,-88.4),
	Vector2(-6.1,-89.),Vector2(-1.2,-89.4),Vector2(4.,-89.2),Vector2(8.8,-88.3),
	Vector2(13.85,-86.7),Vector2(18.7,-84.5)]

static func site(x: float, z: float) -> Vector2:
	return ORIGIN+ALONG*x+OUT*z

static func _pose(w) -> Transform3D:
	return Transform3D(FRAME,w._at(ORIGIN,.19))

static func _solid(w, pose: Transform3D, at: Vector3, size: Vector3):
	var shape := BoxShape3D.new()
	shape.size = size
	w._collide(shape,pose.translated_local(at))

# The continuous rise through the noses of the stone treads also works on wheels.
static func _slope(w, pose: Transform3D, x: float, width: float, a: Vector2, b: Vector2):
	var axis := Basis(Vector3.RIGHT, -a.direction_to(b).angle())
	var mid := (a+b)*.5
	_solid(w,pose*Transform3D(axis,Vector3(x,mid.y,mid.x)),Vector3(0,-.2,0),Vector3(width,.4,a.distance_to(b)))

# Preserve a solid roof for landings. The soffit over the steps stays
# high enough to leave the entire portico open between the brick piers.
static func _roof(w, pose: Transform3D, eave: Vector3, opposite: Vector3, a: Vector3, b: Vector3):
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array([a,b])
	for x in [eave.x,opposite.x]:
		for z in [eave.z,opposite.z]:
			points.append(Vector3(x,eave.y,z))
			points.append(Vector3(x,opposite.y,z))
	shape.points = points
	w._collide(shape,pose)

static func clearing() -> PackedVector2Array:
	return PackedVector2Array([site(-18,-8),site(20,-8),site(20,24),site(-18,24)])

static func reserve(w):
	var pose := _pose(w)
	w._index_line([site(-10.7,0),site(10.7,0)],3.)
	for wing in WINGS:
		var mid: float = (wing[0]+wing[1])*.5
		_solid(w,pose,Vector3(mid,0,(wing[2]+wing[3])*.5),Vector3(wing[1]-wing[0],11.9,wing[3]-wing[2]))
		_roof(w,pose,Vector3(mid-5.8,5.95,wing[2]-.38),Vector3(mid+5.8,5.8,wing[3]+.38),
			Vector3(mid,8.85,wing[2]-.38),Vector3(mid,8.85,wing[3]+.38))
	_roof(w,pose,Vector3(-20,14.19,-12.48),Vector3(19.1,14.,-47.28),
		Vector3(-7.2,19.1,-29.88),Vector3(6.3,19.1,-29.88))
	for x in [-7.2,6.3]:
		_solid(w,pose,Vector3(x,20.46,-29.85),Vector3(1.52,4.,1.7))
	_roof(w,pose,Vector3(-11.48,9.27,.46),Vector3(11.48,8.68,DOOR-.3),
		Vector3(0,13.92,.46),Vector3(0,13.92,DOOR-.3))
	_solid(w,pose,Vector3(-.175,0,-47.57),Vector3(49.65,11.6,68.66))
	_solid(w,pose,Vector3(-.45,4.,-29.9),Vector3(38.3,20.,34.2))
	var bow := ConvexPolygonShape3D.new()
	var hull := PackedVector3Array()
	for p: Vector2 in BOW+[Vector2(18.7,-47),Vector2(-19.6,-47)]:
		for y in [-6.,11.]: hull.append(Vector3(p.x,y,p.y))
		var top := p.lerp(Vector2(-.45,-66.),.34)
		hull.append(Vector3(top.x,13.7,top.y))
	bow.points = hull
	w._collide(bow,pose)
	for side in [-1.,1.]:
		_solid(w,pose,Vector3(10.55*side,.46,12.93),Vector3(.62,.92,2.))
		_solid(w,pose,Vector3(11.42*side,1.85,10.81),Vector3(.21,3.7,.21))
	for x in PIER:
		_solid(w,pose,Vector3(x,4.75,-.68),Vector3(1.,7.5,1.))
	_solid(w,pose,Vector3(0,DECK-1.28,DOOR*.5),Vector3(22.4,2.56,-DOOR))
	_solid(w,pose,Vector3(-.4,-.5,9.5),Vector3(23.2,1.,19.))
	_slope(w,pose,0,15.,Vector2(0,DECK),Vector2(2.7,0))
	_slope(w,pose,0,24.,Vector2(19,0),Vector2(22.5,-.81))
	_slope(w,pose,0,24.,Vector2(22.5,-.81),Vector2(25,-.94))
	# An unbroken side approach from the campus walk to the porch.
	_slope(w,pose,12.95,3.5,Vector2(-7,DECK),Vector2(9,0))
	_solid(w,pose,Vector3(12.95,DECK-.85,-9.9),Vector3(3.5,1.7,5.8))
	_solid(w,pose,Vector3(12.95,-.5,14),Vector3(3.5,1.,10.))
	_slope(w,pose,13.35,2.7,Vector2(19,0),Vector2(25,-.94))
	_solid(w,pose,FIGURE+Vector3.UP*1.28,Vector3(.78,2.56,.76))
	_solid(w,pose,Vector3(9.78,.25,17.72),Vector3(4.,.5,.64))

var st := SurfaceTool.new()

func build(w):
	var root := Node3D.new()
	root.name = "DukeLibrary"
	root.transform = _pose(w)
	w.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_building()
	_portico()
	_court()
	st.index()
	M.emit(root,st,"Library",mat,950.)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_front(root)
	_plaza(root)
	st.index()
	M.emit(root,st,"VaughnPlaza",mat,230.)

func _box(x: float, y: float, z: float, width: float, height: float, depth: float, color: Color):
	M.box(st,Vector3(x,y,z),Vector3(width,height,depth),color)

func _panel(at: Vector3, side: Vector3, up: Vector3, color: Color):
	var a := at-(side+up)*.5
	var uv := Vector2(side.length(),up.length())
	M.quad(st,a,a+side,a+side+up,a+up,color,[Vector2.ZERO,Vector2(uv.x,0),uv,Vector2(0,uv.y)])

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color):
	st.set_color(color)
	st.set_normal((b-a).cross(c-a).normalized())
	st.set_uv(Vector2.ZERO)
	for p in [a,c,b]: st.add_vertex(p)

func _wall(a: Vector2, b: Vector2, h: float):
	var d := b-a
	var mid := (a+b)*.5
	_panel(Vector3(mid.x,(h-6.)*.5,mid.y),Vector3(d.x,0,d.y),Vector3.UP*(h+6.),BRICK)

func _block(l: float, r: float, b: float, f: float, h: float):
	_wall(Vector2(l,f),Vector2(r,f),h)
	_wall(Vector2(r,b),Vector2(l,b),h)
	_wall(Vector2(l,b),Vector2(l,f),h)
	_wall(Vector2(r,f),Vector2(r,b),h)
	_box((l+r)*.5,h,(b+f)*.5,r-l+.52,.34,f-b+.52,STONE)

func _window(at: Vector3, side: Vector3, width: float, height: float):
	var n := side.cross(Vector3.UP)
	_panel(at+n*.04,side*width,Vector3.UP*height,STONE)
	_panel(at+n*.065,side*(width-.2),Vector3.UP*(height-.25),GLASS)
	_panel(at+n*.08,side*.075,Vector3.UP*height,TRIM)
	for i in [-1,0,1]:
		_panel(at+n*.09+Vector3.UP*(height*.24*i),side*width,Vector3.UP*.058,TRIM)
	_panel(at+n*.105-Vector3.UP*(height*.5),side*(width+.25),Vector3.UP*.14,TRIM)

func _building():
	_block(-25.,24.65,-81.9,DOOR-.44,5.8)
	_block(-19.6,18.7,-47.,DOOR,14.)
	# Hip, ridge and tall paired chimneys above the lower eaves.
	var l := Vector3(-20,14.19,-12.48)
	var r := Vector3(19.1,14.19,-12.48)
	var back := Vector3.FORWARD*34.8
	var a := Vector3(-7.2,19.1,-29.88)
	var b := Vector3(6.3,19.1,-29.88)
	M.quad(st,l,r,b,a,SLATE)
	M.quad(st,r+back,l+back,a,b,SLATE)
	_tri(l+back,l,a,SLATE)
	_tri(r,r+back,b,SLATE)
	for x in [-7.2,6.3]:
		_block(x-.76,x+.76,-30.7,-29.,22.15)
		_box(x,22.36,-29.85,1.68,.2,1.8,IRON)
	# Curved reading room with a flat light well inside the slate perimeter.
	var rim := BOW+[Vector2(18.7,-47.),Vector2(-19.6,-47.)]
	var center := Vector3(-.45,13.7,-66.)
	for i in rim.size():
		var p: Vector2 = rim[i]
		var q: Vector2 = rim[(i+1)%rim.size()]
		_wall(q,p,11.)
		var u := Vector3(p.x,11.,p.y)
		var v := Vector3(q.x,11.,q.y)
		var inner := u.lerp(center,.34)
		inner.y = center.y
		var next := v.lerp(center,.34)
		next.y = center.y
		M.quad(st,v,u,inner,next,SLATE)
		_tri(next,inner,center,Color("89827c"))
		M.beam(st,u,v,.34,STONE)
		if i+1 < BOW.size():
			for y in [-1.,3.75,8.4]:
				_window(Vector3((p.x+q.x)*.5,y,(p.y+q.y)*.5),v.direction_to(u),2.75,3.5)
	_box(-.4,13.98,-58.,8.2,.62,3.,STONE)
	_box(-.4,14.33,-58.,7.8,.11,2.56,GLASS)
	for i in range(-3,4): _box(-.4+i,14.4,-58.,.09,.1,2.6,TRIM)
	for wing in WINGS:
		var x: float = (wing[0]+wing[1])*.5
		var side := signf(x)
		var front: float = wing[3]
		var rear: float = wing[2]
		_block(wing[0],wing[1],rear,front,wing[4])
		_gable(x,5.95,rear-.38,front+.38,5.8,2.9)
		for dx in [-3.,0.,3.]:
			_window(Vector3(x+dx,3.,front),Vector3.RIGHT,1.72,3.45)
			_window(Vector3(x+dx,2.,rear),Vector3.LEFT,1.72,3.5)
		for i in 15:
			var z := lerpf(front,rear,(i+.5)/15.)
			_window(Vector3(x+side*(wing[1]-wing[0])*.5,2.9,z),Vector3.FORWARD*side,2.,3.6)
		for i in 6:
			_window(Vector3(-.45+side*19.15,10.9,-16.-5.3*i),Vector3.FORWARD*side,2.,3.9)
		for i in 6:
			_window(Vector3(-.45+side*19.15,8.8,-50.-5.4*i),Vector3.FORWARD*side,2.4,3.)
		_box(21.9*side,5.8,DOOR-.24,6.35,.34,.9,STONE)
		for dx in [13.,17.,21.65]:
			_window(Vector3(dx*side,3.1,DOOR-(.44 if dx>20. else 0.)),Vector3.RIGHT,1.94,3.4)
		# Projecting, two-storey oriels either side of the entrance.
		for dx in [-1,0,1]:
			var tangent := Vector3.RIGHT.rotated(Vector3.UP,dx*.67)
			var pos := Vector3(15.4*side+dx*.97,10.5,DOOR+(.87 if dx==0 else .54))
			_panel(pos,tangent*1.12,Vector3.UP*5.45,STONE)
			for y in [-1.25,1.25]: _window(pos+Vector3.UP*y,tangent,.99,2.29)
		for y in [7.8,13.2]:
			_box(15.4*side,y,DOOR+.44,3.23,.23,1.18,TRIM)

func _gable(x: float, y: float, b: float, f: float, width: float, rise: float):
	var left := Vector3(x-width,y,f)
	var right := Vector3(x+width,y,f)
	var tip := Vector3(x,y+rise,f)
	var dz := Vector3.FORWARD*(f-b)
	_tri(left,right,tip,STONE)
	_tri(right+dz,left+dz,tip+dz,STONE)
	M.quad(st,left,tip,tip+dz,left+dz,SLATE)
	M.quad(st,tip,right,right+dz,tip+dz,SLATE)
	M.beam(st,left,tip,.22,TRIM)
	M.beam(st,tip,right,.22,TRIM)

func _portico():
	_box(0,DECK-1.36,DOOR*.5,22.4,2.40,-DOOR,SHADE)
	_box(0,DECK-.09,DOOR*.5,22.52,.18,-DOOR+.065,STONE)
	for x in PIER:
		_block(x-.5,x+.5,-1.18,-.18,8.72)
		_box(x,DECK+.12,-.68,1.1,.26,1.1,STONE)
	_box(0,8.93,-6.25,22.76,.5,13.4,STONE)
	_box(0,9.22,-6.25,22.96,.14,13.56,TRIM)
	_gable(0,9.27,DOOR-.3,.46,11.48,4.65)

func _court():
	_box(-.4,-.53,9.5,23.2,1.,19.,SHADE)
	_panel(Vector3(-.4,0,9.5),Vector3.RIGHT*23.2,Vector3.FORWARD*19.,WALK)
	for i in range(-3,3):
		_panel(Vector3(i*3.8,.012,9.5),Vector3.RIGHT*.12,Vector3.FORWARD*19.,Color("be7856"))
	for i in 5:
		_panel(Vector3(-.4,.017,3.+i*3.8),Vector3.RIGHT*23.2,Vector3.FORWARD*.12,Color("be7856"))
	for i in 6:
		var top := DECK-(i+1)*.165
		var lower := -(i+1)*.135
		_box(0,(top-.06)*.5,.225+i*.45,15.,top+.06,.45,STONE)
		_box(0,(lower-1.)*.5,19.+(i+.5)*3.5/6.,24.,lower+1.,3.5/6.,TRIM)
		_box(0,top-.019,(i+1)*.45,15.04,.038,.067,TRIM)
		_box(0,lower-.024,19.+(i+1)*3.5/6.,24.03,.048,.076,SHADE)
	# A sloping stone apron joins the last tread to the campus walk.
	_panel(Vector3(0,-.875,23.75),Vector3.RIGHT*24.,Vector3(0,.13,-2.5),STONE)
	for x in [12.,14.7]:
		M.quad(st,Vector3(x,-1.,19.),Vector3(x,-1.,25.),Vector3(x,-.94,25.),Vector3(x,0,19.),SHADE)
	_box(12.95,DECK-.86,-9.9,3.5,1.72,5.8,STONE)
	_panel(Vector3(12.95,DECK*.5,1),Vector3.RIGHT*3.5,Vector3(0,DECK,-16.),WALK)
	_box(12.95,-.51,14,3.5,1.,10.,SHADE)
	_panel(Vector3(12.95,0,14),Vector3.RIGHT*3.5,Vector3.FORWARD*10.,WALK)
	_panel(Vector3(13.35,-.47,22),Vector3.RIGHT*2.7,Vector3(0,.94,-6.),WALK)
	for x in [11.2,14.7]:
		M.quad(st,Vector3(x,-.6,-7),Vector3(x,-.6,9),Vector3(x,0,9),Vector3(x,DECK,-7),SHADE)

func _label(root: Node3D, words: String, pos: Vector3, width: float, color: Color, reach: float):
	var font := FONTS.face(FONTS.FRAUNCES,{"wght":650})
	var sign := Label3D.new()
	sign.font = font
	sign.font_size = 96
	sign.text = words
	sign.pixel_size = width/font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x
	sign.modulate = color
	sign.double_sided = false
	sign.outline_size = 0
	sign.position = pos
	sign.visibility_range_end = reach
	root.add_child(sign)

func _circle(at: Vector3, radius: float, tint: Color, arc := TAU):
	for i in 24:
		_tri(at,at+Vector3.RIGHT.rotated(Vector3.BACK,arc*i/24.)*radius,
			at+Vector3.RIGHT.rotated(Vector3.BACK,arc*(i+1)/24.)*radius,tint)

func _tower(at: Vector3, scale: float, color: Color):
	for y in [-.52,-.1,.33]:
		_panel(at+Vector3.UP*y*scale,Vector3.RIGHT*.86*scale,Vector3.UP*.085*scale,color)
	for x in [-.34,0.,.34]:
		_panel(at+Vector3.RIGHT*x*scale,Vector3.RIGHT*.085*scale,Vector3.UP*scale,color)
	_tri(at+Vector3(-.54,.38,0)*scale,at+Vector3(.54,.38,0)*scale,at+Vector3(0,.67,0)*scale,color)
	_panel(at+Vector3.UP*.72*scale,Vector3.RIGHT*.045*scale,Vector3.UP*.24*scale,color)

func _front(root: Node3D):
	_label(root,"J A M E S   B U C H A N A N   D U K E   L I B R A R Y",Vector3(0,9.91,.54),16.45,Color("895329"),185.)
	# A small architectural medallion and paired purple bell-tower pennants.
	var crest := Vector3(0,11.62,.51)
	_circle(crest,1.17,Color("956638"))
	_circle(crest+Vector3.BACK*.022,1.09,TRIM)
	_circle(crest+Vector3.BACK*.043,.92,Color("446380"))
	_tower(crest+Vector3.BACK*.062,1.12,TRIM)
	for side in [-1.,1.]:
		var x: float = side*6.3
		_box(x,6.22,-.12,1.08,4.62,.09,PURPLE)
		_tower(Vector3(x,5.3,-.058),.96,TRIM)
		for y in [4.,8.42]: _box(x,y,-.054,1.08,.065,.065,GOLD)
		for dx in [4.2,8.4]:
			_window(Vector3(side*dx,2.93,DOOR),Vector3.RIGHT,2.12,3.76)
		for dx in [2.92,9.95]:
			_box(dx*side,3.8,DOOR+.25,.17,.92,.34,IRON)
			_box(dx*side,3.86,DOOR+.45,.27,.47,.28,Color("ffcb7131"))
			_box(dx*side,4.14,DOOR+.45,.36,.11,.38,IRON)
	# Arched fanlight with a three-part transom over the paired doors.
	_circle(Vector3(0,5.,DOOR+.09),1.92,STONE,PI)
	_circle(Vector3(0,5.,DOOR+.12),1.77,GLASS,PI)
	_box(0,3.,DOOR+.08,3.84,4.,.09,STONE)
	_box(0,3.04,DOOR+.15,3.52,3.81,.046,GLASS)
	for x in [-.97,0.,.97]:
		var top := 6.73 if x == 0. else 6.48
		_box(x,(DECK+top)*.5,DOOR+.2,.114,top-DECK,.099,TRIM)
	for y in [1.2,3.91,4.98]: _box(0,y,DOOR+.225,3.61,.16,.12,TRIM)
	for x in [-.16,.16]: _box(x,2.24,DOOR+.32,.068,.65,.095,GOLD)
	for x in [-6.3,-2.1,2.1,6.3]:
		for z in [-2.8,-9.4]:
			M.disk(st,Vector3(x,0,z),.29,8.62,8.66,STONE,Color("ffce7d31"),10)

func _rail(a: Vector3, b: Vector3):
	M.beam(st,a+Vector3.UP*.92,b+Vector3.UP*.92,.078,IRON)
	for i in 5:
		var p := a.lerp(b,i*.25)
		M.beam(st,p-Vector3.UP*.15,p+Vector3.UP*.92,.054,IRON)

# Low-poly rings, used for the bronze figure and clipped planting.
func _taper(a: Vector3, b: Vector3, lo: Vector2, hi: Vector2, tint: Color):
	for i in 8:
		var d := Vector2.from_angle(i*PI*.25)
		var e := Vector2.from_angle((i+1)*PI*.25)
		var p := a+Vector3(lo.x*d.x,0,lo.y*d.y)
		var q := b+Vector3(hi.x*d.x,0,hi.y*d.y)
		var r := b+Vector3(hi.x*e.x,0,hi.y*e.y)
		M.quad(st,p,q,r,a+Vector3(lo.x*e.x,0,lo.y*e.y),tint)
		_tri(b,q,r,tint)
		_tri(a,a+Vector3(lo.x*e.x,0,lo.y*e.y),p,tint)

func _statue(root: Node3D):
	var bronze := Color("665046")
	var dark := Color("3b3334")
	var patina := Color("846453")
	var p := FIGURE
	M.box(st,p+Vector3.UP*.125,Vector3(1.75,.25,1.45),STONE)
	_label(root,"Joseph Allen Vaughn ’68",p+Vector3(0,.13,.74),1.55,IRON,48.)
	for side in [-1.,1.]:
		var foot := p+Vector3(side*.12,.33,side*.21)
		M.box(st,foot+Vector3.BACK*.07,Vector3(.2,.16,.38),dark)
		_taper(foot,p+Vector3(side*.135,1.34,0),Vector2(.105,.108),Vector2(.145,.157),bronze)
		var hand := p+Vector3(side*.39,1.26,-side*.075)
		_taper(hand,p+Vector3(side*.28,1.98,0),Vector2(.1,.1),Vector2(.136,.133),bronze)
		_taper(hand-Vector3.UP*.15,hand,Vector2(.058,.06),Vector2(.08,.086),patina)
	_taper(p+Vector3.UP*1.28,p+Vector3.UP*1.98,Vector2(.33,.22),Vector2(.37,.2),bronze)
	_taper(p+Vector3.UP*1.98,p+Vector3.UP*2.1,Vector2(.37,.2),Vector2(.12,.12),bronze)
	_tri(p+Vector3(-.17,2.03,.19),p+Vector3(0,1.75,.235),p+Vector3(.17,2.03,.19),dark)
	for i in 3: M.box(st,p+Vector3(0,1.39+i*.133,.224),Vector3(.037,.04,.026),patina)
	_taper(p+Vector3.UP*2.06,p+Vector3.UP*2.21,Vector2(.13,.13),Vector2(.24,.21),patina)
	_taper(p+Vector3.UP*2.21,p+Vector3.UP*2.47,Vector2(.24,.21),Vector2(.235,.215),patina)
	_taper(p+Vector3.UP*2.39,p+Vector3.UP*2.58,Vector2(.26,.24),Vector2(.15,.15),dark)
	for side in [-1.,1.]:
		_tri(p+Vector3(side*.23,2.015,.19),p+Vector3(side*.11,2.07,.195),p+Vector3(side*.045,1.88,.241),patina)
	M.box(st,p+Vector3(-.018,2.26,.22),Vector3(.06,.057,.053),bronze)
	for x in [-.1,.077]:
		M.box(st,p+Vector3(x,2.32,.198),Vector3(.041,.057,.041),dark)
	for i in 2:
		M.box(st,p+Vector3(.305+i*.057,1.41,-.014),Vector3(.054,.39,.31),dark)
		M.box(st,p+Vector3(.305+i*.057,1.41,.145),Vector3(.033,.35,.016),SHADE)

func _plaza(root: Node3D):
	for x in [-4.2,0.,4.2]:
		_rail(Vector3(x,DECK,0),Vector3(x,0,2.74))
	for x in [-4.2,1.6]:
		_rail(Vector3(x,0,19),Vector3(x,-.81,22.5))
	for x in [-10.5,10.5]:
		_rail(Vector3(x,DECK,-.56),Vector3(x,DECK,-7))
		_rail(Vector3(x,DECK,0),Vector3(x*.71,DECK,0))
	_rail(Vector3(14.58,DECK,-7),Vector3(14.58,0,9))
	_statue(root)
	_box(9.78,.25,17.72,4.,.5,.64,STONE)
	_label(root,"“I felt like a majority of one.”",Vector3(9.78,.28,18.065),3.22,IRON,65.)
	for i in 4:
		var shrub := Vector3(8.6+i*.92,0,16.78)
		_taper(shrub,shrub+Vector3.UP*.68,Vector2(.65,.61),Vector2(.425,.4),Color("46633a"))
		for j in 5:
			var bloom := shrub+Vector3(.33*cos(j*1.26),.69+.055*sin(i+j),.33*sin(j*1.26))
			M.disk(st,bloom,.135,-.064,.064,Color("fca6be"),Color("cd4876"),6)
	for side in [-1.,1.]:
		# Two dark slatted seats beside the planting, facing the open court.
		var seat := Vector3(side*10.55,0,12.93)
		for dz in [-.78,.78]:
			M.box(st,seat+Vector3(0,.22,dz),Vector3(.49,.44,.087),IRON)
			M.box(st,seat+Vector3(.26*side,.68,dz),Vector3(.07,.62,.08),IRON)
		for i in 4:
			M.box(st,seat+Vector3(i*.14-.21,.47,0),Vector3(.117,.075,2.),IRON)
			M.box(st,seat+Vector3(.26*side,.62+.105*i,0),Vector3(.063,.08,2.),IRON)
		for i in 7:
			var c := Vector3(side*10.32,0,2.85+i*1.02)
			_taper(c,c+Vector3.UP*.61,Vector2(.88,.75),Vector2(.57,.51),Color("567640"))
			for j in 4:
				var flower := c+Vector3(.42*cos(i+j*1.59),.64,.37*sin(i+j*1.59))
				M.disk(st,flower,.148,-.062,.056,TRIM if j%2 else Color("ed90af"),Color("bd5375"),6)
		var lamp := Vector3(side*11.42,0,10.81)
		M.disk(st,lamp,.18,0,.34,IRON,IRON,8)
		M.disk(st,lamp,.071,.31,3.66,IRON,IRON,8)
		_taper(lamp+Vector3.UP*3.61,lamp+Vector3.UP*4.04,Vector2(.115,.115),Vector2(.27,.27),Color("ffe5a931"))
		_taper(lamp+Vector3.UP*4.04,lamp+Vector3.UP*4.26,Vector2(.33,.33),Vector2(.065,.065),IRON)
