extends RefCounted
# Lightweight runtime props for the Trail Network chapters: vertex-coloured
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

# A wayfinding blaze: a short post with its line's colour band and an arrow
# plate pointing left, straight (up) or right as seen by the approaching rider.
static func blaze(line: String, arrow: String) -> Node3D:
	var color: Color = COLORS.get(line, CREAM)
	return _instance("blaze:%s:%s" % [line, arrow], func(st: SurfaceTool):
		RP._box(st, Vector3(.16, 1.7, .16), Vector3(0, .85, 0), WOOD)
		RP._box(st, Vector3(.2, .32, .2), Vector3(0, 1.42, 0), color)
		RP._box(st, Vector3(.62, .46, .05), Vector3(0, 1.05, .1), DARK)
		var angle: float = {"left": PI / 2, "straight": 0.0, "right": -PI / 2}.get(arrow, 0.0)
		var basis := Basis(Vector3.BACK, angle)
		var center := Vector3(0, 1.05, .13)
		RP._box(st, Vector3(.09, .22, .02), center + basis * Vector3(0, -.06, 0), color, Vector3(0, 0, angle))
		RP._pennant(st, center + basis * Vector3(0, .17, 0), center + basis * Vector3(-.14, .02, 0), center + basis * Vector3(.14, .02, 0), color))

# A marker where a decision is still open: a bare stake with a ring of colour.
static func stake(line: String) -> Node3D:
	var color: Color = COLORS.get(line, CREAM)
	return _instance("stake:" + line, func(st: SurfaceTool):
		RP._box(st, Vector3(.1, .9, .1), Vector3(0, .45, 0), WOOD)
		RP._tube(st, .55, .05, Vector3(0, .03, 0), color))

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

# Race checkpoint: a standing gold hoop the trail runs through.
static func hoop(line: String) -> Node3D:
	var color: Color = COLORS.get(line, CREAM)
	return _instance("hoop:" + line, func(st: SurfaceTool):
		var ring := TorusMesh.new(); ring.inner_radius = 2.75; ring.outer_radius = 3.0; ring.rings = 24; ring.ring_segments = 6
		RP._part(st, ring, Vector3(0, 2.6, 0), color, Vector3(PI / 2, 0, 0))
		for x in [-2.9, 2.9]: RP._box(st, Vector3(.12, 2.6, .12), Vector3(x, 1.3, 0), WOOD))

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

# Bold chevrons painted on the ground from `from` toward `to`: the unmistakable way
# the route leaves a decision post. Orange over a wider dark outline reads on both
# asphalt and grass.
static func chevrons(from: Vector2, to: Vector2, ground: Callable, color: Color, run := 14.0, every := 2.0) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dir := (to - from).normalized(); var side := dir.orthogonal()
	var d := 1.6
	while d <= run:
		for layer in [[DARK, .5, .1], [color, .34, .13]]:
			var c: Color = layer[0]; var w: float = layer[1]; var lift: float = layer[2]
			var tip := from + dir * (d + .45)
			for s in [-1.0, 1.0]:
				var wing: Vector2 = from + dir * (d - .35) + side * float(s) * .75
				var n: Vector2 = side * float(s) * w * .5
				var q := [tip - dir * w * .5, tip + dir * w * .1, wing + n, wing - n]
				var pts: Array = q.map(func(p: Vector2): return ground.call(p) + Vector3.UP * lift)
				for i in [0, 1, 2, 0, 2, 3]:
					st.set_color(c); st.set_normal(Vector3.UP); st.add_vertex(pts[i])
		d += every
	var node := MeshInstance3D.new(); node.mesh = st.commit()
	var finish := StandardMaterial3D.new(); finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	finish.vertex_color_use_as_albedo = true; finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = finish; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.visibility_range_end = 200.0
	return node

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
