extends Node3D
# A dog on a lead: trots beside its person, sits down with whoever it is left with, and likes to be petted.
const BREEDS = preload("res://crowd/breeds.gd")
const LEASH = preload("res://crowd/leash.gd")
const PETTING = preload("res://crowd/dogs.gd")
const ROOM := .9             # m from its person before it gets up and follows
const LEAD_M := 2.5          # on its way from her hand to the counter it runs free
var site: Node3D
var lead: LEASH
var tied := Vector3.INF      # the other end of the lead
var goal := Vector2.INF
var speed := 0.0
var toward := Vector3.INF    # what it turns to once it has come to rest
var _turning := false
var _was := Vector2.INF      # where its place was a moment ago
var happy := 0.0             # s left of being very pleased
var _look := Vector3.INF     # turns to whoever is petting
var _pos := Vector2.ZERO
var _yaw := 0.0
var _still := 60.0           # s since it stopped: it has been here for a while
var _t := 0.0
var _shake := 0.0
var _body: Node3D

func build(kind: String, ground: Node3D):
	site = ground
	name = "Dog"
	_body = BREEDS.visual("dog_" + kind, 80.0)
	add_child(_body)
	lead = LEASH.new(BREEDS.DYE["dog_" + kind])
	lead.top_level = true
	lead.visible = false
	add_child(lead)
	_move(0.0)

func put(at: Vector2, yaw: float):
	_pos = at
	_yaw = yaw
	global_transform = Transform3D(Basis(Vector3.UP, yaw), site.point(at))

func flat() -> Vector2: return _pos

func pet():
	happy = 2.6
	goal = _pos

func face(at: Vector3):
	_look = at

func head() -> Vector3: return PETTING._head(_body)

func stoop() -> Array: return PETTING.stoop(_body)

func shake():
	_shake = 1.1

func tick(dt: float):
	_t += dt
	happy = maxf(0.0, happy - dt)
	_shake = maxf(0.0, _shake - dt)
	var way := goal - _pos if goal.is_finite() else Vector2.ZERO
	var gap := way.length()
	var pace := (goal - _was).limit_length(5.0 * dt) if goal.is_finite() and _was.is_finite() else Vector2.ZERO      # its place moves on: so it keeps beside a bike
	_was = goal
	way = way * 2.2 * dt + pace      # its next step
	var want := 0.0
	if gap > ROOM or (speed > .1 and (gap > .25 or pace.length() > .4 * dt)): want = clampf(way.length() / maxf(dt, .001), .8, 5.2)
	speed = move_toward(speed, want, dt * 9.0)
	if speed > .1 and way.length() > .1 * dt:
		var d := way.normalized()
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.y), 1.0 - exp(-8.0 * dt))
		_pos += d * minf(speed * dt, gap + pace.length())
		_still = 0.0
		_move(speed)
	else:
		var to := _look if happy > 0.0 else toward
		var turn := wrapf(atan2(global_position.x - to.x, global_position.z - to.z) - _yaw, -PI, PI) if to.is_finite() else 0.0
		_turning = happy <= 0.0 and absf(turn) > (.1 if _turning else .8)
		if happy > 0.0: _yaw += turn * (1.0 - exp(-7.0 * dt))
		elif _turning: _yaw += clampf(turn, -3.0 * dt, 3.0 * dt)
		_still = 0.0 if _turning else _still + dt
		_move(.7 if _turning else 0.0)
	var wiggle := sin(_t * 34.0) * .22 * minf(1.0, _shake * 3.0)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.BACK, wiggle), site.point(_pos))
	lead.visible = tied.is_finite() and tied.distance_to(global_position) < LEAD_M
	if lead.visible: lead.tie(tied, _body)

# Both of its models at once: at half the way she may see one of them and a second rider the other.
func _move(v: float):
	if happy > 0.0: _body.set_meta("petted", true)
	elif _body.has_meta("petted"): _body.remove_meta("petted")
	BREEDS.act(_body, v, "idle" if _shake > 0.0 else BREEDS.waits(_still), BREEDS.MIDDLE)
