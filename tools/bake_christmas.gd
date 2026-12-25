extends "res://../tools/sew_festive.gd"
## Bake the Christmas things: presents, gifts, cookies, the porch keepsakes, the sleigh and its garlands.
## godot --headless --path game -s ../tools/bake_christmas.gd [-- only=NAME]
const Craft = preload("res://events/christmas/craft.gd")
const ART := "res://events/christmas/art/"
const BOXES := {"cube": Vector3(.42, .36, .42), "flat": Vector3(.52, .17, .40), "tall": Vector3(.30, .50, .30), "round": Vector3(.44, .29, .44)}
const RIBBON := .046
const GINGER := Color("b8763d")
const ICING := Color("fff3df")
const FIR := Color("2f5f3a")
const FIR2 := Color("44793f")
const LAMP := Color("ffd27a")
var only := ""

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ART))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): only = a.trim_prefix("only=")
	presents()
	gifts()
	cookies()
	quit()

func keep(id: String, k):
	if only != "" and not id.begins_with(only): return
	var mesh: ArrayMesh = k.mesh() if k is RefCounted and k.has_method("mesh") else k
	var error := ResourceSaver.save(mesh, ART + id + ".res", ResourceSaver.FLAG_COMPRESS)
	var corners := 0
	for s in mesh.get_surface_count(): corners += mesh.surface_get_array_index_len(s)
	print("CHRISTMAS ", id, " ", corners / 3, " triangles ", mesh.get_aabb().size.snapped(Vector3.ONE * .01), "" if error == OK else " NOT SAVED")

# --- presents ---------------------------------------------------------------------------------------------------------
func presents():
	for shape: String in BOXES:
		var b: Vector3 = BOXES[shape]
		var cover := .075 if shape != "flat" else .06          # how far the lid comes down
		var tall := b.y - .012
		var body := Craft.new(); var lid := Craft.new(); var band := Craft.new(); var cross := Craft.new()
		if shape == "round":
			var r := b.x * .5
			body.lathe(Vector3.ZERO, [[0, 0], [r - .02, 0], [r - .006, .006], [r, .02], [r, tall - .004], [r - .004, tall]], Color.WHITE, 0, Basis.IDENTITY, 30)
			lid.lathe(Vector3.UP * (b.y - cover), [[r - .01, 0], [r + .010, 0], [r + .013, .006], [r + .013, cover - .014], [r + .004, cover - .002], [r - .014, cover + .002], [0, cover + .004]], Color.WHITE, 0, Basis.IDENTITY, 30)
			for turn in [0.0, PI * .5]:
				var across := Basis(Vector3.UP, turn)
				for side in [-1.0, 1.0]:
					band.box(across * Vector3(side * r, .003, 0), Vector3(.012, tall - .004, RIBBON), Color.WHITE, .005, 0, across)
					cross.box(across * Vector3(side * (r + .013), b.y - cover - .001, 0), Vector3(.012, cover + .002, RIBBON), Color.WHITE, .005, 0, across)
				cross.box(across * Vector3(0, b.y - .001, 0), Vector3(b.x + .034, .010, RIBBON), Color.WHITE, .0045, 0, across)
		else:
			body.box(Vector3.ZERO, Vector3(b.x, tall, b.z), Color.WHITE, .016)
			lid.box(Vector3.UP * (b.y - cover), Vector3(b.x + .020, cover + .004, b.z + .020), Color.WHITE, .014)
			band.box(Vector3.UP * .002, Vector3(b.x + .012, tall - .006, RIBBON), Color.WHITE, .005)
			band.box(Vector3.UP * .002, Vector3(RIBBON, tall - .006, b.z + .012), Color.WHITE, .005)
			cross.box(Vector3.UP * (b.y - cover - .001), Vector3(b.x + .034, cover + .012, RIBBON), Color.WHITE, .005)
			cross.box(Vector3.UP * (b.y - cover - .001), Vector3(RIBBON, cover + .012, b.z + .034), Color.WHITE, .005)
		keep(shape + "_body", body)
		keep(shape + "_lid", lid)
		keep(shape + "_band", band)
		keep(shape + "_cross", cross)
		# Inside: tissue paper standing up around the light
		var tissue := Craft.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(shape)
		for layer in 2:
			var low := []; var high := []; var n := []
			var count := 26
			for i in count + 1:
				var a := TAU * (i % count) / count + layer * .12
				var way := Vector3(cos(a), 0, sin(a))
				var reach := (b.x * .5 - .022) if shape == "round" else minf((b.x * .5 - .020) / maxf(absf(way.x), .001), (b.z * .5 - .020) / maxf(absf(way.z), .001))
				low.append(way * (reach - .012 * layer) + Vector3.UP * (tall - .03))
				rng.seed = hash([shape, layer, i % count])
				high.append(way * (reach - .012 * layer + rng.randf_range(-.030, .018)) + Vector3.UP * (tall + (rng.randf_range(.022, .048) if i % 2 == layer else rng.randf_range(-.004, .014))))
				n.append(-way)
			var back := n.map(func(v): return -v)
			tissue.net([low, high], [n, n], Color("fff7e6"))
			tissue.net([low, high], [back, back], Color("f4ead2"))
		keep(shape + "_tissue", tissue)
	bow()
	# One end to pull, a meter long toward +Z, laid in soft waves
	var tail := Craft.new()
	var points := []
	for i in 9: points.append(Vector3(sin(i * 1.3) * .010, sin(i * 1.05) * .012 * (1.0 - i / 8.0), i / 8.0))
	tail.trail(points, RIBBON, .005, Color.WHITE, 0, Vector3.RIGHT, 3, 8)
	keep("ribbon_end", tail)
	# And how it lies on the boards afterwards
	var loose := Craft.new()
	points = []
	for i in 22:
		var u := i / 21.0
		points.append(Vector3(-.30 + u * .62 + sin(u * 15.0) * .055, .026 + .022 * sin(u * 17.0), cos(u * 11.0) * .085))
	loose.trail(points, RIBBON * .9, .004, Color.WHITE, 0, Vector3.UP, 4, 6)
	keep("ribbon_loose", loose)
	# The light in the box
	var beam := Craft.new()
	beam.lathe(Vector3.ZERO, [[.15, 0], [.30, .62]], Color.WHITE, 0, Basis.IDENTITY, 24)
	var arrays := beam.mesh().surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in uv.size(): uv[i] = Vector2(uv[i].x, -uv[i].y / .62)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var light := ArrayMesh.new()
	light.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	keep("box_light", light)
	# A lantern to light the way to them
	var lamp := Craft.new()
	var iron := Color("34383a")
	lamp.box(Vector3.ZERO, Vector3(.19, .022, .19), iron, .006, Craft.METAL)
	lamp.box(Vector3.UP * .250, Vector3(.19, .016, .19), iron, .006, Craft.METAL)
	for x in [-.082, .082]:
		for z in [-.082, .082]: lamp.box(Vector3(x, .018, z), Vector3(.013, .236, .013), iron, .003, Craft.METAL)
	lamp.lathe(Vector3.UP * .264, [[.118, 0], [.118, .004], [.034, .062], [.030, .078], [0, .082]], iron, Craft.METAL, Basis(Vector3.UP, PI * .25), 4)
	lamp.trail([Vector3(-.035, .335, 0), Vector3(-.045, .385, 0), Vector3(0, .418, 0), Vector3(.045, .385, 0), Vector3(.035, .335, 0)], .009, .009, iron, Craft.METAL)
	lamp.lathe(Vector3.UP * .021, [[.036, 0], [.036, .104], [.030, .110], [0, .106]], Color("f6ead0"), 0, Basis.IDENTITY, 14)
	lamp.orb(Vector3.UP * .162, Vector3(.017, .036, .017), Color("ffc65e"), Craft.GLOW)
	for i in 3: lamp.orb(Vector3(-.05 + i * .045, .012, .098), Vector3(.020, .012, .012), [FIR, Color("c5352f"), FIR2][i])
	keep("lantern", lamp)

func bow():
	var b := Craft.new()
	var knot := Vector3(0, .018, 0)
	for pair in 2:
		var turn := Basis(Vector3.UP, .35 + pair * PI * .5)
		var k := 1.0 if pair == 0 else .84
		for side in [-1.0, 1.0]:
			var loop := []
			for p in [Vector3(.004, 0, 0), Vector3(.050, .052, 0), Vector3(.112, .074, 0), Vector3(.146, .044, 0), Vector3(.118, .010, 0), Vector3(.056, .004, 0), Vector3(.004, 0, 0)]:
				loop.append(knot + turn * (Vector3(p.x * side, p.y + (.012 if pair == 1 else 0.0), 0) * k))
			b.trail(loop, [.020, .040, .052, .054, .050, .036, .018], .006, Color.WHITE, 0, turn * Vector3.BACK, 4, 6)
	b.orb(knot + Vector3.UP * .004, Vector3(.030, .022, .030), Color.WHITE, 0, Basis.IDENTITY, 14, 8)
	for side in [-1.0, 1.0]:   # the two short ends, across the lid
		var way := Vector3(side * .55, 0, .83).normalized() if side > 0.0 else Vector3(-.80, 0, -.60)
		b.trail([knot, knot + way * .06 + Vector3.UP * .010, knot + way * .125 - Vector3.UP * .010, knot + way * .185 - Vector3.UP * .004], [.022, .036, .044, .046], .005, Color.WHITE, 0, way.cross(Vector3.UP), 4, 6)
	keep("bow", b)

# --- gifts ------------------------------------------------------------------------------------------------------------
func gifts():
	# The bobble hat, sewn in the same studio as the festival hats, so it fits every head.
	if only == "" or "bobble_hat".begins_with(only):
		var w = W.new()
		var red := Color("b5262f")
		var f := Kit.CODEX_HEAD_R / (.345 * .93)
		w.sew([[.086, .362, .350, 0], [.104, .398, .396, 0], [.150, .404, .402, 0], [.250, .398, .402, .006], [.350, .372, .378, .014],
			[.440, .318, .322, .022], [.505, .240, .242, .026], [.545, .148, .150, .026], [.562, .050, .046, .026], [.565, 0, 0, .026]], red, 30)
		# a deep folded cuff with ribs, and two rows of white knitting
		w.sew([[.070, .384, .388, 0], [.074, .412, .414, 0], [.098, .426, .428, 0], [.176, .424, .426, 0], [.194, .412, .414, 0], [.196, .396, .398, 0]], red.darkened(.22), 32)
		for i in 32:
			var a := TAU * i / 32.0
			w.ball(Vector3(cos(a) * .424, .132, sin(a) * .426), Vector3(.018, .062, .018), red.darkened(.04))
		# a cream band all around, with little red stitches in it, and a thin stripe above
		w.sew([[.232, .398, .402, .004], [.236, .409, .413, .004], [.262, .409, .413, .006], [.322, .396, .401, .011], [.326, .384, .389, .012]], CREAM, 32)
		w.sew([[.372, .362, .369, .016], [.375, .374, .380, .016], [.394, .364, .370, .018], [.397, .350, .355, .018]], CREAM, 32)
		for i in 24:
			var a := TAU * i / 24.0
			for lean in [-1.0, 1.0]:
				w.ball(Vector3(cos(a + lean * .035) * .407, .280, sin(a + lean * .035) * .411 + .007), Vector3(.0085, .024, .0085), red, Basis(Vector3(cos(a), 0, sin(a)), lean * .62))
		w.ball(Vector3(0, .622, .026), Vector3.ONE * .098, CREAM)
		for i in 30:   # the bobble is a little untidy, as it should be
			var h := 1.0 - 2.0 * (i + .5) / 30.0
			var a := i * 2.399
			var out := Vector3(cos(a) * sqrt(1.0 - h * h), h, sin(a) * sqrt(1.0 - h * h))
			w.puff(Vector3(0, .622, .026) + out * .086, Vector3.ONE * .037, "fff6e0" if i % 3 else "efdfc0")
		assemble(w, Transform3D(Basis.from_scale(Vector3.ONE * f), Kit.CODEX_HEAD))
		var arrays: Array = Kit.merge_arrays(parts)
		parts.clear()
		# pulled down over the back of the head: the hair that shows under a hat begins lower there than at the ears
		var sewn: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in sewn.size(): sewn[i].y -= .086 * smoothstep(-.10, .15, sewn[i].z) * (1.0 - smoothstep(1.74, 1.90, sewn[i].y))
		arrays[Mesh.ARRAY_VERTEX] = sewn
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		keep("bobble_hat", Kit.mesh_of(arrays))
	# Dale's bird feeder: a small house with a shingle roof and seed on the tray, on two ropes
	var k := Craft.new()
	var pine := Color("c08d56")
	var teal := Color("3f7f7c")
	k.box(Vector3(0, 0, 0), Vector3(.44, .022, .30), pine, .006)
	for z in [-.15, .15]: k.box(Vector3(0, 0, z), Vector3(.45, .046, .016), pine.darkened(.14), .005)
	for x in [-.22, .22]: k.box(Vector3(x, 0, 0), Vector3(.016, .046, .30), pine.darkened(.14), .005)
	for x in [-.155, .155]:
		k.box(Vector3(x, .02, 0), Vector3(.022, .150, .15), Color("f1e4c8"), .005)
		k.box(Vector3(x, .15, 0), Vector3(.022, .050, .09), Color("f1e4c8"), .005)
	for z in [-.052, .052]: k.box(Vector3(0, .055, z), Vector3(.30, .100, .006), Color("e9c987"), .002)   # seed behind glass
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 71 + 5
		k.orb(Vector3(rng.randf_range(-.19, .19), .026, rng.randf_range(.082, .135) * (1 if i % 2 else -1)), Vector3(.011, .007, .008), Color("dcae5e") if i % 3 else Color("4a3a2c"), 0, Basis.IDENTITY, 5, 3)
	for side in [-1.0, 1.0]:
		var pitch := Basis(Vector3.RIGHT, side * .66)
		for row in 4:
			var out: float = .022 + row * .046
			for i in 8:
				var tint := teal.lightened(.05 * ((i * 3 + row) % 3)).darkened(.03 * row)
				k.box(Vector3(-.21 + i * .06, .268 - out * .78 + .004 * (3 - row), side * out * .98), Vector3(.057, .012, .066), tint, .004, 0, pitch)
	k.box(Vector3(0, .262, 0), Vector3(.50, .020, .040), teal.darkened(.22), .008)
	for x in [-.18, .18]: k.trail([Vector3(x, .27, 0), Vector3(x * .72, .40, 0), Vector3(x * .22, .56, 0), Vector3(0, .62, 0)], .009, .009, Color("cdb68c"), 0, Vector3.BACK, 4, 6)
	k.trail([Vector3(0, .62, 0), Vector3(0, .90, 0)], .011, .011, Color("cdb68c"), 0, Vector3.BACK, 1, 6)
	k.orb(Vector3(0, .165, .078), Vector3(.026, .026, .006), Color("b5262f"))          # a little painted heart, more or less
	keep("bird_feeder", k)
	# Nico's paper star with many points
	k = Craft.new()
	var ways := []
	var gold := (1.0 + sqrt(5.0)) * .5
	for a in [-1.0, 1.0]:
		for b in [-1.0, 1.0]:
			ways.append_array([[Vector3(0, a, b * gold), 1.0], [Vector3(a, b * gold, 0), 1.0], [Vector3(b * gold, 0, a), 1.0]])
			ways.append_array([[Vector3(0, a / gold, b * gold), .70], [Vector3(a / gold, b * gold, 0), .70], [Vector3(b * gold, 0, a / gold), .70]])
			for c in [-1.0, 1.0]: ways.append([Vector3(a, b, c), .70])
	for i in ways.size():
		var way: Vector3 = ways[i][0].normalized()
		var turn := Basis(Quaternion(Vector3.UP, way)) if way.dot(Vector3.UP) > -.999 else Basis(Vector3.RIGHT, PI)
		var long: float = ways[i][1]
		for step in 3:   # the paper is brightest near the lamp inside
			var a := step / 3.0; var b := (step + 1) / 3.0
			k.lathe(way * .062, [[.052 * (1.0 - a), .205 * long * a], [.052 * (1.0 - b), .205 * long * b]], Color("ffd890").lerp(Color("e9785a"), [.0, .28, .70][step]), Craft.GLOW, turn, 5)
	k.trail([Vector3(0, .24, 0), Vector3(0, .46, 0)], .007, .007, Color("6b5a44"), 0, Vector3.BACK, 1, 6)
	keep("paper_star", k)

# --- cookies ----------------------------------------------------------------------------------------------------------
func round_star(points: int, r: float, dent: float, soft := .30) -> PackedVector2Array:
	var hard := []
	for i in points * 2: hard.append(Vector2.UP.rotated(-PI * i / points) * -1.0 * (r if i % 2 == 0 else r * dent))
	return soften(hard, soft)

func soften(hard: Array, soft := .30) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in hard.size():
		var here: Vector2 = hard[i]
		var a: Vector2 = here.lerp(hard[(i - 1 + hard.size()) % hard.size()], soft)
		var b: Vector2 = here.lerp(hard[(i + 1) % hard.size()], soft)
		for s in 5: out.append(a.bezier_interpolate(a.lerp(here, .62), b.lerp(here, .62), b, s / 4.0))
	return out

func icing(k, points: Array, tint := ICING, wide := .0065, closed := false):
	var line := points.map(func(p): return Vector3(p.x, p.y, .0135))
	if closed: line.append(line[0])
	k.trail(line, wide, wide, tint, 0, Vector3.RIGHT if absf((line[1] - line[0]).normalized().x) < .8 else Vector3.UP, 3, 6, closed)

func dot(k, p: Vector2, tint := ICING, r := .0065): k.orb(Vector3(p.x, p.y, .0145), Vector3(r, r, r * .7), tint, 0, Basis.IDENTITY, 8, 5)

func cookies():
	# a rabbit, sitting
	var k := Craft.new()
	for part in [[Vector2(-.012, -.040), Vector2(.066, .054), .1], [Vector2(.040, .024), Vector2(.036, .032), 0.], [Vector2(.026, .080), Vector2(.0135, .042), .22], [Vector2(.054, .082), Vector2(.0135, .042), -.12],
			[Vector2(-.080, -.030), Vector2(.018, .018), 0.], [Vector2(.036, -.082), Vector2(.030, .0135), 0.], [Vector2(-.040, -.084), Vector2(.036, .0135), 0.]]:
		k.orb(Vector3(part[0].x, part[0].y, 0), Vector3(part[1].x, part[1].y, .0165), GINGER, 0, Basis(Vector3.BACK, part[2]), 20, 10)
	dot(k, Vector2(.052, .032), Color("4a2c1c"), .0050)
	dot(k, Vector2(-.080, -.030), ICING, .0125)
	icing(k, [Vector2(-.050, -.012), Vector2(-.018, .006), Vector2(.016, .000)])
	icing(k, [Vector2(.006, -.012), Vector2(.026, -.016), Vector2(.050, -.008)], Color("c8413b"), .010)
	for i in 3: dot(k, Vector2(-.030 + i * .022, -.044 - .006 * (i % 2)), ICING, .0048)
	keep("cookie_rabbit", k)
	# a sugar star
	k = Craft.new()
	k.plate(round_star(5, .098, .52), .024, Color("e6bd7a"))
	var edge := []
	for p in round_star(5, .074, .54): edge.append(p)
	icing(k, edge, ICING, .0075, true)
	for i in 5: dot(k, Vector2.UP.rotated(-TAU * i / 5.0) * -.050, [Color("c8413b"), Color("4f8a4a")][i % 2], .0068)
	dot(k, Vector2.ZERO, Color("f2c04e"), .013)
	keep("cookie_star", k)
	# a tree
	k = Craft.new()
	k.plate(soften([Vector2(0, .115), Vector2(.040, .058), Vector2(.026, .058), Vector2(.060, .008), Vector2(.042, .008), Vector2(.080, -.052), Vector2(.018, -.052), Vector2(.018, -.086),
		Vector2(-.018, -.086), Vector2(-.018, -.052), Vector2(-.080, -.052), Vector2(-.042, .008), Vector2(-.060, .008), Vector2(-.026, .058), Vector2(-.040, .058)], .24), .024, Color("8f9d4c"))
	icing(k, [Vector2(-.026, .066), Vector2(0, .054), Vector2(.028, .066)])
	icing(k, [Vector2(-.044, .018), Vector2(-.010, .002), Vector2(.018, .004), Vector2(.044, .020)])
	icing(k, [Vector2(-.060, -.036), Vector2(-.020, -.050), Vector2(.022, -.048), Vector2(.060, -.032)])
	for p in [Vector2(-.014, .036), Vector2(.018, .034), Vector2(-.034, -.018), Vector2(.004, -.022), Vector2(.038, -.014)]: dot(k, p, Color("c8413b"), .0062)
	dot(k, Vector2(0, .094), Color("f2c04e"), .0095)
	keep("cookie_tree", k)
	# a bicycle, by somebody who has seen one once
	k = Craft.new()
	for x in [-.068, .070]:
		var ring := []
		for i in 13: ring.append(Vector3(x + cos(TAU * i / 12.0) * .046, -.030 + sin(TAU * i / 12.0) * (.048 if x < 0 else .044), 0))
		k.trail(ring, .018, .020, GINGER, 0, Vector3.BACK, 3, 8, true)
		dot(k, Vector2(x, -.030), ICING, .0085)
		for i in 3: icing(k, [Vector2(x, -.030) + Vector2.from_angle(i * 1.05) * .036, Vector2(x, -.030) - Vector2.from_angle(i * 1.05) * .036], ICING, .0040)
	for pair in [[Vector3(-.068, -.030, 0), Vector3(-.022, .034, 0)], [Vector3(-.022, .034, 0), Vector3(.046, .036, 0)], [Vector3(.002, -.034, 0), Vector3(.046, .036, 0)], [Vector3(-.030, .056, 0), Vector3(.002, -.034, 0)],
			[Vector3(-.068, -.030, 0), Vector3(.002, -.034, 0)], [Vector3(.070, -.030, 0), Vector3(.042, .066, 0)]]:
		k.trail([pair[0], pair[1]], .016, .018, GINGER.lightened(.04), 0, Vector3.BACK, 1, 8)
	k.orb(Vector3(-.034, .062, 0), Vector3(.026, .011, .016), Color("8a4b2a"))
	k.trail([Vector3(.026, .074, 0), Vector3(.044, .068, 0), Vector3(.064, .078, 0)], .014, .016, Color("8a4b2a"), 0, Vector3.BACK, 3, 8)
	keep("cookie_bicycle", k)
	# a catfish with a doctorate
	k = Craft.new()
	k.orb(Vector3(-.012, 0, 0), Vector3(.082, .040, .0165), GINGER, 0, Basis.IDENTITY, 22, 10)
	k.plate(soften([Vector2(.052, .0), Vector2(.112, .044), Vector2(.098, .0), Vector2(.112, -.044)], .26), .022, GINGER.darkened(.05))
	k.plate(soften([Vector2(-.020, .030), Vector2(.012, .066), Vector2(.030, .026)], .26), .020, GINGER.darkened(.05))
	for y in [-1.0, 1.0]: icing(k, [Vector2(-.086, -.006 + y * .006), Vector2(-.104, -.010 + y * .022), Vector2(-.112, -.004 + y * .040)], ICING, .0045)
	for i in 3: icing(k, [Vector2(-.018 + i * .026, .018), Vector2(-.010 + i * .026, .0), Vector2(-.018 + i * .026, -.018)], ICING, .0048)
	var lens := []
	for i in 9: lens.append(Vector2(-.056, .012) + Vector2.from_angle(TAU * i / 9.0) * .014)
	icing(k, lens, Color("4a2c1c"), .0042, true)
	dot(k, Vector2(-.056, .012), Color("4a2c1c"), .0046)
	keep("cookie_catfish", k)
	# a heart with one bite missing
	k = Craft.new()
	var heart := []
	for i in 40:
		var a := TAU * i / 40.0
		var p := Vector2(pow(sin(a), 3.0) * .088, (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) * .0056)
		for tooth in [Vector2(.084, .058), Vector2(.058, .082), Vector2(.092, .030)]:
			if p.distance_to(tooth) < .026: p = tooth + (Vector2(.010, .018) - tooth).normalized() * .026
		heart.append(p)
	var clean := PackedVector2Array()
	for p in heart:
		if clean.is_empty() or clean[-1].distance_to(p) > .004: clean.append(p)
	k.plate(clean, .024, Color("c98a4b"))
	icing(k, [Vector2(-.062, .036), Vector2(-.066, .006), Vector2(-.036, -.034), Vector2(0, -.066), Vector2(.034, -.036), Vector2(.050, -.006)], Color("c8413b"), .008)
	for p in [Vector2(-.034, .040), Vector2(-.036, .006), Vector2(-.006, -.026), Vector2(-.002, .016)]: dot(k, p)
	keep("cookie_bite", k)
	# her cottage, in gingerbread
	k = Craft.new()
	k.plate(soften([Vector2(-.072, -.080), Vector2(.072, -.080), Vector2(.072, .010), Vector2(.096, .010), Vector2(0, .096), Vector2(-.096, .010), Vector2(-.072, .010)], .10), .024, GINGER)
	icing(k, [Vector2(-.086, .016), Vector2(-.044, .054), Vector2(0, .086), Vector2(.044, .054), Vector2(.086, .016)], ICING, .012)
	icing(k, [Vector2(.012, -.076), Vector2(.012, -.026), Vector2(.026, -.012), Vector2(.042, -.026), Vector2(.042, -.076)])
	icing(k, [Vector2(-.046, -.012), Vector2(-.012, -.012), Vector2(-.012, -.042), Vector2(-.046, -.042)], Color("f2c04e"), .0065, true)
	icing(k, [Vector2(-.029, -.012), Vector2(-.029, -.042)], Color("f2c04e"), .0045)
	dot(k, Vector2(0, .032), Color("c8413b"), .0105)
	for i in 5: dot(k, Vector2(-.060 + i * .016, -.068), Color("4f8a4a"), .0062)
	dot(k, Vector2(.034, -.052), Color("c8413b"), .0042)
	keep("cookie_cottage", k)
