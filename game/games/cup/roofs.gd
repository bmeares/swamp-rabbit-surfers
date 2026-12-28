extends RefCounted
## Miniatures of Greenville. The road runs through each building and a spring sends
## the other lane over it. Local +z faces approaching karts.
const CLAY := preload("res://games/cup/clay.gd")
const KIT := preload("res://games/kit.gd")
const TOWN := preload("res://games/cup/town.gd")
const IVORY := Color("ffedc8")
const WOOD := Color("75452d")
const GOLD := Color("ffb73f")
const PINE := Color("205443")

static func build(l, r: Dictionary):
	var c := CLAY.new()
	var d: float = r.depth * .5
	match r.roof:
		"depot": _depot(c, d)
		"hotel": _hotel(c, d)
		"pavilion": _pavilion(c, d)
	var house: MeshInstance3D = l.clay(c, r.frame.origin, l.track.main.yaw(r.mid))
	house.name = "Roof_" + r.roof
	match r.roof:
		"depot":
			_sign(house, "SWAMP RABBIT", Vector3(0, 5.57, d + .24), .0084, IVORY)
			_wheels(l, house, Vector3(10.8, 8.4, d - .4), GOLD)
			_animal(l, house, "swamp_rabbit", Vector3(-9, 8.4, 0), PI + 1.0, 8.5, "sit")
			_animal(l, house, "swamp_rabbit", Vector3(9, 8.4, 0), PI - .8, 7.5, "nibble")
		"hotel":
			_sign(house, "POINSETT", Vector3(0, 10.5, .24), .014, Color("ff6c47"))
			_sign(house, "H O T E L", Vector3(0, 9.23, .24), .009, Color("ffbe6b"))
			_mice(house)
		"pavilion":
			_wheels(l, house, Vector3(11.1, 5.6, d + .1), Color("f97784"))
			_animal(l, house, "butterfly_monarch", Vector3(-8.5, 7.6, -1.6), PI + .5, 17, "flutter")
			_animal(l, house, "butterfly_swallowtail", Vector3(8.5, 7.2, -1.8), PI - .6, 16, "flutter")

## Familiar trail wildlife on either side of the jump. Keep the original animation resources untouched.
static func _animal(l, house: Node3D, kind: String, p: Vector3, yaw: float, size: float, clip: String):
	var n := KIT.model(house, "wildlife/" + kind + ".glb", p, yaw, size)
	if not n: return
	for m in n.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = 130
	if l.race.calm: return
	for a: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
		if not a.has_animation(clip): continue
		a.play(clip, -1, .7)
		a.animation_finished.connect(func(anim): a.play(anim, -1, .7))
	if clip == "flutter":
		var phase := [p.x]
		l.live.append(func(dt: float):
			phase[0] += dt * 1.7
			n.position = p + Vector3(.5 * sin(phase[0]), .55 * cos(phase[0] * 1.4), 1.8 * cos(phase[0])))

static func _sign(on: Node3D, text: String, p: Vector3, scale: float, color: Color):
	var sign := Label3D.new()
	sign.font = KIT.display(800)
	sign.text = text
	sign.font_size = 120; sign.pixel_size = scale
	sign.outline_size = 0; sign.modulate = color
	sign.position = p; sign.double_sided = false
	sign.visibility_range_end = 140
	on.add_child(sign)

## Flower pinwheels in the breeze, well outside both racing lines.
static func _wheels(l, on: Node3D, p: Vector3, col: Color):
	var c := CLAY.new()
	for i in 6:
		var b := Basis(Vector3.BACK, i * PI / 3)
		var tint := col if i % 2 else IVORY
		var a := Vector3(0, 0, -.18)
		var tip := b * Vector3(.36, 1.18, -.24)
		var fold := b * Vector3(-.49, .8, .04)
		c.tri(a, tip, fold, tint)
		c.tri(a, fold, Vector3.ZERO, tint.darkened(.25))
	c.ball(Vector3.ZERO, Vector3.ONE * .23, GOLD.darkened(.18), GOLD, 8, 5)
	var mesh := c.mesh()
	for side in [-1, 1]:
		var o := KIT.put(on, mesh, Vector3(p.x * side, p.y, p.z), CLAY.paint())
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not l.race.calm: l.live.append(func(dt: float): o.rotate_z(dt * side * 1.35))

## Cross gable with standing seams, eaves and ridge cap. Ridge along x.
static func _roof(c: CLAY, width: float, d: float, y: float, rise: float, color: Color):
	for side in [-1, 1]:
		var a := Vector3(-width, y, side * d)
		var b := Vector3(width, y, side * d)
		var apex := Vector3(0, rise, -side * d)
		if side < 0: var tmp := a; a = b; b = tmp
		c.quad(a, b, b + apex, a + apex, color.darkened(.09), color.lightened(.1))
		c.quad(b, a, a + apex, b + apex, WOOD.darkened(.2))
		c.box(Vector3(0, y - .18, side * d), Vector3(2 * width + .12, .2, .24), color.darkened(.3), color, .04)
		for i in range(-int(width), int(width) + 1):
			var p := Vector3(i, y, side * d)
			c.stick(p, p + apex, .048, color.lightened(.15), 5)
		for x in [-width, width]:
			var p := Vector3(x, y, side * d)
			c.stick(p, p + apex, .13, IVORY, 6)
	c.box(Vector3(0, y + rise - .05, 0), Vector3(width * 2 + .16, .17, .32), color, color.lightened(.22))

## Windows from the same kit as Main Street. Turn the whole facade for the return view.
static func _windows(c: CLAY, d: float, half: int, spacing: float, y: float, trim: Color, night: bool):
	for side in [-1, 1]:
		c.at(Vector3(0, 0, side * d), PI if side > 0 else 0.0)
		for i in range(-half, half + 1):
			if not night and abs(i) < 3: continue
			var glass := TOWN.GLOW2 if night and i % 3 else CLAY.a(Color("558798"), .5)
			TOWN._window(c, i * spacing, y, 1.2, 1.35, trim, glass, night)
	c.xf = Transform3D()

## Buff board and batten, deep green tin roof and timber knee braces from the trail depot.
static func _depot(c: CLAY, d: float):
	var buff := Color("edc883")
	c.box(Vector3(0, 4.38, 0), Vector3(26, 2.25, d * 2 - 1), buff.darkened(.16), buff)
	for side in [-1, 1]:
		var x: float = side * 10.1
		c.box(Vector3(x, -5, 0), Vector3(5.8, 9.48, d * 2 - 1), WOOD, buff)
		c.box(Vector3(x, -.8, 0), Vector3(6, 1.88, d * 2 - .82), Color("813933"))
		for z in [-d + .5, d - .5]:
			for i in 10:
				c.box(Vector3(x + (i - 4.5) * .58, .85, z), Vector3(.07, 5.8, .1), buff.darkened(.15))
			for i in [-1, 1]:
				var at := Vector3(x + i * 2.65, -.45, z)
				c.box(at, Vector3(.32, 7.1, .38), PINE)
				c.box(at, Vector3(.52, .96, .53), WOOD.darkened(.3), WOOD)
			c.box(Vector3(x, .92, z), Vector3(4.9, .2, .36), IVORY)
		c.box(Vector3(x, -5.1, 0), Vector3(6.0, 5.16, d * 2 - .72), CLAY.a(Color("887969"), .8))
		c.box(Vector3(x, -.1, 0), Vector3(6.32, .24, d * 2 - .44), IVORY)
		for z in [-d + .5, 0, d - .5]:
			c.stick(Vector3(side * 7.32, 3.05, z), Vector3(side * 5.85, 4.5, z), .19, WOOD, 6)
		c.pole(Vector3(side * 10.8, 6.4, d - .63), .085, 2.1, WOOD)
		for z in [-d + .32, d - .32]:
			c.at(Vector3(x, 0, z), PI if z > 0 else 0.0)
			for i in [-1, 0, 1]: TOWN._window(c, i * 1.47, 1.52, 1.05, 1.86, PINE, TOWN.GLOW2, false)
			c.xf = Transform3D()
	for z in [-d + .5, d - .5]:
		c.box(Vector3(0, 4.33, z), Vector3(26.1, .3, .42), PINE)
		c.box(Vector3(0, 4.86, z), Vector3(9.2, 1.4, .95), PINE.darkened(.15), PINE)
	_windows(c, d - .47, 6, 1.92, 4.88, PINE, false)
	for side in [-1, 1]:
		var a := Vector3(side * 13, 6.61, 0)
		c.tri(a + Vector3.BACK * d * side, a + Vector3.FORWARD * d * side, a + Vector3.UP * 1.6, buff)
	_roof(c, 13.6, d + .4, 6.69, 1.52, Color("377655"))
	for x in [-9, 9]:
		c.box(Vector3(x, 7.86, 0), Vector3(3.1, .48, 2.5), PINE)
		c.box(Vector3(x, 8.25, 0), Vector3(3.2, .15, 2.6), IVORY)
	for x in [-3.7, 0, 3.7]:
		c.box(Vector3(x, 4.08, 0), Vector3(.8, .33, .8), WOOD)
		c.ball(Vector3(x, 4.06, 0), Vector3(.25, .22, .25), TOWN.GLOW2)

## A toy Poinsett Hotel with a limestone cornice, glowing marquee and the two-line sign on its steel cage.
static func _hotel(c: CLAY, d: float):
	var brick := CLAY.a(Color("ac573e"), .9)
	var bronze := Color("5b3633")
	c.box(Vector3(0, 4.72, 0), Vector3(31, 3.22, d * 2), brick.darkened(.23), brick)
	for side in [-1, 1]:
		var x: float = side * 12.76
		c.box(Vector3(x, -1.0, 0), Vector3(5.5, 5.92, d * 2), brick.darkened(.26), brick)
		for z in [-d, d]:
			c.at(Vector3(x, 0, z), PI if z > 0 else 0.0)
			for i in [-1, 0, 1]: TOWN._window(c, i * 1.53, .64, 1.14, 2.77, IVORY, TOWN.GLOW, true)
			c.xf = Transform3D()
			for i in [-1, 1]: c.box(Vector3(x + i * 2.57, -.45, z), Vector3(.52, 8.17, .45), IVORY.darkened(.23), IVORY)
		for z in [-d + .3, -3.7, 0, 3.7, d - .3]:
			c.box(Vector3(side * 9.98, -.8, z), Vector3(.48, 5.6, .5), IVORY.darkened(.23), IVORY)
			c.ball(Vector3(side * 9.5, 3.52, z), Vector3.ONE * .25, TOWN.GLOW2)
		c.box(Vector3(0, 4.38, side * d), Vector3(31.5, .58, 1.87), bronze, Color("bd3e30"))
		for i in range(-25, 26): c.ball(Vector3(i * .6, 4.67, side * (d + .95)), Vector3.ONE * .125, TOWN.GLOW2, null, 6, 4)
	_windows(c, d, 7, 1.95, 5.61, IVORY, true)
	c.box(Vector3(0, 7.56, 0), Vector3(31.36, .28, d * 2 + .36), IVORY.darkened(.1), IVORY)
	c.box(Vector3(0, 7.88, 0), Vector3(31.84, .28, d * 2 + .8), IVORY, Color("fff4de"))
	c.box(Vector3(0, 8.14, 0), Vector3(30.6, .08, d * 2 - .55), Color("745953"))
	for i in range(-3, 4):
		var a := Vector3(i * 1.45, 8.2, 0)
		c.stick(a, a + Vector3.UP * 3.0, .075, KIT.INK, 5)
		c.stick(a + Vector3.FORWARD * 1.8, a + Vector3.UP * 2.6, .075, KIT.INK, 5)
	c.box(Vector3(0, 9.7, .1), Vector3(10.0, 1.66, .22), KIT.INK)
	c.box(Vector3(0, 8.68, .1), Vector3(6.7, 1.09, .22), KIT.INK)
	for side in [-1, 1]:
		TOWN._tank(c, Vector3(side * 12.8, 8.2, -4.55))
		c.turned(Vector3(side * 10.4, 8.13, 3.7), [[2, 0], [2, .26], [1.8, .38], [0, .38]], 16, bronze, IVORY)

## Two of downtown's bronze Mice on Main, big enough to spot at racing speed.
static func _mice(house: Node3D):
	var family := KIT.model(house, "props/mice_on_main.glb", Vector3.ZERO)
	if not family: return
	for m: MeshInstance3D in family.find_children("*", "MeshInstance3D", true, false):
		if m.name not in ["mouse_5", "mouse_7"]:
			m.free()
			continue
		var side := -1.0 if m.name == "mouse_7" else 1.0
		m.position = Vector3(side * 10.4, 8.5 - m.mesh.get_aabb().position.y * 50, 3.7)
		m.rotation.y = PI - side * .7
		m.scale = Vector3.ONE * 50
		m.visibility_range_end = 110

## Wyche Pavilion. Open brick arcades, king-post trusses and a broad pitched roof.
static func _pavilion(c: CLAY, d: float):
	var brick := CLAY.a(Color("b95639"), .9)
	for side in [-1, 1]:
		var x: float = side * 10.15
		for i in 4:
			var z := -d + i * d * 2.0 / 3.0
			c.box(Vector3(x, -2, z), Vector3(1.06, 6.7, 1.05), brick.darkened(.28), brick)
			c.box(Vector3(x, 2.79, z), Vector3(1.22, .22, 1.16), IVORY)
			c.box(Vector3(x, -.6, z), Vector3(1.27, 1.46, 1.25), brick.darkened(.2), brick)
			if i < 3:
				var center := Vector3(x, 2.95, z + d / 3.0)
				for j in 12:
					var a := PI * (j + .5) / 12.0
					var p := center + Vector3(0, sin(a) * 1.52 - .23, cos(a) * 1.68)
					c.box(p, Vector3(1.0, .55, .48), brick, brick.lightened(.08 if j % 2 else .0), .035, Vector3(PI / 2.0 - a, 0, 0))
		c.box(Vector3(x, 4.55, 0), Vector3(1.14, .28, d * 2 + 1.24), brick)
		c.pole(Vector3(side * 11.1, -.6, d), .12, 6.3, WOOD)
		for i in 9:
			var p := Vector3(x, 4.53, d - i * d * .25)
			c.ball(p, Vector3(.69, .46, .69), PINE, Color("80ac49"), 7, 4)
			for j in 3: c.ball(p + Vector3(-side * .5, -.36 - sin(i + j) * .16, (j - 1) * .36), Vector3.ONE * .2, Color("e86b89"), Color("ffd2db"), 6, 4)
	for i in 4:
		var z := -d + i * d * 2.0 / 3.0
		var top := Vector3(0, 6.82, z)
		c.box(Vector3(0, 4.59, z), Vector3(21.9, .38, .34), WOOD)
		for j in [-1, 0, 1]:
			var a := Vector3(j * 10.6, 4.83, z)
			c.stick(a, top, .19, WOOD, 6)
			if j: c.stick(a * Vector3(.52, 1, 1), top + Vector3.DOWN * .2, .12, WOOD, 6)
		if i in [0, 3]: TOWN.string_of_lights(c, Vector3(-9.8, 4.73, z), Vector3(9.8, 4.73, z), .55)
	c.at(Vector3.ZERO, PI * .5)
	_roof(c, d + .68, 11.03, 5.05, 2.05, Color("44798a"))
