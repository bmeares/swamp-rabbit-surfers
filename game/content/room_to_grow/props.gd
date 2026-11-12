extends RefCounted
# Room to Grow props: cached vertex-coloured primitives (content/ride_props.gd helpers),
# a few unshaded overlays for the yard's live signals, and pop text / confetti. Runtime
# only, no collision: nothing here changes the cached city or can catch a rider.
const RP = preload("res://content/ride_props.gd")
const RULES = preload("res://content/room_to_grow/rules.gd")
const WOOD := Color("8a6440")
const CREAM := Color("f4e6bd")
const DARK := Color("253f40")
const GREEN := Color("5fc46a")
const RED := Color("e0564a")
const GREY := Color("c9c2b0")
const GOLD := Color("f2c14e")
const KIT_COLORS := {"ball": Color("e8724f"), "blocks": Color("4f8fe8"), "paint": Color("b46bd1"), "books": Color("4fa65a")}
const KID_ROWS := [
	{"id": "rtg_kid_0", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#E8724F", "hair": "ponytail"},
	{"id": "rtg_kid_1", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#6CB6D9"},
	{"id": "rtg_kid_2", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#F2C14E", "hair": "bob"},
	{"id": "rtg_kid_3", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#8BC97B"},
]
const CARER_ROW := {"id": "rtg_carer", "age_band": "adult", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#2F6F9E", "hair": "bob"}
const PARENT_ROWS := [
	{"id": "rtg_parent_0", "age_band": "adult", "sex": "male", "body_type": "average", "outfit_colour": "#7A2E3A"},
	{"id": "rtg_parent_1", "age_band": "adult", "sex": "female", "body_type": "slim", "outfit_colour": "#26415E", "hair": "ponytail"},
	{"id": "rtg_parent_2", "age_band": "senior", "sex": "female", "body_type": "average", "outfit_colour": "#5A4632", "hair": "crop"},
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
	node.visibility_range_end = 200.0
	return node

static func unshaded(color: Color, both_sides := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = color
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if both_sides: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# --- the four yard pieces (local -Z is the piece's front: the seats look that way) ---------
static func piece(id: String) -> Node3D:
	return _instance("piece:" + id, func(st: SurfaceTool): _piece_mesh(st, id))

static func _piece_mesh(st: SurfaceTool, id: String):
	match id:
		"play":
			RP._box(st, Vector3(1.8, .14, 1.8), Vector3(0, .07, 0), Color("e2c27a"))
			RP._box(st, Vector3(.7, 1.3, .7), Vector3(-.45, .65, .45), Color("6cb6d9"))
			RP._box(st, Vector3(.8, .08, .8), Vector3(-.45, 1.34, .45), Color("e8724f"))
			RP._box(st, Vector3(.5, .06, 1.7), Vector3(.35, .72, -.25), Color("f2c14e"), Vector3(.62, 0, 0))
			var ball := SphereMesh.new(); ball.radius = .18; ball.height = .36; ball.radial_segments = 10; ball.rings = 5
			RP._part(st, ball, Vector3(.55, .3, .6), Color("e8724f"))
		"seat":
			for x in [-.62, .62]: RP._box(st, Vector3(.08, .44, .42), Vector3(x, .22, 0), DARK)
			RP._box(st, Vector3(1.5, .08, .46), Vector3(0, .46, 0), WOOD)
			RP._box(st, Vector3(1.5, .42, .07), Vector3(0, .74, .22), WOOD)
			RP._box(st, Vector3(.16, .04, .5), Vector3(0, .02, -.55), GOLD)   # an arrow on the ground: the seats look this way
			RP._pennant(st, Vector3(0, .03, -.95), Vector3(-.22, .03, -.72), Vector3(.22, .03, -.72), GOLD)
		"pickup":
			RP._box(st, Vector3(1.5, .9, .6), Vector3(0, .45, 0), WOOD)
			RP._box(st, Vector3(1.6, .06, .7), Vector3(0, .92, 0), CREAM)
			RP._box(st, Vector3(.08, 1.1, .08), Vector3(.62, 1.45, .2), DARK)
			RP._box(st, Vector3(.9, .42, .05), Vector3(.62, 1.9, .2), Color("e8724f"))
		"garden":
			RP._box(st, Vector3(1.7, .4, 1.0), Vector3(0, .2, 0), WOOD)
			RP._box(st, Vector3(1.55, .06, .85), Vector3(0, .41, 0), Color("6b4a2a"))
			var bush := SphereMesh.new(); bush.radius = .34; bush.height = .6; bush.radial_segments = 8; bush.rings = 4
			for x in [-.5, 0.0, .5]: RP._part(st, bush, Vector3(x, .68, 0), Color("5e9a4c"))
			var bloom := SphereMesh.new(); bloom.radius = .09; bloom.height = .18; bloom.radial_segments = 6; bloom.rings = 3
			for p in [Vector3(-.3, .95, .1), Vector3(.25, .98, -.1), Vector3(.62, .9, .15)]: RP._part(st, bloom, p, Color("f59ab5"))

# A kit crate with its kit on top, coloured by kind (the HUD buttons use the same colours).
static func kit(kind: String) -> Node3D:
	var color: Color = KIT_COLORS.get(kind, CREAM)
	return _instance("kit:" + kind, func(st: SurfaceTool):
		RP._box(st, Vector3(.5, .3, .38), Vector3(0, .15, 0), color)
		RP._box(st, Vector3(.52, .04, .4), Vector3(0, .31, 0), color.lightened(.35))
		_icon(st, kind, Vector3(0, .33, 0), .55))

# The kit's icon alone, larger, for a child's speech bubble and the yard toys.
static func icon(kind: String, scale := 1.0) -> Node3D:
	return _instance("icon:%s:%.2f" % [kind, scale], func(st: SurfaceTool): _icon(st, kind, Vector3.ZERO, scale))

static func _icon(st: SurfaceTool, kind: String, at: Vector3, k: float):
	match kind:
		"ball":
			var ball := SphereMesh.new(); ball.radius = .2 * k; ball.height = .4 * k; ball.radial_segments = 12; ball.rings = 6
			RP._part(st, ball, at + Vector3(0, .2 * k, 0), Color("e8724f"))
			RP._tube(st, .205 * k, .05 * k, at + Vector3(0, .2 * k, 0), CREAM)
		"blocks":
			RP._box(st, Vector3.ONE * .2 * k, at + Vector3(-.12 * k, .1 * k, 0), Color("e0564a"))
			RP._box(st, Vector3.ONE * .2 * k, at + Vector3(.12 * k, .1 * k, 0), Color("4f8fe8"))
			RP._box(st, Vector3.ONE * .2 * k, at + Vector3(0, .3 * k, 0), GOLD, Vector3(0, .4, 0))
		"paint":
			for i in 3: RP._tube(st, .07 * k, .16 * k, at + Vector3((-.16 + .16 * i) * k, .08 * k, 0), [Color("e0564a"), GOLD, Color("4f8fe8")][i])
			RP._box(st, Vector3(.04, .42, .04) * k, at + Vector3(.1 * k, .3 * k, .05 * k), WOOD, Vector3(0, 0, -.5))
			RP._box(st, Vector3(.07, .1, .07) * k, at + Vector3(.2 * k, .48 * k, .05 * k), Color("b46bd1"), Vector3(0, 0, -.5))
		"books":
			for i in 3: RP._box(st, Vector3(.42, .08, .3) * k, at + Vector3(0, (.04 + .085 * i) * k, 0), [Color("4fa65a"), Color("e8724f"), Color("4f8fe8")][i], Vector3(0, .25 * i, 0))

# --- the yard frame: ground mat cells, a low fence with the IN gate, the drop pile -------
# ground: Callable(yard-local Vector2) -> world Vector3. Draped so a sloped lawn never swallows it.
static func yard_mat(ground: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := RULES.CELL_M * .5 - .08
	for c in RULES.GRID * RULES.GRID:
		var mid: Vector2 = RULES.cell_local(c)
		var tint := Color("d9cfa8") if (RULES.col_row(c).x + RULES.col_row(c).y) % 2 == 0 else Color("cfc39a")
		_quad(st, ground, mid, Vector2(half, half), .05, tint)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 1.0
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _quad(st: SurfaceTool, ground: Callable, mid: Vector2, half: Vector2, lift: float, color: Color):
	var n := 2
	var pts := []
	for j in n + 1:
		var row := []
		for i in n + 1:
			var at := mid + Vector2(lerpf(-half.x, half.x, float(i) / n), lerpf(-half.y, half.y, float(j) / n))
			row.append(ground.call(at) + Vector3.UP * lift)
		pts.append(row)
	for j in n:
		for i in n:
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_color(color); st.set_normal(Vector3.UP); st.add_vertex(pts[j + k[1]][i + k[0]])

# A picket post for the fence (instanced along the yard edge; the gate stays open).
static func post() -> Node3D:
	return _instance("post", func(st: SurfaceTool):
		RP._box(st, Vector3(.1, .7, .1), Vector3(0, .35, 0), CREAM)
		RP._box(st, Vector3(.12, .06, RULES.CELL_M * .5), Vector3(0, .55, 0), CREAM))

static func gate() -> Node3D:
	var node := _instance("gate", func(st: SurfaceTool):
		for z in [-.95, .95]: RP._box(st, Vector3(.14, 2.4, .14), Vector3(0, 1.2, z), WOOD)
		RP._box(st, Vector3(.1, .5, 2.2), Vector3(0, 2.3, 0), Color("e8724f")))
	RP.caption(node, "IN", Vector3(0, 2.3, 0), 1.2)
	for label in node.get_children(): label.rotation.y += PI * .5
	return node

static func pallet() -> Node3D:
	return _instance("pallet", func(st: SurfaceTool):
		RP._box(st, Vector3(2.4, .14, 1.6), Vector3(0, .07, 0), WOOD)
		for x in [-.9, 0.0, .9]: RP._box(st, Vector3(.14, .1, 1.6), Vector3(x, .19, 0), WOOD.darkened(.2)))

# --- live signals --------------------------------------------------------------------------
# The cells the caregivers can watch, tinted (the sight-line fan, clipped to the yard).
static func cell_tint(ground: Callable, cells: Array, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := RULES.CELL_M * .5 - .14
	for c in cells: _quad(st, ground, RULES.cell_local(int(c)), Vector2(half, half), .09, color)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	mi.material_override = unshaded(Color(color, .5)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# One footstep of the walking path (a flat disc); the beat reveals them one by one.
static func step_dot(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var disc := CylinderMesh.new(); disc.top_radius = .3; disc.bottom_radius = .3; disc.height = .05; disc.radial_segments = 12; disc.rings = 1
	mi.mesh = disc; mi.material_override = unshaded(color, false); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# The garden's quiet ripple: a flat ring that the beat pulses outwards.
static func ripple(color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new(); ring.inner_radius = .9; ring.outer_radius = 1.12; ring.rings = 24; ring.ring_segments = 4
	mi.mesh = ring; mi.material_override = unshaded(Color(color, .8)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, .2, 1)
	return mi

# A hovering cue: an arrow that bobs over a cell (the cursor and Tina's tip).
static func cursor(color: Color) -> Node3D:
	var node := Node3D.new()
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new(); box.size = Vector3(RULES.CELL_M - .2, .06, RULES.CELL_M - .2)
	plate.mesh = box; plate.material_override = unshaded(Color(color, .45)); plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(plate); plate.position.y = .1
	return node

static func tip_arrow() -> Node3D:
	var node := _instance("tip_arrow", func(st: SurfaceTool):
		RP._box(st, Vector3(.18, .55, .18), Vector3(0, .55, 0), GOLD)
		RP._pennant(st, Vector3(0, 0, 0), Vector3(-.32, .3, 0), Vector3(.32, .3, 0), GOLD)
		RP._pennant(st, Vector3(0, 0, 0), Vector3(0, .3, -.32), Vector3(0, .3, .32), GOLD))
	return node

# Short billboard hint over a signal ("Turn the seats toward play").
static func hint(text: String, color: Color) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = 64; l.pixel_size = .0095
	var light := color.get_luminance() > .6
	l.modulate = color if light else Color("fff6e4"); l.outline_size = 14 if light else 18; l.outline_modulate = DARK if light else color.darkened(.25)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = false
	return l

# A child's speech bubble: a white disc with the kit itself inside it, drawn over the scene (a picture, not a word),
# the same little 3D kit as the crates on the cargo deck. The icon turns slowly so it reads as an object.
static var _bubble_icon_mat: StandardMaterial3D
static func bubble(kind: String) -> Node3D:
	var node := Node3D.new(); node.name = "Bubble"
	var disc := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = .5; s.height = 1.0; s.radial_segments = 18; s.rings = 9
	var white := unshaded(Color("fffaf0")); white.no_depth_test = true; white.render_priority = 1
	disc.mesh = s; disc.material_override = white; disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(disc); disc.scale = Vector3(1.0, .82, 1.0)
	var ring := MeshInstance3D.new()
	var rs := SphereMesh.new(); rs.radius = .56; rs.height = 1.12; rs.radial_segments = 18; rs.rings = 9
	var edge := unshaded(KIT_COLORS.get(kind, DARK)); edge.no_depth_test = true; edge.render_priority = 0
	ring.mesh = rs; ring.material_override = edge; ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring); ring.scale = Vector3(1.0, .82, 1.0)
	if _bubble_icon_mat == null:
		_bubble_icon_mat = StandardMaterial3D.new(); _bubble_icon_mat.vertex_color_use_as_albedo = true
		_bubble_icon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _bubble_icon_mat.no_depth_test = true; _bubble_icon_mat.render_priority = 2
	var art := icon(kind, 1.5); art.name = "Icon"; art.material_override = _bubble_icon_mat
	node.add_child(art); art.position = Vector3(0, -.24, 0)
	art.set_meta("spin", true)
	return node

static func flyer() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := BoxMesh.new(); q.size = Vector3(.3, .02, .42)
	mi.mesh = q; mi.material_override = unshaded(Color("fff1c9")); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# The wave beat's spot: a soft gold ring on the pavement.
static func wave_ring() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new(); ring.inner_radius = RULES.WAVE_ZONE_M * .55; ring.outer_radius = RULES.WAVE_ZONE_M * .55 + .25; ring.rings = 32; ring.ring_segments = 4
	mi.mesh = ring; mi.material_override = unshaded(Color(GOLD, .7)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, .15, 1)
	return mi

# Tina's cargo bike, parked: the same bike model and cargo box the rider gets.
static func cargo_bike() -> Node3D:
	var node := Node3D.new(); node.name = "LoanCargoBike"
	var path := "res://assets/v2/vehicles/bike.glb"
	if ResourceLoader.exists(path): node.add_child(load(path).instantiate())
	node.add_child(_instance("cargo_box", func(st: SurfaceTool):
		var c := Color("9b7551")
		RP._box(st, Vector3(.65, .08, .55), Vector3(0, .9, -.75), c)
		for x in [-.32, .32]: RP._box(st, Vector3(.035, .3, .55), Vector3(x, 1.05, -.75), c)
		for z in [-1.02, -.48]: RP._box(st, Vector3(.65, .3, .035), Vector3(0, 1.05, z), c)))
	return node

# The kit stack for the cargo deck: KITS crates, two by three, each a child that can fall.
static func stack(kinds: Array) -> Node3D:
	var node := Node3D.new(); node.name = "KitStack"
	for i in kinds.size():
		var crate := kit(str(kinds[i]))
		crate.scale = Vector3.ONE * .6
		crate.position = Vector3((-.15 if i % 2 == 0 else .15), .2 * (i / 2), 0)
		crate.rotation.y = .12 * float(i % 3 - 1)
		node.add_child(crate)
	return node

# --- feedback --------------------------------------------------------------------------------
static func pop_text(parent: Node, at: Vector3, text: String, color: Color, size := 60) -> Label3D:
	var label := Label3D.new(); label.text = text; label.font_size = size; label.pixel_size = .006
	label.modulate = color; label.outline_size = 12; label.outline_modulate = DARK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; label.no_depth_test = true; label.fixed_size = false
	parent.add_child(label); label.global_position = at
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "global_position", at + Vector3.UP * 1.1, 1.1).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 1.1).set_delay(.4)
	tween.chain().tween_callback(label.queue_free)
	return label

# A short burst of paper (CPU particles: Compatibility, web and phones), freed after.
static func confetti(parent: Node, at: Vector3, amount := 60) -> CPUParticles3D:
	var burst := CPUParticles3D.new(); burst.one_shot = true; burst.amount = amount; burst.lifetime = 2.4; burst.explosiveness = .92
	var quad := QuadMesh.new(); quad.size = Vector2(.12, .08)
	var paper := StandardMaterial3D.new(); paper.vertex_color_use_as_albedo = true; paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paper; burst.mesh = quad
	burst.direction = Vector3.UP; burst.spread = 55.0; burst.initial_velocity_min = 4.0; burst.initial_velocity_max = 7.5
	burst.gravity = Vector3(0, -5.5, 0); burst.angular_velocity_min = -360; burst.angular_velocity_max = 360; burst.damping_min = 1.2; burst.damping_max = 2.0
	var ramp := Gradient.new(); ramp.offsets = PackedFloat32Array([0, .33, .66, 1])
	ramp.colors = PackedColorArray([KIT_COLORS.ball, KIT_COLORS.blocks, KIT_COLORS.paint, GOLD])
	burst.color_initial_ramp = ramp
	parent.add_child(burst); burst.global_position = at; burst.emitting = true
	parent.get_tree().create_timer(3.0).timeout.connect(burst.queue_free)
	return burst

# A hop of joy (or a bored shuffle when `happy` is false) on a person node.
static func hop(node: Node3D, happy := true):
	if not is_instance_valid(node): return
	var base := node.position
	var tween := node.create_tween()
	if happy:
		tween.tween_property(node, "position", base + Vector3.UP * .45, .16).set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "position", base, .2).set_ease(Tween.EASE_IN)
	else:
		var yaw := node.rotation.y
		for d in [.35, -.35, .2, 0.0]: tween.tween_property(node, "rotation:y", yaw + d, .12)
