extends RefCounted
# Little bursts for things that went well: stars from a wheel stand, hearts from a dog, drops off a saddle, dust, soil.
const STAR := 0
const HEART := 1
const DROP := 2
const DOT := 3
static var _paper := {}

static func _material(shape: int) -> ShaderMaterial:
	if not _paper.has(shape):
		var m := ShaderMaterial.new()
		m.shader = preload("res://content/handwork/fx.gdshader")
		m.set_shader_parameter("shape", shape)
		_paper[shape] = m
	return _paper[shape]

static func burst(parent: Node, at: Vector3, shape: int, colors: Array, amount := 10, speed := 1.8, size := .11, fall := -2.4, secs := .9):
	var b := CPUParticles3D.new()
	b.one_shot = true
	b.amount = amount
	b.lifetime = secs
	b.explosiveness = .9
	b.lifetime_randomness = .35
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	b.mesh = quad
	b.material_override = _material(shape)
	b.direction = Vector3.UP
	b.spread = 62.0
	b.initial_velocity_min = speed * .6
	b.initial_velocity_max = speed * 1.2
	b.gravity = Vector3(0, fall, 0)
	b.damping_min = 1.2
	b.damping_max = 2.2
	b.scale_amount_min = .7
	b.scale_amount_max = 1.25
	var life := Curve.new()
	life.add_point(Vector2(0, .3)); life.add_point(Vector2(.15, 1.0)); life.add_point(Vector2(.7, .9)); life.add_point(Vector2(1, 0))
	b.scale_amount_curve = life
	var ramp := Gradient.new()
	var stops := PackedFloat32Array(); var tints := PackedColorArray()
	for i in colors.size(): stops.append(i / maxf(1.0, colors.size() - 1.0)); tints.append(Color(colors[i]))
	ramp.offsets = stops; ramp.colors = tints
	b.color_initial_ramp = ramp
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(b)
	b.global_position = at
	b.emitting = true
	b.finished.connect(b.queue_free)

static func stars(parent: Node, at: Vector3): burst(parent, at, STAR, ["ffd15c", "fff4d6", "f6a24a"], 11, 2.1, .12)
static func hearts(parent: Node, at: Vector3, amount := 6): burst(parent, at, HEART, ["ea6a78", "f49aa0", "ffd9d2"], amount, 1.15, .17, .5, 1.4)
static func drops(parent: Node, at: Vector3, amount := 12): burst(parent, at, DROP, ["bfe6f2", "8ccbe0"], amount, 2.2, .07, -7.0, .7)
static func dust(parent: Node, at: Vector3): burst(parent, at, DOT, ["d9c9a6", "efe3c6"], 7, .8, .12, -.4, .7)
static func soil(parent: Node, at: Vector3): burst(parent, at, DOT, ["6b4a30", "8a6440", "4c3524"], 14, 1.7, .07, -6.5, .7)
