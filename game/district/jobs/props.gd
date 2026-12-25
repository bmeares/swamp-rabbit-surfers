extends RefCounted
# Runtime props for Knox's finale (b93): vertex-colored primitives cached per kind (like content/ride_props.gd),
# friends on their rides (the victory lap), ground lines, slabs, flags, the turf roller. Nothing here has collision or touches the cached city;
# the district's own machines and buildings come from district_kit.gd.
const RP = preload("res://content/ride_props.gd")
const KIT = preload("res://district/district_kit.gd")
const SHAPES = preload("res://content/trail_network/shapes.gd")
const RULES = preload("res://district/jobs/rules.gd")
const BIKE := "res://assets/v2/vehicles/bike.glb"
const GOLD := Color("e8c25a")
const GREEN := Color("6fc46a")
const RED := Color("ec5a46")
const CREAM := Color("f4e6bd")
const DARK := Color("253f40")
const ASPHALT := Color("4b4d50")
const SIT_LIFT := 0.36          # m: the seated body's origin above the bike's (pelvis on the saddle)
const SIT_BACK := 0.12
const FRAMES := ["277f7b", "e8b855", "c66c4b", "5f86a8", "b8576f"]   # each friend's own frame colour
static var _meshes := {}
static var _material: StandardMaterial3D

static func _vertex_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new(); _material.vertex_color_use_as_albedo = true; _material.vertex_color_is_srgb = true; _material.roughness = .85
	return _material

static func _instance(key: String, build: Callable, range_end := 260.0) -> MeshInstance3D:
	if not _meshes.has(key):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		_meshes[key] = st.commit()
	var node := MeshInstance3D.new(); node.mesh = _meshes[key]; node.material_override = _vertex_material()
	node.visibility_range_end = range_end; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static func unshaded(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha); m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

# A friend's name over their head, in the game's tag style.
static func tag(parent: Node3D, text: String, height := 2.3) -> Label3D:
	var label := Label3D.new(); label.text = text; label.position = Vector3.UP * height
	load("res://content/content.gd").style_tag(label)  # loaded, not preloaded: content.gd preloads the finale
	label.visibility_range_end = 220.0
	parent.add_child(label)
	return label

# A friend on their own bike: the likeness body seated on the saddle, a name tag above. `body` comes from
# content.npc_body (its "anim" meta plays the clips); the bike is the game's own model.
static func rider(body: Node3D, name: String) -> Node3D:
	var rig := Node3D.new(); rig.name = "ride_" + name
	if ResourceLoader.exists(BIKE):
		var bike: Node3D = preload("res://player/touring.gd").parked("bike", Color(FRAMES[absi(name.hash()) % FRAMES.size()])); bike.name = "bike"; rig.add_child(bike)
	rig.add_child(body); body.position = Vector3(0, SIT_LIFT, SIT_BACK)
	var lod = body.get_meta("lod1") if body.has_meta("lod1") else null
	if lod is Node3D:
		rig.add_child(lod); lod.position = body.position; body.remove_meta("lod1")
	var label := tag(rig, name, 2.55)
	label.visibility_range_begin = 9.0  # not in the chase camera's face
	return rig

static func play(node: Node, clip: String, blend := 0.25):
	for ch in node.find_children("*", "AnimationPlayer", true, false):
		var ap := ch as AnimationPlayer
		if ap.has_animation(clip) and ap.current_animation != clip: ap.play(clip, blend)

# A gold ground ring (pickups, the lap gate, a job's start).
static func ring(radius := 2.6, color := GOLD) -> MeshInstance3D:
	var node := _instance("ring:%.1f:%s" % [radius, color.to_html()], func(st: SurfaceTool):
		var torus := TorusMesh.new(); torus.inner_radius = radius - .22; torus.outer_radius = radius; torus.rings = 32; torus.ring_segments = 4
		RP._part(st, torus, Vector3(0, .12, 0), color))
	node.material_override = unshaded(Color.WHITE)
	node.material_override.vertex_color_use_as_albedo = true
	return node

# A tall beacon a rider can see down the street: a thin gold column with a ring.
static func beacon(color := GOLD) -> Node3D:
	var node := _instance("beacon:" + color.to_html(), func(st: SurfaceTool):
		SHAPES.lathe(st, [[0, 0], [.11, 0], [.05, 6.1], [0, 6.1]], Vector3.ZERO, color, Vector3.ZERO, 10)
		var torus := TorusMesh.new(); torus.inner_radius = .9; torus.outer_radius = 1.1; torus.rings = 20; torus.ring_segments = 4
		RP._part(st, torus, Vector3(0, 7.2, 0), color, Vector3(PI / 2, 0, 0)), 400.0)
	node.material_override = unshaded(Color.WHITE)
	node.material_override.vertex_color_use_as_albedo = true
	return node

# A pile of torn-up asphalt (the dozer shoves it into a truck): broken plates, black on top and gravelly where they broke,
# light-edged so they read on dark asphalt; some still carry a piece of a stall line.
static func slab(seed := 0) -> MeshInstance3D:
	return _instance("slab:%d" % (seed % 3), func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new(); rng.seed = 77 + seed % 3
		for k in 10:
			var wide := rng.randf_range(.65, 1.0) * (1.0 if k < 6 else .8)
			var thick := rng.randf_range(.20, .30)
			var tier := 0 if k < 5 else 1 if k < 8 else 2
			var way := TAU * k / 5.0 + rng.randf_range(-.3, .3)
			var out: float = [1.0, .5, .1][tier]
			var at := Vector3(cos(way) * out, .22 + tier * .34, sin(way) * out)
			var turn := Vector3(-PI * .5 + rng.randf_range(-.34, .34), rng.randf() * TAU, 0)
			var shape := broken(rng, wide)
			var top := Color("6d7176").lightened(rng.randf_range(-.06, .10))
			SHAPES.slab(st, shape, thick, at, Color("a39c90").lightened(rng.randf_range(-.06, .06)), turn, .05)
			var up := Basis.from_euler(turn) * Vector3(0, 0, 1)
			SHAPES.slab(st, shape * Transform2D().scaled(Vector2.ONE * .95), .05, at + up * (thick * .5 + .005), top, turn, .015)
			if k % 3 == 0:
				var line := PackedVector2Array([Vector2(-wide * .62, -.07), Vector2(wide * .62, -.07), Vector2(wide * .62, .07), Vector2(-wide * .62, .07)])
				for piece in Geometry2D.intersect_polygons(line, shape * Transform2D().scaled(Vector2.ONE * .9)):
					SHAPES.slab(st, piece, .02, at + up * (thick * .5 + .035), Color("f1c232") if k % 2 == 0 else Color("efeee8"), turn, .004)
		for k in 9:                                   # crumbs round the pile
			var way := TAU * k / 9.0 + rng.randf_range(-.2, .2)
			var far := rng.randf_range(1.5, 1.95)
			SHAPES.slab(st, broken(rng, rng.randf_range(.12, .24)), .14, Vector3(cos(way) * far, .06, sin(way) * far), Color("85888c").lightened(rng.randf_range(-.05, .12)), Vector3(-PI * .5 + rng.randf_range(-.3, .3), rng.randf() * TAU, 0), .03))

# The outline of a broken plate about `wide` meters from its middle to its corners.
static func broken(rng: RandomNumberGenerator, wide: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners := rng.randi_range(5, 7)
	for i in corners: out.append(Vector2.from_angle(TAU * (i + rng.randf_range(-.28, .28)) / corners) * wide * rng.randf_range(.78, 1.08))
	return out

# A chunk of a wall, for the wrecking ball (three kinds).
static func chunk(kind: int, color: Color) -> MeshInstance3D:
	return _instance("chunk:%d:%s" % [kind % 3, color.to_html()], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new(); rng.seed = 11 + kind % 3
		SHAPES.slab(st, broken(rng, .62), .75, Vector3.ZERO, color, Vector3(.3 * (kind % 3), .5, 0), .09))

# What is left where a wall came down: broken plates of it on each other, 5 m round (three kinds).
static func rubble(kind: int, color: Color) -> MeshInstance3D:
	return _instance("rubble:%d:%s" % [kind % 3, color.to_html()], func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new(); rng.seed = 31 + kind % 3
		for i in 30:
			var away := rng.randf() * 4.8
			var spot := Vector2.from_angle(rng.randf() * TAU) * away
			var lean := Vector3(rng.randf_range(-.45, .45), rng.randf() * TAU, rng.randf_range(-.45, .45))
			SHAPES.slab(st, broken(rng, rng.randf_range(1.25, .6) if away < 3.0 else rng.randf_range(.4, .8)), rng.randf_range(.28, .6), Vector3(spot.x, (1.0 - away / 4.8) * 1.15 + .1, spot.y), color.lightened(rng.randf_range(0, .16)), lean + Vector3(PI * .5, 0, 0), .06))

# A wind flag on a pole: `cloth` streams with the gust (rotation.y and scale.x are set by the crane job).
static func flag() -> Node3D:
	var node := Node3D.new(); node.name = "flag"
	node.add_child(_instance("flag_pole", func(st: SurfaceTool):
		SHAPES.lathe(st, [[0, 0], [.42, 0], [.42, .10], [.34, .16], [.12, .18], [.09, .3], [.055, 6.95], [0, 6.95]], Vector3.ZERO, Color("dcdcd4"))
		SHAPES.ball(st, .12, Vector3(0, 7.0, 0), GOLD)))
	var cloth := Node3D.new(); cloth.name = "cloth"; cloth.position = Vector3(0, 6.4, 0); node.add_child(cloth)
	cloth.add_child(_instance("flag_cloth", func(st: SurfaceTool):
		for k in 12:                                    # a pennant that ripples: both faces
			var a := k / 12.0
			var b := (k + 1) / 12.0
			var pts := []
			var out := []
			for e in [[a, 1.0], [b, 1.0], [b, -1.0], [a, -1.0]]:
				pts.append(Vector3(e[0] * 2.4, e[1] * .55 * (1.0 - e[0] * .82), sin(e[0] * 8.0) * .13 * e[0]))
				out.append(Vector3(-cos(e[0] * 8.0) * .35 * e[0], 0, 1).normalized())
			for face in [1.0, -1.0]:
				SHAPES._quad(st, pts.map(func(p): return p + Vector3(0, 0, .004 * face)), out.map(func(n): return n * face), Color("e9a91c") if k % 4 < 2 else CREAM)))
	return node

# Where a child wants their tree: a turned stake with a little flag, a ring of loose earth and the gold ring.
static func tree_spot() -> Node3D:
	return _instance("tree_spot", func(st: SurfaceTool):
		SHAPES.lathe(st, [[0, -.05], [.03, -.05], [.035, 1.12], [.02, 1.16], [0, 1.17]], Vector3.ZERO, Color("a9764a"), Vector3.ZERO, 10)
		SHAPES.slab(st, PackedVector2Array([Vector2(0, -.17), Vector2(.52, -.10), Vector2(.40, 0), Vector2(.52, .10), Vector2(0, .17)]), .02, Vector3(.03, .96, 0), GOLD, Vector3.ZERO, .006)
		SHAPES.lathe(st, [[0, .07], [.20, .05], [.34, .10], [.44, .08], [.54, .0]], Vector3.ZERO, Color("6b4a31"), Vector3.ZERO, 18)
		var torus := TorusMesh.new(); torus.inner_radius = 1.0; torus.outer_radius = 1.18; torus.rings = 32; torus.ring_segments = 4
		RP._part(st, torus, Vector3(0, .08, 0), GOLD))

# Dashes along a polyline from s0 to s1, draped through `ground` (Vector2 -> Vector3). Unshaded so it reads at dusk.
static func dashed(route: Array, color: Color, ground: Callable, s0 := 0.0, s1 := INF, width := .5, dash := 2.4, gap := 2.0, lift := .1) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total: float = minf(s1, RULES.length(route))
	var s := s0
	while s < total - .3:
		var e := minf(s + dash, total)
		var pa: Vector2 = RULES.at(route, s); var pb: Vector2 = RULES.at(route, e)
		var side: Vector2 = RULES.tangent(route, (s + e) * .5).orthogonal() * width * .5
		var ga: Vector3 = ground.call(pa) + Vector3.UP * lift; var gb: Vector3 = ground.call(pb) + Vector3.UP * lift
		var q := [ga + Vector3(side.x, 0, side.y), ga - Vector3(side.x, 0, side.y), gb - Vector3(side.x, 0, side.y), gb + Vector3(side.x, 0, side.y)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP); st.add_vertex(q[i])
		s += dash + gap
	var node := MeshInstance3D.new(); node.mesh = st.commit()
	node.material_override = unshaded(color); node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

# The same dashes in pieces of `piece` meters, each its own node (so distant pieces cull and stream with the view).
static func dashed_pieces(parent: Node3D, route: Array, color: Color, ground: Callable, piece := 140.0, width := .5) -> Array:
	var out: Array = []
	var total := RULES.length(route)
	var s := 0.0
	while s < total - 1.0:
		var node := dashed(route, color, ground, s, minf(total, s + piece), width)
		parent.add_child(node)
		out.append(node)
		s += piece
	return out

# A solid ribbon along points (world xz), used for drawn paths and outlines.
static func ribbon(points: Array, width: float, color: Color, gy: Callable, lift := .14, closed := false) -> MeshInstance3D:
	var st := KIT.begin()
	var pts := points.duplicate()
	if closed and not pts.is_empty(): pts.append(pts[0])
	if pts.size() >= 2: KIT.ribbon(st, pts, width, gy, lift, Color.WHITE, 3.0)
	var node := KIT.mesh_node(st, unshaded(color), "ribbon", false)
	node.visibility_range_end = 900.0
	return node

# Flat outlines of footprints (local x/z, y up), drawn as a band `width` wide: the crane load's ground shadow.
static func outline(polys: Array, width: float) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poly in polys:
		var n: int = poly.size()
		for i in n:
			var a: Vector2 = poly[i]; var b: Vector2 = poly[(i + 1) % n]
			var side := (b - a).normalized().orthogonal() * width * .5
			var q := [a - side, a + side, b + side, b - side]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP); st.add_vertex(Vector3(q[k].x, 0, q[k].y))
	var node := MeshInstance3D.new(); node.mesh = st.commit(); node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = unshaded(Color.WHITE)
	return node

# A floating word that rises and fades: "+1", "Whoop!", "Too steep".
static func pop_text(parent: Node, at: Vector3, text: String, color: Color, size := 72, pixel := .012, hold := .5) -> Label3D:
	var label := Label3D.new(); label.text = text; label.font_size = size; label.pixel_size = pixel
	label.modulate = color; label.outline_size = 14; label.outline_modulate = DARK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; label.no_depth_test = true; label.fixed_size = false
	parent.add_child(label); label.global_position = at
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "global_position", at + Vector3.UP * 1.4, 1.2 + hold).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, .7).set_delay(hold + .4)
	tween.chain().tween_callback(label.queue_free)
	return label

# Colored paper: a short CPU burst (Compatibility, web and phones).
static func confetti(parent: Node, at: Vector3, amount := 70, spread := 55.0) -> CPUParticles3D:
	var burst := CPUParticles3D.new(); burst.one_shot = true; burst.amount = amount; burst.lifetime = 2.6; burst.explosiveness = .9
	var quad := QuadMesh.new(); quad.size = Vector2(.16, .1)
	var paper := StandardMaterial3D.new(); paper.vertex_color_use_as_albedo = true; paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paper; burst.mesh = quad
	burst.direction = Vector3.UP; burst.spread = spread; burst.initial_velocity_min = 5.0; burst.initial_velocity_max = 9.0
	burst.gravity = Vector3(0, -5.0, 0); burst.angular_velocity_min = -360; burst.angular_velocity_max = 360; burst.damping_min = 1.0; burst.damping_max = 2.0
	var ramp := Gradient.new(); ramp.offsets = PackedFloat32Array([0, .33, .66, 1]); ramp.colors = PackedColorArray([GREEN, Color("62a9de"), Color("e99a49"), GOLD])
	burst.color_initial_ramp = ramp
	parent.add_child(burst); burst.global_position = at; burst.emitting = true
	parent.get_tree().create_timer(3.2).timeout.connect(burst.queue_free)
	return burst

# The roll of turf behind a rider: grass outside, the earth wound up inside, on a steel yoke.
static func roller() -> Node3D:
	return _instance("roller", func(st: SurfaceTool):
		var at := Vector3(0, .45, 0)
		var side := Vector3(0, 0, PI * .5)
		SHAPES.lathe(st, [[.36, -1.42], [.42, -1.40], [.44, -1.30], [.44, 1.30], [.42, 1.40], [.36, 1.42]], at, Color("5b9440"), side, 24)
		for s in [-1.0, 1.0]:
			for k in 5:                                # wound up: earth, grass, earth ...
				SHAPES.lathe(st, [[.37 - k * .07, 1.405], [.35 - k * .07, 1.425], [.32 - k * .07, 1.425], [.30 - k * .07, 1.405]], at, Color("6b4a31") if k % 2 == 0 else Color("7fae55"), Vector3(0, 0, -s * PI * .5), 24)
			SHAPES.lathe(st, [[.10, 1.40], [.10, 1.52], [.08, 1.55], [0, 1.55]], at, DARK, Vector3(0, 0, -s * PI * .5), 14)
		SHAPES.pipe(st, [Vector3(-1.52, .45, 0), Vector3(-1.52, .50, -.55), Vector3(-1.38, .56, -.78), Vector3(-.5, .62, -1.05), Vector3(0, .64, -1.12), Vector3(.5, .62, -1.05), Vector3(1.38, .56, -.78), Vector3(1.52, .50, -.55), Vector3(1.52, .45, 0)], .035, DARK)
		SHAPES.pipe(st, [Vector3(0, .64, -1.12), Vector3(0, .66, -1.6)], .035, DARK))
