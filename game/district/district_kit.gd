extends RefCounted
# b36 DISTRICT kit: cheap low-poly meshes for the Falls Park Conference District (docs/CHECKPOINT-b36-district.md).
# Everything is built from district.json numbers at runtime, so the massing stays easy to adjust: a building is a few
# boxes with the facade shader (district_facade.gdshader: window grid + night windows) plus vertex-coloured details and
# glow parts (district_glow.gdshader: lit by the global `night`). Props: the lot (asphalt, stalls, light poles, pay
# kiosks, the "Future home" sign), construction (cranes, an excavator, hoarding, the "Lot closed" sign, dust), and the park
# (draped lawns and paths, benches, park lamps, the Reedy overlook; its trees are the city's: district_view.gd city_tree).
# All functions are static; `gy` is a Callable(Vector2 world xz) -> float ground height.
const FACADE := preload("res://district/district_facade.gdshader")
const GLOW := preload("res://district/district_glow.gdshader")

static var _mats := {}

# --- materials -------------------------------------------------------------------------------------------------------
# The colours of this file and the view are written as they should look (sRGB). Godot takes vertex colours for linear ones
# unless told, and then they come out washed out: pale mint lawns, a white plaza, cedar soffits the colour of paper.
static func vc_mat(rough := 0.8) -> StandardMaterial3D:
	var k := "vc_%.2f" % rough
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[k] = m
	return m

static func glow_mat(col := Color(1.0, 0.72, 0.4), energy := 1.4, day_floor := 0.0) -> ShaderMaterial:
	var k := "glow_%s_%.2f_%.2f" % [col.to_html(), energy, day_floor]
	if _mats.has(k): return _mats[k]
	var m := ShaderMaterial.new()
	m.shader = GLOW
	m.set_shader_parameter("glow", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("day_floor", day_floor)
	_mats[k] = m
	return m

static func facade_mat(spec: Dictionary, style := "facade") -> ShaderMaterial:
	var k := "fac_%s_%s" % [str(spec.get("id", "")), style]
	if _mats.has(k): return _mats[k]
	var m := ShaderMaterial.new()
	m.shader = FACADE
	var win: Array = spec.get("win", [3.0, 3.4])
	m.set_shader_parameter("glass_col", Color(str(spec.get("glass", "2b3c48"))))
	m.set_shader_parameter("trim_col", Color(str(spec.get("accent", "e8e2d6"))).lerp(Color.WHITE, 0.35))
	m.set_shader_parameter("lit_share", float(spec.get("lit", 0.6)))
	match style:
		"curtain":  # glass bands: tall panes, thin mullions, lit lobbies
			m.set_shader_parameter("win_size", Vector2(float(win[0]), 3.8))
			m.set_shader_parameter("pane_frac", Vector2(0.9, 0.84))
			m.set_shader_parameter("ground_h", 0.0)
		"stone":    # limestone: tall slit windows, sparse
			m.set_shader_parameter("win_size", Vector2(6.0, 5.5))
			m.set_shader_parameter("pane_frac", Vector2(0.2, 0.62))
			m.set_shader_parameter("ground_h", 0.0)
			m.set_shader_parameter("lit_share", 0.35)
		_:
			m.set_shader_parameter("win_size", Vector2(float(win[0]), float(win[1])))
			m.set_shader_parameter("pane_frac", Vector2(0.56, 0.6) if str(spec.get("kind", "")) == "residential" else Vector2(0.7, 0.66))
			m.set_shader_parameter("ground_h", 4.2 if str(spec.get("kind", "")) == "residential" else 5.0)
	_mats[k] = m
	return m

static func ghost_mat(ok: bool) -> StandardMaterial3D:
	var k := "ghost_%s" % ok
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.95, 0.62, 0.42) if ok else Color(1.0, 0.5, 0.38, 0.42)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[k] = m
	return m

static func flat_mat(col: Color, alpha := 1.0, unshaded := false) -> StandardMaterial3D:
	var k := "flat_%s_%.2f_%s" % [col.to_html(), alpha, unshaded]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[k] = m
	return m

# --- mesh building -----------------------------------------------------------------------------------------------------
# A facade mass: a box whose walls carry UV = (m along, m above `h0`), UV2 = (seed, mass height).
static func facade_box(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color, seed: float, h0 := 0.0, top := true):
	var hx := sz.x * 0.5
	var hz := sz.z * 0.5
	var y0 := c.y
	var y1 := c.y + sz.y
	var corners := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var H := sz.y + h0
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var d := b - a
		var n := Vector3(d.y, 0, -d.x).normalized()
		if n.dot(Vector3(a.x + b.x, 0, a.y + b.y)) < 0.0: n = -n
		var L := d.length()
		var p := [Vector3(c.x + a.x, y0, c.z + a.y), Vector3(c.x + b.x, y0, c.z + b.y), Vector3(c.x + b.x, y1, c.z + b.y), Vector3(c.x + a.x, y1, c.z + a.y)]
		var uv := [Vector2(0, h0), Vector2(L, h0), Vector2(L, H), Vector2(0, H)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(seed, H))
			st.add_vertex(p[k])
	if top:
		var q := [Vector3(c.x - hx, y1, c.z - hz), Vector3(c.x + hx, y1, c.z - hz), Vector3(c.x + hx, y1, c.z + hz), Vector3(c.x - hx, y1, c.z + hz)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_color(col)
			st.set_uv(Vector2(q[k].x, q[k].z))
			st.set_uv2(Vector2(seed, H))
			st.add_vertex(q[k])

# A plain vertex-coloured box (alpha 1 = glows at night with glow_mat; use vc_mat for no glow).
static func box(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color, basis := Basis.IDENTITY):
	var h := sz * 0.5
	var faces := [[Vector3.UP, [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3.DOWN, [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]],
		[Vector3.RIGHT, [Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1)]],
		[Vector3.LEFT, [Vector3(-1, -1, 1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1)]],
		[Vector3.BACK, [Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1)]],
		[Vector3.FORWARD, [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]]]
	for f in faces:
		var n: Vector3 = basis * f[0]
		var q: Array = f[1]
		for k in [0, 1, 2, 0, 2, 3]:
			var v: Vector3 = q[k]
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(c + basis * Vector3(v.x * h.x, v.y * h.y, v.z * h.z))

# The same box with planed edges, for whatever stands near enough to touch.
static func soft(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color, basis := Basis.IDENTITY):
	preload("res://content/ride_props.gd")._box(st, sz, c, col, basis.get_euler())

# A cylinder-ish prism (n sides) along +y.
static func prism(st: SurfaceTool, c: Vector3, r: float, h: float, col: Color, n := 6, r_top := -1.0):
	if r_top < 0.0: r_top = r
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var p := [c + d0 * r, c + d1 * r, c + d1 * r_top + Vector3.UP * h, c + d0 * r_top + Vector3.UP * h]
		var nm := (d0 + d1).normalized()
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nm)
			st.set_color(col)
			st.add_vertex(p[k])
		for k in [[c + Vector3.UP * h, p[3], p[2]]]:
			for v in k:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.add_vertex(v)

# A low-poly blob (an octahedron squashed and subdivided once): tree crowns, dust puffs, bushes.
static func blob(st: SurfaceTool, c: Vector3, r: Vector3, col: Color):
	var v := [Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)]
	var tris := [[0, 1, 2], [0, 2, 3], [0, 3, 4], [0, 4, 1], [5, 2, 1], [5, 3, 2], [5, 4, 3], [5, 1, 4]]
	for t in tris:
		var a: Vector3 = v[t[0]]
		var b: Vector3 = v[t[1]]
		var cc: Vector3 = v[t[2]]
		var ab := (a + b).normalized()
		var bc := (b + cc).normalized()
		var ca := (cc + a).normalized()
		for tri in [[a, ab, ca], [ab, b, bc], [ca, bc, cc], [ab, bc, ca]]:
			var nrm: Vector3 = ((tri[0] + tri[1] + tri[2]) / 3.0).normalized()
			for p in tri:
				st.set_normal(nrm)
				st.set_color(col.darkened(0.12 * (1.0 - nrm.y) * 0.5))
				st.add_vertex(c + Vector3(p.x * r.x, p.y * r.y, p.z * r.z))

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func mesh_node(st: SurfaceTool, mat: Material, label := "mesh", shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# A grid draped on the ground over a local rect (x0, z0, x1, z1) of `xf` (the site frame); colour per cell callable.
static func drape_rect(st: SurfaceTool, xf: Transform3D, rect: Array, gy: Callable, lift: float, col: Color, cell := 4.0, uv_scale := 0.25):
	var x0 := float(rect[0])
	var z0 := float(rect[1])
	var x1 := float(rect[2])
	var z1 := float(rect[3])
	var nx := maxi(1, ceili((x1 - x0) / cell))
	var nz := maxi(1, ceili((z1 - z0) / cell))
	var pts := []
	for j in nz + 1:
		var row := []
		for i in nx + 1:
			var l := Vector3(lerpf(x0, x1, float(i) / nx), 0, lerpf(z0, z1, float(j) / nz))
			var w := xf * l
			w.y = float(gy.call(Vector2(w.x, w.z))) + lift
			row.append(w)
		pts.append(row)
	for j in nz:
		for i in nx:
			var q := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
			var n: Vector3 = ((q[1] - q[0]).cross(q[3] - q[0])).normalized()
			if n.y < 0.0: n = -n
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n)
				st.set_color(col)
				st.set_uv(Vector2(q[k].x, q[k].z) * uv_scale)
				st.add_vertex(q[k])

# A world-space polygon draped (fan from the centroid, edges subdivided); fine for convex-ish lot rings.
static func drape_poly(st: SurfaceTool, ring: PackedVector2Array, gy: Callable, lift: float, col: Color, seg := 6.0):
	var c := Vector2.ZERO
	for p in ring: c += p
	c /= maxf(1.0, ring.size())
	var tris := Geometry2D.triangulate_polygon(ring)
	if tris.is_empty(): return
	for t in range(0, tris.size(), 3):
		var a := ring[tris[t]]
		var b := ring[tris[t + 1]]
		var d := ring[tris[t + 2]]
		_drape_tri(st, a, b, d, gy, lift, col, seg)

static func _drape_tri(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, gy: Callable, lift: float, col: Color, seg: float):
	var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
	if longest > seg * 2.0:
		var ab := (a + b) * 0.5
		var bc := (b + c) * 0.5
		var ca := (c + a) * 0.5
		_drape_tri(st, a, ab, ca, gy, lift, col, seg)
		_drape_tri(st, ab, b, bc, gy, lift, col, seg)
		_drape_tri(st, ca, bc, c, gy, lift, col, seg)
		_drape_tri(st, ab, bc, ca, gy, lift, col, seg)
		return
	for p in [a, b, c]:
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.set_uv(p * 0.25)
		st.add_vertex(Vector3(p.x, float(gy.call(p)) + lift, p.y))

# A draped ribbon along world points (paths, stall lines).
static func ribbon(st: SurfaceTool, pts: Array, width: float, gy: Callable, lift: float, col: Color, step := 3.0):
	var dense := []
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			dense.append(a.lerp(b, float(k) / n))
	dense.append(pts[-1])
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for i in dense.size():
		var p: Vector2 = dense[i]
		var d: Vector2 = (dense[mini(i + 1, dense.size() - 1)] - dense[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-d.y, d.x) * width * 0.5
		var l := Vector3(p.x + side.x, 0, p.y + side.y)
		var r := Vector3(p.x - side.x, 0, p.y - side.y)
		l.y = float(gy.call(Vector2(l.x, l.z))) + lift
		r.y = float(gy.call(Vector2(r.x, r.z))) + lift
		if i > 0:
			for v in [prev_l, prev_r, r, prev_l, r, l]:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.set_uv(Vector2(v.x, v.z) * 0.3)
				st.add_vertex(v)
		prev_l = l
		prev_r = r

# --- buildings ----------------------------------------------------------------------------------------------------------
# --- buildings (data-driven parts, district.json) ---------------------------------------------------------------------
# A building's parts are in absolute site-frame coordinates (u, v); the node's origin is the pad (u, v) at ground, its
# basis the site frame (local X = u, local Z = v). Part types:
#   glass / curtain / stone / facade  an extruded footprint ("rect" or "pts", optional "round" corner radius) between y[0]
#                                     and y[1] in that facade style
#   terrace / roof   a cantilevered slab at y, grown outward by "grow" m: pale paving on top, cedar-tone underside, a
#                    light fascia; terraces get a glass rail
#   cafe     a lit tenant frontage along "pts" (awning, warm glass, tables)   stair  a curved monumental stair
#   court    a garden courtyard   cornice  a capping slab   crown  a lit crown band and a roof
const CEDAR := Color("b07a4f")
const PAVER := Color("d9cfbd")
const FASCIA := Color("efe9dc")
const LIME := Color("d8ccb4")

static func _part_poly(p: Dictionary, pad: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if p.has("rect"):
		var r: Array = p.rect
		for q in [Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])]:
			out.append(q - pad)
	elif p.has("pts"):
		for q in p.pts:
			out.append(Vector2(float(q[0]), float(q[1])) - pad)
	if out.size() >= 3 and float(p.get("round", 0.0)) > 0.0:
		out = round_poly(out, float(p.round))
	return out

# Corner rounding: two passes of a fixed-distance corner cut (a cheap curve on every corner, long walls stay straight).
static func round_poly(pts: PackedVector2Array, r: float) -> PackedVector2Array:
	# only convex corners are cut (a cut at a concave corner would bulge into the neighbour's footprint)
	var cur := _orient_ccw(pts)
	for pass_i in 2:
		var rr := r if pass_i == 0 else r * 0.45
		var nxt := PackedVector2Array()
		var n := cur.size()
		for i in n:
			var prev := cur[(i - 1 + n) % n]
			var p := cur[i]
			var nx := cur[(i + 1) % n]
			var e1 := p - prev
			var e2 := nx - p
			if e1.cross(e2) <= 0.0:  # concave (or straight) in a counter-clockwise ring: keep the corner
				nxt.append(p)
				continue
			var k1 := minf(rr, e1.length() * 0.45)
			var k2 := minf(rr, e2.length() * 0.45)
			nxt.append(p - e1.normalized() * k1)
			nxt.append(p + e2.normalized() * k2)
		cur = nxt
	return cur

# Footprints (base parts only) in building-local u, v; placement, colliders and the ghost use these.
static func footprints(spec: Dictionary) -> Array:
	var pad := Vector2(float(spec.pad.u), float(spec.pad.v))
	var out := []
	for p in spec.get("parts", []):
		if str(p.t) in ["glass", "curtain", "stone", "facade"] and (p.get("y", [0, 0]) as Array)[0] <= 0.01:
			var poly := _part_poly(p, pad)
			if poly.size() >= 3: out.append(poly)
	return out

static func _orient_ccw(poly: PackedVector2Array) -> PackedVector2Array:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	if a < 0.0:
		var r := poly.duplicate()
		r.reverse()
		return r
	return poly

# Walls of an extruded polygon (local x = u, z = v), facade UVs, plus a top cap.
static func extrude(st: SurfaceTool, poly: PackedVector2Array, y0: float, y1: float, col: Color, seed: float, h0: float, top := true):
	var H := y1 - y0 + h0
	poly = _orient_ccw(poly)
	var along := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		var L := d.length()
		if L < 0.01: continue
		var n := Vector3(d.y, 0, -d.x).normalized()
		var q := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
		var uv := [Vector2(along, h0), Vector2(along + L, h0), Vector2(along + L, H), Vector2(along, H)]
		along = fmod(along + L, 997.0) if L < 1.5 else 0.0  # curves share one window run; straight walls restart
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(seed, H))
			st.add_vertex(q[k])
	if top:
		cap(st, poly, y1, col, Vector2(seed, H))

# uvs = false for the vertex-coloured detail meshes (boxes and prisms there carry no UVs; mixing them is an error)
static func cap(st: SurfaceTool, poly: PackedVector2Array, y: float, col: Color, uv2 := Vector2.ZERO, down := false, uvs := true):
	var tri := Geometry2D.triangulate_polygon(poly)
	if down: tri.reverse()
	for k in tri:
		st.set_normal(Vector3.DOWN if down else Vector3.UP)
		st.set_color(col)
		if uvs:
			st.set_uv(poly[k])
			st.set_uv2(uv2)
		st.add_vertex(Vector3(poly[k].x, y, poly[k].y))

static func _grow_poly(poly: PackedVector2Array, by: float) -> PackedVector2Array:
	if absf(by) < 0.01: return poly
	var g := Geometry2D.offset_polygon(_orient_ccw(poly), by, Geometry2D.JOIN_ROUND)
	if g.is_empty(): return poly
	var best: PackedVector2Array = g[0]
	for p in g:
		if p.size() > best.size(): best = p
	return best

static func building(spec: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "bld_" + str(spec.id)
	var pad := Vector2(float(spec.pad.u), float(spec.pad.v))
	var wall := Color(str(spec.get("wall", "d8d0c0")))
	var acc := Color(str(spec.get("accent", "b07a4f")))
	var seed := fposmod(float(absi(str(spec.id).hash()) % 997) / 997.0, 1.0)
	var fac := begin()   # punched windows
	var cur := begin()   # curtain wall / glass bands
	var sto := begin()   # limestone with slit windows
	var trim := begin()  # cosmetic trim has no collision
	var det := begin()   # vertex-coloured details (slabs, stairs, gardens)
	var glo := begin()   # night glow
	var rail := begin()  # glass rails
	var landing := Vector2.INF
	var landing_y := -INF
	for part in spec.get("parts", []):
		if part.t != "stair": continue
		landing = Vector2(part.center[0],part.center[1]) - pad + Vector2.from_angle(deg_to_rad(part.a1))*float(part.r)
		landing_y = float(part.rise)
	var plinth := 4.0  # the north block drops over six meters from Falls to Calvin
	for p in spec.get("parts", []):
		var t := str(p.t)
		var poly := _part_poly(p, pad)
		match t:
			"glass", "curtain", "stone", "facade":
				var y: Array = p.y
				var y0 := float(y[0])
				var y1 := float(y[1])
				if y0 <= 0.01: y0 = -plinth
				var st: SurfaceTool = {"glass": cur, "curtain": cur, "stone": sto, "facade": fac}[t]
				var col := LIME if t == "stone" else wall
				extrude(st, poly, y0, y1, col, seed + (0.37 if t == "stone" else 0.0), y0)
			"terrace", "roof", "cornice":
				var y := float(p.y)
				var g := _grow_poly(poly, float(p.get("grow", 0.4)))
				var conf := str(spec.get("kind", "")) == "conference"  # b37: the FPCC drawings' sweeping timber slabs
				var th := (1.0 if conf else 0.7) if t != "cornice" else 1.0
				var top_col := PAVER if t == "terrace" else (Color("8f908c") if t == "roof" else wall.darkened(0.2))
				if conf and t != "cornice": top_col = acc.lightened(0.3) if t == "terrace" else acc.lightened(0.12)
				if t != "cornice":  # the homes surround two open garden courts
					cap(det, g, y + th * 0.5, top_col, Vector2.ZERO, false, false)
					cap(det, g, y - th * 0.5, acc.darkened(0.04) if conf else CEDAR, Vector2.ZERO, true, false)
				_band(det, g, y - th * 0.5, y + th * 0.5, FASCIA if t != "cornice" else wall.darkened(0.15))
				if t == "terrace":
					var top := y + th*.5
					var gap := landing if is_equal_approx(top,landing_y) else Vector2.INF
					_terrace_rail(rail, det, g, top, gap)
					_band(det, _grow_poly(g, .035), y - th * .5, y - th * .5 + .16, CEDAR.darkened(.2))
					var ins := _grow_poly(poly, float(p.get("grow", 0.4)) * 0.5)
					_band(glo, ins, y - th * 0.5 - 0.05, y - th * 0.5, Color(1, 0.85, 0.65, 1))  # soffit downlights
				if t == "roof":
					var c := Vector2.ZERO
					for q in poly: c += q
					c /= maxf(1.0, poly.size())
					box(det, Vector3(c.x, y + 1.8, c.y), Vector3(8, 2.6, 5), Color("8d918f"))
			"cafe":
				var y: Array = p.get("y", [0, 5])
				var pts := []
				for q in poly: pts.append(q)
				for i in pts.size() - 1:
					var a: Vector2 = pts[i]
					var b: Vector2 = pts[i + 1]
					var d := (b - a).normalized()
					var o := Vector2(d.y, -d.x)  # outward is toward +v (the park) for these frontages
					if o.y < 0.0: o = -o
					var m := (a + b) * 0.5 + o * 1.6
					var bas := Basis(Vector3.UP, atan2(-d.y, d.x))
					var L := a.distance_to(b)
					# Thin cedar soffit, bronze fascia and pendant lamps. The actual
					# curved glass stays visible behind it, even with the lights on.
					box(det, Vector3(m.x, float(y[1])-.6, m.y), Vector3(L,.22,3.0), CEDAR, bas)
					var edge := m + o*1.5
					box(det, Vector3(edge.x,4.41,edge.y),Vector3(L,.42,.14), Color("285052"),bas)
					for k in maxi(1,int(L/2.6)):
						var q := a.lerp(b,(k+.5)/maxi(1,int(L/2.6))) + o*2.45
						prism(det, Vector3(q.x,3.83,q.y),.035,.5,Color("283a41"))
						prism(glo, Vector3(q.x,3.69,q.y),.17,.17,Color("ffdf99"),8,.11)
					var post := a.lerp(b,.07) + o*2.7
					box(det,Vector3(post.x,1.5,post.y),Vector3(.19,5.6,.19),Color("294049"),bas)
			"stair":
				var c := Vector2(float(p.center[0]), float(p.center[1])) - pad
				var r := float(p.r)
				var a0 := deg_to_rad(float(p.a0))
				var a1 := deg_to_rad(float(p.a1))
				var rise := float(p.rise)
				var w := float(p.get("width", 4.0))
				var n := 32
				for i in n:
					var a := lerpf(a0, a1, (i + 0.5) / n)
					var q := c + Vector2(cos(a), sin(a)) * r
					var h := rise * float(i + 1) / n
					var bas := Basis(Vector3.UP, -a)
					box(det, Vector3(q.x, h*.5-1.0,q.y), Vector3(w,h+2.0,(r+w*.5)*absf(a1-a0)/n+.02), LIME.darkened(.15 + .07 * (i%2)),bas)
					var outside := q + Vector2.from_angle(a)*(w*.5-.13)
					if i%3 == 0: prism(det,Vector3(outside.x,h-.04,outside.y),.045,1.05,Color("304049"))
					var slope := atan2(rise,(r+w*.5)*absf(a1-a0))
					box(det,Vector3(outside.x,h+1.0,outside.y),Vector3(.11,.1,(r+w*.5)*absf(a1-a0)/n/cos(slope)+.025),Color("304049"),bas*Basis(Vector3.RIGHT,slope))
			"court":
				var r: Array = p.rect
				var cc := (Vector2(r[0], r[1]) + Vector2(r[2], r[3])) * 0.5 - pad
				var sz := Vector2(r[2] - r[0], r[3] - r[1])
				box(det, Vector3(cc.x, 0.3, cc.y), Vector3(sz.x, 0.6, sz.y), Color("6f8f55"))
				for k in 3:
					blob(det, Vector3(cc.x - sz.x * 0.3 + k * sz.x * 0.3, 2.6, cc.y + (k - 1) * 2.0), Vector3(2.0, 2.0, 2.0), Color("5e8a45"))
					prism(det, Vector3(cc.x - sz.x * 0.3 + k * sz.x * 0.3, 0.6, cc.y + (k - 1) * 2.0), 0.15, 1.6, Color("5a4535"), 5)
			"crown":
				var y := float(p.y)
				cap(det, poly, y + 0.3, Color("8f908c"), Vector2.ZERO, false, false)
				_band(glo, poly, y - 1.4, y - 0.9, Color(1.0, 0.86, 0.66, 1.0))
				_band(det, poly, y - 0.9, y + 0.6, acc.lightened(0.2))
	_roof_and_bays(spec, pad, trim, glo)
	root.add_child(mesh_node(trim, vc_mat(), "trim", false))
	root.add_child(mesh_node(fac, facade_mat(spec, "facade"), "facade"))
	root.add_child(mesh_node(cur, facade_mat(spec, "curtain"), "curtain"))
	root.add_child(mesh_node(sto, facade_mat(spec, "stone"), "stone"))
	root.add_child(mesh_node(det, vc_mat(), "detail"))
	root.add_child(mesh_node(glo, glow_mat(Color(1.0, 0.8, 0.55), 1.6, 0.0), "glow", false))
	root.add_child(mesh_node(rail, flat_mat(Color(0.32, 0.55, 0.64), 0.35), "rails", false))
	for c in root.get_children():
		if c is MeshInstance3D and (c.mesh == null or c.mesh.get_surface_count() == 0):
			c.free()
	return root

# Keep projecting metalwork separate from the walkable terraces.
static func _roof_and_bays(spec: Dictionary, pad: Vector2, st: SurfaceTool, lights: SurfaceTool):
	var ink := Color("29404a")
	var h := float(spec.height)
	match str(spec.kind):
		"office":
			var rect: Array = spec.parts[0].rect
			var depth: float = rect[3]-rect[1]
			var half: float = (rect[2]-rect[0])*.5
			# Full-height bronze fins on the glazed ends, with a recessed lantern roof.
			for side in [-1,1]:
				for x in range(-int(half)+1,int(half),3):
					box(st,Vector3(x,(h-4)*.5+1,side*(depth*.5+.2)),Vector3(.24,h-6,.55),ink)
				for y in range(5,int(h)-5,4):
					box(st,Vector3(0,y,side*(depth*.5+.22)),Vector3(half*2+.6,.23,.72),Color("ae9271"))
			box(st,Vector3(0,h+1.4,0),Vector3(half*1.25,2.2,depth*.4),ink)
			for i in 5:
				box(st,Vector3(0,h+.65+i*.42,0),Vector3(half*1.31,.12,depth*.4+.36),Color("899799"))
		"residential":
			for side in [-1,1]:
				for k in 12:
					var x := 12.0+k*9.25-pad.x
					var z := (-46.5 if side < 0 else -12.0)-pad.y
					for floor_i in range(1,5):
						var y := 4.35 + 3.2*(floor_i-1)
						var at := Vector3(x,y,z+side*.44)
						box(st,at,Vector3(4.65,.22,1.0),FASCIA)
						box(st,at+Vector3(0,.95,side*.5),Vector3(4.65,.09,.09),ink)
						for post in 6:
							box(st,at+Vector3(-2.27+post*.91,.5,side*.5),Vector3(.075,.92,.07),ink)
		"conference":
			if str(spec.id) != "grand_ballroom": return
			# Clerestory monitors above the ballroom core and a screened service court.
			for i in 5:
				var c := Vector3(66-pad.x,21.50,14+i*9-pad.y)
				box(st,c,Vector3(31,1.05,3.6),ink)
				box(st,c+Vector3(0,.6,0),Vector3(31.6,.22,4.2),FASCIA)
				for k in 8:
					box(lights,c+Vector3((k-3.5)*3.8,0,1.82),Vector3(3.5,.63,.06),Color(.15,.28,.31,.38))
		"tower":
			var axis := Vector2(32.1,45.6).normalized()
			var frame := Basis(Vector3.UP, -axis.angle())
			for side in [-1,1]:
				for k in 12:
					var at: Vector2 = axis*((k-5.5)*4.55) + axis.orthogonal()*side*8.32
					box(st,Vector3(at.x,18.2,at.y),Vector3(.26,24,.5),CEDAR,frame)

# The park kiosk sits on a slope. Columns extend through the low edge,
# with the colonnade and seating on the walkable terrain around the counter.
static func park_pavilion(size: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "pavilion"
	var st := begin()
	var glow := begin()
	var ink := Color("224044")
	var h := size.y
	var w := size.x - 5.0
	var d := size.z - 6.0
	box(st,Vector3(0,(h-2.5)*.5,0),Vector3(w,h+2.5,d),Color("294857"))
	box(st,Vector3(0,h,0),Vector3(size.x+1,.44,size.z+1),CEDAR)
	box(st,Vector3(0,h+.26,0),Vector3(size.x+1.3,.18,size.z+1.3),ink)
	for i in 16:
		box(st,Vector3(0,h-.34,lerpf(-size.z*.5,size.z*.5,i/15.0)),Vector3(size.x+.6,.28,.16),CEDAR.darkened(.26))
	for side in [-1,1]:
		for z in [-1,1]:
			var q := Vector3(side*(size.x*.5-.45),0,z*(size.z*.5-.45))
			box(st,q+Vector3.UP*1.2,Vector3(.4,7,.4),LIME)
			box(st,q+Vector3.UP*3.7,Vector3(.56,.23,.56),ink)
		for axis in 2:
			var span := w if axis == 0 else d
			var wall := (d if axis == 0 else w)*.5
			var basis := Basis(Vector3.UP, axis*PI*.5 + (PI if side < 0 else 0.0))
			var count := 5 if axis == 0 else 7
			for i in count:
				var along := span*((i+.5)/count-.5)
				# Grade rises along both axes, from the northwest corner.
				var local := basis * Vector3(along,0,wall)
				var ledge := 1.12 + local.x * .05 + local.z * .06
				var mid := (3.85 + ledge) * .5
				box(glow,basis*Vector3(along,mid,wall+.06),Vector3(span/count-.13,3.85-ledge,.10),Color(.26,.47,.55,.55 if i%3 else .34),basis)
				box(st,basis*Vector3(along,ledge,wall+.22),Vector3(span/count,.18,.55),CEDAR,basis)
				for k in 5:
					var slat := along+span/count*(k-2)*.2
					box(st,basis*Vector3(slat,(ledge-2.1)*.5,wall+.04),Vector3(span/count*.17,ledge+2,.10),CEDAR.darkened(.18),basis)
			box(st,basis*Vector3(0,4.22,wall+.21),Vector3(span+.36,.74,.46),ink,basis)
			var sign := Label3D.new()
			sign.text = "R I V E R   C A F É"
			sign.font_size = 72
			sign.pixel_size = .007
			sign.modulate = Color("fff0c9")
			sign.outline_size = 0
			sign.transform = Transform3D(basis,basis*Vector3(0,4.22,wall+.46))
			sign.visibility_range_end = 105
			node.add_child(sign)
	node.add_child(mesh_node(st,vc_mat(),"cedar"))
	node.add_child(mesh_node(glow,glow_mat(Color("ffce82"),1.6),"windows",false))
	return node

# A vertical band (wall strip) round a polygon between y0 and y1.
static func _band(st: SurfaceTool, poly: PackedVector2Array, y0: float, y1: float, col: Color):
	poly = _orient_ccw(poly)
	for i in poly.size():
		_panel(st, poly[i], poly[(i + 1) % poly.size()], y0, y1, col)

static func _panel(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, col: Color):
	var d := b - a
	if d.length() < 0.01: return
	var n := Vector3(d.y, 0, -d.x).normalized()
	var q := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(q[k])

# Leave just the stair landing open. Glass, cap and posts all use the same panel ends.
static func _terrace_rail(rail: SurfaceTool, det: SurfaceTool, poly: PackedVector2Array, top: float, gap: Vector2):
	poly = _orient_ccw(poly)
	var posts := {}
	for j in poly.size():
		var a := poly[j]
		var b := poly[(j + 1) % poly.size()]
		var bays := maxi(1, ceili(a.distance_to(b) / 3.2))
		var start := a
		for k in range(1, bays + 1):
			var end := b if k == bays else a.lerp(b, float(k) / bays)
			if not gap.is_finite() or start.lerp(end, .5).distance_to(gap) >= 2.5:
				_panel(rail, start, end, top, top + 1.05, Color(.6, .75, .8))
				_panel(det, start, end, top + 1.0, top + 1.1, Color("3a4246"))
				posts[start] = true
				posts[end] = true
			start = end
	for q in posts:
		box(det, Vector3(q.x, top + .52, q.y), Vector3(.09, 1.05, .09), Color("37484d"))

# The ghost: the base footprints extruded to a third of the height (placement preview).
static func ghost(spec: Dictionary, ok: bool) -> MeshInstance3D:
	var st := begin()
	var h := float(spec.height) * 0.35
	for poly in footprints(spec):
		extrude(st, poly, 0.0, h, Color.WHITE, 0.0, 0.0)
	var mi := mesh_node(st, ghost_mat(ok), "ghost", false)
	return mi

static func footprint_bounds(spec: Dictionary) -> Rect2:
	var r := Rect2()
	var first := true
	for poly in footprints(spec):
		for q in poly:
			if first:
				r = Rect2(q, Vector2.ZERO)
				first = false
			else:
				r = r.expand(q)
	return r

# Scaffold cage that wraps a rising building.
static func scaffold(w: float, d: float, h: float) -> MeshInstance3D:
	var st := begin()
	var col := Color("c98a2e")
	var n := int(h / 4.0)
	for i in n + 1:
		var y := i * 4.0
		box(st, Vector3(0, y, -d * 0.5 - 0.6), Vector3(w + 1.4, 0.2, 0.2), col)
		box(st, Vector3(0, y, d * 0.5 + 0.6), Vector3(w + 1.4, 0.2, 0.2), col)
		box(st, Vector3(-w * 0.5 - 0.6, y, 0), Vector3(0.2, 0.2, d + 1.4), col)
		box(st, Vector3(w * 0.5 + 0.6, y, 0), Vector3(0.2, 0.2, d + 1.4), col)
	for x in [-0.5, 0.5]:
		for z in [-0.5, 0.5]:
			box(st, Vector3(x * (w + 1.2), h * 0.5, z * (d + 1.2)), Vector3(0.25, h, 0.25), col)
	return mesh_node(st, vc_mat(), "scaffold", false)

# A tower crane (mast, jib, counter-jib, cab, a hook line).
static func crane(height: float, jib: float) -> Node3D:
	var root := Node3D.new()
	root.name = "crane"
	var st := begin()
	soft(st, Vector3(0, -0.5, 0), Vector3(5, 1.0, 5), Color("9a9c9a"))
	root.add_child(mesh_node(st, vc_mat(), "foot"))
	root.add_child(_row("mast", int(round(height / 3.0)), Vector3(0, height, 0)))
	var top := Node3D.new()
	top.name = "slew"
	top.position.y = height
	top.add_child(machine("slew"))
	top.add_child(_row("jib", int(round(jib / 4.0)), Vector3(jib, 0, 0)))
	var s2 := begin()      # the stays of the jib, and the hook on its line
	for z in [-0.35, 0.35]: _beam(s2, Vector3(0, 6.9, 0), Vector3(jib * 0.62, 1.5, z * 0.2), 0.09, Color("34373b"))
	top.add_child(mesh_node(s2, vc_mat(), "stays"))
	var hook := machine("hook")
	hook.position = Vector3(jib * 0.7, -height * 0.5, 0)
	hook.scale = Vector3.ONE * 1.3
	var s3 := begin()
	for x in [-0.14, 0.14]: _beam(s3, Vector3(x, height * 0.5 / 1.3, 0), Vector3(x, 0, 0), 0.05, Color("34373b"))
	hook.add_child(mesh_node(s3, vc_mat(), "line", false))
	top.add_child(hook)
	var g := begin()
	box(g, Vector3(jib, 1.6, 0), Vector3(0.4, 0.4, 0.4), Color(1, 0.25, 0.2, 1))  # aviation light
	top.add_child(mesh_node(g, glow_mat(Color(1, 0.2, 0.15), 2.0, 0.25), "beacon", false))
	root.add_child(top)
	return root

# The machines are sculpted by tools/build_district_machines.gd (district/machines/*.res), painted with vertex colors.
static func machine(kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = kind
	mi.mesh = load("res://district/machines/%s.res" % kind)
	return mi

# The same piece `count` times in a row from the origin to `to`: a tower, a jib.
static func _row(kind: String, count: int, to: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = load("res://district/machines/%s.res" % kind)
	mm.instance_count = count
	var own: float = 3.0 if kind == "mast" else 4.0
	var long: Vector3 = Vector3.ONE + to.normalized().abs() * (to.length() / count / own - 1.0)
	for i in count: mm.set_instance_transform(i, Transform3D(Basis.from_scale(long), to * float(i) / count))
	var node := MultiMeshInstance3D.new()
	node.name = kind
	node.multimesh = mm
	return node

static func excavator() -> Node3D:
	var root := Node3D.new()
	root.name = "excavator"
	root.add_child(machine("digger"))
	var arm := Node3D.new()
	arm.name = "arm"
	arm.position = Vector3(0.6, 2.2, 1.0)
	arm.add_child(machine("digger_arm"))
	root.add_child(arm)
	return root

# "Lot closed for construction": an orange-and-white barricade sign on two A-frame legs (Bennett: no towing; the lot is
# already closed when the groundbreaking starts and drivers use the nearby garages).
static func closed_sign(lines: Array, w := 4.4) -> Node3D:
	var root := Node3D.new()
	root.name = "closed_sign"
	var st := begin()
	var leg := Color("e9e6df")
	for x in [-w * 0.4, w * 0.4]:
		for z in [-0.35, 0.35]:
			soft(st, Vector3(x, 0.95, z * 0.5), Vector3(0.1, 1.95, 0.1), leg, Basis(Vector3.RIGHT, -z * 0.5))
	for k in 2:  # two striped rails, orange and white (barricade tape colours)
		var y := 0.55 + k * 0.45
		var n := 8
		for i in n:
			soft(st, Vector3(-w * 0.5 + (i + 0.5) * w / n, y, 0.0), Vector3(w / n, 0.26, 0.05), Color("e8792b") if (i + k) % 2 == 0 else Color("f4f1ea"))
	soft(st, Vector3(0, 2.2, 0), Vector3(w, 1.3, 0.08), Color("d8611a"))
	soft(st, Vector3(0, 2.2, 0.045), Vector3(w - 0.2, 1.1, 0.01), Color("ef8a2a"))
	root.add_child(mesh_node(st, vc_mat(0.7), "board"))
	var g := begin()  # amber barricade lamps on the board corners
	for x in [-w * 0.46, w * 0.46]:
		prism(g, Vector3(x, 2.88, 0), 0.09, 0.16, Color(1.0, 0.7, 0.2), 6)
	root.add_child(mesh_node(g, glow_mat(Color(1.0, 0.62, 0.15), 2.0, 0.25), "lamps", false))
	for i in lines.size():
		var l := Label3D.new()
		l.text = str(lines[i]).to_upper() if i == 0 else str(lines[i])
		l.font_size = 56 if i == 0 else 44
		l.pixel_size = 0.0042 if i == 0 else 0.0036
		l.width = (w - 0.3) / l.pixel_size
		l.autowrap_mode = TextServer.AUTOWRAP_OFF  # one line each: the board is sized for them
		l.modulate = Color("1b1b1b")
		l.outline_size = 0
		l.position = Vector3(0, 2.4 - i * 0.42, 0.06)
		l.double_sided = false
		root.add_child(l)
	return root

static func light_pole(h := 9.0) -> Node3D:
	var root := Node3D.new()
	root.name = "pole"
	var st := begin()
	var g := Color("6d7377")
	prism(st, Vector3.ZERO, 0.32, 0.6, Color("9a9a96"), 14)
	prism(st, Vector3(0, 0.6, 0), 0.13, h - 0.6, g, 12, 0.09)
	soft(st, Vector3(0.9, h, 0), Vector3(1.9, 0.14, 0.18), g)
	soft(st, Vector3(-0.9, h, 0), Vector3(1.9, 0.14, 0.18), g)
	root.add_child(mesh_node(st, vc_mat(0.6), "pole"))
	var gl := begin()
	box(gl, Vector3(1.7, h - 0.12, 0), Vector3(0.9, 0.22, 0.45), Color(0.95, 0.95, 0.9, 1))
	box(gl, Vector3(-1.7, h - 0.12, 0), Vector3(0.9, 0.22, 0.45), Color(0.95, 0.95, 0.9, 1))
	root.add_child(mesh_node(gl, glow_mat(Color(1.0, 0.82, 0.6), 2.4), "heads", false))
	return root

static func pay_kiosk() -> Node3D:
	var root := Node3D.new()
	root.name = "kiosk"
	var st := begin()
	soft(st, Vector3(0, 0.2, 0), Vector3(0.9, 0.4, 0.7), Color("8b8f90"))
	soft(st, Vector3(0, 1.0, 0), Vector3(0.6, 1.6, 0.42), Color("2f5e8c"))
	soft(st, Vector3(0, 1.95, 0), Vector3(0.8, 0.12, 0.6), Color("27486a"))
	soft(st, Vector3(0, 2.4, 0), Vector3(0.08, 0.9, 0.08), Color("8b8f90"))
	root.add_child(mesh_node(st, vc_mat(0.5), "kiosk"))
	var g := begin()
	box(g, Vector3(0, 1.35, 0.22), Vector3(0.4, 0.3, 0.02), Color(0.6, 0.85, 1.0, 1))
	box(g, Vector3(0, 2.9, 0), Vector3(0.5, 0.5, 0.06), Color(1, 1, 1, 1))  # the P sign
	root.add_child(mesh_node(g, glow_mat(Color(0.7, 0.88, 1.0), 1.2, 0.3), "screen", false))
	var p := Label3D.new()
	p.text = "P"
	p.font_size = 64
	p.pixel_size = 0.006
	p.modulate = Color("2f5e8c")
	p.position = Vector3(0, 2.9, 0.05)
	p.outline_size = 0
	root.add_child(p)
	return root

static func sign_board(lines: Array, w := 5.6) -> Node3D:
	var root := Node3D.new()
	root.name = "future_sign"
	var st := begin()
	for x in [-w * 0.42, w * 0.42]:
		soft(st, Vector3(x, 1.1, 0), Vector3(0.16, 2.2, 0.16), Color("5b4a3a"))
	soft(st, Vector3(0, 2.5, 0), Vector3(w, 1.9, 0.12), Color("1f4b3f"))
	soft(st, Vector3(0, 2.5, 0.07), Vector3(w - 0.25, 1.65, 0.02), Color("f1ead8"))
	soft(st, Vector3(0, 1.45, 0.07), Vector3(w - 0.25, 0.18, 0.02), Color("c99a3b"))
	root.add_child(mesh_node(st, vc_mat(0.7), "board"))
	for i in lines.size():
		var l := Label3D.new()
		l.text = str(lines[i])
		l.font_size = 52 if i == 0 else 64
		l.pixel_size = 0.0055 if i == 0 else 0.0062
		l.width = (w - 0.4) / l.pixel_size
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.modulate = Color("1f4b3f")
		l.outline_size = 0
		l.position = Vector3(0, 2.95 - i * 0.7, 0.09)
		l.double_sided = false
		root.add_child(l)
	var back := Label3D.new()
	back.text = "City of Greenville"
	back.font_size = 48
	back.pixel_size = 0.006
	back.modulate = Color("f1ead8")
	back.outline_size = 0
	back.position = Vector3(0, 2.5, -0.07)
	back.rotation.y = PI
	root.add_child(back)
	return root

static func bench() -> MeshInstance3D:
	var st := begin()
	soft(st, Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.5), Color("8a6544"))
	soft(st, Vector3(0, 0.8, -0.24), Vector3(1.8, 0.4, 0.06), Color("8a6544"))
	for x in [-0.75, 0.75]:
		soft(st, Vector3(x, 0.22, 0), Vector3(0.08, 0.45, 0.45), Color("2f3436"))
	return mesh_node(st, vc_mat(), "bench")

static func park_lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "park_lamp"
	var st := begin()
	prism(st, Vector3.ZERO, 0.1, 3.6, Color("23302c"), 12, 0.07)
	soft(st, Vector3(0, 4.05, 0), Vector3(0.5, 0.12, 0.5), Color("23302c"))
	root.add_child(mesh_node(st, vc_mat(0.5), "post"))
	var g := begin()
	box(g, Vector3(0, 3.8, 0), Vector3(0.36, 0.42, 0.36), Color(1, 0.95, 0.85, 1))
	root.add_child(mesh_node(g, glow_mat(Color(1.0, 0.75, 0.45), 2.6), "lamp", false))
	return root

# The Reedy overlook: a timber deck on posts with a rail, facing local -Z (the view).
static func overlook(w: float, d: float, drop := 3.0) -> Node3D:
	var root := Node3D.new()
	root.name = "overlook"
	var st := begin()
	var wood := Color("9b7652")
	soft(st, Vector3(0, 0.1, 0), Vector3(w, 0.22, d), wood)
	for x in [-w * 0.45, 0.0, w * 0.45]:
		for z in [-d * 0.45, d * 0.45]:
			soft(st, Vector3(x, -drop * 0.5, z), Vector3(0.3, drop, 0.3), wood.darkened(0.3))
	for side in [[Vector3(0, 0.65, -d * 0.5), Vector3(w, 0.08, 0.1)], [Vector3(-w * 0.5, 0.65, 0), Vector3(0.1, 0.08, d)], [Vector3(w * 0.5, 0.65, 0), Vector3(0.1, 0.08, d)]]:
		soft(st, side[0], side[1], Color("2c3530"))
		soft(st, side[0] + Vector3(0, 0.45, 0), side[1], Color("2c3530"))
	for side in [-1,1]:
		for j in range(1,6):
			soft(st,Vector3(side*w*.5,.65,d*(j/5.0-.5)),Vector3(.09,1.1,.09),Color("2c3530"))
	for i in 9:
		soft(st, Vector3(-w * 0.5 + i * w / 8.0, 0.65, -d * 0.5), Vector3(0.08, 1.1, 0.08), Color("2c3530"))
	root.add_child(mesh_node(st, vc_mat(), "deck"))
	return root

static func ramp(w: float, d: float, spaces: int, driveway_height: Callable) -> Node3D:
	# A closed rolling gate at the foot of the garage approach. Its sill and
	# wing walls extend below grade, even on the downhill side of Calvin.
	var root := Node3D.new()
	root.name = "garage_ramp"
	var st := begin()
	var edge := -w * .5
	# Continue from the gate to the curb on Calvin, following the street's cross slope.
	drape_rect(st, Transform3D.IDENTITY, [edge, -d*.5, w*.5 + 14.0, d*.5], driveway_height, 0.0, Color("4a4b4c"), 1.0)
	for side in [-1.,1.]:
		box(st,Vector3(0,-.48,side*(d*.5+.2)),Vector3(w,2,.4),LIME)
		box(st,Vector3(edge,1.4,side*d*.5),Vector3(1.15,5,.74),LIME)
	box(st,Vector3(edge,1.25,0),Vector3(.6,4.5,d),Color("293940"))
	for i in 13: box(st,Vector3(edge+.32,i*.22,0),Vector3(.08,.055,d-.68),Color("516069"))
	box(st,Vector3(edge,3.32,0),Vector3(1.4,1.05,d+.9),Color("1f3e5a"))
	root.add_child(mesh_node(st, vc_mat(), "ramp"))
	var g := begin()
	box(g, Vector3(edge+.73,3.32,0),Vector3(.1,.8,d*.69), Color(1, 1, 1, 1))
	root.add_child(mesh_node(g, glow_mat(Color(0.6, 0.85, 1.0), 1.6, 0.4), "portal_light", false))
	var p := Label3D.new()
	p.text = "P  %s spaces" % preload("res://ui/units.gd").comma(spaces)
	p.font_size = 56
	p.pixel_size = 0.008
	p.modulate = Color("1f3e5a")
	p.outline_modulate = Color("f1ead8")
	p.outline_size = 10
	p.position = Vector3(edge+.82,3.32,0)
	p.rotation.y = PI * 0.5
	root.add_child(p)
	return root

static func skybridge(a: Vector3, b: Vector3, width: float) -> Node3D:
	var root := Node3D.new()
	root.name = "skybridge"
	var mid := (a + b) * 0.5
	var d := b - a
	var L := Vector2(d.x, d.z).length()
	root.position = mid
	root.rotation.y = atan2(-d.z, d.x)
	var st := begin()
	box(st, Vector3(0, 0, 0), Vector3(L, 0.6, width), Color("dad4c8"))
	box(st, Vector3(0, 3.6, 0), Vector3(L, 0.5, width + 0.3), Color("dad4c8"))
	for i in int(L / 3.0) + 1:
		box(st, Vector3(-L * 0.5 + i * 3.0, 1.8, width * 0.5), Vector3(0.15, 3.1, 0.1), Color("5d7f8c"))
		box(st, Vector3(-L * 0.5 + i * 3.0, 1.8, -width * 0.5), Vector3(0.15, 3.1, 0.1), Color("5d7f8c"))
	root.add_child(mesh_node(st, vc_mat(0.5), "frame"))
	var gl := begin()
	box(gl, Vector3(0, 1.8, 0), Vector3(L, 3.0, width - 0.1), Color(0.35, 0.5, 0.58, 1))
	var glass := mesh_node(gl, glow_mat(Color(1.0, 0.78, 0.5), 0.35), "glass", false)
	root.add_child(glass)
	root.set_meta("len", L)
	return root

# b38: the panels of one hoarding edge, as runs [k0, k1) of the n 3 m panels that stay up. A site gate (the entrance by the
# "Future home" sign, where the crew scenes play) takes out every panel whose middle is within gate_r of `gate`.
# `down`: xz -> bool, where the panels have been taken down again (the park's side, once its lawns are next)
static func hoarding_runs(a: Vector2, b: Vector2, gate := Vector2.INF, gate_r := 0.0, down := Callable()) -> Dictionary:
	var n := maxi(1, ceili(a.distance_to(b) / 3.0))
	var runs := []
	var start := -1
	for k in n:
		var mid := a.lerp(b, (float(k) + 0.5) / n)
		var open: bool = (gate.is_finite() and mid.distance_to(gate) < gate_r) or (down.is_valid() and down.call(mid))
		if open:
			if start >= 0: runs.append([start, k])
			start = -1
		elif start < 0: start = k
	if start >= 0: runs.append([start, n])
	return {"n": n, "runs": runs}

static func hoarding(pts: Array, gy: Callable, gate := Vector2.INF, gate_r := 0.0, down := Callable()) -> MeshInstance3D:
	# construction hoarding along world points: 2.4 m panels in the city's green with a cream band; b38: an open site
	# gate (no panels, a gate post at each end) where the crew scenes play
	var st := begin()
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var info := hoarding_runs(a, b, gate, gate_r, down)
		var n: int = info.n
		for run in info.runs:
			for k in range(run[0], run[1]):
				var p0 := a.lerp(b, float(k) / n)
				var p1 := a.lerp(b, float(k + 1) / n)
				var y0 := float(gy.call(p0))
				var y1 := float(gy.call(p1))
				for band in [[0.0, 2.0, Color("2d5a4a")], [2.0, 2.45, Color("efe5cf")]]:
					var q := [Vector3(p0.x, y0 + band[0], p0.y), Vector3(p1.x, y1 + band[0], p1.y), Vector3(p1.x, y1 + band[1], p1.y), Vector3(p0.x, y0 + band[1], p0.y)]
					var nn := Vector3(-(p1 - p0).y, 0, (p1 - p0).x).normalized()
					for kk in [0, 1, 2, 0, 2, 3]:
						st.set_normal(nn)
						st.set_color(band[2])
						st.add_vertex(q[kk])
			if gate.is_finite():  # a post where the fence meets the opening
				for kend in [run[0], run[1]]:
					var at: Vector2 = a.lerp(b, float(kend) / n)
					if at.distance_to(gate) < gate_r + 3.5 or (kend > 0 and kend < n):
						box(st, Vector3(at.x, float(gy.call(at)) + 1.5, at.y), Vector3(0.4, 3.0, 0.4), Color("e9a91c"))
	return mesh_node(st, vc_mat(), "hoarding", false)

static func dust(amount := 40, size := 2.2, col := Color(0.78, 0.7, 0.58, 0.55)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "dust"
	p.amount = amount
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.85
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = size
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -1.2, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 1.4
	p.scale_amount_max = 2.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.0))
	p.scale_amount_curve = curve
	var bm := SphereMesh.new()
	bm.radius = 0.6
	bm.height = 1.2
	bm.radial_segments = 6
	bm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	p.mesh = bm
	return p

# --- b37 demolition machines (Bennett: a wrecking ball, bulldozers, dump trucks; no towing) -------------------------------
# All face +Z locally, are cheap vertex-coloured meshes, and keep their moving part as a child node.
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color):
	var d := b - a
	box(st, (a + b) * 0.5, Vector3(t, t, d.length()), col, Basis.looking_at(d.normalized(), Vector3.RIGHT if absf(d.normalized().y) > .99 else Vector3.UP))

# A crawler crane with a lattice boom and a steel ball on a chain: child "swing" is the pivot at the boom tip (rotation.x > 0
# pulls the ball back, < 0 swings it forward). The ball hangs 12 m below the pivot and reaches about 13 m ahead of the machine.
static func wrecker() -> Node3D:
	var root := Node3D.new()
	root.name = "wrecker"
	root.add_child(machine("wrecker"))
	var swing := Node3D.new()
	swing.name = "swing"
	swing.position = Vector3(0, 14.5, 9.0)
	swing.add_child(machine("ball"))
	root.add_child(swing)
	return root

# A bulldozer: crawler tracks, a cab and a push blade (child "blade", the node to nod).
static func bulldozer() -> Node3D:
	var root := Node3D.new()
	root.name = "bulldozer"
	root.add_child(machine("dozer"))
	var blade := Node3D.new()
	blade.name = "blade"
	blade.position = Vector3(0, 0.7, 3.0)
	blade.add_child(machine("blade"))
	root.add_child(blade)
	return root

# A dump truck: cab, wheels and a tipping bed (child "bed", pivoting at the rear: rotation.x < 0 lifts the front of the bed).
static func dump_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "dump_truck"
	root.add_child(machine("truck"))
	var bed := Node3D.new()
	bed.name = "bed"
	bed.position = Vector3(0, 1.45, -3.8)
	bed.add_child(machine("bed"))
	root.add_child(bed)
	return root

