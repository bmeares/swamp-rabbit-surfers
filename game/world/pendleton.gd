extends RefCounted
## Village of West Greenville. Surveyed faces of 1200 Pendleton and the
## converted block at Perry, with curb recesses from P. Hughes' 2025 views.
## https://commons.wikimedia.org/wiki/File:Greenville_-_Pendleton_Street_06.jpg
## https://cgdarch.com/work/the-anchorage/
const SHAPES = preload("res://world/civic_mesh.gd")
const BOUNDS := Rect2(-2621., -272., 127., 94.)
const WEST := Vector2(-2561.7, -220.1)
const ALONG := Vector2(.9124915, .4090957)
const CURB := Vector2(.4090957, -.9124915)
const PERRY := Vector2(-2602.78, -236.46)
const ACROSS := Vector2(.958, -.287)
const NORTH := Vector2(-.287, -.958)
const PAVING := .195
# Distances along the 1200 block. Gaps leave the tree wells, lamps and
# restaurant boards clear. Positive offsets are the bakery side, facing west.
const RECESSES := [[7., 27.4, 1.], [36.4, 54.1, 1.], [17.7, 37., -1.]]
const CARS := [[10.6, 1., "suv"], [17.7, 1., "sedan"], [24.1, 1., "sedan"],
	[39.8, 1., "sedan"], [46.6, 1., "suv"], [21.4, -1., "sedan"], [33.4, -1., "sedan"]]
static var _walks: Array[PackedVector2Array] = []

static func street(x: float, across: float) -> Vector2:
	return WEST + ALONG * x + CURB * across

static func court(x: float, north: float) -> Vector2:
	return PERRY + ACROSS * x + NORTH * north

static func parking() -> Array:
	var rows := []
	for bay in RECESSES:
		var a: float = bay[0]
		var b: float = bay[1]
		var sign_at: float = bay[2]
		rows.append({"k":"lot", "ring":[street(a-.5, 4.45*sign_at), street(a, 5.88*sign_at),
			street(b, 5.88*sign_at), street(b+.5, 4.45*sign_at)]})
	return rows

static func park(w):
	var count := 0
	var paints: Array = w.TRAFFIC_CARS.PAINTS
	for i in CARS.size():
		var car: Array = CARS[i]
		var at := street(car[0], 4.66 * car[1])
		var nose: Vector2 = -ALONG * car[1]
		if not w._on_parking(at) or not w._parked_bay_ok(at, nose) or not w._free_spot(at, false): continue
		if w._parked_add(at, nose, car[2], paints[(7*i+1) % paints.size()], Vector3.ONE): count += 1
	w.parked_stats["pendleton"] = count

static func walks() -> Array[PackedVector2Array]:
	if _walks.is_empty():
		_walks.append(PackedVector2Array([Vector2(-2619.8,-235.56),PERRY,Vector2(-2610.8,-263.04),
			Vector2(-2596.9,-267.25),Vector2(-2586.53,-234.54),Vector2(-2589.56,-229.04),
			Vector2(-2619.5,-228.79)]))
		# Recess the edge at each run of stalls. Continue to the shop sills
		# across the old grass strip. The slab follows the street's DEM planes.
		for side: float in [1., -1.]:
			var outline := PackedVector2Array([street(1.,side*4.54)])
			for bay in RECESSES:
				if bay[2] != side: continue
				var a: float = bay[0]
				var b: float = bay[1]
				outline.append_array(PackedVector2Array([street(a-.5,4.54*side), street(a,5.88*side),
					street(b,5.88*side), street(b+.5,4.54*side)]))
			outline.append(street(62.,4.54*side))
			outline.append(street(62.,7.4*side))
			outline.append(street(1.,9.*side))
			_walks.append(outline)
	return _walks

static func paved(at: Vector2) -> bool:
	for slab in walks():
		if Geometry2D.is_point_in_polygon(at, slab): return true
	return false

# The tall, tapered feature is at the north end of the court. This
# interpretation uses a woven frame and light, with no copied artwork.
# https://blessinghancock.com/spindle/ and https://towncarolina.com/light-show/
static func spindle() -> Vector2:
	return court(8.65, 25.9)

static func surfaces(w):
	w._polys("plaza", walks(), PAVING, w.COL.road)
	var plinth := CylinderShape3D.new()
	plinth.radius = .57
	plinth.height = .65
	w._collide(plinth, Transform3D(Basis.IDENTITY, w._at(spindle(), PAVING+.30)))

static func _ring(st: SurfaceTool, at: Vector3, radius: float, width: float, height: float, tint: Color):
	for i in 16:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i/16.)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i+1)/16.)
		var top := at + Vector3.UP * height
		SHAPES.quad(st, at+a*radius, at+b*radius, top+b*radius, top+a*radius, tint)
		SHAPES.quad(st, top+a*radius, top+b*radius, top+b*(radius-width), top+a*(radius-width), tint)

static func _metalwork(st: SurfaceTool, base: Vector3):
	var steel := Color("9aacae")
	_ring(st, base-Vector3.UP*.08, .56, .56, .54, Color("aea99c"))
	var levels := [Vector2(.45,.13), Vector2(1.1,.21), Vector2(1.73,.38), Vector2(2.12,.60),
		Vector2(2.52,.66), Vector2(2.95,.59), Vector2(3.30,.34), Vector2(4.13,.17), Vector2(6.32,.11)]
	for k in levels.size():
		var a: Vector2 = levels[k]
		var origin := base+Vector3.UP*a.x
		_ring(st, origin, a.y+.016, .033, .033, steel)
		if k+1 == levels.size(): break
		var b: Vector2 = levels[k+1]
		for i in 16:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU*i/16.)
			var next := dir.rotated(Vector3.UP, PI/16. if k%2 else -PI/16.)
			var start := origin + dir*a.y
			var end := base + Vector3.UP*b.x + next*b.y
			SHAPES.beam(st, start, end, .033, steel)
			if k in [2,3,4,5]:
				SHAPES.beam(st, start, end + (dir-next)*b.y*2., .018, Color("ede6cd"))
			# Warm colours alternate with cool light behind the steel.
			var shade := Color("ff9a53") if i%4 < 2 else Color("63bbbb")
			shade.a = .22
			SHAPES.beam(st, origin + dir*a.y*.72, base+Vector3.UP*b.x + dir*b.y*.72, .028, shade)

static func _planter(st: SurfaceTool, at: Vector3, axis: Vector2, size: float, seat: bool):
	var along := Vector3(axis.x,0.,axis.y)
	var end := along * (size*.5)
	var side := along.cross(Vector3.UP)
	var top := at + Vector3.UP * (.18 if seat else .045)
	if seat:
		for s in [-1., 1.]:
			SHAPES.beam(st, top-end+side*.38*s, top+end+side*.38*s, .35, Color("c1b59e"))
		for j in 4:
			var bench := top+Vector3.UP*.235+side*(.31+.103*j)
			SHAPES.beam(st, bench-end, bench+end, .086, Color("96623e"))
	# Soft fans of liriope in the short beds, clear of the curb and doors.
	for i in ceili(size*4.):
		var foot := top + along * (-size*.5+.13+i*.25)
		for j in 7:
			var sway := side.rotated(Vector3.UP, j*2.4+i)
			var edge := sway.cross(Vector3.UP)*.055
			var tip := foot + sway * (.20+.07*cos(i+j)) + Vector3.UP * (.25+.12*sin(i+j))
			var leaf := foot.lerp(tip,.6) + Vector3.UP*.10
			var tint := Color("98af54") if (i+j)%3 else Color("5c853f")
			SHAPES.quad(st, foot-edge, foot+edge, leaf+edge, leaf-edge, tint)
			SHAPES.quad(st, leaf-edge, leaf+edge, tip+edge*.18, tip-edge*.18, tint)

static func build(w):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_metalwork(st, w._at(spindle(), PAVING))
	for bed in [[4.1,5.31,4.75], [31.65,5.3,6.12], [9.4,-5.31,7.2], [46.6,-5.31,4.35]]:
		_planter(st, w._at(street(bed[0],bed[1]), PAVING), ALONG, bed[2], false)
	for bed in [Vector2(4.68,5.55),Vector2(10.05,13.9),Vector2(9.94,20.8)]:
		_planter(st, w._at(court(bed.x,bed.y), PAVING), NORTH, 3.62, true)
	# Lights cross between the two shop rows at parapet height.
	for i in 5:
		var a: Vector3 = w._at(court(-.2, 1.+i*4.65), 4.85)
		var b: Vector3 = w._at(court(16.9, 3.+i*4.33), 4.6)
		var prev := a
		for j in range(1,19):
			var t := float(j)/18.
			var p := a.lerp(b,t) - Vector3.UP*(3.*t*(1.-t))
			SHAPES.beam(st, prev, p, .024, SHAPES.STEEL)
			if j < 18:
				SHAPES.box(st, p-Vector3.UP*.052, Vector3(.062,.11,.062), SHAPES.STEEL)
				SHAPES.box(st, p-Vector3.UP*.145, Vector3(.096,.103,.096), Color(.99,.84,.52,.2))
			prev = p
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pendleton.gdshader")
	var mesh := SHAPES.emit(w,st,"WestGreenvillePlaza",mat,240.)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
