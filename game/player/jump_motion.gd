extends RefCounted
# Velocity-driven source animation only. The capsule still owns trajectory and
# the physical rider still owns its solved skin. Do not edit either transform.
const RISE := "motion/jump_rise"
const FALL := "motion/jump_fall"
const LAND := "motion/jump_land"
const SOFT_LAND := "motion/jump_land_soft"
var _initialized := false
var _airborne := false
var _air_time := 0.0
var _takeoff_speed := 1.0
var _previous_vy := 0.0
var _fall_speed := 0.0
var _land_time := 0.0
var _land_duration := 0.0
var _land_clip := LAND
var _step := 0.0

func reset():
	_initialized = false
	_airborne = false
	_air_time = 0.0
	_previous_vy = 0.0
	_fall_speed = 0.0
	_land_time = 0.0
	_land_duration = 0.0
	_step = 0.0

func update(dt: float, enabled: bool, grounded: bool, vy: float, gait_speed: float) -> Dictionary:
	if not enabled or not is_finite(vy) or not is_finite(gait_speed):
		reset()
		return {}
	dt = clampf(dt, 0.0, .1)
	_step = dt
	if not _initialized:
		_initialized = true
		_previous_vy = vy
		_takeoff_speed = maxf(vy, 1.0)
	if grounded:
		if _airborne and _air_time > .065 and _fall_speed > 1.25:
			_land_time = 0.0
			_land_duration = lerpf(.14, .24, smoothstep(1.5, 10.0, _fall_speed))
			# Keep a running landing brief so it feeds straight back into the gait.
			_land_duration *= lerpf(1.0, .52, smoothstep(.5, 4.0, absf(gait_speed)))
			_land_clip = SOFT_LAND if _fall_speed < 4.0 else LAND
		_airborne = false
		_air_time = 0.0
		_fall_speed = 0.0
		_previous_vy = vy
		if _land_time < _land_duration:
			var progress := clampf(_land_time / _land_duration, 0.0, 1.0)
			_land_time += dt
			return {"clip":_land_clip, "progress":progress, "phase":"land", "blend":.045}
		return {}
	# Air-hop impulses restart the extension, including a hop while descending.
	# Button release only reduces vy, so shortening a jump never retriggers it.
	if not _airborne or (vy > 2.0 and vy - _previous_vy > 2.0):
		_takeoff_speed = maxf(vy, 1.0)
		_air_time = 0.0
		_fall_speed = 0.0
		_land_duration = 0.0
	_airborne = true
	_air_time += dt
	_fall_speed = maxf(_fall_speed, -vy)
	_previous_vy = vy
	if vy > .35:
		var progress := clampf(1.0 - vy / _takeoff_speed, 0.0, 1.0)
		return {"clip":RISE, "progress":progress, "phase":"takeoff" if progress < .24 else "tuck", "blend":.07}
	# Open the knees and bring the soles beneath the body as the real fall gains
	# speed. A long drop holds its brace; it never loops a celebratory leg kick.
	var progress := clampf(1.0 - exp(-maxf(0.0, -vy) / 4.6), 0.0, 1.0)
	return {"clip":FALL, "progress":progress, "phase":"fall", "blend":.07}

func apply(pose: Dictionary, animator: AnimationPlayer, lod: AnimationPlayer):
	if pose.is_empty():return
	for target in [animator, lod]:
		if target == null or not target.has_animation(pose.clip):continue
		if target.current_animation != pose.clip:target.play(pose.clip, float(pose.blend))
		# Crossfade time must continue even though phase follows velocity. A zero
		# playback rate without this step freezes the previous clip's blend weight.
		target.speed_scale = 1.0
		target.advance(_step)
		target.speed_scale = 0.0
		var animation: Animation = target.get_animation(pose.clip)
		target.seek(clampf(float(pose.progress), 0.0, 1.0) * animation.length, true)
