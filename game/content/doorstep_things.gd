extends RefCounted
# What there is to see at a door that answers: the door itself a hand's breadth open, an arm in a sweater, the things it holds out
# (a cookie, flowers, a tomato, a letter), the newspaper in the grass, a doormat, and the sign that floats over whatever she is
# looking for. All of it is made once while the game loads (doorstep.gd) and only shown and moved later.
const GEAR = preload("res://player/gear_visuals.gd")
const BASKET = preload("res://explore/flower_basket.gd")
const TOMATO = preload("res://content/first_door.gd")
const AJAR = preload("res://content/door_ajar.gdshader")
const OPEN := 0.66           # rad: a hand's breadth
const SWEATERS := ["7a8f5b", "b4573f", "3f6a86", "c79a3b", "6b4f7d", "8c8a82"]
const SKINS := ["8a5a3c", "d9a27c", "f0c5a1", "6a4430", "c98d63"]
const MAT_EDGES := ["7f3a2c", "2f5a4a", "2f4a63", "6b5a2c"]

static func door() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 2.5)
	quad.center_offset = Vector3(0, 1.2, .15)
	m.mesh = quad
	m.material_override = ShaderMaterial.new()
	m.material_override.shader = AJAR
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

static func lamp() -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, .80, .52)
	l.omni_range = 4.5
	l.light_energy = 0.0
	return l

# Reaches along +Z, palm up; "Palm" is where the thing lies.
static func arm(sweater: Color, skin: Color) -> Node3D:
	var a := Node3D.new()
	GEAR.cyl(a, .050, .062, .46, Vector3(0, 0, .19), sweater, Vector3(90, 0, 0))
	GEAR.cyl(a, .058, .058, .055, Vector3(0, 0, .41), sweater.darkened(.18), Vector3(90, 0, 0))
	GEAR.ball(a, .050, Vector3(0, -.004, .49), skin, Vector3(1.0, .50, 1.25))
	for i in 4: GEAR.cyl(a, .0105, .013, .075, Vector3(-.033 + i * .022, .006, .565 - absf(i - 1.4) * .007), skin, Vector3(74, 0, 0), 0.0, 6)
	GEAR.cyl(a, .012, .015, .06, Vector3(-.056, .012, .505), skin, Vector3(70, 0, 42), 0.0, 6)
	var palm := Node3D.new()
	palm.name = "Palm"
	palm.position = Vector3(0, .045, .52)
	a.add_child(palm)
	return a

static func dress(a: Node3D, sweater: Color, skin: Color):
	for i in a.get_child_count():
		var part := a.get_child(i) as MeshInstance3D
		if part: part.material_override = GEAR.mat(sweater if i == 0 else sweater.darkened(.18) if i == 1 else skin)

static func thing(what: String) -> Node3D:
	if what == "tomato": return _bigger(TOMATO.tomato_model(), 1.35)
	if what in ["cookie", "cookie_star"]: return _cookie(what == "cookie_star")
	if what == "letter": return _letter()
	if what == "paper": return _paper()
	return _bigger(BASKET.bunch(what), 1.2)

static func _bigger(model: Node3D, by: float) -> Node3D:
	var n := Node3D.new()
	model.scale = Vector3.ONE * by
	n.add_child(model)
	return n

static func _cookie(star: bool) -> Node3D:
	var c := Node3D.new()
	GEAR.box(c, Vector3(.20, .006, .20), Vector3(0, -.012, 0), Color("f7f1e4"), Vector3(3, 24, -2))       # a napkin under it
	if star:
		for i in 5:
			var a := TAU * i / 5.0
			GEAR.box(c, Vector3(.052, .020, .085), Vector3(sin(a) * .036, .004, cos(a) * .036), Color("d9a55c"), Vector3(0, rad_to_deg(a), 0))
			GEAR.ball(c, .0085, Vector3(sin(a) * .058, .016, cos(a) * .058), Color("c8313a") if i % 2 else Color("3f8a4c"))
		GEAR.cyl(c, .045, .045, .008, Vector3(0, .016, 0), Color("fbf7ee"))
		return c
	GEAR.cyl(c, .070, .076, .022, Vector3(0, .004, 0), Color("c98a45"), Vector3.ZERO, 0.0, 16)
	for i in 7:
		var a := i * 2.4
		var r := .016 + .0068 * i
		GEAR.ball(c, .0105, Vector3(cos(a) * r, .015, sin(a) * r), Color("4a2b19"), Vector3(1, .6, 1))
	return c

static func _letter() -> Node3D:
	var l := Node3D.new()
	GEAR.box(l, Vector3(.24, .010, .16), Vector3.ZERO, Color("f7efdc"))
	for s in [-1, 1]: GEAR.box(l, Vector3(.135, .002, .006), Vector3(s * .058, .0062, -.030), Color("cdbd9b"), Vector3(0, s * 32, 0))
	GEAR.box(l, Vector3(.036, .003, .044), Vector3(.088, -.006, -.046), Color("c14a3c"))
	GEAR.ball(l, .015, Vector3(0, .006, .006), Color("a8322c"), Vector3(1, .35, 1))
	return l

static func _paper() -> Node3D:
	var n := Node3D.new()
	GEAR.cyl(n, .058, .058, .40, Vector3(0, .058, 0), Color("efe9da"), Vector3(0, 0, 90))
	for x in [-.13, .12]: GEAR.cyl(n, .0592, .0592, .05, Vector3(x, .058, 0), Color("b9b4a8"), Vector3(0, 0, 90))
	GEAR.cyl(n, .0605, .0605, .022, Vector3(0, .058, 0), Color("3f6fa0"), Vector3(0, 0, 90))
	for x in [-.2005, .2005]: GEAR.cyl(n, .030, .030, .002, Vector3(x, .058, 0), Color("a29c8e"), Vector3(0, 0, 90))
	return n

# Floats over the paper in the grass, or before the door a letter is for: the same thing once more, large and bobbing, and bright
# enough for the evening.
static func sign_of(what: String) -> Node3D:
	var n := Node3D.new()
	var it := thing(what)
	if what == "letter": GEAR.box(it, Vector3(.29, .006, .21), Vector3(0, -.004, 0), Color("a8452f"))      # a rim, for white gables behind it
	it.scale = Vector3.ONE * (4.0 if what == "letter" else 2.0)
	it.rotation = Vector3(deg_to_rad(68), 0, 0) if what == "letter" else Vector3(0, 0, deg_to_rad(28))
	n.add_child(it)
	for part: MeshInstance3D in it.find_children("*", "MeshInstance3D", true, false): part.material_override = GEAR.mat(part.material_override.albedo_color, .55)
	return n

static func mat(edge: Color) -> Node3D:
	var m := Node3D.new()
	GEAR.box(m, Vector3(.86, .022, .50), Vector3(0, .010, 0), edge)
	GEAR.box(m, Vector3(.76, .024, .40), Vector3(0, .0105, 0), Color("a5834f"))
	for x in [-.17, -.085, 0.0, .085, .17]: GEAR.box(m, Vector3(.045, .003, .10), Vector3(x, .0235, 0), Color("5a4326"))      # it says something
	return m

# Beside the street doors downtown: a brass plate with a row of buttons, a speaker and a tiny green light.
static func intercom() -> Node3D:
	var p := Node3D.new()
	GEAR.box(p, Vector3(.20, .34, .030), Vector3(0, 0, .015), Color("b98f4a"))
	GEAR.box(p, Vector3(.17, .31, .034), Vector3(0, 0, .016), Color("d8b36b"))
	for i in 5: GEAR.box(p, Vector3(.10, .006, .004), Vector3(0, .120 - i * .014, .034), Color("5b4524"))
	for i in 4:
		GEAR.cyl(p, .011, .011, .012, Vector3(-.050, .022 - i * .040, .036), Color("f4ecd8"), Vector3(90, 0, 0), 0.0, 10)
		GEAR.box(p, Vector3(.070, .018, .004), Vector3(.022, .022 - i * .040, .034), Color("fbf6e8"))
	GEAR.ball(p, .006, Vector3(.065, .135, .034), Color("7ee08a"), Vector3.ONE, 1.6)
	return p

static func seen_until(n: Node, far: float):
	for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = far
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
