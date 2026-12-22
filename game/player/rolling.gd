extends RefCounted
## Arcade rolling: release to glide, pull back to brake, modest gravity on slopes.
const MODES = ["bike", "ebike", "bmx", "cargo_bike", "trishaw", "scooter", "skates", "longboard"]
const CYCLES = ["bike", "ebike", "bmx", "cargo_bike", "trishaw"]

static func resistance(speed: float, mode: String = "bike") -> float:
	# Releasing pedals should noticeably settle the bike, without an abrupt stop.
	# The slower trishaw uses less absolute drag; boards/skates retain their glide.
	if mode == "trishaw": return .6 + .12 * absf(speed)
	if mode in CYCLES: return 1.15 + .09 * absf(speed)
	return .65 + .025 * absf(speed)

static func step(speed: float, input: float, top: float, accel: float, normal: Vector3, forward: Vector3, dt: float, mode: String = "bike") -> float:
	var target := input * top * (1.0 if input >= 0.0 else .3)
	# Opposite input brakes before reversing; gravity must never fight the brake.
	if input * speed < -.01:
		return move_toward(speed, target, maxf(accel * 2.0, 12.0) * dt)
	var drag := resistance(speed, mode)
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
	var limit := top * ((1.10 if mode in CYCLES else 1.22) if speed >= 0.0 else .45)
	if absf(speed) > limit:
		speed = move_toward(speed, signf(speed) * limit, (4.0 + (absf(speed)-limit) * 2.0) * dt)
	return speed

static func board_push(phase: float, input: float, speed: float, top: float) -> bool:
	return input > .1 and speed < top * .92 and fposmod(phase, 2.2) < .65

# --- Riding about town. Parties and the Cup keep step() above, their games were made for it. -------------------------
# A gentle weight: a push that fades towards top speed, a long glide, a brake that ends in a soft stop, hills that carry.
# [push m/s2, how late it fades, brake m/s2, drag m/s2, drag per m/s]. Skates, longboard and trishaw keep the feel of step().
const WEIGHT := {
	"bike": [6.8, 1.5, 11.0, .5, .05],
	"ebike": [8.5, 2.2, 12.0, .5, .045],
	"bmx": [8.0, 1.5, 12.0, .5, .06],
	"cargo_bike": [5.4, 1.4, 9.0, .4, .045],
	"scooter": [7.5, 3.0, 12.0, .8, .06],
}
const HILL := 2.5  # Main Street falls by four percent; on a bike in Greenville it feels like more

# boost: 1 = the ride as it is, more with a helper or while sprinting.
static func ride(speed: float, input: float, top: float, boost: float, normal: Vector3, forward: Vector3, dt: float, mode: String, on_ground := true) -> float:
	var weight: Array = WEIGHT[mode]
	var target := input * top * (1.0 if input >= 0.0 else .3)
	var pace := absf(speed)
	var push: float = weight[0] * boost
	if not on_ground:  # wheels in the air: the way it flies, legs help only a little
		return move_toward(speed, target, push * .5 * dt) if absf(target) > pace else speed
	if input * speed < -.01:
		return move_toward(speed, 0.0, weight[2] * clampf(absf(input) * 1.3, .3, 1.0) * clampf(pace / 3.0, .35, 1.0) * dt)
	var slope := 0.0
	if normal.y > .45: slope = clampf(9.8 * HILL * normal.y * (normal.x * forward.x + normal.z * forward.z), -5.0, 5.0)
	if slope * speed > 0.0: slope *= 1.0 - smoothstep(top * .9, top * 1.2, pace)  # a hill carries her, it never runs away with her
	var drag: float = weight[3] + weight[4] * pace
	if absf(input) < .05:
		if pace < .05: return 0.0  # a foot on the ground: she stays where she stopped, on any hill
		if speed < 0.0: return move_toward(speed, 0.0, 3.0 * dt)
		if pace < 2.5 and slope < drag: drag = maxf(drag, 1.2)  # the last meters do not creep
		return maxf(0.0, move_toward(speed, 0.0, drag * dt) + slope * dt)
	if pace > absf(target):
		speed = move_toward(speed, target, (drag + .12 * (pace - absf(target))) * dt) + slope * dt
	else:
		if input < 0.0: push *= .45
		var fade := 1.0 - pow(pace / maxf(absf(target) * 1.07, .1), weight[1])
		speed = move_toward(speed, target, push * fade * dt) + clampf(slope, -.72 * push, .72 * push) * smoothstep(0.0, 1.5, pace) * dt
	var limit := top * (1.15 if speed >= 0.0 else .45)
	return speed if absf(speed) <= limit else move_toward(speed, signf(speed) * limit, (1.5 + (absf(speed) - limit) * .35) * dt)
