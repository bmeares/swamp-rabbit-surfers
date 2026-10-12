extends RefCounted
## Arcade rolling: release to glide, pull back to brake, modest gravity on slopes.
const MODES = ["bike", "ebike", "bmx", "cargo_bike", "trishaw", "scooter", "skates", "longboard"]

static func resistance(speed: float) -> float:
	return .65 + .025 * absf(speed)

static func step(speed: float, input: float, top: float, accel: float, normal: Vector3, forward: Vector3, dt: float) -> float:
	var target := input * top * (1.0 if input >= 0.0 else .3)
	# Opposite input brakes before reversing; gravity must never fight the brake.
	if input * speed < -.01:
		return move_toward(speed, target, maxf(accel * 2.0, 12.0) * dt)
	var drag := resistance(speed)
	if absf(input) < .05 or absf(speed) > absf(target):
		speed = move_toward(speed, 0.0, drag * dt)
	else:
		speed = move_toward(speed, target, accel * dt)
	# Use contact normals, never visual terrain heights (bridges have two levels).
	if normal.y > .45:
		var gravity := Vector3.DOWN * 9.8
		var downhill := gravity - normal * gravity.dot(normal)
		var slope := clampf(downhill.dot(forward), -4.0, 4.0)
		# Rolling resistance holds a resting rider on very gentle pavement.
		if absf(speed) > .03 or absf(slope) > drag:
			speed += slope * dt
	# A soft speed ceiling preserves boosts and landings instead of clamping them.
	var limit := top * (1.22 if speed >= 0.0 else .45)
	if absf(speed) > limit:
		speed = move_toward(speed, signf(speed) * limit, (4.0 + (absf(speed)-limit) * 2.0) * dt)
	return speed

static func board_push(phase: float, input: float, speed: float, top: float) -> bool:
	return input > .1 and speed < top * .92 and fposmod(phase, 2.2) < .65
