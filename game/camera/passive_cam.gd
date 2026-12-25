# b36 CAMERA (Bennett: "When riding in bus and when reading book / other actions, enable perspective change input
# (so I can pan around and look from different angles)."): an orbit camera for the passive states where the rider
# cannot steer and player.gd's follow camera does not run (the rider is `parked`):
#   ride      aboard a Greenlink bus or the trolley (content.riding)     orbit the vehicle; its own chase view otherwise
#   pedicab   a Bike Taxi passenger (crowd/pedicab.gd job "ride")        orbit the cab; its own chase view otherwise
#   coop      a co-op trishaw passenger (net.gd riding_with)             chase view behind the trishaw, orbit on input
#   seat      a bench, picnic table, patio or hammock (interact/sit.gd)  orbits sit.gd's SitCam around the rider
#   action    an Actions-menu activity: read, wave, eat, fish, yoga...   orbit the rider (the camera was frozen)
# Swimming, gliding, the zip line and the rope already run player._follow_cam, which takes the same look input.
# Input: right-mouse drag (as on foot), the right stick, a one-finger drag outside the UI (touch_controls' look area);
# zoom with the mouse wheel, keys Z / X (photo_zoom_out / photo_zoom_in), a pad's R3 (steps near -> far, eased) or a
# two-finger pinch. Not LB / RB: those are the map and photo mode on a pad (the same press would open them too), and
# R3's trick never fires while parked. A screen that captures the shoulders ("shoulder_capture") keeps us out.
# The orbit starts from wherever the camera is (no jump); pitch is clamped, yaw goes all the way round and is kept
# relative to the vehicle's heading, so the view turns with the bus. While the rider is carried (bus, trolley, cab,
# co-op) the orbit eases back to the default view after IDLE_RETURN s without input. When the state ends player.gd
# (_follow_cam -> cam_take_over) continues from the orbit pose and eases back behind the rider.
# Camera owners win: it only drives the rider's camera (or the SitCam) while that is the viewport's current camera,
# and never under a modal screen, the map, pause, photo mode, a cutscene, a conversation, a concert or the free-fly.
# Child of the local rider (player.gd _ready); process_priority runs it after every system that frames the camera.
extends Node

const IDLE_RETURN := 4.0     # s without input while carried before the view eases back
const BLEND_OUT := 1.4       # s for that ease
const PITCH_MIN := -10.0     # deg
const PITCH_MAX := 65.0
const ZOOM_MIN := 0.6        # x the state's base distance
const ZOOM_MAX := 1.5
const STICK := Vector2(2.4, 1.6)  # rad/s at full deflection, as player._follow_cam
const MOUSE := Vector2(0.005, 0.004)
const TOUCH_GAIN := Vector2(0.0055, 0.0045)
const TOUCH = preload("res://ui/touch_controls.gd")

var p: CharacterBody3D
var kind := ""               # the passive state this frame ("" = none or blocked)
var driving := false         # this node wrote the camera last frame
var handoff := false         # player._follow_cam continues from last_xf when the state ends (orbited, or carried)
var orbiting := false        # the player's orbit is active (weight w)
var w := 0.0
var yaw := 0.0               # relative to the reference heading, rad
var pitch := 0.3
var zoom := 1.0
var idle := 0.0
var last_xf := Transform3D()
var moved := 0               # checks: frames the orbit changed the camera
var _zoom_in := 0.0          # wheel / pinch steps since the last frame
var _touches := {}           # index -> position, for the pinch
var _pinch := 0.0
var _last_kind := ""         # survives a menu or photo mode over the same state
var _r3 := false             # a pad R3 press this frame: step the zoom
var _zoom_goal := -1.0       # R3's eased zoom target (x base), -1 = none
const ZOOM_STEPS := [0.6, 1.0, 1.5]

func _init():
	name = "PassiveCam"
	process_priority = 1100  # after photo mode (1000), sit.gd, content.gd, pedicab.gd

func _ready():
	p = get_parent()
	add_to_group("passive_cam")

func _main() -> Node:
	return get_node_or_null("/root/Main")

func _terrain() -> Object:
	var m := _main()
	var wn = m.get_node_or_null("World") if m else null
	return wn.get("terrain") if wn else null

func _sit() -> Node:
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	return ex.get("sit") if ex else null

# The passive state: {kind, pivot, ref (heading, rad), base (m), carried, writer, min_arm, cam}, or {}.
func state() -> Dictionary:
	if p == null or p.cam == null or not p.parked:
		return {}
	var m := _main()
	if m == null or blocked(m):
		return {}
	var vc: Camera3D = p.cam.get_viewport().get_camera_3d()
	var c = m.get("content")
	var sit := _sit()
	if sit and sit.get("seated") and is_instance_valid(sit.get("cam")) and vc == sit.cam:
		return {"kind": "seat", "pivot": p.global_position + Vector3.UP * 1.0, "ref": p.global_rotation.y, "base": 3.6,
			"carried": false, "writer": true, "min_arm": 0.5, "cam": sit.cam}
	if vc != p.cam:
		return {}  # another camera owns the view (build mode, home placement, a mission, the overlook pan...)
	var carrier = p.get("carried_by")
	if is_instance_valid(carrier) and carrier.is_inside_tree() and carrier.mode in ["trishaw", "jetpack"]:
		var pivot: Vector3 = carrier.global_position + Vector3.UP * 1.6
		if carrier.mode == "jetpack": pivot = (carrier.global_position + p.global_position) * 0.5 + Vector3.UP * 1.6
		var st := {"kind":"local_"+str(carrier.mode),"pivot":pivot,"ref":_heading(carrier),"base":6.0,
			"carried":true,"writer":false,"min_arm":1.5,"cam":p.cam,"body":carrier}
		if carrier.mode == "trishaw": st.merge(preload("res://coop/shared_view.gd").seat_view(carrier), true)
		return st
	# Shared world activities and online transport belong to the primary local rider.
	if int(p.coop_index) > 0: return {}
	if c and c.get("riding") is Dictionary and is_instance_valid(c.riding.get("node")):
		var n: Node3D = c.riding.node
		return {"kind": "ride", "pivot": n.global_position + Vector3.UP * 2.2, "ref": _heading(n), "base": 16.0,
			"carried": true, "writer": true, "min_arm": 7.0, "cam": p.cam, "body": n}
	var crowd := get_node_or_null("/root/Crowd")
	var pc = crowd.get("pedicab") if crowd else null
	if pc and pc.get("job") is Dictionary and pc.job.get("state") == "ride" and is_instance_valid(pc.job.cab.get("node")):
		var cab: Node3D = pc.job.cab.node
		return {"kind": "pedicab", "pivot": cab.global_position + Vector3.UP * 1.5, "ref": _heading(cab), "base": 7.0,
			"carried": true, "writer": true, "min_arm": 2.2, "cam": p.cam, "body": cab}
	var net := get_node_or_null("/root/Net")
	if net and is_instance_valid(net.get("riding_with")) and net.riding_with.is_inside_tree() and net.riding_with.mode == "trishaw":
		var tw: Node3D = net.riding_with
		return {"kind": "coop", "pivot": tw.global_position + Vector3.UP * 1.6, "ref": _heading(tw), "base": 6.0,
			"carried": true, "writer": false, "min_arm": 1.5, "cam": p.cam, "body": tw}
	var life = m.get("lifestyle")
	var acts = life.get("actions") if life else null
	if acts and acts.get("active") != "":
		return {"kind": "action", "pivot": p.global_position + Vector3.UP * 1.1, "ref": p.global_rotation.y, "base": 4.0,
			"carried": false, "writer": false, "min_arm": 0.5, "cam": p.cam}
	return {}

func blocked(m: Node) -> bool:
	if preload("res://ui/input_guard.gd").competition_active(m): return true
	if get_tree().paused or m.get("freecam") != null:
		return true
	if ControllerUI.blocks_gameplay():
		return true
	var mp = m.get("map")
	if mp and mp.visible:
		return true
	var mn = m.get("menus")
	if mn and (mn.get("pause_ui") or mn.get("title_ui")):
		return true
	for n in get_tree().get_nodes_in_group("shoulder_capture"):  # collection tabs, home placement, build mode, a concert
		if n.has_method("is_capturing_shoulder_input") and n.is_capturing_shoulder_input():
			return true
	var cs = m.get("cutscenes")
	if cs and cs.has_method("active") and cs.active():
		return true
	var c = m.get("content")
	if c and (c.get("photo_cam") != null or (c.get("talk") and c.talk.is_visible_in_tree()) or (c.get("menu") and c.menu.is_visible_in_tree())):
		return true
	var life = m.get("lifestyle")
	if life and (not (life.get("concert_return") as Dictionary).is_empty() or is_instance_valid(life.get("panel"))):
		return true
	return false

static func _heading(n: Node3D) -> float:
	var z := n.global_basis.z
	return atan2(z.x, z.z)

func _input(e: InputEvent):
	if p == null or not p.is_multiplayer_authority():
		return
	if int(p.coop_index) > 0 and not (e is InputEventJoypadButton or e is InputEventJoypadMotion): return
	if e is InputEventScreenTouch:
		if e.pressed: _touches[e.index] = e.position
		else: _touches.erase(e.index)
		_pinch = _pinch_span()
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position
		var span := _pinch_span()
		if _pinch > 0.0 and span > 0.0 and kind != "":
			_zoom_in += (span - _pinch) / 120.0
		_pinch = span
	elif e is InputEventMagnifyGesture and kind != "":
		_zoom_in += (e.factor - 1.0) * 4.0
	elif e is InputEventMouseButton and e.pressed and kind != "" and not _over_scroll():
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom_in += 1.0
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom_in -= 1.0
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_STICK and kind != "" and e.is_action(p._act("trick")):
		_r3 = true
	# sit.gd stands the rider up on any button or stick: the look / zoom inputs belong to the camera while seated
	if kind == "seat" and _is_look_event(e):
		get_viewport().set_input_as_handled()

static func _is_look_event(e: InputEvent) -> bool:
	if e is InputEventJoypadMotion:
		return e.axis == JOY_AXIS_RIGHT_X or e.axis == JOY_AXIS_RIGHT_Y
	if e is InputEventMouseButton:
		return e.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT] \
			or e.device == InputEvent.DEVICE_ID_EMULATION  # a touch drag to look (touch_controls) arrives as an emulated click too
	if e is InputEventMagnifyGesture or e is InputEventPanGesture:
		return true
	if e is InputEventJoypadButton:
		return e.button_index == JOY_BUTTON_RIGHT_STICK
	return e is InputEventKey and (e.is_action("photo_zoom_in") or e.is_action("photo_zoom_out"))

# The wheel over a scrolling panel (a log, a list) scrolls it, not the camera.
func _over_scroll() -> bool:
	var c := get_viewport().gui_get_hovered_control()
	while c:
		if c is ScrollContainer or c is ItemList or c is Tree or c is TextEdit or (c is RichTextLabel and c.scroll_active):
			return true
		c = c.get_parent() as Control
	return false

# Two fingers on the open screen; a thumb on the move stick or a touch button never counts (touch_controls.gd).
func _pinch_span() -> float:
	var tc = null
	var m := _main()
	var hud = m.get("hud") if m else null
	if hud and is_instance_valid(hud.get("touch")):
		tc = hud.touch
	var pts: Array[Vector2] = []
	for i in _touches:
		if tc and (i == tc.stick_touch or tc.buttons.any(func(b): return b.touch == i)):
			continue
		pts.append(_touches[i])
	if pts.size() != 2 or _touches.size() != 2:
		return 0.0
	return pts[0].distance_to(pts[1])

# Keys Z / X held (the photo_zoom actions' keyboard events; a pad's LB / RB are the map and photo mode).
static func _key_zoom() -> float:
	var z := 0.0
	for a in [["photo_zoom_in", 1.0], ["photo_zoom_out", -1.0]]:
		if not InputMap.has_action(a[0]): continue
		for ev in InputMap.action_get_events(a[0]):
			if ev is InputEventKey and (Input.is_physical_key_pressed(ev.physical_keycode) if ev.physical_keycode != KEY_NONE else Input.is_key_pressed(ev.keycode)):
				z += a[1]
				break
	return z

func _process(dt: float):
	if p == null or not p.is_multiplayer_authority() or p.cam == null:
		return
	var st := state()
	var k: String = st.get("kind", "")
	if k != "" and not ((st.pivot as Vector3).is_finite() and is_finite(st.ref)):
		return  # the carrier stands on a non-finite ground sample this frame: hold the last pose (no ray warnings)
	if k == "":
		kind = ""
		_zoom_in = 0.0
		_r3 = false
		_zoom_goal = -1.0
		if not p.parked:
			_last_kind = ""  # the state is over; player._follow_cam hands off from last_xf if driving
		elif driving or handoff:
			driving = false  # an owner took over (photo mode, a cutscene, a menu): let it, keep the orbit for after
			handoff = false
		return
	if p.visual: p.visual.visible = k != "ride"  # passive views frame the rider, including a first-person player's seat or hammock; aboard a bus her head would stand out of the roof
	preload("res://player/first_person_visual.gd").apply(p, false)
	if k != _last_kind:  # a new passive state: its own view first
		# Activities used to freeze the lens inside the moving rider's head.
		# Start outside the whole body, then keep the existing orbit controls.
		if k == "action":
			var pose := Transform3D(Basis(), st.pivot + p.global_basis.z * 3.6 + Vector3.UP * 1.1).looking_at(st.pivot)
			st.cam.global_transform = pose
			st.cam.fov = p.CAM_FOV
		orbiting = false
		w = 0.0
		driving = false
	kind = k
	_last_kind = k
	var cam: Camera3D = st.cam
	# input (the follow camera does not run while parked: take its mouse and touch look so nothing piles up)
	var look: Vector2 = TOUCH.take_look() * TOUCH_GAIN * TOUCH.look_sensitivity() + p._mouse_look * MOUSE if int(p.coop_index) == 0 else Vector2.ZERO
	p._mouse_look = Vector2.ZERO
	look += Vector2(p._iax("look_left", "look_right") * STICK.x, p._iax("look_up", "look_down") * STICK.y) * dt
	var zin := _zoom_in * 0.08 + (_key_zoom() * dt * 0.8 if int(p.coop_index) == 0 else 0.0)
	_zoom_in = 0.0
	if _r3:  # R3: the next step out (wraps to the nearest), eased
		_r3 = false
		var cur := zoom if orbiting else 1.0
		_zoom_goal = ZOOM_STEPS[0]
		for z in ZOOM_STEPS:
			if z > cur + 0.05:
				_zoom_goal = z
				break
	if absf(zin) > 0.0001:
		_zoom_goal = -1.0
	elif _zoom_goal > 0.0:
		zin = clampf(zoom - _zoom_goal, -dt * 1.2, dt * 1.2) if orbiting else 0.001
		if orbiting and absf(zoom - _zoom_goal) < 0.002:
			_zoom_goal = -1.0
	var chase: bool = st.carried and not st.writer  # nobody frames a co-op passenger: this node does
	if look != Vector2.ZERO or absf(zin) > 0.0001:
		if not orbiting or w < 1.0:
			_begin(st, cam.global_transform)
		idle = 0.0
		yaw = wrapf(yaw - look.x, -PI, PI)
		pitch = clampf(pitch + look.y, deg_to_rad(_pmin(st)), deg_to_rad(PITCH_MAX))
		zoom = clampf(zoom - zin, ZOOM_MIN, ZOOM_MAX)
		moved += 1
	elif orbiting:
		idle += dt
		if st.carried and idle > IDLE_RETURN:
			w = maxf(w - dt / BLEND_OUT, 0.0)
			if w <= 0.0:
				orbiting = false
	if not orbiting and not chase:
		driving = false
		last_xf = cam.global_transform
		handoff = st.carried  # off a bus / trolley / cab: the follow rig goes on from the vehicle's view, no 20 m cut
		return  # the state's own framing stands (the bus chase view, sit.gd's view, an action's still camera)
	var sys: Transform3D = _chase(st) if chase else cam.global_transform  # what the state wrote (or our last pose)
	var final := sys
	if orbiting:
		var u := w * w * (3.0 - 2.0 * w)
		final = sys.interpolate_with(_orbit(st), u)
	cam.global_transform = final
	p.cam_xf = final
	last_xf = final
	driving = true
	handoff = true

# Start the orbit from the camera's current pose around this state's pivot.
func _begin(st: Dictionary, from: Transform3D):
	if not from.origin.is_finite():
		from = _chase(st)
	var v: Vector3 = from.origin - st.pivot
	var d := v.length()
	if d < 0.05:
		v = Basis(Vector3.UP, st.ref) * Vector3(0, 0.2, 1)
		d = 1.0
	yaw = wrapf(atan2(v.x, v.z) - st.ref, -PI, PI)
	pitch = clampf(asin(clampf(v.y / d, -1.0, 1.0)), deg_to_rad(_pmin(st)), deg_to_rad(PITCH_MAX))
	zoom = clampf(d / st.base, ZOOM_MIN, ZOOM_MAX)
	orbiting = true
	w = 1.0

# A bus orbits from 16 m out: below ~22 deg the camera sits inside street-tree canopies (no colliders), so it stays above.
func _pmin(st: Dictionary) -> float:
	return 22.0 if st.get("kind") == "ride" else PITCH_MIN

func _orbit(st: Dictionary) -> Transform3D:
	return _pose(st, yaw, pitch, st.base * zoom)

func _chase(st: Dictionary) -> Transform3D:
	var at := _pose(st, st.get("aside", 0.0), deg_to_rad(14.0), st.base)
	return at.looking_at(st.toward) if st.has("toward") else at

# Spring-armed pose: a ray pivot -> camera stops 0.3 m short of what it hits (never nearer than min_arm, so the bus
# is always seen from outside), and the camera never dips under the terrain.
func _pose(st: Dictionary, y: float, pt: float, dist: float) -> Transform3D:
	var pivot: Vector3 = st.pivot
	var dir := Basis(Vector3.UP, st.ref + y) * Vector3(0.0, sin(pt), cos(pt))
	var arm := dist
	if p.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(pivot, pivot + dir * (dist + 0.3))
		var ex: Array[RID] = _excludes(st).duplicate()
		var hr := hole_terrain_rid(_terrain(), pivot, pivot + dir * dist)
		if hr.is_valid():
			ex.append(hr)
		q.exclude = ex
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			arm = maxf(st.min_arm, pivot.distance_to(hit.position) - 0.3)
	var t := _terrain()
	if st.get("kind") == "ride" and canopy_avoid:
		arm = _clear_of_canopy(pivot, dir, arm, st.min_arm, t)
		var wn = _main().get_node_or_null("World") if _main() else null
		if wn and wn.has_method("trees_near") and not wn.tree_spots.is_empty() and _canopy_hit(wn, pivot + dir * arm, t):
			# even the shortest arm is inside a crown: dip under its base (a lower pitch)
			for k in range(1, 15):  # the smallest pitch change that clears it, down first
				var done := false
				for sg in [-1.0, 1.0]:
					var pt2: float = pt + sg * deg_to_rad(4.0) * k
					if pt2 < deg_to_rad(5.0) or pt2 > deg_to_rad(PITCH_MAX):
						continue
					var d2 := Basis(Vector3.UP, st.ref + y) * Vector3(0.0, sin(pt2), cos(pt2))
					if not _canopy_hit(wn, pivot + d2 * arm, t):
						dir = d2
						done = true
						break
				if done:
					break
	var at := pivot + dir * arm
	if t and t.has_method("height"):
		at.y = maxf(at.y, t.height(at.x, at.z) + 0.35)
	if (pivot - at).length() < 0.01:
		return Transform3D(Basis(), at)
	return Transform3D(Basis.looking_at(pivot - at, Vector3.UP), at)

# Tree crowns have no colliders (street trees and the streamed aerial forest alike are MultiMesh cells), so the spring arm
# lets a bus orbit end up inside one. world.tree_spots / tree_species list every built tree; its crown is an ellipse
# from 0.28 h to h above the foot, radius ~0.36 h (pines 0.22 h, h = the mesh height x1.15 for the planting scale). The
# camera walks in toward the bus until it is outside every crown; if even min_arm is inside one, it dips below the crown
# base (a lower pitch) instead. The result eases out again slowly, so passing a tree never pops.
const CANOPY = preload("res://camera/canopy.gd")
var canopy_avoid := true   # tests turn it off to measure the raw orbit pitch
func _canopy_hit(wn: Node, at: Vector3, _t: Object) -> bool:
	return CANOPY.is_in_canopy(at, wn)

var _canopy_arm := -1.0
func _clear_of_canopy(pivot: Vector3, dir: Vector3, arm: float, min_arm: float, t: Object) -> float:
	var m := _main()
	var wn = m.get_node_or_null("World") if m else null
	if wn == null or not wn.has_method("trees_near") or wn.tree_spots.is_empty():
		_canopy_arm = -1.0
		return arm
	var a := arm
	while _canopy_hit(wn, pivot + dir * a, t) and a > min_arm + 0.01:
		a = maxf(min_arm, a - 1.0)
	# ease: in at once, out slowly (3 m/s)
	var dt := get_physics_process_delta_time()
	if _canopy_arm >= 0.0 and a > _canopy_arm:
		a = minf(a, _canopy_arm + 3.0 * dt)
	_canopy_arm = a
	return a

# Terrain3D writes its control holes (the Falls gorge) into the collision heightmap as NaN heights, and GodotPhysics
# prints "Vector3 cannot be normalized" for every ray that crosses those cells (once per frame per camera at the Falls).
# The gorge has its own authored colliders, and both cameras clamp to terrain.height() anyway, so a camera ray near a
# hole leaves the Terrain3D body out. Elsewhere it is unchanged. Returns that body's RID, or an empty RID.
static func hole_terrain_rid(terrain: Object, a: Vector3, b: Vector3) -> RID:
	if terrain == null or not is_instance_valid(terrain):
		return RID()
	var t3d = terrain.get("t3d")
	var holes = terrain.get("_holes")
	if t3d == null or not (holes is Array) or (holes as Array).is_empty():
		return RID()
	var mid := (a + b) * 0.5
	var r := a.distance_to(b) * 0.5 + 3.0 * float(terrain.get("px") if terrain.get("px") != null else 4.0)
	for h in holes:
		var local: Vector3 = (h[0] as Transform3D).affine_inverse() * mid
		var half: Vector2 = h[1]
		if absf(local.x) < half.x + r and absf(local.z) < half.y + r:
			var col = t3d.get_collision()
			return col.get_rid() if col else RID()
	return RID()

# The rider and the vehicle carrying it (its own colliders would pin the arm at min_arm), cached per vehicle.
var _ex_for: Object = null
var _ex: Array[RID] = []
func _excludes(st: Dictionary) -> Array[RID]:
	var b = st.get("body")
	if not is_instance_valid(b):
		return [p.get_rid()]
	if b != _ex_for:
		_ex_for = b
		_ex = [p.get_rid()]
		if b is CollisionObject3D: _ex.append(b.get_rid())
		for n in (b as Node).find_children("*", "CollisionObject3D", true, false):
			_ex.append((n as CollisionObject3D).get_rid())
	return _ex

# player._follow_cam calls this once the state is over: the last pose to continue from (and stops driving).
func release() -> Transform3D:
	driving = false
	handoff = false
	orbiting = false
	w = 0.0
	_ex_for = null
	_ex.clear()
	return last_xf
