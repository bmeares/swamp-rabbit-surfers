extends RefCounted
## Wade Hampton Boulevard corridor polish (Chick Springs to Karen & east).
## Four locally distinctive, survey-fitted roadside sites:
##   1. Hall of Fame Sports Grill (531 Wade Hampton Blvd) — visible in `chick_springs`
##   2. Bridge City Coffee Flagship (1520 Wade Hampton Blvd) — visible in `karen`
##   3. Hampton North Storefront Row & Pylon (1540 Wade Hampton Blvd) — visible in `karen`
##   4. The Clock Drive-In (1844 Wade Hampton Blvd, est. 1954) — east-corridor anchor
##
## All geometry batches into one opaque MeshInstance3D per site using the existing
## `court_square.gdshader` (including live Greenville-time clock faces on finish 14)
## plus crisp distance-culled Label3D signage using the game's existing fonts.
## No external textures, no GLBs, no unverified brands, and no edits to roads,
## sidewalks, traffic, signals, or indexed parking.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ARCH_RANGE := 460.0
const SIGN_FAR := 320.0
const SIGN_NEAR := 210.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_FLUTES := 9.0
const F_RIBBON := 13.0
const F_CLOCK := 14.0

# Site 1: 531 Wade Hampton Blvd — Hall of Fame Sports Grill
const HOF_ORIG := Vector2(1956.70, -2395.02)
const HOF_ALONG := Vector2(0.801206, -0.598389)
const HOF_OUT := Vector2(0.598389, 0.801206)

# Site 2: 1520 Wade Hampton Blvd — Bridge City Coffee Flagship
const BCC_ORIG := Vector2(2933.65, -3031.35)
const BCC_ALONG := Vector2(-0.792037, 0.610473)
const BCC_OUT := Vector2(-0.610473, -0.792037)

# Site 3: 1540 Wade Hampton Blvd — Hampton North Storefront Row
const HN_ORIG := Vector2(2993.16, -3064.85)
const HN_ALONG := Vector2(-0.791998, 0.610523)
const HN_OUT := Vector2(-0.610523, -0.791998)

# Site 4: 1844 Wade Hampton Blvd — The Clock Drive-In (1954)
const CLK_ORIG := Vector2(3631.78, -3590.59)
const CLK_ALONG := Vector2(-0.707832, 0.706381)
const CLK_OUT := Vector2(-0.706381, -0.707832)

# Palette (sRGB vertex colours; court_square.gdshader squares them to linear)
const BRICK_WARM := Color("944b39")
const BRICK_DINER := Color("923c2e")
const BRICK_CREAM := Color("ece2cf")
const BRICK_PLAZA := Color("96523e")
const CEDAR_GRAY := Color("887968")
const MANSARD_DARK := Color("26211e")
const MANSARD_RIB := Color("332d29")
const CHARCOAL := Color("23272c")
const DARK_BRONZE := Color("352f2b")
const SILVER := Color("cfd6dc")
const WHITE_FASCIA := Color("f3efe6")
const CREAM_TRIM := Color("efe5d1")
const CONCRETE := Color("d5cfc2")
const STONE_DARK := Color("595754")
const HOF_BLUE := Color("1f5ca8")
const CLOCK_BLUE := Color("1b4ea8")
const DINER_RED := Color("bf302b")
const GOLD_ACCENT := Color("e2b254")
const GLASS_WARM := Color("c9d3d6")
const GLASS_COOL := Color("9eb2bd")
const LAMP_WARM := Color("ffe3a6")
const SHRUB_GREEN := Color("4f7443")
const SHRUB_LIGHT := Color("698c4d")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _site_pt(orig: Vector2, along: Vector2, out: Vector2, x: float, z: float) -> Vector2:
	return orig + along * x + out * z


static func _site_basis(along: Vector2, out: Vector2) -> Basis:
	return Basis(Vector3(along.x, 0.0, along.y), Vector3.UP, Vector3(out.x, 0.0, out.y))


static func _site_rect(orig: Vector2, along: Vector2, out: Vector2, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([
		_site_pt(orig, along, out, x0, z0),
		_site_pt(orig, along, out, x1, z0),
		_site_pt(orig, along, out, x1, z1),
		_site_pt(orig, along, out, x0, z1),
	])


static func _add_box_collider(w, orig: Vector2, along: Vector2, out: Vector2, x0: float, x1: float, z0: float, z1: float, y_base: float, h: float) -> void:
	var solid := BoxShape3D.new()
	solid.size = Vector3(x1 - x0, h + 4.0, z1 - z0)
	var mid := _site_pt(orig, along, out, (x0 + x1) * 0.5, (z0 + z1) * 0.5)
	var xf := Transform3D(_site_basis(along, out), Vector3(mid.x, y_base + (h - 4.0) * 0.5, mid.y))
	w._collide(solid, xf)


static func _sample_ground(w, orig: Vector2, along: Vector2, out: Vector2, x: float, z: float) -> float:
	return w.ground_y(_site_pt(orig, along, out, x, z), false, false)


## Called in world_builder._cached_span() right after PICKWICK.reserve(self).
## Claims the exact five surveyed building/canopy footprints so corridor_buildings.gd
## skips their generic extrusions, and installs accurate wall/pylon colliders while
## keeping covered walkways, carhop drive-in canopies, sidewalks, and roads clear.
static func reserve(w) -> void:
	# 1. 531 Hall of Fame Sports Grill (footprint + roadside pylon plinth)
	var hof_y := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, 0.0, 12.4)
	w._index_poly(_site_rect(HOF_ORIG, HOF_ALONG, HOF_OUT, -7.85, 7.88, -12.5, 12.5))
	_add_box_collider(w, HOF_ORIG, HOF_ALONG, HOF_OUT, -7.79, 7.83, -12.46, 12.44, hof_y, 5.5)
	var hof_py_y := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, -4.2, 19.8)
	_add_box_collider(w, HOF_ORIG, HOF_ALONG, HOF_OUT, -4.7, -3.7, 18.5, 21.1, hof_py_y, 6.8)

	# 2. 1520 Bridge City Coffee (footprint + small roadside monument)
	var bcc_y := _sample_ground(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 0.0, 11.0)
	w._index_poly(_site_rect(BCC_ORIG, BCC_ALONG, BCC_OUT, -6.3, 6.3, -11.1, 11.1))
	_add_box_collider(w, BCC_ORIG, BCC_ALONG, BCC_OUT, -6.21, 6.21, -11.03, 11.03, bcc_y, 5.2)
	var bcc_sg_y := _sample_ground(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 6.6, 23.8)
	_add_box_collider(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 6.1, 7.1, 22.6, 25.0, bcc_sg_y, 2.7)

	# 3. 1540 Hampton North Storefront Row
	# Index the recessed building wall footprint (z = -5.0..17.75): it overlaps
	# ~88% of the surveyed corridor_buildings.bin ring so the generic box is
	# suppressed, while leaving the 2.56 m covered walkway (z = 17.75..20.31)
	# free of both wall colliders and bld_grid interiors.
	var hn_y := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 7.0, 18.0)
	w._index_poly(_site_rect(HN_ORIG, HN_ALONG, HN_OUT, -39.01, 53.33, -5.0, 17.75))
	_add_box_collider(w, HN_ORIG, HN_ALONG, HN_OUT, -39.01, 53.33, -1.2, 17.75, hn_y, 5.2)
	var hn_py_y := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 50.0, 36.8)
	_add_box_collider(w, HN_ORIG, HN_ALONG, HN_OUT, 49.4, 50.6, 35.4, 38.2, hn_py_y, 7.4)

	# 4. 1844 The Clock Drive-In (diner + detached open carhop canopy + clock pylon)
	# Index the enclosed diner/kitchen ring plus a small post-footing marker inside
	# the detached canopy ring so corridor_buildings.gd skips both generic boxes,
	# while the entire drive-in canopy bay remains open and ride-through clear.
	var clk_y := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, -1.0, 22.0)
	w._index_poly(_site_rect(CLK_ORIG, CLK_ALONG, CLK_OUT, -5.83, 2.05, 6.85, 22.73))
	w._index_poly(_site_rect(CLK_ORIG, CLK_ALONG, CLK_OUT, -5.83, 5.12, -15.84, 6.85))
	w._index_poly(_site_rect(CLK_ORIG, CLK_ALONG, CLK_OUT, 11.10, 11.65, 9.50, 10.05))
	_add_box_collider(w, CLK_ORIG, CLK_ALONG, CLK_OUT, -5.83, 2.05, 6.85, 22.73, clk_y, 3.6)
	_add_box_collider(w, CLK_ORIG, CLK_ALONG, CLK_OUT, -5.83, 5.12, -15.84, 6.85, clk_y, 3.6)
	var clk_py_y := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, 8.2, 23.0)
	_add_box_collider(w, CLK_ORIG, CLK_ALONG, CLK_OUT, 7.55, 8.85, 21.75, 24.25, clk_py_y, 7.4)


## Called inside world_builder._authored_detail("plazas", ...) for native builds.
## Emits four batched MeshInstance3D subtrees + crisp Label3D signage under one
## WadeHampton Node3D that packs cleanly into static_detail_cache.
static func build(w) -> void:
	if w.server:
		return
	var root := Node3D.new()
	root.name = "WadeHampton"
	w.add_child(root)
	_build_hall_of_fame(w, root)
	_build_bridge_city(w, root)
	_build_hampton_north(w, root)
	_build_clock_drive_in(w, root)


# =============================================================================
# Site 1: 531 Wade Hampton Blvd — Hall of Fame Sports Grill
# =============================================================================
static func _build_hall_of_fame(w, parent: Node3D) -> void:
	var site := _make_site_node(parent, "HallOfFame_531", HOF_ORIG, HOF_ALONG, HOF_OUT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var yf := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, 0.0, 12.4)
	var ys := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, -7.8, 4.0)
	var yb := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, 0.0, -12.4)
	var y_floor := maxf(yf, ys)
	var y_bot := minf(minf(yf, ys), yb) - 2.4
	var y_eave := y_floor + 4.55
	var y_top := y_floor + 5.42

	# Main warm-brick grill shell + stone plinth + charcoal coping + royal-blue fascia band
	_box(st, -7.79, 7.83, y_bot, y_top, -12.46, 12.44, BRICK_WARM, F_BRICK, 0.17)
	_box(st, -7.84, 7.88, y_bot, y_floor + 0.45, -12.50, 12.48, STONE_DARK, F_STONE, 0.21)
	_box(st, -7.96, 8.00, y_eave, y_top - 0.14, -12.60, 12.60, HOF_BLUE, F_MATTE, 0.0)
	_box(st, -8.02, 8.06, y_top - 0.16, y_top + 0.08, -12.66, 12.66, CHARCOAL, F_METAL, 0.0)
	_box(st, -7.92, 7.96, y_eave - 0.08, y_eave + 0.02, -12.56, 12.56, CREAM_TRIM, F_MATTE, 0.0)

	# Exposed cedar timber rafter tails under the royal-blue fascia (ref_hof_1.jpg)
	for i in 12:
		var rx := lerpf(-7.1, 7.1, float(i) / 11.0)
		_box(st, rx - 0.07, rx + 0.07, y_eave - 0.22, y_eave - 0.02, 12.40, 12.92, CEDAR_GRAY, F_MATTE, 0.0)
	for i in 10:
		var rz := lerpf(-2.0, 11.6, float(i) / 9.0)
		_box(st, -8.28, -7.76, y_eave - 0.22, y_eave - 0.02, rz - 0.07, rz + 0.07, CEDAR_GRAY, F_MATTE, 0.0)

	# Front SE Wade Hampton facade (z = +12.44): weathered cedar surround, double-stacked
	# commercial garage-door patio windows, central vestibule entry, sconces & steel canopy.
	_box(st, -7.75, 7.79, y_floor + 0.42, y_eave - 0.06, 12.36, 12.52, CEDAR_GRAY, F_MATTE, 0.0)
	# Flanking commercial roll-up patio glazing bays (left & right of entry)
	for bay in [[-7.15, -2.55, 0.19], [2.55, 7.15, 0.47]]:
		var bx0: float = bay[0]
		var bx1: float = bay[1]
		var seed: float = bay[2]
		_box(st, bx0 - 0.08, bx1 + 0.08, y_floor + 0.45, y_floor + 3.95, 12.46, 12.56, CHARCOAL, F_METAL, 0.0)
		var cols := 2
		for c in cols:
			var cx0 := lerpf(bx0, bx1, float(c) / cols) + 0.05
			var cx1 := lerpf(bx0, bx1, float(c + 1) / cols) - 0.05
			_quad_pz(st, cx0, cx1, y_floor + 0.92, y_floor + 2.38, 12.57, GLASS_WARM, F_SHOP, seed + c * 0.13)
			_quad_pz(st, cx0, cx1, y_floor + 2.48, y_floor + 3.86, 12.57, GLASS_WARM, F_SHOP, seed + 0.29 + c * 0.11)
		_box(st, bx0, bx1, y_floor + 2.38, y_floor + 2.48, 12.50, 12.60, CHARCOAL, F_METAL, 0.0)
		_box(st, (bx0 + bx1) * 0.5 - 0.05, (bx0 + bx1) * 0.5 + 0.05, y_floor + 0.88, y_floor + 3.92, 12.50, 12.61, CHARCOAL, F_METAL, 0.0)

	# Central double entrance doors + projecting steel entry canopy + warm sconces
	_box(st, -2.10, 2.10, y_floor, y_floor + 3.25, 12.44, 12.56, CHARCOAL, F_METAL, 0.0)
	_quad_pz(st, -1.92, -0.06, y_floor + 0.08, y_floor + 2.55, 12.57, GLASS_WARM, F_SHOP, 0.63)
	_quad_pz(st, 0.06, 1.92, y_floor + 0.08, y_floor + 2.55, 12.57, GLASS_WARM, F_SHOP, 0.69)
	_quad_pz(st, -1.92, 1.92, y_floor + 2.65, y_floor + 3.16, 12.57, GLASS_WARM, F_WIN, 0.72)
	_box(st, -0.06, 0.06, y_floor, y_floor + 2.60, 12.52, 12.62, SILVER, F_METAL, 0.0)
	for sx: float in [-0.24, 0.24]:
		_box(st, sx - 0.025, sx + 0.025, y_floor + 0.92, y_floor + 1.48, 12.60, 12.68, SILVER, F_METAL, 0.0)
	_box(st, -2.55, 2.55, y_floor + 3.30, y_floor + 3.52, 12.48, 14.05, CHARCOAL, F_METAL, 0.0)
	_box(st, -2.55, 2.55, y_floor + 3.46, y_floor + 3.56, 13.98, 14.08, HOF_BLUE, F_MATTE, 0.0)
	for sx: float in [-2.32, 2.32]:
		_box(st, sx - 0.11, sx + 0.11, y_floor + 2.15, y_floor + 2.52, 12.52, 12.66, LAMP_WARM, F_LAMP, 0.5)

	# SW Chick Springs approach patio elevation (x = -7.79, directly facing look_chick_springs!)
	_box(st, -7.86, -7.74, y_floor + 0.42, y_eave - 0.06, 0.5, 12.35, CEDAR_GRAY, F_MATTE, 0.0)
	var patio_bays := [1.2, 4.7, 8.2, 11.7]
	for i in 3:
		var pz0: float = patio_bays[i] + 0.08
		var pz1: float = patio_bays[i + 1] - 0.08
		_box(st, -7.90, -7.82, y_floor + 0.85, y_floor + 3.92, pz0 - 0.06, pz1 + 0.06, CHARCOAL, F_METAL, 0.0)
		_quad_nx(st, -7.91, y_floor + 0.92, y_floor + 2.38, pz0, pz1, GLASS_WARM, F_SHOP, 0.25 + i * 0.19)
		_quad_nx(st, -7.91, y_floor + 2.48, y_floor + 3.84, pz0, pz1, GLASS_WARM, F_SHOP, 0.41 + i * 0.17)
		_box(st, -7.94, -7.84, y_floor + 2.38, y_floor + 2.48, pz0, pz1, CHARCOAL, F_METAL, 0.0)
	# Crisp unbranded game-day pennants along the SW patio beam (echoing ref_hof_1.jpg)
	var pennant_cols := [Color("c9382d"), Color("e2b33c"), Color("1e5ca8"), Color("e8e3d5")]
	for i in 4:
		var pz := 2.4 + i * 2.85
		var pcol: Color = pennant_cols[i]
		_box(st, -8.55, -7.90, y_eave - 0.12, y_eave - 0.05, pz - 0.025, pz + 0.025, CHARCOAL, F_METAL, 0.0)
		_box(st, -8.58, -8.06, y_eave - 0.72, y_eave - 0.10, pz - 0.02, pz + 0.02, pcol, F_MATTE, 0.0)

	# Rear SW brick bay architectural articulation (pilasters, clerestory windows & service door)
	for px_pil: float in [-10.8, -6.5, -2.2]:
		_box(st, -7.90, -7.76, y_floor + 0.42, y_eave - 0.06, px_pil - 0.28, px_pil + 0.28, BRICK_WARM, F_BRICK, 0.29)
	for wz: float in [-8.6, -4.3]:
		_box(st, -7.88, -7.78, y_floor + 2.40, y_floor + 3.65, wz - 1.25, wz + 1.25, CHARCOAL, F_METAL, 0.0)
		_quad_nx(st, -7.89, y_floor + 2.48, y_floor + 3.57, wz - 1.17, wz + 1.17, GLASS_WARM, F_WIN, 0.34 + absf(wz) * 0.03)
	_box(st, -7.88, -7.76, y_floor + 0.42, y_floor + 2.40, -1.25, -0.15, CHARCOAL, F_METAL, 0.0)
	_box(st, -7.90, -7.78, y_floor + 1.65, y_floor + 1.77, -12.48, 0.55, STONE_DARK, F_STONE, 0.22)

	# Rooftop HVAC equipment tucked back behind parapet
	for rx: float in [-3.4, 2.8]:
		_box(st, rx - 0.95, rx + 0.95, y_top - 0.1, y_top + 0.78, -5.5, -3.7, SILVER, F_METAL, 0.0)

	# Front & SW fascia lettering (centered cleanly in the royal-blue fascia band above pennants)
	_label(site, "HALL OF FAME  •  SPORTS GRILL", Vector3(0.0, y_eave + 0.42, 12.66), 0.0, 9.8, WHITE_FASCIA, FONTS.heading(), SIGN_FAR)
	_label(site, "HALL OF FAME", Vector3(-8.04, y_eave + 0.42, 4.8), -PI * 0.5, 6.0, WHITE_FASCIA, FONTS.heading(), SIGN_FAR)

	# Roadside Boulevard Marquee Pylon Sign at local (-4.2, +19.8) — seated squarely on the
	# front island (5.9 m behind sidewalk, 3.8 m clear of lamp), facing straight into chick_springs!
	var yp := _sample_ground(w, HOF_ORIG, HOF_ALONG, HOF_OUT, -4.2, 19.8)
	var px := -4.2
	var pz_s := 19.8
	# Brick planter plinth + twin steel poles
	_box(st, px - 0.45, px + 0.45, yp - 0.8, yp + 1.15, pz_s - 1.35, pz_s + 1.35, BRICK_WARM, F_BRICK, 0.31)
	_box(st, px - 0.52, px + 0.52, yp + 1.10, yp + 1.26, pz_s - 1.42, pz_s + 1.42, CONCRETE, F_STONE, 0.33)
	for dz: float in [-0.95, 0.95]:
		_box(st, px - 0.11, px + 0.11, yp + 1.20, yp + 6.85, pz_s + dz - 0.11, pz_s + dz + 0.11, CHARCOAL, F_METAL, 0.0)
	# Upper royal-blue illuminated marquee cabinet
	_box(st, px - 0.24, px + 0.24, yp + 4.35, yp + 6.85, pz_s - 1.85, pz_s + 1.85, HOF_BLUE, F_MATTE, 0.0)
	_box(st, px - 0.28, px + 0.28, yp + 6.76, yp + 6.94, pz_s - 1.92, pz_s + 1.92, SILVER, F_METAL, 0.0)
	_box(st, px - 0.28, px + 0.28, yp + 4.28, yp + 4.42, pz_s - 1.92, pz_s + 1.92, GOLD_ACCENT, F_METAL, 0.0)
	# Lower backlit cream reader board
	_box(st, px - 0.20, px + 0.20, yp + 2.55, yp + 4.10, pz_s - 1.65, pz_s + 1.65, CREAM_TRIM, F_LAMP, 0.2)
	_box(st, px - 0.23, px + 0.23, yp + 2.50, yp + 2.60, pz_s - 1.70, pz_s + 1.70, CHARCOAL, F_METAL, 0.0)
	_box(st, px - 0.23, px + 0.23, yp + 4.04, yp + 4.14, pz_s - 1.70, pz_s + 1.70, CHARCOAL, F_METAL, 0.0)
	# Double-sided marquee lettering facing SW (-X, directly toward chick_springs) & NE (+X)
	for side: float in [-1.0, 1.0]:
		var ry := -PI * 0.5 if side < 0.0 else PI * 0.5
		_label(site, "HALL OF\nFAME", Vector3(px + side * 0.27, yp + 5.80, pz_s), ry, 2.95, WHITE_FASCIA, FONTS.heading(), SIGN_FAR)
		_label(site, "SPORTS GRILL", Vector3(px + side * 0.27, yp + 4.72, pz_s), ry, 2.65, GOLD_ACCENT, FONTS.caps(), SIGN_FAR)
		_label(site, "531 WADE HAMPTON", Vector3(px + side * 0.23, yp + 3.32, pz_s), ry, 2.60, CHARCOAL, FONTS.bold(), SIGN_NEAR)

	# Inset apron and narrow counter walk between brickwork and surveyed parking.
	var apron := Apron.new(w, site, true)
	apron.rect(-9.3, -7.84, -12.5, 12.48, CONCRETE)
	apron.rect(7.88, 9.3, -12.5, 12.48, CONCRETE)
	apron.rect(-9.3, 9.3, 12.48, 15.35, CONCRETE)
	apron.rect(-9.3, 9.3, 15.35, 19.35)
	apron.rect(-9.3, 9.3, 15.22, 15.35, CREAM_TRIM, .042)
	apron.finish(st, site)
	_emit_mesh(site, st, "HallOfFameMesh", ARCH_RANGE)


# =============================================================================
# Site 2: 1520 Wade Hampton Blvd — Bridge City Coffee Flagship
# =============================================================================
static func _build_bridge_city(w, parent: Node3D) -> void:
	var site := _make_site_node(parent, "BridgeCityCoffee_1520", BCC_ORIG, BCC_ALONG, BCC_OUT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var yf := _sample_ground(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 0.0, 11.0)
	var yb := _sample_ground(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 0.0, -11.0)
	var y_floor := maxf(yf, yb)
	var y_bot := minf(yf, yb) - 2.2
	var y_eave := y_floor + 3.02
	var y_crest := y_floor + 5.18

	# Painted warm-cream running-bond brick cottage walls (exact match to ref_bridge_city_2.jpg)
	_box(st, -6.21, 6.21, y_bot, y_eave + 0.15, -11.03, 11.03, BRICK_CREAM, F_BRICK, 0.23)

	# Concrete front entry apron stoop + galvanized steel pipe handrail (ref_bridge_city_2.jpg)
	_box(st, -6.55, 6.55, y_bot, y_floor + 0.14, 11.00, 12.42, CONCRETE, F_STONE, 0.15)
	_box(st, -1.65, 1.65, y_floor + 0.92, y_floor + 0.98, 12.16, 12.22, SILVER, F_METAL, 0.0)
	_box(st, -1.65, 1.65, y_floor + 0.50, y_floor + 0.55, 12.16, 12.22, SILVER, F_METAL, 0.0)
	for rx: float in [-1.62, 0.0, 1.62]:
		_box(st, rx - 0.03, rx + 0.03, y_floor + 0.12, y_floor + 0.98, 12.16, 12.22, SILVER, F_METAL, 0.0)

	# Front NW Wade Hampton facade (z = +11.03): broad glowing picture windows over framed
	# wainscot panels, glazed door + sidelights, and matte-black barn gooseneck sconces.
	for side_bay in [[-5.18, -1.96, 0.18], [1.96, 5.18, 0.44]]:
		var x0: float = side_bay[0]
		var x1: float = side_bay[1]
		var seed: float = side_bay[2]
		# Framed cream wainscot panel below picture window
		_box(st, x0 - 0.04, x1 + 0.04, y_floor + 0.16, y_floor + 1.04, 11.00, 11.10, CREAM_TRIM, F_MATTE, 0.0)
		_box(st, x0 + 0.06, x1 - 0.06, y_floor + 0.24, y_floor + 0.96, 11.06, 11.13, Color("e1d6c1"), F_MATTE, 0.0)
		# Broad warm coffeehouse picture window + subtle aluminum sill
		_box(st, x0 - 0.06, x1 + 0.06, y_floor + 1.02, y_floor + 1.08, 11.00, 11.14, SILVER, F_METAL, 0.0)
		_quad_pz(st, x0, x1, y_floor + 1.08, y_floor + 2.78, 11.09, GLASS_WARM, F_SHOP, seed)
		_box(st, x0 - 0.05, x1 + 0.05, y_floor + 2.78, y_floor + 2.86, 11.00, 11.12, CHARCOAL, F_METAL, 0.0)

	# Central glass entry door + flanking sidelights + black barn sconces
	_box(st, -1.32, 1.32, y_floor + 0.14, y_floor + 2.84, 11.00, 11.10, CREAM_TRIM, F_MATTE, 0.0)
	_quad_pz(st, -1.24, -0.66, y_floor + 1.08, y_floor + 2.76, 11.11, GLASS_WARM, F_SHOP, 0.58)
	_quad_pz(st, -0.56, 0.56, y_floor + 0.18, y_floor + 2.76, 11.11, GLASS_WARM, F_SHOP, 0.65)
	_quad_pz(st, 0.66, 1.24, y_floor + 1.08, y_floor + 2.76, 11.11, GLASS_WARM, F_SHOP, 0.72)
	for sx: float in [-0.61, 0.61]:
		_box(st, sx - 0.04, sx + 0.04, y_floor + 0.14, y_floor + 2.82, 11.06, 11.15, SILVER, F_METAL, 0.0)
	for sx: float in [-1.62, 1.62]:
		_box(st, sx - 0.16, sx + 0.16, y_floor + 2.24, y_floor + 2.38, 11.05, 11.34, CHARCOAL, F_METAL, 0.0)
		_box(st, sx - 0.10, sx + 0.10, y_floor + 2.12, y_floor + 2.25, 11.14, 11.30, LAMP_WARM, F_LAMP, 0.6)

	# White corner downspouts hugging the cream brick edges
	for sx: float in [-6.24, 6.24]:
		_box(st, sx - 0.05, sx + 0.05, y_floor + 0.14, y_eave + 0.04, 10.98, 11.10, WHITE_FASCIA, F_METAL, 0.0)

	# SW side facade (x = +6.21, directly visible from look_karen!) + NE drive-thru side (x = -6.21)
	for z_win: float in [6.8, 2.2, -2.4, -7.0]:
		_quad_px(st, 6.26, y_floor + 1.08, y_floor + 2.72, z_win - 1.45, z_win + 1.45, GLASS_WARM, F_SHOP, 0.31 + absf(z_win) * 0.04)
		_box(st, 6.20, 6.30, y_floor + 1.00, y_floor + 1.08, z_win - 1.52, z_win + 1.52, CREAM_TRIM, F_MATTE, 0.0)
		_quad_nx(st, -6.26, y_floor + 1.08, y_floor + 2.72, z_win - 1.35, z_win + 1.35, GLASS_WARM, F_SHOP, 0.49 + absf(z_win) * 0.03)
	# Drive-thru service overhang on the NE alley side (x = -6.21)
	_box(st, -7.35, -6.20, y_floor + 2.74, y_floor + 2.92, -3.5, 2.5, MANSARD_DARK, F_METAL, 0.0)

	# Iconic deep overhanging dark charcoal-espresso sloped mansard roof (4 sloped trapezoidal faces!)
	_mansard_roof(st, -7.45, 7.45, -12.25, 12.25, -5.95, 5.95, -10.75, 10.75, y_eave, y_crest, MANSARD_DARK, CREAM_TRIM)
	# Subtle standing-seam ribs along the mansard slopes for architectural crispness
	for i in 11:
		var rx := lerpf(-5.6, 5.6, float(i) / 10.0)
		_sloped_rib_z(st, rx, y_eave + 0.08, y_crest - 0.04, 12.24, 10.76, 1.0, MANSARD_RIB)
	for i in 15:
		var rz := lerpf(-10.2, 10.2, float(i) / 14.0)
		_sloped_rib_x(st, rz, y_eave + 0.08, y_crest - 0.04, 7.44, 5.96, 1.0, MANSARD_RIB)

	# Signature crisp backlit cream block lettering on the front NW mansard slope (ref_bridge_city_2.jpg)
	# AND on the SW mansard slope facing incoming Karen Dr traffic!
	var tilt := atan2(1.50, y_crest - y_eave)
	var l_front := _label(site, "BRIDGE CITY COFFEE", Vector3(0.0, lerpf(y_eave, y_crest, 0.56), 11.49), 0.0, 9.6, CREAM_TRIM, FONTS.heading(), SIGN_FAR)
	l_front.rotation.x = -tilt
	var l_sw := _label(site, "BRIDGE CITY COFFEE", Vector3(6.69, lerpf(y_eave, y_crest, 0.56), 1.5), PI * 0.5, 10.8, CREAM_TRIM, FONTS.heading(), SIGN_FAR)
	l_sw.rotation.x = -tilt
	_label(site, "1520", Vector3(4.1, y_floor + 0.62, 11.16), 0.0, 0.62, CHARCOAL, FONTS.bold(), 72.0)

	# Low roadside cream-brick & charcoal monument sign at local (+6.6, +23.8) — 12.7 m behind sidewalk
	var ym := _sample_ground(w, BCC_ORIG, BCC_ALONG, BCC_OUT, 6.6, 23.8)
	var mx := 6.6
	var mz := 23.8
	_box(st, mx - 0.36, mx + 0.36, ym - 0.6, ym + 0.85, mz - 1.15, mz + 1.15, BRICK_CREAM, F_BRICK, 0.27)
	_box(st, mx - 0.42, mx + 0.42, ym + 0.82, ym + 0.94, mz - 1.22, mz + 1.22, CHARCOAL, F_METAL, 0.0)
	_box(st, mx - 0.24, mx + 0.24, ym + 0.94, ym + 2.58, mz - 1.12, mz + 1.12, MANSARD_DARK, F_MATTE, 0.0)
	_box(st, mx - 0.28, mx + 0.28, ym + 2.52, ym + 2.66, mz - 1.18, mz + 1.18, CREAM_TRIM, F_METAL, 0.0)
	for side: float in [-1.0, 1.0]:
		var ry := PI * 0.5 if side > 0.0 else -PI * 0.5
		_label(site, "BRIDGE CITY\nCOFFEE", Vector3(mx + side * 0.27, ym + 1.94, mz), ry, 1.95, CREAM_TRIM, FONTS.heading(), SIGN_FAR)
		_label(site, "1520  •  ROASTERY", Vector3(mx + side * 0.27, ym + 1.24, mz), ry, 1.85, GOLD_ACCENT, FONTS.caps(), SIGN_NEAR)

	# Shared approach through the gap to Hampton North, clear of the Wade walk.
	var apron := Apron.new(w, site)
	apron.rect(-14.25, -6.21, -11.03, 11.0)
	apron.rect(6.21, 26.0, -11.03, 11.0)
	apron.rect(-14.25, 26.0, 11.0, 34.2)
	apron.rect(-14.25, -6.2, 34.2, 36.98)
	apron.rect(14.0, 21.5, 34.2, 36.98)
	apron.rect(6.21, 8.25, -11.03, 12.42, CONCRETE, .045)
	apron.rect(-8.0, -6.21, -11.03, 12.42, CONCRETE, .045)
	apron.stalls(-6.3, 12.55, 4, 3.15, 4.7)
	apron.stalls(-5.4, 28.8, 1, 3.0, 4.95)
	apron.stalls(3.0, 28.8, 3, 3.0, 4.95)
	for i in 7:
		var z := -8.4 + i * 3.0
		apron.rect(8.45, 13.25, z, z + .11, Apron.PAINT, .042)
		apron.rect(20.55, 25.45, z, z + .11, Apron.PAINT, .042)
	apron.island(mx, mz)
	apron.island(.85, 28.62, 1.62)
	apron.island(21.28, 26.69, 1.62)
	for dz in [-1.79, 1.79]:
		_oct_col(st, mx, mz + dz, ym - .10, ym + .43, .48, SHRUB_GREEN, F_MATTE)
		_oct_col(st, mx, mz + dz, ym + .43, ym + .57, .33, SHRUB_LIGHT, F_MATTE)
	apron.finish(st, site)
	_emit_mesh(site, st, "BridgeCityCoffeeMesh", ARCH_RANGE)


# =============================================================================
# Site 3: 1540 Wade Hampton Blvd — Hampton North Storefront Row & Plaza Pylon
# =============================================================================
static func _build_hampton_north(w, parent: Node3D) -> void:
	var site := _make_site_node(parent, "HamptonNorth_1540", HN_ORIG, HN_ALONG, HN_OUT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Sample grade across the 92 m frontage so the long row sits flush on terrain
	var y_sw := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 50.0, 19.0)
	var y_mid := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 7.0, 19.0)
	var y_ne := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, -36.0, 19.0)
	var y_ref := maxf(maxf(y_sw, y_mid), y_ne)
	var y_bot := minf(minf(y_sw, y_mid), y_ne) - 2.8
	var y_soffit := y_ref + 3.22
	var y_crest := y_ref + 5.18

	# Solid recessed main commercial strip shell (front glass wall at z = +17.75, rear at z = -1.2)
	_box(st, -39.01, 53.33, y_bot, y_crest - 0.12, -1.20, 17.75, BRICK_PLAZA, F_BRICK, 0.31)
	# Rear service bump-outs matching the county GIS stepped rear
	for wing in [[-21.35, -16.80, -4.85], [-7.90, -1.50, -4.88], [47.15, 51.75, -3.18]]:
		_box(st, wing[0], wing[1], y_bot, y_crest - 0.45, wing[2], -1.15, BRICK_PLAZA, F_BRICK, 0.42)
	# Roof parapet coping behind the mansard
	_box(st, -39.10, 53.42, y_crest - 0.24, y_crest + 0.04, -1.30, 17.85, CONCRETE, F_STONE, 0.18)

	# Continuous overhanging dark espresso-brown sloped mansard canopy roof (wade-38.jpg!)
	# Covers the full 92.34 m row + 2.56 m clear covered pedestrian walkway (z = 17.75..20.52)
	_mansard_front_strip(st, -39.15, 53.48, 17.68, 20.52, y_soffit, y_crest, MANSARD_DARK, CREAM_TRIM)
	# Crisp standing-seam roof rib accents along the 92 m mansard
	for i in 48:
		var rx := lerpf(-38.6, 52.9, float(i) / 47.0)
		_sloped_rib_z(st, rx, y_soffit + 0.06, y_crest - 0.04, 20.51, 19.65, 1.0, MANSARD_RIB)

	# 12 rhythmic storefront bays (7.695 m each) from x = -39.01 (NE) to +53.33 (SW)
	# Verified active restaurants from places.json placed directly on their real bays:
	#   sirin_thai (x=+40.5), pho_99 (x=+31.4), bossy_bakers (x=+11.4), the_kava_konnection (x=+1.9)
	const TENANTS := {
		10: {"name": "SIRIN THAI", "band": Color("7d2428"), "text": GOLD_ACCENT},
		9: {"name": "PHO 99", "band": Color("1f5638"), "text": CREAM_TRIM},
		6: {"name": "BOSSY BAKERS", "band": Color("a64a46"), "text": WHITE_FASCIA},
		5: {"name": "THE KAVA KONNECTION", "band": Color("245963"), "text": CREAM_TRIM},
	}

	var bay_count := 12
	var bay_w := (53.33 - (-39.01)) / float(bay_count)
	for i in bay_count:
		var bx0 := -39.01 + i * bay_w
		var bx1 := bx0 + bay_w
		var bmid := (bx0 + bx1) * 0.5
		var yb_cur := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, bmid, 19.0)
		var y0 := maxf(yb_cur, y_ref - 0.45)

		# Brick dividing pier + dark-bronze frame + warm glowing storefront glazing
		_box(st, bx0 - 0.24, bx0 + 0.24, y_bot, y_soffit + 0.04, 17.68, 18.02, BRICK_PLAZA, F_BRICK, 0.14 + i * 0.07)
		_box(st, bx0 + 0.24, bx1 - 0.24, y_bot, y0 + 0.56, 17.70, 17.92, BRICK_PLAZA, F_BRICK, 0.21 + i * 0.06)
		_box(st, bx0 + 0.24, bx1 - 0.24, y0 + 0.54, y0 + 0.62, 17.72, 17.98, CONCRETE, F_STONE, 0.11)

		# Storefront windows & glazed entry door at left of each bay
		var door_x0 := bx0 + 0.42
		var door_x1 := bx0 + 1.56
		_box(st, door_x0 - 0.06, door_x1 + 0.06, y0, y0 + 2.48, 17.72, 17.88, DARK_BRONZE, F_METAL, 0.0)
		_quad_pz(st, door_x0, door_x1, y0 + 0.06, y0 + 2.42, 17.89, GLASS_WARM, F_SHOP, 0.17 + i * 0.08)
		_box(st, door_x1 - 0.22, door_x1 - 0.16, y0 + 0.92, y0 + 1.38, 17.89, 17.95, SILVER, F_METAL, 0.0)

		var win_x0 := door_x1 + 0.12
		var win_x1 := bx1 - 0.36
		_quad_pz(st, win_x0, win_x1, y0 + 0.62, y0 + 2.58, 17.85, GLASS_WARM, F_SHOP, 0.33 + i * 0.09)
		_quad_pz(st, bx0 + 0.36, bx1 - 0.36, y0 + 2.66, y_soffit - 0.08, 17.85, GLASS_COOL, F_WIN, 0.51 + i * 0.07)
		_box(st, bx0 + 0.30, bx1 - 0.30, y0 + 2.56, y0 + 2.66, 17.74, 17.90, DARK_BRONZE, F_METAL, 0.0)
		for m in 3:
			var mx := lerpf(win_x0, win_x1, float(m + 1) / 4.0)
			_box(st, mx - 0.035, mx + 0.035, y0 + 0.60, y0 + 2.60, 17.76, 17.90, DARK_BRONZE, F_METAL, 0.0)

		# Slender dark-bronze square colonnade post along z = +20.08 (walkway stays 2.2 m clear!)
		var post_y := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, bx0, 20.08)
		_box(st, bx0 - 0.09, bx0 + 0.09, post_y - 0.4, y_soffit + 0.04, 19.99, 20.17, DARK_BRONZE, F_METAL, 0.0)
		_box(st, bx0 - 0.14, bx0 + 0.14, post_y - 0.4, post_y + 0.32, 19.94, 20.22, STONE_DARK, F_STONE, 0.2)
		# Warm recessed walkway soffit lamp centered in each bay
		_box(st, bmid - 0.55, bmid + 0.55, y_soffit - 0.05, y_soffit + 0.02, 18.85, 19.25, LAMP_WARM, F_LAMP, 0.5)

		# Verified active restaurant fascia sign mounted cleanly proud of the mansard slope
		if TENANTS.has(i):
			var info: Dictionary = TENANTS[i]
			_box(st, bx0 + 0.85, bx1 - 0.85, y_soffit + 0.44, y_soffit + 1.38, 19.90, 20.44, info.band, F_MATTE, 0.0)
			_box(st, bx0 + 0.80, bx1 - 0.80, y_soffit + 0.39, y_soffit + 0.46, 20.32, 20.48, CREAM_TRIM, F_METAL, 0.0)
			_box(st, bx0 + 0.80, bx1 - 0.80, y_soffit + 1.36, y_soffit + 1.43, 20.32, 20.48, CREAM_TRIM, F_METAL, 0.0)
			_label(site, info.name, Vector3(bmid, y_soffit + 0.91, 20.49), 0.0, minf(5.4, bay_w - 2.1), info.text, FONTS.heading(), SIGN_NEAR)

	# Final SW end colonnade post + brick corner pier + decorative SW side fascia (seen from karen!)
	var y_end_p := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 53.33, 20.08)
	_box(st, 53.20, 53.40, y_end_p - 0.4, y_soffit + 0.04, 19.98, 20.18, DARK_BRONZE, F_METAL, 0.0)
	_box(st, 53.28, 53.46, y_ref + 2.85, y_ref + 3.22, -1.25, 17.85, CREAM_TRIM, F_MATTE, 0.0)
	_box(st, 53.26, 53.50, y_soffit, y_crest, -1.28, 17.82, MANSARD_DARK, F_MATTE, 0.0)

	# Rooftop HVAC mechanical units spaced along the strip
	for rx: float in [-28.0, -8.0, 12.0, 32.0, 44.0]:
		_box(st, rx - 1.05, rx + 1.05, y_crest - 0.1, y_crest + 0.68, 5.5, 7.6, SILVER, F_METAL, 0.0)

	# Mid-century Roadside Hampton North Plaza Pylon Sign at local (+50.0, +36.8)
	# (7.5 m behind the Wade Hampton sidewalk at z=+45.16, broadside into look_karen!)
	var yp := _sample_ground(w, HN_ORIG, HN_ALONG, HN_OUT, 50.0, 36.8)
	var px := 50.0
	var pz_s := 36.8
	# Brick planter base + low sculpted shrub mounds (echoing wade-38.jpg corner planting)
	_box(st, px - 0.58, px + 0.58, yp - 0.8, yp + 0.72, pz_s - 1.48, pz_s + 1.48, BRICK_PLAZA, F_BRICK, 0.25)
	_box(st, px - 0.64, px + 0.64, yp + 0.68, yp + 0.82, pz_s - 1.54, pz_s + 1.54, CONCRETE, F_STONE, 0.27)
	for dz: float in [-1.05, 0.0, 1.05]:
		_oct_col(st, px, pz_s + dz, yp + 0.76, yp + 1.24, 0.44, SHRUB_GREEN if dz != 0.0 else SHRUB_LIGHT, F_MATTE)
	# Twin charcoal pylon columns rising to 7.85 m (lifts directory slats cleanly above shrub/tree crown)
	for dz: float in [-1.10, 1.10]:
		_box(st, px - 0.12, px + 0.12, yp + 0.75, yp + 7.85, pz_s + dz - 0.12, pz_s + dz + 0.12, CHARCOAL, F_METAL, 0.0)
	# Top dark-espresso illuminated plaza header cabinet ("HAMPTON NORTH / 1540")
	_box(st, px - 0.26, px + 0.26, yp + 5.85, yp + 7.80, pz_s - 1.95, pz_s + 1.95, MANSARD_DARK, F_MATTE, 0.0)
	_box(st, px - 0.30, px + 0.30, yp + 7.74, yp + 7.90, pz_s - 2.02, pz_s + 2.02, CREAM_TRIM, F_METAL, 0.0)
	_box(st, px - 0.30, px + 0.30, yp + 5.78, yp + 5.90, pz_s - 2.02, pz_s + 2.02, GOLD_ACCENT, F_METAL, 0.0)
	# Four stacked backlit cream tenant slats for the verified local shops
	var slats := ["SIRIN THAI", "PHO 99", "BOSSY BAKERS", "THE KAVA KONNECTION"]
	for j in slats.size():
		var sy0 := yp + 4.95 - j * 0.74
		var sy1 := sy0 + 0.62
		_box(st, px - 0.22, px + 0.22, sy0, sy1, pz_s - 1.72, pz_s + 1.72, CREAM_TRIM, F_LAMP, 0.15 + j * 0.08)
		_box(st, px - 0.24, px + 0.24, sy0 - 0.05, sy0 + 0.02, pz_s - 1.76, pz_s + 1.76, CHARCOAL, F_METAL, 0.0)
	for side: float in [-1.0, 1.0]:
		var ry := PI * 0.5 if side > 0.0 else -PI * 0.5
		_label(site, "HAMPTON\nNORTH", Vector3(px + side * 0.29, yp + 6.96, pz_s), ry, 3.2, CREAM_TRIM, FONTS.heading(), SIGN_FAR)
		_label(site, "1540 WADE HAMPTON", Vector3(px + side * 0.29, yp + 6.08, pz_s), ry, 2.7, GOLD_ACCENT, FONTS.caps(), SIGN_FAR)
		for j in slats.size():
			var sy_mid := yp + 5.26 - j * 0.74
			_label(site, slats[j], Vector3(px + side * 0.25, sy_mid, pz_s), ry, 2.95, CHARCOAL, FONTS.bold(), SIGN_NEAR)

	# Covered arcade, two facing rows of bays and a continuous central aisle.
	var apron := Apron.new(w, site)
	apron.rect(-39.01, 53.33, 17.75, 20.65, CONCRETE)
	apron.rect(-39.01, 53.33, 20.65, 20.85, CREAM_TRIM)
	apron.rect(-39.01, 53.33, 20.85, 44.0)
	apron.rect(-44.8, -39.01, -1.2, 44.0)
	apron.stalls(-38.2, 21.12, 30, 3., 5.1)
	apron.stalls(-37.8, 38.0, 8, 3., 5.1)
	apron.stalls(-9., 38.0, 3, 3., 5.1)
	apron.stalls(10.8, 38.0, 8, 3., 5.1)
	apron.stalls(38.45, 38.0, 1, 3., 5.1)
	apron.rect(1.8, 44.0, 43.78, 44.0, CONCRETE, .042)
	apron.rect(-1.7, 8.1, 44.0, 46.06)
	apron.island(px, pz_s)
	# Existing arterial trees occupy breaks in the street-side row.
	for tree in [Vector2(-11.38, 38.77), Vector2(7.83, 38.42), Vector2(36.43, 39.), Vector2(44.41, 40.11)]:
		apron.island(tree.x, tree.y, 1.63)
	apron.finish(st, site)
	_emit_mesh(site, st, "HamptonNorthMesh", ARCH_RANGE)


# =============================================================================
# Site 4: 1844 Wade Hampton Blvd — The Clock Drive-In (est. 1954)
# =============================================================================
static func _build_clock_drive_in(w, parent: Node3D) -> void:
	var site := _make_site_node(parent, "ClockDriveIn_1844", CLK_ORIG, CLK_ALONG, CLK_OUT)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var yf := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, -1.0, 22.0)
	var ym := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, 0.0, 6.0)
	var yb := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, 0.0, -14.0)
	var y_floor := maxf(yf, ym)
	var y_bot := minf(minf(yf, ym), yb) - 2.4
	var y_sill := y_floor + 1.04
	var y_lintel := y_floor + 2.96
	var y_roof := y_floor + 3.54

	# --- A. 1954 Low-Slung Red-Brick Diner Nose (x=-5.83..+2.05, z=+6.85..+22.73) ---
	# Red-brick kneewall + corner pilasters + solid core
	_box(st, -5.83, 2.05, y_bot, y_sill, 6.85, 22.73, BRICK_DINER, F_BRICK, 0.19)
	_box(st, -5.40, 1.65, y_sill, y_lintel, 7.20, 22.30, Color("3c2f29"), F_MATTE, 0.0)
	# Brick corner piers (NW, NE, SW) framing the wraparound diner windows (ref_clock_3.jpg)
	_box(st, -5.85, -4.85, y_sill, y_lintel + 0.06, 21.85, 22.75, BRICK_DINER, F_BRICK, 0.25)
	_box(st, -5.85, -4.90, y_sill, y_lintel + 0.06, 6.85, 11.20, BRICK_DINER, F_BRICK, 0.33)
	_box(st, 1.15, 2.07, y_sill, y_lintel + 0.06, 6.85, 9.60, BRICK_DINER, F_BRICK, 0.41)

	# Wraparound silver-aluminum-mullioned diner glazing on NW front (z=+22.73),
	# SW carhop side (x=+2.05), and NE Pleasantburg side (x=-5.83) with glowing interior
	# & glimpses of classic diner-red vinyl booths!
	# NW front face (z = +22.73)
	_quad_pz(st, -4.85, 2.00, y_sill + 0.04, y_lintel - 0.04, 22.75, GLASS_WARM, F_SHOP, 0.24)
	_box(st, -4.85, 2.05, y_sill, y_sill + 0.06, 22.66, 22.80, SILVER, F_METAL, 0.0)
	_box(st, -4.85, 2.05, y_lintel - 0.06, y_lintel + 0.04, 22.66, 22.80, SILVER, F_METAL, 0.0)
	for mx: float in [-4.82, -2.55, -0.28, 2.02]:
		_box(st, mx - 0.045, mx + 0.045, y_sill, y_lintel, 22.68, 22.81, SILVER, F_METAL, 0.0)
	# Subtle red vinyl diner booth accent stripe visible inside the wraparound windows
	_box(st, -4.65, 1.85, y_sill + 0.06, y_sill + 0.42, 22.40, 22.68, DINER_RED, F_MATTE, 0.0)

	# SW carhop side face (x = +2.05, z = +9.60 .. +22.73)
	_quad_px(st, 2.07, y_sill + 0.04, y_lintel - 0.04, 9.60, 22.70, GLASS_WARM, F_SHOP, 0.37)
	_box(st, 1.98, 2.12, y_sill, y_sill + 0.06, 9.60, 22.76, SILVER, F_METAL, 0.0)
	_box(st, 1.98, 2.12, y_lintel - 0.06, y_lintel + 0.04, 9.60, 22.76, SILVER, F_METAL, 0.0)
	for mz: float in [9.65, 12.9, 16.2, 19.45, 22.70]:
		_box(st, 2.00, 2.13, y_sill, y_lintel, mz - 0.045, mz + 0.045, SILVER, F_METAL, 0.0)
	_box(st, 1.72, 2.00, y_sill + 0.06, y_sill + 0.42, 10.0, 22.3, DINER_RED, F_MATTE, 0.0)

	# NE Pleasantburg entry side (x = -5.83, z = +11.20 .. +21.85, aluminum diner entry door!)
	_quad_nx(st, -5.85, y_sill + 0.04, y_lintel - 0.04, 15.60, 21.85, GLASS_WARM, F_SHOP, 0.52)
	_quad_nx(st, -5.85, y_floor + 0.06, y_lintel - 0.04, 13.80, 15.40, GLASS_WARM, F_SHOP, 0.61)
	_quad_nx(st, -5.85, y_sill + 0.04, y_lintel - 0.04, 11.20, 13.65, GLASS_WARM, F_SHOP, 0.68)
	for mz: float in [11.25, 13.72, 15.48, 18.65, 21.82]:
		_box(st, -5.91, -5.78, y_floor + 0.04 if mz > 13.5 and mz < 15.6 else y_sill, y_lintel, mz - 0.045, mz + 0.045, SILVER, F_METAL, 0.0)
	_box(st, -5.91, -5.78, y_sill, y_sill + 0.06, 15.55, 21.85, SILVER, F_METAL, 0.0)
	_box(st, -5.91, -5.78, y_lintel - 0.06, y_lintel + 0.04, 11.20, 21.85, SILVER, F_METAL, 0.0)

	# Overhanging bright-white flat diner fascia roof (+0.85 m eaves all around, ref_clock_3.jpg!)
	_box(st, -6.68, 2.90, y_lintel + 0.04, y_roof, 6.40, 23.58, WHITE_FASCIA, F_MATTE, 0.0)
	_box(st, -6.74, 2.96, y_roof - 0.12, y_roof + 0.06, 6.34, 23.64, SILVER, F_METAL, 0.0)
	# Warm under-eave diner soffit strip lamps
	for lz: float in [12.0, 17.5, 21.8]:
		_box(st, -6.38, -6.08, y_lintel, y_lintel + 0.06, lz - 0.55, lz + 0.55, LAMP_WARM, F_LAMP, 0.6)
	_box(st, -3.2, 0.8, y_lintel, y_lintel + 0.06, 22.95, 23.22, LAMP_WARM, F_LAMP, 0.6)

	# Authentic rooftop stainless kitchen exhaust hood + slatted wood mechanical screen (ref_clock_3.jpg!)
	_oct_col(st, -2.5, 16.5, y_roof, y_roof + 1.05, 0.34, SILVER, F_METAL)
	_oct_col(st, -2.5, 16.5, y_roof + 0.95, y_roof + 1.25, 0.52, SILVER, F_METAL)
	_oct_col(st, -4.4, 14.2, y_roof, y_roof + 1.85, 0.11, STONE_DARK, F_METAL)
	_box(st, -3.6, -1.3, y_roof, y_roof + 1.35, 10.6, 12.8, CEDAR_GRAY, F_MATTE, 0.0)

	# --- B. Rear Red-Brick Kitchen & Service Wing (x=-5.83..+5.12, z=-15.84..+6.85) ---
	_box(st, -5.83, 5.12, y_bot, y_lintel + 0.10, -15.84, 6.88, BRICK_DINER, F_BRICK, 0.47)
	_box(st, -6.45, 5.65, y_lintel + 0.04, y_roof, -16.35, 6.95, WHITE_FASCIA, F_MATTE, 0.0)
	_box(st, -6.50, 5.70, y_roof - 0.12, y_roof + 0.05, -16.40, 7.00, SILVER, F_METAL, 0.0)
	for kz: float in [-11.5, -5.5, 1.5]:
		_quad_nx(st, -5.86, y_floor + 1.65, y_floor + 2.65, kz - 1.35, kz + 1.35, GLASS_COOL, F_WIN, 0.35 + absf(kz) * 0.02)
	# Side take-out glass entrance door & walk-up order window facing the carhop lane (x = +5.12)
	_box(st, 5.06, 5.18, y_floor + 0.02, y_floor + 2.48, 2.20, 3.65, SILVER, F_METAL, 0.0)
	_quad_px(st, 5.19, y_floor + 0.08, y_floor + 2.40, 2.28, 3.57, GLASS_WARM, F_SHOP, 0.42)
	_box(st, 5.06, 5.18, y_sill, y_floor + 2.48, -2.80, 1.25, SILVER, F_METAL, 0.0)
	_quad_px(st, 5.19, y_sill + 0.06, y_floor + 2.40, -2.72, 1.17, GLASS_WARM, F_SHOP, 0.56)
	_box(st, 5.14, 5.36, y_sill - 0.08, y_sill + 0.02, -2.85, 1.30, WHITE_FASCIA, F_METAL, 0.0)
	_box(st, 5.10, 6.25, y_floor + 2.54, y_floor + 2.72, -3.10, 3.90, WHITE_FASCIA, F_METAL, 0.0)
	_box(st, 5.10, 6.28, y_floor + 2.66, y_floor + 2.76, -3.14, 3.94, CLOCK_BLUE, F_MATTE, 0.0)

	# --- C. Attached Front Gabled White Corrugated-Metal Drive-In Carhop Canopy ---
	# Projects SW from the diner nose (x = +2.10 .. +8.45, z = +7.50 .. +21.85) — 100% open underneath!
	_carhop_canopy(st, w, CLK_ORIG, CLK_ALONG, CLK_OUT, 2.10, 8.45, 7.50, 21.85, y_floor + 3.04, y_floor + 3.92, true)

	# --- D. Detached SW Drive-In Carhop Canopy (replaces generic solid box at x=+9.1..+13.6) ---
	# Exact surveyed footprint (z = -4.2 .. +23.8), 100% open & ride-through underneath!
	_carhop_canopy(st, w, CLK_ORIG, CLK_ALONG, CLK_OUT, 9.10, 13.65, -4.20, 23.80, y_floor + 3.04, y_floor + 3.68, false)

	# --- E. Iconic Four-Sided Working-Clock Marquee Pylon Sign (ref_clock_2.jpg & ref_clock_3.jpg) ---
	# Stands at local (+8.2, +23.0) right at the NW canopy corner (~7 m behind sidewalk, ~25 m from road CL)
	var yp := _sample_ground(w, CLK_ORIG, CLK_ALONG, CLK_OUT, 8.2, 23.0)
	var px := 8.2
	var pz_s := 23.0

	# Chunky painted white concrete curb plinth (ref_clock_3.jpg)
	_box(st, px - 0.52, px + 0.52, yp - 0.8, yp + 0.86, pz_s - 1.25, pz_s + 1.25, WHITE_FASCIA, F_STONE, 0.14)
	_box(st, px - 0.56, px + 0.56, yp + 0.80, yp + 0.90, pz_s - 1.30, pz_s + 1.30, CONCRETE, F_STONE, 0.18)

	# Slender silver-gray smooth concave Googie pedestal flaring into the marquee cube (ref_clock_2.jpg!)
	_box(st, px - 0.22, px + 0.22, yp + 0.86, yp + 3.45, pz_s - 0.22, pz_s + 0.22, SILVER, F_METAL, 0.0)
	var flare_steps := 8
	for s in flare_steps:
		var t0 := float(s) / float(flare_steps)
		var t1 := float(s + 1) / float(flare_steps)
		var fy0 := yp + lerpf(3.45, 5.12, t0)
		var fy1 := yp + lerpf(3.45, 5.12, t1)
		var r0 := lerpf(0.22, 1.04, pow(t0, 2.2))
		var r1 := lerpf(0.22, 1.04, pow(t1, 2.2))
		_taper_frustum(st, px, pz_s, fy0, fy1, r0, r1, Color("adb4bc"), F_METAL)

	# Four-sided Cobalt-Blue Stainless-Trimmed Marquee Cube (2.26 m cube, y = 5.12 .. 7.38 m)
	var cy0 := yp + 5.12
	var cy1 := yp + 7.38
	var cr := 1.13
	_box(st, px - cr, px + cr, cy0, cy1, pz_s - cr, pz_s + cr, CLOCK_BLUE, F_MATTE, 0.0)
	# Crisp brushed-stainless corner & top/bottom framing rails (ref_clock_2.jpg)
	_box(st, px - cr - 0.05, px + cr + 0.05, cy0 - 0.06, cy0 + 0.06, pz_s - cr - 0.05, pz_s + cr + 0.05, SILVER, F_METAL, 0.0)
	_box(st, px - cr - 0.05, px + cr + 0.05, cy1 - 0.06, cy1 + 0.06, pz_s - cr - 0.05, pz_s + cr + 0.05, SILVER, F_METAL, 0.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(st, px + sx * cr - 0.055, px + sx * cr + 0.055, cy0, cy1, pz_s + sz * cr - 0.055, pz_s + sz * cr + 0.055, SILVER, F_METAL, 0.0)

	# TWO OPPOSITE ROUND LIVE WORKING ANALOG CLOCK FACES (NW toward Wade Hampton & SE toward lot)
	# Rendered by court_square.gdshader finish 14 (F_CLOCK) driven by live greenville_hour,
	# masked cleanly into a true round circular dial inside the cobalt-blue cube (ref_clock_2.jpg)!
	var dial_r := 0.96
	var cym := (cy0 + cy1) * 0.5
	_round_clock_face(st, px, cym, pz_s + cr + 0.025, dial_r, 1.0, WHITE_FASCIA)
	_round_clock_face(st, px, cym, pz_s - cr - 0.025, dial_r, -1.0, WHITE_FASCIA)

	# Original retro crimson-and-white diner horizontal accent band on the SW/NE text faces
	# (pure Clock Drive-In heritage; no third-party beverage trademark)
	for side: float in [-1.0, 1.0]:
		var fx := px + side * (cr + 0.025)
		_box(st, fx - 0.015, fx + 0.015, cy0 + 0.34, cy0 + 0.48, pz_s - 0.88, pz_s + 0.88, DINER_RED, F_MATTE, 0.0)
		_box(st, fx - 0.015, fx + 0.015, cy0 + 0.24, cy0 + 0.34, pz_s - 0.88, pz_s + 0.88, WHITE_FASCIA, F_LAMP, 0.2)
		var ry := PI * 0.5 if side > 0.0 else -PI * 0.5
		_label(site, "CLOCK\nDRIVE-IN", Vector3(px + side * (cr + 0.05), cy0 + 1.38, pz_s), ry, 1.92, WHITE_FASCIA, FONTS.heading(), SIGN_FAR)
		_label(site, "EST. 1954", Vector3(px + side * (cr + 0.05), cy0 + 0.68, pz_s), ry, 1.15, GOLD_ACCENT, FONTS.caps(), SIGN_NEAR)
	_label(site, "1844", Vector3(px + 0.25, yp + 2.35, pz_s), PI * 0.5, 0.42, CHARCOAL, FONTS.bold(), 85.0)
	_label(site, "THE CLOCK DRIVE-IN", Vector3(-1.4, y_roof - 0.24, 23.66), 0.0, 5.2, CLOCK_BLUE, FONTS.heading(), SIGN_NEAR)

	# The two gables straddle the county lot edge. Infill the detached
	# canopy, then flare the entry between the two public sidewalk ends.
	var apron := Apron.new(w, site, true)
	apron.rect(-7.4, -5.83, -12.9, 22.73, CONCRETE)
	apron.rect(-7.4, 3.5, 22.73, 24.3, CONCRETE)
	apron.rect(2.05, 3.5, 6.85, 22.73, CONCRETE)
	apron.rect(5.12, 6.7, -15.84, 6.85, CONCRETE)
	apron.rect(7.35, 16.3, -6.2, 24.3)
	apron.patch([Vector2(-9., 24.3), Vector2(21.2, 24.3), Vector2(21.2, 33.4),
		Vector2(22., 38.95), Vector2(1., 38.95), Vector2(-4.3, 32.), Vector2(-4.3, 30.)])
	# Thin painted divisions at the post stations, with an open through lane.
	for j in 7:
		var z := lerpf(-3.75, 23.35, j / 6.)
		apron.rect(11.56, 15.95, z - .065, z + .065, Apron.PAINT, .042)
		apron.rect(9.38, 11.19, z - .065, z + .065, Apron.PAINT, .042)
	apron.finish(st, site)
	_emit_mesh(site, st, "ClockDriveInMesh", ARCH_RANGE)


## Builds an open gabled white corrugated-metal drive-in carhop canopy on slender steel posts,
## with hanging carhop menu boards and warm under-canopy strip lights (ref_clock_3.jpg).
static func _carhop_canopy(st: SurfaceTool, w, orig: Vector2, along: Vector2, out: Vector2,
		x0: float, x1: float, z0: float, z1: float, y_eave: float, y_ridge: float, attached: bool) -> void:
	var xm := (x0 + x1) * 0.5
	# Gabled corrugated white roof slopes (left & right pitched planes + soffit + gable end walls)
	var roof_col := Color("eaeef2")
	# Left roof slope (x0 -> xm)
	var nl := Vector3(-(y_ridge - y_eave), xm - x0, 0.0).normalized()
	_emit_quad(st, Vector3(x0, y_eave, z0), Vector3(xm, y_ridge, z0), Vector3(xm, y_ridge, z1), Vector3(x0, y_eave, z1), nl, roof_col, F_FLUTES, 0.95)
	_emit_quad(st, Vector3(x0, y_eave - 0.06, z1), Vector3(xm, y_ridge - 0.06, z1), Vector3(xm, y_ridge - 0.06, z0), Vector3(x0, y_eave - 0.06, z0), -nl, CONCRETE, F_MATTE, 0.0)
	# Right roof slope (xm -> x1)
	var nr := Vector3(y_ridge - y_eave, x1 - xm, 0.0).normalized()
	_emit_quad(st, Vector3(xm, y_ridge, z0), Vector3(x1, y_eave, z0), Vector3(x1, y_eave, z1), Vector3(xm, y_ridge, z1), nr, roof_col, F_FLUTES, 0.95)
	_emit_quad(st, Vector3(xm, y_ridge - 0.06, z1), Vector3(x1, y_eave - 0.06, z1), Vector3(x1, y_eave - 0.06, z0), Vector3(xm, y_ridge - 0.06, z0), -nr, CONCRETE, F_MATTE, 0.0)
	# White gable end triangles (NW front z1 & SE back z0) + perimeter fascia trim
	_tri(st, Vector3(x0, y_eave, z1), Vector3(xm, y_ridge, z1), Vector3(x1, y_eave, z1), Vector3.BACK, WHITE_FASCIA, Vector2(F_FLUTES / 16.0, 0.95))
	_tri(st, Vector3(x1, y_eave, z0), Vector3(xm, y_ridge, z0), Vector3(x0, y_eave, z0), Vector3.FORWARD, WHITE_FASCIA, Vector2(F_FLUTES / 16.0, 0.95))
	_box(st, x0 - 0.04, x1 + 0.04, y_eave - 0.14, y_eave + 0.02, z1 - 0.06, z1 + 0.06, WHITE_FASCIA, F_METAL, 0.0)
	_box(st, x0 - 0.04, x1 + 0.04, y_eave - 0.14, y_eave + 0.02, z0 - 0.06, z0 + 0.06, WHITE_FASCIA, F_METAL, 0.0)
	_box(st, x1 - 0.06, x1 + 0.04, y_eave - 0.14, y_eave + 0.02, z0, z1, WHITE_FASCIA, F_METAL, 0.0)
	if not attached:
		_box(st, x0 - 0.04, x0 + 0.06, y_eave - 0.14, y_eave + 0.02, z0, z1, WHITE_FASCIA, F_METAL, 0.0)

	# Slender silver steel pipe support posts (open ride-through drive-in bays!)
	var bays := maxi(3, roundi((z1 - z0) / 4.4))
	var post_xs: Array = [xm, x1 - 0.25] if attached else [xm]
	for j in bays + 1:
		var pz := lerpf(z0 + 0.45, z1 - 0.45, float(j) / float(bays))
		for px: float in post_xs:
			var gy := _sample_ground(w, orig, along, out, px, pz)
			_oct_col(st, px, pz, gy - 0.4, y_eave - 0.04, 0.065, SILVER, F_METAL)
		# Under-canopy transverse steel tie beam + hanging menu boards + ceiling light
		if j < bays:
			var zmid := lerpf(z0 + 0.45, z1 - 0.45, (float(j) + 0.5) / float(bays))
			_box(st, xm - 0.14, xm + 0.14, y_eave - 0.12, y_eave - 0.04, zmid - 0.65, zmid + 0.65, LAMP_WARM, F_LAMP, 0.55)
			var mb_x := x1 - 0.35 if attached else x0 + 0.45
			_box(st, mb_x - 0.04, mb_x + 0.04, y_eave - 0.56, y_eave - 0.16, zmid - 0.48, zmid + 0.48, WHITE_FASCIA, F_MATTE, 0.0)
			_box(st, mb_x - 0.05, mb_x + 0.05, y_eave - 0.24, y_eave - 0.16, zmid - 0.48, zmid + 0.48, CLOCK_BLUE, F_MATTE, 0.0)


# =============================================================================
# Shared architectural geometry & label helpers
# =============================================================================
# CityImagery/2024_Pictometry_SP, in metres along and out from each facade.
# Cut both asphalt and paint on the actual DEM diagonals. These thin finishes
# use the terrain collider. Keep the four existing opaque batches and material.
class Apron:
	const TAR := Color("939296")
	const PAINT := Color("f4ecd4")
	var world
	var frame: Transform2D
	var surface := SurfaceTool.new()
	var lots := []

	func _init(w, site: Node3D, clip_lots := false):
		world = w
		var t := site.transform
		frame = Transform2D(Vector2(t.basis.x.x, t.basis.x.z), Vector2(t.basis.z.x, t.basis.z.z), Vector2(t.origin.x, t.origin.z))
		if clip_lots:
			lots = w._parking_grid.get(w._gcell(frame.origin), [])
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func rect(x0: float, x1: float, z0: float, z1: float, tint := TAR, lift := 0.025):
		patch([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)], tint, lift)

	func patch(points: Array, tint := TAR, lift := 0.025):
		var outline := frame * PackedVector2Array(points)
		var pieces := [outline]
		# The county lot wraps Hall of Fame and excludes both Clock canopies.
		# Restore the diner's cutout only where a new walk crosses its boundary.
		for ring: PackedVector2Array in lots:
			if lift == .025:
				for border in [ring] + world._parking_holes.get(hash(ring), []):
					var loop: PackedVector2Array = border.duplicate()
					loop.append(loop[0])
					for run in Geometry2D.intersect_polyline_with_polygon(loop, outline):
						edge(run)
			var remaining := []
			for piece: PackedVector2Array in pieces:
				remaining.append_array(Geometry2D.clip_polygons(piece, ring))
				for hole in world._parking_holes.get(hash(ring), []):
					remaining.append_array(Geometry2D.intersect_polygons(piece, hole))
			pieces = remaining
		surface.set_normal(Vector3.UP)
		surface.set_color(tint)
		for piece: PackedVector2Array in pieces:
			var indices := Geometry2D.triangulate_polygon(piece)
			for i in range(0, indices.size(), 3):
				var a := [piece[indices[i]], 0., 0., 0., 0.]
				var b := [piece[indices[i+1]], 0., 0., 0., 0.]
				var c := [piece[indices[i+2]], 0., 0., 0., 0.]
				world._tri_terrain_grid(surface, a, b, c, lift, false, true)

	# The indexed asphalt is higher than the terrain finish. Close the riser
	# under its curb so grass cannot show through from a low riding angle.
	func edge(run: PackedVector2Array):
		var top: Vector3 = world._at(run[0], world.PARKING_LIFT)
		for j in range(1, run.size()):
			var count := maxi(1, ceili(run[j-1].distance_to(run[j])))
			for k in range(1, count + 1):
				var next: Vector3 = world._at(run[j-1].lerp(run[j], float(k) / count), world.PARKING_LIFT)
				var normal := (next - top).cross(Vector3.UP).normalized()
				surface.set_color(CONCRETE)
				surface.set_normal(normal)
				surface.set_uv2(Vector2.ZERO)
				surface.set_uv(Vector2.ONE)
				var drop := Vector3.DOWN * .09
				for v in [top, next, next + drop, top, next + drop, top + drop]:
					surface.add_vertex(v)
				top = next

	func stalls(x: float, z: float, count: int, spacing: float, depth: float):
		for i in count + 1:
			var u := x + i * spacing
			rect(u - .055, u + .055, z, z + depth, PAINT, .042)

	func island(x: float, z: float, half_length := 2.54):
		# Chamfered concrete edging and bark around existing plantings and signs.
		for margin in [0., .17]:
			var dx: float = 1.23 - margin
			var dz: float = half_length - margin
			var bed := [
				Vector2(x-dx+.38, z-dz), Vector2(x+dx-.38, z-dz),
				Vector2(x+dx, z-dz+.38), Vector2(x+dx, z+dz-.38),
				Vector2(x+dx-.38, z+dz), Vector2(x-dx+.38, z+dz),
				Vector2(x-dx, z+dz-.38), Vector2(x-dx, z-dz+.38)]
			patch(bed, CONCRETE if margin == 0. else Color("805d44"), .049 + margin * .08)

	func finish(st: SurfaceTool, site: Node3D):
		st.append_from(surface.commit(), 0, site.transform.affine_inverse())


static func _make_site_node(parent: Node3D, node_name: String, orig: Vector2, along: Vector2, out: Vector2) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.transform = Transform3D(_site_basis(along, out), Vector3(orig.x, 0.0, orig.y))
	parent.add_child(n)
	return n


static func _emit_mesh(parent: Node3D, st: SurfaceTool, mesh_name: String, max_range: float) -> MeshInstance3D:
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = mesh_name
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = max_range
	parent.add_child(mi)
	return mi


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font, far: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 96
	var widest := 1.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	l.pixel_size = width_m / widest
	l.modulate = col
	l.outline_modulate = Color("181512")
	l.outline_size = 6
	l.shaded = false
	l.double_sided = false
	l.line_spacing = -8.0
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = far
	parent.add_child(l)
	return l


## Four-sided trapezoidal sloped mansard roof with flat crown & under-eave soffit.
static func _mansard_roof(st: SurfaceTool, bx0: float, bx1: float, bz0: float, bz1: float,
		tx0: float, tx1: float, tz0: float, tz1: float, y0: float, y1: float, roof_col: Color, soffit_col: Color) -> void:
	# Front (+Z) slope
	var nf := Vector3(0.0, bz1 - tz1, y1 - y0).normalized()
	_emit_quad(st, Vector3(tx0, y1, tz1), Vector3(tx1, y1, tz1), Vector3(bx1, y0, bz1), Vector3(bx0, y0, bz1), nf, roof_col, F_MATTE, 0.0)
	# Back (-Z) slope
	var nb := Vector3(0.0, tz0 - bz0, -(y1 - y0)).normalized()
	_emit_quad(st, Vector3(tx1, y1, tz0), Vector3(tx0, y1, tz0), Vector3(bx0, y0, bz0), Vector3(bx1, y0, bz0), nb, roof_col, F_MATTE, 0.0)
	# Right (+X) slope
	var nr := Vector3(y1 - y0, bx1 - tx1, 0.0).normalized()
	_emit_quad(st, Vector3(tx1, y1, tz1), Vector3(tx1, y1, tz0), Vector3(bx1, y0, bz0), Vector3(bx1, y0, bz1), nr, roof_col, F_MATTE, 0.0)
	# Left (-X) slope
	var nl := Vector3(-(y1 - y0), tx0 - bx0, 0.0).normalized()
	_emit_quad(st, Vector3(tx0, y1, tz0), Vector3(tx0, y1, tz1), Vector3(bx0, y0, bz1), Vector3(bx0, y0, bz0), nl, roof_col, F_MATTE, 0.0)
	# Flat crown roof & under-eave soffit + perimeter fascia lip
	_quad_py(st, tx0, tx1, tz0, tz1, y1, Color("b8b1a4"), F_MATTE, 0.0)
	_quad_ny(st, bx0, bx1, bz0, bz1, y0, soffit_col, F_MATTE, 0.0)
	_box(st, bx0 - 0.04, bx1 + 0.04, y0 - 0.06, y0 + 0.08, bz0 - 0.04, bz1 + 0.04, CHARCOAL, F_METAL, 0.0)


## Long front-overhanging sloped mansard canopy for a strip center (with cream soffit).
static func _mansard_front_strip(st: SurfaceTool, x0: float, x1: float, z_wall: float, z_eave: float,
		y0: float, y1: float, roof_col: Color, soffit_col: Color) -> void:
	var z_top := z_eave - 0.86
	var nf := Vector3(0.0, z_eave - z_top, y1 - y0).normalized()
	_emit_quad(st, Vector3(x0, y1, z_top), Vector3(x1, y1, z_top), Vector3(x1, y0, z_eave), Vector3(x0, y0, z_eave), nf, roof_col, F_MATTE, 0.0)
	# End caps (+X and -X)
	_emit_quad(st, Vector3(x1, y1, z_top), Vector3(x1, y1, z_wall), Vector3(x1, y0, z_wall), Vector3(x1, y0, z_eave), Vector3.RIGHT, roof_col, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x0, y1, z_wall), Vector3(x0, y1, z_top), Vector3(x0, y0, z_eave), Vector3(x0, y0, z_wall), Vector3.LEFT, roof_col, F_MATTE, 0.0)
	# Top cap & bright cream walkway soffit + eave drip rail
	_quad_py(st, x0, x1, z_wall, z_top, y1, Color("b4aca0"), F_MATTE, 0.0)
	_quad_ny(st, x0, x1, z_wall, z_eave, y0, soffit_col, F_MATTE, 0.0)
	_box(st, x0 - 0.04, x1 + 0.04, y0 - 0.05, y0 + 0.09, z_eave - 0.08, z_eave + 0.04, CHARCOAL, F_METAL, 0.0)


static func _sloped_rib_z(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, sign_z: float, col: Color) -> void:
	var hw := 0.032
	var off := Vector3(0.0, 0.018, 0.032 * sign_z)
	var n := Vector3(0.0, absf(z0 - z1), (y1 - y0) * sign_z).normalized()
	_emit_quad(st, Vector3(x - hw, y1, z1) + off, Vector3(x + hw, y1, z1) + off,
		Vector3(x + hw, y0, z0) + off, Vector3(x - hw, y0, z0) + off, n, col, F_METAL, 0.0)


static func _sloped_rib_x(st: SurfaceTool, z: float, y0: float, y1: float, x0: float, x1: float, sign_x: float, col: Color) -> void:
	var hw := 0.032
	var off := Vector3(0.032 * sign_x, 0.018, 0.0)
	var n := Vector3((y1 - y0) * sign_x, absf(x0 - x1), 0.0).normalized()
	_emit_quad(st, Vector3(x1, y1, z + hw) + off, Vector3(x1, y1, z - hw) + off,
		Vector3(x0, y0, z - hw) + off, Vector3(x0, y0, z + hw) + off, n, col, F_METAL, 0.0)


static func _oct_col(st: SurfaceTool, cx: float, cz: float, y0: float, y1: float, r: float, col: Color, fin: float) -> void:
	const N := 8
	for i in N:
		var a0 := float(i) * TAU / float(N)
		var a1 := float(i + 1) * TAU / float(N)
		var p0 := Vector3(cx + cos(a0) * r, y0, cz + sin(a0) * r)
		var p1 := Vector3(cx + cos(a1) * r, y0, cz + sin(a1) * r)
		var p2 := Vector3(cx + cos(a1) * r, y1, cz + sin(a1) * r)
		var p3 := Vector3(cx + cos(a0) * r, y1, cz + sin(a0) * r)
		var am := (a0 + a1) * 0.5
		_emit_quad(st, p3, p2, p1, p0, Vector3(cos(am), 0.0, sin(am)), col, fin, 0.0)
	var top_c := Vector3(cx, y1, cz)
	var uv2 := Vector2(fin / 16.0, 0.0)
	for i in N:
		var a0 := float(i) * TAU / float(N)
		var a1 := float(i + 1) * TAU / float(N)
		_tri(st, top_c, Vector3(cx + cos(a0) * r, y1, cz + sin(a0) * r),
			Vector3(cx + cos(a1) * r, y1, cz + sin(a1) * r), Vector3.UP, col, uv2)


static func _box(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_pz(st, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz(st, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_px(st, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx(st, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py(st, x0, x1, z0, z1, y1, col, fin, seed)
	_quad_ny(st, x0, x1, z0, z1, y0, col, fin, seed)


# Every quad uses Godot clockwise front-face winding when viewed from outside:
# tl (UV 0,0) -> tr (UV 1,0) -> br (UV 1,1) and tl -> br -> bl (UV 0,1).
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


## Smooth square-section tapered frustum segment for the Clock Drive-In Googie pedestal.
static func _taper_frustum(st: SurfaceTool, cx: float, cz: float, y0: float, y1: float, r0: float, r1: float, col: Color, fin: float) -> void:
	var dy := y1 - y0
	var dr := r1 - r0
	var nz_p := Vector3(0.0, -dr, dy).normalized()
	_emit_quad(st, Vector3(cx - r1, y1, cz + r1), Vector3(cx + r1, y1, cz + r1),
		Vector3(cx + r0, y0, cz + r0), Vector3(cx - r0, y0, cz + r0), nz_p, col, fin, 0.0)
	var nz_n := Vector3(0.0, -dr, -dy).normalized()
	_emit_quad(st, Vector3(cx + r1, y1, cz - r1), Vector3(cx - r1, y1, cz - r1),
		Vector3(cx - r0, y0, cz - r0), Vector3(cx + r0, y0, cz - r0), nz_n, col, fin, 0.0)
	var nx_p := Vector3(dy, -dr, 0.0).normalized()
	_emit_quad(st, Vector3(cx + r1, y1, cz + r1), Vector3(cx + r1, y1, cz - r1),
		Vector3(cx + r0, y0, cz - r0), Vector3(cx + r0, y0, cz + r0), nx_p, col, fin, 0.0)
	var nx_n := Vector3(-dy, -dr, 0.0).normalized()
	_emit_quad(st, Vector3(cx - r1, y1, cz - r1), Vector3(cx - r1, y1, cz + r1),
		Vector3(cx - r0, y0, cz + r0), Vector3(cx - r0, y0, cz - r0), nx_n, col, fin, 0.0)


## Circular 24-gon live analog clock dial using court_square.gdshader finish 14 (F_CLOCK)
## with a slim brushed-silver bezel ring so the round dial pops inside the cobalt-blue cube.
static func _round_clock_face(st: SurfaceTool, cx: float, cy: float, z: float, r: float, sign_z: float, col: Color) -> void:
	const N := 24
	var nrm := Vector3(0.0, 0.0, sign_z)
	var uv2_clk := Vector2(F_CLOCK / 16.0, 0.0)
	var uv2_rim := Vector2(F_METAL / 16.0, 0.0)
	var center := Vector3(cx, cy, z)
	for i in N:
		var a0 := float(i) * TAU / float(N)
		var a1 := float(i + 1) * TAU / float(N)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var p0 := Vector3(cx + c0 * r * sign_z, cy + s0 * r, z)
		var p1 := Vector3(cx + c1 * r * sign_z, cy + s1 * r, z)
		# Clockwise front-face fan: center -> p1 -> p0 (since a1 > a0 is CCW in XY)
		st.set_color(col); st.set_normal(nrm); st.set_uv2(uv2_clk)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(center)
		st.set_uv(Vector2(0.5 + c1 * 0.5, 0.5 - s1 * 0.5)); st.add_vertex(p1)
		st.set_uv(Vector2(0.5 + c0 * 0.5, 0.5 - s0 * 0.5)); st.add_vertex(p0)
		# Slim outer chrome bezel ring around the circular dial
		var r_out := r + 0.055
		var q0 := Vector3(cx + c0 * r_out * sign_z, cy + s0 * r_out, z + 0.015 * sign_z)
		var q1 := Vector3(cx + c1 * r_out * sign_z, cy + s1 * r_out, z + 0.015 * sign_z)
		var i0 := Vector3(cx + c0 * (r - 0.01) * sign_z, cy + s0 * (r - 0.01), z + 0.015 * sign_z)
		var i1 := Vector3(cx + c1 * (r - 0.01) * sign_z, cy + s1 * (r - 0.01), z + 0.015 * sign_z)
		st.set_color(SILVER); st.set_normal(nrm); st.set_uv2(uv2_rim)
		st.set_uv(Vector2.ZERO); st.add_vertex(q1)
		st.set_uv(Vector2.ZERO); st.add_vertex(q0)
		st.set_uv(Vector2.ZERO); st.add_vertex(i0)
		st.set_uv(Vector2.ZERO); st.add_vertex(q1)
		st.set_uv(Vector2.ZERO); st.add_vertex(i0)
		st.set_uv(Vector2.ZERO); st.add_vertex(i1)
