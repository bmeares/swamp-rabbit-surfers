extends RefCounted
## Lake Conestee Nature Preserve — North Area Swamp Rabbit Trailhead & Reedy River Wetland Overlook.
## 640-acre nonprofit wildlife sanctuary along the southern Reedy River corridor
## (Greenville, SC), anchored directly at the Lake Conestee Nature Park (North Area)
## Swamp Rabbit Trailhead (`trail[62]`, `world_builder.gd` TRAILHEADS kiosk).
##
## Features:
##   1. Elevated Weathered-Cedar Wetland Boardwalk Spur & Covered Timber Observation Deck:
##      - Smoothly beveled ADA-grade cedar transition ramp branching cleanly off the
##        east edge of `trail[62]` at (3375.85, 6402.50), zero trail blocking.
##      - 16 m elevated cedar boardwalk spur extending out across the bluff drop onto
##        an 8.4 m x 9.6 m covered heavy-timber bird-blind observation pavilion with an
##        open cantilevered eastern viewing prow (out to x=3402.0) perched ~7.5 m above
##        the Reedy River wetland floodplain slope.
##      - Dynamic deep-anchored pressure-treated timber pilings (extending 1.8 m below
##        local terrain at every bent) with diagonal X-bracing, continuous 1.07 m wood
##        guardrails & ADA kick-curbs, king-post timber roof trusses, forest-green
##        standing-seam metal shelter roof with warm cedar soffit & ridge downlights,
##        3 built-in cedar viewing benches, 3 angled interpretive wildlife panels,
##        2 bronze spotting scopes, and Conestee tree-frog habitat posts.
##      - 100% smoothly walkable/rideable with continuous BoxShape3D floor, ramp & rail colliders.
##   2. Stone-and-Timber Trailhead Welcome Gateway & Monument Sign:
##      - Twin tapered stacked-fieldstone piers flanking `trail[62]` at (3373.27, 6394.00)
##        with 6.18 m clear horizontal width (>= 4.0 m) and 4.55 m vertical headroom
##        beneath a double-beam cedar timber lintel & forest-green standing-seam hood,
##        warm bronze pier lanterns, and dual-sided "CONESTEE NATURE PRESERVE /
##        REEDY RIVER WETLAND SANCTUARY" signage.
##      - Stacked-stone & cedar Trailhead Entrance Monument Sign on the west trail verge
##        at (3367.55, 6403.20) beside the "Lake Conestee" trailhead kiosk (6.7 m clear
##        of kiosk, 5.7 m clear of trail centerline) with flagstone rest pad, cedar bench,
##        and 5-loop cyclist bike rack.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophotos:
##     conestee_kiosk_2026.jpg:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9168892.849582383%2C4134891.8355896776%2C-9168552.161004081%2C4135233.8201034865&bboxSR=3857&imageSR=3857&size=1024%2C1024&format=jpg&f=image
##     conestee_kiosk_zoom_2026.jpg:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer/export?bbox=-9168819.8409311%2C4134981.001589932%2C-9168661.664383333%2C4135139.7803396545&bboxSR=3857&imageSR=3857&size=1024%2C1024&format=jpg&f=image
## - game/data/places.json ("Lake Conestee Nature Park (North Area)", c=[3358.5, 6407.1])
## - game/data/world.json (trail[62] SRT ridge corridor, river[16] Reedy River valley)
## - Conestee Nature Preserve architecture (West Bay / East Bay observation decks,
##   Shortleaf Shelter timber framing, River Entrance gateway & Audubon IBA signage)
##
## One joined indexed SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D sanctuary signage and solid BoxShape3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(3375.85, 6402.50)

const ARCH_RANGE := 850.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 160.0
const SIGN_CLOSE := 65.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Sub-structure world anchors & right-handed orthonormal horizontal frames (det = +1)
# 1. Boardwalk Spur & Covered Wetland Observation Deck (+X = East over Reedy wetland, +Z = South)
const DECK_POS := Vector2(3375.85, 6402.50)
const DECK_TRAIL_REF := Vector2(3373.30, 6402.50)
const DECK_X := Vector2(0.99820, 0.05997)
const DECK_Z := Vector2(-0.05997, 0.99820)

# 2. Stone-and-Timber Trailhead Welcome Gateway spanning trail[62] (+X = East, +Z = South)
const GATE_POS := Vector2(3373.27, 6394.00)
const GATE_X := Vector2(0.99535, -0.09632)
const GATE_Z := Vector2(0.09632, 0.99535)

# 3. Trailhead Monument Sign & Rest Pad on west verge beside kiosk (+X = North, +Z = East toward trail)
const MON_POS := Vector2(3367.55, 6403.20)
const MON_X := Vector2(0.03277, -0.99946)
const MON_Z := Vector2(0.99946, 0.03277)

# Authentic Conestee Nature Preserve palette (sRGB; court_square.gdshader squares to linear)
const STONE_WARM := Color("a89c8d")
const STONE_DARK := Color("7d7469")
const LIMESTONE := Color("dad2c3")
const CEDAR_DECK := Color("ad8358")
const CEDAR_PLANK_ALT := Color("9c734b")
const CEDAR_TIMBER := Color("8b5d36")
const CEDAR_DARK := Color("634227")
const CEDAR_SOFFIT := Color("c49b6c")
const ROOF_FOREST := Color("2e4e3c")
const ROOF_RIB := Color("213a2c")
const SIGN_GREEN := Color("203c2d")
const BRONZE_DARK := Color("3b342c")
const STEEL_DARK := Color("2d3338")
const PANEL_CREAM := Color("e6decb")
const PANEL_TEAL := Color("4f786d")
const FROG_GREEN := Color("4e7c58")
const LAMP_WARM := Color("ffe29c")
const TEXT_CREAM := Color("f7f2e3")
const TEXT_GOLD := Color("e8c468")
const TEXT_DARK := Color("1c2820")

# Ramp geometry constants (flush ADA transition from trail[62] east edge up to boardwalk deck)
const RAMP_X0 := -0.40
const RAMP_X1 := 1.80
const RAMP_DROP := 0.22
const RAMP_PITCH := 0.09967 # atan2(0.22, 2.20)

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _gy(w, p: Vector2) -> float:
	return w.ground_y(p, false, false)


static func _deck_y(w) -> float:
	return maxf(_gy(w, DECK_TRAIL_REF), _gy(w, DECK_POS)) + 0.28


static func _gate_y(w) -> float:
	var yc := _gy(w, GATE_POS)
	var yw := _gy(w, GATE_POS - GATE_X * 3.65)
	var ye := _gy(w, GATE_POS + GATE_X * 3.65)
	return maxf(yc, maxf(yw, ye)) + 0.18


static func _mon_y(w) -> float:
	return maxf(_gy(w, MON_POS + MON_Z * 0.55), _gy(w, MON_POS + MON_Z * 1.15)) + 0.06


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


## Tight tree-clearing polygons for lm_keep: clears procedural woodland trees off
## the Welcome Gateway piers, Monument Sign & kiosk apron, Boardwalk Spur &
## Observation Deck, plus a modest eastern wetland sightline fan beyond the prow.
static func clearings() -> Array[PackedVector2Array]:
	var view_fan := PackedVector2Array([
		DECK_POS + DECK_X * 24.5 - DECK_Z * 5.8,
		DECK_POS + DECK_X * 46.0 - DECK_Z * 13.5,
		DECK_POS + DECK_X * 46.0 + DECK_Z * 13.5,
		DECK_POS + DECK_X * 24.5 + DECK_Z * 5.8,
	])
	return [
		_rect_ring(GATE_POS, GATE_X, GATE_Z, -5.6, 5.6, -2.8, 2.8),    # Welcome Gateway piers & arch
		_rect_ring(MON_POS, MON_X, MON_Z, -3.7, 3.6, -2.2, 3.4),       # Monument Sign, bench & bike rack
		_rect_ring(DECK_POS, DECK_X, DECK_Z, -0.8, 16.4, -3.2, 3.2),   # Elevated cedar boardwalk spur
		_rect_ring(DECK_POS, DECK_X, DECK_Z, 15.2, 27.6, -6.2, 6.2),   # Covered wetland observation deck
		view_fan,                                                       # Panoramic Reedy wetland sightline
	]


static func _collide_box(w, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, xf.translated_local(center))


## Installs solid walkable/rideable floor, ramp, guardrail, pier, lintel, and
## monument colliders while keeping trail[62] (6.18 m clear width, 4.55 m
## headroom) and the Lake Conestee trailhead kiosk completely unobstructed.
static func reserve(w) -> void:
	# --- 1. Boardwalk Spur & Covered Observation Deck ---
	var dy := _deck_y(w)
	var dxf := _sub_xf(Vector3(DECK_POS.x, dy, DECK_POS.y), DECK_X, DECK_Z)

	# Smoothly pitched ADA entry transition ramp (flush off east edge of trail[62])
	var ramp_len := hypot_f(RAMP_X1 - RAMP_X0, RAMP_DROP) + 0.08
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(ramp_len, 0.26, 3.40)
	var ramp_mid := Vector3((RAMP_X0 + RAMP_X1) * 0.5, -RAMP_DROP * 0.5 - 0.13, 0.0)
	var ramp_xf := dxf * Transform3D(Basis(Vector3.BACK, RAMP_PITCH), ramp_mid)
	w._collide(ramp_shape, ramp_xf)

	# Continuous walkable boardwalk & observation deck floor slabs (5 cm overlap, zero seams)
	_collide_box(w, dxf, 1.75, 16.08, -0.32, 0.0, -1.70, 1.70)     # Boardwalk floor
	_collide_box(w, dxf, 16.00, 24.48, -0.32, 0.0, -4.80, 4.80)    # Main pavilion deck floor
	_collide_box(w, dxf, 24.40, 26.24, -0.32, 0.0, -2.85, 2.85)    # East viewing prow floor

	# Boardwalk left/right wood guardrails (entry mouth flares clear at x >= 1.50)
	_collide_box(w, dxf, 1.50, 16.08, 0.0, 1.10, -1.74, -1.52)
	_collide_box(w, dxf, 1.50, 16.08, 0.0, 1.10, 1.52, 1.74)

	# Observation deck perimeter rails (west return walls, north/south walls, prow cheeks & front rail)
	_collide_box(w, dxf, 15.96, 16.22, 0.0, 1.10, -4.80, -1.58)    # West return north
	_collide_box(w, dxf, 15.96, 16.22, 0.0, 1.10, 1.58, 4.80)      # West return south
	_collide_box(w, dxf, 16.00, 24.46, 0.0, 1.10, -4.82, -4.58)    # North deck rail
	_collide_box(w, dxf, 16.00, 24.46, 0.0, 1.10, 4.58, 4.82)      # South deck rail
	_collide_box(w, dxf, 24.22, 24.50, 0.0, 1.10, -4.80, -2.80)    # East shoulder north
	_collide_box(w, dxf, 24.22, 24.50, 0.0, 1.10, 2.80, 4.80)      # East shoulder south
	_collide_box(w, dxf, 24.40, 26.26, 0.0, 1.10, -2.90, -2.68)    # Prow north rail
	_collide_box(w, dxf, 24.40, 26.26, 0.0, 1.10, 2.68, 2.90)      # Prow south rail
	_collide_box(w, dxf, 26.06, 26.28, 0.0, 0.96, -2.88, 2.88)     # East viewing prow front rail

	# 6 timber pavilion columns + stone plinth bases
	for cx: float in [16.95, 20.15, 23.35]:
		for cz: float in [-4.22, 4.22]:
			_collide_box(w, dxf, cx - 0.30, cx + 0.30, 0.0, 3.45, cz - 0.30, cz + 0.30)

	# 3 built-in viewing benches & 3 interpretive wildlife lecterns
	_collide_box(w, dxf, 18.6, 21.7, 0.0, 0.86, -4.18, -3.52)      # North bench
	_collide_box(w, dxf, 18.6, 21.7, 0.0, 0.86, 3.52, 4.18)        # South bench
	_collide_box(w, dxf, 23.45, 24.15, 0.0, 0.86, -4.15, -2.95)    # NE corner bench
	_collide_box(w, dxf, 25.56, 26.08, 0.0, 1.12, -2.20, -1.10)    # North interpretive lectern
	_collide_box(w, dxf, 25.56, 26.08, 0.0, 1.12, -0.55, 0.55)     # Center interpretive lectern
	_collide_box(w, dxf, 25.56, 26.08, 0.0, 1.12, 1.10, 2.20)      # South interpretive lectern

	# Overhead pavilion pitched shelter roof slab (leaves interior 0..3.35 m completely clear)
	_collide_box(w, dxf, 16.05, 23.95, 3.35, 5.25, -4.95, 4.95)

	# --- 2. Stone-and-Timber Trailhead Welcome Gateway (6.18 m clear width, 4.55 m headroom) ---
	var gy := _gate_y(w)
	var gxf := _sub_xf(Vector3(GATE_POS.x, gy, GATE_POS.y), GATE_X, GATE_Z)
	_collide_box(w, gxf, -4.22, -3.09, -1.4, 4.65, -0.60, 0.60)    # West stacked-stone pier & post
	_collide_box(w, gxf, 3.09, 4.22, -1.4, 4.65, -0.60, 0.60)      # East stacked-stone pier & post
	_collide_box(w, gxf, -4.45, 4.45, 4.55, 6.28, -0.78, 0.78)     # High timber lintel & metal roof hood

	# --- 3. Trailhead Monument Sign, Bench & Cyclist Bike Rack (west verge beside kiosk) ---
	var my := _mon_y(w)
	var mxf := _sub_xf(Vector3(MON_POS.x, my, MON_POS.y), MON_X, MON_Z)
	_collide_box(w, mxf, -2.35, 2.35, -1.4, 2.28, -0.45, 0.45)     # Stacked-stone & timber monument
	_collide_box(w, mxf, 0.85, 2.55, 0.0, 0.88, 0.85, 1.55)        # Trailhead cedar bench
	_collide_box(w, mxf, -2.95, -1.15, 0.0, 0.92, 0.82, 1.52)      # 5-loop steel cyclist bike rack


static func build(w) -> Node3D:
	var y_ref := _deck_y(w)
	var root := Node3D.new()
	root.name = "ConesteePreserve"
	root.position = Vector3(ORIGIN.x, y_ref, ORIGIN.y)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_boardwalk_and_deck(w, st, root, y_ref)
	_build_welcome_gateway(w, st, root, y_ref)
	_build_trailhead_monument(w, st, root, y_ref)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "ConesteePreserve_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	return root


static func hypot_f(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


# ==============================================================================
# 1. ELEVATED CEDAR BOARDWALK SPUR & COVERED TIMBER WETLAND OBSERVATION DECK
# ==============================================================================

static func _build_boardwalk_and_deck(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var dy := _deck_y(w)
	var dxf := _sub_xf(_loc(DECK_POS, dy, y_ref), DECK_X, DECK_Z)

	# --- A. Flush ADA Entry Ramp & Entry Bollard Newels ---
	var ramp_len := hypot_f(RAMP_X1 - RAMP_X0, RAMP_DROP)
	var ramp_mid := Vector3((RAMP_X0 + RAMP_X1) * 0.5, -RAMP_DROP * 0.5, 0.0)
	var rxf := dxf * Transform3D(Basis(Vector3.BACK, RAMP_PITCH), ramp_mid)
	var rhl := ramp_len * 0.5 + 0.04
	_box_xf(st, rxf, -rhl, rhl, -0.16, 0.0, -1.72, 1.72, CEDAR_DECK, F_MATTE, 0.0, false)
	# Flanking low bevel wheel-curbs & stone apron footing under ramp entry
	for sz: float in [-1.66, 1.66]:
		_box_xf(st, rxf, -rhl + 0.05, rhl, 0.0, 0.09, sz - 0.07, sz + 0.07, CEDAR_TIMBER, F_MATTE, 0.0, false)
	_box_xf(st, dxf, -0.42, 1.85, -0.95, -0.18, -1.76, 1.76, STONE_DARK, F_STONE, 0.14, false)

	# --- B. Elevated Cedar Boardwalk Spur (x = 1.77..16.05, z = -1.70..+1.70) ---
	_box_xf(st, dxf, 1.77, 16.06, -0.14, 0.0, -1.70, 1.70, CEDAR_DECK, F_MATTE, 0.0, true)
	# Subtle weathered-cedar plank contrast bands across the boardwalk & border stringers
	for i in 5:
		var px0 := 2.4 + float(i) * 2.85
		_quad_up_xf(st, dxf, px0, px0 + 1.15, -1.56, 1.56, 0.005, CEDAR_PLANK_ALT, F_MATTE, 0.0)
	for sz: float in [-1.62, 1.62]:
		_box_xf(st, dxf, 1.77, 16.06, -0.40, -0.12, sz - 0.10, sz + 0.10, CEDAR_DARK, F_MATTE, 0.0, true)
		_box_xf(st, dxf, 1.60, 16.06, 0.0, 0.11, sz - 0.06, sz + 0.06, CEDAR_TIMBER, F_MATTE, 0.0, false) # ADA kick-curb

	# Boardwalk heavy timber pilings & cross-joist bents anchored 1.8 m below local terrain
	for bx: float in [2.6, 6.0, 9.4, 12.8, 16.0]:
		_box_xf(st, dxf, bx - 0.11, bx + 0.11, -0.46, -0.14, -1.82, 1.82, CEDAR_DARK, F_MATTE, 0.0, true)
		var bot_l := _piling_bottom(w, DECK_POS + DECK_X * bx - DECK_Z * 1.45, dy)
		var bot_r := _piling_bottom(w, DECK_POS + DECK_X * bx + DECK_Z * 1.45, dy)
		_box_xf(st, dxf, bx - 0.13, bx + 0.13, bot_l, -0.14, -1.58, -1.32, CEDAR_DARK, F_MATTE, 0.0, false)
		_box_xf(st, dxf, bx - 0.13, bx + 0.13, bot_r, -0.14, 1.32, 1.58, CEDAR_DARK, F_MATTE, 0.0, false)
		var drop := maxf(-bot_l, -bot_r) - 1.8
		if drop > 2.2:
			var brace_y := -minf(drop - 0.45, 3.8)
			_beam_xf(st, dxf, Vector3(bx, -0.42, -1.45), Vector3(bx, brace_y, 1.45), 0.11, CEDAR_DARK, F_MATTE)
			_beam_xf(st, dxf, Vector3(bx, -0.42, 1.45), Vector3(bx, brace_y, -1.45), 0.11, CEDAR_DARK, F_MATTE)

	# Boardwalk wood guardrails (42" height = 1.07 m) + stacked-stone entry newels at x=1.57
	for sz: float in [-1.62, 1.62]:
		_box_xf(st, dxf, 1.39, 1.77, -0.16, 1.08, sz - 0.19, sz + 0.19, STONE_WARM, F_STONE, 0.31, false)
		_box_xf(st, dxf, 1.34, 1.82, 1.08, 1.16, sz - 0.24, sz + 0.24, LIMESTONE, F_STONE, 0.0, false)
		_railing_xf(st, dxf, Vector3(1.77, 0.0, sz), Vector3(16.06, 0.0, sz), 6, 1.07)

	# --- C. Main Observation Deck (x = 16.0..24.44, z = -4.78..+4.78) & East Prow (x = 24.44..26.22, z = -2.84..+2.84) ---
	_box_xf(st, dxf, 16.00, 24.44, -0.16, 0.0, -4.78, 4.78, CEDAR_DECK, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 24.40, 26.22, -0.16, 0.0, -2.84, 2.84, CEDAR_DECK, F_MATTE, 0.0, true)
	# Subtle weathered cedar board stripes & heavy perimeter rim joists
	for i in 4:
		var px0 := 16.65 + float(i) * 2.05
		_quad_up_xf(st, dxf, px0, px0 + 0.85, -4.55, 4.55, 0.005, CEDAR_PLANK_ALT, F_MATTE, 0.0)
	_quad_up_xf(st, dxf, 24.75, 25.85, -2.65, 2.65, 0.005, CEDAR_PLANK_ALT, F_MATTE, 0.0)
	# Perimeter fascia girders under the main deck & prow
	_box_xf(st, dxf, 16.00, 24.48, -0.46, -0.14, -4.80, -4.56, CEDAR_DARK, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 16.00, 24.48, -0.46, -0.14, 4.56, 4.80, CEDAR_DARK, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 24.24, 24.48, -0.46, -0.14, -4.78, 4.78, CEDAR_DARK, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 26.00, 26.24, -0.46, -0.14, -2.86, 2.86, CEDAR_DARK, F_MATTE, 0.0, true)

	# Deep wetland foundation pilings & cross-braced bents beneath observation deck & prow
	for bx: float in [16.95, 20.15, 23.35]:
		_box_xf(st, dxf, bx - 0.12, bx + 0.12, -0.50, -0.16, -4.72, 4.72, CEDAR_DARK, F_MATTE, 0.0, true)
		var bots := []
		for bz: float in [-4.22, -1.55, 1.55, 4.22]:
			var b := _piling_bottom(w, DECK_POS + DECK_X * bx + DECK_Z * bz, dy)
			bots.append(b)
			_box_xf(st, dxf, bx - 0.14, bx + 0.14, b, -0.16, bz - 0.14, bz + 0.14, CEDAR_DARK, F_MATTE, 0.0, false)
		# Tall-bay X-bracing between outer & inner wetland pilings
		var by_n := -minf((-bots[0] - 1.8) - 0.5, 4.6)
		var by_s := -minf((-bots[3] - 1.8) - 0.5, 4.6)
		_beam_xf(st, dxf, Vector3(bx, -0.48, -4.22), Vector3(bx, by_n, -1.55), 0.12, CEDAR_DARK, F_MATTE)
		_beam_xf(st, dxf, Vector3(bx, -0.48, -1.55), Vector3(bx, by_n, -4.22), 0.12, CEDAR_DARK, F_MATTE)
		_beam_xf(st, dxf, Vector3(bx, -0.48, 1.55), Vector3(bx, by_s, 4.22), 0.12, CEDAR_DARK, F_MATTE)
		_beam_xf(st, dxf, Vector3(bx, -0.48, 4.22), Vector3(bx, by_s, 1.55), 0.12, CEDAR_DARK, F_MATTE)

	# Front viewing prow twin pilings & X-brace
	var pbot_n := _piling_bottom(w, DECK_POS + DECK_X * 25.85 - DECK_Z * 2.45, dy)
	var pbot_s := _piling_bottom(w, DECK_POS + DECK_X * 25.85 + DECK_Z * 2.45, dy)
	_box_xf(st, dxf, 25.71, 25.99, pbot_n, -0.16, -2.59, -2.31, CEDAR_DARK, F_MATTE, 0.0, false)
	_box_xf(st, dxf, 25.71, 25.99, pbot_s, -0.16, 2.31, 2.59, CEDAR_DARK, F_MATTE, 0.0, false)
	_beam_xf(st, dxf, Vector3(25.85, -0.48, -2.45), Vector3(25.85, -5.2, 2.45), 0.12, CEDAR_DARK, F_MATTE)
	_beam_xf(st, dxf, Vector3(25.85, -0.48, 2.45), Vector3(25.85, -5.2, -2.45), 0.12, CEDAR_DARK, F_MATTE)

	# --- D. Deck Perimeter Guardrails & Accessible Low-Profile Birding Prow Rail ---
	_railing_xf(st, dxf, Vector3(16.08, 0.0, -4.68), Vector3(16.08, 0.0, -1.62), 2, 1.07)
	_railing_xf(st, dxf, Vector3(16.08, 0.0, 1.62), Vector3(16.08, 0.0, 4.68), 2, 1.07)
	_railing_xf(st, dxf, Vector3(16.08, 0.0, -4.68), Vector3(24.36, 0.0, -4.68), 4, 1.07)
	_railing_xf(st, dxf, Vector3(16.08, 0.0, 4.68), Vector3(24.36, 0.0, 4.68), 4, 1.07)
	_railing_xf(st, dxf, Vector3(24.36, 0.0, -4.68), Vector3(24.36, 0.0, -2.76), 1, 1.07)
	_railing_xf(st, dxf, Vector3(24.36, 0.0, 2.76), Vector3(24.36, 0.0, 4.68), 1, 1.07)
	_railing_xf(st, dxf, Vector3(24.36, 0.0, -2.76), Vector3(26.14, 0.0, -2.76), 1, 1.07)
	_railing_xf(st, dxf, Vector3(24.36, 0.0, 2.76), Vector3(26.14, 0.0, 2.76), 1, 1.07)
	# East prow viewing rail (slightly lower 0.94 m panoramic birding shelf cap!)
	_railing_xf(st, dxf, Vector3(26.14, 0.0, -2.76), Vector3(26.14, 0.0, 2.76), 3, 0.94)
	# Authentic Conestee green tree-frog observation PVC habitat posts on prow corners
	for fz: float in [-2.76, 2.76]:
		_box_xf(st, dxf, 26.14, 26.26, 0.35, 1.48, fz - 0.06, fz + 0.06, FROG_GREEN, F_MATTE, 0.0, false)

	# --- E. Covered Heavy-Timber Viewing Pavilion Shelter (x = 16.4..23.8, z = -4.85..+4.85) ---
	var y_eave := 3.38
	var y_ridge := 5.08
	var rx0 := 16.25
	var rx1 := 23.95
	var rz0 := -4.95
	var rz1 := 4.95

	# 6 stacked-stone plinth bases + limestone caps + heavy square cedar columns + knee braces
	for cx: float in [16.95, 20.15, 23.35]:
		for cz: float in [-4.22, 4.22]:
			var sgn := -1.0 if cz < 0.0 else 1.0
			_box_xf(st, dxf, cx - 0.28, cx + 0.28, 0.0, 0.86, cz - 0.28, cz + 0.28, STONE_WARM, F_STONE, 0.23, false)
			_box_xf(st, dxf, cx - 0.33, cx + 0.33, 0.86, 0.94, cz - 0.33, cz + 0.33, LIMESTONE, F_STONE, 0.0, false)
			_box_xf(st, dxf, cx - 0.13, cx + 0.13, 0.94, y_eave + 0.05, cz - 0.13, cz + 0.13, CEDAR_TIMBER, F_MATTE, 0.0, false)
			# Inward truss knee brace
			_beam_xf(st, dxf, Vector3(cx, y_eave - 0.82, cz), Vector3(cx, y_eave - 0.06, cz - sgn * 0.85), 0.11, CEDAR_TIMBER, F_MATTE)

	# Eave tie girders & central timber ridge beam (running West-to-East along +X)
	_box_xf(st, dxf, rx0 + 0.20, rx1 - 0.20, y_eave - 0.22, y_eave + 0.04, -4.34, -4.10, CEDAR_TIMBER, F_MATTE, 0.0, true)
	_box_xf(st, dxf, rx0 + 0.20, rx1 - 0.20, y_eave - 0.22, y_eave + 0.04, 4.10, 4.34, CEDAR_TIMBER, F_MATTE, 0.0, true)
	_box_xf(st, dxf, rx0 + 0.10, rx1 - 0.10, y_ridge - 0.34, y_ridge - 0.08, -0.11, 0.11, CEDAR_TIMBER, F_MATTE, 0.0, true)

	# 3 heavy-timber king-post roof trusses (west portal gable, center bay, east wetland gable)
	for tx: float in [16.95, 20.15, 23.35]:
		_box_xf(st, dxf, tx - 0.10, tx + 0.10, y_eave - 0.16, y_eave + 0.06, -4.22, 4.22, CEDAR_TIMBER, F_MATTE, 0.0, true)
		_box_xf(st, dxf, tx - 0.09, tx + 0.09, y_eave + 0.04, y_ridge - 0.14, -0.09, 0.09, CEDAR_TIMBER, F_MATTE, 0.0, false) # King post
		_beam_xf(st, dxf, Vector3(tx, y_eave + 0.02, -4.22), Vector3(tx, y_ridge - 0.14, 0.0), 0.13, CEDAR_TIMBER, F_MATTE)
		_beam_xf(st, dxf, Vector3(tx, y_eave + 0.02, 4.22), Vector3(tx, y_ridge - 0.14, 0.0), 0.13, CEDAR_TIMBER, F_MATTE)
		# Diagonal king-post struts
		_beam_xf(st, dxf, Vector3(tx, y_eave + 0.08, 0.0), Vector3(tx, y_eave + 0.85, -1.95), 0.09, CEDAR_TIMBER, F_MATTE)
		_beam_xf(st, dxf, Vector3(tx, y_eave + 0.08, 0.0), Vector3(tx, y_eave + 0.85, 1.95), 0.09, CEDAR_TIMBER, F_MATTE)

	# Standing-seam forest-green pitched metal shelter roof + warm cedar soffit underside
	var roof_t := 0.14
	var n_north := Vector3(0.0, absf(rz0), -(y_ridge - y_eave)).normalized()
	var n_south := Vector3(0.0, rz1, (y_ridge - y_eave)).normalized()
	# North slope (top metal + warm cedar soffit)
	_quad_xf(st, dxf, Vector3(rx1, y_ridge, 0.0), Vector3(rx0, y_ridge, 0.0),
		Vector3(rx0, y_eave, rz0), Vector3(rx1, y_eave, rz0), n_north, ROOF_FOREST, F_METAL, 0.1)
	_quad_xf(st, dxf, Vector3(rx1, y_eave - roof_t, rz0), Vector3(rx0, y_eave - roof_t, rz0),
		Vector3(rx0, y_ridge - roof_t, 0.0), Vector3(rx1, y_ridge - roof_t, 0.0), -n_north, CEDAR_SOFFIT, F_MATTE, 0.0)
	# South slope (top metal + warm cedar soffit)
	_quad_xf(st, dxf, Vector3(rx0, y_ridge, 0.0), Vector3(rx1, y_ridge, 0.0),
		Vector3(rx1, y_eave, rz1), Vector3(rx0, y_eave, rz1), n_south, ROOF_FOREST, F_METAL, 0.1)
	_quad_xf(st, dxf, Vector3(rx0, y_eave - roof_t, rz1), Vector3(rx1, y_eave - roof_t, rz1),
		Vector3(rx1, y_ridge - roof_t, 0.0), Vector3(rx0, y_ridge - roof_t, 0.0), -n_south, CEDAR_SOFFIT, F_MATTE, 0.0)

	# Standing-seam roof ridge cap, crisp fascia eaves & 5 standing-seam roof ribs
	_box_xf(st, dxf, rx0 - 0.04, rx1 + 0.04, y_ridge - 0.03, y_ridge + 0.09, -0.15, 0.15, ROOF_RIB, F_METAL, 0.0, true)
	_box_xf(st, dxf, rx0 - 0.04, rx1 + 0.04, y_eave - roof_t - 0.05, y_eave + 0.04, rz0 - 0.05, rz0 + 0.08, ROOF_RIB, F_METAL, 0.0, true)
	_box_xf(st, dxf, rx0 - 0.04, rx1 + 0.04, y_eave - roof_t - 0.05, y_eave + 0.04, rz1 - 0.08, rz1 + 0.05, ROOF_RIB, F_METAL, 0.0, true)
	for i in 5:
		var rib_x := lerpf(rx0 + 0.18, rx1 - 0.18, float(i) / 4.0)
		_beam_xf(st, dxf, Vector3(rib_x, y_eave + 0.03, rz0 + 0.06), Vector3(rib_x, y_ridge + 0.03, 0.0), 0.055, ROOF_RIB, F_METAL)
		_beam_xf(st, dxf, Vector3(rib_x, y_eave + 0.03, rz1 - 0.06), Vector3(rib_x, y_ridge + 0.03, 0.0), 0.055, ROOF_RIB, F_METAL)

	# West boardwalk-entry gable fascia sign board ("REEDY WETLAND OVERLOOK")
	_box_xf(st, dxf, 16.72, 16.92, y_eave - 0.22, y_eave + 0.42, -2.55, 2.55, SIGN_GREEN, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 16.70, 16.94, y_eave + 0.40, y_eave + 0.48, -2.62, 2.62, CEDAR_TIMBER, F_MATTE, 0.0, true)
	_box_xf(st, dxf, 16.70, 16.94, y_eave - 0.28, y_eave - 0.20, -2.62, 2.62, CEDAR_TIMBER, F_MATTE, 0.0, true)

	# 3 warm timber-beam shelter downlights tucked under ridge beam
	for lx: float in [17.85, 20.15, 22.45]:
		_box_xf(st, dxf, lx - 0.12, lx + 0.12, y_ridge - 0.44, y_ridge - 0.34, -0.10, 0.10, LAMP_WARM, F_LAMP, 0.3, true)

	# --- F. Built-In Viewing Benches, Angled Interpretive Panels & Spotting Scopes ---
	# 3 cedar viewing benches (north bay, south bay, and NE corner bay facing wetland)
	_deck_bench(st, dxf, 20.15, -3.86, 2.85, 0.0)
	_deck_bench(st, dxf, 20.15, 3.86, 2.85, PI)
	_deck_bench(st, dxf, 23.80, -3.55, 1.15, -PI * 0.5)

	# 3 angled interpretive wildlife panels along the eastern viewing prow
	_interpretive_lectern(st, dxf, root, 25.82, -1.65,
		"GREAT BLUE HERON ROOKERY\n225+ Bird Species  •  Atlantic Flyway")
	_interpretive_lectern(st, dxf, root, 25.82, 0.0,
		"REEDY RIVER WETLAND SANCTUARY\n640-Acre Floodplain  •  Beaver Marsh")
	_interpretive_lectern(st, dxf, root, 25.82, 1.65,
		"WILDLIFE VIEWING DECK\nHerons, Turtles, Otters & Tree Frogs")

	# 2 mounted bronze wildlife spotting scopes at prow flanks overlooking Reedy valley
	_spotting_scope(st, dxf, 25.88, -2.42, -0.18)
	_spotting_scope(st, dxf, 25.88, 2.42, 0.18)

	# Pavilion west-facing gable sign
	_label_xf(root, dxf, "REEDY WETLAND OVERLOOK", Vector3(16.69, y_eave + 0.12, 0.0),
		Basis(Vector3.UP, -PI * 0.5), 4.55, TEXT_CREAM, FONTS.caps(), SIGN_NEAR, 5, TEXT_DARK)


static func _piling_bottom(w, world_xz: Vector2, deck_y: float) -> float:
	return (_gy(w, world_xz) - 1.85) - deck_y


static func _railing_xf(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, bays: int, height: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.05:
		return
	# Wide beveled cedar top rail + 2 horizontal mid-rails
	_beam_xf(st, xf, a + Vector3(0.0, height, 0.0), b + Vector3(0.0, height, 0.0), 0.12, CEDAR_TIMBER, F_MATTE)
	_beam_xf(st, xf, a + Vector3(0.0, height * 0.64, 0.0), b + Vector3(0.0, height * 0.64, 0.0), 0.065, CEDAR_DECK, F_MATTE)
	_beam_xf(st, xf, a + Vector3(0.0, height * 0.32, 0.0), b + Vector3(0.0, height * 0.32, 0.0), 0.065, CEDAR_DECK, F_MATTE)
	var posts := maxi(2, bays + 1)
	for i in posts:
		var p := a.lerp(b, float(i) / float(posts - 1))
		_box_xf(st, xf, p.x - 0.055, p.x + 0.055, -0.06, height - 0.02, p.z - 0.055, p.z + 0.055, CEDAR_DARK, F_MATTE, 0.0, false)


static func _deck_bench(st: SurfaceTool, parent_xf: Transform3D, cx: float, cz: float, length: float, rot_y: float) -> void:
	var bxf := parent_xf * Transform3D(Basis(Vector3.UP, rot_y), Vector3(cx, 0.0, cz))
	var hl := length * 0.5
	# Seat plank + tilted backrest plank
	_box_xf(st, bxf, -hl, hl, 0.42, 0.49, -0.22, 0.24, CEDAR_DECK, F_MATTE, 0.0, true)
	_box_xf(st, bxf, -hl, hl, 0.66, 0.86, -0.26, -0.18, CEDAR_TIMBER, F_MATTE, 0.0, true)
	# Twin heavy cedar leg brackets
	for lx: float in [-hl + 0.22, hl - 0.22]:
		_box_xf(st, bxf, lx - 0.06, lx + 0.06, 0.0, 0.44, -0.22, 0.22, CEDAR_DARK, F_MATTE, 0.0, false)
		_box_xf(st, bxf, lx - 0.05, lx + 0.05, 0.44, 0.86, -0.26, -0.18, CEDAR_DARK, F_MATTE, 0.0, false)


static func _interpretive_lectern(st: SurfaceTool, dxf: Transform3D, root: Node3D, cx: float, cz: float, text: String) -> void:
	# Twin weathered-bronze pedestal legs
	for lz: float in [-0.36, 0.36]:
		_box_xf(st, dxf, cx - 0.045, cx + 0.045, 0.0, 0.90, cz + lz - 0.045, cz + lz + 0.045, BRONZE_DARK, F_METAL, 0.0, false)
	# Slanted 40-deg bronze frame + cream wildlife graphic plaque facing West (-X) & Up
	var tilt := deg_to_rad(40.0)
	var lxf := dxf * Transform3D(Basis(Vector3.BACK, tilt), Vector3(cx, 0.94, cz))
	_box_xf(st, lxf, -0.32, 0.32, -0.04, 0.02, -0.54, 0.54, BRONZE_DARK, F_METAL, 0.0, true)
	_quad_up_xf(st, lxf, -0.27, 0.27, -0.49, 0.49, 0.025, PANEL_CREAM, F_MATTE, 0.0)
	_quad_up_xf(st, lxf, 0.14, 0.27, -0.49, 0.49, 0.028, PANEL_TEAL, F_MATTE, 0.0)
	# Crisp angled Label3D sitting 1.2 cm off the slanted plaque face
	var normal_tilt := Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -deg_to_rad(50.0))
	var lpos := Vector3(cx - sin(tilt) * 0.042, 0.94 + cos(tilt) * 0.042, cz)
	_label_xf(root, dxf, text, lpos, normal_tilt, 0.88, TEXT_DARK, FONTS.bold(), SIGN_CLOSE, 1, PANEL_CREAM)


static func _spotting_scope(st: SurfaceTool, dxf: Transform3D, cx: float, cz: float, yaw: float) -> void:
	var sxf := dxf * Transform3D(Basis(Vector3.UP, yaw), Vector3(cx, 0.0, cz))
	# Base flange + vertical steel pedestal + yoke + bronze binocular barrel pointing East (+X)
	_box_xf(st, sxf, -0.14, 0.14, 0.0, 0.06, -0.14, 0.14, STEEL_DARK, F_METAL, 0.0, false)
	_box_xf(st, sxf, -0.045, 0.045, 0.06, 1.36, -0.045, 0.045, STEEL_DARK, F_METAL, 0.0, false)
	_box_xf(st, sxf, -0.08, 0.08, 1.34, 1.44, -0.11, 0.11, BRONZE_DARK, F_METAL, 0.0, true)
	_box_xf(st, sxf, -0.22, 0.28, 1.42, 1.54, -0.10, -0.015, BRONZE_DARK, F_METAL, 0.0, true)
	_box_xf(st, sxf, -0.22, 0.28, 1.42, 1.54, 0.015, 0.10, BRONZE_DARK, F_METAL, 0.0, true)


# ==============================================================================
# 2. STONE-AND-TIMBER TRAILHEAD WELCOME GATEWAY (SPANNING TRAIL[62], 6.18 m CLEAR)
# ==============================================================================

static func _build_welcome_gateway(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var gy := _gate_y(w)
	var gxf := _sub_xf(_loc(GATE_POS, gy, y_ref), GATE_X, GATE_Z)

	# Twin flanking tapered stacked-fieldstone piers at x = +-3.65 (6.18 m clear width!)
	for side: float in [-1.0, 1.0]:
		var px := side * 3.65
		# Ground-embedded plinth & main fieldstone pier shaft
		_box_xf(st, gxf, px - 0.62, px + 0.62, -1.35, 0.65, -0.62, 0.62, STONE_DARK, F_STONE, 0.15, false)
		_box_xf(st, gxf, px - 0.56, px + 0.56, 0.65, 2.35, -0.56, 0.56, STONE_WARM, F_STONE, 0.28, false)
		# Overhanging chiseled limestone cap
		_box_xf(st, gxf, px - 0.64, px + 0.64, 2.35, 2.50, -0.64, 0.64, LIMESTONE, F_STONE, 0.0, true)
		# Heavy cedar timber column rising from stone cap to overhead lintel
		_box_xf(st, gxf, px - 0.18, px + 0.18, 2.50, 4.68, -0.18, 0.18, CEDAR_TIMBER, F_MATTE, 0.0, false)
		# Classic outer angled timber knee braces (kept strictly outside |x| >= 2.25 m!)
		_beam_xf(st, gxf, Vector3(px, 3.65, 0.0), Vector3(px - side * 1.15, 4.60, 0.0), 0.14, CEDAR_TIMBER, F_MATTE)
		# Warm bronze/copper lantern perched on the trail-facing pier cap shoulder
		var lx := px - side * 0.42
		_box_xf(st, gxf, lx - 0.11, lx + 0.11, 2.50, 2.80, -0.11, 0.11, LAMP_WARM, F_LAMP, 0.4, false)
		_box_xf(st, gxf, lx - 0.16, lx + 0.16, 2.80, 2.90, -0.16, 0.16, BRONZE_DARK, F_METAL, 0.0, true)

	# Heavy double rough-sawn cedar lintel beams & deep forest-green sign fascia (y = 4.55..5.68)
	_box_xf(st, gxf, -4.32, 4.32, 4.55, 4.82, -0.28, 0.28, CEDAR_TIMBER, F_MATTE, 0.0, true)
	_box_xf(st, gxf, -4.22, 4.22, 4.82, 5.62, -0.22, 0.22, SIGN_GREEN, F_MATTE, 0.0, true)
	_box_xf(st, gxf, -4.32, 4.32, 5.58, 5.76, -0.28, 0.28, CEDAR_TIMBER, F_MATTE, 0.0, true)

	# Shallow pitched standing-seam forest-green metal rain hood & warm cedar soffit
	var y_heave := 5.70
	var y_hridge := 6.24
	var hz := 0.82
	var hx := 4.62
	var nh_s := Vector3(0.0, hz, y_hridge - y_heave).normalized()
	var nh_n := Vector3(0.0, hz, -(y_hridge - y_heave)).normalized()
	_quad_xf(st, gxf, Vector3(-hx, y_hridge, 0.0), Vector3(hx, y_hridge, 0.0),
		Vector3(hx, y_heave, hz), Vector3(-hx, y_heave, hz), nh_s, ROOF_FOREST, F_METAL, 0.2)
	_quad_xf(st, gxf, Vector3(-hx, y_heave - 0.10, hz), Vector3(hx, y_heave - 0.10, hz),
		Vector3(hx, y_hridge - 0.10, 0.0), Vector3(-hx, y_hridge - 0.10, 0.0), -nh_s, CEDAR_SOFFIT, F_MATTE, 0.0)
	_quad_xf(st, gxf, Vector3(hx, y_hridge, 0.0), Vector3(-hx, y_hridge, 0.0),
		Vector3(-hx, y_heave, -hz), Vector3(hx, y_heave, -hz), nh_n, ROOF_FOREST, F_METAL, 0.2)
	_quad_xf(st, gxf, Vector3(hx, y_heave - 0.10, -hz), Vector3(-hx, y_heave - 0.10, -hz),
		Vector3(-hx, y_hridge - 0.10, 0.0), Vector3(hx, y_hridge - 0.10, 0.0), -nh_n, CEDAR_SOFFIT, F_MATTE, 0.0)
	_box_xf(st, gxf, -hx - 0.04, hx + 0.04, y_hridge - 0.03, y_hridge + 0.07, -0.10, 0.10, ROOF_RIB, F_METAL, 0.0, true)

	# 3 warm recessed downlights illuminating the trail portal beneath the lintel
	for lx: float in [-1.8, 0.0, 1.8]:
		_box_xf(st, gxf, lx - 0.12, lx + 0.12, 4.49, 4.56, -0.10, 0.10, LAMP_WARM, F_LAMP, 0.2, true)

	# Dual-sided carved gateway typography (North face for riders arriving from Greenville; South face for trailhead)
	_label_xf(root, gxf, "CONESTEE NATURE PRESERVE", Vector3(0.0, 5.34, -0.25),
		Basis(Vector3.UP, PI), 6.9, TEXT_CREAM, FONTS.heading(), SIGN_FAR, 6, TEXT_DARK)
	_label_xf(root, gxf, "REEDY RIVER WETLAND SANCTUARY", Vector3(0.0, 4.98, -0.25),
		Basis(Vector3.UP, PI), 5.6, TEXT_GOLD, FONTS.caps(), SIGN_NEAR, 4, TEXT_DARK)
	_label_xf(root, gxf, "CONESTEE NATURE PRESERVE", Vector3(0.0, 5.34, 0.25),
		Basis.IDENTITY, 6.9, TEXT_CREAM, FONTS.heading(), SIGN_FAR, 6, TEXT_DARK)
	_label_xf(root, gxf, "REEDY RIVER WETLAND SANCTUARY", Vector3(0.0, 4.98, 0.25),
		Basis.IDENTITY, 5.6, TEXT_GOLD, FONTS.caps(), SIGN_NEAR, 4, TEXT_DARK)


# ==============================================================================
# 3. TRAILHEAD ENTRANCE MONUMENT SIGN, REST PAD, BENCH & CYCLIST BIKE RACK
# ==============================================================================

static func _build_trailhead_monument(w, st: SurfaceTool, root: Node3D, y_ref: float) -> void:
	var my := _mon_y(w)
	var mxf := _sub_xf(_loc(MON_POS, my, y_ref), MON_X, MON_Z)

	# Flagstone trailhead plaza apron (extends gently forward toward trail, still >= 3.8 m clear of centerline)
	_box_xf(st, mxf, -3.20, 2.95, -0.90, 0.02, -0.60, 1.95, STONE_WARM, F_STONE, 0.08, false)

	# Stacked-fieldstone low wall & twin flanking pilasters
	_box_xf(st, mxf, -2.25, 2.25, -1.35, 0.68, -0.36, 0.36, STONE_DARK, F_STONE, 0.22, false)
	for side: float in [-1.0, 1.0]:
		var px := side * 1.95
		_box_xf(st, mxf, px - 0.34, px + 0.34, -1.35, 1.96, -0.40, 0.40, STONE_WARM, F_STONE, 0.38, false)
		_box_xf(st, mxf, px - 0.40, px + 0.40, 1.96, 2.06, -0.46, 0.46, LIMESTONE, F_STONE, 0.0, true)

	# Recessed forest-green carved sign tablet + heavy cedar header & forest-green rain cap
	_box_xf(st, mxf, -1.66, 1.66, 0.66, 1.82, -0.24, 0.24, SIGN_GREEN, F_MATTE, 0.0, true)
	_box_xf(st, mxf, -1.70, 1.70, 0.62, 0.72, -0.38, 0.38, LIMESTONE, F_STONE, 0.0, true)
	_box_xf(st, mxf, -2.38, 2.38, 1.82, 2.00, -0.34, 0.34, CEDAR_TIMBER, F_MATTE, 0.0, true)
	_box_xf(st, mxf, -2.52, 2.52, 2.00, 2.16, -0.48, 0.48, ROOF_FOREST, F_METAL, 0.1, true)
	_box_xf(st, mxf, -2.56, 2.56, 2.14, 2.22, -0.10, 0.10, ROOF_RIB, F_METAL, 0.0, true)

	# Front monument typography facing ESE toward Swamp Rabbit Trail & Boardwalk entry
	_label_xf(root, mxf, "CONESTEE NATURE PRESERVE", Vector3(0.0, 1.48, 0.27),
		Basis.IDENTITY, 3.05, TEXT_CREAM, FONTS.heading(), SIGN_NEAR, 5, TEXT_DARK)
	_label_xf(root, mxf, "REEDY RIVER WETLAND SANCTUARY", Vector3(0.0, 1.14, 0.27),
		Basis.IDENTITY, 2.85, TEXT_GOLD, FONTS.caps(), SIGN_NEAR, 3, TEXT_DARK)
	_label_xf(root, mxf, "640 ACRES  •  SWAMP RABBIT TRAILHEAD", Vector3(0.0, 0.86, 0.27),
		Basis.IDENTITY, 2.45, PANEL_CREAM, FONTS.bold(), SIGN_CLOSE, 2, TEXT_DARK)

	# Trailhead rest bench (north end of flagstone pad, facing trail)
	_deck_bench(st, mxf, 1.70, 1.18, 1.65, 0.0)

	# 5-loop black steel cyclist bike rack on south end of pad (>= 3.8 m clear of kiosk!)
	_box_xf(st, mxf, -2.92, -1.18, 0.02, 0.08, 0.90, 1.46, STONE_DARK, F_STONE, 0.0, false)
	for i in 5:
		var rx := lerpf(-2.76, -1.34, float(i) / 4.0)
		_box_xf(st, mxf, rx - 0.028, rx + 0.028, 0.08, 0.84, 0.94, 1.00, STEEL_DARK, F_METAL, 0.0, false)
		_box_xf(st, mxf, rx - 0.028, rx + 0.028, 0.08, 0.84, 1.36, 1.42, STEEL_DARK, F_METAL, 0.0, false)
		_box_xf(st, mxf, rx - 0.028, rx + 0.028, 0.80, 0.86, 0.94, 1.42, STEEL_DARK, F_METAL, 0.0, true)


# ==============================================================================
# LOW-LEVEL GEOMETRY & LABEL HELPERS (single SurfaceTool, right-handed normals)
# ==============================================================================

static func _label_xf(root: Node3D, xf: Transform3D, text: String, local_pos: Vector3, local_basis: Basis,
		width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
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
