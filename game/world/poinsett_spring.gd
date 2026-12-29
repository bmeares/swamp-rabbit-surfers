extends RefCounted
## Poinsett's Spring (1820 arched granite roadside spring basin, donated 1956),
## set in a small curbed mulch bed on the west sidewalk of South Main Street
## immediately south of the Poinsett Plaza crossing.
## API: static func build(world: Node3D, root: Node3D) with zero-transform root.

const GEO = preload("res://world/civic_mesh.gd")
const ONE = preload("res://world/one_city_plaza.gd")
const SHADER = preload("res://world/one_city_plaza.gdshader")
const UP := Vector3.UP

# Verified street-side site south of Poinsett Plaza crossing: clears courtyard
# apron (2.1 m open sidewalk west), curb edge (0.35 m inside), lamps (0.9-1.1 m),
# street trees (4.9 m), parked cars (5.4 m) and South Main lanes (5.4 m).
const CENTER := Vector2(120.00, -412.56)
const WALK_LIFT := 0.17 # world_builder.gd Y.main_walk
const VIEW_DIST := 175.0

# Curb bed frame aligned with South Main Street (EAST=ESE, SOUTH=SSW, unit vectors).
const EAST := Vector3(0.9329523, 0.0, 0.36)
const SOUTH := Vector3(-0.36, 0.0, 0.9329523)

# Monument open face points NW (318 deg) toward the sidewalk & Poinsett Plaza
# crossing; flat back with 1956 bronze plaque faces SE (138 deg) toward Main St.
const FRONT := Vector3(-0.6691306, 0.0, -0.7431448)
const RIGHT := Vector3(-0.7431448, 0.0, 0.6691306) # UP.cross(FRONT), SSW

# Warm weathered Carolina granite, basin cobbles, mulch, foliage and bronze.
const GRANITE := Color(0.71, 0.67, 0.56)
const GRANITE_LIGHT := Color(0.76, 0.72, 0.62)
const GRANITE_SHADE := Color(0.62, 0.58, 0.48)
const NICHE_WALL := Color(0.47, 0.40, 0.27)
const NICHE_DAMP := Color(0.32, 0.27, 0.18)
const MULCH := Color(0.24, 0.155, 0.085)
const MULCH_DARK := Color(0.19, 0.12, 0.066)
const LEAF_DARK := Color(0.125, 0.255, 0.09)
const LEAF_MID := Color(0.185, 0.335, 0.11)
const LEAF_TIP := Color(0.25, 0.40, 0.14)
const VERDIGRIS := Color(0.23, 0.42, 0.39)
const BRONZE := Color(0.22, 0.16, 0.105)
const BRASS := Color(0.55, 0.43, 0.23)
const PLAQUE_FACE := Color(0.08, 0.14, 0.155)
const PLAQUE_INK := Color(0.84, 0.82, 0.75)
const COBBLE_A := Color(0.37, 0.29, 0.21)
const COBBLE_B := Color(0.45, 0.37, 0.28)

static func build(world: Node3D, root: Node3D) -> void:
	if root.get_node_or_null("Poinsett_Spring") != null:
		return
	var base_y: float = world.ground_y(CENTER, false, false) + WALK_LIFT
	var origin := Vector3(CENTER.x, base_y, CENTER.y)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_curb_bed(st, origin)
	var arch_pos := origin - RIGHT * 0.18 + FRONT * 0.02
	_stone_arch(st, arch_pos)
	var plaque_pos := origin + RIGHT * 0.53 + FRONT * 0.02
	_plaque_stand(st, plaque_pos)
	_shrubs(st, origin)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "Poinsett_Spring"
	mi.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mi.material_override = mat
	mi.visibility_range_end = VIEW_DIST
	root.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "Poinsett_Spring_solid"
	root.add_child(body)
	GEO.round_body(body, origin, 0.86, 0.16)
	GEO.round_body(body, arch_pos + FRONT * 0.08, 0.52, 1.56)
	GEO.round_body(body, plaque_pos, 0.22, 1.00)

# Outward clockwise quad helper (front-facing normal = (c-a) x (b-a)).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	st.set_normal(n)
	st.set_color(tint)
	st.set_uv(Vector2.ZERO)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	st.set_normal(n)
	st.set_color(tint)
	st.set_uv(Vector2.ZERO)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

# Oriented box in an arbitrary orthonormal frame (rx, ry, rz with rx x ry = rz).
static func _obox(st: SurfaceTool, c: Vector3, sx: float, sy: float, sz: float, rx: Vector3, ry: Vector3, rz: Vector3, tint: Color, shade := 0.10) -> void:
	var hx := rx * (sx * 0.5)
	var hy := ry * (sy * 0.5)
	var hz := rz * (sz * 0.5)
	var p000 := c - hx - hy - hz
	var p100 := c + hx - hy - hz
	var p110 := c + hx + hy - hz
	var p010 := c - hx + hy - hz
	var p001 := c - hx - hy + hz
	var p101 := c + hx - hy + hz
	var p111 := c + hx + hy + hz
	var p011 := c - hx + hy + hz
	_quad(st, p011, p111, p101, p001, tint)
	_quad(st, p110, p010, p000, p100, tint.darkened(shade))
	_quad(st, p111, p110, p100, p101, tint.darkened(shade * 0.7))
	_quad(st, p010, p011, p001, p000, tint.darkened(shade * 0.7))
	_quad(st, p010, p110, p111, p011, tint.lightened(0.04))
	_quad(st, p001, p101, p100, p000, tint.darkened(shade * 1.4))

# Flat lettering folded directly into the single SurfaceTool mesh (zero extra nodes).
static func _letters(st: SurfaceTool, words: String, c: Vector3, rx: Vector3, ry: Vector3, rz: Vector3, width: float, height: float, tint: Color) -> void:
	var tm := TextMesh.new()
	tm.text = words
	tm.font_size = 64
	tm.curve_step = 4.0
	tm.depth = 0.0
	var bounds := tm.get_aabb()
	if bounds.size.x < 1e-4 or bounds.size.y < 1e-4:
		return
	var mid := bounds.get_center()
	var sx := width / bounds.size.x
	var sy := height / bounds.size.y
	st.set_normal(rz)
	st.set_color(tint)
	st.set_uv(Vector2.ZERO)
	for v: Vector3 in tm.get_faces():
		var p := v - mid
		st.add_vertex(c + rx * (p.x * sx) + ry * (p.y * sy))

# Oval granite/concrete curb rim and gently mounded dark pine-bark mulch bed.
static func _curb_bed(st: SurfaceTool, origin: Vector3) -> void:
	const STEPS := 24
	const AU := 0.95
	const AV := 1.15
	const CURB_W := 0.12
	const CURB_H := 0.14
	const SKIRT_Y := -0.07
	const MULCH_EDGE := 0.095
	const MULCH_TOP := 0.135

	var center_top := origin + UP * MULCH_TOP
	for i in STEPS:
		var a0 := TAU * float(i) / STEPS
		var a1 := TAU * float(i + 1) / STEPS
		var dir0 := EAST * (cos(a0) * AU) + SOUTH * (sin(a0) * AV)
		var dir1 := EAST * (cos(a1) * AU) + SOUTH * (sin(a1) * AV)
		var in0 := EAST * (cos(a0) * (AU - CURB_W)) + SOUTH * (sin(a0) * (AV - CURB_W))
		var in1 := EAST * (cos(a1) * (AU - CURB_W)) + SOUTH * (sin(a1) * (AV - CURB_W))
		var bev0 := EAST * (cos(a0) * (AU - 0.022)) + SOUTH * (sin(a0) * (AV - 0.022))
		var bev1 := EAST * (cos(a1) * (AU - 0.022)) + SOUTH * (sin(a1) * (AV - 0.022))

		_quad(st, origin + dir1 + UP * (CURB_H - 0.02), origin + dir0 + UP * (CURB_H - 0.02),
			origin + dir0 + UP * SKIRT_Y, origin + dir1 + UP * SKIRT_Y, ONE.STONE)
		_quad(st, origin + bev1 + UP * CURB_H, origin + bev0 + UP * CURB_H,
			origin + dir0 + UP * (CURB_H - 0.02), origin + dir1 + UP * (CURB_H - 0.02), ONE.CAP)
		_quad(st, origin + in1 + UP * CURB_H, origin + in0 + UP * CURB_H,
			origin + bev0 + UP * CURB_H, origin + bev1 + UP * CURB_H, ONE.CAP)
		_quad(st, origin + in0 + UP * CURB_H, origin + in1 + UP * CURB_H,
			origin + in1 + UP * MULCH_EDGE, origin + in0 + UP * MULCH_EDGE, ONE.STONE.darkened(0.14))
		var mtint := MULCH if i % 2 == 0 else MULCH_DARK
		_tri(st, center_top, origin + in0 + UP * MULCH_EDGE, origin + in1 + UP * MULCH_EDGE, mtint)

# 1820 arched granite monolith, deep vaulted niche, carved "1820" oval medallion,
# projecting semicircular basin, cobbles, verdigris spout, trickle & back plaque.
static func _stone_arch(st: SurfaceTool, base: Vector3) -> void:
	const ARCH_SEGS := 18
	const OUTER_R := 0.46
	const INNER_R := 0.30
	const SPRING_Y := 1.08
	const NICHE_Y := 0.86
	const FLOOR_Y := 0.24
	const BASE_Y := 0.07
	const Z_FRONT := 0.22
	const Z_NICHE := -0.14
	const Z_BACK := -0.34

	var pt := func(x: float, y: float, z: float) -> Vector3:
		return base + RIGHT * x + UP * y + FRONT * z

	var outer_pts: Array[Vector2] = [Vector2(-OUTER_R, BASE_Y), Vector2(-OUTER_R, FLOOR_Y)]
	var inner_pts: Array[Vector2] = [Vector2(-INNER_R, BASE_Y), Vector2(-INNER_R, FLOOR_Y)]
	for i in ARCH_SEGS + 1:
		var ang := PI * (1.0 - float(i) / ARCH_SEGS)
		var ca := cos(ang)
		var sa := sin(ang)
		outer_pts.append(Vector2(ca * OUTER_R, SPRING_Y + sa * OUTER_R))
		inner_pts.append(Vector2(ca * INNER_R, NICHE_Y + sa * INNER_R))
	outer_pts.append(Vector2(OUTER_R, FLOOR_Y))
	outer_pts.append(Vector2(OUTER_R, BASE_Y))
	inner_pts.append(Vector2(INNER_R, FLOOR_Y))
	inner_pts.append(Vector2(INNER_R, BASE_Y))

	# 1. Front stone frame (seamless warm granite across arch & piers).
	for i in outer_pts.size() - 1:
		var o0 := outer_pts[i]
		var o1 := outer_pts[i + 1]
		var n0 := inner_pts[i]
		var n1 := inner_pts[i + 1]
		_quad(st, pt.call(o0.x, o0.y, Z_FRONT), pt.call(o1.x, o1.y, Z_FRONT),
			pt.call(n1.x, n1.y, Z_FRONT), pt.call(n0.x, n0.y, Z_FRONT), GRANITE)

	# 2. Outer barrel wrap (sides + rounded arch crown) and seamless flat back.
	var back_c: Vector3 = pt.call(0.0, 0.80, Z_BACK)
	for i in outer_pts.size() - 1:
		var o0 := outer_pts[i]
		var o1 := outer_pts[i + 1]
		var wrap_col := GRANITE_LIGHT if (o0.y + o1.y) * 0.5 > 1.36 else GRANITE_SHADE
		_quad(st, pt.call(o0.x, o0.y, Z_FRONT), pt.call(o1.x, o1.y, Z_FRONT),
			pt.call(o1.x, o1.y, Z_BACK), pt.call(o0.x, o0.y, Z_BACK), wrap_col)
		_tri(st, back_c, pt.call(o1.x, o1.y, Z_BACK), pt.call(o0.x, o0.y, Z_BACK), GRANITE)
	_tri(st, back_c, pt.call(-OUTER_R, BASE_Y, Z_BACK), pt.call(OUTER_R, BASE_Y, Z_BACK), GRANITE)

	# 3. Recessed arched niche barrel and horizontally banded back wall (no radial seam).
	for i in range(1, inner_pts.size() - 2):
		var n0 := inner_pts[i]
		var n1 := inner_pts[i + 1]
		var mid_y := (n0.y + n1.y) * 0.5
		var wcol := NICHE_DAMP.lerp(NICHE_WALL, clampf((mid_y - 0.35) / 0.72, 0.0, 1.0))
		_quad(st, pt.call(n0.x, n0.y, Z_NICHE), pt.call(n1.x, n1.y, Z_NICHE),
			pt.call(n1.x, n1.y, Z_FRONT), pt.call(n0.x, n0.y, Z_FRONT), wcol)
	# Lower rectangular niche back wall in 3 smooth dampness bands.
	var bands := [FLOOR_Y, 0.45, 0.66, NICHE_Y]
	for bi in bands.size() - 1:
		var y0: float = bands[bi]
		var y1: float = bands[bi + 1]
		var bc := NICHE_DAMP.lerp(NICHE_WALL.darkened(0.08), float(bi) / 2.5)
		_quad(st, pt.call(-INNER_R, y1, Z_NICHE), pt.call(INNER_R, y1, Z_NICHE),
			pt.call(INNER_R, y0, Z_NICHE), pt.call(-INNER_R, y0, Z_NICHE), bc)
	# Upper arched niche tympanum back wall.
	var arch_mid: Vector3 = pt.call(0.0, NICHE_Y, Z_NICHE)
	for i in range(2, 2 + ARCH_SEGS):
		var n0 := inner_pts[i]
		var n1 := inner_pts[i + 1]
		_tri(st, arch_mid, pt.call(n0.x, n0.y, Z_NICHE), pt.call(n1.x, n1.y, Z_NICHE), NICHE_WALL.darkened(0.06))
	# Subtle damp moss stain beneath the bronze spout.
	_quad(st, pt.call(-0.07, 0.56, Z_NICHE + 0.004), pt.call(0.07, 0.56, Z_NICHE + 0.004),
		pt.call(0.10, 0.33, Z_NICHE + 0.004), pt.call(-0.10, 0.33, Z_NICHE + 0.004), NICHE_DAMP.darkened(0.18))

	# 4. Flanking stepped granite shoulder blocks beside the basin.
	for side: float in [-1.0, 1.0]:
		var sx := side * 0.49
		_obox(st, pt.call(sx, 0.21, 0.06), 0.15, 0.28, 0.62, RIGHT, UP, FRONT, GRANITE_SHADE)
		_obox(st, pt.call(sx, 0.362, 0.04), 0.13, 0.032, 0.58, RIGHT, UP, FRONT, GRANITE)

	# 5. Carved oval medallion ("J.R.P. / 1820") above the niche arch.
	const MED_STEPS := 16
	const MED_Y := 1.335
	const MED_RX := 0.15
	const MED_RY := 0.078
	var med_c: Vector3 = pt.call(0.0, MED_Y, Z_FRONT + 0.015)
	for i in MED_STEPS:
		var a0 := TAU * float(i) / MED_STEPS
		var a1 := TAU * float(i + 1) / MED_STEPS
		var ox0 := cos(a0) * MED_RX
		var oy0 := sin(a0) * MED_RY
		var ox1 := cos(a1) * MED_RX
		var oy1 := sin(a1) * MED_RY
		var ix0 := ox0 * 0.80
		var iy0 := oy0 * 0.76
		var ix1 := ox1 * 0.80
		var iy1 := oy1 * 0.76
		_quad(st, pt.call(ox1, MED_Y + oy1, Z_FRONT + 0.004), pt.call(ox0, MED_Y + oy0, Z_FRONT + 0.004),
			pt.call(ix0, MED_Y + iy0, Z_FRONT + 0.014), pt.call(ix1, MED_Y + iy1, Z_FRONT + 0.014), GRANITE_SHADE.darkened(0.20))
		_tri(st, med_c, pt.call(ix1, MED_Y + iy1, Z_FRONT + 0.014), pt.call(ix0, MED_Y + iy0, Z_FRONT + 0.014), GRANITE_LIGHT)
	_letters(st, "1820", pt.call(0.0, MED_Y, Z_FRONT + 0.019), RIGHT, UP, FRONT, 0.145, 0.056, GRANITE_SHADE.darkened(0.26))

	# 6. Projecting semicircular granite basin + wet floor + smooth river cobbles + water.
	const BASIN_SEGS := 16
	const BASIN_R_OUT := 0.40
	const BASIN_R_IN := 0.30
	const RIM_Y := 0.42
	const WATER_Y := 0.355
	const POOL_FLOOR_Y := 0.25
	var basin_c := Vector3(0.0, 0.0, Z_FRONT - 0.03)

	for i in BASIN_SEGS:
		var a0 := PI * (1.0 - float(i) / BASIN_SEGS)
		var a1 := PI * (1.0 - float(i + 1) / BASIN_SEGS)
		var xo0 := cos(a0) * BASIN_R_OUT
		var zo0 := basin_c.z + sin(a0) * BASIN_R_OUT
		var xo1 := cos(a1) * BASIN_R_OUT
		var zo1 := basin_c.z + sin(a1) * BASIN_R_OUT
		var xi0 := cos(a0) * BASIN_R_IN
		var zi0 := basin_c.z + sin(a0) * BASIN_R_IN
		var xi1 := cos(a1) * BASIN_R_IN
		var zi1 := basin_c.z + sin(a1) * BASIN_R_IN

		_quad(st, pt.call(xo0, RIM_Y, zo0), pt.call(xo1, RIM_Y, zo1),
			pt.call(xo1, BASE_Y, zo1), pt.call(xo0, BASE_Y, zo0), GRANITE)
		_quad(st, pt.call(xo0, RIM_Y, zo0), pt.call(xo1, RIM_Y, zo1),
			pt.call(xi1, RIM_Y, zi1), pt.call(xi0, RIM_Y, zi0), GRANITE_LIGHT)
		_quad(st, pt.call(xi1, RIM_Y, zi1), pt.call(xi0, RIM_Y, zi0),
			pt.call(xi0, POOL_FLOOR_Y, zi0), pt.call(xi1, POOL_FLOOR_Y, zi1), NICHE_DAMP)
		_tri(st, pt.call(0.0, POOL_FLOOR_Y, basin_c.z), pt.call(xi0, POOL_FLOOR_Y, zi0),
			pt.call(xi1, POOL_FLOOR_Y, zi1), NICHE_DAMP.darkened(0.25))
		_tri(st, pt.call(0.0, WATER_Y, basin_c.z), pt.call(xi0, WATER_Y, zi0),
			pt.call(xi1, WATER_Y, zi1), ONE.WATER)
	_quad(st, pt.call(-INNER_R, POOL_FLOOR_Y, basin_c.z), pt.call(INNER_R, POOL_FLOOR_Y, basin_c.z),
		pt.call(INNER_R, POOL_FLOOR_Y, Z_NICHE), pt.call(-INNER_R, POOL_FLOOR_Y, Z_NICHE), NICHE_DAMP.darkened(0.25))
	_quad(st, pt.call(-INNER_R, WATER_Y, basin_c.z), pt.call(INNER_R, WATER_Y, basin_c.z),
		pt.call(INNER_R, WATER_Y, Z_NICHE), pt.call(-INNER_R, WATER_Y, Z_NICHE), ONE.WATER)

	# Smooth rounded river cobbles nestled under the spout (per reference photo).
	_cobble(st, pt.call(-0.085, 0.355, 0.03), 0.13, 0.085, 0.11, COBBLE_A)
	_cobble(st, pt.call(0.015, 0.365, 0.04), 0.11, 0.095, 0.125, COBBLE_B)
	_cobble(st, pt.call(0.11, 0.335, 0.07), 0.115, 0.07, 0.10, COBBLE_A.darkened(0.10))
	_cobble(st, pt.call(-0.02, 0.325, 0.22), 0.19, 0.065, 0.12, COBBLE_B.darkened(0.08))
	_cobble(st, pt.call(0.10, 0.32, 0.25), 0.13, 0.055, 0.095, COBBLE_A)

	# 7. Verdigris bronze spout and curved sparkling trickle into the cobbles.
	var spout_root: Vector3 = pt.call(0.0, 0.56, Z_NICHE)
	_obox(st, spout_root + FRONT * 0.012, 0.068, 0.068, 0.024, RIGHT, UP, FRONT, VERDIGRIS.darkened(0.12))
	_obox(st, spout_root + FRONT * 0.055, 0.028, 0.028, 0.088, RIGHT, UP, FRONT, VERDIGRIS)
	_obox(st, spout_root + FRONT * 0.094 - UP * 0.017, 0.024, 0.040, 0.024, RIGHT, UP, FRONT, VERDIGRIS.darkened(0.18))
	var prev := spout_root + FRONT * 0.094 - UP * 0.034
	for k in range(1, 7):
		var f := float(k) / 6.0
		var nxt: Vector3 = spout_root + FRONT * (0.094 + 0.065 * f) - UP * (0.034 + 0.172 * f * f)
		_stream_seg(st, prev, nxt, 0.012 - 0.002 * f, ONE.SPRAY)
		prev = nxt
	var splash: Vector3 = pt.call(0.0, WATER_Y + 0.007, 0.018)
	for i in 10:
		var a0 := TAU * float(i) / 10.0
		var a1 := TAU * float(i + 1) / 10.0
		_tri(st, splash, splash + RIGHT * (cos(a1) * 0.058) + FRONT * (sin(a1) * 0.058),
			splash + RIGHT * (cos(a0) * 0.058) + FRONT * (sin(a0) * 0.058), ONE.SPRAY)

	# 8. Street-facing back granite ledge and 1956 Hindman bronze donation plaque.
	_obox(st, pt.call(0.0, 0.72, Z_BACK - 0.026), 0.86, 0.12, 0.052, RIGHT, UP, FRONT, GRANITE_LIGHT)
	_obox(st, pt.call(0.0, 0.99, Z_BACK - 0.016), 0.56, 0.21, 0.026, RIGHT, UP, FRONT, BRASS)
	_obox(st, pt.call(0.0, 0.99, Z_BACK - 0.024), 0.52, 0.175, 0.016, RIGHT, UP, FRONT, BRONZE)
	for sx_b: float in [-0.23, 0.23]:
		for sy_b: float in [-0.068, 0.068]:
			_obox(st, pt.call(sx_b, 0.99 + sy_b, Z_BACK - 0.034), 0.016, 0.016, 0.008, RIGHT, UP, FRONT, BRASS.lightened(0.12))
	for row in [-0.044, -0.012, 0.020, 0.050]:
		_obox(st, pt.call(0.0, 0.99 + row, Z_BACK - 0.034), 0.38, 0.009, 0.005, RIGHT, UP, FRONT, BRASS.lightened(0.10))

# Smooth two-tier rounded river cobble resting in the basin.
static func _cobble(st: SurfaceTool, c: Vector3, sx: float, sy: float, sz: float, tint: Color) -> void:
	const SEGS := 10
	var rx := sx * 0.5
	var ry := sy * 0.5
	var rz := sz * 0.5
	var cap := c + UP * ry
	var hi_y := c.y + ry * 0.62
	var mid_y := c.y + ry * 0.05
	var bot_y := c.y - ry * 0.65
	for i in SEGS:
		var a0 := TAU * float(i) / SEGS
		var a1 := TAU * float(i + 1) / SEGS
		var d0 := RIGHT * (cos(a0) * rx) + FRONT * (sin(a0) * rz)
		var d1 := RIGHT * (cos(a1) * rx) + FRONT * (sin(a1) * rz)
		var h0 := Vector3(c.x, hi_y, c.z) + d0 * 0.66
		var h1 := Vector3(c.x, hi_y, c.z) + d1 * 0.66
		var m0 := Vector3(c.x, mid_y, c.z) + d0
		var m1 := Vector3(c.x, mid_y, c.z) + d1
		var b0 := Vector3(c.x, bot_y, c.z) + d0 * 0.78
		var b1 := Vector3(c.x, bot_y, c.z) + d1 * 0.78
		_tri(st, cap, h1, h0, tint.lightened(0.08))
		_quad(st, h0, h1, m1, m0, tint)
		_quad(st, m0, m1, b1, b0, tint.darkened(0.16))

static func _stream_seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float, tint: Color) -> void:
	var along := (b - a).normalized()
	var s1 := along.cross(RIGHT)
	if s1.length_squared() < 0.01:
		s1 = along.cross(UP)
	s1 = s1.normalized() * r
	var s2 := along.cross(s1).normalized() * r
	var ring := [s1, s2, -s1, -s2]
	for i in 4:
		var u0: Vector3 = ring[i]
		var u1: Vector3 = ring[(i + 1) % 4]
		_quad(st, a + u0, a + u1, b + u1, b + u0, tint)

# Slanted black-enamel interpretive pedestal plaque ("Poinsett's Spring / Poinsett Bridge").
static func _plaque_stand(st: SurfaceTool, base: Vector3) -> void:
	var post_h := 0.82
	_obox(st, base + UP * 0.11, 0.105, 0.05, 0.105, RIGHT, UP, FRONT, ONE.IRON)
	_obox(st, base + UP * (0.07 + post_h * 0.5), 0.050, post_h, 0.050, RIGHT, UP, FRONT, ONE.IRON)
	var tilt := deg_to_rad(38.0)
	var b_up := (UP * cos(tilt) - FRONT * sin(tilt)).normalized()
	var b_fwd := (FRONT * cos(tilt) + UP * sin(tilt)).normalized()
	var board_c := base + UP * (post_h + 0.055) + FRONT * 0.025
	_obox(st, board_c, 0.48, 0.32, 0.026, RIGHT, b_up, b_fwd, ONE.IRON)
	var face_c := board_c + b_fwd * 0.0145
	_obox(st, face_c, 0.445, 0.285, 0.005, RIGHT, b_up, b_fwd, PLAQUE_FACE)
	# Historical photo insets (top-left spring, bottom-right Poinsett Bridge).
	_obox(st, face_c - RIGHT * 0.145 + b_up * 0.074 + b_fwd * 0.004, 0.11, 0.085, 0.004, RIGHT, b_up, b_fwd, Color(0.67, 0.71, 0.69))
	_obox(st, face_c + RIGHT * 0.145 - b_up * 0.058 + b_fwd * 0.004, 0.11, 0.085, 0.004, RIGHT, b_up, b_fwd, Color(0.54, 0.65, 0.71))
	# Crisp gilded header bar and body copy lines (avoids tiny TextMesh glyphs under UI theme fonts).
	_obox(st, face_c + RIGHT * 0.055 + b_up * 0.112 + b_fwd * 0.004, 0.21, 0.015, 0.003, RIGHT, b_up, b_fwd, BRASS.lightened(0.32))
	for row in [0.082, 0.062, 0.042, -0.024, -0.046, -0.068, -0.090]:
		var w := 0.22 if row > 0.0 else 0.23
		var ox := 0.055 if row > 0.0 else -0.055
		_obox(st, face_c + RIGHT * ox + b_up * row + b_fwd * 0.004, w, 0.009, 0.003, RIGHT, b_up, b_fwd, PLAQUE_INK)
	_obox(st, face_c - RIGHT * 0.045 + b_up * 0.006 + b_fwd * 0.004, 0.18, 0.011, 0.003, RIGHT, b_up, b_fwd, BRASS.lightened(0.24))

# Soft rounded evergreen holly/boxwood mounds framing the street-facing rear and
# ends of the curb bed (leaving the NW basin & plaque cleanly open to walkers).
static func _shrubs(st: SurfaceTool, origin: Vector3) -> void:
	# [east_m, south_m, radius_m, height_m] inside oval (AU=0.95, AV=1.15).
	var clusters := [
		[0.34, -0.72, 0.26, 0.28],  # NNE street-side corner
		[0.57, -0.32, 0.28, 0.32],  # ESE behind arch (visible from crossing)
		[0.55, 0.18, 0.27, 0.30],   # ESE/SE back of arch
		[0.28, 0.64, 0.25, 0.26],   # SSE beside plaque back
		[-0.10, 0.80, 0.23, 0.23],  # SSW tip past plaque
		[-0.52, 0.44, 0.20, 0.19],  # SW curb accent near plaque foot
		[-0.24, -0.78, 0.22, 0.22], # NNW curb edge beside arch shoulder
	]
	for idx in clusters.size():
		var cl: Array = clusters[idx]
		var c := origin + EAST * float(cl[0]) + SOUTH * float(cl[1]) + UP * 0.105
		var rad: float = cl[2]
		var h: float = cl[3]
		var base_col := LEAF_DARK if idx % 2 == 0 else LEAF_MID
		for k in 4:
			var ang := float(idx) * 1.9 + float(k) * 1.62
			var dist := 0.0 if k == 0 else rad * 0.42
			var off := (EAST * cos(ang) + SOUTH * sin(ang)) * dist
			var sr := rad * (0.72 if k == 0 else 0.56 - 0.05 * k)
			var sh := h * (1.0 if k == 0 else 0.80 - 0.08 * k)
			var col := base_col.lerp(LEAF_TIP, 0.22 * float(k))
			_bush_mound(st, c + off, sr, sh, col)

# Soft two-ring rounded evergreen foliage dome (avoids pointy pyramid facets).
static func _bush_mound(st: SurfaceTool, c: Vector3, r: float, h: float, tint: Color) -> void:
	const SEGS := 8
	var top := c + UP * h
	var hi_y := c.y + h * 0.74
	var mid_y := c.y + h * 0.36
	for i in SEGS:
		var a0 := TAU * float(i) / SEGS
		var a1 := TAU * float(i + 1) / SEGS
		var d0 := EAST * (cos(a0) * r) + SOUTH * (sin(a0) * r)
		var d1 := EAST * (cos(a1) * r) + SOUTH * (sin(a1) * r)
		var h0 := Vector3(c.x, hi_y, c.z) + d0 * 0.62
		var h1 := Vector3(c.x, hi_y, c.z) + d1 * 0.62
		var m0 := Vector3(c.x, mid_y, c.z) + d0
		var m1 := Vector3(c.x, mid_y, c.z) + d1
		var b0 := c + d0 * 0.74
		var b1 := c + d1 * 0.74
		_tri(st, top, h0, h1, tint.lightened(0.08))
		_quad(st, h1, h0, m0, m1, tint)
		_quad(st, m1, m0, b0, b1, tint.darkened(0.22))
