extends Node3D
## What you see of a kart: the toy itself, wheels that turn, the driver who holds on, sparks and flames. Looks only, every picture.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const SPARK := [Color("8fd3ff"), Color("ffc24a"), Color("ff7fb2")]
const HUB := Vector3(0, .73, -.23)
const RIM := .2
const SEAT := Vector3(0, .38, .27)
const BIG := 1.22                       # avatars are this much larger than their skeleton
var kart: Node3D
var guest: Node3D                       # avatar.gd
var model: Node3D
var wheels := {}
var wheel: Node3D                       # the one in the hands
var umbrella: Node3D
var _slip := 0.0
var _roll := 0.0
var _squash := 0.0
var _sv := 0.0
var _turn := 0.0
var _up := Vector3.UP
var _flip := 0.0
var _spin := 0.0
var _was_ground := true
var _spit := 0.0
var _cheer := 0.0
var layer := 1
var near := true                        # somebody is close enough to see the small things

func build(k: Node3D, a: Node3D):
	kart = k; guest = a
	var tint: Color = k.seat.color()
	model = KIT.own(self, "kart_%d" % (k.seat.kart % 6 + 1), Vector3.ZERO, 0.0, 1.0, tint)
	if model == null: model = stand_in(tint)
	for n in ["fl", "fr", "rl", "rr"]: wheels[n] = model.get_node("wheel_" + n)
	wheel = model.get_node("steering")
	a.frozen = true
	a.clip = "sit"
	a.ring.visible = false
	a.collision_layer = 0; a.collision_mask = 0
	a.get_parent().remove_child(a)
	model.add_child(a)
	a.position = SEAT + Vector3(0, -.58 * BIG, 0)
	a.rotation = Vector3.ZERO
	a.body.rotation = Vector3.ZERO
	a.tag.position.y = 2.35
	a.tag.visibility_range_end = 45
	a.tag.visibility_range_begin = 7.5
	a.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	umbrella = _umbrella()
	umbrella.visible = false
	for m: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false): if m != a.tag: m.visibility_range_end = 150
	for n in wheels: wheels[n].visibility_range_end = 80 * k.race.land.thrift
	for m: GeometryInstance3D in a.find_children("glasses*", "GeometryInstance3D", true, false) + a.find_children("hair_under*", "GeometryInstance3D", true, false): m.visibility_range_end = 25
	# one plain body throws the shadow for kart and driver
	for m: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	KIT.put(model, _shade(), Vector3.ZERO, CLAY.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_hold(0.0)

func on_layer(l: int):
	layer = l
	for m: VisualInstance3D in find_children("*", "VisualInstance3D", true, false): if m != guest.tag: m.layers = l

func _hold(turn: float):
	var b := Basis(Vector3(0, .62, .78).normalized(), -turn)
	for q in [["hand_l", 1.0], ["hand_r", -1.0]]:
		var on := HUB + b * (Vector3(q[1] * .97, .12, -.1) * RIM)
		guest.reach(q[0], _to_guest(on + Vector3(0, .03, .03)), 1.0)
	guest.reach("foot_l", _to_guest(Vector3(.17, .27, -.55)))
	guest.reach("foot_r", _to_guest(Vector3(-.17, .27, -.55)))
	wheel.basis = b
func _to_guest(p: Vector3) -> Vector3: return (p - SEAT - Vector3(0, -.58 * BIG, 0)) / BIG

func frame(dt: float, fx: Node, calm: bool):
	var k := kart
	var w = k.track.ways[k.way]
	# lie on the road
	var j: int = w.idx(k.i + 1)
	var up := Vector3.UP
	if k.on_ground:
		var r: Vector3 = w.r[k.i]
		var f: Vector3 = w.f[k.i]
		var grade: float = clampf(k.climb / maxf(4.0, absf(k.v)), -.35, .35) if absf(k.v) > 4 else (w.p[j].y - w.p[k.i].y) / w.step
		up = (Vector3.UP - r * lerpf(w.tilt[k.i], w.tilt[j], k.t) - f * grade).normalized()
	else: up = (Vector3.UP - k.dir() * clampf(k.vy * .035, -.25, .3)).normalized()
	_up = _up.slerp(up, 1 - exp(-14 * dt)) if _up.distance_to(up) > .0001 else up
	var local: Vector3 = Basis(Vector3.UP, -k.yaw) * _up
	var tilt := Basis(Quaternion(Vector3.UP, local)) if local.distance_to(Vector3.UP) > .0001 else Basis()
	_slip = lerpf(_slip, -k.drift * (.36 + .16 * k.steer * k.drift) - (k.steer * .07 if k.drift == 0 else 0.0), 1 - exp(-11 * dt))
	_roll = lerpf(_roll, clampf(k.rate * k.v * .0022, -.13, .13), 1 - exp(-9 * dt))
	if k.spin > 0: _spin += dt * TAU * 2.0
	else: _spin = 0.0 if _spin <= 0 else lerp_angle(wrapf(_spin, -PI, PI), 0.0, 1 - exp(-14 * dt))
	_flip = move_toward(_flip, 0, dt * 1.9)
	# squash
	if k.on_ground and not _was_ground: _sv = -3.2 if k.landed > 0 else -1.8
	elif not k.on_ground and _was_ground: _sv = 2.0
	_was_ground = k.on_ground
	_sv += (-_squash * 300.0 - _sv * 16.0) * dt
	_squash = clampf(_squash + _sv * dt, -.22, .2)
	basis = tilt * Basis(Vector3.UP, _slip + _spin + (0.0 if calm else _flip * TAU))
	var idle := sin(Time.get_ticks_msec() * .045) * .006 * (1.0 - clampf(absf(k.v) / 10.0, 0, 1))
	model.position.y = idle
	model.rotation = Vector3(.05 if k.boost > 0 and not calm else 0.0, 0, _roll)
	model.scale = Vector3(1 - _squash * .5, 1 + _squash, 1 - _squash * .5)
	# wheels and driver
	if near:
		_turn = wrapf(_turn - k.v * dt / .27, -PI, PI)
		var front := Basis(Vector3.UP, -(k.steer * .45 if k.drift == 0 else -k.drift * .25 + k.steer * .2))
		var roll := Basis(Vector3.RIGHT, _turn)
		wheels.fl.basis = front * roll; wheels.fr.basis = front * roll
		wheels.rl.basis = roll; wheels.rr.basis = roll
		_cheer = maxf(0, _cheer - dt)
		if _cheer <= 0: _hold(k.steer * 1.15)
		var lean: float = clampf(k.rate * .1, -.26, .26)
		guest.hands.bend = Vector3(-.1 if k.boost > 0 else .02, 0, lean)
	if umbrella.visible != (k.shield > 0): umbrella.visible = k.shield > 0
	umbrella.rotation.y += dt * 2
	visible = k.wet <= 0 and (k.safe <= 0 or k.spin > 0 or k.done_at >= 0 or calm or fmod(k.safe, .2) < .14)
	# sparks, flames, dust
	_spit -= dt
	if not near or _spit > 0 or not visible: return
	_spit = .035
	var g := global_transform
	if k.soaring and not calm:
		for x in [-.68, .68]:
			fx._add(g * Vector3(x, .34, .74), g.basis * Vector3(x, .4, 3.0), .32, .13, Color("fff1b9") if k.trick > 0 else Color("a7f3ff"), 1.5, 1.0)
	if k.drift != 0 and k.on_ground:
		var l: int = k.level()
		for x in [-.55, .55]:
			var at: Vector3 = g * Vector3(x, .12, .78)
			if l > 0: fx._add(at, g.basis * Vector3(x * 2.5 + randf_range(-1, 1), randf_range(1.0, 2.6), randf_range(1, 3)), .32, .1 + l * .03, SPARK[l - 1], 7.0, 1.0)
			elif randf() < .4: fx._add(at, Vector3(0, .8, 0), .35, .2, Color("cfbfa4"), 0.0, 2.0)
	if k.boost > 0:
		for x in [-.22, .22]: fx._add(g * Vector3(x, .4, 1.12), g.basis * Vector3(0, .2, 3.5), .2, .25, [Color("ff9d3a"), Color("ffd45e"), Color("ff6f3c")].pick_random(), 0.0, 3.0)
	elif k.off and absf(k.v) > 5 and k.on_ground and randf() < .5: fx._add(g * Vector3([-.5, .5].pick_random(), .1, .8), Vector3(0, 1.2, 0), .4, .24, Color("bfae80"), 1.0, 2.0)
	elif absf(k.v) < 9 and randf() < .16: fx._add(g * Vector3(.22, .42, 1.1), g.basis * Vector3(0, .5, 1.2), .45, .12, Color("d9d0c2"), -.6, 2.0)

func trick():
	_flip = 1.0
	_cheer = .6
	guest.cheer(true)

static var _shade_mesh: ArrayMesh
static func _shade() -> Mesh:
	if _shade_mesh == null:
		var c := CLAY.new()
		c.box(Vector3(0, .2, 0), Vector3(.72, .28, 1.75), Color.WHITE)
		for x in [-.55, .55]: for z in [-.61, .63]: c.box(Vector3(x, .06, z), Vector3(.14, .42, .46), Color.WHITE, null, .1)
		c.ball(Vector3(0, .85, .25), Vector3(.25, .4, .2), Color.WHITE, null, 8, 5)
		c.ball(Vector3(0, 1.45, .2), Vector3(.3, .3, .3), Color.WHITE, null, 9, 6)
		_shade_mesh = c.mesh()
	return _shade_mesh

static var _brolly: ArrayMesh
func _umbrella() -> Node3D:
	if _brolly == null:
		var c := CLAY.new()
		c.pole(Vector3(0, -.9, 0), .03, 1.5, Color("7a4a2e"), Color("a5683f"))
		for i in 8:
			var a := TAU * i / 8
			var b := TAU * (i + 1) / 8
			var col: Color = Color("e58aa8") if i % 2 else Color("fff0d6")
			var last := []
			for q in 5:
				var t := q / 4.0
				var row := [Vector3(cos(a) * .95 * sin(t * 1.45), .62 - .52 * (1 - cos(t * 1.45)), sin(a) * .95 * sin(t * 1.45)), Vector3(cos(b) * .95 * sin(t * 1.45), .62 - .52 * (1 - cos(t * 1.45)), sin(b) * .95 * sin(t * 1.45))]
				if q: c.quad(row[0], last[0], last[1], row[1], col); c.quad(row[1], last[1], last[0], row[0], col.darkened(.3))
				last = row
		_brolly = c.mesh()
	return KIT.put(model, _brolly, Vector3(0, 2.35, .5), CLAY.paint())

## Only used while games/art has no karts.
func stand_in(tint: Color) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var add := func(name: String, c: CLAY, at: Vector3):
		var o := KIT.put(n, c.mesh(), at, CLAY.paint())
		o.name = name
		o.set_instance_shader_parameter("tint", tint)
	var white := CLAY.a(Color(.95, .95, .95), .75)
	var b := CLAY.new()
	b.box(Vector3(0, .16, 0), Vector3(.86, .16, 1.9), white.darkened(.3), white, .07)
	b.box(Vector3(0, .24, -.72), Vector3(.7, .3, .6), white.darkened(.15), white, .13)
	for x in [-.42, .42]: b.box(Vector3(x, .26, .2), Vector3(.14, .22, .9), white.darkened(.15), white, .06)
	b.box(Vector3(0, .3, .62), Vector3(.72, .52, .16), KIT.INK, Color("6b4a35"), .07)
	b.box(Vector3(0, .26, .85), Vector3(.6, .3, .34), Color("8f8a80"), Color("c9c2b4"), .08)
	add.call("body", b, Vector3.ZERO)
	for q in [["wheel_fl", .56, -.61], ["wheel_fr", -.56, -.61], ["wheel_rl", .56, .63], ["wheel_rr", -.56, .63]]:
		var c := CLAY.new()
		c.turned(Vector3.ZERO, [[0, -.1], [.2, -.1], [.27, -.05], [.27, .05], [.2, .1], [0, .1]], 14, Color("33302f"), null, Basis(Vector3.BACK, PI / 2))
		add.call(q[0], c, Vector3(q[1], .27, q[2]))
	var s := CLAY.new()
	s.turned(Vector3.ZERO, [[.17, -.02], [.21, -.02], [.21, .02], [.17, .02], [.17, -.02]], 16, KIT.INK, null, Basis(Vector3.RIGHT, .9))
	add.call("steering", s, HUB)
	return n
