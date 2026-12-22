extends Node
# The street answers. She rings: somebody near her waves, calls a hello or rings back, a dog gives one bark. Two answers at the
# most, one after the other, then a while of quiet however often she rings; nobody dodges or stops walking for the bell. She
# stops beside somebody: they wave or nod, and now and then say a word about their street. Named neighbors answer the bell as
# well, with their own words (content/hellos.gd; the second rider's reach them through coop/hands.gd).
# Four looks a second. Between two looks only those who are answering right now move (greeting.gd, dog_joy.gd).
const GREETING = preload("res://crowd/greeting.gd")
const JOY = preload("res://crowd/dog_joy.gd")
const DATA := "res://data/content/street_hellos.json"
const LOOK_S := 0.25
const HEARD := 12.0          # m: so far a bell is answered
const AHEAD_S := 1.2         # s of her way ahead count as near: at full speed she is past somebody in no time
const REST_S := 5.5          # s of quiet after an answer
const AGAIN_MS := 20000      # one person does not answer the bell twice in this time
const BESIDE := 3.6          # m: she has stopped next to them
const IN_PASSING := 2.4      # m: she strolls past them
const STANDING := 1.0        # m/s
const STROLL := 3.2          # m/s
const NODDED_MS := 60000     # one person does not nod to her twice in this time
const BESIDE_S := 6.5        # s between two nods
const NEW_FACE_S := 2.0      # s, when she has stopped next to the next one meanwhile
const JUST := 5.0            # s after she has stopped a walker stops for her too; later on they nod and walk on
const CALL_S := Vector2(25, 50)   # s: now and then somebody ahead of her says something by themselves
const LOOKS := 1.15          # rad: so far a head turns
const RIDING := ["cyclist", "ebike", "trishaw"]
const SEATED := ["diner", "table"]
const HANDS_FULL := ["dog", "stroller"]   # they only turn their heads: what they walk would swing round with them
var crowd: Node3D
var _of := {}                # rider -> {rest, call: s until the next one, nod: s since the last one, still: s she has been standing, due: [answers on their way]}
var _acts: Array[Dictionary] = []    # whoever is answering: {a, node, who, rider, body, left, stands}
var _lines := {}
var _said: Array[String] = []        # what she has read this time: nobody repeats it
var _t := 0.0

func _ready():
	name = "Hello"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else {}
	if d is Dictionary: _lines = d

func _physics_process(dt: float):
	if crowd.main == null or crowd.player == null: return
	for r in _of:
		var v: Dictionary = _of[r]
		v.rest -= dt
		for i in range(v.due.size() - 1, -1, -1):
			v.due[i].t -= dt
			if v.due[i].t > 0.0: continue
			var next: Dictionary = v.due.pop_at(i)
			if is_instance_valid(r) and _free(r): _answer(r, next)
	for i in range(_acts.size() - 1, -1, -1):
		if not _act(_acts[i], dt): _acts.remove_at(i)
	_t -= dt
	if _t > 0.0: return
	_t = LOOK_S
	for r in _of.keys():
		if not is_instance_valid(r) or r not in crowd._riders: _of.erase(r)
	for r: Node3D in crowd._riders:
		if is_instance_valid(r) and _free(r): _look(r, _view(r))

func clear():
	for act in _acts: _let_go(act)
	_acts.clear()
	_of.clear()

func _view(r: Node3D) -> Dictionary:
	if not _of.has(r): _of[r] = {"rest": 0.0, "nod": 0.0, "call": crowd.rng.randf_range(CALL_S.x, CALL_S.y), "still": 0.0, "due": []}
	return _of[r]

# No menu, no scene, no talk, no party, and she is out of doors.
func _free(r: Node3D) -> bool:
	if crowd.main == null or r.get("indoors"): return false
	var h := _hellos()
	return h == null or not h._busy(crowd.main)

func _hellos() -> Node:
	var content = crowd.main.get("content")
	var friends = content.get("friends") if is_instance_valid(content) else null
	return friends.hellos if is_instance_valid(friends) else null

# --- the bell --------------------------------------------------------------------------------------------------------------
func heard(rider: Node3D):
	if not _free(rider): return
	var v := _view(rider)
	if v.rest > 0.0: return
	var near := _near(rider)
	var known := _neighbor(rider)
	var guest: bool = "coop_index" in rider and rider.coop_index > 0       # a neighbor's answer to them is hands.gd's
	if not known.is_empty() and not guest: near.append(known)
	if near.is_empty(): return
	near.sort_custom(func(a, b): return a[0] < b[0])
	var first: Array = near[0]
	var second: Array = []
	for other in near.slice(1):
		if _kind(other[1]) == _kind(first[1]) and (not second.is_empty() or other[0] > HEARD * .6): continue
		second = other
		if _kind(other[1]) != _kind(first[1]): break
	v.rest = REST_S
	v.due.append({"t": crowd.rng.randf_range(.22, .42), "who": first[1], "words": true})
	if not second.is_empty() and not (guest and not known.is_empty()) and crowd.rng.randf() < .7:
		v.due.append({"t": crowd.rng.randf_range(.95, 1.4), "who": second[1], "words": first[1] is Dictionary and _kind(first[1]) != "person"})

static func _kind(who) -> String:      # an agent of the crowd, or the id of a neighbor
	if who is String: return "person"
	return "dog" if who.type in ["dog", "yarddog"] else "wheels" if who.type in RIDING else "person"

static func _pace(rider: Node3D) -> Vector2:
	var v = rider.get("velocity")
	return Vector2(v.x, v.z) if v is Vector3 else Vector2.ZERO

# [[how far from her way, agent]] of everybody with a body who could answer.
func _near(rider: Node3D) -> Array:
	var out := []
	var here := Vector2(rider.global_position.x, rider.global_position.z)
	var way := _pace(rider) * AHEAD_S
	var now := Time.get_ticks_msec()
	for a: Dictionary in crowd.near_list:
		if not _there(a) or now < int(a.get("hailed", 0)) or absf(a.node.global_position.y - rider.global_position.y) > 4.0: continue
		var to: Vector2 = a.xz - here
		var d := to.distance_to(way * clampf(to.dot(way) / maxf(way.length_squared(), .01), 0.0, 1.0))
		if way.length() > 3.0 and to.dot(way) < 0.0: d += 6.0      # she has passed them already
		if d <= HEARD: out.append([d, a])
	return out

func _there(a: Dictionary) -> bool:
	return a.node != null and not a.dead and not a.hidden and a.shop == null and a.hold == "" and not a.get("activity_held", false)

# The nearest neighbor with a name: [distance, id].
func _neighbor(rider: Node3D) -> Array:
	var h := _hellos()
	if h == null: return []
	var content: Node = h.friends.content
	var best := []
	for id: String in content.npcs:
		var n: Node3D = content.npcs[id]
		var way := n.global_position - rider.global_position
		if absf(way.x) > HEARD or absf(way.z) > HEARD or absf(way.y) > 4.0 or not n.visible or n.get_meta("talking", false) \
				or n.has_meta("on_river_ride") or content.gathering_crew(id): continue
		if best.is_empty() or way.length() < best[0]: best = [way.length(), id]
	return best

func _answer(rider: Node3D, next: Dictionary):
	if next.who is String:
		_neighbor_answers(rider, next.who)
		return
	var a: Dictionary = next.who
	if not _there(a): return
	a.hailed = Time.get_ticks_msec() + AGAIN_MS
	a.nodded = Time.get_ticks_msec() + NODDED_MS
	match _kind(a):
		"dog":
			_bark(a)
			if a.type == "dog": _greet(a, rider, "wave" if crowd.rng.randf() < .5 else "nod", _words(a, "dog", false, rider.get("mode") != "walk") if next.words and crowd.rng.randf() < .5 else "")
		"wheels":
			_audio("bell_back", [a.node.global_position + Vector3.UP])
			_greet(a, rider, "wave" if crowd.rng.randf() < .4 else "nod")
		_: _greet(a, rider, "wave", _words(a, _place_of(a), false, rider.get("mode") != "walk") if next.words else "")

func _neighbor_answers(rider: Node3D, id: String):
	var h := _hellos()
	var n = h.friends.content.npcs.get(id) if h else null
	if not is_instance_valid(n) or not n.visible: return
	n.set_meta("waved", Time.get_ticks_msec() + h.WAVE_MS)
	if h.call_out(rider, id): return
	n.set_meta("hailing", rider)       # no word left: they turn round and wave, and that is all
	get_tree().create_timer(h.WAVE_MS / 1000.0).timeout.connect(func():
		if is_instance_valid(n) and n.has_meta("hailing") and not h.speaking(id): n.remove_meta("hailing"))

# --- beside her -------------------------------------------------------------------------------------------------------------
func _look(rider: Node3D, v: Dictionary):
	var speed := _pace(rider).length()
	v.still = v.still + LOOK_S if speed < STANDING else 0.0
	v.nod += LOOK_S
	v.call -= LOOK_S
	var just: bool = v.still > 0.0 and v.still < JUST
	if v.due.is_empty() and speed < STROLL and v.nod >= (NEW_FACE_S if just else BESIDE_S if speed >= STANDING else BESIDE_S * 2.0):
		var a := _next_to(rider, BESIDE if speed < STANDING else IN_PASSING)
		if not a.is_empty():
			v.nod = 0.0
			_notice(a, rider, speed < STANDING, just)
			return
	if v.call <= 0.0 and v.nod > 4.0 and v.rest <= 0.0:
		v.call = crowd.rng.randf_range(CALL_S.x, CALL_S.y)
		if speed < 9.0 and crowd.rng.randf() < .5: _call_out(rider)

func _next_to(rider: Node3D, reach: float) -> Dictionary:
	var here := Vector2(rider.global_position.x, rider.global_position.z)
	var now := Time.get_ticks_msec()
	var best := {}
	for a: Dictionary in crowd.near_list:
		if not _there(a) or now < int(a.get("nodded", 0)) or absf(a.node.global_position.y - rider.global_position.y) > 2.0: continue
		var d: float = a.xz.distance_to(here)
		if d < reach:
			reach = d
			best = a
	return best

func _notice(a: Dictionary, rider: Node3D, stopped: bool, just: bool):
	a.nodded = Time.get_ticks_msec() + NODDED_MS
	var roll: float = crowd.rng.randf()
	if a.type == "yarddog":
		_please(a, 3.0)
		return
	if a.type == "dog": _please(a, 2.5)
	var words := ""
	if stopped and roll < .5: words = _words(a, _place_of(a), true)
	elif not stopped and roll < .2: words = _words(a, "hello")
	_greet(a, rider, "wave" if just and stopped and (roll > .4 or a.v > .25) else "nod", words, just and stopped)

# Somebody ahead of her says something about their street, just like that.
func _call_out(rider: Node3D):
	var now := Time.get_ticks_msec()
	var near := _near(rider).filter(func(n): return _kind(n[1]) == "person" and now > int(n[1].get("nodded", 0)))
	if near.is_empty(): return
	var a: Dictionary = near[crowd.rng.randi() % near.size()][1]
	var words := _street_line(a)
	if words == "": return
	a.nodded = now + NODDED_MS
	if _greet(a, rider, "nod", words): crowd.stats.chats += 1

# --- words ------------------------------------------------------------------------------------------------------------------
static func _place_of(a: Dictionary) -> String:
	return {"browser": "window", "table": "table", "diner": "table", "dog": "dog", "kid": "kid", "jogger": "jogger", "skater": "jogger"}.get(a.type, "hello")

# rang: this answers her bell (a wave on foot is no bell). Lines with "bell" are for that, and a dog's owner speaks for the dog
# only after it has barked.
func _words(a: Dictionary, list: String, longer := false, rang := false) -> String:
	if longer and list == "dog": list = "hello"
	if longer and list in ["hello", "table", "window"]:
		if crowd.rng.randf() < .5:
			var own := _street_line(a)
			if own != "": return own
		if list == "hello": list = "beside"
	var open: Array[String] = []
	for l in _lines.get(list, []):
		var words: String = l if l is String else l.t
		if words not in _said and (l is String or (rang or not l.has("bell")) and _fits(l)): open.append(words)
	return open[crowd.rng.randi() % open.size()] if not open.is_empty() else ""

func _fits(l: Dictionary) -> bool:
	var h := _hellos()
	return h != null and h.friends.small_talk.fits("", l)

func _street_line(a: Dictionary) -> String:
	var own: Array = a.prof.get("resident_lines", []).filter(func(l): return l not in _said)
	return str(own[crowd.rng.randi() % own.size()]) if not own.is_empty() else ""

# She is petting their dog (dogs.gd).
func owner_says(a: Dictionary, rider: Node3D, called: String):
	if a.type == "yarddog": say_over(rider, a.node, "The tag says %s." % called, .9)
	else: _greet(a, rider, "nod", _words(a, "petted").replace("{dog}", called))

func say_over(rider: Node3D, node: Node3D, words: String, tall: float) -> bool:
	var h := _hellos()
	return h != null and h.stranger(rider, node, words, tall)

# --- how they do it -----------------------------------------------------------------------------------------------------------
# how: "wave" or "nod". stop: she stands beside them, so a walker stops for it. True when the words can be read.
func _greet(a: Dictionary, rider: Node3D, how: String, words := "", stop := false) -> bool:
	crowd.stats.waves += 1
	var who := _person(a, rider)
	if who == null: return false
	var act := {}
	for other in _acts:
		if is_same(other.a, a) and is_same(other.who, who): act = other      # still at it from a moment ago
	if act.is_empty():
		act = {"a": a, "node": a.node, "who": who, "body": null}
		var rig := _rig(who)
		if rig:
			act.body = GREETING.new()
			act.body.attach(rig)
		_acts.append(act)
	act.rider = rider
	act.left = 2.2
	act.stands = a.type not in SEATED and a.type not in HANDS_FULL and (a.v < .25 or stop and a.kind != "" and a.type in crowd.NPC_TYPES)
	if act.body:
		if how == "wave" and act.stands and a.type in crowd.NPC_TYPES:
			a.hold = "wave"                 # both feet on the ground: the whole body waves
			a.hold_t = 2.0
		else:
			if stop and a.kind != "" and a.type in crowd.NPC_TYPES: a.pause = maxf(a.pause, 1.8)
			if how == "wave": act.body.hand = "R"       # the free hand: a leash or a stroller is in the other one
			else: act.body.nod = GREETING.NOD_S
	if words == "" or not say_over(rider, who, words, _tall(a)): return false
	_said.append(words)
	return true

# One step of an answer; false when it is over.
func _act(act: Dictionary, dt: float) -> bool:
	var a: Dictionary = act.a
	if not is_same(a.node, act.node) or not is_instance_valid(act.rider):     # back in the pool, or she has left
		_let_go(act)
		return false
	act.left -= dt
	var to: Vector3 = act.rider.global_position - a.node.global_position
	var there := wrapf(atan2(-to.x, -to.z) - a.yaw, -PI, PI)      # 0 = straight in front of them
	var goal := there if act.stands and act.left > .3 and a.v < .25 else 0.0
	a.turned = move_toward(a.turned, goal, dt * 4.5)
	var body: RefCounted = act.body
	if body:
		var rest := wrapf(atan2(-to.x, -to.z) - act.who.global_rotation.y, -PI, PI)      # what is left for the head
		body.turn = clampf(rest, -LOOKS, LOOKS) if act.left > 0.0 else 0.0
		if act.left <= .4: body.hand = ""
	if act.left > 0.0 or absf(a.turned) > .01 or body and not body.idle() and act.left > -1.5: return true
	_let_go(act)
	return false

func _let_go(act: Dictionary):
	if act.body: act.body.release()
	if is_same(act.a.node, act.node) or act.a.node == null: act.a.turned = 0.0

func _person(a: Dictionary, rider: Node3D) -> Node3D:
	if a.type != "table": return a.node
	var best: Node3D = null         # two people at one table: whoever sits nearer to her
	for n: Node3D in a.node.get_children():
		if n.has_meta("aps") and (best == null or n.global_position.distance_squared_to(rider.global_position) < best.global_position.distance_squared_to(rider.global_position)): best = n
	return best

static func _rig(who: Node3D) -> Skeleton3D:      # of the body she sees up close, not of the one for the distance
	for sk: Skeleton3D in who.find_children("*", "Skeleton3D", true, false):
		if sk.find_bone("upper_arm.L") >= 0: return sk
	return null

static func _tall(a: Dictionary) -> float:
	return 1.45 if a.type in SEATED else 1.3 if a.type == "kid" else 2.0

# --- dogs --------------------------------------------------------------------------------------------------------------------
func _bark(a: Dictionary):
	var dog := dog_of(a)
	if dog == null: return
	var joy := JOY.of(dog)
	if joy: joy.bark()
	var hour: float = crowd.clock().hour
	if hour >= 7.0 and hour < 22.0: _audio("play_event", ["dog_bark", dog.global_position + Vector3.UP * .5, 0.0, crowd.rng.randf_range(.96, 1.1)])

func _please(a: Dictionary, secs: float):
	var dog := dog_of(a)
	var joy := JOY.of(dog) if dog else null
	if joy: joy.please(secs)

static func dog_of(a: Dictionary) -> Node3D:
	if a.type == "yarddog": return a.node
	return a.node.get_node_or_null("Dog") if a.type == "dog" and a.node else null

func _audio(what: String, how: Array):
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method(what): au.callv(what, how)
