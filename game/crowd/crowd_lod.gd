# Far crowd LOD meshes (PS2-style, ~150-300 tris each), built once at load: a walking person, a rider on a bicycle and a
# dog. Regions, limb pivots and the sway are described in crowd_lod.gdshader. Models face -Z, feet at y = 0.
extends RefCounted

const SHADER = preload("res://crowd/crowd_lod.gdshader")

# limb: 0 rigid, +-1 legs, +-2 arms (swing sign); pv = pivot (y, z) of the swing
static func _v(st: SurfaceTool, p: Vector3, n: Vector3, region: float, limb: float, pv: Vector2):
	st.set_normal(n)
	st.set_uv(Vector2(region, pv.y))
	st.set_uv2(Vector2(limb, pv.x))
	st.add_vertex(p)

# Godot's front face is clockwise: orient every triangle outward from `ctr` (the primitive's middle), normal outward.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, region: float, limb: float, pv: Vector2, ctr: Vector3):
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0 - ctr) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	# (a, b, c) is now counter-clockwise seen from outside: emit clockwise
	_v(st, a, n, region, limb, pv)
	_v(st, c, n, region, limb, pv)
	_v(st, b, n, region, limb, pv)

# Tapered n-gon prism from a to b (radii ra at a, rb at b, x stretch sx for flattened torsos).
static func seg(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, region: float, limb := 0.0, pv := Vector2.ZERO, sx := 1.0):
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.RIGHT if absf(ax.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP).normalized()
	var w := ax.cross(u).normalized()
	var mid := (a + b) * 0.5
	var ring_a := []
	var ring_b := []
	for k in sides:
		var t := TAU * (k + 0.5) / sides
		var d := u * cos(t) + w * sin(t)
		d = d.x * Vector3.RIGHT * sx + (d - Vector3.RIGHT * d.x) if sx != 1.0 else d
		ring_a.append(a + d * ra)
		ring_b.append(b + d * rb)
	for k in sides:
		var k2 := (k + 1) % sides
		_tri(st, ring_a[k], ring_b[k], ring_b[k2], region, limb, pv, mid)
		_tri(st, ring_a[k], ring_b[k2], ring_a[k2], region, limb, pv, mid)
		_tri(st, a, ring_a[k2], ring_a[k], region, limb, pv, mid)
		_tri(st, b, ring_b[k], ring_b[k2], region, limb, pv, mid)

static func box(st: SurfaceTool, c: Vector3, s: Vector3, region: float, limb := 0.0, pv := Vector2.ZERO, top_scale := 1.0):
	var h := s * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		var sc := top_scale if (i & 2) else 1.0
		p.append(c + Vector3(h.x * (1 if i & 1 else -1) * sc, h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1) * sc))
	for f in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		_tri(st, p[f[0]], p[f[1]], p[f[2]], region, limb, pv, c)
		_tri(st, p[f[0]], p[f[2]], p[f[3]], region, limb, pv, c)

static func _finish(st: SurfaceTool) -> ArrayMesh:
	return st.commit()

# ~190 tris. Left/right leg swing opposite, arms opposite their leg.
static func person() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sgn in [1.0, -1.0]:
		var x: float = 0.09 * sgn
		var lp := Vector2(0.92, 0.0)
		seg(st, Vector3(x, 0.94, 0), Vector3(x, 0.09, 0), 0.085, 0.055, 5, 1.0, sgn, lp)
		box(st, Vector3(x, 0.045, -0.05), Vector3(0.10, 0.09, 0.27), 4.0, sgn, lp)
		var ap := Vector2(1.40, 0.0)
		var ax: float = 0.235 * sgn
		seg(st, Vector3(ax, 1.42, 0), Vector3(ax * 1.05, 1.12, 0), 0.055, 0.045, 5, 0.0, -2.0 * sgn, ap)
		seg(st, Vector3(ax * 1.05, 1.12, 0), Vector3(ax * 1.08, 0.80, -0.02), 0.042, 0.034, 5, 2.0, -2.0 * sgn, ap)
	box(st, Vector3(0, 0.93, 0), Vector3(0.34, 0.20, 0.21), 1.0)                # hips
	box(st, Vector3(0, 1.20, 0), Vector3(0.38, 0.40, 0.21), 0.0, 0.0, Vector2.ZERO, 1.12)  # chest, wider at the shoulders
	box(st, Vector3(0, 1.47, 0), Vector3(0.08, 0.07, 0.08), 2.0)                # neck
	box(st, Vector3(0, 1.62, 0), Vector3(0.17, 0.21, 0.20), 2.0)                # head
	box(st, Vector3(0, 1.72, 0.005), Vector3(0.19, 0.09, 0.22), 3.0)            # hair cap
	box(st, Vector3(0, 1.62, 0.09), Vector3(0.18, 0.20, 0.05), 3.0)             # hair back
	return _finish(st)

# ~300 tris: seated rider (hips at z 0) on a bicycle; pedalling legs, still arms.
static func rider() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hp := Vector2(1.0, 0.0)
	for sgn in [1.0, -1.0]:
		var x: float = 0.10 * sgn
		seg(st, Vector3(x, 1.0, 0.0), Vector3(x, 0.74, -0.30), 0.085, 0.06, 5, 1.0, sgn, hp)
		seg(st, Vector3(x, 0.74, -0.30), Vector3(x, 0.38, -0.16), 0.06, 0.045, 5, 1.0, sgn, hp)
		box(st, Vector3(x, 0.34, -0.20), Vector3(0.10, 0.07, 0.26), 4.0, sgn, hp)
		seg(st, Vector3(0.22 * sgn, 1.40, -0.26), Vector3(0.22 * sgn, 1.05, -0.60), 0.05, 0.04, 5, 0.0)
	seg(st, Vector3(0, 1.0, 0.02), Vector3(0, 1.40, -0.26), 0.12, 0.15, 6, 0.0, 0.0, Vector2.ZERO, 1.3)
	box(st, Vector3(0, 1.50, -0.30), Vector3(0.08, 0.07, 0.08), 2.0)
	box(st, Vector3(0, 1.64, -0.36), Vector3(0.17, 0.21, 0.20), 2.0)
	box(st, Vector3(0, 1.74, -0.35), Vector3(0.19, 0.10, 0.22), 5.0)            # helmet
	# bicycle: two dark discs (8-gon prisms), frame tubes, bars
	for zc in [-0.80, 0.62]:
		seg(st, Vector3(-0.025, 0.34, zc), Vector3(0.025, 0.34, zc), 0.34, 0.34, 8, 5.0)
	var f := 6.0
	seg(st, Vector3(0, 0.34, 0.62), Vector3(0, 0.32, -0.10), 0.022, 0.026, 4, f)
	seg(st, Vector3(0, 0.32, -0.10), Vector3(0, 0.90, -0.62), 0.022, 0.026, 4, f)
	seg(st, Vector3(0, 0.32, -0.10), Vector3(0, 0.98, 0.0), 0.02, 0.02, 4, f)
	seg(st, Vector3(0, 0.96, 0.02), Vector3(0, 0.90, -0.62), 0.02, 0.02, 4, f)
	seg(st, Vector3(0, 0.90, -0.62), Vector3(0, 0.34, -0.80), 0.02, 0.02, 4, f)
	box(st, Vector3(0, 0.99, 0.02), Vector3(0.12, 0.05, 0.24), 5.0)
	box(st, Vector3(0, 1.06, -0.62), Vector3(0.50, 0.03, 0.03), 5.0)
	return _finish(st)

# ~130 tris.
static func dog() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx in [1.0, -1.0]:
		for zz in [-0.20, 0.22]:
			var swing: float = sx * (1.0 if zz < 0 else -1.0)  # diagonal pairs
			seg(st, Vector3(0.075 * sx, 0.34, zz), Vector3(0.075 * sx, 0.02, zz), 0.035, 0.025, 4, 0.0, swing, Vector2(0.34, zz))
	box(st, Vector3(0, 0.43, 0.0), Vector3(0.22, 0.24, 0.62), 0.0)
	box(st, Vector3(0, 0.56, -0.34), Vector3(0.15, 0.17, 0.18), 0.0)
	box(st, Vector3(0, 0.53, -0.47), Vector3(0.09, 0.08, 0.10), 5.0)
	box(st, Vector3(0.06, 0.68, -0.32), Vector3(0.04, 0.09, 0.05), 5.0)
	box(st, Vector3(-0.06, 0.68, -0.32), Vector3(0.04, 0.09, 0.05), 5.0)
	seg(st, Vector3(0, 0.50, 0.30), Vector3(0, 0.66, 0.44), 0.025, 0.015, 4, 0.0)
	return _finish(st)

static func material(leg: float, arm: float, rate: float, fixed_rate := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("leg_amp", leg)
	m.set_shader_parameter("arm_amp", arm)
	m.set_shader_parameter("rate", rate)
	m.set_shader_parameter("fixed_rate", fixed_rate)
	return m

# {mesh, material} per far kind
static func kinds() -> Dictionary:
	return {"walk": [person(), material(0.65, 0.55, 4.6)], "bike": [rider(), material(0.5, 0.0, 1.0, 9.0)], "dog": [dog(), material(0.6, 0.0, 6.0)]}
