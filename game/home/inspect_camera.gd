extends RefCounted
# A bounded inspection camera shared by the room editor and furniture previews.
var camera: Camera3D
var center := Vector3.ZERO
var target := Vector3.ZERO
var yaw := 0.0
var pitch := 0.65
var distance := 8.0
var base_distance := 8.0
var min_distance := 2.0
var max_distance := 20.0
var pan_bounds := Vector3.ONE * 3.0
var floor_pan := false
var start_pose := Transform3D.IDENTITY
var _drag := 0
var _last := Vector2.ZERO
var _start := Vector2.ZERO
var _moved := false
var _touches := {}
var _multi := false
var tapped := false
var tap_button := 0

# Fit a model in a resizable catalog preview. A floor rug and a tall shelf
# need different angles. Include depth when projecting the box corners.
func frame_piece(cam: Camera3D, pv: Dictionary, window: Control):
	cam.fov = float(pv.fov)
	cam.near = .022
	var visual := (pv.model as Node).get_node_or_null("Mesh") as MeshInstance3D
	if not visual or not visual.mesh or window.size.x<2 or window.size.y<2:
		setup(cam,pv.target,pv.camera)
		return
	var box := visual.get_aabb()
	var focus := box.get_center()
	var flat: bool = box.size.y<box.size.z*.18 and not pv.get("wall",false)
	var dir := Vector3(.32,.104,.98) if pv.get("wall",false) else Vector3(.321,.43,1.)
	if flat: dir = Vector3(.208,1.645,.94)
	dir = dir.normalized()
	var orientation := Basis.looking_at(-dir).inverse()
	var tangent := tan(deg_to_rad(cam.fov)*.5)
	var aspect := window.size.aspect()
	var away := .21
	for corner in 8:
		var v := orientation*(box.get_endpoint(corner)-focus)
		var edge := maxf(absf(v.x)/aspect,absf(v.y))
		away = maxf(away, v.z+1.093*edge/tangent)
	setup(cam,focus,focus+dir*away)

func setup(cam: Camera3D, look: Vector3, from: Vector3, floor_only := false):
	camera = cam
	center = look
	target = look
	var offset := from - look
	distance = offset.length()
	base_distance = distance
	min_distance = distance * 0.35
	max_distance = distance * 2.2
	pan_bounds = Vector3.ONE * distance * 0.55
	floor_pan = floor_only
	if floor_pan: pan_bounds = Vector3(5.0, 0.0, 4.0)
	yaw = atan2(offset.x, offset.z)
	pitch = asin(offset.y / maxf(0.001, distance))
	apply()
	start_pose = camera.transform

func apply():
	if not is_instance_valid(camera): return
	camera.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.look_at(camera.get_parent_node_3d().to_global(target) if camera.get_parent_node_3d() else target, Vector3.UP)

func orbit(delta: Vector2):
	yaw -= delta.x * 0.007
	pitch = clampf(pitch + delta.y * 0.006, 0.20 if floor_pan else -1.25, 1.35)
	apply()

func zoom(amount: float):
	distance = clampf(distance * exp(amount), min_distance, max_distance)
	apply()

func pan(delta: Vector2, height: float):
	var scale := 2.0 * distance * tan(deg_to_rad(camera.fov) * 0.5) / maxf(1.0, height)
	var right := camera.basis.x
	var up := camera.basis.y
	if floor_pan:
		right.y = 0.0
		up.y = 0.0
		up = up.normalized()
	target += (-right * delta.x + up * delta.y) * scale
	target = target.clamp(center - pan_bounds, center + pan_bounds)
	apply()

func reset():
	target = center
	var offset := start_pose.origin - center
	distance = base_distance
	yaw = atan2(offset.x, offset.z)
	pitch = asin(offset.y / distance)
	apply()

# True means the inspection surface owns this gesture. A short release is also exposed as a tap.
func input(event: InputEvent, height: float) -> bool:
	tapped = false
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed: zoom(-0.13 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.13)
			return true
		if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]: return false
		if event.pressed:
			_drag = MOUSE_BUTTON_MIDDLE if event.shift_pressed else event.button_index
			_last = event.position
			_start = _last
			_moved = false
			if event.double_click: reset(); _moved = true
		else:
			tapped = _drag != 0 and not _moved
			tap_button = event.button_index
			_drag = 0
		return true
	if event is InputEventMouseMotion and _drag != 0:
		var delta: Vector2 = event.position - _last
		_last = event.position
		_moved = _moved or event.position.distance_to(_start) > 5.0
		if _moved:
			if _drag == MOUSE_BUTTON_MIDDLE: pan(delta, height)
			else: orbit(delta)
		return true
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1: _start = event.position; _moved = false; _multi = false
			else: _multi = true
		else:
			tapped = _touches.has(event.index) and not _moved and not _multi
			tap_button = MOUSE_BUTTON_LEFT
			_touches.erase(event.index)
		return true
	if event is InputEventScreenDrag and _touches.has(event.index):
		var previous: Vector2 = _touches[event.index]
		var delta: Vector2 = event.position - previous
		_moved = _moved or event.position.distance_to(_start) > 5.0
		if _touches.size() == 1:
			if _moved: orbit(delta)
		else:
			for other in _touches:
				if other == event.index: continue
				var old_dist: float = previous.distance_to(_touches[other])
				var new_dist: float = event.position.distance_to(_touches[other])
				if old_dist > 8.0 and new_dist > 8.0: zoom(log(old_dist / new_dist))
				pan(delta * 0.5, height)
				break
		_touches[event.index] = event.position
		return true
	return false
