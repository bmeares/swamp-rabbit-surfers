extends RefCounted
# Turns the chase camera to what a moment is about, slowly, and only while her thumb leaves the right stick alone. Whoever
# steers the view on her own (first person, separate camera) keeps it.
const FEEL = preload("res://player/feel_prefs.gd")
const REST_S := .6           # s without the right stick before it begins
const EASE_S := 1.0

# yaw: where the lens looks (as a node's rotation.y); pitch: rad downward; dist: m from her, 0: as the ride has it.
static func toward(p: Node3D, yaw: float, pitch: float, dt: float, rate := 2.2, dist := 0.0):
	if not is_instance_valid(p) or not p.get("cam") is Camera3D or FEEL.first_person() or FEEL.separate_camera(): return
	p._led_t = .25   # the view does not come round behind her meanwhile (player/player.gd)
	var calm := smoothstep(REST_S, REST_S + EASE_S, float(p._look_idle))
	var k := calm * (1.0 - exp(-rate * dt))
	p.cam_yaw = wrapf(p.cam_yaw + wrapf(yaw - p.rotation.y - p.cam_yaw, -PI, PI) * k, -PI, PI)
	p.cam_pitch = lerpf(p.cam_pitch, pitch, k)
	if dist > 0.0: p._cam_dist = lerpf(p._cam_dist, dist, calm * (1.0 - exp(-10.0 * dt)))

static func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)
