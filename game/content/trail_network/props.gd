extends RefCounted
# Lightweight runtime props for the Trail Network chapter: vertex-coloured
# primitives (one cached mesh per kind, like content/ride_props.gd), dashed
# ground lines and a few existing models. No collision: nothing here can catch
# a rider or change the cached city.
const RP = preload("res://content/ride_props.gd")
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
		_material = StandardMaterial3D.new(); _material.vertex_color_use_as_albedo = true; _material.roughness = .85
	return _material

static func _instance(key: String, build: Callable) -> MeshInstance3D:
	if not _meshes.has(key):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		_meshes[key] = st.commit()
	var node := MeshInstance3D.new(); node.mesh = _meshes[key]; node.material_override = _vertex_material()
	node.visibility_range_end = 180.0; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

# A neighbor's own spot beside the trail: a short run of picket fence with a gate and a mailbox, so they are clearly
# standing at their place rather than out on the path.
static func gate() -> Node3D:
	return _instance("gate", func(st: SurfaceTool):
		for x in [-1.9, -.55, .55, 1.9]: RP._box(st, Vector3(.1, 1.0, .1), Vector3(x, .5, 0), CREAM)
		for y in [.35, .8]:
			RP._box(st, Vector3(1.35, .06, .05), Vector3(-1.22, y, 0), CREAM)
			RP._box(st, Vector3(1.35, .06, .05), Vector3(1.22, y, 0), CREAM)
		for x in [-1.7, -1.45, -1.2, -.95, -.7, .7, .95, 1.2, 1.45, 1.7]: RP._box(st, Vector3(.08, .85, .03), Vector3(x, .45, .03), CREAM)
		RP._box(st, Vector3(.08, 1.05, .08), Vector3(2.5, .52, .35), WOOD)
		RP._box(st, Vector3(.3, .24, .44), Vector3(2.5, 1.12, .35), Color("4f6f8f")))

# Where a wished-for link would go: a small post with an orange band and the place's name, at the end of the dots.
static func wish_sign(text: String) -> Node3D:
	var node := _instance("wish_sign", func(st: SurfaceTool):
		RP._box(st, Vector3(.1, 1.6, .1), Vector3(0, .8, 0), WOOD)
		RP._box(st, Vector3(1.5, .46, .06), Vector3(0, 1.45, 0), DARK)
		RP._box(st, Vector3(1.5, .07, .07), Vector3(0, 1.2, 0), COLORS.orange))
	RP.caption(node, text, Vector3(0, 1.45, .045), 1.25)
	return node

# One side of a lamp gate on the city link: a dark post, a short arm and a lamp head that switches on (set_lamp).
const LAMP_OFF := Color("5b5f5c")
const LAMP_ON := Color("ffd98a")
static var _lamp_glass := {}
static func lamp() -> Node3D:
	var node := _instance("lamp_post", func(st: SurfaceTool):
		RP._box(st, Vector3(.13, 3.3, .13), Vector3(0, 1.65, 0), DARK)
		RP._box(st, Vector3(.5, .26, .5), Vector3(0, .13, 0), DARK)
		RP._box(st, Vector3(.07, .07, .62), Vector3(0, 3.22, -.3), DARK)
		RP._box(st, Vector3(.36, .1, .36), Vector3(0, 3.26, -.62), DARK))
	var head := MeshInstance3D.new(); head.name = "Lamp"
	var bulb := SphereMesh.new(); bulb.radius = .17; bulb.height = .26; bulb.radial_segments = 10; bulb.rings = 5
	head.mesh = bulb; head.position = Vector3(0, 3.07, -.62); head.visibility_range_end = 220.0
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
		for x in [-width * .5, width * .5]: RP._box(st, Vector3(.14, 2.9, .14), Vector3(x, 1.45, 0), WOOD)
		RP._box(st, Vector3(width, .62, .06), Vector3(0, 2.6, 0), DARK)
		RP._box(st, Vector3(width, .12, .08), Vector3(0, 2.25, 0), color))
	RP.caption(node, text, Vector3(0, 2.6, .05), width * .8)
	return node

# Slow zone: a big orange A-frame sign beside the trail; cones mark the zone edges.
static func slow_sign(text: String) -> Node3D:
	var node := _instance("slow", func(st: SurfaceTool):
		for x in [-.62, .62]: RP._box(st, Vector3(.07, 1.5, .6), Vector3(x, .75, 0), WOOD)
		RP._box(st, Vector3(1.4, .8, .05), Vector3(0, 1.15, .24), COLORS.orange, Vector3(-.25, 0, 0))
		RP._box(st, Vector3(1.4, .8, .05), Vector3(0, 1.15, -.24), COLORS.orange, Vector3(.25, 0, 0)))
	var label := Label3D.new(); label.text = "SLOW\n" + text; label.font_size = 64; label.pixel_size = .0075
	label.modulate = DARK; label.outline_size = 0; label.position = Vector3(0, 1.17, .28); label.rotation.x = -.25
	label.visibility_range_end = 70.0; node.add_child(label)
	return node

static func cone() -> Node3D:
	return _instance("cone", func(st: SurfaceTool):
		var mesh := CylinderMesh.new(); mesh.top_radius = .04; mesh.bottom_radius = .17; mesh.height = .55; mesh.radial_segments = 10
		RP._part(st, mesh, Vector3(0, .3, 0), COLORS.orange)
		RP._box(st, Vector3(.4, .04, .4), Vector3(0, .02, 0), DARK))

static func stroller() -> Node3D:
	return _instance("stroller", func(st: SurfaceTool):
		RP._box(st, Vector3(.42, .34, .6), Vector3(0, .62, 0), Color("3b5d7a"))
		RP._box(st, Vector3(.42, .28, .3), Vector3(0, .9, -.18), Color("2c4a62"), Vector3(-.5, 0, 0))
		for x in [-.2, .2]:
			for z in [-.22, .24]: RP._tube(st, .1, .04, Vector3(x, .12, z), DARK, Vector3(0, 0, PI / 2))
		RP._box(st, Vector3(.04, .5, .04), Vector3(0, .8, .38), DARK, Vector3(.4, 0, 0)))

static func dog() -> Node3D:
	return _instance("dog", func(st: SurfaceTool):
		RP._box(st, Vector3(.22, .22, .55), Vector3(0, .36, 0), Color("8a5a3a"))
		RP._box(st, Vector3(.18, .2, .22), Vector3(0, .5, -.34), Color("8a5a3a"))
		for x in [-.08, .08]:
			for z in [-.2, .2]: RP._box(st, Vector3(.06, .26, .06), Vector3(x, .13, z), Color("6b4429")))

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
