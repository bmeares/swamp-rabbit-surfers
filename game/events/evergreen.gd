# Winter dressing for Main Street, made of rounded shapes: firs, wreaths, strings of round lamps. Everything goes into the
# caller's SurfaceTools: `st` is painted (vertex colors), `lit` is the one that glows.
extends RefCounted

const NEEDLE := Color("2f6b48")
const RED := Color("b23a33")
const GOLD := Color("e6bd58")
const WARM := Color("ffe3a6")
const MIXED: Array[Color] = [Color("ffd98a"), Color("ff7b62"), Color("ffe9c4"), Color("8fd0f2"), Color("ffc05e")]

static func _p(st: SurfaceTool, at: Vector3, color: Color):
	st.set_color(color.srgb_to_linear())   # the materials take vertex colors as they are
	st.add_vertex(at)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color):
	_p(st, a, ca); _p(st, b, cb); _p(st, c, cc)

# Twenty faces, round from every side.
static func ball(st: SurfaceTool, at: Vector3, r: Vector3, color: Color, turn := Basis.IDENTITY):
	var top := at + turn * Vector3(0, r.y, 0)
	var low := at - turn * Vector3(0, r.y, 0)
	var ring := func(k: float, up: float) -> Vector3: return at + turn * Vector3(cos(k * TAU / 5.0) * r.x * .894, up * r.y * .447, sin(k * TAU / 5.0) * r.z * .894)
	for i in 5:
		var a: Vector3 = ring.call(i, 1.0)
		var b: Vector3 = ring.call(i + 1, 1.0)
		var c: Vector3 = ring.call(i + .5, -1.0)
		var d: Vector3 = ring.call(i + 1.5, -1.0)
		var dim := color.darkened(.06)
		_tri(st, top, b, a, color.lightened(.08), color, color)
		_tri(st, a, b, c, color, color, dim)
		_tri(st, b, d, c, color, dim, dim)
		_tri(st, low, c, d, dim, dim, dim)

# A drum with a soft upper edge: pots, planters.
static func pot(st: SurfaceTool, foot: Vector3, low_r: float, top_r: float, height: float, color: Color, facets := 20):
	var rows := [[low_r, 0.0], [top_r * .97, height * .82], [top_r * 1.07, height * .84], [top_r * 1.07, height * .97], [top_r * .98, height], [0.0, height * .97]]
	for j in rows.size() - 1:
		var col := color.lightened(.12) if j in [1, 2, 3] else (color if j == 0 else Color("4a3b30"))
		for i in facets:
			var a := TAU * i / facets
			var b := TAU * (i + 1) / facets
			var u := Vector3(cos(a), 0, sin(a))
			var v := Vector3(cos(b), 0, sin(b))
			var lo: Array = rows[j]
			var hi: Array = rows[j + 1]
			var p: Vector3 = foot + u * lo[0] + Vector3.UP * lo[1]
			var q: Vector3 = foot + v * lo[0] + Vector3.UP * lo[1]
			var r: Vector3 = foot + v * hi[0] + Vector3.UP * hi[1]
			var s: Vector3 = foot + u * hi[0] + Vector3.UP * hi[1]
			_tri(st, p, s, r, col, col, col)
			_tri(st, p, r, q, col, col, col)

# A fir: skirts of drooping boughs, light at the tips and dark inside. Gives back the tips, for the lamps.
static func fir(st: SurfaceTool, foot: Vector3, height: float, radius: float, tiers: int, color := NEEDLE) -> PackedVector3Array:
	var tips := PackedVector3Array()
	for t in tiers:
		var k := float(t) / tiers
		var r := radius * pow(1.0 - k, .82)
		var y := foot.y + height * k * .9
		var up := height / tiers * 1.9 if t < tiers - 1 else foot.y + height - y
		var n := maxi(6, 13 - int(t * 7.0 / tiers))
		var rim: Array[Vector3] = []
		var belly: Array[Vector3] = []
		for i in n * 2:
			var a := (i + t * .7) * PI / n
			var out := Vector3(cos(a), 0, sin(a))
			var tip := i % 2 == 0
			var wild := 1.0 + .07 * sin(i * 2.3 + t * 1.7)
			rim.append(Vector3(foot.x, y, foot.z) + out * r * (wild if tip else .80) + Vector3.UP * r * (-.13 if tip else .05))
			belly.append(Vector3(foot.x, y + up * .42, foot.z) + out * r * (.60 if tip else .48))
			if tip: tips.append(rim[-1])
		var top := Vector3(foot.x, y + up, foot.z)
		var inside := Vector3(foot.x, y + r * .22, foot.z)
		var light := color.lightened(.16 + .03 * t)
		var mid := color.lightened(.02 * t)
		var dark := color.darkened(.32)
		for i in n * 2:
			var j := (i + 1) % (n * 2)
			var ci := light if i % 2 == 0 else mid
			var cj := light if j % 2 == 0 else mid
			_tri(st, rim[i], belly[i], rim[j], ci, mid, cj)
			_tri(st, rim[j], belly[i], belly[j], cj, mid, mid)
			_tri(st, belly[i], top, belly[j], mid, dark if t < tiers - 1 else light, mid)
			_tri(st, rim[i], rim[j], inside, dark, dark, dark)
	return tips

# Five points, thick in the middle, the same from in front and behind.
static func star(st: SurfaceTool, at: Vector3, r: float, color: Color):
	for i in 10:
		var a := PI * .5 + TAU * i / 10.0
		var b := PI * .5 + TAU * (i + 1) / 10.0
		var p := at + Vector3(cos(a), sin(a), 0) * r * (1.0 if i % 2 == 0 else .46)
		var q := at + Vector3(cos(b), sin(b), 0) * r * (1.0 if i % 2 == 1 else .46)
		var shade := color if i % 2 == 0 else color.darkened(.08)
		_tri(st, at + Vector3(0, 0, r * .3), q, p, color.lightened(.2), shade, shade)
		_tri(st, at - Vector3(0, 0, r * .3), p, q, color.lightened(.2), shade, shade)

# A tied bow that looks toward -z.
static func bow(st: SurfaceTool, at: Vector3, s: float, color := RED):
	for x: float in [-1.0, 1.0]:
		ball(st, at + Vector3(x * .62, .16, 0) * s, Vector3(.56, .34, .2) * s, color, Basis(Vector3.BACK, x * .35))
		var a := at + Vector3(x * .12, -.1, .02) * s
		var b := at + Vector3(x * .72, -1.25, .0) * s
		var w := Vector3(.24, .06 * x, 0) * s
		var dim := color.darkened(.12)
		_tri(st, a - w * .5, b - w, b + w, dim, color, color)
		_tri(st, a - w * .5, b + w, a + w * .5, dim, color, dim)
	ball(st, at + Vector3(0, .02, -.1) * s, Vector3(.24, .24, .2) * s, color.lightened(.08))

# A wreath in the xy plane, its bow toward -z.
static func wreath(st: SurfaceTool, lit: SurfaceTool, r := .34):
	for i in 44:
		var a := TAU * i / 44.0
		var out := Vector3(cos(a), sin(a), 0)
		var along := Vector3(-sin(a), cos(a), 0)
		var heart := out * r
		for k in 7:   # needles all round the ring, leaning along it
			var b := TAU * (k + (i % 2) * .5) / 7.0
			var way := out * cos(b) + Vector3.BACK * sin(b) * .85
			var tip := heart + way * (.15 + .025 * sin(i * 3.1 + k)) + along * .06
			var side := along.cross(way).normalized() * .046
			var col := NEEDLE.lightened(.05 * ((i + k) % 4))
			_tri(st, heart + way * .02 - side, tip, heart + way * .02 + side, col.darkened(.35), col.lightened(.14), col.darkened(.35))
	for i in 9:
		var a := TAU * (i + .3) / 9.0
		if absf(wrapf(a + PI * .5, -PI, PI)) < .4: continue   # the bow is there
		var at := Vector3(cos(a), sin(a), 0) * (r + .02 * sin(i * 2.0))
		for z: float in [-.135, .135]:
			ball(lit if i % 3 == 0 else st, at + Vector3(0, 0, z), Vector3.ONE * (.022 if i % 3 == 0 else .032), WARM if i % 3 == 0 else RED)
	bow(st, Vector3(0, -r - .01, -.17), .2)

# A thin wire with round lamps, wound around a trunk.
static func wound(st: SurfaceTool, lit: SurfaceTool, r: float, low: float, high: float, turns: float, lamps: int):
	var before := Vector3.INF
	for i in lamps * 2 + 1:
		var u := float(i) / (lamps * 2)
		var a := u * TAU * turns
		var at := Vector3(cos(a) * r, lerpf(low, high, u), sin(a) * r)
		if before.is_finite(): _wire(st, before, at)
		if i % 2 == 1: ball(lit, at + Vector3(cos(a), 0, sin(a)) * .03, Vector3(.034, .042, .034), MIXED[(i / 2) % MIXED.size()])
		before = at

# A string of lamps from a to b that hangs a little.
static func hung(st: SurfaceTool, lit: SurfaceTool, a: Vector3, b: Vector3, sag: float, lamps: int, size := .045):
	var before := a
	for i in lamps:
		for half in 2:
			var u := (i + .5 * (half + 1)) / lamps
			var at := a.lerp(b, u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
			_wire(st, before, at)
			if half == 0: ball(lit, at + Vector3.DOWN * size * 1.3, Vector3(size, size * 1.3, size), WARM)
			before = at

static func _wire(st: SurfaceTool, a: Vector3, b: Vector3):
	var way := (b - a).normalized()
	var u := (Vector3.RIGHT if absf(way.y) > .9 else way.cross(Vector3.UP)).normalized() * .009
	var v := way.cross(u)
	var c := Color("3c3a30")
	for q: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
		_tri(st, a + q[0], b + q[0], b + q[1], c, c, c)
		_tri(st, a + q[0], b + q[1], a + q[1], c, c, c)
