extends RefCounted
## Greenville Memorial Hospital, 701 Grove Road. X follows the frontage
## south, Z points up the entrance drive. Origin is the outer skylight.
## City and county outlines in data/geo/buildings.geojson, campus plan at
## https://sc.edu/study/colleges_schools/medicine_greenville/docs/p1_campus_map.pdf
const MESH = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const ORIGIN := Vector2(-1082.,2932.)
const ALONG := Vector2(-.41469324,.90996127)
const OUT := Vector2(-.90996127,-.41469324)
const FRAME := Basis(Vector3(ALONG.x,0,ALONG.y),Vector3.UP,Vector3(OUT.x,0,OUT.y))
const BUFF := Color("c3a98a")
const SAND := Color("d2ba99")
const ROOF := Color("bbb7ab")
const GLASS := Color("32495e")
const MULLION := Color("303637")
const TRIM := Color("dbd6c6")
const LAMP := Color("ffe9bb40")
const MONUMENT := Vector2(-17.,177.)
const COLUMN_X := 2.65
const SOFFIT := 4.75
const DECK_BAY := 8.
const SEAT := Vector3(2.62,.47,17.8)
const SILL := -10.5
# Left, right, rear, front, parapet above entrance, bay width. Negative
# widths mean curtain wall. All adjacent wings share the same datum even
# where grade falls by a whole storey on the far side of the building.
const WINGS := [
	[-52.,-28.,-69.,-24.,22.5,5.9], [-28.,-12.,-38.,-6.,25.6,5.3],
	[-12.,10.,-38.,-21.,26.2,-4.4], [10.,55.,-38.,-10.,24.7,6.5],
	[-12.,10.,-21.,SILL,4.8,0.],
	[-28.,-18.5,-6.,-4.8,25.6,0.], [-16.8,-12.,-6.,-5.1,25.6,0.],
	[26.,34.,-10.,-9.,24.7,0.],
	[-28.,10.,-86.,-38.,17.9,5.5], [10.,32.,-131.,-38.,26.5,5.6],
	[32.,55.,-73.,-38.,22.5,5.5], [32.,64.,-129.,-73.,12.7,5.],
	[-37.,10.,-122.,-86.,13.7,4.8], [-16.,10.,-149.,-122.,10.,6.],
	# Leave room for the pedestrian turnaround through the east wing.
	[10.,36.,-195.,-131.,10.4,5.], [36.,59.,-171.,-154.,7.4,5.7],
	[55.,81.,-73.,12.,25.1,6.4], [81.,112.,-73.,17.,21.6,6.2],
	[112.,131.,-73.,22.,12.4,5.], [64.,131.,-101.,-73.,11.5,6.],
	# North and south decks are low against the uphill end of the lawn.
	[-112.,-56.,26.,138.,8.6,DECK_BAY], [57.,145.5,28.,138.,8.1,DECK_BAY]
]
# Convex, faceted end of the north wing.
const BOW := [Vector2(-52,-16),Vector2(-58,-16),Vector2(-64,-27),
	Vector2(-67.5,-40),Vector2(-67.5,-52),Vector2(-64,-65),Vector2(-58,-77),Vector2(-52,-77)]
const BOW_H := 20.7
const BASE := -13.

static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG*x + OUT*z

# The software Vulkan fallback draws an 8 m ground grid except along
# streets. Request its 4 m grid beneath both halves of the drive.
static func terrain_strip() -> Dictionary:
	var curb := site(0.,187.)
	return {"class":"living_street", "width_m":24., "pts":[[ORIGIN.x,ORIGIN.y],[curb.x,curb.y]]}

static func _rect(l: float, r: float, b: float, f: float) -> PackedVector2Array:
	return PackedVector2Array([site(l,b),site(r,b),site(r,f),site(l,f)])

static func _pose(w) -> Transform3D:
	return Transform3D(FRAME,w._at(ORIGIN,.075))

# The aerial tree pass uses the landmark index, independently of the road
# masks. Leave the approaches open between the two flanking rows of trees.
static func clearings() -> Array:
	return [_rect(-14.,14.,-10.,88.), _rect(-11.,11.,88.,187.),
		_rect(-21.,-13.,174.,180.)]

static func _solid(w, pose: Transform3D, at: Vector3, size: Vector3):
	var shape := BoxShape3D.new()
	shape.size = size
	w._collide(shape,pose.translated_local(at))

static func reserve(w):
	var pose := _pose(w)
	for wing in WINGS:
		var l: float = wing[0]
		var r: float = wing[1]
		var b: float = wing[2]
		var f: float = wing[3]
		var h: float = wing[4]
		var ring := _rect(l,r,b,f)
		w._index_poly(ring)
		if (r-l)*(f-b) >= 6000.: w.corridor_large[ring] = true
		_solid(w,pose,Vector3((l+r)*.5,(BASE+h)*.5,(b+f)*.5),Vector3(r-l,h-BASE,f-b))
	var bow := PackedVector2Array()
	var points := PackedVector3Array()
	for v: Vector2 in BOW:
		bow.append(site(v.x,v.y))
		points.append(Vector3(v.x,BASE,v.y))
		points.append(Vector3(v.x,BOW_H,v.y))
	w._index_poly(bow)
	var end := ConvexPolygonShape3D.new()
	end.points = points
	w._collide(end,pose)
	# Only the piers reach the ground. The mapped U walk goes around
	# them and passes beneath both skylights without a step or barrier.
	for x: float in [-COLUMN_X,COLUMN_X]:
		for z: float in [-2.6,3.5]:
			_solid(w,pose,Vector3(x,2.3,z),Vector3(.5,5.,.5))
	_solid(w,pose,Vector3(0,SOFFIT+2.1,-2.5),Vector3(11.,4.2,16.))
	for side: float in [-1.,1.]:
		_solid(w,pose,Vector3(side*SEAT.x,SEAT.y,SEAT.z),Vector3(.61,1.,1.92))
	var sign := site(MONUMENT.x,MONUMENT.y)
	_solid(w,Transform3D(FRAME,w._at(sign)),Vector3(0,1.4,0),Vector3(4.8,3.2,.65))
	# Grade-following surfaces share the normal city street batch. The
	# two service lanes meet the break in the Grove Road sidewalk.
	var lanes := []
	# Short cross sections bound the cost of terrain fitting. The three
	# values are distance from the canopy, inside edge and outside edge.
	for side: float in [-1.,1.]:
		var start := Vector3(187.,2.,10.)
		for finish: Vector3 in [Vector3(173.,1.92,7.5),Vector3(98.,1.5,7.5),
				Vector3(81.,5.8,12.),Vector3(32.,5.8,12.),Vector3(22.,8.3,12.),Vector3(10.,8.09,12.)]:
			var steps := ceili((start.x-finish.x)/10.)
			var a := start
			for i in steps:
				var b := start.lerp(finish,float(i+1)/steps)
				lanes.append(PackedVector2Array([site(side*a.y,a.x),site(side*a.z,a.x),
					site(side*b.z,b.x),site(side*b.y,b.x)]))
				a = b
			start = finish
		lanes.append(PackedVector2Array([site(side*8.09,10.),site(side*12.,10.),site(side*8.,5.)]))
	w._polys("roads_living_street",lanes,w.Y.roads,w.COL.road)
	# Fit the two concrete bands to the inside of the U. Leave the actual
	# walk uncovered, including its crosspiece behind the canopy piers.
	var apron := [_rect(-11.,10.,SILL,-8.85), _rect(-11.,-8.15,-8.85,6.),
		_rect(8.,10.,-8.85,4.5)]
	for side: float in [-1.,1.]:
		apron.append(PackedVector2Array([site(side*2.9,-4.5),site(side*2.9,22.),
			site(side*2.,24.),site(0,25.),site(0,26.),site(side*1.35,25.32),
			site(side*2.64,23.78),site(side*3.62,21.),site(side*3.36,15.8),
			site(-3.89 if side < 0. else 3.15,-4.5)]))
	w._polys("plaza",apron,.075,w.COL.road)
	w._polys("court_brick",[PackedVector2Array([site(-2.9,-4.5),site(2.9,-4.5),
		site(2.9,22.),site(2.,24.),site(0,25.),site(-2.,24.),site(-2.9,22.)])],.075,w.COL.road)

# Reuse the normal seasonal tree tiers and shrub batches. Preserve the
# rest of the city's planting sequence.
static func plant(w):
	var state: int = w.rng.state
	w.rng.state = 701
	for side: float in [-1.,1.]:
		for pos: Vector2 in [Vector2(17.,2.),Vector2(26.,2.),Vector2(19.,30.)]:
			w._tree(site(pos.x*side,pos.y),"willow_oak","medium")
		for i in 3:
			var position := site(side*(15.6+3.45*i),5.7)
			w.nature.get_or_add("shrub_hedge",[]).append(Transform3D(FRAME.scaled_local(Vector3(1.43,.58,1.35)), w._plant_at(position)))
		var base := site(MONUMENT.x+side*1.25,MONUMENT.y+.97)
		w.nature.get_or_add("shrub_hedge",[]).append(Transform3D(FRAME.scaled_local(Vector3(1.,.35,.89)),w._plant_at(base)))
	w.rng.state = state

static func _wall(st: SurfaceTool, a: Vector2, b: Vector2, h: float, pitch: float, tint: Color, low := BASE):
	var l := Vector3(a.x,h,a.y)
	var r := Vector3(b.x,h,b.y)
	var down := Vector3.DOWN*(h-low)
	var span := a.distance_to(b)
	var count := maxf(1.,roundf(span / maxf(absf(pitch),1.)))
	st.set_uv2(Vector2(signf(pitch)*span/count,3.1 if pitch == DECK_BAY else 3.65))
	MESH.quad(st,l+down,r+down,r,l,tint,[Vector2(0,h-low),Vector2(span,h-low),Vector2(span,0),Vector2.ZERO])
	st.set_uv2(Vector2.ZERO)

static func _shell(st: SurfaceTool):
	for wing in WINGS:
		var l: float = wing[0]
		var r: float = wing[1]
		var b: float = wing[2]
		var f: float = wing[3]
		var h: float = wing[4]
		var pitch: float = wing[5]
		var tint := SAND if h < 18. else BUFF
		_wall(st,Vector2(l,f),Vector2(r,f),h,0. if l == -28. and f == -6. else pitch,tint)
		_wall(st,Vector2(r,b),Vector2(l,b),h,pitch,tint)
		_wall(st,Vector2(r,f),Vector2(r,b),h,pitch,tint)
		_wall(st,Vector2(l,b),Vector2(l,f),h,pitch,tint)
		if pitch == DECK_BAY: # deck, set back from the edge under a shallow concrete lip
			st.set_uv2(Vector2(r-l,b-f))
			MESH.quad(st,Vector3(l,h,f),Vector3(r,h,f),Vector3(r,h,b),Vector3(l,h,b),Color("888581"),
				[Vector2.ZERO,Vector2(r-l,0),Vector2(r-l,f-b),Vector2(0,f-b)])
			st.set_uv2(Vector2.ZERO)
			for end: float in [l+.15,r-.15]:
				MESH.box(st,Vector3(end,h+.26,(f+b)*.5),Vector3(.3,.52,f-b),SAND)
			for end: float in [b+.15,f-.15]:
				MESH.box(st,Vector3((l+r)*.5,h+.26,end),Vector3(r-l-.6,.52,.3),SAND)
			var stair := l+3. if l>0. else r-3.
			MESH.box(st,Vector3(stair,h+1.6,b+3.),Vector3(5.,3.2,5.),BUFF)
		else:
			MESH.quad(st,Vector3(l,h,f),Vector3(r,h,f),Vector3(r,h,b),Vector3(l,h,b),ROOF)
	for i in BOW.size():
		var a: Vector2 = BOW[i]
		var b: Vector2 = BOW[(i+1)%BOW.size()]
		_wall(st,b,a,BOW_H,4.5 if i == 0 else -3.2,SAND)
		if i > 0 and i < BOW.size()-2:
			var v := Vector3(a.x,BOW_H,a.y)
			var u := Vector3(b.x,BOW_H,b.y)
			MESH.quad(st,u,v,Vector3(-52.,BOW_H,a.y),Vector3(-52.,BOW_H,b.y),ROOF)
	# Recessed service cores step up above the parapets.
	for item in [[-22.,25.6,-27.,10.,1.9,11.], [19.,26.5,-57.,14.,2.6,18.],
			[24.,24.7,-18.,10.,2.25,9.], [70.,25.1,-8.,12.,2.7,18.],
			[94.,21.6,-38.,16.,1.6,22.], [-42.,22.5,-47.,10.,1.4,19.]]:
		MESH.box(st,Vector3(item[0],item[1]+item[4]*.5,item[2]),Vector3(item[3],item[4],item[5]),Color("ae9980"))

static func _skylight(st: SurfaceTool, z: float):
	var rim := Vector3(0,9.1,z)
	var peak := rim+Vector3.UP*3.4
	for i in 4:
		var axis := Vector3.RIGHT.rotated(Vector3.UP,i*PI*.5)
		var side := axis.cross(Vector3.UP)
		var a := rim + (side-axis)*5.
		var b := rim + (side+axis)*5.
		st.set_color(Color("7196a4") if i%2 == 0 else Color("567886"))
		st.set_normal((b-a).cross(peak-a).normalized())
		for v in [a,peak,b]: st.add_vertex(v)
		for k in 4: MESH.beam(st,a.lerp(b,k*.25),peak,.095,TRIM)
		for t: float in [.32,.64]: MESH.beam(st,a.lerp(peak,t),b.lerp(peak,t),.083,TRIM)

static func _portico(st: SurfaceTool):
	MESH.box(st,Vector3(0,SOFFIT+2.1,-2.5),Vector3(11.,4.2,16.),BUFF)
	MESH.box(st,Vector3(0,6.95,-15.75),Vector3(11.,4.,10.5),BUFF)
	MESH.box(st,Vector3(0,9.,-7.75),Vector3(11.3,.2,26.6),MULLION)
	_skylight(st,.2)
	_skylight(st,-13.2)
	for x: float in [-COLUMN_X,COLUMN_X]:
		for z: float in [-2.6,3.5]:
			MESH.box(st,Vector3(x,2.3,z),Vector3(.5,5.,.5),SAND)
	MESH.box(st,Vector3(0,2.28,SILL+.045),Vector3(19.,4.68,.1),MULLION)

# Keep the detailed window frames, automatic doors and street furniture
# in the short-range batch. The canopy and piers stay in the skyline.
static func _entrance(st: SurfaceTool):
	_wall(st,Vector2(-5.5,5.53),Vector2(5.5,5.53),8.72,0.,SAND,5.07)
	for x: float in [-3.94,0.,3.94]:
		var width := 4.2 if x == 0. else 1.72
		MESH.box(st,Vector3(x,6.72,5.56),Vector3(width,2.2,.05),MULLION)
		MESH.box(st,Vector3(x,6.72,5.6),Vector3(width-.16,2.03,.055),Color("536f80"))
		for j in (3 if x == 0. else 1):
			MESH.box(st,Vector3(x+j-1. if x == 0. else x,6.72,5.65),Vector3(.09,2.12,.053),MULLION)
		MESH.box(st,Vector3(x,5.59,5.63),Vector3(width+.18,.11,.3),TRIM)
	MESH.box(st,Vector3(0,4.9,5.5),Vector3(11.24,.35,.32),TRIM)
	MESH.box(st,Vector3(0,SOFFIT-.025,-2.5),Vector3(11.,.05,15.9),Color("cabb9f"))
	for side: float in [-1.,1.]:
		var x := side*COLUMN_X
		for z: float in [-2.6,3.5]:
			MESH.box(st,Vector3(x,.24,z),Vector3(.65,.56,.65),Color("806651"))
		for z: float in [3.,-1.,-5.,-9.]:
			MESH.box(st,Vector3(1.6*side,SOFFIT-.071,z),Vector3(.47,.05,.47),LAMP)
		MESH.box(st,Vector3(5.52*side,6.85,-6.),Vector3(.07,2.09,20.),GLASS)
		for j in 11: MESH.box(st,Vector3(5.58*side,6.85,4.-2.*j),Vector3(.14,2.19,.16),TRIM)
	# Deep bronze recess, sidelights, transom and safety bands on the doors.
	for i in range(-6,6):
		var x := (i+.5)*1.5
		MESH.box(st,Vector3(x,1.45,SILL+.11),Vector3(1.405,2.79,.05),Color("476977b0") if i in [-2,-1,0,1] else Color("476977"))
		MESH.box(st,Vector3(x,3.57,SILL+.11),Vector3(1.405,1.2,.05),GLASS)
		MESH.box(st,Vector3(x,1.34,SILL+.15),Vector3(1.39,.09,.04),TRIM)
	for x: float in [-3.,0.,3.]:
		MESH.box(st,Vector3(x,1.45,SILL+.185),Vector3(.11,2.9,.14),TRIM)
	MESH.box(st,Vector3(0,3.29,SILL+.25),Vector3(6.35,.83,.32),Color("214855"))

# The pair of open-backed seats stand inside the brick island, clear of
# the existing U-shaped walk. No interactions or scripted passengers.
static func _bench(st: SurfaceTool, side: float):
	var center := Vector3(side*SEAT.x,0.,SEAT.z)
	var across := Vector3.RIGHT*side
	var finish := Color("56504a")
	for z: float in [-.85,.85]:
		var foot := center+Vector3.BACK*z
		MESH.beam(st,foot-across*.23,foot-across*.23+Vector3.UP*.54,.065,finish)
		MESH.beam(st,foot+across*.2,foot+across*.29+Vector3.UP*.97,.065,finish)
		MESH.beam(st,foot-across*.23+Vector3.UP*.47,foot+across*.25+Vector3.UP*.47,.068,finish)
		MESH.beam(st,foot-across*.23+Vector3.UP*.54,foot-across*.15+Vector3.UP*.69,.051,finish)
		MESH.beam(st,foot-across*.15+Vector3.UP*.69,foot+across*.25+Vector3.UP*.69,.051,finish)
	for i in 4:
		MESH.box(st,center+across*(i*.125-.185)+Vector3.UP*.51,Vector3(.104,.04,1.85),finish)
		MESH.box(st,center+across*(.24+i*.012)+Vector3.UP*(.61+i*.1),Vector3(.05,.078,1.85),finish)

static func _words(root: Node3D, text: String, at: Vector3, font: Font, width: float, reach: float):
	var label := Label3D.new()
	label.font = font
	label.font_size = 88
	label.text = text
	label.pixel_size = width/font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_CENTER,-1,88).x
	label.position = at
	label.double_sided = false
	label.modulate = Color("fff5df")
	label.visibility_range_end = reach
	label.outline_size = 4
	label.outline_modulate = Color("423c35")
	root.add_child(label)

static func build(w):
	var root := Node3D.new()
	root.name = "GreenvilleMemorial"
	root.transform = _pose(w)
	w.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/memorial_hospital.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell(st)
	_portico(st)
	st.index()
	MESH.emit(root,st,"Hospital",mat,1350.)
	_words(root,"Greenville\nMemorial\nHospital",Vector3(-23.25,20.15,-4.63),FONTS.heading(),7.85,310.)
	_words(root,"Main Entrance",Vector3(0,3.29,SILL+.43),FONTS.bold(),3.4,68.)
	var sign := Vector3(MONUMENT.x,0,MONUMENT.y)
	sign.y = w._at(site(MONUMENT.x,MONUMENT.y)).y-root.position.y
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_entrance(st)
	for side: float in [-1.,1.]: _bench(st,side)
	MESH.box(st,sign+Vector3.UP*1.4,Vector3(4.8,3.2,.65),Color("263e50"))
	MESH.box(st,sign+Vector3(0,.93,.34),Vector3(4.62,.75,.07),Color("147466"))
	MESH.box(st,sign+Vector3.UP*3.,Vector3(4.84,.1,.7),TRIM)
	st.index()
	MESH.emit(root,st,"GroveEntrance",mat,245.)
	_words(root,"Greenville Memorial\nHospital",sign+Vector3(0,2.15,.36),FONTS.bold(),4.08,105.)
	_words(root,"Entrance 4",sign+Vector3(0,.93,.4),FONTS.bold(),2.35,82.)
