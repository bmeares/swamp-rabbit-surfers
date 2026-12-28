extends RefCounted
# THE TOUR (A Greenville Welcome, q_shannon_tour): one rule from the first stop to the trolley. The
# delegation follows you; lead them stop to stop along the gold line (rules.gd has the stops, the lines and
# every number). Two of them walk at your shoulders, where you see them, the others in pairs behind; the one group
# indicator shows how close they are. At a stop they gather and face the landmark, and so does the view while you stand
# still; one of them says one line, another photographs it, and the stop's lore card is filed (content.advance at the end
# of each quest step). Main Street: stand on the photographer's spot, see the six of them pose, and press Use once; the
# picture is held up for a moment. Then Shannon's e-bike (the switch-wheels card) and the same gold line past City Hall's
# welcome bags to the delegation's trolley.
# Phases: wait (the group stands at stop `at`, you are elsewhere), lead (on foot to stop at + 1), stop (the
# group's moment at a stop), press (the photo), admire (the picture in your hand), mount (the e-bike), ride (on wheels to
# stop at + 1), over.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const GOLD_LINE = preload("res://content/greenville_welcome/gold_line.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const GAZE = preload("res://content/gaze.gd")
const TURN = preload("res://content/turn_head.gd")
const HANDS = preload("res://content/handwork/body.gd")
const HELPERS = preload("res://content/story_helpers.gd")
const PICTURE = preload("res://content/handwork/picture.gd")
const PRINT = preload("res://content/print_card.gd")
const FIRST_RIDE_PATH := "res://content/first_ride.gd"
const PAIR := 2                      # so many walk beside you ...
const BESIDE_M := 2.6                # ... this far ahead of the group's head, which is level with you
const BESIDE_SIDE := 1.35            # m either side of you
const ASIDE_M := 1.4                 # so far off the line they still keep to your sides
const REAR_M := 4.0                  # the others come behind the lens (4.5 m behind you), never in front of it
const SLOT_GAP := 1.6                # m between the rows of the walking group
const SLOT_SIDE := .85               # m either side of the line
const LINE_S := 5.5                  # s a spoken line stays
const QUIET := ["stop", "press", "admire", "mount"]   # a guest speaks, the photo, the e-bike beside you: no note over them
const HEAD_UP := 2.0
const STANDING := .4                 # m/s
const ROLLING := 4.0                 # at the trolley the view turns to them while the e-bike still rolls out
const POSE_LEAN := .30               # rad: the six stand beside your head in the picture, not behind it
const POSE_PITCH := .10
const POSE_DIST := 3.4
const POSE_WIDE := 3.5               # m from the middle of the picture to its edge
const HOLD_UP := Vector3(0, 1.34, -.40)
const SLOT_V := 5.5                  # m/s: room to catch the group without outrunning the shortest jog stride
const SLOT_M := .65                  # lead the walker by this much so the inside of a bend allows a shorter step
const LOST_M := 14.0                 # a delegate this far from their place (held up by the ground) steps back into it
const LEVEL_M := 4.0                 # farther above or below than this is another level: the Main Street bridge runs 8 m over the trail
const RACK := Vector3(0, 1.0, .78)   # the bags ride on the e-bike's rear rack
const GREET_M := 28.0                # so near they see you coming
const BIKE_USE_M := 3.0
var mission: Node3D
var root: Node3D
var gw: Dictionary                   # qs.gw: {at, done, mounted, sum, time, seconds, bike}
var phase := ""
var group: Array = []
var leg_pts: Array = []
var leg_len := 0.0
var s_group := 0.0
var s_you := 0.0
var gap := 0.0
var line_node: Node3D
var uses := {}                       # stop index -> Use presses that did something there (the check: at most one)
var spot_ring: Node3D
var bike: Node3D
var bags_pile: Node3D
var bags_rack: Node3D
var trolley: Node3D
var _trolley := {}
var _hold := 0.0
var _phone: Node3D
var _capturing := false
var _speaker_i := -1
var _aside := 0.0                    # how far beside the line you walk
var _pace := 0.0                     # the walkers' forward pace through bends
var _glance_t := [0.0, 1.6]          # the two beside you look about while they walk
var _hands: RefCounted               # yours, with your phone up at the photo
var _my_phone: Node3D

func setup(owner: Node3D):
	mission = owner
	root = Node3D.new(); root.name = "Tour"; mission.add_child(root)
	gw = mission.progress()
	var at := int(gw.at)
	var d: Node = mission.delegates()
	if d: group = d.direct(self, ground(_stop(at).xz), Vector3.FORWARD)
	for i in group.size(): group[i].global_position = footing(_gather_spot(at, i))
	_trolley = RULES.trolley_spot()
	if at > RULES.PHOTO or (at == RULES.PHOTO and bool(gw.done)): _wheels_props()
	if at >= RULES.LAST and bool(gw.done):
		phase = "stop"
		_hold = 1.0
	elif at == RULES.LAST - 1 and bool(gw.done): _start_ride(RULES.LAST)
	elif at == RULES.PHOTO and bool(gw.done): _start_mount()
	else: phase = "wait"

func teardown():
	_lower_phone()
	mission.voices.hush()
	if is_instance_valid(bags_rack): bags_rack.queue_free()
	var p := rider()
	if is_instance_valid(p): p.visible = true
	var d: Node = mission.delegates()
	if d and d.director == self: d.undirect()
	group = []
	if is_instance_valid(root): root.queue_free()
	root = null

func _stop(k: int) -> Dictionary:
	var s: Dictionary = RULES.STOPS[clampi(k, 0, RULES.LAST)]
	if k == RULES.LAST: s = s.duplicate(); s.xz = _trolley.get("stop", s.xz)
	return s

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	if root == null: return
	if is_instance_valid(line_node): line_node.tick(dt, rider_xz())
	if phase in QUIET: mission.content.notes_wait()
	match phase:
		"wait": _wait(dt)
		"lead": _lead(dt)
		"stop": _stop_moment(dt)
		"press":
			_gathered(dt)
			_count(dt)
			_show_group(true)
			_aim(dt)
		"admire":
			_gathered(dt)
			_hold -= dt
			if _hold <= 0.0: _start_mount()
		"mount": _mount_tick(dt)
		"ride": _ride(dt)
	if phase in ["mount", "ride"] or (phase == "stop" and int(gw.at) > RULES.PHOTO): _queue_at_trolley(dt)
	if is_instance_valid(spot_ring): spot_ring.rotation.y += dt * .6

func _count(dt: float):
	gw.seconds = float(gw.get("seconds", 0.0)) + dt

func _wait(dt: float):
	var at := int(gw.at)
	_gathered(dt)
	mission.hud.show_group(false)
	if not _is_at(_stop(at).xz, RULES.MEET_M): return
	if bool(gw.done): _start_lead()
	else: _arrive(at)

# There, and not on a bridge above it: Main Street and the Liberty Bridge both cross over a stop.
func _is_at(xz: Vector2, near: float) -> bool:
	return rider_xz().distance_to(xz) <= near and absf(rider().global_position.y - ground(xz).y) < LEVEL_M

# --- leading: the group walks the line behind you ------------------------------------------------
func _start_lead():
	var k := int(gw.at) + 1
	leg_pts = RULES.leg(k)
	leg_len = RULES.length(leg_pts)
	s_group = 0.0
	s_you = 0.0
	_aside = 0.0
	_pace = 0.0
	phase = "lead"
	_build_line()

func _lead(dt: float):
	var k := int(gw.at) + 1
	_count(dt)
	s_you = RULES.project(leg_pts, rider_xz())
	var stop_xz: Vector2 = _stop(k).xz
	var at_stop := _is_at(stop_xz, RULES.ARRIVE_M)
	var was := s_group
	s_group = RULES.group_step(s_group, s_you, leg_len, at_stop, dt)
	_walk_group(dt, (s_group - was) / maxf(dt, .001))
	gap = RULES.gap(s_you, s_group)
	RULES.tally(gw, RULES.closeness(gap), dt)
	_show_group(true)
	if s_you < 2.0 and flat_speed() < STANDING:      # the way on, once everybody has seen what there was to see
		var on := RULES.point_at(leg_pts, 9.0)
		GAZE.toward(rider(), _yaw(rider_xz(), on), deg_to_rad(12.0), dt, 1.6)
	if at_stop and s_group >= leg_len - RULES.GROUP_ARRIVE_M: _arrive(k)

# b95: each delegate tracks their moving place at the group's own pace (plus a gentle pull for the distance off it),
# so they walk steadily with the group instead of dashing at SLOT_V and stopping (a jog-stop stutter).
func _walk_group(dt: float, pace := RULES.GROUP_V):
	var p := rider()
	var way := RULES.dir_at(leg_pts, s_you)
	var off_line := (rider_xz() - RULES.point_at(leg_pts, s_you)).dot(Vector2(-way.y, way.x))
	# Only mirror the guide's sideways steps at their shoulder. Further back, follow the line through a zigzag.
	var beside_weight := 1.0 - smoothstep(RULES.TRAIL_M, RULES.CLOSE_M, RULES.gap(s_you, s_group))
	_aside = lerpf(_aside, clampf(off_line, -ASIDE_M, ASIDE_M) * beside_weight, 1.0 - exp(-3.0 * dt))
	# Projecting the rider onto the next segment can briefly stall or jump at a corner.
	_pace = lerpf(_pace, pace, 1.0 - exp(-8.0 * dt))
	for i in group.size():
		var a: Node3D = group[i]
		var beside := i < PAIR
		var s := s_group + (BESIDE_M if beside else -REAR_M - float(i / 2 - 1) * SLOT_GAP)
		if s <= 0.0:           # not their turn yet: they set off in pairs
			face(a, p.global_position, dt)
			clip(a, "idle")
			continue
		s = minf(s, leg_len)
		var at := RULES.point_at(leg_pts, s)
		var dir := RULES.dir_at(leg_pts, s)
		var side := Vector2(-dir.y, dir.x) * ((BESIDE_SIDE if beside else SLOT_SIDE) * (1.0 if i % 2 == 0 else -1.0) + (_aside if beside else 0.0))
		if beside: _glance(i, a, p, dt)
		var goal := at + side
		if Vector2(a.global_position.x, a.global_position.z).distance_to(goal) > LOST_M:   # held up on a kerb or a slope: rejoin the group
			a.global_position = footing(ground(goal))
		var off := Vector2(a.global_position.x, a.global_position.z).distance_to(goal)
		var speed := _pace * minf(off / SLOT_M, 1.0) + 2.0 * maxf(off - SLOT_M, 0.0)
		if walk(a, Vector3(goal.x, a.global_position.y, goal.y), clampf(speed, .6, SLOT_V), dt):
			var to: Vector3 = p.global_position if p.global_position.distance_to(a.global_position) < 12.0 else a.global_position + Vector3(dir.x, 0, dir.y)
			face(a, to, dt)

# While they walk they look at whoever shows them round, at what comes next, or just ahead.
func _glance(i: int, a: Node3D, p: Node3D, dt: float):
	_glance_t[i] -= dt
	if _glance_t[i] > 0.0: return
	_glance_t[i] = randf_range(1.8, 3.6)
	var to := Vector3.INF
	var next: Vector3 = ground(_stop(int(gw.at) + 1).look) + Vector3.UP * 1.5
	if randf() < .5 or mission.voices.speaking(a): to = p.global_position + Vector3.UP * 1.5
	elif randf() < .5 and next.distance_to(a.global_position) < 60.0: to = next
	TURN.look(a, to)

func _eyes_front():
	for i in mini(PAIR, group.size()): TURN.look(group[i], Vector3.INF)

func _centre() -> Vector2:
	if group.is_empty(): return rider_xz()
	var c := Vector2.ZERO
	for a in group: c += Vector2(a.global_position.x, a.global_position.z)
	return c / group.size()

func _show_group(on: bool):
	var c := RULES.closeness(gap) if phase == "lead" else 1.0
	mission.hud.show_group(on, c, RULES.indicator_words(gap) if phase == "lead" else "With you")

# --- a stop: the group gathers, one line, the lore card ------------------------------------------------
func _arrive(k: int):
	var s := _stop(k)
	gw.at = k
	gw.done = not s.get("press", false)
	_clear_line()
	_eyes_front()
	gap = 0.0
	_put_phone_away()
	if str(s.speaker) == "Shannon" or group.is_empty(): mission.hud.say("Shannon (on the phone)" if str(s.speaker) == "Shannon" else "Delegate", str(s.line), LINE_S)
	else:
		_speaker_i = k % PAIR          # one of the two at your side: you see who is speaking
		mission.voices.say(group[_speaker_i], "Delegate", str(s.line), LINE_S, HEAD_UP)
	if not s.get("press", false) and not s.get("wheels", false): _photograph_landmark(k)
	mission.sound("ui_confirm", null, -8.0)
	if s.get("press", false):
		phase = "press"
		_photo_props()
	else:
		phase = "stop"
		_hold = RULES.STOP_HOLD_S
	save_now()
	if int(s.get("step", -1)) >= 0 and k != RULES.LAST: mission.advance_step()   # files this stop's lore card

func _stop_moment(dt: float):
	_count(dt)
	if int(gw.at) < RULES.PHOTO: _gathered(dt)
	_show_group(int(gw.at) < RULES.PHOTO)
	if flat_speed() < (ROLLING if int(gw.at) >= RULES.LAST else STANDING): _look_there(dt)
	_hold -= dt
	if _hold > 0.0: return
	_put_phone_away()
	if int(gw.at) >= RULES.LAST: _farewell()
	else: _start_lead()

# What the stop is about comes into the picture: the landmark, or the six of them at their trolley.
func _look_there(dt: float):
	var p := rider()
	var there: Vector3 = ground(_stop(int(gw.at)).look)
	if int(gw.at) >= RULES.LAST:
		var c := _centre()
		there = Vector3(c.x, p.global_position.y, c.y)
	var far := Vector2(there.x - p.global_position.x, there.z - p.global_position.z).length()
	if far < 1.5: return
	GAZE.toward(p, GAZE.yaw_to(p.global_position, there), clampf(atan2(p.global_position.y + 1.2 - there.y, far), .10, .36), dt, 1.6)

# One delegate photographs the landmark while another speaks (talk), the rest stand and look.
func _photograph_landmark(k: int):
	if group.size() <= PAIR: return
	var who: Node3D = group[PAIR + k % (group.size() - PAIR)]
	_phone = PROPS.phone(); who.add_child(_phone)
	_phone.position = Vector3(.1, 1.48, -.34)

func _put_phone_away():
	if is_instance_valid(_phone): _phone.queue_free()
	_phone = null
	_speaker_i = -1

# Standing places at stop k: either side of the stop, facing the landmark (the photo: the line on the lawn).
func _gather_spot(k: int, i: int) -> Vector3:
	if k == RULES.PHOTO:
		var side := Vector2(-RULES.PHOTO_FACE.y, RULES.PHOTO_FACE.x)
		var x := (float(i) - (RULES.GROUP - 1) * .5) * RULES.LINE_GAP
		return ground(RULES.PHOTO_LINE + side * x - RULES.PHOTO_FACE * (.35 if i % 2 == 1 else 0.0))
	var s := _stop(k)
	var c: Vector2 = s.xz
	var look: Vector2 = (s.look - c).normalized() if s.look.distance_to(c) > .5 else Vector2(0, -1)
	var side := Vector2(-look.y, look.x) * (1.0 if i % 2 == 0 else -1.0)
	var row := float(i / 2)
	return ground(c + side * (1.8 + row * 1.1) - look * (row * .5))

func _gathered(dt: float):
	var at := int(gw.at)
	var s := _stop(at)
	var p := rider()
	for i in group.size():
		var a: Node3D = group[i]
		if place(a, footing(_gather_spot(at, i)), RULES.GROUP_V, dt):
			var target: Vector3 = ground(s.look) if phase != "wait" or p.global_position.distance_to(a.global_position) > 15.0 else p.global_position
			if at == RULES.PHOTO: target = ground(RULES.STOPS[RULES.PHOTO].xz)
			face(a, target, dt)
			clip(a, "talk" if i == _speaker_i and mission.voices.speaking(a) else "idle")

# --- the photo (one Use on the photographer's spot) -------------------------------------------------
func _photo_props():
	if is_instance_valid(spot_ring): return
	spot_ring = PROPS.spot_ring(1.1); root.add_child(spot_ring)
	spot_ring.global_position = ground(RULES.STOPS[RULES.PHOTO].xz) + Vector3.UP * .06

func on_spot() -> bool:
	return phase == "press" and rider_xz().distance_to(RULES.STOPS[RULES.PHOTO].xz) <= RULES.PHOTO_SPOT_M

# On the spot you turn to the six of them, your phone goes up, and the view comes close enough to see their faces.
func _aim(dt: float):
	var p := rider()
	var ready := on_spot() and flat_speed() < STANDING and str(p.mode) == "walk"
	if not ready:
		_lower_phone()
		return
	var yaw := GAZE.yaw_to(p.global_position, ground(RULES.PHOTO_LINE))
	if absf(wrapf(yaw - p.rotation.y, -PI, PI)) > .02: p._face(rotate_toward(p.rotation.y, yaw, 4.0 * dt))
	GAZE.toward(p, yaw + POSE_LEAN, POSE_PITCH, dt, 2.6, POSE_DIST)
	if (_hands == null or _hands.rig() != p.rider_skel) and is_instance_valid(p.get("rider_skel")):
		if _hands: _hands.release()
		_hands = HANDS.new()
		_hands.attach(p.rider_skel)
		if not is_instance_valid(_my_phone):
			_my_phone = PROPS.phone()
			root.add_child(_my_phone)
	if _hands == null: return
	var at: Vector3 = p.global_transform * HOLD_UP
	_my_phone.global_transform = Transform3D(p.global_basis.orthonormalized() * Basis(Vector3.BACK, PI * .5), at)
	var side: Vector3 = p.global_basis.x.normalized() * .09
	_hands.reach("L", at + side, Vector3.UP)
	_hands.reach("R", at - side, Vector3.UP)

func _lower_phone():
	if _hands: _hands.release()
	_hands = null
	if is_instance_valid(_my_phone): _my_phone.queue_free()
	_my_phone = null

func snap():
	if not on_spot() or _capturing: return
	_capturing = true
	uses[RULES.PHOTO] = int(uses.get(RULES.PHOTO, 0)) + 1
	mission.sound("photo_shutter")
	mission.hud.flash()
	# Taken from where you stand, past the phone in your hands; near or far, the six fill the picture.
	var p := rider()
	var middle := ground(RULES.PHOTO_LINE)
	var on := Vector3(middle.x - p.global_position.x, 0, middle.z - p.global_position.z).normalized()
	var from: Vector3 = p.global_position + on * .8 + Vector3.UP * RULES.PHOTO_EYE_H
	var half := atan(POSE_WIDE / maxf(from.distance_to(middle), 3.0))
	var kept := []
	var meta: Dictionary = await PICTURE.take(mission, from, middle + Vector3.UP * 1.15, rad_to_deg(2.0 * atan(tan(half) / 1.6)), RULES.CAPTION,
		{"group_photo": RULES.QUEST, "ready": group.size(), "of": group.size()}, kept)
	_capturing = false
	if not is_instance_valid(root) or not is_instance_valid(mission) or not mission.is_inside_tree(): return   # the tour ended while the picture was being made
	_lower_phone()
	mission.record().photo = {"file": meta.file, "thumb": meta.thumb, "of": group.size()}
	mission.file_lore(int(RULES.STOPS[RULES.PHOTO].lore))
	if is_instance_valid(spot_ring): spot_ring.queue_free()
	gw.done = true
	save_now()
	_wheels_props()
	if kept.is_empty():
		_start_mount()
		return
	phase = "admire"
	_hold = RULES.ADMIRE_S
	PRINT.hold_up(mission.hud.root, kept[0], RULES.CAPTION, RULES.ADMIRE_S - .4).gone.connect(func(): _hold = minf(_hold, .4))

func capturing() -> bool:
	return _capturing

# --- Shannon's e-bike and the trolley ---------------------------------------------------------------
func _wheels_props():
	if is_instance_valid(trolley): return
	trolley = PROPS.trolley(); root.add_child(trolley)
	var xz: Vector2 = _trolley.xz
	trolley.global_position = ground(xz); trolley.rotation.y = float(_trolley.yaw)
	if int(gw.at) < RULES.LAST - 1:
		bags_pile = PROPS.bags(6); root.add_child(bags_pile)
		bags_pile.global_position = ground(RULES.STOPS[5].xz); bags_pile.rotation.y = PI * .3

func _start_mount():
	phase = "mount"
	if not gw.get("bike") is Array:
		var p := rider()
		var side := Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * RULES.BIKE_SIDE_M
		gw.bike = [rider_xz().x + side.x, rider_xz().y + side.y]
	bike = PROPS.ebike(); root.add_child(bike)
	bike.global_position = ground(_bike_xz())
	bike.rotation.y = _yaw(_bike_xz(), RULES.STOPS[5].xz)
	mission.hud.show_group(false)
	if not gw.get("bike_said", false):
		gw.bike_said = true
		mission.hud.say("Shannon (on the phone)", "Their trolley leaves soon, and the welcome bags are still here at City Hall. Take my e-bike; it's right beside you.", 5.0)
	_lesson()

func _bike_xz() -> Vector2:
	return Vector2(float(gw.bike[0]), float(gw.bike[1]))

func _lesson():
	var how := "tap the Wheels button" if PROMPTS.device() == "touch" else "press " + PROMPTS.key("cycle_mode")
	if ResourceLoader.exists(FIRST_RIDE_PATH): how = str(load(FIRST_RIDE_PATH).how())
	var use := PROMPTS.action("use")
	var body := "%s to switch to the e-bike, or %s beside it." % [how.left(1).to_upper() + how.substr(1), use.left(1).to_lower() + use.substr(1)]
	mission.hud.show_lesson(true, "SWITCH WHEELS", "Hop on Shannon's e-bike", body)

func _lend(p: Node3D):
	if "ebike" not in p.allowed: p.allowed.append("ebike")   # Shannon's loan (main._apply_play keeps it too)

func _mount_tick(_dt: float):
	var p := rider()
	_lend(p)
	_lesson()
	if str(p.mode) == "ebike": _mount()

func _mount():
	gw.mounted = true
	if is_instance_valid(bike): bike.visible = false
	mission.hud.show_lesson(false)
	mission.sound("bicycle_bell")
	save_now()
	_start_ride(5)

func _start_ride(k: int, courier: Node3D = null):
	phase = "ride"
	leg_pts = RULES.leg(k)
	leg_len = RULES.length(leg_pts)
	_build_line()
	if k == RULES.LAST: _carry_bags(courier if courier else rider())

func _carry_bags(p: Node3D):
	if not is_instance_valid(bags_rack):
		bags_rack = PROPS.bags(6, true); bags_rack.scale = Vector3.ONE * .55
		p.add_child(bags_rack)
	elif bags_rack.get_parent() != p:
		bags_rack.reparent(p, false)
	bags_rack.position = RACK

func friend_guide(_p: Node3D) -> Dictionary:
	if phase != "ride": return {}
	if int(gw.at) == RULES.PHOTO: return {"objective": "Bike to the City Hall bags", "at": ground(_stop(5).xz)}
	return {"objective": "Stop at the trolley with the bags", "at": ground(_stop(RULES.LAST).xz)}

func _ride(dt: float):
	var p := rider()
	_lend(p)
	_count(dt)
	mission.hud.show_group(false)
	var k := int(gw.at) + 1
	var goal: Vector2 = _stop(k).xz
	var reach := RULES.BAG_M if k == 5 else RULES.TROLLEY_M
	var arriving: Node3D
	# P1 leads and takes the photo. Once P1 has mounted, the two errands
	# share a single load. One rider can fetch it while another meets the trolley.
	var helpers := HELPERS.friends(mission.content.main)
	for q in helpers: _lend(q)
	if k == RULES.LAST:
		var carrier: Node = bags_rack.get_parent() if is_instance_valid(bags_rack) else null
		if carrier != p and carrier not in helpers: _carry_bags(p)
	for q: Node3D in [p] + helpers:
		if Vector2(q.global_position.x, q.global_position.z).distance_to(goal) >= reach: continue
		if q != p and (q.mode not in ["bike", "ebike", "cargo_bike"] or absf(q.global_position.y - ground(goal).y) >= LEVEL_M): continue
		if k == RULES.LAST and Vector2(q.velocity.x, q.velocity.z).length() >= RULES.ARRIVE_V: continue
		arriving = q
		break
	if not arriving: return
	if k == 5:
		if is_instance_valid(bags_pile): bags_pile.queue_free()
		mission.sound("party_pickup", null, -6.0)
		_arrive(5)
		_start_ride(RULES.LAST, arriving)
		HELPERS.credit(mission.content.main, arriving, RULES.QUEST, "Bags aboard · Meet the trolley")
	elif k == RULES.LAST:
		HELPERS.credit(mission.content.main, arriving, RULES.QUEST, "Welcomed the delegation")
		if is_instance_valid(bags_rack): bags_rack.queue_free()
		mission.sound("trolley_bell", ground(_stop(k).xz))
		_arrive(RULES.LAST)

# The delegation waits on the sidewalk before the trolley's nose, by its front door (they rode it while you fetched the
# bags). They turn to greet you one after the other as you ride up.
func _queue_at_trolley(dt: float):
	if _trolley.is_empty(): return
	var along := Vector2(-sin(float(_trolley.yaw)), -cos(float(_trolley.yaw)))
	var middle: Vector2 = _trolley.xz
	for i in group.size():
		var xz: Vector2 = middle + _trolley.sidewalk * (2.1 + (i % 2) * 1.0) + along * (RULES.NOSE_M + float(i / 2) * 1.2 + (i % 2) * .4)
		if place(group[i], footing(ground(xz)), RULES.GROUP_V, dt):
			var far := rider().global_position.distance_to(group[i].global_position)
			face(group[i], rider().global_position if far < GREET_M - i * 1.5 else ground(middle), dt)
			var speaks: bool = i == _speaker_i and mission.voices.speaking(group[i])
			clip(group[i], "talk" if speaks else "idle")

# --- the end of the chapter: the one finish card is the chapter's (ui/mission_complete.gd) ------------------------
func _farewell():
	var level: int = mission.level()
	mission.record().tour = {"stars": RULES.stars(gw, level), "together": snappedf(RULES.together_avg(gw), .01),
		"seconds": snappedf(float(gw.get("seconds", 0.0)), .1), "level": level}
	phase = "over"
	mission.finish()

# --- input and guidance ---------------------------------------------------------------------------------
func use(p: Node3D) -> bool:
	if phase == "press" and on_spot():
		snap()
		return true
	if phase == "mount" and rider_xz().distance_to(_bike_xz()) <= BIKE_USE_M:
		uses[RULES.PHOTO + 1] = int(uses.get(RULES.PHOTO + 1, 0)) + 1
		p.mode = "ebike"
		mission.content.main._apply_play(p)
		_mount()
		return true
	return false

func prompt() -> String:
	if phase == "press" and on_spot(): return "F: take the delegation's photo"   # F: ui/hud.gd turns it into the button she has
	if phase == "mount" and rider_xz().distance_to(_bike_xz()) <= BIKE_USE_M: return "F: ride Shannon's e-bike"
	return ""

func instruction() -> String:
	match phase:
		"ride": return RULES.objective(int(gw.at), "lead")
		"admire": return RULES.MOUNT_LINE
	return RULES.objective(int(gw.at), phase)

func marks() -> Array:
	match phase:
		"wait": return [mark(_stop(int(gw.at)).xz, "The delegation", "Rejoin the group")]
		"lead", "ride": return [mark(_stop(int(gw.at) + 1).xz, str(_stop(int(gw.at) + 1).name), "Gather here", true)]
		"stop": return [] if int(gw.at) >= RULES.LAST else [mark(_stop(int(gw.at) + 1).xz, str(_stop(int(gw.at) + 1).name), "Next stop", true)]
		"press": return [mark(RULES.STOPS[RULES.PHOTO].xz, "Photographer's spot", "")]
		"mount": return [mark(_bike_xz(), "Shannon's e-bike", "Switch to the e-bike")]
	return []

# --- the gold line ----------------------------------------------------------------------------------------
func _build_line():
	_clear_line()
	if leg_pts.is_empty(): return
	var y: float = footing(ground(leg_pts[0])).y   # the walking surface at the start: the trail, not a deck above it
	if rider_xz().distance_to(leg_pts[0]) < 12.0: y = rider().global_position.y
	line_node = GOLD_LINE.new()
	root.add_child(line_node)
	line_node.lay(mission.content.main, leg_pts, y)

func _clear_line():
	if is_instance_valid(line_node): line_node.queue_free()
	line_node = null

func line_points() -> int:
	return line_node.laid.size() if is_instance_valid(line_node) else 0

# --- helpers ------------------------------------------------------------------------------------
func rider() -> Node3D:
	return mission.rider()

func rider_xz() -> Vector2:
	var at: Vector3 = rider().global_position
	return Vector2(at.x, at.z)

func ground(xz: Vector2) -> Vector3:
	return mission.ground(xz)

func footing(at: Vector3) -> Vector3:
	var d: Node = mission.delegates()
	return d.footing(at) if d else at

# Already standing in place: true, and the delegate keeps whatever they are doing (talking, looking).
func place(a: Node3D, goal: Vector3, speed: float, dt: float) -> bool:
	if Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z).length() < .4:
		if a.get_meta("gw_moving", false):
			a.set_meta("gw_moving", false)
			clip(a, "idle")
		return true
	a.set_meta("gw_moving", true)
	var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z).length()
	walk(a, goal, clampf(d * .9, 1.4, speed), dt)   # b95: easing into place (a walk for the last metres, not a jog)
	return false

func walk(a: Node3D, goal: Vector3, speed: float, dt: float) -> bool:
	var d: Node = mission.delegates()
	var moving_goal := phase == "lead" and _pace > STANDING
	return d.walk_toward(a, goal, speed, dt, moving_goal) if d else true

func face(a: Node3D, toward: Vector3, dt: float):
	var d: Node = mission.delegates()
	if d: d.face_toward(a, toward, dt)

func clip(a: Node3D, name_: String):
	var d: Node = mission.delegates()
	if d: d.play(a, name_)

func mark(xz: Vector2, label: String, near_action: String, own_route := false) -> Dictionary:
	return {"position": ground(xz), "label": label, "near_action": near_action, "own_route": own_route}

func flat_speed() -> float:
	var v: Vector3 = rider().velocity
	return Vector2(v.x, v.z).length()

func _yaw(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)

func save_now():
	mission.content.commit("")

func on_blocked(blocked: bool):
	if blocked: mission.hud.show_lesson(false)
