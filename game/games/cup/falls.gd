extends RefCounted
## Falls Park Plunge: the gardens around the falls of the Reedy on a clear morning in April, and the bridge that hangs from two masts.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const TOWN := preload("res://games/cup/town.gd")
const STREET := preload("res://games/cup/street.gd")
const GRASS := Color("71994a")
static func v(x: float, z: float) -> Vector2: return Vector2(x, z)
var l: Node3D
var t: RefCounted

static func level(z: float) -> float: return 4.4 if z < 7.5 else (2.6 if z < 12.5 else (.9 if z < 17.5 else -.9))

func build(race: Node, land: Node3D):
	l = land
	t = race.track
	t.water = -.9
	l.build(t, {"grass": GRASS, "verge": Color("9fa75f"), "bank": Color("a2957f"), "stone": Color("b0a490"), "deck_side": Color("b9bdb8"), "rail": Color("d5d8d2"), "legs": false,
		"road": [Color("857c78"), Color("b58a62"), Color("b98a6c"), Color("c39a6a"), Color("a39a8c"), Color("b79a76")],
		"river_height": level, "flow": Vector2(0, 1.5),
		"hills": func(x, z): return lerpf(1.3, 6.2, smoothstep(26.0, 4.0, z)) + smoothstep(22.0, 105.0, x) * 4.0 + smoothstep(-34.0, -96.0, x) * 3.5 + sin(x * .05) * .5 + sin(z * .043) * .6 + smoothstep(170.0, 330.0, Vector2(x - 10, z).length()) * 18.0,
		"paint": func(x, z, e, g): return g.lerp(Color("93ad58"), clampf(.5 + .5 * sin(x * .06) * sin(z * .05 + x * .02), 0, 1) * .5)})
	race.env = race.light(Color("6fb3e4"), Color("ffedc8"), Vector3(-48, 146, 0), 1.3, .72, Color("e6f0ea"))
	l.fog(race.env, Color("d9e8e4"))
	var g := RandomNumberGenerator.new()
	g.seed = 31
	# ---- the start on the hill, the town's edge behind it
	l.arch("Falls Park Plunge", Color("2f7f8a"))
	l.party(v(100, 14), -1, 5)
	l.party(v(100, 46), -1, 4)
	l.flags_over(v(100, 62), 2, 12.0)
	var s := STREET.new()
	s.l = l; s.t = t
	for i in 8: s.fronts.append(TOWN.front(i))
	s._row(v(100, 66), v(100, -56), 1)
	s._row(v(82, -70), v(50, -70), 1)
	s.rows_done()
	var towers := []
	for i in 4: towers.append(TOWN.tower(i))
	for i in 34:
		var a := lerpf(-2.3, .95, i / 33.0) + g.randf_range(-.03, .03)
		var p := Vector3(10 + cos(a) * g.randf_range(165, 240), 0, sin(a) * g.randf_range(150, 235))
		if l._read(l.edge, p.x, p.z) > 34: l.stamp(towers[i % 4], l.on(p.x, p.z, -.6), round(a / (PI / 2)) * PI / 2 + g.randf_range(-.1, .1), Vector3(1, g.randf_range(.7, 1.25), 1))
	l.prop("landmarks/hyatt_regency_lod1.glb", l.on(20, -190, -.4), PI, 1.0, 0.0)
	# ---- the falls
	_falls(race, g)
	_bridge()
	# ---- gardens: beds, lawns, statues, benches
	for q in [[52, -8, 6.5], [58, 34, 8.0], [66, 8, 5.0], [-34, -6, 5.0], [-36, 60, 7.0], [30, 62, 6.0], [62, 60, 6.0]]: _bed(Vector3(q[0], 0, q[1]) * t.SCALE, q[2], g)
	for q in [[-102, 49, 6.0], [-95, 73, 4.5]]: _bed(Vector3(q[0], 0, q[1]) * t.SCALE, q[2], g)
	l.prop("props/gazebo.glb", l.on(74 * 1.09, 26 * 1.09), .4, 1.5, 180, true)
	l.prop("props/statue_max_heller.glb", l.on(58 * 1.09, 34 * 1.09, .2), .8, 1.8, 120)
	l.prop("props/statue_joel_poinsett.glb", l.on(-36 * 1.09, 60 * 1.09, .2), 2.4, 1.8, 120)
	for q in [[84, 40, "market_tent_2"], [80, 52, "market_tent_5"], [70, 46, "patio_table_set"], [76, 60, "patio_table_set"], [64, 20, "picnic_table"], [48, 10, "picnic_table"], [-46, 8, "patio_table_set"], [-42, -18, "market_tent_4"]]:
		l.prop("props/%s.glb" % q[2], l.on(q[0] * 1.09, q[1] * 1.09), q[0], 1.35, 120, q[2].begins_with("market"))
	for q in [[60, -70], [100, 34], [80, -36], [40, -24], [26, 4], [0, 36], [-40, 36], [-58, 10], [-83, 10], [-83, 50]]:
		for side in [-1, 1]: l.prop_beside("props/bench.glb", v(q[0], q[1]), side, 1.5, PI, 1.3, 75)
	for q in [[100, 0], [60, -47], [-58, 20], [-83, 34], [46, -24]]: l.prop_beside("props/sidewalk_planter.glb", v(q[0], q[1]), 1, 1.0, 0, 1.5, 75)
	var lamp := TOWN.lamp()
	for q in [[100, 72], [100, 54], [100, -8], [100, -36], [38, -24], [26, 22], [10, 36], [-24, 36], [-58, 22], [-58, -16], [-83, -10], [-83, 28], [-83, 58], [-60, 82], [62, 82]]:
		var b: Array = l.beside(v(q[0], q[1]), 1, 1.0)
		if t.beside_roof(b[0]): continue
		l.stamp(lamp, b[0], b[1] + PI / 2, 1.15, Color.WHITE, 110)
	# ---- the river below
	for q in [[-20, 44], [6, 46], [-24, 66], [2, 70], [-12, 96], [14, 104]]: l.reeds(Vector3(q[0], 0, q[1]) * t.SCALE, 20, 6.0, g)
	for q in [50, 58, 66, 74]: l.prop("wildlife/mallard.glb", Vector3(l.creek_x(q * 1.09) + sin(q) * 3, t.water, q * 1.09), q, 1.5, 80)
	l.prop("wildlife/great_blue_heron.glb", Vector3(l.creek_x(50) + 8.0, t.water + .1, 50), 1.0, 1.8, 100)
	# ---- trees in bloom, woods, hills, sky
	var keep := func(x, z):
		if z > -2 and z < 62 and absf(x + 10) < 24: return false          # the falls stay in view
		return not s.taken.any(func(q): return q[0].distance_to(Vector2(x, z)) < q[1] + 3.5) and not beds.any(func(q): return Vector2(q.x - x, q.z - z).length() < q.y)
	l.border(g, [10, 1, 0, 11, 2, 10, 8, 3], [2, 4, 3, 0], keep, .62)
	l.wood(g, 1000, [0, 10, 1, 2, 11, 8, 3, 10, 2, 0, 9, 1], Vector2(-190, -165), Vector2(210, 190), Vector2(4.5, 8.5), 3.0, keep)
	l.wood(g, 480, [0, 1, 8, 9, 2, 3], Vector2(-320, -280), Vector2(330, 300), Vector2(8, 14), 60.0)
	l.hills(Vector2(8, 5), 370, [Color("7fa367"), Color("8bb0a4"), Color("a6c3cc")], 74.0)
	l.clouds(g)
	l.balloon(Vector3(-60, 62, -150), 9, Color("2f8f8a"), Color("f7b84b"))
	l.balloon(Vector3(-170, 70, 60), 8, Color("dd6b3f"), Color("f0a9b8"))

var beds := []
func _bed(p: Vector3, r: float, g: RandomNumberGenerator):       # a round bed: stone ring, rows of flowers
	if l.room(p.x, p.z) < r * .6: return
	beds.append(Vector3(p.x, r + 1.5, p.z))
	var y: float = l.height(p.x, p.z)
	var c := CLAY.new()
	var st := CLAY.a(l.look.stone, .8)
	c.turned(Vector3(0, -1.6, 0), [[r, 0], [r, 1.95], [r - .1, 2.05], [r - .5, 2.05], [r - .55, 1.9], [0, 2.1]], 28, st.darkened(.15), st.lightened(.1))
	c.turned(Vector3(0, .3, 0), [[r - .56, 0], [r * .6, .16], [0, .25]], 28, Color("6b4b38"))
	l.clay(c, Vector3(p.x, y, p.z), 0, 170, false)
	for ring in 3:
		var q: float = r * [.78, .52, .24][ring]
		var n := int(q * TAU / 1.05)
		for i in n: l.stamp(l.tuft(2 + (ring + int(r)) % 3), Vector3(p.x + cos(i * TAU / n) * q, y + .38 + .08 * ring, p.z + sin(i * TAU / n) * q), -i * TAU / n + PI / 2, Vector3(.62, .8, .62), Color.WHITE, 100)

func _falls(race: Node, g: RandomNumberGenerator):
	# granite on both sides of each step and in the water
	for f in l.falls:
		var along: Vector3 = (f[1] - f[0]).normalized()
		for i in 15:
			var u := i / 14.0
			var p: Vector3 = f[0].lerp(f[1], u)
			var out := absf(u - .5) * 2
			if out < .5 and g.randf() < .55: continue
			var s := lerpf(1.5, 4.2, out * out) * g.randf_range(.8, 1.2)
			p += f[2] * g.randf_range(-.6, 1.8) + along * g.randf_range(-.5, .5)
			p.y = lerpf(f[4], f[3], .35 + .3 * out) - s * .25
			l.stamp(l.rock(i % 3), p, g.randf() * TAU, Vector3(s, s * g.randf_range(.8, 1.15), s), Color.WHITE, 0.0, true)
		for i in 26:          # white water at the foot
			var p: Vector3 = f[0].lerp(f[1], g.randf_range(.08, .92)) + f[2] * g.randf_range(1.1, 2.6)
			l.stamp(_foam(), Vector3(p.x, f[4] - .12, p.z), g.randf() * TAU, g.randf_range(.5, 1.15), Color.WHITE, 0.0)
	for i in 46:              # and along the banks
		var z := g.randf_range(-40, 84)
		var side := 1.0 if i % 2 else -1.0
		var x: float = l.creek_x(z) + side * g.randf_range(7.5, 12.5)
		if l._read(l.edge, x, z) < 1.5: continue
		var s := g.randf_range(1.2, 3.2)
		l.stamp(l.rock(i % 3), Vector3(x, level(z) - s * .15, z), g.randf() * TAU, Vector3(s, s * .8, s), Color.WHITE, 0.0, true)
	# a rainbow in the spray
	var c := CLAY.new()
	var cols := [Color("e8604c"), Color("f2a04a"), Color("f7dc6a"), Color("7cc576"), Color("5fa8dc"), Color("9a7fd0")]
	for q in 6:
		var last := []
		for i in 31:
			var a := PI * i / 30
			var row := []
			for r in [15.5 - q * .42, 15.5 - (q + 1) * .42]: row.append(Vector3(cos(a) * r, sin(a) * r * .92, 0))
			var col: Color = Color(cols[q], .3 * smoothstep(0.0, .5, sin(a)))
			if i: c.quad(last[0], row[0], row[1], last[1], col)
			last = row
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	var foot: Array = l.falls[-1]
	var mid: Vector3 = (foot[0] + foot[1]) * .5
	var o := KIT.put(l, c.mesh(m), Vector3(mid.x, -2.5, mid.z + 3.0), m)
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# spray, only while somebody is near
	var left := [0.0]
	var drops := func(dt: float):
		left[0] -= dt
		if left[0] > 0: return
		left[0] = .07
		for e in race.eyes:
			if e[0].global_position.distance_squared_to(mid) > 70 * 70: continue
			var p: Vector3 = foot[0].lerp(foot[1], randf_range(.1, .9)) + foot[2] * randf_range(1.2, 3.0)
			race.fx._add(Vector3(p.x, foot[4] + .2, p.z), Vector3(randf_range(-.7, .7), randf_range(2.6, 5.0), randf_range(.5, 3.0)), randf_range(.7, 1.1), randf_range(.16, .38), Color("eef8fa"), 4.0, .8)
			return
	l.live.append(drops)

static var _foam_mesh: Mesh
static func _foam() -> Mesh:
	if _foam_mesh == null:
		var c := CLAY.new()
		for q in [[0, 0, 1.0], [.8, .3, .7], [-.7, .4, .75], [.2, -.7, .6]]: c.ball(Vector3(q[0], 0, q[1]), Vector3(.8, .46, .8) * q[2], Color("b9dfe4"), Color("fbffff"), 7, 4)
		_foam_mesh = c.mesh()
	return _foam_mesh

## Two leaning masts on the outer side, a thick cable over their tops, thin ones down to the edge of the deck.
func _bridge():
	var w = t.main
	var a: int = w.search(Vector3(-42, 0, 82) * t.SCALE)[0]
	var b: int = w.search(Vector3(42, 0, 82) * t.SCALE)[0]
	var n: int = w.idx(b - a)
	var c := CLAY.new()
	var steel := Color("e9ebe6")
	var tops := []
	var feet := []
	for u in [.27, .73]:
		var i: int = w.idx(a + int(n * u))
		var r: Vector3 = w.r[i]
		var f: Vector3 = w.f[i]
		var foot: Vector3 = w.p[i] + r * (w.wr[i] + 2.2)
		var ground: float = l.height(foot.x, foot.z) - .5
		var top: Vector3 = foot + r * 6.0 + f * (3.0 if u > .5 else -3.0) + Vector3.UP * 24.0
		var low: Vector3 = foot + (foot - top) * ((foot.y - ground) / 24.0)
		var y := (top - low).normalized()
		var x := y.cross(Vector3.FORWARD).normalized()
		c.turned(low, [[.55, 0], [.85, (top - low).length() * .5], [.32, (top - low).length()], [0, (top - low).length() + .3]], 14, steel.darkened(.18), steel, Basis(x, y, x.cross(y)))
		c.box(Vector3(low.x, ground - .4, low.z), Vector3(3.4, 1.4, 3.4), CLAY.a(l.look.stone.darkened(.1), .8), CLAY.a(l.look.stone, .8), .1)
		c.ball(top + y * .5, Vector3.ONE * .5, KIT.HONEY, KIT.GOLD, 10, 7)
		tops.append(top); feet.append(int(n * u))
		c.stick(top, low + r * 16.0 + Vector3.UP * .5, .09, steel.darkened(.2), 6)       # held back
	var ends := []
	for i in [a - 3, b + 3]: ends.append(w.p[w.idx(i)] + w.r[w.idx(i)] * (w.wr[w.idx(i)] + 1.6))
	var line := [ends[0], tops[0], tops[1], ends[1]]
	var at := [-3, feet[0], feet[1], n + 3]
	for k in 3:
		var last: Vector3 = line[k]
		var sag: float = [2.0, 13.0, 2.0][k]
		var steps := 14 if k != 1 else 18
		for i in range(1, steps + 1):
			var u := float(i) / steps
			var p: Vector3 = line[k].lerp(line[k + 1], u) + Vector3.DOWN * sag * 4 * u * (1 - u)
			c.stick(last, p, .14, steel.darkened(.12), 6)
			last = p
			var j: int = w.idx(a + int(round(lerpf(at[k], at[k + 1], u))))
			var deck: Vector3 = w.p[j] + w.r[j] * (w.half[j] + .3) + Vector3.UP * .1
			if i < steps and p.y > deck.y + 1.0: c.stick(deck, p, .04, steel.darkened(.25), 4)
	l.clay(c)
