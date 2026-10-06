extends RefCounted
# b36 DISTRICT kit: cheap low-poly meshes for the Falls Park Conference District (docs/CHECKPOINT-b36-district.md).
# Everything is built from district.json numbers at runtime, so the massing stays easy to adjust: a building is a few
# boxes with the facade shader (district_facade.gdshader: window grid + night windows) plus vertex-coloured details and
# glow parts (district_glow.gdshader: lit by the global `night`). Props: the lot (asphalt, stalls, light poles, pay
# kiosks, the "Future home" sign), construction (cranes, an excavator, hoarding, the "Lot closed" sign, salvage bins, dust), and the park
# (draped lawns and paths, low-poly trees with seasonal leaves, benches, park lamps, the Reedy overlook).
# All functions are static; `gy` is a Callable(Vector2 world xz) -> float ground height.
const FACADE := preload("res://district/district_facade.gdshader")
const GLOW := preload("res://district/district_glow.gdshader")

static var _mats := {}

# --- materials -------------------------------------------------------------------------------------------------------
# srgb: the colours are authored in sRGB (the park ground: lawns, stripes, shrubs). Without it Godot reads vertex colours
# as linear and they come out washed out (the b36 lawns read as pale mint mats next to the terrain grass).
static func vc_mat(rough := 0.8, srgb := false) -> StandardMaterial3D:
	var k := "vc_%.2f_%s" % [rough, srgb]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = srgb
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
	var c := Vector2.ZERO
	for q in poly: c += q
	c /= maxf(1.0, poly.size())
	var along := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		var L := d.length()
		if L < 0.01: continue
		var n := Vector3(d.y, 0, -d.x).normalized()
		var mid := (a + b) * 0.5 - c
		if n.dot(Vector3(mid.x, 0, mid.y)) < 0.0: n = -n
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
	var det := begin()   # vertex-coloured details (slabs, stairs, gardens)
	var glo := begin()   # night glow
	var rail := begin()  # glass rails
	var plinth := 2.5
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
				extrude(st, poly, y0, y1, col, seed + (0.37 if t == "stone" else 0.0), y0 if y0 < 0.0 else y0)
			"terrace", "roof", "cornice":
				var y := float(p.y)
				var g := _grow_poly(poly, float(p.get("grow", 0.4)))
				var conf := str(spec.get("kind", "")) == "conference"  # b37: the FPCC drawings' sweeping timber slabs
				var th := (1.0 if conf else 0.7) if t != "cornice" else 1.0
				var top_col := PAVER if t == "terrace" else (Color("8f908c") if t == "roof" else wall.darkened(0.2))
				if conf and t != "cornice": top_col = acc.lightened(0.3) if t == "terrace" else acc.lightened(0.12)
				cap(det, g, y + th * 0.5, top_col, Vector2.ZERO, false, false)
				cap(det, g, y - th * 0.5, (acc.darkened(0.04) if conf else CEDAR) if t != "cornice" else wall.darkened(0.3), Vector2.ZERO, true, false)
				_band(det, g, y - th * 0.5, y + th * 0.5, FASCIA if t != "cornice" else wall.darkened(0.15))
				if t == "terrace":
					_band(rail, g, y + th * 0.5, y + th * 0.5 + 1.05, Color(0.6, 0.75, 0.8))
					_band(det, g, y + th * 0.5 + 1.0, y + th * 0.5 + 1.1, Color("3a4246"))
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
					box(det, Vector3(m.x, float(y[1]) - 0.6, m.y), Vector3(L, 0.25, 3.0), CEDAR, bas)
					box(glo, Vector3(m.x - o.x * 1.4, 2.2, m.y - o.y * 1.4), Vector3(L * 0.95, 2.8, 0.1), Color(1, 0.8, 0.55, 1), bas)
					for k in int(L / 4.0):
						var tq := a.lerp(b, (k + 0.5) / maxf(1.0, int(L / 4.0))) + o * 4.5
						prism(det, Vector3(tq.x, 0, tq.y), 0.05, 0.75, Color("2f3436"), 5)
						prism(det, Vector3(tq.x, 0.75, tq.y), 0.45, 0.05, Color("e9e4d8"), 8)
						prism(det, Vector3(tq.x, 0.8, tq.y), 0.03, 1.6, Color("2f3436"), 4)
						blob(det, Vector3(tq.x, 2.5, tq.y), Vector3(1.0, 0.25, 1.0), Color("f1ead8"))  # umbrella
			"stair":
				var c := Vector2(float(p.center[0]), float(p.center[1])) - pad
				var r := float(p.r)
				var a0 := deg_to_rad(float(p.a0))
				var a1 := deg_to_rad(float(p.a1))
				var rise := float(p.rise)
				var w := float(p.get("width", 4.0))
				var n := 14
				for i in n:
					var a := lerpf(a0, a1, (i + 0.5) / n)
					var q := c + Vector2(cos(a), sin(a)) * r
					var h := rise * float(i + 1) / n
					var bas := Basis(Vector3.UP, -a)
					box(det, Vector3(q.x, h * 0.5 - 0.25, q.y), Vector3(w, h + 0.5, r * absf(a1 - a0) / n + 0.1), LIME.darkened(0.04 * (i % 2)), bas)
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
	root.add_child(mesh_node(fac, facade_mat(spec, "facade"), "facade"))
	root.add_child(mesh_node(cur, facade_mat(spec, "curtain"), "curtain"))
	root.add_child(mesh_node(sto, facade_mat(spec, "stone"), "stone"))
	root.add_child(mesh_node(det, vc_mat(), "detail"))
	root.add_child(mesh_node(glo, glow_mat(Color(1.0, 0.8, 0.55), 1.6, 0.0), "glow", false))
	root.add_child(mesh_node(rail, flat_mat(Color(0.62, 0.78, 0.84), 0.45), "rails", false))
	for c in root.get_children():
		if c is MeshInstance3D and (c.mesh == null or c.mesh.get_surface_count() == 0):
			c.free()
	return root

# A vertical band (wall strip) round a polygon between y0 and y1.
static func _band(st: SurfaceTool, poly: PackedVector2Array, y0: float, y1: float, col: Color):
	var c := Vector2.ZERO
	for q in poly: c += q
	c /= maxf(1.0, poly.size())
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := b - a
		if d.length() < 0.01: continue
		var n := Vector3(d.y, 0, -d.x).normalized()
		var mid := (a + b) * 0.5 - c
		if n.dot(Vector3(mid.x, 0, mid.y)) < 0.0: n = -n
		var q := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(q[k])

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
	var y := Color("e3b51f")
	var dk := Color("3b3d3f")
	box(st, Vector3(0, height * 0.5, 0), Vector3(1.6, height, 1.6), y)
	for i in int(height / 3.0):
		box(st, Vector3(0, i * 3.0 + 1.5, 0), Vector3(1.75, 0.15, 1.75), y.darkened(0.25))
	box(st, Vector3(0, -0.5, 0), Vector3(5, 1.0, 5), dk)
	var top := Node3D.new()
	top.name = "slew"
	top.position.y = height
	var s2 := begin()
	box(s2, Vector3(jib * 0.5, 0.8, 0), Vector3(jib, 1.0, 1.1), y)
	box(s2, Vector3(-6, 0.8, 0), Vector3(12, 1.0, 1.4), y)
	box(s2, Vector3(-10.5, 0.0, 0), Vector3(3, 2.2, 2.4), dk)  # counterweight
	box(s2, Vector3(0, 4.0, 0), Vector3(0.8, 6.0, 0.8), y)  # the A-frame peak
	box(s2, Vector3(1.6, -0.6, 1.2), Vector3(2.2, 2.0, 2.0), Color("eeeeea"))  # cab
	box(s2, Vector3(jib * 0.7, -height * 0.25, 0), Vector3(0.12, height * 0.5, 0.12), dk)  # hook line
	box(s2, Vector3(jib * 0.7, -height * 0.5, 0), Vector3(0.9, 0.7, 0.9), Color("c4382b"))
	top.add_child(mesh_node(s2, vc_mat(), "jib"))
	var g := begin()
	box(g, Vector3(jib, 1.6, 0), Vector3(0.4, 0.4, 0.4), Color(1, 0.25, 0.2, 1))  # aviation light
	top.add_child(mesh_node(g, glow_mat(Color(1, 0.2, 0.15), 2.0, 0.25), "beacon", false))
	root.add_child(mesh_node(st, vc_mat(), "mast"))
	root.add_child(top)
	return root

static func excavator() -> Node3D:
	var root := Node3D.new()
	root.name = "excavator"
	var st := begin()
	var y := Color("e9a91c")
	var dk := Color("2f3133")
	box(st, Vector3(0, 0.5, 0), Vector3(3.2, 1.0, 4.4), dk)
	box(st, Vector3(0, 1.7, -0.3), Vector3(2.8, 1.4, 3.0), y)
	box(st, Vector3(-0.6, 2.9, 0.4), Vector3(1.2, 1.2, 1.4), Color("cfe1ea"))
	root.add_child(mesh_node(st, vc_mat(), "body"))
	var arm := Node3D.new()
	arm.name = "arm"
	arm.position = Vector3(0.6, 2.2, 1.0)
	var a := begin()
	box(a, Vector3(0, 1.4, 2.0), Vector3(0.6, 0.6, 4.6), y, Basis(Vector3.RIGHT, -0.5))
	box(a, Vector3(0, 0.6, 4.6), Vector3(0.5, 3.0, 0.5), y)
	box(a, Vector3(0, -1.0, 4.9), Vector3(1.2, 0.9, 1.0), dk)
	arm.add_child(mesh_node(a, vc_mat(), "boom"))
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
			box(st, Vector3(x, 0.95, z * 0.5), Vector3(0.1, 1.95, 0.1), leg, Basis(Vector3.RIGHT, -z * 0.5))
	for k in 2:  # two striped rails, orange and white (barricade tape colours)
		var y := 0.55 + k * 0.45
		var n := 8
		for i in n:
			box(st, Vector3(-w * 0.5 + (i + 0.5) * w / n, y, 0.0), Vector3(w / n, 0.26, 0.05), Color("e8792b") if (i + k) % 2 == 0 else Color("f4f1ea"))
	box(st, Vector3(0, 2.2, 0), Vector3(w, 1.3, 0.08), Color("d8611a"))
	box(st, Vector3(0, 2.2, 0.045), Vector3(w - 0.2, 1.1, 0.01), Color("ef8a2a"))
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

# A roll-off salvage bin with its name on a board (the clear stage sorts the light poles and pay kiosks for reuse).
static func salvage_bin(label: String, col: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "bin"
	var st := begin()
	var L := 6.2
	var W := 2.4
	box(st, Vector3(0, 0.15, 0), Vector3(L + 0.4, 0.3, W - 0.2), Color("3a3a3a"))
	box(st, Vector3(0, 0.95, 0), Vector3(L, 0.12, W), col.darkened(0.2))  # the floor
	for sgn in [-1.0, 1.0]:
		box(st, Vector3(0, 1.45, sgn * W * 0.5), Vector3(L, 1.1, 0.1), col)
		box(st, Vector3(sgn * L * 0.5, 1.45, 0), Vector3(0.1, 1.1, W), col)
		for k in 4:  # ribs
			box(st, Vector3(-L * 0.375 + k * L * 0.25, 1.45, sgn * (W * 0.5 + 0.06)), Vector3(0.12, 1.1, 0.06), col.darkened(0.15))
	box(st, Vector3(0, 2.65, W * 0.5 + 0.1), Vector3(3.2, 0.7, 0.06), Color("f4f1ea"))
	root.add_child(mesh_node(st, vc_mat(0.75), "bin"))
	var l := Label3D.new()
	l.text = label
	l.font_size = 64
	l.pixel_size = 0.0065
	l.modulate = Color("1b1b1b")
	l.outline_size = 0
	l.position = Vector3(0, 2.65, W * 0.5 + 0.14)
	l.double_sided = false
	root.add_child(l)
	var post := begin()
	box(post, Vector3(-1.4, 2.3, W * 0.5 + 0.08), Vector3(0.08, 0.7, 0.06), Color("5b4a3a"))
	box(post, Vector3(1.4, 2.3, W * 0.5 + 0.08), Vector3(0.08, 0.7, 0.06), Color("5b4a3a"))
	root.add_child(mesh_node(post, vc_mat(), "posts"))
	return root

static func light_pole(h := 9.0) -> Node3D:
	var root := Node3D.new()
	root.name = "pole"
	var st := begin()
	var g := Color("6d7377")
	prism(st, Vector3.ZERO, 0.32, 0.6, Color("9a9a96"), 6)
	prism(st, Vector3(0, 0.6, 0), 0.13, h - 0.6, g, 6, 0.09)
	box(st, Vector3(0.9, h, 0), Vector3(1.9, 0.14, 0.18), g)
	box(st, Vector3(-0.9, h, 0), Vector3(1.9, 0.14, 0.18), g)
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
	box(st, Vector3(0, 0.2, 0), Vector3(0.9, 0.4, 0.7), Color("8b8f90"))
	box(st, Vector3(0, 1.0, 0), Vector3(0.6, 1.6, 0.42), Color("2f5e8c"))
	box(st, Vector3(0, 1.95, 0), Vector3(0.8, 0.12, 0.6), Color("27486a"))
	box(st, Vector3(0, 2.4, 0), Vector3(0.08, 0.9, 0.08), Color("8b8f90"))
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
		box(st, Vector3(x, 1.1, 0), Vector3(0.16, 2.2, 0.16), Color("5b4a3a"))
	box(st, Vector3(0, 2.5, 0), Vector3(w, 1.9, 0.12), Color("1f4b3f"))
	box(st, Vector3(0, 2.5, 0.07), Vector3(w - 0.25, 1.65, 0.02), Color("f1ead8"))
	box(st, Vector3(0, 1.45, 0.07), Vector3(w - 0.25, 0.18, 0.02), Color("c99a3b"))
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

# A low-poly broadleaf street tree (willow-oak-ish), leaves on their own child "leaves" so seasons can tint them.
static func tree(h := 7.5, seed := 0.0, leaf_mat: Material = null) -> Node3D:
	var root := Node3D.new()
	root.name = "tree"
	var st := begin()
	prism(st, Vector3.ZERO, 0.22, h * 0.45, Color("5a4535"), 5, 0.16)
	root.add_child(mesh_node(st, vc_mat(), "trunk"))
	var lv := begin()
	var g := Color("5f8f45").lerp(Color("7aa04d"), fposmod(seed * 3.7, 1.0))
	blob(lv, Vector3(0, h * 0.62, 0), Vector3(h * 0.33, h * 0.27, h * 0.33), g)
	blob(lv, Vector3(h * 0.12, h * 0.8, -h * 0.06), Vector3(h * 0.22, h * 0.2, h * 0.22), g.lightened(0.08))
	blob(lv, Vector3(-h * 0.14, h * 0.74, h * 0.08), Vector3(h * 0.2, h * 0.18, h * 0.2), g.darkened(0.06))
	if leaf_mat == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.9
		leaf_mat = m
	root.add_child(mesh_node(lv, leaf_mat, "leaves"))
	return root

static func season_tint(season: String) -> Color:
	match season:
		"fall", "autumn": return Color(1.25, 0.75, 0.35)
		"winter": return Color(0.75, 0.68, 0.6)
		"spring": return Color(1.05, 1.12, 0.9)
	return Color.WHITE

static func bench() -> MeshInstance3D:
	var st := begin()
	box(st, Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.5), Color("8a6544"))
	box(st, Vector3(0, 0.8, -0.24), Vector3(1.8, 0.4, 0.06), Color("8a6544"))
	for x in [-0.75, 0.75]:
		box(st, Vector3(x, 0.22, 0), Vector3(0.08, 0.45, 0.45), Color("2f3436"))
	return mesh_node(st, vc_mat(), "bench")

static func park_lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "park_lamp"
	var st := begin()
	prism(st, Vector3.ZERO, 0.1, 3.6, Color("23302c"), 6, 0.07)
	box(st, Vector3(0, 4.05, 0), Vector3(0.5, 0.12, 0.5), Color("23302c"))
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
	box(st, Vector3(0, 0.1, 0), Vector3(w, 0.22, d), wood)
	for x in [-w * 0.45, 0.0, w * 0.45]:
		for z in [-d * 0.45, d * 0.45]:
			box(st, Vector3(x, -drop * 0.5, z), Vector3(0.3, drop, 0.3), wood.darkened(0.3))
	for side in [[Vector3(0, 0.65, -d * 0.5), Vector3(w, 0.08, 0.1)], [Vector3(-w * 0.5, 0.65, 0), Vector3(0.1, 0.08, d)], [Vector3(w * 0.5, 0.65, 0), Vector3(0.1, 0.08, d)]]:
		box(st, side[0], side[1], Color("2c3530"))
		box(st, side[0] + Vector3(0, 0.45, 0), side[1], Color("2c3530"))
	for i in 9:
		box(st, Vector3(-w * 0.5 + i * w / 8.0, 0.65, -d * 0.5), Vector3(0.08, 1.1, 0.08), Color("2c3530"))
	root.add_child(mesh_node(st, vc_mat(), "deck"))
	return root

static func ramp(w: float, d: float, drop: float) -> Node3D:
	# the garage entrance: a slab sloping down along local -X, side walls, a lit portal with a P sign
	var root := Node3D.new()
	root.name = "garage_ramp"
	var st := begin()
	var conc := Color("a7a39b")
	var n := 6
	for i in n:
		var x0 := w * 0.5 - i * w / n
		var y0 := -drop * float(i) / n
		box(st, Vector3(x0 - w / n * 0.5, y0 - 0.2, 0), Vector3(w / n + 0.05, 0.4, d), Color("4a4b4c"))
	for z in [-d * 0.5 - 0.2, d * 0.5 + 0.2]:
		box(st, Vector3(0, 0.3 - drop * 0.5, z), Vector3(w, drop + 0.6, 0.4), conc)
	box(st, Vector3(-w * 0.5, 0.6, 0), Vector3(0.6, 1.2, d + 0.8), conc)  # the portal head
	box(st, Vector3(-w * 0.5, -drop * 0.5, 0), Vector3(0.6, drop, d * 0.9), Color(0.05, 0.06, 0.07))  # the dark mouth
	root.add_child(mesh_node(st, vc_mat(), "ramp"))
	var g := begin()
	box(g, Vector3(-w * 0.5 + 0.35, 0.6, 0), Vector3(0.1, 0.5, d * 0.6), Color(1, 1, 1, 1))
	root.add_child(mesh_node(g, glow_mat(Color(0.6, 0.85, 1.0), 1.6, 0.4), "portal_light", false))
	var p := Label3D.new()
	p.text = "P  1,420 spaces"
	p.font_size = 56
	p.pixel_size = 0.008
	p.modulate = Color("1f3e5a")
	p.outline_modulate = Color("f1ead8")
	p.outline_size = 10
	p.position = Vector3(-w * 0.5 + 0.45, 0.65, 0)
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
static func hoarding_runs(a: Vector2, b: Vector2, gate := Vector2.INF, gate_r := 0.0) -> Dictionary:
	var n := maxi(1, ceili(a.distance_to(b) / 3.0))
	var runs := []
	var start := -1
	for k in n:
		var mid := a.lerp(b, (float(k) + 0.5) / n)
		var open := gate.is_finite() and mid.distance_to(gate) < gate_r
		if open:
			if start >= 0: runs.append([start, k])
			start = -1
		elif start < 0: start = k
	if start >= 0: runs.append([start, n])
	return {"n": n, "runs": runs}

static func hoarding(pts: Array, gy: Callable, gate := Vector2.INF, gate_r := 0.0) -> MeshInstance3D:
	# construction hoarding along world points: 2.4 m panels in the city's green with a cream band; b38: an open site
	# gate (no panels, a gate post at each end) where the crew scenes play
	var st := begin()
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var info := hoarding_runs(a, b, gate, gate_r)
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
					if at.distance_to(gate) < gate_r + 3.5:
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
	box(st, (a + b) * 0.5, Vector3(t, t, d.length()), col, Basis.looking_at(d.normalized(), Vector3.UP))

# A crawler crane with a lattice boom and a steel ball on a chain: child "swing" is the pivot at the boom tip (rotation.x > 0
# pulls the ball back, < 0 swings it forward). The ball hangs 12 m below the pivot and reaches about 13 m ahead of the machine.
static func wrecker() -> Node3D:
	var root := Node3D.new()
	root.name = "wrecker"
	var st := begin()
	var y := Color("e9a91c")
	var dk := Color("2f3133")
	for x in [-1.7, 1.7]:
		box(st, Vector3(x, 0.55, 0), Vector3(1.3, 1.1, 5.4), dk)
	box(st, Vector3(0, 1.8, 0), Vector3(3.4, 1.5, 4.6), y)
	box(st, Vector3(0, 1.2, -2.6), Vector3(2.8, 1.4, 1.2), dk)  # counterweight
	box(st, Vector3(-0.8, 3.1, 1.2), Vector3(1.5, 1.4, 1.6), Color("cfe1ea"))
	_beam(st, Vector3(-0.6, 3.0, -0.4), Vector3(-0.35, 14.5, 9.0), 0.35, y.darkened(0.1))
	_beam(st, Vector3(0.6, 3.0, -0.4), Vector3(0.35, 14.5, 9.0), 0.35, y.darkened(0.1))
	for k in 6:
		var f0 := float(k) / 6.0
		var f1 := float(k + 1) / 6.0
		var pa := Vector3(0.6, 3.0, -0.4).lerp(Vector3(0.35, 14.5, 9.0), f0)
		var pb := Vector3(-0.6, 3.0, -0.4).lerp(Vector3(-0.35, 14.5, 9.0), f1)
		_beam(st, pa, pb, 0.12, y)
	root.add_child(mesh_node(st, vc_mat(0.7), "body"))
	var swing := Node3D.new()
	swing.name = "swing"
	swing.position = Vector3(0, 14.5, 9.0)
	var ch := begin()
	box(ch, Vector3(0, -6.0, 0), Vector3(0.14, 12.0, 0.14), Color("55595c"))
	blob(ch, Vector3(0, -12.8, 0), Vector3(1.5, 1.5, 1.5), Color("3a3d40"))
	box(ch, Vector3(0, -11.2, 0), Vector3(0.5, 0.5, 0.5), Color("55595c"))
	swing.add_child(mesh_node(ch, vc_mat(0.55), "ball"))
	root.add_child(swing)
	return root

# A bulldozer: crawler tracks, a cab and a push blade (child "blade", the node to nod).
static func bulldozer() -> Node3D:
	var root := Node3D.new()
	root.name = "bulldozer"
	var st := begin()
	var y := Color("e9a91c")
	var dk := Color("2f3133")
	for x in [-1.5, 1.5]:
		box(st, Vector3(x, 0.6, 0.2), Vector3(1.1, 1.2, 4.8), dk)
	box(st, Vector3(0, 1.7, -0.3), Vector3(2.4, 1.3, 3.6), y)
	box(st, Vector3(0, 3.0, -0.9), Vector3(2.0, 1.4, 1.8), Color("cfe1ea"))
	box(st, Vector3(0, 3.8, -0.9), Vector3(2.2, 0.15, 2.0), y.darkened(0.15))
	box(st, Vector3(0.7, 3.2, 0.5), Vector3(0.18, 1.6, 0.18), dk)  # exhaust
	root.add_child(mesh_node(st, vc_mat(0.7), "body"))
	var blade := Node3D.new()
	blade.name = "blade"
	blade.position = Vector3(0, 0.7, 3.0)
	var b := begin()
	box(b, Vector3(0, 0.45, 0.7), Vector3(4.6, 1.5, 0.35), Color("c8c8c2"))
	box(b, Vector3(-1.9, 0.5, -0.9), Vector3(0.25, 0.4, 2.8), y.darkened(0.1))
	box(b, Vector3(1.9, 0.5, -0.9), Vector3(0.25, 0.4, 2.8), y.darkened(0.1))
	blade.add_child(mesh_node(b, vc_mat(0.6), "plate"))
	root.add_child(blade)
	return root

# A dump truck: cab, wheels and a tipping bed (child "bed", pivoting at the rear: rotation.x < 0 lifts the front of the bed).
static func dump_truck() -> Node3D:
	var root := Node3D.new()
	root.name = "dump_truck"
	var st := begin()
	var dk := Color("2f3133")
	box(st, Vector3(0, 1.0, -0.2), Vector3(2.4, 0.5, 8.0), dk)  # chassis
	box(st, Vector3(0, 2.2, 3.2), Vector3(2.5, 2.2, 1.9), Color("e9a91c"))
	box(st, Vector3(0, 2.7, 3.9), Vector3(2.3, 1.0, 0.3), Color("cfe1ea"))
	for z in [3.0, -1.2, -2.8]:
		for x in [-1.3, 1.3]:
			box(st, Vector3(x, 0.75, z), Vector3(0.5, 1.5, 1.4), dk)
	root.add_child(mesh_node(st, vc_mat(0.7), "body"))
	var bed := Node3D.new()
	bed.name = "bed"
	bed.position = Vector3(0, 1.45, -3.8)
	var b := begin()
	var c := Color("d8611a")
	box(b, Vector3(0, 0.15, 3.1), Vector3(2.8, 0.2, 6.2), c.darkened(0.2))
	for sgn in [-1.0, 1.0]:
		box(b, Vector3(sgn * 1.4, 0.95, 3.1), Vector3(0.15, 1.7, 6.2), c)
	box(b, Vector3(0, 0.95, 6.15), Vector3(2.8, 1.7, 0.15), c)
	box(b, Vector3(0, 0.95, 0.0), Vector3(2.8, 1.7, 0.15), c.darkened(0.1))
	bed.add_child(mesh_node(b, vc_mat(0.7), "tub"))
	root.add_child(bed)
	return root

# A heap of broken asphalt / concrete (deterministic per seed): one mesh.
static func rubble(r: float, seed := 0, col := Color("4b4d50")) -> MeshInstance3D:
	var st := begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + seed
	var n := clampi(int(r * 3.0) + 6, 8, 40)
	for i in n:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * r
		var h := (1.0 - d / maxf(r, 0.1)) * r * 0.55
		var s := Vector3(rng.randf_range(0.5, 1.5), rng.randf_range(0.3, 0.8), rng.randf_range(0.5, 1.3))
		box(st, Vector3(cos(a) * d, h + s.y * 0.5, sin(a) * d), s, col.lightened(rng.randf_range(-0.06, 0.12)), Basis(Vector3.UP, rng.randf() * TAU))
	return mesh_node(st, vc_mat(0.95), "rubble")
