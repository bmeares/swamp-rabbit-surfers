extends "res://content/greenville_welcome/beat.gd"
# BEAT 1 · KEEP THE GROUP TOGETHER. The delegates wait by the Main Street bridge, then follow you as a
# loose group down the river walk into Falls Park. Tourists peel off toward a distraction (a thought
# bubble says which); walk up and press Use (or the bell button) to call them back. The together meter
# rewards keeping everyone close. At each of three stops a delegate asks a question: turn the camera
# to the lit landmark that answers it and press Use. Right: "Ooh!" and the lore card; wrong: "not that
# one", try again. No timers, no fails: a stray left long enough comes back by itself.
const DELEGATES_SCRIPT = preload("res://content/delegates.gd")
const CATCH_V := 5.5
const START_M := 9.0
const RIGHT_HOLD_S := 1.6
var tour: Dictionary
var roles: Array = []        # per delegate: {"state": follow|stray|return, "spot", "t", "bubble", "kind"}
var props: Dictionary = {}   # distraction kind -> node
var beacons: Dictionary = {} # candidate id -> node
var bubble: Label3D
var _asker := -1
var _aimed := ""
var _right_t := 0.0
var _still := 0.0
var _last := Vector3.INF
var _bell_seen := INF
var _hinted := false
var _line_key := ""

func begin():
	if not saved.get("tour") is Dictionary: saved.tour = RULES.new_walk()
	tour = saved.tour
	if not saved.has("started"): saved.started = false
	var start := ground(RULES.WALK[0])
	var toward: Vector2 = (RULES.WALK[1] - RULES.WALK[0]).normalized()
	var at := start if not bool(saved.started) else rider().global_position
	take_group(at, Vector3(-toward.x, 0, -toward.y))
	for i in group.size(): roles.append({"state": "follow", "t": 0.0})
	for d in RULES.distractions(mission.level()): _stage(d)
	if not bool(saved.started): say("Welcome! Lead the way, we're right behind you.", 4.0)

func _stage(d: Dictionary):
	match str(d.kind):
		"ice_cream":
			props[d.kind] = add(PROPS.ice_cream_cart(), d.at, randf() * TAU)
			person(PROPS.VENDOR_ROW, ground(d.at + Vector2(1.4, .4)), 0.0, Callable(), "idle")
		"busker":
			var node: Node3D = Node3D.new(); props[d.kind] = add(node, d.at)
			person(PROPS.BUSKER_ROW, ground(d.at), 0.0, func(n: Node3D):
				var f: Node3D = PROPS.fiddle(); n.add_child(f); f.position = Vector3(.18, 1.35, -.2); f.rotation = Vector3(.3, 0, .9), "talk")
		"ducks":
			props[d.kind] = add(PROPS.ducks(), d.at)

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	pump_people()
	if group.is_empty(): return
	var p := rider()
	_animate_props(dt)
	if not bool(saved.started):
		_wait_at_start(dt)
		if rider_xz().distance_to(RULES.WALK[0]) < START_M:
			saved.started = true
			mission.sound("bicycle_bell", null, -6.0, 1.2)
			mission.hud.popup("Tour started!")
			say("Lead on! We'll try to keep up.", 3.0)
			save_now()
		_update_hud()
		return
	saved.seconds = float(saved.seconds) + dt
	tour.seconds = saved.seconds
	_track_still(p, dt)
	_bell_call()
	var asking := _question_tick(dt)
	_distractions()
	_people(p, dt, asking)
	if not asking:
		RULES.together_tick(tour, _with_you(), group.size(), dt)
	_update_hud()
	if int(tour.question) >= RULES.QUESTIONS.size() and rider_xz().distance_to(RULES.WALK[-1]) < RULES.WALK_END_M and _right_t <= 0.0:
		_finish()

func _wait_at_start(dt: float):
	var c := ground(RULES.WALK[0])
	for i in group.size():
		var r: Vector2 = DELEGATES_SCRIPT.RING[i % DELEGATES_SCRIPT.RING.size()]
		var goal := c + Vector3(cos(deg_to_rad(r.y)), 0, sin(deg_to_rad(r.y))) * (r.x + 1.2)
		if walk(group[i], footing(goal), 1.4, dt):
			face(group[i], rider().global_position if rider_xz().distance_to(RULES.WALK[0]) < 30.0 else c, dt)
			clip(group[i], "wave" if (i + int(Time.get_ticks_msec() / 2500)) % 4 == 0 else "talk")

func _track_still(p: Node3D, dt: float):
	var moved: float = p.global_position.distance_to(_last) if _last.is_finite() else 0.0
	_last = p.global_position
	_still = _still + dt if moved < .6 * dt else 0.0

# The group: followers keep their slots round you; strays wander to their distraction and stay; called
# strays jog back. Slots are delegates.gd's FOLLOW (walking) or GATHER (you stopped, or a question).
func _people(p: Node3D, dt: float, asking: bool):
	var fwd := -p.global_basis.z; fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > .1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var slots: Array = DELEGATES_SCRIPT.GATHER if (_still > DELEGATES_SCRIPT.STOP_S or asking) else DELEGATES_SCRIPT.FOLLOW
	for i in group.size():
		var a: Node3D = group[i]
		var role: Dictionary = roles[i]
		role.t = float(role.t) + dt
		match str(role.state):
			"stray":
				var there := walk(a, footing(role.spot), RULES.STRAY_V, dt)
				if there:
					face(a, Vector3(role.look.x, a.global_position.y, role.look.y) if role.has("look") else p.global_position, dt)
					clip(a, "wave" if str(role.kind) == "selfie" else ("talk" if int(role.t) % 4 < 2 else "idle"))
				if float(role.t) > RULES.STRAY_PATIENCE_S and rider_xz().distance_to(Vector2(a.global_position.x, a.global_position.z)) > RULES.GROUP_M:
					_call_back(i, false)
				continue
			"return":
				var home: Vector3 = p.global_position - fwd * 2.5
				if walk(a, footing(home), RULES.RETURN_V, dt) or a.global_position.distance_to(p.global_position) < 4.0:
					role.state = "follow"; role.t = 0.0
				continue
		var s: Vector2 = slots[i % slots.size()]
		var goal: Vector3 = p.global_position + side * s.x - fwd * s.y
		var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z)
		if d.length() < .3:
			face(a, p.global_position, dt)
			clip(a, "talk" if asking and i == _asker else "idle")
		else:
			walk(a, footing(goal), clampf(d.length() * .9, 0.0, CATCH_V), dt)

func _with_you() -> int:
	var n := 0
	var here := rider().global_position
	for i in group.size():
		if str(roles[i].state) == "follow" and group[i].global_position.distance_to(here) < RULES.GROUP_M: n += 1
	return n

# --- distractions -----------------------------------------------------------------------------------
func _distractions():
	var here := rider_xz()
	for d in RULES.distractions(mission.level()):
		if str(d.kind) in tour.fired: continue
		if here.distance_to(d.near) > RULES.TRIGGER_M: continue
		var i := _pick_stray()
		if i < 0: return
		tour.fired.append(str(d.kind))
		var role: Dictionary = roles[i]
		role.state = "stray"; role.t = 0.0; role.kind = d.kind
		var off := Vector2(1.2, .8) if str(d.kind) != "busker" else Vector2(0, 2.2)
		role.spot = ground(d.at + off)
		role.look = d.at
		_set_bubble(i, str(d.bubble))
		say(str(d.says), 3.0)
		mission.sound("party_pop", group[i].global_position, -8.0, 1.2)
		if not _hinted:
			_hinted = true
			mission.hud.say("", "%s near them to call them back." % PROMPTS.action("use"), 3.5)
		save_now()
		return

# The delegate who wanders: a following one, the farthest back first (never the one asking a question).
func _pick_stray() -> int:
	var best := -1
	var far := -1.0
	for i in group.size():
		if str(roles[i].state) != "follow" or i == _asker: continue
		var d: float = group[i].global_position.distance_to(rider().global_position)
		if d > far: far = d; best = i
	return best

func _set_bubble(i: int, text: String):
	_clear_bubble(i)
	var b: Node3D = PROPS.thought(text, PROPS.GOLD)
	group[i].add_child(b); b.position = Vector3(0, 3.0, 0); b.scale = Vector3.ONE * 1.8   # readable from the path
	roles[i].bubble = b

func _clear_bubble(i: int):
	var b = roles[i].get("bubble")
	if b is Node3D and is_instance_valid(b): b.queue_free()
	roles[i].erase("bubble")

func _nearest_stray(reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in group.size():
		if str(roles[i].state) != "stray": continue
		var d := rider_xz().distance_to(Vector2(group[i].global_position.x, group[i].global_position.z))
		if d <= best_d: best_d = d; best = i
	return best

func _call_back(i: int, by_you: bool):
	var role: Dictionary = roles[i]
	role.state = "return"; role.t = 0.0
	_clear_bubble(i)
	clip(group[i], "wave")
	if by_you:
		tour.calls = int(tour.calls) + 1
		PROPS.pop_text(root, group[i].global_position + Vector3.UP * 2.3, "Coming!", PROPS.GREEN, 64)
		mission.sound("party_pickup", null, -3.0)
		mission.hud.popup("Back together!", PROPS.GREEN, 1.0)
	else:
		tour.self_returns = int(tour.self_returns) + 1
		PROPS.pop_text(root, group[i].global_position + Vector3.UP * 2.3, "Wait for me!", PROPS.CREAM, 56)
	save_now()

func _bell_call():
	var age: float = mission.bell_age()
	var rang := Input.is_action_just_pressed("bell") or age < _bell_seen - .05
	_bell_seen = age
	if not rang: return
	var i := _nearest_stray(RULES.BELL_CALL_M)
	if i >= 0: _call_back(i, true)

func _animate_props(dt: float):
	for i in roles.size():
		var b = roles[i].get("bubble")
		if b is Node3D and is_instance_valid(b): b.position.y = 3.0 + sin(Time.get_ticks_msec() * .004 + i) * .08

# --- questions ----------------------------------------------------------------------------------------
func _question_tick(dt: float) -> bool:
	var q := int(tour.question)
	if _right_t > 0.0:
		_right_t -= dt
		if _right_t <= 0.0: _close_question()
		return true
	if q >= RULES.QUESTIONS.size():
		mission.hud.show_reticle(false)
		return false
	var stop: Vector2 = RULES.STOPS[q]
	var d := rider_xz().distance_to(stop)
	if beacons.is_empty():
		if d > RULES.STOP_M: return false
		_open_question(q)
	if d > RULES.ASK_M:
		mission.hud.show_reticle(false)
		return false
	var cands := {}
	for id in beacons: cands[id] = _landmark(id)
	var eye: Array = look()
	_aimed = RULES.aimed(eye[0], eye[1], cands)
	for id in beacons: PROPS.light(beacons[id], id == _aimed)
	_point_offscreen(cands)
	mission.hud.show_reticle(true, "", _aimed != "")
	return true

# Edge arrows toward the candidates that are out of view, so every choice can be found.
func _point_offscreen(cands: Dictionary):
	var cam := view()
	var dirs: Array = []
	if cam and cam.is_inside_tree():
		var vp := mission.get_viewport().get_visible_rect().size
		for id in cands:
			var at: Vector3 = cands[id] + Vector3.UP * 6.6
			if not cam.is_position_behind(at):
				var s := cam.unproject_position(at)
				if s.x > 30 and s.x < vp.x - 30 and s.y > 30 and s.y < vp.y - 30: continue
			var local := cam.global_transform.affine_inverse() * at
			dirs.append(Vector2(local.x, -local.y))
	mission.hud.set_offscreen_many(dirs)

func _landmark(id: String) -> Vector3:
	var lm: Dictionary = RULES.LANDMARKS[id]
	return ground(lm.xz) + Vector3.UP * float(lm.dy)

func _open_question(q: int):
	var spec: Dictionary = RULES.QUESTIONS[q]
	_asker = (q * 2 + 1) % maxi(1, group.size())
	if str(roles[_asker].state) != "follow": _asker = _first_follower()
	for id in spec.choices:
		var node: Node3D = PROPS.beacon(RULES.LANDMARKS[id].name)
		add(node, RULES.LANDMARKS[id].xz)
		node.global_position.y += float(RULES.LANDMARKS[id].dy) - 1.0
		beacons[id] = node
	if _asker >= 0: clip(group[_asker], "wave")   # the question itself shows once, in the banner
	mission.sound("ui_confirm", null, -4.0)
	mission.hold_notes()

func _first_follower() -> int:
	for i in group.size():
		if str(roles[i].state) == "follow": return i
	return 0

func _close_question():
	for id in beacons:
		if is_instance_valid(beacons[id]): beacons[id].queue_free()
	beacons.clear()
	mission.hud.set_offscreen_many([])
	if is_instance_valid(bubble): bubble.queue_free()
	bubble = null
	_asker = -1
	_aimed = ""
	mission.hud.show_reticle(false)
	mission.release_notes()

func _point():
	var q := int(tour.question)
	var spec: Dictionary = RULES.QUESTIONS[q]
	var pick := _aimed
	if RULES.answer(tour, pick):
		PROPS.light(beacons[pick], true, "right")
		mission.hud.popup("Ooh!", PROPS.GREEN)
		say(str(spec.right), 3.5)
		mission.sound("party_cup", null, -4.0)
		for a in group: PROPS.hop(a)
		PROPS.confetti(root, _landmark(pick) + Vector3.UP, 30)
		mission.release_notes()
		mission.file_lore(int(spec.lore))
		_right_t = RIGHT_HOLD_S
		save_now()
	else:
		PROPS.light(beacons[pick], true, "wrong")
		mission.hud.popup("Hmm, not that one", PROPS.CREAM, 1.2)
		mission.sound("party_bump", null, -8.0)
		if int(tour.wrong) >= 2:   # a nudge after two misses: the right one pulses
			var right: Node3D = beacons.get(str(spec.answer))
			if right: right.create_tween().set_loops(3).tween_property(right, "scale", Vector3.ONE * 1.25, .25).from(Vector3.ONE)

# --- input and guidance ---------------------------------------------------------------------------------
func use(_p: Node3D) -> bool:
	if not bool(saved.started): return false
	if not beacons.is_empty() and _right_t <= 0.0 and rider_xz().distance_to(RULES.STOPS[int(tour.question)]) <= RULES.ASK_M:
		if _aimed == "":
			mission.hud.popup("Turn toward a lit landmark", PROPS.CREAM, 1.0)
			return true
		_point()
		return true
	var i := _nearest_stray(RULES.CALL_M)
	if i >= 0:
		_call_back(i, true)
		return true
	return false

func prompt() -> String:
	if not bool(saved.started): return ""
	if not beacons.is_empty() and _right_t <= 0.0:
		return "%s: point at %s?" % [PROMPTS.key("use"), RULES.LANDMARKS[_aimed].name] if _aimed != "" else "Point at a lit pin…?"
	return "%s: call them back" % PROMPTS.key("use") if _nearest_stray(RULES.CALL_M) >= 0 else ""

func instruction() -> String:
	if not bool(saved.started): return "Meet the delegates by Main Street bridge"
	if int(tour.question) >= RULES.QUESTIONS.size(): return "Bring the group to the lawn"
	return "Lead the group to the next stop"

func marks() -> Array:
	if not bool(saved.started): return [mark(RULES.WALK[0], "Delegates", "Start the tour")]
	var q := int(tour.question)
	if not beacons.is_empty(): return []   # the question is up: the lit landmarks are the only hints
	if q < RULES.QUESTIONS.size(): return [mark(RULES.STOPS[q], "Question stop", "Answer by pointing")]
	return [mark(RULES.WALK[-1], "Falls Park lawn", "Gather here")]

func _update_hud():
	if not bool(saved.started):
		mission.hud.show_banner(true, "KEEP THE GROUP TOGETHER", "The delegates are waiting", -1)
		mission.hud.show_meter(false)
		return
	var strays := 0
	for r in roles: strays += int(str(r.state) == "stray")
	var text := "Questions %d/%d" % [int(tour.question), RULES.QUESTIONS.size()]
	if not beacons.is_empty() and _right_t <= 0.0: text = "“%s”" % str(RULES.QUESTIONS[int(tour.question)].ask)
	if strays > 0: text = "%d wandered off!  ·  %s" % [strays, text]
	mission.hud.show_banner(true, "KEEP THE GROUP TOGETHER", text, RULES.walk_stars(tour))
	mission.hud.show_meter(true, "together", float(tour.together), "TOGETHER %d%%" % roundi(float(tour.together) * 100.0))

func _finish():
	for i in group.size():
		if str(roles[i].state) == "stray": _call_back(i, false)
	var result := {"stars": RULES.walk_stars(tour), "together": snappedf(RULES.together_avg(tour), .01), "wrong": int(tour.wrong),
		"calls": int(tour.calls), "self_returns": int(tour.self_returns), "seconds": snappedf(float(saved.seconds), .1)}
	mission.hud.popup("Group together! " + RULES.star_text(int(result.stars)))
	mission.sound("party_cup")
	mission.complete(result)

func on_blocked(blocked: bool):
	if blocked: mission.hud.show_reticle(false)

func end():
	_close_question()
	mission.hud.show_meter(false)
