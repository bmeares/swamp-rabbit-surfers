extends RefCounted
# What she brings home from the missions, small enough for a wall or the mantel: one object for each souvenir named in
# data/content/quests.json. Drawn with the furniture kit (home/decor_kit.gd). Wall pieces are 1.0 x 0.6 m around their
# middle, the others stand on the origin and are about 0.3 m high. Everything faces +Z.
const JADE := Color("2f7a57")
const RIVER := Color("5b93b0")
const GRASS := Color("8db36a")
const PAPER := Color("f3ead3")
const INK := Color("3b3128")
const BRICK := Color("b4553c")
const GOLD := Color("e3b23f")
const ORANGE := Color("e27f35")
const OAK := Color("a77a4b")
const WALNUT := Color("6a4530")
const BRASS := Color("c9a14a")

var k: RefCounted                        # the kit that is drawing
var on := Transform3D.IDENTITY           # the sheet the flat shapes lie on

static func draw(kit: RefCounted, id: String):
	var me := new()
	me.k = kit
	match id.trim_prefix("souvenir_"):
		"community_ride": me._pennant()
		"unity_map": me._unity_map()
		"west_end_print": me._print()
		"cleanville_kit": me._pocket_map()
		"reedy_relay_map": me._relay_map()
		"srt_unity_banner": me._banner()
		"river_notebook": me._notebook()
		"monarch_bookmark": me._monarch()
		"three_note_bell": me._chimes()
		"neighbor_spoke_card": me._wheel()
		"reedy_photo_album": me._album()
		"springer_grabber": me._postcard()
		"fluor_welcome_ball": me._baseball()
		"sunday_table": me._framed(Vector2(.88, .60), WALNUT)      # the photo itself: sunday/keepsake.gd
		_:
			if not preload("res://interact/outing_keepsakes.gd").draw(kit, id): kit._recipe("keepsake_shelf", .5, .5, .32)

# The two inks of the print she pulled herself at the West End table (content/handwork), or {} before she has made one.
static func hers() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var main = tree.root.get_node_or_null("Main") if tree else null
	var wm = main.get("world_missions") if main else null
	return wm.hands.print_of("west_end", true) if wm and wm.get("hands") else {}

# A present in brown paper: for what waits in her bag until she gives it to somebody.
static func parcel() -> Node3D:
	var kit = load("res://home/decor_kit.gd").new()
	kit.box(Vector3(0, .055, 0), Vector3(.20, .11, .15), Color("bd9664"))
	kit.box(Vector3(0, .055, 0), Vector3(.026, .113, .153), JADE)
	kit.box(Vector3(0, .055, .012), Vector3(.203, .113, .026), JADE)
	for side: float in [-1.0, 1.0]: kit.orb(Vector3(side * .032, .125, .012), .032, JADE.lightened(.1), Vector3(1.15, .55, .7), 0, Basis(Vector3.BACK, side * .45), 12, 7)
	kit.orb(Vector3(0, .120, .012), .013, JADE.darkened(.1), Vector3.ONE, 0, Basis(), 8, 6)
	return kit.finish()

# --- flat shapes on the sheet ---------------------------------------------------------------------------------------------
func _at(p: Vector2, z: float) -> Vector3:
	return on * Vector3(p.x, p.y, z)

func _poly(points: Array, col: Color, z := .0):   # counterclockwise, convex
	for i in range(1, points.size() - 1): k._tri(0, _at(points[0], z), _at(points[i], z), _at(points[i + 1], z), col)

func _rect(middle: Vector2, size: Vector2, col: Color, z := .0, turn := 0.0):
	var h := size * .5
	_poly([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)].map(func(q): return middle + q.rotated(turn)), col, z)

func _disc(middle: Vector2, r: Vector2, col: Color, z := .0, turn := 0.0, sides := 18):
	var ring := []
	for i in sides: ring.append(middle + (Vector2(cos(TAU * i / sides), sin(TAU * i / sides)) * r).rotated(turn))
	_poly(ring, col, z)

func _line(points: Array, wide: float, col: Color, z := .0):
	for i in points.size() - 1:
		var way: Vector2 = points[i + 1] - points[i]
		_rect((points[i] + points[i + 1]) * .5, Vector2(way.length() + wide * .55, wide), col, z, way.angle())

func _dots(points: Array, wide: float, col: Color, z := .0):
	for i in points.size() - 1:
		var way: Vector2 = points[i + 1] - points[i]
		var n := maxi(1, roundi(way.length() / (wide * 2.6)))
		for j in n: _rect(points[i] + way * (j + .5) / n, Vector2(wide * 1.5, wide), col, z, way.angle())

func _star(middle: Vector2, r: float, col: Color, z := .0):
	for i in 5:
		var a := PI * .5 + TAU * i / 5
		_poly([middle, middle + Vector2.from_angle(a - TAU / 10) * r * .42, middle + Vector2.from_angle(a) * r, middle + Vector2.from_angle(a + TAU / 10) * r * .42], col, z)

func _slab(size: Vector3, col: Color, middle := Vector3.ZERO, s := 0):
	k.box(on * middle, size, col, s, on.basis)

# Mid-hop, to the right.
func _rabbit(middle: Vector2, size: float, col: Color, z := .0):
	for part in [[Vector2(0, 0), Vector2(.30, .165), .22], [Vector2(.33, .17), Vector2(.13, .105), .15], [Vector2(-.24, -.05), Vector2(.17, .15), 0.0],
			[Vector2(.26, .37), Vector2(.045, .17), .42], [Vector2(.18, .35), Vector2(.045, .17), .66], [Vector2(-.40, -.22), Vector2(.19, .05), .62],
			[Vector2(.34, -.10), Vector2(.17, .043), -.38], [Vector2(-.33, .10), Vector2(.075, .075), 0.0]]:
		_disc(middle + part[0] * size, part[1] * size, col, z, part[2])

func _wave(from: Vector2, to: Vector2, lift: float, waves := 1.5) -> Array:
	var out := []
	for i in 13:
		var u := i / 12.0
		out.append(from.lerp(to, u) + Vector2(0, sin(u * TAU * waves) * lift))
	return out

func _easel(tilt := .24, up := .035):   # two small legs behind a card, and the sheet turned to lean on them
	for side: float in [-1.0, 1.0]: k.box(Vector3(side * .07, .10, -.055), Vector3(.014, .21, .014), WALNUT, 0, Basis(Vector3.RIGHT, -tilt - .12))
	k.box(Vector3(0, .018, .012), Vector3(.22, .022, .05), WALNUT)
	k.box(Vector3(0, .035, .035), Vector3(.22, .016, .008), WALNUT)
	on = Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, up, .022))

# --- on the wall -------------------------------------------------------------------------------------------------------------
func _pennant():   # four trails, one color each, running to the same point
	var tip := Vector2(.46, -.02)
	var bands := [JADE, Color("3f78b5"), ORANGE, GOLD]
	for i in 4:
		var top := .22 - i * .11
		_poly([Vector2(-.40, top - .11), tip, Vector2(-.40, top)], bands[i], .012)
	_rect(Vector2(-.42, 0), Vector2(.05, .46), PAPER, .014)
	for y: float in [.21, -.21]:
		_disc(Vector2(-.42, y), Vector2(.010, .010), WALNUT, .017)
		_line([Vector2(-.44, y), Vector2(-.485, y - .055)], .012, PAPER, .013)
	_disc(Vector2(-.255, .0), Vector2(.098, .098), PAPER, .015, 0.0, 26)
	_rabbit(Vector2(-.262, -.012), .155, INK, .018)
	_poly([Vector2(-.44, -.23), tip + Vector2(.015, 0), Vector2(-.44, .23)], WALNUT.darkened(.1), .006)

func _framed(size: Vector2, wood: Color, sheet := PAPER):
	k._frame(size.x, size.y, wood, .034, .038)
	_rect(Vector2.ZERO, size - Vector2.ONE * .07, sheet, .008)

func _unity_map():
	_framed(Vector2(.94, .58), OAK)
	_disc(Vector2(-.20, .10), Vector2(.17, .10), GRASS, .010, .2)
	_disc(Vector2(.20, -.13), Vector2(.18, .085), GRASS.lightened(.12), .010, -.15)
	_line(_wave(Vector2(-.42, -.10), Vector2(.42, .04), .055), .034, RIVER, .012)
	_dots([Vector2(-.36, .16), Vector2(-.18, .13), Vector2(-.05, -.02), Vector2(.10, .11), Vector2(.18, -.12), Vector2(.36, -.15)], .013, BRICK, .014)
	for spot in [[Vector2(-.18, .13), GOLD], [Vector2(.10, .11), JADE], [Vector2(.36, -.15), ORANGE]]:
		_disc(spot[0], Vector2(.026, .026), INK, .015)
		_disc(spot[0], Vector2(.018, .018), spot[1], .017)
	for turn in 4: _poly([Vector2(.335, .165), Vector2(.335, .165) + Vector2(.014, -.014).rotated(turn * PI * .5), Vector2(.335, .165) + Vector2(.075, 0).rotated(turn * PI * .5), Vector2(.335, .165) + Vector2(.014, .014).rotated(turn * PI * .5)], BRICK if turn == 1 else INK, .014)

func _print():   # brickwork and windows in two colors
	_framed(Vector2(.80, .58), INK)
	if not hers().is_empty(): return      # her own print hangs in the frame (decor_kit.gd)
	_rect(Vector2(0, .02), Vector2(.60, .40), BRICK, .010)
	var teal := Color("2c6468")
	for row in 7:
		for i in 6:
			_rect(Vector2(-.255 + i * .102 + (.025 if row % 2 else -.02), -.155 + row * .058), Vector2(.088, .044), BRICK.lightened(.14) if (row + i) % 3 else BRICK.darkened(.1), .011)
	for i in 3:
		var x := -.19 + i * .19
		_disc(Vector2(x, .075), Vector2(.062, .062), PAPER, .013)
		_rect(Vector2(x, -.02), Vector2(.124, .19), PAPER, .013)
		_disc(Vector2(x, .075), Vector2(.048, .048), teal, .015)
		_rect(Vector2(x, -.018), Vector2(.096, .172), teal, .015)
		_rect(Vector2(x, .005), Vector2(.008, .22), PAPER, .017)
		_rect(Vector2(x, .03), Vector2(.096, .008), PAPER, .017)
	_line(_wave(Vector2(.14, -.215), Vector2(.27, -.21), .008, 2.5), .006, INK, .012)

func _pocket_map():   # folded so often that the creases show
	for i in 4:
		on = Transform3D(Basis(Vector3.UP, .10 if i % 2 else -.10), Vector3(-.315 + i * .21, 0, .022))
		_slab(Vector3(.212, .50, .003), PAPER if i % 2 else PAPER.darkened(.06))
	on = Transform3D(Basis(), Vector3(0, 0, .036))
	_disc(Vector2(-.22, .10), Vector2(.13, .085), GRASS)
	_disc(Vector2(.24, .08), Vector2(.12, .10), GRASS.lightened(.1))
	_disc(Vector2(.02, -.15), Vector2(.16, .065), GRASS.darkened(.05))
	_line(_wave(Vector2(-.40, -.06), Vector2(.40, -.02), .045), .030, RIVER, .002)
	for pin in [[Vector2(-.22, .12), BRICK], [Vector2(.24, .10), GOLD], [Vector2(.03, -.14), Color("3f78b5")]]:
		_poly([pin[0] + Vector2(0, -.055), pin[0] + Vector2(.030, .005), pin[0] + Vector2(-.030, .005)], pin[1], .005)
		_disc(pin[0] + Vector2(0, .018), Vector2(.034, .034), pin[1], .006)
		_disc(pin[0] + Vector2(0, .018), Vector2(.013, .013), PAPER, .008)
	for x: float in [-.38, .38]: k.orb(Vector3(x, .215, .045), .014, BRASS, Vector3(1, 1, .7), 3, Basis(), 10, 6)

func _relay_map():
	_framed(Vector2(.94, .58), WALNUT, Color("dfe6cd"))
	_line(_wave(Vector2(-.42, .02), Vector2(.42, -.12), .06, 1.2), .040, RIVER, .010)
	_line([Vector2(-.34, -.16), Vector2(-.22, .05), Vector2(-.04, .15), Vector2(.12, .03), Vector2(.28, .13)], .022, JADE, .012)
	for spot: Vector2 in [Vector2(-.34, -.16), Vector2(-.04, .15), Vector2(.12, .03)]:
		_disc(spot, Vector2(.024, .024), PAPER, .014)
		_disc(spot, Vector2(.014, .014), BRICK, .016)
	_star(Vector2(.28, .14), .075, INK, .014)
	_star(Vector2(.28, .14), .060, GOLD, .016)
	_rect(Vector2(.24, -.185), Vector2(.25, .085), PAPER, .014, .06)
	_line(_wave(Vector2(.15, -.18), Vector2(.32, -.172), .010, 3.0), .008, INK, .016)

func _banner():
	_rect(Vector2(0, -.02), Vector2(.96, .30), JADE, .012)
	for y: float in [.115, -.155]: _rect(Vector2(0, y), Vector2(.96, .012), GOLD, .014)
	for i in 9:   # the cut edge, where the rest of the banner went on
		_poly([Vector2(.475, -.17 + i * .0333), Vector2(.497 if i % 2 else .487, -.153 + i * .0333), Vector2(.475, -.137 + i * .0333)], JADE.darkened(.12), .012)
	_disc(Vector2(-.345, -.02), Vector2(.104, .104), PAPER, .015, 0.0, 26)
	_rabbit(Vector2(-.350, -.030), .170, JADE.darkened(.35), .018)
	k.label("DOWNTOWN", Vector3(.115, .035, .018), 34, PAPER, true)
	k.label("TO UNITY", Vector3(.115, -.075, .018), 34, GOLD.lightened(.2), true)
	for x: float in [-.45, .45]: k.orb(Vector3(x, .115, .018), .013, BRASS, Vector3(1, 1, .7), 3, Basis(), 10, 6)

# --- on a shelf -----------------------------------------------------------------------------------------------------------------
func _notebook():   # a field notebook that has been near a river, and its pencil
	_easel()
	_slab(Vector3(.200, .265, .022), PAPER, Vector3(.004, .137, .006))
	_slab(Vector3(.208, .275, .006), Color("5d8560"), Vector3(0, .138, .020))
	on = on * Transform3D(Basis(), Vector3(0, .138, .0235))
	_rect(Vector2(0, .062), Vector2(.13, .062), PAPER)
	_line([Vector2(-.045, .068), Vector2(.045, .068)], .006, INK, .001)
	_line([Vector2(-.045, .052), Vector2(.022, .052)], .006, INK, .001)
	for i in 3: _line(_wave(Vector2(-.072, -.030 - i * .026), Vector2(.072, -.030 - i * .026), .007, 2.0), .009, RIVER.lightened(.12 * i), .001)
	_rect(Vector2(.086, 0), Vector2(.011, .276), INK, .002)
	k.cyl(Vector3(.01, .010, .115), .008, .19, GOLD, 6, 0, Basis(Vector3.BACK, PI * .5) * Basis(Vector3.RIGHT, .16))
	k.cyl(Vector3(-.092, .010, .13), .008, .024, Color("e9cfa4"), 6, 0, Basis(Vector3.BACK, PI * .5) * Basis(Vector3.RIGHT, .16), .001)

func _monarch():   # a paper butterfly above its strip of card
	k.box(Vector3(0, .015, 0), Vector3(.17, .03, .10), WALNUT)
	on = Transform3D(Basis(Vector3.RIGHT, -.10), Vector3(0, .028, .004))
	_slab(Vector3(.105, .20, .005), PAPER, Vector3(0, .10, 0))
	on = on * Transform3D(Basis(), Vector3(0, .185, .012))
	for i in 3: _line([Vector2(-.034, -.098 - i * .020), Vector2(.034 - .014 * (i % 2), -.098 - i * .020)], .005, INK, -.0085)
	for side: float in [-1.0, 1.0]:
		var sheet := on
		on = on * Transform3D(Basis(Vector3.UP, -side * .42), Vector3.ZERO)
		for wing in [[Vector2(.064, .034), Vector2(.066, .046), .55], [Vector2(.050, -.034), Vector2(.046, .038), -.45]]:
			var middle := Vector2(side * wing[0].x, wing[0].y)
			_disc(middle, wing[1], INK, .0, side * wing[2])
			_disc(middle - Vector2(side * .004, 0), wing[1] * Vector2(.80, .74), ORANGE, .002, side * wing[2])
			_line([Vector2(side * .012, wing[0].y * .3), middle + Vector2(side * wing[1].x * .55, wing[1].y * .35)], .006, INK, .004)
			_line([Vector2(side * .012, wing[0].y * .3), middle + Vector2(side * wing[1].x * .6, -wing[1].y * .30)], .005, INK, .004)
		for i in 3: _disc(Vector2(side * (.108 + .006 * (i % 2)), .066 - i * .018), Vector2(.005, .005), PAPER, .003)
		# The back of the paper, for whoever walks around it.
		for wing in [[Vector2(.064, .034), Vector2(.066, .046), .55], [Vector2(.050, -.034), Vector2(.046, .038), -.45]]:
			var ring := []
			for i in 18: ring.append(Vector2(side * wing[0].x, wing[0].y) + (Vector2(cos(-TAU * i / 18), sin(-TAU * i / 18)) * wing[1]).rotated(side * wing[2]))
			_poly(ring, INK, -.001)
		on = sheet
	k.orb(on * Vector3(0, .0, .006), .012, INK, Vector3(.7, 4.2, .8), 0, on.basis, 10, 8)

func _chimes():   # three notes on a card, and a small bell to try them on
	_easel()
	_slab(Vector3(.25, .19, .006), PAPER, Vector3(0, .102, .008))
	on = on * Transform3D(Basis(), Vector3(0, .102, .0125))
	for i in 5: _line([Vector2(-.108, -.036 + i * .018), Vector2(.108, -.036 + i * .018)], .0032, Color(INK, 1).lightened(.25))
	for i in 3:
		var at := Vector2(-.062 + i * .062, -.027 + [0.0, .018, .036][i])
		_disc(at, Vector2(.0145, .0105), [BRICK, JADE, Color("3f78b5")][i], .002, .35)
		_line([at + Vector2(.012, .002), at + Vector2(.012, .062)], .005, [BRICK, JADE, Color("3f78b5")][i], .002)
	k.cyl(Vector3(.10, .040, .105), .048, .062, BRASS, 16, 3, Basis(), .026)
	k.cyl(Vector3(.10, .010, .105), .054, .010, BRASS.lightened(.1), 16, 3)
	k.orb(Vector3(.10, .070, .105), .026, BRASS, Vector3(1, .6, 1), 3, Basis(), 12, 7)
	k.cyl(Vector3(.10, .100, .105), .009, .045, WALNUT, 9)

func _wheel():   # a card in the spokes: every kid on the street knows that sound
	k.box(Vector3(0, .012, 0), Vector3(.17, .024, .09), WALNUT)
	var hub := Vector3(0, .172, 0)
	for i in 26:
		var a := TAU * i / 26
		k.cyl(hub + Vector3(cos(a), sin(a), 0) * .138, .0105, .036, Color("33322f"), 7, 0, Basis(Vector3.BACK, a))
		k.cyl(hub + Vector3(cos(a), sin(a), 0) * .124, .005, .032, Color("cfd3d4"), 6, 3, Basis(Vector3.BACK, a))
	for i in 12:
		var a := TAU * i / 12 + .1
		k.box(hub + Vector3(cos(a), sin(a), 0) * .063, Vector3(.118, .0028, .0028), Color("cfd3d4"), 3, Basis(Vector3.BACK, a))
	k.cyl(hub, .013, .05, Color("b9bdbe"), 10, 3, Basis(Vector3.RIGHT, PI * .5))
	on = Transform3D(Basis(Vector3.UP, .12) * Basis(Vector3.BACK, -.30), hub + Vector3(.052, .050, .010))
	_slab(Vector3(.092, .122, .003), PAPER)
	_rect(Vector2.ZERO, Vector2(.080, .110), JADE, .0025)
	_disc(Vector2(0, .008), Vector2(.031, .031), PAPER, .0035)
	_rabbit(Vector2(-.002, .004), .050, INK, .0045)
	for i in 3: _disc(Vector2(-.018 + i * .018, -.039), Vector2(.0055, .0055), GOLD, .0035)

func _album():   # open in the middle: a bird, a rabbit, the park
	_easel(.30)
	for side: float in [-1.0, 1.0]:
		var sheet := on
		on = on * Transform3D(Basis(Vector3.UP, -side * .16), Vector3(side * .098, .108, .012))
		_slab(Vector3(.202, .210, .012), Color("7a3f35"), Vector3(0, 0, -.007))
		_slab(Vector3(.192, .198, .008), PAPER)
		if side < 0:
			_photo(Vector2(0, .046), Vector2(.150, .086), Color("a9cbdc"))
			_disc(Vector2(-.008, .043), Vector2(.030, .019), Color("b5562f"), .008, .2)
			_disc(Vector2(.020, .057), Vector2(.013, .013), Color("7b5a42"), .009)
			_poly([Vector2(.031, .054), Vector2(.043, .057), Vector2(.031, .061)], GOLD, .009)
			_line([Vector2(-.06, .020), Vector2(.06, .024)], .006, WALNUT, .008)
			_photo(Vector2(0, -.048), Vector2(.150, .080), GRASS)
			_rabbit(Vector2(-.004, -.050), .070, Color("8a6547"), .009)
		else:
			_photo(Vector2(0, .015), Vector2(.150, .130), Color("bcd9e6"))
			_rect(Vector2(0, -.026), Vector2(.146, .046), GRASS, .008)
			_disc(Vector2(-.040, -.004), Vector2(.030, .022), Color("5f8c4c"), .009)
			_disc(Vector2(.012, -.002), Vector2(.026, .018), Color("6f9c55"), .009)
			_rect(Vector2(.046, .024), Vector2(.008, .078), Color("8a8f93"), .010)
			_rect(Vector2(.046, .060), Vector2(.022, .010), Color("8a8f93"), .010)
			_line([Vector2(-.05, -.080), Vector2(.03, -.080)], .005, INK, .006)
		on = sheet

func _photo(middle: Vector2, size: Vector2, sky: Color):
	_rect(middle, size, Color("fbf8ef"), .006)
	_rect(middle, size - Vector2.ONE * .010, sky, .007)

func _postcard():   # the trail under the street, light at the other end
	_easel()
	_slab(Vector3(.29, .20, .005), Color("fbf8ef"), Vector3(0, .108, .008))
	on = on * Transform3D(Basis(), Vector3(0, .108, .012))
	_rect(Vector2(0, 0), Vector2(.27, .18), Color("a9cbdc"))
	_rect(Vector2(0, -.005), Vector2(.27, .11), Color("a39a8c"), .001)
	_rect(Vector2(0, .058), Vector2(.27, .020), Color("8b8275"), .002)
	_rect(Vector2(0, -.066), Vector2(.27, .048), GRASS, .002)
	_disc(Vector2(0, -.010), Vector2(.070, .054), Color("3d3a38"), .003)
	_rect(Vector2(0, -.050), Vector2(.140, .080), Color("3d3a38"), .003)
	_disc(Vector2(.004, -.016), Vector2(.034, .028), Color("f4ecc4"), .004)
	_rect(Vector2(.004, -.032), Vector2(.068, .030), Color("f4ecc4"), .004)
	_poly([Vector2(-.110, -.090), Vector2(.070, -.090), Vector2(.026, -.044), Vector2(-.018, -.044)], Color("cbb99a"), .005)
	_dots([Vector2(-.018, -.088), Vector2(.004, -.046)], .005, PAPER, .006)

func _baseball():
	k.cyl(Vector3(0, .016, 0), .080, .032, WALNUT, 18, 0, Basis(), .070)
	k.cyl(Vector3(0, .040, 0), .044, .018, BRASS, 16, 3, Basis(), .040)
	var ball := Vector3(0, .148, 0)
	k.orb(ball, .102, Color("f6f1e3"), Vector3.ONE, 0, Basis(), 22, 14)
	for side: float in [-1.0, 1.0]:   # the two curves of red stitches
		for i in 17:
			var a := -1.25 + i * .156
			var out := Vector3(side * (.40 + .32 * a * a), sin(a) * 1.02, cos(a) * .92).normalized()
			var along := Vector3(side * .64 * a, cos(a) * 1.02, -sin(a) * .92)
			along = (along - out * along.dot(out)).normalized()
			var frame := Basis(along.cross(out), along, out)
			for tilt: float in [-.62, .62]: k.box(ball + out * .1022 + frame * Vector3(tilt * .012, 0, 0), Vector3(.013, .0036, .003), Color("c23b32"), 0, frame * Basis(Vector3.BACK, tilt))
	k.box(Vector3(0, .017, .0775), Vector3(.070, .016, .006), BRASS, 3)
