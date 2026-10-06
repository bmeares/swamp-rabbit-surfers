extends RefCounted
# b35 integration: the Falls Tower roofs (assets/v3/heroes/falls_tower.glb, three stepped blocks) were bare white slabs,
# seen up close since EXPLORE put a golden cache and a scenic overlook on the top roof (secrets.json cache_falls_tower).
# This dresses all three roofs as real ones: a grey membrane in panels, a parapet with a coping, a stair / access
# penthouse with a door, an elevator overrun with an antenna and a red aviation light, rooftop HVAC units with fans, a
# cooling tower, a duct run, exhaust stacks, and a small roof terrace (deck, planters with shrubs, two little trees,
# benches) round the cache / overlook spot, which stays clear. Everything is one vertex-coloured mesh (one draw call)
# plus a few box colliders (parapets, penthouse, units, planters): cheap on mobile / web.
# Frame: the roofs share their south-west edge A -> B; u runs along it (50.8 m), v across (top roof 0..32.16 m, the
# middle step to 41.2 m, the podium to 50.26 m). Coordinates are the glb's local metres (the tower node's space).
const A := Vector3(-14.37, 0.0, -32.26)
const U := Vector3(0.9297, 0.0, 0.3685)
const V := Vector3(-0.3685, 0.0, 0.9297)
const TOP_Y := 73.76
const MID_Y := 56.0
const LOW_Y := 19.5
const LEN_U := 50.8
const TOP_V := 32.16
const MID_V := 41.2
const LOW_V := 50.26
# the cache / overlook spot on the top roof (secrets.json: world (51, 76.68, -87))
const SPOT := Vector2(25.3, 25.0)

var st := SurfaceTool.new()
var shapes: Array = []  # [Transform3D, Vector3 size]

func p(u: float, v: float, y: float) -> Vector3:
	return A + U * u + V * v + Vector3.UP * y

var ref := Vector3.INF  # the solid's centre: every face normal points away from it (the material is double sided)
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color):
	var n := (b - a).cross(c - a).normalized()
	if ref.is_finite() and n.dot((a + c) * 0.5 - ref) < 0.0: n = -n
	for q in [a, b, c, a, c, d]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(q)

# An axis-aligned (in the roof frame) box, u0..u1 x v0..v1, from y0 + h0 to y0 + h1.
func box(u0: float, u1: float, v0: float, v1: float, y0: float, h0: float, h1: float, col: Color, solid := false, top := Color(0, 0, 0, 0)):
	var b := [p(u0, v0, y0 + h0), p(u1, v0, y0 + h0), p(u1, v1, y0 + h0), p(u0, v1, y0 + h0)]
	var t := [p(u0, v0, y0 + h1), p(u1, v0, y0 + h1), p(u1, v1, y0 + h1), p(u0, v1, y0 + h1)]
	var side := col.darkened(0.08)
	ref = p((u0 + u1) * 0.5, (v0 + v1) * 0.5, y0 + (h0 + h1) * 0.5)
	quad(t[0], t[3], t[2], t[1], top if top.a > 0.0 else col)
	quad(b[0], b[1], t[1], t[0], side)
	quad(b[1], b[2], t[2], t[1], side.darkened(0.06))
	quad(b[2], b[3], t[3], t[2], side)
	quad(b[3], b[0], t[0], t[3], side.darkened(0.06))
	if solid:
		var c := p((u0 + u1) * 0.5, (v0 + v1) * 0.5, y0 + (h0 + h1) * 0.5)
		shapes.append([Transform3D(Basis(U, Vector3.UP, V), c), Vector3(u1 - u0, h1 - h0, v1 - v0)])

func cyl(u: float, v: float, r: float, y0: float, h0: float, h1: float, col: Color, seg := 10, cap := Color(0, 0, 0, 0)):
	var c0 := p(u, v, y0 + h0)
	var c1 := p(u, v, y0 + h1)
	ref = (c0 + c1) * 0.5
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := (U * cos(a0) + V * sin(a0)) * r
		var d1 := (U * cos(a1) + V * sin(a1)) * r
		quad(c0 + d0, c1 + d0, c1 + d1, c0 + d1, col.darkened(0.1 * absf(sin(a0))))
		for q in [c1, c1 + d1, c1 + d0]:
			st.set_color(cap if cap.a > 0.0 else col)
			st.set_normal(Vector3.UP)
			st.add_vertex(q)

func blob(u: float, v: float, y: float, r: float, col: Color, squash := 0.8):
	var c := p(u, v, y)
	ref = c
	var rings := 4
	var seg := 7
	for j in rings:
		var t0 := PI * float(j) / rings
		var t1 := PI * float(j + 1) / rings
		for i in seg:
			var a0 := TAU * float(i) / seg + float(j) * 0.4
			var a1 := TAU * float(i + 1) / seg + float(j) * 0.4
			var pts := []
			for tt in [[t0, a0], [t0, a1], [t1, a1], [t1, a0]]:
				var s := sin(tt[0])
				pts.append(c + (U * cos(tt[1]) * s + V * sin(tt[1]) * s) * r + Vector3.UP * cos(tt[0]) * r * squash)
			var shade := col.lightened(0.12) if j == 0 else (col if j == 1 else col.darkened(0.12 * float(j - 1)))
			quad(pts[0], pts[3], pts[2], pts[1], shade)

func parapet(v0: float, v1: float, y0: float, front: bool, back: bool):
	var wall := Color("aea798")
	var coping := Color("c4bdae")
	var t := 0.4
	var h := 1.05
	if back: box(0.0, LEN_U, v1 - t, v1, y0, 0.0, h, wall, true, coping)
	if front: box(0.0, LEN_U, v0, v0 + t, y0, 0.0, h, wall, true, coping)
	box(0.0, t, v0, v1, y0, 0.0, h, wall, true, coping)
	box(LEN_U - t, LEN_U, v0, v1, y0, 0.0, h, wall, true, coping)
	# the coping lip, a hand's width proud of the wall on the top
	if back: box(-0.05, LEN_U + 0.05, v1 - t - 0.05, v1 + 0.05, y0, h, h + 0.08, coping)
	if front: box(-0.05, LEN_U + 0.05, v0 - 0.05, v0 + t + 0.05, y0, h, h + 0.08, coping)
	box(-0.05, t + 0.05, v0, v1, y0, h, h + 0.08, coping)
	box(LEN_U - t - 0.05, LEN_U + 0.05, v0, v1, y0, h, h + 0.08, coping)

func membrane(v0: float, v1: float, y0: float):
	var nu := 6
	var nv := maxi(1, int(round((v1 - v0) / 8.0)))
	for i in nu:
		for j in nv:
			var u0 := 0.4 + (LEN_U - 0.8) * float(i) / nu
			var u1 := 0.4 + (LEN_U - 0.8) * float(i + 1) / nu
			var w0 := v0 + (v1 - v0) * float(j) / nv
			var w1 := v0 + (v1 - v0) * float(j + 1) / nv
			var tone := Color("8e8c87") if (i + j) % 2 == 0 else Color("97958f")
			box(u0 + 0.015, u1 - 0.015, w0 + 0.015, w1 - 0.015, y0, 0.0, 0.03, tone)
	# seams between the panels: a darker strip under them
	box(0.4, LEN_U - 0.4, v0, v1, y0, -0.02, 0.012, Color("6f6d69"))

func hvac(u: float, v: float, y0: float, su := 3.6, sv := 2.2):
	box(u - su * 0.5 - 0.1, u + su * 0.5 + 0.1, v - sv * 0.5, v - sv * 0.5 + 0.2, y0, 0.0, 0.18, Color("5f6264"))
	box(u - su * 0.5 - 0.1, u + su * 0.5 + 0.1, v + sv * 0.5 - 0.2, v + sv * 0.5, y0, 0.0, 0.18, Color("5f6264"))
	box(u - su * 0.5, u + su * 0.5, v - sv * 0.5, v + sv * 0.5, y0, 0.18, 1.6, Color("878b8b"), true, Color("7b7f80"))  # b36: a shade darker (read near-white in strong sun)
	box(u - su * 0.5 - 0.01, u - su * 0.5 + 0.6, v - sv * 0.5 - 0.02, v + sv * 0.5 + 0.02, y0, 0.35, 1.45, Color("72777a"))  # the coil grille
	for k in [-0.85, 0.85]:
		cyl(u + k, v, 0.62, y0, 1.6, 1.68, Color("3b3e40"), 10, Color("2a2c2e"))
		cyl(u + k, v, 0.12, y0, 1.68, 1.72, Color("777b7d"), 6)

func build_into(parent: Node3D) -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# --- the top roof
	membrane(0.0, TOP_V, TOP_Y)
	parapet(0.0, TOP_V, TOP_Y, true, true)
	var walls := Color("b3ac9d")
	# stair / access penthouse with its door toward the terrace, and the elevator overrun beside it
	box(3.0, 9.0, 3.0, 8.0, TOP_Y, 0.0, 3.2, walls, true)
	box(2.8, 9.2, 2.8, 8.4, TOP_Y, 3.2, 3.36, Color("9e9789"))
	box(5.45, 6.55, 7.99, 8.05, TOP_Y, 0.0, 2.15, Color("3c4a52"))  # the door
	box(5.35, 6.65, 7.98, 8.04, TOP_Y, 2.15, 2.25, Color("9a9488"))
	box(6.3, 6.4, 8.05, 8.12, TOP_Y, 1.0, 1.08, Color("d6b25c"))     # handle
	box(4.6, 7.4, 8.4, 9.6, TOP_Y, 0.03, 0.12, Color("a9a398"))     # a concrete landing
	box(9.0, 13.0, 3.0, 7.0, TOP_Y, 0.0, 4.2, walls, true)
	box(8.9, 13.1, 2.9, 7.1, TOP_Y, 4.2, 4.32, Color("9e9789"))
	box(10.6, 11.4, 6.99, 7.05, TOP_Y, 2.6, 3.2, Color("5c6b70"))  # a louvre
	cyl(11.8, 4.0, 0.07, TOP_Y, 4.32, 9.6, Color("8a8d8e"), 6)
	cyl(11.8, 4.0, 0.16, TOP_Y, 9.6, 9.85, Color("c0392b"), 6, Color("ff4a3a"))
	# rooftop units, a duct run on little legs, a cooling tower, exhaust stacks
	for u in [20.0, 26.0, 32.0]: hvac(u, 5.5, TOP_Y)
	box(16.0, 44.0, 9.4, 10.1, TOP_Y, 0.55, 1.15, Color("868a8a"), true)
	for u in [17.0, 24.0, 31.0, 38.0, 43.0]: box(u - 0.08, u + 0.08, 9.6, 9.9, TOP_Y, 0.0, 0.55, Color("6b6e70"))
	box(40.0, 44.6, 3.0, 7.6, TOP_Y, 0.0, 0.3, Color("6b6e70"), true)
	for k in 5:
		box(40.2, 44.4, 3.2, 7.4, TOP_Y, 0.3 + 0.5 * k, 0.55 + 0.5 * k, Color("858988"), k == 0)
		box(40.25, 44.35, 3.25, 7.35, TOP_Y, 0.55 + 0.5 * k, 0.8 + 0.5 * k, Color("747878"))
	shapes.append([Transform3D(Basis(U, Vector3.UP, V), p(42.3, 5.3, TOP_Y + 1.55)), Vector3(4.2, 2.5, 4.2)])
	cyl(42.3, 5.3, 1.7, TOP_Y, 2.8, 3.25, Color("868a8a"), 12, Color("2f3234"))
	for u in [36.0, 37.4]: cyl(u, 2.0, 0.25, TOP_Y, 0.0, 1.5, Color("858888"), 8, Color("3a3a3a"))
	# a paver path from the penthouse door to the terrace, then the terrace itself round the cache / overlook
	var paver := Color("b2ada3")
	box(5.4, 6.6, 9.6, 24.0, TOP_Y, 0.03, 0.05, paver)
	box(5.4, 17.0, 22.8, 24.0, TOP_Y, 0.03, 0.05, paver)
	var deck := Color("9b7653")
	for k in 12:  # deck boards across u
		var w0 := 19.0 + 0.98 * k
		box(17.0, 33.6, w0, w0 + 0.92, TOP_Y, 0.03, 0.06, deck if k % 2 == 0 else deck.lightened(0.06))
	var wood := Color("7a5a3c")
	var soil := Color("4a3a2a")
	var leaf := Color("5f8f45")
	for u in [19.5, 25.3, 31.1]:
		box(u - 2.1, u + 2.1, 30.2, 31.3, TOP_Y, 0.0, 0.62, wood, true, soil)
		for k in [-1.3, 0.0, 1.3]: blob(u + k, 30.75, TOP_Y + 0.75, 0.55 + 0.1 * absf(k), leaf.lerp(Color("7aa356"), 0.25 * (k + 1.3)))
	for u in [17.4, 33.2]:
		box(u - 0.55, u + 0.55, 20.0, 28.0, TOP_Y, 0.0, 0.62, wood, true, soil)
		for v in [21.2, 26.8]: blob(u, v, TOP_Y + 0.72, 0.45, leaf.darkened(0.08))
		cyl(u, 24.0, 0.09, TOP_Y, 0.6, 2.3, Color("5a4330"), 6)
		blob(u, 24.0, TOP_Y + 2.7, 1.0, Color("6a9a4a"), 0.85)
	for u in [21.0, 29.6]:  # benches facing the view (+v)
		box(u - 0.9, u + 0.9, 21.6, 22.05, TOP_Y, 0.42, 0.48, Color("a37b52"))
		box(u - 0.9, u + 0.9, 21.55, 21.65, TOP_Y, 0.48, 0.9, Color("a37b52"))
		for k in [-0.75, 0.75]: box(u + k - 0.05, u + k + 0.05, 21.6, 22.0, TOP_Y, 0.0, 0.42, Color("3d3f40"))
	# --- the middle step and the podium: membrane, parapet on the open sides, a few units
	membrane(TOP_V, MID_V, MID_Y)
	parapet(TOP_V, MID_V, MID_Y, false, true)
	for u in [10.0, 40.0]: hvac(u, 37.0, MID_Y, 3.0, 2.0)
	box(23.0, 27.0, 34.0, 37.5, MID_Y, 0.0, 2.6, walls, true)
	membrane(MID_V, LOW_V, LOW_Y)
	parapet(MID_V, LOW_V, LOW_Y, false, true)
	for u in [8.0, 16.0, 34.0, 42.0]:
		box(u - 1.8, u + 1.8, 47.4, 48.6, LOW_Y, 0.0, 0.62, wood, true, soil)
		for k in [-1.1, 0.0, 1.1]: blob(u + k, 48.0, LOW_Y + 0.75, 0.55, leaf)
	hvac(25.4, 45.0, LOW_Y, 3.0, 2.0)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "falls_tower_roof"
	mi.mesh = mesh
	mi.material_override = mat
	mi.visibility_range_end = 900.0
	parent.add_child(mi)
	var lamp := MeshInstance3D.new()  # the aviation light glows (a small emissive bead over the antenna)
	lamp.name = "falls_tower_beacon"
	var s := SphereMesh.new()
	s.radius = 0.22
	s.height = 0.44
	s.radial_segments = 8
	s.rings = 4
	lamp.mesh = s
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color("ff3b2f")
	lm.emission_enabled = true
	lm.emission = Color("ff3b2f")
	lm.emission_energy_multiplier = 3.0
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.material_override = lm
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.position = p(11.8, 4.0, TOP_Y + 10.0)
	parent.add_child(lamp)
	var body := StaticBody3D.new()
	body.name = "falls_tower_roof_collision"
	for sh in shapes:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = sh[1]
		cs.shape = b
		cs.transform = sh[0]
		body.add_child(cs)
	parent.add_child(body)

static func build(parent: Node3D) -> void:
	new().build_into(parent)
