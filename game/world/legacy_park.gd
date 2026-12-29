extends RefCounted
## Legacy Park (336 Rocky Slope Rd / Legacy Park Rd, Verdae, Greenville, SC).
## 20-acre Central Park-inspired neighborhood centerpiece beside the Verdae
## Green Line corridor, anchored around the kidney-shaped duck pond (water[160]),
## northeast terraced splash ponds (water[295..296]), and rolling central meadow.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (legacy_park_2026.jpg):
##     https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9165489.80494814%2C4140451.2916273563%2C-9165051.240509033%2C4140889.856066465&bboxSR=3857&imageSR=3857&size=960%2C960&format=jpg&f=image
## - world.json water[160] (duck pond), water[295..296] (NE garden splash ponds),
##   trail[69] (west park loop entry), Legacy Park Road & Rocky Slope Road
## - City of Greenville Parks & Recreation / Hollingsworth Park Verdae documentation
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D park signage and solid BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(6227.0, 1808.0)

const ARCH_RANGE := 850.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 165.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_WATER := 15.0
const F_SPRAY := 16.0

# Real-world GPS coordinates (EPSG:3857 Pictometry 2026 -> data/geo/frame.json TM)
const POND_PT0 := Vector2(6134.4, 1804.3)        # water[160][0] lake_levels key
const SPLASH_LO_PT0 := Vector2(6339.4, 1715.2)   # water[295][0]
const SPLASH_HI_PT0 := Vector2(6356.0, 1722.2)   # water[296][0]

const FOUNTAIN_N := Vector2(6142.15, 1817.82)    # North duck-pond fountain peak
const FOUNTAIN_S := Vector2(6169.59, 1863.77)    # South duck-pond fountain peak
const OVERLOOK_POS := Vector2(6182.5, 1846.5)    # East pond waist overlook deck
const OVERLOOK_ALONG := Vector2(0.85717, 0.51504)
const OVERLOOK_OUT := Vector2(-0.51504, 0.85717) # Points SSW across pond toward fountains
const NW_BRIDGE_POS := Vector2(6131.5, 1793.5)   # NW drainage swale boardwalk (11m N of trail[69])
const NW_BRIDGE_ALONG := Vector2(0.70711, -0.70711)
const NW_BRIDGE_OUT := Vector2(0.70711, 0.70711)

const GAZEBO_POS := Vector2(6379.5, 1744.5)      # NE octagonal picnic pavilion / cabana
const VBALL_POS := Vector2(6365.5, 1812.0)       # Regulation east-side sand volleyball court
const VBALL_ALONG := Vector2(0.92002, -0.39188)  # Parallel to net & Legacy Park Road
const VBALL_OUT := Vector2(0.39188, 0.92002)     # Court length axis toward Legacy Park Road
const VBALL_SHADE_POS := Vector2(6357.2, 1828.2) # SW court-side square shade canopy

const PLAY_NORTH_POS := Vector2(6361.0, 1677.0)  # NE big-kids circular playground pad
const PLAY_EAST_POS := Vector2(6382.5, 1711.5)   # East fenced toddler/peewee playground pad
const SPLASH_BRIDGE_POS := Vector2(6350.0, 1723.5)
const SPLASH_ALONG := Vector2(0.97996, 0.19920)
const SPLASH_OUT := Vector2(-0.19920, 0.97996)

const MONUMENT_SE_POS := Vector2(6384.2, 1820.0) # Main Legacy Park Rd / parking corner monument
const MONUMENT_SE_ALONG := Vector2(0.90517, -0.42505)
const MONUMENT_SE_OUT := Vector2(0.42505, 0.90517)
const MONUMENT_NE_POS := Vector2(6362.5, 1653.5) # Secondary Rocky Slope Rd / Algonquin Trl sign
const MONUMENT_NE_ALONG := Vector2(-0.92496, -0.38007)
const MONUMENT_NE_OUT := Vector2(0.38007, -0.92496)
const SOUTH_PIER_W := Vector2(6310.8, 1853.2)    # Flanking central Legacy Park Rd promenade
const SOUTH_PIER_E := Vector2(6317.2, 1850.2)

# Authentic Legacy Park / Hollingsworth Verdae palette (sRGB; shader squares to linear)
const STONE_WARM := Color("b4aba0")
const STONE_LIGHT := Color("d6cfc2")
const STONE_DARK := Color("7d766d")
const BRICK_RED := Color("9e4938")
const BRICK_DEEP := Color("843c2e")
const LIMESTONE := Color("e2dacb")
const TABLET_CREAM := Color("efe8da")
const CEDAR := Color("b57b47")
const CEDAR_DARK := Color("84532c")
const CEDAR_SOFFIT := Color("cca06e")
const SHINGLE_SLATE := Color("494e54")
const SHINGLE_RIB := Color("34393e")
const METAL_DARK := Color("2b3036")
const METAL_MID := Color("505860")
const BRONZE := Color("6e5638")
const LAMP_WARM := Color("ffe19c")

const WATER_RIPPLE := Color("589296")
const WATER_FOAM := Color("e8f5f7")
const SPRAY_WHITE := Color("f0f9fc")
const SPRAY_MIST := Color("cfe8ee")

const SAND_WARM := Color("e9dab7")
const SAND_COURT := Color("f0e2c3")
const TAPE_WHITE := Color("f6f7f8")
const NET_CHARCOAL := Color("30353a")
const ANTENNA_RED := Color("d43c32")
const CANOPY_NAVY := Color("2a425e")

const MULCH_TAN := Color("b79670")
const PLAY_BLUE := Color("2e6ea8")
const PLAY_TEAL := Color("298894")
const PLAY_GREEN := Color("387448")
const PLAY_YELLOW := Color("e4b436")
const PLAY_CORAL := Color("d04e38")
const PLAY_ORANGE := Color("dc7230")
const SAIL_TEAL := Color("328694")
const SAIL_TERRA := Color("cf6a42")
const SAIL_CREAM := Color("e6dcc5")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _oct_ring(center: Vector2, radius: float, sides := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		var a := float(i) * TAU / float(sides)
		pts.append(center + Vector2(cos(a) * radius, sin(a) * radius))
	return pts


static func _rect_ring(center: Vector2, along: Vector2, out: Vector2, hx: float, hz: float) -> PackedVector2Array:
	return PackedVector2Array([
		center - along * hx - out * hz,
		center + along * hx - out * hz,
		center + along * hx + out * hz,
		center - along * hx + out * hz,
	])


## Tight tree-clearing rings ONLY around the gazebo, sand volleyball court,
## playground pads, entrance monuments, and pond overlook — keeping all trees
## across the central Legacy Park meadow completely untouched.
static func clearings() -> Array[PackedVector2Array]:
	return [
		_oct_ring(GAZEBO_POS, 7.6, 8),                                    # NE octagonal picnic pavilion
		_rect_ring(VBALL_POS, VBALL_ALONG, VBALL_OUT, 9.0, 12.6),         # Regulation sand volleyball court
		_rect_ring(VBALL_SHADE_POS, VBALL_ALONG, VBALL_OUT, 2.8, 2.8),    # SW court-side shade canopy
		_oct_ring(PLAY_NORTH_POS, 10.6, 10),                              # North big-kids playground pad
		_oct_ring(PLAY_EAST_POS, 8.2, 8),                                 # East toddler playground pad
		_rect_ring(MONUMENT_SE_POS, MONUMENT_SE_ALONG, MONUMENT_SE_OUT, 4.7, 2.1), # Main Legacy Park Rd monument
		_rect_ring(MONUMENT_NE_POS, MONUMENT_NE_ALONG, MONUMENT_NE_OUT, 3.6, 1.8), # Rocky Slope Rd corner sign
		_rect_ring(OVERLOOK_POS, OVERLOOK_ALONG, OVERLOOK_OUT, 4.8, 3.6), # Duck-pond waterside overlook
	]


static func _gy(w, p: Vector2) -> float:
	return w.ground_y(p, false, false)


static func _pond_y(w) -> float:
	var terr = w.get("terrain")
	if terr != null and terr.has_method("lake_level"):
		return float(terr.lake_level(PackedVector2Array([POND_PT0])))
	return 13.518


static func _splash_y(w, pt0: Vector2, fallback: float) -> float:
	var terr = w.get("terrain")
	if terr != null and terr.has_method("lake_level"):
		return float(terr.lake_level(PackedVector2Array([pt0])))
	return fallback


static func _sub_xf(pos: Vector3, along: Vector2, out: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3(along.x, 0.0, along.y), Vector3.UP, Vector3(out.x, 0.0, out.y)), pos)


static func _vball_y(w) -> float:
	var ym := _gy(w, VBALL_POS)
	for sx: float in [-8.0, 8.0]:
		for sz: float in [-11.5, 11.5]:
			ym = maxf(ym, _gy(w, VBALL_POS + VBALL_ALONG * sx + VBALL_OUT * sz))
	return ym + 0.12


static func _gazebo_y(w) -> float:
	var ym := _gy(w, GAZEBO_POS)
	for d: Vector2 in [Vector2(6.0, 0.0), Vector2(-6.0, 0.0), Vector2(0.0, 6.0), Vector2(0.0, -6.0)]:
		ym = maxf(ym, _gy(w, GAZEBO_POS + d))
	return ym + 0.14


static func _overlook_y(w) -> float:
	return maxf(_pond_y(w) + 0.68, _gy(w, OVERLOOK_POS) + 0.16)


static func _collide_box(w, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, xf.translated_local(center))


## Installs solid BoxShape3D colliders for all Legacy Park structures while
## keeping trail[69], every surrounding road/sidewalk, and internal park paths clear.
static func reserve(w) -> void:
	var pond_y := _pond_y(w)

	# 1. Twin duck pond stone fountain basins
	for fp: Vector2 in [FOUNTAIN_N, FOUNTAIN_S]:
		var fxf := Transform3D(Basis.IDENTITY, Vector3(fp.x, pond_y, fp.y))
		_collide_box(w, fxf, -2.05, 2.05, -2.4, 1.25, -2.05, 2.05)

	# 2. East waterside overlook deck, stone piers & front handrail
	var oy := _overlook_y(w)
	var oxf := _sub_xf(Vector3(OVERLOOK_POS.x, oy, OVERLOOK_POS.y), OVERLOOK_ALONG, OVERLOOK_OUT)
	_collide_box(w, oxf, -4.3, 4.3, -2.2, 0.0, -2.3, 3.1)    # Walkable timber deck slab
	_collide_box(w, oxf, -4.25, 4.25, 0.0, 1.15, 2.55, 3.15) # Waterside rail & front piers
	_collide_box(w, oxf, -4.35, -3.75, 0.0, 1.15, -2.2, 3.1) # Left side rail & piers
	_collide_box(w, oxf, 3.75, 4.35, 0.0, 1.15, -2.2, 3.1)   # Right side rail & piers

	# 3. NW swale timber footbridge deck & handrails (11 m north of trail[69])
	var bwy := maxf(_gy(w, NW_BRIDGE_POS) + 0.32, _pond_y(w) + 0.48)
	var bxf := _sub_xf(Vector3(NW_BRIDGE_POS.x, bwy, NW_BRIDGE_POS.y), NW_BRIDGE_ALONG, NW_BRIDGE_OUT)
	_collide_box(w, bxf, -3.6, 3.6, -0.45, 0.08, -1.1, 1.1)
	_collide_box(w, bxf, -3.5, 3.5, 0.08, 1.05, -1.18, -0.95)
	_collide_box(w, bxf, -3.5, 3.5, 0.08, 1.05, 0.95, 1.18)

	# 4. Octagonal picnic pavilion / cabana (8 perimeter stone columns + overhead roof; open walk-through!)
	var gy := _gazebo_y(w)
	var gxf := Transform3D(Basis.IDENTITY, Vector3(GAZEBO_POS.x, gy, GAZEBO_POS.y))
	_collide_box(w, gxf, -5.8, 5.8, -0.9, 0.0, -5.8, 5.8)    # Flagstone floor slab
	_collide_box(w, gxf, -6.2, 6.2, 3.65, 7.6, -6.2, 6.2)    # Pitched shingle roof & cupola
	for i in 8:
		var a := float(i) * TAU / 8.0 + PI / 8.0
		var cx := cos(a) * 5.55
		var cz := sin(a) * 5.55
		_collide_box(w, gxf, cx - 0.38, cx + 0.38, 0.0, 3.7, cz - 0.38, cz + 0.38)
	for qx: float in [-2.05, 2.05]:
		for qz: float in [-2.05, 2.05]:
			_collide_box(w, gxf, qx - 1.15, qx + 1.15, 0.0, 0.78, qz - 0.85, qz + 0.85)

	# 5. Sand volleyball court net poles & SW shade canopy
	var vy := _vball_y(w)
	var vxf := _sub_xf(Vector3(VBALL_POS.x, vy, VBALL_POS.y), VBALL_ALONG, VBALL_OUT)
	_collide_box(w, vxf, -8.15, 8.15, -0.9, 0.0, -11.65, 11.65) # Raised sand pit
	_collide_box(w, vxf, -5.55, -5.15, 0.0, 2.55, -0.2, 0.2)    # West net pole
	_collide_box(w, vxf, 5.15, 5.55, 0.0, 2.55, -0.2, 0.2)      # East net pole
	_collide_box(w, vxf, -5.15, 5.15, 1.38, 2.48, -0.1, 0.1)    # Volleyball net barrier
	var vsy := _gy(w, VBALL_SHADE_POS)
	var vsxf := _sub_xf(Vector3(VBALL_SHADE_POS.x, vsy, VBALL_SHADE_POS.y), VBALL_ALONG, VBALL_OUT)
	_collide_box(w, vsxf, -2.0, 2.0, 2.45, 3.45, -2.0, 2.0)     # SW shade roof
	for sx: float in [-1.65, 1.65]:
		for sz: float in [-1.65, 1.65]:
			_collide_box(w, vsxf, sx - 0.12, sx + 0.12, -0.2, 2.5, sz - 0.12, sz + 0.12)

	# 6. NE playgrounds (climbing tower, dome, swings, toddler playhouse, splash bridge)
	var p1_tower := PLAY_NORTH_POS + Vector2(-0.5, 3.0)
	var t1_al := Vector2(0.96, 0.28).normalized()
	var t1_ou := Vector2(-t1_al.y, t1_al.x)
	var t1_cxf := _sub_xf(Vector3(p1_tower.x, _gy(w, p1_tower), p1_tower.y), t1_al, t1_ou)
	_collide_box(w, t1_cxf, -2.1, 2.2, -0.3, 4.1, -1.4, 1.4)
	var p1_dome := PLAY_NORTH_POS + Vector2(-4.4, -2.6)
	var y_d1 := _gy(w, p1_dome)
	_collide_box(w, Transform3D(Basis.IDENTITY, Vector3(p1_dome.x, y_d1, p1_dome.y)), -1.8, 1.8, -0.2, 1.9, -1.8, 1.8)
	var p1_swing := PLAY_NORTH_POS + Vector2(1.8, -4.5)
	var sw_al := Vector2(0.95, 0.31).normalized()
	var sw_ou := Vector2(-sw_al.y, sw_al.x)
	var sw_cxf := _sub_xf(Vector3(p1_swing.x, _gy(w, p1_swing), p1_swing.y), sw_al, sw_ou)
	_collide_box(w, sw_cxf, -2.6, 2.6, -0.2, 2.75, -1.1, 1.1)

	var p2_house := PLAY_EAST_POS + Vector2(0.8, 0.4)
	var y_t2 := _gy(w, p2_house)
	_collide_box(w, Transform3D(Basis.IDENTITY, Vector3(p2_house.x, y_t2, p2_house.y)), -2.0, 2.0, -0.3, 2.9, -1.6, 1.6)
	var sp_y := maxf((_splash_y(w, SPLASH_LO_PT0, 24.183) + _splash_y(w, SPLASH_HI_PT0, 24.690)) * 0.5 + 0.36, _gy(w, SPLASH_BRIDGE_POS) + 0.18)
	var sp_cxf := _sub_xf(Vector3(SPLASH_BRIDGE_POS.x, sp_y, SPLASH_BRIDGE_POS.y), SPLASH_ALONG, SPLASH_OUT)
	_collide_box(w, sp_cxf, -2.3, 2.3, -0.4, 0.08, -0.85, 0.85)

	# 7. Brick-and-limestone entrance monuments & south promenade gateway piers
	var mse_y := _gy(w, MONUMENT_SE_POS)
	var mse_xf := _sub_xf(Vector3(MONUMENT_SE_POS.x, mse_y, MONUMENT_SE_POS.y), MONUMENT_SE_ALONG, MONUMENT_SE_OUT)
	_collide_box(w, mse_xf, -3.25, 3.25, -0.8, 2.95, -0.62, 0.62)
	_collide_box(w, mse_xf, -4.45, -3.25, -0.6, 0.88, -0.45, 0.45)
	_collide_box(w, mse_xf, 3.25, 4.45, -0.6, 0.88, -0.45, 0.45)

	var mne_y := _gy(w, MONUMENT_NE_POS)
	var mne_xf := _sub_xf(Vector3(MONUMENT_NE_POS.x, mne_y, MONUMENT_NE_POS.y), MONUMENT_NE_ALONG, MONUMENT_NE_OUT)
	_collide_box(w, mne_xf, -2.45, 2.45, -0.7, 2.25, -0.50, 0.50)

	for pp: Vector2 in [SOUTH_PIER_W, SOUTH_PIER_E]:
		var py := _gy(w, pp)
		var pxf := _sub_xf(Vector3(pp.x, py, pp.y), MONUMENT_SE_ALONG, MONUMENT_SE_OUT)
		_collide_box(w, pxf, -0.48, 0.48, -0.6, 2.25, -0.48, 0.48)


static func build(w) -> Node3D:
	var y_ref := _gy(w, ORIGIN)
	var root := Node3D.new()
	root.name = "LegacyPark"
	root.position = Vector3(ORIGIN.x, y_ref, ORIGIN.y)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_duck_pond_fountains(w, st, y_ref)
	_build_pond_overlook_and_bridge(w, st, y_ref)
	_build_gazebo_pavilion(w, st, root, y_ref)
	_build_volleyball_court(w, st, y_ref)
	_build_playgrounds_and_splash(w, st, y_ref)
	_build_entrance_monuments(w, st, root, y_ref)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "LegacyPark_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	return root


static func _loc(p: Vector2, y: float, y_ref: float) -> Vector3:
	return Vector3(p.x - ORIGIN.x, y - y_ref, p.y - ORIGIN.y)


# ==============================================================================
# 1. DUCK POND (water[160]) TWIN FOUNTAINS, OVERLOOK DECK & NW SWALE FOOTBRIDGE
# ==============================================================================

static func _build_duck_pond_fountains(w, st: SurfaceTool, y_ref: float) -> void:
	var pond_y := _pond_y(w)
	for idx in 2:
		var fp: Vector2 = FOUNTAIN_N if idx == 0 else FOUNTAIN_S
		var c := _loc(fp, pond_y, y_ref)
		var seed_v := 0.21 + float(idx) * 0.47

		# Submerged octagonal stone footing descending into carved pond bed
		_prism_y(st, c, 1.78, 1.62, -2.50, 0.04, 8, STONE_DARK, F_STONE, seed_v, false, false)
		# Sculpted stone outer basin rim (outer bevel + upper lip + inner bowl wall)
		_prism_y(st, c, 2.08, 1.98, 0.02, 0.42, 8, STONE_WARM, F_STONE, seed_v + 0.1, false, false)
		_annulus_y(st, c, 1.56, 2.00, 0.42, 8, LIMESTONE, F_STONE, seed_v)
		_prism_y(st, c, 1.56, 1.56, 0.14, 0.42, 8, STONE_DARK, F_STONE, seed_v, false, false)
		# Animated rippling water inside the basin + concentric splash ring on pond surface
		_water_disk(st, c + Vector3(0.0, 0.34, 0.0), 1.58, 8, WATER_RIPPLE, F_WATER, seed_v)
		_water_disk(st, c + Vector3(0.0, 0.055, 0.0), 3.65, 10, WATER_RIPPLE, F_WATER, seed_v + 0.3)

		# Central sculpted limestone pedestal & upper tiered catch bowl
		_prism_y(st, c, 0.68, 0.48, 0.16, 0.92, 8, STONE_LIGHT, F_STONE, seed_v, false, false)
		_prism_y(st, c, 0.52, 1.12, 0.88, 1.18, 8, LIMESTONE, F_STONE, seed_v, false, false)
		_water_disk(st, c + Vector3(0.0, 1.185, 0.0), 1.06, 8, WATER_FOAM, F_WATER, seed_v + 0.5)
		# Bronze tiered nozzle crown
		_prism_y(st, c, 0.24, 0.14, 1.18, 1.46, 6, BRONZE, F_METAL, 0.0, true, false)

		# Rising foaming central spray spire (3 crossed tapered fins; shader streams glint upward along UV.x)
		for f in 3:
			var ang := float(f) * PI / 3.0
			var dx := cos(ang)
			var dz := sin(ang)
			var n := Vector3(-dz, 0.0, dx)
			_spray_fin(st, c, Vector3(dx, 0.0, dz), n, 1.38, 2.75, 0.22, 0.40, SPRAY_WHITE, seed_v + float(f) * 0.17)
			_spray_fin(st, c, Vector3(dx, 0.0, dz), n, 2.75, 4.15, 0.40, 0.14, SPRAY_MIST, seed_v + 0.33 + float(f) * 0.17)
		# Lower aerated spray crown cone around nozzle
		_prism_y(st, c, 0.32, 0.68, 1.32, 2.28, 8, SPRAY_MIST, F_SPRAY, seed_v, false, false)

		# Six graceful parabolic arching water jets falling from nozzle into outer basin
		for j in 6:
			var ang := float(j) * TAU / 6.0 + float(idx) * 0.25
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var side := Vector3(-dir.z, 0.0, dir.x) * 0.075
			var segs := 3
			for s in segs:
				var t0 := float(s) / float(segs)
				var t1 := float(s + 1) / float(segs)
				var p0 := c + dir * lerpf(0.14, 1.48, t0) + Vector3.UP * (1.42 + 1.45 * t0 - 2.52 * t0 * t0)
				var p1 := c + dir * lerpf(0.14, 1.48, t1) + Vector3.UP * (1.42 + 1.45 * t1 - 2.52 * t1 * t1)
				var n := (p1 - p0).cross(side).normalized()
				_emit_quad_uv(st, p0 - side, p1 - side, p1 + side, p0 + side, n, SPRAY_WHITE, F_SPRAY, seed_v + float(j) * 0.11,
					Vector2(t0, 0.0), Vector2(t1, 0.0), Vector2(t1, 1.0), Vector2(t0, 1.0))

		# Four warm underwater accent uplight pips around upper catch bowl
		for l in 4:
			var la := float(l) * PI * 0.5 + PI * 0.25
			var lp := c + Vector3(cos(la) * 0.85, 1.20, sin(la) * 0.85)
			_box_axis(st, lp.x - 0.07, lp.x + 0.07, lp.y - 0.04, lp.y + 0.05, lp.z - 0.07, lp.z + 0.07, LAMP_WARM, F_LAMP, 0.2, false)


static func _build_pond_overlook_and_bridge(w, st: SurfaceTool, y_ref: float) -> void:
	# A. East Pond Waist Stone-and-Timber Overlook Deck & Benches
	var pond_y := _pond_y(w)
	var oy := _overlook_y(w)
	var oxf := _sub_xf(_loc(OVERLOOK_POS, oy, y_ref), OVERLOOK_ALONG, OVERLOOK_OUT)
	var foot_drop := (pond_y - 1.65) - oy

	# Stacked stone lakeside retaining foundation + projecting waterside prow
	_box_xf(st, oxf, -4.18, 4.18, foot_drop, -0.12, -2.18, 2.38, STONE_WARM, F_STONE, 0.18, false)
	_box_xf(st, oxf, -2.65, 2.65, foot_drop, -0.12, 2.36, 3.05, STONE_WARM, F_STONE, 0.27, false)
	# Warm cedar timber deck planks + dark border fascia
	_box_xf(st, oxf, -4.32, 4.32, -0.14, 0.0, -2.30, 2.48, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, oxf, -2.80, 2.80, -0.14, 0.0, 2.46, 3.16, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, oxf, -4.36, 4.36, -0.18, -0.02, 2.44, 2.52, CEDAR_DARK, F_MATTE, 0.0, false)
	# Broad rear stone transition apron & 2 gentle steps meeting the curved east path
	_box_xf(st, oxf, -2.60, 2.60, -0.80, 0.14, -3.05, -2.28, STONE_LIGHT, F_STONE, 0.31, false)
	_box_xf(st, oxf, -2.40, 2.40, -0.80, 0.28, -3.75, -3.03, STONE_LIGHT, F_STONE, 0.36, false)

	# Four stacked-stone corner/prow piers with overhanging limestone caps & brass lanterns
	for p: Array in [[-3.95, -2.00, false], [3.95, -2.00, false], [-3.95, 2.22, false], [3.95, 2.22, false], [-2.55, 2.88, true], [2.55, 2.88, true]]:
		var px: float = p[0]
		var pz: float = p[1]
		var has_lamp: bool = p[2]
		_box_xf(st, oxf, px - 0.28, px + 0.28, 0.0, 1.02, pz - 0.28, pz + 0.28, STONE_WARM, F_STONE, 0.42, false)
		_box_xf(st, oxf, px - 0.34, px + 0.34, 1.02, 1.12, pz - 0.34, pz + 0.34, LIMESTONE, F_STONE, 0.0, false)
		if has_lamp:
			_box_xf(st, oxf, px - 0.12, px + 0.12, 1.12, 1.38, pz - 0.12, pz + 0.12, LAMP_WARM, F_LAMP, 0.35, false)
			_box_xf(st, oxf, px - 0.17, px + 0.17, 1.38, 1.46, pz - 0.17, pz + 0.17, BRONZE, F_METAL, 0.0, false)

	# Warm cedar waterside handrails spanning front, prow & side bays (rear entry wide open!)
	_railing_seg_xf(st, oxf, Vector3(-3.95, 0.0, -2.00), Vector3(-3.95, 0.0, 2.22))
	_railing_seg_xf(st, oxf, Vector3(3.95, 0.0, -2.00), Vector3(3.95, 0.0, 2.22))
	_railing_seg_xf(st, oxf, Vector3(-3.95, 0.0, 2.22), Vector3(-2.55, 0.0, 2.88))
	_railing_seg_xf(st, oxf, Vector3(3.95, 0.0, 2.22), Vector3(2.55, 0.0, 2.88))
	_railing_seg_xf(st, oxf, Vector3(-2.55, 0.0, 2.88), Vector3(2.55, 0.0, 2.88))

	# Twin wood-and-iron park benches on the overlook facing the twin pond fountains
	_bench_xf(st, oxf, -2.55, 0.0, -0.35, 0.22)
	_bench_xf(st, oxf, 2.55, 0.0, -0.35, -0.22)

	# Third lakeside park bench along the NE pond spur path
	var b3_pos := Vector2(6189.2, 1838.8)
	var b3_xf := _sub_xf(_loc(b3_pos, _gy(w, b3_pos), y_ref), OVERLOOK_ALONG, OVERLOOK_OUT)
	_box_xf(st, b3_xf, -1.15, 1.15, -0.30, 0.04, -0.58, 0.58, STONE_LIGHT, F_STONE, 0.12, false)
	_bench_xf(st, b3_xf, 0.0, 0.04, 0.0, 0.0)

	# B. Rustic NW Swale Timber-and-Stone Footbridge (visible at (6131.5, 1793.5), 11 m N of trail[69])
	var bwy := maxf(_gy(w, NW_BRIDGE_POS) + 0.32, pond_y + 0.48)
	var bxf := _sub_xf(_loc(NW_BRIDGE_POS, bwy, y_ref), NW_BRIDGE_ALONG, NW_BRIDGE_OUT)
	# Twin stone bank abutments anchored deep below grade
	_box_xf(st, bxf, -3.75, -2.85, -1.55, -0.04, -1.25, 1.25, STONE_WARM, F_STONE, 0.19, false)
	_box_xf(st, bxf, 2.85, 3.75, -1.55, -0.04, -1.25, 1.25, STONE_WARM, F_STONE, 0.25, false)
	# Gently arched 3-segment cedar boardwalk deck + heavy timber side beams
	_box_xf(st, bxf, -3.45, -1.15, -0.14, 0.04, -1.08, 1.08, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, bxf, -1.18, 1.18, -0.06, 0.12, -1.08, 1.08, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, bxf, 1.15, 3.45, -0.14, 0.04, -1.08, 1.08, CEDAR, F_MATTE, 0.0, false)
	for sz: float in [-1.06, 1.06]:
		_box_xf(st, bxf, -3.55, 3.55, -0.28, -0.02, sz - 0.08, sz + 0.08, CEDAR_DARK, F_MATTE, 0.0, false)
		for px: float in [-3.15, -1.05, 1.05, 3.15]:
			var py_top := 1.04 if absf(px) < 2.0 else 0.96
			_box_xf(st, bxf, px - 0.06, px + 0.06, -0.06, py_top, sz - 0.06, sz + 0.06, CEDAR_DARK, F_MATTE, 0.0, false)
		_beam_xf(st, bxf, Vector3(-3.20, 0.96, sz), Vector3(-1.05, 1.04, sz), 0.09, CEDAR, F_MATTE)
		_beam_xf(st, bxf, Vector3(-1.05, 1.04, sz), Vector3(1.05, 1.04, sz), 0.09, CEDAR, F_MATTE)
		_beam_xf(st, bxf, Vector3(1.05, 1.04, sz), Vector3(3.20, 0.96, sz), 0.09, CEDAR, F_MATTE)
		_beam_xf(st, bxf, Vector3(-3.15, 0.50, sz), Vector3(3.15, 0.50, sz), 0.055, CEDAR_DARK, F_MATTE)


# ==============================================================================
# 2. OCTAGONAL PARK GAZEBO / PICNIC PAVILION ("LEGACY PARK CABANA")
# ==============================================================================

static func _build_gazebo_pavilion(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var gy := _gazebo_y(w)
	var c := _loc(GAZEBO_POS, gy, y_ref)
	var gxf := Transform3D(Basis.IDENTITY, c)

	# Octagonal flagstone patio pad with chamfered limestone border & west entry apron
	_prism_y(st, c, 6.45, 6.30, -0.88, 0.0, 8, STONE_LIGHT, F_STONE, 0.14, true, false)
	_prism_y(st, c, 6.52, 6.52, -0.22, -0.01, 8, LIMESTONE, F_STONE, 0.22, false, false)
	_box_xf(st, gxf, -7.05, -5.65, -0.55, -0.01, -1.65, 1.65, STONE_LIGHT, F_STONE, 0.26, false)

	# 8 octagonal stone base piers, limestone caps, cedar posts, knee braces & ring fascia
	var r_col := 5.55
	var r_eave := 6.82
	var y_beam := 3.68
	var y_eave := 3.55
	var y_cup := 6.12
	var r_cup := 1.28

	var corners := PackedVector3Array()
	var eaves := PackedVector3Array()
	var cups := PackedVector3Array()
	for i in 8:
		var a := float(i) * TAU / 8.0 + PI / 8.0
		corners.append(Vector3(cos(a) * r_col, 0.0, sin(a) * r_col))
		eaves.append(Vector3(cos(a) * r_eave, y_eave, sin(a) * r_eave))
		cups.append(Vector3(cos(a) * r_cup, y_cup, sin(a) * r_cup))

	for i in 8:
		var p := corners[i]
		var pn := corners[(i + 1) % 8]
		var pxf := Transform3D(Basis(Vector3.UP, -float(i) * TAU / 8.0 - PI / 8.0), c + p)
		# Stacked-stone base column + overhanging limestone plinth cap
		_box_xf(st, pxf, -0.34, 0.34, 0.0, 1.14, -0.34, 0.34, STONE_WARM, F_STONE, 0.1 + float(i) * 0.09, false)
		_box_xf(st, pxf, -0.40, 0.40, 1.14, 1.25, -0.40, 0.40, LIMESTONE, F_STONE, 0.0, false)
		# Heavy cedar timber column + dark wrought-iron base collar
		_box_xf(st, pxf, -0.15, 0.15, 1.25, 1.36, -0.15, 0.15, METAL_DARK, F_METAL, 0.0, false)
		_box_xf(st, pxf, -0.13, 0.13, 1.36, y_beam, -0.13, 0.13, CEDAR, F_MATTE, 0.0, false)

		# Heavy octagonal timber ring beam + twin 45-deg knee braces
		var b0 := c + Vector3(p.x, y_beam - 0.14, p.z)
		var b1 := c + Vector3(pn.x, y_beam - 0.14, pn.z)
		_beam_world(st, b0, b1, 0.24, CEDAR_DARK, F_MATTE)
		var dir := (pn - p).normalized()
		_beam_world(st, c + Vector3(p.x, y_beam - 0.85, p.z), c + Vector3(p.x, y_beam - 0.18, p.z) + dir * 0.72, 0.11, CEDAR_DARK, F_MATTE)
		_beam_world(st, c + Vector3(pn.x, y_beam - 0.85, pn.z), c + Vector3(pn.x, y_beam - 0.18, pn.z) - dir * 0.72, 0.11, CEDAR_DARK, F_MATTE)

		# Open timber balustrade on 5 sides (leave West bay i=3, NW bay i=4, and South bay i=1 wide open!)
		if i not in [1, 3, 4]:
			var ra := c + Vector3(p.x, 0.94, p.z)
			var rb := c + Vector3(pn.x, 0.94, pn.z)
			_beam_world(st, ra, rb, 0.09, CEDAR, F_MATTE)
			_beam_world(st, ra - Vector3.UP * 0.72, rb - Vector3.UP * 0.72, 0.07, CEDAR_DARK, F_MATTE)
			var mid := (ra + rb) * 0.5
			_box_axis(st, mid.x - 0.05, mid.x + 0.05, c.y + 0.22, c.y + 0.94, mid.z - 0.05, mid.z + 0.05, CEDAR_DARK, F_MATTE, 0.0, false)

		# 8-faceted pitched cedar-slate shingle roof plane (top shingle + underside warm cedar soffit + hip rib)
		var e0 := c + eaves[i]
		var e1 := c + eaves[(i + 1) % 8]
		var u0 := c + cups[i]
		var u1 := c + cups[(i + 1) % 8]
		var n_top := (e1 - u0).cross(e0 - u0).normalized()
		if n_top.y < 0.0:
			n_top = -n_top
		_emit_quad(st, u0, u1, e1, e0, n_top, SHINGLE_SLATE, F_MATTE, 0.0)
		var soff := Vector3.UP * 0.16
		_emit_quad(st, e0 - soff, e1 - soff, u1 - soff, u0 - soff, -n_top, CEDAR_SOFFIT, F_MATTE, 0.0)
		# Eave fascia edge strip
		var n_eave := Vector3((e0.x + e1.x) * 0.5 - c.x, 0.0, (e0.z + e1.z) * 0.5 - c.z).normalized()
		_emit_quad(st, e0, e1, e1 - soff, e0 - soff, n_eave, CEDAR_DARK, F_MATTE, 0.0)
		# Raised dark roof hip ridge seam
		_beam_world(st, e0 + Vector3.UP * 0.04, u0 + Vector3.UP * 0.04, 0.09, SHINGLE_RIB, F_METAL)

	# Tiered octagonal louvered cupola lantern + metal finial spire
	_prism_y(st, c, 1.18, 1.18, y_cup - 0.04, y_cup + 0.86, 8, METAL_DARK, F_METAL, 0.0, false, false)
	_prism_y(st, c, 0.96, 0.96, y_cup + 0.12, y_cup + 0.72, 8, LAMP_WARM, F_LAMP, 0.5, false, false)
	# Cupola miniature pitched roof cap (8 triangles)
	var apex := c + Vector3(0.0, y_cup + 1.62, 0.0)
	var uv2_cup := Vector2(F_MATTE / 16.0, 0.0)
	for i in 8:
		var a0 := float(i) * TAU / 8.0 + PI / 8.0
		var a1 := float(i + 1) * TAU / 8.0 + PI / 8.0
		var q0 := c + Vector3(cos(a0) * 1.48, y_cup + 0.82, sin(a0) * 1.48)
		var q1 := c + Vector3(cos(a1) * 1.48, y_cup + 0.82, sin(a1) * 1.48)
		var nr := (q1 - apex).cross(q0 - apex).normalized()
		if nr.y < 0.0:
			nr = -nr
		_tri(st, apex, q1, q0, nr, SHINGLE_SLATE, uv2_cup)
	# Finial spire + warm suspended pavilion pendant chandelier
	_beam_world(st, apex - Vector3.UP * 0.08, apex + Vector3.UP * 0.72, 0.06, METAL_DARK, F_METAL)
	_box_xf(st, gxf, -0.04, 0.04, 3.62, y_cup, -0.04, 0.04, METAL_DARK, F_METAL, 0.0, false)
	_box_xf(st, gxf, -0.26, 0.26, 3.30, 3.62, -0.26, 0.26, LAMP_WARM, F_LAMP, 0.65, false)

	# Four cedar & dark-steel picnic tables arranged inside the pavilion
	for pt: Array in [[-2.05, -2.05, 0.785], [2.05, -2.05, -0.785], [2.05, 2.05, 0.785], [-2.05, 2.05, -0.785]]:
		_picnic_table_xf(st, gxf, pt[0], 0.0, pt[1], pt[2])

	# Subtle west-facing pavilion fascia plaque mounted flush on west octagonal beam (apothem 5.13 m)
	_box_xf(st, gxf, -5.36, -5.18, 3.22, 3.64, -1.65, 1.65, BRONZE, F_METAL, 0.0, false)
	_label(root, "LEGACY PARK PAVILION", c + Vector3(-5.39, 3.43, 0.0), -PI * 0.5, 2.95, TABLET_CREAM, FONTS.caps(), SIGN_NEAR, 3, Color("1a1510"))


# ==============================================================================
# 3. REGULATION SAND VOLLEYBALL COURT & SW SHADE CANOPY
# ==============================================================================

static func _build_volleyball_court(w, st: SurfaceTool, y_ref: float) -> void:
	var vy := _vball_y(w)
	var vxf := _sub_xf(_loc(VBALL_POS, vy, y_ref), VBALL_ALONG, VBALL_OUT)

	# Raised golden beach-sand surface + crisp center playing court highlight
	_quad_py_xf(st, vxf, -7.88, 7.88, -11.38, 11.38, 0.0, SAND_WARM, F_MATTE, 0.0)
	_quad_py_xf(st, vxf, -4.50, 4.50, -9.00, 9.00, 0.012, SAND_COURT, F_MATTE, 0.0)

	# Heavy dark cedar timber retaining border curb wrapping all 4 edges down below terrain
	_box_xf(st, vxf, -8.18, 8.18, -0.92, 0.12, -11.68, -11.36, CEDAR_DARK, F_MATTE, 0.0, false)
	_box_xf(st, vxf, -8.18, 8.18, -0.92, 0.12, 11.36, 11.68, CEDAR_DARK, F_MATTE, 0.0, false)
	_box_xf(st, vxf, -8.18, -7.86, -0.92, 0.12, -11.36, 11.36, CEDAR_DARK, F_MATTE, 0.0, false)
	_box_xf(st, vxf, 7.86, 8.18, -0.92, 0.12, -11.36, 11.36, CEDAR_DARK, F_MATTE, 0.0, false)

	# Regulation 9 m x 18 m crisp white court boundary lines + center shadow line
	_quad_py_xf(st, vxf, -4.54, 4.54, -9.04, -8.94, 0.024, TAPE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, vxf, -4.54, 4.54, 8.94, 9.04, 0.024, TAPE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, vxf, -4.54, -4.44, -8.94, 8.94, 0.024, TAPE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, vxf, 4.44, 4.54, -8.94, 8.94, 0.024, TAPE_WHITE, F_MATTE, 0.0)
	_quad_py_xf(st, vxf, -4.44, 4.44, -0.04, 0.04, 0.022, TAPE_WHITE, F_MATTE, 0.0)

	# Twin powder-coated steel net poles, crank winches & red/white side antennas
	for sx: float in [-5.35, 5.35]:
		_box_xf(st, vxf, sx - 0.08, sx + 0.08, -0.25, 2.54, -0.08, 0.08, METAL_DARK, F_METAL, 0.0, false)
		_box_xf(st, vxf, sx - 0.11, sx + 0.11, 1.15, 1.42, -0.11, 0.11, PLAY_YELLOW, F_METAL, 0.0, false)
	for ax: float in [-4.50, 4.50]:
		_box_xf(st, vxf, ax - 0.022, ax + 0.022, 2.42, 3.18, -0.022, 0.022, ANTENNA_RED, F_METAL, 0.0, false)

	# Crisp regulation volleyball net: thick white vinyl top/bottom/side tapes + airy mesh grid
	_box_xf(st, vxf, -5.27, 5.27, 2.33, 2.44, -0.032, 0.032, TAPE_WHITE, F_MATTE, 0.0, true)
	_box_xf(st, vxf, -5.27, 5.27, 1.42, 1.49, -0.026, 0.026, TAPE_WHITE, F_MATTE, 0.0, true)
	_box_xf(st, vxf, -4.54, -4.46, 1.49, 2.33, -0.026, 0.026, TAPE_WHITE, F_MATTE, 0.0, true)
	_box_xf(st, vxf, 4.46, 4.54, 1.49, 2.33, -0.026, 0.026, TAPE_WHITE, F_MATTE, 0.0, true)
	# Lightweight open net grid (single-quad strips rendered both sides by cull_disabled)
	for nh: float in [1.63, 1.81, 1.99, 2.17]:
		_quad_pz_xf(st, vxf, -4.46, 4.46, nh - 0.014, nh + 0.014, 0.0, NET_CHARCOAL, F_MATTE, 0.0)
	for k in 9:
		var nx := lerpf(-3.60, 3.60, float(k) / 8.0)
		_quad_pz_xf(st, vxf, nx - 0.014, nx + 0.014, 1.49, 2.33, 0.0, NET_CHARCOAL, F_MATTE, 0.0)

	# SW court-side square navy shade canopy & players' bench (clearly visible in 2026 aerial)
	var sy := _gy(w, VBALL_SHADE_POS)
	var sxf := _sub_xf(_loc(VBALL_SHADE_POS, sy, y_ref), VBALL_ALONG, VBALL_OUT)
	_box_xf(st, sxf, -1.95, 1.95, -0.35, 0.06, -1.95, 1.95, STONE_LIGHT, F_STONE, 0.15, false)
	for cx: float in [-1.65, 1.65]:
		for cz: float in [-1.65, 1.65]:
			_box_xf(st, sxf, cx - 0.07, cx + 0.07, 0.06, 2.52, cz - 0.07, cz + 0.07, METAL_DARK, F_METAL, 0.0, false)
	# Pitched deep-navy square canopy pyramid
	var capex := sxf * Vector3(0.0, 3.36, 0.0)
	var cc := [
		sxf * Vector3(-2.05, 2.48, -2.05),
		sxf * Vector3(2.05, 2.48, -2.05),
		sxf * Vector3(2.05, 2.48, 2.05),
		sxf * Vector3(-2.05, 2.48, 2.05),
	]
	var uv2_can := Vector2(F_MATTE / 16.0, 0.0)
	for i in 4:
		var q0: Vector3 = cc[i]
		var q1: Vector3 = cc[(i + 1) % 4]
		var nc := (q1 - capex).cross(q0 - capex).normalized()
		if nc.y < 0.0:
			nc = -nc
		_tri(st, capex, q1, q0, nc, CANOPY_NAVY, uv2_can)
	_bench_xf(st, sxf, 0.0, 0.06, 0.15, PI) # Facing court (-Z)


# ==============================================================================
# 4. NE PLAYGROUNDS (BIG-KIDS + TODDLER) & SPLASH-POND ROCKERY BRIDGE
# ==============================================================================

static func _build_playgrounds_and_splash(w, st: SurfaceTool, y_ref: float) -> void:
	# --- A. NORTH BIG-KIDS PLAYGROUND PAD (6361.0, 1677.0) ---
	_terrain_mulch_pad(w, st, PLAY_NORTH_POS, 9.6, 10, y_ref)

	# Curved north stone seat-wall framing the north arc (visible in aerial at z=1662..1665)
	for i in 5:
		var a0 := lerpf(-2.22, -0.92, float(i) / 5.0)
		var a1 := lerpf(-2.22, -0.92, float(i + 1) / 5.0)
		var p0 := PLAY_NORTH_POS + Vector2(cos(a0) * 11.4, sin(a0) * 11.4)
		var p1 := PLAY_NORTH_POS + Vector2(cos(a1) * 11.4, sin(a1) * 11.4)
		var mid := (p0 + p1) * 0.5
		var seg := p1 - p0
		var al := seg.normalized()
		var ou := Vector2(-al.y, al.x)
		var wxf := _sub_xf(_loc(mid, _gy(w, mid), y_ref), al, ou)
		_box_xf(st, wxf, -seg.length() * 0.52, seg.length() * 0.52, -0.55, 0.52, -0.32, 0.32, STONE_WARM, F_STONE, 0.1 + float(i) * 0.11, false)
		_box_xf(st, wxf, -seg.length() * 0.54, seg.length() * 0.54, 0.52, 0.62, -0.38, 0.38, LIMESTONE, F_STONE, 0.0, false)

	# 1. Multi-level colorful climbing tower & dual slides (at exact aerial equipment spot)
	var t1_pos := PLAY_NORTH_POS + Vector2(-0.5, 3.0)
	var t1_xf := _sub_xf(_loc(t1_pos, _gy(w, t1_pos), y_ref), Vector2(0.96, 0.28).normalized(), Vector2(-0.28, 0.96).normalized())
	# Six bright powder-coated structural corner posts anchored below grade
	for px: float in [-1.85, 0.0, 1.85]:
		for pz: float in [-1.05, 1.05]:
			var h_top := 3.65 if px >= -0.1 else 2.65
			_box_xf(st, t1_xf, px - 0.075, px + 0.075, -0.45, h_top, pz - 0.075, pz + 0.075, PLAY_GREEN, F_METAL, 0.0, false)
	# Two play decks (upper deck x=0..1.85 at y=2.05; lower deck x=-1.85..0 at y=1.25)
	_box_xf(st, t1_xf, -1.85, 0.02, 1.16, 1.28, -1.05, 1.05, PLAY_YELLOW, F_MATTE, 0.0, true)
	_box_xf(st, t1_xf, -0.02, 1.85, 1.96, 2.08, -1.05, 1.05, PLAY_YELLOW, F_MATTE, 0.0, true)
	# Colorful safety guard panels on decks
	_box_xf(st, t1_xf, -0.02, 1.85, 2.08, 2.88, -1.08, -0.98, PLAY_BLUE, F_METAL, 0.0, false)
	_box_xf(st, t1_xf, -0.02, 1.85, 2.08, 2.88, 0.98, 1.08, PLAY_BLUE, F_METAL, 0.0, false)
	_box_xf(st, t1_xf, -1.85, -0.02, 1.28, 2.02, -1.08, -0.98, PLAY_ORANGE, F_METAL, 0.0, false)
	# Forest-green & sunny-yellow peaked canopy roof over upper tower
	var r_ap := t1_xf * Vector3(0.92, 4.35, 0.0)
	var rc := [
		t1_xf * Vector3(-0.20, 3.55, -1.32),
		t1_xf * Vector3(2.05, 3.55, -1.32),
		t1_xf * Vector3(2.05, 3.55, 1.32),
		t1_xf * Vector3(-0.20, 3.55, 1.32),
	]
	var uv2_p := Vector2(F_MATTE / 16.0, 0.0)
	for i in 4:
		var q0: Vector3 = rc[i]
		var q1: Vector3 = rc[(i + 1) % 4]
		var nr := (q1 - r_ap).cross(q0 - r_ap).normalized()
		if nr.y < 0.0:
			nr = -nr
		_tri(st, r_ap, q1, q0, nr, PLAY_GREEN if i % 2 == 0 else PLAY_YELLOW, uv2_p)
	# Tall cobalt-blue chute slide descending ESE (visible in 2026 aerial!)
	_slide_xf(st, t1_xf, Vector3(1.85, 2.02, 0.0), Vector3(4.75, 0.14, 0.0), 0.72, PLAY_BLUE)
	# Secondary terracotta-orange racer slide descending south from lower deck
	_slide_xf(st, t1_xf, Vector3(-0.92, 1.24, 1.05), Vector3(-0.92, 0.12, 3.15), 0.68, PLAY_CORAL)
	# Climbing ladder & angled rock-wall ramp on west side
	_slide_xf(st, t1_xf, Vector3(-1.85, 1.22, -0.35), Vector3(-3.35, 0.0, -0.35), 0.80, PLAY_TEAL)

	# 2. Geodesic Climbing Dome (signature Legacy Park big-kids feature!)
	var d_pos := PLAY_NORTH_POS + Vector2(-4.4, -2.6)
	var d_c := _loc(d_pos, _gy(w, d_pos), y_ref)
	var d_r0 := 1.85
	var d_r1 := 1.18
	for i in 6:
		var a0 := float(i) * TAU / 6.0
		var a1 := float(i + 1) * TAU / 6.0
		var am := (a0 + a1) * 0.5
		var b0 := d_c + Vector3(cos(a0) * d_r0, 0.02, sin(a0) * d_r0)
		var b1 := d_c + Vector3(cos(a1) * d_r0, 0.02, sin(a1) * d_r0)
		var m0 := d_c + Vector3(cos(am) * d_r1, 1.12, sin(am) * d_r1)
		var m1 := d_c + Vector3(cos(am + TAU / 6.0) * d_r1, 1.12, sin(am + TAU / 6.0) * d_r1)
		var top := d_c + Vector3(0.0, 1.82, 0.0)
		_beam_world(st, b0, m0, 0.065, PLAY_CORAL, F_METAL)
		_beam_world(st, b1, m0, 0.065, PLAY_BLUE, F_METAL)
		_beam_world(st, m0, m1, 0.065, PLAY_YELLOW, F_METAL)
		_beam_world(st, m0, top, 0.065, PLAY_TEAL, F_METAL)

	# 3. A-Frame Park Swing Set (NW rim of big-kids pad)
	var sw_pos := PLAY_NORTH_POS + Vector2(1.8, -4.5)
	var sw_xf := _sub_xf(_loc(sw_pos, _gy(w, sw_pos), y_ref), Vector2(0.95, 0.31).normalized(), Vector2(-0.31, 0.95).normalized())
	for ex: float in [-2.45, 2.45]:
		_beam_xf(st, sw_xf, Vector3(ex, -0.35, -1.05), Vector3(ex, 2.68, 0.0), 0.095, METAL_DARK, F_METAL)
		_beam_xf(st, sw_xf, Vector3(ex, -0.35, 1.05), Vector3(ex, 2.68, 0.0), 0.095, METAL_DARK, F_METAL)
	_beam_xf(st, sw_xf, Vector3(-2.55, 2.68, 0.0), Vector3(2.55, 2.68, 0.0), 0.11, PLAY_BLUE, F_METAL)
	for sx: float in [-1.45, 0.0, 1.45]:
		_quad_pz_xf(st, sw_xf, sx - 0.24, sx - 0.20, 0.58, 2.66, 0.0, METAL_MID, F_METAL, 0.0)
		_quad_pz_xf(st, sw_xf, sx + 0.20, sx + 0.24, 0.58, 2.66, 0.0, METAL_MID, F_METAL, 0.0)
		_box_xf(st, sw_xf, sx - 0.27, sx + 0.27, 0.52, 0.59, -0.11, 0.11, PLAY_CORAL, F_MATTE, 0.0, true)

	# 4. Twin Hypar Curved Shade Sails on NE rim (exact positions seen in 2026 aerial!)
	_shade_sail_quad(w, st, PLAY_NORTH_POS + Vector2(8.0, -4.4), 2.55, 2.10, 0.32, SAIL_TEAL, y_ref)
	_shade_sail_quad(w, st, PLAY_NORTH_POS + Vector2(9.2, 3.2), 2.35, 1.95, -0.20, SAIL_TERRA, y_ref)
	# Two parent benches tucked beneath the shade sails facing the play area
	for bp: Array in [[PLAY_NORTH_POS + Vector2(7.5, -4.2), Vector2(0.35, 0.93)], [PLAY_NORTH_POS + Vector2(8.6, 3.0), Vector2(-0.22, 0.97)]]:
		var pos2: Vector2 = bp[0]
		var al2: Vector2 = bp[1].normalized()
		var ou2 := Vector2(-al2.y, al2.x)
		_bench_xf(st, _sub_xf(_loc(pos2, _gy(w, pos2), y_ref), al2, ou2), 0.0, 0.0, 0.0, 0.0)

	# --- B. EAST FENCED TODDLER / PEEWEE PLAYGROUND PAD (6382.5, 1711.5) ---
	_terrain_mulch_pad(w, st, PLAY_EAST_POS, 7.2, 8, y_ref)

	# Low perimeter safety fence around toddler pad (leaving West path entry bay i=3 open!)
	for i in 8:
		if i == 3:
			continue
		var a0 := float(i) * TAU / 8.0 + PI / 8.0
		var a1 := float(i + 1) * TAU / 8.0 + PI / 8.0
		var p0 := PLAY_EAST_POS + Vector2(cos(a0) * 7.35, sin(a0) * 7.35)
		var p1 := PLAY_EAST_POS + Vector2(cos(a1) * 7.35, sin(a1) * 7.35)
		var y0 := _gy(w, p0) - y_ref
		var y1 := _gy(w, p1) - y_ref
		var v0 := Vector3(p0.x - ORIGIN.x, y0, p0.y - ORIGIN.y)
		var v1 := Vector3(p1.x - ORIGIN.x, y1, p1.y - ORIGIN.y)
		# Fence post + top/bottom wrought-iron rail + subtle fence web
		_box_axis(st, v0.x - 0.05, v0.x + 0.05, v0.y - 0.25, v0.y + 1.05, v0.z - 0.05, v0.z + 0.05, METAL_DARK, F_METAL, 0.0, false)
		_beam_world(st, v0 + Vector3.UP * 1.00, v1 + Vector3.UP * 1.00, 0.06, METAL_DARK, F_METAL)
		_beam_world(st, v0 + Vector3.UP * 0.16, v1 + Vector3.UP * 0.16, 0.05, METAL_DARK, F_METAL)
		# Three vertical fence pickets per bay
		for k in 3:
			var t := float(k + 1) / 4.0
			var vp := v0.lerp(v1, t)
			_beam_world(st, vp + Vector3.UP * 0.16, vp + Vector3.UP * 1.00, 0.032, METAL_DARK, F_METAL)

	# Toddler playhouse structure, gentle golden slide & triangular curved shade sail
	var th_pos := PLAY_EAST_POS + Vector2(0.8, 0.4)
	var th_xf := _sub_xf(_loc(th_pos, _gy(w, th_pos), y_ref), Vector2(0.88, -0.47).normalized(), Vector2(0.47, 0.88).normalized())
	for px: float in [-1.15, 1.15]:
		for pz: float in [-0.95, 0.95]:
			_box_xf(st, th_xf, px - 0.065, px + 0.065, -0.40, 2.35, pz - 0.065, pz + 0.065, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, th_xf, -1.18, 1.18, 0.92, 1.04, -0.98, 0.98, PLAY_TEAL, F_MATTE, 0.0, true)
	_box_xf(st, th_xf, -1.18, 1.18, 1.04, 1.65, -1.00, -0.92, PLAY_ORANGE, F_MATTE, 0.0, false)
	# Coral-red pitched toddler roof
	var tap := th_xf * Vector3(0.0, 3.05, 0.0)
	var tc := [
		th_xf * Vector3(-1.38, 2.30, -1.18),
		th_xf * Vector3(1.38, 2.30, -1.18),
		th_xf * Vector3(1.38, 2.30, 1.18),
		th_xf * Vector3(-1.38, 2.30, 1.18),
	]
	for i in 4:
		var q0: Vector3 = tc[i]
		var q1: Vector3 = tc[(i + 1) % 4]
		var nr := (q1 - tap).cross(q0 - tap).normalized()
		if nr.y < 0.0:
			nr = -nr
		_tri(st, tap, q1, q0, nr, PLAY_CORAL, uv2_p)
	_slide_xf(st, th_xf, Vector3(0.0, 0.98, 0.96), Vector3(0.0, 0.10, 2.55), 0.62, PLAY_YELLOW)
	_slide_xf(st, th_xf, Vector3(-1.16, 0.96, 0.0), Vector3(-2.35, 0.06, 0.0), 0.72, PLAY_GREEN)
	# Overhead curved cream shade sail across west toddler seating corner
	_shade_sail_quad(w, st, PLAY_EAST_POS + Vector2(-2.6, -2.5), 2.15, 1.85, 0.45, SAIL_CREAM, y_ref)

	# --- C. SPLASH-POND ROCKERY CASCADE & GARDEN FOOTBRIDGE (water[295] <-> water[296]) ---
	var y_lo := _splash_y(w, SPLASH_LO_PT0, 24.183)
	var y_hi := _splash_y(w, SPLASH_HI_PT0, 24.690)
	var sp_y := maxf((y_lo + y_hi) * 0.5 + 0.36, _gy(w, SPLASH_BRIDGE_POS) + 0.18)
	var spxf := _sub_xf(_loc(SPLASH_BRIDGE_POS, sp_y, y_ref), SPLASH_ALONG, SPLASH_OUT)
	# Stepped granite rockery boulders flanking the cascading stream rill
	for rb: Array in [[-1.6, -0.45, -1.25, 0.75, 0.62], [0.2, -0.30, -1.35, 0.85, 0.72], [1.7, -0.22, -1.15, 0.72, 0.64], [-0.9, -0.42, 1.20, 0.78, 0.58], [1.2, -0.28, 1.25, 0.82, 0.65]]:
		var bx: float = rb[0]
		var by0: float = rb[1]
		var bz: float = rb[2]
		var bw: float = rb[3]
		var bh: float = rb[4]
		_box_xf(st, spxf, bx - bw * 0.5, bx + bw * 0.5, by0 - 0.6, by0 + bh, bz - bw * 0.45, bz + bw * 0.45, STONE_DARK if bx < 0.0 else STONE_WARM, F_STONE, 0.31 + absf(bx) * 0.1, false)
	# Sparkling cascading rill connecting upper splash pond (water[296]) down to lower pond (water[295])
	_emit_quad(st, spxf * Vector3(2.2, -0.22, -0.55), spxf * Vector3(-2.3, -0.68, -0.55),
		spxf * Vector3(-2.3, -0.68, 0.55), spxf * Vector3(2.2, -0.22, 0.55),
		Vector3(-0.10, 0.995, 0.0), WATER_FOAM, F_SPRAY, 0.44)
	# Charming low cedar & stone garden bridge crossing the rockery channel
	_box_xf(st, spxf, -2.25, 2.25, -0.10, 0.06, -0.82, 0.82, CEDAR, F_MATTE, 0.0, false)
	_box_xf(st, spxf, -2.40, -1.95, -0.95, -0.06, -0.92, 0.92, STONE_WARM, F_STONE, 0.18, false)
	_box_xf(st, spxf, 1.95, 2.40, -0.95, -0.06, -0.92, 0.92, STONE_WARM, F_STONE, 0.24, false)
	for sz: float in [-0.82, 0.82]:
		_beam_xf(st, spxf, Vector3(-2.05, 0.88, sz), Vector3(2.05, 0.88, sz), 0.075, CEDAR_DARK, F_MATTE)
		for px: float in [-2.00, 0.0, 2.00]:
			_box_xf(st, spxf, px - 0.05, px + 0.05, 0.0, 0.92, sz - 0.05, sz + 0.05, CEDAR_DARK, F_MATTE, 0.0, false)


# ==============================================================================
# 5. BRICK-AND-LIMESTONE "LEGACY PARK" ENTRANCE MONUMENTS & GATEWAY PIERS
# ==============================================================================

static func _build_entrance_monuments(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var heading: Font = FONTS.heading()
	var caps: Font = FONTS.caps()

	# A. Main Grand Brick-and-Limestone Entrance Monument (Legacy Park Rd & Parking Corner)
	var mse_y := _gy(w, MONUMENT_SE_POS)
	var mse_c := _loc(MONUMENT_SE_POS, mse_y, y_ref)
	var mxf := _sub_xf(mse_c, MONUMENT_SE_ALONG, MONUMENT_SE_OUT)

	# Stepped limestone base plinth anchored deep into landscaped island
	_box_xf(st, mxf, -3.28, 3.28, -0.85, 0.38, -0.60, 0.60, LIMESTONE, F_STONE, 0.11, false)
	# Central Greenville red-clay brick monument wall + overhanging carved limestone cornice
	_box_xf(st, mxf, -2.35, 2.35, 0.38, 2.26, -0.32, 0.32, BRICK_RED, F_BRICK, 0.22, false)
	_box_xf(st, mxf, -2.48, 2.48, 2.26, 2.48, -0.44, 0.44, LIMESTONE, F_STONE, 0.18, false)
	_box_xf(st, mxf, -1.70, 1.70, 2.48, 2.66, -0.38, 0.38, LIMESTONE, F_STONE, 0.25, false)

	# Flanking traditional brick end piers with stepped limestone pyramid caps & bronze coach lanterns
	for px: float in [-2.74, 2.74]:
		_box_xf(st, mxf, px - 0.46, px + 0.46, 0.38, 2.52, -0.46, 0.46, BRICK_DEEP, F_BRICK, 0.33, false)
		_box_xf(st, mxf, px - 0.54, px + 0.54, 2.52, 2.68, -0.54, 0.54, LIMESTONE, F_STONE, 0.0, false)
		_box_xf(st, mxf, px - 0.38, px + 0.38, 2.68, 2.82, -0.38, 0.38, LIMESTONE, F_STONE, 0.0, false)
		_box_xf(st, mxf, px - 0.14, px + 0.14, 2.82, 3.16, -0.14, 0.14, LAMP_WARM, F_LAMP, 0.45, false)
		_box_xf(st, mxf, px - 0.20, px + 0.20, 3.16, 3.25, -0.20, 0.20, BRONZE, F_METAL, 0.0, false)

	# Low flanking brick-and-limestone planter wing walls
	for side: float in [-1.0, 1.0]:
		var wx0 := side * 3.18
		var wx1 := side * 4.42
		var lo := minf(wx0, wx1)
		var hi := maxf(wx0, wx1)
		_box_xf(st, mxf, lo, hi, -0.65, 0.78, -0.30, 0.30, BRICK_RED, F_BRICK, 0.41, false)
		_box_xf(st, mxf, lo - 0.06, hi + 0.06, 0.78, 0.90, -0.36, 0.36, LIMESTONE, F_STONE, 0.0, false)

	# Smooth recessed limestone name tablets on BOTH front (+Z street) & rear (-Z park) faces
	_box_xf(st, mxf, -1.96, 1.96, 0.78, 1.96, -0.37, 0.37, TABLET_CREAM, F_MATTE, 0.0, false)
	# Warm ground monument uplights on street-facing base plinth
	for lx: float in [-1.20, 1.20]:
		_box_xf(st, mxf, lx - 0.12, lx + 0.12, 0.38, 0.48, 0.40, 0.56, LAMP_WARM, F_LAMP, 0.62, false)

	var rot_se := atan2(MONUMENT_SE_OUT.x, MONUMENT_SE_OUT.y)
	_label(root, "LEGACY PARK", mxf * Vector3(0.0, 1.54, 0.40), rot_se, 3.45, Color("26201a"), heading, SIGN_FAR, 3, Color("f6efe0"))
	_label(root, "VERDAE  •  GREENVILLE, SC", mxf * Vector3(0.0, 1.04, 0.40), rot_se, 2.72, Color("5a4430"), caps, SIGN_NEAR, 2, Color("f6efe0"))
	_label(root, "LEGACY PARK", mxf * Vector3(0.0, 1.50, -0.40), rot_se + PI, 3.25, Color("26201a"), heading, SIGN_NEAR, 3, Color("f6efe0"))

	# B. Secondary NE Corner Brick-and-Limestone Sign (Rocky Slope Rd / Algonquin Trail Entry)
	var mne_y := _gy(w, MONUMENT_NE_POS)
	var mne_c := _loc(MONUMENT_NE_POS, mne_y, y_ref)
	var nxf := _sub_xf(mne_c, MONUMENT_NE_ALONG, MONUMENT_NE_OUT)
	_box_xf(st, nxf, -2.42, 2.42, -0.75, 0.34, -0.48, 0.48, LIMESTONE, F_STONE, 0.15, false)
	_box_xf(st, nxf, -1.78, 1.78, 0.34, 1.76, -0.28, 0.28, BRICK_RED, F_BRICK, 0.28, false)
	_box_xf(st, nxf, -1.88, 1.88, 1.76, 1.94, -0.36, 0.36, LIMESTONE, F_STONE, 0.0, false)
	for px: float in [-2.06, 2.06]:
		_box_xf(st, nxf, px - 0.34, px + 0.34, 0.34, 2.02, -0.36, 0.36, BRICK_DEEP, F_BRICK, 0.37, false)
		_box_xf(st, nxf, px - 0.42, px + 0.42, 2.02, 2.16, -0.44, 0.44, LIMESTONE, F_STONE, 0.0, false)
	_box_xf(st, nxf, -1.48, 1.48, 0.64, 1.54, -0.33, 0.33, TABLET_CREAM, F_MATTE, 0.0, false)
	var rot_ne := atan2(MONUMENT_NE_OUT.x, MONUMENT_NE_OUT.y)
	_label(root, "LEGACY PARK", nxf * Vector3(0.0, 1.24, 0.36), rot_ne, 2.65, Color("26201a"), heading, SIGN_FAR, 3, Color("f6efe0"))
	_label(root, "336 ROCKY SLOPE RD", nxf * Vector3(0.0, 0.84, 0.36), rot_ne, 2.15, Color("5a4430"), caps, SIGN_NEAR, 2, Color("f6efe0"))

	# C. Matching Brick-and-Limestone Gateway Piers Flanking South Promenade Crosswalk
	for pp: Vector2 in [SOUTH_PIER_W, SOUTH_PIER_E]:
		var py := _gy(w, pp)
		var pxf := _sub_xf(_loc(pp, py, y_ref), MONUMENT_SE_ALONG, MONUMENT_SE_OUT)
		_box_xf(st, pxf, -0.46, 0.46, -0.65, 0.34, -0.46, 0.46, LIMESTONE, F_STONE, 0.21, false)
		_box_xf(st, pxf, -0.38, 0.38, 0.34, 1.88, -0.38, 0.38, BRICK_RED, F_BRICK, 0.31, false)
		_box_xf(st, pxf, -0.46, 0.46, 1.88, 2.02, -0.46, 0.46, LIMESTONE, F_STONE, 0.0, false)
		_box_xf(st, pxf, -0.12, 0.12, 2.02, 2.30, -0.12, 0.12, LAMP_WARM, F_LAMP, 0.55, false)
		_box_xf(st, pxf, -0.18, 0.18, 2.30, 2.38, -0.18, 0.18, BRONZE, F_METAL, 0.0, false)


# ==============================================================================
# COMPOSITE PARK FURNITURE, PLAYGROUND & SHADE-SAIL HELPERS
# ==============================================================================

## Terrain-conforming circular mulch play pad + low perimeter timber border curb.
static func _terrain_mulch_pad(w, st: SurfaceTool, center: Vector2, radius: float, sides: int, y_ref: float) -> void:
	var c_pt := _loc(center, _gy(w, center) + 0.06, y_ref)
	var rim_in := PackedVector3Array()
	var rim_out := PackedVector3Array()
	var rim_bot := PackedVector3Array()
	for i in sides:
		var a := float(i) * TAU / float(sides)
		var d := Vector2(cos(a), sin(a))
		var p_in := center + d * radius
		var p_out := center + d * (radius + 0.24)
		var y_in := _gy(w, p_in)
		var y_out := _gy(w, p_out)
		rim_in.append(_loc(p_in, y_in + 0.06, y_ref))
		rim_out.append(_loc(p_out, maxf(y_in, y_out) + 0.14, y_ref))
		rim_bot.append(_loc(p_out, minf(y_in, y_out) - 0.32, y_ref))
	var uv2_m := Vector2(F_MATTE / 16.0, 0.0)
	for i in sides:
		var j := (i + 1) % sides
		var n_up := (rim_in[j] - c_pt).cross(rim_in[i] - c_pt).normalized()
		if n_up.y < 0.0:
			n_up = -n_up
		_tri(st, c_pt, rim_in[j], rim_in[i], n_up, MULCH_TAN, uv2_m)
		# Perimeter timber border curb (top + outer retaining skirt)
		_emit_quad(st, rim_in[i], rim_in[j], rim_out[j], rim_out[i], Vector3.UP, CEDAR_DARK, F_MATTE, 0.0)
		var n_out := Vector3((rim_out[i].x + rim_out[j].x) * 0.5 - c_pt.x, 0.0, (rim_out[i].z + rim_out[j].z) * 0.5 - c_pt.z).normalized()
		_emit_quad(st, rim_out[i], rim_out[j], rim_bot[j], rim_bot[i], n_out, CEDAR_DARK, F_MATTE, 0.0)


## Curved hyperbolic-paraboloid tensioned shade sail on 4 canted steel masts.
static func _shade_sail_quad(w, st: SurfaceTool, center: Vector2, hx: float, hz: float, yaw: float, col: Color, y_ref: float) -> void:
	var al := Vector2(cos(yaw), sin(yaw))
	var ou := Vector2(-al.y, al.x)
	var offs: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var heights: Array[float] = [3.85, 2.95, 3.85, 2.95] # Alternating high/low corners create authentic hypar saddle!
	var tips := PackedVector3Array()
	for i in 4:
		var wp: Vector2 = center + al * offs[i].x + ou * offs[i].y
		var wy := _gy(w, wp)
		var base := _loc(wp, wy - 0.35, y_ref)
		var tip := _loc(wp, wy + heights[i], y_ref)
		tips.append(tip)
		_beam_world(st, base, tip, 0.11, METAL_DARK, F_METAL)
	# 3x3 bilinear hypar surface (18 tris; double-sided via court_square.gdshader cull_disabled)
	const SEGS := 3
	for ix in SEGS:
		var u0 := float(ix) / float(SEGS)
		var u1 := float(ix + 1) / float(SEGS)
		for iz in SEGS:
			var v0 := float(iz) / float(SEGS)
			var v1 := float(iz + 1) / float(SEGS)
			var p00 := _bilerp(tips[0], tips[1], tips[2], tips[3], u0, v0)
			var p10 := _bilerp(tips[0], tips[1], tips[2], tips[3], u1, v0)
			var p11 := _bilerp(tips[0], tips[1], tips[2], tips[3], u1, v1)
			var p01 := _bilerp(tips[0], tips[1], tips[2], tips[3], u0, v1)
			var n := (p10 - p00).cross(p01 - p00).normalized()
			if n.y < 0.0:
				n = -n
			_emit_quad(st, p00, p10, p11, p01, n, col, F_MATTE, 0.0)


static func _bilerp(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float, v: float) -> Vector3:
	return a.lerp(b, u).lerp(d.lerp(c, u), v)


## Sloped playground chute slide with raised twin side rails.
static func _slide_xf(st: SurfaceTool, xf: Transform3D, top_p: Vector3, bot_p: Vector3, width: float, col: Color) -> void:
	var a := xf * top_p
	var b := xf * bot_p
	var d := (b - a).normalized()
	var side := Vector3.UP.cross(d)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized() * (width * 0.5)
	var up := d.cross(side).normalized()
	if up.y < 0.0:
		up = -up
	# Chute bed (double-sided) + raised curb rails
	_emit_quad(st, a - side, a + side, b + side, b - side, up, col, F_METAL, 0.0)
	_beam_world(st, a - side + up * 0.14, b - side + up * 0.14, 0.09, col.darkened(0.15), F_METAL)
	_beam_world(st, a + side + up * 0.14, b + side + up * 0.14, 0.09, col.darkened(0.15), F_METAL)


static func _railing_seg_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3) -> void:
	var wa := xf * a
	var wb := xf * b
	_beam_world(st, wa + Vector3.UP * 0.96, wb + Vector3.UP * 0.96, 0.085, CEDAR, F_MATTE)
	_beam_world(st, wa + Vector3.UP * 0.48, wb + Vector3.UP * 0.48, 0.06, CEDAR_DARK, F_MATTE)
	var mid := (wa + wb) * 0.5
	_beam_world(st, mid + Vector3.UP * 0.02, mid + Vector3.UP * 0.94, 0.065, CEDAR_DARK, F_MATTE)


static func _bench_xf(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float, rot_y: float) -> void:
	var bxf := xf * Transform3D(Basis(Vector3.UP, rot_y), Vector3(cx, y0, cz))
	_box_xf(st, bxf, -0.88, 0.88, 0.42, 0.49, -0.22, 0.24, CEDAR, F_MATTE, 0.0, true)
	_box_xf(st, bxf, -0.88, 0.88, 0.58, 0.88, -0.28, -0.20, CEDAR_DARK, F_MATTE, 0.0, true)
	for lx: float in [-0.72, 0.72]:
		_box_xf(st, bxf, lx - 0.04, lx + 0.04, -0.08, 0.84, -0.26, 0.22, METAL_DARK, F_METAL, 0.0, false)


static func _picnic_table_xf(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float, rot_y: float) -> void:
	var txf := xf * Transform3D(Basis(Vector3.UP, rot_y), Vector3(cx, y0, cz))
	_box_xf(st, txf, -1.10, 1.10, 0.72, 0.79, -0.42, 0.42, CEDAR, F_MATTE, 0.0, true)
	_box_xf(st, txf, -1.10, 1.10, 0.42, 0.48, -0.88, -0.58, CEDAR_DARK, F_MATTE, 0.0, true)
	_box_xf(st, txf, -1.10, 1.10, 0.42, 0.48, 0.58, 0.88, CEDAR_DARK, F_MATTE, 0.0, true)
	for lx: float in [-0.82, 0.82]:
		_box_xf(st, txf, lx - 0.045, lx + 0.045, 0.0, 0.72, -0.74, 0.74, METAL_DARK, F_METAL, 0.0, false)


# ==============================================================================
# LOW-POLY MESH PRIMITIVES (SINGLE JOINED SURFACETOOL)
# ==============================================================================

static func _spray_fin(st: SurfaceTool, c: Vector3, axis: Vector3, normal: Vector3, y0: float, y1: float, r0: float, r1: float, col: Color, seed: float) -> void:
	var bl := c - axis * r0 + Vector3.UP * y0
	var br := c + axis * r0 + Vector3.UP * y0
	var tr := c + axis * r1 + Vector3.UP * y1
	var tl := c - axis * r1 + Vector3.UP * y1
	# UV.x runs 0 -> 1 vertically so F_SPRAY glints travel upward!
	_emit_quad_uv(st, tl, tr, br, bl, normal, col, F_SPRAY, seed,
		Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), Vector2(0.0, 0.0))


static func _water_disk(st: SurfaceTool, c: Vector3, r: float, sides: int, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var p0 := c + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var uv0 := Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0))
		var uv1 := Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1))
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv2(uv2)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(c)
		st.set_uv(uv1); st.add_vertex(p1)
		st.set_uv(uv0); st.add_vertex(p0)


static func _annulus_y(st: SurfaceTool, c: Vector3, r_in: float, r_out: float, y: float, sides: int, col: Color, fin: float, seed: float) -> void:
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var i0 := c + Vector3(cos(a0) * r_in, y, sin(a0) * r_in)
		var i1 := c + Vector3(cos(a1) * r_in, y, sin(a1) * r_in)
		var o0 := c + Vector3(cos(a0) * r_out, y, sin(a0) * r_out)
		var o1 := c + Vector3(cos(a1) * r_out, y, sin(a1) * r_out)
		_emit_quad(st, i0, i1, o1, o0, Vector3.UP, col, fin, seed)


static func _prism_y(st: SurfaceTool, c: Vector3, r_bot: float, r_top: float, y0: float, y1: float, sides: int,
		col: Color, fin: float, seed: float, cap_top: bool, cap_bot: bool) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	var top_c := c + Vector3(0.0, y1, 0.0)
	var bot_c := c + Vector3(0.0, y0, 0.0)
	for i in sides:
		var a0 := float(i) * TAU / float(sides) + PI / float(sides)
		var a1 := float(i + 1) * TAU / float(sides) + PI / float(sides)
		var b0 := c + Vector3(cos(a0) * r_bot, y0, sin(a0) * r_bot)
		var b1 := c + Vector3(cos(a1) * r_bot, y0, sin(a1) * r_bot)
		var t0 := c + Vector3(cos(a0) * r_top, y1, sin(a0) * r_top)
		var t1 := c + Vector3(cos(a1) * r_top, y1, sin(a1) * r_top)
		var n := (t1 - b0).cross(b1 - b0).normalized()
		if n.dot(Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))) < 0.0:
			n = -n
		_emit_quad(st, t0, t1, b1, b0, n, col, fin, seed)
		if cap_top:
			_tri(st, top_c, t1, t0, Vector3.UP, col, uv2)
		if cap_bot:
			_tri(st, bot_c, b0, b1, Vector3.DOWN, col, uv2)


## Lean 3-sided prism strut (6 tris instead of 8) for braces, rails & masts.
static func _beam_world(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var dir := d / length
	var s1 := Vector3.UP.cross(dir)
	if s1.length_squared() < 0.001:
		s1 = Vector3.RIGHT.cross(dir)
	s1 = s1.normalized()
	var s2 := dir.cross(s1).normalized()
	var rad := thick * 0.58
	var r0 := s1 * rad
	var r1 := (-0.5 * s1 + 0.866025 * s2) * rad
	var r2 := (-0.5 * s1 - 0.866025 * s2) * rad
	var ring := [r0, r1, r2]
	for i in 3:
		var u: Vector3 = ring[i]
		var v: Vector3 = ring[(i + 1) % 3]
		var n := (u + v).normalized()
		_emit_quad(st, a + u, b + u, b + v, a + v, n, col, fin, 0.0)


static func _beam_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	_beam_world(st, xf * a, xf * b, thick, col, fin)


static func _box_axis(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		col: Color, fin: float, seed: float, cap_bot := true) -> void:
	_box_xf(st, Transform3D.IDENTITY, x0, x1, y0, y1, z0, z1, col, fin, seed, cap_bot)


static func _box_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		col: Color, fin: float, seed: float, cap_bot := true) -> void:
	var n_pz := (xf.basis * Vector3.BACK).normalized()
	var n_nz := (xf.basis * Vector3.FORWARD).normalized()
	var n_px := (xf.basis * Vector3.RIGHT).normalized()
	var n_nx := (xf.basis * Vector3.LEFT).normalized()
	var n_py := (xf.basis * Vector3.UP).normalized()
	_emit_quad(st, xf * Vector3(x0, y1, z1), xf * Vector3(x1, y1, z1), xf * Vector3(x1, y0, z1), xf * Vector3(x0, y0, z1), n_pz, col, fin, seed)
	_emit_quad(st, xf * Vector3(x1, y1, z0), xf * Vector3(x0, y1, z0), xf * Vector3(x0, y0, z0), xf * Vector3(x1, y0, z0), n_nz, col, fin, seed)
	_emit_quad(st, xf * Vector3(x1, y1, z1), xf * Vector3(x1, y1, z0), xf * Vector3(x1, y0, z0), xf * Vector3(x1, y0, z1), n_px, col, fin, seed)
	_emit_quad(st, xf * Vector3(x0, y1, z0), xf * Vector3(x0, y1, z1), xf * Vector3(x0, y0, z1), xf * Vector3(x0, y0, z0), n_nx, col, fin, seed)
	_emit_quad(st, xf * Vector3(x0, y1, z0), xf * Vector3(x1, y1, z0), xf * Vector3(x1, y1, z1), xf * Vector3(x0, y1, z1), n_py, col, fin, seed)
	if cap_bot:
		var n_ny := (xf.basis * Vector3.DOWN).normalized()
		_emit_quad(st, xf * Vector3(x0, y0, z1), xf * Vector3(x1, y0, z1), xf * Vector3(x1, y0, z0), xf * Vector3(x0, y0, z0), n_ny, col, fin, seed)


static func _quad_py_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf * Vector3(x0, y, z0), xf * Vector3(x1, y, z0), xf * Vector3(x1, y, z1), xf * Vector3(x0, y, z1), (xf.basis * Vector3.UP).normalized(), col, fin, seed)


static func _quad_pz_xf(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf * Vector3(x0, y1, z), xf * Vector3(x1, y1, z), xf * Vector3(x1, y0, z), xf * Vector3(x0, y0, z), (xf.basis * Vector3.BACK).normalized(), col, fin, seed)


static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
	_emit_quad_uv(st, tl, tr, br, bl, normal, col, fin, seed, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))


static func _emit_quad_uv(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float,
		u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(u0); st.add_vertex(tl)
	st.set_uv(u1); st.add_vertex(tr)
	st.set_uv(u2); st.add_vertex(br)
	st.set_uv(u0); st.add_vertex(tl)
	st.set_uv(u2); st.add_vertex(br)
	st.set_uv(u3); st.add_vertex(bl)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, col: Color, uv2: Vector2) -> void:
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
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
