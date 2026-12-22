extends RefCounted
# The flowers of her three beds and of the vase on her table: which ones there are, and how each is drawn (one mesh per bed,
# with the furniture's drawing kit). Eight kinds; three seed packets lie in the kitchen drawer from the start, the others
# come with letters. Nothing here ever withers.
const KIT = preload("res://home/decor_kit.gd")
const KINDS := ["zinnia", "susan", "pansy", "cosmos", "tulip", "daffodil", "coneflower", "sunflower"]
const FIRST := ["zinnia", "susan", "pansy"]
const NAMES := {"zinnia": "Zinnias", "susan": "Black-eyed Susans", "pansy": "Pansies", "cosmos": "Cosmos", "tulip": "Tulips",
	"daffodil": "Daffodils", "coneflower": "Coneflowers", "sunflower": "Sunflowers"}
const TINTS := {
	"zinnia": ["e4573f", "ef8a3f", "e7699a", "f2bf45"], "susan": ["f3b62f", "f6c445"], "pansy": ["7a55b0", "f1c84c", "9d6fc6", "efe4f2"],
	"cosmos": ["e58ab8", "f6dce8", "c9447f"], "tulip": ["d9423c", "f2b53a", "e77ba0", "f3e3c8"], "daffodil": ["f7dc62", "fbeeb0"],
	"coneflower": ["c76aa8", "b9579b"], "sunflower": ["f2b226", "f4c23c"]}
const TALL := {"zinnia": .38, "susan": .40, "pansy": .17, "cosmos": .52, "tulip": .36, "daffodil": .36, "coneflower": .46, "sunflower": .88}
const GREEN := Color("5f8f43")
const DEEP := Color("44703a")
const SOIL := Color("5b3d2b")
const WET := Color("402a1f")
const BRICK := Color("a4583f")
const BED := Vector3(1.5, .12, .9)        # one bed: width, height over the lawn, depth

static func word(kind: String) -> String:
	return str(NAMES.get(kind, "Flowers"))

# stage: "" empty, "sown", "wet" (little shoots), "bloom", "cut"
static func bed(kind: String, stage: String, number: int) -> Node3D:
	var k := KIT.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + number * 13
	# a brick edge, laid by hand: every stone a little off
	for side: float in [-1.0, 1.0]:
		for i in 8: _brick(k, Vector3((i - 3.5) * .187, 0, side * BED.z * .5), 0.0, rng)
		for i in 4: _brick(k, Vector3(side * BED.x * .5, 0, (i - 1.5) * .195), PI * .5, rng)
	var earth := WET if stage == "wet" else SOIL
	k.box(Vector3(0, BED.y - .16, 0), Vector3(BED.x - .06, .24, BED.z - .06), earth.darkened(.06))
	k.orb(Vector3(0, BED.y - .075, 0), .5, earth, Vector3(1.42, .23, .82), 0, Basis(), 20, 10)
	match stage:
		"sown":
			for i in 12: k.orb(_spot(i, 12, rng) + Vector3.UP * .005, .036, SOIL.lightened(.10), Vector3(1.2, .55, 1.0), 0, Basis(), 8, 5)
		"wet":
			for i in 12:
				var at := _spot(i, 12, rng)
				for side: float in [-1.0, 1.0]: _leaf(k, at, Vector3(side * .7, .75, rng.randf_range(-.3, .3)).normalized(), .10, .052, GREEN.lightened(.16))
		"bloom", "cut":
			var n: int = {"sunflower": 6, "pansy": 12, "tulip": 14, "daffodil": 14}.get(kind, 9)
			for i in n: _plant(k, kind, _spot(i, n, rng), rng, stage == "bloom", i)
	if stage != "":   # the little sign with the packet's picture on it
		k.cyl(Vector3(-BED.x * .5 + .13, BED.y + .06, BED.z * .5 - .10), .009, .26, Color("d9c6a0"), 6)
		k.box(Vector3(-BED.x * .5 + .13, BED.y + .20, BED.z * .5 - .094), Vector3(.115, .10, .012), Color("fbf3df"))
		k.orb(Vector3(-BED.x * .5 + .13, BED.y + .20, BED.z * .5 - .086), .03, Color(TINTS[kind][0]), Vector3(1, 1, .3), 0, Basis(), 10, 5)
	return k.finish()

static func _brick(k, at: Vector3, turn: float, rng: RandomNumberGenerator):
	var basis := Basis(Vector3.UP, turn + rng.randf_range(-.04, .04)) * Basis(Vector3.BACK, rng.randf_range(-.03, .03))
	k.box(at + Vector3(0, BED.y * .5 - .11 + rng.randf_range(-.008, .008), 0), Vector3(.192, BED.y + .22, .095), BRICK.lightened(rng.randf_range(-.04, .13)), 0, basis)

static func _spot(i: int, n: int, rng: RandomNumberGenerator) -> Vector3:
	var rows := 2 if n < 9 else 3
	var row := i % rows
	var col := i / rows
	var cols := ceili(float(n) / rows)
	var x := ((col + .5 + (.22 if row % 2 else -.12)) / cols - .5) * (BED.x - .30) + rng.randf_range(-.03, .03)
	var z := ((row + .5) / rows - .5) * (BED.z - .26) + rng.randf_range(-.025, .025)
	return Vector3(x, BED.y - .002 + .02 * (1.0 - absf(x)), z)

# One plant: a round leafy cushion (or a tuft of blades) with its flowers standing out of it.
static func _plant(k, kind: String, at: Vector3, rng: RandomNumberGenerator, bloom: bool, i: int):
	var h: float = TALL[kind] * (1.0 if bloom else .62) * rng.randf_range(.88, 1.10)
	var green := GREEN.lerp(DEEP, rng.randf() * .8)
	var blades := kind in ["tulip", "daffodil"]
	if blades:
		for j in 5:
			var turn := j * 1.26 + rng.randf() * .5
			_leaf(k, at, Vector3(cos(turn) * .34, 1, sin(turn) * .34).normalized(), h * rng.randf_range(.70, .95), .050 if kind == "tulip" else .026, green.lightened(.05 * (j % 2)))
	elif kind == "sunflower":
		for j in 6:
			var turn := j * 2.4
			_leaf(k, at + Vector3.UP * h * (.12 + .12 * j), Vector3(cos(turn), .30, sin(turn)).normalized(), .23, .14, green.lightened(.04 * (j % 3)))
	else:
		var wide := .105 if kind == "pansy" else .150
		k.orb(at + Vector3(0, wide * .42, 0), wide, green, Vector3(1.12, .80 if kind == "pansy" else 1.05, 1.0), 0, Basis(Vector3.UP, rng.randf() * TAU), 9, 6)
		for j in 6:
			var turn := j * 1.05 + rng.randf() * .5
			var way := Vector3(cos(turn), rng.randf_range(.35, 1.2), sin(turn)).normalized()
			_leaf(k, at + Vector3(0, wide * .42, 0) + way * wide * .72, way, wide * .85, wide * .46, green.lightened(rng.randf_range(.02, .14)))
	var heads: int = 1 if blades or kind == "sunflower" else (2 if kind == "pansy" else 3)
	for j in heads:
		var turn := j * TAU / heads + i * 1.3
		var lean := Vector3(cos(turn) * .34, 1, sin(turn) * .30 + .10).normalized() if heads > 1 else Vector3(rng.randf_range(-.08, .08), 1, rng.randf_range(-.02, .10)).normalized()
		var top := at + lean * h * rng.randf_range(.88, 1.08)
		k.cyl(at.lerp(top, .5), .018 if kind == "sunflower" else .010, at.distance_to(top), DEEP, 5, 0, Basis(Quaternion(Vector3.UP, (top - at).normalized())))
		if not bloom:
			k.orb(top, .022, GREEN.lightened(.14), Vector3(.9, 1.3, .9), 0, Basis(), 7, 4)
			continue
		var look := (lean + Vector3(rng.randf_range(-.3, .3), 0, rng.randf_range(.35, .95) * (1.5 if kind in ["pansy", "sunflower", "daffodil"] else 1.0))).normalized()
		blossom(k, kind, top, look, i + j, rng.randf() * TAU, 1.12 if kind == "sunflower" else 1.45)

# One flower head at the end of its stem, looking along `up`.
static func blossom(k, kind: String, at: Vector3, up: Vector3, i: int, turn := 0.0, scale := 1.0):
	var side := up.cross(Vector3.FORWARD if absf(up.z) < .9 else Vector3.RIGHT).normalized()
	var b := Basis(side, up, side.cross(up)).orthonormalized() * Basis(Vector3.UP, turn)
	var tints: Array = TINTS[kind]
	var c := Color(tints[i % tints.size()])
	var s := scale
	match kind:
		"zinnia":
			for ring in 2:
				var n := 10 - ring * 2
				for j in n: _petal(k, at + up * (.004 + ring * .012) * s, b, (j + ring * .5) * TAU / n, .10 - ring * .34, (.066 - ring * .021) * s, .034 * s, c.lightened(ring * .09))
			k.orb(at + up * .022 * s, .017 * s, Color("f3c04a"), Vector3(1, .7, 1), 0, b, 8, 4)
		"susan", "sunflower":
			var big := (1.0 if kind == "susan" else 2.05) * s
			var n := 11 if kind == "susan" else 15
			for j in n: _petal(k, at, b, j * TAU / n, .02 if j % 2 else .20, .075 * big, .026 * big, c.lightened(.07 * (j % 2)))
			k.orb(at + up * .008 * big, .031 * big, Color("4a2c1c"), Vector3(1, .72 if kind == "susan" else .34, 1), 0, b, 9, 5)
		"pansy":
			var other := Color(tints[(i + 1) % tints.size()])
			for j in 5:
				var a := PI * .5 + (j - 2) * 1.22
				_petal(k, at + up * .004 * (j % 2), b, a, .06, .052 * s, .054 * s, c if j != 2 else other)
			k.orb(at + up * .008, .016 * s, Color("33203f"), Vector3(1.2, .4, 1), 0, b, 9, 4)
			k.orb(at + up * .014, .006 * s, Color("f7d24a"), Vector3.ONE, 0, b, 6, 4)
		"cosmos":
			for j in 8: _petal(k, at, b, j * TAU / 8, .10, .066 * s, .042 * s, c.lightened(.05 * (j % 2)))
			k.orb(at + up * .008 * s, .016 * s, Color("f0b429"), Vector3(1, .7, 1), 0, b, 9, 5)
		"coneflower":
			for j in 12: _petal(k, at, b, j * TAU / 12, -.42, .080 * s, .022 * s, c.lightened(.05 * (j % 2)))
			k.orb(at + up * .010 * s, .032 * s, Color("c0602c"), Vector3(1, .95, 1), 0, b, 11, 7)
		"tulip":
			for j in 6: _petal(k, at - up * .006, b, j * TAU / 6, 1.18 - .10 * (j % 2), .088 * s, .050 * s, c.lightened(.08 * (j % 2)), -.24)
			k.orb(at + up * .012 * s, .030 * s, c.darkened(.18), Vector3(1, 1.2, 1), 0, b, 9, 5)
		"daffodil":
			for j in 6: _petal(k, at, b, j * TAU / 6, .12, .066 * s, .034 * s, c)
			k.cyl(at + up * .022 * s, .016 * s, .044 * s, Color("f09a2e"), 10, 0, b, .027 * s)
			k.cyl(at + up * .0445 * s, .019 * s, .002, Color("b9641d"), 10, 0, b, .019 * s)

# A petal with a bend in it: rise (rad) over the flower's face, curl bends its tip up or down.
static func _petal(k, at: Vector3, b: Basis, turn: float, rise: float, length: float, width: float, col: Color, curl := .22):
	var out := b * Vector3(cos(turn), 0, sin(turn))
	var up := b * Vector3.UP
	var dir := (out * cos(rise) + up * sin(rise)).normalized()
	var over := (up * cos(rise) - out * sin(rise)).normalized()
	_blade(k, at, dir, over, length, width, col, -curl)

static func _leaf(k, at: Vector3, dir: Vector3, length: float, width: float, col: Color):
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < .98 else Vector3.RIGHT
	_blade(k, at, dir, side.cross(dir).normalized(), length, width, col, .30)

static func _blade(k, at: Vector3, dir: Vector3, over: Vector3, length: float, width: float, col: Color, droop: float):
	var side := dir.cross(over).normalized()
	var mid := at + dir * length * .55 + over * length * .06
	var tip := at + dir * length - over * length * droop * .5
	var l := mid - side * width * .5 - over * width * .10
	var r := mid + side * width * .5 - over * width * .10
	var root := col.darkened(.16)
	for t in [[at, l, mid, root, col, col], [at, mid, r, root, col, col], [l, tip, mid, col, col.lightened(.05), col], [mid, tip, r, col, col.lightened(.05), col]]:
		_face(k, t[0], t[1], t[2], t[3], t[4], t[5], over)

# Both sides of one small triangle, lit as if the petal were soft.
static func _face(k, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, over: Vector3):
	var st: SurfaceTool = k.sts[0]
	k.used[0] = true
	var n := (b - a).cross(c - a).normalized()
	if n.dot(over) > 0.0:
		var swap := b
		b = c
		c = swap
		var paint := cb
		cb = cc
		cc = paint
	var points := [a, b, c]
	var paints := [ca, cb, cc]
	for i: int in [0, 1, 2]:
		st.set_color(paints[i])
		st.set_normal(over)
		st.add_vertex(points[i])
	for i: int in [0, 2, 1]:
		st.set_color(paints[i].darkened(.10))
		st.set_normal(-over)
		st.add_vertex(points[i])

# A bunch as she holds it, or standing in its vase (origin: the bottom of the vase).
static func bunch(kind: String, in_vase: bool) -> Node3D:
	var k := KIT.new()
	if kind.begins_with("trail "):      # the five she has picked beside the trail
		_vessel(k, in_vase)
		return preload("res://explore/flower_basket.gd").bouquet(k.finish(), kind.split(" ").slice(1), .15 if in_vase else .02)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var foot := Vector3(0, .15, 0) if in_vase else Vector3(0, .02, 0)
	var n := 4 if kind == "sunflower" else 7
	for i in n:
		var turn := i * 2.4
		var wide := .0 if i == 0 else .42
		var way := Vector3(cos(turn) * wide, 1, sin(turn) * wide).normalized()
		var h := rng.randf_range(.19, .25)
		var head := foot + way * h
		k.cyl(foot + way * h * .5, .006, h, DEEP, 5, 0, Basis(Quaternion(Vector3.UP, way)))
		blossom(k, kind if kind in KINDS else KINDS[i % 5], head, (way + Vector3(0, 0, .35)).normalized(), i, turn, .62 if kind == "sunflower" else .92)
	for i in 7:
		var turn := i * 2.4 + 1.1
		_leaf(k, foot + Vector3.UP * .02, Vector3(cos(turn) * .75, 1, sin(turn) * .75).normalized(), .17, .055, GREEN.lerp(DEEP, rng.randf()))
	_vessel(k, in_vase)
	return k.finish()

static func _vessel(k, in_vase: bool):
	if in_vase:
		k.orb(Vector3(0, .075, 0), .066, Color("5f97a6"), Vector3(1, 1.12, 1), 0, Basis(), 16, 10)
		k.cyl(Vector3(0, .152, 0), .034, .05, Color("5f97a6"), 14, 0, Basis(), .046)
		k.cyl(Vector3(0, .176, 0), .047, .008, Color("e9f0ea"), 14)
		k.cyl(Vector3(0, .008, 0), .045, .016, Color("4c808f"), 14)
	else:   # tied with a ribbon
		k.cyl(Vector3(0, -.05, 0), .022, .13, DEEP, 7, 0, Basis(), .016)
		k.cyl(Vector3(0, .015, 0), .026, .026, Color("f1e2c0"), 10)

# The picture on a seed packet, drawn for the choosing page.
static func icon(ci: CanvasItem, at: Vector2, r: float, kind: String):
	var tints: Array = TINTS[kind]
	var c := Color(tints[0])
	var stem := at + Vector2(0, r * 1.25)
	ci.draw_line(at, stem, DEEP, r * .13, true)
	for side: float in [-1.0, 1.0]:
		var tip := stem + Vector2(side * r * .62, -r * .60)
		ci.draw_colored_polygon(PackedVector2Array([stem, stem + Vector2(side * r * .12, -r * .42), tip, stem + Vector2(side * r * .46, -r * .16)]), GREEN)
	match kind:
		"tulip":
			for j in [-1, 1, 0]:
				var x: float = j * r * .34
				ci.draw_colored_polygon(PackedVector2Array([at + Vector2(x * .4, r * .42), at + Vector2(x - r * .32, -r * .10), at + Vector2(x * 1.25, -r * .72), at + Vector2(x + r * .32, -r * .10)]), c if j != 0 else c.lightened(.14))
			return
		"pansy":
			for j in 5:
				var a := -PI * .5 + (j - 2) * 1.22 + PI
				ci.draw_circle(at + Vector2.from_angle(a) * r * .40, r * .40, c if j != 2 else Color(tints[1]), true, -1, true)
			ci.draw_circle(at, r * .20, Color("33203f"), true, -1, true)
			ci.draw_circle(at, r * .08, Color("f7d24a"), true, -1, true)
			return
	var n: int = {"zinnia": 12, "susan": 11, "cosmos": 8, "daffodil": 6, "coneflower": 10, "sunflower": 15}.get(kind, 8)
	var wide: float = {"cosmos": .30, "daffodil": .26, "zinnia": .22}.get(kind, .16) * r
	for j in n:
		var a := j * TAU / n - PI * .5
		var way := Vector2.from_angle(a)
		if kind == "coneflower": way = (way + Vector2(0, .55)).normalized()
		var across := way.orthogonal() * wide
		ci.draw_colored_polygon(PackedVector2Array([at, at + way * r * .5 + across, at + way * r * .88, at + way * r * .5 - across]), c.lightened(.08 * (j % 2)))
	if kind == "zinnia":
		for j in 8:
			var way := Vector2.from_angle(j * TAU / 8)
			ci.draw_circle(at + way * r * .28, r * .17, c.lightened(.16), true, -1, true)
	var heart: Color = {"zinnia": Color("f3c04a"), "cosmos": Color("f0b429"), "daffodil": Color("f09a2e"), "coneflower": Color("c0602c")}.get(kind, Color("4a2c1c"))
	ci.draw_circle(at, r * (.40 if kind == "sunflower" else (.30 if kind in ["susan", "coneflower"] else .22)), heart, true, -1, true)
