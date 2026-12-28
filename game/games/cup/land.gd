extends Node3D
## Everything you see of a track that is not special to one place: road, curbs, verges, walls, ground, river, and a planter for things that stand around.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const TRACK := preload("res://games/cup/track.gd")
const CELL := 3.0
const CREAM := Color("f6e7c4")
const RUST := Color("cf5a35")
var track: TRACK
var race: Node
var look := {}                    # colors: grass, grass2, verge, bank, road [by skin], wall colors
var night := 0.0
var xs := PackedFloat32Array()    # lines of the ground's grid
var zs := PackedFloat32Array()
var h := PackedFloat32Array()
var edge := PackedFloat32Array()  # m to the nearest road's wall
var wet := PackedFloat32Array()   # m to the river's middle
var nx := 0
var nz := 0
var _stamps := {}                 # [mesh, cell] -> [transforms, colors, far, shadow]
var road_mat: ShaderMaterial
var land_mat: ShaderMaterial
var log := []
var _t0 := 0
func lap_time(what: String): var t := Time.get_ticks_msec(); log.append([what, t - _t0]); _t0 = t

func build(t: TRACK, l: Dictionary):
	track = t; look = l
	night = l.get("night", 0.0)
	road_mat = ShaderMaterial.new(); road_mat.shader = preload("res://games/cup/road.gdshader")
	road_mat.set_shader_parameter("lap", t.main.length); road_mat.set_shader_parameter("night", night)
	road_mat.set_shader_parameter("calm", race.calm)
	land_mat = ShaderMaterial.new(); land_mat.shader = preload("res://games/cup/land.gdshader")
	CLAY.paint().set_shader_parameter("night", night)
	_t0 = Time.get_ticks_msec()
	_heights(); lap_time("heights")
	_ground(); lap_time("ground")
	_river()
	for i in t.ways.size(): _road(i)
	lap_time("road")
	for i in t.ways.size(): for side in [-1, 1]: _verge(i, side)
	lap_time("verge")
	for i in t.ways.size(): for side in [-1, 1]: _walls(i, side)
	_turns()
	lap_time("walls")
	_ramps()
	for p in t.pads: _pad(p)
	for q in t.gaps: _abutments(q)
	for i in range(1, t.ways.size()): _gates(i)

# ---------------------------------------------------------------- the ground
func _heights():
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for p in track.main.p: lo = lo.min(Vector2(p.x, p.z)); hi = hi.max(Vector2(p.x, p.z))
	for side in 2:
		var a: PackedFloat32Array
		for e in [330.0, 200.0, 120.0, 80.0]: a.append((lo[side] - 30) - e)
		var n := int((hi[side] - lo[side] + 60) / CELL) + 1
		for i in n: a.append(lo[side] - 30 + i * CELL)
		for e in [12.0, 80.0, 120.0, 200.0, 330.0]: a.append(lo[side] - 30 + (n - 1) * CELL + e)
		if side == 0: xs = a
		else: zs = a
	nx = xs.size(); nz = zs.size()
	h.resize(nx * nz); edge.resize(nx * nz); wet.resize(nx * nz)
	edge.fill(999.0); wet.fill(999.0)
	var base: Callable = look.get("hills", func(_x, _z): return 0.0)
	var near := PackedFloat32Array()
	near.resize(nx * nz)
	for j in nz: for i in nx: h[j * nx + i] = base.call(xs[i], zs[j])
	# the river cuts in
	var creek: Array = track.plan.get("creek", [])
	if creek.size() > 1:
		var wide: float = track.plan.creek_wide
		var pts := river_points()
		var stepped: bool = look.has("river_height")
		var level: Callable = look.get("river_height", Callable())
		for q in pts:
			_near(q.x, q.z, 26.0, func(k, d): wet[k] = minf(wet[k], d))
		for k in h.size():
			if wet[k] < 900: h[k] = lerpf((level.call(zs[k / nx]) if stepped else track.water) - (2.1 if stepped else 1.5), h[k], smoothstep(wide * .72, wide + 9.0, wet[k]))
	# the road lies on it
	for w in track.ways:
		for i in range(0, w.n, 1 if w != track.main else 2):
			var free: bool = w.skin[i] in TRACK.FREE
			var p: Vector3 = w.p[i]
			var wall: float = maxf(w.wl[i], w.wr[i])
			var r: Vector3 = w.r[i]
			var tl: float = w.tilt[i]
			var s: float = i * w.step
			var hole: bool = track.gaps.any(func(g): return track.ways[g.way] == w and s > g.s - 1.5 and s < g.s + g.len + 1.5)
			_near(p.x, p.z, wall + 20.0, func(k, d):
				var e: float = d - wall
				if e < edge[k]:
					edge[k] = e
					if not free and not hole:
						var side: float = clampf(r.x * (xs[k % nx] - p.x) + r.z * (zs[k / nx] - p.z), -w.half[i], w.half[i])
						near[k] = p.y + side * tl
					else: near[k] = -99.0)
	for k in h.size():
		if edge[k] < 20 and near[k] > -90:
			var on := near[k] - (.6 if edge[k] < -1.0 else .16)
			var e := edge[k]
			h[k] = lerpf(on, h[k], smoothstep(1.0, 18.0, e))

func _near(x: float, z: float, r: float, what: Callable):
	var x0 := xs[4]
	var z0 := zs[4]
	var i0 := maxi(4, 4 + int((x - r - x0) / CELL))
	var i1 := mini(nx - 6, 4 + int((x + r - x0) / CELL) + 1)
	var j0 := maxi(4, 4 + int((z - r - z0) / CELL))
	var j1 := mini(nz - 6, 4 + int((z + r - z0) / CELL) + 1)
	for j in range(j0, j1 + 1):
		var dz := zs[j] - z
		for i in range(i0, i1 + 1):
			var dx := xs[i] - x
			var d := sqrt(dx * dx + dz * dz)
			if d < r: what.call(j * nx + i, d)

func _line(a: PackedFloat32Array, q: float) -> int:
	if q >= a[4] and q < a[a.size() - 6]: return 4 + int((q - a[4]) / CELL)
	var i := 0
	while i < a.size() - 2 and a[i + 1] <= q: i += 1
	return i
func _read(a: PackedFloat32Array, x: float, z: float) -> float:
	var i := _line(xs, x)
	var j := _line(zs, z)
	var u := clampf((x - xs[i]) / (xs[i + 1] - xs[i]), 0, 1)
	var w := clampf((z - zs[j]) / (zs[j + 1] - zs[j]), 0, 1)
	var k := j * nx + i
	return lerpf(lerpf(a[k], a[k + 1], u), lerpf(a[k + nx], a[k + nx + 1], u), w)
func height(x: float, z: float) -> float: return _read(h, x, z)
func on(x: float, z: float, up := 0.0) -> Vector3: return Vector3(x, height(x, z) + up, z)
func room(x: float, z: float) -> float:       # m free to the nearest road or river
	if track.beside_roof(Vector3(x, 0, z)): return 0.0
	return minf(_read(edge, x, z), _read(wet, x, z) - track.plan.get("creek_wide", 0.0) - 2.0)

func _ground():
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	v.resize(nx * nz); n.resize(nx * nz); c.resize(nx * nz)
	var grass: Color = look.grass
	var bank: Color = look.get("bank", grass)
	var paint: Callable = look.get("paint", Callable())
	var wide: float = track.plan.get("creek_wide", 0.0)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			v[k] = Vector3(xs[i], h[k], zs[j])
			var a := maxi(0, i - 1); var b := mini(nx - 1, i + 1)
			var q := maxi(0, j - 1); var r := mini(nz - 1, j + 1)
			n[k] = Vector3((h[j * nx + a] - h[j * nx + b]) / (xs[b] - xs[a]), 1, (h[q * nx + i] - h[r * nx + i]) / (zs[r] - zs[q])).normalized()
			var col := grass
			if paint.is_valid(): col = paint.call(xs[i], zs[j], edge[k], grass)
			if wet[k] < wide + 6: col = bank.lerp(col, smoothstep(wide * .9, wide + 6, wet[k]))
			c[k] = col
	for j in nz - 1: for i in nx - 1:
		var k := j * nx + i
		ix.append_array([k, k + 1, k + nx, k + 1, k + nx + 1, k + nx])
	add_mesh(v, n, c, ix, land_mat)

func add_mesh(v, n, c, ix, m: Material, uv = null, uv2 = null, shadow := false) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_INDEX] = ix
	if uv != null: arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = uv2
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var o := MeshInstance3D.new()
	o.mesh = me
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)
	return o

func river_points() -> Array:      # a soft line through the plan's points
	var cv := Curve3D.new()
	var c: Array = track.plan.creek
	for i in c.size():
		var a: Vector2 = c[maxi(0, i - 1)]
		var b: Vector2 = c[mini(c.size() - 1, i + 1)]
		var d := (b - a) / 6.0
		cv.add_point(Vector3(c[i].x, 0, c[i].y), Vector3(-d.x, 0, -d.y), Vector3(d.x, 0, d.y))
	var out := []
	var l := cv.get_baked_length()
	for i in int(l / 3.0): out.append(cv.sample_baked(i * 3.0))
	return out

var river: MeshInstance3D
var thrift := 1.0                # less in the distance for many small pictures
var falls := []                   # [left end, right end, direction, high, low]
var live := []                    # called every picture with dt
func _river():
	if track.plan.get("creek", []).size() < 2: return
	var pts := river_points()
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	var steps: Callable = look.get("river_height", func(_z): return track.water)
	var f := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedInt32Array(), PackedVector2Array(), PackedVector2Array()]      # where it falls
	var rim := func(i: int) -> Array:
		var d: Vector3 = (pts[mini(pts.size() - 1, i + 1)] - pts[maxi(0, i - 1)]).normalized()
		var side : Vector3 = Vector3(-d.z, 0, d.x) * (track.plan.creek_wide + 5.0)
		return [pts[i] - side, pts[i] + side, d]
	var before := INF
	for i in range(1, pts.size()):
		var y: float = steps.call((pts[i - 1].z + pts[i].z) * .5)
		var a: Array = rim.call(i - 1)
		var b: Array = rim.call(i)
		var k := v.size()
		for p in [a[0], a[1], b[0], b[1]]: v.append(Vector3(p.x, y, p.z)); n.append(Vector3.UP); c.append(Color.WHITE)
		ix.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])
		if y < before - .3 and before < INF:       # a sheet over the edge
			for q in 6:
				var t := q / 5.0
				var out: Vector3 = a[2] * (.15 + 1.15 * sqrt(t)) + Vector3.UP * lerpf(before + .02, y - .1, t * t)
				for e in 13:
					var p: Vector3 = a[0].lerp(a[1], e / 12.0) + out + a[2] * sin(e * 2.1 + before) * .28
					f[0].append(p); f[1].append((a[2] * t + Vector3.UP * (1.05 - t)).normalized()); f[2].append(Color.WHITE)
					f[4].append(Vector2(e * 2.2, t * (before - y))); f[5].append(Vector2.ZERO)
				if q: for e in 12:
					var o: int = f[0].size() - 26 + e
					f[3].append_array([o, o + 13, o + 1, o + 1, o + 13, o + 14])
			falls.append([a[0], a[1], a[2], before, y])
		before = y
	if f[0].size():
		var fm := ShaderMaterial.new()
		fm.shader = preload("res://games/cup/fall.gdshader")
		add_mesh(f[0], f[1], f[2], f[3], fm, f[4], f[5])
	var m := KIT.water(look.get("flow", Vector2(0, 1.1)), .55)
	if look.has("water_deep"): m.set_shader_parameter("deep", look.water_deep); m.set_shader_parameter("light", look.water_light)
	river = add_mesh(v, n, c, ix, m)

# ---------------------------------------------------------------- the road
const COLS := [-1.0, -.72, -.4, 0.0, .4, .72, 1.0]
func _hole(way: int, s: float) -> bool: return track.gaps.any(func(g): return g.way == way and s >= g.s - .3 and s <= g.s + g.len + .3)

## A shortcut dives under the lap's own surface where they overlap, so that the lap keeps its clean edge.
func _under(w, i: int, p: Vector3) -> float:       # its height there
	var end: float = minf(i, w.n - 1 - i) * w.step
	if end > 40: return p.y + .03
	var m = track.main
	var at: float = w.s0 if i < w.n / 2 else w.s1
	var q: Array = m.search(p, int(at / m.step) - 25, 50)
	var road: float = m.spot((q[0] + q[1]) * m.step, clampf(q[2], -m.half[q[0]], m.half[q[0]])).y
	var out: float = absf(q[2]) - m.half[m.idx(q[0])]
	if out > 4.0: return p.y + .03
	return lerpf(road - .14, lerpf(road + .05, p.y + .03, clampf(out / 4.0, 0, 1)), smoothstep(-.25, .15, out))

## A little gate over each mouth of a shortcut: whoever sees it wonders where it goes.
func _gates(way: int):
	var w = track.ways[way]
	for e in 2:
		var i: int = 0 if e == 0 else w.n - 1
		while i > 0 or e == 0:
			var q: Array = track.main.search(w.p[i])
			if absf(q[2]) > track.main.half[q[0]] + 2.6: break
			i += 1 if e == 0 else -1
			if i >= w.n - 1 or i <= 0 and e == 1: return
		var c := CLAY.new()
		var hw: float = maxf(w.wl[i], w.wr[i]) + .45
		var wood := Color("8a5a3a")
		for x in [-hw, hw]:
			c.pole(Vector3(x, -.6, 0), .16, 4.4, wood.darkened(.2), wood, .13, 8)
			c.ball(Vector3(x, 3.95, 0), Vector3.ONE * .24, KIT.HONEY.darkened(.1), KIT.GOLD, 9, 6)
		c.box(Vector3(0, 2.75, 0), Vector3(hw * 2 + .5, .8, .16), RUST.darkened(.15), RUST, .06)
		for z in [-.1, .1]:             # a carrot on both sides
			for q in 5: c.box(Vector3(-.62 + q * .3, 3.15 - (.26 - q * .045) * .5, z), Vector3(.32, .3 - q * .05, .06), Color("ffb25a"), null, .02)
			for q in 3: c.stick(Vector3(-.76, 3.15, z), Vector3(-1.1, 3.15 + (q - 1) * .2, z), .05, Color("a9d36a"), 5)
		clay(c, w.p[i] + Vector3.UP * .02, w.yaw(i * w.step), 150)

func _road(way: int):
	var w = track.ways[way]
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	var add := func(i: int, s: float, xl: Array, kind: float, up: Array, col: Color):
		var j: int = w.idx(i)
		var r: Vector3 = w.r[j]
		var nn := Vector3(-r.x * w.tilt[j], 1, -r.z * w.tilt[j]).normalized()
		for q in xl.size():
			var x: float = xl[q]
			var p: Vector3 = w.p[j] + r * x + Vector3.UP * (clampf(x, -w.half[j], w.half[j]) * w.tilt[j] + up[q])
			if way: p.y = _under(w, j, p)
			v.append(p)
			n.append(nn); c.append(col); uv.append(Vector2(x, s)); uv2.append(Vector2(w.half[j], kind))
	var strip := func(cols: int):
		var k := v.size() - cols * 2
		for q in cols - 1: ix.append_array([k + q, k + cols + q, k + q + 1, k + q + 1, k + cols + q, k + cols + q + 1])
	var last: int = w.n if w.closed else w.n - 1
	for i in last:
		var s: float = i * w.step
		if _hole(way, s + w.step * .5): continue
		var skin: int = w.skin[i]
		var col: Color = look.road[skin]
		col.a = 1.0 if way == 0 else 0.0
		for e in 2:
			var hw: float = w.half[w.idx(i + e)]
			add.call(i + e, s + e * w.step, COLS.map(func(q): return q * hw), skin, [0, 0, 0, 0, 0, 0, 0], col)
		strip.call(COLS.size())
		# rust and cream along the corners
		if way == 0 and not skin in TRACK.FREE and maxf(absf(w.bend[i]), maxf(absf(w.bend[w.idx(i + 3)]), absf(w.bend[w.idx(i - 3)]))) > 1.0 / 40.0:
			for side in [-1.0, 1.0]:
				if track.side_kind[0][0 if side < 0 else 1][i] == "": continue
				for e in 2:
					var hw: float = w.half[w.idx(i + e)]
					var l := [side * (hw - .12), side * (hw + .1), side * (hw + .62), side * (hw + .85)]
					var up := [.0, .07, .09, -.04]
					if side < 0: l.reverse(); up.reverse()
					add.call(i + e, s + e * w.step, l, 9, up, Color.WHITE)
				strip.call(4)
	var o := add_mesh(v, n, c, ix, road_mat, uv, uv2)
	o.name = "Road%d" % way

func _pad(p: Dictionary):
	var w = track.ways[p.way]
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	for i in 5:
		for q in [-1.0, 1.0]:
			v.append(w.spot(p.s - 2.4 + i * 1.2, p.x + q * 1.35, .035)); n.append(Vector3.UP); c.append(Color.WHITE)
			uv.append(Vector2(q, i / 4.0)); uv2.append(Vector2(1, 8))
		if i: var k := i * 2; ix.append_array([k - 2, k, k - 1, k - 1, k, k + 1])
	add_mesh(v, n, c, ix, road_mat, uv, uv2)

## The wall straight ahead at a hairpin tells even a first-time driver which way to turn.
func _turns():
	var w := track.main
	for side in [-1, 1]:
		var c := CLAY.new()
		c.box(Vector3(0, -.35, 0), Vector3(.15, 2.2, .15), Color("6a4734"))
		c.box(Vector3(0, 1.24, 0), Vector3(2.44, 1.32, .19), CREAM, null, .09)
		c.box(Vector3(0, 1.31, .09), Vector3(2.29, 1.18, .11), KIT.INK, null, .05)
		for x in [-.48, .48]: for y in [-1, 1]:
			c.box(Vector3(x, 1.77 + y * .18, .18), Vector3(.78, .26, .1), CLAY.a(Color("ffc13f"), .25), null, .04, Vector3(0, 0, -side * y * .65))
		var board := c.mesh()
		var last := -10
		for i in w.n:
			if w.bend[i] * side < 1.0 / 23 or i - last < 6: continue
			if track.side_kind[0][0 if side > 0 else 1][i] != "tube": continue
			var p: Vector3 = _wall_point(w, i, -side)[0] - w.r[i] * side * .51
			stamp(board, p, w.yaw(i * w.step - 6.0), 1.0, Color.WHITE, 90)
			last = i

func _ramps():
	for r in track.ramps:
		if r.has("roof"):
			_spring(r)
			preload("res://games/cup/roofs.gd").build(self, r)
			continue
		var w = track.ways[r.way]
		var hw: float = minf(r.wide, w.half[int(r.s / w.step)] - .15)
		var cl := CLAY.new()
		var last := []
		for i in 9:
			var t := i / 8.0
			var s: float = r.s + r.len * t
			var y: float = TRACK.ramp_at(t) * r.high + .02
			var row := [w.spot(s, r.x - hw, y), w.spot(s, r.x + hw, y), w.spot(s, r.x - hw, -.15), w.spot(s, r.x + hw, -.15)]
			if i:
				var a: Color = [Color("d98a2c"), Color("efc873")][i % 2]
				cl.quad(last[0], last[1], row[1], row[0], a)
				cl.quad(last[3], row[3], row[1], last[1], Color("7a4a2e"), Color("a5683f"))
				cl.quad(row[2], last[2], last[0], row[0], Color("7a4a2e"), Color("a5683f"))
			last = row
		cl.quad(last[3], last[2], last[0], last[1], Color("5d3826"), Color("8d5836"))
		KIT.put(self, cl.mesh(), Vector3.ZERO, CLAY.paint())

func _spring(r: Dictionary):
	var w := track.main
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
	for i in 18:
		var t := i / 16.0
		var s: float = r.s + t * r.len if i <= 16 else r.lip + TRACK.BACK
		for x in [-r.wide, -r.wide + TRACK.SHOULDER, r.wide - TRACK.SHOULDER, r.wide]:
			var y := track.launch_height(s, r.x + x)
			v.append(w.spot(s, r.x + x, y + .026))
			n.append((Vector3.UP - w.ahead(s) * (y / r.len * 1.4)).normalized())
			c.append(Color.WHITE)
			uv.append(Vector2(x / r.wide, t if i <= 16 else 1.5)); uv2.append(Vector2(1, 10))
		if i > 0: for k in range(i * 4 - 4, i * 4 - 1):
			ix.append_array([k, k + 4, k + 1, k + 1, k + 4, k + 5])
	add_mesh(v, n, c, ix, road_mat, uv, uv2, true).name = "Spring"

func _abutments(g: Dictionary):      # the road ends in masonry on both banks
	var w = track.ways[g.way]
	var c := CLAY.new()
	var st := CLAY.a(look.stone, .8)
	for e in [-1.0, 1.0]:
		var s: float = g.s - .3 if e < 0 else g.s + g.len + .3
		s = (floorf(s / w.step) if e < 0 else ceilf(s / w.step)) * w.step
		var i: int = w.idx(int(round(s / w.step)))
		var a: Vector3 = w.p[i] - w.r[i] * (w.wl[i] + 1.4)
		var b: Vector3 = w.p[i] + w.r[i] * (w.wr[i] + 1.4)
		var out: Vector3 = -w.f[i] * e
		var mid := (a + b) * .5
		var yaw := atan2(out.x, out.z)
		c.at(mid - out * .55, yaw)
		var long := a.distance_to(b)
		c.box(Vector3(0, -6.5, 0), Vector3(long, 6.44, 1.3), st.darkened(.3), st, .08)
		c.box(Vector3(0, -.42, .1), Vector3(long + .3, .4, 1.4), st.darkened(.05), st.lightened(.12), .08)
		for x in [-long * .5, long * .5]:
			c.box(Vector3(x, -6.5, .1), Vector3(1.5, 7.6, 1.7), st.darkened(.3), st, .1)
			c.box(Vector3(x, 1.1, .1), Vector3(1.8, .28, 2.0), st.lightened(.15), null, .08)
	c.xf = Transform3D()
	KIT.put(self, c.mesh(), Vector3.ZERO, CLAY.paint())

## Trees and flowering bushes close behind the walls of the lap.
func border(r: RandomNumberGenerator, trees: Array, tufts: Array, keep := Callable(), often := .5):
	var w = track.main
	for i in range(0, w.n, 2):
		for side in [-1, 1]:
			if track.side_kind[0][0 if side < 0 else 1][i] in ["", "rail"]: continue
			var gap: float = w.wl[i] if side < 0 else w.wr[i]
			if r.randf() < .62 and sin(i * .23 + side) > -.35:
				for q in 3:
					var p: Vector3 = w.p[i] + w.r[i] * side * (gap + 1.5 + q * .8 + r.randf() * .4) + w.f[i] * r.randf_range(-1, 1)
					if room(p.x, p.z) < 1.2 or keep.is_valid() and not keep.call(p.x, p.z): break
					p.y = height(p.x, p.z) - .12
					if q < 2: stamp(tuft(tufts[(i / 14 + q) % tufts.size()]), p, r.randf() * TAU, r.randf_range(.75, 1.15), Color.WHITE, 60)
					else: stamp(bush(tufts[(i / 14) % tufts.size()] + 2 if tufts[(i / 14) % tufts.size()] > 1 else 1), p, r.randf() * TAU, r.randf_range(.9, 1.4), Color.WHITE, 65)
			if i % 4 == 0 and r.randf() < often:
				var p: Vector3 = w.p[i] + w.r[i] * side * (gap + r.randf_range(4.0, 7.5))
				if room(p.x, p.z) < 3.4 or keep.is_valid() and not keep.call(p.x, p.z): continue
				var s := r.randf_range(4.2, 7.2)
				plant_tree(trees[(i / 24 + r.randi() % 2) % trees.size()], Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled_local(Vector3(s, s, s)), on(p.x, p.z, -.1)), Color.WHITE.darkened(r.randf() * .1), true)

# ---------------------------------------------------------------- beside the road
func _verge(way: int, side: int):
	var w = track.ways[way]
	var kinds: Array = track.side_kind[way][0 if side < 0 else 1]
	var wall: PackedFloat32Array = w.wl if side < 0 else w.wr
	var near: Color = look.verge
	var slab: float = 0.0 if look.get("sidewalk", false) else 1.0
	var far: Color = look.grass
	var v := PackedVector3Array(); var n := PackedVector3Array(); var c := PackedColorArray(); var ix := PackedInt32Array()
	var paint: Callable = look.get("paint", Callable())
	for i in (w.n if w.closed else w.n - 1):
		if w.skin[i] in TRACK.FREE or w.skin[w.idx(i + 1)] in TRACK.FREE: _deck(way, i, side); continue
		if _hole(way, (i + .5) * w.step): continue
		var k := v.size()
		for e in 2:
			var j: int = w.idx(i + e)
			var r: Vector3 = w.r[j] * side
			var hw: float = w.half[j]
			var p: Vector3 = w.p[j]
			var y: float = p.y + hw * w.tilt[j] * side
			for q in 4:
				var x: float = [hw, wall[j] * .5 + hw * .5, wall[j] + .5, wall[j] + 3.4][q]
				var at := p + r * x
				at.y = y - [.005, .05, .08, 0.0][q]
				if way: at.y = _under(w, j, at) - .03
				var col := near
				if q == 3:
					at.y = minf(height(at.x, at.z) - .12, y + .3)
					if way: at.y = minf(at.y, _under(w, j, at) - .03)
					col = far if not paint.is_valid() else paint.call(at.x, at.z, 3.0, far)
				else: col.a = slab
				if q == 2 and slab > .5: col = near.lerp(far, .55)
				v.append(at); c.append(col); n.append(Vector3(-r.x * w.tilt[j] * side, 1, -r.z * w.tilt[j] * side).normalized() if q < 3 else Vector3.UP)
		for q in 3:
			var t := [k + q, k + 4 + q, k + q + 1, k + q + 1, k + 4 + q, k + 5 + q]
			if side < 0: t.reverse()
			ix.append_array(t)
	if v.size(): add_mesh(v, n, c, ix, land_mat)
	if _decks: KIT.put(self, _decks.mesh(), Vector3.ZERO, CLAY.paint()); _decks = null

var _decks: CLAY
func _deck(way: int, i: int, side: int):       # a bridge's edge beam, its underside, its legs
	var w = track.ways[way]
	if _decks == null: _decks = CLAY.new()
	var j: int = w.idx(i + 1)
	var wood: bool = w.skin[i] == TRACK.PLANK
	var a: Color = Color("6e4a33") if wood else look.get("deck_side", Color("8d8f8c"))
	var b: Color = Color("94694a") if wood else a.lightened(.2)
	var o := [w.p[i] + (w.r[i] * (w.half[i] + .32) + Vector3.UP * w.half[i] * w.tilt[i]) * Vector3(side, side, side), w.p[j] + (w.r[j] * (w.half[j] + .32) + Vector3.UP * w.half[j] * w.tilt[j]) * Vector3(side, side, side)]
	_decks.pull([[o[0], w.r[i] * side], [o[1], w.r[j] * side]], [[-.42, -.62], [0, -.62], [.06, -.5], [.06, .06], [0, .1], [-.36, .1], [-.42, .0]], a.lerp(b, .5), false)
	if side > 0: _decks.quad(w.p[j] - w.r[j] * w.half[j] + Vector3.DOWN * .3, w.p[j] + w.r[j] * w.half[j] + Vector3.DOWN * .3, w.p[i] + w.r[i] * w.half[i] + Vector3.DOWN * .3, w.p[i] - w.r[i] * w.half[i] + Vector3.DOWN * .3, a.darkened(.4))
	if i % 3 == 0 and look.get("legs", true):
		var p: Vector3 = o[0] - w.r[i] * side * .3
		var g := minf(height(p.x, p.z), p.y - .5)
		_decks.pole(Vector3(p.x, g - .5, p.z), .22, p.y - g, a.darkened(.15), a)

func _walls(way: int, side: int):
	var w = track.ways[way]
	var kinds: Array = track.side_kind[way][0 if side < 0 else 1]
	var i := 0
	var n: int = w.n
	if w.closed:       # begin where a new wall begins
		while i < n and kinds[i] == kinds[w.idx(i - 1)]: i += 1
		if i == n: i = 0
	var first := i
	while i < first + n:
		var kind: String = kinds[w.idx(i)]
		var row := []
		var j := i
		while j < first + n and kinds[w.idx(j)] == kind:
			row.append(_wall_point(w, j, side))
			j += 1
		if w.closed or j < n: row.append(_wall_point(w, j, side))
		if row.size() > 1 and kind not in ["", "none"]: wall(row, kind, i)
		i = j

func _wall_point(w, i: int, side: int) -> Array:
	i = w.idx(i)
	var x: float = (w.wl if side < 0 else w.wr)[i]
	var p: Vector3 = w.p[i] + w.r[i] * side * x
	p.y += w.half[i] * w.tilt[i] * side - .06
	return [p, w.r[i] * side]

var kinds_of_wall := {}         # a place's own walls: name -> Callable(land, row, i0)
func wall(row: Array, kind: String, i0: int):
	if kinds_of_wall.has(kind): kinds_of_wall[kind].call(self, row, i0); return
	var c := CLAY.new()
	match kind:
		"tube":            # two fat rolls, rust and cream
			var ring := []
			for q in 9: ring.append([.34 - cos(TAU * q / 8.0 - .4) * .34, .34 - sin(TAU * q / 8.0 - .4) * -.34])
			var up := ring.map(func(q): return [q[0] + .02, q[1] + .6])
			for l in [ring, up]:
				var odd: int = 0 if l == ring else 1
				c.pull(row, l, func(i): return [RUST.darkened(.18), RUST.lightened(.08)] if ((i + i0) / 2 + odd) % 2 else [CREAM.darkened(.2), CREAM])
		"stone":
			c.pull(row, [[0, -.6], [0, .62], [.5, .62], [.5, -.6]], func(_i): return [CLAY.a(look.stone.darkened(.12), .8), CLAY.a(look.stone, .8)])
			c.pull(row, [[-.07, .6], [-.07, .74], [-.02, .79], [.52, .79], [.57, .74], [.57, .6]], look.stone.lightened(.28))
		"rail":
			var col: Color = look.get("rail", Color("8a5f42"))
			for y in [.55, .98]: c.pull(row, [[-.05, y - .05], [-.05, y + .05], [.05, y + .05], [.05, y - .05], [-.05, y - .05]], [col, col.lightened(.12)][int(y > .6)])
			for i in range(0, row.size(), 1): c.box(row[i][0] + Vector3.DOWN * .1, Vector3(.13, 1.2, .13), col.darkened(.2), col)
		"fence":
			var col := Color("a77a55")
			for y in [.42, .84]: c.pull(row, [[-.045, y - .08], [-.045, y + .08], [.045, y + .08], [.045, y - .08], [-.045, y - .08]], col.lightened(.06 if y > .6 else 0.0))
			for i in row.size(): c.pole(row[i][0] + Vector3.DOWN * .5, .12, 1.52, col.darkened(.3), col.darkened(.04), .11, 7)
		"hedge":            # clipped box, with flowers at its foot
			var g := Color("4c8443")
			c.pull(row, [[.02, -.6], [-.02, .62], [.08, .82], [.26, .9], [.6, .9], [.8, .8], [.86, .6], [.82, -.6]], func(i): return [g.darkened(.36), g.lightened(.1 + .05 * sin(i * 1.7))])
			for i in row.size() - 1:
				for q in 2: stamp(tuft(2 + (i / 4) % 3), row[i][0].lerp(row[i + 1][0], q * .5) - row[i][1] * .28 + Vector3.DOWN * .1, atan2(row[i][1].x, row[i][1].z), Vector3(.62, .6, .5), Color.WHITE, 50)
		"planter":
			var brick := CLAY.a(look.get("brick", Color("b06a4c")), .9)
			c.pull(row, [[0, -.5], [0, .5], [.75, .5], [.75, -.5]], func(_i): return [brick.darkened(.15), brick])
			c.pull(row, [[-.06, .48], [-.06, .58], [.1, .6], [.12, .52], [.63, .52], [.65, .6], [.81, .58], [.81, .48]], Color("e6d6b8"))
			for i in row.size() - 1:
				for q in 2: stamp(tuft(2 + (i / 5) % 3 if (i / 5) % 2 else i % 2), row[i][0].lerp(row[i + 1][0], q * .5) + row[i][1] * .37 + Vector3.UP * .45, atan2(row[i][1].x, row[i][1].z), Vector3(.62, .72, .62), Color.WHITE, 70)
		_: return
	KIT.put(self, c.mesh(), Vector3.ZERO, CLAY.paint())

# ---------------------------------------------------------------- things that stand around, many at a time
## `mesh` at a place, as one of many. Same meshes nearby are drawn in one go.
func stamp(m: Mesh, p: Vector3, turn := 0.0, size = Vector3.ONE, col := Color.WHITE, far := 0.0, shadow := false):
	if size is float: size = Vector3.ONE * size
	stamp_at(m, Transform3D(Basis(Vector3.UP, turn).scaled_local(size), p), col, far, shadow)
func stamp_at(m: Mesh, t: Transform3D, col := Color.WHITE, far := 0.0, shadow = false, from := 0.0, cell := 64.0):      # shadow "only": you see nothing but its shadow
	var key := [m, int(floor(t.origin.x / cell)), int(floor(t.origin.z / cell)), shadow, from]
	if not _stamps.has(key): _stamps[key] = [[], [], far, cell]
	_stamps[key][0].append(t); _stamps[key][1].append(col)
## The same with a plain copy for far away: `near` up to `swap` metres from the middle of its cell, `plain` behind that.
func stamp_two(near: Mesh, plain: Mesh, t: Transform3D, col: Color, plain_col: Color, shadow := false, swap := 98.0):
	stamp_at(near, t, col, -swap)
	stamp_at(plain, t, plain_col, 0.0, false, swap)
	if shadow: stamp_at(plain, t.scaled_local(Vector3(.88, .92, .88)), Color.WHITE, 50.0, "only")      # all kinds throw the shadow of the plain one: few draws

func plant():       # call once at the end
	for key in _stamps:
		var q: Array = _stamps[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = key[0]
		mm.instance_count = q[0].size()
		var pair: bool = q[2] < 0 or key[4] > 0
		var mid := Vector3.ZERO
		if pair: mid = Vector3((key[1] + .5) * q[3], 0, (key[2] + .5) * q[3])
		else:
			for t in q[0]: mid += t.origin
			mid /= q[0].size()
		var lo := INF
		var hi := -INF
		for i in q[0].size():
			var t: Transform3D = q[0][i]
			lo = minf(lo, t.origin.y); hi = maxf(hi, t.origin.y)
			t.origin -= mid
			mm.set_instance_transform(i, t); mm.set_instance_color(i, q[1][i])
		var o := MultiMeshInstance3D.new()
		o.multimesh = mm
		o.position = mid
		o.material_override = CLAY.paint()
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if key[3] is String else (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if pair:           # both have the same box, so that one goes when the other comes
			o.custom_aabb = AABB(Vector3(-q[3] * .5 - 4, -6, -q[3] * .5 - 4), Vector3(q[3] + 8, 40, q[3] + 8))
			if q[2] < 0: o.visibility_range_end = -q[2]
			else: o.visibility_range_begin = key[4]
		elif q[2] > 0: o.visibility_range_end = q[2] + 45.0
		add_child(o)
	_stamps.clear()

func save_far():       # everything that comes and goes with the distance does so earlier
	if thrift == 1.0: return
	for n: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		n.visibility_range_end *= thrift
		n.visibility_range_begin *= thrift

static var _kinds := {}
const GREENS := [Color("5f9a3f"), Color("79a845"), Color("4d8a4a"), Color("8db04c")]
const BLOOM := [Color("f2a0aa"), Color("f8c9cc")]
const AUTUMN := [Color("dd8a35"), Color("cf6233"), Color("e3ad42"), Color("b5553a")]
static func leaf(kind: int) -> Color: return GREENS[kind] if kind < 4 else (AUTUMN[kind - 4] if kind < 8 else (Color("6f9f45") if kind < 10 else BLOOM[kind - 10]))
## Round, leafy, 1 m high. kind 0-3 green, 4-7 autumn, 8 a tall one, 9 a pine, 10 and 11 in bloom
static func tree(kind: int) -> Mesh:
	var key := ["tree", kind]
	if _kinds.has(key): return _kinds[key]
	var r := RandomNumberGenerator.new()
	r.seed = 17 + kind * 5
	var c := CLAY.new()
	var bark := Color("6f4d39")
	if kind == 9:
		c.pole(Vector3.ZERO, .035, .4, bark, bark.lightened(.15), .025, 7)
		for i in 4:
			var y := .2 + i * .18
			c.turned(Vector3(0, y, 0), [[.0, -.02], [.21 - i * .04, 0], [.2 - i * .04, .035], [.1 - i * .022, .15], [.0, .25]], 11, Color("2f5d43"), Color("5a8f5a"))
	else:
		var col := leaf(kind)
		c.pole(Vector3.ZERO, .05, .5, bark.darkened(.15), bark.lightened(.15), .03, 7)
		for i in 3:
			var w := i * TAU / 3 + kind
			c.stick(Vector3(0, .36, 0), Vector3(cos(w) * .16, .56, sin(w) * .16), .018, bark, 5)
		var tall := 1.25 if kind == 8 else 1.0
		for i in 6:
			var w := TAU * i / 5.0 + r.randf() * .5
			var p := Vector3(cos(w) * .19, .53 + r.randf() * .1, sin(w) * .19) if i < 5 else Vector3(0, .76, 0)
			var q := r.randf_range(.17, .22) if i < 5 else .24
			c.ball(p, Vector3(q, q * .88 * tall, q), col.darkened(.32 if kind < 10 else .2), col.lightened(.14), 9, 6)
	_kinds[key] = c.mesh()
	return _kinds[key]

## The same for far away, white, so that its color comes with the place: all round trees are one mesh. [mesh, color]
static func tree_far(kind: int) -> Array:
	var pine := kind == 9
	var key := ["far", pine]
	if not _kinds.has(key):
		var c := CLAY.new()
		var low := Color(.62, .64, .66)
		if pine:
			for i in 3: c.turned(Vector3(0, .16 + i * .24, 0), [[.21 - i * .05, 0], [.0, .36]], 7, low, Color.WHITE)
		else:
			c.turned(Vector3.ZERO, [[.05, 0], [.04, .5]], 4, Color(.55, .42, .36), Color(.6, .5, .42))
			c.ball(Vector3(0, .74, 0), Vector3(.27, .25, .27), low.lightened(.2), Color.WHITE, 7, 4)
			for i in 3: c.ball(Vector3(cos(i * TAU / 3 + .4) * .18, .55 + .04 * i, sin(i * TAU / 3 + .4) * .18), Vector3(.23, .2, .23), low, Color(.93, .93, .9), 6, 4)
		_kinds[key] = c.mesh()
	var col: Color = Color("5a8f5a") if pine else leaf(kind)
	return [_kinds[key], col.lightened(.1)]
func plant_tree(kind: int, t: Transform3D, col := Color.WHITE, shadow := false):
	var f := tree_far(kind)
	stamp_two(tree(kind), f[0], t, col, f[1] * col, shadow)

## A small tuft for planters: 0-1 green, 2 pink, 3 gold, 4 white.
static func tuft(kind: int) -> Mesh:
	var key := ["tuft", kind]
	if _kinds.has(key): return _kinds[key]
	var c := CLAY.new()
	var col: Color = GREENS[kind % 4]
	for p in [Vector3(-.45, .3, .05), Vector3(.4, .34, -.05)]: c.ball(p, Vector3(.6, .42, .5), col.darkened(.32), col.lightened(.1), 7, 4)
	if kind > 1:
		var f: Color = [Color("ee8fae"), Color("f6c04d"), Color("fff3df")][kind - 2]
		for i in 9: c.ball(Vector3(-.85 + i * .21, .56 + .16 * absf(sin(i * 2.3)), .34 * sin(i * 1.9)), Vector3(.12, .1, .12), f.darkened(.1), f, 4, 2)
	_kinds[key] = c.mesh()
	return _kinds[key]

## kind 0-3 green, 4 pink, 5 gold, 6 white flowers, 7 autumn. 1 m wide and high
static func bush(kind: int) -> Mesh:
	var key := ["bush", kind]
	if _kinds.has(key): return _kinds[key]
	var c := CLAY.new()
	var r := RandomNumberGenerator.new()
	r.seed = kind
	var col: Color = GREENS[kind % 4] if kind < 7 else AUTUMN[1]
	for p in [Vector3(-.35, .34, .05), Vector3(.35, .3, .1), Vector3(0, .5, -.08), Vector3(.02, .3, .34), Vector3(-.05, .28, -.36)]: c.ball(p, Vector3(.4, .38, .4) * r.randf_range(.88, 1.1), col.darkened(.34), col.lightened(.1), 8, 5)
	if kind in [4, 5, 6]:
		var f: Color = [Color("ee8fae"), Color("f6c04d"), Color("fff3df")][kind - 4]
		for i in 13:
			var d := Vector3(r.randfn(), absf(r.randfn()) + .3, r.randfn()).normalized()
			c.ball(Vector3(0, .36, 0) + d * Vector3(.66, .5, .62), Vector3.ONE * .085, f.darkened(.1), f, 5, 3)
	_kinds[key] = c.mesh()
	return _kinds[key]

## Trees and bushes wherever there is room. `kinds` for the trees.
func wood(r: RandomNumberGenerator, n: int, kinds: Array, lo: Vector2, hi: Vector2, size := Vector2(4.5, 8.5), free := 3.0, keep := Callable()):
	for i in n:
		var x := r.randf_range(lo.x, hi.x)
		var z := r.randf_range(lo.y, hi.y)
		var e := room(x, z)
		if e < free or keep.is_valid() and not keep.call(x, z): continue
		var grove: int = absi(hash([int(floor(x / 64.0)), int(floor(z / 64.0))]))       # few kinds in one place: groves, and few draws
		if r.randf() < .74:
			var s := r.randf_range(size.x, size.y)
			var kind: int = kinds[(grove + (r.randi() % 3) * 3) % kinds.size()]
			var t := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled_local(Vector3(s * r.randf_range(.9, 1.15), s, s * r.randf_range(.9, 1.15))), on(x, z, -.1))
			var col := Color.WHITE.darkened(r.randf() * .12)
			if e < 55: plant_tree(kind, t, col, e < 12)
			else: var f := tree_far(kind); stamp_at(f[0], t, f[1] * col, 0.0, false, 0.0, 128.0)
		else: stamp(bush(grove % 4), on(x, z, -.08), r.randf() * TAU, r.randf_range(.8, 1.5), Color.WHITE, 75)

## Hills all around, so that no world ends anywhere.
func hills(c: Vector2, far: float, colors: Array, tall := 34.0):
	for l in 3:
		var cl := CLAY.new()
		var d := far + l * 45.0
		var col: Color = colors[l]
		var last := []
		for i in 73:
			var w := TAU * i / 72
			var y := tall * (.45 + l * .4) * (.62 + .38 * sin(w * 3 + l * 2.1) + .2 * sin(w * 7 + l) + .1 * sin(w * 13 + l * 4))
			var q := Vector3(c.x + cos(w) * d, -4, c.y + sin(w) * d)
			var row := [q, q + Vector3(cos(w) * 30, maxf(5, y) + 4, sin(w) * 30)]
			if i: cl.quad(row[0], last[0], last[1], row[1], col.lightened(.1), col)
			last = row
		var o := KIT.put(self, cl.mesh(), Vector3.ZERO, CLAY.paint())
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- bigger pieces every track uses
## A model of the game standing around. Gone beyond `far` metres; its shadow only when asked.
func prop(path: String, p: Vector3, yaw := 0.0, size = 1.0, far := 170.0, shadow := false) -> Node3D:
	var n := KIT.model(self, path, p, yaw)
	if n == null: return null
	n.scale = Vector3.ONE * size if size is float or size is int else size
	for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		m.visibility_range_end = far
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

## A place beside the lap: near the plan's point `q`, `gap` m behind the wall. Returns [place on the ground, yaw that looks at the road].
func beside(q: Vector2, side: int, gap := 2.0) -> Array:
	var w = track.main
	q *= TRACK.SCALE
	var i: int = w.search(Vector3(q.x, 0, q.y))[0]
	var x: float = (w.wl if side < 0 else w.wr)[i] + gap
	var p: Vector3 = w.p[i] + w.r[i] * side * x
	p.y = maxf(height(p.x, p.z), w.p[i].y - 1.2 if gap < 4 else -99.0)
	var d: Vector3 = -w.r[i] * side
	return [p, atan2(-d.x, -d.z)]
func prop_beside(path: String, q: Vector2, side: int, gap := 2.0, turn := 0.0, size = 1.0, far := 170.0, shadow := false) -> Node3D:
	var b := beside(q, side, gap)
	return prop(path, b[0] + Vector3.DOWN * .04, b[1] + turn, size, far, shadow)

func clay(c: CLAY, p := Vector3.ZERO, yaw := 0.0, far := 0.0, shadow := true) -> MeshInstance3D:
	var o := KIT.put(self, c.mesh(), p, CLAY.paint(), Vector3(0, yaw, 0))
	if far > 0: o.visibility_range_end = far
	if not shadow: o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return o

## Over the start line: two posts of stacked crates, a painted board, flags.
func arch(title: String, col: Color):
	var w = track.main
	var c := CLAY.new()
	var hw: float = maxf(w.wl[0], w.wr[0]) + .7
	for x in [-hw, hw]:
		c.box(Vector3(x, -.3, 0), Vector3(1.5, .9, 1.5), Color("8d8274"), Color("c9bda6"), .12)
		c.box(Vector3(x, .5, 0), Vector3(.9, 6.0, .9), Color("7a4a2e"), Color("b0754a"), .1)
		c.box(Vector3(x, 3.1, 0), Vector3(1.06, .22, 1.06), col.darkened(.1), null, .06)
		c.box(Vector3(x, 6.45, 0), Vector3(1.3, .25, 1.3), Color("e8d7b4"), null, .08)
		c.ball(Vector3(x, 7.05, 0), Vector3.ONE * .48, KIT.HONEY.darkened(.15), KIT.HONEY.lightened(.2), 12, 8)
	c.box(Vector3(0, 5.0, 0), Vector3(hw * 2 - .8, 1.5, .36), col.darkened(.18), col, .1)
	for y in [4.86, 6.42]: c.box(Vector3(0, y, 0), Vector3(hw * 2 - .6, .17, .5), Color("e8d7b4"), null, .05)
	for z in [-.2, .2]:
		for i in 6:
			for j in 2: c.box(Vector3((i - 2.5) * .42 + (hw - 1.9), 5.33 + j * .42, z), Vector3(.42, .42, .06), Color("2c2320") if (i + j) % 2 else Color("fff4dc"), null, .01)
			for j in 2: c.box(Vector3((i - 2.5) * .42 - (hw - 1.9), 5.33 + j * .42, z), Vector3(.42, .42, .06), Color("2c2320") if (i + j) % 2 else Color("fff4dc"), null, .01)
	var yaw: float = w.yaw(0)
	clay(c, w.p[0], yaw)
	for z in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = title
		l.font = KIT.display(800)
		l.font_size = 128
		l.pixel_size = .0074
		l.modulate = Color("fff4dc")
		l.outline_modulate = col.darkened(.55)
		l.outline_size = 22
		l.position = w.p[0] + Basis(Vector3.UP, yaw) * Vector3(0, 5.72, z * .22)
		l.rotation.y = yaw + (0.0 if z > 0 else PI)
		l.double_sided = false
		l.visibility_range_end = 140
		add_child(l)

## Puffy clouds far away.
func clouds(r: RandomNumberGenerator, n := 13, col := Color("fff6ea"), low := Color("dfe3e6")):
	var c := CLAY.new()
	for i in 5:
		var x := (i - 2) * 1.0
		c.ball(Vector3(x, .1 * (2 - absi(i - 2)), sin(i * 2.0) * .3), Vector3(1.0, .62 + .2 * (2 - absi(i - 2)), .8), low, col, 12, 8)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = c.mesh()
	mm.instance_count = n
	for i in n:
		var a := TAU * (i + r.randf() * .7) / n
		var d := r.randf_range(300, 420)
		var s := r.randf_range(11, 24)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a + PI / 2).scaled_local(Vector3(s * 1.3, s * .62, s)), Vector3(cos(a) * d, r.randf_range(85, 170), sin(a) * d)))
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.material_override = m
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)

func balloon(p: Vector3, size: float, a: Color, b: Color):
	var c := CLAY.new()
	for i in 12:
		var w := TAU * i / 12
		var u := TAU * (i + 1) / 12
		var col := [a, b, Color("fff0d2")][i % 3] as Color
		var last := []
		for q in 9:
			var t := q / 8.0
			var rad := sin(PI * pow(t, .72)) * 1.0 + .16 * (1 - t)
			var y := t * 2.5
			var row := [Vector3(cos(w) * rad, y, sin(w) * rad), Vector3(cos(u) * rad, y, sin(u) * rad)]
			if q: c.quad(last[1], last[0], row[0], row[1], col.darkened(.2 * (1 - t)), col)
			last = row
	c.box(Vector3(0, -.95, 0), Vector3(.5, .36, .5), Color("7a4a2e"), Color("b98452"), .06)
	for x in [-.2, .2]: for z in [-.2, .2]: c.stick(Vector3(x, -.6, z), Vector3(x * .75, .05, z * .75), .018, Color("5b3a28"), 4)
	var o := clay(c, p, p.x, 0.0, false)
	o.scale = Vector3.ONE * size
	if not race.calm:
		var phase := [p.x]
		live.append(func(dt: float):
			phase[0] += dt * .25
			o.position = p + Vector3(sin(phase[0]) * 3.0, cos(phase[0] * 1.6) * 1.7, 0))

## A vault over the road from the plan's point a to b: stone mouths, ribs, lamps, grass on top.
func tunnel(a: Vector2, b: Vector2, high := 6.2):
	var w = track.main
	var i: int = w.search(Vector3(a.x, 0, a.y) * TRACK.SCALE)[0]
	var e: int = w.search(Vector3(b.x, 0, b.y) * TRACK.SCALE)[0]
	var n: int = w.idx(e - i)
	var stone := CLAY.a(look.stone, .8)
	var c := CLAY.new()
	var arc := func(hw: float, top: float, q: int) -> Vector2:
		var t := PI * q / 12.0
		return Vector2(-cos(t) * hw, maxf(-.5, pow(sin(t), .62) * top) if q > 0 and q < 12 else -.6)
	var row := func(k: int, hw: float, top: float) -> Array:
		var j: int = w.idx(k)
		var out := []
		for q in 13:
			var o: Vector2 = arc.call(hw, top, q)
			out.append(w.p[j] + w.r[j] * o.x + Vector3.UP * o.y)
		return out
	var wide: float = maxf(w.wl[i], w.wr[i]) + .45
	for k in n:
		var p: Array = row.call(i + k, wide, high)
		var q: Array = row.call(i + k + 1, wide, high)
		var g: Array = row.call(i + k, wide + 3.4, high + 1.3)
		var h2: Array = row.call(i + k + 1, wide + 3.4, high + 1.3)
		for s in 12:
			c.quad(q[s], q[s + 1], p[s + 1], p[s], stone.darkened(.22 if s in [0, 11] else .3), stone.darkened(.3))
			c.quad(g[s], g[s + 1], h2[s + 1], h2[s], look.grass.darkened(.1), look.grass)
		if k % 3 == 1:      # ribs of wood and a lamp
			var f: Vector3 = w.f[w.idx(i + k)]
			for s in 12: c.stick(p[s] - (p[s] - w.p[w.idx(i + k)]) * .02, p[s + 1] - (p[s + 1] - w.p[w.idx(i + k)]) * .02, .2, Color("8a5a3a"), 6)
			c.box(w.p[w.idx(i + k)] + Vector3.UP * (high - .75), Vector3(.5, .34, .5), CLAY.a(Color("ffd98a"), .25), null, .1)
			c.stick(w.p[w.idx(i + k)] + Vector3.UP * (high - .5), w.p[w.idx(i + k)] + Vector3.UP * high, .05, Color("3a2c24"), 5)
	for m in [i, i + n]:       # the two mouths
		var out: Vector3 = w.f[w.idx(m)] * (-1.0 if m == i else 1.0)
		var p: Array = row.call(m, wide, high)
		var g: Array = row.call(m, wide + 3.7, high + 1.9)
		for s in 12:
			var d := out * .35
			var t := [p[s] + d, p[s + 1] + d, g[s + 1] + d, g[s] + d]
			if m != i: t = [t[1], t[0], t[3], t[2]]
			c.quad(t[1], t[0], t[3], t[2], stone.lightened(.04 if s % 2 else .12))
			if m == i: c.quad(p[s] - out * .3, p[s + 1] - out * .3, p[s + 1] + d, p[s] + d, stone.darkened(.05))
			else: c.quad(p[s + 1] - out * .3, p[s] - out * .3, p[s] + d, p[s + 1] + d, stone.darkened(.05))
			var a1: Vector3 = g[s] + d
			var b1: Vector3 = g[s + 1] + d
			c.stick(a1, b1, .3, look.stone.lightened(.25), 6)
	clay(c)
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for k in n * 2:
		var j: int = w.idx(i + 1 + r.randi() % maxi(1, n - 2))
		var q := r.randi_range(3, 9)
		var o: Vector2 = arc.call(wide + 3.2, high + 1.1, q)
		var at: Vector3 = w.p[j] + w.r[j] * o.x + Vector3.UP * o.y
		if k % 3 == 0: plant_tree(r.randi() % 9, Transform3D(Basis(Vector3.UP, k).scaled_local(Vector3.ONE * r.randf_range(2.6, 4.2)), at + Vector3.DOWN * .4))
		else: stamp(bush(r.randi() % 5), at + Vector3.DOWN * .15, k, r.randf_range(.7, 1.2), Color.WHITE, 130)

## People and flags where the race begins and ends.
func party(q: Vector2, side: int, n := 5):
	var b := beside(q, side, 3.2)
	var turn := Basis(Vector3.UP, b[1])
	var c := CLAY.new()
	for r in 3:
		c.box(Vector3(0, -1.2, r * 1.15), Vector3(9.4, 1.75 + r * .55, 1.15), Color("8a5a3a"), Color("c38f5f").lightened(r * .04), .05)
		c.box(Vector3(0, .53 + r * .55, r * 1.15 + .2), Vector3(9.5, .09, .62), Color("dcae78"), null, .03)
	for x in [-4.9, 4.9]: c.box(Vector3(x, -1.2, 1.2), Vector3(.22, 5.6, .22), Color("6b4a35"), Color("8d6446"), .05)
	for i in 8:
		var x := -4.9 + i * 1.225
		var col := KIT.RUST if i % 2 else Color("fff0d2")
		c.quad(Vector3(x, 3.55, -1.0), Vector3(x + 1.225, 3.55, -1.0), Vector3(x + 1.225, 4.5, 1.2), Vector3(x, 4.5, 1.2), col)
		c.quad(Vector3(x + 1.225, 3.55, 3.4), Vector3(x, 3.55, 3.4), Vector3(x, 4.5, 1.2), Vector3(x + 1.225, 4.5, 1.2), col)
		c.quad(Vector3(x + 1.225, 3.54, -1.0), Vector3(x, 3.54, -1.0), Vector3(x, 4.49, 1.2), Vector3(x + 1.225, 4.49, 1.2), col.darkened(.35))
		c.quad(Vector3(x, 3.54, 3.4), Vector3(x + 1.225, 3.54, 3.4), Vector3(x + 1.225, 4.49, 1.2), Vector3(x, 4.49, 1.2), col.darkened(.35))
		c.tri(Vector3(x, 3.56, -1.0), Vector3(x + .61, 3.15, -1.02), Vector3(x + 1.225, 3.56, -1.0), col.darkened(.06))
	clay(c, b[0], b[1], 200)
	var spots := []
	for i in n: spots.append(b[0] + turn * Vector3(-3.7 + i * 7.4 / maxi(1, n - 1), .6 + (i % 3) * .55, (i % 3) * 1.15 - .1))
	race.crowd(spots, b[0] + turn * Vector3(0, 0, -30))
	for i in range(race._crowd.size() - n, race._crowd.size()):
		for m: GeometryInstance3D in race._crowd[i][1].find_children("*", "GeometryInstance3D", true, false): m.visibility_range_end = 75

func flags(a: Vector3, b: Vector3, sag := 1.2):      # a line of bunting between two poles
	KIT.bunting(self, a, b, [], sag)
	for m in [get_child(get_child_count() - 1)]: m.visibility_range_end = 130; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
func pole(p: Vector3, h2: float, col := Color("6b4a35")):
	if not _kinds.has("pole"):
		var c := CLAY.new()
		c.pole(Vector3.ZERO, .11, 1.0, Color(.75, .75, .75), Color.WHITE, .08, 8)
		_kinds.pole = c.mesh()
	stamp(_kinds.pole, p, 0, Vector3(1, h2, 1), col, 150)
## Flags from side to side over the road, `n` times from a point on.
func flags_over(q: Vector2, n := 3, every := 9.0, high := 6.2):
	var w = track.main
	var s: float = w.search(Vector3(q.x, 0, q.y) * TRACK.SCALE)[0] * w.step
	for i in n:
		var at := s + i * every
		var k: int = w.idx(int(at / w.step))
		var a: Vector3 = w.p[k] - w.r[k] * (w.wl[k] + .9)
		var b: Vector3 = w.p[k] + w.r[k] * (w.wr[k] + .9)
		for p in [a, b]: pole(p + Vector3.DOWN * 1.0, high + 1.0)
		flags(a + Vector3.UP * (high - .1), b + Vector3.UP * (high - .1), 1.0)

func fog(e: Environment, col: Color, from := 110.0, to := 560.0, much := .8):
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = col
	e.fog_depth_begin = from; e.fog_depth_end = to
	e.fog_density = much
	e.fog_sky_affect = 0.0
	e.fog_depth_curve = 1.2

## Granite, 1 m. kind 0-2
static func rock(kind: int) -> Mesh:
	var key := ["rock", kind]
	if _kinds.has(key): return _kinds[key]
	var c := CLAY.new()
	var col := CLAY.a([Color("a79c92"), Color("938a84"), Color("b8aa9a")][kind], .8)
	var k0 := 0
	for q in [[Vector3(0, .22, 0), Vector3(.56, .42, .46)], [Vector3(.3, .1, .16), Vector3(.36, .26, .34)]]:
		c.ball(q[0], q[1], col.darkened(.3), col.lightened(.1), 7, 5)
		for i in range(k0, c.v.size()):
			var p: Vector3 = c.v[i]
			var d := sin(p.x * 7 + kind * 2) * .5 + sin(p.z * 8 + kind) * .5
			c.v[i] = q[0] + (p - q[0]) * (1 + d * .16)
			c.v[i].y = minf(c.v[i].y, q[0].y + q[1].y * .72)
		k0 = c.v.size()
	_kinds[key] = c.mesh()
	return _kinds[key]
func creek_x(z: float) -> float:
	var best := 0.0
	var d := INF
	for p in river_points(): if absf(p.z - z) < d: d = absf(p.z - z); best = p.x
	return best

func reeds(p: Vector3, n: int, wide: float, r: RandomNumberGenerator):
	if not _kinds.has("reed"):
		var c := CLAY.new()
		for i in 7:
			var a := i * 2.4
			var o := Vector3(cos(a), 0, sin(a)) * .22
			c.stick(o * .5, o * 1.7 + Vector3.UP * (1.1 + .12 * (i % 3)), .022, Color("6f8f45"), 4, Color("a9b860"))
			if i % 2: c.pole(o * 1.55 + Vector3.UP * (1.0 + .12 * (i % 3)), .055, .3, Color("6b3f26"), Color("8a5636"), -1, 6)
		_kinds.reed = c.mesh()
	for i in n:
		var a := r.randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * wide * sqrt(r.randf())
		if absf(_read(edge, q.x, q.z)) < 1.0 or _read(edge, q.x, q.z) < 0 and not height(q.x, q.z) < track.water + .3: continue
		q.y = height(q.x, q.z) - .15
		stamp(_kinds.reed, q, a, r.randf_range(.9, 1.6), Color.WHITE, 110)
func pads_on_water(p: Vector3, n: int, wide: float, r: RandomNumberGenerator):
	if not _kinds.has("lilypad"):
		var c := CLAY.new()
		c.turned(Vector3.ZERO, [[0, 0], [.96, .0], [1.0, .05], [.95, .07], [0, .06]], 12, Color("4f8a48"), Color("78ad55"))
		_kinds.lilypad = c.mesh()
		var f := CLAY.new()
		for i in 7: f.ball(Vector3(cos(i * .9) * .16, .18, sin(i * .9) * .16), Vector3(.1, .16, .1), Color("f3b2c4"), Color("ffe3ea"), 6, 4)
		_kinds.lilyflower = f.mesh()
	for i in n:
		var a := r.randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * wide * sqrt(r.randf())
		if height(q.x, q.z) > track.water - .25: continue
		q.y = track.water + .02
		var s := r.randf_range(.4, 1.0)
		stamp(_kinds.lilypad, q, a, s, Color.WHITE, 110)
		if i % 4 == 0: stamp(_kinds.lilyflower, q + Vector3.UP * .05, a, 1.4, Color.WHITE, 80)
