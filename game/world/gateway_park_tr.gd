extends RefCounted
## Gateway Park (115 Henderson Dr / Center St, Travelers Rest, SC — park[0]).
## Travelers Rest's beloved bike-themed northern gateway community park right off
## the Prisma Health Swamp Rabbit Trail behind Sunrift Adventures, featuring:
##   1. Travelers Rest Bike Pump Track & Skills Loop (NW/west side of park[0],
##      straddling OSM ways 122845323 & 122845325): terrain-hugging sculpted
##      terracotta-clay elongated oval pump track with undulating pump rollers,
##      26-deg banked turnaround berms, inner figure-8 tabletop jump line, raised
##      wooden starter-hill deck with timber rail & smooth launch ramp, curved
##      wooden slat skills skinny boardwalk, and rustic "TR PUMP TRACK" timber-
##      and-stone trailhead gateway sign with cyclist bike rack.
##   2. Gateway Park Baseball Diamond & Central Brick/Timber Concession &
##      Restroom Pavilion (center of park, OSM way 38168952): terrain-conforming
##      warm Piedmont red-clay infield diamond with emerald grass cutout, raised
##      pitcher's mound, crisp white bases & home plate, outfield warning track &
##      yellow-capped perimeter fence, angled dark-mesh backstop with overhead
##      hood, twin covered team dugouts, 4 athletic floodlight poles, spectator
##      bleacher, and the central brick/stone/timber Concession & Restroom
##      Pavilion beside the 3rd-base line.
##   3. Twin Blue-and-Green Hard Tennis Courts (NE of athletic field, OSM ways
##      1494474544 & 1494474545): level terraced forest-green surround with deep
##      stone retaining plinth & walkable SW approach ramp, twin US-Open-blue
##      regulation courts with white tennis & pickleball lines, nets, dark
##      perimeter fence framework with open SW gate, benches & court lights.
##   4. Outdoor Basketball Court (south-center, OSM way 50093745 / 2024 ortho):
##      level forest-green & slate-navy full court with crisp white boundary,
##      half-court, key & 3-point arcs, and twin black-steel gooseneck backboard
##      stanchions with orange rims & nets.
##   5. Covered Timber Picnic Shelter (beside SW corner of basketball court),
##      Shaded Yellow-and-Green Playground (OSM node 11793996697), Multipurpose
##      Field Goals & Sideline Bleachers, and Stacked-Stone & Heavy-Timber
##      "GATEWAY PARK • TRAVELERS REST" Welcome Monument Sign at the Center St
##      south entrance.
##
## Primary sources:
## - Greenville County GIS 2024 Orthophoto (ORTHO2024MDS):
##     https://www.gcgis.org/arcgisim/rest/services/Imagery/ORTHO2024MDS/ImageServer/exportImage?bbox=-9177709.362543847%2C4159519.3285852293%2C-9177209.787386157%2C4160021.5803744975&bboxSR=3857&imageSR=3857&size=1280,1280&format=jpg&f=image
## - City of Travelers Rest (travelersrestsc.com/gateway-park), SC Trails
##   (sctrails.net/trails/trail/gateway-park), Upstate SORBA & OpenStreetMap
##   ways 37299443, 38168952, 38168953, 50093745, 122845323, 122845325,
##   220727011, 1494474544, 1494474545 & node 11793996697.
##
## One joined indexed opaque SurfaceTool mesh (<= 3,600 tris) using
## court_square.gdshader plus distance-culled Label3D civic signage and solid
## walkable/rideable BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-3780.7, -13783.2) # Gateway Park center (places.json / park[0])

const ARCH_RANGE := 850.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 165.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Right-handed orthonormal 2D frames (det = ax.x * az.y - ax.y * az.x = +1.0)
# 1. Travelers Rest Bike Pump Track & Skills Loop (NW/west park[0], OSM ways 122845323/122845325)
const PUMP_POS := Vector2(-3881.0, -13868.0)
const PUMP_X := Vector2(0.92718, -0.37461)     # ENE along elongated pump track oval
const PUMP_Z := Vector2(0.37461, 0.92718)      # SSE across oval width (-Z faces Henderson Dr)

# 2A. Gateway Park Baseball Diamond (OSM way 38168952): +X = 3rd-base line, +Z = 1st-base line
const BB_HOME := Vector2(-3791.5, -13797.5)
const BB_X := Vector2(-0.56500, 0.82509)       # SSW along 3rd-base foul line
const BB_Z := Vector2(-0.82509, -0.56500)      # WNW along 1st-base foul line

# 2B. Central Brick & Timber Concession & Restroom Pavilion (2024 ortho beside 3rd-base side)
const CONC_POS := Vector2(-3790.5, -13778.5)
const CONC_X := Vector2(0.82509, 0.56500)      # ESE across 6.4 m pavilion width
const CONC_Z := Vector2(-0.56500, 0.82509)     # SSW along 10.6 m pavilion length

# 3. Twin Blue-and-Green Hard Tennis Courts (OSM ways 1494474544 & 1494474545)
const TENNIS_POS := Vector2(-3690.2, -13814.6)
const TENNIS_X := Vector2(0.98390, 0.17872)    # ENE across both courts (31.6 m)
const TENNIS_Z := Vector2(-0.17872, 0.98390)   # SSE along court length (35.0 m)

# 4. Outdoor Basketball Court (2024 ortho south-center)
const BBALL_POS := Vector2(-3790.8, -13670.0)
const BBALL_X := Vector2(0.79124, 0.61150)     # ESE along 27.8 m full court length
const BBALL_Z := Vector2(-0.61150, 0.79124)    # SSW across 15.3 m full court width

# 5A. Covered Timber & Stacked-Stone Picnic Shelter (beside SW edge of basketball court)
const SHELTER_POS := Vector2(-3806.0, -13660.0)
const SHELTER_X := Vector2(0.79124, 0.61150)
const SHELTER_Z := Vector2(-0.61150, 0.79124)

# 5B. Shaded Yellow-and-Green Playground (OSM node 11793996697 & 2024 ortho yellow slide)
const PLAY_POS := Vector2(-3769.0, -13834.0)
const PLAY_X := Vector2(0.92050, -0.39073)
const PLAY_Z := Vector2(0.39073, 0.92050)

# 5C. "GATEWAY PARK • TRAVELERS REST" Welcome Monument Sign (Center St south entrance)
const MON_POS := Vector2(-3754.0, -13647.5)
const MON_X := Vector2(0.89443, -0.44721)      # ENE parallel to Center Street
const MON_Z := Vector2(0.44721, 0.89443)       # +Z faces SSE toward Center Street

# 5D. Multipurpose Football/Soccer Field Goals & Sideline Bleachers (2024 ortho)
const FIELD_X := Vector2(0.78500, 0.61950)     # ESE across field width
const FIELD_Z := Vector2(-0.61950, 0.78500)    # SSW along field length
const GOAL_N_POS := Vector2(-3707.5, -13775.0)
const GOAL_S_POS := Vector2(-3771.0, -13697.5)
const BLEACH_POS := Vector2(-3719.0, -13726.0)

# Defensive guard for any future OSM building footprints placed inside park[0]
const REPLACED_CENTERS := [
	Vector2(-3790.5, -13778.5), # Concession & Restroom Pavilion
	Vector2(-3806.0, -13660.0), # South Timber Picnic Shelter
]

# Stylized Travelers Rest / Gateway Park palette (sRGB; court_square.gdshader squares to linear)
const CLAY_TRACK := Color("c66c42")      # Sculpted terracotta-clay bike pump track tread
const CLAY_BERM := Color("ad5632")       # Sun-baked Piedmont red-clay banked berm face
const CLAY_DARK := Color("87452a")       # Compacted red-earth embankment skirt
const INFIELD_CLAY := Color("cf8a56")    # Warm groomed baseball infield clay diamond
const INFIELD_MOUND := Color("be7542")   # Raised pitcher's mound & warning track clay
const TURF_BRIGHT := Color("569346")     # Lush sunlit athletic grass diamond & stripes
const TURF_DEEP := Color("49823c")       # Alternating mowed outfield grass stripe
const SAND_WARM := Color("dcc398")       # Shaded playground sand surfacing

const BRICK_RED := Color("a24a38")       # Piedmont red-brick concession & restroom wainscot
const STONE_WARM := Color("ad9b82")      # Stacked mountain-foothill fieldstone piers & monument
const STONE_DARK := Color("847561")      # Retaining plinth & shaded stonework
const CONCRETE := Color("d5d1c7")        # Walkable slabs, ramps & patio aprons
const CONCRETE_CAP := Color("e4dfd4")    # Cast-stone pier caps & monument coping

const ROOF_GREEN := Color("2b523e")      # Signature Travelers Rest forest-green standing-seam metal
const ROOF_RIB := Color("1f3d2e")        # Standing-seam ridge cap & fascia trim
const SIDING_TAN := Color("c2a684")      # Warm horizontal upper pavilion siding
const CEDAR := Color("b97f4a")           # Heavy cedar timber posts, starter deck, benches, tables
const CEDAR_DARK := Color("85542d")      # Shaded timber beams, rails & playground curb
const CEDAR_SOFFIT := Color("cfa270")    # Warm timber eaves underside

const TENNIS_BLUE := Color("366a98")     # Crisp US-Open-blue hard tennis playing surface
const TENNIS_GREEN := Color("346346")    # Deep forest-green tennis court apron surround
const BBALL_GREEN := Color("3a704a")     # Kelly/forest-green outdoor basketball court
const BBALL_NAVY := Color("2c4c68")      # Painted slate-navy keys & center circle
const LINE_WHITE := Color("f3f4f0")      # Crisp court striping, bases, foul lines & backboard
const RIM_ORANGE := Color("e45824")      # Basketball rims & shooter's target square
const FENCE_DARK := Color("27312c")      # Dark forest-charcoal fence rails, backstop & nets
const FENCE_CAP := Color("e8bf38")       # Bright golden-yellow outfield home-run safety cap
const STEEL_BLACK := Color("2d3338")     # Light poles, bike hoops, basketball stanchions, grill
const ALUMINUM := Color("bfc6cc")        # Spectator bleacher planks & dugout frames
const GLASS_TINT := Color("8aa4b4")      # Clerestory transom glazing
const LAMP_WARM := Color("ffe196")       # Athletic floodlights, pavilion lanterns & uplights

const PLAY_YELLOW := Color("eab934")     # Exact sunny-yellow playground slide & tower canopy
const PLAY_GREEN := Color("337a47")      # Forest-green playground posts & roof accent
const PLAY_TEAL := Color("2f8896")       # Climbing ramp & play panel accent
const PLAY_CORAL := Color("d4513a")      # Swing seats & play guard accent

const SIGN_GREEN := Color("244a38")      # Classic Travelers Rest park signboard forest green
const SIGN_CREAM := Color("f4efe3")      # Crisp cream signboard lettering & trim
const SIGN_GOLD := Color("f2cf6c")       # Warm golden title accent
const TEXT_DARK := Color("17231c")       # High-contrast label outline

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _gy(src, p: Vector2) -> float:
	if src.has_method("ground_y"):
		return src.ground_y(p, false, false)
	return src.height(p.x, p.y)


static func _frame_basis(ax: Vector2, az: Vector2) -> Basis:
	return Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y))


static func _sub_xf(pos: Vector3, ax: Vector2, az: Vector2) -> Transform3D:
	return Transform3D(_frame_basis(ax, az), pos)


static func _loc(p: Vector2, y: float, y_ref: float) -> Vector3:
	return Vector3(p.x - ORIGIN.x, y - y_ref, p.y - ORIGIN.y)


static func _rect_ring(center: Vector2, ax: Vector2, az: Vector2, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + ax * x0 + az * z0,
		center + ax * x1 + az * z0,
		center + ax * x1 + az * z1,
		center + ax * x0 + az * z1,
	])


static func _oct_ring(center: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 8:
		var a := float(i) * TAU / 8.0
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius))
	return pts


## Defensive guard replacing any generic OSM building footprint at our authored structures.
static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 64.0:
			return true
	return false


## Tight tree-clearing rings added to world_builder lm_keep: clears procedural
## park trees cleanly off the Pump Track & Skills Loop, Baseball Diamond &
## Concession Pavilion, Shaded Playground, Twin Blue Tennis Courts, Outdoor
## Basketball Court & Picnic Shelter, Multipurpose Field, and Welcome Monument
## while keeping the scenic perimeter woods of Travelers Rest intact.
static func clearings() -> Array[PackedVector2Array]:
	var diamond := PackedVector2Array([
		BB_HOME - BB_X * 8.0 - BB_Z * 8.0,
		BB_HOME + BB_X * 62.0 - BB_Z * 6.0,
		BB_HOME + BB_X * 52.0 + BB_Z * 32.0,
		BB_HOME + BB_X * 32.0 + BB_Z * 52.0,
		BB_HOME - BB_X * 6.0 + BB_Z * 62.0,
	])
	return [
		_rect_ring(PUMP_POS, PUMP_X, PUMP_Z, -23.0, 22.0, -16.5, 16.5),   # Pump Track, starter hill, skinny & sign
		diamond,                                                           # Baseball infield, outfield & dugouts
		_rect_ring(CONC_POS, CONC_X, CONC_Z, -6.5, 6.5, -9.0, 8.0),       # Concession & Restroom Pavilion + bleacher
		_oct_ring(PLAY_POS, 8.6),                                          # Shaded Playground pad
		_rect_ring(TENNIS_POS, TENNIS_X, TENNIS_Z, -18.0, 18.0, -19.5, 24.5), # Twin Tennis Courts & SW ramp
		_rect_ring(BBALL_POS, BBALL_X, BBALL_Z, -16.0, 16.0, -10.0, 10.0),    # Outdoor Basketball Court
		_rect_ring(SHELTER_POS, SHELTER_X, SHELTER_Z, -6.2, 6.2, -5.0, 5.0),  # Covered Timber Picnic Shelter
		_rect_ring(MON_POS, MON_X, MON_Z, -5.5, 5.5, -3.0, 3.0),              # South Center St Welcome Monument
		_rect_ring(BLEACH_POS, FIELD_X, FIELD_Z, -4.5, 4.5, -10.0, 10.0),     # Sideline bleachers
	]


## Singular alias matching single-polygon landmark modules.
static func clearing() -> Array[PackedVector2Array]:
	return clearings()


# ==============================================================================
# LEVEL PLATFORM HEIGHT HELPERS (guarantee zero floating & zero terrain poke!)
# ==============================================================================

static func _rect_max_min_y(src, center: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> Vector2:
	var hi := _gy(src, center)
	var lo := hi
	for sx: float in [-hx, 0.0, hx]:
		for sz: float in [-hz, 0.0, hz]:
			var h := _gy(src, center + ax * sx + az * sz)
			hi = maxf(hi, h)
			lo = minf(lo, h)
	return Vector2(hi, lo)


static func _tennis_deck_y(src) -> float:
	return _rect_max_min_y(src, TENNIS_POS, TENNIS_X, TENNIS_Z, 15.8, 17.5).x + 0.12


static func _bball_deck_y(src) -> float:
	return _rect_max_min_y(src, BBALL_POS, BBALL_X, BBALL_Z, 13.9, 7.65).x + 0.10


static func _conc_deck_y(src) -> float:
	return _rect_max_min_y(src, CONC_POS, CONC_X, CONC_Z, 3.8, 5.8).x + 0.14


static func _shelter_deck_y(src) -> float:
	return _rect_max_min_y(src, SHELTER_POS, SHELTER_X, SHELTER_Z, 4.5, 3.2).x + 0.14


# Pump track parametric center-line & height profile (shared by visuals + colliders!)
static func _pump_sample(t: float) -> Dictionary:
	# Stadium oval: semi-major a=16.0, semi-minor b=7.4 in PUMP local frame
	var ang := t * TAU
	var ca := cos(ang)
	var sa := sin(ang)
	# Superellipse-blended stadium shape for longer pumping straightaways & round berms
	var lx := 16.2 * signf(ca) * pow(absf(ca), 0.78)
	var lz := 7.6 * signf(sa) * pow(absf(sa), 0.88)
	var dt := 0.002
	var a2 := (t + dt) * TAU
	var lx2 := 16.2 * signf(cos(a2)) * pow(absf(cos(a2)), 0.78)
	var lz2 := 7.6 * signf(sin(a2)) * pow(absf(sin(a2)), 0.88)
	var tang := Vector2(lx2 - lx, lz2 - lz).normalized()
	# Outward normal points away from oval center
	var out := Vector2(tang.y, -tang.x)
	if out.dot(Vector2(lx, lz)) < 0.0:
		out = -out
	# Turn factor: 1.0 at hairpin ends (|ca| near 1), 0.0 on pumping straightaways
	var turn := smoothstep(0.55, 0.94, absf(ca))
	# Smooth undulating pump rollers on both long straightaways (3 bumps per straight!)
	var roller := (1.0 - turn) * (0.26 + 0.24 * sin(lx * 1.18))
	# Banked outer berm rise around hairpin turns (+1.12 m outer crest, +0.16 m inner trough)
	var inner_h := 0.14 + roller * 0.85
	var center_h := 0.20 + roller + turn * 0.28
	var outer_h := 0.16 + roller * 0.85 + turn * 1.08
	return {
		"local": Vector2(lx, lz),
		"world": PUMP_POS + PUMP_X * lx + PUMP_Z * lz,
		"tang": tang,
		"out": out,
		"turn": turn,
		"inner_h": inner_h,
		"center_h": center_h,
		"outer_h": outer_h,
	}


# ==============================================================================
# SOLID & WALKABLE / RIDEABLE COLLISION (reserve)
# ==============================================================================

static func _solid(w, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, xf.translated_local(center))


static func _ramp_world(w, p0: Vector3, p1: Vector3, width: float, thick := 0.30, bank_rad := 0.0) -> void:
	var d := p1 - p0
	var horiz := Vector2(d.x, d.z).length()
	var length := d.length() + 0.18
	if length < 0.05:
		return
	var yaw := atan2(d.x, d.z)
	var pitch := atan2(-d.y, horiz)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank_rad)
	var mid := (p0 + p1) * 0.5 - basis.y * (thick * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thick, length)
	w._collide(shape, Transform3D(basis, mid))


static func reserve(w) -> void:
	# --- 1. Travelers Rest Bike Pump Track & Skills Loop (smooth rideable ramps!) ---
	var segs := 24
	for i in segs:
		var s0 := _pump_sample(float(i) / float(segs))
		var s1 := _pump_sample(float(i + 1) / float(segs))
		var w0: Vector2 = s0.world
		var w1: Vector2 = s1.world
		var p0 := Vector3(w0.x, _gy(w, w0) + s0.center_h, w0.y)
		var p1 := Vector3(w1.x, _gy(w, w1) + s1.center_h, w1.y)
		var bank := atan2((s0.outer_h - s0.inner_h + s1.outer_h - s1.inner_h) * 0.5, 2.9)
		# Sign of roll matches outward vector relative to travel tangent
		var t_dir := (p1 - p0).normalized()
		var out_w: Vector2 = PUMP_X * s0.out.x + PUMP_Z * s0.out.y
		var side_right := Vector3(-t_dir.z, 0.0, t_dir.x)
		var sign_b := 1.0 if side_right.dot(Vector3(out_w.x, 0.0, out_w.y)) > 0.0 else -1.0
		_ramp_world(w, p0, p1, 3.0, 0.34, sign_b * bank * 0.85)

	# Inner figure-8 tabletop jump line ramp colliders
	var f8_pts: Array[Vector2] = [
		Vector2(-8.8, -5.2), Vector2(-4.4, -2.6), Vector2(0.0, 0.0),
		Vector2(4.4, 2.6), Vector2(8.8, 5.2),
	]
	var f8_h: Array[float] = [0.16, 0.66, 0.24, 0.66, 0.16]
	for i in f8_pts.size() - 1:
		var wa: Vector2 = PUMP_POS + PUMP_X * f8_pts[i].x + PUMP_Z * f8_pts[i].y
		var wb: Vector2 = PUMP_POS + PUMP_X * f8_pts[i + 1].x + PUMP_Z * f8_pts[i + 1].y
		_ramp_world(w, Vector3(wa.x, _gy(w, wa) + f8_h[i], wa.y), Vector3(wb.x, _gy(w, wb) + f8_h[i + 1], wb.y), 2.3, 0.30)

	# Wooden starter-hill deck, rear steps, timber railing & smooth rideable launch ramp
	var st_world := PUMP_POS + PUMP_X * (-16.8) + PUMP_Z * (-7.4)
	var st_y := _gy(w, st_world)
	var st_xf := _sub_xf(Vector3(st_world.x, st_y, st_world.y), PUMP_X, PUMP_Z)
	_solid(w, st_xf, -2.0, 1.8, 0.95, 1.48, -1.65, 1.65)        # Walkable cedar deck top
	_solid(w, st_xf, -2.05, -1.80, 1.48, 2.48, -1.65, 1.65)    # Rear guardrail
	_solid(w, st_xf, -2.0, 1.8, 1.48, 2.48, -1.72, -1.48)      # North side rail
	_solid(w, st_xf, -2.0, 1.8, 1.48, 2.48, 1.48, 1.72)        # South side rail
	var launch_end := PUMP_POS + PUMP_X * (-9.4) + PUMP_Z * (-7.4)
	_ramp_world(w, st_xf * Vector3(1.75, 1.48, 0.0), Vector3(launch_end.x, _gy(w, launch_end) + 0.22, launch_end.y), 2.75, 0.28)
	var step_end := PUMP_POS + PUMP_X * (-20.4) + PUMP_Z * (-7.4)
	_ramp_world(w, Vector3(step_end.x, _gy(w, step_end), step_end.y), st_xf * Vector3(-1.95, 1.46, 0.0), 1.6, 0.26)

	# Curved wooden slat skills skinny boardwalk (south edge of pump track)
	var sk_local: Array[Vector2] = [
		Vector2(-10.5, 10.6), Vector2(-6.5, 12.2), Vector2(-2.0, 11.4),
		Vector2(2.5, 12.6), Vector2(7.0, 11.8), Vector2(10.8, 10.5),
	]
	var sk_h: Array[float] = [0.08, 0.42, 0.48, 0.46, 0.40, 0.08]
	for i in sk_local.size() - 1:
		var wa: Vector2 = PUMP_POS + PUMP_X * sk_local[i].x + PUMP_Z * sk_local[i].y
		var wb: Vector2 = PUMP_POS + PUMP_X * sk_local[i + 1].x + PUMP_Z * sk_local[i + 1].y
		_ramp_world(w, Vector3(wa.x, _gy(w, wa) + sk_h[i], wa.y), Vector3(wb.x, _gy(w, wb) + sk_h[i + 1], wb.y), 1.25, 0.22)

	# Rustic "TR PUMP TRACK" trailhead sign portal
	var ps_w := PUMP_POS + PUMP_X * 9.5 + PUMP_Z * (-13.2)
	var ps_xf := _sub_xf(Vector3(ps_w.x, _gy(w, ps_w), ps_w.y), PUMP_X, PUMP_Z)
	_solid(w, ps_xf, -2.35, 2.35, -0.6, 3.15, -0.45, 0.45)

	# --- 2. Baseball Backstop, Dugouts, Light Poles & Concession/Restroom Pavilion ---
	var bb_y := _gy(w, BB_HOME)
	var bb_xf := _sub_xf(Vector3(BB_HOME.x, bb_y, BB_HOME.y), BB_X, BB_Z)
	# Angled backstop fence behind home plate
	var bs_xf := bb_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(-3.3, 0.0, -3.3))
	_solid(w, bs_xf, -4.6, 4.6, -0.4, 4.4, -0.35, 0.35)
	# Twin covered team dugouts (1st-base side & 3rd-base side)
	var d1_w := BB_HOME + BB_X * (-5.2) + BB_Z * 11.5
	var d1_xf := _sub_xf(Vector3(d1_w.x, _gy(w, d1_w), d1_w.y), BB_X, BB_Z)
	_solid(w, d1_xf, -1.6, 1.2, -0.6, 2.65, -4.2, 4.2)
	var d3_w := BB_HOME + BB_X * 24.5 + BB_Z * (-4.8)
	var d3_xf := _sub_xf(Vector3(d3_w.x, _gy(w, d3_w), d3_w.y), BB_X, BB_Z)
	_solid(w, d3_xf, -4.2, 4.2, -0.6, 2.65, -1.6, 1.2)
	# 4 baseball light poles
	for lp: Vector2 in [Vector2(-7.8, 30.0), Vector2(26.5, -7.2), Vector2(20.0, 60.5), Vector2(60.5, 20.0)]:
		var pw := BB_HOME + BB_X * lp.x + BB_Z * lp.y
		var py := _gy(w, pw)
		_solid(w, Transform3D(Basis.IDENTITY, Vector3(pw.x, py, pw.y)), -0.25, 0.25, -0.6, 10.5, -0.25, 0.25)

	# Central Brick & Timber Concession & Restroom Pavilion
	var cy := _conc_deck_y(w)
	var cxf := _sub_xf(Vector3(CONC_POS.x, cy, CONC_POS.y), CONC_X, CONC_Z)
	_solid(w, cxf, -3.35, 3.35, -1.5, 4.85, -5.45, 5.45)
	# Baseball spectator bleacher just north of Concession Pavilion
	var bbl_w := CONC_POS + CONC_X * 1.4 + CONC_Z * (-9.6)
	var bbl_xf := _sub_xf(Vector3(bbl_w.x, _gy(w, bbl_w), bbl_w.y), CONC_X, CONC_Z)
	_solid(w, bbl_xf, -1.45, 1.45, -0.5, 1.35, -3.2, 3.2)

	# --- 3. Twin Blue-and-Green Hard Tennis Courts ---
	var ty := _tennis_deck_y(w)
	var txf := _sub_xf(Vector3(TENNIS_POS.x, ty, TENNIS_POS.y), TENNIS_X, TENNIS_Z)
	_solid(w, txf, -15.85, 15.85, -3.8, 0.0, -17.55, 17.55)     # Level walkable tennis slab
	# Perimeter fence colliders (leave open 3.0 m SW gate at x=-11.8..-8.8, z=+17.5!)
	_solid(w, txf, -15.85, 15.85, 0.0, 3.15, -17.65, -17.35)    # North fence
	_solid(w, txf, -15.95, -15.65, 0.0, 3.15, -17.55, 17.55)    # West fence
	_solid(w, txf, 15.65, 15.95, 0.0, 3.15, -17.55, 17.55)      # East fence
	_solid(w, txf, -15.85, -11.95, 0.0, 3.15, 17.35, 17.65)     # South fence west of gate
	_solid(w, txf, -8.65, 15.85, 0.0, 3.15, 17.35, 17.65)       # South fence east of gate
	# Twin tennis nets (walk around ends!)
	for cx: float in [-7.22, 7.22]:
		_solid(w, txf, cx - 5.95, cx + 5.95, 0.0, 1.06, -0.10, 0.10)
	# Walkable concrete approach ramp at open SW gate
	var tg_bot := TENNIS_POS + TENNIS_X * (-10.3) + TENNIS_Z * 23.2
	_ramp_world(w, txf * Vector3(-10.3, 0.0, 17.50), Vector3(tg_bot.x, _gy(w, tg_bot), tg_bot.y), 3.1, 0.28)

	# --- 4. Outdoor Basketball Court ---
	var by := _bball_deck_y(w)
	var bxf := _sub_xf(Vector3(BBALL_POS.x, by, BBALL_POS.y), BBALL_X, BBALL_Z)
	_solid(w, bxf, -13.95, 13.95, -2.2, 0.0, -7.68, 7.68)       # Level walkable court deck
	# Twin basketball stanchion posts & backboards
	for sx: float in [-13.15, 13.15]:
		_solid(w, bxf, sx - 0.22, sx + 0.22, 0.0, 3.65, -0.22, 0.22)
	# Smooth SW entry apron ramp off basketball court toward park drive
	var bb_ramp := BBALL_POS + BBALL_X * (-16.6)
	_ramp_world(w, bxf * Vector3(-13.85, 0.0, 0.0), Vector3(bb_ramp.x, _gy(w, bb_ramp), bb_ramp.y), 3.4, 0.24)

	# --- 5. Covered Timber Picnic Shelter, Playground, Monument & Field Bleachers ---
	var sy := _shelter_deck_y(w)
	var sxf := _sub_xf(Vector3(SHELTER_POS.x, sy, SHELTER_POS.y), SHELTER_X, SHELTER_Z)
	_solid(w, sxf, -4.45, 4.45, -1.5, 0.0, -3.05, 3.05)         # Walkable concrete shelter floor
	_solid(w, sxf, -4.85, 4.85, 2.75, 4.55, -3.45, 3.45)        # Overhead gable roof (walk-through below!)
	for px: float in [-3.95, 0.0, 3.95]:
		for pz: float in [-2.55, 2.55]:
			_solid(w, sxf, px - 0.34, px + 0.34, 0.0, 2.80, pz - 0.34, pz + 0.34)
	for tx: float in [-1.85, 1.85]:
		_solid(w, sxf, tx - 1.05, tx + 1.05, 0.0, 0.78, -0.82, 0.82)

	# Shaded Playground tower & swing set
	var ply := _gy(w, PLAY_POS)
	var plxf := _sub_xf(Vector3(PLAY_POS.x, ply, PLAY_POS.y), PLAY_X, PLAY_Z)
	_solid(w, plxf, -2.2, 2.2, -0.5, 3.7, -1.5, 1.5)
	_solid(w, plxf, 2.2, 5.2, -0.4, 2.6, -4.4, -2.2)

	# South Center Street "GATEWAY PARK • TRAVELERS REST" Welcome Monument Sign
	var my := _gy(w, MON_POS)
	var mxf := _sub_xf(Vector3(MON_POS.x, my, MON_POS.y), MON_X, MON_Z)
	_solid(w, mxf, -3.25, 3.25, -1.0, 3.15, -0.55, 0.55)

	# Multipurpose field sideline bleachers & goal frames
	var bl_y := _gy(w, BLEACH_POS)
	var bl_xf := _sub_xf(Vector3(BLEACH_POS.x, bl_y, BLEACH_POS.y), FIELD_X, FIELD_Z)
	_solid(w, bl_xf, -1.9, 1.9, -0.6, 1.75, -7.8, 7.8)


# ==============================================================================
# VISUAL GEOMETRY BUILD (build)
# ==============================================================================

static func build(w) -> Node3D:
	var y_ref := _gy(w, ORIGIN)
	var root := Node3D.new()
	root.name = "GatewayParkTR"
	root.position = Vector3(ORIGIN.x, y_ref, ORIGIN.y)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_pump_track(w, st, root, y_ref)
	_build_baseball_and_concession(w, st, root, y_ref)
	_build_tennis_courts(w, st, y_ref)
	_build_basketball_court(w, st, y_ref)
	_build_shelter_playground_monument(w, st, root, y_ref)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "GatewayParkTR_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	return root


# ==============================================================================
# 1. TRAVELERS REST BIKE PUMP TRACK & SKILLS LOOP
# ==============================================================================

static func _build_pump_track(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	# A. Sculpted Elongated Oval Terracotta-Clay Pump Track with Undulating Rollers & Banked Berms
	var segs := 24
	var samples: Array = []
	for i in segs:
		var s := _pump_sample(float(i) / float(segs))
		var wp: Vector2 = s.world
		var out_w: Vector2 = PUMP_X * s.out.x + PUMP_Z * s.out.y
		var p_in_skirt := wp - out_w * 2.15
		var p_in := wp - out_w * 1.40
		var p_out := wp + out_w * 1.50
		var p_crest := wp + out_w * 2.05
		var p_skirt := wp + out_w * 3.15

		var y_base := _gy(w, wp) - y_ref
		var y_in_sk := _gy(w, p_in_skirt) - y_ref - 0.35
		var y_in: float = y_base + float(s.inner_h)
		var y_out: float = y_base + float(s.outer_h)
		var y_cr: float = y_out - 0.08
		var y_sk := _gy(w, p_skirt) - y_ref - 0.55

		samples.append({
			"v0": Vector3(p_in_skirt.x - ORIGIN.x, y_in_sk, p_in_skirt.y - ORIGIN.y),
			"v1": Vector3(p_in.x - ORIGIN.x, y_in, p_in.y - ORIGIN.y),
			"v2": Vector3(p_out.x - ORIGIN.x, y_out, p_out.y - ORIGIN.y),
			"v3": Vector3(p_crest.x - ORIGIN.x, y_cr, p_crest.y - ORIGIN.y),
			"v4": Vector3(p_skirt.x - ORIGIN.x, y_sk, p_skirt.y - ORIGIN.y),
			"turn": s.turn,
		})

	for i in segs:
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[(i + 1) % segs]
		var track_col := CLAY_BERM if a.turn > 0.45 else CLAY_TRACK
		# 4 continuous ribbon strips per segment (inner apron, riding tread, berm lip, outer embankment)
		_ribbon_quad(st, a.v0, b.v0, b.v1, a.v1, CLAY_DARK)
		_ribbon_quad(st, a.v1, b.v1, b.v2, a.v2, track_col)
		_ribbon_quad(st, a.v2, b.v2, b.v3, a.v3, CLAY_BERM)
		_ribbon_quad(st, a.v3, b.v3, b.v4, a.v4, CLAY_DARK)

	# B. Inner Figure-8 / Switchback Tabletop Skills Line crossing inside the oval
	var f8_local: Array[Vector2] = [
		Vector2(-9.2, -5.4), Vector2(-4.4, -2.6), Vector2(0.0, 0.0),
		Vector2(4.4, 2.6), Vector2(9.2, 5.4),
	]
	var f8_h: Array[float] = [0.14, 0.72, 0.22, 0.72, 0.14]
	var f8_dir: Vector2 = (f8_local[f8_local.size() - 1] - f8_local[0]).normalized()
	var f8_side_l := Vector2(-f8_dir.y, f8_dir.x)
	var f8_side_w := PUMP_X * f8_side_l.x + PUMP_Z * f8_side_l.y
	var f8_rings: Array = []
	for i in f8_local.size():
		var wp: Vector2 = PUMP_POS + PUMP_X * f8_local[i].x + PUMP_Z * f8_local[i].y
		var yc: float = _gy(w, wp) - y_ref + f8_h[i]
		var pl_s: Vector2 = wp - f8_side_w * 2.05
		var pl: Vector2 = wp - f8_side_w * 1.10
		var pr: Vector2 = wp + f8_side_w * 1.10
		var pr_s: Vector2 = wp + f8_side_w * 2.05
		f8_rings.append([
			Vector3(pl_s.x - ORIGIN.x, _gy(w, pl_s) - y_ref - 0.35, pl_s.y - ORIGIN.y),
			Vector3(pl.x - ORIGIN.x, yc, pl.y - ORIGIN.y),
			Vector3(pr.x - ORIGIN.x, yc, pr.y - ORIGIN.y),
			Vector3(pr_s.x - ORIGIN.x, _gy(w, pr_s) - y_ref - 0.35, pr_s.y - ORIGIN.y),
		])
	for i in f8_rings.size() - 1:
		var r0: Array = f8_rings[i]
		var r1: Array = f8_rings[i + 1]
		_ribbon_quad(st, r0[0], r1[0], r1[1], r0[1], CLAY_DARK)
		_ribbon_quad(st, r0[1], r1[1], r1[2], r0[2], CLAY_TRACK)
		_ribbon_quad(st, r0[2], r1[2], r1[3], r0[3], CLAY_DARK)

	# C. Elevated Wooden Starter-Hill Deck with Timber Guardrail & Smooth Launch Ramp (high NW corner!)
	var st_world := PUMP_POS + PUMP_X * (-16.8) + PUMP_Z * (-7.4)
	var st_y := _gy(w, st_world)
	var st_xf := _sub_xf(_loc(st_world, st_y, y_ref), PUMP_X, PUMP_Z)
	# 6 heavy timber support posts anchored deep below grade
	for px: float in [-1.85, 0.0, 1.85]:
		for pz: float in [-1.45, 1.45]:
			_pillar_xf(st, st_xf, px - 0.10, px + 0.10, -0.95, 2.48 if (px < 0.1 or pz != 0.0) else 1.42, pz - 0.10, pz + 0.10, CEDAR_DARK, F_MATTE, 0.0)
	# Cedar plank starter deck & perimeter fascia joist
	_box_xf(st, st_xf, -2.02, 1.82, 1.24, 1.48, -1.62, 1.62, CEDAR, F_MATTE, 0.0, true)
	# Timber guardrails along rear (-X) and both sides (±Z); launch front (+X) stays wide open!
	for ry: float in [1.96, 2.42]:
		_box_xf(st, st_xf, -2.02, -1.86, ry - 0.06, ry + 0.06, -1.60, 1.60, CEDAR, F_MATTE, 0.0, true)
		_box_xf(st, st_xf, -2.02, 1.82, ry - 0.06, ry + 0.06, -1.62, -1.48, CEDAR, F_MATTE, 0.0, true)
		_box_xf(st, st_xf, -2.02, 1.82, ry - 0.06, ry + 0.06, 1.48, 1.62, CEDAR, F_MATTE, 0.0, true)
	# Smooth cedar launch ramp descending onto north pump straightaway
	var launch_end := PUMP_POS + PUMP_X * (-9.4) + PUMP_Z * (-7.4)
	var le_loc := _loc(launch_end, _gy(w, launch_end) + 0.22, y_ref)
	var ls_loc := st_xf * Vector3(1.80, 1.48, 0.0)
	var l_side := Vector3(PUMP_Z.x, 0.0, PUMP_Z.y) * 1.38
	_ramp_deck_world(st, ls_loc, le_loc, l_side, 0.24, CEDAR, CEDAR_DARK)
	# Rear cedar access ramp/steps up onto starter hill
	var step_end := PUMP_POS + PUMP_X * (-20.4) + PUMP_Z * (-7.4)
	var se_loc := _loc(step_end, _gy(w, step_end) - 0.04, y_ref)
	var ss_loc := st_xf * Vector3(-2.00, 1.46, 0.0)
	_ramp_deck_world(st, se_loc, ss_loc, Vector3(PUMP_Z.x, 0.0, PUMP_Z.y) * 0.78, 0.20, CEDAR_DARK, CEDAR_DARK)

	# D. Curved Wooden Slat Skills Boardwalk / Skinny (honoring SC Trails Gateway Park wood feature!)
	var sk_local: Array[Vector2] = [
		Vector2(-10.5, 10.6), Vector2(-6.5, 12.2), Vector2(-2.0, 11.4),
		Vector2(2.5, 12.6), Vector2(7.0, 11.8), Vector2(10.8, 10.5),
	]
	var sk_h: Array[float] = [0.06, 0.42, 0.48, 0.46, 0.40, 0.06]
	for i in sk_local.size() - 1:
		var wa: Vector2 = PUMP_POS + PUMP_X * sk_local[i].x + PUMP_Z * sk_local[i].y
		var wb: Vector2 = PUMP_POS + PUMP_X * sk_local[i + 1].x + PUMP_Z * sk_local[i + 1].y
		var pa := _loc(wa, _gy(w, wa) + sk_h[i], y_ref)
		var pb := _loc(wb, _gy(w, wb) + sk_h[i + 1], y_ref)
		var d2 := Vector2(pb.x - pa.x, pb.z - pa.z).normalized()
		var side := Vector3(-d2.y, 0.0, d2.x) * 0.58
		_ramp_deck_world(st, pa, pb, side, 0.14, CEDAR, CEDAR_DARK)
		if i > 0:
			# Rustic wooden log sleeper support post
			_pillar_xf(st, Transform3D(Basis.IDENTITY, pa), -0.10, 0.10, -0.75, -0.06, -0.10, 0.10, CEDAR_DARK, F_MATTE, 0.0)

	# E. Rustic Timber-and-Stone "TR PUMP TRACK" Trailhead Gateway Sign & Cyclist Bike Rack
	var ps_w := PUMP_POS + PUMP_X * 9.5 + PUMP_Z * (-13.2)
	var ps_xf := _sub_xf(_loc(ps_w, _gy(w, ps_w), y_ref), PUMP_X, PUMP_Z)
	# Twin stacked-fieldstone base plinths + limestone caps + cedar portal posts
	for sx: float in [-1.95, 1.95]:
		_box_xf(st, ps_xf, sx - 0.36, sx + 0.36, -0.65, 0.85, -0.36, 0.36, STONE_WARM, F_STONE, 0.25, false)
		_box_xf(st, ps_xf, sx - 0.42, sx + 0.42, 0.85, 0.96, -0.42, 0.42, CONCRETE_CAP, F_STONE, 0.0, false)
		_pillar_xf(st, ps_xf, sx - 0.11, sx + 0.11, 0.96, 2.75, -0.11, 0.11, CEDAR_DARK, F_MATTE, 0.0)
	# Forest-green timber signboard with warm cedar header & mini standing-seam gable roof
	_box_xf(st, ps_xf, -1.84, 1.84, 1.25, 2.48, -0.12, 0.12, SIGN_GREEN, F_MATTE, 0.0, true)
	_box_xf(st, ps_xf, -1.90, 1.90, 2.46, 2.58, -0.16, 0.16, CEDAR, F_MATTE, 0.0, true)
	_gable_roof_x(st, ps_xf, -2.42, 2.42, 2.68, 3.24, 0.78, 0.10, ROOF_GREEN, CEDAR_SOFFIT)
	# 2 cyclist inverted-U bike rack hoops beside trailhead sign
	for i in 2:
		var bx := 3.15 + float(i) * 0.95
		_bike_hoop(st, ps_xf, bx, 0.0, 0.0)

	# Crisp double-sided Label3D trailhead signage (facing Henderson Dr -Z & Pump Track +Z)
	_label_xf(root, ps_xf, "TR PUMP TRACK", Vector3(0.0, 2.04, -0.14), Basis(Vector3.UP, PI), 3.30, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 4, TEXT_DARK)
	_label_xf(root, ps_xf, "GATEWAY BIKE SKILLS PARK", Vector3(0.0, 1.56, -0.14), Basis(Vector3.UP, PI), 3.25, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, ps_xf, "TR PUMP TRACK", Vector3(0.0, 2.04, 0.14), Basis.IDENTITY, 3.30, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 4, TEXT_DARK)
	_label_xf(root, ps_xf, "PUMP  •  BERM  •  JUMP", Vector3(0.0, 1.56, 0.14), Basis.IDENTITY, 2.95, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)


# ==============================================================================
# 2. GATEWAY PARK BASEBALL DIAMOND & CENTRAL CONCESSION / RESTROOM PAVILION
# ==============================================================================

static func _build_baseball_and_concession(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var bb_y := _gy(w, BB_HOME)
	var bb_xf := _sub_xf(_loc(BB_HOME, bb_y, y_ref), BB_X, BB_Z)

	# A. Terrain-Conforming Warm Red-Clay Circular Infield (r=18.5 m around (11.5, 11.5))
	var clay_c := Vector2(11.5, 11.5)
	var clay_w := BB_HOME + BB_X * clay_c.x + BB_Z * clay_c.y
	var yc_clay := _gy(w, clay_w) - y_ref + 0.055
	var v_center := Vector3(clay_w.x - ORIGIN.x, yc_clay, clay_w.y - ORIGIN.y)
	var wedges := 14
	for i in wedges:
		var a0 := float(i) * TAU / float(wedges)
		var a1 := float(i + 1) * TAU / float(wedges)
		var w0 := clay_w + (BB_X * cos(a0) + BB_Z * sin(a0)) * 18.6
		var w1 := clay_w + (BB_X * cos(a1) + BB_Z * sin(a1)) * 18.6
		var p0 := Vector3(w0.x - ORIGIN.x, _gy(w, w0) - y_ref + 0.055, w0.y - ORIGIN.y)
		var p1 := Vector3(w1.x - ORIGIN.x, _gy(w, w1) - y_ref + 0.055, w1.y - ORIGIN.y)
		_tri_world(st, v_center, p1, p0, INFIELD_CLAY, F_MATTE)

	# Lush emerald inner infield grass diamond (between basepaths, excluding mound)
	var g_pts := [Vector2(3.6, 3.6), Vector2(15.2, 3.6), Vector2(15.2, 15.2), Vector2(3.6, 15.2)]
	var gv: Array[Vector3] = []
	for gp: Vector2 in g_pts:
		var wp := BB_HOME + BB_X * gp.x + BB_Z * gp.y
		gv.append(Vector3(wp.x - ORIGIN.x, _gy(w, wp) - y_ref + 0.075, wp.y - ORIGIN.y))
	_ribbon_quad(st, gv[0], gv[1], gv[2], gv[3], TURF_BRIGHT)

	# Outfield mowed grass fan stripes & warm clay warning track arc (r = 30..58 m)
	var of_segs := 8
	for i in of_segs:
		var a0 := lerpf(0.0, PI * 0.5, float(i) / float(of_segs))
		var a1 := lerpf(0.0, PI * 0.5, float(i + 1) / float(of_segs))
		var d0 := BB_X * cos(a0) + BB_Z * sin(a0)
		var d1 := BB_X * cos(a1) + BB_Z * sin(a1)
		var col_g := TURF_BRIGHT if (i % 2 == 0) else TURF_DEEP
		var p_in0 := BB_HOME + d0 * 30.2
		var p_in1 := BB_HOME + d1 * 30.2
		var p_mid0 := BB_HOME + d0 * 55.2
		var p_mid1 := BB_HOME + d1 * 55.2
		var p_out0 := BB_HOME + d0 * 58.6
		var p_out1 := BB_HOME + d1 * 58.6
		_ribbon_quad(st,
			_pt_ground(w, p_in0, y_ref, 0.045), _pt_ground(w, p_in1, y_ref, 0.045),
			_pt_ground(w, p_mid1, y_ref, 0.045), _pt_ground(w, p_mid0, y_ref, 0.045), col_g)
		_ribbon_quad(st,
			_pt_ground(w, p_mid0, y_ref, 0.055), _pt_ground(w, p_mid1, y_ref, 0.055),
			_pt_ground(w, p_out1, y_ref, 0.055), _pt_ground(w, p_out0, y_ref, 0.055), INFIELD_MOUND)

		# Outfield fence posts, dark rail & iconic golden-yellow home-run safety cap!
		var f0 := _pt_ground(w, p_out0, y_ref, 0.0)
		var f1 := _pt_ground(w, p_out1, y_ref, 0.0)
		_pillar_xf(st, Transform3D(Basis.IDENTITY, f0), -0.05, 0.05, -0.35, 2.25, -0.05, 0.05, STEEL_BLACK, F_METAL, 0.0)
		_beam_world(st, f0 + Vector3.UP * 2.22, f1 + Vector3.UP * 2.22, 0.11, FENCE_CAP, F_MATTE)
		var fn := Vector3(-(f1.z - f0.z), 0.0, f1.x - f0.x).normalized()
		_quad_world(st, f0 + Vector3.UP * 1.15, f1 + Vector3.UP * 1.15, f1 + Vector3.UP * 1.07, f0 + Vector3.UP * 1.07, fn, FENCE_DARK, F_METAL, 0.0)
		_quad_world(st, f0 + Vector3.UP * 0.24, f1 + Vector3.UP * 0.24, f1 + Vector3.UP * 0.16, f0 + Vector3.UP * 0.16, fn, FENCE_DARK, F_METAL, 0.0)
		if i == of_segs - 1:
			_pillar_xf(st, Transform3D(Basis.IDENTITY, f1), -0.05, 0.05, -0.35, 2.25, -0.05, 0.05, STEEL_BLACK, F_METAL, 0.0)

	# Tall yellow foul poles at Left Field & Right Field fence corners
	for fp: Vector2 in [BB_HOME + BB_X * 58.6, BB_HOME + BB_Z * 58.6]:
		var fpos := _pt_ground(w, fp, y_ref, 0.0)
		_pillar_xf(st, Transform3D(Basis.IDENTITY, fpos), -0.07, 0.07, -0.35, 6.2, -0.07, 0.07, FENCE_CAP, F_METAL, 0.0)

	# Raised Red-Clay Pitcher's Mound + White Pitcher's Rubber at (9.9, 9.9)
	var m_w := BB_HOME + BB_X * 9.9 + BB_Z * 9.9
	var m_top := _pt_ground(w, m_w, y_ref, 0.32)
	for i in 8:
		var a0 := float(i) * TAU / 8.0
		var a1 := float(i + 1) * TAU / 8.0
		var w0 := m_w + Vector2(cos(a0), sin(a0)) * 2.35
		var w1 := m_w + Vector2(cos(a1), sin(a1)) * 2.35
		_tri_world(st, m_top, _pt_ground(w, w1, y_ref, 0.07), _pt_ground(w, w0, y_ref, 0.07), INFIELD_MOUND, F_MATTE)
	var m_xf := _sub_xf(m_top, BB_X, BB_Z) * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO)
	_box_xf(st, m_xf, -0.32, 0.32, -0.02, 0.04, -0.08, 0.08, LINE_WHITE, F_MATTE, 0.0, false)

	# Crisp White Home Plate, 1st/2nd/3rd Bases & White Foul Lines
	for bp: Array in [[Vector2(0.0, 0.0), 0.34], [Vector2(0.0, 18.3), 0.30], [Vector2(18.3, 18.3), 0.30], [Vector2(18.3, 0.0), 0.30]]:
		var b_l: Vector2 = bp[0]
		var hs: float = bp[1]
		var bw := BB_HOME + BB_X * b_l.x + BB_Z * b_l.y
		var bxf := _sub_xf(_pt_ground(w, bw, y_ref, 0.065), BB_X, BB_Z)
		_box_xf(st, bxf, -hs, hs, 0.0, 0.065, -hs, hs, LINE_WHITE, F_MATTE, 0.0, false)
	# Crisp chalk foul lines along 3rd-base (+X) and 1st-base (+Z)
	for seg in 4:
		var d0 := lerpf(0.8, 57.8, float(seg) / 4.0)
		var d1 := lerpf(0.8, 57.8, float(seg + 1) / 4.0)
		_line_ground(w, st, BB_HOME + BB_X * d0, BB_HOME + BB_X * d1, 0.14, y_ref, 0.085, LINE_WHITE)
		_line_ground(w, st, BB_HOME + BB_Z * d0, BB_HOME + BB_Z * d1, 0.14, y_ref, 0.085, LINE_WHITE)

	# B. Angled 3-Bay Dark-Mesh Backstop with Overhead Angled Hood behind Home Plate
	var bs_xf := bb_xf * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(-3.3, 0.0, -3.3))
	var bs_pts := [Vector2(-4.4, 1.8), Vector2(-2.2, 0.0), Vector2(2.2, 0.0), Vector2(4.4, 1.8)]
	for p: Vector2 in bs_pts:
		_pillar_xf(st, bs_xf, p.x - 0.065, p.x + 0.065, -0.45, 4.35, p.y - 0.065, p.y + 0.065, STEEL_BLACK, F_METAL, 0.0)
	for i in 3:
		var a: Vector2 = bs_pts[i]
		var b: Vector2 = bs_pts[i + 1]
		for rh: float in [0.15, 2.25, 4.30]:
			_beam_xf(st, bs_xf, Vector3(a.x, rh, a.y), Vector3(b.x, rh, b.y), 0.065, STEEL_BLACK, F_METAL)
		# Crisp mid-bay vertical mesh mullions (single-quad strips rendered both sides by cull_disabled)
		var bn := Vector3(-(b.y - a.y), 0.0, b.x - a.x).normalized()
		var bt := Vector3(b.x - a.x, 0.0, b.y - a.y).normalized() * 0.03
		for k in 2:
			var t := float(k + 1) / 3.0
			var mp := Vector3(lerpf(a.x, b.x, t), 0.0, lerpf(a.y, b.y, t))
			_quad_xf(st, bs_xf, mp - bt + Vector3.UP * 4.30, mp + bt + Vector3.UP * 4.30,
				mp + bt + Vector3.UP * 0.15, mp - bt + Vector3.UP * 0.15, bn, FENCE_DARK, F_METAL, 0.0)
	# Overhead forward-angled foul-ball hood projecting toward home plate (+Z)
	for hx: float in [-2.2, 0.0, 2.2]:
		_beam_xf(st, bs_xf, Vector3(hx, 4.30, 0.0), Vector3(hx, 5.25, 2.05), 0.055, STEEL_BLACK, F_METAL)
	_beam_xf(st, bs_xf, Vector3(-2.35, 5.25, 2.05), Vector3(2.35, 5.25, 2.05), 0.065, STEEL_BLACK, F_METAL)
	_beam_xf(st, bs_xf, Vector3(-2.25, 4.78, 1.02), Vector3(2.25, 4.78, 1.02), 0.04, FENCE_DARK, F_METAL)

	# C. Twin Covered Team Dugouts (1st-base side & 3rd-base side)
	var d1_w := BB_HOME + BB_X * (-5.2) + BB_Z * 11.5
	var d1_xf := _sub_xf(_loc(d1_w, _gy(w, d1_w), y_ref), BB_Z, -BB_X) # +Z faces into field toward 1st base!
	_build_dugout(st, d1_xf)
	var d3_w := BB_HOME + BB_X * 24.5 + BB_Z * (-4.8)
	var d3_xf := _sub_xf(_loc(d3_w, _gy(w, d3_w), y_ref), BB_X, BB_Z)  # +Z faces into field toward 3rd base!
	_build_dugout(st, d3_xf)

	# D. 4 Tall Athletic Field Light Poles with Warm Glowing Floodlight Crossbars
	for lp: Vector2 in [Vector2(-7.8, 30.0), Vector2(26.5, -7.2), Vector2(20.0, 60.5), Vector2(60.5, 20.0)]:
		var pw := BB_HOME + BB_X * lp.x + BB_Z * lp.y
		var aim := (clay_w - pw).normalized()
		var pole_xf := _sub_xf(_loc(pw, _gy(w, pw), y_ref), Vector2(-aim.y, aim.x), aim)
		_light_pole(st, pole_xf, 10.2, 1.55)

	# E. Central Brick & Timber Concession & Restroom Pavilion (exact 2024 ortho position!)
	var cy := _conc_deck_y(w)
	var cxf := _sub_xf(_loc(CONC_POS, cy, y_ref), CONC_X, CONC_Z)
	# Walkable concrete apron & deep foundation skirt
	_box_xf(st, cxf, -3.95, 3.95, -1.55, 0.0, -6.10, 6.10, CONCRETE, F_STONE, 0.08, false)
	# Piedmont red-brick lower wainscot + cast-stone sill + warm cedar/tan upper siding
	_box_xf(st, cxf, -3.15, 3.15, 0.0, 1.48, -5.25, 5.25, BRICK_RED, F_BRICK, 0.22, false)
	_box_xf(st, cxf, -3.24, 3.24, 1.48, 1.60, -5.34, 5.34, CONCRETE_CAP, F_STONE, 0.04, false)
	_box_xf(st, cxf, -3.12, 3.12, 1.60, 3.02, -5.22, 5.22, SIDING_TAN, F_MATTE, 0.0, false)
	# Four stacked-fieldstone corner pilasters
	for px: float in [-3.05, 3.05]:
		for pz: float in [-5.12, 5.12]:
			_pillar_xf(st, cxf, px - 0.28, px + 0.28, 0.0, 3.04, pz - 0.28, pz + 0.28, STONE_WARM, F_STONE, 0.33)
	# West (-X, facing baseball field & drive) Concession Service Window + Counter + Steel Shutter
	_box_xf(st, cxf, -3.55, -3.10, 1.02, 1.14, -2.15, 1.45, CONCRETE_CAP, F_STONE, 0.0, true)
	_box_xf(st, cxf, -3.20, -3.10, 1.14, 2.38, -1.95, 1.25, STEEL_BLACK, F_METAL, 0.0, false)
	_box_xf(st, cxf, -3.24, -3.12, 2.48, 2.68, -0.48, -0.22, LAMP_WARM, F_LAMP, 0.3, false)
	# East (+X, facing central athletic field) Twin Restroom Doors + Clerestory Windows + Sconce
	for dz: float in [-2.25, 2.25]:
		_box_xf(st, cxf, 3.10, 3.20, 0.0, 2.22, dz - 0.54, dz + 0.54, STEEL_BLACK, F_METAL, 0.0, false)
	_box_xf(st, cxf, 3.10, 3.24, 2.42, 2.64, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.5, false)
	for wz: float in [-3.4, 0.0, 3.4]:
		_quad_xf(st, cxf, Vector3(3.15, 2.86, wz - 0.65), Vector3(3.15, 2.86, wz + 0.65),
			Vector3(3.15, 2.36, wz + 0.65), Vector3(3.15, 2.36, wz - 0.65), Vector3.RIGHT, GLASS_TINT, F_WIN, 0.35)
		_quad_xf(st, cxf, Vector3(-3.15, 2.86, wz + 0.65), Vector3(-3.15, 2.86, wz - 0.65),
			Vector3(-3.15, 2.36, wz - 0.65), Vector3(-3.15, 2.36, wz + 0.65), Vector3.LEFT, GLASS_TINT, F_WIN, 0.55)
	# Gable infill triangles on North (-Z) & South (+Z) ends + dark forest-green standing-seam roof
	_tri_xf(st, cxf, Vector3(0.0, 4.72, 5.22), Vector3(3.12, 3.00, 5.22), Vector3(-3.12, 3.00, 5.22), Vector3.BACK, SIDING_TAN, F_MATTE, 0.0)
	_tri_xf(st, cxf, Vector3(0.0, 4.72, -5.22), Vector3(-3.12, 3.00, -5.22), Vector3(3.12, 3.00, -5.22), Vector3.FORWARD, SIDING_TAN, F_MATTE, 0.0)
	_gable_roof_z(st, cxf, -5.95, 5.95, 2.94, 4.82, 4.05, 0.14, ROOF_GREEN, CEDAR_SOFFIT)
	# Civic signboard on West (-X) concession fascia & East (+X) restroom fascia
	_label_xf(root, cxf, "CONCESSIONS  •  RESTROOMS", Vector3(-3.26, 2.82, -0.35), Basis(Vector3.UP, -PI * 0.5), 4.6, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 4, TEXT_DARK)
	_label_xf(root, cxf, "RESTROOMS", Vector3(3.26, 2.74, 0.0), Basis(Vector3.UP, PI * 0.5), 2.5, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 4, TEXT_DARK)

	# Baseball spectator bleacher right north of Concession Pavilion
	var bbl_w := CONC_POS + CONC_X * 1.4 + CONC_Z * (-9.6)
	var bbl_xf := _sub_xf(_loc(bbl_w, _gy(w, bbl_w), y_ref), -CONC_Z, CONC_X) # faces -X (toward home plate)
	_bleacher_3tier(st, bbl_xf, 6.2)


static func _build_dugout(st: SurfaceTool, xf: Transform3D) -> void:
	# Concrete dugout pad with skirt, timber rear wall, front safety rail, slanted green roof & bench
	_box_xf(st, xf, -4.10, 4.10, -0.65, 0.08, -1.45, 1.15, CONCRETE, F_STONE, 0.1, false)
	_box_xf(st, xf, -4.02, 4.02, 0.08, 2.18, -1.42, -1.26, CEDAR_DARK, F_MATTE, 0.0, false)
	for sx: float in [-3.98, 3.98]:
		_box_xf(st, xf, sx - 0.08, sx + 0.08, 0.08, 2.25, -1.35, 1.05, CEDAR_DARK, F_MATTE, 0.0, false)
	# Front steel rail leaving entry gaps at both ends
	for px: float in [-2.6, 0.0, 2.6]:
		_pillar_xf(st, xf, px - 0.05, px + 0.05, 0.08, 2.48, 0.98, 1.08, STEEL_BLACK, F_METAL, 0.0)
	_beam_xf(st, xf, Vector3(-2.65, 1.12, 1.03), Vector3(2.65, 1.12, 1.03), 0.06, STEEL_BLACK, F_METAL)
	# Players' cedar bench inside dugout
	_box_xf(st, xf, -3.55, 3.55, 0.44, 0.52, -1.16, -0.72, CEDAR, F_MATTE, 0.0, true)
	# Sloped dark forest-green standing-seam dugout shed roof
	var a := Vector3(-4.35, 2.58, 1.32)
	var b := Vector3(4.35, 2.58, 1.32)
	var c := Vector3(4.35, 2.16, -1.68)
	var d := Vector3(-4.35, 2.16, -1.68)
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
	_quad_xf(st, xf, a, b, c, d, n, ROOF_GREEN, F_METAL, 0.0)
	var off := Vector3(0.0, -0.10, 0.0)
	_quad_xf(st, xf, d + off, c + off, b + off, a + off, -n, CEDAR_SOFFIT, F_MATTE, 0.0)


# ==============================================================================
# 3. TWIN BLUE-AND-GREEN HARD TENNIS COURTS (OSM ways 1494474544 & 1494474545)
# ==============================================================================

static func _build_tennis_courts(w, st: SurfaceTool, y_ref: float) -> void:
	var ty := _tennis_deck_y(w)
	var mm := _rect_max_min_y(w, TENNIS_POS, TENNIS_X, TENNIS_Z, 15.8, 17.5)
	var skirt := -(ty - mm.y + 0.95)
	var xf := _sub_xf(_loc(TENNIS_POS, ty, y_ref), TENNIS_X, TENNIS_Z)

	# Deep stone retaining plinth skirt + level forest-green asphalt surround slab
	_pillar_xf(st, xf, -15.85, 15.85, skirt, -0.12, -17.55, 17.55, STONE_DARK, F_STONE, 0.2)
	_box_xf(st, xf, -15.92, 15.92, -0.14, 0.0, -17.62, 17.62, CONCRETE, F_STONE, 0.05, false)
	_quad_up_xf(st, xf, -15.72, 15.72, -17.42, 17.42, 0.008, TENNIS_GREEN, F_MATTE, 0.0)

	# Twin US-Open-Blue Regulation Hard Courts (10.97 m x 23.77 m) + White Lines & Nets
	for cx: float in [-7.22, 7.22]:
		var x0 := cx - 5.49
		var x1 := cx + 5.49
		var sx0 := cx - 4.11
		var sx1 := cx + 4.11
		var z0 := -11.89
		var z1 := 11.89
		var sz := 6.40
		var y_l := 0.022
		# Crisp medium-blue inner court surface
		_quad_up_xf(st, xf, x0, x1, z0, z1, 0.015, TENNIS_BLUE, F_MATTE, 0.0)
		# Crisp white doubles sidelines, baselines, singles sidelines, service lines & center service line
		_quad_up_xf(st, xf, x0 - 0.05, x0 + 0.05, z0, z1, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, x1 - 0.05, x1 + 0.05, z0, z1, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, sx0 - 0.04, sx0 + 0.04, z0, z1, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, sx1 - 0.04, sx1 + 0.04, z0, z1, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, x0, x1, z0 - 0.05, z0 + 0.05, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, x0, x1, z1 - 0.05, z1 + 0.05, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, sx0, sx1, -sz - 0.04, -sz + 0.04, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, sx0, sx1, sz - 0.04, sz + 0.04, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, cx - 0.04, cx + 0.04, -sz, sz, y_l, LINE_WHITE, F_MATTE, 0.0)

		# Tennis net: dark-green steel posts, crisp white vinyl headband, center strap & airy mesh strips
		for px: float in [cx - 5.95, cx + 5.95]:
			_pillar_xf(st, xf, px - 0.055, px + 0.055, 0.0, 1.07, -0.055, 0.055, FENCE_DARK, F_METAL, 0.0)
		_box_xf(st, xf, cx - 5.92, cx + 5.92, 0.94, 1.03, -0.025, 0.025, LINE_WHITE, F_MATTE, 0.0, true)
		_box_xf(st, xf, cx - 0.04, cx + 0.04, 0.04, 0.94, -0.02, 0.02, LINE_WHITE, F_MATTE, 0.0, false)
		for ny: float in [0.16, 0.42, 0.68]:
			_quad_xf(st, xf, Vector3(cx - 5.90, ny + 0.02, 0.0), Vector3(cx + 5.90, ny + 0.02, 0.0),
				Vector3(cx + 5.90, ny - 0.02, 0.0), Vector3(cx - 5.90, ny - 0.02, 0.0), Vector3.BACK, FENCE_DARK, F_MATTE, 0.0)

	# Perimeter Dark Chain-Link Fence Framework (3.1 m tall; leaves 3.1 m open SW gate at x=-11.85..-8.75!)
	var fx := 15.72
	var fz := 17.42
	# Corner & intermediate fence posts
	for px: float in [-fx, 0.0, fx]:
		_pillar_xf(st, xf, px - 0.055, px + 0.055, 0.0, 3.12, -fz - 0.055, -fz + 0.055, FENCE_DARK, F_METAL, 0.0)
	for px: float in [-fx, -11.85, -8.75, 0.0, fx]:
		_pillar_xf(st, xf, px - 0.055, px + 0.055, 0.0, 3.12, fz - 0.055, fz + 0.055, FENCE_DARK, F_METAL, 0.0)
	for pz: float in [-8.7, 8.7]:
		_pillar_xf(st, xf, -fx - 0.055, -fx + 0.055, 0.0, 3.12, pz - 0.055, pz + 0.055, FENCE_DARK, F_METAL, 0.0)
		_pillar_xf(st, xf, fx - 0.055, fx + 0.055, 0.0, 3.12, pz - 0.055, pz + 0.055, FENCE_DARK, F_METAL, 0.0)
	# Bold top rail + clean double-sided mid & lower fence strips on all 4 sides (SW gate stays open)
	_beam_xf(st, xf, Vector3(-fx, 3.08, -fz), Vector3(fx, 3.08, -fz), 0.065, FENCE_DARK, F_METAL)
	_beam_xf(st, xf, Vector3(-fx, 3.08, -fz), Vector3(-fx, 3.08, fz), 0.065, FENCE_DARK, F_METAL)
	_beam_xf(st, xf, Vector3(fx, 3.08, -fz), Vector3(fx, 3.08, fz), 0.065, FENCE_DARK, F_METAL)
	_beam_xf(st, xf, Vector3(-fx, 3.08, fz), Vector3(fx, 3.08, fz), 0.065, FENCE_DARK, F_METAL)
	for rh: float in [0.18, 1.58]:
		_quad_xf(st, xf, Vector3(-fx, rh + 0.04, -fz), Vector3(fx, rh + 0.04, -fz), Vector3(fx, rh - 0.04, -fz), Vector3(-fx, rh - 0.04, -fz), Vector3.FORWARD, FENCE_DARK, F_METAL, 0.0)
		_quad_xf(st, xf, Vector3(-fx, rh + 0.04, -fz), Vector3(-fx, rh + 0.04, fz), Vector3(-fx, rh - 0.04, fz), Vector3(-fx, rh - 0.04, -fz), Vector3.LEFT, FENCE_DARK, F_METAL, 0.0)
		_quad_xf(st, xf, Vector3(fx, rh + 0.04, -fz), Vector3(fx, rh + 0.04, fz), Vector3(fx, rh - 0.04, fz), Vector3(fx, rh - 0.04, -fz), Vector3.RIGHT, FENCE_DARK, F_METAL, 0.0)
		_quad_xf(st, xf, Vector3(-fx, rh + 0.04, fz), Vector3(-11.85, rh + 0.04, fz), Vector3(-11.85, rh - 0.04, fz), Vector3(-fx, rh - 0.04, fz), Vector3.BACK, FENCE_DARK, F_METAL, 0.0)
		_quad_xf(st, xf, Vector3(-8.75, rh + 0.04, fz), Vector3(fx, rh + 0.04, fz), Vector3(fx, rh - 0.04, fz), Vector3(-8.75, rh - 0.04, fz), Vector3.BACK, FENCE_DARK, F_METAL, 0.0)

	# Walkable concrete approach ramp descending gently from open SW gate to athletic field
	var tg_bot := TENNIS_POS + TENNIS_X * (-10.3) + TENNIS_Z * 23.2
	var r_top := xf * Vector3(-10.3, 0.0, 17.50)
	var r_bot := _loc(tg_bot, _gy(w, tg_bot) - 0.04, y_ref)
	_ramp_deck_world(st, r_top, r_bot, Vector3(TENNIS_X.x, 0.0, TENNIS_X.y) * 1.55, 0.30, CONCRETE, STONE_DARK)

	# 2 court-side players' benches + 2 tall twin-head tennis court light poles
	_park_bench(st, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-14.6, 0.01, -4.5)))
	_park_bench(st, xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(14.6, 0.01, 4.5)))
	_light_pole(st, xf * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-16.4, -0.1, -6.5)), 8.2, 1.10)
	_light_pole(st, xf * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(16.4, -0.1, 6.5)), 8.2, 1.10)


# ==============================================================================
# 4. OUTDOOR BASKETBALL COURT (2024 ortho south-center)
# ==============================================================================

static func _build_basketball_court(w, st: SurfaceTool, y_ref: float) -> void:
	var by := _bball_deck_y(w)
	var mm := _rect_max_min_y(w, BBALL_POS, BBALL_X, BBALL_Z, 13.9, 7.65)
	var skirt := -(by - mm.y + 0.85)
	var xf := _sub_xf(_loc(BBALL_POS, by, y_ref), BBALL_X, BBALL_Z)

	# Level Kelly/forest-green full court pad + concrete retaining curb skirt
	_pillar_xf(st, xf, -13.95, 13.95, skirt, -0.08, -7.68, 7.68, STONE_DARK, F_STONE, 0.15)
	_box_xf(st, xf, -14.00, 14.00, -0.10, 0.0, -7.72, 7.72, CONCRETE, F_STONE, 0.05, false)
	_quad_up_xf(st, xf, -13.85, 13.85, -7.58, 7.58, 0.008, BBALL_GREEN, F_MATTE, 0.0)

	# Smooth west transition ramp connecting court pad cleanly to park lawn
	var br_bot := BBALL_POS + BBALL_X * (-16.6)
	_ramp_deck_world(st, xf * Vector3(-13.90, 0.0, 0.0), _loc(br_bot, _gy(w, br_bot) - 0.03, y_ref),
		Vector3(BBALL_Z.x, 0.0, BBALL_Z.y) * 1.65, 0.22, CONCRETE, STONE_DARK)

	# Painted slate-navy keys (lanes) & center jump circle (verified from 2024 ortho!)
	var cx_end := 12.60
	var cz_side := 6.85
	var y_p := 0.015
	var y_l := 0.023
	_quad_up_xf(st, xf, -cx_end, -cx_end + 5.75, -2.05, 2.05, y_p, BBALL_NAVY, F_MATTE, 0.0)
	_quad_up_xf(st, xf, cx_end - 5.75, cx_end, -2.05, 2.05, y_p, BBALL_NAVY, F_MATTE, 0.0)
	_disk_up_xf(st, xf, 0.0, 0.0, 1.85, 10, y_p, BBALL_NAVY)

	# Crisp white outer court sidelines, baselines, half-court line, key borders & 3-point arcs
	_quad_up_xf(st, xf, -cx_end, cx_end, -cz_side - 0.05, -cz_side + 0.05, y_l, LINE_WHITE, F_MATTE, 0.0)
	_quad_up_xf(st, xf, -cx_end, cx_end, cz_side - 0.05, cz_side + 0.05, y_l, LINE_WHITE, F_MATTE, 0.0)
	_quad_up_xf(st, xf, -cx_end - 0.05, -cx_end + 0.05, -cz_side, cz_side, y_l, LINE_WHITE, F_MATTE, 0.0)
	_quad_up_xf(st, xf, cx_end - 0.05, cx_end + 0.05, -cz_side, cz_side, y_l, LINE_WHITE, F_MATTE, 0.0)
	_quad_up_xf(st, xf, -0.05, 0.05, -cz_side, cz_side, y_l, LINE_WHITE, F_MATTE, 0.0)
	_ring_up_xf(st, xf, 0.0, 0.0, 1.82, 1.92, 10, y_l, LINE_WHITE)

	for s: float in [-1.0, 1.0]:
		var bx := s * cx_end
		var fx := s * (cx_end - 5.75)
		var x_lo := minf(bx, fx)
		var x_hi := maxf(bx, fx)
		# Key outline & free-throw semicircle
		_quad_up_xf(st, xf, x_lo, x_hi, -2.09, -1.99, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, x_lo, x_hi, 1.99, 2.09, y_l, LINE_WHITE, F_MATTE, 0.0)
		_quad_up_xf(st, xf, fx - 0.05, fx + 0.05, -2.05, 2.05, y_l, LINE_WHITE, F_MATTE, 0.0)
		# 3-point arc (6 clean line segments centered around basket at s*(cx_end - 1.25))
		var hoop_x := s * (cx_end - 1.25)
		var r3 := 6.05
		var a_start := -1.26 if s < 0.0 else (PI - 1.26)
		var a_end := 1.26 if s < 0.0 else (PI + 1.26)
		for i in 6:
			var a0 := lerpf(a_start, a_end, float(i) / 6.0)
			var a1 := lerpf(a_start, a_end, float(i + 1) / 6.0)
			var p0 := Vector2(hoop_x + cos(a0) * r3, sin(a0) * r3)
			var p1 := Vector2(hoop_x + cos(a1) * r3, sin(a1) * r3)
			_strip_up_xf(st, xf, p0, p1, 0.09, y_l, LINE_WHITE)

		# Twin Powder-Coated Black Gooseneck Basketball Stanchions, White Backboards & Orange Rims!
		var post_x := s * 13.15
		var board_x := s * 11.75
		var face_dir := -s
		_pillar_xf(st, xf, post_x - 0.09, post_x + 0.09, -0.25, 3.65, -0.09, 0.09, STEEL_BLACK, F_METAL, 0.0)
		_beam_xf(st, xf, Vector3(post_x, 3.55, 0.0), Vector3(board_x - face_dir * 0.08, 3.55, 0.0), 0.13, STEEL_BLACK, F_METAL)
		_beam_xf(st, xf, Vector3(post_x, 2.75, 0.0), Vector3(board_x - face_dir * 0.10, 3.28, 0.0), 0.08, STEEL_BLACK, F_METAL)
		# Crisp white rectangular backboard (1.82 m wide x 1.12 m tall) + orange shooter's square
		var bx0 := minf(board_x, board_x + face_dir * 0.07)
		var bx1 := maxf(board_x, board_x + face_dir * 0.07)
		_box_xf(st, xf, bx0, bx1, 2.92, 4.04, -0.92, 0.92, LINE_WHITE, F_MATTE, 0.0, true)
		var sq_x := board_x + face_dir * 0.085
		_quad_xf(st, xf, Vector3(sq_x, 3.54, -0.28 * face_dir), Vector3(sq_x, 3.54, 0.28 * face_dir),
			Vector3(sq_x, 3.10, 0.28 * face_dir), Vector3(sq_x, 3.10, -0.28 * face_dir),
			Vector3(face_dir, 0.0, 0.0), RIM_ORANGE, F_MATTE, 0.0)
		# Bright orange steel rim & white chain net cone
		var rim_x := board_x + face_dir * 0.34
		_box_xf(st, xf, rim_x - 0.24, rim_x + 0.24, 3.02, 3.09, -0.24, 0.24, RIM_ORANGE, F_METAL, 0.0, true)
		_pillar_xf(st, xf, rim_x - 0.17, rim_x + 0.17, 2.60, 3.02, -0.17, 0.17, LINE_WHITE, F_MATTE, 0.0)


# ==============================================================================
# 5. COVERED TIMBER PICNIC SHELTER, SHADED PLAYGROUND, FIELD & WELCOME MONUMENT
# ==============================================================================

static func _build_shelter_playground_monument(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	# --- A. Covered Timber & Stacked-Stone Picnic Shelter (beside SW edge of basketball court) ---
	var sy := _shelter_deck_y(w)
	var smm := _rect_max_min_y(w, SHELTER_POS, SHELTER_X, SHELTER_Z, 4.5, 3.2)
	var s_skirt := -(sy - smm.y + 0.85)
	var sxf := _sub_xf(_loc(SHELTER_POS, sy, y_ref), SHELTER_X, SHELTER_Z)

	# Concrete shelter patio slab & stone perimeter skirt
	_pillar_xf(st, sxf, -4.45, 4.45, s_skirt, -0.08, -3.05, 3.05, STONE_DARK, F_STONE, 0.12)
	_box_xf(st, sxf, -4.52, 4.52, -0.10, 0.0, -3.12, 3.12, CONCRETE, F_STONE, 0.05, false)

	# 6 stacked-fieldstone base piers, cast caps, heavy cedar posts & timber knee braces
	for px: float in [-3.95, 0.0, 3.95]:
		for pz: float in [-2.55, 2.55]:
			_box_xf(st, sxf, px - 0.32, px + 0.32, 0.0, 0.96, pz - 0.32, pz + 0.32, STONE_WARM, F_STONE, 0.3, false)
			_box_xf(st, sxf, px - 0.38, px + 0.38, 0.96, 1.06, pz - 0.38, pz + 0.38, CONCRETE_CAP, F_STONE, 0.0, false)
			_pillar_xf(st, sxf, px - 0.11, px + 0.11, 1.06, 2.86, pz - 0.11, pz + 0.11, CEDAR, F_MATTE, 0.0)
		# Cross tie beam & king post at each bent
		_beam_xf(st, sxf, Vector3(px, 2.78, -2.58), Vector3(px, 2.78, 2.58), 0.18, CEDAR_DARK, F_MATTE)
		_pillar_xf(st, sxf, px - 0.08, px + 0.08, 2.84, 4.35, -0.08, 0.08, CEDAR_DARK, F_MATTE, 0.0)
	# Longitudinal cedar eave header beams & diagonal corner knee braces
	for pz: float in [-2.55, 2.55]:
		_beam_xf(st, sxf, Vector3(-4.25, 2.78, pz), Vector3(4.25, 2.78, pz), 0.18, CEDAR_DARK, F_MATTE)
		_beam_xf(st, sxf, Vector3(-3.95, 2.15, pz), Vector3(-3.25, 2.78, pz), 0.10, CEDAR_DARK, F_MATTE)
		_beam_xf(st, sxf, Vector3(3.95, 2.15, pz), Vector3(3.25, 2.78, pz), 0.10, CEDAR_DARK, F_MATTE)
	# Dark forest-green standing-seam gabled roof (ridge along X) + 2 warm hanging lanterns
	_gable_roof_x(st, sxf, -4.85, 4.85, 2.74, 4.52, 3.45, 0.14, ROOF_GREEN, CEDAR_SOFFIT)
	for lx: float in [-1.85, 1.85]:
		_box_xf(st, sxf, lx - 0.14, lx + 0.14, 2.52, 2.74, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.4, true)
	# 2 heavy-cedar picnic tables inside shelter + black charcoal park grill just outside east corner
	_picnic_table(st, sxf, -1.85, 0.0, 2.05)
	_picnic_table(st, sxf, 1.85, 0.0, 2.05)
	_pillar_xf(st, sxf, 5.15, 5.25, -0.45, 0.92, -0.05, 0.05, STEEL_BLACK, F_METAL, 0.0)
	_box_xf(st, sxf, 4.92, 5.48, 0.92, 1.18, -0.26, 0.26, STEEL_BLACK, F_METAL, 0.0, true)

	# --- B. Shaded Yellow-and-Green Playground (exact 2024 ortho spot, OSM node 11793996697) ---
	# Terrain-conforming warm sand octagon pad + dark-timber safety edging curb
	var pc_v := _pt_ground(w, PLAY_POS, y_ref, 0.05)
	for i in 8:
		var a0 := float(i) * TAU / 8.0
		var a1 := float(i + 1) * TAU / 8.0
		var w0 := PLAY_POS + Vector2(cos(a0), sin(a0)) * 6.8
		var w1 := PLAY_POS + Vector2(cos(a1), sin(a1)) * 6.8
		var p0 := _pt_ground(w, w0, y_ref, 0.05)
		var p1 := _pt_ground(w, w1, y_ref, 0.05)
		_tri_world(st, pc_v, p1, p0, SAND_WARM, F_MATTE)
		_beam_world(st, p0 + Vector3.UP * 0.10, p1 + Vector3.UP * 0.10, 0.22, CEDAR_DARK, F_MATTE)

	var ply := _gy(w, PLAY_POS)
	var plxf := _sub_xf(_loc(PLAY_POS, ply, y_ref), PLAY_X, PLAY_Z)
	# Sunny-yellow & forest-green climbing playhouse tower (matches bright yellow ortho silhouette!)
	for px: float in [-1.55, 0.0, 1.55]:
		for pz: float in [-1.05, 1.05]:
			var top_h := 3.25 if px >= -0.1 else 2.25
			_pillar_xf(st, plxf, px - 0.07, px + 0.07, -0.55, top_h, pz - 0.07, pz + 0.07, PLAY_GREEN, F_METAL, 0.0)
	_box_xf(st, plxf, -1.55, 0.02, 1.08, 1.20, -1.05, 1.05, PLAY_YELLOW, F_MATTE, 0.0, true)
	_box_xf(st, plxf, -0.02, 1.55, 1.72, 1.84, -1.05, 1.05, PLAY_YELLOW, F_MATTE, 0.0, true)
	_box_xf(st, plxf, -0.02, 1.55, 1.84, 2.52, -1.08, -0.98, PLAY_TEAL, F_MATTE, 0.0, false)
	_box_xf(st, plxf, -0.02, 1.55, 1.84, 2.52, 0.98, 1.08, PLAY_CORAL, F_MATTE, 0.0, false)
	# Peaked sunny-yellow & forest-green pyramid canopy roof over upper play deck
	var p_apex := plxf * Vector3(0.76, 3.92, 0.0)
	var pc := [
		plxf * Vector3(-0.18, 3.20, -1.28), plxf * Vector3(1.72, 3.20, -1.28),
		plxf * Vector3(1.72, 3.20, 1.28), plxf * Vector3(-0.18, 3.20, 1.28),
	]
	for i in 4:
		var q0: Vector3 = pc[i]
		var q1: Vector3 = pc[(i + 1) % 4]
		_tri_world(st, p_apex, q1, q0, PLAY_YELLOW if i % 2 == 0 else PLAY_GREEN, F_MATTE)
	# Bright sunny-yellow chute slide descending ESE + teal climbing ramp descending west
	_slide_xf(st, plxf, Vector3(1.55, 1.78, 0.0), Vector3(4.25, 0.10, 0.0), 0.72, PLAY_YELLOW)
	_slide_xf(st, plxf, Vector3(-1.55, 1.14, 0.0), Vector3(-3.05, 0.06, 0.0), 0.78, PLAY_TEAL)

	# A-frame 2-bay swing set beside tower + shaded parent bench
	var sw_xf := plxf * Transform3D(Basis(Vector3.UP, 0.35), Vector3(3.6, 0.0, -3.3))
	for ex: float in [-1.65, 1.65]:
		_beam_xf(st, sw_xf, Vector3(ex, -0.4, -0.95), Vector3(ex, 2.48, 0.0), 0.09, STEEL_BLACK, F_METAL)
		_beam_xf(st, sw_xf, Vector3(ex, -0.4, 0.95), Vector3(ex, 2.48, 0.0), 0.09, STEEL_BLACK, F_METAL)
	_beam_xf(st, sw_xf, Vector3(-1.75, 2.48, 0.0), Vector3(1.75, 2.48, 0.0), 0.10, PLAY_GREEN, F_METAL)
	for sx: float in [-0.65, 0.65]:
		_quad_xf(st, sw_xf, Vector3(sx - 0.24, 2.46, 0.0), Vector3(sx - 0.20, 2.46, 0.0), Vector3(sx - 0.20, 0.56, 0.0), Vector3(sx - 0.24, 0.56, 0.0), Vector3.BACK, ALUMINUM, F_METAL, 0.0)
		_quad_xf(st, sw_xf, Vector3(sx + 0.20, 2.46, 0.0), Vector3(sx + 0.24, 2.46, 0.0), Vector3(sx + 0.24, 0.56, 0.0), Vector3(sx + 0.20, 0.56, 0.0), Vector3.BACK, ALUMINUM, F_METAL, 0.0)
		_box_xf(st, sw_xf, sx - 0.25, sx + 0.25, 0.50, 0.57, -0.10, 0.10, PLAY_CORAL, F_MATTE, 0.0, true)
	_park_bench(st, plxf * Transform3D(Basis(Vector3.UP, PI), Vector3(-0.4, 0.02, 4.9)))

	# --- C. "GATEWAY PARK • TRAVELERS REST" Stacked-Stone & Timber Welcome Monument Sign ---
	var my := _gy(w, MON_POS)
	var mxf := _sub_xf(_loc(MON_POS, my, y_ref), MON_X, MON_Z)
	# Concrete plaza apron & stacked Piedmont fieldstone monument base + twin end piers
	_box_xf(st, mxf, -4.05, 5.25, -0.95, 0.06, -1.25, 1.35, CONCRETE, F_STONE, 0.06, false)
	_box_xf(st, mxf, -2.85, 2.85, -0.75, 0.92, -0.36, 0.36, STONE_WARM, F_STONE, 0.22, false)
	_box_xf(st, mxf, -2.92, 2.92, 0.92, 1.04, -0.44, 0.44, CONCRETE_CAP, F_STONE, 0.04, false)
	for px: float in [-2.85, 2.85]:
		_box_xf(st, mxf, px - 0.44, px + 0.44, -0.75, 1.38, -0.48, 0.48, STONE_WARM, F_STONE, 0.35, false)
		_box_xf(st, mxf, px - 0.52, px + 0.52, 1.38, 1.50, -0.56, 0.56, CONCRETE_CAP, F_STONE, 0.04, false)
		_pillar_xf(st, mxf, px - 0.12, px + 0.12, 1.50, 2.86, -0.12, 0.12, CEDAR_DARK, F_MATTE, 0.0)
	# Rich forest-green framed park monument signboard + mini gabled standing-seam metal roof
	_box_xf(st, mxf, -2.72, 2.72, 1.08, 2.66, -0.16, 0.16, SIGN_GREEN, F_MATTE, 0.0, true)
	_box_xf(st, mxf, -2.78, 2.78, 2.62, 2.76, -0.22, 0.22, CEDAR, F_MATTE, 0.0, true)
	_gable_roof_x(st, mxf, -3.38, 3.38, 2.76, 3.42, 0.88, 0.11, ROOF_GREEN, CEDAR_SOFFIT)
	# Warm monument uplights facing Center Street (+Z) & 3 cyclist bike rack hoops on east pad
	for ux: float in [-1.55, 1.55]:
		_box_xf(st, mxf, ux - 0.13, ux + 0.13, 0.06, 0.20, 0.78, 0.96, LAMP_WARM, F_LAMP, 0.3, false)
	for i in 2:
		_bike_hoop(st, mxf, 3.75 + float(i) * 0.85, 0.06, 0.0)

	# Crisp double-sided Welcome Monument Label3D signage (front faces Center St +Z, back faces Park -Z)
	_label_xf(root, mxf, "GATEWAY PARK", Vector3(0.0, 2.18, 0.18), Basis.IDENTITY, 4.85, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 5, TEXT_DARK)
	_label_xf(root, mxf, "TRAVELERS REST  •  SC", Vector3(0.0, 1.66, 0.18), Basis.IDENTITY, 3.85, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, mxf, "BIKE PARK  •  COURTS  •  TRAILS", Vector3(0.0, 1.30, 0.18), Basis.IDENTITY, 4.10, SIGN_CREAM, FONTS.bold(), SIGN_NEAR, 2, TEXT_DARK)
	_label_xf(root, mxf, "GATEWAY PARK", Vector3(0.0, 2.18, -0.18), Basis(Vector3.UP, PI), 4.85, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 5, TEXT_DARK)
	_label_xf(root, mxf, "TRAVELERS REST", Vector3(0.0, 1.62, -0.18), Basis(Vector3.UP, PI), 3.25, SIGN_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)

	# --- D. Multipurpose Field Twin Goals & SE Sideline Aluminum Bleachers (2024 ortho) ---
	_soccer_goal(st, _sub_xf(_loc(GOAL_N_POS, _gy(w, GOAL_N_POS), y_ref), FIELD_X, FIELD_Z))
	_soccer_goal(st, _sub_xf(_loc(GOAL_S_POS, _gy(w, GOAL_S_POS), y_ref), -FIELD_X, -FIELD_Z))
	var bl_xf := _sub_xf(_loc(BLEACH_POS, _gy(w, BLEACH_POS), y_ref), FIELD_Z, -FIELD_X) # faces WNW into field
	_bleacher_3tier(st, bl_xf, 14.8)


# ==============================================================================
# SHARED PARK FURNITURE & ARCHITECTURAL PRIMITIVES
# ==============================================================================

static func _light_pole(st: SurfaceTool, xf: Transform3D, height: float, bar_w: float) -> void:
	_box_xf(st, xf, -0.22, 0.22, -0.65, 0.45, -0.22, 0.22, CONCRETE, F_STONE, 0.0, false)
	_pillar_xf(st, xf, -0.09, 0.09, 0.45, height, -0.09, 0.09, STEEL_BLACK, F_METAL, 0.0)
	_box_xf(st, xf, -bar_w, bar_w, height - 0.14, height + 0.02, -0.08, 0.08, STEEL_BLACK, F_METAL, 0.0, false)
	for lx: float in [-bar_w * 0.58, bar_w * 0.58]:
		_box_xf(st, xf, lx - 0.20, lx + 0.20, height - 0.34, height - 0.08, -0.12, 0.18, STEEL_BLACK, F_METAL, 0.0, false)
		_quad_xf(st, xf, Vector3(lx - 0.17, height - 0.10, 0.19), Vector3(lx + 0.17, height - 0.10, 0.19),
			Vector3(lx + 0.17, height - 0.32, 0.19), Vector3(lx - 0.17, height - 0.32, 0.19), Vector3.BACK, LAMP_WARM, F_LAMP, 0.4)


static func _picnic_table(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, length: float) -> void:
	var hl := length * 0.5
	_box_xf(st, xf, cx - hl, cx + hl, 0.72, 0.79, cz - 0.40, cz + 0.40, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, xf, cx - hl, cx + hl, 0.42, 0.48, cz - 0.80, cz - 0.52, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, xf, cx - hl, cx + hl, 0.42, 0.48, cz + 0.52, cz + 0.80, CEDAR, F_MATTE, 0.0, false)
	for lx: float in [cx - hl + 0.32, cx + hl - 0.32]:
		_pillar_xf(st, xf, lx - 0.06, lx + 0.06, 0.0, 0.72, cz - 0.70, cz + 0.70, CEDAR_DARK, F_MATTE, 0.0)


static func _park_bench(st: SurfaceTool, xf: Transform3D) -> void:
	_box_xf(st, xf, -0.92, 0.92, 0.42, 0.49, -0.22, 0.22, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, xf, -0.92, 0.92, 0.56, 0.86, -0.25, -0.18, CEDAR_DARK, F_MATTE, 0.0, false)
	for lx: float in [-0.74, 0.74]:
		_pillar_xf(st, xf, lx - 0.05, lx + 0.05, -0.15, 0.45, -0.20, 0.20, STEEL_BLACK, F_METAL, 0.0)


static func _bike_hoop(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float) -> void:
	_quad_xf(st, xf, Vector3(cx, y0 + 0.80, cz - 0.34), Vector3(cx, y0 + 0.80, cz - 0.27), Vector3(cx, y0, cz - 0.27), Vector3(cx, y0, cz - 0.34), Vector3.RIGHT, STEEL_BLACK, F_METAL, 0.0)
	_quad_xf(st, xf, Vector3(cx, y0 + 0.80, cz + 0.27), Vector3(cx, y0 + 0.80, cz + 0.34), Vector3(cx, y0, cz + 0.34), Vector3(cx, y0, cz + 0.27), Vector3.RIGHT, STEEL_BLACK, F_METAL, 0.0)
	_box_xf(st, xf, cx - 0.032, cx + 0.032, y0 + 0.76, y0 + 0.83, cz - 0.34, cz + 0.34, STEEL_BLACK, F_METAL, 0.0, true)


static func _bleacher_3tier(st: SurfaceTool, xf: Transform3D, length: float) -> void:
	var hl := length * 0.5
	for i in 3:
		var y_seat := 0.46 + float(i) * 0.40
		var z_seat := 0.95 - float(i) * 0.72
		_box_xf(st, xf, -hl, hl, y_seat - 0.06, y_seat, z_seat - 0.24, z_seat + 0.24, ALUMINUM, F_METAL, 0.0, false)
	for sx: float in [-hl + 0.55, 0.0, hl - 0.55]:
		_beam_xf(st, xf, Vector3(sx, -0.35, 1.05), Vector3(sx, 1.24, -0.65), 0.10, STEEL_BLACK, F_METAL)
		_pillar_xf(st, xf, sx - 0.05, sx + 0.05, -0.45, 1.24, -0.68, -0.58, STEEL_BLACK, F_METAL, 0.0)


static func _soccer_goal(st: SurfaceTool, xf: Transform3D) -> void:
	# Regulation crisp white goalpost frame + angled back stanchions (28 tris)
	for sx: float in [-3.4, 3.4]:
		_pillar_xf(st, xf, sx - 0.065, sx + 0.065, -0.35, 2.38, -0.065, 0.065, LINE_WHITE, F_METAL, 0.0)
		_beam_xf(st, xf, Vector3(sx, 2.34, 0.0), Vector3(sx, 0.0, -1.65), 0.06, LINE_WHITE, F_METAL)
	_beam_xf(st, xf, Vector3(-3.45, 2.36, 0.0), Vector3(3.45, 2.36, 0.0), 0.13, LINE_WHITE, F_METAL)
	_beam_xf(st, xf, Vector3(-3.45, 0.06, -1.65), Vector3(3.45, 0.06, -1.65), 0.08, LINE_WHITE, F_METAL)


static func _slide_xf(st: SurfaceTool, xf: Transform3D, p0: Vector3, p1: Vector3, width: float, col: Color) -> void:
	var d := p1 - p0
	var horiz := Vector3(d.x, 0.0, d.z).normalized()
	var side := Vector3(-horiz.z, 0.0, horiz.x) * (width * 0.5)
	var n := (p1 - p0).cross(side).normalized()
	if n.y < 0.0:
		n = -n
	_quad_xf(st, xf, p0 - side, p1 - side, p1 + side, p0 + side, n, col, F_MATTE, 0.0)
	_beam_xf(st, xf, p0 - side + Vector3.UP * 0.12, p1 - side + Vector3.UP * 0.12, 0.11, col, F_MATTE)
	_beam_xf(st, xf, p0 + side + Vector3.UP * 0.12, p1 + side + Vector3.UP * 0.12, 0.11, col, F_MATTE)


## Gable roof with ridge along local X spanning x0..x1, sloping down to z = ±half_z.
static func _gable_roof_x(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y_eave: float, y_ridge: float,
		half_z: float, thick: float, top_col: Color, soffit_col: Color) -> void:
	var off := Vector3(0.0, -thick, 0.0)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(x0, y_ridge, 0.0)
		var b := Vector3(x1, y_ridge, 0.0)
		var c := Vector3(x1, y_eave, s * half_z)
		var d := Vector3(x0, y_eave, s * half_z)
		var n := (b - a).cross(d - a).normalized()
		if n.y < 0.0:
			n = -n
			_quad_xf(st, xf, a, d, c, b, n, top_col, F_METAL, 0.1)
			_quad_xf(st, xf, b + off, c + off, d + off, a + off, -n, soffit_col, F_MATTE, 0.0)
		else:
			_quad_xf(st, xf, a, b, c, d, n, top_col, F_METAL, 0.1)
			_quad_xf(st, xf, d + off, c + off, b + off, a + off, -n, soffit_col, F_MATTE, 0.0)
	_box_xf(st, xf, x0 - 0.04, x1 + 0.04, y_ridge - 0.04, y_ridge + 0.09, -0.14, 0.14, ROOF_RIB, F_METAL, 0.0, false)


## Gable roof with ridge along local Z spanning z0..z1, sloping down to x = ±half_x.
static func _gable_roof_z(st: SurfaceTool, xf: Transform3D, z0: float, z1: float, y_eave: float, y_ridge: float,
		half_x: float, thick: float, top_col: Color, soffit_col: Color) -> void:
	var off := Vector3(0.0, -thick, 0.0)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(0.0, y_ridge, z0)
		var b := Vector3(0.0, y_ridge, z1)
		var c := Vector3(s * half_x, y_eave, z1)
		var d := Vector3(s * half_x, y_eave, z0)
		var n := (b - a).cross(d - a).normalized()
		if n.y < 0.0:
			n = -n
			_quad_xf(st, xf, a, d, c, b, n, top_col, F_METAL, 0.1)
			_quad_xf(st, xf, b + off, c + off, d + off, a + off, -n, soffit_col, F_MATTE, 0.0)
		else:
			_quad_xf(st, xf, a, b, c, d, n, top_col, F_METAL, 0.1)
			_quad_xf(st, xf, d + off, c + off, b + off, a + off, -n, soffit_col, F_MATTE, 0.0)
	_box_xf(st, xf, -0.15, 0.15, y_ridge - 0.04, y_ridge + 0.09, z0 - 0.04, z1 + 0.04, ROOF_RIB, F_METAL, 0.0, false)


static func _ramp_deck_world(st: SurfaceTool, a: Vector3, b: Vector3, half_side: Vector3, thick: float,
		top_col: Color, side_col: Color) -> void:
	var n := (b - a).cross(half_side).normalized()
	if n.y < 0.0:
		n = -n
	var off := Vector3(0.0, -thick, 0.0)
	_quad_world(st, a - half_side, b - half_side, b + half_side, a + half_side, n, top_col, F_MATTE, 0.0)
	_quad_world(st, a - half_side, b - half_side, b - half_side + off, a - half_side + off, -half_side.normalized(), side_col, F_MATTE, 0.0)
	_quad_world(st, b + half_side, a + half_side, a + half_side + off, b + half_side + off, half_side.normalized(), side_col, F_MATTE, 0.0)


# ==============================================================================
# LOW-LEVEL MESH & LABEL3D HELPERS
# ==============================================================================

static func _pt_ground(w, wp: Vector2, y_ref: float, lift: float) -> Vector3:
	return Vector3(wp.x - ORIGIN.x, _gy(w, wp) - y_ref + lift, wp.y - ORIGIN.y)


static func _line_ground(w, st: SurfaceTool, a2: Vector2, b2: Vector2, width: float, y_ref: float, lift: float, col: Color) -> void:
	var d := (b2 - a2).normalized()
	var s := Vector2(-d.y, d.x) * (width * 0.5)
	_ribbon_quad(st,
		_pt_ground(w, a2 - s, y_ref, lift), _pt_ground(w, b2 - s, y_ref, lift),
		_pt_ground(w, b2 + s, y_ref, lift), _pt_ground(w, a2 + s, y_ref, lift), col)


static func _label_xf(root: Node3D, xf: Transform3D, text: String, local_pos: Vector3, local_basis: Basis,
		width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := TEXT_DARK) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 96
	var widest := 1.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	l.pixel_size = width_m / widest
	l.modulate = col
	l.outline_modulate = outline_col
	l.outline_size = outline
	l.shaded = false
	l.double_sided = false
	l.transform = Transform3D(xf.basis * local_basis, xf * local_pos)
	l.visibility_range_end = far
	root.add_child(l)
	return l


static func _disk_up_xf(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, r: float, sides: int, y: float, col: Color) -> void:
	var c := Vector3(cx, y, cz)
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		_tri_xf(st, xf, c, Vector3(cx + cos(a1) * r, y, cz + sin(a1) * r), Vector3(cx + cos(a0) * r, y, cz + sin(a0) * r), Vector3.UP, col, F_MATTE, 0.0)


static func _ring_up_xf(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, r0: float, r1: float, sides: int, y: float, col: Color) -> void:
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var p0 := Vector3(cx + cos(a0) * r0, y, cz + sin(a0) * r0)
		var p1 := Vector3(cx + cos(a1) * r0, y, cz + sin(a1) * r0)
		var q1 := Vector3(cx + cos(a1) * r1, y, cz + sin(a1) * r1)
		var q0 := Vector3(cx + cos(a0) * r1, y, cz + sin(a0) * r1)
		_quad_xf(st, xf, p0, p1, q1, q0, Vector3.UP, col, F_MATTE, 0.0)


static func _strip_up_xf(st: SurfaceTool, xf: Transform3D, p0: Vector2, p1: Vector2, width: float, y: float, col: Color) -> void:
	var d := (p1 - p0).normalized()
	var s := Vector2(-d.y, d.x) * (width * 0.5)
	_quad_xf(st, xf,
		Vector3(p0.x - s.x, y, p0.y - s.y), Vector3(p1.x - s.x, y, p1.y - s.y),
		Vector3(p1.x + s.x, y, p1.y + s.y), Vector3(p0.x + s.x, y, p0.y + s.y), Vector3.UP, col, F_MATTE, 0.0)


static func _beam_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	_beam_world(st, xf * a, xf * b, thick, col, fin)


static func _beam_world(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var dir := d / length
	var side := Vector3.UP.cross(dir)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT.cross(dir)
	side = side.normalized() * (thick * 0.5)
	var up := dir.cross(side).normalized() * (thick * 0.5)
	_quad_world(st, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_quad_world(st, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_quad_world(st, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_quad_world(st, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _pillar_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_xf(st, xf, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, fin, seed)
	_quad_xf(st, xf, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, fin, seed)


static func _box_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float, with_bottom := false) -> void:
	_pillar_xf(st, xf, x0, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_xf(st, xf, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, fin, seed)
	if with_bottom:
		_quad_xf(st, xf, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col, fin, seed)


static func _quad_up_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y: float, col: Color, fin: float, seed: float) -> void:
	_quad_xf(st, xf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


static func _ribbon_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(d - a)
	if n.length_squared() < 1e-8:
		n = Vector3.UP
	else:
		n = n.normalized()
		if n.y < 0.0:
			n = -n
			_quad_world(st, a, d, c, b, n, col, F_MATTE, 0.0)
			return
	_quad_world(st, a, b, c, d, n, col, F_MATTE, 0.0)


static func _tri_world(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, fin: float) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-8:
		n = Vector3.UP
	else:
		n = n.normalized()
		if n.y < 0.0:
			n = -n
			var tmp := b
			b = c
			c = tmp
	var uv2 := Vector2(fin / 16.0, 0.0)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(c)


static func _tri_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(xf * b)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(xf * c)


static func _quad_xf(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	_quad_world(st, xf * tl, xf * tr, xf * br, xf * bl, (xf.basis * normal).normalized(), col, fin, seed)


static func _quad_world(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
