extends "res://content/delegates.gd"
# Mateo's race: on foot from his end of Unity Park to Honor Tower, only for fun. "Ready!" in his talk starts it (friends.gd).
# He runs the way he knows, over Auro Bridge. As far as the end of the bridge he keeps up with her, whatever her shoes and the
# golden rabbits have made of her, a few steps in front where she can see him. The lawn behind it decides: his legs get tired there,
# so a sprint wins and a jog does not. Straight through the river is shorter. That is allowed, and he will say so. No clock, nothing
# to lose: whoever touches the tower second is met by the first, and the first race of a day helps the friendship like a gift he likes.
# Afterwards he plays at the tower until nobody is near, then he is back at his place. The steps are those of delegates.gd.
# Save: save.mateo {races, his, hers, day}.
const WHO := "mateo_rivera"
const TOWER := "unity_park_observation_tower"
const WAY: Array[Vector2] = [Vector2(-1067.5, -719.5), Vector2(-1040, -700), Vector2(-1015, -683), Vector2(-1007, -665), Vector2(-1010.5, -658),
	Vector2(-1037, -644), Vector2(-1063.5, -630), Vector2(-1090, -620), Vector2(-1121, -610)]   # the trail, the bridge, across the lawn
const ON_BRIDGE := 5         # from this leg of WAY on he is over the river (no leg longer than SNAP_M, or he would jump)
const ON_LAWN := 7           # and from this one on the grass
const START := 28.0          # m from his place: here he is ready for a race
const TOUCH := 14.5          # m from the middle of the tower: at its foot
const EASY := 4.4            # m/s, his slowest: she jogs at 4.8 and sprints at 8.6 to 13
const HURRY := 14.5          # his fastest
const LEAD := 3.0            # m: how far in front of her he likes to be
const PULL := 0.6            # m/s more or less for every meter off that
const TIRED := 0.8           # on the lawn: this much of the pace he had on the bridge
const TIRED_LEAST := 5.6     # m/s, but never less than this
const SPRINT_FROM := 6.0     # m/s: from here on he runs with the long steps of a sprint
const LANE := 1.2            # m to the left of the middle of the way: she has room beside him
const RIVERBED := 3.4        # m: only the river is lower than this between the two banks
const PATIENCE := 50.0       # s he waits at the tower for her
const LOST := 190.0          # m: she has gone somewhere else
const NUMBERS := ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
var friends: Node
var state := ""              # "" · set · run · there (he waits for her) · play (at the tower, until nobody is near)
var _boy: Node3D
var _home := {}              # where he stood, and his metas
var _lane: Array[Vector2] = []
var _leg := 0
var _pace := EASY
var _her_way := 0.0          # m of the way behind her, and how fast that grows
var _her_pace := 0.0
var _clock := 0.0
var _hers := -1.0            # s when she touched the tower, -1: not yet
var _his := -1.0
var _wet := false
var _called := false
var _before := {}            # the pin she had on the map
var _more := ""              # what he says next, and in how many seconds
var _more_in := 0.0

func ready() -> bool:        # asked by his talk (small_talk.gd "race")
	var who = friends.content.npcs.get(WHO)
	return state == "" and is_instance_valid(who) and friends.main().lm.has(TOWER) and _place().distance_to(_flat(who)) < START and _way_free(who)

func _way_free(who: Node3D) -> bool:   # no wall and no trail board between him and the trail
	var eyes := who.global_position + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(eyes, Vector3(WAY[0].x, eyes.y, WAY[0].y))
	q.exclude = _riders().filter(func(r): return r is CollisionObject3D).map(func(r): return r.get_rid())
	return who.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _place() -> Vector2:
	var at = friends.content.place("unity_park")
	return _xz(at) if at != null else Vector2.INF

static func _xz(at: Vector3) -> Vector2: return Vector2(at.x, at.z)
static func _flat(who: Node3D) -> Vector2: return Vector2(who.global_position.x, who.global_position.z)

func _riders() -> Array:
	var m: Node = friends.main()
	return ([m.me()] if m.me() else []) + (m.coop.riders() if m.get("coop") else [])

func _nearest(at: Vector2) -> float:
	var best := INF
	for r in _riders(): best = minf(best, _flat(r).distance_to(at))
	return best

func start():
	content = friends.content
	friends._bye_from = ""       # no goodbye now
	content.close_talk()
	_boy = content.npcs.get(WHO)
	if not is_instance_valid(_boy): return
	_home = {"at": _boy.global_transform}
	for key in ["view", "anchor", "goal"]: if _boy.has_meta(key): _home[key] = _boy.get_meta(key)
	_boy.set_meta("on_river_ride", true)   # content.gd and hellos.gd leave him to this file
	_install_gait(_boy)
	_lane.clear()
	for i in WAY.size() - 1:
		var on := ((WAY[i] - (WAY[i - 1] if i > 0 else _flat(_boy))).normalized() + (WAY[i + 1] - WAY[i]).normalized()).normalized()
		_lane.append(WAY[i] + Vector2(on.y, -on.x) * LANE)
	_lane.append(WAY[-1])
	_leg = 0
	_pace = EASY
	_her_way = 0.0
	_her_pace = 0.0
	_clock = 0.0
	_hers = -1.0
	_his = -1.0
	_wet = false
	_called = false
	_more = ""
	for r in _riders(): if str(r.mode) != "walk" and _flat(r).distance_to(_flat(_boy)) < 12.0: r.mode = "walk"
	var guide: Node = friends.whereabouts._guide()
	if guide:
		_before = guide.outing
		guide.set_outing({"id": "race:mateo", "title": "Honor Tower", "label": "Race Mateo", "position": friends.main().lm[TOWER], "action": "Touch the tower", "step": 0})
	state = "set"
	_say("Ready.")

func _say(words: String):
	_more = ""
	friends.hellos.say(WHO, words)

func _then(words: String, seconds: float):
	_more = words
	_more_in = seconds

func _physics_process(dt: float):
	if state == "": return
	if not is_instance_valid(_boy) or friends.content.npcs.get(WHO) != _boy: return _over()   # the hour has turned, he went on
	_clock += dt
	if _more != "":
		_more_in -= dt
		if _more_in <= 0.0: _say(_more)
	match state:
		"set":
			face_toward(_boy, Vector3(_lane[0].x, _boy.global_position.y, _lane[0].y), dt)
			_clip(_boy, "idle")
			if _clock > 1.1 and not _called:
				_called = true
				_say("Set.")
			var off := _nearest(_flat(_boy)) > 6.5 and _riders().any(func(r): return str(r.mode) == "walk")
			if off or _clock > 1.9:          # he always goes a little early himself
				state = "run"
				_clock = 0.0
				_called = false
				if off: _say("HEY! I didn't say go! GO!")
				else: _then("GO!", 0.35)
		"run": _run(dt)
		"there": _wait(dt)
		"play":
			if _nearest(_flat(_boy)) > 60.0: _over()

func _run(dt: float):
	var tower := _xz(friends.main().lm[TOWER])
	var her := _nearest(tower)
	for r in _riders():
		if r.global_position.y < RIVERBED and _flat(r).distance_to(tower) < 120.0: _wet = true
	if her < TOUCH and _hers < 0.0: _hers = _clock
	if not _riders().any(func(r): return str(r.mode) == "walk") and _hers < 0.0:
		_say("Hey! Feet only!")
		return _play_here()
	if her > LOST: return _play_here()
	var way := 0.0
	for r in _riders(): way = maxf(way, _along(_flat(r)))
	_her_pace = lerpf(_her_pace, clampf((way - _her_way) / dt, 0.0, HURRY), 1.0 - exp(-4.0 * dt))
	_her_way = way
	var ahead := _along(_flat(_boy)) - way
	if _leg >= ON_BRIDGE and not _called:
		_called = true
		_say("This is the bridge part! I'm really good at the bridge part!" if ahead > -12.0 else "Hey! How are you over THERE already?")
	var goal := Vector3(_lane[_leg].x, _boy.global_position.y, _lane[_leg].y)
	if _leg < ON_LAWN: _pace = clampf(_her_pace + (LEAD - ahead) * PULL, EASY, HURRY)
	if walk_toward(_boy, goal, _pace, dt) or _flat(_boy).distance_to(_lane[_leg]) < 0.9:
		_leg += 1
		if _leg == ON_LAWN: _pace = maxf(_pace * TIRED, TIRED_LEAST)
		if _leg == _lane.size():
			_his = _clock
			state = "there"
			if _hers < 0.0: _say("I touched it! I TOUCHED IT!")

func _gait(a: Node3D, v: float, dt: float) -> bool:
	var ap := _anim(a)
	if v < SPRINT_FROM or ap == null or not a.has_meta("gait_skeleton") or not ap.has_animation("motion/sprint"): return super(a, v, dt)
	a.set_meta("gait_v", v)
	if ap.current_animation != "motion/sprint": ap.play("motion/sprint", 0.2)
	ap.speed_scale = clampf(LOCO.cadence(a.get_meta("gait_skeleton"), "sprint", v), 0.7, 2.2)
	return true

# How much of the way lies behind somebody, in meters.
func _along(at: Vector2) -> float:
	var here := 0.0
	var so_far := 0.0
	var best := INF
	var from := _xz(_home.at.origin)
	for to in WAY:
		var q := Geometry2D.get_closest_point_to_segment(at, from, to)
		if q.distance_to(at) < best:
			best = q.distance_to(at)
			here = so_far + from.distance_to(q)
		so_far += from.distance_to(to)
		from = to
	return here

func _wait(dt: float):
	var who: Node3D = _riders().reduce(func(a, b): return a if _flat(a).distance_to(_flat(_boy)) < _flat(b).distance_to(_flat(_boy)) else b)
	if who: face_toward(_boy, who.global_position, dt)
	_clip(_boy, "wave" if _clock < _his + 2.4 or who and _flat(who).distance_to(_flat(_boy)) < 26.0 else "idle")
	var tower := _xz(friends.main().lm[TOWER])
	if _hers < 0.0 and _nearest(tower) < TOUCH: _hers = _clock
	if _hers >= 0.0 and _nearest(_flat(_boy)) < 16.0: return _finish()
	if _clock > _his + PATIENCE or _nearest(tower) > LOST: _play_here()

func _finish():
	var s: Dictionary = friends.st()
	var log_: Dictionary = s.get_or_add("mateo", {})
	log_.races = int(log_.get("races", 0)) + 1
	var tie := absf(_his - _hers) < 0.4
	if not tie:
		var whose := "his" if _his < _hers else "hers"
		log_[whose] = int(log_.get(whose, 0)) + 1
	if tie: _say("It's a tie! I was a tiny bit faster in the tie.")
	elif _his < _hers: _say("I won! Did you see? You were really close, though. For a grown-up.")
	elif _wet: _say("You went through the RIVER. Nobody said you can't. I should have said you can't.")
	else: _say("You won? Okay. Again. No, tomorrow. My legs have to think about it.")
	var his := int(log_.get("his", 0))
	var hers := int(log_.get("hers", 0))
	if log_.races > 1 and maxi(his, hers) < NUMBERS.size():
		_then("That's %s for me and %s for you. I keep it in my head." % [NUMBERS[his], NUMBERS[hers]], 5.0)
	if int(log_.get("day", -1)) != friends.today():
		log_.day = friends.today()
		friends.add(WHO, int(friends.points.get("gift_like", 18)), "race")
	friends.content.commit("")
	_play_here()

# Wherever he is now he plays for a while. She can talk to him here.
func _play_here():
	state = "play"
	_unpin()
	if not is_instance_valid(_boy): return
	_boy.remove_meta("on_river_ride")
	_boy.remove_meta("view")
	_boy.set_meta("anchor", _boy.global_position)
	_boy.set_meta("goal", _boy.global_position)
	_boy.set_meta("wait", 8.0)
	_boy.set_meta("waved", 0)

func _unpin():
	var guide: Node = friends.whereabouts._guide()
	if guide and str(guide.outing.get("id", "")) == "race:mateo": guide.set_outing(_before)
	_before = {}

func _over():
	_unpin()
	if is_instance_valid(_boy) and _home.has("at"):
		_boy.global_transform = _home.at
		for key in ["view", "anchor", "goal"]: if _home.has(key): _boy.set_meta(key, _home[key])
		_boy.remove_meta("on_river_ride")
	state = ""
	_boy = null
