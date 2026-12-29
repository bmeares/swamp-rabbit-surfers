extends RefCounted
## McPherson Park (120 East Park Avenue, Greenville, SC — founded 1884).
## Greenville's oldest public park, spanning the historic wooded Richland Creek
## valley between East Park Avenue and North Academy Street:
##   1. Historic 18-Hole Miniature Golf Course & Scorecard Kiosk: 16 sculpted
##      hillside synthetic-turf putting lanes traced directly from the 2026
##      Pictometry aerial with red-brick border curbs, white cup rings, pin flags,
##      naturalistic granite boulders, timber bumpers, arched mini-bridge obstacle,
##      flagstone tee connectors, and a timber-and-stone rules/scorecard kiosk.
##   2. Historic 1941 Sears Recreation Center / Sears Shelter (OSM #36): WPA
##      Craftsman stone-masonry lodge with cross-hipped slate roof, ridge skylight
##      cupola, projecting E Park Ave granite-pillared portico, signature rounded
##      south rotunda apse bay, and twin flanking cylindrical stone turrets.
##   3. Historic 1930s Stone-and-Timber Picnic Pavilions:
##      - West Mini-Golf Picnic Shelter (OSM #37): square hipped-roof timber
##        pavilion on stacked-granite piers with picnic tables beside Hole 1.
##      - Mid-Park Hearth Picnic Shelter (OSM #33): hipped-roof stone-and-timber
##        shelter featuring a massive stacked-granite outdoor fireplace chimney.
##   4. Historic Log Cabin ("The Craft Cabin", OSM #35): Appalachian horizontal
##      saddle-notched log cabin with covered timber front porch & stone chimney.
##   5. Park Restroom Cabana (OSM #34): WPA stone-wainscot & timber utility lodge.
##   6. Stone-and-Bronze "MCPHERSON PARK • EST. 1884" Entrance Monument & 1965
##      SC Historical Marker along East Park Avenue, plus the restored 1912
##      Octagonal Bandstand Gazebo on the west circular stone terrace.
##   7. Regulation Lighted Blue-and-Green Tennis Courts on their terraced stone
##      retaining pad below Sears Recreation Center.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (mcpherson_park_2026.jpg /
##   mcpherson_park_core_2026.jpg):
##     https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9172278.402495518%2C4144257.7546691997%2C-9171818.402495518%2C4144717.7546691997&bboxSR=3857&imageSR=3857&size=960%2C960&format=jpg&f=image
## - OSM building footprints #33, #34, #35, #36, #37 in game/data/buildings.json
## - City of Greenville Parks & Recreation / SC Department of Archives & History
##   East Park Historic District & 1941 WPA Sears Shelter survey
##
## One joined opaque SurfaceTool mesh (st.index(), court_square.gdshader) plus
## distance-culled Label3D civic signage and solid BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(612.0, -1342.0)

const ARCH_RANGE := 750.0
const SIGN_FAR := 260.0
const SIGN_NEAR := 150.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Exact OSM footprints inside McPherson Park replaced by authored architecture
const REPLACED_CENTERS := [
	Vector2(598.50, -1331.20), # OSM #33 Mid-Park Hearth Picnic Shelter
	Vector2(663.60, -1280.40), # OSM #34 SE Parking Restroom Cabana
	Vector2(699.90, -1310.20), # OSM #35 Historic Log Cabin ("Craft Cabin")
	Vector2(626.30, -1363.00), # OSM #36 1941 WPA Sears Recreation Center / Shelter
	Vector2(556.70, -1361.90), # OSM #37 West Mini-Golf Picnic Shelter
]

# Sub-structure anchors and orthonormal 2D frames (det = +1: ALONG x UP = OUT)
const SEARS_POS := Vector2(631.35, -1376.40)     # Midpoint of E Park Ave north wall
const SEARS_X := Vector2(0.9405, 0.3398)         # ESE along north facade
const SEARS_Z := Vector2(-0.3398, 0.9405)        # SSW into park toward tennis courts

const SHELTER_W_POS := Vector2(556.70, -1361.90) # OSM #37 West Mini-Golf Pavilion
const SHELTER_W_X := Vector2(0.9222, 0.3867)
const SHELTER_W_Z := Vector2(-0.3867, 0.9222)

const SHELTER_M_POS := Vector2(598.50, -1331.20) # OSM #33 Mid-Park Hearth Pavilion
const SHELTER_M_X := Vector2(0.8496, 0.5274)
const SHELTER_M_Z := Vector2(-0.5274, 0.8496)

const CABIN_POS := Vector2(699.90, -1310.20)     # OSM #35 Historic Log Cabin
const CABIN_X := Vector2(0.8333, 0.5528)         # SE along gable ridge
const CABIN_Z := Vector2(-0.5528, 0.8333)        # SW toward parking lot footpath

const RESTROOM_POS := Vector2(663.60, -1280.40)  # OSM #34 SE Parking Cabana
const RESTROOM_X := Vector2(0.8900, 0.4559)
const RESTROOM_Z := Vector2(-0.4559, 0.8900)

const MONUMENT_POS := Vector2(648.00, -1370.20)  # E Park Ave Entry Monument (clear of sidewalk[1289])
const MONUMENT_X := Vector2(0.9749, 0.2225)      # ESE parallel to East Park Ave
const MONUMENT_Z := Vector2(-0.2225, 0.9749)     # +Z into park; -Z faces East Park Ave directly
const MARKER_POS := Vector2(643.20, -1371.50)    # 1965 SC Historical Marker

const BANDSTAND_POS := Vector2(591.50, -1376.20) # West E Park Ave stone plaza & 1912 Bandstand
const KIOSK_POS := Vector2(559.50, -1354.20)     # Mini-Golf Scorecard & Rules Kiosk beside Hole 1

const TENNIS_POS := Vector2(626.50, -1322.50)    # Twin regulation lighted blue/green tennis courts
const TENNIS_X := Vector2(0.9160, 0.4012)        # Along court baseline axis
const TENNIS_Z := Vector2(-0.4012, 0.9160)       # Across the two courts

# 16 sculpted Miniature Golf putting lanes traced directly from 2026 Pictometry aerial
# [tee_xz, mid_xz (or null for straight), cup_xz, half_width, obstacle_kind]
# obstacle_kind: 0=none, 1=boulder, 2=timber_bumpers, 3=mini_bridge
const MINIGOLF_HOLES := [
	[Vector2(559.0, -1352.0), null,                     Vector2(550.2, -1355.2), 0.95, 2], # 1  Top hero lane by Shelter #37
	[Vector2(546.8, -1355.4), Vector2(543.2, -1353.8),  Vector2(542.2, -1350.0), 0.90, 1], # 2  NW curving dogleg
	[Vector2(540.0, -1346.6), null,                     Vector2(547.2, -1346.0), 0.92, 0], # 3  Upper-west twin-bulb lane
	[Vector2(549.2, -1349.6), Vector2(553.0, -1347.2),  Vector2(556.8, -1345.0), 0.95, 2], # 4  Upper-center diagonal
	[Vector2(561.5, -1350.4), null,                     Vector2(567.8, -1345.8), 0.90, 1], # 5  Upper-east ridge lane
	[Vector2(570.5, -1343.6), null,                     Vector2(575.8, -1341.8), 1.35, 0], # 6  East-north kidney green
	[Vector2(577.4, -1339.8), Vector2(578.8, -1336.8),  Vector2(577.6, -1333.5), 0.92, 1], # 7  Far-east south sweep
	[Vector2(569.2, -1338.8), null,                     Vector2(574.8, -1334.2), 0.95, 3], # 8  Mid-east arched mini-bridge
	[Vector2(561.4, -1339.6), Vector2(564.2, -1338.6),  Vector2(566.4, -1335.4), 0.90, 0], # 9  Mid-center S-curve
	[Vector2(559.4, -1343.4), Vector2(557.8, -1340.6),  Vector2(554.2, -1339.4), 0.90, 1], # 10 Central hillside bowl
	[Vector2(543.4, -1342.4), null,                     Vector2(536.6, -1340.6), 0.90, 2], # 11 Far-west upper terrace
	[Vector2(538.4, -1336.4), null,                     Vector2(534.8, -1331.4), 0.92, 1], # 12 Far-SW creek slope
	[Vector2(538.6, -1327.8), null,                     Vector2(545.6, -1324.8), 0.88, 0], # 13 SW lower fairway
	[Vector2(558.2, -1335.2), null,                     Vector2(565.0, -1333.6), 0.90, 2], # 14 Mid-south straightaway
	[Vector2(568.2, -1331.2), null,                     Vector2(575.8, -1329.8), 0.90, 1], # 15 SE lower bank
	[Vector2(571.0, -1324.8), null,                     Vector2(578.6, -1324.4), 1.05, 0], # 16 SE finishing green (Hole 18)
]

# Authentic McPherson Park palette (sRGB vertex colors; court_square.gdshader squares to linear)
const STONE_WPA := Color("9a9387")       # Greenville WPA grey-warm granite masonry
const STONE_LIGHT := Color("bcb5a7")     # Limestone copings, turret caps, window sills
const STONE_DARK := Color("716b62")      # Mossy granite boulders, shaded stonework
const FLAGSTONE := Color("c4bcb0")       # Concrete/flagstone slabs & stepping pads
const BRICK_RED := Color("a84836")       # Classic red-brick mini-golf curbs
const BRICK_DARK := Color("823628")      # Brick terrace base / firebox lining

const ROOF_SLATE := Color("464c52")      # Sears Shelter & Bandstand dark slate roof
const ROOF_BROWN := Color("6d5543")      # Historic picnic pavilion & log cabin shingles
const ROOF_TRIM := Color("2e3236")       # Charcoal fascia & gutters
const SIDING_WARM := Color("b8966e")     # Sears rotunda & cabana warm wood siding
const LOG_WARM := Color("9c6c42")        # Weathered saddle-notched cabin logs
const LOG_DARK := Color("744c2c")        # Shaded log courses & heavy pavilion beams
const TIMBER_CEDAR := Color("b8804c")    # Picnic tables, bridge, kiosk, cabin porch
const TIMBER_SOFFIT := Color("caa06e")   # Warm timber eaves underside
const CREAM_TRIM := Color("ebe4d4")      # Bandstand columns & historic trim

const TURF_GREEN := Color("2c7a4e")      # Classic McPherson Park emerald putting turf
const TURF_LIGHT := Color("388e5c")      # Alternating sunlit putting turf green
const TEE_MAT := Color("425048")         # Dark rubber tee-off pad
const CUP_WHITE := Color("f0f2ee")       # White cup liner & court markings
const FLAG_RED := Color("d43d32")        # Mini-golf pin flags (odd holes)
const FLAG_GOLD := Color("e6b63c")       # Mini-golf pin flags (even holes)

const COURT_BLUE := Color("2f6094")      # US Open blue inner tennis courts
const COURT_GREEN := Color("3d6e4c")     # Forest-green tennis court apron
const FENCE_DARK := Color("26322b")      # Dark green-black chain-link frame & net

const BRONZE_DARK := Color("362d22")     # Aged bronze monument plaque & marker tablet
const BRONZE_GOLD := Color("b9944e")     # Raised bronze border & finial accents
const GLASS_WARM := Color("9bb0bc")      # Multi-pane window glazing
const SHOP_GLOW := Color("ffe4b0")       # Warm interior entryway / kiosk lighting
const LAMP_WARM := Color("ffe098")       # Heritage lanterns & pavilion bulbs

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 25.0:
			return true
	return false


static func _rect_ring(center: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> PackedVector2Array:
	return PackedVector2Array([
		center - ax * hx - az * hz,
		center + ax * hx - az * hz,
		center + ax * hx + az * hz,
		center - ax * hx + az * hz,
	])


static func _oct_ring(center: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 8:
		var a := float(i) * TAU / 8.0
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	return pts


## Tight tree/prop clearing rings ONLY around authored McPherson Park structures,
## preserving the mature hardwood canopy and Richland Creek ravine trees around them.
static func clearings() -> Array[PackedVector2Array]:
	var sears_c := SEARS_POS + SEARS_Z * 11.8
	return [
		_rect_ring(sears_c, SEARS_X, SEARS_Z, 12.8, 14.5),                  # Sears Recreation Center (#36)
		_rect_ring(SHELTER_W_POS, SHELTER_W_X, SHELTER_W_Z, 6.0, 5.8),      # West Mini-Golf Shelter (#37)
		_rect_ring(SHELTER_M_POS, SHELTER_M_X, SHELTER_M_Z, 5.2, 4.6),      # Mid-Park Hearth Shelter (#33)
		_rect_ring(CABIN_POS, CABIN_X, CABIN_Z, 7.2, 7.2),                  # Historic Log Cabin (#35)
		_rect_ring(RESTROOM_POS, RESTROOM_X, RESTROOM_Z, 5.5, 3.8),         # SE Parking Cabana (#34)
		_rect_ring(MONUMENT_POS, MONUMENT_X, MONUMENT_Z, 4.5, 2.0),         # E Park Ave Entry Monument
		_oct_ring(BANDSTAND_POS, 5.6),                                      # 1912 Bandstand Stone Plaza
		_rect_ring(TENNIS_POS, TENNIS_X, TENNIS_Z, 17.5, 16.0),             # Twin Lighted Tennis Courts
		PackedVector2Array([                                                # 18-Hole Miniature Golf Course
			Vector2(533.0, -1356.8), Vector2(563.0, -1356.5),
			Vector2(581.5, -1344.5), Vector2(581.5, -1322.5),
			Vector2(533.0, -1322.5),
		]),
	]


static func _gy(w, p: Vector2) -> float:
	return w.ground_y(p, false, false)


static func _max_y_rect(w, c: Vector2, ax: Vector2, az: Vector2, hx: float, hz: float) -> float:
	var ym := _gy(w, c)
	for sx: float in [-hx, hx]:
		for sz: float in [-hz, hz]:
			ym = maxf(ym, _gy(w, c + ax * sx + az * sz))
	return ym


static func _sub_xf_world(pos: Vector3, ax: Vector2, az: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y)), pos)


static func _sub_xf_local(origin_y: float, world_xz: Vector2, y: float, ax: Vector2, az: Vector2) -> Transform3D:
	var rel := Vector3(world_xz.x - ORIGIN.x, y - origin_y, world_xz.y - ORIGIN.y)
	return Transform3D(Basis(Vector3(ax.x, 0.0, ax.y), Vector3.UP, Vector3(az.x, 0.0, az.y)), rel)


static func _collide_box(w, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, xf.translated_local(center))


## Installs solid BoxShape3D colliders for all McPherson Park buildings,
## open-air pavilions (walk-through columns + roofs + picnic tables), cabin,
## bandstand, monument, kiosk, and tennis courts while keeping roads/sidewalks clear.
static func reserve(w) -> void:
	# 1. 1941 Sears Recreation Center / Sears Shelter (#36)
	var sy := _max_y_rect(w, SEARS_POS + SEARS_Z * 6.5, SEARS_X, SEARS_Z, 9.5, 6.5) + 0.08
	var sxf := _sub_xf_world(Vector3(SEARS_POS.x, sy, SEARS_POS.y), SEARS_X, SEARS_Z)
	_collide_box(w, sxf, -9.9, 9.9, -3.5, 4.4, 0.0, 15.0)         # Main stone lodge
	_collide_box(w, sxf, -4.3, 5.2, -1.2, 4.1, -1.4, 0.1)         # North E Park Ave portico
	_collide_box(w, sxf, -7.2, 7.2, -3.5, 4.2, 14.8, 25.0)        # South rounded rotunda apse
	_collide_box(w, sxf, -12.1, -8.3, -3.5, 4.4, 15.0, 19.2)      # West cylindrical stone turret
	_collide_box(w, sxf, 8.1, 11.9, -3.5, 4.4, 14.1, 18.1)        # East cylindrical stone turret
	_collide_box(w, sxf, -10.4, 10.4, 4.1, 7.6, -0.5, 16.5)       # Cross-hipped roof volume

	# 2. West Mini-Golf Picnic Shelter (#37) — open walk-through with solid corner piers, roof & tables
	var wy := _max_y_rect(w, SHELTER_W_POS, SHELTER_W_X, SHELTER_W_Z, 4.8, 4.6) + 0.08
	var wxf := _sub_xf_world(Vector3(SHELTER_W_POS.x, wy, SHELTER_W_POS.y), SHELTER_W_X, SHELTER_W_Z)
	_collide_box(w, wxf, -5.0, 5.0, -2.4, 0.02, -4.8, 4.8)        # Walkable flagstone slab
	_collide_box(w, wxf, -5.5, 5.5, 3.10, 5.15, -5.3, 5.3)        # Hipped roof canopy
	for sx: float in [-4.35, 4.35]:
		for sz: float in [-4.15, 4.15]:
			_collide_box(w, wxf, sx - 0.42, sx + 0.42, 0.0, 3.15, sz - 0.42, sz + 0.42)
	for tx: float in [-2.0, 2.0]:
		_collide_box(w, wxf, tx - 1.15, tx + 1.15, 0.0, 0.78, -1.9, -0.3)
	_collide_box(w, wxf, -1.15, 1.15, 0.0, 0.78, 0.9, 2.5)

	# 3. Mid-Park Hearth Picnic Shelter (#33) — open walk-through + stone fireplace chimney
	var my := _max_y_rect(w, SHELTER_M_POS, SHELTER_M_X, SHELTER_M_Z, 3.9, 3.3) + 0.08
	var mxf := _sub_xf_world(Vector3(SHELTER_M_POS.x, my, SHELTER_M_POS.y), SHELTER_M_X, SHELTER_M_Z)
	_collide_box(w, mxf, -4.0, 4.0, -1.8, 0.02, -3.4, 3.4)        # Slab
	_collide_box(w, mxf, -4.5, 4.5, 3.00, 4.85, -3.9, 3.9)        # Hipped roof
	_collide_box(w, mxf, -1.25, 1.25, -1.8, 5.65, -3.65, -2.55)   # Stone fireplace hearth & chimney
	for sx: float in [-3.4, 3.4]:
		for sz: float in [-2.85, 2.85]:
			_collide_box(w, mxf, sx - 0.38, sx + 0.38, 0.0, 3.05, sz - 0.38, sz + 0.38)
	for tz: float in [-0.75, 1.25]:
		_collide_box(w, mxf, -1.2, 1.2, 0.0, 0.78, tz - 0.75, tz + 0.75)

	# 4. Historic Log Cabin ("The Craft Cabin", #35)
	var cy := _max_y_rect(w, CABIN_POS, CABIN_X, CABIN_Z, 5.4, 5.6) + 0.10
	var cxf := _sub_xf_world(Vector3(CABIN_POS.x, cy, CABIN_POS.y), CABIN_X, CABIN_Z)
	_collide_box(w, cxf, -5.0, 5.0, -2.8, 5.4, -4.2, 3.3)         # Cabin log body & gable roof
	_collide_box(w, cxf, -5.0, 5.0, -2.8, 0.05, 3.3, 5.8)         # Covered front timber porch deck
	_collide_box(w, cxf, -5.2, 5.2, 2.65, 3.65, 3.2, 6.0)         # Front porch roof
	_collide_box(w, cxf, 4.9, 6.2, -2.8, 6.2, -1.2, 1.2)          # Exterior granite chimney

	# 5. SE Parking Restroom Cabana (#34)
	var ry := _max_y_rect(w, RESTROOM_POS, RESTROOM_X, RESTROOM_Z, 4.4, 2.7) + 0.08
	var rxf := _sub_xf_world(Vector3(RESTROOM_POS.x, ry, RESTROOM_POS.y), RESTROOM_X, RESTROOM_Z)
	_collide_box(w, rxf, -4.6, 4.6, -1.6, 4.3, -2.8, 2.8)

	# 6. E Park Ave Stone-and-Bronze Entrance Monument & Historical Marker
	var mon_y := _gy(w, MONUMENT_POS)
	var mon_xf := _sub_xf_world(Vector3(MONUMENT_POS.x, mon_y, MONUMENT_POS.y), MONUMENT_X, MONUMENT_Z)
	_collide_box(w, mon_xf, -3.2, 3.2, -1.2, 2.6, -0.58, 0.58)
	var mk_y := _gy(w, MARKER_POS)
	_collide_box(w, Transform3D(Basis.IDENTITY, Vector3(MARKER_POS.x, mk_y, MARKER_POS.y)), -0.55, 0.55, -0.5, 2.4, -0.35, 0.35)

	# 7. 1912 Octagonal Bandstand Gazebo on west stone plaza
	var by := _max_y_rect(w, BANDSTAND_POS, Vector2.RIGHT, Vector2.DOWN, 4.0, 4.0) + 0.08
	var bxf := Transform3D(Basis.IDENTITY, Vector3(BANDSTAND_POS.x, by, BANDSTAND_POS.y))
	_collide_box(w, bxf, -4.2, 4.2, -1.8, 0.25, -4.2, 4.2)        # Raised stone terrace
	_collide_box(w, bxf, -3.6, 3.6, 3.25, 5.4, -3.6, 3.6)         # Octagonal slate roof
	for i in 8:
		var a := float(i) * TAU / 8.0 + PI / 8.0
		var px := cos(a) * 3.05
		var pz := sin(a) * 3.05
		_collide_box(w, bxf, px - 0.18, px + 0.18, 0.2, 3.3, pz - 0.18, pz + 0.18)

	# 8. Mini-Golf Scorecard Kiosk & mini-bridge obstacle
	var ky := _gy(w, KIOSK_POS)
	var kxf := _sub_xf_world(Vector3(KIOSK_POS.x, ky, KIOSK_POS.y), SHELTER_W_X, SHELTER_W_Z)
	_collide_box(w, kxf, -1.25, 1.25, -0.8, 2.85, -0.55, 0.55)

	# 9. Regulation Twin Tennis Courts (terraced slab + perimeter fence posts + central nets)
	var ty := _max_y_rect(w, TENNIS_POS, TENNIS_X, TENNIS_Z, 16.0, 14.5) + 0.06
	var txf := _sub_xf_world(Vector3(TENNIS_POS.x, ty, TENNIS_POS.y), TENNIS_X, TENNIS_Z)
	_collide_box(w, txf, -16.4, 16.4, -2.5, 0.02, -14.8, 14.8)    # Walkable court slab
	_collide_box(w, txf, -16.5, 16.5, 0.0, 3.1, -15.0, -14.6)     # North fence
	_collide_box(w, txf, -16.5, 16.5, 0.0, 3.1, 14.6, 15.0)       # South fence
	_collide_box(w, txf, -16.6, -16.2, 0.0, 3.1, -14.8, 14.8)     # West fence
	_collide_box(w, txf, 16.2, 16.6, 0.0, 3.1, -14.8, 14.8)       # East fence (leave small entry gap handled by thin rail)
	for cz: float in [-6.8, 6.8]:
		_collide_box(w, txf, -0.15, 0.15, 0.0, 1.10, cz - 5.6, cz + 5.6) # Tennis nets


static func build(w) -> Node3D:
	var y_ref := _gy(w, ORIGIN)
	var root := Node3D.new()
	root.name = "McPhersonPark"
	root.position = Vector3(ORIGIN.x, y_ref, ORIGIN.y)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_sears_recreation_center(w, st, root, y_ref)
	_build_minigolf_course(w, st, root, y_ref)
	_build_west_picnic_shelter(w, st, y_ref)
	_build_mid_hearth_shelter(w, st, y_ref)
	_build_historic_log_cabin(w, st, root, y_ref)
	_build_restroom_cabana(w, st, root, y_ref)
	_build_entrance_monument_and_bandstand(w, st, root, y_ref)
	_build_tennis_courts(w, st, y_ref)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "McPhersonPark_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return root


# ==============================================================================
# 1. HISTORIC 1941 SEARS RECREATION CENTER / SEARS SHELTER (OSM #36)
# ==============================================================================
static func _build_sears_recreation_center(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var sy := _max_y_rect(w, SEARS_POS + SEARS_Z * 6.5, SEARS_X, SEARS_Z, 9.5, 6.5) + 0.08
	var xf := _sub_xf_local(y_ref, SEARS_POS, sy, SEARS_X, SEARS_Z)

	# Main WPA granite rectangular lodge (x = -9.85..+9.85, z = 0.0..14.8, skirt down -3.4m)
	_box_xf(st, xf, -9.85, 9.85, -3.40, 3.85, 0.0, 14.80, STONE_WPA, F_STONE, 0.12)
	# Crisp pale limestone water-table coping belt wrapping the main hall at floor height
	_box_xf(st, xf, -9.95, 9.95, -0.05, 0.18, -0.08, 14.88, STONE_LIGHT, F_STONE, 0.15)

	# Projecting E Park Ave front cross-gable entry portico (x = -4.2..+5.1, z = -1.65..0.0)
	_box_xf(st, xf, -4.40, 5.25, -1.60, 0.06, -1.75, 0.10, FLAGSTONE, F_STONE, 0.21)
	_box_xf(st, xf, -1.40, 2.30, -0.80, -0.06, -2.15, -1.72, STONE_LIGHT, F_STONE, 0.22) # Entry step
	# Four heavy square WPA granite portico pillars
	for px: float in [-4.05, -1.45, 2.35, 4.90]:
		_box_xf(st, xf, px - 0.34, px + 0.34, 0.06, 3.32, -1.62, -0.94, STONE_WPA, F_STONE, 0.25)
		_box_xf(st, xf, px - 0.40, px + 0.40, 3.24, 3.42, -1.68, -0.88, STONE_LIGHT, F_STONE, 0.26)
	# Portico lintel beam + timber soffit + projecting cross-gable roof
	_box_xf(st, xf, -4.45, 5.30, 3.40, 3.92, -1.72, 0.05, ROOF_TRIM, F_MATTE, 0.0, true)
	_gable_roof_z(st, xf, -4.70, 5.55, -2.05, 3.60, 3.85, 6.20, ROOF_SLATE, TIMBER_SOFFIT, STONE_WPA)

	# Front recessed wooden double Craftsman doors + warm transom glazing (facing -Z, E Park Ave)
	_box_xf(st, xf, -0.95, 1.85, 0.06, 2.75, -0.08, 0.04, LOG_DARK, F_MATTE, 0.0)
	_quad_nz_xf(st, xf, -0.80, 0.38, 0.20, 2.58, -0.09, SHOP_GLOW, F_SHOP, 0.33)
	_quad_nz_xf(st, xf, 0.52, 1.70, 0.20, 2.58, -0.09, SHOP_GLOW, F_SHOP, 0.47)
	# Twin glowing heritage porch sconces flanking the front doorway
	for lx: float in [-1.20, 2.10]:
		_box_xf(st, xf, lx - 0.11, lx + 0.11, 2.25, 2.52, -0.22, -0.02, LAMP_WARM, F_LAMP, 0.4)

	# Multi-pane Craftsman windows on north wings, west wall, and east wall
	for wx: float in [-7.35, 7.55]:
		_quad_nz_xf(st, xf, wx - 1.25, wx + 1.25, 1.05, 2.85, -0.05, GLASS_WARM, F_WIN, 0.24)
		_box_xf(st, xf, wx - 1.38, wx + 1.38, 0.94, 1.06, -0.14, 0.02, STONE_LIGHT, F_STONE, 0.0)
	for wz: float in [3.5, 7.6, 11.7]:
		_quad_nx_xf(st, xf, -9.90, 1.05, 2.85, wz - 1.05, wz + 1.05, GLASS_WARM, F_WIN, 0.31 + wz * 0.03)
		_quad_px_xf(st, xf, 9.90, 1.05, 2.85, wz - 1.05, wz + 1.05, GLASS_WARM, F_WIN, 0.42 + wz * 0.03)

	# Main cross-hipped slate-grey roof + central ridge skylight cupola (visible in 2026 aerial)
	_hipped_roof_xf(st, xf, -10.45, 10.45, -0.55, 15.60, 3.82, 7.25, 4.6, 3.2, ROOF_SLATE, TIMBER_SOFFIT)
	_box_xf(st, xf, -1.65, 1.65, 6.85, 7.65, 6.30, 9.00, CREAM_TRIM, F_MATTE, 0.0)
	_box_xf(st, xf, -1.85, 1.85, 7.62, 7.82, 6.10, 9.20, ROOF_SLATE, F_MATTE, 0.0)
	# Broad WPA stacked-granite fireplace chimney rising along west hip slope
	_box_xf(st, xf, -9.65, -7.85, 3.60, 8.15, 5.80, 7.90, STONE_WPA, F_STONE, 0.52)
	_box_xf(st, xf, -9.78, -7.72, 8.12, 8.32, 5.68, 8.02, STONE_LIGHT, F_STONE, 0.55)

	# Iconic rounded south rotunda / apse bay (center = (0.0, 17.7), r = 7.45m, 10 smooth facets)
	# Lower hillside granite basement (-3.40..0.45) + warm Craftsman frame upper wall (0.45..3.75) + conical slate roof
	var rc := Vector2(0.0, 17.7)
	var rr := 7.45
	const APSE_SEGS := 10
	for i in APSE_SEGS:
		var a0 := lerpf(-0.18, PI + 0.18, float(i) / float(APSE_SEGS))
		var a1 := lerpf(-0.18, PI + 0.18, float(i + 1) / float(APSE_SEGS))
		var p0 := rc + Vector2(cos(a0) * rr, sin(a0) * rr)
		var p1 := rc + Vector2(cos(a1) * rr, sin(a1) * rr)
		var mid_a := (a0 + a1) * 0.5
		var n_out := Vector3(cos(mid_a), 0.0, sin(mid_a))
		# Granite hillside retaining base
		_emit_quad_xf(st, xf, Vector3(p1.x, 0.48, p1.y), Vector3(p0.x, 0.48, p0.y),
			Vector3(p0.x, -3.40, p0.y), Vector3(p1.x, -3.40, p1.y), n_out, STONE_WPA, F_STONE, 0.18)
		# Warm wood frame upper curved wall
		_emit_quad_xf(st, xf, Vector3(p1.x, 3.78, p1.y), Vector3(p0.x, 3.78, p0.y),
			Vector3(p0.x, 0.48, p0.y), Vector3(p1.x, 0.48, p1.y), n_out, SIDING_WARM, F_MATTE, 0.0)
		# Tall park-view Craftsman window on every other apse bay
		if i >= 1 and i <= APSE_SEGS - 2 and i % 2 == 1:
			var q0 := p0.lerp(p1, 0.14) + Vector2(n_out.x, n_out.z) * 0.05
			var q1 := p0.lerp(p1, 0.86) + Vector2(n_out.x, n_out.z) * 0.05
			_emit_quad_xf(st, xf, Vector3(q1.x, 3.15, q1.y), Vector3(q0.x, 3.15, q0.y),
				Vector3(q0.x, 0.92, q0.y), Vector3(q1.x, 0.92, q1.y), n_out, GLASS_WARM, F_WIN, 0.25 + float(i) * 0.08)
		# Conical slate roof segment merging smoothly into main roof ridge
		var o0 := rc + Vector2(cos(a0) * (rr + 0.55), sin(a0) * (rr + 0.55))
		var o1 := rc + Vector2(cos(a1) * (rr + 0.55), sin(a1) * (rr + 0.55))
		var apex := Vector3(rc.x, 6.45, rc.y - 1.4)
		var v0 := Vector3(o0.x, 3.72, o0.y)
		var v1 := Vector3(o1.x, 3.72, o1.y)
		var rn := (v0 - apex).cross(v1 - apex).normalized()
		_tri_xf(st, xf, apex, v0, v1, rn, ROOF_SLATE, F_MATTE, 0.0)

	# Twin flanking cylindrical stone turrets / bastions (visible as twin pale caps in 2026 aerial)
	for tur: Vector2 in [Vector2(-10.05, 17.15), Vector2(9.85, 16.05)]:
		_cylinder_xf(st, xf, tur, 1.92, -3.40, 4.05, 8, STONE_WPA, F_STONE, 0.62)
		_cone_cap_xf(st, xf, tur, 2.08, 4.02, 4.82, 8, STONE_LIGHT, F_STONE)

	# Civic entrance plaque above north portico facing East Park Avenue
	var front_dir := -SEARS_Z
	var sign_pos := xf * Vector3(0.45, 3.71, -1.78)
	var sub_pos := xf * Vector3(0.45, 3.49, -1.78)
	_label(root, "SEARS RECREATION CENTER", sign_pos, atan2(front_dir.x, front_dir.y), 6.2,
		CREAM_TRIM, FONTS.caps(), SIGN_FAR, 4, ROOF_TRIM)
	_label(root, "EST. 1941  •  WPA", sub_pos, atan2(front_dir.x, front_dir.y), 2.5,
		BRONZE_GOLD, FONTS.bold(), SIGN_NEAR, 3, ROOF_TRIM)


# ==============================================================================
# 2. HISTORIC 18-HOLE MINIATURE GOLF COURSE & SCORECARD KIOSK
# ==============================================================================
static func _build_minigolf_course(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	for idx in MINIGOLF_HOLES.size():
		var h: Array = MINIGOLF_HOLES[idx]
		var tee: Vector2 = h[0]
		var mid = h[1]
		var cup: Vector2 = h[2]
		var hw: float = float(h[3])
		var obs: int = int(h[4])
		var turf_col := TURF_GREEN if (idx % 2 == 0) else TURF_LIGHT
		var flag_col := FLAG_RED if (idx % 2 == 0) else FLAG_GOLD
		_build_minigolf_hole(w, st, y_ref, tee, mid, cup, hw, obs, turf_col, flag_col, idx)

	# Connecting pale flagstone stepping pads linking tee clusters along the hillside
	var walks := [
		[Vector2(560.5, -1351.8), Vector2(561.2, -1350.6)],
		[Vector2(549.4, -1355.2), Vector2(547.2, -1355.4)],
		[Vector2(541.2, -1349.4), Vector2(540.0, -1347.2)],
		[Vector2(547.6, -1346.5), Vector2(548.8, -1349.2)],
		[Vector2(568.4, -1345.2), Vector2(570.2, -1343.8)],
		[Vector2(577.0, -1333.2), Vector2(575.4, -1333.8)],
		[Vector2(553.5, -1339.4), Vector2(544.0, -1342.2)],
		[Vector2(535.2, -1330.8), Vector2(538.2, -1328.2)],
		[Vector2(576.0, -1329.2), Vector2(571.6, -1325.4)],
	]
	for wk: Array in walks:
		var a: Vector2 = wk[0]
		var b: Vector2 = wk[1]
		var ab := b - a
		var L := ab.length()
		if L < 0.2:
			continue
		var ax := ab / L
		var az := Vector2(-ax.y, ax.x)
		var c := (a + b) * 0.5
		var wy := maxf(_gy(w, a), _gy(w, b)) + 0.05
		var wxf := _sub_xf_local(y_ref, c, wy, ax, az)
		_box_xf(st, wxf, -L * 0.52, L * 0.52, -0.55, 0.03, -0.55, 0.55, FLAGSTONE, F_STONE, 0.14, false)

	# Mini-Golf Scorecard & Rules Kiosk beside Hole 1 & Shelter #37
	var ky := _gy(w, KIOSK_POS) + 0.04
	var kxf := _sub_xf_local(y_ref, KIOSK_POS, ky, SHELTER_W_X, SHELTER_W_Z)
	_box_xf(st, kxf, -1.25, 1.25, -0.75, 0.06, -0.58, 0.58, FLAGSTONE, F_STONE, 0.2, false)
	# Twin stacked-granite base pedestals + dark cedar posts
	for px: float in [-0.92, 0.92]:
		_box_xf(st, kxf, px - 0.24, px + 0.24, 0.06, 0.85, -0.24, 0.24, STONE_WPA, F_STONE, 0.31, false)
		_box_xf(st, kxf, px - 0.10, px + 0.10, 0.85, 2.28, -0.10, 0.10, LOG_DARK, F_MATTE, 0.0, false)
	# Cedar framed scorecard & rules display cabinet + warm interior wash
	_box_xf(st, kxf, -0.82, 0.82, 0.95, 2.02, -0.10, 0.10, TIMBER_CEDAR, F_MATTE, 0.0, false)
	_quad_pz_xf(st, kxf, -0.72, 0.72, 1.05, 1.92, 0.11, CREAM_TRIM, F_MATTE, 0.0)
	_quad_nz_xf(st, kxf, -0.72, 0.72, 1.05, 1.92, -0.11, CREAM_TRIM, F_MATTE, 0.0)
	_box_xf(st, kxf, -0.35, 0.35, 2.06, 2.16, -0.06, 0.06, LAMP_WARM, F_LAMP, 0.3, false)
	# Small pitched shingle gable hood over kiosk
	_gable_roof_x(st, kxf, -1.35, 1.35, -0.68, 0.68, 2.24, 2.86, ROOF_BROWN, TIMBER_SOFFIT)
	# Crisp distance-culled Mini-Golf signage on both sides of the kiosk
	var fz := SHELTER_W_Z
	_label(root, "MINIATURE GOLF", kxf * Vector3(0.0, 1.66, 0.14), atan2(fz.x, fz.y), 1.32,
		TURF_GREEN.darkened(0.25), FONTS.heading(), SIGN_NEAR, 2, CREAM_TRIM)
	_label(root, "18 HOLES • FREE PLAY\nBRING PUTTER & BALL", kxf * Vector3(0.0, 1.30, 0.14), atan2(fz.x, fz.y), 1.24,
		BRONZE_DARK, FONTS.bold(), SIGN_NEAR, 0, Color.BLACK)
	_label(root, "MINIATURE GOLF", kxf * Vector3(0.0, 1.66, -0.14), atan2(-fz.x, -fz.y), 1.32,
		TURF_GREEN.darkened(0.25), FONTS.heading(), SIGN_NEAR, 2, CREAM_TRIM)


static func _build_minigolf_hole(w, st: SurfaceTool, y_ref: float, tee: Vector2, mid, cup: Vector2,
		hw: float, obs: int, turf_col: Color, flag_col: Color, idx: int) -> void:
	# Anchor each hole cleanly above its own local terrain endpoints with a -0.80 m brick terrace base
	var y_top := maxf(_gy(w, tee), _gy(w, cup))
	if mid != null:
		y_top = maxf(y_top, _gy(w, mid as Vector2))
	y_top += 0.14
	var skirt := -0.85
	var seed_b := 0.11 + float(idx) * 0.04

	# Build 1 or 2 straight fairway segments with red-brick border curbs
	var segs: Array = []
	if mid == null:
		segs.append([tee, cup])
	else:
		segs.append([tee, mid as Vector2])
		segs.append([mid as Vector2, cup])

	for s_idx in segs.size():
		var a: Vector2 = segs[s_idx][0]
		var b: Vector2 = segs[s_idx][1]
		var ab := b - a
		var L := ab.length()
		if L < 0.3:
			continue
		var ax := ab / L
		var az := Vector2(-ax.y, ax.x)
		var c := (a + b) * 0.5
		var sxf := _sub_xf_local(y_ref, c, y_top, ax, az)
		var hL := L * 0.5 + 0.18
		# Emerald synthetic putting turf surface + buried solid dark terrace under-base
		_quad_py_xf(st, sxf, -hL, hL, -hw, hw, 0.0, turf_col, F_MATTE, 0.0)
		# Classic red-brick border curbs on both sides (3-face lean rail carried down -0.85m into hillside)
		_curb_x_xf(st, sxf, -hL, hL, skirt, 0.13, -hw - 0.22, -hw, BRICK_RED, F_BRICK, seed_b)
		_curb_x_xf(st, sxf, -hL, hL, skirt, 0.13, hw, hw + 0.22, BRICK_RED, F_BRICK, seed_b + 0.02)
		# Tee end red-brick back rail & dark rubber tee-off mat on first segment
		if s_idx == 0:
			_curb_z_xf(st, sxf, -hL - 0.22, -hL, skirt, 0.13, -hw - 0.22, hw + 0.22, BRICK_RED, F_BRICK, seed_b)
			_quad_py_xf(st, sxf, -hL + 0.25, -hL + 0.85, -0.35, 0.35, 0.015, TEE_MAT, F_MATTE, 0.0)

		# Naturalistic classic McPherson Park obstacles on middle of first segment
		if s_idx == 0 and obs == 1:
			# Low-poly granite boulder obstacle flanking fairway
			_box_xf(st, sxf, -0.38, 0.42, -0.05, 0.46, 0.12, hw - 0.04, STONE_DARK, F_STONE, seed_b, false)
		elif s_idx == 0 and obs == 2:
			# Staggered cedar timber bumper rails
			_box_xf(st, sxf, -0.95, -0.25, 0.0, 0.18, -hw + 0.05, 0.12, TIMBER_CEDAR, F_MATTE, 0.0, false)
			_box_xf(st, sxf, 0.45, 1.15, 0.0, 0.18, -0.12, hw - 0.05, TIMBER_CEDAR, F_MATTE, 0.0, false)
		elif s_idx == 0 and obs == 3:
			# Charming miniature arched wooden footbridge obstacle spanning Hole 8
			_box_xf(st, sxf, -0.95, 0.95, 0.22, 0.32, -hw - 0.08, hw + 0.08, TIMBER_CEDAR, F_MATTE, 0.0, false)
			for bx: float in [-0.88, 0.88]:
				_box_xf(st, sxf, bx - 0.07, bx + 0.07, 0.0, 0.82, -hw - 0.08, -hw + 0.06, LOG_DARK, F_MATTE, 0.0, false)
				_box_xf(st, sxf, bx - 0.07, bx + 0.07, 0.0, 0.82, hw - 0.06, hw + 0.08, LOG_DARK, F_MATTE, 0.0, false)
			_box_xf(st, sxf, -0.96, 0.96, 0.72, 0.80, -hw - 0.08, -hw + 0.06, TIMBER_CEDAR, F_MATTE, 0.0, false)
			_box_xf(st, sxf, -0.96, 0.96, 0.72, 0.80, hw - 0.06, hw + 0.08, TIMBER_CEDAR, F_MATTE, 0.0, false)

	# Flared rounded cup apron + red-brick curved back rim + white cup + tall pin flag
	var last_a: Vector2 = segs[-1][0]
	var dir_c := (cup - last_a).normalized()
	var side_c := Vector2(-dir_c.y, dir_c.x)
	var cxf := _sub_xf_local(y_ref, cup, y_top, dir_c, side_c)
	var cr := hw + 0.45
	_quad_py_xf(st, cxf, -0.45, cr, -cr, cr, 0.005, turf_col, F_MATTE, 0.0)
	_curb_z_xf(st, cxf, cr, cr + 0.24, skirt, 0.14, -cr - 0.22, cr + 0.22, BRICK_RED, F_BRICK, seed_b)
	_curb_x_xf(st, cxf, -0.45, cr, skirt, 0.14, -cr - 0.22, -cr, BRICK_RED, F_BRICK, seed_b)
	_curb_x_xf(st, cxf, -0.45, cr, skirt, 0.14, cr, cr + 0.22, BRICK_RED, F_BRICK, seed_b)
	# White putting cup rim + slender crossed-quad steel pin stick + triangular golf pennant
	_quad_py_xf(st, cxf, 0.08, 0.34, -0.13, 0.13, 0.018, CUP_WHITE, F_METAL, 0.0)
	_quad_pz_xf(st, cxf, 0.195, 0.225, 0.02, 1.38, 0.0, ROOF_TRIM, F_METAL, 0.0)
	_quad_px_xf(st, cxf, 0.21, 0.02, 1.38, -0.015, 0.015, ROOF_TRIM, F_METAL, 0.0)
	_tri_xf(st, cxf, Vector3(0.21, 1.36, 0.0), Vector3(0.21, 1.06, 0.0), Vector3(0.66, 1.21, 0.02),
		Vector3(0.0, 0.0, 1.0), flag_col, F_MATTE, 0.0)


# ==============================================================================
# 3A. HISTORIC WEST MINI-GOLF PICNIC SHELTER (OSM #37)
# ==============================================================================
static func _build_west_picnic_shelter(w, st: SurfaceTool, y_ref: float) -> void:
	var wy := _max_y_rect(w, SHELTER_W_POS, SHELTER_W_X, SHELTER_W_Z, 4.8, 4.6) + 0.08
	var xf := _sub_xf_local(y_ref, SHELTER_W_POS, wy, SHELTER_W_X, SHELTER_W_Z)

	# Concrete/flagstone shelter floor slab + stacked-granite hillside retaining skirt (-2.4m)
	_box_xf(st, xf, -4.95, 4.95, -0.12, 0.02, -4.75, 4.75, FLAGSTONE, F_STONE, 0.22, false)
	_box_xf(st, xf, -4.90, 4.90, -2.40, -0.12, -4.70, 4.70, STONE_WPA, F_STONE, 0.24, false)
	# Entry stone steps on south/mini-golf edge
	_box_xf(st, xf, -1.60, 1.60, -0.80, -0.14, 4.75, 5.45, STONE_LIGHT, F_STONE, 0.26, false)

	# 4 heavy stacked-granite corner piers + limestone caps + stout dark timber posts & knee braces
	for sx: float in [-4.35, 4.35]:
		for sz: float in [-4.15, 4.15]:
			_box_xf(st, xf, sx - 0.38, sx + 0.38, 0.02, 1.32, sz - 0.38, sz + 0.38, STONE_WPA, F_STONE, 0.32, false)
			_box_xf(st, xf, sx - 0.44, sx + 0.44, 1.30, 1.44, sz - 0.44, sz + 0.44, STONE_LIGHT, F_STONE, 0.34, false)
			_box_xf(st, xf, sx - 0.14, sx + 0.14, 1.44, 3.16, sz - 0.14, sz + 0.14, LOG_DARK, F_MATTE, 0.0, false)
			var dx := -1.0 if sx > 0.0 else 1.0
			var dz := -1.0 if sz > 0.0 else 1.0
			_beam_xf(st, xf, Vector3(sx, 2.48, sz), Vector3(sx + dx * 0.72, 3.12, sz), 0.11, LOG_DARK, F_MATTE)
			_beam_xf(st, xf, Vector3(sx, 2.48, sz), Vector3(sx, 3.12, sz + dz * 0.72), 0.11, LOG_DARK, F_MATTE)

	# Perimeter timber header beams + interior cross tie beam + pyramidal hipped brown shingle roof
	_box_xf(st, xf, -4.55, 4.55, 3.04, 3.24, -4.28, -4.02, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -4.55, 4.55, 3.04, 3.24, 4.02, 4.28, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -4.48, -4.22, 3.04, 3.24, -4.28, 4.28, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, 4.22, 4.48, 3.04, 3.24, -4.28, 4.28, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -4.25, 4.25, 3.06, 3.22, -0.10, 0.10, LOG_WARM, F_MATTE, 0.0, true)
	_hipped_roof_xf(st, xf, -5.50, 5.50, -5.25, 5.25, 3.16, 5.10, 0.35, 0.0, ROOF_BROWN, TIMBER_SOFFIT)

	# Twin warm overhead pendant bulbs
	for lx: float in [-2.0, 2.0]:
		_box_xf(st, xf, lx - 0.12, lx + 0.12, 2.94, 3.08, -0.12, 0.12, LAMP_WARM, F_LAMP, 0.5)

	# 3 classic cedar picnic tables underneath
	_picnic_table_xf(st, xf, -2.0, -1.1)
	_picnic_table_xf(st, xf, 2.0, -1.1)
	_picnic_table_xf(st, xf, 0.0, 1.7)


# ==============================================================================
# 3B. HISTORIC 1930s MID-PARK HEARTH PICNIC SHELTER (OSM #33)
# ==============================================================================
static func _build_mid_hearth_shelter(w, st: SurfaceTool, y_ref: float) -> void:
	var my := _max_y_rect(w, SHELTER_M_POS, SHELTER_M_X, SHELTER_M_Z, 3.9, 3.3) + 0.08
	var xf := _sub_xf_local(y_ref, SHELTER_M_POS, my, SHELTER_M_X, SHELTER_M_Z)

	# Flagstone floor slab + granite retaining skirt
	_box_xf(st, xf, -3.95, 3.95, -0.10, 0.02, -3.35, 3.35, FLAGSTONE, F_STONE, 0.33, false)
	_box_xf(st, xf, -3.90, 3.90, -1.80, -0.10, -3.30, 3.30, STONE_WPA, F_STONE, 0.35, false)

	# 4 stacked-granite corner columns + timber posts & knee braces
	for sx: float in [-3.40, 3.40]:
		for sz: float in [-2.85, 2.85]:
			_box_xf(st, xf, sx - 0.34, sx + 0.34, 0.02, 1.25, sz - 0.34, sz + 0.34, STONE_WPA, F_STONE, 0.41, false)
			_box_xf(st, xf, sx - 0.40, sx + 0.40, 1.22, 1.36, sz - 0.40, sz + 0.40, STONE_LIGHT, F_STONE, 0.43, false)
			_box_xf(st, xf, sx - 0.13, sx + 0.13, 1.36, 3.06, sz - 0.13, sz + 0.13, LOG_DARK, F_MATTE, 0.0, false)
			var dx := -1.0 if sx > 0.0 else 1.0
			_beam_xf(st, xf, Vector3(sx, 2.42, sz), Vector3(sx + dx * 0.65, 3.02, sz), 0.10, LOG_DARK, F_MATTE)

	# Perimeter beams + hipped brown shingle roof
	_box_xf(st, xf, -3.55, 3.55, 2.94, 3.12, -2.98, -2.74, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -3.55, 3.55, 2.94, 3.12, 2.74, 2.98, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, -3.52, -3.28, 2.94, 3.12, -2.98, 2.98, LOG_DARK, F_MATTE, 0.0, true)
	_box_xf(st, xf, 3.28, 3.52, 2.94, 3.12, -2.98, 2.98, LOG_DARK, F_MATTE, 0.0, true)
	_hipped_roof_xf(st, xf, -4.45, 4.45, -3.85, 3.85, 3.05, 4.78, 0.85, 0.0, ROOF_BROWN, TIMBER_SOFFIT)

	# Iconic 1930s WPA Stacked-Granite Outdoor Fireplace Hearth & Tapered Chimney (north end)
	_box_xf(st, xf, -1.25, 1.25, -1.80, 2.15, -3.60, -2.62, STONE_WPA, F_STONE, 0.54, false)
	_box_xf(st, xf, -1.35, 1.35, 0.02, 0.24, -2.70, -2.18, STONE_LIGHT, F_STONE, 0.56, false) # Raised hearth stone
	_box_xf(st, xf, -1.32, 1.32, 1.56, 1.74, -2.70, -2.42, STONE_LIGHT, F_STONE, 0.58, false) # Stone mantel shelf
	_quad_pz_xf(st, xf, -0.68, 0.68, 0.24, 1.38, -2.60, BRICK_DARK, F_BRICK, 0.22)           # Recessed brick firebox
	_box_xf(st, xf, -0.82, 0.82, 2.15, 3.70, -3.52, -2.72, STONE_WPA, F_STONE, 0.59, false)  # Stepped shoulder
	_box_xf(st, xf, -0.56, 0.56, 3.70, 5.45, -3.44, -2.82, STONE_WPA, F_STONE, 0.61, false)  # Chimney flue stack
	_box_xf(st, xf, -0.66, 0.66, 5.42, 5.58, -3.54, -2.72, STONE_LIGHT, F_STONE, 0.63)       # Chimney cap
	_box_xf(st, xf, -0.14, 0.14, 2.86, 2.98, 0.0, 0.26, LAMP_WARM, F_LAMP, 0.6)

	# 2 cedar picnic tables facing the stone hearth
	_picnic_table_xf(st, xf, 0.0, -0.65)
	_picnic_table_xf(st, xf, 0.0, 1.35)


# ==============================================================================
# 4. HISTORIC LOG CABIN ("THE CRAFT CABIN", OSM #35)
# ==============================================================================
static func _build_historic_log_cabin(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var cy := _max_y_rect(w, CABIN_POS, CABIN_X, CABIN_Z, 5.4, 5.6) + 0.10
	var xf := _sub_xf_local(y_ref, CABIN_POS, cy, CABIN_X, CABIN_Z)

	# Rugged stacked-granite hillside foundation skirt (-2.8m)
	_box_xf(st, xf, -4.95, 4.95, -2.80, 0.12, -4.15, 5.65, STONE_WPA, F_STONE, 0.44, false)

	# Main cabin enclosure (x = -4.8..+4.8, z = -4.0..+3.2, y = 0.10..3.15)
	_box_xf(st, xf, -4.80, 4.80, 0.10, 3.15, -4.00, 3.20, LOG_WARM, F_MATTE, 0.0, false)
	# Crisp horizontal notched-log tiers with projecting saddle-notched corner overlaps
	for tier in 3:
		var ly := 0.62 + float(tier) * 0.92
		_box_xf(st, xf, -5.06, 5.06, ly, ly + 0.28, -4.08, -3.86, LOG_DARK, F_MATTE, 0.0)
		_box_xf(st, xf, -5.06, 5.06, ly, ly + 0.28, 3.06, 3.28, LOG_DARK, F_MATTE, 0.0)
		_box_xf(st, xf, -4.92, -4.70, ly + 0.24, ly + 0.50, -4.24, 3.44, LOG_DARK, F_MATTE, 0.0)
		_box_xf(st, xf, 4.70, 4.92, ly + 0.24, ly + 0.50, -4.24, 3.44, LOG_DARK, F_MATTE, 0.0)

	# Steep rustic cedar-shingle gable roof (ridge along X at z = -0.4, y = 5.35)
	_gable_roof_x(st, xf, -5.35, 5.35, -4.45, 3.55, 3.10, 5.35, ROOF_BROWN, TIMBER_SOFFIT)
	# Gable end vertical timber walls closing the attic
	_gable_tri_x_xf(st, xf, -4.80, -4.00, -0.40, 3.20, 3.12, 5.30, -1.0, LOG_WARM)
	_gable_tri_x_xf(st, xf, 4.80, -4.00, -0.40, 3.20, 3.12, 5.30, 1.0, LOG_WARM)

	# Covered front timber porch facing SW toward parking lot footpath (+Z, z = 3.2..5.7)
	_box_xf(st, xf, -4.95, 4.95, 0.04, 0.16, 3.20, 5.75, TIMBER_CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, xf, -1.35, 1.35, -0.65, -0.04, 5.72, 6.45, STONE_LIGHT, F_STONE, 0.46, false) # Front steps
	for px: float in [-4.55, -1.55, 1.55, 4.55]:
		_box_xf(st, xf, px - 0.11, px + 0.11, 0.16, 2.75, 5.42, 5.64, LOG_DARK, F_MATTE, 0.0, false)
	# Porch railing (open center entry x = -1.55..+1.55)
	_box_xf(st, xf, -4.55, -1.55, 0.92, 1.02, 5.48, 5.58, TIMBER_CEDAR, F_MATTE, 0.0)
	_box_xf(st, xf, 1.55, 4.55, 0.92, 1.02, 5.48, 5.58, TIMBER_CEDAR, F_MATTE, 0.0)
	# Sloped shed porch roof connecting seamlessly into main front eave
	_sloped_shed_z_xf(st, xf, -5.25, 5.25, 3.15, 5.95, 3.22, 2.68, ROOF_BROWN, TIMBER_SOFFIT)

	# Tall exterior stacked-granite cabin fireplace chimney on SE gable end (+X)
	_box_xf(st, xf, 4.78, 6.08, -2.80, 2.60, -1.25, 1.05, STONE_WPA, F_STONE, 0.65, false)
	_box_xf(st, xf, 4.78, 5.78, 2.60, 4.25, -0.92, 0.72, STONE_WPA, F_STONE, 0.67, false)
	_box_xf(st, xf, 4.78, 5.55, 4.25, 6.05, -0.68, 0.48, STONE_WPA, F_STONE, 0.69, false)
	_box_xf(st, xf, 4.72, 5.64, 6.02, 6.20, -0.76, 0.56, STONE_LIGHT, F_STONE, 0.70)

	# Cabin plank front door + multi-pane cabin windows + porch lantern
	_box_xf(st, xf, -0.62, 0.62, 0.16, 2.28, 3.18, 3.30, LOG_DARK, F_MATTE, 0.0)
	_quad_pz_xf(st, xf, -0.45, 0.45, 1.18, 2.12, 3.31, SHOP_GLOW, F_SHOP, 0.42)
	for wx: float in [-3.10, 3.10]:
		_quad_pz_xf(st, xf, wx - 0.75, wx + 0.75, 1.02, 2.22, 3.29, GLASS_WARM, F_WIN, 0.35)
		_quad_nz_xf(st, xf, wx - 0.75, wx + 0.75, 1.02, 2.22, -4.09, GLASS_WARM, F_WIN, 0.51)
	_quad_nx_xf(st, xf, -4.93, 1.02, 2.22, -1.25, 0.45, GLASS_WARM, F_WIN, 0.62)
	_box_xf(st, xf, 0.85, 1.05, 2.02, 2.24, 3.25, 3.44, LAMP_WARM, F_LAMP, 0.5)

	# Rustic timber fascia board along porch header + sign cleanly below shed eave
	_box_xf(st, xf, -2.10, 2.10, 2.40, 2.74, 5.60, 5.76, LOG_DARK, F_MATTE, 0.0, true)
	var fz := CABIN_Z
	_label(root, "HISTORIC LOG CABIN", xf * Vector3(0.0, 2.57, 5.80), atan2(fz.x, fz.y), 3.6,
		CREAM_TRIM, FONTS.heading(), SIGN_NEAR, 3, LOG_DARK)


# ==============================================================================
# 5. SE PARKING RESTROOM CABANA (OSM #34)
# ==============================================================================
static func _build_restroom_cabana(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var ry := _max_y_rect(w, RESTROOM_POS, RESTROOM_X, RESTROOM_Z, 4.4, 2.7) + 0.08
	var xf := _sub_xf_local(y_ref, RESTROOM_POS, ry, RESTROOM_X, RESTROOM_Z)

	# WPA stone wainscot base (-1.6..1.35) + warm wood upper walls (1.35..2.95)
	_box_xf(st, xf, -4.55, 4.55, -1.60, 1.35, -2.65, 2.65, STONE_WPA, F_STONE, 0.72, false)
	_box_xf(st, xf, -4.50, 4.50, 1.35, 2.95, -2.60, 2.60, SIDING_WARM, F_MATTE, 0.0, false)
	_gable_roof_x(st, xf, -5.05, 5.05, -3.25, 3.15, 2.92, 4.28, ROOF_SLATE, TIMBER_SOFFIT)
	_gable_tri_x_xf(st, xf, -4.50, -2.60, 0.0, 2.60, 2.94, 4.22, -1.0, SIDING_WARM)
	_gable_tri_x_xf(st, xf, 4.50, -2.60, 0.0, 2.60, 2.94, 4.22, 1.0, SIDING_WARM)
	# Twin recessed restroom doors facing parking lot (-Z) + warm porch bulbs
	for dx: float in [-2.05, 2.05]:
		_box_xf(st, xf, dx - 0.55, dx + 0.55, 0.0, 2.18, -2.72, -2.60, LOG_DARK, F_MATTE, 0.0)
		_box_xf(st, xf, dx - 0.10, dx + 0.10, 2.38, 2.54, -2.82, -2.66, LAMP_WARM, F_LAMP, 0.4)
	var nf := -RESTROOM_Z
	_label(root, "RESTROOMS", xf * Vector3(0.0, 2.62, -2.68), atan2(nf.x, nf.y), 2.1,
		CREAM_TRIM, FONTS.caps(), SIGN_NEAR, 3, ROOF_TRIM)


# ==============================================================================
# 6. E PARK AVE ENTRANCE MONUMENT, 1965 HISTORICAL MARKER & 1912 BANDSTAND
# ==============================================================================
static func _build_entrance_monument_and_bandstand(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	# --- A. Stone-and-Bronze "MCPHERSON PARK • EST. 1884" Entrance Monument ---
	var mon_y := _gy(w, MONUMENT_POS)
	var mxf := _sub_xf_local(y_ref, MONUMENT_POS, mon_y, MONUMENT_X, MONUMENT_Z)

	# Stepped granite masonry plinth anchored -1.2m into ground
	_box_xf(st, mxf, -3.35, 3.35, -1.20, 0.24, -0.62, 0.62, STONE_DARK, F_STONE, 0.15, false)
	# Central stacked-granite monument wall + pale limestone capstone
	_box_xf(st, mxf, -2.25, 2.25, 0.24, 1.98, -0.44, 0.44, STONE_WPA, F_STONE, 0.19, false)
	_box_xf(st, mxf, -2.35, 2.35, 1.96, 2.14, -0.52, 0.52, STONE_LIGHT, F_STONE, 0.22)
	# Flanking heavy granite gate piers + beveled limestone caps + bronze heritage lanterns
	for sx: float in [-2.68, 2.68]:
		_box_xf(st, mxf, sx - 0.48, sx + 0.48, 0.24, 2.34, -0.50, 0.50, STONE_WPA, F_STONE, 0.27, false)
		_box_xf(st, mxf, sx - 0.55, sx + 0.55, 2.32, 2.48, -0.56, 0.56, STONE_LIGHT, F_STONE, 0.29)
		_box_xf(st, mxf, sx - 0.18, sx + 0.18, 2.48, 2.86, -0.18, 0.18, LAMP_WARM, F_LAMP, 0.4)
		_box_xf(st, mxf, sx - 0.24, sx + 0.24, 2.84, 2.94, -0.24, 0.24, BRONZE_DARK, F_METAL, 0.0)
	# Low flanking granite wing curbs
	_box_xf(st, mxf, -4.25, -3.15, -0.80, 0.72, -0.34, 0.34, STONE_WPA, F_STONE, 0.31, false)
	_box_xf(st, mxf, 3.15, 4.25, -0.80, 0.72, -0.34, 0.34, STONE_WPA, F_STONE, 0.33, false)
	# Inset dark aged-bronze architectural plaque & gold border (both street & park faces)
	_box_xf(st, mxf, -1.96, 1.96, 0.54, 1.78, -0.49, 0.49, BRONZE_GOLD, F_METAL, 0.0)
	_box_xf(st, mxf, -1.88, 1.88, 0.61, 1.71, -0.51, 0.51, BRONZE_DARK, F_METAL, 0.0)

	# Street-facing (-Z -> NNW toward East Park Ave & Rowley St) civic signage
	var st_dir := -MONUMENT_Z
	var st_yaw := atan2(st_dir.x, st_dir.y)
	_label(root, "MCPHERSON PARK", mxf * Vector3(0.0, 1.38, -0.54), st_yaw, 3.35,
		Color("f5e6c4"), FONTS.heading(), SIGN_FAR, 4, Color("1a140e"))
	_label(root, "EST. 1884  •  GREENVILLE'S OLDEST PARK", mxf * Vector3(0.0, 1.00, -0.54), st_yaw, 3.10,
		BRONZE_GOLD, FONTS.caps(), SIGN_NEAR, 2, Color("1a140e"))
	_label(root, "120 EAST PARK AVENUE", mxf * Vector3(0.0, 0.76, -0.54), st_yaw, 1.90,
		CREAM_TRIM, FONTS.bold(), SIGN_NEAR, 2, Color("1a140e"))
	# Park-facing (+Z) reverse header
	var pk_yaw := atan2(MONUMENT_Z.x, MONUMENT_Z.y)
	_label(root, "MCPHERSON PARK", mxf * Vector3(0.0, 1.24, 0.54), pk_yaw, 3.10,
		Color("f5e6c4"), FONTS.heading(), SIGN_NEAR, 3, Color("1a140e"))

	# --- B. 1965 SC Historical Marker beside the Entrance Monument ---
	var mk_y := _gy(w, MARKER_POS)
	var mkxf := _sub_xf_local(y_ref, MARKER_POS, mk_y, MONUMENT_X, MONUMENT_Z)
	_box_xf(st, mkxf, -0.07, 0.07, -0.60, 1.65, -0.07, 0.07, BRONZE_DARK, F_METAL, 0.0, false)
	_box_xf(st, mkxf, -0.54, 0.54, 1.55, 2.34, -0.06, 0.06, STONE_LIGHT, F_METAL, 0.0)
	_box_xf(st, mkxf, -0.49, 0.49, 1.60, 2.29, -0.08, 0.08, BRONZE_DARK, F_METAL, 0.0)
	_label(root, "CITY PARK\nMCPHERSON PARK\nFOUNDED 1884", mkxf * Vector3(0.0, 1.95, -0.10), st_yaw, 0.86,
		CREAM_TRIM, FONTS.bold(), SIGN_NEAR, 0, Color.BLACK)

	# --- C. Restored 1912 Historic Octagonal Bandstand Gazebo on West Stone Plaza ---
	var by := _max_y_rect(w, BANDSTAND_POS, Vector2.RIGHT, Vector2.DOWN, 4.0, 4.0) + 0.08
	var bxf := _sub_xf_local(y_ref, BANDSTAND_POS, by, Vector2.RIGHT, Vector2.DOWN)
	# Raised octagonal granite-skirted stone bandstand terrace
	_cylinder_xf(st, bxf, Vector2.ZERO, 4.35, -1.80, 0.28, 8, STONE_WPA, F_STONE, 0.48)
	_oct_cap_py_xf(st, bxf, Vector2.ZERO, 4.42, 0.285, FLAGSTONE, F_STONE)
	# South steps descending toward the park paths
	_box_xf(st, bxf, -1.35, 1.35, -0.55, 0.14, 4.10, 4.85, STONE_LIGHT, F_STONE, 0.50, false)
	# 8 crisp Victorian cream-painted columns + railing on 7 sides (open south entry)
	var br := 3.15
	for i in 8:
		var a := float(i) * TAU / 8.0 + PI / 8.0
		var p := Vector2(cos(a) * br, sin(a) * br)
		_box_xf(st, bxf, p.x - 0.11, p.x + 0.11, 0.28, 3.28, p.y - 0.11, p.y + 0.11, CREAM_TRIM, F_MATTE, 0.0, false)
		# Balustrade rails on every side except south entry (i == 1 -> angle ~67.5..112.5 deg)
		if i != 1:
			var a2 := float(i + 1) * TAU / 8.0 + PI / 8.0
			var p2 := Vector2(cos(a2) * br, sin(a2) * br)
			var rn := Vector3(cos((a + a2) * 0.5), 0.0, sin((a + a2) * 0.5))
			_emit_quad_xf(st, bxf, Vector3(p2.x, 1.20, p2.y), Vector3(p.x, 1.20, p.y),
				Vector3(p.x, 1.08, p.y), Vector3(p2.x, 1.08, p2.y), rn, CREAM_TRIM, F_MATTE, 0.0)
			_emit_quad_xf(st, bxf, Vector3(p2.x, 0.58, p2.y), Vector3(p.x, 0.58, p.y),
				Vector3(p.x, 0.48, p.y), Vector3(p2.x, 0.48, p2.y), rn, CREAM_TRIM, F_MATTE, 0.0)
	# Octagonal dark-slate Victorian roof + ceiling lamp + bronze spire finial
	_cone_cap_xf(st, bxf, Vector2.ZERO, 4.15, 3.24, 5.25, 8, ROOF_SLATE, F_MATTE)
	_box_xf(st, bxf, -0.06, 0.06, 5.20, 5.88, -0.06, 0.06, BRONZE_GOLD, F_METAL, 0.0)
	_box_xf(st, bxf, -0.14, 0.14, 3.04, 3.22, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.5)


# ==============================================================================
# 7. REGULATION LIGHTED BLUE-AND-GREEN TENNIS COURTS
# ==============================================================================
static func _build_tennis_courts(w, st: SurfaceTool, y_ref: float) -> void:
	var ty := _max_y_rect(w, TENNIS_POS, TENNIS_X, TENNIS_Z, 16.0, 14.5) + 0.06
	var xf := _sub_xf_local(y_ref, TENNIS_POS, ty, TENNIS_X, TENNIS_Z)

	# Concrete terraced retaining pad (-2.4m skirt so hillside slope matches real retaining wall)
	_box_xf(st, xf, -16.4, 16.4, -2.40, 0.0, -14.8, 14.8, STONE_WPA, F_STONE, 0.19, false)
	# Forest-green acrylic outer court surround
	_quad_py_xf(st, xf, -16.2, 16.2, -14.6, 14.6, 0.015, COURT_GREEN, F_MATTE, 0.0)

	# Two regulation US Open blue inner playing courts (23.77 m x 10.97 m each) + crisp white lines & nets
	for cz: float in [-6.8, 6.8]:
		_quad_py_xf(st, xf, -11.88, 11.88, cz - 5.48, cz + 5.48, 0.03, COURT_BLUE, F_MATTE, 0.0)
		# Crisp white baselines, sidelines & center service line
		_quad_py_xf(st, xf, -11.88, 11.88, cz - 5.52, cz - 5.38, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, -11.88, 11.88, cz + 5.38, cz + 5.52, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, -11.92, -11.78, cz - 5.48, cz + 5.48, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, 11.78, 11.92, cz - 5.48, cz + 5.48, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, -6.40, 6.40, cz - 0.06, cz + 0.06, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, -6.46, -6.34, cz - 4.12, cz + 4.12, 0.042, CUP_WHITE, F_MATTE, 0.0)
		_quad_py_xf(st, xf, 6.34, 6.46, cz - 4.12, cz + 4.12, 0.042, CUP_WHITE, F_MATTE, 0.0)
		# Tennis net posts, dark net body, and white top net band
		_box_xf(st, xf, -0.06, 0.06, 0.02, 1.08, cz - 5.75, cz - 5.63, FENCE_DARK, F_METAL, 0.0, false)
		_box_xf(st, xf, -0.06, 0.06, 0.02, 1.08, cz + 5.63, cz + 5.75, FENCE_DARK, F_METAL, 0.0, false)
		_quad_px_xf(st, xf, 0.0, 0.14, 0.94, cz - 5.65, cz + 5.65, FENCE_DARK, F_MATTE, 0.0)
		_box_xf(st, xf, -0.03, 0.03, 0.94, 1.04, cz - 5.65, cz + 5.65, CUP_WHITE, F_MATTE, 0.0)

	# Perimeter dark-green fence top rails, corner/mid posts, and 4 tall court floodlight poles
	_box_xf(st, xf, -16.2, 16.2, 2.98, 3.08, -14.65, -14.55, FENCE_DARK, F_METAL, 0.0)
	_box_xf(st, xf, -16.2, 16.2, 2.98, 3.08, 14.55, 14.65, FENCE_DARK, F_METAL, 0.0)
	_box_xf(st, xf, -16.25, -16.15, 2.98, 3.08, -14.6, 14.6, FENCE_DARK, F_METAL, 0.0)
	_box_xf(st, xf, 16.15, 16.25, 2.98, 3.08, -14.6, 14.6, FENCE_DARK, F_METAL, 0.0)
	for px: float in [-16.2, 0.0, 16.2]:
		for pz: float in [-14.6, 14.6]:
			_box_xf(st, xf, px - 0.07, px + 0.07, 0.0, 3.08, pz - 0.07, pz + 0.07, FENCE_DARK, F_METAL, 0.0, false)
	for lx: float in [-9.0, 9.0]:
		for lz: float in [-14.6, 14.6]:
			_box_xf(st, xf, lx - 0.09, lx + 0.09, 0.0, 6.80, lz - 0.09, lz + 0.09, FENCE_DARK, F_METAL, 0.0, false)
			_box_xf(st, xf, lx - 0.55, lx + 0.55, 6.68, 6.86, lz - 0.22, lz + 0.22, LAMP_WARM, F_LAMP, 0.6)


# ==============================================================================
# SHARED ARCHITECTURAL & GEOMETRY PRIMITIVES
# ==============================================================================
static func _picnic_table_xf(st: SurfaceTool, xf: Transform3D, cx: float, cz: float) -> void:
	_box_xf(st, xf, cx - 1.12, cx + 1.12, 0.72, 0.79, cz - 0.42, cz + 0.42, TIMBER_CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, xf, cx - 1.12, cx + 1.12, 0.42, 0.48, cz - 0.86, cz - 0.58, LOG_WARM, F_MATTE, 0.0, false)
	_box_xf(st, xf, cx - 1.12, cx + 1.12, 0.42, 0.48, cz + 0.58, cz + 0.86, LOG_WARM, F_MATTE, 0.0, false)
	for lx: float in [cx - 0.82, cx + 0.82]:
		_box_xf(st, xf, lx - 0.05, lx + 0.05, 0.02, 0.72, cz - 0.74, cz + 0.74, LOG_DARK, F_MATTE, 0.0, false)


## Hipped 4-slope roof (ridge half-length rx along X, rz along Z; set both 0 for pyramid).
static func _hipped_roof_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y_eave: float, y_ridge: float, rx: float, rz: float, roof_col: Color, soffit_col: Color) -> void:
	var mx := (x0 + x1) * 0.5
	var mz := (z0 + z1) * 0.5
	var a := Vector3(x0, y_eave, z0)
	var b := Vector3(x1, y_eave, z0)
	var c := Vector3(x1, y_eave, z1)
	var d := Vector3(x0, y_eave, z1)
	var r0 := Vector3(mx - rx, y_ridge, mz - rz)
	var r1 := Vector3(mx + rx, y_ridge, mz - rz)
	var r2 := Vector3(mx + rx, y_ridge, mz + rz)
	var r3 := Vector3(mx - rx, y_ridge, mz + rz)
	# North slope (-Z)
	_emit_quad_xf(st, xf, r1, r0, a, b, (r0 - a).cross(b - a).normalized(), roof_col, F_MATTE, 0.0)
	# South slope (+Z)
	_emit_quad_xf(st, xf, r3, r2, c, d, (r2 - c).cross(d - c).normalized(), roof_col, F_MATTE, 0.0)
	# East hip (+X)
	_emit_quad_xf(st, xf, r2, r1, b, c, (r1 - b).cross(c - b).normalized(), roof_col, F_MATTE, 0.0)
	# West hip (-X)
	_emit_quad_xf(st, xf, r0, r3, d, a, (r3 - d).cross(a - d).normalized(), roof_col, F_MATTE, 0.0)
	# Flat top ridge deck if non-zero width
	if rx > 0.05 and rz > 0.05:
		_emit_quad_xf(st, xf, r0, r1, r2, r3, Vector3.UP, roof_col, F_MATTE, 0.0)
	# Warm soffit underside
	_quad_ny_xf(st, xf, x0, x1, z0, z1, y_eave - 0.04, soffit_col, F_MATTE, 0.0)


## Gable roof with ridge running along local X.
static func _gable_roof_x(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y_eave: float, y_ridge: float, roof_col: Color, soffit_col: Color) -> void:
	var mz := (z0 + z1) * 0.5
	var t := 0.14
	var n_back := Vector3(0.0, mz - z0, -(y_ridge - y_eave)).normalized()
	var n_front := Vector3(0.0, z1 - mz, y_ridge - y_eave).normalized()
	# -Z slope
	_emit_quad_xf(st, xf, Vector3(x1, y_ridge, mz), Vector3(x0, y_ridge, mz),
		Vector3(x0, y_eave, z0), Vector3(x1, y_eave, z0), n_back, roof_col, F_MATTE, 0.0)
	# +Z slope
	_emit_quad_xf(st, xf, Vector3(x0, y_ridge, mz), Vector3(x1, y_ridge, mz),
		Vector3(x1, y_eave, z1), Vector3(x0, y_eave, z1), n_front, roof_col, F_MATTE, 0.0)
	# Underside soffit
	_quad_ny_xf(st, xf, x0, x1, z0, z1, y_eave - t, soffit_col, F_MATTE, 0.0)
	# Crisp dark ridge cap
	_box_xf(st, xf, x0, x1, y_ridge - 0.06, y_ridge + 0.08, mz - 0.12, mz + 0.12, ROOF_TRIM, F_MATTE, 0.0)


## Cross-gable roof with ridge running along local Z (for Sears front portico).
static func _gable_roof_z(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y_eave: float, y_ridge: float, roof_col: Color, soffit_col: Color, gable_col: Color) -> void:
	var mx := (x0 + x1) * 0.5
	var n_l := Vector3(-(y_ridge - y_eave), mx - x0, 0.0).normalized()
	var n_r := Vector3(y_ridge - y_eave, x1 - mx, 0.0).normalized()
	_emit_quad_xf(st, xf, Vector3(mx, y_ridge, z0), Vector3(mx, y_ridge, z1),
		Vector3(x0, y_eave, z1), Vector3(x0, y_eave, z0), n_l, roof_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, Vector3(mx, y_ridge, z1), Vector3(mx, y_ridge, z0),
		Vector3(x1, y_eave, z0), Vector3(x1, y_eave, z1), n_r, roof_col, F_MATTE, 0.0)
	_tri_xf(st, xf, Vector3(x1 - 0.25, y_eave, z0 + 0.25), Vector3(x0 + 0.25, y_eave, z0 + 0.25),
		Vector3(mx, y_ridge - 0.08, z0 + 0.25), Vector3.FORWARD, gable_col, F_STONE, 0.28)
	_quad_ny_xf(st, xf, x0, x1, z0, z1, y_eave - 0.08, soffit_col, F_MATTE, 0.0)


static func _gable_tri_x_xf(st: SurfaceTool, xf: Transform3D, x: float, z0: float, zm: float, z1: float,
		y_base: float, y_tip: float, sign_x: float, col: Color) -> void:
	var n := Vector3(sign_x, 0.0, 0.0)
	if sign_x > 0.0:
		_tri_xf(st, xf, Vector3(x, y_base, z1), Vector3(x, y_base, z0), Vector3(x, y_tip, zm), n, col, F_MATTE, 0.0)
	else:
		_tri_xf(st, xf, Vector3(x, y_base, z0), Vector3(x, y_base, z1), Vector3(x, y_tip, zm), n, col, F_MATTE, 0.0)


static func _sloped_shed_z_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float,
		y0: float, y1: float, top_col: Color, bot_col: Color) -> void:
	var n := Vector3(0.0, z1 - z0, y0 - y1).normalized()
	_emit_quad_xf(st, xf, Vector3(x0, y0, z0), Vector3(x1, y0, z0),
		Vector3(x1, y1, z1), Vector3(x0, y1, z1), n, top_col, F_MATTE, 0.0)
	_emit_quad_xf(st, xf, Vector3(x1, y0 - 0.12, z0), Vector3(x0, y0 - 0.12, z0),
		Vector3(x0, y1 - 0.12, z1), Vector3(x1, y1 - 0.12, z1), -n, bot_col, F_MATTE, 0.0)


static func _cylinder_xf(st: SurfaceTool, xf: Transform3D, c: Vector2, r: float, y0: float, y1: float,
		segs: int, col: Color, fin: float, seed: float) -> void:
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var p0 := c + Vector2(cos(a0) * r, sin(a0) * r)
		var p1 := c + Vector2(cos(a1) * r, sin(a1) * r)
		var am := (a0 + a1) * 0.5
		var n := Vector3(cos(am), 0.0, sin(am))
		_emit_quad_xf(st, xf, Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y),
			Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), n, col, fin, seed)


static func _cone_cap_xf(st: SurfaceTool, xf: Transform3D, c: Vector2, r: float, y_base: float, y_tip: float,
		segs: int, col: Color, fin: float) -> void:
	var apex := Vector3(c.x, y_tip, c.y)
	for i in segs:
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var v0 := Vector3(c.x + cos(a0) * r, y_base, c.y + sin(a0) * r)
		var v1 := Vector3(c.x + cos(a1) * r, y_base, c.y + sin(a1) * r)
		var n := (v0 - apex).cross(v1 - apex).normalized()
		_tri_xf(st, xf, apex, v0, v1, n, col, fin, 0.0)


static func _oct_cap_py_xf(st: SurfaceTool, xf: Transform3D, c: Vector2, r: float, y: float, col: Color, fin: float) -> void:
	var center := Vector3(c.x, y, c.y)
	for i in 8:
		var a0 := float(i) * TAU / 8.0
		var a1 := float(i + 1) * TAU / 8.0
		var v0 := Vector3(c.x + cos(a0) * r, y, c.y + sin(a0) * r)
		var v1 := Vector3(c.x + cos(a1) * r, y, c.y + sin(a1) * r)
		_tri_xf(st, xf, center, v0, v1, Vector3.UP, col, fin, 0.0)


static func _beam_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return
	var dir := d / L
	var side := Vector3.UP.cross(dir)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT.cross(dir)
	side = side.normalized() * (thick * 0.5)
	var up := dir.cross(side).normalized() * (thick * 0.5)
	_emit_quad_xf(st, xf, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_emit_quad_xf(st, xf, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _curb_x_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	# Lean 3-face curb along local X (front, back, top = 6 tris; flush ends join neighbor curbs)
	_quad_pz_xf(st, xf, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz_xf(st, xf, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_py_xf(st, xf, x0, x1, z0, z1, y1, col, fin, seed)


static func _curb_z_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	# Lean 3-face curb along local Z (left, right, top = 6 tris)
	_quad_px_xf(st, xf, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx_xf(st, xf, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py_xf(st, xf, x0, x1, z0, z1, y1, col, fin, seed)


static func _box_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float,
		z0: float, z1: float, col: Color, fin: float, seed: float, bottom := false) -> void:
	_quad_pz_xf(st, xf, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz_xf(st, xf, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_px_xf(st, xf, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx_xf(st, xf, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py_xf(st, xf, x0, x1, z0, z1, y1, col, fin, seed)
	if bottom:
		_quad_ny_xf(st, xf, x0, x1, z0, z1, y0, col, fin, seed)


static func _quad_pz_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, fin, seed)


static func _quad_nz_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, fin, seed)


static func _quad_px_xf(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3.RIGHT, col, fin, seed)


static func _quad_nx_xf(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, fin, seed)


static func _quad_py_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


static func _quad_ny_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad_xf(st, xf, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.DOWN, col, fin, seed)


static func _emit_quad_xf(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, seed)
	var vtl := xf * tl
	var vtr := xf * tr
	var vbr := xf * br
	var vbl := xf * bl
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(vtl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(vtr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vbr)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(vtl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vbr)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(vbl)


static func _tri_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(xf * b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(xf * c)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float,
		col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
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
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = far
	parent.add_child(l)
	return l
