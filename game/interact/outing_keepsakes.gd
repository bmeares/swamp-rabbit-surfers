extends RefCounted
# What comes home from an outing: one small thing for each, about 0.3 m high, standing on the origin and facing +Z. Drawn with
# the furniture kit (home/decor_kit.gd); home/souvenirs.gd asks here for every id it does not know.
const JADE := Color("2f7a57")
const PAPER := Color("f3ead3")
const INK := Color("3b3128")
const WALNUT := Color("6a4530")
const OAK := Color("a77a4b")
const BRASS := Color("c9a14a")
const BRONZE := Color("9a6a3c")
const RED := Color("c1443a")
const NAVY := Color("2f4766")
const BACK := Basis(Vector3.RIGHT, PI * .5)       # a cylinder lying along Z
const OVER := Basis(Vector3.BACK, PI * .5)        # a cylinder lying along X
const COLORS := ["e4705f", "ee9550", "f2c14e", "b7cf5a", "6bb36b", "4fb0a5", "5b93d0", "9a78c4"]   # the eight keys at Unity Park

var k: RefCounted

static func draw(kit: RefCounted, id: String) -> bool:
	var me := new()
	me.k = kit
	match id.trim_prefix("souvenir_"):
		"mice_on_main": me._mouse()
		"a_little_music": me._xylophone()
		"along_the_reedy": me._heron()
		"a_day_on_the_green": me._pinwheel()
		"zoo_visit": me._giraffe()
		"main_st_walk": me._sneakers()
		"trolley_end_to_end": me._trolley()
		"drive_game": me._peanuts()
		"food_tour": me._recipe_tin()
		"coffee_circuit": me._daisy_cup()
		"architecture_tour": me._paper_house()
		"festival_passport": me._snow_globe()
		"community_garden": me._watering_can()
		"trishaw_ride": me._bicycle_bell()
		"rabbit_race": me._carrot()
		"unity_trial": me._rosette()
		_: return false
	return true

func _stand(r := .105, wood := WALNUT):
	k.cyl(Vector3(0, .014, 0), r, .028, wood, 24, 0, Basis(), r * .93)
	k.cyl(Vector3(0, .031, 0), r * .86, .006, wood.lightened(.10), 24)

func _daisy(at: Vector3, r: float, face := Basis(), petals := PAPER):
	for i in 8:
		var a := TAU * i / 8
		k.orb(at + face * Vector3(cos(a) * r * .62, sin(a) * r * .62, 0), r * .40, petals, Vector3(1.25, .72, .42), 0, face * Basis(Vector3.BACK, a), 8, 5)
	k.orb(at + face * Vector3(0, 0, r * .12), r * .34, Color("eeb53c"), Vector3(1, 1, .55), 0, face, 10, 6)

func _mouse():   # bronze, reading
	_stand(.098)
	var s := 3
	k.orb(Vector3(0, .105, -.012), .072, BRONZE, Vector3(.92, 1.02, .90), s, Basis(), 16, 10)
	k.orb(Vector3(0, .190, .012), .050, BRONZE.lightened(.05), Vector3(.95, .95, 1.12), s, Basis(), 16, 10)
	k.orb(Vector3(0, .178, .062), .020, BRONZE.lightened(.08), Vector3(.9, .8, 1.2), s, Basis(), 10, 6)
	k.orb(Vector3(0, .182, .084), .008, INK, Vector3.ONE, s, Basis(), 8, 5)
	for side: float in [-1.0, 1.0]:
		k.orb(Vector3(side * .046, .236, -.006), .034, BRONZE.lightened(.03), Vector3(1, 1, .34), s, Basis(Vector3.UP, side * -.35), 14, 7)
		k.orb(Vector3(side * .045, .235, .004), .023, BRONZE.darkened(.22), Vector3(1, 1, .30), s, Basis(Vector3.UP, side * -.35), 12, 6)
		k.orb(Vector3(side * .021, .200, .056), .0065, INK, Vector3.ONE, 0, Basis(), 8, 5)
		k.orb(Vector3(side * .044, .046, .044), .026, BRONZE.darkened(.05), Vector3(.9, .62, 1.55), s, Basis(Vector3.UP, side * .22), 10, 6)
		k.orb(Vector3(side * .050, .120, .048), .019, BRONZE, Vector3(.8, .8, 1.6), s, Basis(Vector3.UP, side * -.55) * Basis(Vector3.RIGHT, .25), 9, 6)
		var leaf := Basis(Vector3.UP, side * .30) * Basis(Vector3.RIGHT, -.70)
		k.box(Vector3(side * .033, .112, .092), Vector3(.066, .076, .006), BRONZE.darkened(.18), s, leaf)
		k.box(Vector3(side * .032, .116, .092), Vector3(.058, .068, .006), Color("cfa978"), s, leaf)
	for i in 9:   # the tail, once round the stand
		var a := 2.6 + i * .24
		k.orb(Vector3(cos(a) * .086, .040 + .002 * i, sin(a) * .086 - .010), .0085 - .0005 * i, BRONZE.darkened(.08), Vector3(1.6, 1, 1), s, Basis(Vector3.UP, -a + PI * .5), 7, 4)

func _xylophone():
	for side: float in [-1.0, 1.0]:
		k.box(Vector3(0, .062, side * .048), Vector3(.310, .022, .018), OAK, 0, Basis(Vector3.UP, side * .115))
		for x: float in [-.125, .125]: k.orb(Vector3(x, .026, side * (.048 - side * x * .115)), .024, WALNUT, Vector3(1, 1.05, 1), 0, Basis(), 10, 6)
	for i in COLORS.size():
		var x := -.1295 + i * .037
		var long := .176 - i * .0105
		k.box(Vector3(x, .083, 0), Vector3(.0305, .015, long - .024), Color(COLORS[i]))
		for side: float in [-1.0, 1.0]:
			k.cyl(Vector3(x, .083, side * (long * .5 - .012)), .01525, .015, Color(COLORS[i]), 14)
			k.orb(Vector3(x, .092, side * (.048 - side * x * .115)), .0045, PAPER, Vector3.ONE, 3, Basis(), 7, 4)
	var lie := Basis(Vector3.UP, .55) * Basis(Vector3.BACK, -.10)
	k.cyl(Vector3(-.01, .108, .026), .0048, .185, OAK.lightened(.15), 8, 0, lie * OVER)
	k.orb(Vector3(-.01, .108, .026) + lie * Vector3(-.098, 0, 0), .0165, PAPER, Vector3.ONE, 0, Basis(), 12, 8)

func _heron():   # whittled from one stick of driftwood, a little blue left on the wing; it looks along the shelf
	var wood := Color("b9a184")
	var blue := Color("7d94a6")
	var f := Basis(Vector3.UP, 1.12)
	k.orb(Vector3(0, .012, 0), .105, Color("8f816d"), Vector3(1.05, .20, .72), 0, Basis(), 18, 8)
	for side: float in [-1.0, 1.0]: k.cyl(f * Vector3(side * .016, .080, .004 * side), .0048, .130, wood.darkened(.25), 7)
	k.orb(f * Vector3(0, .170, -.014), .048, blue, Vector3(.74, .74, 1.62), 0, f * Basis(Vector3.RIGHT, -.36), 16, 10)
	k.orb(f * Vector3(0, .146, -.082), .024, blue.darkened(.18), Vector3(.7, .5, 1.9), 0, f * Basis(Vector3.RIGHT, -.62), 11, 6)
	k.orb(f * Vector3(0, .176, .034), .030, wood, Vector3(.78, 1.0, 1.0), 0, f, 12, 8)
	var way := [Vector3(0, .186, .048), Vector3(0, .216, .070), Vector3(0, .244, .064), Vector3(0, .268, .044), Vector3(0, .292, .046), Vector3(0, .308, .060)]
	for i in way.size() - 1:
		var a: Vector3 = way[i]
		var b: Vector3 = way[i + 1]
		k.cyl(f * (a + b) * .5, .0140 - .0012 * i, a.distance_to(b) + .012, wood, 10, 0, f * Basis(Quaternion(Vector3.UP, (b - a).normalized())))
	k.orb(f * Vector3(0, .314, .070), .0185, wood.lightened(.10), Vector3(.8, .85, 1.4), 0, f, 12, 7)
	k.cyl(f * Vector3(0, .308, .128), .0068, .092, Color("d9a441"), 8, 0, f * BACK, .0010)
	k.orb(f * Vector3(0, .326, .044), .007, NAVY, Vector3(.7, .7, 4.2), 0, f * Basis(Vector3.RIGHT, .30), 8, 5)
	for side: float in [-1.0, 1.0]: k.orb(f * Vector3(side * .0135, .318, .080), .0038, INK, Vector3.ONE, 0, f, 7, 4)

func _pinwheel():
	_stand(.075, OAK)
	k.cyl(Vector3(0, .115, 0), .0060, .185, PAPER, 9)
	var hub := Vector3(0, .212, .016)
	var tints := [Color("e4705f"), Color("f2c14e"), Color("4fb0a5"), Color("5b93d0")]
	for i in 4:
		var turn := Basis(Vector3.BACK, i * PI * .5 + .18)
		var a := hub
		var b := hub + turn * Vector3(.108, .000, .004)
		var c := hub + turn * Vector3(.088, .088, .012)
		var tip := hub + turn * Vector3(.012, .010, .026)
		k._tri(0, a, b, c, tints[i])
		k._tri(0, a, c, b, tints[i].darkened(.20))
		k._tri(0, b, c, tip, tints[i].lightened(.22))
		k._tri(0, b, tip, c, tints[i].darkened(.12))
	k.orb(hub + Vector3(0, 0, .028), .011, BRASS, Vector3.ONE, 3, Basis(), 10, 6)

func _giraffe():   # plush, sitting
	var fur := Color("f0cf7f")
	var spot := Color("c98444")
	k.orb(Vector3(0, .066, -.012), .066, fur, Vector3(1.0, .98, .98), 0, Basis(), 16, 10)
	k.orb(Vector3(0, .062, .030), .044, fur.lightened(.28), Vector3(1.0, 1.05, .72), 0, Basis(), 14, 8)
	k.cyl(Vector3(0, .150, .004), .036, .105, fur, 14, 0, Basis(Vector3.RIGHT, .07), .027)
	k.orb(Vector3(0, .222, .020), .041, fur, Vector3(1.0, .92, 1.05), 0, Basis(), 16, 10)
	k.orb(Vector3(0, .208, .056), .028, fur.lightened(.34), Vector3(1.15, .78, .95), 0, Basis(), 14, 8)
	for side: float in [-1.0, 1.0]:
		k.orb(Vector3(side * .009, .213, .083), .0032, spot.darkened(.35), Vector3.ONE, 0, Basis(), 6, 4)
		k.orb(Vector3(side * .024, .236, .052), .0068, INK, Vector3.ONE, 0, Basis(), 9, 6)
		k.orb(Vector3(side * .0255, .2385, .0575), .0020, Color.WHITE, Vector3.ONE, 0, Basis(), 6, 4)
		k.orb(Vector3(side * .050, .238, .010), .020, fur, Vector3(1.25, .55, .40), 0, Basis(Vector3.BACK, side * .32), 10, 6)
		k.cyl(Vector3(side * .016, .270, .010), .0055, .036, fur.darkened(.05), 8)
		k.orb(Vector3(side * .016, .291, .010), .0098, spot, Vector3.ONE, 0, Basis(), 9, 6)
		k.orb(Vector3(side * .056, .028, .058), .025, fur, Vector3(1, .92, 1.75), 0, Basis(Vector3.UP, side * .30), 12, 8)
		k.orb(Vector3(side * .069, .029, .098), .022, spot, Vector3(1, 1.02, .52), 0, Basis(Vector3.UP, side * .30), 11, 7)
		k.orb(Vector3(side * .052, .096, .030), .019, fur, Vector3(.85, 1.7, .9), 0, Basis(Vector3.BACK, side * .55) * Basis(Vector3.RIGHT, -.5), 10, 7)
	for q in [[Vector3(.058, .088, .006), .3], [Vector3(-.060, .070, -.010), .3], [Vector3(.036, .036, -.062), .8], [Vector3(-.030, .100, -.062), .8], [Vector3(.034, .154, .012), .2],
			[Vector3(-.033, .130, .016), .2], [Vector3(.018, .176, -.022), .9], [Vector3(-.016, .150, -.030), .9]]:
		var out: Vector3 = (q[0] - Vector3(0, q[0].y, -.006)).normalized()
		k.orb(q[0], .0145, spot, Vector3(1.05, 1.0, .34), 0, Basis.looking_at(-out), 10, 6)
	for i in 6: k.orb(Vector3(0, .128 + i * .022, -.034 + i * .002), .010, spot.darkened(.15), Vector3(.6, 1.2, .8), 0, Basis(), 7, 5)

func _sneakers():   # a tiny pair on a hook
	k.box(Vector3(0, .012, -.02), Vector3(.17, .024, .11), OAK)
	k.cyl(Vector3(0, .150, -.050), .0055, .270, BRASS, 9, 3)
	k.cyl(Vector3(0, .284, -.018), .0050, .066, BRASS, 9, 3, BACK)
	k.orb(Vector3(0, .284, .016), .0085, BRASS, Vector3.ONE, 3, Basis(), 9, 6)
	for side: float in [-1.0, 1.0]:
		var toe := Vector3(side * .044, .122 - (.026 if side > 0 else 0.0), .006)
		var hang := Basis(Vector3.BACK, side * .16) * Basis(Vector3.RIGHT, .62)
		k.cyl((toe + hang * Vector3(0, .046, -.016) + Vector3(0, .284, 0)) * .5, .0022, (toe + hang * Vector3(0, .046, -.016)).distance_to(Vector3(0, .284, 0)), PAPER, 6, 0, Basis(Quaternion(Vector3.UP, (Vector3(0, .284, 0) - toe - hang * Vector3(0, .046, -.016)).normalized())))
		k.orb(toe + hang * Vector3(0, -.010, .012), .031, Color("f6f1e3"), Vector3(.98, .42, 1.95), 0, hang, 14, 7)
		k.orb(toe + hang * Vector3(0, .012, .026), .028, JADE, Vector3(.98, .80, 1.35), 0, hang, 14, 8)
		k.orb(toe + hang * Vector3(0, .024, -.022), .029, JADE, Vector3(.92, 1.10, .95), 0, hang, 14, 8)
		k.orb(toe + hang * Vector3(0, .048, -.022), .020, Color("bfe0cf"), Vector3(.95, .40, .95), 0, hang, 12, 6)
		for i in 3: k.box(toe + hang * Vector3(0, .034 - i * .006, .004 + i * .013), Vector3(.034, .004, .005), PAPER, 0, hang * Basis(Vector3.RIGHT, .40))
		k.orb(toe + hang * Vector3(side * .027, .016, .004), .008, Color("f0b83e"), Vector3(.35, 1, 1.4), 0, hang, 8, 5)

func _trolley():   # tin, red over blue
	var cream := Color("f0e2c0")
	k.box(Vector3(0, .050, 0), Vector3(.290, .050, .092), NAVY)
	k.box(Vector3(0, .079, 0), Vector3(.294, .009, .096), BRASS, 3)
	for x in 7: k.box(Vector3(-.126 + x * .042, .117, 0), Vector3(.008, .068, .088), RED)
	k.box(Vector3(0, .117, 0), Vector3(.262, .064, .070), Color("d9e6e2"))
	k.box(Vector3(0, .156, 0), Vector3(.300, .014, .104), RED)
	k.box(Vector3(0, .166, 0), Vector3(.292, .007, .098), cream)
	k.box(Vector3(0, .180, 0), Vector3(.236, .024, .062), RED.lightened(.06))
	k.box(Vector3(0, .194, 0), Vector3(.248, .006, .072), RED.darkened(.18))
	for side: float in [-1.0, 1.0]:
		for x: float in [-.092, .092]:
			k.cyl(Vector3(x, .026, side * .043), .026, .013, INK, 18, 0, BACK)
			k.cyl(Vector3(x, .026, side * .050), .011, .003, BRASS, 12, 3, BACK)
		k.box(Vector3(0, .052, side * .0468), Vector3(.150, .017, .002), cream)
		for i in 5: k.box(Vector3(-.052 + i * .026, .052, side * .0482), Vector3(.014, .0075, .001), RED)
		k.orb(Vector3(side * .146, .062, 0), .010, Color("ffe9b0"), Vector3(.5, 1, 1), 1, Basis(), 9, 6)
	k.cyl(Vector3(.086, .206, 0), .011, .015, BRASS, 12, 3, Basis(), .006)
	k.orb(Vector3(.086, .215, 0), .0045, BRASS, Vector3.ONE, 3, Basis(), 8, 5)

func _peanuts():   # a striped bag from the ballpark, and a ball that stayed with it
	for i in 10:
		var x := -.063 + i * .014
		var c := RED if i % 2 == 0 else PAPER
		k.box(Vector3(x, .082, .035), Vector3(.0142, .164, .003), c)
		k.box(Vector3(x, .082, -.035), Vector3(.0142, .164, .003), c)
	for side: float in [-1.0, 1.0]:
		for i in 5: k.box(Vector3(side * .070, .082, -.028 + i * .014), Vector3(.003, .164, .0142), RED if i % 2 == 0 else PAPER)
	k.box(Vector3(0, .150, 0), Vector3(.136, .012, .066), Color("6a4b2c"))
	for i in 12:
		var at := Vector3(-.048 + (i % 4) * .032 + .006 * (i % 3), .164 + .010 * float(i % 2) + (.012 if i in [5, 6] else 0.0), -.022 + int(i / 4) * .022)
		var lie := Basis(Vector3.UP, i * 1.9) * Basis(Vector3.BACK, .4 - .3 * (i % 3))
		for e: float in [-1.0, 1.0]: k.orb(at + lie * Vector3(e * .0095, 0, 0), .0108, Color("cf9f5f").lightened(.05 * (i % 3)), Vector3(1.10, .95, .95), 0, lie, 8, 6)
	k.orb(Vector3(0, .086, .0368), .034, PAPER, Vector3(1.0, 1.0, .06), 0, Basis(), 20, 6)
	for e: float in [-1.0, 1.0]: k.orb(Vector3(e * .0115, .086, .0392), .0135, Color("c98f4c"), Vector3(1.05, .92, .20), 0, Basis(Vector3.BACK, .5), 10, 6)
	var ball := Vector3(.106, .036, .040)
	k.orb(ball, .036, Color("f6f1e3"), Vector3.ONE, 0, Basis(), 18, 12)
	for side: float in [-1.0, 1.0]:
		for i in 11:
			var a := -1.1 + i * .22
			var out := Vector3(side * (.42 + .30 * a * a), sin(a), cos(a) * .92).normalized()
			k.box(ball + out * .0362, Vector3(.0058, .0018, .0016), RED, 0, Basis.looking_at(-out) * Basis(Vector3.BACK, side * a + .5))

func _recipe_tin():
	var tin := Color("e8907a")
	k.box(Vector3(0, .052, 0), Vector3(.190, .104, .120), tin)
	k.box(Vector3(0, .104, 0), Vector3(.194, .006, .124), PAPER)
	k.box(Vector3(0, .122, -.056), Vector3(.194, .080, .012), tin.darkened(.06), 0, Basis(Vector3.RIGHT, -.32))
	for i in 3:
		var tilt := Basis(Vector3.RIGHT, -.10 - .06 * i) * Basis(Vector3.BACK, [-.05, .04, -.02][i])
		k.box(Vector3(-.010 + i * .009, .118 + i * .012, .022 - i * .024), Vector3(.150, .098, .0025), PAPER.lightened(.2), 0, tilt)
		k.box(Vector3(-.010 + i * .009, .151 + i * .012, .0245 - i * .024), Vector3(.146, .012, .0015), [JADE, RED, Color("e0a63a")][i], 0, tilt)
	for i in 4: k.box(Vector3(-.012 + .004 * (i % 2), .140 - i * .009, .0262), Vector3(.120 - .022 * (i % 3), .0022, .001), INK.lightened(.25), 0, Basis(Vector3.RIGHT, -.10))
	k.box(Vector3(0, .052, .0612), Vector3(.112, .044, .003), PAPER)
	_daisy(Vector3(0, .052, .0642), .017)
	for side: float in [-1.0, 1.0]: k.orb(Vector3(side * .040, .052, .0636), .0065, RED, Vector3(1, 1, .4), 0, Basis(), 8, 5)

func _daisy_cup():
	k.orb(Vector3(0, .012, 0), .112, JADE, Vector3(1, .13, 1), 0, Basis(), 28, 8)
	k.orb(Vector3(0, .018, 0), .070, JADE.lightened(.08), Vector3(1, .10, 1), 0, Basis(), 22, 6)
	k.cyl(Vector3(0, .027, 0), .034, .016, PAPER, 22, 0, Basis(), .042)
	k.cyl(Vector3(0, .074, 0), .046, .080, PAPER, 28, 0, Basis(), .066)
	k.cyl(Vector3(0, .105, 0), .0655, .005, JADE, 28)
	k.cyl(Vector3(0, .1145, 0), .0600, .002, Color("8a5a35"), 26)
	for i in 5: k.orb(Vector3(-.016 + i * .008, .1160, .012 - absf(i - 2) * .006), .014, Color("f1dfc4"), Vector3(1, .10, 1.25), 0, Basis(), 9, 5)
	for i in 19:   # the ear of the cup
		var a := -1.25 + i * .139
		k.orb(Vector3(.058 + cos(a) * .030, .074 + sin(a) * .030, 0), .0078, PAPER, Vector3.ONE, 0, Basis(), 9, 6)
	_daisy(Vector3(-.010, .070, .0585), .024, Basis(Vector3.RIGHT, .20))

func _paper_house():   # cut, folded and glued
	var wall := Color("f1e6d2")
	var roof := Color("6d7a88")
	k.box(Vector3(0, .008, 0), Vector3(.240, .016, .170), Color("8db36a"))
	k.box(Vector3(-.020, .076, -.012), Vector3(.150, .120, .100), wall)
	k.box(Vector3(-.020, .146, -.012), Vector3(.166, .022, .116), roof.lightened(.10))
	k.box(Vector3(-.020, .168, -.012), Vector3(.132, .026, .082), roof)
	k.box(Vector3(.058, .104, .030), Vector3(.054, .176, .054), wall.lightened(.05))
	k.box(Vector3(.058, .194, .030), Vector3(.064, .010, .064), roof.lightened(.14))
	k.cone(Vector3(.058, .198, .030), .038, .066, roof, 4)
	k.cyl(Vector3(.058, .270, .030), .0022, .026, BRASS, 6, 3)
	for i in 3:
		for row in 2:
			var at := Vector3(-.070 + i * .040, .050 + row * .054, .0388)
			k.box(at, Vector3(.020, .032, .002), Color("7fa7b8"))
			k.box(at + Vector3(0, .019, .001), Vector3(.026, .005, .004), Color("c58a6a"))
	for row in 3: k.box(Vector3(.058, .054 + row * .050, .0578), Vector3(.020, .030, .002), Color("7fa7b8"))
	k.box(Vector3(-.030, .034, .040), Vector3(.022, .040, .003), JADE)
	k.box(Vector3(-.030, .058, .054), Vector3(.052, .005, .032), PAPER)
	for side: float in [-1.0, 1.0]: k.cyl(Vector3(-.030 + side * .022, .036, .066), .0028, .042, PAPER, 6)
	for at in [Vector3(-.098, .034, .058), Vector3(.102, .032, -.030)]: k.orb(at, .022, Color("5f8f43"), Vector3(1, 1.1, 1), 0, Basis(), 10, 7)

func _snow_globe():   # Main Street, one tent, one tree, plenty of snow
	k.cyl(Vector3(0, .028, 0), .092, .056, Color("7a3f35"), 28, 0, Basis(), .078)
	k.cyl(Vector3(0, .058, 0), .082, .006, BRASS, 28, 3)
	k.box(Vector3(0, .028, .0855), Vector3(.074, .020, .006), BRASS, 3, Basis(Vector3.RIGHT, -.24))
	k.orb(Vector3(0, .070, 0), .076, Color("f4f7fa"), Vector3(1, .26, 1), 0, Basis(), 22, 8)
	for i in 6:
		var x := -.046 + i * .012
		k.box(Vector3(x, .116, .010), Vector3(.0122, .004, .046), RED if i % 2 == 0 else PAPER, 0, Basis(Vector3.RIGHT, .22))
	k.box(Vector3(-.016, .094, .010), Vector3(.064, .026, .026), Color("9cc7b4"))
	for x: float in [-.046, .014]: k.cyl(Vector3(x, .097, .030), .0020, .040, WALNUT, 6)
	k.cyl(Vector3(.040, .092, -.010), .0045, .026, WALNUT, 7)
	for i in 3: k.cone(Vector3(.040, .112 + i * .018, -.010), .024 - i * .006, .028, JADE.darkened(.05), 10)
	k.cyl(Vector3(-.050, .108, -.026), .0022, .064, INK, 6)
	k.orb(Vector3(-.050, .142, -.026), .0070, Color("ffe2a0"), Vector3.ONE, 1, Basis(), 8, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 26:
		var way := Vector3(rng.randf_range(-1, 1), rng.randf_range(-.5, 1), rng.randf_range(-1, 1)).normalized()
		k.orb(Vector3(0, .128, 0) + way * rng.randf_range(.030, .074), .0026, Color.WHITE, Vector3.ONE, 0, Basis(), 5, 3)
	k.orb(Vector3(0, .130, 0), .086, Color(.86, .95, 1.0, .20), Vector3.ONE, 2, Basis(), 28, 16)

func _watering_can():
	k.cyl(Vector3(-.014, .076, 0), .066, .120, JADE, 26, 0, Basis(), .058)
	k.cyl(Vector3(-.014, .018, 0), .070, .010, JADE.darkened(.18), 26)
	k.cyl(Vector3(-.014, .137, 0), .060, .008, JADE.lightened(.10), 26)
	k.cyl(Vector3(-.014, .1405, 0), .050, .002, JADE.darkened(.45), 22)
	var root := Vector3(.040, .052, 0)
	var tip := Vector3(.126, .158, 0)
	k.cyl((root + tip) * .5, .017, root.distance_to(tip), JADE, 14, 0, Basis(Quaternion(Vector3.UP, (tip - root).normalized())), .010)
	var lie := Basis(Quaternion(Vector3.UP, (tip - root).normalized()))
	k.cyl(tip + lie * Vector3(0, .010, 0), .014, .024, Color("eebc55"), 16, 0, lie, .029)
	k.cyl(tip + lie * Vector3(0, .0235, 0), .027, .003, Color("c98f2e"), 16, 0, lie)
	for i in 25:   # the handle on top
		var a := PI * i / 24
		k.orb(Vector3(-.014 + cos(a) * .046, .140 + sin(a) * .064, 0), .0088, Color("ee9f35"), Vector3.ONE, 0, Basis(), 9, 6)
	for i in 19:   # and the one behind
		var a := PI * .5 + PI * i / 18
		k.orb(Vector3(-.072 + cos(a) * .040, .084 + sin(a) * .036, 0), .0075, JADE, Vector3.ONE, 0, Basis(), 9, 6)
	_daisy(Vector3(-.014, .078, .0665), .030, Basis(Vector3.RIGHT, -.06))
	for side: float in [-1.0, 1.0]: k.orb(Vector3(-.014 + side * .024, .044, .0655), .012, Color("7fb35a"), Vector3(1.4, .62, .30), 0, Basis(Vector3.BACK, side * .5), 9, 5)

func _bicycle_bell():   # from somebody's first bicycle, polished
	_stand(.082)
	k.cyl(Vector3(0, .064, 0), .010, .064, Color("b9bdbe"), 12, 3)
	k.cyl(Vector3(0, .098, 0), .066, .010, Color("b9bdbe"), 28, 3)
	k.orb(Vector3(0, .102, 0), .078, BRASS.lightened(.12), Vector3(1, 1, .74), 3, BACK, 30, 10, PI * .5)
	k.cyl(Vector3(0, .102, 0), .079, .005, BRASS.darkened(.10), 30, 3)
	k.orb(Vector3(0, .161, 0), .010, Color("b9bdbe"), Vector3(1, .7, 1), 3, Basis(), 12, 6)
	k.box(Vector3(.078, .096, .018), Vector3(.050, .008, .016), Color("b9bdbe"), 3, Basis(Vector3.UP, -.25))
	k.orb(Vector3(.106, .098, .025), .013, RED, Vector3(1.1, .7, 1), 0, Basis(), 12, 7)
	for i in 9:   # a little garland round the rim
		var a := TAU * i / 9
		k.orb(Vector3(cos(a) * .0760, .116, sin(a) * .0760), .0050, BRASS.darkened(.18), Vector3(1.6, .8, 1), 3, Basis(Vector3.UP, -a), 7, 4)

func _carrot():   # the rabbit wants it back
	_stand(.086)
	var gold := Color("eeb040")
	var lean := Basis(Vector3.BACK, .16)
	var foot := Vector3(.018, .034, 0)
	for i in 18:
		var u := i / 17.0
		k.orb(foot + lean * Vector3(0, .008 + u * .140, 0), lerpf(.005, .037, pow(u, .60)) * (1.0 - .22 * smoothstep(.86, 1.0, u)), gold, Vector3(1, .60 + .35 * u, 1), 3, lean, 18, 8)
	for i in 5: k.box(foot + lean * Vector3(.012 * cos(i * 2.1), .040 + i * .024, .024 + .0018 * i), Vector3(.020, .0022, .006), gold.darkened(.28), 3, lean * Basis(Vector3.UP, .5 * sin(i * 2.1)))
	for i in 5:
		var a := TAU * i / 5
		var way := (lean * Vector3(cos(a) * .42, 1, sin(a) * .42)).normalized()
		var root := foot + lean * Vector3(0, .165, 0)
		k.cyl(root + way * .040, .0052, .084, JADE, 7, 0, Basis(Quaternion(Vector3.UP, way)), .0022)
		for j in 3: k.orb(root + way * (.040 + j * .022), .0115 - .0016 * j, JADE.lightened(.10 + .05 * (j % 2)), Vector3(1.2, .75, 1.2), 0, Basis(Vector3.UP, a), 8, 5)

func _rosette():   # for the round at Unity Park
	_stand(.074, OAK)
	k.cyl(Vector3(0, .100, -.012), .0050, .150, OAK, 8)
	var middle := Vector3(0, .188, .004)
	for side: float in [-1.0, 1.0]:
		k.box(middle + Vector3(side * .024, -.082, -.004), Vector3(.034, .112, .003), NAVY if side < 0 else Color("5b93d0"), 0, Basis(Vector3.BACK, side * .20))
	for i in 20:
		var a := TAU * i / 20
		k.orb(middle + Vector3(cos(a), sin(a), 0) * .056, .0185, Color("5b93d0") if i % 2 else Color("7eb0e0"), Vector3(1.0, .62, .50), 0, Basis(Vector3.BACK, a), 9, 6)
	k.cyl(middle + Vector3(0, 0, .006), .046, .008, Color("fbf6ea"), 26, 0, BACK)
	k.cyl(middle + Vector3(0, 0, .011), .040, .004, Color("eeb040"), 26, 3, BACK)
	_daisy(middle + Vector3(0, 0, .016), .026)
