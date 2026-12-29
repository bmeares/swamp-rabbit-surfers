extends RefCounted
## Paris Mountain State Park — Lake Placid Historic 1930s CCC District (Greenville, SC).
## National Register of Historic Places district (NRIS #98000416, SCDAH S10817723049),
## built 1935-1937 by Civilian Conservation Corps Company 4451 around Lake Placid
## (originally 1898 Greenville Water System Reservoir #2, `world.water[190]`).
##
## Features (every structure aligned to Greenville County 2024 orthophoto & WGS84 TM OSM):
##   1. 1936 CCC Bathhouse / Park Center (OSM way/40253820) at (2867.34, -9064.96):
##      - Perched on the wooded south hillside (+9.3 m above Lake Placid) with deep
##        rubble-granite foundations extending below grade on the mountain slope.
##      - 1936 Main East Hall + 1945 open covered breezeway + West Concession/Restroom wing,
##        clad in warm rusty-brown & charcoal native Paris Mountain fieldstone masonry,
##        weathered dark wood-shake gable walls with slatted ridge vents, dark architectural
##        shingle lateral gable roof sweeping continuously over the deep lake-facing porch,
##        9 massive chunky rough-cut granite porch columns, low rubble-stone porch parapet,
##        recessed multi-pane timber-mullioned windows, stone chimney, warm CCC porch lanterns,
##        twin symmetrical granite hillside staircases descending to a rubble-stone beach
##        retaining wall, and the covered cedar Lake Placid trailhead/beach kiosk (way/40253840).
##   2. Lake Placid Swimming Beach, Wooden Boat/Kayak Pier, Rental Shed & Swim Platform:
##      - Curved golden-sand & Piedmont red-clay swimming strand (way/40253854) with cedar
##        beach chairs and white swim-area buoy line (way/40253856).
##      - 26 m NE Kayak & Pedal-Boat Launch Pier (lake_y + 0.45 m) with deep timber pilings,
##        entry ramp, and moored sky-blue kayaks & pedal boats along the real orthophoto edge.
##      - 14.1 m NW Swimming/Viewing Pier (lake_y + 0.45 m) with timber railing & white
##        wooden lifeguard watch stand.
##      - Dark-timber Boat Rental Shed at (2872.0, -9112.5) and heavy-timber Canoe & Kayak
##        Rack holding bright red canoes & orange/yellow kayaks.
##      - Offshore Floating Wooden Swim Platform (way/40253855) at (2848.59, -9145.53) on
##        white float drums with corner bollards and swim ladder.
##   3. Historic Lake Placid Stone Dam D-1399 & Spillway Cascade (way/40253849 / way/38243900):
##      - 58.2 m battered cyclopaean granite block dam spanning the NE cove from
##        (3127.4, -9234.3) to (3172.9, -9198.1), dropping ~7 m into Mountain Creek gorge.
##      - Walkable NW & SE granite crest walkways (lake_y + 0.92 m) with parapet coping &
##        timber safety rails flanking the 16.4 m recessed central spillway weir.
##      - Animated glistening waterfall sheet (court_square.gdshader F_CASCADE) cascading down
##        the battered stone chute into a rippling tailrace splash pool, spanned below by the
##        16.1 m Lake Placid Trail wooden footbridge (way/40253863).
##   4. CCC Stone-and-Timber Picnic Shelter #1 (OSM way/40181917, NRHP S-1) at (3144.45, -9081.41):
##      - Iconic T-shaped lakeside pavilion overlooking the SE cove with brick floor, projecting
##        rubble-stone hearth alcove & arched outdoor fireplace chimney, squared dark log
##        columns on stone plinths, cross-gabled shingle roof, timber trusses & picnic tables.
##   5. CCC Stone-and-Timber Picnic Shelter #3 (OSM way/40181934) at (2766.07, -8881.15):
##      - 30.1 m x 12.6 m historic CCC group picnic pavilion beside the athletic field &
##        trailhead with walkable stone-skirted slab, 12 chunky rubble-stone piers, timber
##        king-post trusses, south exterior stone fireplace chimney, and 6 timber picnic tables.
##   6. Rustic Carved Wooden SC State Parks Entry Sign, Parking Info Kiosk & West Cove Pier:
##      - Stacked-stone & heavy-timber "PARIS MOUNTAIN STATE PARK • LAKE PLACID • EST. 1935"
##        entry sign along the Park Center approach, Lake Placid parking info board
##        (node/484114875), and West Cove timber footbridge (way/40253859) + fishing pier
##        (way/40253857).
##
## Primary sources:
## - Greenville County GIS 2024 Orthophoto (ORTHO2024MDS):
##     Wide Lake Placid:
##       https://www.gcgis.org/arcgisim/rest/services/Imagery/ORTHO2024MDS/ImageServer/exportImage?bbox=-9169582.65419625%2C4153808.9272997123%2C-9168899.542334797%2C4154492.728822167&bboxSR=3857&imageSR=3857&size=1024,1024&format=jpg&f=image
##     Bathhouse & Swim Beach / Kayak Pier:
##       https://www.gcgis.org/arcgisim/rest/services/Imagery/ORTHO2024MDS/ImageServer/exportImage?bbox=-9169513.571216008%2C4153919.328306458%2C-9169269.824200163%2C4154164.0275071035&bboxSR=3857&imageSR=3857&size=1024,1024&format=jpg&f=image
##     Dam D-1399 & Shelter #1:
##       https://www.gcgis.org/arcgisim/rest/services/Imagery/ORTHO2024MDS/ImageServer/exportImage?bbox=-9169123.680967549%2C4153980.3974052924%2C-9168928.650581837%2C4154249.5846468667&bboxSR=3857&imageSR=3857&size=1024,1024&format=jpg&f=image
## - South Carolina State Parks (https://southcarolinaparks.com/paris-mountain)
## - SC Picture Project archival photography of 1936 Bathhouse, Dam & Lake Placid
##   (https://www.scpictureproject.org/greenville-county/paris-mountain-state-park.html)
## - National Register of Historic Places — Paris Mountain State Park Historic District
##   (NRIS #98000416, SCDAH S10817723049)
## - OpenStreetMap ways 40253820, 40253840, 40253854-40253859, 40253849, 38243900,
##   40253863, 40181917, 40181934 & game/data/world.json water[190]
##
## One joined indexed opaque SurfaceTool mesh (<= 4,000 tris) using court_square.gdshader
## plus distance-culled Label3D park signage and solid walkable BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

# Landmark anchor matching landmarks.json ("paris_mountain_state_park")
const ORIGIN := Vector2(2944.9, -9192.5)
# Exact first shoreline vertex of world.water[190] used as terrain.lake_levels cache key
const LAKE_KEY_PT := Vector2(2723.9, -9089.4)
const LAKE_LEVEL_FALLBACK := 25.424

const ARCH_RANGE := 950.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 160.0
const SIGN_CLOSE := 70.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_WATER := 15.0
const F_CASCADE := 16.0

# Right-handed orthonormal 2D frames (det = ax.x * az.y - ax.y * az.x = +1)
# 1. 1936 CCC Bathhouse / Park Center (way/40253820): +X = ENE along facade, -Z = NNW toward Lake Placid
const BATH_POS := Vector2(2867.34, -9064.96)
const BATH_X := Vector2(0.97256, -0.23266)
const BATH_Z := Vector2(0.23266, 0.97256)

# 2A. NE Kayak & Pedal-Boat Launch Pier along water[190] pt[66]->pt[65]: +X = SE along slips, -Z = NE into lake
const KAYAK_TIP := Vector2(2869.3, -9130.0)
const KAYAK_X := Vector2(0.84862, 0.52901)
const KAYAK_Z := Vector2(-0.52901, 0.84862)

# 2B. NW Swimming / Viewing Pier along water[190] pt[67]->pt[66]: +X = ENE toward point tip, -Z = NNW into swim area
const SWIM_BASE := Vector2(2856.6, -9123.8)
const SWIM_X := Vector2(0.89863, -0.43870)
const SWIM_Z := Vector2(0.43870, 0.89863)

# 2C. Boat Rental Shed & Canoe Rack on the grassy point (orthophoto verified)
const SHED_POS := Vector2(2872.0, -9112.5)
const RACK_POS := Vector2(2863.8, -9116.4)

# 2D. Offshore Floating Wooden Swim Platform (way/40253855)
const FLOAT_POS := Vector2(2848.59, -9145.53)
const FLOAT_X := Vector2(0.93081, -0.36551)
const FLOAT_Z := Vector2(0.36551, 0.93081)

# 3A. Historic Lake Placid Stone Dam D-1399 (way/40253849): +X = SE along dam crest, +Z = SW reservoir, -Z = NE spillway drop
const DAM_POS := Vector2(3150.15, -9216.20)
const DAM_X := Vector2(0.78254, 0.62260)
const DAM_Z := Vector2(-0.62260, 0.78254)

# 3B. Downstream Lake Placid Trail Wooden Footbridge (way/40253863) below spillway
const DAM_BR_POS := Vector2(3157.71, -9228.34)
const DAM_BR_X := Vector2(0.88412, 0.46725)
const DAM_BR_Z := Vector2(-0.46725, 0.88412)

# 4. CCC Stone-and-Timber Picnic Shelter #1 (way/40181917, NRHP S-1): +X = NE, -Z = NW overlooking Lake Placid SE cove
const S1_POS := Vector2(3144.45, -9081.41)
const S1_X := Vector2(0.68607, -0.72754)
const S1_Z := Vector2(0.72754, 0.68607)

# 5. CCC Stone-and-Timber Picnic Shelter #3 (way/40181934): +X = ENE toward Ball Field, +Z = SSE along 30.1 m length
const S3_POS := Vector2(2766.07, -8881.15)
const S3_X := Vector2(0.98090, -0.19454)
const S3_Z := Vector2(0.19454, 0.98090)

# 6A. Rustic SC State Parks Entry Sign along Park Center approach (+Z faces ENE toward arriving visitors)
const SIGN_POS := Vector2(2893.8, -9076.5)
const SIGN_X := Vector2(-0.23266, -0.97256)
const SIGN_Z := Vector2(0.97256, -0.23266)

# 6B. Lake Placid Parking Lot Trailhead Information Board (node/484114875)
const INFO_POS := Vector2(2916.67, -9005.31)
const INFO_X := Vector2(0.98000, -0.19900)
const INFO_Z := Vector2(0.19900, 0.98000)

# 6C. West Cove Wooden Footbridge (way/40253859) & Fishing Pier (way/40253857)
const WEST_BR_POS := Vector2(2764.72, -9108.35)
const WEST_BR_X := Vector2(0.78508, 0.61940)
const WEST_BR_Z := Vector2(-0.61940, 0.78508)
const WEST_PIER_POS := Vector2(2760.30, -9120.85)
const WEST_PIER_X := Vector2(0.58000, -0.81462)
const WEST_PIER_Z := Vector2(0.81462, 0.58000)

# Defensive replaced-footprint centroids (if future OSM extracts emit raw boxes here)
const REPLACED_CENTERS := [
	Vector2(2867.34, -9064.96), # 1936 Bathhouse / Park Center
	Vector2(3144.45, -9081.41), # CCC Shelter #1
	Vector2(2766.07, -8881.15), # CCC Shelter #3
]

# Authentic Paris Mountain State Park CCC palette (color-matched to primary-source photos)
const GRANITE_RUBBLE := Color("826752")   # Warm rusty-brown & gray Paris Mountain fieldstone
const GRANITE_DARK := Color("5b5046")     # Deep weathered charcoal-brown granite dam & plinths
const GRANITE_RUST := Color("73523b")     # Iron-oxide streaked native granite accent courses
const STONE_CAP := Color("a89f92")        # Dressed granite coping, steps, hearth slabs & parapet
const SHAKE_GABLE := Color("594e45")      # Weathered wood-shake gable siding
const ROOF_SHINGLE := Color("3e362f")     # Dark brown-gray cedar/architectural shingle roof
const ROOF_RIDGE := Color("2e2823")       # Dark ridge cap, bargeboard & fascia trim
const TIMBER_DARK := Color("4f3624")      # Heavy dark-stained CCC timber beams, posts & shed
const TIMBER_WARM := Color("8a613d")      # Weathered cedar pier planks, soffit & picnic tables
const DECK_LIGHT := Color("b49674")       # Sun-bleached wooden swim raft & pier top deck
const BRICK_FLOOR := Color("8c4d3b")      # Historic CCC brick floor in Shelter #1
const SAND_BEACH := Color("c9a476")       # Lake Placid golden sand swimming strand
const CLAY_RED := Color("a66342")         # Piedmont red-clay lakeside bank curb
const SIGN_BROWN := Color("4a3220")       # Classic SC State Parks carved wooden sign board
const SIGN_GOLD := Color("f0cf7b")        # Classic SC State Parks carved gold lettering
const TEXT_CREAM := Color("f6f0df")       # Cream subtitle typography
const TEXT_DARK := Color("1c1510")        # Label outline dark brown
const GLASS_WARM := Color("7c95a3")       # Multi-pane Bathhouse window glazing
const LAMP_WARM := Color("ffe094")        # Warm CCC porch & shelter lantern glow
const CASCADE_FOAM := Color("d6e6ec")     # Frothy white-silver spillway waterfall cascade
const CASCADE_POOL := Color("4e7a80")     # Rippling turquoise-slate spillway tailrace pool
const KAYAK_BLUE := Color("2c82b8")       # Iconic sky-blue moored pedal boats & kayaks
const KAYAK_RED := Color("c9382b")        # Crimson canoes on lakeside rack
const KAYAK_ORANGE := Color("e27a24")     # Bright tangerine kayaks on rack
const KAYAK_YELLOW := Color("e6b832")     # Sunny yellow kayaks on rack
const WHITE_PAINT := Color("eceae2")      # White swim raft drums, lifeguard stand & buoys
const IRON_DARK := Color("2c2f32")        # Wrought-iron hardware, firebox & park grills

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


static func _lake_y(src) -> float:
	var t = src.get("terrain") if src is Object and "terrain" in src else src
	if t != null and "lake_levels" in t:
		var key := str(LAKE_KEY_PT)
		if t.lake_levels.has(key):
			return float(t.lake_levels[key])
	return LAKE_LEVEL_FALLBACK


static func _bath_y(src) -> float:
	var yc := _gy(src, BATH_POS)
	var ysw := _gy(src, BATH_POS - BATH_X * 16.0 + BATH_Z * 5.0)
	return maxf(yc, ysw) + 0.55


static func _s1_y(src) -> float:
	var yc := _gy(src, S1_POS)
	var yse := _gy(src, S1_POS + S1_X * 4.5 + S1_Z * 2.5)
	return maxf(yc, (yc + yse) * 0.5) + 0.30


static func _s3_y(src) -> float:
	var yc := _gy(src, S3_POS)
	var yn := _gy(src, S3_POS - S3_Z * 12.0)
	var ys := _gy(src, S3_POS + S3_Z * 12.0)
	return maxf(yc, maxf(yn, ys)) + 0.25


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


## True inside the Lake Placid historic CCC park zone (Bathhouse, Beach, Dam, Shelters #1 & #3).
static func is_in_zone(cx: float, cz: float) -> bool:
	return cx >= 2720.0 and cx <= 3210.0 and cz >= -9310.0 and cz <= -8850.0


## Defensive guard replacing any generic OSM building footprint at Bathhouse or Shelters #1/#3.
static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 100.0:
			return true
	return false


## Tight tree-clearing polygons for world_builder lm_keep: clears procedural woodland
## trees off the 1936 Bathhouse & lakeside stairs, Swimming Beach & Kayak Pier point,
## Dam D-1399 & Spillway, Shelters #1 & #3, and Entry/Info signage while keeping the
## lush Paris Mountain forest canopy right up to the historic stone edges.
static func clearings() -> Array[PackedVector2Array]:
	return [
		_rect_ring(BATH_POS, BATH_X, BATH_Z, -22.5, 22.5, -26.5, 11.5),  # Bathhouse, porch, stairs & beach terrace
		_rect_ring(KAYAK_TIP, KAYAK_X, KAYAK_Z, -3.0, 29.0, -5.0, 24.0), # Kayak pier, boat shed, canoe rack & east beach
		_rect_ring(SWIM_BASE, SWIM_X, SWIM_Z, -58.0, 16.0, -4.0, 14.0),  # Curved sandy swim beach & NW swim pier
		_rect_ring(DAM_POS, DAM_X, DAM_Z, -32.0, 32.0, -21.0, 5.0),      # Dam D-1399, spillway waterfall & footbridge
		_rect_ring(S1_POS, S1_X, S1_Z, -9.0, 9.0, -7.0, 8.0),            # CCC Picnic Shelter #1 (SE cove)
		_rect_ring(S3_POS, S3_X, S3_Z, -9.5, 9.5, -18.5, 18.5),          # CCC Picnic Shelter #3 (ballfield)
		_rect_ring(SIGN_POS, SIGN_X, SIGN_Z, -4.5, 4.5, -3.5, 4.5),      # Park Center Entry Monument Sign
		_rect_ring(WEST_BR_POS, WEST_BR_X, WEST_BR_Z, -13.0, 13.0, -14.0, 5.0), # West cove bridge & fishing pier
	]


## Singular alias matching single-polygon landmark modules.
static func clearing() -> Array[PackedVector2Array]:
	return clearings()


static func _emit_box(sink, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var world_xf := xf.translated_local(center)
	if sink is StaticBody3D:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = world_xf
		sink.add_child(cs)
	else:
		sink._collide(shape, world_xf)


static func _emit_ramp(sink, xf: Transform3D, p0: Vector3, p1: Vector3, width: float, thick := 0.28) -> void:
	var d := p1 - p0
	var horiz := Vector2(d.x, d.z).length()
	var length := d.length() + 0.14
	if length < 0.05:
		return
	var yaw := atan2(d.x, d.z)
	var pitch := atan2(-d.y, horiz)
	var mid := (p0 + p1) * 0.5 + Vector3(0.0, -thick * 0.5, 0.0)
	var rxf := xf * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), mid)
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thick, length)
	if sink is StaticBody3D:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = rxf
		sink.add_child(cs)
	else:
		sink._collide(shape, rxf)


## Installs solid walkable colliders for the 1936 Bathhouse porch, breezeway & twin
## hillside staircases, Kayak & Swimming piers + ramps, Floating Swim Platform, Dam
## crest walkways & downstream trail footbridge, Shelters #1 & #3 slabs, West Cove
## footbridge/pier, and solid walls/columns/sheds.
static func reserve(w) -> void:
	_install_colliders(w, w)


static func _install_colliders(src, sink) -> void:
	var ly := _lake_y(src)

	# --- 1. 1936 CCC Bathhouse / Park Center ---
	var by := _bath_y(src)
	var bxf := _sub_xf(Vector3(BATH_POS.x, by, BATH_POS.y), BATH_X, BATH_Z)
	# Walkable continuous front stone porch & open 1945 breezeway floor
	_emit_box(sink, bxf, -19.8, 19.8, -0.40, 0.0, -8.75, -3.95)
	_emit_box(sink, bxf, -6.5, -2.0, -0.40, 0.0, -4.10, 5.45)
	# Twin smoothly walkable hillside staircases descending NNW from porch openings to beach terrace
	for sx: float in [-7.2, 4.8]:
		var foot_p := BATH_POS + BATH_X * sx - BATH_Z * 18.8
		var foot_dy := clampf(_gy(src, foot_p) - by + 0.06, -4.6, -1.2)
		_emit_ramp(sink, bxf, Vector3(sx, 0.0, -8.65), Vector3(sx, foot_dy, -18.8), 3.35, 0.34)
		# Flanking low stone stair cheek walls
		for side: float in [-1.85, 1.85]:
			_emit_ramp(sink, bxf, Vector3(sx + side, 0.65, -8.65), Vector3(sx + side, foot_dy + 0.65, -18.8), 0.38, 0.72)
	# Enclosed Main East Hall & West Concession/Restroom Wing walls
	_emit_box(sink, bxf, -2.15, 19.65, -4.4, 3.25, -4.15, 8.60)
	_emit_box(sink, bxf, -19.65, -6.35, -4.4, 3.25, -4.15, 5.30)
	# Overhead lateral gable roof slab (leaves porch & breezeway 0..2.95 m headroom open!)
	_emit_box(sink, bxf, -20.2, 20.2, 2.95, 6.55, -9.35, 9.25)
	# 9 chunky stone porch columns
	for px: float in [-19.1, -14.3, -9.5, -4.7, 0.1, 4.9, 9.7, 14.5, 19.1]:
		_emit_box(sink, bxf, px - 0.50, px + 0.50, -3.6, 3.00, -8.72, -7.72)
	# Low front porch stone parapet sections (leaving both 3.5 m stair mouths open!)
	_emit_box(sink, bxf, -19.1, -9.05, -3.2, 0.74, -8.70, -8.24)
	_emit_box(sink, bxf, -5.35, 2.95, -3.2, 0.74, -8.70, -8.24)
	_emit_box(sink, bxf, 6.65, 19.1, -3.2, 0.74, -8.70, -8.24)
	# Hillside beach retaining wall & Lake Placid trailhead bulletin kiosk
	var ky := _gy(src, BATH_POS - BATH_Z * 23.6) - by
	_emit_box(sink, bxf, -16.8, -2.2, ky - 1.4, ky + 0.95, -24.1, -23.1)
	_emit_box(sink, bxf, 2.2, 14.8, ky - 1.4, ky + 0.95, -24.1, -23.1)
	_emit_box(sink, bxf, -1.6, 1.6, ky - 0.6, ky + 2.65, -24.8, -23.4)

	# --- 2. Lake Placid Swimming & Kayak Pier, Rental Shed & Floating Swim Platform ---
	var pier_y := ly + 0.45
	# NE Kayak & Pedal-Boat Launch Pier (26 m long, 3.2 m wide)
	var kxf := _sub_xf(Vector3(KAYAK_TIP.x, pier_y, KAYAK_TIP.y), KAYAK_X, KAYAK_Z)
	_emit_box(sink, kxf, -0.4, 25.8, -0.35, 0.0, -1.8, 1.6)
	# Smooth landward ramp connecting grassy point terrace to NE Kayak Pier
	var kr_top := KAYAK_TIP + KAYAK_X * 10.0 + KAYAK_Z * 5.2
	_emit_ramp(sink, kxf, Vector3(10.0, 0.0, 1.50), Vector3(10.0, maxf(0.15, _gy(src, kr_top) - pier_y), 5.2), 3.4, 0.24)
	# NW Swimming / Viewing Pier (14.1 m long, 2.8 m wide) + landward ramp
	var spxf := _sub_xf(Vector3(SWIM_BASE.x, pier_y, SWIM_BASE.y), SWIM_X, SWIM_Z)
	_emit_box(sink, spxf, -0.4, 14.3, -0.35, 0.0, -1.5, 1.5)
	var sr_top := SWIM_BASE + SWIM_X * 7.0 + SWIM_Z * 4.8
	_emit_ramp(sink, spxf, Vector3(7.0, 0.0, 1.40), Vector3(7.0, maxf(0.15, _gy(src, sr_top) - pier_y), 4.8), 3.2, 0.24)
	# Boat Rental Shed & Canoe Rack on the point
	var shed_y := _gy(src, SHED_POS)
	var shed_xf := _sub_xf(Vector3(SHED_POS.x, shed_y, SHED_POS.y), KAYAK_X, KAYAK_Z)
	_emit_box(sink, shed_xf, -2.3, 2.3, -0.9, 2.85, -1.8, 1.8)
	var rack_y := _gy(src, RACK_POS)
	var rack_xf := _sub_xf(Vector3(RACK_POS.x, rack_y, RACK_POS.y), SWIM_X, SWIM_Z)
	_emit_box(sink, rack_xf, -2.4, 2.4, -0.6, 1.95, -0.85, 0.85)
	# Offshore Floating Wooden Swim Platform (walkable!)
	var fxf := _sub_xf(Vector3(FLOAT_POS.x, ly + 0.38, FLOAT_POS.y), FLOAT_X, FLOAT_Z)
	_emit_box(sink, fxf, -2.5, 2.5, -0.55, 0.0, -2.6, 2.6)

	# --- 3. Historic Lake Placid Stone Dam D-1399 & Downstream Trail Footbridge ---
	var dam_crest_y := ly + 0.92
	var dxf := _sub_xf(Vector3(DAM_POS.x, dam_crest_y, DAM_POS.y), DAM_X, DAM_Z)
	# Walkable NW & SE dam crest walkways + deep masonry core
	_emit_box(sink, dxf, -29.6, -8.1, -8.5, 0.0, -1.5, 1.4)
	_emit_box(sink, dxf, 8.1, 29.6, -8.5, 0.0, -1.5, 1.4)
	# Downstream timber safety rails along NW & SE dam crest walkways
	_emit_box(sink, dxf, -29.4, -8.2, 0.0, 1.05, -1.52, -1.26)
	_emit_box(sink, dxf, 8.2, 29.4, 0.0, 1.05, -1.52, -1.26)
	# Central spillway masonry weir core (recessed below crest!)
	_emit_box(sink, dxf, -8.2, 8.2, -8.5, -0.86, -2.2, 1.3)
	# Downstream Lake Placid Trail Wooden Footbridge (walkable deck, ramps & rails!)
	var dbr_y := maxf(_gy(src, DAM_BR_POS - DAM_BR_X * 8.0), _gy(src, DAM_BR_POS + DAM_BR_X * 8.0)) + 0.32
	var dbr_xf := _sub_xf(Vector3(DAM_BR_POS.x, dbr_y, DAM_BR_POS.y), DAM_BR_X, DAM_BR_Z)
	_emit_box(sink, dbr_xf, -8.2, 8.2, -0.30, 0.0, -1.25, 1.25)
	_emit_box(sink, dbr_xf, -8.2, 8.2, 0.0, 1.04, -1.30, -1.10)
	_emit_box(sink, dbr_xf, -8.2, 8.2, 0.0, 1.04, 1.10, 1.30)
	_emit_ramp(sink, dbr_xf, Vector3(-8.1, 0.0, 0.0), Vector3(-10.4, _gy(src, DAM_BR_POS - DAM_BR_X * 10.4) - dbr_y, 0.0), 2.4, 0.24)
	_emit_ramp(sink, dbr_xf, Vector3(8.1, 0.0, 0.0), Vector3(10.4, _gy(src, DAM_BR_POS + DAM_BR_X * 10.4) - dbr_y, 0.0), 2.4, 0.24)

	# --- 4. CCC Stone-and-Timber Picnic Shelter #1 (SE Lake Placid Overlook) ---
	var s1y := _s1_y(src)
	var s1xf := _sub_xf(Vector3(S1_POS.x, s1y, S1_POS.y), S1_X, S1_Z)
	# Walkable brick patio slab + smooth SE approach ramp
	_emit_box(sink, s1xf, -5.75, 5.75, -2.2, 0.0, -3.25, 3.25)
	_emit_box(sink, s1xf, -1.85, 1.85, -2.2, 0.0, 3.15, 5.45)
	_emit_ramp(sink, s1xf, Vector3(0.0, 0.0, -3.20), Vector3(0.0, _gy(src, S1_POS - S1_Z * 5.2) - s1y, -5.2), 3.0, 0.24)
	# Exterior stone fireplace chimney + 8 corner/side columns + overhead cross-gable roof
	_emit_box(sink, s1xf, -1.35, 1.35, -2.0, 6.2, 4.15, 5.65)
	for px: float in [-5.35, -1.85, 1.85, 5.35]:
		for pz: float in [-2.85, 2.85]:
			_emit_box(sink, s1xf, px - 0.30, px + 0.30, 0.0, 2.85, pz - 0.30, pz + 0.30)
	_emit_box(sink, s1xf, -6.2, 6.2, 2.80, 5.10, -3.75, 5.60)

	# --- 5. CCC Stone-and-Timber Picnic Shelter #3 (Athletic Field / Trailhead) ---
	var s3y := _s3_y(src)
	var s3xf := _sub_xf(Vector3(S3_POS.x, s3y, S3_POS.y), S3_X, S3_Z)
	# Walkable 12.6 m x 30.0 m concrete slab + smooth Ball Field (+X) approach ramp
	_emit_box(sink, s3xf, -6.35, 6.35, -1.8, 0.0, -15.05, 15.05)
	_emit_ramp(sink, s3xf, Vector3(6.25, 0.0, 0.0), Vector3(8.45, _gy(src, S3_POS + S3_X * 8.45) - s3y, 0.0), 4.6, 0.24)
	# 12 chunky rubble-stone piers & timber columns (open central walkway!)
	for px: float in [-5.80, 5.80]:
		for pz: float in [-14.2, -8.5, -2.8, 2.8, 8.5, 14.2]:
			_emit_box(sink, s3xf, px - 0.42, px + 0.42, 0.0, 3.05, pz - 0.42, pz + 0.42)
	# South gable stone fireplace & chimney + overhead pitched roof
	_emit_box(sink, s3xf, -1.75, 1.75, -1.6, 6.8, 13.7, 15.4)
	_emit_box(sink, s3xf, -6.9, 6.9, 3.00, 5.75, -15.7, 15.7)

	# --- 6. Entry Sign, Parking Info Board & West Cove Footbridge/Pier ---
	var sgy := _gy(src, SIGN_POS)
	var sgxf := _sub_xf(Vector3(SIGN_POS.x, sgy, SIGN_POS.y), SIGN_X, SIGN_Z)
	_emit_box(sink, sgxf, -2.4, 2.4, -1.2, 2.75, -0.45, 0.45)
	var ify := _gy(src, INFO_POS)
	var ifxf := _sub_xf(Vector3(INFO_POS.x, ify, INFO_POS.y), INFO_X, INFO_Z)
	_emit_box(sink, ifxf, -1.6, 1.6, -1.0, 2.55, -0.45, 0.45)
	# West Cove Timber Footbridge & Fishing Pier
	var wby := maxf(ly + 0.50, maxf(_gy(src, WEST_BR_POS - WEST_BR_X * 9.5), _gy(src, WEST_BR_POS + WEST_BR_X * 9.5)) + 0.18)
	var wbxf := _sub_xf(Vector3(WEST_BR_POS.x, wby, WEST_BR_POS.y), WEST_BR_X, WEST_BR_Z)
	_emit_box(sink, wbxf, -10.5, 10.5, -0.28, 0.0, -1.15, 1.15)
	_emit_box(sink, wbxf, -10.5, 10.5, 0.0, 1.02, -1.20, -1.02)
	_emit_box(sink, wbxf, -10.5, 10.5, 0.0, 1.02, 1.02, 1.20)
	var wpxf := _sub_xf(Vector3(WEST_PIER_POS.x, pier_y, WEST_PIER_POS.y), WEST_PIER_X, WEST_PIER_Z)
	_emit_box(sink, wpxf, -4.2, 4.2, -0.32, 0.0, -1.2, 1.2)


## Primary world_builder.gd entry point: builds one joined indexed mesh + Label3D signs.
static func build(w) -> Node3D:
	var root := _build_node(w)
	w.add_child(root)
	return root


## Standalone builder accepting Terrain directly (bundles both visuals and StaticBody3D collision).
static func build_static(terrain) -> Node3D:
	var root := _build_node(terrain)
	var body := StaticBody3D.new()
	body.name = "ParisMountainPark_colliders"
	# Colliders are emitted in world coordinates; offset by -root.position to live under root
	var holder := Node3D.new()
	holder.name = "WorldColliderOffset"
	holder.position = -root.position
	holder.add_child(body)
	root.add_child(holder)
	_install_colliders(terrain, body)
	return root


static func _build_node(src) -> Node3D:
	var ly := _lake_y(src)
	var root := Node3D.new()
	root.name = "ParisMountainPark"
	root.position = Vector3(ORIGIN.x, ly, ORIGIN.y)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_bathhouse(src, st, root, ly)
	_build_beach_and_piers(src, st, root, ly)
	_build_dam_and_spillway(src, st, root, ly)
	_build_shelter_1(src, st, root, ly)
	_build_shelter_3(src, st, root, ly)
	_build_signs_and_west_cove(src, st, root, ly)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "ParisMountainPark_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	return root


# ==============================================================================
# 1. 1936 CCC BATHHOUSE / PARK CENTER + TWIN HILLSIDE STAIRS & BEACH KIOSK
# ==============================================================================

static func _build_bathhouse(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var by := _bath_y(src)
	var xf := _sub_xf(_loc(BATH_POS, by, y_ref), BATH_X, BATH_Z)

	# Deep mountain-slope rubble-granite basement plinth (extends 4.6 m below floor so zero floating corners!)
	_box_xf(st, xf, -19.75, 19.75, -4.60, -0.04, -8.72, 5.35, GRANITE_DARK, F_STONE, 0.14, false)
	_box_xf(st, xf, -2.25, 19.75, -4.60, -0.04, 5.20, 8.65, GRANITE_DARK, F_STONE, 0.31, false)

	# Continuous lakefront stone-flagged porch terrace + open 1945 breezeway slab
	_box_xf(st, xf, -19.82, 19.82, -0.18, 0.0, -8.78, -3.95, STONE_CAP, F_STONE, 0.05, false)
	_quad_up_xf(st, xf, -6.45, -2.10, -4.00, 5.35, 0.01, STONE_CAP, F_STONE, 0.08)

	# Main 1936 East Bathhouse Hall (x=-2.15..19.65, z=-4.15..8.58) & 1945 West Wing (x=-19.65..-6.35, z=-4.15..5.28)
	_box_xf(st, xf, -2.15, 19.65, 0.0, 3.16, -4.15, 8.58, GRANITE_RUBBLE, F_STONE, 0.22, false)
	_box_xf(st, xf, -19.65, -6.35, 0.0, 3.16, -4.15, 5.28, GRANITE_RUBBLE, F_STONE, 0.56, false)
	# Warm timber soffit & beams across the open 1945 breezeway (x=-6.35..-2.15)
	_box_xf(st, xf, -6.45, -2.05, 2.92, 3.16, -4.20, 5.30, TIMBER_DARK, F_MATTE, 0.0, true)
	# Historic display board recessed in breezeway wall
	_box_xf(st, xf, -2.26, -2.15, 1.05, 2.35, -1.6, 1.6, SIGN_BROWN, F_MATTE, 0.0, false)

	# 9 massive rough-cut native granite porch piers marching across the entire 39.3 m lakefront (Photo 1!)
	for i in 9:
		var px: float = [-19.1, -14.3, -9.5, -4.7, 0.1, 4.9, 9.7, 14.5, 19.1][i]
		var col := GRANITE_RUBBLE if (i % 2 == 0) else GRANITE_RUST
		_pillar_xf(st, xf, px - 0.48, px + 0.48, 0.0, 2.86, -8.68, -7.72, col, F_STONE, 0.11 * float(i))
		# Dark timber capital pad
		_box_xf(st, xf, px - 0.52, px + 0.52, 2.86, 2.98, -8.72, -7.68, TIMBER_DARK, F_MATTE, 0.0, true)

	# Continuous heavy dark-timber porch lintel beam & warm cedar porch ceiling soffit
	_box_xf(st, xf, -19.72, 19.72, 2.94, 3.24, -8.64, -7.82, TIMBER_DARK, F_MATTE, 0.0, true)
	_quad_xf(st, xf, Vector3(-19.7, 2.96, -8.60), Vector3(19.7, 2.96, -8.60),
		Vector3(19.7, 3.26, -4.15), Vector3(-19.7, 3.26, -4.15), Vector3.DOWN, TIMBER_WARM, F_MATTE, 0.0)

	# Low rubble-stone porch balustrade parapet (leaving two 3.5 m wide stair openings at x=-7.2 & x=+4.8)
	_box_xf(st, xf, -18.70, -9.05, 0.0, 0.68, -8.62, -8.22, GRANITE_RUBBLE, F_STONE, 0.33, false)
	_box_xf(st, xf, -5.35, 2.95, 0.0, 0.68, -8.62, -8.22, GRANITE_RUBBLE, F_STONE, 0.48, false)
	_box_xf(st, xf, 6.65, 18.70, 0.0, 0.68, -8.62, -8.22, GRANITE_RUBBLE, F_STONE, 0.63, false)
	# Dressed stone parapet cap stones
	_box_xf(st, xf, -18.75, -9.00, 0.68, 0.76, -8.66, -8.18, STONE_CAP, F_STONE, 0.0, false)
	_box_xf(st, xf, -5.40, 3.00, 0.68, 0.76, -8.66, -8.18, STONE_CAP, F_STONE, 0.0, false)
	_box_xf(st, xf, 6.60, 18.75, 0.68, 0.76, -8.66, -8.18, STONE_CAP, F_STONE, 0.0, false)

	# Sweeping lateral gable roof with continuous catslide porch overhang (ridge at z=+1.8, y=6.45)
	var rz := 1.80
	var ry := 6.45
	var front_z := -9.38
	var front_y := 2.92
	var rear_z := 9.28
	var rear_y := 3.06
	var n_front := Vector3(0.0, rz - front_z, -(ry - front_y)).normalized()
	var n_rear := Vector3(0.0, rear_z - rz, ry - rear_y).normalized()
	# Front lake-facing main & catslide roof plane
	_quad_xf(st, xf, Vector3(-20.45, ry, rz), Vector3(20.45, ry, rz),
		Vector3(20.45, front_y, front_z), Vector3(-20.45, front_y, front_z), n_front, ROOF_SHINGLE, F_MATTE, 0.0)
	# Rear uphill roof plane (main East Hall full depth + West Wing clipped slightly above rear wall)
	_quad_xf(st, xf, Vector3(20.45, ry, rz), Vector3(-20.45, ry, rz),
		Vector3(-20.45, rear_y, rear_z), Vector3(20.45, rear_y, rear_z), n_rear, ROOF_SHINGLE, F_MATTE, 0.0)
	# Dark timber ridge cap & front/rear eave fascia boards
	_box_xf(st, xf, -20.52, 20.52, ry - 0.06, ry + 0.14, rz - 0.16, rz + 0.16, ROOF_RIDGE, F_MATTE, 0.0, false)
	_box_xf(st, xf, -20.48, 20.48, front_y - 0.16, front_y + 0.06, front_z - 0.08, front_z + 0.10, TIMBER_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -20.48, 20.48, rear_y - 0.16, rear_y + 0.06, rear_z - 0.10, rear_z + 0.08, TIMBER_DARK, F_MATTE, 0.0, true)

	# Weathered wood-shake gable walls at East (+19.65) & West (-19.65) ends + porch return spandrels (Photo 1!)
	# East gable triangle (+X)
	_tri_xf(st, xf, Vector3(19.66, ry, rz), Vector3(19.66, 3.12, -8.58), Vector3(19.66, 3.12, 8.58), Vector3.RIGHT, SHAKE_GABLE, F_MATTE, 0.0)
	# West gable triangle (-X)
	_tri_xf(st, xf, Vector3(-19.66, ry, rz), Vector3(-19.66, 3.12, 5.28), Vector3(-19.66, 3.12, -8.58), Vector3.LEFT, SHAKE_GABLE, F_MATTE, 0.0)
	# Porch side return shake skirts (characteristic angled wood-shake porch gable drop in Photo 1!)
	_box_xf(st, xf, 19.45, 19.68, 2.94, 3.92, -8.58, -4.15, SHAKE_GABLE, F_MATTE, 0.0, false)
	_box_xf(st, xf, -19.68, -19.45, 2.94, 3.92, -8.58, -4.15, SHAKE_GABLE, F_MATTE, 0.0, false)
	# Dark louvered gable attic vents at both ends
	_box_xf(st, xf, 19.64, 19.74, 5.20, 5.85, rz - 0.55, rz + 0.55, ROOF_RIDGE, F_MATTE, 0.0, false)
	_box_xf(st, xf, -19.74, -19.64, 5.20, 5.85, rz - 0.55, rz + 0.55, ROOF_RIDGE, F_MATTE, 0.0, false)

	# Rustic tapered rubble-stone chimney rising through the East Hall roof
	_box_xf(st, xf, 10.6, 12.6, 5.0, 7.65, 0.6, 2.4, GRANITE_RUBBLE, F_STONE, 0.77, false)
	_box_xf(st, xf, 10.45, 12.75, 7.65, 7.82, 0.45, 2.55, STONE_CAP, F_STONE, 0.0, true)

	# Recessed multi-pane timber-mullioned windows (F_WIN) & Park Center main entry doors
	# 3 pairs on East & West gable end walls (exact match to Photo 1!)
	for gz: float in [-2.2, 0.8, 3.6]:
		_quad_xf(st, xf, Vector3(19.69, 2.38, gz - 0.90), Vector3(19.69, 2.38, gz + 0.90),
			Vector3(19.69, 1.18, gz + 0.90), Vector3(19.69, 1.18, gz - 0.90), Vector3.RIGHT, GLASS_WARM, F_WIN, 0.25)
		_box_xf(st, xf, 19.62, 19.78, 1.08, 1.18, gz - 0.96, gz + 0.96, TIMBER_DARK, F_MATTE, 0.0, false)
	for gz: float in [-2.4, 0.4, 3.1]:
		_quad_xf(st, xf, Vector3(-19.69, 2.38, gz + 0.85), Vector3(-19.69, 2.38, gz - 0.85),
			Vector3(-19.69, 1.18, gz - 0.85), Vector3(-19.69, 1.18, gz + 0.85), Vector3.LEFT, GLASS_WARM, F_WIN, 0.42)
		_box_xf(st, xf, -19.78, -19.62, 1.08, 1.18, gz - 0.92, gz + 0.92, TIMBER_DARK, F_MATTE, 0.0, false)
	# Lake-facing porch wall windows & Park Center timber entry doors (-Z face at z=-4.19)
	for wx: float in [-16.6, -12.0, -8.5, 0.6, 12.4, 16.6]:
		_quad_xf(st, xf, Vector3(wx + 0.95, 2.42, -4.19), Vector3(wx - 0.95, 2.42, -4.19),
			Vector3(wx - 0.95, 1.15, -4.19), Vector3(wx + 0.95, 1.15, -4.19), Vector3.FORWARD, GLASS_WARM, F_WIN, 0.61)
	# Park Center main double timber entry doors (x = +4.8..+7.6) + 5 warm glowing porch lanterns
	_box_xf(st, xf, 4.65, 7.55, 0.0, 2.48, -4.24, -4.10, TIMBER_DARK, F_MATTE, 0.0, false)
	_quad_xf(st, xf, Vector3(7.35, 2.28, -4.26), Vector3(4.85, 2.28, -4.26),
		Vector3(4.85, 1.15, -4.26), Vector3(7.35, 1.15, -4.26), Vector3.FORWARD, GLASS_WARM, F_WIN, 0.85)
	for lx: float in [-14.3, -4.7, 4.9, 9.7, 14.5]:
		_box_xf(st, xf, lx - 0.12, lx + 0.12, 2.58, 2.86, -8.12, -7.88, LAMP_WARM, F_LAMP, 0.3, true)

	# Twin symmetrical stone hillside staircases descending NNW from porch toward Lake Placid (Photo 3!)
	for sx: float in [-7.2, 4.8]:
		var foot_p := BATH_POS + BATH_X * sx - BATH_Z * 18.8
		var foot_dy := clampf(_gy(src, foot_p) - by + 0.06, -4.6, -1.2)
		var steps := 7
		for s in steps:
			var t0 := float(s) / float(steps)
			var t1 := float(s + 1) / float(steps)
			var z0 := lerpf(-8.70, -18.80, t0)
			var z1 := lerpf(-8.70, -18.80, t1)
			var ytop := lerpf(-0.08, foot_dy, t0)
			_box_xf(st, xf, sx - 1.68, sx + 1.68, ytop - 1.50, ytop, z1, z0 + 0.06, STONE_CAP, F_STONE, 0.07 * float(s), false)
		# Flanking sloped rubble-stone stair cheek walls
		for side: float in [-1.85, 1.85]:
			_beam_xf(st, xf, Vector3(sx + side, 0.35, -8.65), Vector3(sx + side, foot_dy + 0.35, -18.80), 0.44, GRANITE_RUBBLE, F_STONE)

	# Low rubble-stone lakeside retaining wall at the foot of the hillside + centered cedar Beach Kiosk (Photo 3!)
	var ky := _gy(src, BATH_POS - BATH_Z * 23.6) - by
	_box_xf(st, xf, -16.8, -2.2, ky - 1.4, ky + 0.88, -24.0, -23.2, GRANITE_RUBBLE, F_STONE, 0.19, false)
	_box_xf(st, xf, 2.2, 14.8, ky - 1.4, ky + 0.88, -24.0, -23.2, GRANITE_RUBBLE, F_STONE, 0.44, false)
	_box_xf(st, xf, -16.85, -2.15, ky + 0.88, ky + 0.96, -24.05, -23.15, STONE_CAP, F_STONE, 0.0, false)
	_box_xf(st, xf, 2.15, 14.85, ky + 0.88, ky + 0.96, -24.05, -23.15, STONE_CAP, F_STONE, 0.0, false)
	# Cedar Beach & Trailhead Bulletin Kiosk right between the stone walls (way/40253840)
	_box_xf(st, xf, -1.35, -1.15, ky - 0.8, ky + 2.25, -24.15, -23.95, TIMBER_DARK, F_MATTE, 0.0, false)
	_box_xf(st, xf, 1.15, 1.35, ky - 0.8, ky + 2.25, -24.15, -23.95, TIMBER_DARK, F_MATTE, 0.0, false)
	_box_xf(st, xf, -1.20, 1.20, ky + 0.85, ky + 2.05, -24.12, -23.98, SIGN_BROWN, F_MATTE, 0.0, true)
	_box_xf(st, xf, -1.75, 1.75, ky + 2.25, ky + 2.52, -24.75, -23.35, ROOF_SHINGLE, F_MATTE, 0.0, true)

	# Park Center carved wooden fascia sign above porch center (facing Lake Placid -Z)
	_box_xf(st, xf, -2.9, 7.9, 3.24, 4.02, -8.72, -8.52, SIGN_BROWN, F_MATTE, 0.0, true)
	_label_xf(root, xf, "PARK CENTER", Vector3(2.5, 3.74, -8.75),
		Basis(Vector3.UP, PI), 5.8, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 5, TEXT_DARK)
	_label_xf(root, xf, "HISTORIC CCC BATHHOUSE  •  EST. 1936", Vector3(2.5, 3.40, -8.75),
		Basis(Vector3.UP, PI), 8.2, TEXT_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, xf, "LAKE PLACID TRAILHEAD", Vector3(0.0, ky + 1.65, -24.16),
		Basis(Vector3.UP, PI), 2.1, SIGN_GOLD, FONTS.bold(), SIGN_CLOSE, 3, TEXT_DARK)


# ==============================================================================
# 2. SWIMMING BEACH, BOAT/KAYAK LAUNCH PIERS, RENTAL SHED, RACK & SWIM PLATFORM
# ==============================================================================

static func _build_beach_and_piers(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var pier_y := y_ref + 0.45

	# --- A. Lake Placid Golden-Sand & Red-Clay Swimming Beach Strand (way/40253854) ---
	# 6 contoured sandy beach panels curving gently along the south shoreline (x=2796..2862)
	var beach_pts := [
		Vector2(2798.0, -9098.0), Vector2(2812.0, -9096.5), Vector2(2826.0, -9098.0),
		Vector2(2840.0, -9102.0), Vector2(2852.0, -9108.5), Vector2(2862.5, -9116.5),
	]
	for i in beach_pts.size() - 1:
		var a: Vector2 = beach_pts[i]
		var b: Vector2 = beach_pts[i + 1]
		var d := (b - a).normalized()
		var n_lake := Vector2(d.y, -d.x) # Points NNW toward Lake Placid
		var a_back := a - n_lake * 4.5
		var b_back := b - n_lake * 4.5
		var a_wet := a + n_lake * 4.2
		var b_wet := b + n_lake * 4.2
		var ya_b := _gy(src, a_back) - y_ref + 0.08
		var yb_b := _gy(src, b_back) - y_ref + 0.08
		var ya_w := maxf(-0.18, _gy(src, a_wet) - y_ref - 0.10)
		var yb_w := maxf(-0.18, _gy(src, b_wet) - y_ref - 0.10)
		var p_tl := Vector3(a_back.x - ORIGIN.x, ya_b, a_back.y - ORIGIN.y)
		var p_tr := Vector3(b_back.x - ORIGIN.x, yb_b, b_back.y - ORIGIN.y)
		var p_br := Vector3(b_wet.x - ORIGIN.x, yb_w, b_wet.y - ORIGIN.y)
		var p_bl := Vector3(a_wet.x - ORIGIN.x, ya_w, a_wet.y - ORIGIN.y)
		var norm := (p_tr - p_tl).cross(p_bl - p_tl).normalized()
		if norm.y < 0.0:
			norm = -norm
		_quad_xf(st, Transform3D.IDENTITY, p_tl, p_tr, p_br, p_bl, norm, SAND_BEACH if (i % 2 == 0) else CLAY_RED, F_MATTE, 0.0)

	# 4 cedar beach lounge chairs & 5 floating white swim-area buoys (Photo 3!)
	for cp: Vector2 in [Vector2(2822.0, -9098.5), Vector2(2826.0, -9099.5), Vector2(2844.0, -9105.0), Vector2(2847.5, -9106.5)]:
		var cy := _gy(src, cp) - y_ref
		var cxf := _sub_xf(Vector3(cp.x - ORIGIN.x, cy, cp.y - ORIGIN.y), SWIM_X, SWIM_Z)
		_box_xf(st, cxf, -0.35, 0.35, 0.22, 0.34, -0.70, 0.35, TIMBER_WARM, F_MATTE, 0.0, true)
		_box_xf(st, cxf, -0.35, 0.35, 0.34, 0.88, 0.25, 0.42, TIMBER_WARM, F_MATTE, 0.0, true)
	for bp: Vector2 in [
		Vector2(2805.0, -9109.0), Vector2(2818.0, -9113.5), Vector2(2831.0, -9117.5),
		Vector2(2844.0, -9121.0), Vector2(2856.0, -9123.5),
	]:
		var bxf := Transform3D(Basis.IDENTITY, Vector3(bp.x - ORIGIN.x, 0.0, bp.y - ORIGIN.y))
		_box_xf(st, bxf, -0.18, 0.18, -0.08, 0.22, -0.18, 0.18, WHITE_PAINT, F_MATTE, 0.0, false)

	# --- B. 26 m NE Kayak & Pedal-Boat Launch Pier (lake_y + 0.45 m) ---
	var kxf := _sub_xf(_loc(KAYAK_TIP, pier_y, y_ref), KAYAK_X, KAYAK_Z)
	_box_xf(st, kxf, -0.4, 25.8, -0.16, 0.0, -1.75, 1.55, DECK_LIGHT, F_MATTE, 0.0, true)
	# Heavy timber edge stringers & 6 pairs of lakebed-anchored timber pilings (depth -4.2 m)
	_box_xf(st, kxf, -0.4, 25.8, -0.36, -0.14, -1.72, -1.52, TIMBER_DARK, F_MATTE, 0.0, false)
	_box_xf(st, kxf, -0.4, 25.8, -0.36, -0.14, 1.35, 1.55, TIMBER_DARK, F_MATTE, 0.0, false)
	for i in 6:
		var px := lerpf(0.0, 25.2, float(i) / 5.0)
		for pz: float in [-1.60, 1.40]:
			_pillar_xf(st, kxf, px - 0.13, px + 0.13, -4.2, 0.35 if (pz < 0.0 and i % 2 == 0) else -0.12, pz - 0.13, pz + 0.13, TIMBER_DARK, F_MATTE, 0.0)
	# Smooth angled wooden approach ramp from grassy point terrace down to Kayak Pier
	var kr_top := KAYAK_TIP + KAYAK_X * 10.0 + KAYAK_Z * 5.2
	var kr_dy := maxf(0.15, _gy(src, kr_top) - pier_y)
	_quad_xf(st, kxf, Vector3(8.3, kr_dy, 5.2), Vector3(11.7, kr_dy, 5.2),
		Vector3(11.7, 0.0, 1.50), Vector3(8.3, 0.0, 1.50), Vector3(0.0, 3.7, -kr_dy).normalized(), TIMBER_WARM, F_MATTE, 0.0)
	# 5 moored sky-blue Lake Placid kayaks & pedal boats lined up along the NE slip edge (2024 Ortho + Photo 3!)
	for i in 5:
		var bx := 2.6 + float(i) * 4.65
		var boat_col := KAYAK_BLUE if (i != 3) else KAYAK_YELLOW
		# Timber finger slip separator cleat
		_box_xf(st, kxf, bx - 2.15, bx - 1.75, -0.45, -0.18, -4.5, -1.72, TIMBER_WARM, F_MATTE, 0.0, false)
		# Moored boat hull resting cleanly at lake level (pier_y - 0.45 = 0.0 lake surface!)
		_box_xf(st, kxf, bx - 0.72, bx + 0.72, -0.52, -0.14, -4.35, -1.95, boat_col, F_METAL, 0.0, false)
		_box_xf(st, kxf, bx - 0.42, bx + 0.42, -0.14, 0.04, -3.65, -2.55, WHITE_PAINT, F_MATTE, 0.0, false)

	# --- C. 14.1 m NW Swimming / Viewing Pier (lake_y + 0.45 m) + White Lifeguard Watch Stand ---
	var spxf := _sub_xf(_loc(SWIM_BASE, pier_y, y_ref), SWIM_X, SWIM_Z)
	_box_xf(st, spxf, -0.4, 14.3, -0.16, 0.0, -1.45, 1.45, DECK_LIGHT, F_MATTE, 0.0, true)
	for i in 4:
		var px := lerpf(0.0, 13.8, float(i) / 3.0)
		for pz: float in [-1.32, 1.32]:
			_pillar_xf(st, spxf, px - 0.13, px + 0.13, -4.2, 0.92 if (pz < 0.0 and i >= 2) else -0.12, pz - 0.13, pz + 0.13, TIMBER_DARK, F_MATTE, 0.0)
	# Timber guardrail along outer tip of NW pier
	_box_xf(st, spxf, 6.8, 14.0, 0.86, 0.96, -1.40, -1.24, TIMBER_WARM, F_MATTE, 0.0, true)
	_box_xf(st, spxf, 6.8, 14.0, 0.44, 0.52, -1.38, -1.26, TIMBER_WARM, F_MATTE, 0.0, true)
	# Landward approach ramp
	var sr_top := SWIM_BASE + SWIM_X * 7.0 + SWIM_Z * 4.8
	var sr_dy := maxf(0.15, _gy(src, sr_top) - pier_y)
	_quad_xf(st, spxf, Vector3(5.4, sr_dy, 4.8), Vector3(8.6, sr_dy, 4.8),
		Vector3(8.6, 0.0, 1.40), Vector3(5.4, 0.0, 1.40), Vector3(0.0, 3.4, -sr_dy).normalized(), TIMBER_WARM, F_MATTE, 0.0)
	# Iconic white wooden Lifeguard / Swim-Watch Stand at the swim pier corner (Photo 3!)
	for lx: float in [1.4, 2.5]:
		_beam_xf(st, spxf, Vector3(lx, 0.0, -0.8), Vector3(lx, 2.25, -0.2), 0.10, WHITE_PAINT, F_MATTE)
		_beam_xf(st, spxf, Vector3(lx, 0.0, 0.6), Vector3(lx, 2.25, 0.2), 0.10, WHITE_PAINT, F_MATTE)
	_box_xf(st, spxf, 1.35, 2.55, 2.15, 2.30, -0.35, 0.35, WHITE_PAINT, F_MATTE, 0.0, true)
	_box_xf(st, spxf, 1.35, 2.55, 2.30, 2.95, 0.22, 0.34, WHITE_PAINT, F_MATTE, 0.0, true)

	# --- D. Dark-Timber Boat Rental Shed (2872.0, -9112.5) & Canoe/Kayak Rack (2863.8, -9116.4) ---
	var shed_y := _gy(src, SHED_POS)
	var shed_xf := _sub_xf(_loc(SHED_POS, shed_y, y_ref), KAYAK_X, KAYAK_Z)
	_box_xf(st, shed_xf, -2.2, 2.2, -1.0, 2.45, -1.65, 1.65, TIMBER_DARK, F_MATTE, 0.0, false)
	# Service window counter & shutter facing NE boat dock (-Z)
	_box_xf(st, shed_xf, -1.5, 1.5, 1.05, 1.16, -1.92, -1.65, TIMBER_WARM, F_MATTE, 0.0, true)
	_box_xf(st, shed_xf, -1.4, 1.4, 1.16, 2.08, -1.70, -1.64, SIGN_BROWN, F_MATTE, 0.0, false)
	# Shallow overhanging shingle shed roof
	var n_sr := Vector3(0.0, 3.8, 0.45).normalized()
	_quad_xf(st, shed_xf, Vector3(-2.65, 2.86, -2.10), Vector3(2.65, 2.86, -2.10),
		Vector3(2.65, 2.42, 2.10), Vector3(-2.65, 2.42, 2.10), n_sr, ROOF_SHINGLE, F_MATTE, 0.0)
	_box_xf(st, shed_xf, -2.65, 2.65, 2.74, 2.88, -2.12, -1.98, ROOF_RIDGE, F_MATTE, 0.0, true)
	_label_xf(root, shed_xf, "BOAT & KAYAK RENTALS", Vector3(0.0, 2.26, -1.72),
		Basis(Vector3.UP, PI), 3.6, SIGN_GOLD, FONTS.bold(), SIGN_NEAR, 3, TEXT_DARK)

	# Heavy-timber Canoe & Kayak Rack with stacked bright red canoes & orange/yellow kayaks (Photo 3!)
	var rack_y := _gy(src, RACK_POS)
	var rack_xf := _sub_xf(_loc(RACK_POS, rack_y, y_ref), SWIM_X, SWIM_Z)
	for rx: float in [-1.75, 1.75]:
		_box_xf(st, rack_xf, rx - 0.08, rx + 0.08, -0.6, 1.95, -0.08, 0.08, TIMBER_DARK, F_MATTE, 0.0, false)
		for ry_tier: float in [0.55, 1.15, 1.75]:
			_box_xf(st, rack_xf, rx - 0.10, rx + 0.10, ry_tier - 0.06, ry_tier + 0.06, -0.82, 0.82, TIMBER_DARK, F_MATTE, 0.0, true)
	# Top tier: 2 crimson canoes; mid tier: crimson canoe + orange kayak; bottom: orange & yellow kayaks
	_box_xf(st, rack_xf, -2.55, 2.55, 1.80, 2.12, -0.74, -0.14, KAYAK_RED, F_METAL, 0.0, true)
	_box_xf(st, rack_xf, -2.55, 2.55, 1.80, 2.12, 0.14, 0.74, KAYAK_RED, F_METAL, 0.0, true)
	_box_xf(st, rack_xf, -2.40, 2.40, 1.20, 1.50, -0.72, -0.16, KAYAK_RED, F_METAL, 0.0, true)
	_box_xf(st, rack_xf, -1.95, 1.95, 1.20, 1.46, 0.18, 0.68, KAYAK_ORANGE, F_METAL, 0.0, true)
	_box_xf(st, rack_xf, -1.90, 1.90, 0.60, 0.86, -0.68, -0.18, KAYAK_ORANGE, F_METAL, 0.0, true)
	_box_xf(st, rack_xf, -1.85, 1.85, 0.60, 0.84, 0.18, 0.68, KAYAK_YELLOW, F_METAL, 0.0, true)

	# --- E. Offshore Floating Wooden Swim Platform (way/40253855) at (2848.59, -9145.53) ---
	var fxf := _sub_xf(_loc(FLOAT_POS, y_ref + 0.38, y_ref), FLOAT_X, FLOAT_Z)
	_box_xf(st, fxf, -2.45, 2.45, -0.14, 0.0, -2.55, 2.55, DECK_LIGHT, F_MATTE, 0.0, true)
	# White perimeter buoyancy pontoon drums dipping cleanly below lake surface
	_box_xf(st, fxf, -2.42, 2.42, -0.56, -0.14, -2.52, -1.95, WHITE_PAINT, F_MATTE, 0.0, false)
	_box_xf(st, fxf, -2.42, 2.42, -0.56, -0.14, 1.95, 2.52, WHITE_PAINT, F_MATTE, 0.0, false)
	# Corner mooring bollards & white boarding ladder on shore-facing (+Z) side
	for bx: float in [-2.25, 2.25]:
		for bz: float in [-2.35, 2.35]:
			_box_xf(st, fxf, bx - 0.11, bx + 0.11, 0.0, 0.34, bz - 0.11, bz + 0.11, TIMBER_DARK, F_MATTE, 0.0, false)
	for lx: float in [-0.36, 0.36]:
		_box_xf(st, fxf, lx - 0.04, lx + 0.04, -0.45, 0.72, 2.52, 2.60, WHITE_PAINT, F_METAL, 0.0, false)
	_box_xf(st, fxf, -0.36, 0.36, 0.64, 0.72, 2.15, 2.60, WHITE_PAINT, F_METAL, 0.0, true)


# ==============================================================================
# 3. HISTORIC LAKE PLACID STONE DAM D-1399, SPILLWAY CASCADE & FOOTBRIDGE
# ==============================================================================

static func _build_dam_and_spillway(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var crest_y := y_ref + 0.92
	var dxf := _sub_xf(_loc(DAM_POS, crest_y, y_ref), DAM_X, DAM_Z)
	var drop := 9.00 # Extends 9.0 m below crest (to y ~ 17.34 m, cleanly buried 1.1 m below tailrace bed!)

	# --- A. Battered Cyclopaean Granite Dam Wings (NW: x=-29.6..-8.2; SE: x=+8.2..+29.6) ---
	for seg: Array in [[-29.6, -8.2], [8.2, 29.6]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		# Walkable stone crest walkway + coping parapet
		_quad_up_xf(st, dxf, x0, x1, -1.45, 1.35, 0.0, STONE_CAP, F_STONE, 0.12)
		_box_xf(st, dxf, x0, x1, 0.0, 0.18, 1.05, 1.38, STONE_CAP, F_STONE, 0.0, false)
		# Upstream reservoir vertical stone wall (+Z)
		_quad_xf(st, dxf, Vector3(x0, 0.0, 1.35), Vector3(x1, 0.0, 1.35),
			Vector3(x1, -5.5, 1.35), Vector3(x0, -5.5, 1.35), Vector3.BACK, GRANITE_DARK, F_STONE, 0.35)
		# Downstream steeply battered cyclopaean granite face (-Z slopes out from z=-1.45 to z=-5.15!)
		var n_bat := Vector3(0.0, 3.70, -drop).normalized()
		_quad_xf(st, dxf, Vector3(x1, 0.0, -1.45), Vector3(x0, 0.0, -1.45),
			Vector3(x0, -drop, -5.15), Vector3(x1, -drop, -5.15), n_bat, GRANITE_DARK, F_STONE, 0.62)
		# Iron-oxide rust-streaked granite masonry buttress courses on the battered face (Photo 2!)
		_quad_xf(st, dxf, Vector3(x1, -0.45, -1.68), Vector3(x0, -0.45, -1.68),
			Vector3(x0, -drop * 0.55, -3.52), Vector3(x1, -drop * 0.55, -3.52), n_bat, GRANITE_RUST, F_STONE, 0.18)
		# End cheek walls facing the spillway opening
		var inner_x := x1 if x0 < 0.0 else x0
		var inner_n := Vector3.RIGHT if x0 < 0.0 else Vector3.LEFT
		if x0 < 0.0:
			_quad_xf(st, dxf, Vector3(inner_x, 0.0, 1.35), Vector3(inner_x, 0.0, -1.45),
				Vector3(inner_x, -drop, -5.15), Vector3(inner_x, -drop, 1.35), inner_n, GRANITE_RUBBLE, F_STONE, 0.41)
		else:
			_quad_xf(st, dxf, Vector3(inner_x, 0.0, -1.45), Vector3(inner_x, 0.0, 1.35),
				Vector3(inner_x, -drop, 1.35), Vector3(inner_x, -drop, -5.15), inner_n, GRANITE_RUBBLE, F_STONE, 0.41)
		# Rustic dark-timber safety railing along downstream edge of walkable dam wing
		_box_xf(st, dxf, x0 + 0.3, x1 - 0.3, 0.94, 1.04, -1.44, -1.30, TIMBER_DARK, F_MATTE, 0.0, false)
		_box_xf(st, dxf, x0 + 0.3, x1 - 0.3, 0.48, 0.56, -1.42, -1.32, TIMBER_DARK, F_MATTE, 0.0, false)
		for p in 4:
			var rx := lerpf(x0 + 0.6, x1 - 0.6, float(p) / 3.0)
			_pillar_xf(st, dxf, rx - 0.07, rx + 0.07, 0.0, 1.02, -1.44, -1.30, TIMBER_DARK, F_MATTE, 0.0)

	# --- B. Recessed Central Spillway Weir & Animated Glistening Waterfall Cascade (x=-8.2..+8.2) ---
	var weir_y := -0.88 # = lake_y + 0.04 m (right at water overflow level!)
	# Stone weir crest & dark battered rock backing behind the waterfall
	_box_xf(st, dxf, -8.25, 8.25, weir_y - 0.35, weir_y, -1.65, 1.35, GRANITE_DARK, F_STONE, 0.25, false)
	var n_sp := Vector3(0.0, 3.60, -(drop + weir_y)).normalized()
	_quad_xf(st, dxf, Vector3(8.2, weir_y, -1.65), Vector3(-8.2, weir_y, -1.65),
		Vector3(-8.2, -drop, -5.25), Vector3(8.2, -drop, -5.25), n_sp, GRANITE_DARK, F_STONE, 0.50)
	# Animated glistening white-silver waterfall sheet pouring smoothly down the battered spillway (F_CASCADE = 16.0!)
	# UV.x runs 0.0 at top lip -> 1.0 at bottom tailrace so shader wave crests cascade downward!
	_cascade_quad_xf(st, dxf, Vector3(8.05, weir_y + 0.03, -1.72), Vector3(-8.05, weir_y + 0.03, -1.72),
		Vector3(-8.05, -7.75, -5.36), Vector3(8.05, -7.75, -5.36), n_sp, CASCADE_FOAM, 0.15)
	# Thin gleaming water lip sliding across the top of the weir into the cascade
	_cascade_quad_xf(st, dxf, Vector3(8.05, weir_y + 0.04, 1.30), Vector3(-8.05, weir_y + 0.04, 1.30),
		Vector3(-8.05, weir_y + 0.04, -1.72), Vector3(8.05, weir_y + 0.04, -1.72), Vector3.UP, CASCADE_POOL, 0.45)
	# Flanking stone spillway training wing walls descending into the gorge
	for side: float in [-1.0, 1.0]:
		var wx := side * 8.45
		_box_xf(st, dxf, wx - 0.42, wx + 0.42, -drop, 0.24, -6.2, -1.3, GRANITE_RUBBLE, F_STONE, 0.71, false)
	# Rippling turquoise-slate spillway tailrace splash pool at gorge floor (y ~ 18.65 m)
	var pool_y := _gy(src, Vector2(3156.0, -9225.0)) - crest_y + 0.18
	_quad_up_xf(st, dxf, -9.2, 9.2, -11.8, -4.8, pool_y, CASCADE_POOL, F_WATER, 0.30)

	# Historic Dam Plaque near SE abutment (node/485360804)
	_box_xf(st, dxf, 22.8, 25.4, 0.0, 1.35, 0.95, 1.18, SIGN_BROWN, F_MATTE, 0.0, false)
	_label_xf(root, dxf, "LAKE PLACID DAM", Vector3(24.1, 1.05, 1.22),
		Basis.IDENTITY, 2.2, SIGN_GOLD, FONTS.bold(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, dxf, "RESERVOIR NO. 2 • 1898 / CCC 1936", Vector3(24.1, 0.78, 1.22),
		Basis.IDENTITY, 2.35, TEXT_CREAM, FONTS.caps(), SIGN_CLOSE, 2, TEXT_DARK)

	# --- C. Downstream Lake Placid Trail Wooden Footbridge (way/40253863, visible in Photo 2!) ---
	var dbr_y := maxf(_gy(src, DAM_BR_POS - DAM_BR_X * 8.0), _gy(src, DAM_BR_POS + DAM_BR_X * 8.0)) + 0.32
	var bxf := _sub_xf(_loc(DAM_BR_POS, dbr_y, y_ref), DAM_BR_X, DAM_BR_Z)
	_box_xf(st, bxf, -8.2, 8.2, -0.18, 0.0, -1.20, 1.20, TIMBER_WARM, F_MATTE, 0.0, true)
	# Dark timber stringers, stone end abutments & 4 mid-creek timber pilings
	_box_xf(st, bxf, -8.2, 8.2, -0.44, -0.16, -1.16, -0.96, TIMBER_DARK, F_MATTE, 0.0, true)
	_box_xf(st, bxf, -8.2, 8.2, -0.44, -0.16, 0.96, 1.16, TIMBER_DARK, F_MATTE, 0.0, true)
	for sx: float in [-8.3, 8.3]:
		_box_xf(st, bxf, sx - 0.55, sx + 0.55, -2.8, -0.04, -1.35, 1.35, GRANITE_RUBBLE, F_STONE, 0.2, false)
	for px: float in [-3.4, 3.4]:
		for pz: float in [-1.02, 1.02]:
			_pillar_xf(st, bxf, px - 0.14, px + 0.14, -3.2, -0.16, pz - 0.14, pz + 0.14, TIMBER_DARK, F_MATTE, 0.0)
	# Dual horizontal wooden bridge guardrails & posts
	for sz: float in [-1.18, 1.18]:
		_box_xf(st, bxf, -8.2, 8.2, 0.92, 1.02, sz - 0.06, sz + 0.06, TIMBER_DARK, F_MATTE, 0.0, false)
		_box_xf(st, bxf, -8.2, 8.2, 0.46, 0.54, sz - 0.05, sz + 0.05, TIMBER_DARK, F_MATTE, 0.0, false)
		for p in 4:
			var rx := lerpf(-7.9, 7.9, float(p) / 3.0)
			_pillar_xf(st, bxf, rx - 0.06, rx + 0.06, 0.0, 1.04, sz - 0.06, sz + 0.06, TIMBER_DARK, F_MATTE, 0.0)
	# Smooth timber approach ramps on both ends of footbridge
	for end_s: float in [-1.0, 1.0]:
		var ep := DAM_BR_POS + DAM_BR_X * (end_s * 10.4)
		var edy := _gy(src, ep) - dbr_y
		var x_in := end_s * 8.15
		var x_out := end_s * 10.4
		if end_s < 0.0:
			_quad_xf(st, bxf, Vector3(x_out, edy, -1.18), Vector3(x_in, 0.0, -1.18),
				Vector3(x_in, 0.0, 1.18), Vector3(x_out, edy, 1.18), Vector3(edy, 2.25, 0.0).normalized(), TIMBER_WARM, F_MATTE, 0.0)
		else:
			_quad_xf(st, bxf, Vector3(x_in, 0.0, -1.18), Vector3(x_out, edy, -1.18),
				Vector3(x_out, edy, 1.18), Vector3(x_in, 0.0, 1.18), Vector3(-edy, 2.25, 0.0).normalized(), TIMBER_WARM, F_MATTE, 0.0)


# ==============================================================================
# 4. CCC STONE-AND-TIMBER PICNIC SHELTER #1 (NRHP S-1, SE LAKE PLACID OVERLOOK)
# ==============================================================================

static func _build_shelter_1(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var s1y := _s1_y(src)
	var xf := _sub_xf(_loc(S1_POS, s1y, y_ref), S1_X, S1_Z)

	# Deep rubble-granite foundation plinth + iconic T-shaped CCC brick floor (NRHP S-1!)
	_box_xf(st, xf, -5.75, 5.75, -2.35, -0.06, -3.25, 3.25, GRANITE_DARK, F_STONE, 0.25, false)
	_box_xf(st, xf, -1.85, 1.85, -2.35, -0.06, 3.15, 5.45, GRANITE_DARK, F_STONE, 0.45, false)
	_box_xf(st, xf, -5.78, 5.78, -0.08, 0.0, -3.28, 3.28, BRICK_FLOOR, F_BRICK, 0.10, false)
	_box_xf(st, xf, -1.82, 1.82, -0.08, 0.0, 3.20, 5.42, BRICK_FLOOR, F_BRICK, 0.15, false)
	# Granite entry steps on NW lakefront side (-Z)
	var st_dy := _gy(src, S1_POS - S1_Z * 5.2) - s1y
	_quad_xf(st, xf, Vector3(-1.5, 0.0, -3.25), Vector3(1.5, 0.0, -3.25),
		Vector3(1.5, st_dy, -5.2), Vector3(-1.5, st_dy, -5.2), Vector3(0.0, 1.95, st_dy).normalized(), STONE_CAP, F_STONE, 0.0)

	# Massive exterior rubble-stone chimney & arched hearth on the projecting +Z bay (NRHP S-1!)
	_box_xf(st, xf, -1.45, 1.45, -2.2, 2.75, 4.10, 5.55, GRANITE_RUBBLE, F_STONE, 0.35, false)
	_box_xf(st, xf, -0.88, 0.88, 2.75, 6.15, 4.25, 5.42, GRANITE_RUBBLE, F_STONE, 0.62, false)
	_box_xf(st, xf, -1.00, 1.00, 6.15, 6.32, 4.15, 5.52, STONE_CAP, F_STONE, 0.0, true)
	# Recessed dark firebox opening + heavy rustic wooden mantelpiece & stone hearth slab
	_box_xf(st, xf, -0.78, 0.78, 0.14, 1.38, 3.96, 4.18, IRON_DARK, F_MATTE, 0.0, false)
	_box_xf(st, xf, -1.55, 1.55, 1.54, 1.74, 3.72, 4.16, TIMBER_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -1.48, 1.48, 0.0, 0.18, 3.50, 4.12, STONE_CAP, F_STONE, 0.0, false)

	# 8 squared dark-stained log columns on stone plinth bases + angled knee braces
	for px: float in [-5.35, -1.85, 1.85, 5.35]:
		for pz: float in [-2.85, 2.85]:
			_box_xf(st, xf, px - 0.32, px + 0.32, 0.0, 0.88, pz - 0.32, pz + 0.32, GRANITE_RUBBLE, F_STONE, 0.2, false)
			_pillar_xf(st, xf, px - 0.15, px + 0.15, 0.88, 2.86, pz - 0.15, pz + 0.15, TIMBER_DARK, F_MATTE, 0.0)
	# Heavy perimeter timber roof plates & 4 timber king-post truss tie beams
	_box_xf(st, xf, -5.55, 5.55, 2.74, 2.98, -2.98, -2.72, TIMBER_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -5.55, 5.55, 2.74, 2.98, 2.72, 2.98, TIMBER_DARK, F_MATTE, 0.0, true)
	for tx: float in [-5.35, -1.85, 1.85, 5.35]:
		_box_xf(st, xf, tx - 0.11, tx + 0.11, 2.76, 2.98, -2.85, 2.85, TIMBER_DARK, F_MATTE, 0.0, true)

	# Cross-gabled dark wood-shingled roof (main E-W ridge + projecting hearth bay gable)
	var ry := 4.92
	var ey := 2.78
	var n_n := Vector3(0.0, 3.75, -(ry - ey)).normalized()
	var n_s := Vector3(0.0, 3.75, ry - ey).normalized()
	_quad_xf(st, xf, Vector3(-6.25, ry, 0.0), Vector3(6.25, ry, 0.0),
		Vector3(6.25, ey, -3.75), Vector3(-6.25, ey, -3.75), n_n, ROOF_SHINGLE, F_MATTE, 0.0)
	_quad_xf(st, xf, Vector3(6.25, ry, 0.0), Vector3(-6.25, ry, 0.0),
		Vector3(-6.25, ey, 3.75), Vector3(6.25, ey, 3.75), n_s, ROOF_SHINGLE, F_MATTE, 0.0)
	_box_xf(st, xf, -6.30, 6.30, ry - 0.05, ry + 0.12, -0.14, 0.14, ROOF_RIDGE, F_MATTE, 0.0, false)
	# Projecting cross-gable over fireplace alcove
	var n_e := Vector3(ry - ey, 2.35, 0.0).normalized()
	var n_w := Vector3(-(ry - ey), 2.35, 0.0).normalized()
	_quad_xf(st, xf, Vector3(0.0, 4.55, 0.5), Vector3(0.0, 4.55, 5.45),
		Vector3(2.35, ey, 5.45), Vector3(2.35, ey, 0.5), n_e, ROOF_SHINGLE, F_MATTE, 0.0)
	_quad_xf(st, xf, Vector3(0.0, 4.55, 5.45), Vector3(0.0, 4.55, 0.5),
		Vector3(-2.35, ey, 0.5), Vector3(-2.35, ey, 5.45), n_w, ROOF_SHINGLE, F_MATTE, 0.0)
	# Wood-shake gable infill triangles + warm hanging shelter lantern
	_tri_xf(st, xf, Vector3(5.45, ry, 0.0), Vector3(5.45, 2.92, -3.05), Vector3(5.45, 2.92, 3.05), Vector3.RIGHT, SHAKE_GABLE, F_MATTE, 0.0)
	_tri_xf(st, xf, Vector3(-5.45, ry, 0.0), Vector3(-5.45, 2.92, 3.05), Vector3(-5.45, 2.92, -3.05), Vector3.LEFT, SHAKE_GABLE, F_MATTE, 0.0)
	_box_xf(st, xf, -0.14, 0.14, 2.48, 2.78, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.2, true)

	# 3 heavy-timber CCC picnic tables inside Shelter #1
	for tx: float in [-3.5, 0.0, 3.5]:
		_picnic_table(st, xf, tx, -0.4, 2.1, 0.0)

	_label_xf(root, xf, "CCC SHELTER #1  •  1936", Vector3(0.0, 3.16, -3.12),
		Basis(Vector3.UP, PI), 3.4, SIGN_GOLD, FONTS.bold(), SIGN_NEAR, 3, TEXT_DARK)


# ==============================================================================
# 5. CCC STONE-AND-TIMBER PICNIC SHELTER #3 (ATHLETIC FIELD / TRAILHEAD PAVILION)
# ==============================================================================

static func _build_shelter_3(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var s3y := _s3_y(src)
	var xf := _sub_xf(_loc(S3_POS, s3y, y_ref), S3_X, S3_Z)

	# Rubble-stone veneer foundation plinth + walkable 12.6 m x 30.0 m pavilion slab
	_box_xf(st, xf, -6.32, 6.32, -1.85, -0.06, -15.02, 15.02, GRANITE_DARK, F_STONE, 0.18, false)
	_box_xf(st, xf, -6.36, 6.36, -0.08, 0.0, -15.06, 15.06, STONE_CAP, F_STONE, 0.05, false)
	# Smooth stone approach ramp on Ball Field (+X) side
	var r_dy := _gy(src, S3_POS + S3_X * 8.45) - s3y
	_quad_xf(st, xf, Vector3(6.30, 0.0, -2.3), Vector3(8.45, r_dy, -2.3),
		Vector3(8.45, r_dy, 2.3), Vector3(6.30, 0.0, 2.3), Vector3(-r_dy, 2.15, 0.0).normalized(), STONE_CAP, F_STONE, 0.0)

	# 12 chunky native rubble-stone piers (6 per side) + squared dark timber posts
	for side: float in [-1.0, 1.0]:
		var px := side * 5.80
		for i in 6:
			var pz: float = [-14.2, -8.5, -2.8, 2.8, 8.5, 14.2][i]
			_box_xf(st, xf, px - 0.40, px + 0.40, 0.0, 1.10, pz - 0.40, pz + 0.40, GRANITE_RUBBLE, F_STONE, 0.13 * float(i), false)
			_pillar_xf(st, xf, px - 0.16, px + 0.16, 1.10, 3.06, pz - 0.16, pz + 0.16, TIMBER_DARK, F_MATTE, 0.0)
		# Continuous side roof eave beams
		_box_xf(st, xf, px - 0.18, px + 0.18, 2.92, 3.18, -14.8, 14.8, TIMBER_DARK, F_MATTE, 0.0, true)

	# 6 heavy timber king-post roof trusses spanning the 11.6 m pavilion width + 3 hanging lanterns
	for pz: float in [-14.2, -8.5, -2.8, 2.8, 8.5, 14.2]:
		_box_xf(st, xf, -5.80, 5.80, 2.94, 3.18, pz - 0.12, pz + 0.12, TIMBER_DARK, F_MATTE, 0.0, true)
		_pillar_xf(st, xf, -0.11, 0.11, 3.18, 5.45, pz - 0.11, pz + 0.11, TIMBER_DARK, F_MATTE, 0.0)
	for lz: float in [-8.5, 0.0, 8.5]:
		_box_xf(st, xf, -0.15, 0.15, 2.68, 2.96, lz - 0.15, lz + 0.15, LAMP_WARM, F_LAMP, 0.4, true)

	# Massive South Gable Rubble-Stone Fireplace & Tapered Chimney (z = +13.7..+15.4)
	_box_xf(st, xf, -1.75, 1.75, -1.6, 3.10, 13.75, 15.35, GRANITE_RUBBLE, F_STONE, 0.48, false)
	_box_xf(st, xf, -1.05, 1.05, 3.10, 6.75, 13.95, 15.20, GRANITE_RUBBLE, F_STONE, 0.73, false)
	_box_xf(st, xf, -1.18, 1.18, 6.75, 6.94, 13.85, 15.30, STONE_CAP, F_STONE, 0.0, true)
	_box_xf(st, xf, -0.92, 0.92, 0.16, 1.48, 13.55, 13.80, IRON_DARK, F_MATTE, 0.0, false)
	_box_xf(st, xf, -1.85, 1.85, 1.62, 1.84, 13.35, 13.82, TIMBER_DARK, F_MATTE, 0.0, true)

	# Long lateral-gabled wood-shingled CCC roof (ridge along Z at x=0, y=5.65)
	var ry := 5.65
	var ey := 2.94
	var ex := 6.95
	var n_e := Vector3(ry - ey, ex, 0.0).normalized()
	var n_w := Vector3(-(ry - ey), ex, 0.0).normalized()
	_quad_xf(st, xf, Vector3(0.0, ry, -15.75), Vector3(0.0, ry, 15.75),
		Vector3(ex, ey, 15.75), Vector3(ex, ey, -15.75), n_e, ROOF_SHINGLE, F_MATTE, 0.0)
	_quad_xf(st, xf, Vector3(0.0, ry, 15.75), Vector3(0.0, ry, -15.75),
		Vector3(-ex, ey, -15.75), Vector3(-ex, ey, 15.75), n_w, ROOF_SHINGLE, F_MATTE, 0.0)
	_box_xf(st, xf, -0.16, 0.16, ry - 0.06, ry + 0.14, -15.82, 15.82, ROOF_RIDGE, F_MATTE, 0.0, false)
	# North & South wood-shake gable triangles
	_tri_xf(st, xf, Vector3(0.0, ry, -14.85), Vector3(-6.05, 3.05, -14.85), Vector3(6.05, 3.05, -14.85), Vector3.FORWARD, SHAKE_GABLE, F_MATTE, 0.0)
	_tri_xf(st, xf, Vector3(0.0, ry, 14.85), Vector3(6.05, 3.05, 14.85), Vector3(-6.05, 3.05, 14.85), Vector3.BACK, SHAKE_GABLE, F_MATTE, 0.0)

	# 4 heavy-timber CCC picnic tables in two tidy rows (wide walkable central aisle!)
	for tx: float in [-3.4, 3.4]:
		for tz: float in [-6.5, 6.5]:
			_picnic_table(st, xf, tx, tz, 2.6, PI * 0.5)

	_label_xf(root, xf, "CCC PICNIC SHELTER #3", Vector3(6.05, 3.24, 0.0),
		Basis(Vector3.UP, PI * 0.5), 4.8, SIGN_GOLD, FONTS.heading(), SIGN_NEAR, 4, TEXT_DARK)


# ==============================================================================
# 6. RUSTIC PARK ENTRY SIGN, PARKING INFO BOARD & WEST COVE FOOTBRIDGE / PIER
# ==============================================================================

static func _build_signs_and_west_cove(src, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	# --- A. Rustic SC State Parks Carved Wooden Entry Sign (Park Center approach) ---
	var sgy := _gy(src, SIGN_POS)
	var sgxf := _sub_xf(_loc(SIGN_POS, sgy, y_ref), SIGN_X, SIGN_Z)
	# Twin stacked-granite pillar bases + dark rough-hewn cedar posts
	for sx: float in [-1.95, 1.95]:
		_box_xf(st, sgxf, sx - 0.36, sx + 0.36, -1.15, 0.85, -0.36, 0.36, GRANITE_RUBBLE, F_STONE, 0.3, false)
		_box_xf(st, sgxf, sx - 0.42, sx + 0.42, 0.85, 0.94, -0.42, 0.42, STONE_CAP, F_STONE, 0.0, true)
		_box_xf(st, sgxf, sx - 0.12, sx + 0.12, 0.94, 2.38, -0.12, 0.12, TIMBER_DARK, F_MATTE, 0.0, false)
	# Carved dark-brown wooden SC State Parks sign panel & pitched cedar shingle hood
	_box_xf(st, sgxf, -1.85, 1.85, 0.95, 2.28, -0.14, 0.14, SIGN_BROWN, F_MATTE, 0.0, true)
	_box_xf(st, sgxf, -2.35, 2.35, 2.32, 2.50, -0.42, 0.42, ROOF_SHINGLE, F_MATTE, 0.0, true)
	_box_xf(st, sgxf, -2.40, 2.40, 2.48, 2.58, -0.10, 0.10, ROOF_RIDGE, F_MATTE, 0.0, false)
	# Dual-sided carved gold/cream signage (+Z faces arriving visitors from parking lot; -Z faces Bathhouse)
	for side: float in [-1.0, 1.0]:
		var b := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		var z_off := side * 0.17
		_label_xf(root, sgxf, "PARIS MOUNTAIN STATE PARK", Vector3(0.0, 1.96, z_off),
			b, 3.35, SIGN_GOLD, FONTS.heading(), SIGN_FAR, 4, TEXT_DARK)
		_label_xf(root, sgxf, "LAKE PLACID  •  EST. 1935", Vector3(0.0, 1.56, z_off),
			b, 2.95, TEXT_CREAM, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)
		_label_xf(root, sgxf, "CCC BATHHOUSE  •  SWIMMING  •  KAYAKS", Vector3(0.0, 1.22, z_off),
			b, 3.15, SIGN_GOLD, FONTS.bold(), SIGN_CLOSE, 2, TEXT_DARK)

	# --- B. Lake Placid Parking Lot Trailhead Information Board (node/484114875) ---
	var ify := _gy(src, INFO_POS)
	var ifxf := _sub_xf(_loc(INFO_POS, ify, y_ref), INFO_X, INFO_Z)
	for sx: float in [-1.25, 1.25]:
		_box_xf(st, ifxf, sx - 0.12, sx + 0.12, -0.95, 2.25, -0.12, 0.12, TIMBER_DARK, F_MATTE, 0.0, false)
	_box_xf(st, ifxf, -1.18, 1.18, 0.88, 2.08, -0.12, 0.12, SIGN_BROWN, F_MATTE, 0.0, true)
	_box_xf(st, ifxf, -1.65, 1.65, 2.22, 2.48, -0.52, 0.52, ROOF_SHINGLE, F_MATTE, 0.0, true)
	_label_xf(root, ifxf, "LAKE PLACID TRAILHEAD", Vector3(0.0, 1.72, 0.15),
		Basis.IDENTITY, 2.1, SIGN_GOLD, FONTS.bold(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, ifxf, "PARK CENTER  •  TRAIL MAP", Vector3(0.0, 1.32, 0.15),
		Basis.IDENTITY, 2.0, TEXT_CREAM, FONTS.caps(), SIGN_CLOSE, 2, TEXT_DARK)

	# --- C. West Cove Lake Placid Trail Wooden Footbridge (way/40253859) & Fishing Pier (way/40253857) ---
	var wby := maxf(y_ref + 0.50, maxf(_gy(src, WEST_BR_POS - WEST_BR_X * 9.5), _gy(src, WEST_BR_POS + WEST_BR_X * 9.5)) + 0.18)
	var wbxf := _sub_xf(_loc(WEST_BR_POS, wby, y_ref), WEST_BR_X, WEST_BR_Z)
	_box_xf(st, wbxf, -10.5, 10.5, -0.18, 0.0, -1.12, 1.12, TIMBER_WARM, F_MATTE, 0.0, true)
	for sx: float in [-10.4, 10.4]:
		_box_xf(st, wbxf, sx - 0.5, sx + 0.5, -2.4, -0.04, -1.25, 1.25, GRANITE_RUBBLE, F_STONE, 0.3, false)
	for px: float in [-4.5, 0.0, 4.5]:
		for pz: float in [-0.95, 0.95]:
			_pillar_xf(st, wbxf, px - 0.12, px + 0.12, -2.8, -0.14, pz - 0.12, pz + 0.12, TIMBER_DARK, F_MATTE, 0.0)
	for sz: float in [-1.10, 1.10]:
		_box_xf(st, wbxf, -10.5, 10.5, 0.90, 1.00, sz - 0.06, sz + 0.06, TIMBER_DARK, F_MATTE, 0.0, false)
		_box_xf(st, wbxf, -10.5, 10.5, 0.45, 0.53, sz - 0.05, sz + 0.05, TIMBER_DARK, F_MATTE, 0.0, false)
	# Small West Cove lakeside timber fishing pier at lake_y + 0.45 m
	var wpxf := _sub_xf(_loc(WEST_PIER_POS, y_ref + 0.45, y_ref), WEST_PIER_X, WEST_PIER_Z)
	_box_xf(st, wpxf, -4.2, 4.2, -0.16, 0.0, -1.15, 1.15, DECK_LIGHT, F_MATTE, 0.0, true)
	for px: float in [-3.8, 0.0, 3.8]:
		for pz: float in [-1.0, 1.0]:
			_pillar_xf(st, wpxf, px - 0.11, px + 0.11, -3.8, -0.12, pz - 0.11, pz + 0.11, TIMBER_DARK, F_MATTE, 0.0)


# ==============================================================================
# SHARED FURNITURE & LOW-LEVEL GEOMETRY HELPERS (single SurfaceTool, indexed)
# ==============================================================================

static func _picnic_table(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, length: float, yaw: float) -> void:
	var txf := xf * Transform3D(Basis(Vector3.UP, yaw), Vector3(cx, 0.0, cz))
	var hl := length * 0.5
	# Heavy-timber tabletop + dual attached benches + twin support cleats (46 tris/table)
	_box_xf(st, txf, -hl, hl, 0.72, 0.80, -0.42, 0.42, TIMBER_WARM, F_MATTE, 0.0, false)
	_box_xf(st, txf, -hl, hl, 0.42, 0.48, -0.84, -0.54, TIMBER_WARM, F_MATTE, 0.0, false)
	_box_xf(st, txf, -hl, hl, 0.42, 0.48, 0.54, 0.84, TIMBER_WARM, F_MATTE, 0.0, false)
	for lx: float in [-hl + 0.32, hl - 0.32]:
		_pillar_xf(st, txf, lx - 0.07, lx + 0.07, 0.0, 0.72, -0.74, 0.74, TIMBER_DARK, F_MATTE, 0.0)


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


static func _beam_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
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
	_quad_xf(st, xf, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_quad_xf(st, xf, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_quad_xf(st, xf, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_quad_xf(st, xf, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _pillar_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_xf(st, xf, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, fin, seed)
	_quad_xf(st, xf, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, fin, seed)


static func _box_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float, with_bottom := false) -> void:
	_quad_xf(st, xf, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.BACK, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3.FORWARD, col, fin, seed)
	_quad_xf(st, xf, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3.RIGHT, col, fin, seed)
	_quad_xf(st, xf, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3.LEFT, col, fin, seed)
	_quad_xf(st, xf, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col, fin, seed)
	if with_bottom:
		_quad_xf(st, xf, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3.DOWN, col, fin, seed)


static func _quad_up_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y: float, col: Color, fin: float, seed: float) -> void:
	_quad_xf(st, xf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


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


## Waterfall cascade quad where UV.x increases from top (tl/tr = 0.0) to bottom (bl/br = 1.0)
## so court_square.gdshader finish 16 animates glistening foam crests flowing downward.
static func _cascade_quad_xf(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var wtl := xf * tl
	var wtr := xf * tr
	var wbr := xf * br
	var wbl := xf * bl
	var uv2 := Vector2(F_CASCADE / 16.0, seed)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(wtl)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(wtr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(wbr)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(wtl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(wbr)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(wbl)


static func _quad_xf(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var wtl := xf * tl
	var wtr := xf * tr
	var wbr := xf * br
	var wbl := xf * bl
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(wtl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(wtr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(wbr)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(wtl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(wbr)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(wbl)
