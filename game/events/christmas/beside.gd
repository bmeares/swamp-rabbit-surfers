extends Node3D
# Riding beside Santa. It sits in the rider's `river_ride` (player.gd asks it what the pedals mean): somebody who only pedals
# keeps the pace of the float and her place next to it. Steering, braking or sprinting wins at once, and nothing holds her.
const NEAR := 17.0          # m along the street in which it helps
const LEAD := .4            # how far ahead of the middle of the float she comes with the pedals held down
const LANES := [2.55, 4.1]  # m from the middle of the float: beside it, and beside somebody who is there already
var guide: Node3D           # what the traffic keeps clear of (crowd/traffic.gd)
var santa: Node3D
var rider: Node3D
var lane := 0
var _own := 0.0             # s in which she steers by herself
var _stop := 0.0

func pedal(throttle: float, steer: float, dt: float) -> Vector2:
	var input := Vector2(throttle, steer)
	if not is_instance_valid(santa): return input
	if santa.busy() and not santa.rolling():      # he has stopped by the river: she stops with him, however long she held the pedals down
		_stop += dt
		if throttle > .01 and _stop < 5.0:
			rider.speed = move_toward(rider.speed, 0.0, dt * 4.5)
			return Vector2.ZERO
		santa.part.call_deferred(rider)
		return input
	if not santa.rolling(): return input
	var here: Vector3 = santa.global_transform.affine_inverse() * rider.global_position
	var ahead := -here.z
	if absf(ahead) > NEAR or absf(here.x) > 9.0: return input
	_own = .7 if absf(steer) > .015 or throttle < 0.0 else maxf(0.0, _own - dt)
	if throttle <= .01 or rider.sprinting: return input
	var v := maxf(0.0, rider.speed)
	var limit: float = maxf(0.0, santa.speed + clampf((LEAD - ahead) * .85, -1.6, 4.5))
	var top: float = rider.MODES[rider.mode].speed
	input.x = minf(throttle, maxf(.03, limit / top))
	if v > limit: rider.speed = move_toward(v, limit, dt * 7.0)
	if _own > 0.0: return input
	var side := 1.0 if here.x >= 0.0 else -1.0
	var aim: Vector2 = santa.spot(santa.s + ahead + clampf(1.9 + .3 * v, 2.2, 5.0), side * LANES[lane])
	var toward := Vector2(rider.global_position.x, rider.global_position.z).direction_to(aim)
	var turn := wrapf(atan2(-toward.x, -toward.y) - rider.rotation.y, -PI, PI)
	if absf(turn) < 1.5: input.y = clampf(turn * 3.2, -1.0, 1.0)
	return input

func hold_bus(_bus: Node3D) -> bool:
	return false
