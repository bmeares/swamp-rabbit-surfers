extends "res://../tools/bake_valet.gd"
## What she carries and works with in the World Mission steps that are done by hand (content/handwork/): the pocket
## habitat in Cleveland Park with its four pots, the river planting, the welcome cart, the repair-day load, the print
## corner, and the print table with its inks and roller. One opaque indexed surface per piece, +Z toward the visitor.
## godot --headless --path game -s ../tools/bake_handwork.gd -- --write
const OUT := "res://content/handwork/art/"
const TERRA := Color("c4673f")
const SOIL := Color("5a3b29")
const STONE := Color("a69c8b")
const STEEL := Color("b9bfbd")
const WOOD := Color("a9713f")
const VIOLET := Color("6f62b8")
const THINGS := ["garden_bed", "sprouts", "pot", "milkweed", "coneflower", "shrub", "water_bowl", "handcart", "stake_sign", "bee", "bee_wings",
	"burlap", "grass_clump", "irises", "path_sign", "river_bed",
	"welcome_cart", "map_stand", "water_jug", "sunshade", "sunshade_open", "game_box",
	"repair_bench", "tool_roll", "tube_box", "snack_parcel",
	"easel", "print_board", "caption_card", "flower_jar", "display_table",
	"print_table", "ink_tin", "ink_top", "roller", "roller_drum", "plate_base", "clothespin", "press_pad"]

func _initialize():
	material.shader = load(DEST + "ironwork.gdshader")
	var write := "--write" in OS.get_cmdline_user_args()
	if write: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for item in THINGS:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		far = false
		rng.seed = 29611
		call(item)
		surface.index()
		var mesh := outward(surface.commit())
		mesh.surface_set_material(0, material)
		var tris := mesh.surface_get_array_index_len(0) / 3
		print("HANDWORK ", item, " faces=", tris, " ", mesh.get_aabb())
		valid = valid and tris > 0 and tris < 6500
		if write: valid = (ResourceSaver.save(mesh, OUT + item + ".res", ResourceSaver.FLAG_COMPRESS) == OK) and valid
	quit(0 if valid else 1)

# --- shapes -------------------------------------------------------------------------------------------------------
# A low mound: `rings` of [share of the radius, height, color].
func mound(at: Vector3, rx: float, rz: float, rings: Array, segs := 28):
	var p := func(r: Array, j: int) -> Vector3:
		var a := TAU * j / segs
		return at + Vector3(cos(a) * rx * float(r[0]), float(r[1]), sin(a) * rz * float(r[0]))
	for i in rings.size() - 1:
		tone(rings[i + 1][2])
		for j in segs:
			var a: Vector3 = p.call(rings[i], j); var b: Vector3 = p.call(rings[i], j + 1)
			var c: Vector3 = p.call(rings[i + 1], j + 1); var d: Vector3 = p.call(rings[i + 1], j)
			var n := (c - a).cross(b - d).normalized()
			if n.y < 0.: n = -n
			quad(a, b, c, d, n)

# A blade or a leaf: from `at` along `dir`, bending over `over`, three pieces, widest in the middle.
func blade(at: Vector3, dir: Vector3, over: Vector3, length: float, wide: float, col: Color, droop := .35):
	var side := dir.cross(over).normalized()
	var last := at
	var was := wide * .35
	for i in range(1, 4):
		var u := i / 3.
		var next := at + dir * length * u + over * length * droop * u * u
		var w: float = wide * [0., .5, .42, .04][i]
		tone(col.lightened(.05 * i))
		quad(last - side * was, last + side * was, next + side * w, next - side * w, (over + U * .6).normalized())
		last = next
		was = w

func petals(at: Vector3, up: Vector3, n: int, length: float, wide: float, col: Color, rise: float, turn := 0.):
	var a := up.cross(X if absf(up.x) < .8 else Z).normalized()
	for i in n:
		var out := a.rotated(up, TAU * (i + turn) / n)
		var dir := (out + up * rise).normalized()
		var side := up.cross(out).normalized()
		tone(col.lightened(.10 * (i % 2)))
		var mid := at + dir * length * .55
		var tip := at + dir * length + up * length * rise * .25
		quad(at - side * wide * .22, at + side * wide * .22, mid + side * wide * .5, mid - side * wide * .5, up)
		quad(mid - side * wide * .5, mid + side * wide * .5, tip + side * wide * .16, tip - side * wide * .16, (up + out * .3).normalized())

func hoop(at: Vector3, r: float, thick: float, col: Color, axis := U, segs := 16):
	var a := axis.cross(X if absf(axis.x) < .8 else Z).normalized() * r
	for i in segs: pipe(at + a.rotated(axis, TAU * i / segs), at + a.rotated(axis, TAU * (i + 1) / segs), thick, col, 6)

func wheel(at: Vector3, r: float, col := CEDAR):
	hoop(at, r, .024, INK, X)
	for i in 4: rail(at - U.rotated(X, i * PI / 4.) * r, at + U.rotated(X, i * PI / 4.) * r, .022, .022, col)
	pipe(at - X * .035, at + X * .035, .04, BRASS, 9)

# --- the pocket habitat --------------------------------------------------------------------------------------------
# Soil inside a ring of river stones. The four holes are where content/handwork/errands.gd plants (SPOTS there).
const HOLES := [Vector2(-1.06, -.04), Vector2(-.36, .30), Vector2(.36, -.28), Vector2(1.06, .10)]

func garden_bed():
	mound(Vector3.ZERO, 1.66, .98, [[0., .15, SOIL], [.35, .148, SOIL.lightened(.04)], [.68, .125, SOIL], [.9, .085, SOIL.darkened(.08)], [1.02, .0, SOIL.darkened(.2)]], 32)
	for i in 30:
		var a := TAU * (i + rng.randf_range(-.2, .2)) / 30.
		var at := Vector3(cos(a) * 1.72, .035, sin(a) * 1.04)
		orb(at, Vector3(rng.randf_range(.13, .19), rng.randf_range(.07, .115), rng.randf_range(.095, .13)), STONE.lerp([Color("8b8377"), Color("c2b49c"), Color("9d8f86")][i % 3], rng.randf()), 6, 10, 0, .1, Basis(U, -a + PI * .5))
	for h in HOLES:
		var y := .138 - .02 * absf(h.x)
		disk(Vector3(h.x, y + .012, h.y), .135, SOIL.darkened(.45), 14)
		for i in 9:
			var a := TAU * i / 9. + rng.randf() * .4
			orb(Vector3(h.x + cos(a) * .165, y + .008, h.y + sin(a) * .15), Vector3(.045, .03, .04) * rng.randf_range(.7, 1.25), SOIL.lightened(.07), 4, 7)
	for i in 14: orb(Vector3(rng.randf_range(-1.35, 1.35), .125, rng.randf_range(-.62, .62)), Vector3.ONE * rng.randf_range(.016, .03), SOIL.lightened(.12), 3, 6)

# What has come up by itself between the four plants when she comes back on another day.
func sprouts():
	for i in 26:
		var a := i * 2.39996
		var r := sqrt((i + .5) / 26.) * .84
		var at := Vector3(cos(a) * 1.60 * r, 0, sin(a) * .92 * r)
		if HOLES.any(func(h): return Vector2(at.x, at.z).distance_to(h) < .27): continue
		at.y = .150 - .075 * r * r
		for k in 5:
			var d := Vector3(cos(a + k * TAU / 5.), 0, sin(a + k * TAU / 5.))
			blade(at, (d * .55 + U).normalized(), d, rng.randf_range(.11, .17), .035, LEAF.lerp(LEAF.lightened(.25), rng.randf()), .3)
		if i % 2 == 0:
			for k in 3:
				var top := at + Vector3(rng.randf_range(-.05, .05), rng.randf_range(.13, .20), rng.randf_range(-.05, .05))
				orb(top, Vector3(.026, .016, .026), [SUN, CREAM, VIOLET.lightened(.25)][i / 2 % 3], 4, 8, 0, .1)

func pot():
	rise(Vector3.ZERO, [[0., .118], [.20, .150, TERRA], [.205, .172, TERRA.lightened(.08)], [.262, .172, TERRA.lightened(.08)], [.265, .152, TERRA.darkened(.05)], [.238, .148, SOIL], [.244, .001, SOIL]], 16, .1)

func milkweed():
	for i in 6:
		var a := i * 2.4
		var foot := Vector3(cos(a), 0, sin(a)) * (.03 + .035 * (i % 3))
		var top := foot * 3.4 + U * (.40 + .05 * (i % 3))
		pipe(foot, top, .009, Color("5c7a34"), 5)
		for k in 4:
			var at := foot.lerp(top, .22 + .19 * k)
			var d := Vector3(cos(a + k * 2.1), .55, sin(a + k * 2.1)).normalized()
			blade(at, d, Vector3(d.x, -.2, d.z).normalized(), .15, .042, LEAVES[1 + (i + k) % 2], .2)
		for k in 8:
			var o := Vector3(cos(k * 2.4), .0, sin(k * 2.4)) * .021 * sqrt(float(k))
			orb(top + o + U * (.026 - o.length() * .28), Vector3(.019, .017, .019), [Color("ef7d22"), Color("f59b2c"), Color("e9632a")][k % 3], 3, 6)

func coneflower():
	for i in 9:
		var a := i * 2.4
		var d := Vector3(cos(a), .75, sin(a)).normalized()
		blade(Vector3(cos(a), 0, sin(a)) * .03, d, Vector3(d.x, -.25, d.z).normalized(), .23, .07, LEAVES[1 + i % 2], .3)
	for i in 7:
		var a := i * 2.4 + .6
		var top := Vector3(cos(a), 0, sin(a)) * (.05 + .035 * i * .55) + U * (.50 - .035 * (i % 4))
		pipe(Vector3(cos(a), 0, sin(a)) * .025, top, .0085, Color("587838"), 5)
		var up := (Vector3(cos(a) * .35, 1., sin(a) * .35 + .18)).normalized()
		petals(top, up, 11, .092, .034, [Color("d1679f"), Color("c95592"), Color("dd83b0")][i % 3], -.42, i * .3)
		orb(top + up * .014, Vector3(.031, .03, .031), Color("b9561f"), 5, 9)
		orb(top + up * .034, Vector3(.019, .015, .019), Color("e58a31"), 4, 8)

func shrub():
	for i in 13:
		var a := i * 2.4
		var r := .055 * sqrt(float(i)) * 1.35
		var at := Vector3(cos(a) * r, .30 + .11 * cos(r * 4.) - .10 * float(i > 7), sin(a) * r)
		orb(at, Vector3(.155, .135, .155) * rng.randf_range(.9, 1.12), LEAVES[i % 3].lightened(.03 * (i % 2)), 5, 9)
	for i in 26:
		var a := i * 2.4 + .4
		var lat := acos(1. - 1.35 * (i + .5) / 26.)
		var n := Vector3(sin(lat) * cos(a), cos(lat), sin(lat) * sin(a))
		blade(U * .30 + n * Vector3(.31, .25, .31), n, U, .085, .045, LEAVES[1 + i % 3], .1)
	for i in 15:
		var a := i * 2.4 + 1.1
		var lat := acos(1. - 1.15 * (i + .5) / 15.)
		var n := Vector3(sin(lat) * cos(a), cos(lat), sin(lat) * sin(a))
		var at := U * .30 + n * Vector3(.345, .285, .345)
		petals(at, n, 5, .036, .030, CREAM, .25, i * .4)
		orb(at + n * .009, Vector3.ONE * .010, SUN, 3, 6)
	for i in 3: pipe(Vector3(.02 * (i - 1), 0, 0), Vector3(.09 * (i - 1), .26, .03), .016, CEDAR, 5)

func water_bowl():
	orb(Vector3(0, .03, 0), Vector3(.30, .055, .27), STONE.darkened(.12), 6, 13)
	rise(Vector3(0, .055, 0), [[0., .13], [.045, .24, STONE.lightened(.08)], [.105, .345, STONE.lightened(.13)], [.125, .345, STONE.lightened(.2)], [.128, .318, STONE.lightened(.16)], [.095, .28, STONE]], 20, .1)
	disk(Vector3(0, .165, 0), .312, Color("79bfd0"), 22)
	tone(Color("a8dbe2"), 0., .95)
	for k in 2:
		for i in 14:
			var a := TAU * i / 14.; var b := TAU * (i + 1) / 14.
			var r := .10 + .10 * k
			quad(Vector3(cos(a) * r - .06, .1655, sin(a) * r), Vector3(cos(b) * r - .06, .1655, sin(b) * r), Vector3(cos(b) * (r + .012) - .06, .1655, sin(b) * (r + .012)), Vector3(cos(a) * (r + .012) - .06, .1655, sin(a) * (r + .012)), U)
	for q in [[Vector3(.15, .16, .05), .062], [Vector3(.10, .155, -.09), .048], [Vector3(.20, .155, -.04), .04]]: orb(q[0], Vector3(q[1], q[1] * .62, q[1] * .85), Color("b9a88e"), 5, 9)

func handcart():
	block(Vector3(0, .40, 0), Vector3(1.22, .05, .78), .015, WOOD)
	for z in [-.38, .38]:
		for h in [.47, .56]: block(Vector3(0, h, z), Vector3(1.26, .075, .035), .012, WOOD.lightened(.06) if h > .5 else WOOD)
	for h in [.47, .56]: block(Vector3(-.62, h, 0), Vector3(.035, .075, .78), .012, WOOD.lightened(.05))
	for x in [-.6, .6]:
		for z in [-.385, .385]: block(Vector3(x, .50, z), Vector3(.05, .24, .05), .012, CEDAR)
	for s in [-1, 1]:
		wheel(Vector3(-.22, .27, s * .47), .27)
		xf = Transform3D.IDENTITY
		rail(Vector3(.55, .40, s * .30), Vector3(1.30, .60, s * .26), .04, .045, CEDAR)
		pipe(Vector3(1.24, .585, s * .26), Vector3(1.42, .63, s * .255), .026, SEA, 9)
		block(Vector3(.52, .19, s * .30), Vector3(.045, .40, .045), .012, CEDAR)
	pipe(Vector3(-.22, .27, -.5), Vector3(-.22, .27, .5), .02, INK, 7)

func stake_sign():
	block(Vector3(0, .33, 0), Vector3(.06, .74, .045), .014, CEDAR)
	taper(Vector3(0, -.02, 0), Vector3(0, -.12, 0), .03, .004, 4, CEDAR)
	block(Vector3(0, .66, .035), Vector3(.66, .34, .04), .018, ASPEN)
	for h in [.52, .80]: plank(Vector3(0, h, .0565), Vector3(.60, .012, .004), SEA)
	for x in [-.27, .27]: orb(Vector3(x, .66, .056), Vector3(.012, .012, .006), BRASS, 4, 7, 0, .8)

func bee():
	for i in 5: orb(Vector3(0, 0, (i - 2) * .0135), Vector3(.026, .025, .012) * [.72, .98, 1.05, .95, .62][i], SUN if i % 2 == 0 else INK, 5, 10, 0, .2)
	orb(Vector3(0, .002, -.040), Vector3(.018, .018, .016), INK, 5, 9, 0, .5)
	for s in [-1, 1]: pipe(Vector3(s * .006, .012, -.050), Vector3(s * .014, .028, -.064), .0018, INK, 3)

func bee_wings():
	for s in [-1., 1.]:
		tone(Color("dff0f2"), 0., .9)
		var a := Vector3(s * .008, .018, -.012)
		quad(a, a + Vector3(s * .030, .012, -.018), a + Vector3(s * .062, .016, .002), a + Vector3(s * .030, .008, .016), U)
		quad(a + Vector3(0, 0, .010), a + Vector3(s * .022, .008, .010), a + Vector3(s * .040, .010, .030), a + Vector3(s * .014, .004, .028), U)

# --- the river planting ---------------------------------------------------------------------------------------------
func river_bed():
	mound(Vector3.ZERO, 1.95, .80, [[0., .10, SOIL], [.45, .098, SOIL.lightened(.05)], [.8, .07, SOIL], [1., .0, SOIL.darkened(.15)]], 30)
	for i in 24:
		var a := TAU * (i + rng.randf_range(-.3, .3)) / 24.
		orb(Vector3(cos(a) * 1.96, .02, sin(a) * .83), Vector3(rng.randf_range(.09, .17), rng.randf_range(.045, .08), rng.randf_range(.07, .11)), STONE.lerp(Color("7f8a86"), rng.randf()), 5, 9, 0, .1, Basis(U, rng.randf() * 3.))
	for x in [-1.25, -.42, .42, 1.25]:
		disk(Vector3(x, .100 - .022 * absf(x) + .012, .02), .14, SOIL.darkened(.45), 14)
		for i in 8:
			var a := TAU * i / 8.
			orb(Vector3(x + cos(a) * .175, .096 - .022 * absf(x), .02 + sin(a) * .16), Vector3(.045, .03, .04) * rng.randf_range(.7, 1.2), SOIL.lightened(.07), 4, 7)

func burlap():
	orb(Vector3(0, .12, 0), Vector3(.165, .13, .165), Color("c2a071"), 7, 14, 7)
	hoop(Vector3(0, .215, 0), .075, .012, Color("8f6c43"), U, 12)
	for i in 7: blade(Vector3(cos(i * .9) * .07, .21, sin(i * .9) * .07), Vector3(cos(i * .9), .5, sin(i * .9)).normalized(), U, .075, .06, Color("cdae80"), .1)

func grass_clump():
	for i in 40:
		var a := i * 2.4
		var r := .012 * sqrt(float(i))
		var d := Vector3(cos(a) * (.16 + .30 * r * 14.), 1., sin(a) * (.16 + .30 * r * 14.)).normalized()
		blade(Vector3(cos(a), 0, sin(a)) * r, d, Vector3(cos(a), -.1, sin(a)).normalized(), rng.randf_range(.50, .78), .022, [Color("7f9a45"), Color("98a94f"), Color("6d8a3f"), Color("b3b364")][i % 4], .30)
	for i in 9:
		var a := i * 2.4 + .7
		var top := Vector3(cos(a), 0, sin(a)) * (.07 + .022 * i) + U * rng.randf_range(.82, .98)
		pipe(Vector3(cos(a), 0, sin(a)) * .02, top, .005, Color("b9a75c"), 4)
		orb(top, Vector3(.020, .078, .020), Color("d9bd80"), 5, 7, 0, 0., Basis(Z, -cos(a) * .3) * Basis(X, sin(a) * .3))

func irises():
	for i in 20:
		var a := i * 2.4
		var d := Vector3(cos(a) * .30, 1., sin(a) * .30).normalized()
		blade(Vector3(cos(a), 0, sin(a)) * .055, d, Vector3(cos(a), 0, sin(a)), rng.randf_range(.34, .50), .034, [Color("5f8c4a"), Color("7aa257"), Color("4f7d45")][i % 3], .14)
	for i in 6:
		var a := i * 2.4 + .5
		var top := Vector3(cos(a), 0, sin(a)) * (.045 + .03 * i) + U * (.53 - .03 * (i % 3))
		pipe(Vector3(cos(a), 0, sin(a)) * .03, top, .009, Color("5f8c4a"), 5)
		petals(top, U, 3, .105, .072, VIOLET, -.25, i * .37)
		petals(top + U * .012, U, 3, .085, .040, VIOLET.lightened(.18), 1.4, i * .37 + .5)
		petals(top + U * .010, U, 3, .045, .026, SUN, -.10, i * .37)

func path_sign():
	block(Vector3(0, .58, 0), Vector3(.085, 1.24, .075), .018, CEDAR)
	taper(Vector3(0, 1.195, 0), Vector3(0, 1.27, 0), .058, .006, 4, COPPER, .5)
	block(Vector3(0, .92, .055), Vector3(.92, .42, .045), .02, IVY)
	block(Vector3(0, .92, .050), Vector3(.985, .485, .035), .018, ASPEN)
	for x in [-.40, .40]: orb(Vector3(x, .92, .080), Vector3(.014, .014, .007), BRASS, 4, 7, 0, .8)

# --- the welcome cart -------------------------------------------------------------------------------------------------
func welcome_cart():
	block(Vector3(0, .52, 0), Vector3(1.64, .46, .74), .03, SEA)
	for i in 7: block(Vector3(-.69 + i * .23, .52, .374), Vector3(.205, .40, .02), .008, SEA.lightened(.05 * (i % 2)))
	block(Vector3(0, .775, 0), Vector3(1.78, .055, .88), .02, ASPEN)
	for i in 9:      # a scalloped cloth over the edge
		var x := -.76 + i * .19
		orb(Vector3(x, .735, .445), Vector3(.094, .085, .012), [CREAM, RED][i % 2], 6, 12)
	for s in [-1, 1]:
		wheel(Vector3(s * .56, .27, .40), .27)
		wheel(Vector3(s * .56, .27, -.40), .27)
	for z in [-.30, .30]: rail(Vector3(.80, .42, z), Vector3(1.42, .62, z), .045, .045, CEDAR)
	pipe(Vector3(1.42, .62, -.36), Vector3(1.42, .62, .36), .026, CEDAR, 8)
	rise(Vector3(-.02, .80, -.26), [[0., .075], [.05, .065, BRASS], [.12, .045, BRASS], [.121, .03, INK]], 12, .5)

func map_stand():
	block(Vector3(0, .25, -.02), Vector3(.52, .42, .03), .014, CHERRY, Basis(X, -.16))
	var lean := Basis(X, -.16)
	var at := func(x: float, y: float, z := .0) -> Vector3: return Vector3(0, .25, -.02) + lean * Vector3(x, y, .0165 + z)
	plank(at.call(0, 0), Vector3(.47, .37, .003), Color("e6e2b4"), lean)
	for q in [[-.13, .09, .15, .11, LEAF], [.12, -.08, .17, .13, LEAF.lightened(.15)], [.14, .11, .12, .08, LEAF.lightened(.1)]]: plank(at.call(q[0], q[1], .002), Vector3(q[2], q[3], .002), q[4], lean)
	var last: Vector3 = at.call(-.20, -.15, .004)
	for i in range(1, 9):
		var u := i / 8.
		var next: Vector3 = at.call(-.20 + .40 * u, -.15 + .30 * u + .05 * sin(u * 7.), .004)
		rail(last, next, .022, .002, SKY)
		last = next
	for q in [[-.08, -.05, RED], [.05, .02, SUN], [.15, .10, RED]]: orb(at.call(q[0], q[1], .008), Vector3(.012, .012, .006), q[2], 5, 8)
	for i in 3: pipe(Vector3(-.20 + i * .10, .045 + .018 * (i % 2), .12), Vector3(-.12 + i * .10, .045, .20), .026, [CREAM, Color("f4e3bb"), CREAM][i], 9)
	block(Vector3(0, .015, .07), Vector3(.54, .03, .34), .012, CHERRY)

func water_jug():
	block(Vector3(0, .05, 0), Vector3(.30, .10, .28), .02, CHERRY)
	rise(Vector3(0, .10, 0), [[0., .115], [.02, .125, Color("bfe3e8")], [.28, .125, Color("d6eff0")], [.31, .10, Color("d6eff0")], [.315, .105, CREAM], [.345, .105, CREAM], [.35, .001, CREAM]], 16, .9)
	orb(Vector3(0, .46, 0), Vector3.ONE * .02, BRASS, 5, 8, 0, .8)
	for i in 5:
		var a := i * 1.3 + .3
		disk(Vector3(cos(a) * .1265, .18 + .043 * i, sin(a) * .1265), .034, SUN, 12, Vector3(cos(a), 0, sin(a)))
		disk(Vector3(cos(a) * .128, .18 + .043 * i, sin(a) * .128), .024, Color("ffe79a"), 12, Vector3(cos(a), 0, sin(a)))
	pipe(Vector3(0, .15, .12), Vector3(0, .15, .18), .013, BRASS, 7)
	pipe(Vector3(0, .155, .172), Vector3(0, .12, .172), .012, BRASS, 7)
	for i in 3: rise(Vector3(.20 + .035 * (i % 2), .0 + .055 * float(i == 2), .06 - .09 * (i % 2)), [[0., .030], [.085, .038, [CREAM, RED, CREAM][i]], [.086, .001, INK]], 10, .2)

func sunshade():      # folded, on its pole
	pipe(Vector3(0, 0, 0), Vector3(0, 2.02, 0), .021, CREAM, 8)
	for i in 8:
		var a := TAU * i / 8.
		var d := Vector3(cos(a), 0, sin(a))
		orb(Vector3(0, 1.42, 0) + d * .045, Vector3(.045, .52, .045), [RED, CREAM][i % 2], 7, 8)
	hoop(Vector3(0, 1.30, 0), .088, .012, BRASS, U, 12)
	orb(Vector3(0, 2.05, 0), Vector3.ONE * .035, SUN, 6, 9, 0, .6)

func sunshade_open():
	pipe(Vector3(0, 0, 0), Vector3(0, 2.02, 0), .021, CREAM, 8)
	var top := Vector3(0, 2.10, 0)
	for i in 16:
		var a := TAU * i / 16.; var b := TAU * (i + 1) / 16.
		var col: Color = [RED, CREAM][i % 2]
		tone(col)
		var ring := func(ang: float, r: float, y: float) -> Vector3: return Vector3(cos(ang) * r, y, sin(ang) * r)
		var out := Vector3(cos((a + b) * .5), 0, sin((a + b) * .5))
		quad(top, top, ring.call(b, .62, 1.96), ring.call(a, .62, 1.96), (U + out * .25).normalized())
		quad(ring.call(a, .62, 1.96), ring.call(b, .62, 1.96), ring.call(b, 1.16, 1.72), ring.call(a, 1.16, 1.72), (U + out * .5).normalized())
		quad(ring.call(a, 1.16, 1.72), ring.call(b, 1.16, 1.72), ring.call(b, 1.17, 1.60), ring.call(a, 1.17, 1.60), out)
	for i in 8:
		var d := Vector3(cos(TAU * i / 8.), 0, sin(TAU * i / 8.))
		rail(Vector3(0, 1.62, 0), d * .60 + U * 1.93, .014, .014, CEDAR)
	orb(Vector3(0, 2.13, 0), Vector3.ONE * .04, SUN, 6, 9, 0, .6)

func game_box():
	block(Vector3(0, .02, 0), Vector3(.44, .03, .32), .01, WOOD)
	for h in [.07, .15]:
		for s in [-1, 1]:
			block(Vector3(0, h, s * .155), Vector3(.46, .068, .02), .008, WOOD.lightened(.07 * float(h > .1)))
			block(Vector3(s * .22, h, 0), Vector3(.02, .068, .30), .008, WOOD.lightened(.07 * float(h > .1)))
	orb(Vector3(-.09, .21, -.02), Vector3.ONE * .115, RED, 9, 14, 0, .4)
	for i in 6:
		var a := TAU * i / 6.
		if i % 2 == 0: orb(Vector3(-.09, .21, -.02) + Vector3(cos(a), .35, sin(a)).normalized() * .052, Vector3.ONE * .078, CREAM, 7, 11, 0, .4)
	for i in 3: block(Vector3(.11 + .035 * i, .20 + .02 * i, .02 - .05 * i), Vector3(.10, .13, .012), .006, [SUN, SKY, CREAM][i], Basis(Z, -.25 + .22 * i) * Basis(X, -.2))
	for i in 2: orb(Vector3(.10 + .08 * i, .165, .09), Vector3(.055, .034, .05), [SEA, SUN][i], 6, 10)

# --- the repair-day load -----------------------------------------------------------------------------------------------
func repair_bench():
	block(Vector3(0, .72, 0), Vector3(1.50, .06, .60), .018, ASPEN)
	for x in [-.64, .64]:
		for z in [-.22, .22]: block(Vector3(x, .345, z), Vector3(.075, .70, .075), .014, CEDAR)
	block(Vector3(0, .22, 0), Vector3(1.32, .035, .46), .012, WOOD)
	for z in [-.225]: block(Vector3(0, 1.05, z - .05), Vector3(1.50, .62, .03), .012, SEA)
	for x in [-.71, .71]: block(Vector3(x, .92, -.275), Vector3(.06, .92, .05), .012, CEDAR)
	for i in 4: pipe(Vector3(-.45 + i * .16, 1.22, -.255), Vector3(-.45 + i * .16, 1.0 - .03 * i, -.255), .011, STEEL, 6)
	for i in 4: orb(Vector3(-.45 + i * .16, 1.23, -.252), Vector3(.026, .03, .01), STEEL, 5, 9, 0, .7)
	hoop(Vector3(.40, 1.07, -.25), .17, .012, INK, Z)
	hoop(Vector3(.40, 1.07, -.25), .145, .007, STEEL, Z)
	for i in 6: rail(Vector3(.40, 1.07, -.25) - U.rotated(Z, i * PI / 6.) * .14, Vector3(.40, 1.07, -.25) + U.rotated(Z, i * PI / 6.) * .14, .003, .003, STEEL)

func tool_roll():
	pipe(Vector3(-.19, .085, 0), Vector3(.19, .085, 0), .085, Color("7c7a45"), 14)
	for s in [-1, 1]:
		disk(Vector3(s * .191, .085, 0), .085, Color("8d8b55"), 14, X * s)
		disk(Vector3(s * .1915, .085, 0), .045, Color("6a683a"), 12, X * s)
	for x in [-.08, .08]: hoop(Vector3(x, .085, 0), .088, .012, CHERRY, X, 14)
	for i in 3:
		var at := Vector3(.19, .06 + .035 * i, -.03 + .03 * i)
		pipe(at, at + X * (.10 + .02 * i), .010, STEEL, 6)
		orb(at + X * (.12 + .02 * i), Vector3(.024, .012, .022), STEEL, 5, 9, 0, .8)

func tube_box():
	for k in 2:
		var at := Vector3(-.03 + .06 * k, .055 + .062 * k, .01 * k)
		hoop(at, .125, .030, INK.lightened(.05), U, 18)
		pipe(at + Vector3(.125, 0, 0), at + Vector3(.085, .0, .0), .006, BRASS, 5)
		for i in 3: hoop(at + Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * .125, .033, .006, RED if k == 0 else SUN, Vector3(-sin(i * 2.1), 0, cos(i * 2.1)), 10)
	block(Vector3(.0, .175, 0), Vector3(.13, .05, .09), .014, RED)
	plank(Vector3(0, .2012, 0), Vector3(.09, .003, .055), CREAM)
	plank(Vector3(0, .2028, 0), Vector3(.05, .002, .014), RED); plank(Vector3(0, .2028, 0), Vector3(.014, .002, .05), RED)

func snack_parcel():
	block(Vector3(0, .15, 0), Vector3(.26, .30, .17), .03, PAPER)
	for i in 5: plank(Vector3(-.10 + i * .05, .312, 0), Vector3(.045, .03, .15), PAPER.lightened(.08 * (i % 2)), Basis(Z, .3 - .15 * i))
	plank(Vector3(0, .15, .0862), Vector3(.10, .10, .003), LEAF)
	orb(Vector3(-.06, .335, .01), Vector3.ONE * .05, RED, 7, 11, 0, .5)
	orb(Vector3(.0, .33, -.035), Vector3.ONE * .046, SUN, 7, 11, 0, .4)
	rise(Vector3(.075, .20, .01), [[0., .034], [.17, .034, SKY], [.20, .02, SKY], [.205, .024, CREAM], [.235, .024, CREAM], [.236, .001, CREAM]], 11, .7)

# --- the print corner ---------------------------------------------------------------------------------------------------
func easel():
	for s in [-1, 1]: rail(Vector3(s * .36, 0, .16), Vector3(s * .07, 1.62, -.10), .05, .04, WOOD)
	rail(Vector3(0, 0, -.52), Vector3(0, 1.56, -.11), .05, .04, WOOD.darkened(.12))
	block(Vector3(0, .74, .075), Vector3(.86, .045, .10), .014, WOOD.lightened(.08))
	block(Vector3(0, 1.50, -.075), Vector3(.24, .05, .05), .014, WOOD.lightened(.08))
	for x in [-.36, .36]: orb(Vector3(x, .775, .11), Vector3.ONE * .02, BRASS, 5, 8, 0, .7)

func print_board():      # a frame with a cream mount; the print itself is a sheet that prints.gd lays on it
	for x in [-.335, .335]: block(Vector3(x, .42, 0), Vector3(.05, .84, .035), .014, CHERRY)
	for y in [.025, .815]: block(Vector3(0, y, 0), Vector3(.72, .05, .035), .014, CHERRY)
	plank(Vector3(0, .42, -.004), Vector3(.64, .76, .012), CREAM)

func caption_card():
	block(Vector3(0, .015, 0), Vector3(.26, .03, .13), .012, CEDAR)
	block(Vector3(0, .13, -.01), Vector3(.40, .22, .014), .006, CREAM, Basis(X, -.22))
	plank(Vector3(0, .125, -.002) + Basis(X, -.22) * Vector3(0, -.088, .004), Vector3(.36, .012, .003), RED, Basis(X, -.22))

func flower_jar():
	rise(Vector3.ZERO, [[0., .058], [.01, .066, Color("bfe0e2")], [.12, .066, Color("d3edee")], [.14, .050, Color("d3edee")], [.155, .055, Color("d3edee")], [.157, .001, LEAF]], 14, .9)
	for i in 9:
		var a := i * 2.4
		var d := Vector3(cos(a), 0, sin(a))
		var top := U * (.32 + .035 * (i % 3)) + d * (.028 + .012 * i)
		pipe(U * .12 + d * .02, top, .005, LEAF, 4)
		petunia(top, .052, (d * .6 + U).normalized(), PETALS[i % PETALS.size()])
		if i % 2 == 0: blade(U * .15 + d * .03, (d + U).normalized(), d, .13, .04, LEAVES[i % 3 + 1], .2)

func display_table():
	disk(Vector3(0, .62, 0), .30, ASPEN, 20)
	pipe(Vector3(0, .575, 0), Vector3(0, .62, 0), .30, ASPEN.darkened(.08), 20)
	for i in 3:
		var d := Vector3(cos(i * TAU / 3. + .5), 0, sin(i * TAU / 3. + .5))
		rail(d * .27, d * .10 + U * .58, .042, .042, CEDAR)

# --- the print table ----------------------------------------------------------------------------------------------------
func print_table():
	block(Vector3(0, .80, 0), Vector3(1.90, .07, .96), .022, WOOD)
	for i in 5: plank(Vector3(0, .8358, -.38 + i * .19), Vector3(1.86, .002, .005), WOOD.darkened(.28))
	block(Vector3(0, .715, 0), Vector3(1.76, .11, .82), .012, WOOD.darkened(.12))
	for x in [-.82, .82]:
		for z in [-.36, .36]: block(Vector3(x, .385, z), Vector3(.10, .77, .10), .02, CEDAR)
	block(Vector3(0, .24, 0), Vector3(1.66, .04, .74), .014, WOOD.darkened(.06))
	for i in 5: block(Vector3(-.40 + .006 * (i % 2), .272 + i * .018, .02), Vector3(.56, .015, .42), .004, CREAM.darkened(.03 * (i % 2)), Basis(U, .02 * (i % 3 - 1)))
	block(Vector3(.42, .33, .0), Vector3(.40, .14, .36), .02, SEA)
	block(Vector3(.42, .405, .0), Vector3(.42, .03, .38), .012, SEA.lightened(.1))
	block(Vector3(.42, .34, .185), Vector3(.12, .035, .014), .006, BRASS)
	for x in [-.90, .90]:      # two posts and a line where the prints dry
		block(Vector3(x, 1.22, -.43), Vector3(.05, .84, .05), .014, CEDAR)
		orb(Vector3(x, 1.66, -.43), Vector3.ONE * .036, BRASS, 6, 9, 0, .6)
	var last := Vector3(-.90, 1.60, -.43)
	for i in range(1, 13):
		var u := i / 12.
		var next := Vector3(-.90 + 1.80 * u, 1.60 - .16 * u * (1. - u), -.43)
		pipe(last, next, .005, CREAM, 4)
		last = next

func ink_tin():
	rise(Vector3.ZERO, [[0., .052], [.004, .058, STEEL], [.046, .058, STEEL], [.050, .062, STEEL], [.056, .062, STEEL], [.057, .054, STEEL], [.044, .052, STEEL], [.043, .001, INK]], 18, .8)

func ink_top():      # white: prints.gd gives it the color
	mound(Vector3.ZERO, .053, .053, [[0., .010, Color.WHITE], [.45, .008, Color.WHITE], [.8, .010, Color.WHITE], [1., .004, Color.WHITE]], 18)

func roller():      # the drum turns between the two arms at z = 0; the handle comes toward her
	pipe(Vector3(-.105, 0, 0), Vector3(.105, 0, 0), .007, STEEL, 7)
	for s in [-1, 1]:
		rail(Vector3(s * .105, 0, 0), Vector3(s * .105, .012, .07), .008, .014, STEEL)
		rail(Vector3(s * .105, .012, .07), Vector3(0, .030, .115), .008, .014, STEEL)
	taper(Vector3(0, .030, .105), Vector3(0, .040, .150), .012, .020, 10, BRASS, .6)
	taper(Vector3(0, .040, .150), Vector3(0, .068, .270), .020, .026, 11, RED, .5)
	orb(Vector3(0, .070, .275), Vector3.ONE * .026, RED, 6, 11, 0, .5)

func roller_drum():      # white: it carries the ink
	pipe(Vector3(-.095, 0, 0), Vector3(.095, 0, 0), .031, Color.WHITE, 18)
	for s in [-1, 1]: disk(Vector3(s * .0952, 0, 0), .031, Color.WHITE, 18, X * s)

func plate_base():
	block(Vector3(0, .014, 0), Vector3(.56, .028, .68), .009, Color("8a5a35"))
	for x in [-.262, .262]: block(Vector3(x, .036, 0), Vector3(.028, .022, .66), .006, BRASS)
	block(Vector3(0, .036, -.318), Vector3(.52, .022, .028), .006, BRASS)

func clothespin():
	for s in [-1, 1]: block(Vector3(s * .008, -.020, 0), Vector3(.012, .075, .014), .004, ASPEN, Basis(Z, s * .09))
	hoop(Vector3(0, -.012, 0), .010, .0025, STEEL, Z, 8)

func press_pad():      # what she leans on: a flat round of wood with a knob, wrapped in cloth
	pipe(Vector3(0, .006, 0), Vector3(0, .034, 0), .082, CREAM, 20)
	disk(Vector3(0, .0345, 0), .082, CREAM, 20)
	pipe(Vector3(0, .034, 0), Vector3(0, .050, 0), .068, CHERRY, 20)
	disk(Vector3(0, .0505, 0), .068, CHERRY, 20)
	orb(Vector3(0, .078, 0), Vector3(.034, .036, .034), CHERRY, 7, 12, 0, .5)
