extends RefCounted
## Laurens Road. The native survey owns the shells, collision and paths.
## These are fitted facings on those shells. X runs to the viewer's right,
## Z points out of the building. Coordinates are metres in the city frame.
const SHAPES = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const CHALK := Color("f8f3e5")
const ALLOY := Color("c5caca")
const INK := Color("24323d")
const RED := Color("c32836")
const WINDOW := Color("35536165")
const LIGHT := Color("fff3cb31")
const SIGN := Vector2(3961.1,524.9)
const SIGN_OUT := Vector2(-.63,-.7766)
# Tops and double-post shadows in CityImagery/2024_Pictometry_SP.
# The longer panel fronts E Parkins Mill at the Verdae light.
const PYLONS := {
	2686: [Vector2(5480.53,2909.41),Vector2(-.910,.414),2.27],
	2712: [Vector2(5548.25,3023.21),Vector2(-.905,.426),.90],
}
# Address, an interior point, first vertex and number of vertices. Skip the
# facing if a later city replaces that block or the survey ring changes.
const SITES := [
	[1701,Vector2(3975,518),Vector2(3979.15,512.55),6],
	[2390,Vector2(4708,1444),Vector2(4727.1,1442.1),4],
	[2686,Vector2(5386,2908),Vector2(5414.55,2874.85),23],
	[2700,Vector2(5480,2960),Vector2(5483.1,2949.95),8],
	[2712,Vector2(5484,3076),Vector2(5496.,3055.35),10],
]

# Metres out from the glass, then south along it. The origin is the north
# jamb of each long window. The first 2.5 m belong to Foot's door walks.
const TOYOTA := Transform2D(-.4522,Vector2(5418.4,2882.8))
const NISSAN := Transform2D(-.4429,Vector2(5499.45,3053.7))

static func _outline(frame: Transform2D, points: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in range(0,points.size(),2):
		ring.append(frame * Vector2(points[i],points[i+1]))
	return ring

# A sharp corner would show grass outside the parking pass's beveled
# curb. Chamfer the cutout first so the curb covers that corner too.
static func _island(points: PackedVector2Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in points.size():
		var p := points[i]
		ring.append(p.move_toward(points[i-1],.23))
		ring.append(p.move_toward(points[(i+1)%points.size()],.23))
	return ring

# Feb 2024 city aerial. The corridor polygons miss the main Toyota lot
# and only cover Nissan's two outer rows. Use the regular indexed lots
# for drape, planted cutouts, curbs, car checks and riding height.
static func add_forecourts(w, lots: Array):
	lots.append({"k":"lot", "cars":[], "ring":_outline(TOYOTA,[
		-13,-14, -13,-43, 61,-43, 61,-34, 59.4,-32, 59.4,43,
		48,54, 21,54, 19,52, 18,55.3, 8,55.3, 8,49,
		6,47, 1,50, -15,50, -15,35.2, 2.5,35.2, 2.5,6, -.5,5, -.5,-14]),
		"holes":[
			_outline(TOYOTA,[16,7, 29,7, 29,11, 16,11]),
			_outline(TOYOTA,[36,7, 47,7, 47,11, 36,11]),
			_outline(TOYOTA,[16,39, 27,39, 27,42, 16,42]),
			_outline(TOYOTA,[36,39, 46,39, 46,42, 36,42]),
			_outline(TOYOTA,[22,-22, 24,-22, 24,4, 22,4]),
		].map(_island)})
	# Join the two cross aisles to the existing drives. A second surface
	# would leave an interior curb down the middle of the inventory.
	for lot in lots:
		if lot.ring.size()!=34: continue
		var old: PackedVector2Array = w._clean(lot.ring)
		if old[0].distance_to(Vector2(5555.8,3076.2))>.05: continue
		var inner := _outline(NISSAN,[
			-6,-20, 42,-20, 42,44, 12,44, 12,39, 10,37,
			2.5,37, 2.5,0, -6,0])
		var merged := Geometry2D.merge_polygons(old,inner)
		var islands := [
			_outline(NISSAN,[16,-9, 27,-9, 27,-7, 20,-7, 18,-4, 16,-4]),
			_outline(NISSAN,[16,31, 27,31, 27,33, 16,33]),
		]
		for piece in merged:
			if Geometry2D.is_polygon_clockwise(piece): islands.append(piece)
			else: lot.ring = piece
		lot.holes = lot.get("holes",[]) + islands.map(_island)
		return

# First stall (out, south), count, yaw, vacant indices, optional pitch.
# Leave gaps at crossings and on steep grades. Paint uses the same rows.
const ROWS := {
	2686: [
		[19,-27,10,PI,[1,4,8,9]], [27,-30,12,0,[2,6,10,11]],
		[38,-27,8,PI,[0,5,6,7]], [44.5,-30,9,0,[1,6,7,8]],
		[19,15,8,PI,[2,5]], [27,15,8,0,[1,6]], [36,15,8,PI,[2,5]],
		[55,-30,19,.50,[2,7,8,9,13,16],3.6],
		[5.7,16,4,0,[1]],
	],
	2712: [
		[19.5,11,7,PI,[1,4]], [26,2,10,0,[1,5,7]],
		[37.5,-4,12,PI,[3,7,9,10]], [5.7,11,7,0,[0,1,2,3,4,5,6]],
	],
}

# Continue the existing front rows and add the double-loaded islands in
# the city's Feb 2024 orthophoto. The world tests pavement, grade, walks,
# reservations and parked-car overlaps before taking any of these bays.
static func bays() -> Array:
	var result := []
	for row in [
		[Vector2(4759.41,1514.06),-.43994,8,1],
		[Vector2(4772.13,1541.15),-.43994,11,1],
		[Vector2(4724.0,1485.4),-.43994,10,1],
		[Vector2(4770.1,1552.4),-.43994,7,-1],
		[Vector2(5524.78,2973.10),-.44587,6,1],
		[Vector2(5495.2,2957.5),-.44587,11,-1],
		[Vector2(5500.6,2954.9),-.44587,12,1],
		[Vector2(5551.80,3035.83),-.45075,7,1],
		[Vector2(5538.5,3030.7),-.45075,9,-1],
	]:
		var angle: float = row[1]
		var along := -Vector2.from_angle(angle).orthogonal()
		for i in row[2]:
			var p: Vector2 = row[0] + along * (i * 2.94)
			result.append([p.x,p.y,angle if row[3] > 0 else angle+PI])
	for number in ROWS:
		var frame := TOYOTA if number==2686 else NISSAN
		for row in ROWS[number]:
			var step: float = row[5] if row.size()>5 else 3.
			for i in row[2]:
				if i in row[4]: continue
				var p := frame * Vector2(row[0],row[1]+i*step)
				result.append([p.x,p.y,frame.get_rotation()+row[3]])
	return result

static func reserve(w):
	# Low double-post sign in the rental lot. Leave the road and the
	# adjacent Kitchen Sync terrace and sidewalk unchanged.
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.98,2.6,.56)
	w._collide(shape,Transform3D(Basis(Vector3.UP,SIGN_OUT.angle_to(Vector2.DOWN)),w._at(SIGN,1.)))
	for p in PYLONS.values():
		var base := Transform3D(Basis(Vector3.UP,-p[1].angle()),w._at(p[0]))
		for side in [-1.,1.]:
			var leg := BoxShape3D.new()
			leg.size = Vector3(.48,8.6,.52)
			w._collide(leg,base.translated_local(Vector3(side*p[2],3.64,0)))

var _st: SurfaceTool
var _site: Node3D
var _pose: Transform3D
var _ring: PackedVector2Array
var _roof: float
var _width: float
var _top: float

func build(w) -> Dictionary:
	var root := Node3D.new()
	root.name = "MotorMile"
	w.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")
	for s in SITES:
		_site = Node3D.new()
		_site.name = "Laurens%d" % s[0]
		root.add_child(_site)
		_site.position = w._at(s[1])
		_st = SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var found: bool = s[0] == 1701 or PYLONS.has(s[0])
		if s[0] == 1701: _sign(w)
		if PYLONS.has(s[0]): _pylon(w,s[0])
		for spec in w._bspecs.get(w._tkey(s[1]),[]):
			_ring = spec[0]
			if _ring.size()!=s[3] or _ring[0].distance_to(s[2])>.02: continue
			found = true
			_roof = -INF
			for p in _ring: _roof = maxf(_roof,w.terrain.height(p.x,p.y))
			_roof += spec[1]
			if ROWS.has(s[0]): _paint(w,s[0])
			match s[0]:
				1701: _rental(w)
				2390: _garage(w)
				2686: _toyota(w)
				2700: _used(w)
				2712: _nissan(w)
			break
		if not found:
			_site.free()
			continue
		_st.index()
		SHAPES.emit(_site,_st,"Frontage",mat,310.)
	return {}

func _stripe(w, a: Vector2, b: Vector2, width: float, tint: Color):
	var side := a.direction_to(b).orthogonal() * (.5*width)
	# Bend the paint at terrain cell edges and their NW-SE diagonals.
	# The asphalt can depart from terrain by PARKING_PLANAR_ERROR.
	var cuts := [1.]
	var origin: Vector2 = w.terrain.origin
	var cell: float = w.terrain.px
	for axis: Vector2 in [Vector2.RIGHT,Vector2.DOWN,Vector2(1,-1)]:
		var u := (a-origin).dot(axis)/cell
		var v := (b-origin).dot(axis)/cell
		for j in range(floori(minf(u,v))+1,ceili(maxf(u,v))):
			cuts.append((j-u)/(v-u))
	cuts.sort()
	var up: float = w.PARKING_LIFT + .031
	var l: Vector3 = w._at(a-side,up)-_site.position
	var r: Vector3 = w._at(a+side,up)-_site.position
	for t in cuts:
		var p := a.lerp(b,t)
		var nl: Vector3 = w._at(p-side,up)-_site.position
		var nr: Vector3 = w._at(p+side,up)-_site.position
		if l.distance_squared_to(nl)>.000001: SHAPES.quad(_st,l,r,nr,nl,tint)
		l = nl
		r = nr

func _paint(w, number: int):
	var frame := TOYOTA if number==2686 else NISSAN
	if not w._on_parking(frame*Vector2(12,10)): return
	for row in ROWS[number]:
		var step: float = row[5] if row.size()>5 else 3.
		var nose := Vector2.from_angle(row[3]) * 2.55
		for i in row[2]+1:
			var p := Vector2(row[0],row[1]+(i-.5)*step)
			_stripe(w,frame*(p-nose),frame*(p+nose),.13,CHALK)
	# Blue hatch by the glass, then two open service lanes on the return.
	var y := 11. if number==2686 else 6.
	for i in 6:
		var p := Vector2(3.1+i*.72,y-1.1)
		_stripe(w,frame*p,frame*(p+Vector2(1.15,2.2)),.15,Color("549bc7"))
	y = 41.5 if number==2686 else -11.
	for offset in [-4.6,0.,4.6]:
		_stripe(w,frame*Vector2(-2,y+offset),frame*Vector2(7,y+offset),.17,Color("f4c656"))

func _frame(w, at: Vector2, along: Vector2):
	_pose = Transform3D(Basis(Vector3.UP,-along.angle()), w._at(at)-_site.position)

func _wall(w, i: int, j := -1):
	var a := _ring[i]
	var b := _ring[(i+1)%_ring.size() if j < 0 else j]
	_width = a.distance_to(b)
	_frame(w,(a+b)*.5,(a-b).normalized())
	_top = _roof - _site.position.y - _pose.origin.y

func _plane(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color):
	var u := a.distance_to(b)
	var v := a.distance_to(d)
	SHAPES.quad(_st,_pose*a,_pose*b,_pose*c,_pose*d,tint,
		[Vector2.ZERO,Vector2(u,0),Vector2(u,v),Vector2(0,v)])

func _panel(l: float, r: float, bottom: float, top: float, z: float, tint: Color):
	_plane(Vector3(l,bottom,z),Vector3(r,bottom,z),Vector3(r,top,z),Vector3(l,top,z),tint)

func _box(x: float, y: float, z: float, width: float, height: float, depth: float, tint: Color):
	var l := x-width*.5
	var r := x+width*.5
	var t := y+height*.5
	var b := y-height*.5
	var f := z+depth*.5
	var rear := z-depth*.5
	_panel(l,r,b,t,f,tint)
	_panel(r,l,b,t,rear,tint)
	for xx in [l,r]:
		_plane(Vector3(xx,b,f),Vector3(xx,b,rear),Vector3(xx,t,rear),Vector3(xx,t,f),tint)
	for yy in [t,b]:
		_plane(Vector3(l,yy,f),Vector3(r,yy,f),Vector3(r,yy,rear),Vector3(l,yy,rear),tint)

func _letters(words: String, x: float, y: float, z: float, width: float, tint: Color, far := 170.):
	var label := Label3D.new()
	label.text = words
	label.font = FONTS.caps()
	label.font_size = 96
	label.pixel_size = width / label.font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x
	label.transform = _pose.translated_local(Vector3(x,y,z))
	label.modulate = tint
	label.outline_size = 0
	label.double_sided = false
	label.visibility_range_end = far
	_site.add_child(label)

func _glass(l: float, r: float, bottom: float, top: float, count: int, trim := ALLOY):
	var step := (r-l)/count
	var high := top-bottom
	_panel(l,r,bottom,top,.135,WINDOW)
	_panel(l,r,top-high*.30,top,.15,Color("64889365"))
	_panel(l,r,top-.25,top,.16,Color("1c343e65"))
	for i in range(0,count,3):
		var p := Vector3(l+step*(i+.06),bottom+.07,.175)
		var v := Vector3(step*.53,high-.14,0)
		var u := Vector3.RIGHT*step*.26
		_plane(p,p+u,p+u+v,p+v,Color("74969d65"))
		p += u*1.16
		_plane(p,p+u*.31,p+u*.31+v,p+v,Color("92b4b765"))
	for i in count+1:
		var x := l+step*i
		_panel(x-.044,x+.044,bottom,top,.20,trim)
	_panel(l,r,top-high*.3-.048,top-high*.3+.048,.21,trim)
	_box((l+r)*.5,bottom,.116,r-l+.13,.105,.153,trim)

func _door(x: float, floor_y := .08):
	_panel(x-1.,x+1.,floor_y,floor_y+2.53,.225,Color("1f394865"))
	for side in [-1.,1.]:
		_box(x+side,1.28+floor_y,.245,.11,2.56,.10,ALLOY)
		_box(x+.18*side,1.19+floor_y,.30,.052,.53,.11,CHALK)
	for h in [.1,1.,2.5]:
		_panel(x-1.,x+1.,h+floor_y-.05,h+floor_y+.05,.265,ALLOY)
	_panel(x-.04,x+.04,floor_y,2.5+floor_y,.275,ALLOY)

func _sign(w):
	_frame(w,SIGN,SIGN_OUT.orthogonal())
	_box(0,.06,0,1.98,.43,.56,Color("875c46"))
	_box(0,.29,0,2.03,.10,.64,Color("d3bb8c"))
	for x in [-.89,.89]: _box(x,1.30,0,.121,2.14,.135,INK)
	_box(0,1.72,0,1.72,1.13,.105,Color("f48139"))
	_box(0,2.37,0,1.98,.23,.158,INK)
	for side in 2:
		_letters("1701",0,2.375,.091,.54,CHALK,62.)
		_letters("BEST",0,1.85,.072,1.31,INK,78.)
		_letters("RENT A CAR",0,1.43,.072,1.38,INK,60.)
		_pose = _pose.rotated_local(Vector3.UP,PI)

func _pylon(w, number: int):
	var p: Array = PYLONS[number]
	_frame(w,p[0],p[1])
	for side in [-1.,1.]:
		var x: float = side*p[2]
		_box(x,3.64,0,.46,8.60,.50,Color("4f606a"))
		_box(x,.16,0,.75,1.08,.79,Color("948f81"))
		_box(x,.73,0,.68,.12,.71,ALLOY)
	if number == 2686:
		_box(0,9.57,0,8.86,4.01,1.06,Color("f6f1de31"))
		_box(0,11.62,0,9.,.17,1.15,ALLOY)
		_box(0,8.63,0,8.94,.16,1.17,RED)
		_box(0,7.49,0,8.96,.2,1.18,INK)
		for face in 2:
			_letters("TOYOTA",0,10.09,.57,7.47,RED,225.)
			_letters("GREENVILLE",0,8.12,.57,5.67,INK)
			_pose = _pose.rotated_local(Vector3.UP,PI)
	else:
		_box(0,9.38,0,3.43,4.47,.98,ALLOY)
		_box(0,7.25,0,3.59,.25,1.07,RED)
		for face in 2:
			_panel(-1.74,1.74,8.79,9.96,.54,INK)
			_letters("NISSAN",0,9.38,.58,3.05,CHALK)
			_pose = _pose.rotated_local(Vector3.UP,PI)

func _rental(w):
	_wall(w,2)
	var r := _width*.5
	_panel(-r,r,-.35,_top,.06,CHALK)
	for j in 6:
		var y := _top-.23-j*.26
		_panel(-r,r,y-.017,y+.017,.073,Color("d3d1c5"))
	_glass(-r+.48,-3.07,.53,3.37,4,CHALK)
	_door(-2.)
	for x in [1.35,4.72,6.68]:
		_glass(x-.61,x+.61,.99,3.28,1,CHALK)
	# Shallow standing seams and white gable returns of the rental office.
	var ridge := _top+1.84
	for z in [.43,-12.09]:
		var a := Vector3(-r-.69,_top+.04,z)
		var b := Vector3(r+.69,_top+.04,z)
		var c := Vector3(0,ridge,-5.83)
		var color := Color("bac4cb")
		_plane(a,b,Vector3(b.x,ridge,c.z),Vector3(a.x,ridge,c.z),color)
		for i in 26:
			var p := a.lerp(b,i/25.)
			SHAPES.beam(_st,_pose*p,_pose*Vector3(p.x,ridge,c.z),.05,Color("748089"))
		_box(0,_top,z,2*r+1.38,.18,.12,INK)
		for x in [-r-.57,r+.57]:
			_plane(Vector3(x,_top-.1,z),Vector3(x,_top-.1,c.z),Vector3(x,ridge,c.z),
				Vector3(x,_top+.02,z),CHALK)

	# Northwest return toward the neighboring restaurant. Narrow white
	# boards, a simple service door and two meters below the conduit.
	_wall(w,3)
	r = _width*.5
	_panel(-r,r,-.45,_top,.062,CHALK)
	for j in 19:
		var y := _top-.24-j*.26
		_panel(-r,r,y-.014,y+.014,.076,Color("d3d1c5"))
	_box(-3.33,1.32,.123,1.26,2.65,.14,ALLOY)
	_panel(-3.86,-2.8,.12,2.51,.21,Color("58636a"))
	_box(-2.97,1.12,.24,.15,.07,.1,CHALK)
	for x in [2.21,2.72]:
		_box(x,2.39,.136,.051,4.85,.08,INK)
		_box(x,1.91,.172,.38,.64,.20,Color("7d8484"))
		_box(x,2.01,.29,.22,.22,.07,INK)

func _garage(w):
	# The narrow, glazed office faces Laurens. The bank of service doors
	# opens to the south, toward Laurel Creek Lane.
	for i in [3,0,2]:
		_wall(w,i)
		var r := _width*.5
		_panel(-r,r,-1.,_top,.055,Color("a45238a0"))
		_box(0,_top,.02,_width+.10,.14,.26,Color("65382c"))
		_box(0,_top-1.54,.11,_width,.19,.26,Color("ead3ae"))
		if i == 3:
			_glass(-r+.9,r-.9,.68,_top-1.74,6,INK)
			_door(-.05)
			_box(0,_top-.72,.12,7.54,1.17,.22,INK)
			_letters("MEINEKE",0,_top-.72,.26,6.02,Color("ffce41"))
		elif i == 0:
			_glass(r-7.,r-.67,.75,_top-1.79,4,INK)
			_letters("CAR CARE",r-4.,_top-.77,.13,5.3,CHALK)
			for bay in 6:
				var x := -r+2.68+bay*4.28
				var low := .44-.137*bay
				_panel(x-1.91,x+1.91,low,_top-1.76,.122,INK)
				_glass(x-1.72,x+1.72,low+.36,_top-1.95,4,ALLOY)
				for j in 4:
					var h := lerpf(low+.36,_top-1.95,j*.25)
					_panel(x-1.72,x+1.72,h,h+.07,.22,ALLOY)
				_box(x,low+.15,.165,3.54,.33,.13,ALLOY)
				_box(x,low+3.94,.18,.85,.13,.22,LIGHT)
		else:
			for j in 6:
				var x := -r+6.96+j*4.56
				_glass(x-1.68,x+1.68,2.65,_top-1.81,4,INK)

func _toyota(w):
	# The GIS return at the north end is the entry. A projecting, gently
	# curved luminous screen over two tall side panels, with a red reveal.
	_wall(w,6)
	var r := _width*.5
	_panel(-r,r,-.34,_top,.055,ALLOY)
	var beam := _top*.59
	for i in 5:
		var l := -r+i*_width/5.
		var end := l+_width/5.
		_glass(l+.36,end-.36,.51,beam-.18,4)
		_box(l+.15,beam*.48,.19,.56,beam*1.08,.45,ALLOY)
		_box((l+end)*.5,(beam+_top)*.5,.33,end-l-.1,_top-beam,.67,ALLOY)
		_box((l+end)*.5,beam,.55,end-l-.1,.34,.38,RED)
		for j in [1.,2.]:
			var y := lerpf(beam,_top,j/3.)
			_panel(l+.06,end-.06,y-.026,y+.026,.68,Color("849198"))
	_wall(w,8)
	r = _width*.5
	_panel(-r,r,-.43,_top,.055,ALLOY)
	_glass(-r+.61,r-.61,.12,4.39,10,INK)
	_box(0,6.,.22,_width,.29,.54,RED)
	_letters("SERVICE",-1.19,7.17,.19,5.69,INK)
	_wall(w,1,3)
	r = _width*.5
	# Both return walls of the portal already belong to the survey. Keep
	# the broad head and legs just proud of its two straight chords.
	var sill := _top*.56
	var width := _width/10.
	# The kink peaks a metre outside the chord. The existing entry and
	# path are on the return. Keep display glass behind the low hedge.
	_pose.origin += _pose.basis.z*.94
	_glass(-2.*width,3.*width,-.1,sill,5)
	_pose.origin -= _pose.basis.z*.94
	for i in 10:
		var x := -r+(i+.5)*width
		var depth := 1.04+.73*(1.-(x/r)*(x/r))
		var low := sill if i in [3,4,5,6,7] else -.25
		_box(x,(low+_top+.57)*.5,(depth+.66)*.5,width-.038,_top+.57-low,depth-.66,Color("fff8e332"))
		for j in range(1,7):
			var y := (_top+.57)*j/7.
			if y > low: _panel(x-width*.5,x+width*.5,y-.025,y+.025,depth+.014,Color("c9c7b6"))
	_box(.5*width,sill-.12,1.36,width*5.,.24,.98,RED)
	_letters("GREENVILLE",width*.5,sill+.97,1.84,width*4.6,INK)
	_letters("TOYOTA",-3.5*width,sill+1.19,1.76,width*2.85,RED)

func _used(w):
	# Low detached sales office across East Parkins Mill from the main
	# showroom. Keep the return visible on the approach from Verdae.
	for i in [0,7]:
		_wall(w,i)
		var r := _width*.5
		_panel(-r,r,-.75,_top,.055,ALLOY)
		_glass(-r+.52,r-.52,.68,_top-1.75,11 if i==0 else 7)
		_box(0,_top-.64,.22,_width+.2,1.56,.56,CHALK)
		_box(0,_top-1.42,.32,_width+.22,.19,.48,RED)
		_box(0,_top+.16,.13,_width+.25,.11,.8,ALLOY)
		if i == 0:
			_door(-1.28)
			_letters("GREENVILLE",0,_top-.67,.53,9.1,INK)
		else:
			_letters("2700",0,_top-.66,.53,3.62,INK,110.)

func _nissan(w):
	_wall(w,1)
	var r := _width*.5
	var box_left := r-10.6
	var beam := _top-2.51
	_panel(-r,r,-.79,_top,.07,ALLOY)
	_glass(-r+.54,box_left,.23,beam,14)
	# The ribbed spandrel ends against a higher white surround and
	# crimson returns. Horizontal fins cast their own shadows.
	_box(-5.3,beam+1.23,.16,_width-10.6,2.51,.37,Color("6d7980"))
	for j in 9:
		_box(-5.3,beam+.15+j*.28,.4,_width-10.6,.144,.3,ALLOY)
	for j in 6:
		_box(-r+.26+j*(box_left+r-.36)/5.,beam+1.22,.38,.12,2.58,.49,INK)
	_letters("NISSAN",-r+5.7,beam+1.36,.66,8.57,RED)
	_letters("CROWN",box_left-5.58,beam+1.26,.66,7.36,INK)
	var x := r-5.76
	_box(x,beam+1.59,.32,9.76,3.2,.94,CHALK)
	_box(r-.53,_top*.5,.22,1.27,_top+1.35,.81,CHALK)
	for side in [-1.,1.]: _box(x+3.59*side,beam*.49,.29,2.45,beam*1.045,.62,RED)
	_glass(x-2.32,x+2.32,.04,beam,4)
	_door(x)
	_wall(w,9)
	r = _width*.5
	_panel(-r,r,-.63,_top,.09,ALLOY)
	for u in [-3.1,3.1]:
		_glass(u-2.78,u+2.78,.16,4.78,6)
		for i in 6: _panel(u-2.78,u+2.78,.70+i*.67,.79+i*.67,.24,ALLOY)
	_letters("SERVICE",0,6.03,.16,6.25,INK)
