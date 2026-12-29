extends RefCounted
## South Carolina Children's Theatre (153 Augusta Street, West End, Greenville, SC).
## Contemporary performing-arts landmark directly across Augusta Street from Gather GVL
## and north of Fluor Field.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (gather_gvl_westend_2026.jpg)
## - OSM footprint way/48464401 (game/data/buildings.json [415], 44 vertices)
## - Craig Gaulden Davis Architecture (PBK) & Triangle Construction project documentation
## - Metromont / AltusGroup CarbonCast architectural precast concrete specifications
##
## Local right-handed frame aligned to the straight 55.57 m SW theatre wall (v[6] -> v[7]):
##   Local +X (ALONG) runs NNE parallel to Augusta Street (0..55.0 m).
##   Local +Z (OUT)   runs ESE away from Augusta Street (-5.8..+55.6 m).
##   Local -Z         faces WNW directly toward Augusta Street & Gather GVL.
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D signage and solid StaticBody3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-449.70, 372.60)
const ALONG := Vector2(0.521887, -0.853015)
const OUT := Vector2(0.853015, 0.521887)
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

# Exact centroid of game/data/buildings.json [415] (way/48464401)
const FOOTPRINT_CENTER := Vector2(-432.5, 349.6)

const ARCH_RANGE := 650.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 160.0

# Deep foundation skirt (-2.80 m local -> ~15.14 m world, 0.80 m below lowest SE terrain)
const BASE_Y := -2.80

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Authentic SCCT palette (sRGB vertex colors; court_square.gdshader squares to linear)
# Precast concrete (Metromont light-gray architectural mix with sandblasted reveals)
const PRECAST_LIGHT := Color("dddad2")
const PRECAST_MID := Color("c9c5bc")
const PRECAST_WARM := Color("d5cfc3")
const PRECAST_PLINTH := Color("9a968e")
const PLAZA_CONCRETE := Color("cbc7be")
const CURB_CHARCOAL := Color("3b3f44")

# Curvilinear metal "theatrical curtain" & architectural trims
const METAL_CURTAIN := Color("e4dfd5")
const METAL_RIB := Color("c7c2b8")
const METAL_SILVER := Color("cfd5da")
const STEEL_DARK := Color("2a2e34")
const STEEL_MID := Color("4c525a")
const SOFFIT_WARM := Color("c69666")

# 2026 Pictometry aerial sampled cream/tan TPO roof tones
const ROOF_BRIGHT := Color("f5eedc") # Bell MainStage fly tower roof
const ROOF_MID := Color("ece6d6")    # Mid-east backstage roof with 3 monitors
const ROOF_CREAM := Color("dfd5c4")  # SW rounded wing & north rotunda roof
const ROOF_LOBBY := Color("eee5d3")  # Pleated Augusta St lobby roof

# Glazing, lighting & landscaping
const GLASS_COOL := Color("8ca5b4")
const LOBBY_GLOW := Color("ffe6b8")
const LAMP_WARM := Color("ffe098")
const PLANTER_GREEN := Color("4e7f42")

# Signature SCCT playful accent colors (Craig Gaulden Davis: orange, green, blue, teal)
const ACCENT_ORANGE := Color("eb7824")
const ACCENT_GREEN := Color("68ba42")
const ACCENT_BLUE := Color("2e80c8")
const ACCENT_TEAL := Color("22a8a8")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG * x + OUT * z


static func owns_footprint(c: Vector2) -> bool:
	return c.distance_squared_to(FOOTPRINT_CENTER) < 36.0


static func _floor_y(w) -> float:
	# Anchor finished lobby floor cleanly above the pleated Augusta St entrance grade
	# (~17.88 m south end, ~17.60 m center, ~17.11 m flat north rotunda / mainstage pad).
	# Deep foundation skirts (BASE_Y = -2.80) seal solidly into the SE slope (~15.94 m).
	var y0: float = w.ground_y(site(18.0, -5.0), false, false)
	var y1: float = w.ground_y(site(30.0, -4.0), false, false)
	var y2: float = w.ground_y(site(46.0, 2.0), false, false)
	return maxf(y0, maxf(y1, y2)) + 0.06


static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, Vector3(ORIGIN.x, _floor_y(w), ORIGIN.y))


## Tight clearing ring wrapping way/48464401 and the immediate civic plaza while
## leaving Augusta Street (>= 6.0 m from asphalt edge) and street trees untouched.
static func clearing() -> PackedVector2Array:
	return PackedVector2Array([
		site(-1.0, 0.5),
		site(-1.0, 56.6),
		site(18.5, 56.6),
		site(18.5, 53.6),
		site(41.2, 53.6),
		site(41.2, 13.8),
		site(56.2, 13.8),
		site(56.2, -10.8),
		site(15.5, -10.8),
		site(8.5, -6.5),
		site(2.5, -4.5),
	])


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	var pose := _pose(w)
	# Keep stray parked cars and street scatter out of the Augusta St civic plaza
	w._index_line([site(16.0, -9.8), site(55.0, -9.8)], 2.0)

	# 1. SW long classroom / studio / Younts 2nd Stage wing + semicircular apse
	_solid(w, pose, 0.0, 17.54, BASE_Y, 9.15, 0.0, 55.57)
	_solid(w, pose, 1.5, 16.5, BASE_Y, 9.15, -3.55, 0.0)
	_solid(w, pose, 4.4, 14.0, BASE_Y, 9.15, -5.15, -3.55)

	# 2. Bell MainStage proscenium auditorium & tall fly tower
	_solid(w, pose, 17.54, 40.0, BASE_Y, 13.95, 11.97, 29.5)
	# 3. Mid-east backstage / shop wing
	_solid(w, pose, 17.54, 40.0, BASE_Y, 11.70, 29.5, 41.8)
	# 4. East mechanical / loading bay wing
	_solid(w, pose, 17.54, 40.0, BASE_Y, 10.55, 41.8, 52.55)

	# 5. Sweeping pleated Augusta Street lobby
	_solid(w, pose, 17.3, 41.2, BASE_Y, 7.95, -4.6, 12.0)

	# 6. Curved North Rotunda corner pavilion & concave drop-off neck
	_solid(w, pose, 41.0, 55.0, BASE_Y, 9.65, -3.7, 5.75)
	_solid(w, pose, 40.0, 48.0, BASE_Y, 9.65, 5.75, 8.8)
	_solid(w, pose, 40.0, 43.8, BASE_Y, 9.65, 8.8, 12.0)

	# 7. Walkable raised civic plaza slab + Augusta St monument sign + angled monoliths
	_solid(w, pose, 15.8, 55.2, BASE_Y, 0.02, -10.2, -1.2)
	_solid(w, pose, 40.0, 55.2, BASE_Y, 0.02, 5.5, 13.2)
	_solid(w, pose, 45.5, 50.5, -0.1, 2.45, -8.95, -8.30)
	for mx: float in [22.8, 31.4, 39.2]:
		_solid(w, pose, mx - 0.65, mx + 0.65, 0.0, 5.4, -7.2, -5.8)


static func build(w) -> Node3D:
	var root := Node3D.new()
	root.name = "SCChildrensTheatre"
	root.transform = _pose(w)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_plaza_and_monument(st)
	_build_sw_rounded_wing(st)
	_build_mainstage_core(st)
	_build_pleated_lobby(st)
	_build_north_rotunda(st)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "SCChildrensTheatre_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root)
	return root


static func _build_plaza_and_monument(st: SurfaceTool) -> void:
	# Augusta Street civic entry plaza terrace (strictly z >= -10.2, > 6 m clear of road edge)
	_box(st, 15.8, 55.2, BASE_Y, 0.02, -10.2, -1.2, PLAZA_CONCRETE, F_STONE, 0.10)
	# Crisp charcoal curb apron along Augusta Street plaza perimeter
	_box(st, 15.65, 55.35, -0.30, 0.06, -10.35, -10.12, CURB_CHARCOAL, F_STONE, 0.20)
	_box(st, 15.65, 15.90, -0.30, 0.06, -10.35, -3.40, CURB_CHARCOAL, F_STONE, 0.22)

	# Concave NE parking drop-off entry court
	_box(st, 40.0, 55.2, BASE_Y, 0.02, 5.5, 13.2, PLAZA_CONCRETE, F_STONE, 0.14)
	_box(st, 40.0, 55.35, -0.95, 0.05, 13.12, 13.35, CURB_CHARCOAL, F_STONE, 0.24)

	# Broad 4-step architectural precast stairs stepping cleanly down to the flat 17.11 m
	# north driveway & NE drop-off grade (no floating plaza rim!)
	for i in 4:
		var sy := -0.22 * float(i + 1)
		var sx0 := 55.20 + float(i) * 0.42
		var sx1 := sx0 + 0.46
		# North Augusta crosswalk stair flight
		_box(st, sx0, sx1, -1.35, sy, -9.8, 5.6, PLAZA_CONCRETE, F_STONE, 0.30 + float(i) * 0.04)
		# Concave NE drop-off stair flight
		var sz0 := 13.20 + float(i) * 0.42
		var sz1 := sz0 + 0.46
		_box(st, 40.4, 54.8, -1.35, sy, sz0, sz1, PLAZA_CONCRETE, F_STONE, 0.45 + float(i) * 0.04)

	# Architectural dark-charcoal plaza planters (matching landscaped beds in 2026 aerial)
	for pl: Array in [
		[16.2, 20.4, -9.8, -8.2],
		[35.2, 40.4, -9.8, -8.2],
		[41.2, 44.2, 10.6, 12.4],
		[50.4, 53.8, 7.6, 9.6],
	]:
		_box(st, pl[0], pl[1], 0.0, 0.42, pl[2], pl[3], CURB_CHARCOAL, F_STONE, 0.15)
		_quad_py(st, pl[0] + 0.12, pl[1] - 0.12, pl[2] + 0.12, pl[3] - 0.12, 0.43, PLANTER_GREEN, F_MATTE, 0.0)

	# Freestanding Augusta Street Architectural Monument Sign (153 AUGUSTA ST)
	_box(st, 45.6, 50.4, -0.2, 0.32, -8.95, -8.30, PRECAST_PLINTH, F_STONE, 0.18)
	_box(st, 45.75, 50.25, 0.32, 2.28, -8.90, -8.35, PRECAST_LIGHT, F_STONE, 0.28)
	_box(st, 45.68, 50.32, 2.26, 2.40, -8.94, -8.31, STEEL_DARK, F_METAL, 0.0)
	# Playful 4-color SCCT signature accent strip across the monument crest
	var accents := [ACCENT_ORANGE, ACCENT_GREEN, ACCENT_BLUE, ACCENT_TEAL]
	for k in 4:
		var ax0 := lerpf(45.80, 50.20, float(k) * 0.25)
		var ax1 := lerpf(45.80, 50.20, float(k + 1) * 0.25)
		_box(st, ax0, ax1, 2.12, 2.26, -8.93, -8.32, accents[k], F_METAL, 0.0)


## Rounded SW wing (classrooms, Younts 2nd Stage, costume shop & semicircular west apse).
static func _build_sw_rounded_wing(st: SurfaceTool) -> void:
	var y_roof := 8.75
	var y_par := 9.15

	# 1. Straight 55.57 m SW precast bar (x = 0.0..17.54, z = 0.0..55.57)
	_box(st, 0.0, 17.54, BASE_Y, 1.35, 0.0, 55.57, PRECAST_PLINTH, F_STONE, 0.12)
	_box(st, 0.0, 17.54, 1.35, y_roof, 0.0, 55.57, PRECAST_LIGHT, F_STONE, 0.24)
	# Parapet walls enclosing the recessed cream TPO roof
	_box(st, 0.0, 0.42, y_roof, y_par, 0.0, 55.57, PRECAST_MID, F_STONE, 0.30)
	_box(st, 17.12, 17.54, y_roof, y_par, 0.0, 55.57, PRECAST_MID, F_STONE, 0.32)
	_box(st, 0.0, 17.54, y_roof, y_par, 55.15, 55.57, PRECAST_MID, F_STONE, 0.34)
	# Crisp silver coping cap & cream membrane roof surface
	_box(st, -0.05, 0.46, y_par - 0.08, y_par + 0.04, 0.0, 55.62, METAL_SILVER, F_METAL, 0.0)
	_box(st, -0.05, 17.59, y_par - 0.08, y_par + 0.04, 55.12, 55.62, METAL_SILVER, F_METAL, 0.0)
	_quad_py(st, 0.40, 17.14, 0.0, 55.18, y_roof + 0.02, ROOF_CREAM, F_MATTE, 0.0)

	# Rhythmic Metromont sandblasted precast pilasters & studio clerestory windows along SW wall (x = 0)
	_box(st, -0.10, 0.04, 4.30, 4.52, 0.0, 55.57, PRECAST_MID, F_STONE, 0.0)
	_box(st, -0.10, 0.04, 8.55, 8.78, 0.0, 55.57, METAL_SILVER, F_METAL, 0.0)
	for i in 7:
		var pz := 4.0 + float(i) * 7.8
		_box(st, -0.24, 0.04, BASE_Y, y_par, pz - 0.36, pz + 0.36, PRECAST_MID, F_STONE, 0.40 + float(i) * 0.05)
		if i < 6:
			var wz0 := pz + 0.65
			var wz1 := pz + 7.15
			var acc := ACCENT_TEAL if i % 2 == 0 else ACCENT_BLUE
			_quad_nx(st, -0.04, 5.10, 7.25, wz0, wz1, GLASS_COOL, F_WIN, 0.18 + float(i) * 0.12)
			_box(st, -0.12, 0.02, 7.25, 7.45, wz0 - 0.06, wz1 + 0.06, acc, F_METAL, 0.0)
			_box(st, -0.12, 0.02, 4.96, 5.10, wz0 - 0.06, wz1 + 0.06, STEEL_DARK, F_METAL, 0.0)

	# SE back elevation (z = 55.57): stage/studio exit doors + metal canopy + vertical precast reveals
	_box(st, 6.4, 11.2, 0.0, 2.7, 55.52, 55.68, STEEL_DARK, F_METAL, 0.0)
	_box(st, 6.0, 11.6, 2.72, 2.95, 55.55, 57.10, METAL_SILVER, F_METAL, 0.0)
	for rx: float in [3.5, 8.8, 14.2]:
		_box(st, rx - 0.22, rx + 0.22, BASE_Y, y_par, 55.52, 55.74, PRECAST_MID, F_STONE, 0.50)

	# 2. Iconic Semicircular West Apse facing Augusta Street (v[6]..v[0] exact 8-chord arc)
	var arc: Array[Vector2] = [
		Vector2(0.00, 0.00),
		Vector2(1.48, -1.61),
		Vector2(4.08, -3.67),
		Vector2(6.46, -4.77),
		Vector2(9.03, -5.17),
		Vector2(11.90, -4.70),
		Vector2(14.82, -3.56),
		Vector2(17.54, -1.25),
	]
	var apse_ring: Array[Vector2] = arc.duplicate()
	apse_ring.append(Vector2(17.54, 0.00))

	# Curved roof fan (verified strictly convex CW from hub (9.0, -0.5))
	_poly_cap_up(st, Vector2(9.0, -0.5), apse_ring, y_roof + 0.02, ROOF_CREAM, F_MATTE)

	# Faceted curved wall bands + panoramic Augusta-facing studio colonnade glazing + cornice
	var accents := [ACCENT_BLUE, ACCENT_TEAL, ACCENT_GREEN, ACCENT_ORANGE]
	for i in range(arc.size() - 1):
		var p0: Vector2 = arc[i]
		var p1: Vector2 = arc[i + 1]
		var d := p1 - p0
		var n2 := Vector2(d.y, -d.x).normalized()
		# Lower precast concrete plinth (extends deeply underground to absorb Augusta grade)
		_wall_quad(st, p0, p1, BASE_Y, 1.45, PRECAST_PLINTH, F_STONE, 0.14 + float(i) * 0.05)
		# Upper precast fascia & metallic parapet band
		_wall_quad(st, p0, p1, 7.65, y_par, PRECAST_LIGHT, F_STONE, 0.30 + float(i) * 0.04)
		# Curved recessed glazing gallery across the rounded Augusta nose (segments 1..5)
		if i >= 1 and i <= 5:
			# Solid spandrel beam at mid-height separating ground & 2nd-floor curved studio bays
			_wall_quad(st, p0, p1, 1.45, 4.35, GLASS_COOL, F_WIN, 0.20 + float(i) * 0.13)
			_wall_quad(st, p0 + n2 * 0.06, p1 + n2 * 0.06, 4.35, 4.78, PRECAST_MID, F_STONE, 0.25)
			_wall_quad(st, p0, p1, 4.78, 7.35, GLASS_COOL, F_WIN, 0.35 + float(i) * 0.11)
			# Crisp playful colored transom accent strip tucked below the curved cornice
			_wall_quad(st, p0 + n2 * 0.04, p1 + n2 * 0.04, 7.35, 7.65, accents[(i - 1) % 4], F_METAL, 0.0)
		else:
			_wall_quad(st, p0, p1, 1.45, 7.65, PRECAST_WARM, F_STONE, 0.22 + float(i) * 0.06)

		# Projecting brushed-silver curved roof cornice overhang (+0.42 m out along normal)
		var q0 := p0 + n2 * 0.42
		var q1 := p1 + n2 * 0.42
		_wall_quad(st, q0, q1, y_roof - 0.05, y_par + 0.05, METAL_SILVER, F_METAL, 0.0)
		# Cornice top & underside soffit strips
		_emit_quad(st, Vector3(p1.x, y_par + 0.05, p1.y), Vector3(p0.x, y_par + 0.05, p0.y),
			Vector3(q0.x, y_par + 0.05, q0.y), Vector3(q1.x, y_par + 0.05, q1.y), Vector3.UP, METAL_SILVER, F_METAL, 0.0)
		_emit_quad(st, Vector3(q1.x, y_roof - 0.05, q1.y), Vector3(q0.x, y_roof - 0.05, q0.y),
			Vector3(p0.x, y_roof - 0.05, p0.y), Vector3(p1.x, y_roof - 0.05, p1.y), Vector3.DOWN, SOFFIT_WARM, F_MATTE, 0.0)

		# Slender vertical precast colonnade fins at every chord vertex
		_vertical_fin(st, p0, n2, 0.22, 0.36, 1.35, y_par, PRECAST_LIGHT, F_STONE)


## Bell MainStage proscenium fly tower, mid-east backstage (with 3 rooftop monitors),
## and east mechanical well + SE cantilevered metal canopy.
static func _build_mainstage_core(st: SurfaceTool) -> void:
	# --- TIER A: Bell MainStage Fly Tower (tallest mass, x=17.54..40.0, z=11.97..29.5) ---
	var y_fly := 13.55
	var y_fly_par := 13.95
	_box(st, 17.54, 40.0, BASE_Y, 1.35, 11.97, 29.5, PRECAST_PLINTH, F_STONE, 0.16)
	_box(st, 17.54, 40.0, 1.35, y_fly, 11.97, 29.5, PRECAST_LIGHT, F_STONE, 0.28)
	# Parapet rim & bright cream membrane roof (brightest roof on 2026 aerial)
	_box(st, 17.54, 40.0, y_fly, y_fly_par, 11.97, 12.45, PRECAST_MID, F_STONE, 0.31)
	_box(st, 17.54, 40.0, y_fly, y_fly_par, 29.02, 29.50, PRECAST_MID, F_STONE, 0.33)
	_box(st, 39.52, 40.0, y_fly, y_fly_par, 11.97, 29.50, PRECAST_MID, F_STONE, 0.35)
	_box(st, 17.54, 18.02, y_fly, y_fly_par, 11.97, 29.50, PRECAST_MID, F_STONE, 0.37)
	_quad_py(st, 18.0, 39.55, 12.42, 29.05, y_fly + 0.03, ROOF_BRIGHT, F_MATTE, 0.0)
	# Silver coping trim around fly tower crown
	_box(st, 17.48, 40.06, y_fly_par - 0.08, y_fly_par + 0.04, 11.92, 12.48, METAL_SILVER, F_METAL, 0.0)
	_box(st, 39.48, 40.06, y_fly_par - 0.08, y_fly_par + 0.04, 11.92, 29.55, METAL_SILVER, F_METAL, 0.0)

	# Upper west fly-tower face rising prominently behind the pleated lobby (z = 11.97, facing Augusta St!)
	_box(st, 17.54, 40.0, 12.95, 13.30, 11.84, 12.02, METAL_SILVER, F_METAL, 0.0)
	_box(st, 17.54, 40.0, 8.95, 9.20, 11.86, 12.02, PRECAST_MID, F_STONE, 0.0)
	for i in 5:
		var px := lerpf(19.5, 38.0, float(i) / 4.0)
		_box(st, px - 0.32, px + 0.32, 7.6, y_fly_par, 11.78, 12.00, PRECAST_WARM, F_STONE, 0.42 + float(i) * 0.06)

	# NE parking-lot precast elevation (x = 40.0, z = 12..29.5): alternating sandblasted reveals + sconces
	for i in 4:
		var pz := 14.2 + float(i) * 4.4
		_box(st, 39.96, 40.22, BASE_Y, y_fly_par, pz - 0.32, pz + 0.32, PRECAST_MID, F_STONE, 0.50 + float(i) * 0.05)
		_box(st, 40.02, 40.24, 3.45, 3.85, pz - 0.14, pz + 0.14, LAMP_WARM, F_LAMP, 0.0)

	# --- TIER B: Mid-East Stage House / Scene Shop (x=17.54..40.0, z=29.5..41.8) ---
	var y_mid := 11.30
	var y_mid_par := 11.70
	_box(st, 17.54, 40.0, BASE_Y, 1.35, 29.5, 41.8, PRECAST_PLINTH, F_STONE, 0.20)
	_box(st, 17.54, 40.0, 1.35, y_mid, 29.5, 41.8, PRECAST_WARM, F_STONE, 0.32)
	_box(st, 39.55, 40.0, y_mid, y_mid_par, 29.5, 41.8, PRECAST_MID, F_STONE, 0.36)
	_box(st, 17.54, 40.0, y_mid, y_mid_par, 41.35, 41.8, PRECAST_MID, F_STONE, 0.38)
	_box(st, 39.50, 40.06, y_mid_par - 0.08, y_mid_par + 0.04, 29.5, 41.85, METAL_SILVER, F_METAL, 0.0)
	_quad_py(st, 17.54, 39.58, 29.50, 41.38, y_mid + 0.03, ROOF_MID, F_MATTE, 0.0)

	# Three signature square rooftop smoke-hatch / skylight monitors visible in 2026 aerial
	for mx: float in [22.0, 28.8, 35.5]:
		_box(st, mx - 1.35, mx + 1.35, y_mid, y_mid + 0.85, 34.2, 37.0, PRECAST_LIGHT, F_STONE, 0.22)
		_box(st, mx - 1.45, mx + 1.45, y_mid + 0.85, y_mid + 0.98, 34.1, 37.1, METAL_SILVER, F_METAL, 0.0)

	# NE parking wall clerestory ribbon & pilasters along Tier B
	_quad_px(st, 40.04, 7.6, 9.6, 30.8, 40.6, GLASS_COOL, F_WIN, 0.48)
	_box(st, 39.96, 40.14, 9.6, 9.82, 30.7, 40.7, ACCENT_TEAL, F_METAL, 0.0)
	for pz: float in [30.2, 35.6, 41.2]:
		_box(st, 39.96, 40.22, BASE_Y, y_mid_par, pz - 0.30, pz + 0.30, PRECAST_MID, F_STONE, 0.54)

	# --- TIER C: East Mechanical Well & SE Cantilevered Overhang (x=17.54..40.0, z=41.8..52.55) ---
	var y_mech := 9.55
	var y_mech_par := 10.55
	_box(st, 17.54, 40.0, BASE_Y, 1.35, 41.8, 52.55, PRECAST_PLINTH, F_STONE, 0.22)
	_box(st, 17.54, 40.0, 1.35, y_mech, 41.8, 52.55, PRECAST_LIGHT, F_STONE, 0.36)
	# High screened mechanical parapet enclosing rooftop HVAC units
	_box(st, 39.55, 40.0, y_mech, y_mech_par, 41.8, 52.55, PRECAST_MID, F_STONE, 0.40)
	_box(st, 17.54, 40.0, y_mech, y_mech_par, 52.10, 52.55, PRECAST_MID, F_STONE, 0.42)
	_box(st, 39.50, 40.06, y_mech_par - 0.08, y_mech_par + 0.04, 41.8, 52.60, METAL_SILVER, F_METAL, 0.0)
	_box(st, 17.54, 40.06, y_mech_par - 0.08, y_mech_par + 0.04, 52.05, 52.60, METAL_SILVER, F_METAL, 0.0)
	_quad_py(st, 17.54, 39.58, 41.80, 52.12, y_mech + 0.03, ROOF_CREAM, F_MATTE, 0.0)

	# 4 compact low-poly silver rooftop HVAC units inside the screened east roof well
	for hu: Array in [
		[20.2, 24.4, 43.4, 46.8, 1.15],
		[27.0, 31.4, 43.4, 46.8, 1.25],
		[33.6, 37.8, 43.8, 47.4, 1.15],
		[25.0, 33.0, 48.2, 50.8, 1.05],
	]:
		_box(st, hu[0], hu[1], y_mech, y_mech + hu[4], hu[2], hu[3], METAL_SILVER, F_METAL, 0.0)
		_box(st, hu[0] + 0.2, hu[1] - 0.2, y_mech + hu[4], y_mech + hu[4] + 0.14, hu[2] + 0.2, hu[3] - 0.2, STEEL_MID, F_METAL, 0.0)

	# Sleek SE cantilevered silver metal cornice canopy overlooking curved turnaround island (visible in 2026 aerial!)
	_box(st, 17.8, 40.4, 8.95, 9.48, 52.55, 54.45, METAL_SILVER, F_METAL, 0.0)
	_box(st, 17.8, 40.4, 8.85, 8.96, 52.55, 54.35, STEEL_DARK, F_METAL, 0.0)
	# Ground-level loading dock roll-up door & bumper on SE service wall
	_box(st, 25.5, 32.5, -1.6, 3.6, 52.50, 52.66, STEEL_MID, F_METAL, 0.0)
	_box(st, 25.2, 32.8, 3.6, 3.85, 52.55, 53.85, STEEL_DARK, F_METAL, 0.0)


## Sweeping pleated metal & glass "theatrical curtain" lobby facing Augusta Street
## (exact 45-degree accordion profile from OSM way/48464401 v[43]..v[20], plus 3 bold
## angled precast concrete entry monoliths with multi-colored acrylic cutouts).
static func _build_pleated_lobby(st: SurfaceTool) -> void:
	var y_roof := 7.60
	var y_par := 7.95

	# Exact pleated Augusta St facade polyline from south (v[43]) to north (v[20] -> v[19])
	# Notice x increases monotonically, alternating 45-deg WSW sun-blocking solid fins
	# and 45-deg NNW glazed curtain-wall bays facing downtown & Gather GVL!
	var pleats: Array[Vector2] = [
		Vector2(17.28, -5.29), # v[43] south prow
		Vector2(19.65, -2.76), # v[42] valley 1
		Vector2(20.36, -3.31), # v[41] tip 1
		Vector2(22.71, -1.59), # v[38] deep south-entry bay
		Vector2(23.95, -2.81), # v[37] tip 2
		Vector2(24.52, -2.46), # v[36] valley 3
		Vector2(25.51, -3.53), # v[35] tip 3
		Vector2(26.21, -3.14), # v[34] valley 4
		Vector2(27.37, -4.32), # v[33] tip 4
		Vector2(27.99, -3.88), # v[32] valley 5
		Vector2(29.06, -5.00), # v[31] tip 5
		Vector2(30.11, -4.24), # v[30] valley 6
		Vector2(31.39, -5.61), # v[29] bold central prow
		Vector2(33.91, -3.40), # v[27] valley 7
		Vector2(34.44, -4.07), # v[26] tip 7
		Vector2(35.77, -2.66), # v[25] north entry bay
		Vector2(37.64, -4.39), # v[24] tip 8
		Vector2(38.13, -3.98), # v[23] valley 9
		Vector2(39.49, -5.40), # v[22] tip 9
		Vector2(40.18, -4.65), # v[21] valley 10
		Vector2(41.25, -5.78), # v[20] north prow
		Vector2(44.95, -1.83), # v[19] join to North Rotunda
	]

	# Close south triangular prow wedge cleanly against the curved SW apse (v[0] -> v[43])
	var p_apse_join := Vector2(14.82, -3.56)
	_wall_quad(st, p_apse_join, pleats[0], BASE_Y, y_par, METAL_CURTAIN, F_METAL, 0.0)
	_tri(st, Vector3(p_apse_join.x, y_roof + 0.02, p_apse_join.y),
		Vector3(pleats[0].x, y_roof + 0.02, pleats[0].y),
		Vector3(17.54, y_roof + 0.02, -1.25), Vector3.UP, ROOF_LOBBY, Vector2(F_MATTE / 16.0, 0.0))

	var accents := [ACCENT_ORANGE, ACCENT_GREEN, ACCENT_BLUE, ACCENT_TEAL]
	for i in range(pleats.size() - 1):
		var p0: Vector2 = pleats[i]
		var p1: Vector2 = pleats[i + 1]
		var d := p1 - p0
		var n2 := Vector2(d.y, -d.x).normalized()
		var seg_len := d.length()

		# Watertight lobby roof cap connecting every pleat cleanly back to MainStage (z=11.97)
		# and tucking the northmost prow into the taller North Rotunda hub (40.0, 3.50)
		if i <= 18:
			var bx0 := minf(p0.x, 40.0)
			var bx1 := minf(p1.x, 40.0)
			_emit_quad(st, Vector3(p0.x, y_roof + 0.02, p0.y), Vector3(p1.x, y_roof + 0.02, p1.y),
				Vector3(bx1, y_roof + 0.02, 11.97), Vector3(bx0, y_roof + 0.02, 11.97),
				Vector3.UP, ROOF_LOBBY, F_MATTE, 0.0)
		else:
			_tri(st, Vector3(p0.x, y_roof + 0.02, p0.y), Vector3(p1.x, y_roof + 0.02, p1.y),
				Vector3(40.0, y_roof + 0.02, 3.50), Vector3.UP, ROOF_LOBBY, Vector2(F_MATTE / 16.0, 0.0))

		# Solid lower foundation kickplate beneath every pleat
		_wall_quad(st, p0, p1, BASE_Y, 0.25, PRECAST_PLINTH, F_STONE, 0.15 + float(i) * 0.03)

		# Tip -> Valley facets (dz > 0, normal faces NNW 346 deg): transparent glazed curtain wall!
		# Valley -> Tip facets (dz < 0, normal faces WSW 256 deg): solid sun-blocking metal/precast fins!
		var is_glazed := (d.y > 0.0) and (seg_len >= 0.72)
		if is_glazed:
			var acc: Color = accents[i % 4]
			# Lower vibrant lobby glass (warm F_SHOP glow)
			_wall_quad(st, p0, p1, 0.25, 3.65, LOBBY_GLOW, F_SHOP, 0.16 + fmod(float(i) * 0.17, 0.8))
			# Vibrant signature SCCT colored spandrel band
			_wall_quad(st, p0 + n2 * 0.03, p1 + n2 * 0.03, 3.65, 4.15, acc, F_METAL, 0.0)
			# Upper lobby clerestory curtain-wall glazing
			_wall_quad(st, p0, p1, 4.15, 6.85, GLASS_COOL, F_WIN, 0.25 + fmod(float(i) * 0.13, 0.7))
			# Curvilinear champagne-silver metal crown fascia along top of curtain wall
			_wall_quad(st, p0 + n2 * 0.06, p1 + n2 * 0.06, 6.85, y_par, METAL_CURTAIN, F_METAL, 0.0)
		else:
			# Solid angled sun-blocking theatrical curtain fin (precast lower + champagne metal upper)
			_wall_quad(st, p0, p1, 0.25, 3.65, PRECAST_LIGHT, F_STONE, 0.24 + float(i) * 0.04)
			_wall_quad(st, p0, p1, 3.65, y_par, METAL_CURTAIN, F_METAL, 0.0)
			# Subtle vertical dark shadow reveal at each pleated crease
			_vertical_fin(st, p0, n2, 0.08, 0.16, 0.25, y_par, METAL_RIB, F_METAL)

		# Crisp top metal parapet coping along the entire pleated roofline
		_wall_quad(st, p0 + n2 * 0.10, p1 + n2 * 0.10, y_par - 0.10, y_par + 0.05, METAL_SILVER, F_METAL, 0.0)

	# Sleek Augusta Street Marquee Fascia Beam spanning cleanly proud of the central prow
	_box(st, 24.4, 37.6, 6.95, 7.95, -6.02, -5.62, STEEL_DARK, F_METAL, 0.0)
	_box(st, 24.35, 37.65, 7.92, 8.04, -6.06, -5.58, METAL_SILVER, F_METAL, 0.0)
	_box(st, 24.35, 37.65, 6.88, 6.96, -6.06, -5.58, METAL_SILVER, F_METAL, 0.0)
	for lx: float in [26.2, 28.6, 31.0, 33.4, 35.8]:
		_box(st, lx - 0.14, lx + 0.14, 6.82, 6.89, -5.92, -5.70, LAMP_WARM, F_LAMP, 0.0)

	# Three signature angled precast concrete entry monoliths with multi-colored acrylic cutouts!
	# Positioned proudly along the Augusta Street civic plaza framing the pleated entryway
	_angled_monolith(st, Vector2(22.8, -6.45), 0.42, 1.35, 0.42, 5.10, ACCENT_ORANGE, ACCENT_TEAL, ACCENT_BLUE)
	_angled_monolith(st, Vector2(31.4, -6.65), -0.35, 1.48, 0.44, 5.75, ACCENT_GREEN, ACCENT_ORANGE, ACCENT_TEAL)
	_angled_monolith(st, Vector2(39.2, -6.55), 0.38, 1.35, 0.42, 5.25, ACCENT_BLUE, ACCENT_GREEN, ACCENT_ORANGE)


## Curved North Corner Rotunda / Entry Pavilion & Concave NE Drop-Off Portico
## (exact footprint from OSM way/48464401 v[11]..v[19], rising proud above the pleated lobby).
static func _build_north_rotunda(st: SurfaceTool) -> void:
	var y_roof := 9.25
	var y_par := 9.65

	# Exact CW rotunda boundary ring (verified strictly star-shaped from hub (47.5, 2.2))
	var ring: Array[Vector2] = [
		Vector2(43.20, -2.10), # inner join behind lobby
		Vector2(44.95, -1.83), # v[19] NW arc start
		Vector2(46.71, -2.79), # v[18]
		Vector2(48.93, -3.56), # v[17]
		Vector2(51.11, -3.84), # v[16] Augusta-corner crest
		Vector2(53.20, -3.35), # arc mid
		Vector2(55.00, -2.46), # v[15] NW corner tip
		Vector2(54.85,  1.60), # north driveway face mid
		Vector2(54.48,  5.70), # v[14] NE corner tip
		Vector2(48.48,  5.86), # v[13] concave NE drop-off arc
		Vector2(43.43,  8.13), # v[12] concave NE drop-off arc
		Vector2(40.03, 11.97), # v[11] join to MainStage NE wall
		Vector2(40.00,  3.50), # inner closure inside lobby
	]

	# Cream membrane roof cap + small pale rooftop mechanical unit (visible on 2026 aerial)
	_poly_cap_up(st, Vector2(47.5, 2.2), ring, y_roof + 0.03, ROOF_CREAM, F_MATTE)
	_box(st, 47.6, 51.3, y_roof, y_roof + 1.25, -0.5, 2.7, PRECAST_WARM, F_STONE, 0.25)
	_box(st, 47.5, 51.4, y_roof + 1.25, y_roof + 1.38, -0.6, 2.8, METAL_SILVER, F_METAL, 0.0)

	var accents := [ACCENT_TEAL, ACCENT_ORANGE, ACCENT_BLUE, ACCENT_GREEN]
	for i in range(1, 11): # exposed exterior segments: NW arc (1..5), N prow (6..7), concave NE (8..10)
		var p0: Vector2 = ring[i]
		var p1: Vector2 = ring[i + 1]
		var d := p1 - p0
		var n2 := Vector2(d.y, -d.x).normalized()

		# Deep foundation base plinth
		_wall_quad(st, p0, p1, BASE_Y, 0.22, PRECAST_PLINTH, F_STONE, 0.16 + float(i) * 0.04)

		# Ground-level panoramic transparent lobby glass wrapping the rotunda & NE drop-off
		_wall_quad(st, p0, p1, 0.22, 4.30, LOBBY_GLOW, F_SHOP, 0.14 + fmod(float(i) * 0.19, 0.8))
		# Dark architectural belt course separating glass colonnade from metallic drum crown
		_wall_quad(st, p0 + n2 * 0.05, p1 + n2 * 0.05, 4.30, 4.72, STEEL_DARK, F_METAL, 0.0)
		# Playful subtle colored accent stripe at top of entry glass (only on outer arcs)
		if i <= 5 or i >= 8:
			_wall_quad(st, p0 + n2 * 0.06, p1 + n2 * 0.06, 4.18, 4.34, accents[i % 4], F_METAL, 0.0)

		# Upper sweeping curvilinear metallic "theatrical curtain" drum (y = 4.72..9.65)
		_wall_quad(st, p0, p1, 4.72, y_par - 0.15, METAL_CURTAIN, F_METAL, 0.0)
		# Crisp silver parapet crown & vertical metallic seam rib at each chord joint
		_wall_quad(st, p0 + n2 * 0.10, p1 + n2 * 0.10, y_par - 0.15, y_par + 0.05, METAL_SILVER, F_METAL, 0.0)
		_vertical_fin(st, p0, n2, 0.14, 0.22, 0.0, y_par, STEEL_DARK, F_METAL)

	# Close inner step wall between pleated lobby roof (7.60) and taller rotunda (9.65)
	_wall_quad(st, ring[12], ring[0], 7.4, y_par, METAL_CURTAIN, F_METAL, 0.0)
	_wall_quad(st, ring[0], ring[1], 7.4, y_par, METAL_CURTAIN, F_METAL, 0.0)
	_wall_quad(st, ring[11], ring[12], 7.4, y_par, METAL_CURTAIN, F_METAL, 0.0)

	# Sleek tangent architectural sign fascia panel on the Augusta-facing rotunda drum
	_box(st, 46.8, 53.4, 5.65, 8.15, -4.08, -3.72, STEEL_DARK, F_METAL, 0.0)
	_box(st, 46.75, 53.45, 8.12, 8.24, -4.12, -3.70, METAL_SILVER, F_METAL, 0.0)
	_box(st, 46.75, 53.45, 5.56, 5.66, -4.12, -3.70, ACCENT_TEAL, F_METAL, 0.0)

	# Continuous Curved NE Drop-Off Entry Canopy hugging the concave parking portico (v[14]..v[11])
	var ne_pts: Array[Vector2] = [ring[8], ring[9], ring[10], ring[11]]
	var ne_out: Array[Vector2] = []
	for k in ne_pts.size():
		var n_acc := Vector2.ZERO
		if k > 0:
			var d_prev := ne_pts[k] - ne_pts[k - 1]
			n_acc += Vector2(d_prev.y, -d_prev.x).normalized()
		if k < ne_pts.size() - 1:
			var d_next := ne_pts[k + 1] - ne_pts[k]
			n_acc += Vector2(d_next.y, -d_next.x).normalized()
		ne_out.append(ne_pts[k] + n_acc.normalized() * 2.35)
	for k in range(ne_pts.size() - 1):
		var p0: Vector2 = ne_pts[k]
		var p1: Vector2 = ne_pts[k + 1]
		var q0: Vector2 = ne_out[k]
		var q1: Vector2 = ne_out[k + 1]
		# Canopy roof deck, warm timber soffit & charcoal fascia edge
		_emit_quad(st, Vector3(p1.x, 4.38, p1.y), Vector3(p0.x, 4.38, p0.y),
			Vector3(q0.x, 4.38, q0.y), Vector3(q1.x, 4.38, q1.y), Vector3.UP, METAL_SILVER, F_METAL, 0.0)
		_emit_quad(st, Vector3(q1.x, 4.02, q1.y), Vector3(q0.x, 4.02, q0.y),
			Vector3(p0.x, 4.02, p0.y), Vector3(p1.x, 4.02, p1.y), Vector3.DOWN, SOFFIT_WARM, F_MATTE, 0.0)
		_wall_quad(st, q0, q1, 4.02, 4.42, STEEL_DARK, F_METAL, 0.0)
		# Warm glowing recessed soffit downlight under each canopy bay
		var mid := (p0 + p1 + q0 + q1) * 0.25
		_box(st, mid.x - 0.16, mid.x + 0.16, 3.96, 4.03, mid.y - 0.16, mid.y + 0.16, LAMP_WARM, F_LAMP, 0.0)


## Builds one signature Craig Gaulden Davis angled precast concrete monolith with
## colorful multi-color acrylic cutout panels catching the sunlight.
static func _angled_monolith(st: SurfaceTool, center: Vector2, yaw: float, width: float, thick: float,
		height: float, c0: Color, c1: Color, c2: Color) -> void:
	var tx := Vector2(cos(yaw), sin(yaw))
	var nz := Vector2(-sin(yaw), cos(yaw))
	var hw := width * 0.5
	var ht := thick * 0.5
	var f0 := center - tx * hw - nz * ht
	var f1 := center + tx * hw - nz * ht
	var b1 := center + tx * hw + nz * ht
	var b0 := center - tx * hw + nz * ht
	# Solid sandblasted precast concrete monolith block
	_wall_quad(st, f0, f1, -0.1, height, PRECAST_LIGHT, F_STONE, 0.22)
	_wall_quad(st, f1, b1, -0.1, height, PRECAST_MID, F_STONE, 0.26)
	_wall_quad(st, b1, b0, -0.1, height, PRECAST_LIGHT, F_STONE, 0.28)
	_wall_quad(st, b0, f0, -0.1, height, PRECAST_MID, F_STONE, 0.30)
	_emit_quad(st, Vector3(f0.x, height, f0.y), Vector3(f1.x, height, f1.y),
		Vector3(b1.x, height, b1.y), Vector3(b0.x, height, b0.y), Vector3.UP, METAL_SILVER, F_METAL, 0.0)
	# Three vibrant acrylic-filled rectangular cutout inlays on both faces
	var cols := [c0, c1, c2]
	var ys := [1.15, 2.45, 3.75]
	for k in 3:
		var y0: float = ys[k]
		var y1: float = minf(y0 + 0.72, height - 0.35)
		var off := (-0.18 if k == 1 else 0.14) * width
		var w0 := center + tx * (off - width * 0.26)
		var w1 := center + tx * (off + width * 0.26)
		# Front (-nz) & back (+nz) glossy colorful acrylic inlays
		_wall_quad(st, w0 - nz * (ht + 0.02), w1 - nz * (ht + 0.02), y0, y1, cols[k], F_METAL, 0.0)
		_wall_quad(st, w1 + nz * (ht + 0.02), w0 + nz * (ht + 0.02), y0, y1, cols[k], F_METAL, 0.0)


static func _build_signs(root: Node3D) -> void:
	var heading: Font = FONTS.heading()
	var caps: Font = FONTS.caps()
	var body: Font = FONTS.bold()

	# 1. Primary North Rotunda Augusta-Facing Architectural Sign (visible from Gather GVL & Augusta St)
	_label(root, "SOUTH CAROLINA\nCHILDREN'S THEATRE", Vector3(50.10, 6.92, -4.12), PI, 5.8,
		Color("fffaf0"), heading, SIGN_FAR, 6, Color("14181d"), -8.0)

	# 2. Central Pleated Lobby Marquee Fascia Sign facing Augusta Street
	_label(root, "SOUTH CAROLINA CHILDREN'S THEATRE", Vector3(31.0, 7.45, -6.06), PI, 12.1,
		Color("fff8ec"), caps, SIGN_FAR, 5, Color("14181d"))

	# 3. Augusta Street Civic Monument Sign (front & reverse)
	_label(root, "SOUTH CAROLINA\nCHILDREN'S THEATRE", Vector3(48.0, 1.56, -8.94), PI, 4.0,
		Color("1f262e"), heading, SIGN_NEAR, 2, Color("f0ece2"), -8.0)
	_label(root, "153 AUGUSTA ST", Vector3(48.0, 0.70, -8.94), PI, 3.0,
		Color("1f5d8f"), body, SIGN_NEAR, 2, Color("f0ece2"))
	_label(root, "153 AUGUSTA ST", Vector3(48.0, 1.32, -8.31), 0.0, 3.0,
		Color("1f262e"), body, SIGN_NEAR, 2, Color("f0ece2"))

	# 4. Concave NE Drop-Off Canopy Main Entrance Sign (aligned cleanly to middle canopy chord q1->q2, 4.58 m wide)
	var q1 := Vector2(49.003, 8.151)
	var q2 := Vector2(44.823, 10.023)
	var dq := q2 - q1
	var nq := Vector2(dq.y, -dq.x).normalized()
	var mid := (q1 + q2) * 0.5 + nq * 0.05
	var rot_ne := atan2(nq.x, nq.y)
	_label(root, "SOUTH CAROLINA CHILDREN'S THEATRE", Vector3(mid.x, 4.22, mid.y), rot_ne, 4.25,
		Color("fff8ec"), caps, SIGN_NEAR, 4, Color("14181d"))


# Procedural Low-Poly Geometry Primitives

## Vertical quad from p0 -> p1 (CW in local XZ -> outward normal = (dz, 0, -dx)).
static func _wall_quad(st: SurfaceTool, p0: Vector2, p1: Vector2, y0: float, y1: float, col: Color, fin: float, seed: float) -> void:
	var d := p1 - p0
	if d.length_squared() < 0.0001:
		return
	var n := Vector3(d.y, 0.0, -d.x).normalized()
	_emit_quad(st, Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y),
		Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), n, col, fin, seed)


## Slender vertical architectural fin / pilaster projecting outward from base point along normal n2.
static func _vertical_fin(st: SurfaceTool, base: Vector2, n2: Vector2, width: float, depth: float,
		y0: float, y1: float, col: Color, fin: float) -> void:
	var t := Vector2(-n2.y, n2.x) * (width * 0.5)
	var a := base - t
	var b := base + t
	var c := b + n2 * depth
	var d := a + n2 * depth
	_wall_quad(st, d, c, y0, y1, col, fin, 0.0)
	_wall_quad(st, c, b, y0, y1, col, fin, 0.0)
	_wall_quad(st, a, d, y0, y1, col, fin, 0.0)


## Flat upward-facing roof polygon fan from an interior star center over a CW local XZ ring.
static func _poly_cap_up(st: SurfaceTool, hub: Vector2, ring: Array[Vector2], y: float, col: Color, fin: float) -> void:
	var uv2 := Vector2(fin / 16.0, 0.0)
	var c := Vector3(hub.x, y, hub.y)
	for i in ring.size():
		var p0: Vector2 = ring[i]
		var p1: Vector2 = ring[(i + 1) % ring.size()]
		_tri(st, c, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3.UP, col, uv2)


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


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512"), line_spacing := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 96
	l.line_spacing = line_spacing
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
