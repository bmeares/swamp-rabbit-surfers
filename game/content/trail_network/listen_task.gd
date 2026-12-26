extends "res://content/trail_network/task.gd"
# GREEN LINE · Listen along the county's trail. Five neighbors stand at their own spots beside the Swamp Rabbit Trail
# north-west of the board. Riding (or walking) up to one is enough: no button, any order, any speed. Each says where
# they wish the trail reached, and a dotted orange "missing link" runs from their gate toward that place (and onto the
# board's Orange row, which turns solid when the chapter completes). The words stand over the neighbor's own head, early
# enough to be read on the way up, and stay while she stops. All five are made up, their names stand nowhere else.
const NEIGHBORS := [
	{"name": "Terrence", "wish": "SCHOOL", "line": "I wish the trail reached my kids' school. We'd ride there every morning.", "turn": -.35,
		"look": {"sex": "male", "age_band": "adult", "body_type": "average", "face": "stubble", "hair": "crop", "outfit_style": "hoodie", "outfit_colour": "#3E6E8E", "skin_colour": "#6E4128", "hair_colour": "#1F1712"}},
	{"name": "Dana", "wish": "GROCERY", "line": "I wish the trail reached the grocery store. I'd ride instead of drive.", "turn": .25,
		"look": {"sex": "female", "age_band": "adult", "body_type": "average", "face": "round", "hair": "ponytail", "outfit_style": "casual", "outfit_colour": "#C8553D", "skin_colour": "#EDC3A2", "hair_colour": "#6E4527"}},
	{"name": "Imani", "wish": "WORK", "line": "I wish the trail reached my job. I'd ride to work every day.", "turn": -.2,
		"look": {"sex": "female", "age_band": "young_adult", "body_type": "slim", "face": "oval", "hair": "afro", "outfit_style": "pantsuit", "outfit_colour": "#2F4858", "skin_colour": "#94603D", "hair_colour": "#1F1712"}},
	{"name": "Leonard", "wish": "CLINIC", "line": "I wish the trail reached the clinic. I'd ride to my checkups.", "turn": .3,
		"look": {"sex": "male", "age_band": "senior", "body_type": "average", "face": "beard", "hair": "swept", "outfit_style": "casual", "outfit_colour": "#6B8F71", "skin_colour": "#D9A377", "hair_colour": "#BAB6B0"}},
	{"name": "Andre", "wish": "GRANDMA'S HOUSE", "line": "I wish the trail reached my grandmother's street, across the river by Hudson Street.", "turn": -.1,
		"look": {"sex": "male", "age_band": "young_adult", "body_type": "athletic", "face": "angular", "hair": "curls", "outfit_style": "cycling", "outfit_colour": "#E9A23B", "skin_colour": "#94603D", "hair_colour": "#1F1712"}},
]
const INTRO := "Ride up the trail and stop by each neighbor. Just listen."
const WAVE_SECONDS := 2.6
const AHEAD_S := 2.4          # they begin this long before she is there
const NEAR_M := 9.0
const FAR_M := 32.0
const STAY_S := 8.0           # the words stay this long
const PASSED_M := 24.0        # but once she has ridden on, only a moment longer
const PASSED_S := 2.5
const GONE_M := 110.0         # after the last wish they stand at their gates until she is this far away
var people: Array = []        # per neighbor: {node, at: Vector2, out: Vector2, wave, said, left: she has been away since}
var _pending: Array = []

func begin():
	saved.heard = RULES.heard(saved.get("heard", []))
	var length: float = ROUTES.length(ROUTES.GREEN)
	root.add_child(PROPS.dashes(ROUTES.GREEN, PROPS.COLORS.green, ground, 3.0, length))
	for i in NEIGHBORS.size():
		var s: float = ROUTES.NEIGHBOR_S[i]
		var along: Vector2 = ROUTES.tangent(ROUTES.GREEN, s)
		var side: Vector2 = along.orthogonal()  # left of the way out: the street side, away from the river
		var at: Vector2 = ROUTES.at(ROUTES.GREEN, s) + side * ROUTES.NEIGHBOR_SIDE
		people.append({"node": null, "at": at, "face": -side, "out": side.rotated(float(NEIGHBORS[i].turn)), "wave": 0.0, "said": false, "left": false})
		_pending.append(i)
		add(PROPS.gate(), at + side * 1.25, atan2(side.x, side.y))
		if i in saved.heard: _show_link(i, false)
	if saved.heard.is_empty():
		mission.hush()  # the chapter's first ride: nothing older belongs on screen
		mission.say("Ty", INTRO, 5.0)

# One body per tick, as trail_users.gd stages people: never a hitch when the task starts.
func _build(i: int):
	var row: Dictionary = NEIGHBORS[i].look.duplicate()
	row.id = "trail_neighbor_%d" % i
	var node := Node3D.new(); node.name = "Neighbor%d" % i
	var body: Node3D = mission.content.npc_body(row)
	node.add_child(body)
	var lod: Node3D = body.get_meta("lod1") if body.has_meta("lod1") else null
	if is_instance_valid(lod): node.add_child(lod); body.remove_meta("lod1")
	var person: Dictionary = people[i]
	add(node, person.at, atan2(-(person.face as Vector2).x, -(person.face as Vector2).y))
	person.node = node

func tick(dt: float):
	if not _pending.is_empty(): _build(_pending.pop_front())
	_waving(dt)
	clock(dt)
	var listeners := friends()
	if not flying(): listeners.push_front(rider())
	if listeners.is_empty(): return
	for i in people.size():
		var person: Dictionary = people[i]
		if not is_instance_valid(person.node): continue
		var listener: Node3D
		var d := INF
		for p: Node3D in listeners:
			if absf(p.global_position.y - person.node.global_position.y) > RULES.HEAR_HEIGHT: continue
			var distance := Vector2(p.global_position.x, p.global_position.z).distance_to(person.at)
			if distance < d:
				listener = p
				d = distance
		if i in saved.heard:
			if d > PASSED_M: mission.voices.hurry(person.node, PASSED_S)
			continue
		if d > FAR_M + 8.0: person.said = false      # she turned off before she got here: next time from the start
		if d >= FAR_M: continue
		var v := Vector2(listener.velocity.x, listener.velocity.z)
		var reach := clampf(NEAR_M + v.length() * AHEAD_S, NEAR_M, FAR_M)
		var here := Vector2(listener.global_position.x, listener.global_position.z)
		var toward := heading() if listener == rider() else v.normalized()
		if not person.said and (d < NEAR_M or d < reach and toward.dot((person.at - here) / d) > .6): _tell(i)
		if d < RULES.HEAR_REACH:
			credit(listener, "Heard %s · %d/%d wishes" % [NEIGHBORS[i].name, saved.heard.size() + 1, NEIGHBORS.size()])
			_hear(i)
			if saved.heard.size() == NEIGHBORS.size(): return

func _tell(i: int):
	var person: Dictionary = people[i]
	person.said = true
	_wave(person)
	if friends().is_empty():   # two listeners may still be hearing two different wishes
		for other in people:
			if other != person: mission.voices.hurry(other.node, .2)
	mission.voices.say(person.node, NEIGHBORS[i].name, NEIGHBORS[i].line, STAY_S)

func _wave(person: Dictionary):
	mission.content._clip(person.node, "wave"); person.wave = WAVE_SECONDS

func _waving(dt: float):
	for person in people:
		if float(person.wave) <= 0.0: continue
		person.wave = float(person.wave) - dt
		if float(person.wave) <= 0.0 and is_instance_valid(person.node): mission.content._clip(person.node, "idle")

# On her way back to the board they are still at their gates and wave once more.
func afterglow(dt: float) -> bool:
	_waving(dt)
	var near := INF
	for person in people:
		var d: float = rider_xz().distance_to(person.at)
		near = minf(near, d)
		if d > PASSED_M:
			person.left = true
			mission.voices.hurry(person.node, PASSED_S)
		elif person.left and d < 14.0 and is_instance_valid(person.node):
			person.left = false
			_wave(person)
	return near < GONE_M

func _hear(i: int):
	saved.heard.append(i); saved.heard.sort()
	var person: Dictionary = people[i]
	if not person.said: _tell(i)
	mission.sound("party_pop", null, -2.0)
	mission.hud.pulse_meter(PROPS.COLORS.orange)
	_show_link(i, true)
	save_now()
	if saved.heard.size() >= NEIGHBORS.size(): _finish()

# The wish as a dotted orange link from the neighbor's gate toward the place they named, with its name at the end.
func _show_link(i: int, fresh: bool):
	var person: Dictionary = people[i]
	var from: Vector2 = person.at + (person.face as Vector2) * -1.9
	var to: Vector2 = from + (person.out as Vector2) * ROUTES.WISH_LINK_M
	var dots: MeshInstance3D = PROPS.dashed_line([from, to], PROPS.COLORS.orange, ground, 0.0, INF, .12)
	dots.name = "WishLink%d" % i
	root.add_child(dots)
	var dir: Vector2 = person.out
	var sign: Node3D = add(PROPS.wish_sign(NEIGHBORS[i].wish), to + dir * .8, atan2(-dir.x, -dir.y) + PI)
	sign.name = "WishSign%d" % i
	if fresh:
		sign.scale = Vector3.ONE * .05
		sign.create_tween().tween_property(sign, "scale", Vector3.ONE, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _finish():
	mission.complete({"heard": saved.heard.size(), "seconds": float(saved.seconds)})
	mission.say("Ty", "Five neighbors, five missing links. The county can't build them all alone.", 5.0)
	mission.say("Calin", "That's where the city comes in. Come back to the board: a grandmother is waiting by the trishaw.", 6.4)

func _next(p: Node3D = null, taken := []) -> int:
	var best := -1; var near := INF
	var here := rider_xz() if p == null else Vector2(p.global_position.x, p.global_position.z)
	for i in people.size():
		if i in saved.heard or i in taken: continue
		var d: float = here.distance_to(people[i].at)
		if d < near: near = d; best = i
	return best

# Suggest a different stop for each rider, without reserving it. Anyone
# passing a gate can still collect its wish if someone else takes a detour.
func friend_guide(p: Node3D) -> Dictionary:
	var taken := [_next()]
	for q: Node3D in friends():
		var i := _next(q, taken)
		if i < 0: i = _next(q)
		if i < 0: return {}
		if q == p: return {"objective": "Listen to %s · %d/%d wishes" % [NEIGHBORS[i].name, saved.heard.size(), NEIGHBORS.size()], "at": ground(people[i].at)}
		taken.append(i)
	return {}

func instruction() -> String:
	return "Ride up to each neighbor and listen"

func marks() -> Array:
	var i := _next()
	if i < 0: return []
	return [mark(people[i].at, "A neighbor", "Ride up to listen")]

func progress() -> Dictionary:
	return {"visible": true, "value": saved.heard.size(), "max": NEIGHBORS.size(), "label": "Wishes heard %d / %d" % [saved.heard.size(), NEIGHBORS.size()]}
