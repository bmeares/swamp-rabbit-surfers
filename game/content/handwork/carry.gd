extends RefCounted
# Something in somebody's two hands: picked up from the grass or a cart, carried in front of them at an easy pace, and set
# down where it belongs. The rider keeps their own controls; the hands are body.gd's. The thing itself is moved in the
# physics tick, like the rider, so both are smoothed the same way.
const BODY = preload("res://content/handwork/body.gd")
const PACE := 3.3            # m/s
const TAKE_S := .55
const AHEAD := .40           # m in front of them

var p: Node3D
var what: Node3D
var key := ""
var hold := .80              # m: how high its foot is carried
var half := .17              # m from its middle to each hand
var grip := .14              # m above its foot
var _t := 0.0
var _from := Transform3D()
var _body: RefCounted
var _set_s := 0.0            # > 0 while it is being set down
var _u := 0.0
var _to := Transform3D()
var _low := false
var _landed := false

func take(who: Node3D, thing: Node3D, name_: String, spec: Dictionary):
	p = who
	what = thing
	key = name_
	hold = float(spec.get("hold", hold))
	half = float(spec.get("half", half))
	grip = float(spec.get("grip", grip))
	_from = what.global_transform
	_body = BODY.new()
	_body.pace = 6.0
	_body.attach(p.rider_skel)
	if _from.origin.y < p.global_position.y + .3:      # from the ground: down on one knee for it
		_body.drop = .34
		_body.lean = .34

func valid() -> bool:
	return is_instance_valid(p) and is_instance_valid(what)

func ready() -> bool: return _t >= 1.0 and _set_s <= 0.0

# Set it down there. low: on the ground, so she kneels.
func put(to: Transform3D, secs: float, low: bool):
	_from = what.global_transform
	_to = to
	_set_s = secs
	_low = low
	_u = 0.0
	_body.drop = .40 if low else 0.0
	_body.lean = .42 if low else .16

# "" while it goes on, "down" in the moment it stands, "over" when the hands are free again.
func tick(dt: float) -> String:
	p.set("_mode_armed", false)      # Y waits until the hands are free
	if str(p.mode) != "walk": p.mode = "walk"
	if _set_s > 0.0: return _setting(dt)
	if _t < 1.0:
		_t = minf(1.0, _t + dt / TAKE_S)
		_stand_still()
		if _t > .45:
			_body.drop = 0.0
			_body.lean = 0.0
	else: p.speed = clampf(p.speed, -1.4, PACE)
	var at := Transform3D(p.global_basis.orthonormalized(), p.global_transform * Vector3(0, hold, -AHEAD))
	var u := smoothstep(0.0, 1.0, _t)
	what.global_transform = _from.interpolate_with(at, u) if u < 1.0 else at
	if u < 1.0: what.global_position.y += sin(u * PI) * .10
	_hands()
	return ""

func _setting(dt: float) -> String:
	_u = minf(1.0, _u + dt / _set_s)
	_stand_still()
	var way := _to.origin - p.global_position
	if Vector2(way.x, way.z).length() > .2: p._face(lerp_angle(p.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-10.0 * dt)))
	var u := smoothstep(0.0, .52, _u)
	what.global_transform = _from.interpolate_with(_to, u)
	what.global_position.y += sin(u * PI) * .16
	if _u < .8: _hands()
	else:
		_body.rest()
		_body.drop = 0.0
		_body.lean = 0.0
	if not _landed and _u >= .52:
		_landed = true
		what.global_transform = _to
		return "down"
	return "over" if _u >= 1.0 else ""

func _stand_still():
	p.speed = 0.0
	p.velocity = Vector3(0, minf(p.velocity.y, 0.0), 0)

func _hands():
	var b := what.global_basis.orthonormalized()
	var side: Vector3 = p.global_basis.x.normalized()
	var fwd: Vector3 = -p.global_basis.z.normalized()
	var at: Vector3 = what.global_position + b.y * grip
	_body.reach("L", at + side * half, (fwd - side * .55 + Vector3.DOWN * .1).normalized())
	_body.reach("R", at - side * half, (fwd + side * .55 + Vector3.DOWN * .1).normalized())

func let_go():
	if _body: _body.release()
	_body = null
