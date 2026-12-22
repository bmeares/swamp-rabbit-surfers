extends Node3D
# Somebody small who comes to see what she has made: a butterfly to the milkweed, a bee, a bird on a branch, a swamp
# rabbit at the water bowl, a squirrel with an eye on the snacks. They come once, take their time, and stay.
# Models and clips are the town's own (world/wildlife.gd), which face -Z.
const WILD := "res://assets/v2/wildlife/%s.glb"
const ART := "res://content/handwork/art/"
const WAYS := {"butterfly_monarch": "flutter", "butterfly_swallowtail": "flutter", "bee": "hover", "cardinal": "perch", "mockingbird": "perch",
	"swamp_rabbit": "hop", "grey_squirrel": "hop"}
const SECS := {"flutter": 4.2, "hover": 3.0, "perch": 2.1}
const PACE := {"swamp_rabbit": 2.0, "grey_squirrel": 3.0}      # m/s on the ground
var kind := ""
var here := false            # it has arrived
var shop: Node3D             # workshop.gd, for the ground
var _goal := Vector3.ZERO
var _eye := Vector3.INF      # what it looks at once it is there
var _from := Vector3.ZERO
var _wait := 0.0
var _t := 0.0
var _anim: AnimationPlayer
var _wings: Node3D
var _seed := 0.0

# at: where it settles, eye: what it looks at then, from: the side it comes from (a direction).
func come(what: String, at: Vector3, eye: Vector3, from: Vector3, wait := 0.0):
	kind = what
	name = "Visitor_" + what
	_goal = at
	_eye = eye
	_wait = wait
	_seed = fposmod(at.x * 3.7 + at.z * 1.9, TAU)
	from = from.slide(Vector3.UP).normalized()
	match str(WAYS[kind]):
		"flutter": _from = at + from * 6.0 + Vector3.UP * 1.3
		"hover": _from = at + from * 5.0 + Vector3.UP * .8
		"perch": _from = at + from * 11.0 + Vector3.UP * 5.5
		"hop": _from = at + from * (8.0 if kind == "swamp_rabbit" else 6.5)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = _from
	hide()
	if kind == "bee":
		for piece in ["bee", "bee_wings"]:
			var m := MeshInstance3D.new()
			m.mesh = load(ART + piece + ".res")
			m.scale = Vector3.ONE * 1.7
			m.visibility_range_end = 30.0
			add_child(m)
			_wings = m
		return
	var body: Node3D = load(WILD % kind).instantiate()
	add_child(body)
	for b in body.find_children("*", "CollisionObject3D", true, false): b.free()
	for m in body.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = 55.0
	var movers := body.find_children("*", "AnimationPlayer", true, false)
	_anim = movers.front() if not movers.is_empty() else null
	if _anim: for c in _anim.get_animation_list(): _anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	_clip({"flutter": "flutter", "perch": "fly", "hop": "hop"}.get(WAYS[kind], ""))
	if kind == "grey_squirrel": _clip("run")

func _clip(c: String):
	if _anim and _anim.has_animation(c) and _anim.current_animation != c: _anim.play(c, .15)

func _process(dt: float):
	if _wait > 0.0:
		_wait -= dt
		return
	show()
	_t += dt
	if _wings: _wings.rotation.x = sin(_t * 70.0) * .5
	match str(WAYS[kind]):
		"flutter": _flutter(dt)
		"hover": _hover(dt)
		"perch": _perch(dt)
		"hop": _hop(dt)

func _turn(way: Vector3, dt: float, pace := 6.0):
	if Vector2(way.x, way.z).length_squared() > .000004: rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-pace * dt))

# In wide lazy bends, then round and round over the flowers, now and then a rest on one of them.
func _flutter(dt: float):
	var u := smoothstep(0.0, 1.0, _t / float(SECS.flutter))
	here = u >= 1.0
	var rest := smoothstep(.55, .85, sin(_t * .37 + _seed)) * u
	var round_ := Vector3(sin(_t * .9 + _seed) * .42, .14 + sin(_t * 2.3) * .11, cos(_t * .7 + _seed) * .34) * (1.0 - rest)
	var bend := Vector3(sin(_t * 2.1), sin(_t * 3.4) * .5, cos(_t * 1.7)) * (1.0 - u) * .7
	var at := _from.lerp(_goal, u) + round_ + bend
	_turn(at - global_position, dt, 3.5)
	global_position = at
	if _anim: _anim.speed_scale = lerpf(1.0, .28, rest)

func _hover(dt: float):
	var u := smoothstep(0.0, 1.0, _t / float(SECS.hover))
	here = u >= 1.0
	var at := _from.lerp(_goal, u) + Vector3(sin(_t * 1.9 + _seed) * .20 + sin(_t * 5.3) * .03, sin(_t * 3.1) * .06, cos(_t * 1.4) * .17) * (1.0 + (1.0 - u) * 2.0)
	_turn(at - global_position, dt, 7.0)
	global_position = at

func _perch(dt: float):
	if here:
		if fmod(_t, 3.7) < dt: rotation.y += [.7, -.5, 1.1, -.9][int(_t / 3.7) % 4]      # it looks about
		return
	var u := minf(1.0, _t / float(SECS.perch))
	var e := 1.0 - pow(1.0 - u, 2.2)
	var at := _from.lerp(_goal, e) + Vector3.UP * sin(u * PI) * .5 * (1.0 - u)
	_turn(at - global_position, dt, 9.0)
	global_position = at
	if u < 1.0: return
	here = true
	_clip("perch")
	_turn(_eye - _goal if _eye.is_finite() else Vector3.BACK, 1.0)

# A few hops, a look round, a few more, and then it has all the time in the world.
func _hop(dt: float):
	var left := _goal - global_position
	left.y = 0.0
	if here:
		_turn(_eye - global_position if _eye.is_finite() else Vector3.ZERO, dt, 4.0)
		_clip("nibble" if kind == "swamp_rabbit" and fmod(_t, 7.0) < 3.6 else "sit")
		return
	if left.length() < .06:
		here = true
		return
	var pause: bool = fmod(_t, 1.9) > 1.35 and left.length() > 1.0
	_clip("sit" if pause else ("hop" if kind == "swamp_rabbit" else "run"))
	_turn(left, dt, 8.0)
	if pause: return
	var step := left.normalized() * minf(left.length(), float(PACE[kind]) * dt)
	var at := global_position + step
	at.y = shop.height(Vector2(at.x, at.z)) if shop else at.y
	global_position = at
