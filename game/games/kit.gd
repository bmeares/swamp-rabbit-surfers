extends RefCounted
## What every party stage is built from: paint, shapes with soft edges, trees, models of the game, letters and panels.
const INK := Color("2b1c14")
const PAPER := Color("fff4dc")
const OAT := Color("ecd8b2")
const HONEY := Color("f7b84b")
const GOLD := Color("ffdf8f")
const RUST := Color("dd6b3f")
const MOSS := Color("5f8a3c")
const TEAL := Color("2f8f8a")
const PLUM := Color("4b3a55")
const TEAM := [Color("3d8fe0"), Color("f2a93b")]
const TEAM_NAME := ["Blue", "Gold"]
const SEAT := preload("res://coop/seat_limits.gd").COLORS
const LEAF := [Color("5f9a3f"), Color("79ad45"), Color("4d8a4a"), Color("8fb84a")]
const FALL := [Color("e08b35"), Color("d9612f"), Color("eab445"), Color("b9502f")]

static var _paint: ShaderMaterial
static var _mats := {}
static var _meshes := {}

static var _city_mat: ShaderMaterial
static func _city() -> ShaderMaterial:
	if _city_mat == null:
		_city_mat = ShaderMaterial.new()
		_city_mat.shader = load("res://world/court_square.gdshader")
	return _city_mat

static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = preload("res://games/paint.gdshader")
	return _paint

static func mat(c: Color, rough := .82, glow := 0.0) -> StandardMaterial3D:
	var key := [c, rough, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.rim_enabled = true
		m.rim = .15
		m.rim_tint = .6
		if c.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]

static func ground(a: Color, b: Color, stripes := 0.0, grain := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://games/ground.gdshader")
	m.set_shader_parameter("a", a)
	m.set_shader_parameter("b", b)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("grain", grain)
	return m

static func water(flow := Vector2(0, .6), foaminess := .5) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://games/water.gdshader")
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("foaminess", foaminess)
	return m

## A node with a mesh in it. `m` is a Color or a Material.
static func put(parent: Node, mesh: Mesh, at: Vector3, m, turn := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat(m) if m is Color else m
	n.position = at
	n.rotation = turn
	if parent: parent.add_child(n)
	return n

# ---- shapes. All cached by their measures, all with softened edges, so nothing looks like a crate.
static func box(size: Vector3, soft := -1.0) -> Mesh:
	var r := minf(size.x, minf(size.y, size.z)) * .5
	r = clampf(minf(r * .45, .14) if soft < 0.0 else soft, .001, r)
	var key := ["box", size, r]
	if _meshes.has(key): return _meshes[key]
	# a sphere pulled apart into eight corners: rounded edges with 2 steps
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * .5 - Vector3.ONE * r
	const N := 4   # cells per face side: corner, corner, corner, corner
	for f in 6:
		var ax: int = f / 2
		var s := 1.0 if f % 2 == 0 else -1.0
		var n := Vector3.ZERO; n[ax] = s
		var u := Vector3.ZERO; u[(ax + 1) % 3] = 1.0
		var v := n.cross(u)
		var pts := []
		for j in N + 2:
			for i in N + 2:
				var q := Vector2(_step(i), _step(j))
				var d := (n + u * signf(q.x) * tan(absf(q.x) * PI / 4) + v * signf(q.y) * tan(absf(q.y) * PI / 4)).normalized()
				var corner := Vector3.ZERO
				corner[ax] = s * h[ax]
				corner += u * (h[(ax + 1) % 3] * (-1.0 if i < (N + 2) / 2 else 1.0))
				var va: int = v.abs().max_axis_index()
				corner += v * (h[va] * (-1.0 if j < (N + 2) / 2 else 1.0))
				pts.append([corner + d * r, d])
		for j in N + 1:
			for i in N + 1:
				var k := j * (N + 2) + i
				for c: int in [k, k + N + 3, k + 1, k, k + N + 2, k + N + 3]:
					st.set_normal(pts[c][1])
					st.add_vertex(pts[c][0])
	st.index()
	_meshes[key] = st.commit()
	return _meshes[key]

static func _step(i: int) -> float: return [-1.0, -.5, 0.0, 0.0, .5, 1.0][i]

static func pillar(radius: float, height: float, top := -1.0, sides := 24) -> Mesh:
	var key := ["cyl", radius, height, top, sides]
	if not _meshes.has(key):
		# a lathe with a small round at both rims
		var t := radius if top < 0.0 else top
		var r := minf(minf(radius, maxf(t, .02)) * .5, minf(height * .3, .1))
		var prof := [Vector2(0, 0), Vector2(radius - r, 0), Vector2(radius - r * .3, r * .3), Vector2(radius, r), Vector2(t, height - r), Vector2(t - r * .3, height - r * .3), Vector2(t - r, height), Vector2(0, height)]
		_meshes[key] = lathe(prof, sides)
	return _meshes[key]

## Turn a profile (x = radius, y = height, from the bottom to the top) around the upright axis.
static func lathe(prof: Array, sides := 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for k in prof.size() - 1:
		var p: Vector2 = prof[k]
		var q: Vector2 = prof[k + 1]
		var d := (q - p).normalized()
		var flat := Vector2(d.y, -d.x)
		for i in sides:
			var a := TAU * i / sides
			var b := TAU * (i + 1) / sides
			var v := func(r: Vector2, w: float): return Vector3(cos(w) * r.x, r.y, sin(w) * r.x)
			var nn := func(w: float): return Vector3(cos(w) * flat.x, flat.y, sin(w) * flat.x)
			for c in [[p, a], [p, b], [q, b], [p, a], [q, b], [q, a]]:
				st.set_normal(nn.call(c[1]))
				st.add_vertex(v.call(c[0], c[1]))
	st.index()
	return st.commit()

static func ball(radius: float) -> Mesh:
	var key := ["ball", radius]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = radius; m.height = radius * 2; m.radial_segments = 24; m.rings = 12
		_meshes[key] = m
	return _meshes[key]

static func ring(radius: float, thick: float) -> Mesh:
	var key := ["ring", radius, thick]
	if not _meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = radius - thick; m.outer_radius = radius + thick; m.rings = 40; m.ring_segments = 10
		_meshes[key] = m
	return _meshes[key]

static func flat(size: Vector2) -> Mesh:
	var key := ["flat", size]
	if not _meshes.has(key):
		var m := PlaneMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]

## Something to stand on or to run into. Layer 1.
static func solid(parent: Node, shape: Shape3D, at: Vector3, turn := Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.position = at
	b.rotation = turn
	b.collision_layer = 1
	b.collision_mask = 0
	parent.add_child(b)
	return b

static func box_shape(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s

static func drum_shape(radius: float, height: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	return s

## A block you see and bump into. `at` is the middle of its underside.
static func block(parent: Node, size: Vector3, at: Vector3, m, yaw := 0.0) -> MeshInstance3D:
	var n := put(parent, box(size), at + Vector3.UP * size.y * .5, m, Vector3(0, yaw, 0))
	solid(parent, box_shape(size), at + Vector3.UP * size.y * .5, Vector3(0, yaw, 0))
	return n

## A model of the game. `solid_box` true gives it a box to bump into.
static func model(parent: Node, path: String, at: Vector3, yaw := 0.0, size := 1.0, solid_box := false) -> Node3D:
	if not path.begins_with("res://"): path = "res://assets/v2/" + path
	if not ResourceLoader.exists(path):
		push_warning("party: no model " + path)
		return null
	var n: Node3D = load(path).instantiate()
	for c in n.find_children("*", "CollisionObject3D", true, false): c.free()   # the city's own collision stays in the city
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var own_mat: Material = m.mesh.surface_get_material(0) if m.mesh and m.mesh.get_surface_count() else null
		if own_mat and own_mat.resource_name == "court_square": m.material_override = _city()   # painted by the city, not by the file
	n.position = at
	n.rotation.y = yaw
	n.scale = Vector3.ONE * size
	parent.add_child(n)
	if solid_box:
		var b := bounds(n)
		solid(parent, box_shape(b.size * size), at + (Basis(Vector3.UP, yaw) * b.get_center()) * size, Vector3(0, yaw, 0))
	return n

## A model of the party's own (games/art/*.glb), drawn in the party's paint. Null while it does not exist.
static func own(parent: Node, name: String, at := Vector3.ZERO, yaw := 0.0, size := 1.0, tint := Color.WHITE) -> Node3D:
	var path := "res://games/art/%s.glb" % name
	if not ResourceLoader.exists(path): return null
	var n: Node3D = load(path).instantiate()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.material_override = paint()
		m.set_instance_shader_parameter("tint", tint)
	n.position = at
	n.rotation.y = yaw
	n.scale = Vector3.ONE * size
	if parent: parent.add_child(n)
	return n

static func bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var p: Node = m
		while p != n and p is Node3D:
			t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

## A round, leafy party tree. Many of the same kind share one mesh.
static func tree(parent: Node, at: Vector3, height := 5.0, kind := 0, autumn := false, bump := false) -> MeshInstance3D:
	var key := ["tree", kind % 4, autumn]
	if not _meshes.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 91 + kind * 7
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lump(st, pillar(.085, .5, .05, 10), Transform3D(), Color("7d5a42"), Color("9a7353"))
		var c: Color = (FALL if autumn else LEAF)[kind % 4]
		for i in 6:
			var a := TAU * i / 5.0 + rng.randf() * .5
			var low := i < 5
			var p := Vector3(cos(a) * .17, .52 + rng.randf() * .1, sin(a) * .17) if low else Vector3(0, .76, 0)
			var r := rng.randf_range(.17, .21) if low else .23
			_lump(st, ball(1.0), Transform3D(Basis().scaled(Vector3(r, r * .86, r)), p), c.darkened(.3), c.lightened(.16))
		_meshes[key] = st.commit()
	var n := put(parent, _meshes[key], at, paint(), Vector3(0, kind * 1.7 + at.x, 0))
	n.scale = Vector3.ONE * height
	if bump: solid(parent, drum_shape(height * .085, height), at + Vector3.UP * height * .5)
	return n

static func _lump(st: SurfaceTool, m: Mesh, t: Transform3D, low: Color, high: Color):
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var box := m.get_aabb()
	for i in a[Mesh.ARRAY_INDEX]:
		st.set_color(low.lerp(high, clampf((v[i].y - box.position.y) / box.size.y, 0, 1)))
		st.set_normal((t.basis.inverse().transposed() * n[i]).normalized())
		st.add_vertex(t * v[i])

static func bush(parent: Node, at: Vector3, r := .7, kind := 0, autumn := false) -> MeshInstance3D:
	var c: Color = (FALL if autumn else LEAF)[kind % 4]
	var key := ["bush", c]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p in [Vector3(-.5, .35, 0), Vector3(.5, .3, .1), Vector3(0, .5, -.1), Vector3(.05, .32, .4)]:
			_lump(st, ball(1.0), Transform3D(Basis().scaled(Vector3(.55, .5, .55)), p), c.darkened(.32), c.lightened(.12))
		_meshes[key] = st.commit()
	var n := put(parent, _meshes[key], at, paint(), Vector3(0, at.z * 3.0, 0))
	n.scale = Vector3.ONE * r
	return n

## Party flags on a sagging line.
static func bunting(parent: Node, a: Vector3, b: Vector3, colors: Array = [], sag := .6):
	if colors.is_empty(): colors = [RUST, HONEY, TEAL, PAPER, MOSS]
	var n := maxi(3, int(a.distance_to(b) / .7))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := (b - a).normalized()
	for i in n:
		var t0 := float(i) / n
		var p := a.lerp(b, t0) + Vector3.DOWN * sag * 4.0 * t0 * (1 - t0)
		var t1 := (i + 1.0) / n
		var q := a.lerp(b, t1) + Vector3.DOWN * sag * 4.0 * t1 * (1 - t1)
		var c: Color = colors[i % colors.size()]
		st.set_normal(side.cross(Vector3.UP).normalized())
		for tri in [[INK, p, q, q + Vector3.DOWN * .03], [INK, p, q + Vector3.DOWN * .03, p + Vector3.DOWN * .03], [c, p + (q - p) * .12, p + (q - p) * .88, (p + q) * .5 + Vector3.DOWN * .42]]:
			for k in [1, 2, 3, 1, 3, 2]:
				st.set_color(tri[0])
				st.add_vertex(tri[k])
	put(parent, st.commit(), Vector3.ZERO, paint())

# ---- letters and panels
static func display(weight := 700) -> Font:
	var key := ["font", weight]
	if not _meshes.has(key):
		var f := FontVariation.new()
		f.base_font = load("res://ui/fonts/fraunces/Fraunces.ttf")
		f.variation_opentype = _axes({"wght": weight, "SOFT": 100, "opsz": 72})
		_meshes[key] = f
	return _meshes[key]

static func _axes(a: Dictionary) -> Dictionary:
	var out := {}
	for k in a: out[TextServerManager.get_primary_interface().name_to_tag(k)] = a[k]
	return out

static func text_font(weight := 600) -> Font:
	var key := ["sans", weight]
	if not _meshes.has(key):
		var f := FontVariation.new()
		f.base_font = load("res://ui/fonts/sourcesans3/SourceSans3.ttf")
		f.variation_opentype = _axes({"wght": weight})
		_meshes[key] = f
	return _meshes[key]

static func label(text: String, px: int, c := INK, big := false, outline := 0, outline_c := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display() if big else text_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", c)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", outline_c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func card(bg := PAPER, corner := 18, border := Color.TRANSPARENT, width := 0, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(corner)
	s.set_content_margin_all(pad)
	s.border_color = border
	s.set_border_width_all(width)
	s.shadow_color = Color(INK, .22)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing_size = 1.2
	return s
