extends RefCounted
# Somebody walks with a bicycle at their side. The rider keeps their own controls: this only slows them to the pace of
# a person with a bike, puts one hand on the bars and lets the bike follow, a moment behind, leaning into the turn.
# hold_clip belongs to us while the hands are full, and a jump is a small hop with the bike.
const LOCO = preload("res://player/locomotion.gd")
const FIT = preload("res://player/ride_contact.gd")
const PACE := 2.9            # m/s
const BESIDE := .50          # m from the rider's middle to the bike's
const BACK := .14            # and this much behind, so the hand meets the grip
const TAKE_S := .75
const TURN_MAX := 4.2        # rad/s: a bike does not spin on the spot

class Hand extends SkeletonModifier3D:
	var push: RefCounted
	func _process_modification_with_delta(_dt: float):
		if push: push.hold(get_skeleton())

var p: Node3D                # the rider on foot
var bike: Node3D
var site: Node3D
var side := 1.0              # +1: the bike is on their right (+X)
var stop := -1               # the stop on the trail it was taken from
var held := 0.0              # 0 .. 1 while they take hold
var rolled := 0.0            # m, for the freewheel
var _hand: Hand
var _i := {}
var _rest := {}
var _yaw := 0.0
var _pos := Vector2.ZERO
var _from := Transform3D()
var _want_yaw := 0.0
var _backing := false
var _walk := 0.0
var _lift := 0.0

func take(who: Node3D, with: Node3D, ground: Node3D):
	p = who
	bike = with
	site = ground
	var rel: Vector3 = bike.global_transform.affine_inverse() * p.global_position
	_backing = rel.z > .72 and absf(rel.x) < .75       # behind it: it rolls out backwards first
	side = -signf(rel.x) if absf(rel.x) > .12 else 1.0
	_want_yaw = bike.global_rotation.y
	_yaw = _want_yaw
	_from = bike.global_transform
	_pos = Vector2(bike.global_position.x, bike.global_position.z)
	held = 0.0
	bike.stand = 0.0
	bike.block_way(false)
	p.hold_clip = "idle"
	var sk: Skeleton3D = p.rider_skel
	if sk:
		for i in sk.get_bone_count():
			_i[sk.get_bone_name(i)] = i
			_rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
		_hand = Hand.new()
		_hand.push = self
		_hand.influence = 0.0
		sk.add_child(_hand)

func valid() -> bool:
	return is_instance_valid(p) and is_instance_valid(bike)

func _held_at(yaw: float) -> Vector2:
	var at: Vector3 = p.global_position + Basis(Vector3.UP, yaw) * Vector3(side * BESIDE * lerpf(.86, 1.0, bike.size), 0, BACK * bike.size)
	return Vector2(at.x, at.z)

# After the rider's own physics step.
func tick(dt: float):
	if str(p.mode) != "walk": p.mode = "walk"
	p.set("_mode_armed", false)      # Y waits until the hands are free
	var before := _pos
	if held < 1.0:
		held = minf(1.0, held + dt / TAKE_S)
		p.speed = 0.0
		p.velocity = Vector3(0, minf(p.velocity.y, 0.0), 0)
		p._face(lerp_angle(p.rotation.y, _want_yaw, 1.0 - exp(-11.0 * dt)))      # she turns, the picture does not
		var goal := _held_at(_want_yaw)
		var start := Vector2(_from.origin.x, _from.origin.z)
		var u := smoothstep(0.0, 1.0, held)
		var at := start.lerp(goal, u)
		if _backing:
			# straight back out of the stand, then over to the free hand
			var ax := Vector2(-sin(_want_yaw), -cos(_want_yaw))
			var along := (goal - start).dot(ax)
			var across := (goal - start) - ax * along
			at = start + ax * along * smoothstep(0.0, .8, held) + across * smoothstep(.45, 1.0, held)
		_pos = at
		_yaw = _want_yaw
	else:
		p.speed = clampf(p.speed, -1.3, PACE)
		var off := wrapf(p.global_rotation.y - _yaw, -PI, PI)
		var turn := clampf(off * 10.0, -TURN_MAX, TURN_MAX)
		_yaw = wrapf(_yaw + turn * dt, -PI, PI)
		_pos = _held_at(_yaw)
		bike.leaning = lerpf(bike.leaning, side * .055 + clampf(turn * .035, -.11, .11), 1.0 - exp(-7.0 * dt))
	var fwd := Vector2(-sin(_yaw), -cos(_yaw))
	var moved := (_pos - before).dot(fwd)
	rolled += absf(moved)
	bike.place(_pos, _yaw, site)
	# up steps and small hops with whoever holds it
	_lift = lerpf(_lift, clampf(p.global_position.y - site.height(Vector2(p.global_position.x, p.global_position.z)), 0.0, 1.6), 1.0 - exp(-16.0 * dt))
	if _lift > .05: bike.global_position.y += _lift
	bike.roll(moved, clampf(wrapf(p.global_rotation.y - _yaw, -PI, PI) * .9, -.55, .55))
	bike.settle(dt)
	_step(dt)
	if is_instance_valid(_hand): _hand.influence = move_toward(_hand.influence, 1.0 if held > .35 else 0.0, dt * 4.5)

func _step(dt: float):
	var v: Vector3 = p.get_real_velocity()
	_walk = lerpf(_walk, Vector2(v.x, v.z).length() if held >= 1.0 else 0.0, 1.0 - exp(-12.0 * dt))
	var clip := "idle" if _walk < .25 else "motion/walk"
	if p.hold_clip != clip: p.hold_clip = clip
	if clip == "motion/walk" and p.rider_anim and p.rider_skel:
		var way := signf(-p.global_basis.z.dot(v))
		p.rider_anim.speed_scale = LOCO.cadence(p.rider_skel, "walk", _walk) * (way if way != 0.0 else 1.0)

# The near hand on the near grip.
func hold(sk: Skeleton3D):
	if not valid() or not is_instance_valid(sk) or _i.is_empty(): return
	var local := sk.global_transform.affine_inverse()
	var hand := "L" if side > 0.0 else "R"
	var palm: Vector3 = local * bike.grip(-side)
	var direction := ((local.basis * bike.global_basis) * FIT.PALM_DIRECTION).normalized()
	FIT.chain(sk, _i, _rest, ["upper_arm." + hand, "forearm." + hand, "hand." + hand], palm - direction * FIT.PALM_LENGTH,
		Vector3(side * .5, -.35, 1.0), direction)

func let_go():
	if is_instance_valid(_hand):
		_hand.push = null
		_hand.queue_free()
	_hand = null
	if is_instance_valid(p) and str(p.hold_clip) in ["idle", "motion/walk"]: p.hold_clip = ""
