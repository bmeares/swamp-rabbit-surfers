extends Node3D
## Small bursts, pooled and drawn as two MultiMeshes: no particle systems, nothing to compile in the middle of a game.
const KIT := preload("res://games/kit.gd")
const MAX := 420
var _p := []     # [pos, vel, life, total, size, color, gravity, drag, kind]
var _balls: MultiMesh
var _bits: MultiMesh
var _words := []
var calm := false

func _ready():
	calm = preload("res://player/feel_prefs.gd").reduce_motion()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var soft := StandardMaterial3D.new()
	soft.vertex_color_use_as_albedo = true
	soft.vertex_color_is_srgb = true
	soft.roughness = 1.0
	soft.emission_enabled = true
	soft.emission = Color(.12, .12, .11)
	var s := SphereMesh.new()
	s.radius = .5; s.height = 1; s.radial_segments = 10; s.rings = 5
	var q := BoxMesh.new()
	q.size = Vector3(1, .12, .65)
	_balls = _layer(s, soft)
	_bits = _layer(q, soft)

func _layer(m: Mesh, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.custom_aabb = AABB(Vector3.ONE * -500, Vector3.ONE * 1000)
	add_child(n)
	return mm

func _add(at: Vector3, v: Vector3, life: float, size: float, c: Color, g := 0.0, drag := 3.0, kind := 0):
	if _p.size() >= MAX: _p.pop_front()
	_p.append([at, v, life, life, size, c, g, drag, kind])

func puff(at: Vector3, n := 6, c := Color("f6ead2"), size := .3):
	for i in n:
		var a := TAU * randf()
		_add(at + Vector3.UP * .1, Vector3(cos(a), .5 + randf() * .5, sin(a)) * randf_range(1.2, 2.6), randf_range(.3, .5), size * randf_range(.7, 1.2), c, -1.0, 4.0)
func burst(at: Vector3, c: Color, n := 14, speed := 6.0, size := .22):
	for i in n:
		var d := Vector3(randfn(0, 1), absf(randfn(0, 1)) + .2, randfn(0, 1)).normalized()
		_add(at, d * speed * randf_range(.5, 1.1), randf_range(.35, .7), size * randf_range(.6, 1.2), c.lightened(randf() * .25), 9.0, 1.5)
func splash(at: Vector3, n := 18):
	for i in n:
		var a := TAU * randf()
		_add(at, Vector3(cos(a) * 2.2, randf_range(3, 7), sin(a) * 2.2) * randf_range(.6, 1), randf_range(.5, .8), randf_range(.12, .3), Color("dff3ee"), 14.0, .5)
func confetti(at: Vector3, n := 60, wide := 4.0):
	if calm: n /= 3
	for i in n:
		_add(at + Vector3(randfn(0, wide * .3), 0, randfn(0, wide * .3)), Vector3(randfn(0, 2.4), randf_range(4, 9), randfn(0, 2.4)), randf_range(1.6, 2.8), .2,
			[KIT.RUST, KIT.HONEY, KIT.TEAL, KIT.PAPER, KIT.TEAM[0], Color("e58aa8")].pick_random(), 5.0, 1.2, 1)
func trail(at: Vector3, c: Color, size := .25): _add(at + Vector3(randfn(0, .05), 0, randfn(0, .05)), Vector3(0, .3, 0), .4, size, c, 0.0, 2.0)

## A word that pops up in the world: "GOAL!", "+3".
func word(text: String, at: Vector3, c := KIT.GOLD, px := 72, secs := 1.0):
	var l := Label3D.new()
	l.text = text
	l.font = KIT.display(800)
	l.font_size = px
	l.outline_size = int(px * .3)
	l.modulate = c
	l.outline_modulate = KIT.INK
	l.pixel_size = .009
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	add_child(l)
	l.global_position = at
	_words.append([l, 0.0, secs, at])

func _process(dt: float):
	dt = minf(dt, .05)
	for w in _words.duplicate():
		w[1] += dt
		var k: float = w[1] / w[2]
		if k >= 1:
			w[0].queue_free()
			_words.erase(w)
			continue
		var pop := 1.0 if calm else ease(minf(k * 6, 1), -2.0) + sin(minf(k * 6, 1) * PI) * .35
		w[0].scale = Vector3.ONE * maxf(.01, pop)
		w[0].global_position = w[3] + Vector3.UP * k * .9
		w[0].modulate.a = clampf((1 - k) * 4, 0, 1)
		w[0].outline_modulate.a = w[0].modulate.a
	var b := 0
	var q := 0
	var keep := []
	for p in _p:
		p[2] -= dt
		if p[2] <= 0: continue
		p[1].y -= p[6] * dt
		p[1] *= maxf(0, 1 - p[7] * dt)
		p[0] += p[1] * dt
		keep.append(p)
		var k: float = p[2] / p[3]
		var s: float = p[4] * (sin(minf(1, (1 - k) * 6) * PI * .5) * minf(1, k * 2.2))
		if p[8] == 0:
			_balls.set_instance_transform(b, Transform3D(Basis().scaled(Vector3.ONE * s), p[0]))
			_balls.set_instance_color(b, p[5])
			b += 1
		else:
			_bits.set_instance_transform(q, Transform3D(Basis.from_euler(Vector3(p[2] * 7 + p[4] * 40, p[2] * 5, p[2] * 9)).scaled(Vector3.ONE * p[4]), p[0]))
			_bits.set_instance_color(q, p[5])
			q += 1
	_p = keep
	_balls.visible_instance_count = b
	_bits.visible_instance_count = q
