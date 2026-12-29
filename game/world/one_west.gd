extends RefCounted
## Western frontage of ONE City Plaza & pedestrian N Laurens St:
##   - 101 N Main St (Canal / former Bank of America) warm limestone podium,
##     2-story recessed spider-fitted glass atrium, Methodical Coffee Suite D
##     storefront + charred-wood copper-pipe linen banner planter, 101 N Main
##     warm-wood lobby entry, and north/south podium retail bays (dt_p0105_m0696).
##   - N Laurens parking deck brick stair/elevator tower & open-air concrete
##     deck tiers (dt_p0134_m0782).
##   - North N Laurens 1-story brick streetfront pavilion (dt_p0158_m0761).
##
## Uses the shared ONE City Plaza local axes (origin 164,-716; +u east toward
## Main St; +v south toward ONE Greenville) and court_square.gdshader so all
## masonry, glazing, metal, planters and night glow batch into one draw call.

const ORIGIN := Vector2(164.0, -716.0)
const EAST := Vector2(0.9360345, 0.3519083)
const SOUTH := Vector2(-0.3519083, 0.9360345)
const Fonts = preload("res://ui/ui_fonts.gd")
const SHADER = preload("res://world/court_square.gdshader")

const ARCH_RANGE := 240.0
const SIGN_RANGE := 88.0
const PLAZA_LIFT := 0.195  # matches one_city_plaza.gd HEIGHT (visible plaza/walk paving over terrain)

# Finishes in court_square.gdshader (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_RIBBON := 13.0

# Palette (sRGB vertex colours, squared by court_square.gdshader)
const LIMESTONE := Color("dfd8cb")
const LIMESTONE_BAND := Color("cfc6b6")
const GRANITE := Color("69655f")
const DARK_STEEL := Color("20252a")
const SILVER := Color("cdd3d8")
const COPPER := Color("b86e42")
const LEATHER := Color("784829")
const LINEN := Color("b6a48c")
const CHAR_WOOD := Color("241f1c")
const WARM_WOOD := Color("b57b47")
const OAK := Color("c7955d")
const CAFE_GLASS := Color("c9d7d9")
const LOBBY_GLASS := Color("deb27c")
const WHITE_WALL := Color("ece7dc")
const BRICK_TOWER := Color("9f5e43")
const BRICK_PAVILION := Color("a2533c")
const DECK_CONCRETE := Color("d6cfc2")
const DECK_VOID := Color("252b32")
const FOLIAGE_LIME := Color("adc040")
const FOLIAGE_DARK := Color("496b45")
const FOLIAGE_SAGE := Color("5b7d72")
const LAMP_WARM := Color("ffe2a8")
const CARD_WHITE := Color("faf6ee")

static var _mat: ShaderMaterial

static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat

static func _world_xz(u: float, v: float) -> Vector2:
	return ORIGIN + EAST * u + SOUTH * v

static func _gy(world: Node3D, u: float, v: float) -> float:
	var lift := PLAZA_LIFT if v >= -22.0 else 0.18
	return world.ground_y(_world_xz(u, v), false, false) + lift

static func build(world: Node3D) -> void:
	if world.server:
		return
	var root := Node3D.new()
	root.name = "OneCityPlazaWest"
	var basis := Basis(Vector3(EAST.x, 0.0, EAST.y), Vector3.UP, Vector3(SOUTH.x, 0.0, SOUTH.y))
	root.transform = Transform3D(basis, Vector3(ORIGIN.x, 0.0, ORIGIN.y))
	world.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Ground elevations sampled along the west frontage (every wall skirts 0.85 m below grade).
	var y_atrium := _gy(world, -20.0, 2.0)
	var y_meth := _gy(world, -20.5, -1.5)
	var y_north := _gy(world, -20.0, -12.4)
	var y_south := _gy(world, -20.0, 18.7)
	var y_tower := _gy(world, -19.2, -27.3)
	var y_pav := _gy(world, -18.7, -40.0)

	_build_101_atrium_and_methodical(st, root, world, y_meth, y_atrium)
	_build_101_podium_wings(st, y_north, y_atrium, y_south)
	_build_laurens_deck(st, y_tower, y_north)
	_build_north_pavilion(st, y_pav)

	var mi := MeshInstance3D.new()
	mi.name = "OneWestArchitecture"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	root.add_child(mi)

	# Subtle warm night pools under the recessed atrium soffit (Methodical + 101 lobby).
	for v_pool: float in [-1.5, 7.45]:
		var pxz := _world_xz(-20.8, v_pool)
		world._pool_mark(Vector3(pxz.x, y_atrium + 3.4, pxz.y))


# ---------------------------------------------------------------------------
# Zone A: 101 N Main St 2-story recessed atrium & Methodical Coffee Suite D
# ---------------------------------------------------------------------------
static func _build_101_atrium_and_methodical(st: SurfaceTool, root: Node3D, world: Node3D, y_meth: float, y_lobby: float) -> void:
	var y_bot := minf(y_meth, y_lobby) - 0.85
	var y_ceil := 31.48
	var y_top := 32.64
	var u_glass := -22.55
	var u_back := -22.92
	var v_n := -5.54
	var v_split := 2.80
	var v_s := 12.08

	# Atrium north & south limestone cheek walls (cover buried raw office grid inside recess).
	_quad_south(st, -23.16, -19.78, y_bot, y_ceil, v_n, LIMESTONE, F_STONE, 0.14)
	_quad_north(st, -23.16, -19.90, y_bot, y_ceil, v_s, LIMESTONE, F_STONE, 0.22)
	# Granite ground base plinths along cheek walls.
	_quad_south(st, -22.60, -19.76, y_bot, y_meth + 0.40, v_n + 0.03, GRANITE, F_STONE, 0.31)
	_quad_north(st, -22.60, -19.88, y_bot, y_lobby + 0.40, v_s - 0.03, GRANITE, F_STONE, 0.37)

	# Warm overhead atrium soffit + 6 recessed warm downlights.
	_quad_down(st, -23.16, -19.78, v_n, v_s, y_ceil, LIMESTONE_BAND, F_MATTE, 0.0)
	for i in 6:
		var lv := lerpf(v_n + 1.4, v_s - 1.4, float(i) / 5.0)
		_box(st, -21.25, -20.85, y_ceil - 0.05, y_ceil, lv - 0.20, lv + 0.20, LAMP_WARM, F_LAMP, 0.5)

	# Opaque dark backing slab just behind the curtain wall so raw GLB never pokes through.
	_quad_east(st, u_back, y_bot, y_ceil, v_n, v_s, DARK_STEEL, F_MATTE, 0.0)

	# --- Methodical Coffee Suite D (north half: v = -5.54 .. +2.80) ---
	var y0 := y_meth
	var y_door_top := y0 + 2.58
	var y_sign_top := y0 + 3.16
	var y_mezz_bot := y0 + 4.30
	var y_mezz_top := y0 + 4.92
	var y_upper_mid := y0 + 7.55

	# Floor kick / granite threshold along Methodical storefront.
	_box(st, u_back, u_glass + 0.09, y_bot, y0 + 0.12, v_n, v_split, GRANITE, F_STONE, 0.41)

	# 4 vertical bays across Methodical's 8.34 m frontage.
	var meth_bays := [v_n, -3.45, -1.50, 0.65, v_split]
	for i in 4:
		var va: float = meth_bays[i]
		var vb: float = meth_bays[i + 1]
		var s := 0.17 + i * 0.19
		# Lower floor-to-ceiling coffeehouse shopfront glazing (warm interior + pendant glow).
		_quad_east(st, u_glass, y0 + 0.12, y_mezz_bot, va + 0.04, vb - 0.04, CAFE_GLASS, F_SHOP, s)
		# Upper double-height mezzanine studio glazing.
		_quad_east(st, u_glass, y_mezz_top, y_upper_mid, va + 0.04, vb - 0.04, CAFE_GLASS, F_SHOP, s + 0.11)
		_quad_east(st, u_glass, y_upper_mid, y_ceil - 0.08, va + 0.04, vb - 0.04, CAFE_GLASS, F_WIN, s + 0.27)

	# Visible white mezzanine fascia band + black horizontal cable railing behind the spider glass.
	_box(st, u_glass - 0.02, u_glass + 0.05, y_mezz_bot, y_mezz_top, v_n, v_split, WHITE_WALL, F_MATTE, 0.0)
	_box(st, u_glass - 0.01, u_glass + 0.06, y_mezz_top + 0.92, y_mezz_top + 0.98, v_n, v_split, DARK_STEEL, F_METAL, 0.0)
	for r in 3:
		var ry := y_mezz_top + 0.24 + r * 0.22
		_box(st, u_glass, u_glass + 0.04, ry, ry + 0.025, v_n, v_split, DARK_STEEL, F_METAL, 0.0)

	# Two signature round light-cream structural columns flanking the Methodical entry bays.
	for vc: float in [-3.45, 0.65]:
		_oct_col(st, u_glass + 0.12, vc, y0, y_mezz_top, 0.13, WHITE_WALL, F_MATTE)

	# Black structural steel mullions, transoms, and brushed-stainless spider-clamp X-fittings.
	for vm: float in meth_bays:
		_box(st, u_glass - 0.02, u_glass + 0.11, y0, y_ceil, vm - 0.045, vm + 0.045, DARK_STEEL, F_METAL, 0.0)
	for yh: float in [y_door_top, y_sign_top, y_mezz_bot, y_mezz_top, y_upper_mid, y_ceil - 0.08]:
		_box(st, u_glass - 0.02, u_glass + 0.10, yh - 0.04, yh + 0.04, v_n, v_split, DARK_STEEL, F_METAL, 0.0)
	for vm: float in [-3.45, -1.50, 0.65]:
		for yh: float in [y_door_top, y_mezz_bot, y_upper_mid]:
			_spider_clamp(st, u_glass + 0.115, yh, vm)

	# Double brushed-aluminum glass entrance doors centered at v = -1.50 (aligned with Methodical easel!).
	var vd0 := -2.42
	var vd1 := -0.58
	var vdm := -1.50
	# Dark recessed doormat in front of entrance doors.
	_box(st, u_glass + 0.08, u_glass + 1.05, y0, y0 + 0.025, vd0 - 0.08, vd1 + 0.08, CHAR_WOOD, F_MATTE, 0.0)
	# Brushed aluminum outer jambs, center meeting stiles, top/bottom rails, and stainless pull handles.
	_box(st, u_glass + 0.03, u_glass + 0.14, y0, y_door_top, vd0 - 0.05, vd0 + 0.05, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, y0, y_door_top, vd1 - 0.05, vd1 + 0.05, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.04, u_glass + 0.14, y0, y_door_top, vdm - 0.045, vdm + 0.045, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, y_door_top - 0.10, y_door_top, vd0, vd1, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, y0 + 0.02, y0 + 0.24, vd0, vd1, SILVER, F_METAL, 0.0)
	for side: float in [-1.0, 1.0]:
		_box(st, u_glass + 0.14, u_glass + 0.21, y0 + 0.88, y0 + 1.48, vdm + side * 0.11 - 0.02, vdm + side * 0.11 + 0.02, SILVER, F_METAL, 0.0)

	# Cute cream-white "HOURS" and "OPEN" placards visible in the sidelight glass (Equip Studio photo!).
	for vcard: float in [-2.88, -0.12]:
		_box(st, u_glass + 0.05, u_glass + 0.09, y0 + 1.38, y0 + 1.68, vcard - 0.16, vcard + 0.16, CARD_WHITE, F_MATTE, 0.0)
		_box(st, u_glass + 0.08, u_glass + 0.10, y0 + 1.54, y0 + 1.62, vcard - 0.12, vcard + 0.12, DARK_STEEL, F_MATTE, 0.0)

	# Sleek dark charcoal transom sign fascia cleanly framed between the flanking columns.
	_box(st, u_glass + 0.02, u_glass + 0.18, y_door_top + 0.04, y_sign_top, -3.28, 0.28, DARK_STEEL, F_METAL, 0.0)
	_box(st, u_glass + 0.16, u_glass + 0.20, y_sign_top - 0.035, y_sign_top, -3.28, 0.28, COPPER, F_METAL, 0.0)
	_label(root, "METHODICAL COFFEE", Vector3(u_glass + 0.21, (y_door_top + 0.04 + y_sign_top) * 0.5, -1.50), PI * 0.5, 0.0041, CARD_WHITE, false, false)

	# Iconic charred-wood planter box + copper-pipe frame + hanging natural-linen Methodical banner!
	# Tucked inside the north side of the sheltered atrium recess (3.8 m north of the chalkboard easel).
	_build_methodical_banner_planter(st, root, -20.55, -3.88, _gy(world, -20.55, -3.88))

	# Flanking matte-black potted chartreuse & evergreen entry planters (Equip Studio photo).
	for vp: float in [-3.02, 0.08]:
		var py := _gy(world, -21.92, vp)
		_box(st, -22.14, -21.70, py - 0.05, py + 0.42, vp - 0.22, vp + 0.22, CHAR_WOOD, F_MATTE, 0.0)
		# Sculpted chartreuse trailing mound + tapered dark-green upright spire.
		_oct_col(st, -21.92, vp, py + 0.40, py + 0.68, 0.30, FOLIAGE_LIME, F_MATTE)
		_oct_col(st, -21.84, vp + 0.08, py + 0.52, py + 0.80, 0.22, Color("bed04a"), F_MATTE)
		_oct_col(st, -21.92, vp, py + 0.66, py + 1.18, 0.16, FOLIAGE_DARK, F_MATTE)
		_oct_col(st, -21.92, vp, py + 1.14, py + 1.50, 0.10, FOLIAGE_DARK, F_MATTE)

	# Two petite folding-wood cafe bistro tables tucked inside the sheltered atrium bay (south of doors).
	for vt: float in [0.95, 2.08]:
		var ty := _gy(world, -21.12, vt)
		_cafe_bistro(st, -21.12, vt, ty)

	# --- 101 N Main St Main Plaza Atrium Lobby (south half: v = +2.80 .. +12.08) ---
	var yl := y_lobby
	var yl_door_top := yl + 2.60
	var yl_sign_top := yl + 3.16
	var yl_mid := yl + 5.10
	var yl_upper := yl + 7.55

	# Separating vertical limestone pilaster between Methodical Coffee and 101 N Main Lobby.
	_box(st, u_back, u_glass + 0.22, y_bot, y_ceil, v_split - 0.16, v_split + 0.16, LIMESTONE, F_STONE, 0.55)
	_box(st, u_back, u_glass + 0.09, y_bot, yl + 0.12, v_split, v_s, GRANITE, F_STONE, 0.44)

	# 4 vertical bays of warm-amber 2-story atrium lobby curtain wall (Civitas WLA photo!).
	var lobby_bays := [v_split, 5.12, 7.44, 9.76, v_s]
	for i in 4:
		var va: float = lobby_bays[i]
		var vb: float = lobby_bays[i + 1]
		var s := 0.23 + i * 0.21
		_quad_east(st, u_glass, yl + 0.12, yl_mid, va + 0.04, vb - 0.04, LOBBY_GLASS, F_SHOP, s)
		_quad_east(st, u_glass, yl_mid, yl_upper, va + 0.04, vb - 0.04, LOBBY_GLASS, F_SHOP, s + 0.13)
		_quad_east(st, u_glass, yl_upper, y_ceil - 0.08, va + 0.04, vb - 0.04, CAFE_GLASS, F_WIN, s + 0.29)
		# Warm vertical honey-wood interior lobby pilasters visible behind the glass.
		var vmid := (va + vb) * 0.5
		_box(st, u_glass + 0.01, u_glass + 0.05, yl + 0.14, yl_mid, vmid - 0.12, vmid + 0.12, WARM_WOOD, F_MATTE, 0.0)

	for vm: float in lobby_bays:
		_box(st, u_glass - 0.02, u_glass + 0.11, yl, y_ceil, vm - 0.045, vm + 0.045, DARK_STEEL, F_METAL, 0.0)
	for yh: float in [yl_door_top, yl_sign_top, yl_mid, yl_upper, y_ceil - 0.08]:
		_box(st, u_glass - 0.02, u_glass + 0.10, yh - 0.04, yh + 0.04, v_split, v_s, DARK_STEEL, F_METAL, 0.0)
	for vm: float in [5.12, 7.44, 9.76]:
		for yh: float in [yl_door_top, yl_mid, yl_upper]:
			_spider_clamp(st, u_glass + 0.115, yh, vm)

	# Brushed aluminum double lobby entrance doors at v = 7.44 + "101 N MAIN" transom sign.
	var ld0 := 6.50
	var ld1 := 8.38
	var ldm := 7.44
	_box(st, u_glass + 0.08, u_glass + 1.05, yl, yl + 0.025, ld0 - 0.08, ld1 + 0.08, CHAR_WOOD, F_MATTE, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, yl, yl_door_top, ld0 - 0.05, ld0 + 0.05, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, yl, yl_door_top, ld1 - 0.05, ld1 + 0.05, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.04, u_glass + 0.14, yl, yl_door_top, ldm - 0.045, ldm + 0.045, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, yl_door_top - 0.10, yl_door_top, ld0, ld1, SILVER, F_METAL, 0.0)
	_box(st, u_glass + 0.03, u_glass + 0.14, yl + 0.02, yl + 0.22, ld0, ld1, SILVER, F_METAL, 0.0)
	for side: float in [-1.0, 1.0]:
		_box(st, u_glass + 0.14, u_glass + 0.21, yl + 0.90, yl + 1.50, ldm + side * 0.11 - 0.02, ldm + side * 0.11 + 0.02, SILVER, F_METAL, 0.0)

	_box(st, u_glass + 0.02, u_glass + 0.17, yl_door_top + 0.04, yl_sign_top, 5.85, 9.05, DARK_STEEL, F_METAL, 0.0)
	_label(root, "101 N MAIN", Vector3(u_glass + 0.20, (yl_door_top + 0.04 + yl_sign_top) * 0.5, ldm), PI * 0.5, 0.0042, CARD_WHITE, false, false)

	# Continuous limestone atrium header / spandrel beam spanning over the entire recessed bay.
	_box(st, -20.20, -19.76, y_ceil, y_top, -7.78, 14.92, LIMESTONE, F_STONE, 0.62)
	_box(st, -20.08, -19.70, y_top - 0.24, y_top + 0.04, -7.82, 14.96, LIMESTONE_BAND, F_STONE, 0.66)
	_box(st, -20.05, -19.74, y_ceil - 0.06, y_ceil + 0.04, -7.76, 14.90, DARK_STEEL, F_METAL, 0.0)


# Iconic Methodical Coffee charred-wood planter box + copper pipe frame + natural linen banner.
static func _build_methodical_banner_planter(st: SurfaceTool, root: Node3D, u: float, v: float, y: float) -> void:
	var hu := 0.27
	var hv := 0.78
	# Charred dark-wood slatted planter box seated firmly into ground.
	_box(st, u - hu, u + hu, y - 0.12, y + 0.62, v - hv, v + hv, CHAR_WOOD, F_MATTE, 0.0)
	# Subtle top wood rim & horizontal slat reveal bands.
	_box(st, u - hu - 0.02, u + hu + 0.02, y + 0.58, y + 0.64, v - hv - 0.02, v + hv + 0.02, Color("2f2925"), F_MATTE, 0.0)
	for sy: float in [y + 0.20, y + 0.40]:
		_box(st, u - hu - 0.006, u + hu + 0.006, sy, sy + 0.015, v - hv, v + hv, Color("161311"), F_MATTE, 0.0)

	# Lush golden-chartreuse sedum & blue-green ornamental grass tufts inside planter.
	_box(st, u - hu + 0.05, u + hu - 0.05, y + 0.58, y + 0.71, v - hv + 0.06, v + hv - 0.06, FOLIAGE_LIME, F_MATTE, 0.0)
	for dv: float in [-0.36, -0.12, 0.12, 0.36]:
		_oct_col(st, u, v + dv, y + 0.66, y + 0.78, 0.17, FOLIAGE_LIME, F_MATTE)
	for side: float in [-1.0, 1.0]:
		_oct_col(st, u, v + side * 0.58, y + 0.64, y + 0.88, 0.17, FOLIAGE_SAGE, F_MATTE)

	# Burnished copper-pipe H-frame rising out of planter box.
	var frame_hv := 0.60
	var y_bar := y + 1.66
	for side: float in [-1.0, 1.0]:
		_box(st, u - 0.022, u + 0.022, y + 0.56, y_bar + 0.02, v + side * frame_hv - 0.022, v + side * frame_hv + 0.022, COPPER, F_METAL, 0.0)
	_box(st, u - 0.024, u + 0.024, y_bar - 0.022, y_bar + 0.022, v - frame_hv - 0.02, v + frame_hv + 0.02, COPPER, F_METAL, 0.0)

	# Two saddle-brown leather straps suspending the natural linen canvas banner.
	for side: float in [-1.0, 1.0]:
		_box(st, u - 0.036, u + 0.036, y_bar - 0.14, y_bar + 0.035, v + side * 0.38 - 0.035, v + side * 0.38 + 0.035, LEATHER, F_MATTE, 0.0)

	# Natural-linen hanging banner panel.
	var by0 := y + 0.84
	var by1 := y_bar - 0.07
	var bhv := 0.52
	_box(st, u - 0.016, u + 0.016, by0, by1, v - bhv, v + bhv, LINEN, F_MATTE, 0.0)

	# Crisp white lettering on BOTH sides of the linen banner (east toward plaza & west toward doors).
	for dir: float in [1.0, -1.0]:
		var rot := PI * 0.5 if dir > 0.0 else -PI * 0.5
		_label(root, "M", Vector3(u + dir * 0.024, by1 - 0.17, v), rot, 0.0046, CARD_WHITE, false, false)
		_label(root, "Methodical\nCOFFEE", Vector3(u + dir * 0.024, (by0 + by1) * 0.5 - 0.10, v), rot, 0.0029, CARD_WHITE, false, false)


static func _cafe_bistro(st: SurfaceTool, u: float, v: float, y: float) -> void:
	# Petite round/octagonal dark-metal café table + two cute folding wooden chairs.
	_oct_col(st, u, v, y - 0.02, y + 0.72, 0.035, DARK_STEEL, F_METAL)
	_oct_col(st, u, v, y, y + 0.035, 0.22, DARK_STEEL, F_METAL)
	_oct_col(st, u, v, y + 0.71, y + 0.75, 0.36, OAK, F_MATTE)
	for side: float in [-1.0, 1.0]:
		var cv := v + side * 0.52
		_box(st, u - 0.18, u + 0.18, y + 0.43, y + 0.47, cv - 0.18, cv + 0.18, OAK, F_MATTE, 0.0)
		_box(st, u - 0.18, u + 0.18, y + 0.47, y + 0.82, cv + side * 0.15 - 0.02, cv + side * 0.15 + 0.02, OAK, F_MATTE, 0.0)
		for lu: float in [-0.15, 0.15]:
			for lv: float in [-0.15, 0.15]:
				_box(st, u + lu - 0.015, u + lu + 0.015, y - 0.02, y + 0.44, cv + lv - 0.015, cv + lv + 0.015, OAK, F_MATTE, 0.0)


# ---------------------------------------------------------------------------
# Zone B: 101 N Main St flanking piers, north podium wing & south cafe wing
# ---------------------------------------------------------------------------
static func _build_101_podium_wings(st: SurfaceTool, y_north: float, y_atrium: float, y_south: float) -> void:
	var y_top := 32.62

	# 1. Atrium North Pier (v = -7.78 .. -5.54) & South Pier (v = 12.08 .. 14.90).
	_clad_pier(st, -20.22, -19.76, y_atrium, y_top, -7.78, -5.54, 0.18)
	_clad_pier(st, -20.36, -19.90, y_atrium, y_top, 12.08, 14.90, 0.34)

	# 2. North Podium Wing (v = -17.18 .. -7.75, u_raw = -20.16 -> clad to -20.00).
	var yn_bot := y_north - 0.85
	_box(st, -20.60, -20.00, yn_bot, y_top, -17.18, -7.75, LIMESTONE, F_STONE, 0.47)
	_box(st, -20.64, -19.95, yn_bot, y_north + 0.44, -17.20, -7.75, GRANITE, F_STONE, 0.51)
	_box(st, -20.64, -19.92, y_top - 0.26, y_top + 0.04, -17.22, -7.74, LIMESTONE_BAND, F_STONE, 0.53)
	# Horizontal precast architectural reveal bands.
	for yh: float in [y_north + 4.10, 27.65, 30.65]:
		_box(st, -20.02, -19.94, yh - 0.10, yh + 0.10, -17.18, -7.75, LIMESTONE_BAND, F_STONE, 0.58)
	# Ground-level dark-framed retail/patio window bay (v = -15.65 .. -9.25).
	_storefront_bay(st, -19.98, y_north, y_north + 3.85, -15.65, -9.25, 3, false, CAFE_GLASS, 0.33)
	# Upper podium recessed architectural ribbon windows (y = 27.85 .. 30.45).
	_ribbon_band(st, -19.97, 27.85, 30.45, -16.10, -8.80, 3, 0.41)

	# 3. South Podium Cafe Wing ("sidewalk cafe" in Civitas photo: v = +14.88 .. +22.58).
	var ys_bot := y_south - 0.85
	_box(st, -20.72, -20.16, ys_bot, y_top, 14.88, 22.58, LIMESTONE, F_STONE, 0.67)
	_box(st, -20.76, -20.11, ys_bot, y_south + 0.44, 14.88, 22.60, GRANITE, F_STONE, 0.71)
	_box(st, -20.76, -20.08, y_top - 0.26, y_top + 0.04, 14.86, 22.62, LIMESTONE_BAND, F_STONE, 0.73)
	for yh: float in [y_south + 4.10, 27.65, 30.65]:
		_box(st, -20.18, -20.10, yh - 0.10, yh + 0.10, 14.88, 22.58, LIMESTONE_BAND, F_STONE, 0.77)
	# Ground-level dark-framed sidewalk cafe storefront + slim metal canopy awning (faces west fountain!).
	_storefront_bay(st, -20.14, y_south, y_south + 3.85, 15.65, 21.75, 3, true, CAFE_GLASS, 0.61)
	_box(st, -20.16, -19.26, y_south + 3.68, y_south + 3.82, 15.45, 21.95, DARK_STEEL, F_METAL, 0.0)
	_ribbon_band(st, -20.13, 27.85, 30.45, 15.65, 21.75, 3, 0.69)


static func _clad_pier(st: SurfaceTool, u0: float, u1: float, y_grade: float, y_top: float, v0: float, v1: float, seed: float) -> void:
	_box(st, u0, u1, y_grade - 0.85, y_top, v0, v1, LIMESTONE, F_STONE, seed)
	_box(st, u0, u1 + 0.04, y_grade - 0.85, y_grade + 0.44, v0 - 0.02, v1 + 0.02, GRANITE, F_STONE, seed + 0.07)
	for yh: float in [y_grade + 4.10, 27.65, 30.65]:
		_box(st, u1 - 0.02, u1 + 0.04, yh - 0.09, yh + 0.09, v0, v1, LIMESTONE_BAND, F_STONE, seed + 0.11)


static func _storefront_bay(st: SurfaceTool, u: float, y0: float, y1: float, v0: float, v1: float, bays: int, with_door: bool, glass: Color, seed: float) -> void:
	# Outer dark-steel frame surround & granite kickplate.
	_box(st, u - 0.04, u + 0.10, y0 - 0.10, y1 + 0.08, v0 - 0.08, v0 + 0.04, DARK_STEEL, F_METAL, 0.0)
	_box(st, u - 0.04, u + 0.10, y0 - 0.10, y1 + 0.08, v1 - 0.04, v1 + 0.08, DARK_STEEL, F_METAL, 0.0)
	_box(st, u - 0.04, u + 0.10, y1 - 0.06, y1 + 0.08, v0 - 0.08, v1 + 0.08, DARK_STEEL, F_METAL, 0.0)
	_box(st, u - 0.04, u + 0.09, y0 + 2.62, y0 + 2.72, v0, v1, DARK_STEEL, F_METAL, 0.0)
	_box(st, u - 0.04, u + 0.08, y0 - 0.10, y0 + 0.44, v0, v1, GRANITE, F_STONE, seed)
	for i in bays:
		var va := lerpf(v0, v1, float(i) / float(bays))
		var vb := lerpf(v0, v1, float(i + 1) / float(bays))
		if i > 0:
			_box(st, u - 0.02, u + 0.09, y0, y1, va - 0.04, va + 0.04, DARK_STEEL, F_METAL, 0.0)
		var is_door := with_door and i == 1
		var gbot := y0 + 0.06 if is_door else y0 + 0.44
		_quad_east(st, u + 0.03, gbot, y0 + 2.62, va + 0.04, vb - 0.04, glass, F_SHOP, seed + i * 0.17)
		_quad_east(st, u + 0.03, y0 + 2.72, y1 - 0.06, va + 0.04, vb - 0.04, glass, F_WIN, seed + i * 0.17 + 0.09)
		if is_door:
			var vm := (va + vb) * 0.5
			_box(st, u + 0.03, u + 0.10, y0, y0 + 2.62, vm - 0.035, vm + 0.035, SILVER, F_METAL, 0.0)
			_box(st, u + 0.08, u + 0.15, y0 + 0.90, y0 + 1.42, vm - 0.12, vm - 0.08, SILVER, F_METAL, 0.0)
			_box(st, u + 0.08, u + 0.15, y0 + 0.90, y0 + 1.42, vm + 0.08, vm + 0.12, SILVER, F_METAL, 0.0)


static func _ribbon_band(st: SurfaceTool, u: float, y0: float, y1: float, v0: float, v1: float, bays: int, seed: float) -> void:
	_box(st, u - 0.02, u + 0.09, y0 - 0.08, y0, v0 - 0.06, v1 + 0.06, LIMESTONE_BAND, F_STONE, seed)
	_box(st, u - 0.02, u + 0.09, y1, y1 + 0.08, v0 - 0.06, v1 + 0.06, DARK_STEEL, F_METAL, 0.0)
	for i in bays:
		var va := lerpf(v0, v1, float(i) / float(bays))
		var vb := lerpf(v0, v1, float(i + 1) / float(bays))
		_quad_east(st, u + 0.02, y0, y1, va + 0.05, vb - 0.05, CAFE_GLASS, F_RIBBON, seed + i * 0.21)
		_box(st, u - 0.02, u + 0.08, y0, y1, va - 0.04, va + 0.04, DARK_STEEL, F_METAL, 0.0)
	_box(st, u - 0.02, u + 0.08, y0, y1, v1 - 0.04, v1 + 0.04, DARK_STEEL, F_METAL, 0.0)


# ---------------------------------------------------------------------------
# Zone C: N Laurens Parking Deck & Brick Stair/Elevator Tower (dt_p0134_m0782)
# ---------------------------------------------------------------------------
static func _build_laurens_deck(st: SurfaceTool, y_tower: float, y_north: float) -> void:
	var y_base := minf(y_tower, y_north) - 0.85

	# 1. Projecting Warm Brick Stair & Elevator Tower (v = -31.12 .. -23.48, u = -25.00 .. -19.24).
	var yt_top := 47.24
	_box(st, -25.00, -19.24, y_base, yt_top, -31.12, -23.48, BRICK_TOWER, F_BRICK, 0.29)
	_box(st, -25.02, -19.18, y_base, y_tower + 0.45, -31.14, -23.46, GRANITE, F_STONE, 0.33)
	# Cream limestone horizontal belt courses & parapet coping matching Greenville downtown decks.
	for yb: float in [y_tower + 3.45, 29.0, 34.5, 40.0, 45.2]:
		_box(st, -25.04, -19.16, yb - 0.14, yb + 0.14, -31.16, -23.44, LIMESTONE, F_STONE, 0.39)
	_box(st, -25.08, -19.14, yt_top - 0.30, yt_top + 0.06, -31.18, -23.42, LIMESTONE_BAND, F_STONE, 0.42)

	# Tall vertical frosted stairwell glass slit facing N Laurens (east face).
	_box(st, -19.26, -19.18, y_tower + 3.55, 44.85, -28.08, -26.52, DARK_STEEL, F_METAL, 0.0)
	for fl in 10:
		var ya := lerpf(y_tower + 3.65, 44.75, float(fl) / 10.0)
		var yb := lerpf(y_tower + 3.65, 44.75, float(fl + 1) / 10.0)
		_quad_east(st, -19.15, ya + 0.06, yb - 0.06, -27.98, -26.62, CAFE_GLASS, F_WIN, 0.15 + fl * 0.08)

	# Ground-floor pedestrian garage entry door + sleek steel canopy on N Laurens.
	_box(st, -19.26, -19.18, y_tower - 0.10, y_tower + 2.72, -28.32, -26.28, DARK_STEEL, F_METAL, 0.0)
	_quad_east(st, -19.15, y_tower + 0.05, y_tower + 2.60, -28.20, -26.40, CAFE_GLASS, F_SHOP, 0.52)
	_box(st, -19.18, -19.10, y_tower, y_tower + 2.62, -27.34, -27.26, SILVER, F_METAL, 0.0)
	for side: float in [-1.0, 1.0]:
		_box(st, -19.12, -19.06, y_tower + 0.88, y_tower + 1.44, -27.30 + side * 0.12 - 0.02, -27.30 + side * 0.12 + 0.02, SILVER, F_METAL, 0.0)
	_box(st, -19.24, -18.42, y_tower + 2.74, y_tower + 2.88, -28.55, -26.05, DARK_STEEL, F_METAL, 0.0)
	_box(st, -19.18, -19.06, y_tower + 2.15, y_tower + 2.45, -28.60, -28.44, LAMP_WARM, F_LAMP, 0.6)
	_box(st, -19.18, -19.06, y_tower + 2.15, y_tower + 2.45, -26.16, -26.00, LAMP_WARM, F_LAMP, 0.6)

	# 2. Open-Air Multi-Deck Concrete Parking Garage (visible right behind 101 N Main in Civitas photo!).
	# South-east stepped bays + north N Laurens facade.
	_parking_deck_face(st, -24.84, y_tower, 43.34, -23.76, -20.72, 1)
	_parking_deck_face(st, -27.36, y_north, 43.34, -20.44, -15.68, 1)
	_parking_deck_face(st, -24.33, y_tower, 43.34, -47.80, -31.08, 4)


static func _parking_deck_face(st: SurfaceTool, u: float, y_grade: float, y_top: float, v0: float, v1: float, bays: int) -> void:
	var floor_h := 3.25
	var y_start := y_grade - 0.15
	# Recessed dark open-deck interior backdrop.
	_quad_east(st, u - 0.08, y_grade - 0.85, y_top, v0, v1, DECK_VOID, F_MATTE, 0.0)
	# 6 horizontal precast concrete spandrel tiers + subtle warm interior deck light strips!
	var y_cur := y_start
	var level := 0
	while y_cur < y_top - 1.2:
		var y_sp := minf(y_cur + 1.24, y_top)
		_box(st, u - 0.12, u + 0.08, y_cur, y_sp, v0, v1, DECK_CONCRETE, F_STONE, 0.25 + level * 0.11)
		# Warm linear garage ceiling light tucked under the slab above (exact glow seen in Civitas photo!).
		var y_next := y_cur + floor_h
		if y_next < y_top - 0.6:
			_box(st, u - 0.07, u - 0.01, y_next - 0.14, y_next - 0.03, v0 + 0.35, v1 - 0.35, LAMP_WARM, F_LAMP, 0.5)
		y_cur = y_next
		level += 1
	# Top parapet wall.
	_box(st, u - 0.12, u + 0.10, maxf(y_top - 1.35, y_start), y_top, v0, v1, DECK_CONCRETE, F_STONE, 0.81)
	# Vertical concrete structural piers dividing the open bays.
	for i in bays + 1:
		var vp := lerpf(v0, v1, float(i) / float(bays))
		_box(st, u - 0.10, u + 0.14, y_grade - 0.85, y_top + 0.04, vp - 0.24, vp + 0.24, DECK_CONCRETE, F_STONE, 0.37)


# ---------------------------------------------------------------------------
# Zone D: North N Laurens 1-Story Brick Pavilion (dt_p0158_m0761)
# ---------------------------------------------------------------------------
static func _build_north_pavilion(st: SurfaceTool, y_pav: float) -> void:
	var y_bot := y_pav - 0.85
	var y_top := 25.24
	var y_mid_top := 24.78

	# Exact 3-bay stepped brick cladding hugging dt_p0158_m0761's footprint.
	# South bay: v = -37.50 .. -31.92, u_east = -18.68
	_box(st, -19.60, -18.68, y_bot, y_top, -37.50, -31.92, BRICK_PAVILION, F_BRICK, 0.19)
	_box(st, -19.64, -18.62, y_bot, y_pav + 0.46, -37.54, -31.88, LIMESTONE_BAND, F_STONE, 0.23)
	_box(st, -19.64, -18.58, y_top - 0.30, y_top + 0.05, -37.54, -31.88, LIMESTONE, F_STONE, 0.27)
	_pavilion_window(st, -18.66, y_pav, -36.85, -32.60, 0.24)

	# Center recessed entry bay: v = -42.20 .. -37.48, u_east = -19.34
	_box(st, -19.95, -19.34, y_bot, y_mid_top, -42.20, -37.48, BRICK_PAVILION, F_BRICK, 0.43)
	_box(st, -19.95, -19.28, y_bot, y_pav + 0.46, -42.20, -37.48, LIMESTONE_BAND, F_STONE, 0.47)
	_box(st, -19.95, -19.24, y_mid_top - 0.26, y_mid_top + 0.05, -42.20, -37.48, LIMESTONE, F_STONE, 0.51)
	# Recessed double glass entry doors + transom + warm brass sconces.
	_box(st, -19.36, -19.27, y_pav - 0.10, y_pav + 2.88, -40.82, -38.86, DARK_STEEL, F_METAL, 0.0)
	_quad_east(st, -19.24, y_pav + 0.04, y_pav + 2.40, -40.72, -38.96, CAFE_GLASS, F_SHOP, 0.63)
	_quad_east(st, -19.24, y_pav + 2.48, y_pav + 2.80, -40.72, -38.96, CAFE_GLASS, F_WIN, 0.69)
	_box(st, -19.26, -19.19, y_pav, y_pav + 2.42, -39.88, -39.80, SILVER, F_METAL, 0.0)
	_box(st, -19.34, -18.78, y_pav + 2.90, y_pav + 3.02, -41.05, -38.63, DARK_STEEL, F_METAL, 0.0)
	for vs: float in [-41.22, -38.46]:
		_box(st, -19.34, -19.22, y_pav + 1.88, y_pav + 2.18, vs - 0.08, vs + 0.08, LAMP_WARM, F_LAMP, 0.5)

	# North bay: v = -47.74 .. -42.16, u_east = -18.44
	_box(st, -19.60, -18.44, y_bot, y_top, -47.74, -42.16, BRICK_PAVILION, F_BRICK, 0.71)
	_box(st, -19.64, -18.38, y_bot, y_pav + 0.46, -47.78, -42.12, LIMESTONE_BAND, F_STONE, 0.75)
	_box(st, -19.64, -18.34, y_top - 0.30, y_top + 0.05, -47.78, -42.12, LIMESTONE, F_STONE, 0.79)
	_pavilion_window(st, -18.42, y_pav, -47.05, -42.85, 0.78)


static func _pavilion_window(st: SurfaceTool, u: float, y_pav: float, v0: float, v1: float, seed: float) -> void:
	var wy0 := y_pav + 0.68
	var wy1 := y_pav + 2.74
	# Limestone sill & lintel + dark bronze shopfront frame + slim metal brow canopy.
	_box(st, u - 0.02, u + 0.12, wy0 - 0.14, wy0, v0 - 0.12, v1 + 0.12, LIMESTONE, F_STONE, seed)
	_box(st, u - 0.02, u + 0.10, wy1, wy1 + 0.16, v0 - 0.12, v1 + 0.12, LIMESTONE, F_STONE, seed + 0.04)
	_box(st, u - 0.02, u + 0.05, wy0, wy1, v0 - 0.06, v1 + 0.06, DARK_STEEL, F_METAL, 0.0)
	var vm := (v0 + v1) * 0.5
	_quad_east(st, u + 0.08, wy0 + 0.06, wy1 - 0.06, v0 + 0.05, vm - 0.04, CAFE_GLASS, F_SHOP, seed)
	_quad_east(st, u + 0.08, wy0 + 0.06, wy1 - 0.06, vm + 0.04, v1 - 0.05, CAFE_GLASS, F_SHOP, seed + 0.15)
	_box(st, u + 0.04, u + 0.10, wy0, wy1, vm - 0.04, vm + 0.04, DARK_STEEL, F_METAL, 0.0)
	_box(st, u, u + 0.56, wy1 + 0.18, wy1 + 0.28, v0 - 0.16, v1 + 0.16, DARK_STEEL, F_METAL, 0.0)


# ---------------------------------------------------------------------------
# Geometry helpers (clean outward normals + court_square UV / UV2 encoding)
# ---------------------------------------------------------------------------
static func _spider_clamp(st: SurfaceTool, u: float, y: float, v: float) -> void:
	_box(st, u - 0.02, u + 0.025, y - 0.025, y + 0.025, v - 0.11, v + 0.11, SILVER, F_METAL, 0.0)
	_box(st, u - 0.02, u + 0.025, y - 0.11, y + 0.11, v - 0.025, v + 0.025, SILVER, F_METAL, 0.0)


static func _oct_col(st: SurfaceTool, cu: float, cv: float, y0: float, y1: float, r: float, col: Color, fin: float) -> void:
	var n := 8
	for i in n:
		var a0 := float(i) * TAU / float(n)
		var a1 := float(i + 1) * TAU / float(n)
		var p0 := Vector3(cu + cos(a0) * r, y0, cv + sin(a0) * r)
		var p1 := Vector3(cu + cos(a1) * r, y0, cv + sin(a1) * r)
		var p2 := Vector3(cu + cos(a1) * r, y1, cv + sin(a1) * r)
		var p3 := Vector3(cu + cos(a0) * r, y1, cv + sin(a0) * r)
		var am := (a0 + a1) * 0.5
		_emit_quad(st, p0, p1, p2, p3, Vector3(cos(am), 0.0, sin(am)), col, fin, 0.0)
	# Cap top
	var top_c := Vector3(cu, y1, cv)
	var uv2 := Vector2(fin / 16.0, 0.0)
	for i in n:
		var a0 := float(i) * TAU / float(n)
		var a1 := float(i + 1) * TAU / float(n)
		_tri(st, top_c, Vector3(cu + cos(a1) * r, y1, cv + sin(a1) * r), Vector3(cu + cos(a0) * r, y1, cv + sin(a0) * r), Vector3.UP, col, uv2)


static func _box(st: SurfaceTool, u0: float, u1: float, y0: float, y1: float, v0: float, v1: float, col: Color, fin: float, seed: float) -> void:
	_quad_east(st, u1, y0, y1, v0, v1, col, fin, seed)
	_quad_west(st, u0, y0, y1, v0, v1, col, fin, seed)
	_quad_north(st, u0, u1, y0, y1, v0, col, fin, seed)
	_quad_south(st, u0, u1, y0, y1, v1, col, fin, seed)
	_quad_up(st, u0, u1, v0, v1, y1, col, fin, seed)
	_quad_down(st, u0, u1, v0, v1, y0, col, fin, seed)


static func _quad_east(st: SurfaceTool, u: float, y0: float, y1: float, v0: float, v1: float, col: Color, fin: float, seed: float) -> void:
	# Normal +X (east). UV.y = 0 at top (y1), UV.y = 1 at bottom (y0) for court_square windows.
	_emit_quad(st, Vector3(u, y1, v0), Vector3(u, y1, v1), Vector3(u, y0, v1), Vector3(u, y0, v0), Vector3.RIGHT, col, fin, seed)


static func _quad_west(st: SurfaceTool, u: float, y0: float, y1: float, v0: float, v1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(u, y1, v1), Vector3(u, y1, v0), Vector3(u, y0, v0), Vector3(u, y0, v1), Vector3.LEFT, col, fin, seed)


static func _quad_north(st: SurfaceTool, u0: float, u1: float, y0: float, y1: float, v: float, col: Color, fin: float, seed: float) -> void:
	# Normal -Z (north).
	_emit_quad(st, Vector3(u0, y1, v), Vector3(u1, y1, v), Vector3(u1, y0, v), Vector3(u0, y0, v), Vector3.FORWARD, col, fin, seed)


static func _quad_south(st: SurfaceTool, u0: float, u1: float, y0: float, y1: float, v: float, col: Color, fin: float, seed: float) -> void:
	# Normal +Z (south).
	_emit_quad(st, Vector3(u1, y1, v), Vector3(u0, y1, v), Vector3(u0, y0, v), Vector3(u1, y0, v), Vector3.BACK, col, fin, seed)


static func _quad_up(st: SurfaceTool, u0: float, u1: float, v0: float, v1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(u0, y, v0), Vector3(u0, y, v1), Vector3(u1, y, v1), Vector3(u1, y, v0), Vector3.UP, col, fin, seed)


static func _quad_down(st: SurfaceTool, u0: float, u1: float, v0: float, v1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(u0, y, v1), Vector3(u0, y, v0), Vector3(u1, y, v0), Vector3(u1, y, v1), Vector3.DOWN, col, fin, seed)


static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col); st.set_normal(normal); st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, col: Color, uv2: Vector2) -> void:
	st.set_color(col); st.set_normal(normal); st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, px_size: float, col: Color, double_sided: bool, shaded := true) -> void:
	var l := Label3D.new()
	l.font = Fonts.bold()
	l.text = text
	l.font_size = 64
	l.pixel_size = px_size
	l.modulate = col
	l.outline_size = 0
	l.shaded = shaded
	l.double_sided = double_sided
	l.line_spacing = -6.0
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = SIGN_RANGE
	parent.add_child(l)
