extends RefCounted
# Runtime props for Knox's finale (b93): vertex-colored primitives cached per kind (like content/ride_props.gd),
# friends on their rides, ground lines, slabs, flags, turf. Nothing here has collision or touches the cached city;
# the district's own machines and buildings come from district_kit.gd.
const RP = preload("res://content/ride_props.gd")
const KIT = preload("res://district/district_kit.gd")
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
static var _meshes := {}
static var _material: StandardMaterial3D

static func _vertex_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new(); _material.vertex_color_use_as_albedo = true; _material.roughness = .85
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
		var bike: Node3D = load(BIKE).instantiate(); bike.name = "bike"; rig.add_child(bike)
	rig.add_child(body); body.position = Vector3(0, SIT_LIFT, SIT_BACK)
	var lod = body.get_meta("lod1", null)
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
		RP._box(st, Vector3(.18, 7.0, .18), Vector3(0, 3.5, 0), color)
		var torus := TorusMesh.new(); torus.inner_radius = .9; torus.outer_radius = 1.1; torus.rings = 20; torus.ring_segments = 4
		RP._part(st, torus, Vector3(0, 7.2, 0), color, Vector3(PI / 2, 0, 0)), 400.0)
	node.material_override = unshaded(Color.WHITE)
	node.material_override.vertex_color_use_as_albedo = true
	return node

static func pizza_box() -> Node3D:
	return _instance("pizza", func(st: SurfaceTool):
		RP._box(st, Vector3(.62, .1, .62), Vector3.ZERO, Color("f2ead7"))
		RP._box(st, Vector3(.46, .02, .46), Vector3(0, .06, 0), Color("c4382b")))

# A pile of torn-up asphalt (the dozer shoves it into a truck): chunky broken slabs, light-edged so they read on dark
# asphalt, with fragments of the old yellow and white stall lines on top.
static func slab(seed := 0) -> MeshInstance3D:
	return _instance("slab:%d" % (seed % 3), func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new(); rng.seed = 77 + seed % 3
		for k in 9:
			var size := Vector3(rng.randf_range(1.0, 1.9), rng.randf_range(.35, .6), rng.randf_range(.9, 1.6))
			var at := Vector3(rng.randf_range(-1.1, 1.1), size.y * .5 + (.5 if k > 5 else 0.0) + (.45 if k > 7 else 0.0), rng.randf_range(-1.0, 1.0))
			RP._box(st, size, at, Color("7b7e83").lightened(rng.randf_range(-.08, .18)), Vector3(rng.randf_range(-.3, .3), rng.randf() * TAU, rng.randf_range(-.3, .3)))
			if k % 3 == 0: RP._box(st, Vector3(size.x * .8, .04, .16), at + Vector3(0, size.y * .5 + .02, 0), Color("f1c232") if k % 2 == 0 else Color("efeee8"), Vector3(0, rng.randf() * TAU, 0)))

# A wind flag on a pole: `cloth` streams with the gust (rotation.y and scale.x are set by the crane job).
static func flag() -> Node3D:
	var node := Node3D.new(); node.name = "flag"
	node.add_child(_instance("flag_pole", func(st: SurfaceTool): RP._box(st, Vector3(.14, 7.0, .14), Vector3(0, 3.5, 0), Color("dcdcd4"))))
	var cloth := Node3D.new(); cloth.name = "cloth"; cloth.position = Vector3(0, 6.4, 0); node.add_child(cloth)
	cloth.add_child(_instance("flag_cloth", func(st: SurfaceTool):
		RP._pennant(st, Vector3(0, .55, 0), Vector3(0, -.55, 0), Vector3(2.4, 0, 0), Color("e9a91c"))
		RP._pennant(st, Vector3(0, -.55, 0), Vector3(0, .55, 0), Vector3(2.4, 0, 0), Color("e9a91c"))))
	return node

# A pointing child marker: a small gold stake with a ring (the kids stand beside it).
static func tree_spot() -> Node3D:
	return _instance("tree_spot", func(st: SurfaceTool):
		RP._box(st, Vector3(.08, 1.1, .08), Vector3(0, .55, 0), Color("8a6440"))
		RP._pennant(st, Vector3(0, 1.1, 0), Vector3(0, .8, 0), Vector3(.5, .95, 0), GOLD)
		var torus := TorusMesh.new(); torus.inner_radius = 1.0; torus.outer_radius = 1.18; torus.rings = 24; torus.ring_segments = 4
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

# Turf cells as one MultiMesh of flat quads (one instance per unrolled cell, shown as they unroll).
static func turf(count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := PlaneMesh.new(); quad.size = Vector2(RULES.CELL + .3, RULES.CELL + .3)
	var grass := StandardMaterial3D.new(); grass.albedo_color = Color("5f9a40"); grass.roughness = .95
	quad.material = grass
	mm.mesh = quad; mm.instance_count = count; mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.name = "turf"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; node.visibility_range_end = 600.0
	return node

# The turf roll behind a rider: a green cylinder on a short frame.
static func roller() -> Node3D:
	return _instance("roller", func(st: SurfaceTool):
		var cyl := CylinderMesh.new(); cyl.top_radius = .42; cyl.bottom_radius = .42; cyl.height = 3.0; cyl.radial_segments = 12
		RP._part(st, cyl, Vector3(0, .45, 0), Color("4f8a36"), Vector3(0, 0, PI / 2))
		RP._box(st, Vector3(.08, .08, 1.6), Vector3(-1.4, .5, -.8), DARK)
		RP._box(st, Vector3(.08, .08, 1.6), Vector3(1.4, .5, -.8), DARK))
