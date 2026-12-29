extends RefCounted
## Courtyard-facing building facades around Camperdown Plaza (Greenville, SC):
##   - CAMP Modern American Eatery (dt_p0115_m0152, 2 E Broad St): warm mill
##     brick piers, buff limestone corner pavilion & parapet frieze, vertical
##     CAMP blade sign, double glass entry & rod-hung steel canopy aligned with
##     street_access, industrial folding bar windows, rooftop pergola trim.
##   - Jeni's Splendid Ice Creams (Suite 6B) & Insomnia Cookies (Suite 6A)
##     (dt_p0110_m0125, 12 E Broad St): alternating mill brick & limestone
##     piers, continuous rod-hung dark steel canopy, cheerful terracotta/cream
##     scoop shop front & midnight-navy bakery front aligned with street_access.
##   - Plaza brick pavilion (dt_p0095_m0132): warm orange-red mill brick, dark
##     steel roof coping, rod-hung brow canopies, recessed doors, and stylized
##     geometric textile medallion behind the stage. Strictly reserves the short
##     east wall (98.25,-128.45)->(99.98,-133.03) for the existing Greenville mural.
##   - DECA Camperdown (dt_p0115_m0090, 320 Falls St): Group Therapy Pub &
##     Playground (Suite G), Southern Tide (Suite F), DECA leasing/retail bays,
##     plus courtyard-facing brick/charcoal/slate residential tower, cantilevered
##     balconies, sky-glass penthouse bays, and top-corner DECA parapet lettering.
##   - Larkin's & 32 E Broad St (dt_p0153_m0178): dark espresso brick, weathered
##     steel plate cladding, vertical warm cedar wood slats, folding glass doors,
##     entry canopy aligned with street_access, and upper curtain wall with
##     horizontal silver sun-louvers.
##   - Perfect Buns walk-up burger window on AC Hotel courtyard face
##     (dt_p0070_m0163, e09 at 78.93,-144.04): matte black folding window frame,
##     brushed stainless counter ledge, playful color-block transom/sidelights,
##     and slim overhead canopy. Zero projections on south corridor wall e08.
##
## Batches all geometry into one MeshInstance3D with court_square.gdshader
## (matching one_west.gd) for 1 draw call and automatic evening glow.

const Fonts = preload("res://ui/ui_fonts.gd")
const SHADER = preload("res://world/court_square.gdshader")
const PLAZA_Y := 13.50
const ARCH_RANGE := 260.0
const SIGN_RANGE := 88.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_NEON := 7.0
const F_METAL := 8.0
const F_RIBBON := 13.0

# Cohesive Camperdown material palette (sRGB vertex tints, squared in shader)
const MILL_BRICK := Color("b0563c")
const WARM_BRICK := Color("a24f38")
const DARK_BRICK := Color("433532")
const ESPRESSO_BRICK := Color("362d2b")
const LIMESTONE := Color("e2dacb")
const LIMESTONE_BAND := Color("cfc6b5")
const SLATE_PANEL := Color("76838d")
const SLATE_LIGHT := Color("adb5bc")
const CHARCOAL := Color("24282e")
const IRON := Color("1d2126")
const SILVER := Color("cfd5da")
const CEDAR := Color("9f663a")
const CEDAR_DARK := Color("754828")
const WARM_WOOD := Color("b8814d")
const SHOP_GLASS := Color("c6d7da")
const BAR_GLASS := Color("d9be92")
const TOWER_GLASS := Color("7ea3b4")
const WHITE_CREAM := Color("faf6ee")
const AC_WHITE := Color("f0eee8")
const AC_STONE := Color("d5d8dc")
const AC_GREY := Color("c6cbd0")
const AC_COPPER := Color("b86f48")
const LAMP_WARM := Color("ffe2a6")
const JENIS_CORAL := Color("e07b42")
const JENIS_CREAM := Color("f6ead9")
const INSOMNIA_NAVY := Color("27214a")
const INSOMNIA_GOLD := Color("f5d27a")
const STIDE_NAVY := Color("233b5c")
const GT_TEAL := Color("2e7d7a")
const GT_AMBER := Color("e6a03c")
const PB_TEAL := Color("1ca6b8")
const PB_COBALT := Color("2d68b8")
const PB_LIME := Color("7ac143")
const PB_GOLD := Color("f2b82e")
const TEXTILE_TEAL := Color("246f85")
const TEXTILE_DEEP := Color("1a4a5e")
const LARKINS_GOLD := Color("e8ca8a")

static func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	return mat


class Wall extends RefCounted:
	var a: Vector2
	var b: Vector2
	var length: float
	var t: Vector2  # left -> right as seen from outside
	var n: Vector2  # outward unit normal
	var rot_y: float

	func _init(p0: Vector2, p1: Vector2) -> void:
		a = p0
		b = p1
		var d := p1 - p0
		length = d.length()
		t = d / maxf(length, 0.0001)
		n = Vector2(-t.y, t.x)
		rot_y = atan2(n.x, n.y)

	func pt(s: float, y: float, z: float) -> Vector3:
		return Vector3(a.x + t.x * s + n.x * z, y, a.y + t.y * s + n.y * z)

	static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
		var uv2 := Vector2(fin / 16.0, seed)
		st.set_color(col); st.set_normal(normal); st.set_uv2(uv2)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)

	func quad(st: SurfaceTool, s0: float, s1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed := 0.0) -> void:
		if s1 <= s0 or y1 <= y0:
			return
		var tl := pt(s0, y1, z)
		var tr := pt(s1, y1, z)
		var br := pt(s1, y0, z)
		var bl := pt(s0, y0, z)
		_emit_quad(st, tl, tr, br, bl, Vector3(n.x, 0.0, n.y), col, fin, seed)

	func quad_back(st: SurfaceTool, s0: float, s1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed := 0.0) -> void:
		if s1 <= s0 or y1 <= y0:
			return
		var tl := pt(s1, y1, z)
		var tr := pt(s0, y1, z)
		var br := pt(s0, y0, z)
		var bl := pt(s1, y0, z)
		_emit_quad(st, tl, tr, br, bl, Vector3(-n.x, 0.0, -n.y), col, fin, seed)

	func box(st: SurfaceTool, s0: float, s1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed := 0.0) -> void:
		if s1 <= s0 or y1 <= y0 or z1 <= z0:
			return
		# Front (+n) and Back (-n)
		quad(st, s0, s1, y0, y1, z1, col, fin, seed)
		quad_back(st, s0, s1, y0, y1, z0, col, fin, seed)
		# Left (-t) and Right (+t)
		var l_n := Vector3(-t.x, 0.0, -t.y)
		var r_n := Vector3(t.x, 0.0, t.y)
		_emit_quad(st, pt(s0, y1, z0), pt(s0, y1, z1), pt(s0, y0, z1), pt(s0, y0, z0), l_n, col.darkened(0.06), fin, seed)
		_emit_quad(st, pt(s1, y1, z1), pt(s1, y1, z0), pt(s1, y0, z0), pt(s1, y0, z1), r_n, col.darkened(0.06), fin, seed)
		# Top (+Y) and Bottom (-Y)
		_emit_quad(st, pt(s0, y1, z0), pt(s1, y1, z0), pt(s1, y1, z1), pt(s0, y1, z1), Vector3.UP, col.lightened(0.04), fin, seed)
		_emit_quad(st, pt(s0, y0, z1), pt(s1, y0, z1), pt(s1, y0, z0), pt(s0, y0, z0), Vector3.DOWN, col.darkened(0.14), fin, seed)

	func beam(st: SurfaceTool, p0: Vector3, p1: Vector3, r: float, col: Color, fin := F_METAL) -> void:
		var d := p1 - p0
		var ln := d.length()
		if ln < 0.001:
			return
		var dir := d / ln
		var side := dir.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = dir.cross(Vector3.RIGHT)
		side = side.normalized() * r
		var up := side.cross(dir).normalized() * r
		var ring := [side + up, -side + up, -side - up, side - up]
		for i in 4:
			var c0: Vector3 = ring[i]
			var c1: Vector3 = ring[(i + 1) % 4]
			var nm := (c0 + c1).normalized()
			_emit_quad(st, p0 + c0, p0 + c1, p1 + c1, p1 + c0, nm, col, fin, 0.0)

	func canopy(st: SurfaceTool, s0: float, s1: float, y: float, proj: float, rods := 2, thick := 0.14, z_base := 0.06) -> void:
		# Flat cantilevered dark steel fascia canopy with angled tension tie-rods + warm soffit lamps
		box(st, s0, s1, y, y + thick, z_base, z_base + proj, CHARCOAL, F_METAL, 0.0)
		box(st, s0 + 0.06, s1 - 0.06, y - 0.02, y + 0.01, z_base + 0.06, z_base + proj - 0.08, LIMESTONE_BAND, F_MATTE, 0.0)
		# Tension tie-rods anchored up on the wall
		for i in rods:
			var frac := 0.5 if rods == 1 else lerpf(0.14, 0.86, float(i) / float(rods - 1))
			var sr := lerpf(s0, s1, frac)
			var top_pt := pt(sr, y + thick + minf(proj * 0.82, 1.05), z_base + 0.04)
			var tip_pt := pt(sr, y + thick, z_base + proj - 0.14)
			beam(st, top_pt, tip_pt, 0.022, IRON, F_METAL)
			box(st, sr - 0.06, sr + 0.06, top_pt.y - 0.06, top_pt.y + 0.06, z_base, z_base + 0.07, CHARCOAL, F_METAL, 0.0)
		# Recessed warm soffit downlights
		var lamps := maxi(1, int(floor((s1 - s0) / 2.6)))
		for i in lamps:
			var sl := lerpf(s0 + 0.65, s1 - 0.65, 0.5 if lamps == 1 else float(i) / float(lamps - 1))
			box(st, sl - 0.11, sl + 0.11, y - 0.035, y, z_base + proj * 0.42, z_base + proj * 0.62, LAMP_WARM, F_LAMP, 0.5)

	func sconce(st: SurfaceTool, s: float, y: float, z := 0.08) -> void:
		box(st, s - 0.05, s + 0.05, y - 0.07, y + 0.07, z, z + 0.06, IRON, F_METAL, 0.0)
		box(st, s - 0.04, s + 0.04, y + 0.02, y + 0.10, z + 0.05, z + 0.24, IRON, F_METAL, 0.0)
		box(st, s - 0.09, s + 0.09, y - 0.06, y + 0.04, z + 0.16, z + 0.30, CHARCOAL, F_METAL, 0.0)
		box(st, s - 0.06, s + 0.06, y - 0.11, y - 0.04, z + 0.18, z + 0.28, LAMP_WARM, F_LAMP, 0.6)

	func storefront_window(st: SurfaceTool, s0: float, s1: float, y0: float, y1: float, z: float, glass_col: Color, seed: float, panes := 3, has_transom := true, fin := F_SHOP) -> void:
		# Opaque dark backing + recessed frame + mullions + warm glowing shop glass
		var z_glass := z + 0.02
		var z_frame := z + 0.10
		quad(st, s0, s1, y0, y1, z - 0.01, IRON, F_MATTE, 0.0)
		# Outer jambs, head, sill
		box(st, s0, s0 + 0.08, y0, y1, z, z_frame, CHARCOAL, F_METAL, 0.0)
		box(st, s1 - 0.08, s1, y0, y1, z, z_frame, CHARCOAL, F_METAL, 0.0)
		box(st, s0, s1, y1 - 0.08, y1, z, z_frame, CHARCOAL, F_METAL, 0.0)
		box(st, s0 - 0.03, s1 + 0.03, y0 - 0.08, y0 + 0.06, z, z_frame + 0.05, LIMESTONE_BAND, F_STONE, seed)
		var y_split := y1 - 0.62 if has_transom and (y1 - y0) > 2.2 else y1 - 0.08
		if has_transom and (y1 - y0) > 2.2:
			box(st, s0, s1, y_split - 0.04, y_split + 0.04, z, z_frame, CHARCOAL, F_METAL, 0.0)
		var w := (s1 - s0 - 0.16) / float(panes)
		for i in panes:
			var pa := s0 + 0.08 + w * float(i)
			var pb := pa + w
			var pseed := fmod(seed + float(i) * 0.23, 0.96)
			quad(st, pa + 0.03, pb - 0.03, y0 + 0.06, y_split - 0.03, z_glass, glass_col, fin, pseed)
			if has_transom and (y1 - y0) > 2.2:
				quad(st, pa + 0.03, pb - 0.03, y_split + 0.04, y1 - 0.08, z_glass, glass_col, F_WIN, fmod(pseed + 0.31, 0.96))
			if i > 0:
				box(st, pa - 0.035, pa + 0.035, y0 + 0.04, y1 - 0.04, z, z_frame, CHARCOAL, F_METAL, 0.0)

	func double_door(st: SurfaceTool, s0: float, s1: float, y0: float, y1: float, z: float, glass_col: Color, seed: float, metal_col := CHARCOAL, handle_col := SILVER) -> void:
		var sm := (s0 + s1) * 0.5
		var y_door := minf(y0 + 2.48, y1 - 0.55)
		quad(st, s0, s1, y0, y1, z - 0.01, IRON, F_MATTE, 0.0)
		# Outer jambs & head
		box(st, s0, s0 + 0.09, y0, y1, z, z + 0.12, metal_col, F_METAL, 0.0)
		box(st, s1 - 0.09, s1, y0, y1, z, z + 0.12, metal_col, F_METAL, 0.0)
		box(st, s0, s1, y1 - 0.08, y1, z, z + 0.12, metal_col, F_METAL, 0.0)
		box(st, s0, s1, y_door - 0.05, y_door + 0.05, z, z + 0.12, metal_col, F_METAL, 0.0)
		# Kick plate & center stiles
		box(st, s0 + 0.09, s1 - 0.09, y0, y0 + 0.24, z, z + 0.10, metal_col, F_METAL, 0.0)
		box(st, sm - 0.045, sm + 0.045, y0, y_door, z, z + 0.11, metal_col, F_METAL, 0.0)
		# Door glass + transom glass
		quad(st, s0 + 0.11, sm - 0.045, y0 + 0.24, y_door - 0.05, z + 0.03, glass_col, F_SHOP, seed)
		quad(st, sm + 0.045, s1 - 0.11, y0 + 0.24, y_door - 0.05, z + 0.03, glass_col, F_SHOP, fmod(seed + 0.19, 0.95))
		if y1 - y_door > 0.25:
			quad(st, s0 + 0.10, s1 - 0.10, y_door + 0.05, y1 - 0.08, z + 0.03, glass_col, F_WIN, fmod(seed + 0.41, 0.95))
		# Vertical pull handles
		for side: float in [-1.0, 1.0]:
			box(st, sm + side * 0.12 - 0.018, sm + side * 0.12 + 0.018, y0 + 0.92, y0 + 1.48, z + 0.11, z + 0.18, handle_col, F_METAL, 0.0)

	func label(parent: Node3D, text: String, s: float, y: float, z: float, px_size: float, col: Color, vis_range := SIGN_RANGE, shaded := false) -> void:
		var l := Label3D.new()
		l.font = Fonts.bold()
		l.text = text
		l.font_size = 96
		l.pixel_size = px_size
		l.modulate = col
		l.outline_size = 0
		l.shaded = shaded
		l.double_sided = false
		l.line_spacing = -8.0
		l.position = pt(s, y, z)
		l.rotation.y = rot_y
		l.visibility_range_end = vis_range
		parent.add_child(l)




static func build(world: Node3D) -> void:
	if world.server:
		return
	var root := Node3D.new()
	root.name = "CamperdownFronts"
	world.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_camp(st, root, world)
	_build_jenis_insomnia(st, root, world)
	_build_mural_pavilion(st, root)
	_build_deca(st, root, world)
	_build_larkins(st, root, world)
	_build_ac_perfect_buns(st, root, world)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "CamperdownFrontsArchitecture"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	root.add_child(mi)


# ---------------------------------------------------------------------------
# 1. CAMP Modern American Eatery (dt_p0115_m0152, 2 E Broad St)
# ---------------------------------------------------------------------------
static func _build_camp(st: SurfaceTool, root: Node3D, world: Node3D) -> void:
	var y0 := PLAZA_Y
	var y_bot := y0 - 0.70
	var y_frieze := 18.25
	var y_top := 20.14
	var z := 0.06  # clears bare 54-tri massing cleanly

	# West courtyard facade (e08): 22.49 m, street_access.camp at s = 9.73 m
	var w_west := Wall.new(Vector2(108.23, -163.63), Vector2(106.47, -141.21))
	# North 4.3 m: smooth buff limestone corner pavilion (matches camperdown_hero.jpg)
	w_west.quad(st, -0.06, 4.30, y_bot, y_top, z + 0.04, LIMESTONE, F_STONE, 0.12)
	w_west.box(st, -0.08, 4.34, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
	w_west.box(st, -0.06, 4.30, y_bot, y0 + 0.34, z + 0.04, z + 0.10, LIMESTONE_BAND, F_STONE, 0.18)
	# Walk-up service window in the limestone corner wing + slim dark canopy
	w_west.storefront_window(st, 0.95, 3.45, y0 + 0.95, y0 + 3.15, z + 0.05, BAR_GLASS, 0.17, 2, false)
	w_west.box(st, 0.85, 3.55, y0 + 0.88, y0 + 0.98, z + 0.06, z + 0.34, LIMESTONE_BAND, F_STONE, 0.22)
	w_west.canopy(st, 0.70, 3.70, y0 + 3.30, 0.95, 2, 0.12, z + 0.06)

	# Main mill-brick section (s = 4.30 .. 22.55): warm red-brown brick + limestone parapet frieze
	w_west.quad(st, 4.30, 22.55, y_bot, y_frieze, z, MILL_BRICK, F_BRICK, 0.25)
	w_west.quad(st, 4.30, 22.55, y_frieze, y_top, z + 0.03, LIMESTONE, F_STONE, 0.31)
	w_west.box(st, 4.28, 22.58, y_frieze - 0.12, y_frieze + 0.08, z, z + 0.14, LIMESTONE_BAND, F_STONE, 0.35)
	w_west.box(st, 4.28, 22.58, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
	w_west.box(st, 4.30, 22.55, y_bot, y0 + 0.34, z, z + 0.09, DARK_BRICK, F_STONE, 0.11)

	# Signature vertical dark-steel blade sign "C / A / M / P" on NW brick pier (s = 6.15)
	var sb := 6.15
	w_west.box(st, sb - 0.34, sb + 0.34, y0 + 2.95, y0 + 5.75, z + 0.06, z + 0.22, CHARCOAL, F_METAL, 0.0)
	w_west.box(st, sb - 0.36, sb + 0.36, y0 + 2.93, y0 + 2.99, z + 0.06, z + 0.24, WARM_WOOD, F_MATTE, 0.0)
	w_west.box(st, sb - 0.36, sb + 0.36, y0 + 5.71, y0 + 5.77, z + 0.06, z + 0.24, WARM_WOOD, F_MATTE, 0.0)
	w_west.label(root, "C\nA\nM\nP", sb, y0 + 4.36, z + 0.28, 0.0046, WHITE_CREAM)
	# Small framed menu case on the brick pier below the CAMP blade sign
	w_west.box(st, sb - 0.28, sb + 0.28, y0 + 1.25, y0 + 1.92, z + 0.06, z + 0.14, CHARCOAL, F_METAL, 0.0)
	w_west.quad(st, sb - 0.22, sb + 0.22, y0 + 1.31, y0 + 1.86, z + 0.15, WHITE_CREAM, F_MATTE, 0.0)

	# Main double glass entrance centered at street_access.camp (s = 9.73 m)
	w_west.double_door(st, 8.45, 11.00, y0, y0 + 3.45, z + 0.02, BAR_GLASS, 0.33)
	w_west.canopy(st, 7.80, 11.45, y0 + 3.58, 1.20, 2, 0.14, z + 0.04)
	var camp_pool := w_west.pt(9.73, y0 + 3.35, 1.05)
	world._pool_mark(camp_pool)

	# 3 wide industrial folding-bar dining window bays south of the entry (s = 11.8 .. 21.8)
	var bays := [[11.80, 14.85], [15.45, 18.45], [19.05, 21.85]]
	for i in bays.size():
		var a0: float = bays[i][0]
		var a1: float = bays[i][1]
		w_west.storefront_window(st, a0, a1, y0 + 0.42, y0 + 3.52, z + 0.02, BAR_GLASS, 0.19 + i * 0.24, 3, true)
		w_west.canopy(st, a0 - 0.15, a1 + 0.15, y0 + 3.68, 0.85, 2, 0.11, z + 0.04)
	# Warm brick pier sconces
	for sp: float in [7.45, 11.42, 15.15, 18.75, 22.15]:
		w_west.sconce(st, sp, y0 + 2.55, z + 0.04)

	# North protruding buff-limestone corner wing (e06, e05, e07, e04)
	var lime_edges := [
		[Vector2(110.58, -163.45), Vector2(108.23, -163.63)],
		[Vector2(110.84, -166.77), Vector2(110.58, -163.45)],
		[Vector2(115.12, -166.72), Vector2(110.84, -166.77)],
		[Vector2(115.07, -163.29), Vector2(115.12, -166.72)],
	]
	for idx in lime_edges.size():
		var wl := Wall.new(lime_edges[idx][0], lime_edges[idx][1])
		wl.quad(st, -0.06, wl.length + 0.06, y_bot, y_top, z + 0.04, LIMESTONE, F_STONE, 0.14 + idx * 0.11)
		wl.box(st, -0.08, wl.length + 0.08, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
		if idx == 2:  # north Broad-facing end: recessed window & CAMP header
			wl.storefront_window(st, 0.75, wl.length - 0.75, y0 + 0.85, y0 + 3.15, z + 0.05, BAR_GLASS, 0.51, 2, false)
			wl.canopy(st, 0.55, wl.length - 0.55, y0 + 3.30, 0.80, 2, 0.11, z + 0.05)

	# North-east brick jog (e03, e02) facing Larkin's & Broad
	for ne_edge in [[Vector2(118.30, -162.92), Vector2(115.07, -163.29)], [Vector2(124.37, -160.49), Vector2(118.30, -162.92)]]:
		var wn := Wall.new(ne_edge[0], ne_edge[1])
		wn.quad(st, -0.05, wn.length + 0.05, y_bot, y_frieze, z, MILL_BRICK, F_BRICK, 0.42)
		wn.quad(st, -0.05, wn.length + 0.05, y_frieze, y_top, z + 0.03, LIMESTONE, F_STONE, 0.47)
		wn.box(st, -0.06, wn.length + 0.06, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
		if wn.length > 5.0:
			wn.storefront_window(st, 1.0, wn.length - 1.0, y0 + 0.75, y0 + 3.40, z + 0.02, BAR_GLASS, 0.63, 2, true)

	# South courtyard face (e00): 16.18 m facing walkway between CAMP and Jeni's
	var w_south := Wall.new(Vector2(106.47, -141.21), Vector2(122.59, -139.82))
	w_south.quad(st, -0.06, w_south.length + 0.06, y_bot - 1.2, y_frieze, z, MILL_BRICK, F_BRICK, 0.37)
	w_south.quad(st, -0.06, w_south.length + 0.06, y_frieze, y_top, z + 0.03, LIMESTONE, F_STONE, 0.41)
	w_south.box(st, -0.08, w_south.length + 0.08, y_frieze - 0.12, y_frieze + 0.08, z, z + 0.14, LIMESTONE_BAND, F_STONE, 0.44)
	w_south.box(st, -0.08, w_south.length + 0.08, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
	for i in 3:
		var a0 := 1.15 + float(i) * 4.85
		var a1 := a0 + 3.75
		w_south.storefront_window(st, a0, a1, y0 + 0.55, y0 + 3.50, z + 0.02, BAR_GLASS, 0.28 + i * 0.22, 3, true)
	w_south.canopy(st, 0.90, 14.85, y0 + 3.68, 0.90, 4, 0.12, z + 0.04)
	# Rooftop event pergola dark-steel posts & cross-beams on SE roof edge (guildworks_13.jpg)
	var yp0 := y_top + 0.10
	var yp1 := y_top + 2.55
	for i in 4:
		var ps := lerpf(6.5, 15.6, float(i) / 3.0)
		w_south.box(st, ps - 0.09, ps + 0.09, yp0, yp1, -0.45, -0.25, CHARCOAL, F_METAL, 0.0)
	w_south.box(st, 6.3, 15.8, yp1 - 0.16, yp1 + 0.04, -0.50, -0.20, CHARCOAL, F_METAL, 0.0)
	# Subtle rooftop guardrail along south parapet
	w_south.box(st, 6.3, 15.8, yp0 + 0.96, yp0 + 1.04, -0.42, -0.32, IRON, F_METAL, 0.0)

	# East face (e01): 20.75 m facing DECA courtyard walk
	var w_east := Wall.new(Vector2(122.59, -139.82), Vector2(124.37, -160.49))
	w_east.quad(st, -0.06, w_east.length + 0.06, y_bot - 1.5, y_frieze, z, MILL_BRICK, F_BRICK, 0.55)
	w_east.quad(st, -0.06, w_east.length + 0.06, y_frieze, y_top, z + 0.03, LIMESTONE, F_STONE, 0.61)
	w_east.box(st, -0.08, w_east.length + 0.08, y_top - 0.14, y_top + 0.10, z, z + 0.16, CHARCOAL, F_METAL, 0.0)
	for i in 3:
		var a0 := 2.2 + float(i) * 5.8
		w_east.storefront_window(st, a0, a0 + 3.6, y0 + 0.95, y0 + 3.45, z + 0.02, BAR_GLASS, 0.15 + i * 0.27, 2, true)


# ---------------------------------------------------------------------------
# 2. Jeni's Splendid Ice Creams & Insomnia Cookies (dt_p0110_m0125, 12 E Broad)
# ---------------------------------------------------------------------------
static func _build_jenis_insomnia(st: SurfaceTool, root: Node3D, world: Node3D) -> void:
	var y0 := PLAZA_Y
	var y_bot := y0 - 0.70
	var y_frieze := 16.88
	var y_top := 17.96
	var z := 0.06

	# West courtyard facade (e00): 15.87 m
	# North half (s = 0..7.9): Insomnia Cookies (Suite 6A)
	# South half (s = 7.9..15.87): Jeni's Splendid Ice Creams (Suite 6B, access at s = 13.22 m!)
	var w_west := Wall.new(Vector2(105.58, -133.54), Vector2(104.17, -117.73))
	# Alternating mill brick & buff limestone piers (matches unilock_3b.jpg!)
	w_west.quad(st, -0.06, 15.93, y_bot, y_frieze, z, MILL_BRICK, F_BRICK, 0.19)
	# Limestone pier accents flanking center split and corners
	for pspan in [[-0.06, 0.72], [7.35, 8.55], [15.18, 15.93]]:
		w_west.box(st, pspan[0], pspan[1], y_bot, y_frieze, z, z + 0.08, LIMESTONE, F_STONE, 0.33)
	# Continuous cream limestone upper parapet frieze + dark coping
	w_west.quad(st, -0.06, 15.93, y_frieze, y_top, z + 0.04, LIMESTONE, F_STONE, 0.27)
	w_west.box(st, -0.08, 15.95, y_frieze - 0.10, y_frieze + 0.08, z, z + 0.15, LIMESTONE_BAND, F_STONE, 0.29)
	w_west.box(st, -0.08, 15.95, y_top - 0.12, y_top + 0.10, z, z + 0.17, CHARCOAL, F_METAL, 0.0)
	w_west.box(st, -0.06, 15.93, y_bot, y0 + 0.30, z, z + 0.09, DARK_BRICK, F_STONE, 0.12)

	# --- Suite 6A: Insomnia Cookies (north half, s = 0.72 .. 7.35) ---
	w_west.double_door(st, 1.15, 2.95, y0, y0 + 2.92, z + 0.03, BAR_GLASS, 0.44)
	w_west.storefront_window(st, 3.25, 6.95, y0 + 0.55, y0 + 2.92, z + 0.03, BAR_GLASS, 0.52, 3, false)
	# Midnight-navy fascia sign band with warm gold trim above Insomnia
	w_west.box(st, 0.90, 7.15, y0 + 3.45, y0 + 4.22, z + 0.06, z + 0.18, INSOMNIA_NAVY, F_MATTE, 0.0)
	w_west.box(st, 0.90, 7.15, y0 + 3.43, y0 + 3.48, z + 0.06, z + 0.20, INSOMNIA_GOLD, F_METAL, 0.0)
	w_west.label(root, "INSOMNIA COOKIES", 4.02, y0 + 3.84, z + 0.25, 0.0038, WHITE_CREAM)

	# --- Suite 6B: Jeni's Splendid Ice Creams (south half, s = 8.55 .. 15.18) ---
	# Wide scoop-shop display window + recessed double door aligned with street_access (s = 13.22 m!)
	w_west.storefront_window(st, 8.85, 11.85, y0 + 0.52, y0 + 2.92, z + 0.03, SHOP_GLASS, 0.16, 3, false)
	w_west.double_door(st, 12.15, 14.15, y0, y0 + 2.92, z + 0.03, SHOP_GLASS, 0.29)
	# Cheerful Jeni's terracotta-orange & cream fascia panel on the limestone frieze
	w_west.box(st, 8.75, 14.95, y0 + 3.45, y0 + 4.24, z + 0.06, z + 0.18, JENIS_CORAL, F_MATTE, 0.0)
	w_west.box(st, 8.75, 14.95, y0 + 3.42, y0 + 3.47, z + 0.06, z + 0.20, JENIS_CREAM, F_MATTE, 0.0)
	w_west.label(root, "JENI'S ICE CREAMS", 11.85, y0 + 3.85, z + 0.25, 0.0040, WHITE_CREAM)
	# Cute small coral projecting ice-cream blade medallion at pier s = 8.10
	w_west.box(st, 7.95, 8.20, y0 + 2.25, y0 + 2.85, z + 0.10, z + 0.62, JENIS_CORAL, F_MATTE, 0.0)
	w_west.box(st, 7.92, 8.23, y0 + 2.52, y0 + 2.60, z + 0.08, z + 0.65, CHARCOAL, F_METAL, 0.0)

	# Continuous rod-hung dark steel canopy wrapping west courtyard face (clears planter_2 at y=16.5!)
	w_west.canopy(st, 0.65, 15.25, y0 + 2.98, 1.12, 5, 0.13, z + 0.05)
	for sp: float in [0.40, 7.95, 14.35]:
		w_west.sconce(st, sp, y0 + 2.58, z + 0.08)
	world._pool_mark(w_west.pt(4.0, y0 + 2.85, 0.95))
	world._pool_mark(w_west.pt(13.15, y0 + 2.85, 0.95))

	# North face (e03): 10.73 m facing walkway toward CAMP (unilock_3b.jpg pass-through bar sill!)
	var w_north := Wall.new(Vector2(116.27, -132.58), Vector2(105.58, -133.54))
	w_north.quad(st, -0.06, w_north.length + 0.06, y_bot, y_frieze, z, MILL_BRICK, F_BRICK, 0.41)
	w_north.box(st, 4.95, 5.85, y_bot, y_frieze, z, z + 0.08, LIMESTONE, F_STONE, 0.45)
	w_north.quad(st, -0.06, w_north.length + 0.06, y_frieze, y_top, z + 0.04, LIMESTONE, F_STONE, 0.49)
	w_north.box(st, -0.08, w_north.length + 0.08, y_top - 0.12, y_top + 0.10, z, z + 0.17, CHARCOAL, F_METAL, 0.0)
	w_north.storefront_window(st, 1.15, 4.65, y0 + 0.85, y0 + 2.92, z + 0.03, BAR_GLASS, 0.37, 3, false)
	w_north.storefront_window(st, 6.15, 9.65, y0 + 0.85, y0 + 2.92, z + 0.03, BAR_GLASS, 0.61, 3, false)
	# White stone pass-through counter sill (unilock_3b.jpg!)
	w_north.box(st, 1.05, 4.75, y0 + 0.80, y0 + 0.92, z + 0.04, z + 0.34, WHITE_CREAM, F_STONE, 0.12)
	w_north.box(st, 6.05, 9.75, y0 + 0.80, y0 + 0.92, z + 0.04, z + 0.34, WHITE_CREAM, F_STONE, 0.24)
	w_north.canopy(st, 0.85, 9.95, y0 + 2.98, 0.95, 3, 0.12, z + 0.05)

	# South face (e01): 10.73 m facing DECA / Group Therapy courtyard walk
	var w_south := Wall.new(Vector2(104.17, -117.73), Vector2(114.86, -116.77))
	w_south.quad(st, -0.06, w_south.length + 0.06, y_bot - 1.5, y_frieze, z, MILL_BRICK, F_BRICK, 0.62)
	w_south.quad(st, -0.06, w_south.length + 0.06, y_frieze, y_top, z + 0.04, LIMESTONE, F_STONE, 0.66)
	w_south.box(st, -0.08, w_south.length + 0.08, y_top - 0.12, y_top + 0.10, z, z + 0.17, CHARCOAL, F_METAL, 0.0)
	w_south.storefront_window(st, 1.20, 4.80, y0 + 0.55, y0 + 2.92, z + 0.03, SHOP_GLASS, 0.21, 3, false)
	w_south.storefront_window(st, 5.80, 9.40, y0 + 0.55, y0 + 2.92, z + 0.03, SHOP_GLASS, 0.48, 3, false)
	w_south.canopy(st, 0.95, 9.65, y0 + 2.98, 0.95, 3, 0.12, z + 0.05)

	# East face (e02): 15.87 m facing DECA walkway
	var w_east := Wall.new(Vector2(114.86, -116.77), Vector2(116.27, -132.58))
	w_east.quad(st, -0.06, w_east.length + 0.06, y_bot - 2.0, y_frieze, z, MILL_BRICK, F_BRICK, 0.71)
	w_east.quad(st, -0.06, w_east.length + 0.06, y_frieze, y_top, z + 0.04, LIMESTONE, F_STONE, 0.74)
	w_east.box(st, -0.08, w_east.length + 0.08, y_top - 0.12, y_top + 0.10, z, z + 0.17, CHARCOAL, F_METAL, 0.0)
	for i in 2:
		var a0 := 2.4 + float(i) * 6.4
		w_east.storefront_window(st, a0, a0 + 4.2, y0 + 1.05, y0 + 2.85, z + 0.03, SHOP_GLASS, 0.35 + i * 0.28, 3, false)


# ---------------------------------------------------------------------------
# 3. Mural & Utility Pavilion (dt_p0095_m0132)
#    STRICTLY reserves short east wall e02 (98.25,-128.45)->(99.98,-133.03)
#    for the plaza artist's existing original Greenville mural!
# ---------------------------------------------------------------------------
static func _build_mural_pavilion(st: SurfaceTool, _root: Node3D) -> void:
	var y0 := PLAZA_Y
	var y_bot := y0 - 0.60
	var y_top := 18.88
	var z := 0.06

	# North stage-facing wall (e03): 9.52 m (camperdown_gal6.jpg & camperdown_6692.jpg!)
	var w_n := Wall.new(Vector2(99.98, -133.03), Vector2(91.07, -136.39))
	w_n.quad(st, -0.04, w_n.length + 0.06, y_bot, y_top, z, MILL_BRICK, F_BRICK, 0.14)
	w_n.box(st, -0.06, w_n.length + 0.08, y_top - 0.12, y_top + 0.08, z - 0.02, z + 0.14, CHARCOAL, F_METAL, 0.0)
	w_n.box(st, -0.04, w_n.length + 0.06, y_bot, y0 + 0.22, z, z + 0.08, DARK_BRICK, F_STONE, 0.20)
	# Left (east-end) dark-framed plaza service glass door + cantilevered rod canopy
	w_n.double_door(st, 0.65, 2.05, y0, y0 + 2.55, z + 0.02, SHOP_GLASS, 0.31)
	w_n.canopy(st, 0.45, 2.25, y0 + 2.68, 0.85, 2, 0.11, z + 0.04)
	# Center: stylized geometric woven-textile medallion panel (homage to camperdown_gal6.jpg)
	var mx0 := 3.15
	var mx1 := 6.35
	var my0 := y0 + 0.95
	var my1 := y0 + 4.15
	w_n.box(st, mx0, mx1, my0, my1, z + 0.02, z + 0.08, TEXTILE_TEAL, F_MATTE, 0.0)
	w_n.box(st, mx0 + 0.18, mx1 - 0.18, my0 + 0.18, my1 - 0.18, z + 0.06, z + 0.10, TEXTILE_DEEP, F_MATTE, 0.0)
	# Crisp interlocking woven-loom cream-white geometric knot inside medallion (homage to camperdown_gal6.jpg)
	var mcx := (mx0 + mx1) * 0.5
	var mcy := (my0 + my1) * 0.5
	var z_knot := z + 0.11
	# Outer rotated diamond weave (4 crisp diagonal ribbon struts via beam)
	var dr := 1.08
	var dpts := [
		w_n.pt(mcx, mcy + dr, z_knot),
		w_n.pt(mcx + dr, mcy, z_knot),
		w_n.pt(mcx, mcy - dr, z_knot),
		w_n.pt(mcx - dr, mcy, z_knot),
	]
	for k in 4:
		w_n.beam(st, dpts[k], dpts[(k + 1) % 4], 0.065, WHITE_CREAM, F_MATTE)
	# Inner diagonal cross weave
	var ir := 0.72
	w_n.beam(st, w_n.pt(mcx - ir, mcy - ir, z_knot + 0.01), w_n.pt(mcx + ir, mcy + ir, z_knot + 0.01), 0.055, WHITE_CREAM, F_MATTE)
	w_n.beam(st, w_n.pt(mcx - ir, mcy + ir, z_knot + 0.01), w_n.pt(mcx + ir, mcy - ir, z_knot + 0.01), 0.055, WHITE_CREAM, F_MATTE)
	# Central loom square & shuttle bars
	w_n.box(st, mcx - 0.36, mcx + 0.36, mcy + 0.28, mcy + 0.38, z + 0.09, z + 0.13, WHITE_CREAM, F_MATTE, 0.0)
	w_n.box(st, mcx - 0.36, mcx + 0.36, mcy - 0.38, mcy - 0.28, z + 0.09, z + 0.13, WHITE_CREAM, F_MATTE, 0.0)
	w_n.box(st, mcx - 0.38, mcx - 0.28, mcy - 0.36, mcy + 0.36, z + 0.09, z + 0.13, WHITE_CREAM, F_MATTE, 0.0)
	w_n.box(st, mcx + 0.28, mcx + 0.38, mcy - 0.36, mcy + 0.36, z + 0.09, z + 0.13, WHITE_CREAM, F_MATTE, 0.0)
	# Right pale-grey flush utility door (camperdown_gal6.jpg) + gooseneck wall lamps
	w_n.box(st, 7.15, 8.25, y0, y0 + 2.38, z + 0.02, z + 0.09, SLATE_LIGHT, F_METAL, 0.0)
	w_n.box(st, 7.10, 8.30, y0 + 2.36, y0 + 2.44, z + 0.02, z + 0.11, CHARCOAL, F_METAL, 0.0)
	w_n.sconce(st, 2.72, y0 + 4.35, z + 0.04)
	w_n.sconce(st, 6.75, y0 + 4.35, z + 0.04)

	# West face (e00): 4.90 m facing AC Hotel / Main St approach
	var w_w := Wall.new(Vector2(91.07, -136.39), Vector2(89.35, -131.80))
	w_w.quad(st, -0.06, w_w.length + 0.06, y_bot, y_top, z, MILL_BRICK, F_BRICK, 0.31)
	w_w.box(st, -0.08, w_w.length + 0.08, y_top - 0.12, y_top + 0.08, z - 0.02, z + 0.14, CHARCOAL, F_METAL, 0.0)
	w_w.box(st, -0.06, w_w.length + 0.06, y_bot, y0 + 0.22, z, z + 0.08, DARK_BRICK, F_STONE, 0.24)
	w_w.double_door(st, 1.45, 3.45, y0, y0 + 2.60, z + 0.02, SHOP_GLASS, 0.42)
	w_w.canopy(st, 0.70, 4.20, y0 + 2.75, 0.95, 2, 0.12, z + 0.04)

	# South face (e01): 9.51 m facing Falls Tower / DECA approach
	var w_s := Wall.new(Vector2(89.35, -131.80), Vector2(98.25, -128.45))
	w_s.quad(st, -0.06, w_s.length + 0.04, y_bot, y_top, z, MILL_BRICK, F_BRICK, 0.48)
	w_s.box(st, -0.08, w_s.length + 0.06, y_top - 0.12, y_top + 0.08, z - 0.02, z + 0.14, CHARCOAL, F_METAL, 0.0)
	w_s.box(st, -0.06, w_s.length + 0.04, y_bot, y0 + 0.22, z, z + 0.08, DARK_BRICK, F_STONE, 0.29)
	w_s.storefront_window(st, 1.25, 4.45, y0 + 0.55, y0 + 2.65, z + 0.02, SHOP_GLASS, 0.23, 2, false)
	w_s.double_door(st, 5.25, 7.25, y0, y0 + 2.65, z + 0.02, SHOP_GLASS, 0.56)
	w_s.canopy(st, 0.85, 7.65, y0 + 2.78, 0.95, 3, 0.12, z + 0.04)
	w_s.sconce(st, 8.20, y0 + 2.30, z + 0.04)

	# East wall (e02: (98.25,-128.45)->(99.98,-133.03)): ONLY flush roof parapet coping above y=18.76!
	# ZERO wall cladding, ZERO glazing, ZERO signs so the existing original Greenville mural stays 100% clear!
	var w_e := Wall.new(Vector2(98.25, -128.45), Vector2(99.98, -133.03))
	w_e.box(st, -0.06, w_e.length + 0.06, y_top - 0.12, y_top + 0.08, -0.02, 0.12, CHARCOAL, F_METAL, 0.0)


# ---------------------------------------------------------------------------
# 4. DECA Camperdown Courtyard Base & Tower (dt_p0115_m0090, 320 Falls St)
#    Ground/plaza retail: Group Therapy (Suite G), Southern Tide (Suite F),
#    DECA Leasing + iconic 10-story brick/charcoal/slate/balcony tower + DECA crown!
# ---------------------------------------------------------------------------
static func _build_deca(st: SurfaceTool, root: Node3D, world: Node3D) -> void:
	var y_top := 53.60
	var y_podium := 18.60
	var y_plaza := PLAZA_Y
	var z := 0.08

	# --- North plaza-facing wall (e06): 33.52 m, access_group_therapy at s = 8.59 m ---
	var w_n := Wall.new(Vector2(114.80, -92.76), Vector2(81.32, -94.31))
	var y_gt_ground: float = world.ground_y(Vector2(106.24, -93.68), false, false)
	var y_lo := minf(y_gt_ground, 2.2) - 0.80

	# Lower Falls St / courtyard plinth base (y_lo .. y_plaza): warm brick & pale limestone arcade
	w_n.quad(st, 0.0, w_n.length, y_lo, y_plaza, z, WARM_BRICK, F_BRICK, 0.18)
	w_n.box(st, 0.0, w_n.length, y_plaza - 0.25, y_plaza + 0.12, z, z + 0.18, LIMESTONE_BAND, F_STONE, 0.22)
	# Group Therapy lower Falls St entrance & glowing arcade bays centered at street_access (s = 8.59 m!)
	var yg0 := y_gt_ground
	w_n.double_door(st, 7.45, 9.75, yg0, yg0 + 3.25, z + 0.03, BAR_GLASS, 0.19)
	w_n.storefront_window(st, 2.10, 6.80, yg0 + 0.45, yg0 + 3.25, z + 0.03, BAR_GLASS, 0.34, 3, true)
	w_n.storefront_window(st, 10.35, 15.10, yg0 + 0.45, yg0 + 3.25, z + 0.03, BAR_GLASS, 0.51, 3, true)
	w_n.canopy(st, 1.80, 15.40, yg0 + 3.42, 1.15, 4, 0.14, z + 0.05)
	w_n.box(st, 5.20, 12.10, yg0 + 3.70, yg0 + 4.55, z + 0.06, z + 0.18, GT_TEAL, F_MATTE, 0.0)
	w_n.box(st, 5.20, 12.10, yg0 + 3.66, yg0 + 3.72, z + 0.06, z + 0.20, GT_AMBER, F_MATTE, 0.0)
	w_n.label(root, "GROUP THERAPY", 8.65, yg0 + 4.13, z + 0.25, 0.0044, WHITE_CREAM)
	world._pool_mark(w_n.pt(8.59, yg0 + 3.25, 1.05))
	# Southern Tide lower bay (s = 16.2 .. 24.5)
	var yg_st: float = world.ground_y(Vector2(95.0, -93.6), false, false)
	w_n.storefront_window(st, 16.40, 23.80, yg_st + 0.45, yg_st + 3.25, z + 0.03, SHOP_GLASS, 0.42, 4, true)
	w_n.canopy(st, 16.10, 24.10, yg_st + 3.40, 1.00, 3, 0.12, z + 0.05)

	# Upper plaza-terrace level (y_plaza .. y_podium) visible directly across Camperdown Plaza!
	w_n.quad(st, 0.0, w_n.length, y_plaza, y_podium, z, LIMESTONE, F_STONE, 0.27)
	w_n.box(st, 0.0, w_n.length, y_podium - 0.18, y_podium + 0.12, z, z + 0.22, LIMESTONE_BAND, F_STONE, 0.31)
	# Group Therapy upper plaza-facing bar glass + bold plaza-visible sign (s = 1.6 .. 13.8)
	w_n.storefront_window(st, 1.60, 13.60, y_plaza + 0.35, y_plaza + 3.85, z + 0.03, BAR_GLASS, 0.23, 5, true)
	w_n.canopy(st, 1.35, 13.85, y_plaza + 3.98, 1.05, 4, 0.13, z + 0.05)
	w_n.box(st, 4.10, 11.10, y_plaza + 4.25, y_plaza + 4.98, z + 0.06, z + 0.18, GT_TEAL, F_MATTE, 0.0)
	w_n.label(root, "GROUP THERAPY", 7.60, y_plaza + 4.62, z + 0.25, 0.0042, WHITE_CREAM)
	# Southern Tide plaza-facing storefront (s = 14.8 .. 24.6)
	w_n.storefront_window(st, 14.80, 24.40, y_plaza + 0.35, y_plaza + 3.85, z + 0.03, SHOP_GLASS, 0.58, 4, true)
	w_n.canopy(st, 14.55, 24.65, y_plaza + 3.98, 1.00, 3, 0.13, z + 0.05)
	w_n.box(st, 16.30, 22.90, y_plaza + 4.25, y_plaza + 4.98, z + 0.06, z + 0.18, STIDE_NAVY, F_MATTE, 0.0)
	w_n.label(root, "SOUTHERN TIDE", 19.60, y_plaza + 4.62, z + 0.25, 0.0040, WHITE_CREAM)
	# DECA Leasing glass lobby (s = 25.4 .. 32.4, matches unilock_3b.jpg!)
	w_n.double_door(st, 27.60, 30.20, y_plaza, y_plaza + 3.85, z + 0.03, SHOP_GLASS, 0.72)
	w_n.storefront_window(st, 25.40, 27.45, y_plaza + 0.30, y_plaza + 3.85, z + 0.03, SHOP_GLASS, 0.18, 1, true)
	w_n.storefront_window(st, 30.35, 32.40, y_plaza + 0.30, y_plaza + 3.85, z + 0.03, SHOP_GLASS, 0.38, 1, true)
	w_n.canopy(st, 25.20, 32.60, y_plaza + 3.98, 1.00, 3, 0.13, z + 0.05)
	w_n.label(root, "DECA", 28.90, y_plaza + 4.58, z + 0.18, 0.0042, CHARCOAL)

	# Upper residential tower on north wall (e06, 9 floors y = 18.6 .. 53.6)
	_deca_tower_face(st, root, w_n, y_podium, y_top, z, false)

	# --- West plaza-facing tower arm (e05): 73.57 m behind CAMP & Jeni's! ---
	# Matches camperdown_hero.jpg, camperdown_6692.jpg & deca_ext.jpg!
	var w_w := Wall.new(Vector2(139.73, -161.98), Vector2(114.80, -92.76))
	w_w.quad(st, 0.0, w_w.length, 2.0, y_plaza, z, WARM_BRICK, F_BRICK, 0.29)
	w_w.quad(st, 0.0, w_w.length, y_plaza, y_podium, z, LIMESTONE, F_STONE, 0.34)
	w_w.box(st, 0.0, w_w.length, y_podium - 0.18, y_podium + 0.12, z, z + 0.22, LIMESTONE_BAND, F_STONE, 0.38)
	# Courtyard retail bays along DECA's west podium
	for i in 7:
		var bs := 3.0 + float(i) * 9.8
		w_w.storefront_window(st, bs, bs + 7.2, y_plaza + 0.35, y_plaza + 3.80, z + 0.03, SHOP_GLASS if i % 2 == 0 else BAR_GLASS, fmod(0.15 + i * 0.19, 0.95), 3, true)
		w_w.canopy(st, bs - 0.20, bs + 7.40, y_plaza + 3.94, 0.90, 2, 0.12, z + 0.05)
	# Iconic 9-story alternating brick / charcoal / slate-grey tower + balconies + top-left DECA crown!
	_deca_tower_face(st, root, w_w, y_podium, y_top, z, true)

	# --- North end return of DECA east wing (e04): 20.98 m facing Larkin's / Broad St ---
	var w_ne := Wall.new(Vector2(159.47, -154.87), Vector2(139.73, -161.98))
	w_ne.quad(st, 0.0, w_ne.length, 4.0, y_plaza, z, WARM_BRICK, F_BRICK, 0.41)
	w_ne.quad(st, 0.0, w_ne.length, y_plaza, y_podium, z, LIMESTONE, F_STONE, 0.44)
	w_ne.box(st, 0.0, w_ne.length, y_podium - 0.18, y_podium + 0.12, z, z + 0.22, LIMESTONE_BAND, F_STONE, 0.48)
	w_ne.storefront_window(st, 2.2, 9.6, y_plaza + 0.35, y_plaza + 3.80, z + 0.03, SHOP_GLASS, 0.31, 3, true)
	w_ne.storefront_window(st, 11.2, 18.6, y_plaza + 0.35, y_plaza + 3.80, z + 0.03, BAR_GLASS, 0.57, 3, true)
	_deca_tower_face(st, root, w_ne, y_podium, y_top, z, false)


static func _deca_tower_face(st: SurfaceTool, root: Node3D, w: Wall, y_bot: float, y_top: float, z: float, has_crown_sign: bool) -> void:
	var floors := 9
	var fh := (y_top - 2.6 - y_bot) / float(floors)  # ~3.60 m per residential story
	var y_crown0 := y_top - 2.6
	# Divide wall into ~9.2 m architectural bays alternating charcoal, mill brick, and cool slate-grey (deca_ext.jpg!)
	var nbays := maxi(3, int(round(w.length / 9.4)))
	var bw := w.length / float(nbays)
	var styles := [
		[DARK_BRICK, F_BRICK, true],    # deep charcoal-espresso brick bay with corner balconies
		[MILL_BRICK, F_BRICK, true],    # warm textile-mill red-brown brick bay
		[SLATE_PANEL, F_MATTE, false],  # cool slate-grey fiber-cement vertical bay
		[MILL_BRICK, F_BRICK, true],    # warm brick bay
	]
	for b in nbays:
		var s0 := float(b) * bw
		var s1 := s0 + bw
		var st_idx := b % styles.size()
		var col: Color = styles[st_idx][0]
		var fin: float = styles[st_idx][1]
		var has_balc: bool = styles[st_idx][2]
		var is_crown_bay := has_crown_sign and b <= 1

		# Main cladding shaft
		w.quad(st, s0, s1, y_bot, y_crown0, z, col, fin, fmod(float(b) * 0.21, 0.95))
		# Vertical bay divider shadow fin
		w.box(st, s0 - 0.09, s0 + 0.09, y_bot, y_top, z, z + 0.18, CHARCOAL if fin == F_BRICK else SLATE_LIGHT, F_METAL, 0.0)

		# Floors 0..6 regular apartments; floors 7..8 sky-glass penthouse bays (camperdown_6692.jpg!)
		for f in floors:
			var fy0 := y_bot + float(f) * fh
			var fy1 := fy0 + fh
			var is_penthouse := f >= floors - 2
			if is_penthouse and (b <= 2 or b >= nbays - 2):
				# Double-height sky-reflective blue-teal penthouse curtain wall!
				w.quad(st, s0 + 0.35, s1 - 0.35, fy0 + 0.15, fy1 - 0.12, z + 0.04, TOWER_GLASS, F_RIBBON, fmod(0.25 + b * 0.17 + f * 0.13, 0.95))
				w.box(st, s0 + 0.30, s1 - 0.30, fy0 + 0.02, fy0 + 0.18, z, z + 0.14, LIMESTONE_BAND, F_STONE, 0.0)
				# Mullions
				for m in 3:
					var ms := lerpf(s0 + 0.35, s1 - 0.35, float(m + 1) / 4.0)
					w.box(st, ms - 0.04, ms + 0.04, fy0 + 0.15, fy1 - 0.10, z + 0.02, z + 0.10, CHARCOAL, F_METAL, 0.0)
			else:
				# Two crisp residential window openings per bay
				for k in 2:
					var wa := lerpf(s0 + 0.55, s1 - 0.55, float(k) * 0.52)
					var wb := lerpf(s0 + 0.55, s1 - 0.55, float(k) * 0.52 + 0.44)
					var wy0 := fy0 + (0.18 if has_balc and k == 0 else 0.72)
					var wy1 := fy1 - 0.36
					var wseed := fmod(0.11 + b * 0.29 + f * 0.17 + k * 0.37, 0.96)
					w.quad(st, wa, wb, wy0, wy1, z + 0.04, TOWER_GLASS, F_WIN, wseed)
					w.box(st, wa - 0.05, wb + 0.05, wy1, wy1 + 0.09, z, z + 0.11, CHARCOAL, F_METAL, 0.0)
					w.box(st, wa - 0.05, wb + 0.05, wy0 - 0.09, wy0, z, z + 0.12, LIMESTONE_BAND, F_STONE, 0.0)
				# Cantilevered concrete balcony slab + dark charcoal railing on left window of brick bays
				if has_balc and f >= 1:
					var ba := s0 + 0.42
					var bb := s0 + bw * 0.48
					w.box(st, ba, bb, fy0 - 0.06, fy0 + 0.14, z, z + 0.78, LIMESTONE_BAND, F_STONE, 0.0)
					w.box(st, ba, bb, fy0 + 1.02, fy0 + 1.10, z + 0.70, z + 0.78, CHARCOAL, F_METAL, 0.0)
					w.box(st, ba, ba + 0.07, fy0 + 0.14, fy0 + 1.06, z + 0.70, z + 0.78, CHARCOAL, F_METAL, 0.0)
					w.box(st, bb - 0.07, bb, fy0 + 0.14, fy0 + 1.06, z + 0.70, z + 0.78, CHARCOAL, F_METAL, 0.0)
					# Mid horizontal rail
					w.box(st, ba, bb, fy0 + 0.56, fy0 + 0.61, z + 0.72, z + 0.77, IRON, F_METAL, 0.0)

		# Roof crown parapet band: pale cream concrete on crown bays (for DECA sign!), slate/charcoal elsewhere
		var crown_col := LIMESTONE if is_crown_bay else (SLATE_LIGHT if fin == F_MATTE else CHARCOAL)
		var crown_fin := F_STONE if is_crown_bay else F_MATTE
		w.box(st, s0, s1, y_crown0, y_top, z, z + 0.24, crown_col, crown_fin, 0.22)
		w.box(st, s0, s1, y_top - 0.16, y_top + 0.12, z, z + 0.30, CHARCOAL, F_METAL, 0.0)

	# Iconic top-corner "D E C A" parapet lettering (matches camperdown_6692.jpg & deca_ext.jpg!)
	if has_crown_sign:
		w.label(root, "D E C A", bw * 0.92, y_crown0 + 1.32, z + 0.32, 0.017, WHITE_CREAM, ARCH_RANGE, false)


# ---------------------------------------------------------------------------
# 5. Larkin's & 32 E Broad St Office Building (dt_p0153_m0178, NE corner)
#    Ground floor: dark brick, steel plate cladding, vertical cedar slats,
#    folding glass doors, entry canopy aligned with street_access.larkins!
#    Upper floors: teal curtain wall + horizontal silver sun-louvers (camperdown_gal7.jpg!)
# ---------------------------------------------------------------------------
static func _build_larkins(st: SurfaceTool, root: Node3D, world: Node3D) -> void:
	var y_top := 35.42
	var y_podium := 16.55
	var z := 0.06

	# West plaza-facing facade (e01): 21.22 m, access_larkins at s = 17.29 m
	var w_w := Wall.new(Vector2(135.44, -195.01), Vector2(133.21, -173.91))
	var y_acc: float = world.ground_y(Vector2(132.74, -177.91), false, false)
	var y0 := y_acc
	var y_bot := y0 - 1.20

	# Ground-level Larkin's restaurant facade (y_bot .. y_podium): dark espresso brick + cedar slats
	w_w.quad(st, 0.0, w_w.length, y_bot, y_podium, z, ESPRESSO_BRICK, F_BRICK, 0.22)
	w_w.box(st, 0.0, w_w.length, y_podium - 0.24, y_podium + 0.12, z, z + 0.20, CHARCOAL, F_METAL, 0.0)
	# Vertical warm cedar wood slat panels framing the entry & bar bays (DRB approved design!)
	for cspan: Array in [[0.45, 2.35], [13.55, 15.15], [19.45, 20.95]]:
		var c0: float = cspan[0]
		var c1: float = cspan[1]
		w_w.quad(st, c0, c1, y0 + 0.20, y_podium - 0.24, z + 0.03, CEDAR_DARK, F_MATTE, 0.0)
		var nslats := int(floor((c1 - c0) / 0.19))
		for k in nslats:
			var sx := c0 + 0.06 + float(k) * 0.19
			w_w.box(st, sx, sx + 0.08, y0 + 0.22, y_podium - 0.28, z + 0.04, z + 0.12, CEDAR, F_MATTE, 0.0)

	# Large dark-aluminum folding glass restaurant/bar bays (s = 2.6 .. 13.2)
	w_w.storefront_window(st, 2.65, 7.65, y0 + 0.32, y0 + 3.85, z + 0.03, BAR_GLASS, 0.18, 4, true)
	w_w.storefront_window(st, 8.20, 13.20, y0 + 0.32, y0 + 3.85, z + 0.03, BAR_GLASS, 0.43, 4, true)
	# Prominent main entrance right at street_access.larkins (s = 17.29 m)
	w_w.double_door(st, 15.70, 18.85, y0, y0 + 3.85, z + 0.03, BAR_GLASS, 0.62, CHARCOAL, LARKINS_GOLD)
	# Dark steel & warm cedar-soffit entry canopy + continuous bar canopy
	w_w.canopy(st, 2.35, 13.45, y0 + 4.02, 1.05, 4, 0.14, z + 0.05)
	w_w.canopy(st, 15.10, 19.40, y0 + 4.10, 1.35, 2, 0.18, z + 0.05)
	# Bold dark-steel & warm gold "LARKIN'S" frieze sign band high on the podium (clears plaza planter cleanly!)
	w_w.box(st, 14.30, 20.15, y_podium - 1.35, y_podium - 0.30, z + 0.08, z + 0.22, IRON, F_METAL, 0.0)
	w_w.box(st, 14.30, 20.15, y_podium - 1.38, y_podium - 1.32, z + 0.08, z + 0.25, LARKINS_GOLD, F_METAL, 0.0)
	w_w.label(root, "LARKIN'S", 17.22, y_podium - 0.82, z + 0.30, 0.0056, LARKINS_GOLD)
	for sp: float in [2.45, 7.92, 13.38, 15.35, 19.20]:
		w_w.sconce(st, sp, y0 + 2.65, z + 0.06)
	world._pool_mark(w_w.pt(17.29, y0 + 3.85, 1.15))

	# Upper 4 office floors (y = 16.55 .. 35.4): pale silver cladding + sky-teal curtain wall + horizontal sun louvers!
	_office_curtain_upper(st, w_w, y_podium, y_top, z)

	# South plaza-facing facade (e02): 16.42 m facing CAMP & plaza
	var w_s := Wall.new(Vector2(133.21, -173.91), Vector2(148.61, -168.20))
	var y_s: float = world.ground_y(Vector2(140.9, -171.1), false, false)
	w_s.quad(st, 0.0, w_s.length, y_s - 1.20, y_podium, z, ESPRESSO_BRICK, F_BRICK, 0.35)
	w_s.box(st, 0.0, w_s.length, y_podium - 0.24, y_podium + 0.12, z, z + 0.20, CHARCOAL, F_METAL, 0.0)
	# Cedar accent pier at SW corner
	for k in 8:
		var sx := 0.40 + float(k) * 0.19
		w_s.box(st, sx, sx + 0.08, y_s + 0.20, y_podium - 0.28, z + 0.04, z + 0.12, CEDAR, F_MATTE, 0.0)
	w_s.storefront_window(st, 2.30, 8.20, y_s + 0.35, y_s + 3.85, z + 0.03, BAR_GLASS, 0.29, 4, true)
	w_s.storefront_window(st, 9.00, 14.80, y_s + 0.35, y_s + 3.85, z + 0.03, BAR_GLASS, 0.54, 4, true)
	w_s.canopy(st, 2.00, 15.10, y_s + 4.02, 1.05, 4, 0.14, z + 0.05)
	w_s.box(st, 2.30, 8.20, y_podium - 1.35, y_podium - 0.30, z + 0.08, z + 0.22, IRON, F_METAL, 0.0)
	w_s.box(st, 2.30, 8.20, y_podium - 1.38, y_podium - 1.32, z + 0.08, z + 0.25, LARKINS_GOLD, F_METAL, 0.0)
	w_s.label(root, "LARKIN'S", 5.25, y_podium - 0.82, z + 0.30, 0.0054, LARKINS_GOLD)
	_office_curtain_upper(st, w_s, y_podium, y_top, z)


static func _office_curtain_upper(st: SurfaceTool, w: Wall, y_bot: float, y_top: float, z: float) -> void:
	# Matches left building in camperdown_gal7.jpg & deca_ext.jpg: silver-grey metal frame + teal curtain glass + projecting horizontal louvers!
	var y_parapet := y_top - 2.30
	w.quad(st, 0.0, w.length, y_bot, y_parapet, z, SLATE_LIGHT, F_MATTE, 0.0)
	w.box(st, 0.0, w.length, y_parapet, y_top, z, z + 0.14, SILVER, F_MATTE, 0.0)
	w.box(st, 0.0, w.length, y_top - 0.14, y_top + 0.10, z, z + 0.20, CHARCOAL, F_METAL, 0.0)
	var floors := 4
	var fh := (y_parapet - y_bot) / float(floors)
	for f in floors:
		var fy0 := y_bot + float(f) * fh
		var fy1 := fy0 + fh
		# Continuous recessed teal-sky ribbon curtain wall
		w.quad(st, 0.65, w.length - 0.65, fy0 + 0.22, fy1 - 0.14, z + 0.04, Color("73aebf"), F_RIBBON, fmod(0.20 + f * 0.23, 0.95))
		# Vertical silver mullions
		var cols := maxi(4, int(round((w.length - 1.3) / 2.2)))
		for c in cols + 1:
			var cx := lerpf(0.65, w.length - 0.65, float(c) / float(cols))
			w.box(st, cx - 0.04, cx + 0.04, fy0 + 0.16, fy1 - 0.08, z + 0.03, z + 0.11, SILVER, F_METAL, 0.0)
		# Signature projecting horizontal silver sun-louver eyebrow (camperdown_gal7.jpg!)
		w.box(st, 0.55, w.length - 0.55, fy1 - 0.17, fy1 - 0.04, z + 0.04, z + 0.86, SILVER, F_METAL, 0.0)
		w.box(st, 0.55, w.length - 0.55, fy1 - 0.19, fy1 - 0.14, z + 0.78, z + 0.88, CHARCOAL, F_METAL, 0.0)


# ---------------------------------------------------------------------------
# 6. AC Hotel Courtyard Facade & Perfect Buns Walk-Up Window (dt_p0070_m0163)
#    Replaces the generic red-brick warehouse courtyard face with the real
#    pale-grey stone 2-story podium, modern white & cool-grey upper hotel bays
#    (camperdown_gal6.jpg), hotel courtyard entries, and the colorful Perfect
#    Buns walk-up burger window centered at street_access (78.93,-144.04 -> s=25.57).
#    Strictly starts at s = 0.25 m (no projection past corner into Main St stairs e08!).
# ---------------------------------------------------------------------------
static func _build_ac_perfect_buns(st: SurfaceTool, root: Node3D, world: Node3D) -> void:
	# East courtyard wall (e09): (69.76,-120.16) -> (88.55,-172.59), len = 55.70 m
	# Measured dt_p0070_m0163.glb main wall p95 = +0.161 m along s = 0..50 m.
	var w_e := Wall.new(Vector2(69.76, -120.16), Vector2(88.55, -172.59))
	var y0 := PLAZA_Y
	var y_bot := y0 - 0.80
	var y_pod := 21.15   # 2-story pale-cool-grey stone podium top (camperdown_gal6.jpg)
	var y_top := 45.55   # AC Hotel roofline
	var z := 0.21        # cleanly clears December loft wall (p95=+0.161 m)
	var s_start := 0.25  # stays behind (69.76,-120.16) corner -> ZERO protrusion into e08!
	var s_end := 50.25   # wraps cleanly into the NE jog corner

	# --- 2-story pale-cool-grey stone courtyard podium (y_bot .. y_pod) ---
	w_e.quad(st, s_start, s_end, y_bot, y_pod, z, AC_STONE, F_STONE, 0.16)
	w_e.box(st, s_start, s_end, y_pod - 0.18, y_pod + 0.10, z - 0.02, z + 0.14, CHARCOAL, F_METAL, 0.0)
	w_e.box(st, s_start, s_end, y0 + 3.62, y0 + 3.74, z, z + 0.08, AC_GREY, F_STONE, 0.24)
	w_e.box(st, s_start, s_end, y_bot, y0 + 0.24, z, z + 0.06, CHARCOAL, F_STONE, 0.11)

	# Ground-level AC Hotel courtyard glass entries & dining bays (camperdown_gal6.jpg!)
	# South hotel courtyard lobby bay (s = 3.2 .. 11.2)
	w_e.storefront_window(st, 3.20, 6.40, y0 + 0.24, y0 + 3.40, z + 0.02, SHOP_GLASS, 0.21, 2, true)
	w_e.double_door(st, 6.90, 9.50, y0, y0 + 3.40, z + 0.02, SHOP_GLASS, 0.37)
	w_e.canopy(st, 6.45, 9.95, y0 + 3.52, 0.95, 2, 0.12, z + 0.02)
	w_e.storefront_window(st, 10.20, 14.20, y0 + 0.24, y0 + 3.40, z + 0.02, SHOP_GLASS, 0.54, 3, true)
	# Mid-south courtyard lounge bay (s = 15.6 .. 21.0)
	w_e.double_door(st, 16.00, 18.60, y0, y0 + 3.40, z + 0.02, BAR_GLASS, 0.68)
	w_e.canopy(st, 15.60, 19.00, y0 + 3.52, 0.95, 2, 0.14, z + 0.02)
	# Crisp AC HOTEL marquee fascia mounted cleanly on the front face of the entrance canopy
	w_e.box(st, 15.85, 18.75, y0 + 3.54, y0 + 3.96, z + 0.88, z + 0.99, CHARCOAL, F_METAL, 0.0)
	w_e.label(root, "AC HOTEL", 17.30, y0 + 3.76, z + 1.05, 0.0034, WHITE_CREAM)
	world._pool_mark(w_e.pt(17.30, y0 + 3.25, 0.95))

	# North hotel courtyard bays (s = 30.2 .. 48.4)
	w_e.storefront_window(st, 30.40, 35.20, y0 + 0.24, y0 + 3.40, z + 0.02, SHOP_GLASS, 0.19, 3, true)
	w_e.double_door(st, 36.20, 39.00, y0, y0 + 3.40, z + 0.02, SHOP_GLASS, 0.45)
	w_e.canopy(st, 35.80, 39.40, y0 + 3.52, 0.95, 2, 0.12, z + 0.02)
	w_e.storefront_window(st, 40.40, 48.20, y0 + 0.24, y0 + 3.40, z + 0.02, BAR_GLASS, 0.62, 4, true)

	# 2nd-story paired tall dark-framed AC Hotel windows across stone podium (y = 17.55 .. 20.55)
	for i in 8:
		var ws := 2.4 + float(i) * 5.95
		if ws + 4.4 > s_end - 0.6:
			break
		w_e.storefront_window(st, ws, ws + 2.05, y0 + 4.05, y_pod - 0.55, z + 0.02, TOWER_GLASS, fmod(0.14 + i * 0.21, 0.95), 1, false, F_WIN)
		w_e.storefront_window(st, ws + 2.35, ws + 4.40, y0 + 4.05, y_pod - 0.55, z + 0.02, TOWER_GLASS, fmod(0.39 + i * 0.17, 0.95), 1, false, F_WIN)

	# --- Integrated Perfect Buns Walk-Up Burger Window (centered on street_access s = 25.57 m) ---
	# Counter ledge stops at z = 0.42 m, staying cleanly behind the existing chalkboard easel at out_z = +0.58 m!
	var sc := 25.57
	var s0 := sc - 3.15
	var s1 := sc + 3.15
	w_e.box(st, s0 - 0.10, s1 + 0.10, y0 - 0.25, y0 + 3.44, z - 0.02, z + 0.06, CHARCOAL, F_METAL, 0.0)
	w_e.box(st, s0, s1, y0 - 0.20, y0 + 0.96, z + 0.02, z + 0.10, SLATE_LIGHT, F_STONE, 0.15)
	# Brushed stainless walk-up service counter ledge (z = 0.24 .. 0.42 m, clears easel at 0.58 m!)
	w_e.box(st, s0 + 0.95, s1 - 0.95, y0 + 0.94, y0 + 1.04, z + 0.04, z + 0.21, SILVER, F_METAL, 0.0)
	# Playful color-block sidelight panels (teal, cobalt, lime, gold — perfect_buns_window.jpg!)
	w_e.quad(st, s0 + 0.10, s0 + 1.05, y0 + 1.04, y0 + 2.55, z + 0.07, PB_TEAL, F_MATTE, 0.0)
	w_e.quad(st, s0 + 0.24, s0 + 0.92, y0 + 1.32, y0 + 2.26, z + 0.085, PB_COBALT, F_MATTE, 0.0)
	w_e.quad(st, s0 + 0.38, s0 + 0.78, y0 + 1.54, y0 + 1.98, z + 0.10, PB_GOLD, F_MATTE, 0.0)
	w_e.quad(st, s1 - 1.05, s1 - 0.10, y0 + 1.04, y0 + 2.55, z + 0.07, PB_LIME, F_MATTE, 0.0)
	w_e.quad(st, s1 - 0.92, s1 - 0.24, y0 + 1.32, y0 + 2.26, z + 0.085, PB_TEAL, F_MATTE, 0.0)
	w_e.quad(st, s1 - 0.78, s1 - 0.38, y0 + 1.54, y0 + 1.98, z + 0.10, PB_GOLD, F_MATTE, 0.0)
	# Glowing walk-up ordering window + stacked open bifold black window leaf
	w_e.quad(st, s0 + 1.15, s1 - 1.15, y0 + 1.04, y0 + 2.55, z + 0.07, BAR_GLASS, F_SHOP, 0.22)
	w_e.box(st, s0 + 1.12, s0 + 1.34, y0 + 1.04, y0 + 2.54, z + 0.07, z + 0.24, IRON, F_METAL, 0.0)
	w_e.box(st, s0 + 1.55, s1 - 1.55, y0 + 2.02, y0 + 2.46, z + 0.08, z + 0.12, PB_COBALT, F_MATTE, 0.0)
	w_e.box(st, s0 + 1.60, s1 - 1.60, y0 + 2.40, y0 + 2.46, z + 0.09, z + 0.13, PB_GOLD, F_LAMP, 0.4)
	# Color-block transom + crisp bold white "PERFECT BUNS" sign (clear depth offset!)
	w_e.box(st, s0, s1, y0 + 2.54, y0 + 2.64, z + 0.02, z + 0.14, IRON, F_METAL, 0.0)
	w_e.quad(st, s0 + 0.10, s0 + 1.15, y0 + 2.64, y0 + 3.34, z + 0.07, PB_COBALT, F_MATTE, 0.0)
	w_e.quad(st, s0 + 1.22, s1 - 1.22, y0 + 2.64, y0 + 3.34, z + 0.07, PB_TEAL, F_MATTE, 0.0)
	w_e.quad(st, s1 - 1.15, s1 - 0.10, y0 + 2.64, y0 + 3.34, z + 0.07, PB_LIME, F_MATTE, 0.0)
	w_e.label(root, "PERFECT BUNS", sc, y0 + 2.99, z + 0.18, 0.0042, WHITE_CREAM)
	w_e.canopy(st, s0 - 0.15, s1 + 0.15, y0 + 3.46, 1.00, 3, 0.14, z + 0.02)
	world._pool_mark(w_e.pt(sc, y0 + 3.10, 1.05))

	# --- Upper 6 AC Hotel courtyard stories (y = 21.15 .. 45.55, camperdown_gal6.jpg!) ---
	# Alternating bright warm-white & soft cool-grey vertical bands + dark paired hotel windows + copper roof accent!
	var nbays := 8
	var bw := (s_end - s_start) / float(nbays)
	var floors := 6
	var fh := (y_top - 1.4 - y_pod) / float(floors)
	for b in nbays:
		var ba := s_start + float(b) * bw
		var bb := ba + bw
		var bay_col := AC_WHITE if b % 2 == 1 else AC_GREY
		w_e.quad(st, ba, bb, y_pod, y_top - 1.4, z, bay_col, F_MATTE, 0.0)
		for f in floors:
			var fy0 := y_pod + float(f) * fh
			var fy1 := fy0 + fh
			var wy0 := fy0 + 0.72
			var wy1 := fy1 - 0.42
			var is_top_lounge := f == floors - 1 and b >= 2 and b <= 5
			if is_top_lounge:
				# Juniper rooftop lounge glass strip
				w_e.quad(st, ba + 0.35, bb - 0.35, wy0 - 0.30, wy1 + 0.10, z + 0.04, TOWER_GLASS, F_RIBBON, fmod(0.22 + b * 0.19, 0.95))
			else:
				# Paired dark-framed AC Hotel windows (camperdown_gal6.jpg!)
				for k in 2:
					var wa := lerpf(ba + 0.52, bb - 0.52, float(k) * 0.52)
					var wb := lerpf(ba + 0.52, bb - 0.52, float(k) * 0.52 + 0.44)
					w_e.quad(st, wa, wb, wy0, wy1, z + 0.04, TOWER_GLASS, F_WIN, fmod(0.13 + b * 0.23 + f * 0.19 + k * 0.31, 0.96))
					w_e.box(st, wa - 0.05, wb + 0.05, wy1, wy1 + 0.08, z, z + 0.10, CHARCOAL, F_METAL, 0.0)
					w_e.box(st, wa - 0.05, wb + 0.05, wy0 - 0.08, wy0, z, z + 0.10, CHARCOAL, F_METAL, 0.0)
		# Clean top parapet & warm copper-terracotta accent crown band (camperdown_gal6.jpg!)
		var top_col := AC_COPPER if (b >= 3 and b <= 5) else AC_WHITE
		w_e.box(st, ba, bb, y_top - 1.4, y_top, z, z + 0.16, top_col, F_MATTE, 0.0)
		w_e.box(st, ba, bb, y_top - 0.14, y_top + 0.10, z, z + 0.22, CHARCOAL, F_METAL, 0.0)
