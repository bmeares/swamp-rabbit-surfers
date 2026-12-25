extends "res://../tools/bake_handwork.gd"
## What stands at the stops of the World Missions (content/stops/): the sketching boards, the route flags, the recorder,
## the ribbon gates of the relay, the three bells at Furman Lake, the little ramps and the platforms round the club's oak.
## +Z toward the visitor. The ramp starts at the origin and runs up to -Z.
## godot --headless --path game -s ../tools/bake_stops.gd -- --write [piece ...]
const TO := "res://content/stops/art/"
const MINE := ["sketch_board", "pencil", "flag_play", "flag_splash", "flag_bridge", "flag_tower", "tuft", "recorder", "gate",
	"bell_frame", "bell_low", "bell_mid", "bell_high", "mallet", "ramp", "deck", "log", "stump", "picture_frame", "acorn", "balloon", "balloon_sky", "balloon_sun", "balloon_leaf", "balloon_red",
	"oak_trunk", "oak_leaves", "oak_leaves_fall", "bat", "baseball"]
const PURPLE := Color("6b4a8e")
const BARK := Color("7a5439")

func _initialize():
	material.shader = load(DEST + "ironwork.gdshader")
	var args := OS.get_cmdline_user_args()
	var write := "--write" in args
	if write: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TO))
	for item in MINE:
		if args.size() > int(write) and item not in args: continue
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		far = false
		rng.seed = 41224
		call(item)
		surface.index()
		var mesh := outward(surface.commit())
		mesh.surface_set_material(0, material)
		var tris := mesh.surface_get_array_index_len(0) / 3
		print("STOPS ", item, " faces=", tris, " ", mesh.get_aabb())
		valid = valid and tris > 0 and tris < 9000
		if write: valid = (ResourceSaver.save(mesh, TO + item + ".res", ResourceSaver.FLAG_COMPRESS) == OK) and valid
	quit(0 if valid else 1)

# --- sketching ----------------------------------------------------------------------------------------------------------
# A board on a stake at the height of her hands, leaning back. The sheet itself (.60 x .47) is drawn by content/stops/sketch.gd
# at (0, 1.02, .075), leaning like the board.
const LEAN := -.42
func sketch_board():
	var lean := Basis(X, LEAN)
	var mid := Vector3(0, 1.02, .03)
	block(Vector3(0, .46, -.02), Vector3(.085, 1.02, .075), .02, CEDAR)
	for s in [-1, 1]: rail(Vector3(s * .02, .58, -.02), mid + lean * Vector3(s * .20, -.10, -.02), .04, .04, CHERRY)
	block(mid, Vector3(.72, .59, .032), .015, ASPEN, lean)
	block(mid + lean * Vector3(0, -.292, .032), Vector3(.72, .030, .060), .012, CHERRY, lean)
	for x in [-.265, .265]:
		orb(mid + lean * Vector3(x, .212, .030), Vector3(.016, .016, .010), RED, 5, 9, 0, .5)
	for i in 3:
		var at := mid + lean * Vector3(-.24 + i * .055, -.268, .042)
		pipe(at, at + X * .045, .009, [RED, SKY, LEAF][i], 6)
	for i in 6: blade(Vector3(cos(i * 1.05) * .07, -.02, sin(i * 1.05) * .07 - .02), Vector3(cos(i * 1.05) * .4, 1., sin(i * 1.05) * .4).normalized(), Vector3(cos(i * 1.05), 0, sin(i * 1.05)), .17, .03, LEAF.lightened(.06 * (i % 3)), .3)

func pencil():      # the tip at the origin
	taper(Vector3.ZERO, Vector3(0, .018, 0), .001, .006, 6, INK)
	taper(Vector3(0, .018, 0), Vector3(0, .045, 0), .006, .013, 6, ASPEN)
	pipe(Vector3(0, .045, 0), Vector3(0, .20, 0), .013, SUN, 6)
	pipe(Vector3(0, .20, 0), Vector3(0, .218, 0), .0138, BRASS, 8)
	orb(Vector3(0, .224, 0), Vector3(.013, .014, .013), BLUSH, 5, 8)

# --- the flags of the meet-up route -------------------------------------------------------------------------------------
# The cloth hangs from two loops and moves a little: the piece is one mesh, so the wave is cut into it.
func _flag(col: Color, sign_: Callable):
	pipe(Vector3(0, -.25, 0), Vector3(0, 1.86, 0), .026, ASPEN, 9)
	orb(Vector3(0, 1.90, 0), Vector3.ONE * .055, SUN, 7, 11, 0, .5)
	for h in [1.17, 1.76]: hoop(Vector3(0, h, 0), .034, .010, CHERRY, U, 10)
	var wide := .86
	var at := func(u: float, v: float, z := 0.) -> Vector3:      # u along the cloth, v -1..1 across it
		var tall := lerpf(.315, .19, u)
		return Vector3(.03 + wide * u, 1.465 + v * tall - .05 * u * u, sin(u * 5.2) * .055 * (.25 + u) + z)
	for i in 14:
		var a := i / 14.; var b := (i + 1) / 14.
		for j in 6:
			var c := -1. + j / 3.; var d := -1. + (j + 1) / 3.
			tone(col if j > 0 and j < 5 else CREAM)
			var n: Vector3 = ((at.call(b, c) - at.call(a, c)) as Vector3).cross(at.call(a, d) - at.call(a, c)).normalized()
			quad(at.call(a, c, .007), at.call(b, c, .007), at.call(b, d, .007), at.call(a, d, .007), n)
			quad(at.call(a, c, -.007), at.call(b, c, -.007), at.call(b, d, -.007), at.call(a, d, -.007), -n)
	for s in [-1., 1.]: sign_.call(func(x: float, y: float) -> Vector3: return at.call(.42 + x / wide, y / .27, s * .014), s)

# a flat shape on the cloth, from its rim
func _patch(on: Callable, rim: Array, col: Color, s: float):
	tone(col)
	var mid := Vector2.ZERO
	for p in rim: mid += p
	mid /= rim.size()
	for i in rim.size():
		var a: Vector2 = rim[i]; var b: Vector2 = rim[(i + 1) % rim.size()]
		var m: Vector3 = on.call(mid.x, mid.y)
		quad(m, m, on.call(a.x, a.y), on.call(b.x, b.y), Z * s)

func _round(at: Vector2, r: float, n := 16) -> Array:
	return range(n).map(func(i: int): return at + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)

func flag_play():      # a kite
	_flag(RED, func(on: Callable, s: float):
		_patch(on, [Vector2(-.02, .19), Vector2(.095, .06), Vector2(-.02, -.115), Vector2(-.135, .06)], CREAM, s)
		_patch(func(x, y): return on.call(x, y) + Z * s * .004, [Vector2(-.02, .19), Vector2(.095, .06), Vector2(-.02, .06)], SUN, s)
		_patch(func(x, y): return on.call(x, y) + Z * s * .004, [Vector2(-.02, .06), Vector2(-.02, -.115), Vector2(-.135, .06)], SKY, s)
		for i in 3: _patch(on, [Vector2(.02 + i * .055, -.135 - .012 * (i % 2)), Vector2(.05 + i * .055, -.115), Vector2(.055 + i * .055, -.15)], [SUN, CREAM, SUN][i], s))

func flag_splash():      # a drop
	_flag(SKY, func(on: Callable, s: float):
		_patch(on, range(18).map(func(i: int):
			var a := TAU * i / 18.
			var r := .125 if sin(a) < .5 else lerpf(.125, .20, (sin(a) - .5) * 2.)
			return Vector2(cos(a) * .125 * (1. if sin(a) < .3 else 1. - (sin(a) - .3) / .7), sin(a) * r - .03)), CREAM, s)
		_patch(func(x, y): return on.call(x, y) + Z * s * .004, _round(Vector2(-.035, -.05), .034, 10), SKY.lightened(.35), s))

func flag_bridge():      # an arch over the water
	_flag(LEAF, func(on: Callable, s: float):
		for i in 10:
			var a := PI * i / 10.; var b := PI * (i + 1) / 10.
			_patch(on, [Vector2(-cos(a) * .18, sin(a) * .14 - .06), Vector2(-cos(b) * .18, sin(b) * .14 - .06), Vector2(-cos(b) * .135, sin(b) * .10 - .06), Vector2(-cos(a) * .135, sin(a) * .10 - .06)], CREAM, s)
		for i in 4: _patch(on, [Vector2(-.17 + i * .085, -.105), Vector2(-.10 + i * .085, -.105), Vector2(-.115 + i * .085, -.13), Vector2(-.185 + i * .085, -.13)], SKY.lightened(.4), s))

func flag_tower():      # a tower with a star
	_flag(PLUM, func(on: Callable, s: float):
		_patch(on, [Vector2(-.055, -.16), Vector2(.055, -.16), Vector2(.038, .05), Vector2(-.038, .05)], CREAM, s)
		var star := []
		for i in 10: star.append(Vector2(0, .115) + Vector2(sin(TAU * i / 10.), cos(TAU * i / 10.)) * (.072 if i % 2 == 0 else .031))
		_patch(on, star, SUN, s))

func tuft():      # trodden earth round a pole
	for i in 9:
		var a := TAU * i / 9.
		orb(Vector3(cos(a) * .085, .012, sin(a) * .085), Vector3(.062, .036, .055) * rng.randf_range(.8, 1.2), SOIL.lightened(.05 * (i % 3)), 5, 8)
	for i in 5: blade(Vector3(cos(i * 1.3) * .13, 0, sin(i * 1.3) * .13), Vector3(cos(i * 1.3) * .5, 1., sin(i * 1.3) * .5).normalized(), Vector3(cos(i * 1.3), 0, sin(i * 1.3)), .15, .028, LEAF.lightened(.05 * (i % 3)), .3)

# --- the sound postcard -------------------------------------------------------------------------------------------------
# A small case with two reels and a woolly microphone on three legs. (0, 1.36, 0) is where a bird would sit.
func recorder():
	for i in 3:
		var a := TAU * i / 3. + PI * .5
		rail(Vector3(cos(a) * .36, 0, sin(a) * .36), Vector3(cos(a) * .05, .74, sin(a) * .05), .042, .036, ASPEN)
		orb(Vector3(cos(a) * .36, .02, sin(a) * .36), Vector3(.034, .026, .034), INK, 5, 9)
	hoop(Vector3(0, .36, 0), .20, .010, BRASS, U, 16)
	block(Vector3(0, .77, 0), Vector3(.18, .05, .18), .015, CHERRY)
	block(Vector3(0, .92, 0), Vector3(.46, .29, .20), .045, SEA)
	plank(Vector3(0, .92, .1012), Vector3(.38, .20, .004), CREAM)
	for s in [-1, 1]:
		disk(Vector3(s * .095, .945, .105), .070, CHERRY, 18, Z)
		disk(Vector3(s * .095, .945, .1062), .050, ASPEN, 18, Z)
		for k in 3: disk(Vector3(s * .095, .945, .1072) + Vector3(cos(TAU * k / 3.), sin(TAU * k / 3.), 0) * .029, .0115, CHERRY, 10, Z)
		disk(Vector3(s * .095, .945, .108), .010, BRASS, 10, Z)
	for i in 3: orb(Vector3(-.10 + i * .10, .843, .106), Vector3(.018, .014, .012), [RED, SUN, CREAM][i], 5, 9, 0, .3)
	pipe(Vector3(0, 1.06, 0), Vector3(0, 1.20, 0), .014, BRASS, 8)
	orb(Vector3(0, 1.27, 0), Vector3(.085, .095, .085), Color("8d7f74"), 9, 14)
	for i in 46:      # its woolly coat
		var y := 1. - 2. * (i + .5) / 46.
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1. - y * y), y, sin(a) * sqrt(1. - y * y))
		blade(Vector3(0, 1.27, 0) + d * Vector3(.075, .085, .075), (d + U * -.25).normalized(), U.cross(d).normalized() if absf(d.y) < .95 else X, .055, .034, [Color("a59687"), Color("8d7f74"), Color("bcae9c")][i % 3], .25)

# --- the relay ------------------------------------------------------------------------------------------------------------
# Two poles, 4.6 m apart, with a line of pennants between them. The way goes through along Z.
func gate():
	for s in [-1., 1.]:
		var at: Vector3 = X * s * 2.3
		block(at + U * .05, Vector3(.42, .10, .42), .03, CEDAR)
		pipe(at + U * .08, at + U * 2.92, .052, CREAM, 11)
		for k in 7: hoop(at + U * (.36 + k * .36), .054, .020, RED, U, 12)
		orb(at + U * 3.0, Vector3.ONE * .115, SUN, 8, 13, 0, .5)
		for k in 3:      # ribbon ends in the wind
			blade(at + U * 2.80, Vector3(s * .5, -.75, .2 * (k - 1)).normalized(), Vector3(s, -.1, 0).normalized(), .62 - .1 * k, .085, [RED, SUN, SKY][k], .25)
	var line := func(u: float) -> Vector3: return Vector3(lerpf(-2.3, 2.3, u), 2.84 - .42 * sin(u * PI), 0)
	for i in 22: pipe(line.call(i / 22.), line.call((i + 1) / 22.), .011, CHERRY, 5)
	for i in 11:
		var a: Vector3 = line.call((i + .10) / 11.); var b: Vector3 = line.call((i + .90) / 11.)
		var tip := (a + b) * .5 - U * .36 + Z * .05 * sin(i * 2.)
		for s in [-1., 1.]:
			tone([RED, CREAM, SUN, SEA, BLUSH][i % 5])
			quad(a + Z * s * .008, b + Z * s * .008, tip + X * .018 + Z * s * .008, tip - X * .018 + Z * s * .008, Vector3(0, .1, s).normalized())

# --- the bells ------------------------------------------------------------------------------------------------------------
# Low C, E and G hang at x -.62, 0, .56 from the beam (y 1.62); each bell hangs from its own origin.
func bell_frame():
	for s in [-1., 1.]:
		for z in [-1., 1.]: rail(Vector3(s * 1.12, 0, z * .36), Vector3(s * 1.02, 1.66, z * .03), .085, .075, CHERRY)
		block(Vector3(s * 1.07, .52, 0), Vector3(.06, .06, .50), .015, CEDAR)
	block(Vector3(0, 1.68, 0), Vector3(2.44, .115, .125), .03, CEDAR)
	for i in 9: block(Vector3(-1.12 + i * .28, 1.775, 0), Vector3(.265, .040, .34), .014, PURPLE.lightened(.07 * (i % 2)))      # a small shingled roof
	for x in [-.62, 0., .56]: hoop(Vector3(x, 1.605, 0), .030, .010, BRASS, Z, 10)
	for s in [-1., 1.]:
		for k in 5:
			var a := TAU * k / 5.
			petals(Vector3(s * 1.10, 1.40, .10), Vector3(0, .2, 1).normalized(), 5, .075, .055, [CREAM, BLUSH][k % 2], .2, k * .2) if k < 2 else blade(Vector3(s * 1.10, 1.38, .09), Vector3(cos(a), sin(a), .3).normalized(), Z, .14, .045, LEAF.lightened(.05 * k), .2)

func _bell(r: float, col: Color):
	var h := r * 1.55
	pipe(Vector3(0, -.05, 0), Vector3(0, .0, 0), .013, INK, 7)
	hoop(Vector3(0, -.03, 0), .026, .009, BRASS, Z, 9)
	rise(Vector3(0, -.06 - h, 0), [[-.0, r * .90], [0., r * 1.04, col.darkened(.12)], [h * .06, r * 1.03, col], [h * .20, r * .86, col.lightened(.05)], [h * .30, r * .78, CREAM], [h * .36, r * .74, col], [h * .62, r * .60, col.lightened(.08)],
		[h * .84, r * .46, col.lightened(.14)], [h * .97, r * .22, col.lightened(.2)], [h, .012, BRASS]], 24, .75)
	disk(Vector3(0, -.055 - h, 0), r * .92, col.darkened(.55), 20, -U)
	pipe(Vector3(0, -.06 - h * .5, 0), Vector3(0, -.06 - h * 1.05, 0), .011, INK, 6)
	orb(Vector3(0, -.06 - h * 1.08, 0), Vector3.ONE * r * .20, INK, 7, 11, 0, .5)

func bell_low(): _bell(.27, Color("d9903c"))
func bell_mid(): _bell(.225, Color("e3ad46"))
func bell_high(): _bell(.185, Color("efc661"))

func mallet():      # held at the origin, the head up at +Y
	pipe(Vector3(0, -.08, 0), Vector3(0, .34, 0), .015, ASPEN, 7)
	orb(Vector3(0, .37, 0), Vector3(.062, .062, .062), RED, 8, 12, 0, .1)
	hoop(Vector3(0, .325, 0), .021, .008, CREAM, U, 9)

# --- the ramps ------------------------------------------------------------------------------------------------------------
# 2.8 m wide, 3.2 m long, 1 m high; the game stretches it over uneven ground. It reaches .5 m into the ground.
func ramp():
	var w := 1.4; var l := 3.2
	var up := func(z: float) -> float: return z / l      # height at z meters up the ramp
	var tilt := Basis(X, atan2(1., l))
	for i in 9:
		var z := (i + .5) * l / 9.
		block(Vector3(0, up.call(z) - .022, -z), Vector3(w * 2., .055, l / 9. * 1.036), .014, [ASPEN, ASPEN.lightened(.09), Color("d09c62")][i % 3], tilt)
	for s in [-1., 1.]:
		for i in 5:      # boards of the sides, cut to the slope
			var z0 := .12 + i * (l - .16) / 5.; var z1 := z0 + (l - .16) / 5. - .02
			tone([SEA, SEA.lightened(.07)][i % 2])
			var x: float = s * (w - .035)
			quad(Vector3(x, -.5, -z0), Vector3(x, -.5, -z1), Vector3(x, up.call(z1) - .05, -z1), Vector3(x, up.call(z0) - .05, -z0), X * s)
		rail(Vector3(s * (w - .01), .012, .02), Vector3(s * (w - .01), 1.012, -l), .07, .06, CREAM)
	for i in 6:      # the back
		block(Vector3(-w + (i + .5) * w / 3., .19, -l + .05), Vector3(w / 3. - .015, 1.42, .04), .012, [SEA, SEA.lightened(.07)][i % 2])
	pipe(Vector3(-w - .03, 1.0, -l), Vector3(w + .03, 1.0, -l), .045, RED, 10)
	for s in [-1., 1.]: orb(Vector3(s * (w + .03), 1.0, -l), Vector3.ONE * .06, SUN, 6, 10, 0, .4)
	for k in 2:      # two arrows: this way up
		var z := 1.25 + k * .62
		for s in [-1., 1.]:
			var a := Vector3(0, up.call(z + .34) + .012, -(z + .34)); var b := Vector3(s * .46, up.call(z) + .012, -z)
			tone([CREAM, SUN][k])
			quad(a, b, b + Vector3(0, -.15 / l, .15) , a + Vector3(0, -.15 / l, .15), Vector3(0, 1., 1. / l).normalized())

# --- the climb round the oak ------------------------------------------------------------------------------------------------
# A platform of 2.1 m; its top is y 0 (the game's own box is .36 thick).
func deck():
	for i in 7: block(Vector3(0, -.04, -.90 + i * .30), Vector3([1.82, 2.04, 2.1, 2.1, 2.1, 2.04, 1.82][i], .08, .29), .022, [ASPEN, ASPEN.lightened(.08), Color("d3a067")][i % 3])
	for x in [-.62, .62]: block(Vector3(x, -.14, 0), Vector3(.13, .13, 1.94), .03, CHERRY)
	block(Vector3(0, -.255, 0), Vector3(1.5, .12, .16), .03, CEDAR)
	for s in [-1., 1.]:
		for i in 7: orb(Vector3([.80, .93, .96, .96, .96, .93, .80][i] * s, .002, -.90 + i * .30), Vector3(.017, .008, .017), BRASS, 4, 7, 0, .5)

func log():      # 1 m of bough along -Z, for beams of any length
	taper(Vector3.ZERO, Vector3(0, 0, -1), .115, .10, 9, BARK)

func stump():      # the foot of a post, and the first step
	rise(Vector3(0, -.2, 0), [[0., .46], [.2, .40, BARK], [.45, .34, BARK.lightened(.05)], [.52, .33, BARK]], 14, .1)
	disk(Vector3(0, .322, 0), .325, ASPEN, 14)
	for r in [.24, .15, .07]: hoop(Vector3(0, .322, 0), r, .006, CHERRY, U, 14)

func picture_frame():      # .92 x .74, its middle at the origin; the picture lies at z .02
	for s in [-1., 1.]:
		block(Vector3(s * .43, 0, 0), Vector3(.075, .74, .06), .02, CHERRY)
		block(Vector3(0, s * .335, 0), Vector3(.93, .075, .06), .02, CHERRY)
		rail(Vector3(s * .30, .36, 0), Vector3(0, .62, -.02), .012, .012, CREAM)
	plank(Vector3.ZERO, Vector3(.82, .62, .02), CREAM)
	orb(Vector3(0, .63, -.02), Vector3.ONE * .035, BRASS, 6, 10, 0, .7)

func acorn():
	rise(Vector3(0, -.30, 0), [[0., .012], [.03, .05, Color("c98a45")], [.14, .19, Color("c98a45")], [.30, .235, Color("d79a52")], [.40, .23, Color("d79a52")]], 16, .5)
	rise(Vector3(0, .06, 0), [[0., .255], [.03, .275, Color("7a5234")], [.13, .235, Color("875c3b")], [.21, .13, Color("7a5234")], [.235, .02, Color("7a5234")]], 16, .1)
	pipe(Vector3(0, .28, 0), Vector3(.03, .40, 0), .024, CEDAR, 7)
	blade(Vector3(.02, .33, 0), Vector3(.9, .35, 0).normalized(), U, .26, .15, LEAF, -.1)

func balloon(col := BLUSH):
	orb(Vector3(0, 1.75, 0), Vector3(.34, .40, .34), col, 11, 16, 0, .6)
	taper(Vector3(0, 1.36, 0), Vector3(0, 1.31, 0), .02, .045, 7, col.darkened(.1))
	pipe(Vector3(0, .0, 0), Vector3(0, 1.33, 0), .007, CREAM, 4)
func balloon_sky(): balloon(SKY)
func balloon_sun(): balloon(SUN)
func balloon_leaf(): balloon(LEAF.lightened(.15))
func balloon_red(): balloon(RED)

# --- the club's oak ------------------------------------------------------------------------------------------------------------
# The climb winds round the trunk (content/stops/oak.gd), so it is bare up to 8 m and the crown begins above her head.
const BOUGHS := [[0.3, 3.9, 11.2], [1.5, 4.4, 10.6], [2.6, 3.8, 11.6], [3.7, 4.5, 10.8], [4.8, 4.0, 11.4], [5.7, 4.3, 10.5]]
func oak_trunk():
	var bark := Color("96714f")
	var line := [[Vector3(0, -.4, 0), 1.18], [Vector3(.02, .5, .02), .98], [Vector3(.08, 2.6, -.03), .84], [Vector3(-.03, 5.2, .06), .74], [Vector3(.05, 7.6, 0), .70], [Vector3(.0, 9.2, 0), .58], [Vector3(.1, 12.4, .1), .30]]
	for i in line.size() - 1:
		taper(line[i][0], line[i + 1][0], line[i][1], line[i + 1][1], 14, bark.lightened(.035 * (i % 2)))
		if i > 0: orb(line[i][0], Vector3(1, .5, 1) * float(line[i][1]) * 1.012, bark.lightened(.02), 6, 14, 0, .0)
	for i in 7:      # roots
		var a := i * TAU / 7. + .25 * sin(i * 2.3)
		var out := Vector3(cos(a), 0, sin(a))
		taper(out * .55 + U * .72, out * 1.35 + U * .10, .34, .23, 8, bark.darkened(.04))
		taper(out * 1.35 + U * .10, out * (2.0 + .2 * (i % 3)) + U * -.22, .23, .08, 7, bark.darkened(.06))
	for i in 9:      # long folds in the bark
		var a := i * TAU / 9. + .2
		var out := Vector3(cos(a), 0, sin(a))
		taper(out * .93 + U * .4, out * .74 + U * (5.2 + .5 * (i % 3)), .10, .05, 5, bark.darkened(.10))
	for b in BOUGHS:
		var out := Vector3(cos(b[0]), 0, sin(b[0]))
		var knee: Vector3 = out * 1.9 + U * (b[2] - 1.5)
		taper(U * (b[2] - 2.9) + out * .3, knee, .40, .27, 9, bark)
		orb(knee, Vector3.ONE * .272, bark, 5, 9, 0, .0)
		taper(knee, out * b[1] + U * b[2], .27, .12, 8, bark.lightened(.04))
	orb(Vector3(.62, 2.1, .52), Vector3(.17, .24, .17), Color("4c3524"), 7, 11, 0, .0)      # a knothole

func oak_leaves_fall(): oak_leaves([Color("b8642c"), Color("cc7a33"), Color("a4532a"), Color("d99040"), Color("bd6e2d")])

func oak_leaves(greens := [Color("7f9a45"), Color("93a94c"), Color("6d8c42"), Color("a9b356"), Color("86993f")]):
	var k := 0
	for b in BOUGHS:
		var out := Vector3(cos(b[0]), 0, sin(b[0]))
		orb(out * b[1] + U * (b[2] + .7), Vector3(2.15, 1.25, 2.15), greens[k % 5], 9, 15, 5, .0, Basis(U, k * 1.3))
		orb(out.rotated(U, .5) * (b[1] - 1.1) + U * (b[2] + 2.0), Vector3(1.9, 1.2, 1.9), greens[(k + 2) % 5], 9, 14, 5, .0, Basis(U, k * 2.1))
		k += 1
	orb(U * 13.6, Vector3(2.9, 1.9, 2.9), greens[1], 10, 17, 6, .0)
	orb(Vector3(.9, 15.0, -.5), Vector3(1.9, 1.25, 1.9), greens[3], 9, 14, 5, .0)
	orb(Vector3(-1.1, 14.5, .8), Vector3(1.7, 1.15, 1.7), greens[0], 9, 14, 5, .0)
	for i in 26:      # single leaves along the rim, so the edge is not a ball
		var a := i * TAU / 26.
		var out := Vector3(cos(a), 0, sin(a))
		blade(out * (5.6 + .4 * sin(i * 2.7)) + U * (11.4 + .6 * sin(i * 1.7)), (out + U * -.25).normalized(), U, .75, .42, greens[i % 5].lightened(.06), -.3)

# --- Fluor Field ---------------------------------------------------------------------------------------------------------------
func bat():      # the knob at the origin, 1.45 m along +X
	var wood := Color("d9a263")
	orb(Vector3.ZERO, Vector3(.035, .062, .062), wood.darkened(.08), 7, 12, 0, .4)
	var line := [[0., .034], [.42, .034], [.72, .052], [1.0, .082], [1.32, .092], [1.42, .078]]
	for i in line.size() - 1: taper(X * line[i][0], X * line[i + 1][0], line[i][1], line[i + 1][1], 14, RED if i == 0 else wood.lightened(.05 * (i % 2)))
	orb(X * 1.42, Vector3(.035, .078, .078), wood, 7, 14, 0, .3)
	hoop(X * .43, .040, .010, CREAM, X, 14)
	hoop(X * .93, .076, .008, CHERRY, X, 14)

func baseball():      # bigger than a real one, so that she can see it come
	orb(Vector3.ZERO, Vector3.ONE * .19, Color("fff8ea"), 14, 22, 0, .2)
	for s in [-1., 1.]:
		for i in 22:
			var a := i * TAU / 22.
			var n := Vector3(s * (.62 + .16 * cos(a * 2.)), sin(a) * .80, cos(a) * .80).normalized()
			var side := n.cross(Vector3(0, cos(a), -sin(a))).normalized()
			pipe(n * .189 - side * .018, n * .189 + side * .018, .0065, RED, 4)
