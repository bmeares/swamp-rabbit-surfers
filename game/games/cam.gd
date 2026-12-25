extends Camera3D
## One picture for everybody: it stays as close as it can while all guests are in it.
var yaw := 0.0             # degrees; 0 looks toward -z
var pitch := 48.0          # degrees down
var near_d := 11.0
var far_d := 26.0
var margin := 2.6          # m kept free around the outermost guest
var limit := Rect2()       # the middle of the picture stays in here (x, z); empty = anywhere
var lift := .8             # looks this far above the ground
var hold := false          # the game moves it itself
var _at := Vector3.INF
var _d := 0.0
var _shake := 0.0

func _ready():
	fov = 42
	far = 400
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func shake(k := .3): if not preload("res://player/feel_prefs.gd").reduce_motion(): _shake = maxf(_shake, k)
func cut(): _at = Vector3.INF

func frame(points: Array, dt: float):
	if hold or points.is_empty(): return
	var b := Basis.from_euler(Vector3(deg_to_rad(-pitch), deg_to_rad(yaw), 0))
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var mid := Vector3.ZERO
	for p in points: mid += p
	mid /= points.size()
	for p in points:
		var q: Vector3 = b.inverse() * (p - mid)
		lo = lo.min(Vector2(q.x, q.y))
		hi = hi.max(Vector2(q.x, q.y))
	var c := mid + b.x * (lo.x + hi.x) * .5 + b.y * (lo.y + hi.y) * .5
	c += (b.z * -1) * ((c.y - mid.y) / maxf(.2, sin(deg_to_rad(pitch))))   # back down onto the ground
	var size := (hi - lo) + Vector2.ONE * margin * 2
	var view := get_viewport().get_visible_rect().size
	var t := tan(deg_to_rad(fov) * .5)
	var d := clampf(maxf(size.y * .5 / t, size.x * .5 / (t * view.x / view.y)) + 1.5, near_d, far_d)
	if limit.size != Vector2.ZERO:
		c.x = clampf(c.x, limit.position.x, limit.end.x)
		c.z = clampf(c.z, limit.position.y, limit.end.y)
	c.y = maxf(0, mid.y) * .6 + lift
	if _at == Vector3.INF: _at = c; _d = d
	_at = _at.lerp(c, 1 - exp(-4.5 * dt))
	_d = lerpf(_d, d, 1 - exp(-(5.0 if d > _d else 1.6) * dt))   # opens quickly, closes slowly
	_shake = maxf(0, _shake - dt * 1.4)
	global_transform = Transform3D(b, _at + b.z * _d + (b.x * randfn(0, .25) + b.y * randfn(0, .25)) * _shake)
