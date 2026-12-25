extends RefCounted
# Lightweight runtime props for the Trail Network chapter: vertex-coloured
# primitives (one cached mesh per kind, like content/ride_props.gd), dashed
# ground lines and a few existing models. No collision: nothing here can catch
# a rider or change the cached city.
const RP = preload("res://content/ride_props.gd")
const SHAPES = preload("res://content/trail_network/shapes.gd")
const BREEDS = preload("res://crowd/breeds.gd")
const COLORS := {"green": Color("66b76b"), "blue": Color("62a9de"), "orange": Color("e99a49"), "gold": Color("e6c65e")}
const WOOD := Color("8a6440")
const CREAM := Color("f4e6bd")
const DARK := Color("253f40")
const DASH := 2.2            # m painted, then a gap
const DASH_GAP := 1.8
const DASH_WIDTH := .42
const PEOPLE := [
	{"sex": "female", "age_band": "adult", "body_type": "slim", "outfit_colour": "#2F6F9E", "outfit_style": "runner", "hair": "ponytail", "kind": "jogger", "speed": 2.6},
	{"sex": "male", "age_band": "senior", "body_type": "average", "outfit_colour": "#5A4632", "kind": "walker", "speed": 1.2},
	{"sex": "female", "age_band": "adult", "body_type": "average", "outfit_colour": "#7A2E3A", "hair": "bob", "kind": "stroller", "speed": 1.1},
	{"sex": "male", "age_band": "young_adult", "body_type": "athletic", "outfit_colour": "#26415E", "outfit_style": "runner", "kind": "jogger", "speed": 2.9},
	{"sex": "female", "age_band": "senior", "body_type": "average", "outfit_colour": "#6B6F76", "hair": "crop", "kind": "dog walker", "speed": 1.15},
	{"sex": "male", "age_band": "adult", "body_type": "average", "outfit_colour": "#4C8C5A", "kind": "walker", "speed": 1.35},
]
static var _meshes := {}
static var _material: StandardMaterial3D

static func _vertex_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new(); _material.vertex_color_use_as_albedo = true; _material.vertex_color_is_srgb = true; _material.roughness = .85
	return _material

static func _instance(key: String, build: Callable) -> MeshInstance3D:
	if not _meshes.has(key):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		_meshes[key] = st.commit()
	var node := MeshInstance3D.new(); node.mesh = _meshes[key]; node.material_override = _vertex_material()
	node.visibility_range_end = 180.0; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

# A neighbor's own spot beside the trail: a short run of picket fence with a mailbox and flowers along its foot, so they
# are clearly standing at their place rather than out on the path.
static func gate() -> Node3D:
	return _instance("gate", func(st: SurfaceTool):
		var white := Color("ece4cf")
		for x in [-1.9, -.55, .55, 1.9]:
			SHAPES.slab(st, SHAPES.rounded(Vector2(.11, .11), .02, 2), 1.02, Vector3(x, .51, 0), white, Vector3(PI * .5, 0, 0))
			SHAPES.lathe(st, [[0, 0], [.05, 0], [.075, .02], [.075, .04], [.035, .055], [.058, .085], [.058, .12], [.03, .15], [0, .155]], Vector3(x, 1.02, 0), white)
		for side in [-1.0, 1.0]:
			for y in [.3, .74]: SHAPES.slab(st, SHAPES.rounded(Vector2(1.3, .075), .015, 2), .035, Vector3(side * 1.225, y, -.02), white)
			for i in 7:
				var x: float = side * (.68 + i * .182)
				var tall := .82 + .09 * cos((i - 3) * .52)
				SHAPES.slab(st, SHAPES.picket(.095, tall), .024, Vector3(x, .06, .02), white)
			_flowers(st, side)
		# the mailbox: round on top, its door toward the path, the flag up
		SHAPES.pipe(st, [Vector3(2.5, 0, .35), Vector3(2.5, 1.0, .35)], .045, WOOD)
		SHAPES.pipe(st, [Vector3(2.5, .72, .3), Vector3(2.5, .92, .14)], .025, WOOD, 8)
		var tin := Color("4f7f8f")
		SHAPES.slab(st, SHAPES.arched(.26, .28), .46, Vector3(2.5, 1.0, .35), tin, Vector3.ZERO, .02, true)
		SHAPES.slab(st, SHAPES.arched(.28, .295), .03, Vector3(2.5, .994, .585), tin.darkened(.18), Vector3.ZERO, .01, true)
		SHAPES.ball(st, .018, Vector3(2.5, 1.2, .61), COLORS.gold, 1.0, 8, 4)
		SHAPES.slab(st, SHAPES.rounded(Vector2(.02, .2), .008, 2), .02, Vector3(2.645, 1.24, .42), Color("c8503c"))
		SHAPES.slab(st, SHAPES.rounded(Vector2(.02, .075), .008, 2), .11, Vector3(2.645, 1.32, .37), Color("c8503c")))

static func _flowers(st: SurfaceTool, side: float):
	var rng := RandomNumberGenerator.new(); rng.seed = 5 if side < 0.0 else 9
	for i in 6:
		var at := Vector3(side * (.66 + i * .225), 0, .17 + rng.randf() * .09)
		var tuft := rng.randf_range(.1, .15)
		SHAPES.ball(st, tuft, at + Vector3.UP * tuft * .6, Color("4f7d3c").lightened(rng.randf() * .12), .85, 8, 4)
		for k in 2:
			var turn := TAU * (k + rng.randf()) / 2.0
			var bloom := at + Vector3(cos(turn) * tuft * .6, tuft * 1.25 + rng.randf() * .05, sin(turn) * tuft * .6)
			SHAPES.ball(st, .036, bloom, [Color("e98a5b"), Color("f3e9d6"), Color("e6c65e")][(i + k) % 3], .7, 6, 3)

# Where a wished-for link would go: a small post with an orange band and the place's name, at the end of the dots.
static func wish_sign(text: String) -> Node3D:
	var node := _instance("wish_sign", func(st: SurfaceTool):
		for x in [-.5, .5]:
			SHAPES.pipe(st, [Vector3(x, 0, -.05), Vector3(x, 1.72, -.05)], .042, WOOD)
			SHAPES.ball(st, .058, Vector3(x, 1.75, -.05), WOOD.lightened(.15), .8, 10)
		SHAPES.slab(st, SHAPES.rounded(Vector2(1.56, .52), .12), .05, Vector3(0, 1.45, 0), COLORS.orange, Vector3.ZERO, .012, true)
		SHAPES.slab(st, SHAPES.rounded(Vector2(1.47, .43), .09), .064, Vector3(0, 1.45, 0), DARK, Vector3.ZERO, .008, true))
	RP.caption(node, text, Vector3(0, 1.45, .045), 1.25)
	return node

# One side of a lamp gate on the city link: a dark post, a short arm and a lamp head that switches on (set_lamp).
const LAMP_OFF := Color("5b5f5c")
const LAMP_ON := Color("ffd98a")
static var _lamp_glass := {}
static func lamp() -> Node3D:
	var node := _instance("lamp_post", func(st: SurfaceTool):
		SHAPES.lathe(st, [[0, 0], [.2, 0], [.2, .07], [.15, .1], [.13, .3], [.075, .36], [.062, .42], [.048, 2.75], [.07, 2.78], [.07, 2.83], [.045, 2.86], [.04, 2.95]], Vector3.ZERO, DARK, Vector3.ZERO, 12)
		var neck := [Vector3(0, 2.93, 0)]           # over the path in one bend, the shade at its end
		for i in 9:
			var a := PI * i / 8.0
			neck.append(Vector3(0, 3.1 + sin(a) * .31, -.31 + cos(a) * .31))
		SHAPES.pipe(st, neck, .034, DARK, 8)
		SHAPES.lathe(st, [[0, .2], [.05, .19], [.065, .13], [.2, .03], [.235, -.03], [.235, -.045], [.21, -.04], [.05, .08], [0, .09]], Vector3(0, 3.07, -.62), DARK, Vector3.ZERO, 16))
	var head := MeshInstance3D.new(); head.name = "Lamp"
	var bulb := SphereMesh.new(); bulb.radius = .13; bulb.height = .24; bulb.radial_segments = 14; bulb.rings = 7
	head.mesh = bulb; head.position = Vector3(0, 3.05, -.62); head.visibility_range_end = 220.0
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(head)
	set_lamp(node, false)
	return node

static func set_lamp(node: Node3D, on: bool):
	if not _lamp_glass.has(on):
		var glass := StandardMaterial3D.new(); glass.albedo_color = LAMP_ON if on else LAMP_OFF
		if on:
			glass.emission_enabled = true; glass.emission = Color("ffc46a"); glass.emission_energy_multiplier = 2.6
		_lamp_glass[on] = glass
	(node.get_node("Lamp") as MeshInstance3D).material_override = _lamp_glass[on]
	node.set_meta("on", on)

# Start/finish arch for a task: two poles and a banner with a caption.
static func arch(line: String, text: String, width := 5.0) -> Node3D:
	var color: Color = COLORS.get(line, CREAM)
	var node := _instance("arch:%s:%.1f" % [line, width], func(st: SurfaceTool):
		for x in [-width * .5, width * .5]:
			SHAPES.lathe(st, [[0, 0], [.17, 0], [.17, .1], [.1, .15], [.07, .22], [.062, 2.95], [.09, 2.98], [.09, 3.02], [.05, 3.05], [.085, 3.12], [.06, 3.2], [0, 3.22]], Vector3(x, 0, 0), WOOD, Vector3.ZERO, 12)
		SHAPES.slab(st, SHAPES.rounded(Vector2(width - .2, .66), .1), .05, Vector3(0, 2.6, 0), color, Vector3.ZERO, .012, true)
		SHAPES.slab(st, SHAPES.rounded(Vector2(width - .3, .56), .07), .066, Vector3(0, 2.6, 0), DARK, Vector3.ZERO, .008, true)
		var flags := int(width / .36)
		for i in flags:                                 # a string of pennants below, hanging a little in the middle
			var x0 := (i + .5) / flags * 2.0 - 1.0
			var y := 2.24 - .13 * (1.0 - x0 * x0)
			var x := x0 * (width * .5 - .15)
			RP._pennant(st, Vector3(x - .13, y, 0), Vector3(x + .13, y, 0), Vector3(x, y - .25, 0), color if i % 2 == 0 else CREAM))
	RP.caption(node, text, Vector3(0, 2.6, .05), width * .8)
	return node

# Slow zone: a big orange A-frame sign beside the trail; cones mark the zone edges.
static func slow_sign(text: String) -> Node3D:
	var node := _instance("slow", func(st: SurfaceTool):
		for z in [-1.0, 1.0]:
			SHAPES.slab(st, SHAPES.rounded(Vector2(1.4, 1.05), .13), .05, Vector3(0, 1.02, z * .23), CREAM, Vector3(-.25 * z, 0, 0), .012, true)
			SHAPES.slab(st, SHAPES.rounded(Vector2(1.3, .95), .09), .064, Vector3(0, 1.02, z * .23), COLORS.orange, Vector3(-.25 * z, 0, 0), .008, true)
			for x in [-.52, .52]: SHAPES.pipe(st, [Vector3(x, 0, z * .5), Vector3(x, .56, z * .355)], .032, WOOD, 8))
	var label := Label3D.new(); label.text = "SLOW\n" + text; label.font_size = 64; label.pixel_size = .0075
	label.modulate = DARK; label.outline_size = 0; label.position = Vector3(0, 1.03, .272); label.rotation.x = -.25
	label.visibility_range_end = 70.0; node.add_child(label)
	return node

static func cone() -> Node3D:
	return _instance("cone", func(st: SurfaceTool):
		SHAPES.slab(st, SHAPES.rounded(Vector2(.4, .4), .07), .04, Vector3(0, .02, 0), DARK, Vector3(PI * .5, 0, 0))
		SHAPES.lathe(st, [[.16, .04], [.125, .2]], Vector3.ZERO, COLORS.orange)
		SHAPES.lathe(st, [[.127, .2], [.092, .36]], Vector3.ZERO, CREAM)
		SHAPES.lathe(st, [[.09, .36], [.048, .56], [.04, .58], [0, .582]], Vector3.ZERO, COLORS.orange))

static func stroller() -> Node3D:
	return _instance("stroller", func(st: SurfaceTool):
		var cloth := Color("3f6d8c")
		var tub := [[0, -.3], [.14, -.29], [.22, -.22], [.255, -.05], [.27, 0], [.255, .015], [.22, 0], [.19, -.08], [0, -.1]]
		SHAPES.lathe(st, tub, Vector3(0, .82, 0), cloth, Vector3.ZERO, 16)
		# the hood, up over the far half
		var ribs := []
		for i in 6: ribs.append(PI * .5 * i / 5.0)
		for i in 5:
			for k in 12:
				var v := []
				for c in [[0, 0], [0, 1], [1, 1], [1, 0]]:
					var a: float = ribs[i + c[0]]
					var turn: float = PI * (k + c[1]) / 12.0
					v.append(Vector3(cos(turn), sin(turn) * sin(a), -sin(turn) * cos(a)) * .262)
				for out in [1.0, -1.0]:
					SHAPES._quad(st, v.map(func(p): return Vector3(0, .82, 0) + p * (1.0 if out > 0.0 else .96)), v.map(func(p): return p.normalized() * out), cloth.darkened(.22) if i % 2 == 0 else cloth.darkened(.3))
		SHAPES.lathe(st, [[0, 0], [.17, 0], [.19, .05], [.14, .1], [0, .12]], Vector3(0, .72, .04), CREAM)       # the blanket
		for x in [-.2, .2]:
			SHAPES.pipe(st, [Vector3(x, .15, -.27), Vector3(x, .56, .05), Vector3(x, .8, .27), Vector3(x, 1.02, .46)], .014, DARK, 7)
			SHAPES.pipe(st, [Vector3(x, .15, .27), Vector3(x, .56, -.02)], .014, DARK, 7)
			for z in [-.27, .27]:
				var hub := Vector3(x * 1.12, .15, z)
				SHAPES.lathe(st, [[.115, -.02], [.14, -.022], [.15, 0], [.14, .022], [.115, .02], [.115, -.02]], hub, DARK, Vector3(0, 0, PI * .5), 16)
				SHAPES.lathe(st, [[0, -.012], [.118, -.008], [.118, .008], [0, .012]], hub, CREAM, Vector3(0, 0, PI * .5), 16)
		SHAPES.pipe(st, [Vector3(-.2, 1.02, .46), Vector3(.2, 1.02, .46)], .021, DARK, 8))

# A Boykin spaniel, out with somebody at this pace (m/s).
static func dog(pace: float) -> Node3D:
	var pup := BREEDS.visual("dog_boykin", 120.0)
	for player: AnimationPlayer in pup.get_meta("players"): BREEDS.play(player, pace, "sit")
	return pup

# Dashes along a route from s0 to s1, draped on the ground through `ground`
# (xz -> Vector3). Unshaded so the route reads at dusk and on low quality.
static func dashed_line(route: Array, color: Color, ground: Callable, s0 := 0.0, s1 := INF, lift := .09) -> MeshInstance3D:
	var ROUTES = load("res://content/trail_network/routes.gd")
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total: float = minf(s1, ROUTES.length(route))
	var s := s0
	while s < total - .3:
		var e := minf(s + DASH, total)
		var pieces := 3
		for k in pieces:
			var a: float = lerpf(s, e, float(k) / pieces); var b: float = lerpf(s, e, float(k + 1) / pieces)
			var pa: Vector2 = ROUTES.at(route, a); var pb: Vector2 = ROUTES.at(route, b)
			var side: Vector2 = ROUTES.tangent(route, (a + b) * .5).orthogonal() * DASH_WIDTH * .5
			var ga: Vector3 = ground.call(pa) + Vector3.UP * lift; var gb: Vector3 = ground.call(pb) + Vector3.UP * lift
			var q := [ga + Vector3(side.x, 0, side.y), ga - Vector3(side.x, 0, side.y), gb - Vector3(side.x, 0, side.y), gb + Vector3(side.x, 0, side.y)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP); st.add_vertex(q[i])
		s += DASH + DASH_GAP
	var node := MeshInstance3D.new(); node.mesh = st.commit()
	var finish := StandardMaterial3D.new(); finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.albedo_color = color; finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = finish; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	return node

# The same dashes laid a stretch a frame: every one asks for the ground six times, and half a mile of them at once would
# stop the picture just when she rides up to somebody.
static func dashes(route: Array, color: Color, ground: Callable, s0: float, s1: float) -> Node3D:
	var layer := Dashes.new()
	layer.next = s0
	layer.last = s1
	layer.stretch = func(a: float, b: float): return dashed_line(route, color, ground, a, b)
	return layer

class Dashes extends Node3D:
	const STRETCH_M := 48.0      # twelve dashes and their gaps
	var next := 0.0
	var last := 0.0
	var stretch: Callable
	func _process(_dt: float):
		var to := minf(next + STRETCH_M, last)
		add_child(stretch.call(next, to))
		next = to
		if next >= last - .3: set_process(false)

# A floating word that rises and fades: "+2", "Thanks!", "Whoa!".
static func pop_text(parent: Node, at: Vector3, text: String, color: Color, size := 56, pixel := .006, hold := .35) -> Label3D:
	var label := Label3D.new(); label.text = text; label.font_size = size; label.pixel_size = pixel
	label.modulate = color; label.outline_size = 12; label.outline_modulate = DARK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; label.no_depth_test = true; label.fixed_size = false
	parent.add_child(label); label.global_position = at
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "global_position", at + Vector3.UP * 1.1, 1.1 + hold).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, .8).set_delay(hold + .3)
	tween.chain().tween_callback(label.queue_free)
	return label

# A pass reaction, readable at about 15 m on a 1280 x 800 screen: big, bold, above the person.
static func reaction(parent: Node, at: Vector3, text: String, polite: bool) -> Label3D:
	return pop_text(parent, at + Vector3.UP * .5, text, Color("8fe08a") if polite else Color("ff6a52"), 80, .018, .9)

# A short, cheap burst of coloured paper (CPU particles: Compatibility, web and phones).
static func confetti(parent: Node, at: Vector3, amount := 70) -> CPUParticles3D:
	var burst := CPUParticles3D.new(); burst.one_shot = true; burst.amount = amount; burst.lifetime = 2.4; burst.explosiveness = .92
	var quad := QuadMesh.new(); quad.size = Vector2(.11, .07)
	var paper := StandardMaterial3D.new(); paper.vertex_color_use_as_albedo = true; paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paper; burst.mesh = quad
	burst.direction = Vector3.UP; burst.spread = 55.0; burst.initial_velocity_min = 4.0; burst.initial_velocity_max = 7.5
	burst.gravity = Vector3(0, -5.5, 0); burst.angular_velocity_min = -360; burst.angular_velocity_max = 360; burst.damping_min = 1.2; burst.damping_max = 2.0
	var ramp := Gradient.new(); ramp.offsets = PackedFloat32Array([0, .33, .66, 1]); ramp.colors = PackedColorArray([COLORS.green, COLORS.blue, COLORS.orange, COLORS.gold])
	burst.color_initial_ramp = ramp
	parent.add_child(burst); burst.global_position = at; burst.emitting = true
	parent.get_tree().create_timer(3.0).timeout.connect(burst.queue_free)
	return burst
