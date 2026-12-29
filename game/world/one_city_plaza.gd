extends RefCounted
## Local metres on the Coffee Street axis, measured from Tina's meeting spot.
## The design references and camera positions are in docs/greenville-reference-routes.md.
const ORIGIN := Vector2(164.,-716.)
const EAST := Vector2(.936,.352)
const SOUTH := Vector2(-.352,.936)
const SHADE_U := 47.0
const SHADE_V := 10.84
const MASTS := [-16.2,-9.72,-3.24,3.24,9.72,16.2]
const MAST_HALF := 1.38
const TOTEM := Vector2(16.52, 1.38)
const GRADE := .0106
const HEIGHT := .195

static func point(u: float, v: float) -> Vector2:
	return ORIGIN + EAST*u + SOUTH*v

# East end curves back to the shops, clearing the round lawn on Main.
static func sweep(x: float) -> float:
	return -.093*x-.00464*x*x

const SHAPES = preload("res://world/civic_mesh.gd")
const A := Vector3(EAST.x,0.,EAST.y)
const B := Vector3(SOUTH.x,0.,SOUTH.y)
const UP := Vector3.UP
const TITLE := "ONE City Plaza"
const RILL_FROM := -8.0
const RILL_TO := 40.5
const STONE := Color(.62,.58,.50)
const CAP := Color(.76,.73,.68)
const EDGE := Color(.32,.32,.30)
const WATER := Color(.15,.4,.47,.51)
const SPRAY := Color(.65,.87,.9,.68)
const IRON := Color(.058,.07,.084)
const GRASS := Color(.235,.414,.089)
const LAWN := Vector2(60.,17.8)
const LAWN_RADIUS := 3.92
const TABLES := [Vector2(-3.45,-3.55),Vector2(3.72,-1.93),Vector2(-5.2,6.34),
	Vector2(13.35,7.46),Vector2(18.98,9.21),Vector2(26.7,10.18),
	Vector2(33.86,11.05),Vector2(40.32,10.95),Vector2(46.91,10.72),
	Vector2(53.61,10.10),Vector2(60.,8.74),Vector2(35.6,7.54),
	Vector2(49.62,7.13),Vector2(55.29,13.99)]
const BENCHES := [Vector2(-6.36,2.1), Vector2(-11.26,-7.95)]

static func runnel(u: float) -> float:
	# Keep a continuous riding lane between the rounded weir and the masts.
	return 19.25 - .080 * u

static func trees() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i in 11:
		var u := -6.62 + i*4.56
		result.append(Vector2(u, runnel(u)+1.48))
	return result

static func _foot(w, uv: Vector2) -> Vector3:
	var p := point(uv.x, uv.y)
	return Vector3(p.x, w.ground_y(p,false,false)+HEIGHT, p.y)

# A small set of oriented boxes follows the actual grade and offsets of the
# planter. Keep the trunks inside that footprint and the walking routes free.
static func _band(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, lo: float, hi: float, y: float, base: float, col: Color):
	var l := a+side*lo + UP*y
	var r := a+side*hi + UP*y
	var d := b-a
	var h := UP*(y-base)
	SHAPES.quad(st,l,r,r+d,l+d,col)
	if y <= base: return
	SHAPES.quad(st,l-h,l,l+d,l+d-h,col.darkened(.12))
	SHAPES.quad(st,r+d-h,r+d,r,r-h,col.darkened(.12))
	SHAPES.quad(st,r-h,r,l,l-h,col)
	SHAPES.quad(st,l+d-h,l+d,r+d,r+d-h,col)

static func _fountain(w, st: SurfaceTool, body: StaticBody3D):
	var axis := (A-B*.08).normalized()
	var side := axis.cross(UP)
	for i in 24:
		var u := lerpf(RILL_FROM,RILL_TO,i/24.)
		var to := lerpf(RILL_FROM,RILL_TO,(i+1)/24.)
		var a := _foot(w,Vector2(u,runnel(u)))
		var b := _foot(w,Vector2(to,runnel(to)))
		var length := a.distance_to(b)
		var mid := (a+b)*.5
		# Broad stone seating on the market side, water at shoulder height
		# for a seated child, then the continuous line of tree wells.
		_band(st,a,b,side,-1.89,-1.05,.265,-.12,STONE)
		_band(st,a,b,side,-1.16,-.375,.548,-.12,CAP)
		_band(st,a,b,side,-.38,.38,.508,.508,WATER)
		_band(st,a,b,side,.375,.72,.548,-.12,CAP)
		_band(st,a,b,side,.72,2.44,.247,-.12,Color(.175,.123,.067))
		_band(st,a,b,side,2.44,2.78,.45,-.12,STONE)
		SHAPES.block(body,mid+side*.445+UP*.21,Vector3(length+.02,.56,4.66),axis)
		# Bronze armrests divide the seat into groups.
		if i%2 == 1 and i<23:
			var foot := mid-side*.73+UP*.54
			for end: float in [-1.,1.]:
				var q := foot+side*end*.205
				SHAPES.beam(st,q,q+UP*.21,.043,IRON)
			SHAPES.beam(st,foot-side*.23+UP*.21,foot+side*.23+UP*.21,.052,IRON)
		for j in 6:
			var q := a.lerp(b,(j+.5)/6.)+side*(.986+fmod(i*.71+j*.53,1.28))
			var tint := Color(.117,.236,.062) if j%2 else Color(.194,.321,.065)
			var height := .37+.09*sin(i*23.+j*7.)
			for k in 3:
				var leaf := (axis*cos(k*2.1)+side*sin(k*2.1))*.24
				SHAPES.beam(st,q+UP*.22,q+leaf+UP*height,.134,tint)
	# Rounded ends. The eastern weir feeds the channel towards Laurens.
	for u: float in [RILL_FROM,RILL_TO]:
		var c := _foot(w,Vector2(u,runnel(u))) + side*.445
		SHAPES.disk(st,c,2.325,-.15,.261,STONE,STONE,32,A)
		SHAPES.disk(st,c,1.59,.258,.54,CAP,STONE,32,A)
		SHAPES.disk(st,c,1.19,.54,.559,WATER,EDGE,32,A)
		SHAPES.round_body(body,c,2.30,.532)
		if u == RILL_TO:
			SHAPES.disk(st,c,.819,.55,.86,CAP,STONE,32,A)
			SHAPES.disk(st,c,.875,.856,.934,CAP,CAP,32,A)
			SHAPES.disk(st,c,.826,.932,.95,WATER,EDGE,32,A)
			for j in 27:
				var t := lerpf(2.20,4.08,j/26.)
				var outward := axis*cos(t)+side*sin(t)
				var prev := c+outward*.816+UP*.951
				for k in range(1,5):
					var f := k*.25
					var q := c+outward*(.816+.324*f)+UP*(.951-.4*f*f)
					SHAPES.beam(st,prev,q,.032,SPRAY)
					prev=q
	# Night lights follow the real tree positions. The trunks are part
	# of the seasonal tree instances installed with the seating.
	for uv in trees():
		var c := _foot(w,uv)+UP*.22
		SHAPES.disk(st,c,.537,.015,.054,Color(.105,.077,.047),EDGE,14,A)
		var last := Vector3.ZERO
		for j in 39:
			var angle := TAU*j/8.5
			var bulb := c+UP*(.19+j*.092)+(A*cos(angle)+B*sin(angle))*.203
			if j>0: SHAPES.beam(st,last,bulb,.009,IRON)
			SHAPES.box(st,bulb,Vector3(.041,.046,.041),Color(1.,.81,.44,.18))
			last = bulb

# Folded weathering steel seen from both Main and the café tables. Each
# shape is drawn in the upright plane of the sculpture, in metres.
static func _plate(st: SurfaceTool, c: Vector3, points: Array, depth: float, tint: Color):
	var outline := PackedVector2Array()
	for i in range(0, points.size(), 2):
		outline.append(Vector2(points[i],points[i+1]))
	var tris := Geometry2D.triangulate_polygon(outline)
	assert(not tris.is_empty())
	for face: float in [-1.,1.]:
		st.set_normal(A*face)
		st.set_color(tint)
		for i in range(0,tris.size(),3):
			for j in 3:
				var v := outline[tris[i+(j if face<0. else 2-j)]]
				st.add_vertex(c+A*(depth*face)-B*v.x+UP*v.y)
	for i in outline.size():
		var a := c-B*outline[i].x+UP*outline[i].y
		var b := c-B*outline[i-1].x+UP*outline[i-1].y
		SHAPES.quad(st,a-A*depth,b-A*depth,b+A*depth,a+A*depth,tint.darkened(.52))

static func _lawn(w, st: SurfaceTool, body: StaticBody3D):
	var c := _foot(w,LAWN)
	SHAPES.disk(st,c,LAWN_RADIUS-.06,-.25,.39,STONE,STONE,52,A)
	SHAPES.disk(st,c,LAWN_RADIUS,.33,.485,CAP,STONE,52,A)
	SHAPES.disk(st,c,LAWN_RADIUS-.245,.477,.502,GRASS,EDGE,52,A)
	SHAPES.round_body(body,c,LAWN_RADIUS,.49)
	var base := c+UP*.497
	var rust := Color(.53,.209,.113)
	# A dog and its passenger. A bone-shaped opening is cut between the
	# upper and lower halves, so the buildings show through from both sides.
	_plate(st,base,[-.91,1.13, -1.,1.55, -1.34,1.61, -1.45,1.76, -1.43,1.89,
		-1.17,1.88, -.98,2.13, -.81,2.18, -.58,2.12, -.42,1.7, -.24,1.6, .71,1.56,
		.95,1.49, 1.18,1.58, 1.32,1.8, 1.34,1.98, 1.45,1.87, 1.46,1.6, 1.31,1.41,
		.99,1.29, .85,1.13, .545,1.13, .59,1.25, .55,1.355, .464,1.39, .374,1.356,
		.297,1.225, -.314,1.225, -.4,1.36, -.53,1.386, -.61,1.32, -.65,1.23, -.586,1.13],.082,rust)
	_plate(st,base,[-.91,1.13, -.586,1.13, -.64,1.025, -.604,.91, -.515,.874,
		-.392,.9, -.314,1.048, .297,1.048, .38,.91, .5,.884, .58,.949, .60,1.05,
		.545,1.13, .85,1.13, .92,.72, 1.04,.44, .983,0., .74,0., .763,.092, .85,.16,
		.773,.4, .496,.707, .36,.771, -.392,.744, -.593,.63, -.706,.17, -.76,0.,
		-1.036,0., -1.018,.09, -.91,.166, -.898,.66],.082,rust)
	_plate(st,base+UP*1.556,[-.06,.544, -.09,.718, -.233,.827, -.239,1.066,
		-.1,.961, .042,.956, .158,1.078, .132,.85, .309,.765, .711,.804, .925,.998,
		1.096,1.212, 1.183,1.196, 1.106,.997, .892,.75, .78,.502, .835,.188,
		.787,0., .644,0., .675,.186, .529,.389, .268,.36, .193,.0, .074,.0,
		.03,.395],.064,Color(.62,.278,.146))
	_plate(st,base+A*.085,[-.95,2.135, -.743,2.146, -.626,2.05, -.673,1.726,
		-.787,1.634, -.875,1.801],.012,rust.darkened(.32))
	SHAPES.disk(st,base-B*(-1.042)+A*.084+UP*1.96,.022,-.019,.018,IRON,IRON,8,A)

static func build(w, root: Node3D):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Plaza_edges"
	root.add_child(body)
	_fountain(w,st,body)
	_lawn(w,st,body)
	# A line of low stainless bollards across the approach, with generous
	# walking and riding gaps. Keep all of them west of the curb line.
	for i in 9:
		var p := _foot(w,Vector2(65.76,5.92+i*2.48))
		SHAPES.disk(st,p,.103,-.085,.915,Color(.71,.72,.706),Color(.403,.43,.46),12,A)
		SHAPES.disk(st,p,.108,.806,.844,EDGE,IRON,12,A)
		SHAPES.round_body(body,p,.108,.92)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/one_city_plaza.gdshader")
	SHAPES.emit(root,st,"Bergamo_water_garden",mat,235.)
