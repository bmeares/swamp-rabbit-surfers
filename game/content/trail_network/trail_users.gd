extends RefCounted
# People on a mission route: a few staged trail users (so the trail is never
# empty, even at night) plus the live crowd's trail agents near the rider, and
# the courteous-crossing detector both share. The verdict itself is RULES.pass_fault.
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const PROPS = preload("res://content/trail_network/props.gd")
const LANE := 1.25          # m right of the route, as crowd trail walkers keep right
const TRACK_AHEAD := 28.0   # m: start following someone this far ahead
const CROWD_R := 32.0
const HINT_AHEAD := 16.0    # m: "Ring!" over someone you are about to overtake without a bell
var task: RefCounted
var route: Array
var length := 0.0
var users: Array = []
var tracks := {}
var _crowd_last := {}
var _pending: Array = []
var _hinted := {}

func _init(owner: RefCounted, along: Array):
	task = owner; route = along; length = ROUTES.length(along)

# Spread `count` people over [s0, s1], alternating direction. Bodies are built
# one per tick (see step) so staging never hitches a frame.
func stage(count: int, s0: float, s1: float):
	for i in count:
		var row: Dictionary = PROPS.PEOPLE[i % PROPS.PEOPLE.size()].duplicate()
		row.id = "trail_count_user_%d" % i
		var s := lerpf(s0, s1, (float(i) + .5) / float(count))
		_pending.append({"row": row, "s": s, "dir": 1 if i % 2 == 0 else -1})

func _build(entry: Dictionary):
	var row: Dictionary = entry.row
	var node := Node3D.new(); node.name = row.id
	var body: Node3D = task.mission.content.npc_body(row)
	node.add_child(body)
	var lod: Node3D = body.get_meta("lod1", null)
	if is_instance_valid(lod): node.add_child(lod); body.remove_meta("lod1")
	if row.kind == "stroller":
		var buggy: Node3D = PROPS.stroller(); node.add_child(buggy); buggy.position = Vector3(0, 0, -.75)
	elif row.kind == "dog walker":
		var pup: Node3D = PROPS.dog(); node.add_child(pup); pup.position = Vector3(.55, 0, -.9)
	task.root.add_child(node)
	var user := {"id": "staged:" + row.id, "node": node, "s": float(entry.s), "dir": int(entry.dir), "speed": float(row.speed), "kind": str(row.kind), "thanks": 0.0}
	users.append(user)
	_place(user)
	task.mission.content._clip(node, "walk")
	for child in node.get_children():
		var anim: AnimationPlayer = child.get_meta("anim") if child.has_meta("anim") else null
		if anim: anim.speed_scale = clampf(float(row.speed) / 1.25, .8, 2.2)

func _place(user: Dictionary):
	var along: Vector2 = ROUTES.tangent(route, user.s) * float(user.dir)
	var xz: Vector2 = ROUTES.at(route, user.s) + along.orthogonal() * -LANE  # orthogonal() turns left; keep right
	user.xz = xz
	user.velocity = along * float(user.speed)
	var node: Node3D = user.node
	node.global_position = task.ground(xz)
	node.rotation.y = atan2(-along.x, -along.y)

func step(dt: float):
	if not _pending.is_empty(): _build(_pending.pop_front())
	for user in users:
		user.s = float(user.s) + float(user.dir) * float(user.speed) * dt
		if user.s > length - 3.0 or user.s < 3.0:
			user.dir = -int(user.dir); user.s = clampf(float(user.s), 3.0, length - 3.0)
		_place(user)
		if float(user.thanks) > 0.0:
			user.thanks = float(user.thanks) - dt
			if float(user.thanks) <= 0.0: task.mission.content._clip(user.node, "walk")

# Move people the rider has left behind back out ahead, so a count can always finish.
func recycle(rider_s: float, need: bool):
	if not need: return
	for user in users:
		if float(user.s) < rider_s - 18.0 and rider_s + 45.0 < length - 8.0:
			user.s = minf(length - 8.0, rider_s + randf_range(45.0, 85.0))
			user.dir = -1 if randf() < .5 else 1
			_place(user)

func _crowd_people(rider_xz: Vector2, dt: float) -> Array:
	var crowd: Node = task.mission.get_node_or_null("/root/Crowd")
	var out: Array = []
	if crowd == null: return out
	var seen := {}
	for a in crowd.get("agents"):
		if a.dead or a.hidden or a.kind != "trail" or float(a.dp) > CROWD_R: continue
		var id := "crowd:%d" % int(a.id)
		var last: Vector2 = _crowd_last.get(id, a.xz)
		seen[id] = a.xz
		out.append({"id": id, "xz": a.xz, "velocity": (a.xz - last) / maxf(dt, .001), "kind": {"dog": "dog walker", "ebike": "e-bike rider", "cyclist": "cyclist"}.get(a.type, str(a.type)), "agent": a})
	_crowd_last = seen
	return out

# Every crossing completed this tick: [{id, kind, at, overtaking, gap, speed, fault, user, agent}].
func detect(rider_xz: Vector2, heading: Vector2, speed: float, bell_age: float, dt: float) -> Array:
	var people: Array = users.duplicate()
	people.append_array(_crowd_people(rider_xz, dt))
	var passes: Array = []
	var live := {}
	for person in people:
		var id: String = person.id
		live[id] = true
		var rel: Vector2 = person.xz - rider_xz
		var ahead: float = rel.dot(heading)
		var side: float = absf(rel.cross(heading))
		var track: Dictionary = tracks.get(id, {})
		if track.is_empty():
			if ahead > 0.5 and ahead < TRACK_AHEAD and side < RULES.PASS_SIDE_MAX * 2.0: tracks[id] = {"ahead": ahead, "gap": INF}
			continue
		if absf(ahead) < 2.5: track.gap = minf(float(track.gap), side)
		var overtaking: bool = (person.velocity as Vector2).dot(heading) > .3
		if overtaking and ahead > 2.0 and ahead < HINT_AHEAD and bell_age > RULES.BELL_WINDOW and not _hinted.has(id):
			_hinted[id] = true
			if person.has("node"): PROPS.pop_text(task.root, (person.node as Node3D).global_position + Vector3.UP * 2.3, "Ring!", PROPS.COLORS.gold, 44)
		if float(track.ahead) > 0.0 and ahead <= 0.0:
			tracks.erase(id)
			if side < RULES.PASS_SIDE_MAX:
				var gap := minf(float(track.gap), side)
				var at: Vector3 = (person.node as Node3D).global_position if person.has("node") else task.ground(person.xz)
				passes.append({"id": id, "kind": person.kind, "at": at, "overtaking": overtaking, "gap": gap, "speed": speed,
					"fault": RULES.pass_fault(speed, gap, overtaking, bell_age), "user": person if person.has("node") else {}, "agent": person.get("agent", {})})
				_hinted.erase(id)
			continue
		if ahead < -6.0 or ahead > TRACK_AHEAD + 12.0 or side > 10.0:
			tracks.erase(id); _hinted.erase(id)
			continue
		track.ahead = ahead
	for id in tracks.keys():
		if not live.has(id): tracks.erase(id)
	return passes

# Visible reaction: a wave and "Thanks!" for a courteous crossing, a startle for a buzz.
func react(crossing: Dictionary, line: String):
	var polite: bool = crossing.fault == ""
	var user: Dictionary = crossing.user
	PROPS.reaction(task.root, crossing.at + Vector3.UP * 2.2, line, polite)
	if not user.is_empty() and polite:
		task.mission.content._clip(user.node, "wave"); user.thanks = 1.4

func clear():
	for user in users:
		if is_instance_valid(user.node): user.node.queue_free()
	users.clear(); tracks.clear(); _pending.clear()
