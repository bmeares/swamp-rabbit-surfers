extends RefCounted
## Expo / Tower Drive / North Pleasantburg district landmarks around the
## Greenville Convention Center (1 Exposition Dr) and Greenville Downtown
## Airport (100-103 Tower Dr).
##
## Grounded to Greenville County GIS footprints (MapServer/7 OID 1102768,
## 1112127, 1103783), site addresses (MapServer/51), City of Greenville 2024
## orthophotography, and public exterior reference views.
## Pure batched procedural geometry using res://world/pickwick.gdshader and
## shipped UI fonts; no imported meshes, no external textures, no logos.
## The courts, drives and parking use the city's own paving passes, so tires,
## feet, rain and snow treat them like every other street and lot.

const SHAPES = preload("res://world/civic_mesh.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const SHADER = preload("res://world/pickwick.gdshader")

# --- Greenville Convention Center (1 Exposition Drive, GIS OID 1102768) ---
# Local +X runs NE along the main exhibit spine; +Z faces SE toward Exposition Dr.
const GCC_ORIGIN := Vector2(4200.0, -700.0)
const GCC_NE := Vector2(0.69152717, -0.72235045)
const GCC_SE := Vector2(0.72235045, 0.69152717)
const GCC_BASIS := Basis(
	Vector3(GCC_NE.x, 0.0, GCC_NE.y),
	Vector3.UP,
	Vector3(GCC_SE.x, 0.0, GCC_SE.y)
)

# --- Tower / Eisenhower Convention Gateway & Ceremonial South Lawn ---
const GW_ORIGIN := Vector2(4178.0, -548.5)
const GW_YAW := -0.46  # faces SW toward eastbound Tower Dr & Eisenhower Dr
const LAWN_CIRCLE := Vector2(4190.0, -583.0)
const PLAZA := Vector2(4103.5, -695.0)
const GCC_FRAME := Transform2D(GCC_NE, GCC_SE, GCC_ORIGIN)

# --- Greenville Downtown Airport (GMU) 100 Tower Dr Entry Island ---
const GMU_SIGN := Vector2(4473.5, -546.5)
const GMU_ISLAND := Vector2(4482.5, -547.0)

# --- GMU North Ramp: 101 & 103 Tower Drive + Classic Taildragger Display ---
const H101_ORIGIN := Vector2(4550.5, -609.0)
const H101_YAW := -0.045  # aligned with Tower Ramp north edge
const H103_ORIGIN := Vector2(4526.5, -622.5)
const H103_YAW := -0.59   # angled -34 deg per GIS OID 1103783
const PLANE_ORIGIN := Vector2(4524.5, -601.0)
const PLANE_YAW := -0.82  # nose angled SW toward Tower Drive airport loop

# Palette encoded for pickwick.gdshader:
#   a < 0.25 : emissive lamp (warm night glow)
#   a < 0.50 : reflective glazing (roughness 0.32 + warm interior night glow)
#   a < 0.75 : running-bond masonry (brick / stacked stone using meter UVs)
#   a >= 0.75: matte concrete / precast / metal / paint
const PRECAST_LIGHT := Color("ded9cd")
const PRECAST_TAN := Color("c7b398")
const PRECAST_BAND := Color("b09e85")
const ROOF_LIGHT := Color("dad7cd")
const ROOF_DARK := Color("595752")
const BRICK := Color("9a4c36a0")
const BRICK_DARK := Color("7d3c2ba0")
const STONE := Color("988b76a0")
const STONE_CAP := Color("d6ccb8")
const WHITE_ALUM := Color("efeae0")
const SILVER_ALUM := Color("b8c1c6")
const DARK_BRONZE := Color("3b3632")
const GLASS := Color("375b6966")
const GLASS_HI := Color("5c829066")
const LAMP_WARM := Color("ffe4a82e")
const PAVER_WARM := Color("b89c82")
const PAVER_BAND := Color("dfd7c7")
const LAWN_HEDGE := Color("4f6b46")
# The shader reads vertex color as linear light, hence the deep values.
const MULCH := Color("2a170d")
const TRIM := Color("5c2618")  # brick courses too narrow for the bond pattern
const CHALK := Color("eee8d8")
const GMU_BLUE := Color("1a3966")
const GMU_BLUE_TRIM := Color("274f88")
const HANGAR_WALL := Color("e6e2d8")
const HANGAR_METAL := Color("b3babf")
const HANGAR_DOOR := Color("253b54")
const PLANE_CREAM := Color("f2ebd9")
const PLANE_CRIMSON := Color("a9332d")
const PLANE_DARK := Color("2c3238")
const GOLD := Color("deb55c")

static func gcc_world(u: float, v: float) -> Vector2:
	return GCC_ORIGIN + GCC_NE * u + GCC_SE * v

static func _rect_poly_gcc(u0: float, u1: float, v0: float, v1: float) -> PackedVector2Array:
	return PackedVector2Array([
		gcc_world(u0, v0), gcc_world(u1, v0), gcc_world(u1, v1), gcc_world(u0, v1)
	])

static func _rect_poly_rot(c: Vector2, yaw: float, hx: float, hz: float) -> PackedVector2Array:
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	return PackedVector2Array([
		c - ax * hx - az * hz, c + ax * hx - az * hz,
		c + ax * hx + az * hz, c - ax * hx + az * hz
	])

# --- Arrival grounds --------------------------------------------------------

# Flat u, v pairs in the building frame, or x, z pairs in the world.
static func _outline(points: Array, frame := Transform2D.IDENTITY) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in range(0, points.size(), 2):
		ring.append(frame * Vector2(points[i], points[i + 1]))
	return ring

static func _oval(c: Vector2, rx: float, rz: float, n := 20) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in n:
		ring.append(c + Vector2(cos(TAU * i / n) * rx, sin(TAU * i / n) * rz))
	return ring

static func _arc(c: Vector2, r: float, from: float, to: float, n: int) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in n + 1:
		line.append(c + Vector2.from_angle(deg_to_rad(lerpf(from, to, float(i) / n))) * r)
	return line

# The drop-off sits on the level ground left of u=0. The slope to its right
# is held by the planted bank.
static func _expo_loop() -> PackedVector2Array:
	return _outline([-26.0,67.7, -6.6,67.7, -5.0,70.0, -4.7,98.0, -3.0,107.0, 1.5,113.9,
		-33.0,113.9, -29.5,107.0, -28.0,98.0, -28.0,70.0], GCC_FRAME)

static func _expo_island() -> PackedVector2Array:
	return _outline([-19.4,77.6, -17.9,76.3, -15.0,76.3, -13.5,77.6, -13.0,84.0, -13.6,97.4,
		-15.0,100.2, -17.9,100.2, -19.3,97.4, -19.9,84.0], GCC_FRAME)

static func _expo_walk() -> PackedVector2Array:
	return _outline([-4.6,67.4, -1.7,67.4, -1.7,97.0, -0.6,105.0, -3.3,105.0, -4.3,97.0], GCC_FRAME)

static func _expo_court() -> PackedVector2Array:
	return _outline([-26.0,60.25, 14.1,60.25, 14.1,67.4, -26.0,67.4], GCC_FRAME)

# Low stone edges. The first holds the toe of the hill beside the walk, the
# other two run round the planted bank above the lawn.
static func _expo_toe() -> PackedVector2Array:
	return _outline([14.1,67.65, 6.0,67.65, -1.35,67.65, -1.35,97.0], GCC_FRAME)

static func _expo_brow() -> PackedVector2Array:
	return _outline([-1.35,97.0, 1.6,92.0, 4.2,85.0, 9.0,80.5, 18.0,78.0, 26.0,74.8, 33.0,69.6, 38.0,63.0, 38.0,57.4], GCC_FRAME)

# Aerial: a one-way drive curves behind the round court between two mouths on
# Eisenhower Drive. Pedestrians cross it on the straight front walk.
static func _wood_drive() -> PackedVector2Array:
	var line := PackedVector2Array([Vector2(4089.6, -648.8), Vector2(4096.6, -656.4), Vector2(4101.2, -665.8), Vector2(4101.6, -672.5)])
	line.append_array(_arc(PLAZA, 18.4, 112.0, 214.0, 12))
	line.append_array(PackedVector2Array([Vector2(4083.8, -710.6), Vector2(4076.5, -715.6), Vector2(4066.0, -717.0),
		Vector2(4055.5, -713.6), Vector2(4045.6, -706.0), Vector2(4037.7, -699.9)]))
	return Geometry2D.offset_polyline(line, 3.1, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT)[0]

static func _wood_court() -> PackedVector2Array:
	var fore := _outline([-50.05,-80.0, -50.05,-22.15, -68.0,-22.15, -68.0,-32.0, -67.0,-44.0, -66.0,-54.0, -61.0,-62.0, -61.0,-80.0], GCC_FRAME)
	return Geometry2D.merge_polygons(_oval(PLAZA, 14.5, 14.5, 40), fore)[0]

# On a radius of the court, so the crossing and both hedge beds line up.
const WOOD_WALK := [Vector2(4073.2, -670.9), Vector2(4086.75, -681.7)]

# Curbed ground inside the airport loop: parking on both sides of a planted
# strip that opens into a round bed at each end.
static func _gmu_bed() -> PackedVector2Array:
	var bed := _outline([4514.9,-572.0, 4518.1,-572.0, 4518.1,-522.0, 4514.9,-522.0])
	for c in [Vector2(4518.6, -569.4), Vector2(4518.8, -524.0)]:
		bed = Geometry2D.merge_polygons(bed, _oval(c, 6.0, 4.6, 16))[0]
	return bed

const GMU_BAYS := [ # First bay center, run, nose, count, parked bay indices.
	[Vector2(4500.3, -554.8), Vector2(0.0, 2.9), PI, 6, [0, 2, 3, 5]],
	[Vector2(4512.1, -560.1), Vector2(0.0, 2.9), 0.0, 10, [1, 4, 5, 8]],
	[Vector2(4520.9, -560.1), Vector2(0.0, 2.9), PI, 10, [0, 3, 6, 7]],
	[Vector2(4544.4, -597.4), Vector2(2.9, 0.0), -PI * 0.5, 5, [1, 2, 4]],
]

# Joined to the regular surface lots before their asphalt, curbs, riding
# height and tree clearances are built.
static func forecourts() -> Array:
	var cars := []
	for row in GMU_BAYS:
		for i: int in row[4]:
			var p: Vector2 = row[0] + row[1] * i
			cars.append([p.x, p.y, row[2]])
	# Centers of the mapped loop, inset to the curb of its 6 m carriageway.
	var loop := _outline([4497.2,-568.4, 4501.4,-571.5, 4516.3,-582.6, 4520.7,-585.1, 4525.6,-585.6, 4529.5,-583.4, 4531.4,-579.3,
		4533.2,-539.6, 4534.6,-519.3, 4533.2,-513.8, 4530.7,-511.1, 4527.6,-510.4, 4522.5,-511.3, 4502.2,-522.6, 4494.0,-527.1,
		4497.2,-531.0])
	var inside: PackedVector2Array = Geometry2D.offset_polygon(loop, -2.7, Geometry2D.JOIN_MITER)[0]
	inside = Geometry2D.intersect_polygons(inside, _outline([4497.3,-600.0, 4540.0,-600.0, 4540.0,-500.0, 4497.3,-500.0]))[0]
	# North ramp. The west side stops at the crown of the bank, the east side
	# at the pavement around the terminal.
	var ramp := _outline([4500.0,-573.4, 4514.8,-584.4, 4517.4,-586.3, 4522.0,-588.0, 4526.4,-588.1, 4530.4,-585.9, 4533.5,-581.6,
		4534.4,-580.8, 4561.4,-582.05, 4560.65,-599.0, 4574.0,-599.7, 4574.0,-633.0, 4558.0,-648.0, 4527.0,-648.0, 4508.5,-638.0,
		4503.0,-622.0, 4508.0,-610.0, 4511.0,-601.0, 4510.8,-590.5, 4503.8,-584.6])
	return [
		{"k":"lot", "cars":[], "ring":_expo_loop(), "holes":[_expo_island()]},
		{"k":"lot", "cars":[], "ring":_wood_drive(), "holes":[]},
		{"k":"lot", "cars":cars, "ring":inside, "holes":[_gmu_bed()]},
		{"k":"lot", "cars":[], "ring":ramp, "holes":[]},
	]

# Shrubs join the streamed city planting: same models, seasons and distance
# limits. They are placed by hand, so the scatter's random draws do not move.
static func _plant(w, id: String, p: Vector2, size := 1.0, up := 0.0):
	var turn := Basis(Vector3.UP, fposmod(p.x * 1.37 + p.y * 2.11, TAU)).scaled(Vector3.ONE * size)
	w.nature.get_or_add(id, []).append(Transform3D(turn, w._at(p, up)))

static func _reserve_grounds(w):
	var up: float = w.Y.main_walk
	w._polys("plaza", [_expo_court(), _expo_walk()], up, w.COL.road)
	w._cw_add(gcc_world(-22.5, 63.8), gcc_world(10.6, 63.8), 3.5, "zone")
	w._cw_add(gcc_world(-3.1, 68.0), gcc_world(-3.0, 97.0), 1.35, "zone")
	w._cw_add(gcc_world(-3.0, 97.0), gcc_world(-2.0, 104.5), 1.35, "zone")

	var court := _wood_court()
	w._polys("court_brick", [court], up, w.COL.road)
	w._cw_add(PLAZA, PLAZA + Vector2(0.1, 0.0), 14.4, "zone")
	w._cw_add(gcc_world(-55.5, -74.6), gcc_world(-55.5, -27.6), 5.4, "zone")
	w._cw_add(gcc_world(-62.7, -27.4), gcc_world(-61.3, -53.0), 5.0, "zone")
	var a: Vector2 = WOOD_WALK[0]
	var b: Vector2 = WOOD_WALK[1]
	var side := a.direction_to(b).orthogonal() * 1.8
	w._polys("plaza", [PackedVector2Array([a - side, b - side, b + side, a + side])], up, w.COL.road)
	w._cw_add(a + a.direction_to(b) * 1.6, b - a.direction_to(b) * 1.6, 1.75, "zone")
	# The outdoor courts are not buildings, but nothing may sprout there.
	# The lawn below the hedge stays open too, so no tree hides the lettering.
	var lawn := _arc(PLAZA, 21.9, 112.0, 203.0, 10)
	lawn.append_array(_arc(PLAZA, 36.0, 203.0, 112.0, 10))
	for ring in [court, lawn, _outline([-1.4,67.6, 14.2,67.6, 14.2,63.0, 38.0,57.4, 38.0,63.0, 33.0,69.6, 26.0,74.8, 18.0,78.0, 9.0,80.5,
			4.2,85.0, 1.6,92.0, -1.4,97.0], GCC_FRAME)]:
		w.lm_keep.append(ring)
		w._index_poly(ring)

	# Exposition Drive: evergreen rows along the bank, color near the walk.
	for q in [[16.4,67.4], [19.2,67.6], [22.2,67.8], [25.4,67.2], [28.6,65.9], [31.6,63.9], [34.4,61.2],
			[17.4,72.8], [21.2,72.2], [25.0,70.9], [28.6,68.9], [32.2,66.6],
			[4.6,72.2], [8.2,71.8], [12.0,71.4], [2.8,77.8], [6.4,76.0], [10.4,75.4], [1.4,83.6],
			[6.6,79.6], [13.4,77.6], [18.6,75.6], [23.6,73.6], [30.0,70.2], [34.8,64.4], [36.2,60.6], [2.6,87.0], [15.0,69.6], [8.0,69.4]]:
		_plant(w, "shrub_round", gcc_world(q[0], q[1]), 1.18 + 0.12 * sin(q[0] * 2.3))
	for q in [[0.5,70.6], [0.5,75.0], [0.4,79.4], [0.2,87.4], [-0.1,91.4], [14.2,75.8], [20.2,75.0], [-16.4,79.0], [-16.4,97.4]]:
		_plant(w, "shrub_flowering", gcc_world(q[0], q[1]), 0.62)
	for q in [[-18.0,80.6], [-14.8,80.6], [-16.4,82.4]]:
		_plant(w, "shrub_round", gcc_world(q[0], q[1]), 0.85)

	# Eisenhower Drive: the hedge crescent outside the curve and the ring bed.
	for i in 9:
		_plant(w, "shrub_round", PLAZA + Vector2.from_angle(deg_to_rad(155.0 + i * 5.6)) * 24.2, 1.06 - 0.1 * (i % 2))
	for i in 5:
		_plant(w, "shrub_flowering", PLAZA + Vector2.from_angle(deg_to_rad(157.0 + i * 10.2)) * 26.3, 0.6)
	for i in 4:
		_plant(w, "shrub_round", PLAZA + Vector2.from_angle(deg_to_rad(111.8 + i * 5.6)) * 24.4, 0.94)
	var rim: float = w.terrain.height(PLAZA.x, PLAZA.y) + 0.6
	for i in 8:
		var p := PLAZA + Vector2.from_angle(TAU * i / 8.0) * 4.2
		_plant(w, "shrub_round", p, 0.8, rim - w._at(p).y)
	for v in [-79.0, -76.0, -73.0]:
		_plant(w, "shrub_round", gcc_world(-52.0, v), 0.9, up)

	# Airport: round beds in the lot and a hedge on the crown of the bank.
	for c in [Vector2(4518.6, -569.4), Vector2(4518.8, -524.0)]:
		for i in 5:
			_plant(w, "shrub_round", c + Vector2.from_angle(TAU * i / 5.0 + 0.4) * 2.5, 1.0)
		_plant(w, "shrub_flowering", c, 0.7)
	for z in [-556.0, -550.0, -544.0, -538.0]:
		_plant(w, "shrub_round", Vector2(4516.5, z), 0.8)
	for q in [[4508.6,-590.5], [4509.0,-594.0], [4509.1,-597.5], [4508.9,-601.0], [4507.8,-604.4], [4506.5,-607.8]]:
		_plant(w, "shrub_round", Vector2(q[0], q[1]), 1.05)

static func reserve(w):
	# Claim footprints before tree/prop scatter so no foliage grows through
	# buildings, monuments, plazas, hangars or the parked vintage aircraft.
	# Keep each polygon under 6,000 m^2 so both _free_spot() and _poly_at()
	# treat every bay of the Convention Center as an occupied building.
	# Asphalt stops at these outlines, so they follow the actual walls.
	for r in [
		_rect_poly_gcc(-78.0, -20.0, -22.1, 46.5),   # Woodside South Ballroom & terrace (~3,980 m2)
		_rect_poly_gcc(-50.0, 10.0, -86.0, -20.5),   # Woodside North Wing (~3,930 m2)
		_rect_poly_gcc(-25.0, 34.0, 44.0, 67.5),     # Exposition Dr Atrium, Canopy & Stone Wall (~1,387 m2)
		_rect_poly_gcc(-24.0, 35.0, -31.0, 58.5),    # Hall 1 SW (~5,280 m2)
		_rect_poly_gcc(35.0, 94.0, -31.0, 58.5),     # Hall 1 NE (~5,280 m2)
		_rect_poly_gcc(94.0, 153.0, -31.0, 58.5),    # Hall 2 SW (~5,280 m2)
		_rect_poly_gcc(153.0, 212.5, -31.0, 58.5),   # Hall 2 NE (~5,325 m2)
		_rect_poly_gcc(210.0, 256.0, -81.5, 43.5),   # Hall 3 SW (~5,750 m2)
		_rect_poly_gcc(256.0, 301.0, -81.5, 43.5),   # Hall 3 NE (~5,625 m2)
		_rect_poly_rot(GW_ORIGIN, GW_YAW, 6.0, 3.5), # Tower/Eisenhower Monument
		_rect_poly_rot(LAWN_CIRCLE, 0.0, 6.0, 6.0),  # South Lawn Circle
		_rect_poly_rot(Vector2(4481.7, -547.0), 0.0, 15.2, 10.5),  # 100 Tower Dr entry island & sightline
		_rect_poly_rot(H101_ORIGIN, H101_YAW, 10.0, 8.0),
		_rect_poly_rot(H103_ORIGIN, H103_YAW, 10.6, 7.2),
		_rect_poly_rot(PLANE_ORIGIN, PLANE_YAW, 1.5, 1.5),  # tie-down slab below the fuselage
	]:
		w._index_poly(r)
	_reserve_grounds(w)

# --- Geometry Helpers ---

static func _wall(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, tint: Color):
	var p := Vector3(a.x, y0, a.y)
	var q := Vector3(b.x, y0, b.y)
	var up := Vector3.UP * (y1 - y0)
	var u := a.distance_to(b)
	SHAPES.quad(st, p, q, q + up, p + up, tint,
		[Vector2(0.0, y0), Vector2(u, y0), Vector2(u, y1), Vector2(0.0, y1)])

static func _roof(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, tint: Color):
	SHAPES.quad(st, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), tint)

static func _masonry_box(st: SurfaceTool, c: Vector3, sz: Vector3, tint: Color, top_tint := STONE_CAP):
	var x0 := c.x - sz.x * 0.5
	var x1 := c.x + sz.x * 0.5
	var y0 := c.y - sz.y * 0.5
	var y1 := c.y + sz.y * 0.5
	var z0 := c.z - sz.z * 0.5
	var z1 := c.z + sz.z * 0.5
	_wall(st, Vector2(x0, z1), Vector2(x1, z1), y0, y1, tint)
	_wall(st, Vector2(x1, z0), Vector2(x0, z0), y0, y1, tint)
	_wall(st, Vector2(x0, z0), Vector2(x0, z1), y0, y1, tint)
	_wall(st, Vector2(x1, z1), Vector2(x1, z0), y0, y1, tint)
	_roof(st, x0, x1, z0, z1, y1, top_tint)

static func _cylinder(st: SurfaceTool, base: Vector3, r_bot: float, r_top: float, height: float, tint: Color, segs := 10):
	var top := base + Vector3.UP * height
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		SHAPES.quad(st, base + d0 * r_bot, base + d1 * r_bot, top + d1 * r_top, top + d0 * r_top, tint)
		st.set_normal(Vector3.UP)
		st.set_color(tint)
		st.set_uv(Vector2.ZERO)
		for v in [top, top + d0 * r_top, top + d1 * r_top]:
			st.add_vertex(v)

static func _draped_disk(st: SurfaceTool, w, center: Vector2, radius: float, lift: float, tint: Color, segs := 28):
	var c3 := Vector3(center.x, w.ground_y(center) + lift, center.y)
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var p0 := center + Vector2(cos(a0), sin(a0)) * radius
		var p1 := center + Vector2(cos(a1), sin(a1)) * radius
		var v0 := Vector3(p0.x, w.ground_y(p0) + lift, p0.y)
		var v1 := Vector3(p1.x, w.ground_y(p1) + lift, p1.y)
		st.set_normal(Vector3.UP)
		st.set_color(tint)
		st.set_uv(Vector2.ZERO)
		for v in [c3, v1, v0]:
			st.add_vertex(v)

static func _draped_ring(st: SurfaceTool, w, center: Vector2, r_in: float, r_out: float, lift: float, tint: Color, segs := 28):
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var p0 := center + d0 * r_in
		var p1 := center + d1 * r_in
		var q1 := center + d1 * r_out
		var q0 := center + d0 * r_out
		var v0 := Vector3(p0.x, w.ground_y(p0) + lift, p0.y)
		var v1 := Vector3(p1.x, w.ground_y(p1) + lift, p1.y)
		var w1 := Vector3(q1.x, w.ground_y(q1) + lift, q1.y)
		var w0 := Vector3(q0.x, w.ground_y(q0) + lift, q0.y)
		SHAPES.quad(st, v0, v1, w1, w0, tint)

static func _draped_walk(st: SurfaceTool, w, a: Vector2, b: Vector2, half_w: float, lift: float, tint: Color, steps := 10):
	_band(st, w, PackedVector2Array([a, b]), half_w * 2.0, lift, tint)

# Terrain is a 4 m grid split along x - z. Bending a strip at those lines
# keeps it on the ground with the fewest faces.
static func _cuts(w, a: Vector2, b: Vector2) -> Array:
	var cuts := [0.0, 1.0]
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2(1.0, -1.0)]:
		var from: float = (a - w.terrain.origin).dot(axis) / w.terrain.px
		var to: float = (b - w.terrain.origin).dot(axis) / w.terrain.px
		for j in range(floori(minf(from, to)) + 1, ceili(maxf(from, to))):
			cuts.append((j - from) / (to - from))
	cuts.sort()
	return cuts

static func _on(w, p: Vector2, up: float) -> Vector3:
	return Vector3(p.x, w.terrain.height(p.x, p.y) + up, p.y)

# Flat strip along a line with mitered bends.
static func _band(st: SurfaceTool, w, line: PackedVector2Array, width: float, up: float, tint: Color):
	var closed := line[0].is_equal_approx(line[-1])
	var side := []
	var n := line.size()
	for i in n:
		var before := line[i - 1] if i > 0 else (line[n - 2] if closed else line[0])
		var after := line[i + 1] if i < n - 1 else (line[1] if closed else line[n - 1])
		var d0 := before.direction_to(line[i]) if not before.is_equal_approx(line[i]) else line[i].direction_to(after)
		var d1 := line[i].direction_to(after) if not after.is_equal_approx(line[i]) else d0
		var miter := (d0 + d1).normalized().orthogonal()
		side.append(miter * width * 0.5 / maxf(0.5, miter.dot(d1.orthogonal())))
	for i in n - 1:
		var last := -1.0
		for t: float in _cuts(w, line[i], line[i + 1]):
			if last >= 0.0 and t - last > 0.001:
				var p := line[i].lerp(line[i + 1], last)
				var q := line[i].lerp(line[i + 1], t)
				var u: Vector2 = side[i].lerp(side[i + 1], last)
				var v: Vector2 = side[i].lerp(side[i + 1], t)
				SHAPES.quad(st, _on(w, p + u, up), _on(w, p - u, up), _on(w, q - v, up), _on(w, q + v, up), tint)
			last = maxf(t, last)

# Any outline laid exactly on the terrain triangles (mulch beds).
static func _carpet(st: SurfaceTool, w, ring: PackedVector2Array, up: float, tint: Color):
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	var px: float = w.terrain.px
	var lo := Vector2i(((box.position - w.terrain.origin) / px).floor())
	var hi := Vector2i(((box.end - w.terrain.origin) / px).floor())
	st.set_color(tint)
	st.set_uv(Vector2.ZERO)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var o: Vector2 = w.terrain.origin + Vector2(x, z) * px
			for half in [PackedVector2Array([o, o + Vector2(px, 0.0), o + Vector2(px, px)]),
					PackedVector2Array([o, o + Vector2(px, px), o + Vector2(0.0, px)])]:
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(ring, half):
					var ids := Geometry2D.triangulate_polygon(piece)
					for i in range(0, ids.size(), 3):
						var a := _on(w, piece[ids[i]], up)
						var b := _on(w, piece[ids[i + 1]], up)
						var c := _on(w, piece[ids[i + 2]], up)
						var normal := (b - a).cross(c - a).normalized()
						if normal.y < 0.0:
							var swap := b
							b = c
							c = swap
							normal = -normal
						st.set_normal(normal)
						for v in [a, c, b]:
							st.add_vertex(v)

# A coped edge that steps down with the ground. "high" is the cap above grade.
static func _edge(st: SurfaceTool, w, line: PackedVector2Array, high: float, thick: float, tint: Color, body: StaticBody3D = null):
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var along := a.direction_to(b)
		var out := along.orthogonal() * thick * 0.5
		var reach := a.distance_to(b)
		var last := -1.0
		for t: float in _cuts(w, a, b):
			if last >= 0.0 and t - last > 0.001:
				var p := a.lerp(b, last)
				var q := a.lerp(b, t)
				var from := reach * last
				var to := reach * t
				for s: float in [-1.0, 1.0]:
					var p0 := _on(w, p + out * s, -0.3)
					var q0 := _on(w, q + out * s, -0.3)
					var p1 := _on(w, p, high)
					var q1 := _on(w, q, high)
					p1 = Vector3(p0.x, p1.y, p0.z)
					q1 = Vector3(q0.x, q1.y, q0.z)
					SHAPES.quad(st, p0, q0, q1, p1, tint, [Vector2(from, p0.y), Vector2(to, q0.y), Vector2(to, q1.y), Vector2(from, p1.y)])
				var cap := out * (1.0 + 0.09 / thick)
				var c0 := _on(w, p, high)
				var c1 := _on(w, q, high)
				var o := Vector3(cap.x, 0.0, cap.y)
				var rise := Vector3.UP * 0.09
				SHAPES.quad(st, c0 + o + rise, c0 - o + rise, c1 - o + rise, c1 + o + rise, STONE_CAP)
				for s: float in [-1.0, 1.0]:
					SHAPES.quad(st, c0 + o * s, c1 + o * s, c1 + o * s + rise, c0 + o * s + rise, STONE_CAP)
			last = maxf(t, last)
		for p: Vector2 in ([a] if i == 0 else []) + ([b] if i == line.size() - 2 else []):
			SHAPES.quad(st, _on(w, p - out, -0.3), _on(w, p + out, -0.3), _on(w, p + out, high), _on(w, p - out, high), STONE_CAP)
		if body != null:
			var pa := _on(w, a, high * 0.5 - 0.1)
			var pb := _on(w, b, high * 0.5 - 0.1)
			var x := (pb - pa).normalized()
			var z := x.cross(Vector3.UP).normalized()
			_add_box_col(body, Transform3D(Basis(x, z.cross(x), z), (pa + pb) * 0.5), Vector3.ZERO,
				Vector3(pa.distance_to(pb), high + 0.3, thick))

# Dark double glass doors on a wall that runs along local x.
static func _doors(st: SurfaceTool, at: Vector3, yaw: float):
	var x := Vector3(cos(yaw), 0.0, -sin(yaw))
	var z := Vector3(sin(yaw), 0.0, cos(yaw))
	for s: float in [-1.0, 1.0]:
		var l := at + x * (s * 0.98 - 0.9) + z * 0.17
		SHAPES.quad(st, l, l + x * 1.8, l + x * 1.8 + Vector3.UP * 2.5, l + Vector3.UP * 2.5, Color("24414d66"))
		for u: float in [0.0, 1.8]:
			SHAPES.beam(st, l + x * u, l + x * u + Vector3.UP * 2.55, 0.12, WHITE_ALUM)
		var grip := l + x * (0.9 - s * 0.66) + z * 0.1
		SHAPES.beam(st, grip + Vector3.UP * 0.85, grip + Vector3.UP * 1.5, 0.06, WHITE_ALUM)
	SHAPES.beam(st, at - x * 1.95 + z * 0.17 + Vector3.UP * 2.58, at + x * 1.95 + z * 0.17 + Vector3.UP * 2.58, 0.16, WHITE_ALUM)

static func _lamp(st: SurfaceTool, w, body: StaticBody3D, p: Vector2):
	var foot := _on(w, p, 0.0)
	_cylinder(st, foot, 0.15, 0.1, 0.6, DARK_BRONZE, 6)
	_cylinder(st, foot + Vector3.UP * 0.6, 0.065, 0.05, 3.3, DARK_BRONZE, 6)
	_cylinder(st, foot + Vector3.UP * 3.9, 0.13, 0.23, 0.34, LAMP_WARM, 8)
	_cylinder(st, foot + Vector3.UP * 4.24, 0.29, 0.09, 0.13, DARK_BRONZE, 8)
	_add_round_col(body, foot, 0.16, 4.2)

static func _label(parent: Node3D, words: String, at: Vector3, yaw: float, width: float, font: Font,
		tint: Color, outline: Color, far: float, node_name: String) -> Label3D:
	var lb := Label3D.new()
	lb.name = node_name
	lb.text = words
	lb.font = font
	lb.font_size = 96
	var widest := 1.0
	for line in words.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	lb.pixel_size = width / widest
	lb.position = at
	lb.rotation.y = yaw
	lb.modulate = tint
	lb.outline_modulate = outline
	lb.outline_size = 5
	lb.double_sided = false
	lb.shaded = false
	lb.visibility_range_end = far
	parent.add_child(lb)
	return lb

static func _curtain_wall(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, bays: int, transoms: int, louvers := false):
	var dir := (b - a).normalized()
	var out := Vector2(-dir.y, dir.x)  # right-hand normal in XZ
	var length := a.distance_to(b)
	_wall(st, a + out * 0.04, b + out * 0.04, y0, y1, GLASS)
	# Subtle diagonal glass sheen bands
	for i in range(0, bays, 2):
		var t0 := float(i) / bays
		var t1 := minf(1.0, (float(i) + 0.55) / bays)
		_wall(st, a.lerp(b, t0) + out * 0.06, a.lerp(b, t1) + out * 0.06, y0 + 0.25, y1 - 0.25, GLASS_HI)
	# Vertical aluminum mullions
	for i in bays + 1:
		var p := a.lerp(b, float(i) / bays) + out * 0.09
		SHAPES.beam(st, Vector3(p.x, y0, p.y), Vector3(p.x, y1, p.y), 0.13, SILVER_ALUM)
	# Horizontal transoms
	for j in transoms + 1:
		var y := lerpf(y0, y1, float(j) / transoms)
		var pa := a + out * 0.10
		var pb := b + out * 0.10
		SHAPES.beam(st, Vector3(pa.x, y, pa.y), Vector3(pb.x, y, pb.y), 0.13, SILVER_ALUM)
	# Projecting horizontal silver sun-louvers on the upper atrium corner (meetgcc exterior)
	if louvers:
		for k in 5:
			var y := lerpf(y0 + (y1 - y0) * 0.42, y1 - 0.85, float(k) / 4.0)
			var pa := a + out * 0.42
			var pb := b + out * 0.42
			SHAPES.beam(st, Vector3(pa.x, y, pa.y), Vector3(pb.x, y, pb.y), 0.16, WHITE_ALUM)
			for i in range(0, bays + 1, 2):
				var p0 := a.lerp(b, float(i) / bays) + out * 0.08
				var p1 := p0 + out * 0.36
				SHAPES.beam(st, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), 0.08, SILVER_ALUM)

static func _disk(st: SurfaceTool, c: Vector3, radius: float, lo: float, hi: float, top: Color, side: Color, steps := 24):
	var origin := c + Vector3.UP * hi
	for i in steps:
		var a0 := TAU * float(i) / steps
		var a1 := TAU * float(i + 1) / steps
		var x := Vector3(cos(a0), 0.0, sin(a0)) * radius
		var z := Vector3(cos(a1), 0.0, sin(a1)) * radius
		if hi > lo:
			SHAPES.quad(st, c + x + Vector3.UP * lo, origin + x, origin + z, c + z + Vector3.UP * lo, side)
		st.set_color(top)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2.ZERO)
		for v in [origin, origin + x, origin + z]:
			st.add_vertex(v)

static func _add_round_col(body: StaticBody3D, c: Vector3, radius: float, height: float):
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = c + Vector3.UP * height * 0.5
	body.add_child(cs)

static func _add_box_col(body: StaticBody3D, pose: Transform3D, local_center: Vector3, size: Vector3):
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = pose * Transform3D(Basis.IDENTITY, local_center)
	body.add_child(cs)

# ==============================================================================
# FEATURE 1: GREENVILLE CONVENTION CENTER (1 Exposition Dr, GIS OID 1102768)
# ==============================================================================
static func _build_convention_center(w, root: Node3D, mat: Material, body: StaticBody3D):
	var node := Node3D.new()
	node.name = "GreenvilleConventionCenter"
	var y_ref: float = w.ground_y(gcc_world(95.0, 12.0))  # upper hall plateau (~34.2 m)
	var pose := Transform3D(GCC_BASIS, Vector3(GCC_ORIGIN.x, y_ref, GCC_ORIGIN.y))
	node.transform = pose
	root.add_child(node)

	# Local terrace floor heights relative to y_ref
	var y_wood: float = w.ground_y(gcc_world(-50.0, 0.0)) - y_ref    # ~ -6.4 m
	var y_atr: float = w.ground_y(gcc_world(-2.0, 56.0)) - y_ref     # ~ -2.8 m
	var y_halls := 0.0
	var skirt := y_wood - 7.5  # deep foundation skirt so zero floating walls on slope

	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var detail := SurfaceTool.new()
	detail.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1) Main Exhibit Halls 1 & 2, Concourse Gallery, and Hall 3 NE Wing
	# [u0, u1, v0, v1, roof_y, wall_color, roof_color]
	var hall_wings := [
		[-22.4, 211.0, -29.5, 48.3, y_halls + 11.4, PRECAST_TAN, ROOF_LIGHT],
		[14.0, 150.5, 48.3, 57.0, y_halls + 8.6, PRECAST_TAN, ROOF_LIGHT],
		[211.0, 299.0, -80.3, 42.1, y_halls + 10.8, PRECAST_TAN, ROOF_LIGHT],
		# Woodside Conference Center SW & NW wings (terraced lower on the hillside)
		[-76.6, -21.4, -22.1, 39.7, y_wood + 11.4, PRECAST_LIGHT, ROOF_LIGHT],
		[-49.9, 8.4, -84.5, -22.1, y_wood + 10.6, PRECAST_LIGHT, ROOF_LIGHT],
	]
	for wing in hall_wings:
		var u0: float = wing[0]
		var u1: float = wing[1]
		var v0: float = wing[2]
		var v1: float = wing[3]
		var ry: float = wing[4]
		var wc: Color = wing[5]
		var rc: Color = wing[6]
		_wall(shell, Vector2(u0, v1), Vector2(u1, v1), skirt, ry, wc)
		_wall(shell, Vector2(u1, v0), Vector2(u0, v0), skirt, ry, wc)
		_wall(shell, Vector2(u0, v0), Vector2(u0, v1), skirt, ry, wc)
		_wall(shell, Vector2(u1, v1), Vector2(u1, v0), skirt, ry, wc)
		_roof(shell, u0, u1, v0, v1, ry, rc)
		# Crisp parapet fascia trim along top edge
		SHAPES.box(shell, Vector3((u0 + u1) * 0.5, ry + 0.25, v1), Vector3(u1 - u0 + 0.3, 0.5, 0.45), DARK_BRONZE)
		SHAPES.box(shell, Vector3((u0 + u1) * 0.5, ry + 0.25, v0), Vector3(u1 - u0 + 0.3, 0.5, 0.45), DARK_BRONZE)
		SHAPES.box(shell, Vector3(u0, ry + 0.25, (v0 + v1) * 0.5), Vector3(0.45, 0.5, v1 - v0 + 0.3), DARK_BRONZE)
		SHAPES.box(shell, Vector3(u1, ry + 0.25, (v0 + v1) * 0.5), Vector3(0.45, 0.5, v1 - v0 + 0.3), DARK_BRONZE)
		_add_box_col(body, pose, Vector3((u0 + u1) * 0.5, (skirt + ry) * 0.5, (v0 + v1) * 0.5),
			Vector3(u1 - u0, ry - skirt, v1 - v0))

	# Rooftop HVAC penthouses matching the 5 rectangular units on the 2024 aerial
	for unit in [
		[Vector3(38.0, y_halls + 11.4, 12.0), Vector3(24.0, 2.6, 12.0)],
		[Vector3(108.0, y_halls + 11.4, 10.0), Vector3(26.0, 2.6, 12.0)],
		[Vector3(174.0, y_halls + 11.4, 10.0), Vector3(24.0, 2.6, 12.0)],
		[Vector3(248.0, y_halls + 10.8, -14.0), Vector3(22.0, 2.4, 12.0)],
		[Vector3(276.0, y_halls + 10.8, 12.0), Vector3(20.0, 2.4, 10.0)],
	]:
		var u_pos: Vector3 = unit[0]
		var u_sz: Vector3 = unit[1]
		SHAPES.box(shell, u_pos + Vector3.UP * (u_sz.y * 0.5), u_sz, PRECAST_BAND)
		SHAPES.box(shell, u_pos + Vector3.UP * (u_sz.y + 0.14), u_sz + Vector3(0.4, 0.28, 0.4), ROOF_DARK)

	# 2) Hall 1 & 2 Exposition Drive Concourse Pilasters & High Clerestory Windows
	for i in 7:
		var u := 36.0 + float(i) * 18.0
		_masonry_box(detail, Vector3(u, (skirt + y_halls + 8.7) * 0.5, 57.25),
			Vector3(1.5, y_halls + 8.7 - skirt, 0.7), BRICK, STONE_CAP)
	# Horizontal reveal bands & clerestory ribbon windows along Hall 1/2 front
	for u_span in [[37.5, 52.5], [55.5, 70.5], [73.5, 88.5], [91.5, 106.5], [109.5, 124.5], [127.5, 142.5]]:
		_curtain_wall(detail, Vector2(u_span[0], 57.05), Vector2(u_span[1], 57.05),
			y_halls + 4.4, y_halls + 7.4, 5, 2, false)
	# Clerestory windows on the upper Hall 1/2 wall facing Tower Dr (-X face above Woodside)
	_curtain_wall(detail, Vector2(-22.45, 42.0), Vector2(-22.45, 18.0),
		y_halls + 5.8, y_halls + 9.2, 6, 2, false)

	# 3) Exposition Drive Grand Glass Atrium, Brick-Pier Drop-Off Canopy & Curved Stone Wall
	# (Directly grounded in VisitGreenvilleSC & meetgcc exterior photographs)
	var atr_top := y_atr + 11.4
	# Rear structural wall & architectural precast accent panel framing the glass corner
	_wall(shell, Vector2(-22.4, 60.2), Vector2(14.0, 60.2), skirt, y_atr + 0.3, BRICK)  # brick plinth base
	# The right bay meets the climbing ground on a higher coped plinth.
	var sill: float = w.ground_y(gcc_world(4.0, 61.0)) - y_ref + 0.55
	_masonry_box(shell, Vector3(7.7, (skirt + sill) * 0.5, 60.4), Vector3(12.8, sill - skirt, 0.62), BRICK, STONE_CAP)
	SHAPES.box(shell, Vector3(7.7, sill + 0.06, 60.42), Vector3(12.9, 0.12, 0.74), STONE_CAP)
	SHAPES.box(shell, Vector3(6.2, (y_atr + 4.6 + atr_top - 1.2) * 0.5, 60.35),
		Vector3(7.4, atr_top - y_atr - 5.8, 0.65), PRECAST_LIGHT)
	SHAPES.box(shell, Vector3(6.2, (y_atr + 0.3 + y_atr + 4.7) * 0.5, 60.15),
		Vector3(7.2, 4.4, 0.45), PRECAST_LIGHT)
	# Overhanging cantilevered white aluminum atrium roof slab
	SHAPES.box(shell, Vector3(-4.2, atr_top + 0.42, 54.4), Vector3(41.2, 0.85, 17.4), WHITE_ALUM)
	SHAPES.box(shell, Vector3(-4.2, atr_top - 0.06, 54.4), Vector3(40.6, 0.14, 16.8), PRECAST_BAND)
	_add_box_col(body, pose, Vector3(-4.2, (skirt + atr_top) * 0.5, 54.2), Vector3(36.4, atr_top - skirt, 12.2))

	# Full-height reflective glass curtain walls with horizontal silver louver sun-screens
	_curtain_wall(detail, Vector2(-22.2, 60.2), Vector2(2.3, 60.2), y_atr + 0.15, atr_top - 0.1, 8, 5, true)
	_curtain_wall(detail, Vector2(10.0, 60.2), Vector2(14.0, 60.2), y_atr + 0.15, atr_top - 0.1, 2, 5, false)
	_curtain_wall(detail, Vector2(-22.4, 48.2), Vector2(-22.4, 60.2), y_atr + 0.15, atr_top - 0.1, 4, 5, true)

	# Projecting flat white drop-off canopy carried by 7 warm red-brick square piers
	var can_y := y_atr + 4.9
	SHAPES.box(detail, Vector3(-5.0, can_y + 0.28, 63.1), Vector3(39.6, 0.56, 6.2), WHITE_ALUM)
	SHAPES.box(detail, Vector3(-5.0, can_y - 0.04, 63.1), Vector3(39.0, 0.10, 5.7), PRECAST_BAND)
	for i in 7:
		var pu := -22.0 + float(i) * 5.8
		_masonry_box(detail, Vector3(pu, (y_atr - 1.5 + can_y) * 0.5, 65.4),
			Vector3(0.58, can_y - (y_atr - 1.5), 0.58), BRICK, STONE_CAP)
		_add_box_col(body, pose, Vector3(pu, y_atr + 2.1, 65.4), Vector3(0.62, 5.4, 0.62))
		# Recessed warm soffit downlights & concrete curb bollards
		if i < 6:
			SHAPES.box(detail, Vector3(pu + 2.9, can_y - 0.10, 63.2), Vector3(0.75, 0.06, 0.45), LAMP_WARM)
		if pu < -5.0:
			for step in [1.4, 4.3]:
				var boll_y: float = w.ground_y(gcc_world(pu + step, 66.7)) - y_ref
				_cylinder(detail, Vector3(pu + step, boll_y - 0.1, 66.7), 0.14, 0.13, 1.02, STONE_CAP, 8)
	for u: float in [-19.0, -13.2, -7.4]:
		var floor_y: float = w.terrain.height(gcc_world(u, 60.6).x, gcc_world(u, 60.6).y) + w.Y.main_walk - y_ref
		_doors(detail, Vector3(u, floor_y, 60.2), 0.0)

	# Curved natural stacked-stone accent wall + dark brick stairwell pier (right of atrium).
	# Their height starts at the bank instead of the drop-off 4 m below it.
	var y_bank: float = w.ground_y(gcc_world(24.0, 64.0)) - y_ref
	var h_st := y_bank + 6.0
	_masonry_box(shell, Vector3(17.2, (skirt + h_st + 1.0) * 0.5, 58.6),
		Vector3(6.8, h_st + 1.0 - skirt, 4.6), BRICK_DARK, DARK_BRONZE)
	var arc_pts := []
	for k in 9:
		var t := float(k) / 8.0
		var au := lerpf(14.2, 32.2, t)
		var av := 60.4 + sin(t * PI) * 2.4
		arc_pts.append(Vector2(au, av))
	for k in 8:
		var p0: Vector2 = arc_pts[k]
		var p1: Vector2 = arc_pts[k + 1]
		_wall(detail, p0, p1, skirt, h_st, STONE)
		var back := Vector2(0.0, -0.75)
		_wall(detail, p1 + back, p0 + back, skirt, h_st, STONE)
		SHAPES.quad(detail, Vector3(p0.x, h_st, p0.y), Vector3(p1.x, h_st, p1.y),
			Vector3(p1.x, h_st, p1.y - 0.75), Vector3(p0.x, h_st, p0.y - 0.75), STONE_CAP)
	_add_box_col(body, pose, Vector3(23.2, (skirt + h_st) * 0.5, 61.2), Vector3(18.0, h_st - skirt, 2.2))

	# Dark charcoal-bronze architectural plaque on the curved stacked-stone wall (clear of the shrubs on the bank)
	var y_sign := y_bank + 3.35
	SHAPES.box(detail, Vector3(22.6, y_sign, 62.95), Vector3(5.6, 2.95, 0.24), DARK_BRONZE)
	SHAPES.box(detail, Vector3(22.6, y_sign - 1.23, 63.10), Vector3(5.3, 0.14, 0.06), GOLD)
	SHAPES.box(detail, Vector3(22.6, y_sign + 1.55, 63.18), Vector3(4.8, 0.09, 0.14), LAMP_WARM)
	_label(node, "GREENVILLE\nCONVENTION CENTER", Vector3(22.6, y_sign + 0.2, 63.14), 0.0, 4.7,
		FONTS.heading(), WHITE_ALUM, DARK_BRONZE, 300.0, "GCC_ExpositionSign")

	# 4) Woodside Conference Center Architectural Frontages (Eisenhower Dr & Tower Dr)
	# Brick corner piers matching gcc_story13.jpg
	for pier in [
		Vector3(-49.9, 0.0, -83.8), Vector3(-76.5, 0.0, 39.2),
		Vector3(-76.5, 0.0, -21.5), Vector3(-21.6, 0.0, 39.2)
	]:
		_masonry_box(detail, Vector3(pier.x, (skirt + y_wood + 11.2) * 0.5, pier.z),
			Vector3(2.2, y_wood + 11.2 - skirt, 2.2), BRICK, STONE_CAP)

	# Full-height curved/stepped glass atrium corner facing Eisenhower Circular Plaza
	_curtain_wall(detail, Vector2(-50.0, -22.5), Vector2(-50.0, -45.5), y_wood + 0.1, y_wood + 10.4, 6, 4, false)
	_curtain_wall(detail, Vector2(-76.6, -22.1), Vector2(-50.0, -22.1), y_wood + 0.1, y_wood + 10.4, 7, 4, false)
	# Glass doors onto the round court, under a slim white canopy
	var step_at := gcc_world(-50.6, -34.0)
	var step_y: float = w.terrain.height(step_at.x, step_at.y) + w.Y.main_walk - y_ref
	_doors(detail, Vector3(-50.0, step_y, -34.0), -PI * 0.5)
	SHAPES.box(detail, Vector3(-51.7, step_y + 3.25, -34.0), Vector3(3.3, 0.3, 8.4), WHITE_ALUM)
	SHAPES.box(detail, Vector3(-51.7, step_y + 3.08, -34.0), Vector3(2.4, 0.05, 5.6), LAMP_WARM)
	for v: float in [-37.6, -30.4]:
		SHAPES.box(detail, Vector3(-53.0, step_y + 1.4, v), Vector3(0.18, 3.6, 0.18), SILVER_ALUM)
	# Raised glass skylight monitor between Woodside wings
	SHAPES.box(detail, Vector3(-35.0, y_wood + 12.1, -28.0), Vector3(32.0, 1.8, 7.5), GLASS)
	SHAPES.box(detail, Vector3(-35.0, y_wood + 13.05, -28.0), Vector3(32.4, 0.22, 7.9), SILVER_ALUM)

	# SW facade (facing Tower Drive!) — brick base, tall clerestory bays & stone terrace wall
	_wall(detail, Vector2(-76.68, -20.0), Vector2(-76.68, 38.0), skirt, y_wood + 2.6, BRICK)
	_curtain_wall(detail, Vector2(-76.7, 34.0), Vector2(-76.7, 6.0), y_wood + 4.8, y_wood + 9.2, 8, 2, false)
	_curtain_wall(detail, Vector2(-76.7, 1.0), Vector2(-76.7, -18.0), y_wood + 4.8, y_wood + 9.2, 5, 2, false)
	# SE ballroom facade facing Tower Drive lawn
	_wall(detail, Vector2(-75.0, 39.78), Vector2(-23.0, 39.78), skirt, y_wood + 2.4, BRICK)
	_curtain_wall(detail, Vector2(-70.0, 39.8), Vector2(-28.0, 39.8), y_wood + 4.8, y_wood + 9.2, 10, 2, false)
	# Outdoor stacked-stone terrace wall (gcc_extra_4.jpg) along the SW lawn edge
	_masonry_box(detail, Vector3(-49.0, y_wood + 0.35, 45.2), Vector3(46.0, 1.6, 0.55), STONE, STONE_CAP)
	_add_box_col(body, pose, Vector3(-49.0, y_wood + 0.55, 45.2), Vector3(46.0, 1.2, 0.6))

	# Woodside Conference Center wall lettering facing Eisenhower Drive Circular Plaza (gcc_story13.jpg)
	_label(node, "GREENVILLE\nCONVENTION CENTER", Vector3(-50.15, y_wood + 7.5, -63.5), -PI * 0.5, 12.0,
		FONTS.heading(), Color("25454e"), WHITE_ALUM, 320.0, "GCC_WoodsideTitle")
	_label(node, "James H. Woodside\nConference Center", Vector3(-50.15, y_wood + 5.0, -63.5), -PI * 0.5, 8.4,
		FONTS.bold(), DARK_BRONZE, WHITE_ALUM, 240.0, "GCC_WoodsideSub")
	# Clean dark-bronze fascia backing + high-contrast lettering facing Tower Drive lawn
	SHAPES.box(detail, Vector3(-49.0, y_wood + 10.25, 39.92), Vector3(26.5, 1.55, 0.18), DARK_BRONZE)
	_label(node, "GREENVILLE CONVENTION CENTER", Vector3(-49.0, y_wood + 10.25, 40.08), 0.0, 23.5,
		FONTS.heading(), WHITE_ALUM, DARK_BRONZE, 420.0, "GCC_TowerFacingTitle")

	SHAPES.emit(node, shell, "ConventionCenter_Shell", mat, 1150.0)
	SHAPES.emit(node, detail, "ConventionCenter_Detail", mat, 460.0)

	# 5) Arrival grounds. City paving carries the walks and drives; this batch
	# adds the edges, planting beds and markings that fit them to the slope.
	var site := SurfaceTool.new()
	site.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk: float = w.Y.main_walk
	var bank := _expo_brow()
	bank.append_array(_outline([32.4,60.8, 29.0,62.2, 23.2,63.1, 17.4,62.2, 14.3,60.8], GCC_FRAME))
	bank.append_array(_expo_toe().slice(0, 3))
	_carpet(site, w, bank, 0.07, MULCH)
	_edge(site, w, _expo_toe(), 0.52, 0.42, STONE, body)
	_edge(site, w, _expo_brow(), 0.34, 0.42, STONE, body)
	_edge(site, w, _outline([14.3,67.65, 14.3,62.0], GCC_FRAME), 0.52, 0.42, STONE, body)
	_carpet(site, w, _outline([-19.0,77.9, -17.7,76.7, -15.2,76.7, -13.9,77.9, -13.5,84.0, -19.4,84.0], GCC_FRAME), 0.09, MULCH)
	_band(site, w, _outline([-19.65,84.2, -13.25,84.2], GCC_FRAME), 0.4, 0.13, TRIM)
	# Brick soldier course and a pale lip where the court meets the asphalt
	_band(site, w, _outline([-26.0,67.1, -1.8,67.1], GCC_FRAME), 0.5, walk + 0.02, TRIM)
	_band(site, w, _outline([-26.0,67.45, -4.6,67.45, -4.55,97.0], GCC_FRAME), 0.2, walk + 0.02, PAVER_BAND)
	for i in 7:
		var u := -18.9 + i * 0.82
		_band(site, w, _outline([u,68.4, u,75.6], GCC_FRAME), 0.42, w.PARKING_LIFT + 0.03, CHALK)
	for uv in [Vector2(-25.4, 66.4), Vector2(-0.7, 73.0), Vector2(-0.7, 89.4)]:
		_lamp(site, w, body, gcc_world(uv.x, uv.y))

	# Eisenhower Drive: paler courses divide the brick, as in the aerial.
	for r: float in [8.3, 14.15]:
		var course := _oval(PLAZA, r, r, 40)
		course.append(course[0])
		_band(site, w, course, 0.62, walk + 0.02, PAVER_BAND)
	for i in 8:
		var ray := Vector2.from_angle(TAU * i / 8.0 + 0.38)
		_band(site, w, PackedVector2Array([PLAZA + ray * 6.1, PLAZA + ray * 13.85]), 0.5, walk + 0.02, PAVER_BAND)
	for v: float in [-72.0, -62.0, -52.0, -42.0, -32.0]:
		_band(site, w, _outline([-60.6 if v < -60.0 else -65.2,v, -50.1,v], GCC_FRAME), 0.5, walk + 0.02, PAVER_BAND)
	var across: Vector2 = WOOD_WALK[0].direction_to(WOOD_WALK[1])
	for s: float in [-1.0, 1.0]:
		var off := across.orthogonal() * 1.68 * s
		_band(site, w, PackedVector2Array([WOOD_WALK[0] + off, WOOD_WALK[1] + off]), 0.26, walk + 0.02, TRIM)
	for i in 5:
		var off := across.orthogonal() * (i - 2) * 0.78
		_band(site, w, PackedVector2Array([PLAZA - across * 21.1 + off, PLAZA - across * 15.7 + off]), 0.4, w.PARKING_LIFT + 0.03, CHALK)
	for span in [[152.0, 203.0, 22.4, 27.4], [109.0, 131.0, 22.6, 26.2]]:
		var bed := _arc(PLAZA, span[2], span[0], span[1], 10)
		_edge(site, w, bed, 0.26, 0.36, STONE, body)
		var back := _arc(PLAZA, span[3], span[1], span[0], 10)
		bed.append_array(back)
		_carpet(site, w, bed, 0.07, MULCH)
	for p in [Vector2(4078.5, -684.9), Vector2(4084.2, -673.6), Vector2(4112.6, -680.6), Vector2(4118.4, -697.0)]:
		_lamp(site, w, body, p)
	var site_mi: MeshInstance3D = SHAPES.emit(root, site, "GCC_ArrivalGrounds", mat, 420.0)
	site_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Central stacked-stone planter ring inside Eisenhower Circular Plaza
	var ring_st := SurfaceTool.new()
	ring_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var py: float = w.ground_y(PLAZA)
	_disk(ring_st, Vector3(PLAZA.x, py, PLAZA.y), 5.8, -0.4, 0.62, MULCH, STONE, 24)
	_disk(ring_st, Vector3(PLAZA.x, py, PLAZA.y), 6.05, 0.56, 0.68, STONE_CAP, STONE_CAP, 24)
	SHAPES.emit(root, ring_st, "GCC_PlazaPlanter", mat, 360.0)
	_add_round_col(body, Vector3(PLAZA.x, py, PLAZA.y), 5.9, 0.72)

# ==============================================================================
# FEATURE 2: TOWER DRIVE & EISENHOWER GATEWAY MONUMENT + SOUTH LAWN WALK
# ==============================================================================
static func _build_tower_gateway(w, root: Node3D, mat: Material, body: StaticBody3D):
	var gw := Node3D.new()
	gw.name = "TowerEisenhowerGateway"
	var gy: float = w.ground_y(GW_ORIGIN)
	var pose := Transform3D(Basis(Vector3.UP, GW_YAW), Vector3(GW_ORIGIN.x, gy, GW_ORIGIN.y))
	gw.transform = pose
	root.add_child(gw)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Stepped concrete plinth extending deep into grade
	SHAPES.box(st, Vector3(0.0, -0.35, 0.0), Vector3(8.6, 1.3, 1.6), STONE_CAP)
	# Flanking warm red-brick end piers with limestone caps
	for sx in [-3.45, 3.45]:
		_masonry_box(st, Vector3(sx, 1.55, 0.0), Vector3(1.05, 2.7, 1.05), BRICK, STONE_CAP)
		SHAPES.box(st, Vector3(sx, 2.97, 0.0), Vector3(1.22, 0.16, 1.22), STONE_CAP)
	# Central stacked-stone monument wall
	_masonry_box(st, Vector3(0.0, 1.35, 0.0), Vector3(6.0, 2.25, 0.68), STONE, STONE_CAP)
	SHAPES.box(st, Vector3(0.0, 2.54, 0.0), Vector3(6.3, 0.14, 0.84), STONE_CAP)
	# Double-sided dark charcoal-bronze architectural fascia sign boards
	for side in [-1.0, 1.0]:
		SHAPES.box(st, Vector3(0.0, 1.52, side * 0.40), Vector3(5.35, 1.32, 0.12), DARK_BRONZE)
		SHAPES.box(st, Vector3(0.0, 0.92, side * 0.47), Vector3(5.15, 0.08, 0.05), GOLD)
		SHAPES.box(st, Vector3(0.0, 0.34, side * 0.72), Vector3(3.6, 0.08, 0.14), LAMP_WARM)
	# Low evergreen planter beds flanking the monument
	for sx in [-4.55, 4.55]:
		SHAPES.box(st, Vector3(sx, 0.25, 0.0), Vector3(1.3, 0.55, 1.1), STONE)
		SHAPES.box(st, Vector3(sx, 0.58, 0.0), Vector3(1.15, 0.22, 0.95), LAWN_HEDGE)

	SHAPES.emit(gw, st, "TowerGateway_Monument", mat, 520.0)
	_add_box_col(body, pose, Vector3(0.0, 1.4, 0.0), Vector3(8.4, 3.0, 1.4))

	# Front (+Z, facing SW toward Tower Drive & Pleasantburg approach) & reverse faces
	_label(gw, "GREENVILLE\nCONVENTION CENTER", Vector3(0.0, 1.66, 0.49), 0.0, 4.55,
		FONTS.heading(), WHITE_ALUM, DARK_BRONZE, 260.0, "TowerGateway_Front")
	_label(gw, "1 EXPOSITION DRIVE", Vector3(0.0, 1.08, 0.49), 0.0, 2.75,
		FONTS.caps(), GOLD, DARK_BRONZE, 190.0, "TowerGateway_FrontSub")
	_label(gw, "GREENVILLE\nCONVENTION CENTER", Vector3(0.0, 1.66, -0.49), PI, 4.55,
		FONTS.heading(), WHITE_ALUM, DARK_BRONZE, 220.0, "TowerGateway_Back")

	# Ceremonial South Lawn Circular Planter & Brick-Bordered Walk (visible on 2024 aerial)
	var walk_st := SurfaceTool.new()
	walk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_draped_disk(walk_st, w, LAWN_CIRCLE, 5.2, 0.08, PAVER_BAND, 24)
	_draped_walk(walk_st, w, LAWN_CIRCLE, Vector2(4216.0, -610.0), 1.65, 0.08, PAVER_WARM, 10)
	var walk_mi: MeshInstance3D = SHAPES.emit(root, walk_st, "TowerGateway_LawnWalk", mat, 360.0)
	walk_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var circ_st := SurfaceTool.new()
	circ_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cy: float = w.ground_y(LAWN_CIRCLE)
	_disk(circ_st, Vector3(LAWN_CIRCLE.x, cy, LAWN_CIRCLE.y), 3.1, -0.4, 0.55, LAWN_HEDGE, STONE, 20)
	_disk(circ_st, Vector3(LAWN_CIRCLE.x, cy, LAWN_CIRCLE.y), 3.28, 0.48, 0.60, STONE_CAP, STONE_CAP, 20)
	# Slender civic aluminum mast rising at the lawn circle focal point
	_cylinder(circ_st, Vector3(LAWN_CIRCLE.x, cy + 0.5, LAWN_CIRCLE.y), 0.11, 0.06, 9.2, SILVER_ALUM, 8)
	SHAPES.box(circ_st, Vector3(LAWN_CIRCLE.x, cy + 9.8, LAWN_CIRCLE.y), Vector3(0.24, 0.24, 0.24), GOLD)
	SHAPES.emit(root, circ_st, "TowerGateway_LawnCircle", mat, 420.0)
	_add_round_col(body, Vector3(LAWN_CIRCLE.x, cy, LAWN_CIRCLE.y), 3.2, 0.7)

# ==============================================================================
# FEATURE 3A: GREENVILLE DOWNTOWN AIRPORT (100 TOWER DR) GATEWAY ISLAND
# ==============================================================================
static func _build_gmu_island(w, root: Node3D, mat: Material, body: StaticBody3D):
	# Deep aviation-blue rounded-end monument sign + 3 aluminum flagpoles
	# directly west of 100 Tower Drive terminal (grounded in official GMU photo).
	var sign_node := Node3D.new()
	sign_node.name = "GMU_TowerGatewaySign"
	var sy: float = w.ground_y(GMU_SIGN)
	# Local +Z faces west (-X) straight down Tower Drive toward approaching traffic!
	var pose := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(GMU_SIGN.x, sy, GMU_SIGN.y))
	sign_node.transform = pose
	root.add_child(sign_node)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Pale concrete plinth extending into island soil
	SHAPES.box(st, Vector3(0.0, -0.18, 0.0), Vector3(3.45, 0.85, 0.74), STONE_CAP)
	# Aviation-blue rounded-end monolith (flat center + vertical half-cylinders at both ends)
	SHAPES.box(st, Vector3(0.0, 1.16, 0.0), Vector3(2.85, 1.82, 0.46), GMU_BLUE)
	_cylinder(st, Vector3(-1.42, 0.25, 0.0), 0.23, 0.23, 1.82, GMU_BLUE_TRIM, 12)
	_cylinder(st, Vector3(1.42, 0.25, 0.0), 0.23, 0.23, 1.82, GMU_BLUE_TRIM, 12)
	# Clean top bevel cap & ground uplight bar
	SHAPES.box(st, Vector3(0.0, 2.09, 0.0), Vector3(2.90, 0.06, 0.50), GMU_BLUE_TRIM)
	SHAPES.box(st, Vector3(0.0, 0.28, 0.42), Vector3(2.3, 0.07, 0.12), LAMP_WARM)

	# Original low-relief white geometric swept-wing aircraft emblem on both faces
	# (pure procedural geometry — no protected logo or raster)
	for side in [1.0, -1.0]:
		var zf: float = side * 0.25
		var sgn: float = side
		# Swept flight arc + stylized wing + tail fin
		SHAPES.beam(st, Vector3(0.15 * sgn, 0.85, zf), Vector3(1.22 * sgn, 1.56, zf), 0.07, WHITE_ALUM)
		SHAPES.beam(st, Vector3(0.68 * sgn, 1.22, zf), Vector3(0.32 * sgn, 1.48, zf), 0.06, WHITE_ALUM)
		SHAPES.beam(st, Vector3(0.68 * sgn, 1.22, zf), Vector3(1.06 * sgn, 1.06, zf), 0.06, WHITE_ALUM)
		SHAPES.beam(st, Vector3(0.38 * sgn, 1.00, zf), Vector3(0.30 * sgn, 1.20, zf), 0.05, WHITE_ALUM)

	SHAPES.emit(sign_node, st, "GMU_MonumentSign", mat, 420.0)
	_add_box_col(body, pose, Vector3(0.0, 1.1, 0.0), Vector3(3.4, 2.2, 0.7))

	# West-facing (approaching Tower Dr) and East-facing (departing) typography
	_label(sign_node, "Greenville\nDowntown\nAirport", Vector3(-0.62, 1.28, 0.255), 0.0, 1.38,
		FONTS.bold(), WHITE_ALUM, GMU_BLUE, 220.0, "GMU_SignNameWest")
	_label(sign_node, "100", Vector3(0.76, 0.62, 0.255), 0.0, 0.56,
		FONTS.bold(), WHITE_ALUM, GMU_BLUE, 180.0, "GMU_SignNumWest")
	_label(sign_node, "GREENVILLE DOWNTOWN AIRPORT", Vector3(0.0, 1.38, -0.255), PI, 2.4,
		FONTS.caps(), WHITE_ALUM, GMU_BLUE, 180.0, "GMU_SignBack")

	# Triad of tapered silver aluminum flagpoles + circular paved island bed
	var isl_pave := SurfaceTool.new()
	isl_pave.begin(Mesh.PRIMITIVE_TRIANGLES)
	_draped_disk(isl_pave, w, GMU_ISLAND, 6.2, 0.08, PAVER_BAND, 24)
	_draped_ring(isl_pave, w, GMU_ISLAND, 5.4, 6.2, 0.10, PAVER_WARM, 24)
	var isl_mi: MeshInstance3D = SHAPES.emit(root, isl_pave, "GMU_IslandPlaza", mat, 340.0)
	isl_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var poles := SurfaceTool.new()
	poles.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Center (tallest, US-striped banner), South (indigo palmetto-blue banner), North (civic cream/navy)
	var pole_specs := [
		[GMU_ISLAND + Vector2(0.0, 0.0), 11.4, "us"],
		[GMU_ISLAND + Vector2(2.2, 4.2), 9.7, "sc"],
		[GMU_ISLAND + Vector2(2.2, -4.2), 9.7, "city"],
	]
	for spec in pole_specs:
		var pt: Vector2 = spec[0]
		var h: float = spec[1]
		var style: String = spec[2]
		var py: float = w.ground_y(pt)
		# Stone pedestal base + tapered aluminum shaft + gold finial
		_cylinder(poles, Vector3(pt.x, py - 0.3, pt.y), 0.34, 0.28, 0.65, STONE_CAP, 10)
		_cylinder(poles, Vector3(pt.x, py + 0.35, pt.y), 0.11, 0.055, h, SILVER_ALUM, 8)
		SHAPES.box(poles, Vector3(pt.x, py + 0.45 + h, pt.y), Vector3(0.24, 0.24, 0.24), GOLD)
		_add_round_col(body, Vector3(pt.x, py, pt.y), 0.35, 2.5)
		# Gently rippling pure-geometry banner flying NNE (~55 deg to Tower Dr sightline)
		var f_top := py + h + 0.15
		var f_h := 1.55 if style == "us" else 1.32
		var f_w := 2.65 if style == "us" else 2.20
		var fly := Vector2(0.56, -0.83)
		var perp := Vector2(0.83, 0.56)
		var segs := 6
		for s in segs:
			var t0 := float(s) / segs
			var t1 := float(s + 1) / segs
			var p0 := pt + fly * (0.10 + t0 * f_w) + perp * (sin(t0 * 4.4) * 0.22)
			var p1 := pt + fly * (0.10 + t1 * f_w) + perp * (sin(t1 * 4.4) * 0.22)
			var x0 := p0.x; var z0 := p0.y
			var x1 := p1.x; var z1 := p1.y
			if style == "us":
				# 5 clean horizontal color bands + navy canton on hoist
				for band in 5:
					var b0 := f_top - f_h * float(band + 1) / 5.0
					var b1 := f_top - f_h * float(band) / 5.0
					var col := GMU_BLUE if (band < 2 and s < 2) else (PLANE_CRIMSON if band % 2 == 0 else WHITE_ALUM)
					SHAPES.quad(poles, Vector3(x0, b0, z0), Vector3(x1, b0, z1),
						Vector3(x1, b1, z1), Vector3(x0, b1, z0), col)
			elif style == "sc":
				var col := GMU_BLUE
				SHAPES.quad(poles, Vector3(x0, f_top - f_h, z0), Vector3(x1, f_top - f_h, z1),
					Vector3(x1, f_top, z1), Vector3(x0, f_top, z0), col)
				if s == 2 or s == 3:
					SHAPES.quad(poles, Vector3(x0 + perp.x * 0.02, f_top - f_h * 0.72, z0 + perp.y * 0.02),
						Vector3(x1 + perp.x * 0.02, f_top - f_h * 0.72, z1 + perp.y * 0.02),
						Vector3(x1 + perp.x * 0.02, f_top - f_h * 0.28, z1 + perp.y * 0.02),
						Vector3(x0 + perp.x * 0.02, f_top - f_h * 0.28, z0 + perp.y * 0.02), WHITE_ALUM)
			else:
				var col := WHITE_ALUM if (s % 2 == 1) else GMU_BLUE_TRIM
				SHAPES.quad(poles, Vector3(x0, f_top - f_h, z0), Vector3(x1, f_top - f_h, z1),
					Vector3(x1, f_top, z1), Vector3(x0, f_top, z0), col)

	# Low architectural stone-curbed planter beds flanking the monument sign (gmu_img0822.jpg)
	for sh in [
		[GMU_SIGN + Vector2(0.0, -3.55), 1.55],
		[GMU_SIGN + Vector2(0.0, 3.55), 1.55],
		[GMU_ISLAND + Vector2(4.8, -4.4), 1.45],
		[GMU_ISLAND + Vector2(4.8, 4.4), 1.45],
	]:
		var sp: Vector2 = sh[0]
		var sr: float = sh[1]
		var sy0: float = w.ground_y(sp)
		_disk(poles, Vector3(sp.x, sy0, sp.y), sr, -0.25, 0.34, Color("5a4d3f"), STONE, 16)
		_disk(poles, Vector3(sp.x, sy0, sp.y), sr + 0.08, 0.30, 0.39, STONE_CAP, STONE_CAP, 16)
		_disk(poles, Vector3(sp.x, sy0 + 0.36, sp.y), sr * 0.78, 0.0, 0.22, LAWN_HEDGE, LAWN_HEDGE.darkened(0.10), 16)
		_disk(poles, Vector3(sp.x, sy0 + 0.56, sp.y), sr * 0.52, 0.0, 0.16, LAWN_HEDGE.lightened(0.08), LAWN_HEDGE, 16)

	SHAPES.emit(root, poles, "GMU_FlagpolesAndBeds", mat, 520.0)

# ==============================================================================
# FEATURE 3B: 101 & 103 TOWER DRIVE HANGARS + CLASSIC VINTAGE TAILDRAGGER
# ==============================================================================
static func _build_north_ramp(w, root: Node3D, mat: Material, body: StaticBody3D):
	# 1) 101 Tower Drive Aviation Operations Hangar (GIS OID 1112127)
	var h101 := Node3D.new()
	h101.name = "GMU_Hangar101"
	var y101: float = w.ground_y(H101_ORIGIN)
	var p101 := Transform3D(Basis(Vector3.UP, H101_YAW), Vector3(H101_ORIGIN.x, y101, H101_ORIGIN.y))
	h101.transform = p101
	root.add_child(h101)

	var st1 := SurfaceTool.new()
	st1.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sk := -2.5
	var w1 := 10.0
	var d1 := 8.0
	var h1 := 6.4
	_wall(st1, Vector2(-w1, d1), Vector2(w1, d1), sk, h1, HANGAR_WALL)
	_wall(st1, Vector2(w1, -d1), Vector2(-w1, -d1), sk, h1, HANGAR_WALL)
	_wall(st1, Vector2(-w1, -d1), Vector2(-w1, d1), sk, h1, HANGAR_WALL)
	_wall(st1, Vector2(w1, d1), Vector2(w1, -d1), sk, h1, HANGAR_WALL)
	_roof(st1, -w1, w1, -d1, d1, h1, ROOF_LIGHT)
	# Aviation-navy top fascia band & cantilevered west awning facing Tower Drive loop
	SHAPES.box(st1, Vector3(0.0, h1 - 0.45, 0.0), Vector3(w1 * 2.0 + 0.35, 0.95, d1 * 2.0 + 0.35), GMU_BLUE)
	SHAPES.box(st1, Vector3(-w1 - 1.4, 3.35, 0.0), Vector3(2.8, 0.28, 10.4), WHITE_ALUM)
	for zp in [-4.6, 0.0, 4.6]:
		SHAPES.box(st1, Vector3(-w1 - 2.4, 1.6, zp), Vector3(0.24, 3.4, 0.24), GMU_BLUE)
	# West-facing lobby glazing (visible from Tower Drive loop) + East sliding hangar door
	_curtain_wall(st1, Vector2(-w1 - 0.06, -4.8), Vector2(-w1 - 0.06, 4.8), 0.35, 3.15, 5, 2, false)
	_curtain_wall(st1, Vector2(-7.5, d1 + 0.06), Vector2(6.0, d1 + 0.06), 3.6, 5.2, 5, 1, false)
	SHAPES.box(st1, Vector3(w1 + 0.10, 2.55, 0.0), Vector3(0.22, 5.1, 11.8), HANGAR_DOOR)
	for rib in [-4.0, -1.3, 1.3, 4.0]:
		SHAPES.box(st1, Vector3(w1 + 0.24, 2.55, rib), Vector3(0.08, 5.05, 0.14), SILVER_ALUM)
	_doors(st1, Vector3(-w1 - 0.06, 0.12, 0.0), -PI * 0.5)
	SHAPES.emit(h101, st1, "Hangar101_Mesh", mat, 820.0)
	_add_box_col(body, p101, Vector3(0.0, h1 * 0.5, 0.0), Vector3(w1 * 2.0, h1, d1 * 2.0))
	_label(h101, "101 TOWER DR", Vector3(-w1 - 0.22, h1 - 0.45, 2.2), -PI * 0.5, 5.6,
		FONTS.bold(), WHITE_ALUM, GMU_BLUE, 260.0, "Hangar101_Sign")

	# 2) 103 Tower Drive Vintage Bowstring-Truss Hangar (GIS OID 1103783)
	var h103 := Node3D.new()
	h103.name = "GMU_Hangar103"
	var y103: float = w.ground_y(H103_ORIGIN)
	var p103 := Transform3D(Basis(Vector3.UP, H103_YAW), Vector3(H103_ORIGIN.x, y103, H103_ORIGIN.y))
	h103.transform = p103
	root.add_child(h103)

	var st3 := SurfaceTool.new()
	st3.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w3 := 10.6
	var d3 := 7.2
	var eave := 5.2
	var arch_h := 2.45
	_wall(st3, Vector2(-w3, d3), Vector2(w3, d3), sk, eave, HANGAR_WALL)
	_wall(st3, Vector2(w3, -d3), Vector2(-w3, -d3), sk, eave, HANGAR_WALL)
	_wall(st3, Vector2(-w3, -d3), Vector2(-w3, d3), sk, eave, HANGAR_WALL)
	_wall(st3, Vector2(w3, d3), Vector2(w3, -d3), sk, eave, HANGAR_WALL)
	# Curved bowstring-truss barrel roof spanning across Z (-d3..+d3) along X (-w3..+w3)
	var arch_segs := 10
	for k in arch_segs:
		var t0 := float(k) / arch_segs
		var t1 := float(k + 1) / arch_segs
		var z0 := lerpf(-d3 - 0.35, d3 + 0.35, t0)
		var z1 := lerpf(-d3 - 0.35, d3 + 0.35, t1)
		var y0 := eave + sin(t0 * PI) * arch_h
		var y1 := eave + sin(t1 * PI) * arch_h
		var col := HANGAR_METAL if k % 2 == 0 else HANGAR_METAL.darkened(0.05)
		SHAPES.quad(st3, Vector3(-w3 - 0.3, y0, z0), Vector3(w3 + 0.3, y0, z0),
			Vector3(w3 + 0.3, y1, z1), Vector3(-w3 - 0.3, y1, z1), col)
		# End-gable arched tympanums
		for sx in [-w3, w3]:
			var sgn := 1.0 if sx > 0.0 else -1.0
			SHAPES.quad(st3, Vector3(sx, eave, z0), Vector3(sx, eave, z1),
				Vector3(sx, y1, z1), Vector3(sx, y0, z0), GMU_BLUE if (k >= 2 and k <= 7) else HANGAR_WALL)
			# Subtle curved gable trim arch
			SHAPES.beam(st3, Vector3(sx + sgn * 0.08, y0, z0), Vector3(sx + sgn * 0.08, y1, z1), 0.16, DARK_BRONZE)
	# Wide bi-fold dark steel hangar doors on NE (+X) and SW (-X) ends + side clerestory glass
	SHAPES.box(st3, Vector3(w3 + 0.10, 2.3, 0.0), Vector3(0.22, 4.6, 11.4), HANGAR_DOOR)
	SHAPES.box(st3, Vector3(-w3 - 0.10, 2.3, 0.0), Vector3(0.22, 4.6, 11.4), HANGAR_DOOR)
	for rib in [-3.8, 0.0, 3.8]:
		SHAPES.box(st3, Vector3(-w3 - 0.22, 2.3, rib), Vector3(0.08, 4.55, 0.14), SILVER_ALUM)
	_curtain_wall(st3, Vector2(-8.0, d3 + 0.06), Vector2(8.0, d3 + 0.06), 3.3, 4.65, 6, 1, false)
	SHAPES.emit(h103, st3, "Hangar103_Mesh", mat, 820.0)
	_add_box_col(body, p103, Vector3(0.0, (eave + arch_h * 0.5) * 0.5, 0.0), Vector3(w3 * 2.0, eave + arch_h, d3 * 2.0))
	_label(h103, "HANGAR 103", Vector3(-w3 - 0.18, eave + 1.25, 0.0), -PI * 0.5, 5.4,
		FONTS.heading(), WHITE_ALUM, GMU_BLUE, 260.0, "Hangar103_Sign")

	# 3) Classic Vintage High-Wing Taildragger Aircraft parked on North Ramp pad beside 101/103
	# Ramp paint: the display circle, its lead-in line and the visitor bays.
	var pad_st := SurfaceTool.new()
	pad_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint: float = w.PARKING_LIFT + 0.03
	_carpet(pad_st, w, _oval(PLANE_ORIGIN, 2.3, 2.3, 16), paint - 0.01, PAVER_BAND)
	var ring := _oval(PLANE_ORIGIN, 6.4, 6.4, 24)
	ring.append(ring[0])
	_band(pad_st, w, ring, 0.3, paint, GOLD)
	_band(pad_st, w, PackedVector2Array([PLANE_ORIGIN + Vector2(5.2, 3.7), Vector2(4536.0, -592.0), Vector2(4540.0, -590.4), Vector2(4560.8, -591.3)]), 0.22, paint, GOLD)
	for row in GMU_BAYS:
		var nose := Vector2.from_angle(row[2]) * 2.6
		for i in row[3] + 1:
			var p: Vector2 = row[0] + row[1] * (i - 0.5)
			_band(pad_st, w, PackedVector2Array([p - nose, p + nose]), 0.13, paint, CHALK)
	var pad_mi: MeshInstance3D = SHAPES.emit(root, pad_st, "GMU_RampMarkings", mat, 300.0)
	pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var plane := Node3D.new()
	plane.name = "GMU_VintageTaildragger"
	var yp: float = w.ground_y(PLANE_ORIGIN)
	var pp := Transform3D(Basis(Vector3.UP, PLANE_YAW), Vector3(PLANE_ORIGIN.x, yp, PLANE_ORIGIN.y))
	plane.transform = pp
	root.add_child(plane)

	var pl := SurfaceTool.new()
	pl.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Taildragger attitude: nose slightly pitched up (+0.11 rad around X)
	# Fuselage sections along local Z (+Z nose, -Z tail)
	var fuse_x := [0.46, 0.62, 0.60, 0.38, 0.14]
	var fuse_y := [0.48, 0.70, 0.68, 0.44, 0.22]
	var fuse_z := [2.45, 1.45, -0.25, -2.55, -4.65]
	var fuse_cy := [1.62, 1.56, 1.38, 1.15, 0.92]
	for s in 4:
		var fz0: float = fuse_z[s]; var fz1: float = fuse_z[s + 1]
		var fw0: float = fuse_x[s]; var fw1: float = fuse_x[s + 1]
		var fh0: float = fuse_y[s]; var fh1: float = fuse_y[s + 1]
		var cy0: float = fuse_cy[s]; var cy1: float = fuse_cy[s + 1]
		var col := PLANE_CRIMSON if s == 0 else PLANE_CREAM
		# Top, bottom, left, right fuselage skin
		SHAPES.quad(pl, Vector3(-fw0, cy0 + fh0, fz0), Vector3(fw0, cy0 + fh0, fz0),
			Vector3(fw1, cy1 + fh1, fz1), Vector3(-fw1, cy1 + fh1, fz1), col)
		SHAPES.quad(pl, Vector3(fw0, cy0 - fh0, fz0), Vector3(-fw0, cy0 - fh0, fz0),
			Vector3(-fw1, cy1 - fh1, fz1), Vector3(fw1, cy1 - fh1, fz1), col.darkened(0.08))
		for side: float in [-1.0, 1.0]:
			var sx0: float = side * fw0; var sx1: float = side * fw1
			SHAPES.quad(pl, Vector3(sx0, cy0 - fh0, fz0), Vector3(sx0, cy0 + fh0, fz0),
				Vector3(sx1, cy1 + fh1, fz1), Vector3(sx1, cy1 - fh1, fz1), col)
			# Classic crimson cheatline stripe along the cream fuselage
			if s >= 1:
				SHAPES.quad(pl, Vector3(sx0 * 1.02, cy0 - 0.10, fz0), Vector3(sx0 * 1.02, cy0 + 0.10, fz0),
					Vector3(sx1 * 1.02, cy1 + 0.06, fz1), Vector3(sx1 * 1.02, cy1 - 0.06, fz1), PLANE_CRIMSON)
	# Radial engine cowling front cap + spinner + 2-blade classic propeller
	SHAPES.box(pl, Vector3(0.0, 1.62, 2.58), Vector3(0.84, 0.84, 0.28), PLANE_DARK)
	SHAPES.box(pl, Vector3(0.0, 1.62, 2.82), Vector3(0.30, 0.30, 0.34), SILVER_ALUM)
	SHAPES.beam(pl, Vector3(-0.98, 1.88, 2.84), Vector3(0.98, 1.36, 2.84), 0.11, PLANE_DARK)
	SHAPES.beam(pl, Vector3(-0.98, 1.88, 2.84), Vector3(-0.78, 1.83, 2.84), 0.12, GOLD)
	SHAPES.beam(pl, Vector3(0.98, 1.36, 2.84), Vector3(0.78, 1.41, 2.84), 0.12, GOLD)
	# Greenhouse cabin glazing
	SHAPES.box(pl, Vector3(0.0, 1.98, 0.85), Vector3(1.16, 0.56, 1.35), GLASS)
	SHAPES.box(pl, Vector3(0.0, 2.26, 0.72), Vector3(1.22, 0.08, 1.45), PLANE_CREAM)
	# Strut-braced high wings (10.8 m wingspan) with crimson wingtip bands
	SHAPES.box(pl, Vector3(0.0, 2.34, 0.65), Vector3(10.8, 0.18, 1.62), PLANE_CREAM)
	for sx in [-4.85, 4.85]:
		SHAPES.box(pl, Vector3(sx, 2.35, 0.65), Vector3(1.15, 0.20, 1.66), PLANE_CRIMSON)
	for side in [-1.0, 1.0]:
		SHAPES.beam(pl, Vector3(side * 0.55, 0.92, 0.82), Vector3(side * 3.1, 2.26, 0.82), 0.07, SILVER_ALUM)
		SHAPES.beam(pl, Vector3(side * 0.55, 0.92, 0.38), Vector3(side * 3.1, 2.26, 0.38), 0.06, SILVER_ALUM)
	# Tailplane (horizontal stabilizer + classic rounded vertical fin & rudder)
	SHAPES.box(pl, Vector3(0.0, 1.06, -4.25), Vector3(3.35, 0.10, 0.88), PLANE_CREAM)
	SHAPES.box(pl, Vector3(0.0, 1.78, -4.18), Vector3(0.12, 1.55, 1.08), PLANE_CRIMSON)
	SHAPES.box(pl, Vector3(0.0, 2.22, -4.55), Vector3(0.14, 0.65, 0.32), PLANE_CREAM)
	# Taildragger main landing gear struts, wheel pants & tailwheel
	for side in [-1.0, 1.0]:
		SHAPES.beam(pl, Vector3(side * 0.48, 0.95, 1.38), Vector3(side * 1.18, 0.34, 1.48), 0.08, PLANE_DARK)
		SHAPES.box(pl, Vector3(side * 1.22, 0.34, 1.48), Vector3(0.32, 0.52, 0.96), PLANE_CRIMSON)
		SHAPES.box(pl, Vector3(side * 1.22, 0.14, 1.48), Vector3(0.24, 0.28, 0.46), PLANE_DARK)
	SHAPES.beam(pl, Vector3(0.0, 0.72, -4.45), Vector3(0.0, 0.18, -4.60), 0.06, PLANE_DARK)
	SHAPES.box(pl, Vector3(0.0, 0.16, -4.62), Vector3(0.14, 0.26, 0.26), PLANE_DARK)

	SHAPES.emit(plane, pl, "VintageTaildragger_Mesh", mat, 420.0)
	_add_box_col(body, pp, Vector3(0.0, 1.25, -0.6), Vector3(10.8, 2.5, 7.6))

# ==============================================================================
# ENTRY POINT (compatible with world_builder._authored_detail cache)
# ==============================================================================
static func build(w):
	var root := Node3D.new()
	root.name = "ExpoDrive"
	w.add_child(root)

	var mat := ShaderMaterial.new()
	mat.shader = SHADER

	var body := StaticBody3D.new()
	body.name = "ExpoDrive_Collision"
	root.add_child(body)

	_build_convention_center(w, root, mat, body)
	_build_tower_gateway(w, root, mat, body)
	_build_gmu_island(w, root, mat, body)
	_build_north_ramp(w, root, mat, body)
