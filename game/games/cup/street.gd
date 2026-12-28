extends RefCounted
## Main Street Dash: downtown in the blue hour, lights on.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const TOWN := preload("res://games/cup/town.gd")
static func v(x: float, z: float) -> Vector2: return Vector2(x, z)
var l: Node3D
var t: RefCounted
var fronts := []
var n_front := 0
var plain := {}
var taken := []                   # middles and radii of what stands there already

func build(race: Node, land: Node3D):
	l = land
	t = race.track
	l.build(t, {"grass": Color("6f7f52"), "verge": Color("b3a698"), "sidewalk": true, "stone": Color("a08f86"), "night": 1.0, "brick": Color("a85e45"),
		"road": [Color("8a7f86"), Color("a07858"), Color("a66a58"), Color("a88a68"), Color("9a8f8c"), Color("a98360")],
		"hills": func(x, z): return clampf(1.8 - z * .017, 0, 4) + smoothstep(170.0, 330.0, Vector2(x - 60, z - 10).length()) * 10.0,
		"paint": func(x, z, e, g):
			if e < 13: return Color(Color("a79a90"), 0.0)
			return g.lerp(Color("8a8a5a"), .5 + .5 * sin(x * .05) * sin(z * .06))})
	race.env = race.light(Color("4f5c98"), Color("ffb27a"), Vector3(-24, 62, 0), 1.05, .74, Color("f3a97c"))
	race.env.ambient_light_color = Color("a9a2d6")
	l.fog(race.env, Color("c98f8c"), 70.0, 420.0, .85)
	var g := RandomNumberGenerator.new()
	g.seed = 23
	for i in 8: fronts.append(TOWN.front(i))
	# ---- the start on Main Street
	l.arch("Main Street Dash", Color("b5482f"))
	l.party(v(0, 30), 1, 5)
	_kept(v(0, 30), 1, 8)
	l.party(v(0, 78), 1, 4)
	_kept(v(0, 78), 1, 8)
	# ---- brick fronts wall to wall
	_row(v(0, 92), v(0, -68), -1)
	_row(v(0, 92), v(0, -68), 1)
	_row(v(14, -85), v(66, -85), -1)
	_row(v(14, -85), v(66, -85), 1)
	_row(v(80, -72), v(80, -38), -1)
	_row(v(68, -25), v(40, -25), 1)
	_row(v(44, -2), v(120, -2), -1)
	_row(v(110, 66), v(58, 64), 0)
	_row(v(56, 64), v(96, 64), 1)
	_row(v(44, 34), v(44, 54), 1)
	_row(v(96, 108), v(14, 108), 1)
	rows_done()
	# ---- the plaza in the first hairpin: tents, tables
	for q in [[44, -14, 1, .0], [48, -13, 3, .4], [52, -14, 5, .1], [57, -13.4, 2, -.3], [62, -14, 6, .2]]: l.prop("props/market_tent_%d.glb" % q[2], l.on(q[0] * 1.09, q[1] * 1.09), q[3], 1.35, 130, true)
	for q in [[68, -13.5], [73, -13.5], [60, 10], [68, 9.6], [84, 10], [92, 9.6], [100, 10]]: l.prop("props/patio_table_set.glb", l.on(q[0] * 1.09, q[1] * 1.09), q[0], 1.4, 80)
	for q in [[76, 10, 4], [108, 10, 1], [114, 9.6, 3]]: l.prop("props/market_tent_%d.glb" % q[2], l.on(q[0] * 1.09, q[1] * 1.09), .2, 1.35, 130, true)
	l.prop("vehicles/trolley.glb", l.on(80 * 1.09, 43 * 1.09), PI / 2, 1.15, 110, true)
	# ---- Fluor Field: the tall green wall
	_green_wall(v(110, 72), v(66, 108))
	# ---- lamps, street trees, strings of lights
	var lamp := TOWN.lamp()
	var trees := [TOWN.lit_tree(l, 0), TOWN.lit_tree(l, 1)]
	var w = t.main
	var from: int = w.search(Vector3(110, 0, 72) * t.SCALE)[0] - 2
	var to: int = w.search(Vector3(66, 0, 108) * t.SCALE)[0] + 2
	for i in range(0, w.n, 7):
		for side in [-1, 1]:
			if t.side_kind[0][0 if side < 0 else 1][i] == "": continue
			if absf(w.bend[i]) > 1.0 / 40 and w.bend[i] * side > 0: continue
			if side < 0 and w.idx(i - from) <= w.idx(to - from): continue        # the green wall stands here
			var p: Vector3 = w.p[i] + w.r[i] * side * ((w.wl if side < 0 else w.wr)[i] + 1.25)
			if l._read(l.edge, p.x, p.z) < .5 or t.beside_roof(p): continue
			p.y = w.p[i].y - .05
			if (i / 7) % 2 == int(side > 0): l.stamp(lamp, p, w.yaw(i * w.step), 1.15, Color.WHITE, 130)
			else: l.stamp(trees[(i / 7) % 2], p, i, g.randf_range(.92, 1.15), Color.WHITE, 130, true)
	var c := CLAY.new()
	var k := 0
	for q in [[v(0, 88), 9], [v(0, -60), 2], [v(30, 108), 4], [v(30, -85), 4], [v(62, -2), 5]]:
		var s: float = w.search(Vector3(q[0].x, 0, q[0].y) * t.SCALE)[0] * w.step
		c = CLAY.new()
		for i in q[1]:
			var a := _post(s + i * 8.0, -1 if i % 2 else 1)
			var b := _post(s + (i + 1) * 8.0, 1 if i % 2 else -1)
			TOWN.string_of_lights(c, a, b, .8)
		l.clay(c, Vector3.ZERO, 0, 0, false)
		k += 1
	# ---- the town goes on
	var towers := []
	for i in 4: towers.append(TOWN.tower(i))
	for i in 64:
		var a := TAU * i / 64 + g.randf() * .05
		var d := g.randf_range(.0, 1.0)
		var p := Vector3(70 + cos(a) * lerpf(138, 230, d), 0, 12 + sin(a) * lerpf(150, 240, d))
		if l._read(l.edge, p.x, p.z) < 26 and absf(l._read(l.edge, p.x, p.z)) < 900 and l._read(l.edge, p.x, p.z) > -50: continue
		l.stamp(towers[i % 4], l.on(p.x, p.z, -.5), round(a / (PI / 2)) * PI / 2 + g.randf_range(-.1, .1), Vector3(1, g.randf_range(.7, 1.2), 1))
	l.prop("landmarks/hyatt_regency_lod1.glb", l.on(-2, -168, -.4), PI, 1.0, 0.0)
	l.wood(g, 420, [0, 1, 2, 3, 8], Vector2(-120, -170), Vector2(260, 200), Vector2(4.5, 8), 9.0, _clear)
	l.hills(Vector2(60, 0), 370, [Color("6d6a86"), Color("8a7a96"), Color("b08a98")], 80.0)
	l.clouds(g, 11, Color("f7b99a"), Color("8f7fae"))
	l.balloon(Vector3(150, 62, -120), 9, Color("dd6b3f"), Color("ffcf6b"))

## The plain copies of the houses, one mesh for each cell: seen from far away, and what throws the shadow. After the last row.
func rows_done():
	for cell in plain:
		plain[cell].xf = Transform3D()
		var m: Mesh = plain[cell].mesh()
		for k in 2:
			var o := KIT.put(l, m, Vector3.ZERO, CLAY.paint())
			o.custom_aabb = AABB(Vector3(cell.x * 64.0 - 4, -6, cell.y * 64.0 - 4), Vector3(72, 40, 72))
			if k: o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; o.visibility_range_end = 105.0
			else: o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; o.visibility_range_begin = 85.0

func _post(s: float, side: int) -> Vector3:
	var w = t.main
	var i: int = w.idx(int(s / w.step))
	return w.p[i] + w.r[i] * side * ((w.wl if side < 0 else w.wr)[i] + 1.4) + Vector3.UP * 6.4
func _kept(q: Vector2, side: int, r: float):
	var b: Array = l.beside(q, side, 4.0)
	taken.append([Vector2(b[0].x, b[0].z), r])
func _clear(x: float, z: float) -> bool: return not taken.any(func(q): return q[0].distance_to(Vector2(x, z)) < q[1] + 2.5)

## Fronts shoulder to shoulder from the plan's point a to b (in the lap's direction), wherever there is room for them.
func _row(a: Vector2, b: Vector2, side: int):
	if side == 0: return
	var w = t.main
	var s: float = w.search(Vector3(a.x, 0, a.y) * t.SCALE)[0] * w.step
	var e: float = w.search(Vector3(b.x, 0, b.y) * t.SCALE)[0] * w.step
	if e < s: e += w.length
	while s < e:
		var f: Array = fronts[n_front % fronts.size()]
		n_front += 3 if n_front % 5 else 4
		var wide: float = f[1]
		var i: int = w.idx(int((s + wide * .5) / w.step))
		var r: Vector3 = w.r[i] * side
		var gap: float = (w.wl if side < 0 else w.wr)[i] + 3.0
		var p: Vector3 = w.p[i] + r * gap
		var fine := true
		for q in [Vector2(-.5, .0), Vector2(.5, .0), Vector2(-.5, 6.0), Vector2(.5, 6.0), Vector2(0, 6.0)]:
			var o: Vector3 = p + w.f[i] * q.x * wide + r * q.y
			if t.beside_roof(o) or l._read(l.edge, o.x, o.z) < (1.2 if q.y > 0 else 2.0) or taken.any(func(k): return k[0].distance_to(Vector2(o.x, o.z)) < k[1]): fine = false
		if fine:
			p.y = w.p[i].y - .25
			var d := -r
			var turn := atan2(-d.x, -d.z)
			l.stamp_at(f[0], Transform3D(Basis(Vector3.UP, turn), p), Color.WHITE, -85.0)
			var cell := Vector2i((Vector2(p.x, p.z) / 64.0).floor())
			if not plain.has(cell): plain[cell] = CLAY.new()
			TOWN.front_far(fronts.find(f), plain[cell].at(p, turn))
			taken.append([Vector2(p.x, p.z) + Vector2(r.x, r.z) * 3, wide * .48])
			s += wide + .05
		else: s += 2.0

func _green_wall(a: Vector2, b: Vector2):
	var w = t.main
	var i: int = w.search(Vector3(a.x, 0, a.y) * t.SCALE)[0]
	var e: int = w.search(Vector3(b.x, 0, b.y) * t.SCALE)[0]
	var p0: Vector3 = w.p[i] - w.r[i] * (w.wl[i] + 2.4)
	var p1: Vector3 = w.p[e] - w.r[e] * (w.wl[e] + 2.4)
	var foot := minf(p0.y, p1.y) - .4
	var row := []         # two straight walls that meet behind the corner
	var k0 := int(absf(p1.z - p0.z) / 3.0)
	var k1 := int(absf(p1.x - p0.x) / 3.0)
	for q in k0: row.append([Vector3(p0.x, foot, lerpf(p0.z, p1.z, float(q) / k0)), Vector3(1, 0, 0)])
	row.append([Vector3(p0.x, foot, p1.z), Vector3(.7, 0, .7)])
	for q in range(1, k1 + 1): row.append([Vector3(lerpf(p0.x, p1.x, float(q) / k1), foot, p1.z), Vector3(0, 0, 1)])
	var green := Color("2f6a4a")
	var c := CLAY.new()
	c.pull(row, [[0, 0], [0, 8.6], [.6, 8.6], [.6, 0]], func(q): return [green.darkened(.22 if q % 3 else .28), green.lightened(.05 if q % 3 else .0)])
	c.pull(row, [[-.1, 8.5], [-.1, 8.85], [.7, 8.85], [.7, 8.5]], Color("f2c84a"))
	c.pull(row, [[-.06, .0], [-.06, .5], [0, .5]], Color("c98a52"))
	l.clay(c)
	for q in row: taken.append([Vector2(q[0].x, q[0].z), 5.0])
	var m: Array = [Vector3(p0.x - 9.5, foot, p1.z), Vector3(0, 0, 1)]      # straight ahead for everybody who comes down the hill
	var yaw := atan2(m[1].x, m[1].z) + PI + PI      # its face looks at the road
	var s := CLAY.new()
	s.box(Vector3(0, 2.2, -.35), Vector3(13, 5.2, .4), Color("234f39"), Color("2c6146"), .08)
	s.box(Vector3(0, 7.2, -.42), Vector3(13.4, .22, .5), Color("fff0d2"), null, .05)
	for y in 2: for x in 10: s.box(Vector3((x - 4.5) * 1.05 + .7, 3.0 + y * 1.35, -.6), Vector3(.86, 1.05, .08), Color("16382a"), null, .02)
	var o: MeshInstance3D = l.clay(s, m[0] + Vector3.DOWN * 2.6, yaw)
	o.scale = Vector3.ONE * 1.42
	for q in [["FLUOR FIELD", 6.55, 150, Color("fff0d2")], ["GUEST  0 1 0 0 2 0", 4.9, 92, Color("ffe08a")], ["HOME  2 0 0 1 0 1", 3.55, 92, Color("ffe08a")]]:
		var t3 := Label3D.new()
		t3.text = q[0]; t3.font = KIT.text_font(800); t3.font_size = q[2]; t3.pixel_size = .0072
		t3.modulate = q[3]; t3.outline_size = 0; t3.position = Vector3(0, q[1], -.68); t3.rotation.y = PI
		t3.visibility_range_end = 120
		o.add_child(t3)
	for x in [3, k0 + 2, row.size() - 4]:        # floodlights
		var f := CLAY.new()
		f.pole(Vector3.ZERO, .28, 17, Color("8d8f92"), Color("c5c6c4"), .16)
		f.box(Vector3(0, 16, -.2), Vector3(4.4, 2.6, .3), Color("6b6e70"), null, .06)
		for a2 in 4: for b2 in 2: f.ball(Vector3((a2 - 1.5) * 1.0, 16.7 + b2 * 1.15, -.42), Vector3(.4, .4, .16), Color(1, .95, .8, .25), null, 8, 5)
		var p: Vector3 = row[x][0] + row[x][1] * 3.0
		l.clay(f, p, atan2(row[x][1].x, row[x][1].z) + PI + PI)
