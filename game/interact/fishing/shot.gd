extends RefCounted
# The view of somebody who fishes alone: over her shoulder down to the float, and in front of her when she holds something
# up. It glides from one to the other; with reduced motion it is simply there. On a shared or divided screen everybody keeps
# the camera they have.
const FEEL = preload("res://player/feel_prefs.gd")
const BODY = preload("res://player/first_person_visual.gd")
const SOFT := 3.1              # 1/s
var cam: Camera3D
var _p: Node3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _fov := 55.0
var _want_from := Vector3.ZERO
var _want_to := Vector3.ZERO
var _want_fov := 50.0
var _t := 0.0

func begin(p: Node3D, main: Node):
	_p = p
	var now := p.get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.name = "FishingCam"
	cam.far = now.far if now else 4000.0
	cam.near = now.near if now else .05
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	main.add_child(cam)
	if now:
		_from = now.global_position
		_to = _from - now.global_basis.z * 5.0
		_fov = now.fov
		cam.attributes = now.attributes
		if FEEL.first_person():              # she steps out of her own eyes to be seen
			p.visual.visible = true
			BODY.apply(p, false)
			_from = p.global_position + Vector3.UP * 1.9 + p.global_basis.z * 1.2
	_place()
	cam.make_current()

# From here, to there. Walls and trees between her and the camera bring it nearer.
func aim(from: Vector3, to: Vector3, fov: float):
	var head := _p.global_position + Vector3.UP * 1.5
	var ray := PhysicsRayQueryParameters3D.create(head, from)
	ray.exclude = [_p.get_rid()]
	var hit := _p.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): from = head.lerp(hit.position, .86)
	_want_from = from
	_want_to = to
	_want_fov = fov
	_t = 0.0

func tick(dt: float):
	if not is_instance_valid(cam): return
	_t += dt
	var u := 1.0 if FEEL.reduce_motion() else 1.0 - exp(-SOFT * minf(1.0, .25 + _t * 1.6) * dt)
	_from = _from.lerp(_want_from, u)
	_to = _to.lerp(_want_to, u)
	_fov = lerpf(_fov, _want_fov, u)
	_place()

func _place():
	cam.fov = _fov
	if _from.distance_to(_to) > .05: cam.look_at_from_position(_from, _to)

func end():
	if is_instance_valid(cam):
		if is_instance_valid(_p) and is_instance_valid(_p.cam) and cam.current:
			_p.cam.global_transform = cam.global_transform
			if _p.has_method("cam_take_over") and not FEEL.first_person(): _p.cam_take_over(cam.global_transform)
			_p.cam.make_current()
		cam.queue_free()
	cam = null
