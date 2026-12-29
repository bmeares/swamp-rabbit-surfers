extends RefCounted
## Cached procedural 3D meshes for authentic Greenville Greenlink bus stops,
## modeled from the November 2025 Greenlink Bus Stop Design Guide and public
## City of Greenville stop photos (original geometry only; no third-party logos).
##
## Coordinate convention matches content.gd BusStop_* nodes:
##   +Y up, -Z toward the road, +Z away from the road (toward sidewalk/verge), +X along curb.

const IRONWORK_SHADER = preload("res://world/market/ironwork.gdshader")

# Palette grounded in real Greenlink street infrastructure (2025 Design Guide)
const GALV := Color("b4bec4")        # galvanized steel Telespar post & base
const GALV_DARK := Color("79848b")   # flanged steel base & brackets
const HOLE := Color("2d343b")        # perforated post knockouts & hardware
const ALUMINUM := Color("c1cacf")    # Brasco silver anodized aluminum shelter/SolStop
const ALUM_MESH := Color("97a2aa")   # perforated silver aluminum back screen & seat
const ALUM_SHADE := Color("88939b")  # underside/inner channel shading
const LINK_GREEN := Color("4fa32d")  # signature Greenlink bright green border
const SLATE_NAVY := Color("242346")  # dark slate-indigo header / ROUTES SERVED band
const SIGN_WHITE := Color("f2f4ef")  # high-contrast off-white sign face
const SIGN_INFO := Color("e6e9e3")   # supplemental schedule plaque panel
const GLASS_TINT := Color("bed4dc")  # bus pictogram windshield accent
const BLACK_STEEL := Color("1d2227") # classic 6' bench & 30-gal / 10-gal trash cans
const BLACK_LINER := Color("2c3238") # trash can inner drum
const CONCRETE := Color("c7cac4")    # ADA concrete landing/shelter pad
const CONCRETE_EDGE := Color("a5a9a2") # concrete apron skirt
const SOLAR_CELL := Color("1c2938")  # photovoltaic solar panel face
const LED_WARM := Color("fff2d4")    # solar downlight emitter (UV.x = 1.0)
const HERITAGE_GREEN := Color("174c3e") # downtown Main St heritage post
const HERITAGE_GOLD := Color("d6a444")  # downtown Main St accent collar

static var _cache: Dictionary = {}

static func kit() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var mat := ShaderMaterial.new()
	mat.shader = IRONWORK_SHADER
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.albedo_color = Color(0.84, 0.90, 0.93, 0.48)
	glass_mat.roughness = 0.24
	glass_mat.metallic = 0.08
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

	_cache = {
		"mat": mat,
		"glass_mat": glass_mat,
		"post": _build_greenlink_post(mat),
		"trolley_post": _build_trolley_post(mat),
		"shelter_opaque": _build_shelter_opaque(mat),
		"shelter_glass": _build_shelter_glass(glass_mat),
		"bench": _build_classic_bench(mat),
		"solstop": _build_solstop(mat),
		"bin_30": _build_bin_30gal(mat),
		"bin_10": _build_bin_10gal(mat),
		"pad": _build_basic_pad(mat),
		"route_bar_cache": {},
	}
	return _cache

static func route_bar_mesh(colors: Array) -> ArrayMesh:
	var k := kit()
	var key := ",".join(colors)
	var bar_cache: Dictionary = k.route_bar_cache
	if bar_cache.has(key):
		return bar_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(colors.size(), 1)
	var total_w := 0.40
	var seg_w := total_w / float(n)
	for side: float in [-1.0, 1.0]:
		var z := side * 0.020
		var nrm := Vector3(0.0, 0.0, side)
		for i in n:
			var col := Color(colors[i])
			var x0 := -total_w * 0.5 + float(i) * seg_w
			var x1 := x0 + seg_w
			if side < 0.0:
				_quad(st, Vector3(x1, 2.345, z), Vector3(x0, 2.345, z),
					Vector3(x0, 2.378, z), Vector3(x1, 2.378, z), nrm, col, 0.85)
			else:
				_quad(st, Vector3(x0, 2.345, z), Vector3(x1, 2.345, z),
					Vector3(x1, 2.378, z), Vector3(x0, 2.378, z), nrm, col, 0.85)
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, k.mat)
	bar_cache[key] = mesh
	return mesh

# --- Primitive mesh builders (UV.x = night glow, UV.y = surface polish) ---

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		nrm: Vector3, col: Color, polish := 0.35, glow := 0.0) -> void:
	var uv := Vector2(glow, polish)
	st.set_color(col)
	st.set_normal(nrm)
	st.set_uv(uv)
	st.add_vertex(a)
	st.set_uv(uv)
	st.add_vertex(b)
	st.set_uv(uv)
	st.add_vertex(c)
	st.set_uv(uv)
	st.add_vertex(a)
	st.set_uv(uv)
	st.add_vertex(c)
	st.set_uv(uv)
	st.add_vertex(d)

static func _box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color,
		polish := 0.35, glow := 0.0, rot := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3:
		return center + rot * Vector3(x * h.x, y * h.y, z * h.z)
	var nx := rot * Vector3.RIGHT
	var ny := rot * Vector3.UP
	var nz := rot * Vector3.BACK
	# +Z, -Z, +X, -X, +Y, -Y
	_quad(st, p.call(-1,-1, 1), p.call( 1,-1, 1), p.call( 1, 1, 1), p.call(-1, 1, 1),  nz, col, polish, glow)
	_quad(st, p.call( 1,-1,-1), p.call(-1,-1,-1), p.call(-1, 1,-1), p.call( 1, 1,-1), -nz, col, polish, glow)
	_quad(st, p.call( 1,-1, 1), p.call( 1,-1,-1), p.call( 1, 1,-1), p.call( 1, 1, 1),  nx, col, polish, glow)
	_quad(st, p.call(-1,-1,-1), p.call(-1,-1, 1), p.call(-1, 1, 1), p.call(-1, 1,-1), -nx, col, polish, glow)
	_quad(st, p.call(-1, 1, 1), p.call( 1, 1, 1), p.call( 1, 1,-1), p.call(-1, 1,-1),  ny, col, polish, glow)
	_quad(st, p.call(-1,-1,-1), p.call( 1,-1,-1), p.call( 1,-1, 1), p.call(-1,-1, 1), -ny, col, polish, glow)

static func _cyl(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float,
		col: Color, segs := 10, polish := 0.5, caps := true) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.0001:
		return
	var u := axis / length
	var ref := Vector3.RIGHT if absf(u.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var t1 := u.cross(ref).normalized()
	var t2 := u.cross(t1).normalized()
	for i in segs:
		var ang0 := TAU * float(i) / float(segs)
		var ang1 := TAU * float(i + 1) / float(segs)
		var d0 := t1 * cos(ang0) + t2 * sin(ang0)
		var d1 := t1 * cos(ang1) + t2 * sin(ang1)
		var nrm := (d0 + d1).normalized()
		var p0 := a + d0 * ra
		var p1 := a + d1 * ra
		var q0 := b + d0 * rb
		var q1 := b + d1 * rb
		_quad(st, p0, p1, q1, q0, nrm, col, polish)
		if caps and ra > 0.001:
			st.set_color(col); st.set_normal(-u); st.set_uv(Vector2(0.0, polish))
			st.add_vertex(a); st.add_vertex(p1); st.add_vertex(p0)
		if caps and rb > 0.001:
			st.set_color(col); st.set_normal(u); st.set_uv(Vector2(0.0, polish))
			st.add_vertex(b); st.add_vertex(q0); st.add_vertex(q1)

static func _sweep_beam(st: SurfaceTool, x_center: float, pts: Array[Vector2],
		half_w: float, half_t: float, col: Color, polish := 0.78) -> void:
	# Sweeps a continuous rectangular section along a (z, y) polyline at x_center
	# with zero overlapping box seams.
	var n := pts.size()
	if n < 2:
		return
	var rings: Array = []
	for i in n:
		var tang: Vector2
		if i == 0:
			tang = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			tang = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			tang = ((pts[i + 1] - pts[i]).normalized() + (pts[i] - pts[i - 1]).normalized()).normalized()
		var n2 := Vector2(-tang.y, tang.x) # perpendicular in (z, y)
		var p := pts[i]
		var out_p := p + n2 * half_t
		var in_p := p - n2 * half_t
		rings.append([
			Vector3(x_center - half_w, out_p.y, out_p.x),
			Vector3(x_center + half_w, out_p.y, out_p.x),
			Vector3(x_center + half_w, in_p.y,  in_p.x),
			Vector3(x_center - half_w, in_p.y,  in_p.x),
		])
	for i in n - 1:
		var r0: Array = rings[i]
		var r1: Array = rings[i + 1]
		for f in 4:
			var f1 := (f + 1) % 4
			var a: Vector3 = r0[f]
			var b: Vector3 = r0[f1]
			var c: Vector3 = r1[f1]
			var d: Vector3 = r1[f]
			var nrm := (b - a).cross(d - a).normalized()
			_quad(st, a, b, c, d, nrm, col, polish)
	# End caps
	var s0: Array = rings[0]
	var n_start: Vector3 = ((s0[3] as Vector3) - (s0[0] as Vector3)).cross((s0[1] as Vector3) - (s0[0] as Vector3)).normalized()
	_quad(st, s0[0], s0[3], s0[2], s0[1], n_start, col, polish)
	var se: Array = rings[n - 1]
	var n_end: Vector3 = ((se[1] as Vector3) - (se[0] as Vector3)).cross((se[3] as Vector3) - (se[0] as Vector3)).normalized()
	_quad(st, se[0], se[1], se[2], se[3], n_end, col, polish)

static func _finish(st: SurfaceTool, mat: Material) -> ArrayMesh:
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh

# --- 1. Authentic Greenlink Galvanized Square Post + Rectangular Sign + ADA Plaque ---

static func _build_greenlink_post(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Concrete curb anchor & bolted steel base plate (extends -0.25m for curb slope)
	_box(st, Vector3(0.0, -0.11, 0.0), Vector3(0.18, 0.24, 0.18), CONCRETE_EDGE, 0.12)
	_box(st, Vector3(0.0, 0.015, 0.0), Vector3(0.15, 0.024, 0.15), GALV_DARK, 0.55)
	for sx: float in [-0.048, 0.048]:
		for sz: float in [-0.048, 0.048]:
			_box(st, Vector3(sx, 0.032, sz), Vector3(0.016, 0.014, 0.016), HOLE, 0.6)

	# Perforated galvanized square Telespar sign post — segmented cleanly below plaque
	# and between plaque and primary sign so it never pokes through either sign face.
	_box(st, Vector3(0.0, 0.695, 0.0), Vector3(0.052, 1.37, 0.052), GALV, 0.72)
	_box(st, Vector3(0.0, 1.99, 0.0), Vector3(0.052, 0.26, 0.052), GALV, 0.72)
	# Sign mounting collars where post meets plaque and primary sign
	for cy: float in [1.38, 1.86, 2.12]:
		_box(st, Vector3(0.0, cy, 0.0), Vector3(0.068, 0.024, 0.060), GALV_DARK, 0.68)
	# Subtle square perforation holes down front & back faces of the lower Telespar tube
	for i in 12:
		var hy := 0.18 + float(i) * 0.10
		for s: float in [-1.0, 1.0]:
			var z := s * 0.027
			var nrm := Vector3(0.0, 0.0, s)
			if s > 0.0:
				_quad(st, Vector3(-0.008, hy - 0.008, z), Vector3(0.008, hy - 0.008, z),
					Vector3(0.008, hy + 0.008, z), Vector3(-0.008, hy + 0.008, z), nrm, HOLE, 0.2)
			else:
				_quad(st, Vector3(0.008, hy - 0.008, z), Vector3(-0.008, hy - 0.008, z),
					Vector3(-0.008, hy + 0.008, z), Vector3(0.008, hy + 0.008, z), nrm, HOLE, 0.2)

	# Primary rectangular bus stop sign (0.48m W x 0.66m H, bottom at 2.12m = 7 ft ADA clearance)
	_box(st, Vector3(0.0, 2.45, 0.0), Vector3(0.48, 0.66, 0.028), GALV_DARK, 0.65)
	for side: float in [-1.0, 1.0]:
		var z0 := side * 0.015
		var z1 := side * 0.0175
		var z2 := side * 0.0195
		var nrm := Vector3(0.0, 0.0, side)
		var qf := func(x0: float, y0: float, x1: float, y1: float, z: float, col: Color, pol := 0.85) -> void:
			if side > 0.0:
				_quad(st, Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), nrm, col, pol)
			else:
				_quad(st, Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3(x0, y1, z), Vector3(x1, y1, z), nrm, col, pol)
		# Crisp white sign plate field
		qf.call(-0.23, 2.13, 0.23, 2.77, z0, SIGN_WHITE, 0.82)
		# Signature Greenlink bright green border framing top and upper sides (non-overlapping)
		qf.call(-0.23, 2.735, 0.23, 2.77, z1, LINK_GREEN, 0.85)
		qf.call(-0.23, 2.445, -0.198, 2.735, z1, LINK_GREEN, 0.85)
		qf.call(0.198, 2.445, 0.23, 2.735, z1, LINK_GREEN, 0.85)
		# Dark slate-indigo ROUTES SERVED divider bar across middle
		qf.call(-0.23, 2.382, 0.23, 2.445, z1, SLATE_NAVY, 0.82)
		# Thin Greenlink green bottom trim bar
		qf.call(-0.23, 2.13, 0.23, 2.154, z1, LINK_GREEN, 0.85)
		# Clean original geometric transit bus pictogram in upper white field (y: 2.48..2.70)
		qf.call(-0.105, 2.505, 0.105, 2.695, z1, SLATE_NAVY, 0.85)
		# Bus roof destination bar
		qf.call(-0.068, 2.665, 0.068, 2.683, z2, LINK_GREEN, 0.85)
		# Split panoramic windshield
		qf.call(-0.084, 2.575, -0.006, 2.652, z2, GLASS_TINT, 0.90)
		qf.call(0.006, 2.575, 0.084, 2.652, z2, GLASS_TINT, 0.90)
		# Twin headlights & wheels
		qf.call(-0.082, 2.522, -0.048, 2.550, z2, SIGN_WHITE, 0.85)
		qf.call(0.048, 2.522, 0.082, 2.550, z2, SIGN_WHITE, 0.85)
		qf.call(-0.088, 2.478, -0.042, 2.505, z1, SLATE_NAVY, 0.80)
		qf.call(0.042, 2.478, 0.088, 2.505, z1, SLATE_NAVY, 0.80)
		# Side mirrors
		qf.call(-0.125, 2.595, -0.108, 2.642, z1, SLATE_NAVY, 0.80)
		qf.call(0.108, 2.595, 0.125, 2.642, z1, SLATE_NAVY, 0.80)

	# Supplemental ADA Stop-ID & Schedule Plaque (bottom at 1.38m = 54" ADA height)
	_box(st, Vector3(0.0, 1.62, 0.0), Vector3(0.36, 0.48, 0.024), GALV_DARK, 0.60)
	for side: float in [-1.0, 1.0]:
		var z0 := side * 0.013
		var z1 := side * 0.0155
		var nrm := Vector3(0.0, 0.0, side)
		var qf := func(x0: float, y0: float, x1: float, y1: float, z: float, col: Color, pol := 0.80) -> void:
			if side > 0.0:
				_quad(st, Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), nrm, col, pol)
			else:
				_quad(st, Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3(x0, y1, z), Vector3(x1, y1, z), nrm, col, pol)
		# Pale gray-white lower info face
		qf.call(-0.172, 1.39, 0.172, 1.85, z0, SIGN_INFO, 0.72)
		# Dark slate-indigo STOP ID header band + green top trim (non-overlapping)
		qf.call(-0.172, 1.72, 0.172, 1.832, z1, SLATE_NAVY, 0.82)
		qf.call(-0.172, 1.832, 0.172, 1.85, z1, LINK_GREEN, 0.85)
		# Dark slate footer strip & subtle timetable rule bars
		qf.call(-0.172, 1.39, 0.172, 1.465, z1, SLATE_NAVY, 0.80)
		qf.call(-0.135, 1.535, 0.135, 1.545, z1, GALV_DARK, 0.50)
		qf.call(-0.135, 1.500, 0.095, 1.510, z1, GALV_DARK, 0.50)

	# Weatherproof paper schedule holder box mounted cleanly on side of lower post
	_box(st, Vector3(0.068, 1.18, 0.0), Vector3(0.075, 0.22, 0.036), BLACK_STEEL, 0.55)
	_box(st, Vector3(0.068, 1.298, 0.0), Vector3(0.084, 0.016, 0.044), GALV_DARK, 0.65)

	return _finish(st, mat)

# --- 1b. Downtown Main Street Heritage Trolley Post (Route 910) ---

static func _build_trolley_post(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Fluted-feel dark-green heritage base & post (matches Main St lamp posts)
	_cyl(st, Vector3(0.0, -0.20, 0.0), Vector3(0.0, 0.08, 0.0), 0.105, 0.095, HERITAGE_GREEN, 10, 0.6)
	_cyl(st, Vector3(0.0, 0.08, 0.0), Vector3(0.0, 0.36, 0.0), 0.088, 0.048, HERITAGE_GREEN, 10, 0.6)
	_cyl(st, Vector3(0.0, 0.36, 0.0), Vector3(0.0, 2.12, 0.0), 0.042, 0.040, HERITAGE_GREEN, 10, 0.6)
	for cy: float in [0.36, 1.32, 2.08]:
		_cyl(st, Vector3(0.0, cy, 0.0), Vector3(0.0, cy + 0.03, 0.0), 0.052, 0.052, HERITAGE_GOLD, 10, 0.85)
	# Refined vertical rectangular heritage trolley sign (0.46m x 0.62m)
	_box(st, Vector3(0.0, 2.43, 0.0), Vector3(0.46, 0.62, 0.030), HERITAGE_GREEN, 0.72)
	_cyl(st, Vector3(0.0, 2.74, 0.0), Vector3(0.0, 2.82, 0.0), 0.042, 0.012, HERITAGE_GOLD, 10, 0.85)
	for side: float in [-1.0, 1.0]:
		var z0 := side * 0.017
		var z1 := side * 0.0195
		var nrm := Vector3(0.0, 0.0, side)
		var qf := func(x0: float, y0: float, x1: float, y1: float, z: float, col: Color) -> void:
			if side > 0.0:
				_quad(st, Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), nrm, col, 0.85)
			else:
				_quad(st, Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3(x0, y1, z), Vector3(x1, y1, z), nrm, col, 0.85)
		qf.call(-0.20, 2.15, 0.20, 2.71, z0, SIGN_WHITE)
		qf.call(-0.20, 2.40, 0.20, 2.71, z1, HERITAGE_GREEN)
		qf.call(-0.20, 2.37, 0.20, 2.405, z1, HERITAGE_GOLD)
		# Classic heritage trolley roof/window silhouette
		qf.call(-0.095, 2.47, 0.095, 2.635, z1 + side * 0.001, SIGN_WHITE)
		qf.call(-0.070, 2.635, 0.070, 2.662, z1 + side * 0.001, HERITAGE_GOLD)
		qf.call(-0.075, 2.535, -0.010, 2.605, z1 + side * 0.002, HERITAGE_GREEN)
		qf.call(0.010, 2.535, 0.075, 2.605, z1 + side * 0.002, HERITAGE_GREEN)
	return _finish(st, mat)

# --- 2. Greenlink Modern Shelter (Silver Brasco Interlude Arch style) ---
# Open toward -Z (road), curved silver rear C-ribs at +Z, perforated back bays,
# integrated silver bench on right bay + open ADA wheelchair bay on left,
# frosted side wind-screen on -X end, solar roof box + glowing night downlight.

static func _rib_curve(t: float) -> Vector2:
	# Returns (z, y) along the swept rear C-rib from foot (t=0) to roof crown joint (t=1)
	var y := lerpf(0.04, 2.36, t)
	var z := 0.44 + 0.24 * sin(t * PI) - 0.04 * t
	return Vector2(z, y)

static func _roof_curve(t: float) -> Vector2:
	# Returns (z, y) along the arched cantilevered roof from rear (t=0) to front nose (t=1)
	var z := lerpf(0.54, -0.82, t)
	var y := lerpf(2.38, 2.29, t) + 0.16 * sin(t * PI)
	return Vector2(z, y)

static func _build_shelter_opaque(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Concrete shelter pad with -0.46m apron skirt so sloped verges never float
	_box(st, Vector3(0.10, -0.215, -0.02), Vector3(3.65, 0.49, 1.88), CONCRETE_EDGE, 0.10)
	_quad(st,
		Vector3(-1.725, 0.032,  0.92), Vector3( 1.925, 0.032,  0.92),
		Vector3( 1.925, 0.032, -0.96), Vector3(-1.725, 0.032, -0.96),
		Vector3.UP, CONCRETE, 0.12)

	# 3 swept silver-aluminum C-ribs & cantilevered arched roof rafters (continuous smooth sweeps)
	var rib_pts: Array[Vector2] = []
	for i in 9:
		rib_pts.append(_rib_curve(float(i) / 8.0))
	var roof_pts: Array[Vector2] = []
	for i in 9:
		roof_pts.append(_roof_curve(float(i) / 8.0))
	var rib_xs := [-1.34, 0.0, 1.34]
	for rx: float in rib_xs:
		# Bolted aluminum shoe base
		_box(st, Vector3(rx, 0.075, 0.44), Vector3(0.24, 0.09, 0.28), ALUM_SHADE, 0.65)
		_sweep_beam(st, rx, rib_pts, 0.048, 0.078, ALUMINUM, 0.78)
		_sweep_beam(st, rx, roof_pts, 0.045, 0.056, ALUMINUM, 0.80)
		# Rounded front nose cap
		var nose := _roof_curve(1.0)
		_cyl(st, Vector3(rx - 0.052, nose.y, nose.x), Vector3(rx + 0.052, nose.y, nose.x), 0.060, 0.060, ALUMINUM, 10, 0.82)
		# Top diagonal tension strut linking rib crown to roof rafter
		var top_rib := _rib_curve(0.94)
		var roof_back := _roof_curve(0.18)
		_cyl(st, Vector3(rx, top_rib.y, top_rib.x), Vector3(rx, roof_back.y - 0.04, roof_back.x), 0.022, 0.022, ALUM_SHADE, 6, 0.75)

	# Horizontal roof purlins (front, middle, rear)
	for t: float in [0.05, 0.50, 0.96]:
		var rc := _roof_curve(t)
		_box(st, Vector3(0.0, rc.y - 0.015, rc.x), Vector3(2.86, 0.052, 0.052), ALUM_SHADE, 0.76)

	# Perforated silver back wind-screen bays (continuous curved mesh panels between C-ribs)
	for bay: Array in [[-1.28, -0.06], [0.06, 1.28]]:
		var bx0: float = bay[0]
		var bx1: float = bay[1]
		var bmid := (bx0 + bx1) * 0.5
		var bw := bx1 - bx0
		for t: float in [0.14, 0.42, 0.70, 0.91]:
			var p := _rib_curve(t)
			_box(st, Vector3(bmid, p.y, p.x - 0.01), Vector3(bw, 0.040, 0.044), ALUMINUM, 0.75)
		var panel_pts: Array[Vector2] = []
		for i in 7:
			panel_pts.append(_rib_curve(lerpf(0.14, 0.91, float(i) / 6.0)))
		_sweep_beam(st, bmid, panel_pts, bw * 0.5 - 0.008, 0.009, ALUM_MESH, 0.62)

	# Integrated silver Brasco cantilevered bench in right bay (+X), leaving left bay open for wheelchair
	_box(st, Vector3(0.68, 0.47, 0.30), Vector3(1.22, 0.045, 0.42), ALUM_MESH, 0.72)
	_box(st, Vector3(0.68, 0.44, 0.11), Vector3(1.22, 0.055, 0.055), ALUMINUM, 0.78) # rolled front lip
	# Open U-loop center armrest divider
	_box(st, Vector3(0.68, 0.545, 0.16), Vector3(0.028, 0.12, 0.028), ALUMINUM, 0.78)
	_box(st, Vector3(0.68, 0.545, 0.44), Vector3(0.028, 0.12, 0.028), ALUMINUM, 0.78)
	_box(st, Vector3(0.68, 0.60,  0.30), Vector3(0.028, 0.028, 0.31), ALUMINUM, 0.78)
	# Swept silver bench leg brackets
	for lx: float in [0.18, 1.18]:
		_box(st, Vector3(lx, 0.25, 0.36), Vector3(0.055, 0.43, 0.12), ALUMINUM, 0.76)
		_box(st, Vector3(lx, 0.24, 0.18), Vector3(0.055, 0.38, 0.08), ALUMINUM, 0.76, 0.0, Basis(Vector3.RIGHT, -0.35))
		_box(st, Vector3(lx, 0.05, 0.28), Vector3(0.12, 0.036, 0.46), ALUM_SHADE, 0.65)
	_cyl(st, Vector3(0.18, 0.22, 0.28), Vector3(1.18, 0.22, 0.28), 0.020, 0.020, ALUM_SHADE, 6, 0.75)

	# Left-end (-X) frosted wind-screen / information frame (clean non-overlapping stiles & rails)
	var sx := -1.42
	_box(st, Vector3(sx, 0.14, -0.52), Vector3(0.064, 0.22, 0.064), ALUM_SHADE, 0.72)
	_box(st, Vector3(sx, 0.14,  0.36), Vector3(0.064, 0.22, 0.064), ALUM_SHADE, 0.72)
	_box(st, Vector3(sx, 1.16, -0.56), Vector3(0.070, 1.84, 0.070), ALUMINUM, 0.78)
	_box(st, Vector3(sx, 1.16,  0.40), Vector3(0.070, 1.84, 0.070), ALUMINUM, 0.78)
	_box(st, Vector3(sx, 2.045, -0.08), Vector3(0.070, 0.070, 0.89), ALUMINUM, 0.78)
	_box(st, Vector3(sx, 0.275, -0.08), Vector3(0.070, 0.070, 0.89), ALUMINUM, 0.78)
	# Clean Greenlink green top accent strip on the wind-screen frame header
	_box(st, Vector3(sx, 2.095, -0.08), Vector3(0.074, 0.028, 1.03), LINK_GREEN, 0.85)

	# Roof-mounted solar power & lighting box + warm LED downlight panel (glows at night!)
	_box(st, Vector3(0.0, 2.57, 0.20), Vector3(0.76, 0.11, 0.42), ALUMINUM, 0.72)
	_quad(st,
		Vector3(-0.35, 2.63,  0.38), Vector3( 0.35, 2.63,  0.38),
		Vector3( 0.35, 2.63,  0.02), Vector3(-0.35, 2.63,  0.02),
		Vector3.UP, SOLAR_CELL, 0.88)
	# Under-canopy solar LED downlight fixture (UV.x = 1.0 -> ironwork night glow)
	_box(st, Vector3(0.0, 2.41, -0.10), Vector3(0.46, 0.032, 0.14), ALUM_SHADE, 0.65)
	_quad(st,
		Vector3(-0.20, 2.392, -0.15), Vector3( 0.20, 2.392, -0.15),
		Vector3( 0.20, 2.392, -0.05), Vector3(-0.20, 2.392, -0.05),
		Vector3.DOWN, LED_WARM, 0.90, 1.0)

	return _finish(st, mat)

static func _build_shelter_glass(glass_mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.88, 0.93, 0.95, 1.0)
	# Curved translucent polycarbonate roof bays
	for bay: Array in [[-1.30, -0.04], [0.04, 1.30]]:
		var x0: float = bay[0]
		var x1: float = bay[1]
		for i in 6:
			var a := _roof_curve(float(i) / 6.0)
			var b := _roof_curve(float(i + 1) / 6.0)
			var nrm := Vector3(0.0, 1.0, 0.0)
			_quad(st,
				Vector3(x0, a.y + 0.015, a.x), Vector3(x1, a.y + 0.015, a.x),
				Vector3(x1, b.y + 0.015, b.x), Vector3(x0, b.y + 0.015, b.x),
				nrm, col, 0.2)
	# Frosted glass side wind-screen pane on -X end
	var sx := -1.42
	_quad(st,
		Vector3(sx, 0.30, -0.52), Vector3(sx, 0.30, 0.36),
		Vector3(sx, 2.02, 0.36), Vector3(sx, 2.02, -0.52),
		Vector3.LEFT, col, 0.2)
	return _finish(st, glass_mat)

# --- 3. Greenlink Classic 6' Black Vertical-Slat Steel Bench ---

static func _build_classic_bench(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Concrete pad with apron skirt (fits bench + 30-gal bin + ADA approach)
	_box(st, Vector3(0.28, -0.215, 0.0), Vector3(2.85, 0.49, 1.28), CONCRETE_EDGE, 0.10)
	_quad(st,
		Vector3(-1.145, 0.032,  0.64), Vector3( 1.705, 0.032,  0.64),
		Vector3( 1.705, 0.032, -0.64), Vector3(-1.145, 0.032, -0.64),
		Vector3.UP, CONCRETE, 0.12)

	# 17 vertical steel slats curving from front seat lip (-Z) up backrest (+Z)
	for i in 17:
		var x := lerpf(-0.84, 0.84, float(i) / 16.0)
		# Seat pan slat (slightly reclined)
		_box(st, Vector3(x, 0.455, -0.03), Vector3(0.044, 0.018, 0.42), BLACK_STEEL, 0.58, 0.0, Basis(Vector3.RIGHT, 0.06))
		# Rolled front knee lip
		_box(st, Vector3(x, 0.430, -0.245), Vector3(0.044, 0.055, 0.018), BLACK_STEEL, 0.58, 0.0, Basis(Vector3.RIGHT, -0.45))
		# Curved backrest slat
		_box(st, Vector3(x, 0.655, 0.22), Vector3(0.044, 0.42, 0.018), BLACK_STEEL, 0.58, 0.0, Basis(Vector3.RIGHT, -0.22))

	# Horizontal seat & backrest tie rails
	_box(st, Vector3(0.0, 0.438, -0.18), Vector3(1.76, 0.034, 0.034), BLACK_STEEL, 0.60)
	_box(st, Vector3(0.0, 0.445,  0.14), Vector3(1.76, 0.034, 0.034), BLACK_STEEL, 0.60)
	_box(st, Vector3(0.0, 0.855,  0.265), Vector3(1.76, 0.036, 0.034), BLACK_STEEL, 0.60)

	# End legs, looped armrests, and center divider armrest
	for ex: float in [-0.89, 0.89]:
		_box(st, Vector3(ex, 0.31, -0.22), Vector3(0.042, 0.58, 0.042), BLACK_STEEL, 0.60) # front leg + arm post
		_box(st, Vector3(ex, 0.25,  0.22), Vector3(0.042, 0.46, 0.042), BLACK_STEEL, 0.60) # rear leg
		_box(st, Vector3(ex, 0.60,  0.00), Vector3(0.042, 0.034, 0.46), BLACK_STEEL, 0.62) # armrest bar
		_box(st, Vector3(ex, 0.45,  0.00), Vector3(0.040, 0.036, 0.46), BLACK_STEEL, 0.60) # side seat frame
		_box(st, Vector3(ex, 0.045, -0.22), Vector3(0.10, 0.022, 0.10), BLACK_STEEL, 0.55) # bolted foot
		_box(st, Vector3(ex, 0.045,  0.22), Vector3(0.10, 0.022, 0.10), BLACK_STEEL, 0.55)
	# Center open U-loop armrest divider (matches bench_2021.jpg)
	_box(st, Vector3(0.0, 0.535, -0.18), Vector3(0.026, 0.13, 0.026), BLACK_STEEL, 0.60)
	_box(st, Vector3(0.0, 0.535,  0.14), Vector3(0.026, 0.13, 0.026), BLACK_STEEL, 0.60)
	_box(st, Vector3(0.0, 0.595, -0.02), Vector3(0.026, 0.026, 0.35), BLACK_STEEL, 0.62)

	return _finish(st, mat)

# --- 4. Greenlink Solar Bench ("SolStop" — Brasco silver solar mast + twin seats) ---

static func _build_solstop(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Concrete pad with apron skirt
	_box(st, Vector3(0.0, -0.215, 0.0), Vector3(2.25, 0.49, 1.18), CONCRETE_EDGE, 0.10)
	_quad(st,
		Vector3(-1.125, 0.032,  0.59), Vector3( 1.125, 0.032,  0.59),
		Vector3( 1.125, 0.032, -0.59), Vector3(-1.125, 0.032, -0.59),
		Vector3.UP, CONCRETE, 0.12)

	# Gusseted heavy square bolted base flange (exact solstop_2021.jpg detail)
	_box(st, Vector3(0.0, 0.048, 0.0), Vector3(0.36, 0.032, 0.36), ALUM_SHADE, 0.70)
	for gx: float in [-0.10, 0.10]:
		_box(st, Vector3(gx, 0.13, 0.0), Vector3(0.10, 0.15, 0.026), ALUMINUM, 0.74)
	for gz: float in [-0.10, 0.10]:
		_box(st, Vector3(0.0, 0.13, gz), Vector3(0.026, 0.15, 0.10), ALUMINUM, 0.74)

	# Tall silver-aluminum square solar mast (3.08m)
	_box(st, Vector3(0.0, 1.56, 0.0), Vector3(0.092, 3.06, 0.092), ALUMINUM, 0.78)

	# Twin cantilevered perforated silver seats straddling mast at y = 0.46m (facing -Z)
	for side: float in [-1.0, 1.0]:
		var cx := side * 0.36
		_box(st, Vector3(cx, 0.47, -0.02), Vector3(0.56, 0.036, 0.42), ALUM_MESH, 0.72)
		_box(st, Vector3(cx, 0.445, -0.235), Vector3(0.56, 0.055, 0.030), ALUMINUM, 0.78) # front lip
		_box(st, Vector3(cx, 0.515,  0.195), Vector3(0.56, 0.085, 0.030), ALUMINUM, 0.78, 0.0, Basis(Vector3.RIGHT, -0.22)) # rear upturned lip
		# Cantilever triangular under-bracket
		_box(st, Vector3(side * 0.22, 0.37, 0.0), Vector3(0.34, 0.12, 0.075), ALUM_SHADE, 0.72, 0.0, Basis(Vector3.FORWARD, side * 0.32))

	# On-demand push-button light switch (y = 1.18m on road-facing -Z side) + schedule card frame
	_box(st, Vector3(0.0, 1.18, -0.056), Vector3(0.078, 0.078, 0.028), BLACK_STEEL, 0.55)
	_box(st, Vector3(0.0, 1.18, -0.072), Vector3(0.040, 0.040, 0.012), SIGN_WHITE, 0.85)
	_box(st, Vector3(0.0, 1.56, -0.054), Vector3(0.16, 0.34, 0.022), ALUMINUM, 0.74)
	_box(st, Vector3(0.0, 1.56, -0.067), Vector3(0.13, 0.30, 0.008), SIGN_WHITE, 0.80)

	# Angled solar panel & downward LED canopy head at y = 3.06m
	var head_rot := Basis(Vector3.RIGHT, -0.22)
	_box(st, Vector3(0.0, 3.04, 0.0), Vector3(0.42, 0.16, 0.32), ALUM_SHADE, 0.74)
	_box(st, Vector3(0.0, 3.16, -0.02), Vector3(0.64, 0.046, 0.54), ALUMINUM, 0.78, 0.0, head_rot)
	# Solar photovoltaic top panel
	_box(st, Vector3(0.0, 3.188, -0.025), Vector3(0.58, 0.012, 0.48), SOLAR_CELL, 0.90, 0.0, head_rot)
	# Recessed downward LED luminaire (UV.x = 1.0 -> warm night safety glow!)
	_quad(st,
		Vector3(-0.14, 2.956, -0.09), Vector3( 0.14, 2.956, -0.09),
		Vector3( 0.14, 2.956,  0.09), Vector3(-0.14, 2.956,  0.09),
		Vector3.DOWN, LED_WARM, 0.92, 1.0)

	return _finish(st, mat)

# --- 5. Greenlink 30-Gallon Hooded Vertical-Slat Trash Can (bench_2021.jpg) ---

static func _build_bin_30gal(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Base & upper rim rings
	_cyl(st, Vector3(0.0, 0.03, 0.0), Vector3(0.0, 0.075, 0.0), 0.275, 0.275, BLACK_STEEL, 14, 0.58)
	_cyl(st, Vector3(0.0, 0.78, 0.0), Vector3(0.0, 0.825, 0.0), 0.295, 0.295, BLACK_STEEL, 14, 0.60)
	# Inner liner cylinder
	_cyl(st, Vector3(0.0, 0.06, 0.0), Vector3(0.0, 0.77, 0.0), 0.225, 0.235, BLACK_LINER, 12, 0.35)
	# 14 vertical flat-bar steel slats around perimeter
	for i in 14:
		var ang := TAU * float(i) / 14.0
		var pos := Vector3(cos(ang) * 0.268, 0.425, sin(ang) * 0.268)
		_box(st, pos, Vector3(0.018, 0.74, 0.044), BLACK_STEEL, 0.60, 0.0, Basis(Vector3.UP, -ang))
	# 4 dome posts & domed rain bonnet lid
	for i in 4:
		var ang := TAU * float(i) / 4.0 + PI * 0.25
		_box(st, Vector3(cos(ang) * 0.24, 0.90, sin(ang) * 0.24), Vector3(0.024, 0.17, 0.024), BLACK_STEEL, 0.58)
	_cyl(st, Vector3(0.0, 0.97, 0.0), Vector3(0.0, 1.045, 0.0), 0.305, 0.20, BLACK_STEEL, 14, 0.68)
	_cyl(st, Vector3(0.0, 1.045, 0.0), Vector3(0.0, 1.085, 0.0), 0.20, 0.06, BLACK_STEEL, 14, 0.70)
	return _finish(st, mat)

# --- 6. Greenlink 10-Gallon Pole-Mounted Trash Bin (Design Guide pp. 29-30) ---

static func _build_bin_10gal(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Straps around Telespar post + satin-black 10-gal bin on +Z side (y = 0.52..0.96)
	_box(st, Vector3(0.0, 0.86, 0.03), Vector3(0.068, 0.032, 0.09), GALV_DARK, 0.65)
	_box(st, Vector3(0.0, 0.60, 0.03), Vector3(0.068, 0.032, 0.09), GALV_DARK, 0.65)
	_cyl(st, Vector3(0.0, 0.52, 0.165), Vector3(0.0, 0.96, 0.165), 0.125, 0.135, BLACK_STEEL, 12, 0.58)
	_cyl(st, Vector3(0.0, 0.955, 0.165), Vector3(0.0, 0.985, 0.165), 0.142, 0.138, BLACK_LINER, 12, 0.50)
	return _finish(st, mat)

# --- 7. Basic Stop ADA Concrete Landing Pad (for turf/unpaved curbs only) ---

static func _build_basic_pad(mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.0, -0.165, 0.52), Vector3(1.68, 0.38, 1.32), CONCRETE_EDGE, 0.10)
	_quad(st,
		Vector3(-0.84, 0.026,  1.18), Vector3( 0.84, 0.026,  1.18),
		Vector3( 0.84, 0.026, -0.14), Vector3(-0.84, 0.026, -0.14),
		Vector3.UP, CONCRETE, 0.12)
	return _finish(st, mat)
