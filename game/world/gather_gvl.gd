extends RefCounted
## Gather GVL (126 Augusta Street, West End, Greenville, SC).
## Stacked shipping-container food hall, open-air gabled beer-garden pavilion,
## central Astroturf courtyard, live-music stage, and elevated decks.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (gather_gvl_westend_2026.jpg)
## - OSM footprints ways 571507549, 775103428..775103431, 831329493
## - McMillan Pazdan Smith Architecture project documentation
##
## Local frame aligned to the Augusta St pavilion roof (way 831329493):
##   Local +X (ALONG) runs NNE parallel to Augusta Street (0..28.5 m).
##   Local +Z (OUT)   runs ESE toward Augusta Street (-38.1..+4.6 m).
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D signage and solid StaticBody3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-452.9, 307.8)
const ALONG := Vector2(0.539955, -0.841694)
const OUT := Vector2(0.841694, 0.539955)
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

const ARCH_RANGE := 620.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 160.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Replaced OSM footprints in buildings.json / buildings.bin (centroids)
const REPLACED_CENTERS := [
	Vector2(-466.3, 271.7), # way/571507549 north courtyard containers
	Vector2(-454.9, 301.7), # way/775103428 front-south containers
	Vector2(-472.6, 297.5), # way/775103429 SW stage/bar containers
	Vector2(-480.7, 288.2), # way/775103430 west rear containers
	Vector2(-446.4, 288.3), # way/775103431 front-north containers
	Vector2(-453.2, 290.7), # way/831329493 pavilion roof
]

# Authentic Gather GVL palette (sRGB vertex colors; court_square.gdshader squares to linear)
const CONCRETE := Color("d6d2c8")
const CONCRETE_DARK := Color("9a968e")
const CURB_CHARCOAL := Color("3e4246")
const TURF_GREEN := Color("4e9440")
const TURF_STRIPE := Color("59a148")
const PAVILION_ROOF := Color("cfd5da")
const PAVILION_RIB := Color("adb5bc")
const PAVILION_SOFFIT := Color("bcc3c9")
const STEEL_DARK := Color("2b3036")
const STEEL_MID := Color("485058")
const CEDAR_WOOD := Color("b67844")
const CEDAR_DARK := Color("88542c")
const SHOP_GLOW := Color("ffe5b4")
const GLASS_TINT := Color("8ea6b5")
const LAMP_WARM := Color("ffdf96")

# Shipping container vibrant colors
const C_NAVY := Color("264a74")
const C_TEAL := Color("26808c")
const C_CORAL := Color("c64236")
const C_YELLOW := Color("dfa82e")
const C_ORANGE := Color("d96528")
const C_GREEN := Color("336e4a")
const C_SLATE := Color("394048")
const C_WHITE := Color("e6e8ea")
const C_CRIMSON := Color("a63430")
const C_BLUE := Color("34668e")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG * x + OUT * z


static func owns_footprint(c: Vector2) -> bool:
	for p: Vector2 in REPLACED_CENTERS:
		if c.distance_squared_to(p) < 36.0:
			return true
	return Geometry2D.is_point_in_polygon(c, clearing())


static func _floor_y(w) -> float:
	var y0: float = w.ground_y(site(12.0, -8.0), false, false)
	var y1: float = w.ground_y(site(12.0, -25.0), false, false)
	var y2: float = w.ground_y(site(20.0, 0.0), false, false)
	return maxf(y0, maxf(y1, y2)) + 0.06


static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, Vector3(ORIGIN.x, _floor_y(w), ORIGIN.y))


static func clearing() -> PackedVector2Array:
	return PackedVector2Array([
		site(-7.2, 5.2),
		site(29.0, 5.2),
		site(29.0, -19.5),
		site(27.0, -19.5),
		site(27.0, -39.2),
		site(-7.2, -39.2),
	])


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	var pose := _pose(w)
	# Keep stray parked cars and props off the Augusta Street welcome frontage
	w._index_line([site(0.0, 5.0), site(26.5, 5.0)], 1.6)

	# 1. Front-south container wing (two-story)
	_solid(w, pose, 0.1, 9.25, -1.0, 3.05, -2.65, 2.75)
	_solid(w, pose, 0.1, 2.75, -1.0, 6.0, -15.05, -2.55)
	_solid(w, pose, 2.75, 6.8, 2.95, 6.0, -14.6, -2.55)

	# 2. Front-north container wing (two-story)
	_solid(w, pose, 17.3, 26.0, -1.0, 3.05, -1.1, 4.55)
	_solid(w, pose, 18.95, 26.0, -1.0, 6.0, -13.15, -1.0)
	_solid(w, pose, 18.1, 26.0, 2.95, 6.0, -1.1, 2.05)

	# 3. North courtyard container wing (two-story)
	_solid(w, pose, 23.1, 25.95, -1.0, 6.0, -38.1, -17.9)
	_solid(w, pose, 20.4, 23.15, -1.0, 3.05, -38.1, -28.0)

	# 4. West back container wing (two-story, anchored into rear slope)
	_solid(w, pose, -6.15, 11.1, -1.0, 6.05, -38.1, -35.2)
	_solid(w, pose, -6.15, -0.65, -1.0, 6.05, -35.2, -29.75)

	# 5. Southwest corner stage & bar wing
	_solid(w, pose, -6.25, 0.45, -1.0, 6.05, -26.4, -17.8)
	_solid(w, pose, 0.45, 3.2, -0.8, 0.56, -26.2, -19.2) # raised wooden stage

	# 6. Overhead gabled pavilion roof slab (keeps aerial gliders/cameras solid)
	_solid(w, pose, -0.3, 28.7, 6.3, 8.0, -19.2, 0.3)


static func build(w) -> Node3D:
	var root := Node3D.new()
	root.name = "GatherGVL"
	root.transform = _pose(w)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_plaza_and_turf(st)
	_build_containers(st)
	_build_decks_and_stairs(st)
	_build_pavilion_roof(st)
	_build_stage_and_courtyard_props(st)
	_build_entrance_marquee(st)

	var mi := MeshInstance3D.new()
	mi.name = "GatherGVL_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root)
	return root


static func _build_plaza_and_turf(st: SurfaceTool) -> void:
	# Main concrete food-hall patio under pavilion & Augusta entry
	_box(st, -0.4, 26.8, -0.7, 0.04, -19.2, 4.9, CONCRETE, F_STONE, 0.1)
	# Crisp charcoal curb along Augusta St frontage (x=9.2..17.3 entry apron stays flush!)
	_box(st, -0.4, 9.2, -0.7, 0.12, 4.55, 4.95, CURB_CHARCOAL, F_STONE, 0.2)
	_box(st, 17.3, 26.8, -0.7, 0.12, 4.55, 4.95, CURB_CHARCOAL, F_STONE, 0.2)
	# Entry welcome walkway band extending cleanly out toward Augusta sidewalk
	_box(st, 9.2, 17.3, -0.5, 0.045, 4.8, 6.2, CONCRETE_DARK, F_STONE, 0.15)

	# Courtyard perimeter concrete walkway surrounding the central green turf
	_box(st, -0.2, 23.4, -0.7, 0.04, -35.6, -19.0, CONCRETE, F_STONE, 0.12)
	# Rear concrete foundation apron beneath west/SW containers so hillside never clips inside
	_box(st, -6.5, 26.2, -0.8, 0.02, -38.4, -17.6, CONCRETE_DARK, F_STONE, 0.2)

	# Iconic bright green Astroturf central courtyard (mowed stripes!)
	var tx0 := 3.6
	var tx1 := 21.4
	var tz0 := -33.4
	var tz1 := -19.6
	var stripes := 6
	var sw := (tx1 - tx0) / float(stripes)
	for i in stripes:
		var col := TURF_GREEN if (i % 2 == 0) else TURF_STRIPE
		_quad_py(st, tx0 + sw * i, tx0 + sw * (i + 1), tz0, tz1, 0.075, col, F_MATTE, 0.0)
	# Dark charcoal steel edging border around the Astroturf lawn
	_box(st, tx0 - 0.15, tx1 + 0.15, 0.02, 0.10, tz0 - 0.15, tz0, CURB_CHARCOAL, F_METAL, 0.0)
	_box(st, tx0 - 0.15, tx1 + 0.15, 0.02, 0.10, tz1, tz1 + 0.15, CURB_CHARCOAL, F_METAL, 0.0)
	_box(st, tx0 - 0.15, tx0, 0.02, 0.10, tz0, tz1, CURB_CHARCOAL, F_METAL, 0.0)
	_box(st, tx1, tx1 + 0.15, 0.02, 0.10, tz0, tz1, CURB_CHARCOAL, F_METAL, 0.0)


static func _build_containers(st: SurfaceTool) -> void:
	# --- 1. FRONT-SOUTH WING (way 775103428) ---
	# Ground front box (Augusta St bar/vendor): Deep Navy
	_container(st, 0.2, 9.2, 0.0, 2.98, -2.6, 2.7, C_NAVY, true, false, true, false, true)
	# Ground south-flank box facing pavilion patio: Coral Red
	_container(st, 0.2, 2.7, 0.0, 2.98, -15.0, -2.6, C_CORAL, false, false, true, false, true)
	# 2nd-story front-south container: Warm Charcoal Slate (set back for Augusta terrace!)
	_container(st, 0.2, 6.8, 3.0, 5.95, -14.6, -2.6, C_SLATE, true, false, true, false, false)

	# --- 2. FRONT-NORTH WING (way 775103431) ---
	# Ground front-east box (Augusta St corner): Bright Gather Teal
	_container(st, 17.35, 25.95, 0.0, 2.98, -1.05, 4.5, C_TEAL, true, false, false, true, true)
	# Ground north-mid kitchen box facing pavilion patio: Sunflower Yellow
	_container(st, 19.0, 25.95, 0.0, 2.98, -13.1, -1.05, C_YELLOW, false, false, false, true, true)
	# 2nd-story front-north container: Crisp White with dark steel frame
	_container(st, 18.2, 25.95, 3.0, 5.95, -13.1, 2.0, C_WHITE, true, false, false, true, false)

	# --- 3. NORTH COURTYARD WING (way 571507549) ---
	# Ground courtyard box 1 (facing turf -X): Burnt Orange
	_container(st, 23.15, 25.9, 0.0, 2.98, -28.0, -17.95, C_ORANGE, false, false, false, true, true)
	# Ground courtyard box 2 (NW-most north bay): Forest Green
	_container(st, 20.45, 25.9, 0.0, 2.98, -38.05, -28.0, C_GREEN, true, false, false, true, true)
	# 2nd-story north courtyard container: Slate Blue
	_container(st, 23.15, 25.9, 3.0, 5.95, -37.5, -18.5, C_BLUE, false, false, false, true, false)

	# --- 4. WEST BACK WING (way 775103430) ---
	# Ground back wall facing turf (+Z): Barn Crimson (south half) & Charcoal Steel (north half)
	_container(st, -6.1, 2.5, -0.5, 2.98, -38.05, -35.25, C_CRIMSON, true, false, false, false, true)
	_container(st, 2.5, 11.05, 0.0, 2.98, -38.05, -35.25, C_SLATE, true, false, true, false, true)
	# West return box (partially embedded in gentle west rise): Navy
	_container(st, -6.1, -0.7, -0.5, 2.98, -35.25, -29.8, C_NAVY, false, false, true, false, true)
	# 2nd-story west back containers: Mustard Yellow & Deep Teal
	_container(st, 2.0, 10.8, 3.0, 5.98, -38.05, -35.25, C_YELLOW, true, false, true, false, false)
	_container(st, -6.0, 2.0, 3.0, 5.98, -38.05, -35.25, C_TEAL, true, false, false, false, false)
	_container(st, -6.0, -0.7, 3.0, 5.98, -35.25, -29.8, C_CORAL, false, false, true, false, false)

	# --- 5. SOUTHWEST STAGE & BAR WING (way 775103429) ---
	# Ground box behind live-music stage: Deep Navy
	_container(st, -6.2, 0.4, -0.4, 3.05, -26.35, -17.85, C_NAVY, false, false, true, false, true)
	# 2nd-story overlooking box: Vibrant Orange
	_container(st, -6.2, 1.8, 3.08, 6.02, -26.15, -18.1, C_ORANGE, true, false, true, false, false)


## Builds one shipping container with dark corner steel framing, subtle corrugated
## vertical ribs, glazed roll-up service windows or panoramic glazing, and steel awnings.
static func _container(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
		col: Color, win_pz: bool, win_nz: bool, win_px: bool, win_nx: bool, ground_shop: bool) -> void:
	# Main painted steel shell
	_box(st, x0, x1, y0, y1, z0, z1, col, F_METAL, 0.35)
	# Top & bottom steel rail trim
	var trim := STEEL_DARK
	_box(st, x0 - 0.04, x1 + 0.04, y1 - 0.14, y1 + 0.03, z0 - 0.04, z1 + 0.04, trim, F_METAL, 0.0)
	_box(st, x0 - 0.04, x1 + 0.04, maxf(0.0, y0), maxf(0.0, y0) + 0.12, z0 - 0.04, z1 + 0.04, trim, F_METAL, 0.0)

	# Corrugation shadow-rib bands on exposed long facades (lightweight: ~1 rib per 1.4 m)
	var rib_col := col.darkened(0.18)
	var dx := x1 - x0
	var dz := z1 - z0
	if dx >= 4.0:
		var n := clampi(int(dx / 1.45), 3, 7)
		for i in range(1, n):
			var rx := lerpf(x0 + 0.35, x1 - 0.35, float(i) / float(n))
			_box(st, rx - 0.045, rx + 0.045, maxf(0.14, y0 + 0.14), y1 - 0.16, z1, z1 + 0.035, rib_col, F_METAL, 0.0)
			_box(st, rx - 0.045, rx + 0.045, maxf(0.14, y0 + 0.14), y1 - 0.16, z0 - 0.035, z0, rib_col, F_METAL, 0.0)
	if dz >= 4.0:
		var n := clampi(int(dz / 1.45), 3, 8)
		for i in range(1, n):
			var rz := lerpf(z0 + 0.35, z1 - 0.35, float(i) / float(n))
			_box(st, x1, x1 + 0.035, maxf(0.14, y0 + 0.14), y1 - 0.16, rz - 0.045, rz + 0.045, rib_col, F_METAL, 0.0)
			_box(st, x0 - 0.035, x0, maxf(0.14, y0 + 0.14), y1 - 0.16, rz - 0.045, rz + 0.045, rib_col, F_METAL, 0.0)

	# Vendor serving windows / panoramic upper glazing + awnings + cedar counters
	var wy0 := (y0 + 1.05) if ground_shop else (y0 + 0.85)
	var wy1 := y1 - 0.35
	var wfin := F_SHOP if ground_shop else F_WIN
	var wcol := SHOP_GLOW if ground_shop else GLASS_TINT
	if win_pz and dx > 2.4:
		var wx0 := x0 + 0.75
		var wx1 := x1 - 0.75
		_quad_pz(st, wx0, wx1, wy0, wy1, z1 + 0.04, wcol, wfin, 0.4)
		_box(st, wx0 - 0.08, wx1 + 0.08, wy1, wy1 + 0.10, z1, z1 + 0.12, STEEL_DARK, F_METAL, 0.0)
		if ground_shop:
			_box(st, wx0 - 0.08, wx1 + 0.08, wy0 - 0.08, wy0 + 0.03, z1, z1 + 0.42, CEDAR_WOOD, F_MATTE, 0.0)
			_box(st, wx0 - 0.12, wx1 + 0.12, wy1 + 0.02, wy1 + 0.12, z1, z1 + 0.95, STEEL_MID, F_METAL, 0.0)
	if win_nz and dx > 2.4:
		var wx0 := x0 + 0.75
		var wx1 := x1 - 0.75
		_quad_nz(st, wx0, wx1, wy0, wy1, z0 - 0.04, wcol, wfin, 0.4)
	if win_px and dz > 2.4:
		var wz0 := z0 + 0.75
		var wz1 := z1 - 0.75
		_quad_px(st, x1 + 0.04, wy0, wy1, wz0, wz1, wcol, wfin, 0.4)
		_box(st, x1, x1 + 0.12, wy1, wy1 + 0.10, wz0 - 0.08, wz1 + 0.08, STEEL_DARK, F_METAL, 0.0)
		if ground_shop:
			_box(st, x1, x1 + 0.42, wy0 - 0.08, wy0 + 0.03, wz0 - 0.08, wz1 + 0.08, CEDAR_WOOD, F_MATTE, 0.0)
			_box(st, x1, x1 + 0.95, wy1 + 0.02, wy1 + 0.12, wz0 - 0.12, wz1 + 0.12, STEEL_MID, F_METAL, 0.0)
	if win_nx and dz > 2.4:
		var wz0 := z0 + 0.75
		var wz1 := z1 - 0.75
		_quad_nx(st, x0 - 0.04, wy0, wy1, wz0, wz1, wcol, wfin, 0.4)
		_box(st, x0 - 0.12, x0, wy1, wy1 + 0.10, wz0 - 0.08, wz1 + 0.08, STEEL_DARK, F_METAL, 0.0)
		if ground_shop:
			_box(st, x0 - 0.42, x0, wy0 - 0.08, wy0 + 0.03, wz0 - 0.08, wz1 + 0.08, CEDAR_WOOD, F_MATTE, 0.0)
			_box(st, x0 - 0.95, x0, wy1 + 0.02, wy1 + 0.12, wz0 - 0.12, wz1 + 0.12, STEEL_MID, F_METAL, 0.0)


static func _build_decks_and_stairs(st: SurfaceTool) -> void:
	# 2nd-story cantilevered steel walkways & balconies with black industrial guardrails
	# A. Front-south Augusta St upper terrace (atop navy box)
	_box(st, 0.2, 9.25, 2.98, 3.12, -2.6, 2.75, CONCRETE_DARK, F_STONE, 0.0)
	_railing_x(st, 0.2, 9.25, 3.12, 2.70)
	_railing_z(st, 9.20, 3.12, -2.6, 2.70)

	# B. Front-north Augusta St upper balcony (atop teal box)
	_box(st, 17.35, 25.95, 2.98, 3.12, 2.0, 4.55, CONCRETE_DARK, F_STONE, 0.0)
	_railing_x(st, 17.35, 25.95, 3.12, 4.50)
	_railing_z(st, 17.40, 3.12, -1.0, 4.50)

	# C. North courtyard upper overlook walkway (facing green turf)
	_box(st, 21.35, 23.2, 2.98, 3.14, -36.5, -18.2, STEEL_MID, F_METAL, 0.0)
	_railing_z(st, 21.40, 3.14, -36.5, -18.2)
	for cz: float in [-34.5, -28.5, -22.5, -18.5]:
		_box(st, 21.38, 21.56, 0.0, 3.0, cz - 0.09, cz + 0.09, STEEL_DARK, F_METAL, 0.0)

	# D. West rear upper overlook deck (facing green turf)
	_box(st, -0.7, 11.0, 2.98, 3.14, -35.25, -33.4, STEEL_MID, F_METAL, 0.0)
	_railing_x(st, -0.7, 11.0, 3.14, -33.45)
	for cx: float in [-0.5, 4.5, 10.6]:
		_box(st, cx - 0.09, cx + 0.09, 0.0, 3.0, -33.55, -33.38, STEEL_DARK, F_METAL, 0.0)

	# E. Exterior steel staircase descending from north courtyard walkway toward pavilion
	var steps := 10
	for i in steps:
		var t := float(i) / float(steps)
		var sy := lerpf(0.25, 2.98, t)
		var sz := lerpf(-15.0, -18.3, t)
		_box(st, 21.45, 22.95, sy - 0.06, sy + 0.04, sz - 0.16, sz + 0.16, STEEL_MID, F_METAL, 0.0)
	# Twin steel stair stringers
	_beam(st, Vector3(21.42, 0.1, -14.8), Vector3(21.42, 3.05, -18.35), 0.12, STEEL_DARK, F_METAL)
	_beam(st, Vector3(22.98, 0.1, -14.8), Vector3(22.98, 3.05, -18.35), 0.12, STEEL_DARK, F_METAL)
	_beam(st, Vector3(21.42, 1.05, -14.8), Vector3(21.42, 4.05, -18.35), 0.04, STEEL_DARK, F_METAL)


static func _railing_x(st: SurfaceTool, x0: float, x1: float, y: float, z: float) -> void:
	_box(st, x0, x1, y + 0.98, y + 1.06, z - 0.04, z + 0.04, STEEL_DARK, F_METAL, 0.0)
	_box(st, x0, x1, y + 0.50, y + 0.55, z - 0.025, z + 0.025, STEEL_MID, F_METAL, 0.0)
	var posts := maxi(2, int((x1 - x0) / 2.2) + 1)
	for i in posts:
		var px := lerpf(x0, x1, float(i) / float(posts - 1))
		_box(st, px - 0.035, px + 0.035, y, y + 1.04, z - 0.035, z + 0.035, STEEL_DARK, F_METAL, 0.0)


static func _railing_z(st: SurfaceTool, x: float, y: float, z0: float, z1: float) -> void:
	_box(st, x - 0.04, x + 0.04, y + 0.98, y + 1.06, z0, z1, STEEL_DARK, F_METAL, 0.0)
	_box(st, x - 0.025, x + 0.025, y + 0.50, y + 0.55, z0, z1, STEEL_MID, F_METAL, 0.0)
	var posts := maxi(2, int((z1 - z0) / 2.2) + 1)
	for i in posts:
		var pz := lerpf(z0, z1, float(i) / float(posts - 1))
		_box(st, x - 0.035, x + 0.035, y, y + 1.04, pz - 0.035, pz + 0.035, STEEL_DARK, F_METAL, 0.0)


## Signature open-air silver gabled pavilion roof (way 831329493: 28.5m x 19.0m).
static func _build_pavilion_roof(st: SurfaceTool) -> void:
	var x0 := -0.35
	var x1 := 28.75
	var z0 := -19.25
	var z1 := 0.30
	var zm := (z0 + z1) * 0.5 # ridge runs along X at z = -9.475
	var y_eave := 6.45
	var y_ridge := 7.95
	var thick := 0.22

	# Two sloped standing-seam roof planes (top silver, underside light steel soffit)
	var n_front := Vector3(0.0, z1 - zm, y_ridge - y_eave).normalized()
	var n_back := Vector3(0.0, -(zm - z0), y_ridge - y_eave).normalized()
	# Front slope (toward Augusta St, +Z)
	_emit_quad(st, Vector3(x0, y_ridge, zm), Vector3(x1, y_ridge, zm),
		Vector3(x1, y_eave, z1), Vector3(x0, y_eave, z1), n_front, PAVILION_ROOF, F_METAL, 0.2)
	_emit_quad(st, Vector3(x0, y_eave - thick, z1), Vector3(x1, y_eave - thick, z1),
		Vector3(x1, y_ridge - thick, zm), Vector3(x0, y_ridge - thick, zm), -n_front, PAVILION_SOFFIT, F_METAL, 0.1)
	# Back slope (toward turf courtyard, -Z)
	_emit_quad(st, Vector3(x1, y_ridge, zm), Vector3(x0, y_ridge, zm),
		Vector3(x0, y_eave, z0), Vector3(x1, y_eave, z0), n_back, PAVILION_ROOF, F_METAL, 0.2)
	_emit_quad(st, Vector3(x1, y_eave - thick, z0), Vector3(x0, y_eave - thick, z0),
		Vector3(x0, y_ridge - thick, zm), Vector3(x1, y_ridge - thick, zm), -n_back, PAVILION_SOFFIT, F_METAL, 0.1)

	# Standing-seam ridge cap + dark steel perimeter fascia
	_box(st, x0 - 0.05, x1 + 0.05, y_ridge - 0.04, y_ridge + 0.10, zm - 0.20, zm + 0.20, PAVILION_RIB, F_METAL, 0.0)
	_box(st, x0 - 0.05, x1 + 0.05, y_eave - thick - 0.12, y_eave + 0.06, z1 - 0.12, z1 + 0.06, STEEL_DARK, F_METAL, 0.0)
	_box(st, x0 - 0.05, x1 + 0.05, y_eave - thick - 0.12, y_eave + 0.06, z0 - 0.06, z0 + 0.12, STEEL_DARK, F_METAL, 0.0)

	# Gable end beams + open structural steel trusses every 7.2 m along X
	for tx: float in [0.1, 7.2, 14.2, 21.3, 28.3]:
		_beam(st, Vector3(tx, y_eave - 0.25, z0 + 0.2), Vector3(tx, y_eave - 0.25, z1 - 0.2), 0.14, STEEL_DARK, F_METAL)
		_beam(st, Vector3(tx, y_eave - 0.1, z0 + 0.2), Vector3(tx, y_ridge - 0.15, zm), 0.14, STEEL_DARK, F_METAL)
		_beam(st, Vector3(tx, y_eave - 0.1, z1 - 0.2), Vector3(tx, y_ridge - 0.15, zm), 0.14, STEEL_DARK, F_METAL)
		_beam(st, Vector3(tx, y_eave - 0.25, zm), Vector3(tx, y_ridge - 0.15, zm), 0.10, STEEL_DARK, F_METAL)
		# Standing-seam roof rib along top
		_beam(st, Vector3(tx, y_eave + 0.04, z0 + 0.1), Vector3(tx, y_ridge + 0.04, zm), 0.06, PAVILION_RIB, F_METAL)
		_beam(st, Vector3(tx, y_eave + 0.04, z1 - 0.1), Vector3(tx, y_ridge + 0.04, zm), 0.06, PAVILION_RIB, F_METAL)

	# Wide-flange dark steel perimeter columns supporting the pavilion roof (open central dining court!)
	for col_xz: Vector2 in [
		Vector2(0.15, -0.1), Vector2(9.15, -0.1), Vector2(17.4, -0.1), Vector2(28.3, -0.1),
		Vector2(0.15, -18.85), Vector2(9.15, -18.85), Vector2(17.4, -18.85), Vector2(28.3, -18.85),
	]:
		_box(st, col_xz.x - 0.14, col_xz.x + 0.14, 0.0, y_eave - 0.15, col_xz.y - 0.14, col_xz.y + 0.14, STEEL_DARK, F_METAL, 0.0)


static func _build_stage_and_courtyard_props(st: SurfaceTool) -> void:
	# Raised cedar live-music stage on SW edge of the Astroturf courtyard
	_box(st, 0.4, 3.2, -0.3, 0.54, -26.2, -19.2, CEDAR_WOOD, F_MATTE, 0.0)
	_box(st, 3.2, 3.55, 0.0, 0.28, -24.0, -21.4, CEDAR_DARK, F_MATTE, 0.0) # front stage step
	# Steel stage truss backdrop & overhead light bar
	_box(st, 0.5, 0.68, 0.54, 4.4, -26.0, -25.82, STEEL_DARK, F_METAL, 0.0)
	_box(st, 0.5, 0.68, 0.54, 4.4, -19.58, -19.4, STEEL_DARK, F_METAL, 0.0)
	_box(st, 0.5, 0.72, 4.25, 4.45, -26.0, -19.4, STEEL_DARK, F_METAL, 0.0)
	for lz: float in [-24.8, -23.3, -21.9, -20.5]:
		_box(st, 0.65, 0.85, 4.08, 4.24, lz - 0.12, lz + 0.12, LAMP_WARM, F_LAMP, 0.0)

	# Long cedar & steel communal picnic tables under the dining pavilion
	for pt: Vector2 in [
		Vector2(6.5, -6.5), Vector2(6.5, -11.5), Vector2(6.5, -16.0),
		Vector2(14.5, -6.5), Vector2(14.5, -11.5), Vector2(14.5, -16.0),
	]:
		_picnic_table(st, pt.x, pt.y)

	# Courtyard turf Adirondack / bistro tables & colorful patio umbrellas
	var umb_cols := [C_TEAL, C_CORAL, C_YELLOW, C_ORANGE]
	var umb_pts := [Vector2(8.5, -23.5), Vector2(16.0, -23.5), Vector2(8.5, -29.8), Vector2(16.0, -29.8)]
	for i in umb_pts.size():
		var p: Vector2 = umb_pts[i]
		_picnic_table(st, p.x, p.y)
		# Steel umbrella pole + low-poly square shade canopy
		_box(st, p.x - 0.04, p.x + 0.04, 0.75, 2.55, p.y - 0.04, p.y + 0.04, STEEL_DARK, F_METAL, 0.0)
		_pyramid_canopy(st, p.x, 2.35, 2.72, p.y, 1.25, umb_cols[i])

	# Festoon string-light cables & warm glowing Edison bulbs spanning the open Astroturf courtyard
	var anchors_a := [Vector3(2.8, 5.8, -19.4), Vector3(2.0, 5.6, -24.0), Vector3(2.0, 5.6, -29.5), Vector3(6.5, 5.6, -34.8)]
	var anchors_b := [Vector3(22.8, 5.8, -22.0), Vector3(22.8, 5.6, -27.0), Vector3(22.8, 5.6, -33.0), Vector3(22.8, 5.6, -19.6)]
	for idx in anchors_a.size():
		var a: Vector3 = anchors_a[idx]
		var b: Vector3 = anchors_b[idx]
		var segs := 6
		for j in segs:
			var t0 := float(j) / float(segs)
			var t1 := float(j + 1) / float(segs)
			var p0 := a.lerp(b, t0) - Vector3.UP * (0.55 * 4.0 * t0 * (1.0 - t0))
			var p1 := a.lerp(b, t1) - Vector3.UP * (0.55 * 4.0 * t1 * (1.0 - t1))
			_beam(st, p0, p1, 0.02, STEEL_DARK, F_METAL)
			if j > 0:
				_box(st, p0.x - 0.06, p0.x + 0.06, p0.y - 0.16, p0.y - 0.02, p0.z - 0.06, p0.z + 0.06, LAMP_WARM, F_LAMP, 0.0)


static func _picnic_table(st: SurfaceTool, cx: float, cz: float) -> void:
	# Tabletop (2.4 m x 0.9 m)
	_box(st, cx - 1.2, cx + 1.2, 0.72, 0.79, cz - 0.45, cz + 0.45, CEDAR_WOOD, F_MATTE, 0.0)
	# Twin benches
	_box(st, cx - 1.2, cx + 1.2, 0.42, 0.48, cz - 0.92, cz - 0.62, CEDAR_DARK, F_MATTE, 0.0)
	_box(st, cx - 1.2, cx + 1.2, 0.42, 0.48, cz + 0.62, cz + 0.92, CEDAR_DARK, F_MATTE, 0.0)
	# Steel legs
	for lx: float in [cx - 0.9, cx + 0.9]:
		_box(st, lx - 0.05, lx + 0.05, 0.04, 0.72, cz - 0.78, cz + 0.78, STEEL_DARK, F_METAL, 0.0)


static func _pyramid_canopy(st: SurfaceTool, cx: float, y_eave: float, y_top: float, cz: float, r: float, col: Color) -> void:
	var apex := Vector3(cx, y_top, cz)
	var c0 := Vector3(cx - r, y_eave, cz - r)
	var c1 := Vector3(cx + r, y_eave, cz - r)
	var c2 := Vector3(cx + r, y_eave, cz + r)
	var c3 := Vector3(cx - r, y_eave, cz + r)
	var uv2 := Vector2(F_MATTE / 16.0, 0.0)
	_tri(st, apex, c1, c0, (c1 - apex).cross(c0 - apex).normalized(), col, uv2)
	_tri(st, apex, c2, c1, (c2 - apex).cross(c1 - apex).normalized(), col, uv2)
	_tri(st, apex, c3, c2, (c3 - apex).cross(c2 - apex).normalized(), col, uv2)
	_tri(st, apex, c0, c3, (c0 - apex).cross(c3 - apex).normalized(), col, uv2)


static func _build_entrance_marquee(st: SurfaceTool) -> void:
	# Iconic charcoal-steel Augusta Street welcome portal spanning the central opening (x=9.2..17.35)
	_box(st, 9.15, 9.45, 0.0, 5.75, 2.55, 2.95, STEEL_DARK, F_METAL, 0.0)
	_box(st, 17.10, 17.40, 0.0, 5.75, 2.55, 2.95, STEEL_DARK, F_METAL, 0.0)
	# Overhead marquee sign fascia beam
	_box(st, 9.10, 17.45, 4.45, 5.75, 2.52, 2.98, STEEL_DARK, F_METAL, 0.0)
	# Warm accent cedar stripe below sign band
	_box(st, 9.25, 17.30, 4.28, 4.45, 2.58, 2.92, CEDAR_WOOD, F_MATTE, 0.0)
	# Downlights under the entrance portal
	for lx: float in [10.8, 13.25, 15.7]:
		_box(st, lx - 0.14, lx + 0.14, 4.20, 4.28, 2.66, 2.84, LAMP_WARM, F_LAMP, 0.0)


static func _build_signs(root: Node3D) -> void:
	var heading: Font = FONTS.caps()
	var body: Font = FONTS.bold()
	# Primary Augusta Street entrance marquee (front & reverse)
	_label(root, "GATHER GVL", Vector3(13.28, 5.18, 3.01), 0.0, 6.2, Color("fff8eb"), heading, SIGN_FAR, 6, Color("14181d"))
	_label(root, "FOOD HALL  •  BEER GARDEN", Vector3(13.28, 4.66, 3.01), 0.0, 4.6, Color("f2c249"), body, SIGN_NEAR, 4, Color("14181d"))
	_label(root, "GATHER GVL", Vector3(13.28, 5.12, 2.49), PI, 5.8, Color("fff8eb"), heading, SIGN_NEAR, 5, Color("14181d"))
	# Street-facing pavilion gable fascia sign
	_label(root, "126 AUGUSTA ST", Vector3(21.8, 2.62, 4.56), 0.0, 3.2, Color("fff4dc"), body, SIGN_NEAR, 4, Color("14181d"))


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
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
	_emit_quad(st, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_emit_quad(st, a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized(), col, fin, 0.0)
	_emit_quad(st, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_emit_quad(st, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


static func _box(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_pz(st, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz(st, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_px(st, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx(st, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py(st, x0, x1, z0, z1, y1, col, fin, seed)
	_quad_ny(st, x0, x1, z0, z1, y0, col, fin, seed)


static func _quad_pz(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, fin, seed)


static func _quad_nz(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, fin, seed)


static func _quad_px(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3.RIGHT, col, fin, seed)


static func _quad_nx(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, fin, seed)


static func _quad_py(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


static func _quad_ny(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.DOWN, col, fin, seed)


static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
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
