extends "res://district/jobs/job.gd"
# ACT 1 · Rally the crew. A gold loop through downtown; each friend waits at the curb beside their own ride. Ride
# past (no stopping, no hold) and they whoop, hop on and fall in behind you, so the loop ends as a parade of the
# whole cast down Falls Street to Knox at the district gate. Ring the bell coming up for a bigger whoop; Mike tosses
# a pizza box ahead of you to catch by riding through it. A pace readout shows gold or silver timing; nothing fails.
const ROUTES = preload("res://district/jobs/routes.gd")
const FOLLOWERS = preload("res://district/jobs/followers.gd")
var route: Array = []         # the loop with its corners rounded (rules.smooth)
var length := 0.0
var s_done := 0.0
var parade: RefCounted
var waiting := {}             # id -> {node, ring, at}
var _pending: Array = []      # rally entries still to build (one body a tick)
var _pizza: Node3D
var _pizza_t := 0.0
var _hide_t := 0.0
var _missing_said := false

func begin():
	route = RULES.smooth(ROUTES.ROUTE)
	length = RULES.length(route)
	if not saved.get("joined") is Array: saved.joined = []
	saved.merge({"bells": 0, "pizza": 0})
	parade = FOLLOWERS.new(func(xz: Vector2): return ground(xz))
	PROPS.dashed_pieces(root, route, PROPS.GOLD, func(xz: Vector2): return ground(xz))
	var home := add(PROPS.ring(5.0), ROUTES.HOME)
	home.add_child(PROPS.beacon())
	parade.record(rider_xz())
	for entry in ROUTES.RALLY: _pending.append(entry)
	s_done = RULES.project(route, rider_xz())
	_frame_parade()
	if saved.joined.is_empty():
		say("Knox", "Follow the gold line. Everyone's waiting along the way.", 4.0)

func _build(entry: Dictionary):
	var id: String = entry.id
	var rig: Node3D = PROPS.rider(finale.content.npc_body(finale.npc_row(id)), finale.npc_name(id))
	root.add_child(rig)
	if id in saved.joined:
		rig.global_position = ground(rider_xz())
		parade.add(rig, id, rig.global_position)
		_frame_parade()
		return
	var at: Vector2 = entry.at
	rig.global_position = ground(at)
	var along := RULES.tangent(route, RULES.project(route, at))
	rig.rotation.y = atan2(-along.x, -along.y)
	PROPS.play(rig, "idle_wave")
	var ring := add(PROPS.ring(3.2), at)
	waiting[id] = {"node": rig, "ring": ring, "at": at, "entry": entry}

func tick(dt: float):
	clock(dt)
	if not _pending.is_empty(): _build(_pending.pop_front())
	var here := rider_xz()
	parade.record(here)
	parade.step(dt)
	s_done = maxf(s_done, RULES.project(route, here, s_done))
	_hide_t -= dt
	if _hide_t <= 0.0:
		_hide_t = 1.0
		finale.hide_residents(RULES.CREW)
	for id in waiting.keys():
		var w: Dictionary = waiting[id]
		var d: float = here.distance_to(w.at)
		if d < RULES.PICKUP_R and on_ground_ride():
			_join(id, w)
		elif d < 40.0 and is_instance_valid(w.node):  # they turn to watch you come
			var to := here - (w.at as Vector2)
			w.node.rotation.y = lerp_angle(w.node.rotation.y, atan2(-to.x, -to.y), 1.0 - exp(-3.0 * dt))
	_tick_pizza(dt)
	if waiting.is_empty() and _pending.is_empty() and here.distance_to(ROUTES.HOME) < RULES.ARRIVE_R:
		_arrive()
	elif not waiting.is_empty() and _pending.is_empty() and here.distance_to(ROUTES.HOME) < RULES.ARRIVE_R and not _missing_said:
		_missing_said = true
		say("Knox", "Almost! Still missing: %s." % ", ".join(waiting.keys().map(func(i): return finale.npc_name(i))), 4.0)

func _join(id: String, w: Dictionary):
	waiting.erase(id)
	if is_instance_valid(w.ring): w.ring.queue_free()
	saved.joined.append(id)
	var node: Node3D = w.node
	parade.add(node, id, node.global_position, true)  # rides alongside you for a moment, then drops back into line
	_frame_parade()
	var top := node.global_position + Vector3.UP * 2.6
	var rung: bool = finale.bell_age() < 4.0
	if rung:
		saved.bells = int(saved.bells) + 1
		pop(top, "WHOOP!", PROPS.GOLD, 1.0)
	else:
		PROPS.pop_text(root, top, "+" + finale.npc_name(id), PROPS.GOLD)
	sound("party_pickup", node.global_position)
	finale.hud.pulse(PROPS.GOLD)
	var entry: Dictionary = w.entry
	say(finale.npc_name(id), str(entry.line), 3.0)
	match str(entry.flourish):
		"bell": sound("bicycle_bell", node.global_position, 2.0)
		"strum": pop(top + Vector3.UP, "STRUM!", Color("e99a49"), .8)
		"kids": sound("playground_kids_distant", node.global_position, -2.0)
		"pizza": _toss_pizza(node.global_position)
	finale.content.commit("")

func _toss_pizza(from: Vector3):
	var s := minf(s_done + RULES.PIZZA_AHEAD, length - 10.0)
	var land := ground(RULES.at(route, s)) + Vector3.UP * 1.5
	_pizza = PROPS.pizza_box(); root.add_child(_pizza)
	_pizza.global_position = from + Vector3.UP * 2.0
	_pizza.set_meta("xz", Vector2(land.x, land.z))
	_pizza_t = RULES.PIZZA_HOLD
	var tw := _pizza.create_tween()
	var mid := (from + land) * .5 + Vector3.UP * 7.0
	tw.tween_method(func(t: float):
		if is_instance_valid(_pizza): _pizza.global_position = (from + Vector3.UP * 2.0).lerp(mid, t).lerp(mid.lerp(land, t), t), 0.0, 1.0, .9)

func _tick_pizza(dt: float):
	if not is_instance_valid(_pizza): return
	_pizza.rotate_y(dt * 4.0)
	_pizza_t -= dt
	var at: Vector2 = _pizza.get_meta("xz")
	if rider_xz().distance_to(at) < RULES.CATCH_R:
		saved.pizza = 1
		pop(_pizza.global_position + Vector3.UP, "PIZZA!", Color("c4382b"), .9)
		sound("coin_pickup", _pizza.global_position)
		say("Mike", "Nice catch! Lunch is on me.", 2.6)
		_pizza.queue_free(); _pizza = null
	elif _pizza_t <= 0.0:
		_pizza.queue_free(); _pizza = null

func _arrive():
	var medal := RULES.pace_medal(float(saved.seconds), length, level)
	pop(ground(ROUTES.HOME) + Vector3.UP * 4.0, "THE WHOLE CREW!", PROPS.GOLD, 1.4)
	PROPS.confetti(root, ground(ROUTES.HOME) + Vector3.UP * 3.0, 90)
	sound("parade_crowd_cheer", null, -2.0)
	done({"pace": medal, "bells": int(saved.bells), "pizza": int(saved.pizza), "joined": saved.joined.size()})

# The chase camera eases back as the parade grows, so the crew stays in view behind you.
func _frame_parade():
	var p := rider()
	if p: p.set_meta("cam_dist_mult", 1.0 + 0.11 * float(saved.joined.size()))
	finale.hud.set_crew(RULES.CREW.map(func(id): return finale.npc_name(id)), RULES.CREW.map(func(id): return id in saved.joined))

func end():
	var p := rider()
	if p and p.has_meta("cam_dist_mult"): p.remove_meta("cam_dist_mult")
	finale.hud.set_crew([], [])
	if parade: parade.clear()

func marks() -> Array:
	if not waiting.is_empty() or not _pending.is_empty():
		for entry in ROUTES.RALLY:
			if entry.id not in saved.joined:
				return [mark(entry.at, finale.npc_name(entry.id), "Ride past to pick them up")]
	return [mark(ROUTES.HOME, "Knox at the site", "Lead the parade in")]

func instruction() -> String:
	var n: int = saved.joined.size()
	return "Lead the parade to Knox" if n >= RULES.CREW.size() else "Rally the crew along the gold line"  # one line per state: the card stays down

func readout() -> String:
	var secs := int(saved.seconds)
	var pace := RULES.pace_now(float(saved.seconds), s_done, level)
	return "Crew %d/%d · %d:%02d · %s pace" % [saved.joined.size(), RULES.CREW.size(), secs / 60, secs % 60, pace]
