extends Node3D
# Home with the front wall open: she sees herself in her own room, the way a dollhouse shows it. One camera, made of four
# numbers (where it looks, turn, tilt, distance). It follows her a little and comes to a full rest when she stands still,
# because home/outside_view.gd draws the street behind the windows again for every new pose. When she sits down it leans in
# (home/at_home.gd asks for that). D-pad left changes to her own eyes and back; the choice stays in the save.
# A child of the room, so it leaves with it. Walking: player/player.gd asks walk_direction() while p.house_view is set.
const FEEL = preload("res://player/feel_prefs.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const VISUAL = preload("res://player/first_person_visual.gd")
const FOV := 48.0
const MIDDLE := Vector3(0, 0.42, -0.3)   # what the camera looks at while she stands in the middle of the room
const PITCH := 0.66
const DIST := 8.1
const TURN := 0.72                       # rad, as far as the right stick turns the room either way
const WALK := 0.66                       # of the walking speed outside: a room is small
const EASE := 3.4

var home: Node
var room: Node3D
var cam := Camera3D.new()
var eyes := false
var leaning := {}                        # {at, yaw, pitch, dist, still} while she sits, lies, plays or looks at the board
var _at := MIDDLE
var _yaw := 0.0
var _pitch := PITCH
var _dist := DIST
var _lens := Vector3(FOV, 0, 0)          # angle and the two offsets; only the way back from decorating changes them
var _turn := 0.0                         # her own turning of the room, kept until she leaves
var _boom := 0.0                         # -1 close and low .. 1 far and high
var _look := Vector2.ZERO                # mouse and touch since the last frame
var _light := Vector2(-1, -1)            # night and lamps, as the picture shows them now
var _riders: Array = []
var _guests_t := 0.0
var _eye_yaw := 0.0
var _eye_pitch := 0.0
var _mask := cam.cull_mask

# The look of the room from outside its walls, by day and by lamp light (the decorating tool uses the same).
static func light(night := 0.0, sun: DirectionalLight3D = null) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("313927")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	balance_sun(env, sun)
	tune(env, night)
	return env

# Without outdoor shadows the sun also lights the whole room through the
# roof. Leave headroom for pale paint and quilt details on those devices.
static func balance_sun(env: Environment, sun: DirectionalLight3D):
	var direct := 0.
	if sun and sun.visible and not sun.shadow_enabled:
		direct = clampf(sun.light_energy / 2.12, 0., 1.)
	env.tonemap_exposure = lerpf(.78, .63, direct)
	env.tonemap_white = lerpf(1., 2.35, direct)

# lamps: 0 while she sleeps. What is left then is the moon and the last of the fire.
static func tune(env: Environment, night: float, lamps := 1.0):
	env.background_color = Color("313927").lerp(Color("1b2029"), night)
	env.ambient_light_color = Color("fff3e0").lerp(Color("c9b6c4").lerp(Color("8fa3d6"), 1.0 - lamps), night)
	env.ambient_light_energy = lerpf(.38, lerpf(.15, .21, lamps), night)

func _ready():
	name = "HouseView"
	cam.name = "HouseCam"
	cam.fov = FOV
	cam.environment = light(0., home.main.env.get("sun") if home.main.env else null)
	add_child(cam)
	eyes = not shared() and str(home.state().get("view", "")) == "eyes"
	_dist = DIST + (0.0 if FEEL.reduce_motion() else 1.1)   # comes a little closer while the picture opens
	_at = _rest()
	_pose()
	if not eyes: take()

func _exit_tree():
	_release_riders()

func _release_riders():
	for r in _riders:
		if not is_instance_valid(r) or r.get("house_view") != self: continue
		r.house_view = null
		if r.coop_index > 0:
			r.indoors = false
			r._cam_fresh = true
	_riders.clear()

# --- who walks by this camera -------------------------------------------------------------------------------------------
func take():
	_join(home.main.me())
	_invite()
	cam.make_current()
	room.open_front(true)

# Player 2 shares this one picture, so the same camera says where the second stick points.
func shared() -> bool:
	var coop = home.main.get("coop")
	return coop != null and coop.active()

func _invite():
	var coop = home.main.get("coop")
	if coop == null: return
	for m in coop.members:
		if is_instance_valid(m.rider): _join(m.rider)

func _join(r: Node3D):
	if r == null or r in _riders: return
	if r != home.main.me() and not r.indoors: home.welcome_guest(r)
	_riders.append(r)
	r.house_view = self

func hand_back():
	_release_riders()
	room.open_front(false)
	var p: Node3D = home.main.me()
	if p and p.get("cam"):
		p.cam.make_current()
		p._cam_fresh = true

func toggle():
	if shared(): return
	eyes = not eyes
	home.state().view = "eyes" if eyes else "house"
	home.commit("")
	var p: Node3D = home.main.me()
	if eyes:
		_eye_yaw = 0.0
		_eye_pitch = 0.05
		if leaning.is_empty(): hand_back()
	else:
		if p: VISUAL.apply(p, false)
		take()

func walk_direction(stick: Vector2) -> Vector3:
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var way := right * stick.x + right.cross(Vector3.UP) * stick.y
	return way.limit_length(1.0) * WALK

# --- leaning in -----------------------------------------------------------------------------------------------------------
# at: room-local; yaw: from which side (0 = the open front). With somebody else in the room the picture stays wide.
# still: something to look at. The picture cuts there and back and does not turn around it.
func lean(at: Vector3, yaw: float, pitch: float, dist: float, still := false):
	leaning = {"at": at, "yaw": yaw, "pitch": pitch, "dist": dist, "still": still}
	_eye_yaw = 0.0
	_eye_pitch = 0.05
	cam.make_current()
	room.open_front(true)
	if still:
		_join(home.main.me())            # her own camera rests meanwhile, also when she looks through her own eyes
		_boom = 0.0
		_follow(99.0)

func lean_back():
	if leaning.is_empty(): return
	var still: bool = leaning.still
	leaning = {}
	var p: Node3D = home.main.me()
	if p: VISUAL.apply(p, false)
	if eyes: hand_back()
	elif still:
		_boom = 0.0
		_follow(99.0)

func company() -> bool:
	for r in _riders:
		if is_instance_valid(r) and r != home.main.me() and room.to_local(r.global_position).distance_to(leaning.get("at", Vector3.ZERO)) > 1.9: return true
	return false

# Where the camera wants to look when nobody asks for anything else: halfway to her, never out through a side wall.
func _rest() -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for r in _riders:
		if is_instance_valid(r):
			sum += room.to_local(r.global_position)
			n += 1
	if n == 0 and home.main.me():
		sum = room.to_local(home.main.me().global_position)
		n = 1
	var l := sum / maxi(1, n)
	return MIDDLE + Vector3(clampf(l.x * .42, -1.7, 1.7), 0, clampf(l.z * .36, -1.2, 1.0))

# --- per frame -------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	if not is_instance_valid(home) or home.placing or home.room != room: return
	var p: Node3D = home.main.me()
	if p == null: return
	_guests_t -= dt
	if _guests_t <= 0.0:
		_guests_t = 0.5
		_riders = _riders.filter(func(r): return is_instance_valid(r))
		# Preserve the saved solo view across drop-in and drop-out.
		var want_eyes: bool = not shared() and home.state().get("view", "") == "eyes"
		if want_eyes != eyes:
			eyes = want_eyes
			if not eyes: take()
			elif leaning.is_empty(): hand_back()
		elif not eyes: _invite()
	if eyes and leaning.is_empty(): return   # the rider's own camera has the picture
	if get_viewport().get_camera_3d() == p.cam: cam.make_current()   # back from photo mode or a story scene
	if get_viewport().get_camera_3d() != cam: return
	_steer(p, dt)
	if eyes and not leaning.still: _through_her_eyes(p)
	else:
		cam.cull_mask = _mask
		_follow(dt)
	var now := Vector2(home.main.env.night, room.lamps) if home.main.env else Vector2(0, 1)
	if not now.is_equal_approx(_light):
		_light = now if _light.x < 0.0 else _light.move_toward(now, dt * 3.0)
		tune(cam.environment, _light.x, _light.y)

func _steer(p: Node3D, dt: float):
	var look := _look + TOUCH.take_look() * .006
	_look = Vector2.ZERO
	p._mouse_look = Vector2.ZERO
	if not ControllerUI.blocks_gameplay():
		var k: float = FEEL.camera_sensitivity() * dt
		look += Vector2(p.stick_curve(p._iax("look_left", "look_right")) * 1.7, p.stick_curve(p._iax("look_up", "look_down")) * 1.2) * k
	if look == Vector2.ZERO: return
	if eyes:
		_eye_yaw = clampf(_eye_yaw - look.x, -1.5, 1.5)
		_eye_pitch = clampf(_eye_pitch + look.y, -.9, .9)
	else:
		_turn = clampf(_turn - look.x, -TURN, TURN)
		_boom = clampf(_boom + look.y, -1.0, 1.0)

func _follow(dt: float):
	var at := _rest()
	var yaw := _turn
	var pitch := PITCH + _boom * (.27 if _boom > 0.0 else .24)
	var dist := DIST + _boom * (1.9 if _boom > 0.0 else 3.1)
	if _boom < 0.0:   # close: look at her, not at the middle of the room
		var p: Node3D = home.main.me()
		at = at.lerp(room.to_local(p.global_position) + Vector3.UP * .8, -_boom * .85)
	if not leaning.is_empty() and not company():
		at = leaning.at
		yaw = leaning.yaw + (0.0 if leaning.still else _turn)
		pitch = leaning.pitch if leaning.still else clampf(leaning.pitch + _boom * .3, .08, 1.2)
		dist = leaning.dist * (1.0 + _boom * .3)
	elif at.x + sin(yaw) * cos(pitch) * dist > ROOM_SIDE: at.x = ROOM_SIDE - sin(yaw) * cos(pitch) * dist
	elif at.x + sin(yaw) * cos(pitch) * dist < -ROOM_SIDE: at.x = -ROOM_SIDE - sin(yaw) * cos(pitch) * dist
	var k := 1.0 if FEEL.reduce_motion() else 1.0 - exp(-EASE * dt)
	yaw = _yaw + wrapf(yaw - _yaw, -PI, PI)
	var lens := Vector3(FOV, 0, 0)
	if _at.distance_to(at) + absf(_yaw - yaw) + absf(_pitch - pitch) + absf(_dist - dist) + _lens.distance_to(lens) * .1 < .006:
		if _at == at and _dist == dist and _pitch == pitch and _yaw == yaw and _lens == lens: return
		k = 1.0
	_at = _at.lerp(at, k)
	_yaw = lerpf(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch, k)
	_dist = lerpf(_dist, dist, k)
	_lens = _lens.lerp(lens, k)
	_pose()

const ROOM_SIDE := 4.36   # the camera stays between the side walls, or one of them would vanish while she walks

func _pose():
	cam.fov = _lens.x
	cam.h_offset = _lens.y
	cam.v_offset = _lens.z
	cam.position = _at + Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	cam.basis = Basis.looking_at(_at - cam.position, Vector3.UP)

func _through_her_eyes(p: Node3D):
	VISUAL.apply(p, true)
	cam.cull_mask = p.cam.cull_mask if p.cam else cam.cull_mask
	var sk: Skeleton3D = p.rider_skel
	var head := sk.find_bone("head") if sk else -1
	var eye: Vector3 = p.global_position + Vector3.UP * 1.2
	if head >= 0: eye = (sk.global_transform * sk.get_bone_global_pose(head)).origin + Vector3.UP * .10
	var way: float = p.global_rotation.y + _eye_yaw
	cam.fov = 66.0
	var pose := Transform3D(Basis(Vector3.UP, way) * Basis(Vector3.RIGHT, -_eye_pitch), eye)
	if not cam.global_transform.is_equal_approx(pose): cam.global_transform = pose

# The overview for decorating begins where this camera stands and hands it back afterwards.
func pose_numbers() -> Array:
	return [_at, _yaw, _pitch, _dist, _lens]

func resume(numbers := []):
	if eyes:
		hand_back()
		return
	if not numbers.is_empty():
		_at = numbers[0]
		_yaw = numbers[1]
		_pitch = numbers[2]
		_dist = numbers[3]
		_lens = numbers[4]
		_light = Vector2(0, 1)           # all lights were on up there
		_pose()
	_riders.clear()
	take()

func _unhandled_input(e: InputEvent):
	if not is_instance_valid(home) or home.placing or (eyes and leaning.is_empty()): return
	if ControllerUI.blocks_gameplay() or get_tree().paused: return
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION and (e.button_mask & MOUSE_BUTTON_MASK_RIGHT or eyes):
		_look += e.relative * .0032
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_look.y += -.14 if e.button_index == MOUSE_BUTTON_WHEEL_UP else .14
