extends "res://../tools/bake_meeting_places.gd"
## Everything small at Mary's bike valet: the wheel stands, what makes each bike somebody's own,
## the pump and the cloth, and what people bring back from their afternoon. The two story steps done
## by hand (pocket habitat, first print) share the same bench. One opaque indexed surface per piece.
## The same workshop as bake_meeting_places. Bikes face -Z, so a wheel stand does too.
## godot --headless --path game -s ../tools/bake_valet.gd -- --write
const ART := "res://content/valet/art/"
const PLUM := Color("7d5a86")
const SKY := Color("5b93b5")
const PEACH := Color("f2a166")
const BLUSH := Color("e8858a")
const LEAF := Color("5d8a3f")
const PAPER := Color("d8b98c")
const COAL := Color("30363c")
const PIECES := ["rack", "child_seat", "book_crate", "courier_box", "trail_flag", "front_basket", "spools",
	"pump", "pump_handle", "cloth", "rabbit_balloon", "books", "bread", "flowers", "pumpkin", "peaches", "ice_cream",
	"kite", "fern", "cocoa", "wreath", "sketch", "scissor", "open_board", "ribbon_tail", "ribbon_bow", "ribbon_strip", "ribbon_span"]

func _initialize():
	material.shader = load(DEST + "ironwork.gdshader")
	var ribbon := ShaderMaterial.new()
	ribbon.shader = load("res://content/valet/ribbon.gdshader")
	var write := "--write" in OS.get_cmdline_user_args()
	if write: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ART))
	for item in PIECES:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		far = false
		rng.seed = 29607
		call(item)
		surface.index()
		var mesh := outward(surface.commit())
		mesh.surface_set_material(0, ribbon if item.begins_with("ribbon") else material)
		var tris := mesh.surface_get_array_index_len(0) / 3
		print("VALET ", item, " faces=", tris, " ", mesh.get_aabb())
		valid = valid and tris > 0 and tris < 3600
		if write: valid = (ResourceSaver.save(mesh, ART + item + ".res", ResourceSaver.FLAG_COMPRESS) == OK) and valid
	quit(0 if valid else 1)

# Every face turned the way its normals say. The shader draws both sides, and a face turned the other way would be lit from
# below: dark soil, a dark table, and no ink at all in the tins, whose own material draws one side only.
static func outward(mesh: ArrayMesh) -> ArrayMesh:
	var data := mesh.surface_get_arrays(0)
	var at: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var a := index[i]; var b := index[i + 1]; var c := index[i + 2]
		if (at[c] - at[a]).cross(at[b] - at[a]).dot(normal[a] + normal[b] + normal[c]) < 0.:
			index[i + 1] = c
			index[i + 2] = b
	data[Mesh.ARRAY_INDEX] = index
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, mesh.surface_get_format(0) & ~Mesh.ARRAY_FORMAT_INDEX)
	return out

# --- shapes --------------------------------------------------------------------------------------
# A really round ball: `squash` scales it, `ribs` presses that many soft grooves into it (a pumpkin).
func orb(at: Vector3, size: Vector3, col: Color, rings := 8, segs := 14, ribs := 0, polish := .15, turn := Basis.IDENTITY):
	tone(col, 0., polish)
	var p := func(i: int, j: int) -> Array:
		var lat := PI * i / rings
		var lon := TAU * j / segs
		var n := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
		var dent := 1. - (.09 * (.5 + .5 * cos(lon * ribs)) * sin(lat) if ribs > 0 else 0.)
		return [at + turn * (n * size * dent), (turn * (n / size)).normalized()]
	for i in rings:
		for j in segs:
			var q := [p.call(i, j), p.call(i, j + 1), p.call(i + 1, j + 1), p.call(i + 1, j)]
			for k in ([0, 1, 2, 0, 2, 3] if i > 0 and i < rings - 1 else ([0, 2, 3] if i == 0 else [0, 1, 2])):
				vertex(q[k][0], q[k][1])

# A box with soft corners: the inner box plus a radius, three facets round each edge.
func block(at: Vector3, size: Vector3, r: float, col: Color, turn := Basis.IDENTITY, polish := 0., glow := 0.):
	tone(col, glow, polish)
	var inner := size * .5 - Vector3.ONE * r
	var steps := [-1., -.62, .62, 1.]
	for axis in 3:
		for side in [-1., 1.]:
			for i in 3:
				for j in 3:
					var ring := []
					for c in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]:
						var v := Vector3.ZERO
						v[axis] = side
						v[(axis + 1) % 3] = steps[c[0]]
						v[(axis + 2) % 3] = steps[c[1]]
						# towards the rim the direction bends round the corner, in the middle it stays flat
						var n := v
						for k in 3:
							if k != axis and absf(v[k]) < .7: n[k] = 0.
						n = n.normalized()
						var core := Vector3(signf(v.x), signf(v.y), signf(v.z)) * inner
						ring.append([at + turn * (core + n * r), turn * n])
					var order := [0, 1, 2, 0, 2, 3]
					for k in order: vertex(ring[k][0], ring[k][1])

func tube(points: Array, r: float, col: Color, sides := 7, joints := true):
	for i in points.size() - 1: pipe(points[i], points[i + 1], r, col, sides)
	if joints:
		for p in points: orb(p, Vector3.ONE * r, col, 4, sides)

func arch(center: Vector3, radius: float, legs: float, r: float, col: Color, steps := 9):
	# an upside-down U in the plane of the wheel (local YZ)
	var pts := [center + Z * -radius - U * legs]
	for i in steps + 1:
		var a := PI * i / steps
		pts.append(center + Z * (-cos(a) * radius) + U * sin(a) * radius)
	pts.append(center + Z * radius - U * legs)
	tube(pts, r, col, 8, false)

# --- the stand ----------------------------------------------------------------------------------
# One wheel stand per bike: the front wheel rolls between two enamel hoops on a small timber foot.
# The origin is the ground under the front hub, and the hoops end before the fork.
func rack():
	for z in [-.45, .17]:
		block(Vector3(0, .035, z), Vector3(.62, .085, .13), .022, CHERRY)
		for x in [-.25, .25]:
			disk(Vector3(x, .0785, z), .021, BRASS, 8)
	for x in [-.064, .064]:
		pipe(Vector3(x, .085, -.5), Vector3(x, .085, .24), .017, INK, 6)
		arch(Vector3(x, .36, -.245), .185, .29, .0235, SEA)
		for z in [-.43, -.06]:
			pipe(Vector3(x, .13, z), Vector3(x, .205, z), .03, BRASS, 8)
	# A brass bridge over the top keeps the pair together and shines as she rolls in.
	pipe(Vector3(-.085, .545, -.245), Vector3(.085, .545, -.245), .02, BRASS, 8)
	for x in [-.094, .094]: orb(Vector3(x, .545, -.245), Vector3.ONE * .031, GOLD, 5, 8, 0, .8)

# Ribbon rolls on a dowel and a pair of scissors, for the counter under the sign.
func spools():
	block(Vector3(0, .014, 0), Vector3(.40, .028, .17), .01, CEDAR)
	for x in [-.18, .18]: block(Vector3(x, .09, 0), Vector3(.026, .16, .07), .009, CEDAR)
	pipe(Vector3(-.19, .135, 0), Vector3(.19, .135, 0), .012, BRASS, 7)
	var rolls := [RED, SKY, SUN, LEAF]
	for i in 4:
		var x := -.12 + i * .08
		pipe(Vector3(x - .027, .135, 0), Vector3(x + .027, .135, 0), .062, rolls[i], 14)
		for s in [-1, 1]: disk(Vector3(x + s * .0275, .135, 0), .062, (rolls[i] as Color).darkened(.12), 14, X * s)
		# a loose end hangs down over the edge of the counter
		plank(Vector3(x, .075 - .012 * (i % 2), .062), Vector3(.044, .125 + .024 * (i % 2), .005), rolls[i], Basis(X, .1))
	for s in [-1, 1]:
		var hole := Vector3(.13, .012, .165 + s * .034)
		for k in 8:
			pipe(hole + X.rotated(U, TAU * k / 8.) * .026, hole + X.rotated(U, TAU * (k + 1) / 8.) * .026, .007, RED, 5)
		pipe(hole - X * .026, Vector3(-.06, .012, .165 - s * .011), .0065, Color("cfd3cf"), 4)

# The board beside the trail on the days the stand is open: a chalk bicycle, and room for two lines of letters above it
# (world/valet_stand.gd writes them).
func open_board():
	for s in [-1., 1.]:
		var lean := Basis(X, s * -.19)
		var mid := Vector3(0, .475, s * .098)
		block(mid, Vector3(.68, .92, .034), .013, CHERRY, lean)
		var face := func(x: float, y: float, z := .0215) -> Vector3: return mid + lean * Vector3(x, y, s * z)
		plank(face.call(0, .035, .0185), Vector3(.57, .76, .004), Color("35514b"), lean)
		for x in [-.29, .29]: block(face.call(x, -.475, 0), Vector3(.06, .07, .06), .014, CEDAR, lean)
		var chalk := CREAM
		var hubs := [Vector2(-.125, -.215), Vector2(.125, -.215)]
		for hub in hubs:
			for k in 14:
				var a := TAU * k / 14.
				var b := TAU * (k + 1) / 14.
				pipe(face.call(hub.x + cos(a) * .082, hub.y + sin(a) * .082), face.call(hub.x + cos(b) * .082, hub.y + sin(b) * .082), .0052, chalk, 4)
		for line in [[-.125, -.215, -.07, -.105], [-.07, -.105, .075, -.105], [.075, -.105, .0, -.215], [.0, -.215, -.07, -.105],
				[-.125, -.215, .0, -.215], [.125, -.215, .07, -.075], [.07, -.075, .108, -.066], [-.095, -.085, -.05, -.085], [-.07, -.105, -.073, -.086]]:
			pipe(face.call(line[0], line[1]), face.call(line[2], line[3]), .0052, chalk, 4)
	pipe(Vector3(-.31, .925, 0), Vector3(.31, .925, 0), .019, BRASS, 8)

# --- what makes a bike somebody's own ------------------------------------------------------------
# On the rear rack: origin on the ground under the middle of the bike, like the bike itself.
func child_seat():
	var c := Vector3(0, .93, .60)
	for x in [-.1, .1]:
		pipe(Vector3(x, .80, .30), Vector3(x, .86, .80), .013, INK)
		pipe(Vector3(x, .85, .72), Vector3(x * 1.2, .36, .68), .011, INK)
	block(c + Vector3(0, -.03, 0), Vector3(.33, .09, .30), .035, SUN)
	block(c + Vector3(0, .22, .15), Vector3(.35, .47, .075), .035, SUN, Basis(X, .13))
	block(c + Vector3(0, .205, .112), Vector3(.25, .34, .045), .02, RED, Basis(X, .13))
	block(c + Vector3(0, .022, -.005), Vector3(.25, .035, .24), .016, RED)
	for s in [-1, 1]:
		block(c + Vector3(s * .175, .10, .055), Vector3(.045, .20, .22), .02, SUN.darkened(.06))
		# footrests either side of the back wheel
		block(c + Vector3(s * .185, -.20, -.12), Vector3(.05, .30, .075), .02, SUN.darkened(.06))
		block(c + Vector3(s * .195, -.345, -.16), Vector3(.085, .03, .15), .012, COAL)
	pipe(c + Vector3(-.15, .16, -.10), c + Vector3(.15, .16, -.10), .02, RED, 8)

func book_crate():
	for x in [-.1, .1]:
		pipe(Vector3(x, .80, .30), Vector3(x, .84, .82), .013, INK)
		pipe(Vector3(x, .83, .72), Vector3(x * 1.2, .36, .68), .011, INK)
	var c := Vector3(0, .865, .60)
	block(c, Vector3(.40, .025, .34), .008, ASPEN)
	for h in [.055, .125, .195]:
		for s in [-1, 1]:
			block(c + Vector3(0, h, s * .168), Vector3(.41, .052, .017), .006, ASPEN.darkened(.05 * float(h > .1)))
			block(c + Vector3(s * .2, h, 0), Vector3(.017, .052, .32), .006, ASPEN.darkened(.05 * float(h > .1)))
	for x in [-.19, .19]:
		for z in [-.155, .155]: block(c + Vector3(x, .115, z), Vector3(.03, .225, .03), .007, CHERRY)
	var spines := [RED, CREAM, IVY, SKY, SUN, PLUM, BLUSH]
	var x := -.158
	for i in 7:
		var thick: float = [.045, .036, .052, .04, .046, .038, .05][i]
		var tall: float = [.27, .30, .255, .29, .27, .31, .26][i]
		block(c + Vector3(x + thick * .5, .015 + tall * .5, .01), Vector3(thick, tall, .21), .006, spines[i], Basis(Z, -.05 if i == 6 else 0.))
		plank(c + Vector3(x + thick * .5, .015 + tall * .72, -.098), Vector3(thick * .7, .02, .004), GOLD)
		plank(c + Vector3(x + thick * .5, .015 + tall + .0015, .012), Vector3(thick * .72, .004, .18), CREAM)
		x += thick + .0025

func courier_box():
	for x in [-.1, .1]:
		pipe(Vector3(x, .80, .30), Vector3(x, .84, .82), .013, INK)
		pipe(Vector3(x, .83, .72), Vector3(x * 1.2, .36, .68), .011, INK)
	var c := Vector3(0, 1.035, .60)
	block(c, Vector3(.40, .36, .40), .035, Color("e8842f"))
	block(c + U * .185, Vector3(.415, .055, .415), .022, COAL)
	block(c + Vector3(0, -.13, 0), Vector3(.408, .03, .408), .01, Color("f6efdc"), Basis.IDENTITY, .9)
	for s in [-1, 1]: block(c + Vector3(s * .11, .02, -.203), Vector3(.03, .33, .014), .006, COAL)
	block(c + Vector3(0, .05, .203), Vector3(.2, .13, .012), .005, CREAM)
	# one parcel strapped on top, because one always is
	block(c + Vector3(.03, .26, .01), Vector3(.24, .11, .19), .012, PAPER, Basis(U, .22))
	plank(c + Vector3(.03, .26, .01), Vector3(.03, .118, .198), RED, Basis(U, .22))

func trail_flag():
	pipe(Vector3(.09, .38, .72), Vector3(.12, 1.95, .86), .011, CREAM, 6)
	orb(Vector3(.12, 1.96, .86), Vector3.ONE * .02, SUN, 4, 7)
	tone(Color("f0742c"))
	var a := Vector3(.12, 1.93, .86)
	var b := Vector3(.117, 1.64, .834)
	for s in [-1, 1]:
		vertex(a, X * s); vertex(b, X * s); vertex(Vector3(.10, 1.79, 1.24), X * s)
	block(Vector3(0, 1.02, -.63), Vector3(.2, .15, .02), .01, CREAM, Basis(X, -.12))
	disk(Vector3(0, 1.02, -.643), .055, RED, 14, -Z)

# A wicker basket with a checked cloth and two paper cups, on the bars.
func front_basket():
	var c := Vector3(0, .735, -.655)
	for i in 5:
		var h := .02 + i * .042
		var w := .27 + i * .017
		block(c + U * h, Vector3(w, .04, w * .78), .019, Color("c8803e").lightened(.11 * (i % 2)))
	for i in 5:
		for s in [-1, 1]: plank(c + Vector3((i - 2) * .062, .10, s * (.128 + .0)), Vector3(.016, .19, .012), CHERRY, Basis(X, s * .12))
	block(c + U * .212, Vector3(.355, .032, .28), .015, CHERRY)
	block(c + Vector3(0, .222, 0), Vector3(.30, .045, .225), .02, CREAM)
	for i in 3: plank(c + Vector3(-.095 + i * .095, .2462, 0), Vector3(.03, .003, .21), RED)
	for i in 2: plank(c + Vector3(0, .2468, -.05 + i * .10), Vector3(.28, .003, .03), RED)
	for x in [-.07, .06]:
		rise(c + Vector3(x, .235, -.02 + .04 * float(x > 0)), [[0., .031], [.105, .04, CREAM], [.11, .044, CEDAR], [.125, .042, CEDAR], [.129, .001, CEDAR]], 10, .3)

# --- the little jobs ----------------------------------------------------------------------------
func pump():
	for s in [-1, 1]: block(Vector3(s * .105, .016, 0), Vector3(.15, .03, .075), .012, COAL)
	rise(Vector3.ZERO, [[.01, .05], [.055, .046, COAL], [.06, .034, RED], [.50, .034, RED], [.505, .042, BRASS], [.54, .042, BRASS], [.545, .001, BRASS]], 12, .5)
	rise(Vector3(0, .09, .04), [[-.05, .001], [-.045, .05, CREAM], [.0, .05, CREAM], [.005, .001, CREAM]], 12, .5)
	var hose := [Vector3(0, .07, -.03), Vector3(-.05, .13, -.09), Vector3(-.15, .20, -.12), Vector3(-.26, .19, -.10), Vector3(-.35, .13, -.05), Vector3(-.40, .10, -.01)]
	tube(hose, .0105, INK, 6)

func pump_handle():
	pipe(Vector3(0, -.42, 0), Vector3(0, .06, 0), .011, Color("cfd3cf"), 7)
	pipe(Vector3(-.13, .07, 0), Vector3(.13, .07, 0), .022, CEDAR, 9)
	for s in [-1, 1]: orb(Vector3(s * .13, .07, 0), Vector3.ONE * .025, CEDAR, 5, 9)

func cloth():
	block(Vector3(0, .012, 0), Vector3(.17, .024, .13), .011, CREAM)
	block(Vector3(.008, .034, .005), Vector3(.155, .022, .118), .01, CREAM.darkened(.04), Basis(U, .12))
	for s in [-1, 1]: plank(Vector3(s * .06, .0462, .005), Vector3(.014, .003, .118), SEA, Basis(U, .12))

# --- what the afternoon brought -------------------------------------------------------------------
# Origin in the hand.
func rabbit_balloon():
	pipe(Vector3.ZERO, Vector3(.02, .72, 0), .0045, CREAM, 4)
	var c := Vector3(.02, .95, 0)
	orb(c, Vector3(.185, .205, .18), BLUSH, 10, 18, 0, .9)
	for s in [-1, 1]:
		orb(c + Vector3(s * .085, .30, .01), Vector3(.05, .17, .042), BLUSH, 8, 12, 0, .9, Basis(Z, -s * .2))
		orb(c + Vector3(s * .088, .30, -.022), Vector3(.026, .12, .025), CREAM, 7, 10, 0, .5, Basis(Z, -s * .2))
		orb(c + Vector3(s * .068, .045, -.162), Vector3(.018, .026, .014), INK, 6, 9, 0, .9)
	orb(c + Vector3(0, -.02, -.18), Vector3(.022, .015, .012), RED, 5, 9, 0, .9)
	taper(c - U * .20, c - U * .235, .012, .028, 8, BLUSH, .9)

func books():
	var y := .0
	for row in [[.21, .042, .155, RED, .0], [.195, .034, .145, SKY, .14], [.18, .038, .135, SUN, -.1]]:
		var turn := Basis(U, row[4])
		block(Vector3(0, y + row[1] * .5, 0), Vector3(row[0], row[1], row[2]), .005, row[3], turn)
		plank(Vector3(0, y + row[1] * .5, 0) + turn * Vector3(.006, 0, .004), Vector3(row[0] * .985, row[1] * .68, row[2] * .985), CREAM, turn)
		y += row[1] + .001

func bread():
	block(Vector3(0, .13, 0), Vector3(.2, .27, .13), .022, PAPER)
	plank(Vector3(0, .15, -.0662), Vector3(.11, .07, .003), RED)
	for i in 3:
		var b := Vector3(-.055 + i * .055, .245, .01 * (i - 1))
		orb(b + U * .05, Vector3(.033, .16, .036), Color("c98a45"), 7, 10, 0, .3, Basis(Z, (1 - i) * .13))
		for k in 3: plank(b + Vector3((i - 1) * .012 * k, .09 + k * .035, -.034), Vector3(.034, .008, .008), Color("f0cf97"), Basis(Z, .5))

func flowers():
	taper(Vector3(0, -.10, 0), Vector3(0, .17, 0), .02, .115, 9, CREAM, .1)
	plank(Vector3(0, .01, -.052), Vector3(.075, .026, .012), RED)
	for i in 5:
		var d := Vector3(cos(i * TAU / 5.), 0, sin(i * TAU / 5.))
		sphere(Vector3(0, .19, 0) + d * .075, Vector3(.062, .06, .062), LEAVES[i % 4], 5)
	for i in 7:
		var d := Vector3(cos(i * TAU / 6.), 0, sin(i * TAU / 6.)) if i < 6 else Vector3.ZERO
		petunia(Vector3(0, .235 + .035 * float(i == 6), 0) + d * .078, .058, (d + U * .9).normalized(), PETALS[i % PETALS.size()])

func pumpkin():
	orb(Vector3(0, .0, 0), Vector3(.165, .125, .165), Color("e8792b"), 9, 24, 8, .25)
	taper(Vector3(0, .10, 0), Vector3(.02, .175, .01), .024, .015, 6, LEAF.darkened(.2))
	quad(Vector3(.015, .125, 0), Vector3(.07, .15, .035), Vector3(.13, .13, .02), Vector3(.075, .125, -.03), U)

func peaches():
	block(Vector3(0, .09, 0), Vector3(.21, .19, .15), .02, PAPER)
	plank(Vector3(0, .10, -.0765), Vector3(.12, .06, .003), LEAF)
	for p in [Vector3(-.055, .20, -.03), Vector3(.05, .20, -.035), Vector3(.0, .205, .04), Vector3(.0, .245, -.005)]:
		orb(p, Vector3.ONE * .052, PEACH, 7, 10, 0, .1)
		orb(p + Vector3(.018, .012, -.016), Vector3.ONE * .039, Color("e8694a"), 6, 9, 0, .1)
	quad(Vector3(0, .29, 0), Vector3(.03, .31, .02), Vector3(.075, .30, .01), Vector3(.03, .295, -.015), U)

func ice_cream():
	taper(Vector3(0, -.09, 0), Vector3(0, .10, 0), .008, .05, 10, Color("d99a52"), .1)
	orb(Vector3(0, .125, 0), Vector3(.06, .056, .06), CREAM, 7, 12)
	orb(Vector3(.006, .20, 0), Vector3(.053, .052, .053), BLUSH, 7, 12)
	orb(Vector3(.01, .262, 0), Vector3.ONE * .017, RED, 5, 8, 0, .8)

func kite():
	xf = Transform3D(Basis.IDENTITY, Vector3(-.13, -.13, 0))      # beside the one who holds it, not before their face
	var top := Vector3(0, .42, 0); var low := Vector3(0, -.28, 0)
	var l := Vector3(-.24, .16, .015); var r := Vector3(.24, .16, .015); var mid := Vector3(0, .16, -.03)
	for f in [[top, l, mid, SUN], [top, mid, r, RED], [low, mid, l, SEA], [low, r, mid, SUN]]:
		tone(f[3])
		var n: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
		for k in 3: vertex(f[k], -n)
	pipe(top, low, .006, CEDAR, 4); pipe(l, r, .006, CEDAR, 4)
	var at := low
	for i in 5:
		var next := low + Vector3(.05 * sin(i * 1.7 + 1.), -.09 * (i + 1), .02 * cos(i * 2.1))
		pipe(at, next, .004, CREAM, 4)
		plank(next, Vector3(.075, .022, .008), [RED, SEA, SUN][i % 3], Basis(Z, .5 - i % 2))
		at = next

func fern():
	rise(Vector3(0, -.06, 0), [[0., .062], [.10, .088, Color("c56a42")], [.105, .098, Color("d07b50")], [.13, .098, Color("d07b50")], [.132, .001, CEDAR]], 12, .1)
	for i in 11:
		var a := i * 2.399
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(U)
		var up := .19 + .07 * (i % 3)
		var root := Vector3(0, .07, 0)
		var bend := root + d * .075 + U * up
		var tip := root + d * (.18 + .025 * (i % 2)) + U * (up - .05)
		tone(LEAVES[i % 3 + 1])
		quad(root, bend - side * .034, bend + U * .012, bend + side * .034, d + U)
		quad(bend - side * .034, tip, tip, bend + side * .034, d * .4 + U)

func cocoa():
	rise(Vector3(0, -.055, 0), [[0., .034], [.115, .045, CREAM], [.118, .049, RED], [.137, .047, RED], [.14, .001, RED]], 12, .3)
	taper(Vector3(0, -.02, 0), Vector3(0, .03, 0), .0405, .0435, 12, CHERRY)

func wreath():
	for i in 16:
		var a := TAU * i / 16.
		sphere(Vector3(cos(a), sin(a), 0) * .15, Vector3(.052, .05, .042), LEAVES[i % 3], 5)
		if i % 3 == 0: orb(Vector3(cos(a + .15) * .15, sin(a + .15) * .15, -.042), Vector3.ONE * .016, RED, 4, 7, 0, .7)
	for s in [-1, 1]:
		orb(Vector3(s * .045, -.145, -.045), Vector3(.045, .028, .02), RED, 5, 9, 0, .3, Basis(Z, s * .25))
		plank(Vector3(s * .025, -.21, -.04), Vector3(.03, .09, .008), RED, Basis(Z, s * .2))
	orb(Vector3(0, -.145, -.055), Vector3.ONE * .018, RED, 5, 8, 0, .3)

# A sketchbook, open at the page with the bridge.
func sketch():
	block(Vector3(0, .1, 0), Vector3(.30, .215, .018), .006, CEDAR)
	plank(Vector3(0, .1, -.0105), Vector3(.28, .197, .004), CREAM)
	plank(Vector3(0, .152, -.0130), Vector3(.25, .07, .002), Color("bcd9e2"))
	plank(Vector3(0, .055, -.0130), Vector3(.25, .055, .002), SEA)
	plank(Vector3(0, .102, -.0132), Vector3(.25, .042, .002), LEAF)
	var last := Vector3(-.118, .092, -.0150)
	for i in range(1, 9):
		var u := i / 8.
		var next := Vector3(-.118 + .236 * u, .092 + .012 * sin(u * PI), -.0150)
		rail(last, next, .007, .003, INK)
		last = next
	for s in [-1, 1]: rail(Vector3(s * .035, .07, -.0150), Vector3(s * .02, .178, -.0150), .006, .003, RED)
	orb(Vector3(.095, .168, -.0145), Vector3(.014, .014, .003), SUN, 5, 9)

# --- ribbon ---------------------------------------------------------------------------------------
# UV.x runs along the ribbon in ribbon widths, UV.y across it; COLOR.r is how freely a point may flutter.
const WIDE := .062

func band(points: Array, wide := WIDE, from := 0., free := 0., cut := 0):
	var along := from
	var up := Vector3.ZERO
	for i in points.size() - 1:
		var a: Vector3 = points[i][0]; var b: Vector3 = points[i + 1][0]
		var across_a: Vector3 = points[i][1]; var across_b: Vector3 = points[i + 1][1]
		var step := a.distance_to(b) / wide
		up = (b - a).cross(across_a).normalized()
		var fa := free * i / (points.size() - 1.); var fb := free * (i + 1.) / (points.size() - 1.)
		var corners := [[a - across_a * wide * .5, along, 0., fa], [a + across_a * wide * .5, along, 1., fa],
			[b + across_b * wide * .5, along + step, 1., fb], [b - across_b * wide * .5, along + step, 0., fb]]
		for k in [0, 1, 2, 0, 2, 3]:
			surface.set_color(Color(corners[k][3], 0, 0)); surface.set_uv(Vector2(corners[k][1], corners[k][2]))
			vertex(corners[k][0], up)
		along += step
	if cut == 0: return
	# the cut end: three teeth
	var e: Vector3 = points[-1][0]; var d: Vector3 = (e - points[-2][0]).normalized(); var w: Vector3 = points[-1][1]
	for i in 3:
		var l := e + w * wide * (-.5 + i / 3.); var r := e + w * wide * (-.5 + (i + 1) / 3.)
		for v in [[l, along, i / 3.], [r, along, (i + 1) / 3.], [(l + r) * .5 + d * wide * .28, along + .28, (i + .5) / 3.]]:
			surface.set_color(Color(free, 0, 0)); surface.set_uv(Vector2(v[1], v[2])); vertex(v[0], up)

# Half a ribbon tied round the seat post: a turn, a loop and two tails with a cut end.
func ribbon_tail():
	var turn := []
	for i in 13:
		var a := TAU * i / 12.
		turn.append([Vector3(cos(a) * .036, 0, sin(a) * .036), U])
	band(turn, .05)
	for s in [-1, 1]:
		var loop := []
		for i in 8:
			var a := TAU * i / 7.
			loop.append([Vector3(s * (.012 + .052 * (1. - cos(a)) * .5 * 1.5), .032 * sin(a) + .01, .045), Z])
		band(loop, .05)
		var tail := []
		for i in 6:
			var t := i / 5.
			tail.append([Vector3(s * (.012 + .055 * t), -.01 - .235 * t, .048 + .035 * t * t), Vector3(1, 0, .2 * s).normalized()])
		band(tail, .06, 0., 1., 1)

# The whole bow she wears home on her own bike.
func ribbon_bow():
	for s in [-1, 1]:
		var loop := []
		for i in 13:
			var a := TAU * i / 12.
			loop.append([Vector3(s * .078 * (1. - cos(a)), .062 * sin(a) + .02 * (1. - cos(a)) * .5, .012 * sin(a * .5)), Z])
		band(loop, .085)
		var tail := []
		for i in 7:
			var t := i / 6.
			tail.append([Vector3(s * (.01 + .10 * t), -.012 - .25 * t, .02 + .03 * sin(t * PI)), Vector3(1, .3 * s, 0).normalized()])
		band(tail, .075, 0., 1., 1)
	var knot := []
	for i in 9:
		var a := TAU * i / 8.
		knot.append([Vector3(0, cos(a) * .032, sin(a) * .032), X])
	band(knot, .06)

# The other half, held up in a hand: it hangs from the origin, the cut end below.
# A whole ribbon held at both ends, before it is cut: half a meter along X, its broad side to whoever looks.
func ribbon_span():
	var pts := []
	for i in 9:
		var t := i / 8.
		pts.append([Vector3(-.25 + .5 * t, -.018 * sin(t * PI), 0), U])
	band(pts, .075)

func ribbon_strip():
	var pts := []
	for i in 9:
		var t := i / 8.
		pts.append([Vector3(.012 * sin(t * 5.), .05 - .40 * t, .018 * sin(t * 7. + 1.)), X])
	band(pts, .075, 0., 1., 1)

# One half of a pair of scissors, pivot at the origin, blade along -Z; the other half is the same one turned over.
func scissor():
	plank(Vector3(.004, .003, -.055), Vector3(.016, .005, .12), Color("dfe5e4"), Basis(U, .07))
	pipe(Vector3(0, -.006, 0), Vector3(0, .008, 0), .009, BRASS, 8)
	var hole := Vector3(-.026, .003, .075)
	pipe(Vector3(0, .003, 0), hole + Vector3(.012, 0, -.018), .0065, RED, 6)
	for k in 10:
		var a := TAU * k / 10.
		var b := TAU * (k + 1) / 10.
		pipe(hole + Vector3(cos(a) * .019, 0, sin(a) * .025), hole + Vector3(cos(b) * .019, 0, sin(b) * .025), .0062, RED, 6)
