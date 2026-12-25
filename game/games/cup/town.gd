extends RefCounted
## Toy downtown: brick fronts with lit windows and awnings, street lamps, strings of lights. Fronts look toward -z and stand at z = 0.
const CLAY := preload("res://games/cup/clay.gd")
const GLOW := Color(1.0, .80, .46, .25)
const GLOW2 := Color(1.0, .90, .68, .25)
const DARK := Color(.20, .27, .38, .5)
const WALLS := [Color("a9553d"), Color("8f4636"), Color("c47a55"), Color("e2cda4"), Color("5f8480"), Color("d79a4e"), Color("7c5a6e"), Color("b96a4a")]
const TRIM := [Color("f0dfbd"), Color("e6d2ae"), Color("f3e6cb"), Color("8c5a40"), Color("f0dfbd"), Color("fff0d2"), Color("e9d6b6"), Color("49423f")]
const CLOTH := [Color("c9503a"), Color("2f7f7a"), Color("e0a03a"), Color("41628f"), Color("6f8f3f"), Color("a84d6a")]

static func front(n: int) -> Array:         # [mesh, width]
	var r := RandomNumberGenerator.new()
	r.seed = 40 + n
	var c := CLAY.new()
	var w: float = [8.4, 9.6, 7.4, 10.8][n % 4]
	var floors: int = [2, 3, 2, 3, 4, 2, 3, 2][n % 8]
	var brick := CLAY.a(WALLS[n % 8], .9)
	var trim: Color = TRIM[n % 8]
	var hi := 4.0 + floors * 3.1 + .6
	var deep := 6.0
	c.box(Vector3(0, -1.0, deep * .5), Vector3(w, hi + 1.0, deep), brick.darkened(.14), brick, .05)
	# shop front
	c.box(Vector3(0, 0, -.06), Vector3(w - .3, 3.75, .3), Color("4a3a33").lerp(CLOTH[n % 6], .45), CLOTH[n % 6].darkened(.25), .05)
	c.box(Vector3(0, -.3, -.12), Vector3(w - .1, .75, .45), trim.darkened(.3), trim.darkened(.1), .05)
	var door := (-1 if n % 2 else 1) * (w * .5 - 1.5)
	var panes := int((w - 3.2) / 1.7)
	for i in panes:
		var x := -signf(door) * (w * .5 - .55 - (i + .5) * (w - 3.1) / panes)
		var pw := (w - 3.1) / panes - .22
		_pane(c, x, .62, pw, 2.1, -.24, GLOW2 if i % 3 else GLOW)
		for q in 3:          # things in the window
			var ware: Color = CLOTH[(i * 2 + q + n) % 6]
			_pane(c, x + (q - 1) * pw * .3, .62, pw * .22, .5 + .35 * ((i + q * 2 + n) % 3), -.255, ware.darkened(.1))
	_pane(c, door, .1, 1.15, 2.45, -.24, GLOW)
	c.box(Vector3(door, .1, -.27), Vector3(.1, 2.45, .06), trim.darkened(.35))
	c.box(Vector3(0, 3.05, -.2), Vector3(w - .4, .66, .3), trim, trim.lightened(.05), .06)
	for i in 5: c.box(Vector3((i - 2) * w * .1, 3.2, -.37), Vector3(w * (.05 + .02 * ((i * 3 + n) % 3)), .32, .06), CLOTH[(n + 1) % 6].darkened(.2), null, .02)
	# awning
	if n % 3 != 2:
		var stripes := int(w / .62)
		var a := -w * .5 + .25
		var sw := (w - .5) / stripes
		for i in stripes:
			var col: Color = CLOTH[(n * 2 + 1) % 6] if i % 2 else Color("fbeccb")
			var x := a + i * sw
			c.quad(Vector3(x + sw, 2.72, -1.75), Vector3(x, 2.72, -1.75), Vector3(x, 3.15, -.3), Vector3(x + sw, 3.15, -.3), col, col.lightened(.05))
			c.quad(Vector3(x, 2.70, -1.75), Vector3(x + sw, 2.70, -1.75), Vector3(x + sw, 3.12, -.3), Vector3(x, 3.12, -.3), col.darkened(.3))
			c.quad(Vector3(x + sw, 2.42, -1.76), Vector3(x, 2.42, -1.76), Vector3(x, 2.72, -1.75), Vector3(x + sw, 2.72, -1.75), col.darkened(.08))
	# the floors above
	var cols := int(w / 2.1)
	for f in floors:
		var y := 4.35 + f * 3.1
		c.box(Vector3(0, y - .42, -.05), Vector3(w + .04, .16, .24), trim.darkened(.1), trim, .03)
		for i in cols:
			var x := (i - (cols - 1) * .5) * (w - .7) / cols
			var lit := r.randf() < .56
			_window(c, x, y + .22, 1.05, 1.75, trim, (GLOW if r.randf() < .6 else GLOW2) if lit else DARK, n % 4 == 1 or n % 4 == 2)
			if lit and r.randf() < .35: c.box(Vector3(x, y + .1, -.3), Vector3(1.15, .28, .3), Color("5b3a2a"), null, .05); c.ball(Vector3(x, y + .45, -.32), Vector3(.55, .2, .18), Color("4d8a4a"), Color("8db04c"), 7, 4)
	# the sides: a few windows and a faded painted sign, for the houses at the end of a row
	for s in [-1.0, 1.0]:
		var o: float = s * (w * .5 + .02)
		for f in floors: for z in [1.6, 4.3]:
			var y := 4.57 + f * 3.1
			var lit := r.randf() < .5
			for q in [[1.4, 2.2, 0.0, trim.darkened(.15)], [1.05, 1.75, .04, GLOW if lit else DARK]]:
				var a := Vector3(o + s * q[2], y - (.22 if q[2] == 0 else 0.0), z - s * q[0] * .5)
				var b := a + Vector3(0, 0, s * q[0])
				c.quad(b, a, a + Vector3.UP * q[1], b + Vector3.UP * q[1], q[3])
		var sign: Color = CLOTH[(n + 2) % 6].lerp(WALLS[n % 8], .25)
		c.quad(Vector3(o + s * .03, 1.0, 2.9 + s * 2.3), Vector3(o + s * .03, 1.0, 2.9 - s * 2.3), Vector3(o + s * .03, 3.6, 2.9 - s * 2.3), Vector3(o + s * .03, 3.6, 2.9 + s * 2.3), sign.darkened(.12), sign)
		for q in 3: c.quad(Vector3(o + s * .05, 1.35 + q * .72, 2.9 + s * (1.8 - q * .3)), Vector3(o + s * .05, 1.35 + q * .72, 2.9 - s * (1.8 - q * .3)), Vector3(o + s * .05, 1.75 + q * .72, 2.9 - s * (1.8 - q * .3)), Vector3(o + s * .05, 1.75 + q * .72, 2.9 + s * (1.8 - q * .3)), Color("f6e7c4").lerp(sign, .2))
	_back(c, w, floors, trim, r)
	# cornice
	c.box(Vector3(0, hi - .5, -.1), Vector3(w + .2, .34, .5), trim.darkened(.08), trim, .05)
	c.box(Vector3(0, hi - .16, -.16), Vector3(w + .44, .24, .74), trim, trim.lightened(.08), .06)
	for i in int(w / .55): c.box(Vector3((i + .5) * .55 - int(w / .55) * .275, hi - .78, -.12), Vector3(.24, .3, .34), trim.darkened(.05), null, .03)
	if n % 4 == 3: c.box(Vector3(0, hi + .05, .1), Vector3(w * .4, .95, .4), brick, brick, .1); c.box(Vector3(0, hi + .95, .06), Vector3(w * .44, .2, .6), trim, null, .05)
	c.box(Vector3(0, hi, deep * .5), Vector3(w - .5, .1, deep - .5), Color("5b5450"))
	if n % 3 == 1: _tank(c, Vector3(w * .22, hi, 3.4))
	else: c.box(Vector3(-w * .2, hi, 3.6), Vector3(1.6, .9, 1.4), Color("8d8883"), Color("b3aca4"), .08)
	return [c.mesh(), w]

static func _back(c: CLAY, w: float, floors: int, trim: Color, r: RandomNumberGenerator):       # plain windows and a delivery door behind
	for f in floors + 1:
		for i in int(w / 2.6):
			var x := (i - (int(w / 2.6) - 1) * .5) * 2.6
			var y := 1.4 + f * 3.1 if f else .9
			var g: Color = GLOW if r.randf() < .45 else DARK
			for q in [[1.45, 2.0, 6.03, trim.darkened(.2)], [1.1, 1.6, 6.06, g]]:
				var a := Vector3(x - q[0] * .5, y + (.2 if q[2] > 6.05 else 0.0), q[2])
				c.quad(a, a + Vector3(q[0], 0, 0), a + Vector3(q[0], q[1], 0), a + Vector3(0, q[1], 0), q[3])

## The same house for far away: walls, cloth, panes.
static func front_far(n: int, c: CLAY):
	var r := RandomNumberGenerator.new()
	r.seed = 40 + n
	var w: float = [8.4, 9.6, 7.4, 10.8][n % 4]
	var floors: int = [2, 3, 2, 3, 4, 2, 3, 2][n % 8]
	var trim: Color = TRIM[n % 8]
	var hi := 4.0 + floors * 3.1 + .6
	var x := w * .5
	var a: Color = CLAY.a(WALLS[n % 8], .9)
	c.quad(Vector3(x, -1, 0), Vector3(-x, -1, 0), Vector3(-x, hi, 0), Vector3(x, hi, 0), a.darkened(.14), a)
	c.quad(Vector3(-x, -1, 0), Vector3(-x, -1, 6), Vector3(-x, hi, 6), Vector3(-x, hi, 0), a.darkened(.14), a)
	c.quad(Vector3(x, -1, 6), Vector3(x, -1, 0), Vector3(x, hi, 0), Vector3(x, hi, 6), a.darkened(.14), a)
	c.quad(Vector3(x, hi, 0), Vector3(-x, hi, 0), Vector3(-x, hi, 6), Vector3(x, hi, 6), Color("5b5450"))
	c.quad(Vector3(-x, -1, 6), Vector3(x, -1, 6), Vector3(x, hi, 6), Vector3(-x, hi, 6), a.darkened(.14), a)
	_pane(c, 0, -.3, w - .3, 4.05, -.1, CLOTH[n % 6].darkened(.3))
	_pane(c, 0, .62, w - 1.1, 2.1, -.24, GLOW2)
	_pane(c, 0, 3.05, w - .4, .66, -.3, trim)
	if n % 3 != 2:
		var col: Color = CLOTH[(n * 2 + 1) % 6].lerp(Color("fbeccb"), .5)
		c.quad(Vector3(x, 2.42, -1.75), Vector3(-x, 2.42, -1.75), Vector3(-x, 3.15, -.3), Vector3(x, 3.15, -.3), col)
	for q in [[hi - .5, .34, -.35], [hi - .16, .24, -.52]]: _pane(c, 0, q[0], w + .3, q[1], q[2], trim)
	for s in [-1.0, 1.0]:
		var o: float = s * (x + .05)
		for f in floors: for z in [1.6, 4.3]:
			var g: Color = GLOW if r.randf() < .5 else DARK
			var b := Vector3(o, 4.57 + f * 3.1, z - s * .55)
			c.quad(b + Vector3(0, 0, s * 1.1), b, b + Vector3.UP * 1.75, b + Vector3(0, 1.75, s * 1.1), g)
		var sign: Color = CLOTH[(n + 2) % 6].lerp(WALLS[n % 8], .25)
		c.quad(Vector3(o, 1.0, 2.9 + s * 2.3), Vector3(o, 1.0, 2.9 - s * 2.3), Vector3(o, 3.6, 2.9 - s * 2.3), Vector3(o, 3.6, 2.9 + s * 2.3), sign.lerp(Color("f6e7c4"), .25))
	_back(c, w, floors, trim, r)
	var cols := int(w / 2.1)
	for f in floors: for i in cols:
		var at := (i - (cols - 1) * .5) * (w - .7) / cols
		var y := 4.57 + f * 3.1
		_pane(c, at, y - .2, 1.4, 2.25, -.05, trim.darkened(.05))
		_pane(c, at, y, 1.05, 1.75, -.1, GLOW2 if r.randf() < .56 else DARK)

static func _pane(c: CLAY, x: float, y: float, w: float, h: float, z: float, col: Color):
	c.quad(Vector3(x + w * .5, y, z), Vector3(x - w * .5, y, z), Vector3(x - w * .5, y + h, z), Vector3(x + w * .5, y + h, z), Color(col.darkened(.22), col.a), col)
static func _window(c: CLAY, x: float, y: float, w: float, h: float, trim: Color, col: Color, round_top: bool):
	c.box(Vector3(x, y - .12, .02), Vector3(w + .26, h + .22, .12), trim.darkened(.25), trim.darkened(.12), .02)
	_pane(c, x, y, w, h, -.05, col)
	c.box(Vector3(x, y, -.05), Vector3(.07, h, .05), trim.darkened(.2), null, .01)
	c.box(Vector3(x, y + h * .5, -.05), Vector3(w, .07, .06), trim.darkened(.2), null, .01)
	c.box(Vector3(x, y - .2, -.08), Vector3(w + .36, .14, .26), trim, null, .03)
	if round_top:
		for i in 5:
			var a := PI * (i + .5) / 5
			c.box(Vector3(x + cos(a) * (w * .5 + .02), y + h - .12 + sin(a) * .3, -.07), Vector3(.3, .26, .16), trim, trim.lightened(.06), .03, Vector3(0, 0, a - PI / 2))
	else: c.box(Vector3(x, y + h + .02, -.06), Vector3(w + .3, .24, .2), trim, trim.lightened(.06), .03)
static func _tank(c: CLAY, p: Vector3):
	for x in [-.6, .6]: for z in [-.6, .6]: c.box(p + Vector3(x, 0, z), Vector3(.13, 1.6, .13), Color("4d3a30"))
	c.turned(p + Vector3.UP * 1.5, [[0, 0], [1.0, 0], [.98, 1.7], [1.1, 1.75], [0, 2.6]], 12, Color("7d5238"), Color("a8744d"))

## A far house, tall, only a shape with lit windows. 1 m = 1 m, foot at y 0.
static func tower(n: int) -> Mesh:
	var r := RandomNumberGenerator.new()
	r.seed = 70 + n
	var c := CLAY.new()
	var w: float = [16.0, 20.0, 14.0, 24.0][n % 4]
	var d: float = [14.0, 13.0, 16.0, 15.0][n % 4]
	var fl: int = [9, 7, 12, 6][n % 4]
	var col: Color = [Color("9d7468"), Color("6f6a80"), Color("b58d74"), Color("7e5a58")][n % 4]
	var h := fl * 3.2 + 2
	c.box(Vector3.ZERO, Vector3(w, h, d), col.darkened(.25), col, .15)
	c.box(Vector3(0, h, 0), Vector3(w + .8, .7, d + .8), col.lightened(.2), null, .1)
	c.box(Vector3(w * .15, h, 0), Vector3(w * .4, 2.6, d * .5), col.darkened(.15), col, .1)
	for s in 4:
		var wide := w if s % 2 == 0 else d
		var out := (d if s % 2 == 0 else w) * .5 + .04
		var b := Basis(Vector3.UP, s * PI / 2)
		var k := int(wide / 2.6)
		for f in fl:
			for i in k:
				var x := (i - (k - 1) * .5) * wide / k
				var y := 1.6 + f * 3.2
				var g: Color = (GLOW if r.randf() < .5 else GLOW2) if r.randf() < .42 else DARK
				c.quad(b * Vector3(x + .7, y, -out), b * Vector3(x - .7, y, -out), b * Vector3(x - .7, y + 1.8, -out), b * Vector3(x + .7, y + 1.8, -out), g)
	return c.mesh()

static func lamp() -> Mesh:
	var c := CLAY.new()
	var i := Color("2f3a38")
	c.turned(Vector3.ZERO, [[.26, -.2], [.26, .22], [.16, .4], [.1, .6], [.07, 3.6], [.12, 3.7], [.05, 3.8]], 9, i.darkened(.2), i.lightened(.12))
	c.stick(Vector3(-.62, 3.72, 0), Vector3(.62, 3.72, 0), .05, i, 6)
	for x in [-.62, .62]:
		c.turned(Vector3(x, 3.72, 0), [[.0, 0], [.13, .0], [.16, .12]], 8, i)
		c.ball(Vector3(x, 4.08, 0), Vector3(.25, .28, .25), GLOW2, GLOW2, 10, 6)
	c.ball(Vector3(0, 4.3, 0), Vector3(.27, .3, .27), GLOW2, GLOW2, 10, 6)
	c.stick(Vector3(0, 3.7, 0), Vector3(0, 4.05, 0), .05, i, 6)
	return c.mesh()

static func lit_tree(land, kind: int) -> Mesh:       # a street tree in its iron ring, full of small lights
	var c := CLAY.new()
	var g: Color = land.GREENS[kind % 4]
	c.turned(Vector3.ZERO, [[.75, -.2], [.78, .3], [.66, .34], [0, .3]], 12, Color("5b4438"), Color("8a6a52"))
	c.pole(Vector3.ZERO, .17, 2.9, Color("5b3f31"), Color("7d5a45"), .1, 7)
	var r := RandomNumberGenerator.new()
	r.seed = kind
	for i in 6:
		var a := TAU * i / 5.0
		var p := Vector3(cos(a) * .85, 3.3 + r.randf() * .5, sin(a) * .85) if i < 5 else Vector3(0, 4.35, 0)
		var q := r.randf_range(.95, 1.15)
		c.ball(p, Vector3(q, q * .85, q), g.darkened(.34), g.lightened(.06), 9, 6)
		for k in 7:
			var d := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
			c.ball(p + d * Vector3(q, q * .85, q) * 1.01, Vector3.ONE * .08, GLOW2, GLOW2, 4, 2)
	return c.mesh()

## A sagging cable full of bulbs.
static func string_of_lights(c: CLAY, a: Vector3, b: Vector3, sag := 1.0):
	var n := maxi(4, int(a.distance_to(b) / 1.05))
	var last := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) + Vector3.DOWN * sag * 4 * t * (1 - t)
		c.stick(last, p, .022, Color("2c2622"), 3)
		if i < n: c.ball(p + Vector3.DOWN * .14, Vector3(.11, .14, .11), GLOW2, GLOW2, 6, 4)
		last = p
