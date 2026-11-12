extends RefCounted
# A Greenville Welcome props: cached vertex-coloured primitives (content/ride_props.gd helpers), the
# existing e-bike and trolley models, thought bubbles, candidate beacons, pennants and the low festival
# stages (the only props with collision: small boxes on open lawn, spawned at runtime and freed with
# the beat; nothing touches the cached city).
const RP = preload("res://content/ride_props.gd")
const CREAM := Color("f4e6bd")
const DARK := Color("253f40")
const GREEN := Color("5fc46a")
const RED := Color("e0564a")
const GOLD := Color("f2c14e")
const CORAL := Color("e8724f")
const SKY := Color("6cb6d9")
const PENNANT_COLORS := [Color("4f9d55"), Color("3a78c9"), Color("e8724f"), Color("f2c14e"), Color("8a5cc2")]
const BUSKER_ROW := {"id": "gw_busker", "age_band": "young_adult", "sex": "male", "body_type": "slim", "outfit_style": "casual", "outfit_colour": "#3D6E4E"}
const VENDOR_ROW := {"id": "gw_vendor", "age_band": "adult", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#C8483C", "hair": "ponytail"}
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
	return node

static func unshaded(color: Color, both_sides := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = color
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if both_sides: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func label(text: String, color: Color, size := 64, pixel := .0085) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = size; l.pixel_size = pixel
	var light := color.get_luminance() > .6
	l.modulate = color if light else Color("fff6e4"); l.outline_size = 14 if light else 18; l.outline_modulate = DARK if light else color.darkened(.25)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l

# A thought bubble over a wandering delegate: a white cloud with a short word, and two small puffs
# trailing down to the head. Drawn over the scene so it reads at a distance.
static func thought(text: String, accent: Color) -> Node3D:
	var node := Node3D.new(); node.name = "Thought"
	var white := unshaded(Color("fffaf0")); white.no_depth_test = true; white.render_priority = 1
	var rim := unshaded(accent); rim.no_depth_test = true; rim.render_priority = 0
	for puff in [[Vector3(0, 0, 0), Vector3(1.25, .62, .2)], [Vector3(-.15, -.62, 0), Vector3(.16, .16, .16)], [Vector3(-.28, -.88, 0), Vector3(.09, .09, .09)]]:
		for layer in [[rim, 1.08], [white, 1.0]]:
			var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = .5; s.height = 1.0; s.radial_segments = 16; s.rings = 8
			mi.mesh = s; mi.material_override = layer[0]; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi); mi.position = puff[0]; mi.scale = (puff[1] as Vector3) * float(layer[1])
	var l := Label3D.new(); l.text = text; l.font_size = 46; l.pixel_size = .0075; l.modulate = DARK; l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.render_priority = 3
	node.add_child(l); l.position = Vector3(0, 0, 0)
	return node

# A question's speech bubble: the question in a cream panel over the asker (Label3D with an outline panel look).
static func speech(text: String) -> Label3D:
	var l := label(text, CREAM, 42, .0062)
	l.width = 560.0; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

# A lit landmark candidate: a labelled pin on a tall leader line, drawn over trees and buildings so every
# choice reads at a distance; the one aimed at grows and turns white-rimmed (see light()).
static func _overlay(color: Color, priority := 1) -> StandardMaterial3D:
	var m := unshaded(color); m.no_depth_test = true; m.render_priority = priority
	return m

static func beacon(name_: String) -> Node3D:
	var node := Node3D.new(); node.name = "Candidate"
	var beam := MeshInstance3D.new(); beam.name = "Beam"
	var c := CylinderMesh.new(); c.top_radius = .09; c.bottom_radius = .09; c.height = 7.0; c.radial_segments = 8; c.rings = 1
	beam.mesh = c; beam.material_override = _overlay(Color(GOLD, .75)); beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(beam); beam.position = Vector3(0, 3.5, 0)
	var ring := MeshInstance3D.new(); ring.name = "Ring"
	var t := TorusMesh.new(); t.inner_radius = 1.6; t.outer_radius = 2.0; t.rings = 24; t.ring_segments = 4
	ring.mesh = t; ring.material_override = _overlay(Color(GOLD, .85)); ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ring); ring.scale = Vector3(1, .15, 1); ring.position = Vector3(0, .15, 0)
	# The pin and its name keep one size on screen at any distance (fixed_size), so a far landmark reads as well as a near one.
	var pin := Node3D.new(); pin.name = "Pin"; node.add_child(pin); pin.position = Vector3(0, 7.6, 0)
	var head := Label3D.new(); head.name = "Head"; head.text = "●"; head.font_size = 120; head.pixel_size = .0011; head.fixed_size = true
	head.modulate = GOLD; head.outline_size = 22; head.outline_modulate = DARK
	head.billboard = BaseMaterial3D.BILLBOARD_ENABLED; head.no_depth_test = true; head.render_priority = 3
	pin.add_child(head)
	var mark := Label3D.new(); mark.text = "?"; mark.font_size = 64; mark.pixel_size = .0011; mark.fixed_size = true; mark.modulate = DARK; mark.outline_size = 0
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED; mark.no_depth_test = true; mark.render_priority = 4
	pin.add_child(mark)
	var tag := label(name_, CREAM, 44, .0008); tag.name = "Tag"; tag.fixed_size = true; tag.render_priority = 4
	tag.offset = Vector2(0, 110)
	pin.add_child(tag)
	return node

static func light(node: Node3D, aimed: bool, state := ""):
	if not is_instance_valid(node): return
	var beam: MeshInstance3D = node.get_node("Beam"); var ring: MeshInstance3D = node.get_node("Ring")
	var pin: Node3D = node.get_node("Pin"); var tag: Label3D = pin.get_node("Tag"); var head: Label3D = pin.get_node("Head")
	var col := RED if state == "wrong" else (GREEN if state == "right" else GOLD)
	(beam.material_override as StandardMaterial3D).albedo_color = Color(col, 1.0 if aimed else .6)
	(ring.material_override as StandardMaterial3D).albedo_color = Color(col, 1.0 if aimed else .7)
	head.modulate = col
	head.outline_modulate = Color("ffffff") if aimed else DARK
	pin.scale = Vector3.ONE * (1.45 if aimed else 1.0)
	tag.modulate = Color("ffffff") if aimed else CREAM
	tag.scale = Vector3.ONE * (1.3 if aimed else 1.0)

# One tour pennant: a big, saturated triangle on a stick with a dark outline, unshaded so it reads
# against sky, foliage and grass in any light.
static var _flag_material: StandardMaterial3D
static func pennant(i: int) -> Node3D:
	var color: Color = PENNANT_COLORS[i % PENNANT_COLORS.size()]
	if _flag_material == null:
		_flag_material = StandardMaterial3D.new(); _flag_material.vertex_color_use_as_albedo = true
		_flag_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _flag_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := _instance("pennant_%d" % i, func(st: SurfaceTool):
		RP._tube(st, .035, 1.0, Vector3(0, -.15, 0), CREAM)
		RP._pennant(st, Vector3(0, .42, 0), Vector3(0, -.12, 0), Vector3(.98, .15, 0), DARK)   # the outline, in the middle
		for z in [-.025, .025]: RP._pennant(st, Vector3(.03, .34, z), Vector3(.03, -.04, z), Vector3(.82, .15, z), color.lightened(.1)))
	node.material_override = _flag_material
	return node

# A short ribbon trailing a flying pennant (a few fading squares the beat moves along its recent path).
static func ribbon(i: int) -> Array:
	var color: Color = PENNANT_COLORS[i % PENNANT_COLORS.size()]
	var out: Array = []
	for k in 5:
		var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(.32, .32) * (1.0 - k * .15)
		var m := unshaded(Color(color, .8 - k * .14)); m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mi.mesh = q; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out

# Where a pennant will come down: a ring in its colour on the grass.
static func landing_ring(i: int) -> MeshInstance3D:
	var color: Color = PENNANT_COLORS[i % PENNANT_COLORS.size()]
	var mi := MeshInstance3D.new(); mi.name = "Landing"
	var t := TorusMesh.new(); t.inner_radius = .9; t.outer_radius = 1.15; t.rings = 24; t.ring_segments = 4
	mi.mesh = t; mi.material_override = unshaded(Color(color, .85)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, .2, 1)
	return mi

# A dashed drop line under a flying pennant, so its height over the lawn reads at a glance.
static func drop_line() -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = "DropLine"
	var c := CylinderMesh.new(); c.top_radius = .03; c.bottom_radius = .03; c.height = 1.0; c.radial_segments = 6; c.rings = 1
	mi.mesh = c; mi.material_override = unshaded(Color(CREAM, .55)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func shadow_disc() -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = "Shadow"
	var c := CylinderMesh.new(); c.top_radius = .55; c.bottom_radius = .55; c.height = .02; c.radial_segments = 16; c.rings = 1
	mi.mesh = c; mi.material_override = unshaded(Color(DARK, .35)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# A low festival stage: a timber deck on trestles with bunting, and a box collider (the rider can climb it).
static func stage(height: float, size: Vector2) -> StaticBody3D:
	var body := StaticBody3D.new(); body.name = "FestivalStage"
	var shape := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(size.x, height, size.y)
	shape.shape = box; shape.position = Vector3(0, height * .5, 0); body.add_child(shape)
	body.add_child(_instance("stage_%.2f_%.1f_%.1f" % [height, size.x, size.y], func(st: SurfaceTool):
		RP._box(st, Vector3(size.x, .14, size.y), Vector3(0, height - .07, 0), Color("b9874f"))
		for x in [-1, 1]:
			for z in [-1, 1]: RP._box(st, Vector3(.14, height - .14, .14), Vector3(x * (size.x * .5 - .12), (height - .14) * .5, z * (size.y * .5 - .12)), Color("6d4c33"))
		RP._box(st, Vector3(size.x, .5, .05), Vector3(0, height * .5, size.y * .5 - .05), Color("2f6f9e"))
		for k in 5:   # bunting along the front edge
			var x0 := -size.x * .5 + size.x * float(k) / 5.0
			RP._pennant(st, Vector3(x0, height - .16, size.y * .5 + .01), Vector3(x0 + size.x / 5.0, height - .16, size.y * .5 + .01), Vector3(x0 + size.x / 10.0, height - .52, size.y * .5 + .01), [CORAL, GOLD, SKY][k % 3])))
	return body

static func ice_cream_cart() -> Node3D:
	return _instance("ice_cream_cart", func(st: SurfaceTool):
		RP._box(st, Vector3(1.5, .9, .8), Vector3(0, .75, 0), Color("f7f1e3"))
		RP._box(st, Vector3(1.52, .18, .82), Vector3(0, .4, 0), Color("e8724f"))
		for x in [-.55, .55]: RP._tube(st, .22, .08, Vector3(x, .22, .42), DARK, Vector3(PI / 2, 0, 0))
		RP._tube(st, .03, 1.2, Vector3(-.6, 1.8, 0), CREAM)
		for k in 6:   # the striped umbrella
			var a := TAU * k / 6.0
			RP._pennant(st, Vector3(-.6, 2.45, 0), Vector3(-.6 + cos(a) * .9, 2.1, sin(a) * .9), Vector3(-.6 + cos(a + TAU / 6.0) * .9, 2.1, sin(a + TAU / 6.0) * .9), [Color("f2a7b5"), CREAM][k % 2])
		for k in 3: RP._tube(st, .09, .14, Vector3(.25 + k * .2, 1.27, 0), [Color("f2a7b5"), Color("f4e6bd"), Color("8a5a3c")][k]))

static func fiddle() -> Node3D:
	return _instance("fiddle", func(st: SurfaceTool):
		RP._box(st, Vector3(.2, .32, .06), Vector3.ZERO, Color("8a4a24"))
		RP._box(st, Vector3(.04, .26, .03), Vector3(0, .28, 0), DARK))

static func ducks() -> Node3D:
	return _instance("ducks", func(st: SurfaceTool):
		for d in [Vector3(0, 0, 0), Vector3(.9, 0, .5), Vector3(-.7, 0, .6)]:
			RP._box(st, Vector3(.42, .2, .24), d + Vector3(0, .12, 0), Color("8a6a3c"))
			RP._box(st, Vector3(.16, .16, .14), d + Vector3(.22, .3, 0), Color("2f6e4e"))
			RP._box(st, Vector3(.1, .04, .08), d + Vector3(.33, .28, 0), GOLD))

# The photographer's spot on the pavement: a cream ring with a little camera mark.
static func spot_ring(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = "Spot"
	var t := TorusMesh.new(); t.inner_radius = radius - .18; t.outer_radius = radius; t.rings = 28; t.ring_segments = 4
	mi.mesh = t; mi.material_override = unshaded(Color(GOLD, .85)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, .2, 1)
	return mi

# A phone in a delegate's hand (put away when asked).
static func phone() -> Node3D:
	return _instance("phone", func(st: SurfaceTool): RP._box(st, Vector3(.09, .16, .02), Vector3.ZERO, Color("1c1c22")))

# Shannon's e-bike, parked: the same model the rider gets.
static func ebike() -> Node3D:
	var node := Node3D.new(); node.name = "LoanEbike"
	var path := "res://assets/v2/vehicles/ebike.glb"
	if ResourceLoader.exists(path): node.add_child(load(path).instantiate())
	return node

# The welcome bags: six tote bags in the tour's colours (a pile on the steps, or a stack on the rack).
static func bags(count: int) -> Node3D:
	var node := Node3D.new(); node.name = "WelcomeBags"
	for i in count:
		var bag := _instance("bag_%d" % (i % 3), func(st: SurfaceTool):
			var c: Color = [CORAL, SKY, GOLD][i % 3]
			RP._box(st, Vector3(.34, .38, .14), Vector3(0, .19, 0), c)
			RP._box(st, Vector3(.24, .04, .02), Vector3(0, .43, .05), DARK)
			RP._box(st, Vector3(.24, .04, .02), Vector3(0, .43, -.05), DARK)
			RP._box(st, Vector3(.2, .12, .005), Vector3(0, .22, .072), CREAM))
		node.add_child(bag)
		bag.position = Vector3((i % 3 - 1) * .36, (i / 3) * .4, 0)
		bag.rotation.y = .15 * float(i % 3 - 1)
	return node

# The delegates' trolley: the game's Greenlink heritage trolley model, parked (no collision).
static func trolley() -> Node3D:
	var node := Node3D.new(); node.name = "WelcomeTrolley"
	var path := "res://assets/v2/vehicles/trolley.glb"
	if ResourceLoader.exists(path): node.add_child(load(path).instantiate())
	return node

static func arrow() -> Node3D:
	return _instance("gw_arrow", func(st: SurfaceTool):
		RP._pennant(st, Vector3(-.45, .6, 0), Vector3(.45, .6, 0), Vector3(0, 0, 0), GOLD)
		RP._box(st, Vector3(.3, .5, .05), Vector3(0, .85, 0), GOLD))

# --- feedback ------------------------------------------------------------------------------------
static func pop_text(parent: Node, at: Vector3, text: String, color: Color, size := 60) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = size; l.pixel_size = .006
	l.modulate = color; l.outline_size = 12; l.outline_modulate = DARK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = false
	parent.add_child(l); l.global_position = at
	var tween := l.create_tween().set_parallel()
	tween.tween_property(l, "global_position", at + Vector3.UP * 1.1, 1.1).set_ease(Tween.EASE_OUT)
	tween.tween_property(l, "modulate:a", 0.0, 1.1).set_delay(.5)
	tween.chain().tween_callback(l.queue_free)
	return l

static func confetti(parent: Node, at: Vector3, amount := 60) -> CPUParticles3D:
	var burst := CPUParticles3D.new(); burst.one_shot = true; burst.amount = amount; burst.lifetime = 2.4; burst.explosiveness = .92
	var quad := QuadMesh.new(); quad.size = Vector2(.12, .08)
	var paper := StandardMaterial3D.new(); paper.vertex_color_use_as_albedo = true; paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paper; burst.mesh = quad
	burst.direction = Vector3.UP; burst.spread = 55.0; burst.initial_velocity_min = 4.0; burst.initial_velocity_max = 7.5
	burst.gravity = Vector3(0, -5.5, 0); burst.angular_velocity_min = -360; burst.angular_velocity_max = 360; burst.damping_min = 1.2; burst.damping_max = 2.0
	var ramp := Gradient.new(); ramp.offsets = PackedFloat32Array([0, .33, .66, 1])
	ramp.colors = PackedColorArray([CORAL, SKY, GREEN, GOLD])
	burst.color_initial_ramp = ramp
	parent.add_child(burst); burst.global_position = at; burst.emitting = true
	parent.get_tree().create_timer(3.0).timeout.connect(burst.queue_free)
	return burst

static func hop(node: Node3D):
	if not is_instance_valid(node): return
	var base := node.position
	var tween := node.create_tween()
	tween.tween_property(node, "position", base + Vector3.UP * .4, .16).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "position", base, .2).set_ease(Tween.EASE_IN)
