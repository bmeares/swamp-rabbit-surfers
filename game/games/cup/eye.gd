extends Camera3D
## Sits close behind one kart and looks into the turn. Never in a wall, never shaking for people who asked for calm.
const BACK := 4.6
const UP := 2.1
var kart: Node3D
var calm := false
var wide := false                       # a flat picture, two above each other
var not_me := 0                         # layer of the driver's own name
var _yaw := 0.0
var _y := 0.0
var _fov := 68.0
var _shake := 0.0
var _new := true
var _end := 0.0
var _intro := 0.0
var _look := 0.0
var _lift := 0.0

func _ready():
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	near = .12
	far = 520

func shake(k := .3): if not calm: _shake = maxf(_shake, k)
func cut(): _new = true

func follow(dt: float, waiting := false):
	if kart == null: return
	var at := kart.get_global_transform_interpolated()
	var p := at.origin
	var yaw := at.basis.get_euler().y
	if _new:
		_yaw = yaw; _y = p.y; _new = false; _look = 0.0; _lift = 0.0
	_yaw = lerp_angle(_yaw, yaw - kart.drift * .12, 1 - exp(-10.0 * dt))
	var follow_y := 22.0 if p.y > _y or kart.on_ground else (11.0 if kart.soaring else 7.0)
	_y = lerpf(_y, p.y, 1 - exp(-follow_y * dt))
	_look = lerpf(_look, clampf(kart.rate, -2.6, 2.6), 1 - exp(-6 * dt))
	var b := Basis(Vector3.UP, _yaw)
	var fast: float = clampf(kart.v / 22.0, 0, 1)
	var back := BACK - (.25 if kart.boost > 0 and not calm else 0.0)
	var eye := Vector3(p.x, _y, p.z) + b * Vector3(-_look * .16, UP, back)
	var to := Vector3(p.x, _y, p.z) + b * Vector3(_look * .75, 1.05, -3.2 - fast)
	# See the blue arrows over the driver's head, then the landing beyond the roof.
	var approach := 0.0
	var r: Dictionary = kart.track.launch
	if kart.way == 0 and not r.is_empty():
		approach = smoothstep(r.s - 28.0, r.s - 7.0, kart.s) * (1.0 - smoothstep(r.lip, r.lip + 12.0, kart.s))
	var height: float = maxf(0, p.y - kart.track.main.p[kart.i].y) if kart.soaring else 0.0
	_lift = lerpf(_lift, smoothstep(0.0, 10.0, height), 1.0 - exp(-8.0 * dt))
	if approach > 0 or kart.soaring or _lift > .01:
		var farther := .55 * approach + 2.55 * _lift
		eye += b * Vector3(0, 1.12 * approach + 3.6 * _lift, farther)
		# Keep the line of sight just above the seat even while the camera settles on descent.
		var aim := p.y + 1.55
		to.y = aim - (eye.y - aim) * (3.2 + fast) / (back + farther)
	if waiting:                         # before the start it comes around from the front
		_intro = minf(1, _intro + dt / 2.3) if not calm else 1.0
		var q := 1.0 - smoothstep(0, 1, _intro)
		eye = Vector3(p.x, _y, p.z) + Basis(Vector3.UP, _yaw + q * 2.5) * Vector3(0, UP - .5 * q, back + q * .3)
		to = to.lerp(p + Vector3.UP * 1.0, q)
	if kart.done_at >= 0:               # done: look at the driver, slowly around
		_end += dt
		var q := smoothstep(0, 1.6, _end)
		eye = p + Basis(Vector3.UP, _yaw + q * (2.45 + minf(_end, 12) * (.0 if calm else .07))) * Vector3(0, lerpf(UP, 1.5, q), lerpf(BACK, 4.4, q))
		to = to.lerp(p + Vector3.UP * 1.1, q)
	eye = _free(eye, p)
	global_position = eye
	look_at(to)
	_shake = maxf(0, _shake - dt * 1.6)
	if _shake > 0: global_position += (basis.x * randfn(0, .2) + basis.y * randfn(0, .2)) * _shake
	var want := 68.0 + (4.0 * fast if not calm else 0.0) + (6.0 if kart.boost > 0 and not calm else 0.0)
	_fov = lerpf(_fov, want, 1 - exp(-(9.0 if want > _fov else 3.0) * dt))
	fov = _fov if not wide else _fov * .76

func _free(e: Vector3, from: Vector3) -> Vector3:      # not beyond the wall, not under the road
	var w = kart.track.ways[kart.way]
	var q: Array = w.find(e, kart.i)
	var side: float = w.at(w.wr if q[2] > 0 else w.wl, q[0], q[1]) - .35
	if absf(q[2]) > side and kart.track.ways.size() == 1 or absf(q[2]) > side + .6:
		var j: int = w.idx(q[0] + 1)
		e -= w.r[q[0]].lerp(w.r[j], q[1]).normalized() * signf(q[2]) * (absf(q[2]) - side)
	var y: float = lerpf(w.p[q[0]].y, w.p[w.idx(q[0] + 1)].y, q[1]) + 1.0
	e.y = maxf(e.y, maxf(y, from.y + .6) if kart.on_ground else y)
	return e

## Karts right in front of the lens are not drawn for this picture: each kart has its own layer.
func see(karts: Dictionary, bodies: Dictionary):
	var mask := 0xfffff & ~not_me
	var ahead := -global_basis.z
	var mine: float = (kart.global_position - global_position).dot(ahead)
	for id in karts:
		var k: Node3D = karts[id]
		if k == kart: continue
		var d := k.global_position + Vector3.UP * .9 - global_position
		if d.length_squared() > 30: continue
		var along := d.dot(ahead)
		if along > 0 and along < mine - .7 and absf((k.global_position - kart.global_position).dot(global_basis.x)) < .95: mask &= ~bodies[id].layer      # on my bumper: I want to see myself
		if along < minf(mine - .9, 3.4) and (d - ahead * along).length() < 1.1 + maxf(0, along) * .75: mask &= ~bodies[id].layer
	cull_mask = mask
