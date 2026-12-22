extends "res://../tools/bake_christmas.gd"
## Bake Santa's float and what goes with it: wagon and sleigh, the carved reindeer, his hat and beard, the sign at Court
## Square, the light strings over the street, the garland for her handlebar, the bells for her door and the cup of cocoa.
## godot --headless --path game -s ../tools/bake_sleigh.gd [-- only=NAME]
const RED := Color("a3212b")
const GOLD := Color("d9a441")
const SNOW := Color("f3efe6")
const OAK := Color("8a5f3c")
const BULB := Color("ffcf86")

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.trim_prefix("only=")
	wagon()
	deer()
	santa_clothes()
	sign_board()
	keepsakes()
	quit()

# A rope of fir with little lamps in it, hanging between two points (or through several).
func garland(k, points: Array, thick := .11, lamps := .22, sag := 0.0, glow := BULB):
	var way := points.duplicate()
	if sag > 0.0 and points.size() == 2:
		way = []
		for i in 7:
			var u := i / 6.0
			way.append((points[0] as Vector3).lerp(points[1], u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u))
	k.trail(way, thick * .62, thick * .62, FIR.darkened(.18), 0, Vector3.UP, 3, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([points, thick])
	var since := 0.0; var bulb := lamps * .5; var turn := 0.0
	for j in way.size() - 1:
		var from: Vector3 = way[j]; var to: Vector3 = way[j + 1]
		var l := from.distance_to(to)
		var along := (to - from).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < .8 else Vector3.RIGHT).normalized()
		var n := maxi(1, int(l / (thick * .17)))
		for i in n:
			var at := from.lerp(to, (i + rng.randf()) / n)
			turn += 2.399
			var out := side.rotated(along, turn)
			# a flat needle, pointing out and along; both of its sides are seen
			var root := at + out * thick * .18
			var tip := at + out * thick * rng.randf_range(.66, 1.02) + along * thick * rng.randf_range(-.25, .75)
			var broad := (tip - root).cross(out.lerp(along, .4)).normalized() * thick * rng.randf_range(.11, .17)
			var middle := root.lerp(tip, .45)
			var tint: Color = [FIR, FIR2, FIR2.lightened(.10), FIR.lightened(.06)][i % 4]
			for face in [1.0, -1.0]:
				var normal: Vector3 = (out + (tip - root).cross(broad).normalized() * .35 * face).normalized()
				var corners := [root, middle + broad * face, tip, middle - broad * face]
				for half in [[0, 1, 2], [0, 2, 3]]:
					for q: int in half: k._corner(0, corners[q], normal, tint)
			since += l / n
			if since >= bulb:
				bulb += lamps
				k.orb(at + side.rotated(along, turn + 1.3) * thick * .62, Vector3.ONE * thick * .24, glow, 1, Basis.IDENTITY, 7, 5)

func ribbon_bow(k, at: Vector3, s: float, turn := Basis.IDENTITY, color := RED):
	for side in [-1.0, 1.0]:
		k.trail([at, at + turn * Vector3(side * .55, .34, .10) * s, at + turn * Vector3(side * .95, .05, .06) * s, at + turn * Vector3(side * .5, -.22, .10) * s, at],
			[.10 * s, .40 * s, .46 * s, .36 * s, .10 * s], .05 * s, color, 0, turn * Vector3.BACK, 4, 6)
		k.trail([at, at + turn * Vector3(side * .26, -.55, .08) * s, at + turn * Vector3(side * .48, -1.15, .04) * s], [.12 * s, .26 * s, .34 * s], .03 * s, color.darkened(.08), 0, turn * Vector3.RIGHT, 3, 6)
	k.orb(at + turn * Vector3(0, 0, .08) * s, Vector3(.17, .19, .15) * s, color.darkened(.05), 0, Basis.IDENTITY, 9, 6)

func cane(k, foot: Vector3, tall: float, r := .038):     # a pole striped like candy
	var n := int(tall / .11)
	for i in n:
		k.lathe(foot + Vector3.UP * tall * i / n, [[r, 0], [r, tall / n]], RED if i % 2 else SNOW, 0, Basis.IDENTITY, 10)
	k.orb(foot, Vector3(r * 2.1, .05, r * 2.1), GOLD, 2, Basis.IDENTITY, 12, 6)

func street_lantern(k, at: Vector3, s := 1.0):
	k.lathe(at, [[0, 0], [.07 * s, 0], [.085 * s, .02 * s], [.085 * s, .035 * s], [.06 * s, .04 * s]], GOLD, 2, Basis.IDENTITY, 12)
	k.lathe(at + Vector3.UP * .04 * s, [[.055 * s, 0], [.085 * s, .10 * s], [.075 * s, .20 * s], [.05 * s, .215 * s]], BULB, 1, Basis.IDENTITY, 12)
	for i in 6:
		var a := TAU * i / 6.0
		var way := Vector3(cos(a), 0, sin(a))
		k.trail([at + way * .06 * s + Vector3.UP * .035 * s, at + way * .091 * s + Vector3.UP * .14 * s, at + way * .056 * s + Vector3.UP * .255 * s], .011 * s, .011 * s, GOLD.darkened(.35), 2, Vector3.UP, 2, 5)
	k.lathe(at + Vector3.UP * .25 * s, [[0, 0], [.10 * s, 0], [.10 * s, .015 * s], [.045 * s, .075 * s], [.018 * s, .10 * s], [.018 * s, .125 * s], [0, .13 * s]], RED, 0, Basis.IDENTITY, 12)

# --- the wagon with the sleigh. It runs along -Z ----------------------------------------------------------------------
func wagon():
	var k = Craft.new()
	var W := 1.12; var L := 3.35; var TOP := .62
	for z in [-2.35, 2.35]:
		for x in [-.86, .86]:
			k.lathe(Vector3(x - .09, .27, z), [[0, 0], [.20, 0], [.27, .02], [.27, .16], [.20, .18], [0, .18]], Color("2b2a2c"), 0, Basis(Vector3.BACK, -PI * .5), 18)
			k.lathe(Vector3(x + (.095 if x > 0 else -.095), .27, z), [[0, 0], [.12, 0], [.11, .015], [0, .02]], GOLD, 2, Basis(Vector3.BACK, -PI * .5 * signf(x)), 14)
	k.box(Vector3(0, .50, 0), Vector3(W * 2, .11, L * 2), OAK, .03)
	k.box(Vector3(0, .585, 0), Vector3(W * 2 - .10, .06, L * 2 - .10), SNOW, .028)            # the snow on it is felt
	var fir := Color("2c5a3c")
	for side in [-1.0, 1.0]:
		k.box(Vector3(side * (W - .02), .13, 0), Vector3(.05, .42, L * 2 - .06), fir, .02)
		k.box(Vector3(side * (W + .005), .13, 0), Vector3(.03, .045, L * 2 - .04), GOLD, .012, 2)
		k.box(Vector3(0, .13, side * (L - .02)), Vector3(W * 2 - .06, .42, .05), fir, .02)
		k.box(Vector3(0, .13, side * (L + .005)), Vector3(W * 2 - .04, .045, .03), GOLD, .012, 2)
	# snow lies on the edge in soft lumps
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	for i in 46:
		var u := i / 46.0
		var side := -1.0 if i % 2 else 1.0
		k.orb(Vector3(side * (W - .06), .60, lerpf(-L + .1, L - .1, u)), Vector3(rng.randf_range(.07, .11), rng.randf_range(.035, .06), rng.randf_range(.14, .24)), SNOW, 0, Basis.IDENTITY, 9, 5)
	# swags of fir along the sides, a red bow where they meet, warm bulbs in between
	var fields := 6
	for side in [-1.0, 1.0]:
		for i in fields:
			var z0 := lerpf(-L + .06, L - .06, float(i) / fields)
			var z1 := lerpf(-L + .06, L - .06, float(i + 1) / fields)
			garland(k, [Vector3(side * (W + .04), .52, z0), Vector3(side * (W + .04), .52, z1)], .085, .17, .17)
			ribbon_bow(k, Vector3(side * (W + .06), .53, z0), .13, Basis(Vector3.UP, side * PI * .5))
		ribbon_bow(k, Vector3(side * (W + .06), .53, L - .06), .13, Basis(Vector3.UP, side * PI * .5))
	for i in 3:
		for side in [-1.0, 1.0]:
			var x0 := lerpf(-W + .04, W - .04, i / 3.0)
			var x1 := lerpf(-W + .04, W - .04, (i + 1) / 3.0)
			garland(k, [Vector3(x0, .52, side * (L + .04)), Vector3(x1, .52, side * (L + .04))], .085, .17, .15)
	# four candy poles with lanterns, a garland along each side between them
	for x in [-1.0, 1.0]:
		for z in [-3.12, -.98, 3.12]:
			cane(k, Vector3(x, .62, z), 1.42 if z < 3.0 else 1.72)
			street_lantern(k, Vector3(x, 2.04 if z < 3.0 else 2.34, z), 1.25)
		garland(k, [Vector3(x, 1.96, -3.12), Vector3(x, 1.96, -.98)], .10, .20, .30)
		garland(k, [Vector3(x, 1.96, -.98), Vector3(x, 2.24, 3.12)], .10, .20, .42)
	garland(k, [Vector3(-1.0, 2.24, 3.12), Vector3(1.0, 2.24, 3.12)], .10, .20, .20)
	sleigh(k, Vector3(0, .63, .62))
	freight(k)
	# the board at the back, an arch with room for one line
	var arch := PackedVector2Array([Vector2(-.92, .0), Vector2(.92, .0), Vector2(.92, .34)])
	for i in range(1, 12): arch.append(Vector2(.92 - 1.84 * i / 12.0, .34 + .17 * sin(PI * i / 12.0)))
	arch.append(Vector2(-.92, .34))
	k.frame = Transform3D(Basis.IDENTITY, Vector3(0, .74, L - .06))
	k.plate(arch, .05, RED, 0, .3)
	var inner := PackedVector2Array()
	for p in arch: inner.append(Vector2(p.x * .955, lerpf(.245, p.y, .87)))
	k.frame = Transform3D(Basis.IDENTITY, Vector3(0, .74, L - .038))
	k.plate(inner, .03, Color("fbf3e0"), 0, .3)
	k.frame = Transform3D.IDENTITY
	keep("santa_wagon", k)

func sleigh(k, at: Vector3):
	# x across, u forward (that is -Z), y up; all from the middle of the floor
	var p := func(x: float, u: float, y: float) -> Vector3: return at + Vector3(x, y, -u)
	for x in [-.56, .56]:
		k.trail([p.call(x, -1.30, .10), p.call(x, -.9, .055), p.call(x, .2, .045), p.call(x, 1.0, .09), p.call(x, 1.42, .32), p.call(x, 1.52, .62), p.call(x, 1.36, .80), p.call(x, 1.20, .70), p.call(x, 1.27, .58)],
			.06, .075, GOLD, 2, Vector3.RIGHT, 6, 8)
		for u in [-.82, 0.0, .78]:
			k.trail([p.call(x, u, .06), p.call(x * .96, u + .03, .20), p.call(x * .88, u - .02, .36)], .04, .05, GOLD, 2, Vector3.RIGHT, 3, 7)
	# front, floor and back in one sweep
	var sweep := [Vector2(1.30, 1.02), Vector2(1.20, .90), Vector2(1.10, .66), Vector2(.86, .42), Vector2(.4, .33), Vector2(-.5, .33), Vector2(-.92, .42), Vector2(-1.10, .72), Vector2(-1.17, 1.10), Vector2(-1.30, 1.44), Vector2(-1.42, 1.52)]
	k.trail(sweep.map(func(q): return p.call(0, q.x, q.y)), 1.20, .075, RED, 0, Vector3.RIGHT, 4, 12)
	var side_line := [Vector2(1.30, 1.02), Vector2(1.13, .98), Vector2(.92, .84), Vector2(.55, .74), Vector2(.10, .72), Vector2(-.34, .78), Vector2(-.66, .98), Vector2(-.92, 1.26), Vector2(-1.18, 1.46), Vector2(-1.42, 1.52),
		Vector2(-1.30, 1.40), Vector2(-1.17, 1.10), Vector2(-1.10, .72), Vector2(-.92, .42), Vector2(-.5, .33), Vector2(.4, .33), Vector2(.86, .42), Vector2(1.10, .66), Vector2(1.20, .90)]
	for x in [-.585, .585]:
		k.frame = Transform3D(Basis(Vector3.UP, PI * .5), at + Vector3(x, 0, 0))
		k.plate(PackedVector2Array(side_line), .06, RED, 0, .3)
		k.frame = Transform3D.IDENTITY
		k.trail(side_line.slice(0, 10).map(func(q): return p.call(x, q.x, q.y)), .085, .055, GOLD, 2, Vector3.RIGHT, 4, 8)
		k.trail(side_line.slice(9).map(func(q): return p.call(x * 1.02, q.x, q.y)), .05, .035, GOLD, 2, Vector3.RIGHT, 3, 7)
		var out := signf(x) * .035
		# a scroll of gold on the side, and three little stars
		var scroll := []
		for i in 15:
			var a := -1.2 + i * .52
			var r := .21 * (1.0 - i / 15.5)
			scroll.append(p.call(x + out, .56 + cos(a) * r, .56 + sin(a) * r * .9))
		k.trail(scroll, .02, .022, GOLD, 2, Vector3.RIGHT, 3, 6)
		var tail := [p.call(x + out, .60, .37), p.call(x + out, .2, .40), p.call(x + out, -.15, .52), p.call(x + out, -.50, .60), p.call(x + out, -.76, .80), p.call(x + out, -.72, .96), p.call(x + out, -.60, .90)]
		k.trail(tail, .02, .022, GOLD, 2, Vector3.RIGHT, 5, 6)
	for x in [-.585, .585]: k.orb(p.call(x, -1.42, 1.53), Vector3.ONE * .055, GOLD, 2, Basis.IDENTITY, 12, 8)
	for x in [-.585, .585]: k.orb(p.call(x, 1.31, 1.04), Vector3.ONE * .05, GOLD, 2, Basis.IDENTITY, 12, 8)
	# the seat: cream, buttoned, with a plaid rug over one arm
	k.box(p.call(0, -.66, .40), Vector3(1.06, .26, .56), Color("7d1720"), .05)
	k.orb(p.call(0, -.64, .68), Vector3(.53, .10, .30), Color("efe1c4"), 0, Basis.IDENTITY, 18, 8)
	for x in [-.27, .27]:
		k.orb(p.call(x, -1.06, 1.02), Vector3(.27, .34, .11), Color("efe1c4"), 0, Basis(Vector3.RIGHT, .16), 14, 9)
		k.orb(p.call(x, -.955, 1.02), Vector3(.025, .025, .02), GOLD, 2, Basis.IDENTITY, 8, 5)
	garland(k, [p.call(-.60, 1.31, 1.03), p.call(0, 1.36, .99), p.call(.60, 1.31, 1.03)], .09, .15)
	ribbon_bow(k, p.call(0, 1.42, .98), .20, Basis(Vector3.UP, PI))
	# reins to the reindeer
	for x in [-.42, .42]:
		k.trail([p.call(x * .55, 1.18, .98), p.call(x * .8, 1.7, .86), p.call(x, 2.36, .97)], .03, .012, Color("6d1a20"), 0, Vector3.UP, 4, 5)

# The sack and what has fallen out of it, and a little tree.
func freight(k):
	var hemp := Color("b08a5c")
	k.lathe(Vector3(-.28, .62, 2.50), [[0, 0], [.34, 0], [.43, .10], [.46, .32], [.42, .56], [.30, .74], [.17, .84], [.14, .88], [.20, .96], [.25, 1.04], [.20, 1.05], [0, .98]], hemp, 0, Basis.IDENTITY, 20)
	k.trail([Vector3(-.12, 1.50, 2.50), Vector3(-.28, 1.50, 2.36), Vector3(-.44, 1.50, 2.50), Vector3(-.28, 1.50, 2.64), Vector3(-.12, 1.50, 2.50)], .035, .035, RED, 0, Vector3.UP, 5, 6)
	ribbon_bow(k, Vector3(-.28, 1.50, 2.67), .13)
	for d in [[Vector3(.42, .62, 2.22), Vector3(.40, .30, .34), "2f6b63", "f3e3c0", .3], [Vector3(.36, .92, 2.24), Vector3(.27, .20, .27), "f0dcb4", "a3212b", -.2],
			[Vector3(.52, .62, 2.62), Vector3(.32, .42, .30), "a3212b", "f0dcb4", -.15], [Vector3(-.74, .62, 2.12), Vector3(.24, .22, .26), "d08b3c", "fff3df", .5]]:
		var turn := Basis(Vector3.UP, d[4])
		var size: Vector3 = d[1]
		k.box(d[0], size, Color(d[2]), .02, 0, turn)
		k.box(d[0] + Vector3.UP * .001, Vector3(size.x + .012, size.y + .008, .05), Color(d[3]), .005, 0, turn)
		k.box(d[0] + Vector3.UP * .001, Vector3(.05, size.y + .008, size.z + .012), Color(d[3]), .005, 0, turn)
		ribbon_bow(k, d[0] + Vector3.UP * (size.y + .03), .10, turn, Color(d[3]))

# --- a reindeer as on a carousel: carved, painted, on a brass pole. It looks along -Z ---------------------------------
func deer():
	for id in 2:
		var k = Craft.new()
		var coat := Color("a9774a") if id == 0 else Color("8f6140")
		var pale := Color("ecd6ae")
		var hoof := Color("3a2c25")
		k.orb(Vector3(0, .98, .10), Vector3(.205, .225, .46), coat, 0, Basis(Vector3.RIGHT, -.06), 18, 12)
		k.orb(Vector3(0, 1.02, -.24), Vector3(.20, .245, .25), coat, 0, Basis.IDENTITY, 16, 10)
		k.orb(Vector3(0, .95, -.36), Vector3(.135, .19, .14), pale, 0, Basis.IDENTITY, 14, 9)
		k.orb(Vector3(0, .87, .10), Vector3(.155, .15, .38), pale, 0, Basis.IDENTITY, 14, 9)
		k.trail([Vector3(0, 1.04, -.30), Vector3(0, 1.26, -.47), Vector3(0, 1.49, -.56)], [.30, .22, .17], [.36, .26, .20], coat, 0, Vector3.RIGHT, 5, 14)
		# a ruff of pale fur
		k.trail([Vector3(0, 1.00, -.46), Vector3(0, 1.20, -.56), Vector3(0, 1.36, -.60)], [.22, .18, .10], [.13, .11, .07], pale, 0, Vector3.RIGHT, 4, 10)
		var nod := Basis(Vector3.RIGHT, .42)
		var head := Vector3(0, 1.56, -.64)
		k.orb(head, Vector3(.105, .115, .15), coat, 0, nod, 16, 10)
		k.orb(head + nod * Vector3(0, -.03, -.16), Vector3(.068, .064, .125), coat.lightened(.12), 0, nod, 14, 9)
		k.orb(head + nod * Vector3(0, -.012, -.275), Vector3(.036, .030, .026), hoof, 0, nod, 12, 8)
		for side in [-1.0, 1.0]:
			k.orb(head + nod * Vector3(side * .082, .035, -.065), Vector3(.020, .026, .022), Color("1d1714"), 0, nod, 10, 7)
			k.orb(head + nod * Vector3(side * .090, .045, -.077), Vector3(.007, .008, .006), Color.WHITE, 0, nod, 6, 4)
			k.trail([head + Vector3(side * .07, .05, .06), head + Vector3(side * .16, .08, .10), head + Vector3(side * .235, .06, .12)], [.05, .085, .02], [.035, .03, .012], coat.darkened(.06), 0, Vector3.UP, 4, 8)
			var bone := Color("dcc296")
			var root := head + Vector3(side * .05, .09, .05)
			var beam := [root, root + Vector3(side * .10, .15, .06), root + Vector3(side * .20, .30, .05), root + Vector3(side * .19, .46, -.04), root + Vector3(side * .10, .55, -.12)]
			k.trail(beam, [.046, .040, .034, .028, .012], [.046, .040, .034, .028, .012], bone, 0, Vector3.UP, 4, 7)
			for tine in [[1, Vector3(side * .02, .11, -.13)], [2, Vector3(side * .13, .10, -.05)], [3, Vector3(side * .12, .09, .06)]]:
				k.trail([beam[tine[0]], beam[tine[0]] + tine[1] * .6 + Vector3.UP * .02, beam[tine[0]] + tine[1]], [.032, .026, .010], [.032, .026, .010], bone, 0, Vector3.UP, 3, 6)
		# legs in a gallop; the pair is not in step
		var reach := [[-.30, -.62, .54], [-.24, -.30, .62], [.42, .80, .55], [.36, .52, .62]] if id == 0 else [[-.24, -.34, .60], [-.30, -.60, .56], [.36, .54, .60], [.42, .82, .55]]
		for i in 4:
			var side := -1.0 if i % 2 else 1.0
			var hip := Vector3(side * .115, .88, reach[i][0])
			var foot := Vector3(side * .12, .88 - reach[i][2] + .13, reach[i][1])
			var knee := hip.lerp(foot, .5) + Vector3(0, .02, -.09 if i < 2 else .07)
			k.trail([hip, knee, foot], [.15, .078, .052], [.19, .088, .058], coat, 0, Vector3.RIGHT, 5, 10)
			k.orb(foot + Vector3(0, -.03, 0), Vector3(.040, .048, .048), hoof, 0, Basis.IDENTITY, 10, 6)
			k.trail([foot + Vector3(0, .09, 0), foot + Vector3(0, .045, 0)], .078, .082, RED, 0, Vector3.RIGHT, 1, 10)
		k.orb(Vector3(0, 1.10, .56), Vector3(.06, .085, .07), pale, 0, Basis(Vector3.RIGHT, -.5), 10, 7)
		# blanket, girth and bells
		var rug := []; var rug_n := []; var hem := []
		for j in 5:
			var z := lerpf(-.12, .32, j / 4.0)
			var row := []; var row_n := []
			for i in 13:
				var a := lerpf(-1.75, 1.75, i / 12.0)
				var n := Vector3(sin(a), cos(a), 0)
				row.append(Vector3(sin(a) * .222, .985 + cos(a) * .245, z)); row_n.append(n)
			rug.append(row); rug_n.append(row_n)
		k.net(rug, rug_n, RED)
		for j in [0, 4]: k.trail(rug[j], .035, .018, GOLD, 2, Vector3.BACK, 2, 6)
		for e in [0, 12]: hem.append(range(5).map(func(j): return rug[j][e]))
		for h in hem: k.trail(h, .03, .02, GOLD, 2, Vector3.UP, 2, 6)
		var collar := []
		for i in 13:
			var a := TAU * i / 12.0
			collar.append(Vector3(sin(a) * .165, 1.17 + cos(a) * .145, -.40 - cos(a) * .115))
		k.trail(collar, .05, .03, RED, 0, Vector3.BACK, 3, 7, true)
		for i in range(1, 12):
			var a := TAU * i / 12.0 + PI * .5
			if i in [3, 9]: continue
			k.orb(Vector3(sin(a) * .185, 1.17 + cos(a) * .165, -.42 - cos(a) * .125), Vector3.ONE * .024, GOLD, 2, Basis.IDENTITY, 9, 6)
		k.trail([Vector3(-.20, 1.03, -.30), Vector3(-.235, 1.05, .0), Vector3(-.225, 1.06, .3)], .035, .015, Color("6d1a20"), 0, Vector3.UP, 3, 6)
		k.trail([Vector3(.20, 1.03, -.30), Vector3(.235, 1.05, .0), Vector3(.225, 1.06, .3)], .035, .015, Color("6d1a20"), 0, Vector3.UP, 3, 6)
		# the brass pole, with its twist
		k.lathe(Vector3(0, .02, .09), [[.024, 0], [.024, 2.1]], GOLD, 2, Basis.IDENTITY, 10)
		var twist := []
		for i in 30: twist.append(Vector3(cos(i * .9) * .026, 1.24 + i * .029, .09 + sin(i * .9) * .026))
		k.trail(twist, .012, .012, GOLD.lightened(.2), 2, Vector3.UP, 2, 5)
		k.orb(Vector3(0, 2.14, .09), Vector3.ONE * .05, GOLD, 2, Basis.IDENTITY, 12, 8)
		keep("santa_deer_%d" % id, k)

# --- what makes him Santa, in the meters of the townspeople's figures: feet at 0, head around (0, 1.68, -.09), facing -Z -----
func santa_clothes():
	var fur := Color("f7f3ea")
	var red := Color("ad232d")
	var fluff := func(k, at: Vector3, r: float, seed_: int, n := 7):     # one lock of white fur
		for i in n:
			var h: float = 1.0 - 2.0 * (i + .5) / n
			var a: float = i * 2.399 + seed_
			k.orb(at + Vector3(cos(a) * sqrt(1.0 - h * h), h, sin(a) * sqrt(1.0 - h * h)) * r * .52, Vector3.ONE * r * .62, fur.darkened(.02 * ((i + seed_) % 3)), 0, Basis.IDENTITY, 7, 5)
	var hat = Craft.new()
	var tilt := Basis(Vector3.RIGHT, -.13)
	var rim := Vector3(0, 1.800, -.088)
	for i in 30:
		var a := TAU * i / 30.0
		hat.orb(rim + tilt * Vector3(cos(a) * .250, 0, sin(a) * .238), Vector3(.046, .056, .046), fur.darkened(.025 * (i % 3)), 0, Basis.IDENTITY, 8, 6)
	hat.trail([rim, rim + Vector3(0, .17, .02), rim + Vector3(.02, .32, .06), rim + Vector3(.115, .415, .12), rim + Vector3(.245, .375, .165), rim + Vector3(.325, .245, .18)],
		[.495, .440, .335, .235, .145, .070], [.475, .425, .330, .235, .145, .070], red, 0, Vector3.RIGHT, 6, 20)
	fluff.call(hat, rim + Vector3(.335, .185, .185), .068, 1, 12)
	keep("santa_hat", hat)
	var beard = Craft.new()
	beard.orb(Vector3(0, 1.415, -.235), Vector3(.205, .175, .105), fur, 0, Basis.IDENTITY, 18, 11)
	var rows := [[1.560, .262, -.205, -.320], [1.500, .262, -.205, -.352], [1.440, .240, -.215, -.362], [1.380, .208, -.225, -.358], [1.320, .166, -.235, -.342], [1.262, .112, -.245, -.318], [1.215, .050, -.255, -.292]]
	for j in rows.size():
		var row: Array = rows[j]
		var n := maxi(2, int(row[1] / .034))
		for i in n + 1:
			var u := float(i) / n * 2.0 - 1.0 + (.5 / n if j % 2 else 0.0)
			if absf(u) > 1.0 or (j == 0 and absf(u) < .62): continue
			var bow := sqrt(maxf(0.0, 1.0 - u * u))
			beard.orb(Vector3(u * row[1], row[0] + .012 * absf(u), lerpf(row[2], row[3], bow)), Vector3(.036, .047, .034), fur.darkened(.03 * ((i + j) % 3)), 0, Basis(Vector3.BACK, u * .7), 9, 7)
	for side in [-1.0, 1.0]:
		beard.trail([Vector3(side * .006, 1.548, -.352), Vector3(side * .060, 1.540, -.366), Vector3(side * .118, 1.508, -.350), Vector3(side * .152, 1.524, -.324)], [.050, .066, .052, .012], [.040, .052, .042, .010], fur.lightened(.02), 0, Vector3.UP, 5, 10)
		for i in 5:
			var u := i / 4.0
			beard.orb(Vector3(side * lerpf(.262, .268, u), lerpf(1.755, 1.560, u), lerpf(-.150, -.205, u)), Vector3(.034, .042, .046), fur.darkened(.03 * (i % 2)), 0, Basis.IDENTITY, 9, 7)
	keep("santa_beard", beard)
	var coat = Craft.new()
	coat.frame = Transform3D(Basis.from_scale(Vector3(1, 1, .84)), Vector3(0, 0, -.050))
	coat.lathe(Vector3.ZERO, [[.375, .56], [.352, .68], [.312, .90], [.288, 1.02], [.284, 1.10], [.288, 1.20], [.278, 1.32], [.236, 1.43], [.170, 1.485]], red, 0, Basis.IDENTITY, 28)
	coat.lathe(Vector3.UP * 1.055, [[.284, -.040], [.302, -.034], [.302, .034], [.284, .040]], Color("201c1d"), 0, Basis.IDENTITY, 28)
	for ring in [[.375, .565, .042, 34], [.188, 1.475, .040, 18]]:
		for i: int in ring[3]:
			var a: float = TAU * i / ring[3]
			coat.orb(Vector3(cos(a) * ring[0], ring[1], sin(a) * ring[0]), Vector3.ONE * ring[2], fur.darkened(.025 * (i % 3)), 0, Basis.IDENTITY, 8, 6)
	coat.frame = Transform3D.IDENTITY
	for i in 15:
		var u := i / 14.0
		var y := lerpf(1.44, .60, u)
		if absf(y - 1.055) < .05: continue
		var z := -.050 - .84 * (lerpf(.215, .290, smoothstep(1.46, 1.25, y)) if y > 1.10 else lerpf(.290, .372, smoothstep(1.05, .58, y)))
		coat.orb(Vector3(0, y, z), Vector3(.052, .040, .026), fur.darkened(.025 * (i % 3)), 0, Basis.IDENTITY, 9, 6)
	for d in [[Vector3(0, 1.090, -.312), Vector3(.105, .016, .014)], [Vector3(0, 1.004, -.312), Vector3(.105, .016, .014)], [Vector3(-.045, 1.004, -.312), Vector3(.016, .10, .014)], [Vector3(.045, 1.004, -.312), Vector3(.016, .10, .014)]]:
		coat.box(d[0], d[1], GOLD, .004, 2)
	for x in [-.14, .14]: coat.lathe(Vector3(x, .02, -.01), [[.10, 0], [.115, .05], [.112, .30], [.130, .56], [0, .57]], Color("241f20"), 0, Basis.IDENTITY, 16)
	keep("santa_coat", coat)

# --- Court Square -----------------------------------------------------------------------------------------------------
func sign_board():
	var k = Craft.new()
	for lean in [-1.0, 1.0]:
		var turn := Basis(Vector3.RIGHT, lean * .16)
		for x in [-.40, .40]: k.box(turn * Vector3(x, 0, 0) + Vector3(0, 0, lean * .20), Vector3(.05, 1.28, .035), OAK, .012, 0, Basis(Vector3.RIGHT, -lean * .16))
	k.frame = Transform3D(Basis(Vector3.RIGHT, -.16), Vector3(0, .36, .185))
	k.plate(soften([Vector2(-.47, 0), Vector2(.47, 0), Vector2(.47, .86), Vector2(-.47, .86)], .10), .05, RED, 0, .25)
	k.frame = Transform3D(Basis(Vector3.RIGHT, -.16), Vector3(0, .40, .200))
	k.plate(soften([Vector2(-.425, 0), Vector2(.425, 0), Vector2(.425, .78), Vector2(-.425, .78)], .09), .035, Color("fbf3e0"), 0, .25)
	k.frame = Transform3D.IDENTITY
	garland(k, [Vector3(-.50, 1.18, .06), Vector3(-.25, 1.30, .05), Vector3(0, 1.33, .05), Vector3(.25, 1.30, .05), Vector3(.50, 1.18, .06)], .10, .13)
	ribbon_bow(k, Vector3(0, 1.32, .13), .16)
	keep("santa_sign", k)

# --- what stays with her ----------------------------------------------------------------------------------------------
func keepsakes():
	# for the handlebar of the touring bike, in the bike's own meters
	var bar = Craft.new()
	garland(bar, [Vector3(-.225, 1.035, -.40), Vector3(-.15, 1.045, -.445), Vector3(-.075, 1.03, -.475), Vector3(0, 1.012, -.485), Vector3(.075, 1.03, -.475), Vector3(.15, 1.045, -.445), Vector3(.225, 1.035, -.40)], .045, .048)
	for side in [-1.0, 1.0]:
		garland(bar, [Vector3(side * .225, 1.035, -.40), Vector3(side * .245, .985, -.415), Vector3(side * .238, .925, -.42)], .038, .045)
		bar.orb(Vector3(side * .238, .905, -.42), Vector3.ONE * .019, GOLD, 2, Basis.IDENTITY, 10, 7)
	ribbon_bow(bar, Vector3(0, 1.0, -.515), .075, Basis(Vector3.UP, PI))
	keep("bike_garland", bar)
	# and along her luggage rack, where the lights are seen from behind
	var rack = Craft.new()
	for side in [-1.0, 1.0]:
		var way := []
		for i in 9:
			var u := i / 8.0
			way.append(Vector3(side * .134, .838 - .034 * absf(sin(u * PI * 3.0)), lerpf(.36, .945, u)))
		garland(rack, way, .046, .052)
	garland(rack, [Vector3(-.134, .838, .945), Vector3(-.07, .826, .968), Vector3(0, .832, .974), Vector3(.07, .826, .968), Vector3(.134, .838, .945)], .046, .046)
	ribbon_bow(rack, Vector3(0, .846, 1.004), .085)
	keep("rack_garland", rack)
	# the bells from the sleigh, for the wall by her door
	var strap = Craft.new()
	var hide := Color("6b4128")
	strap.trail([Vector3(0, .02, 0), Vector3(0, -.40, .004), Vector3(0, -.86, 0)], .062, .012, hide, 0, Vector3.RIGHT, 4, 8)
	for i in 5:
		var y := -.12 - i * .165
		strap.orb(Vector3(0, y, .036), Vector3(.041, .041, .036), GOLD, 2, Basis.IDENTITY, 16, 10)
		strap.box(Vector3(0, y - .005, .068), Vector3(.052, .009, .012), Color("4a3416"), .003)
		strap.orb(Vector3(0, y - .024, .064), Vector3(.008, .008, .008), Color("4a3416"), 0, Basis.IDENTITY, 7, 5)
	garland(strap, [Vector3(-.085, .02, .02), Vector3(0, .05, .028), Vector3(.085, .02, .02)], .055, .07)
	ribbon_bow(strap, Vector3(0, .03, .055), .11)
	keep("door_bells", strap)
	var cup = Craft.new()
	cup.lathe(Vector3.ZERO, [[0, 0], [.036, 0], [.041, .004], [.043, .012], [.044, .088], [.042, .092], [.039, .088], [.038, .070]], Color("b5262f"), 0, Basis.IDENTITY, 22)
	cup.lathe(Vector3.UP * .040, [[.0448, 0], [.0448, .016]], SNOW, 0, Basis.IDENTITY, 22)
	cup.lathe(Vector3.UP * .074, [[.0395, 0], [0, .001]], Color("5a3422"), 0, Basis.IDENTITY, 20)
	cup.trail([Vector3(.042, .076, 0), Vector3(.070, .072, 0), Vector3(.074, .046, 0), Vector3(.060, .026, 0), Vector3(.042, .022, 0)], .012, .010, Color("b5262f"), 0, Vector3.BACK, 4, 7)
	for d in [[-.012, -.010, .3], [.013, .006, 1.1], [-.004, .017, 2.0]]: cup.box(Vector3(d[0], .070, d[1]), Vector3(.017, .013, .017), Color("fff8ea"), .005, 0, Basis(Vector3.UP, d[2]))
	keep("cocoa", cup)
