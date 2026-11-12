extends Node
# b48 (Bennett: "Add a small crowd of NPCs to represent the Boston delegates during the Shannon Lavrin mission"):
# q_shannon_tour's visitors from Boston, six anonymous extras in business clothes (the same npc_body kit as every
# resident; never named, never talkable: only the six real people are characters).
#   step 0 (the Falls Park welcome walk): they wait in a cluster at the walk's start; once the route is running they
#            follow the rider as a loose group (two rows behind), catching up at each regroup stop;
#   step 1 (the runaway pennants): they watch from the Falls Park lawn below the bridge;
#   step 2 (the Main Street postcard): they pose on the sidewalk at the postcard stop;
#   step 3 (back to Shannon): they stay at the falls (the post scene: "half the group is still on the Liberty Bridge").
# Gone when the quest is not under way, and while the rider is more than SHOW_M from the group. A child of content.
# b93 A Greenville Welcome (content/greenville_welcome/): the chapter's beats direct the group themselves (direct():
# they follow, wander off, ask questions, cheer from the bridge rail, pose, wave from the trolley). While a beat
# directs them this node only builds, moves and clears the people; the step-by-step behaviour above stays the
# fallback where no beat runs (an online guest sees the group standing at the current beat's spot).
const QUEST := "q_shannon_tour"
const MAX_PEOPLE := 6        # b93: the performance cap (ROWS has six; the welcome chapter never builds more)
const SHOW_M := 260.0
const WALK_V := 1.5          # m/s idle drift into a slot
const CATCH_V := 5.5         # m/s at most while catching up with the rider
const SNAP_M := 45.0         # farther than this behind the rider: they reappear just behind (out of a long sprint)
const ROWS := [
	{"sex": "female", "age_band": "adult", "body_type": "slim", "outfit_colour": "#2F3B52", "hair": "bob"},
	{"sex": "male", "age_band": "adult", "body_type": "average", "outfit_colour": "#3A3D42"},
	{"sex": "male", "age_band": "senior", "body_type": "sturdy", "outfit_colour": "#5A4632"},
	{"sex": "female", "age_band": "young_adult", "body_type": "average", "outfit_colour": "#7A2E3A", "hair": "ponytail"},
	{"sex": "male", "age_band": "young_adult", "body_type": "athletic", "outfit_colour": "#26415E"},
	{"sex": "female", "age_band": "senior", "body_type": "average", "outfit_colour": "#6B6F76", "hair": "crop"},
]
# a standing group: a loose ring (radius m, angle deg) round a point beside the stop, chatting inward
const RING := [Vector2(1.5, 0.0), Vector2(1.7, 62.0), Vector2(1.4, 118.0), Vector2(1.6, 180.0), Vector2(1.5, 240.0), Vector2(1.8, 300.0)]
# following (x across, z behind the rider): wide of the rider, so the follow camera sees the group at its sides
const FOLLOW := [Vector2(-2.0, 1.2), Vector2(2.1, 1.4), Vector2(-2.9, 2.6), Vector2(3.0, 2.8), Vector2(-1.4, 3.6), Vector2(1.5, 3.9)]
# the rider stopped (a regroup stop, a look round): they gather in an arc in front, where the camera looks
const GATHER := [Vector2(-1.7, -3.0), Vector2(-0.6, -3.5), Vector2(0.6, -3.5), Vector2(1.7, -3.0), Vector2(-2.6, -2.2), Vector2(2.6, -2.2)]
const STOP_S := 1.0          # seconds the rider has to stand still before the group gathers in front

var content: Node
var people: Array[Node3D] = []
var mode := ""     # "", "wait", "follow", "watch", "pose"
var anchor := Vector3.INF
var _face := Vector3.FORWARD
var _t := 0.0
var _still := 0.0
var _last := Vector3.INF
var _centre := Vector3.INF
var director: Object = null   # b93: the Greenville Welcome beat directing the group (it moves them; see direct())

func _physics_process(dt: float):
	if director != null: return
	_t -= dt
	if _t <= 0.0:
		_t = 0.5
		_decide()
	if people.is_empty(): return
	var p: Node3D = content.main.me()
	if p == null: return
	if mode == "follow": _follow(p, dt)
	else: _settle(p, dt)

# What the group does for the current step, and where.
func _decide():
	var c := content
	var p: Node3D = c.main.me() if c and c.main else null
	var qs = c.st().get("quests", {}).get(QUEST) if c and c.data.quests.has(QUEST) else null
	var want := ""
	var at = null
	if p != null and qs is Dictionary and int(qs.get("step", 0)) < c.data.quests[QUEST].steps.size():
		var step := int(qs.step)
		var sp: Dictionary = c.step(QUEST)
		match step:
			0:
				var wm = c.main.get("world_missions")
				if wm and wm.step_running(QUEST):
					want = "follow"
					at = p.global_position
				else:
					want = "wait"
					at = c.place(str(sp.get("place", "")))
			1:  # from the Falls Park lawn (the bridge's landmark origin is off its curved deck)
				want = "watch"
				at = c.place("story:tour_falls")
			2, 3:  # b93: the group photo, then the delegates' trolley (each step's place)
				want = "pose"
				at = c.place(str(sp.get("place", "")))
	if want == "" or not at is Vector3 or not (at as Vector3).is_finite() \
			or (want != "follow" and Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() > SHOW_M):
		_clear()
		return
	if want != mode or (want != "follow" and (at as Vector3).distance_to(anchor) > 1.0):
		var was_following := mode == "follow"
		mode = want
		anchor = at
		if want == "follow":  # (a reload mid-walk) they start just behind the rider
			var fwd := -p.global_basis.z
			fwd.y = 0.0
			_face = -fwd.normalized() if fwd.length() > 0.1 else Vector3.BACK
			if people.is_empty(): _spawn_at_slots(p)
		else:
			var d: Vector3 = p.global_position - anchor  # the group faces where the rider comes from
			d.y = 0.0
			_face = d.normalized() if d.length() > 0.5 else Vector3.FORWARD
			if people.is_empty() or not was_following: _spawn_at_slots(p)
			else:
				for i in people.size(): people[i].set_meta("goal", _slot(i))

func _spawn_at_slots(p: Node3D):
	if people.is_empty():
		for i in ROWS.size():
			var row: Dictionary = ROWS[i].duplicate()
			row.id = "boston_delegate_%d" % i
			row.outfit_style = "business"
			var a := Node3D.new()
			a.name = row.id
			a.add_child(preload("res://content/content.gd").npc_body(row))
			content.add_child(a)
			people.append(a)
	for i in people.size():
		var q := _slot(i)
		people[i].set_meta("goal", q)
		if mode != "follow" or not people[i].has_meta("placed"):
			people[i].global_position = q
			people[i].rotation.y = atan2(-_face.x, -_face.z)
		people[i].set_meta("placed", true)
		people[i].set_meta("gesture", randf() * 4.0)

# A standing slot beside the stop (never on it: the rider stands in the marker), on footing level with the stop (the
# Liberty Bridge deck is narrow: a slot off the deck pulls in toward the stop until it is on the deck).
func _slot(i: int) -> Vector3:
	var side := _face.cross(Vector3.UP)
	var r: Vector2 = RING[i % RING.size()]
	var off := Vector3(cos(deg_to_rad(r.y)), 0.0, sin(deg_to_rad(r.y))) * r.x
	for axis in [side, -side, _face, -_face]:  # beside the stop first; on a narrow footing, along it
		for k in [4.5, 3.2]:
			var c: Vector3 = anchor + axis * k + off
			var q := _ground(c, anchor.y)
			if q.is_finite() and absf(q.y - anchor.y) < 1.2 and content._dry(q):
				_centre = anchor + axis * k
				return q
	return anchor

func _clear():
	for a in people:
		if is_instance_valid(a): a.queue_free()
	people.clear()
	mode = ""
	anchor = Vector3.INF

# Follow the actual surface at each slot. The old ref_y fallback held people in the air
# after a slope or when the player's body origin was above their feet. A short ray from
# their current floor also finds elevated bridge decks beyond _walk_y's terrain range.
func _ground(at: Vector3, ref_y: float) -> Vector3:
	if not at.is_finite(): return Vector3.INF
	var g: Vector3 = content._walk_y(Vector2(at.x, at.z))
	if not g.is_finite(): return Vector3.INF
	if is_finite(ref_y) and content.is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(at.x, ref_y + 1.0, at.z), Vector3(at.x, minf(g.y, ref_y) - 1.0, at.z))
		query.collide_with_areas = false
		# Delegates are visual nodes. Exclude rider bodies from their footing.
		var excluded: Array[RID] = []
		for rider in content.main.players.get_children():
			if rider is CollisionObject3D: excluded.append(rider.get_rid())
		query.exclude = excluded
		var hit := preload("res://world/ground_ray.gd").intersect(content.get_viewport().world_3d.direct_space_state, query)
		if hit and hit.normal.y > 0.6: return hit.position
	return g

func _follow(p: Node3D, dt: float):
	var fwd := -p.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var moved: float = p.global_position.distance_to(_last) if _last.is_finite() else 0.0
	_last = p.global_position
	_still = _still + dt if moved < 0.6 * dt else 0.0
	var slots: Array = GATHER if _still > STOP_S else FOLLOW
	for i in people.size():
		var a := people[i]
		var s: Vector2 = slots[i % slots.size()]
		var goal: Vector3 = p.global_position + side * s.x - fwd * s.y
		var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z)
		if not d.is_finite() or d.length() > SNAP_M:
			var landing := _ground(p.global_position - fwd * (6.0 + s.y) + side * s.x, p.global_position.y)
			if landing.is_finite(): a.global_position = landing
			continue
		if d.length() < 0.3:  # in its place: face the rider, and refresh footing as tiles stream in
			var footing := _ground(a.global_position, a.global_position.y)
			if footing.is_finite(): a.global_position = footing
			var to: Vector3 = p.global_position - a.global_position
			if Vector2(to.x, to.z).length() > 0.3: a.rotation.y = lerp_angle(a.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-5.0 * dt))
			_clip(a, "idle")
			continue
		_step(a, d, clampf(d.length() * 0.9, 0.0, CATCH_V), dt, p)

func _settle(p: Node3D, dt: float):
	for i in people.size():
		var a := people[i]
		if not a.has_meta("goal"): a.set_meta("goal", _slot(i))
		var goal: Vector3 = a.get_meta("goal")
		var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z)
		if not d.is_finite() or d.length() > SNAP_M:
			a.global_position = _ground(goal, anchor.y)
			continue
		if d.length() > 0.3:
			_step(a, d, minf(WALK_V + d.length() * 0.3, CATCH_V), dt, p)
			continue
		# standing: face the rider when near, else the group's facing; now and then a wave or a chat (a gesture)
		var to: Vector3 = p.global_position - a.global_position
		to.y = 0.0
		var inward: Vector3 = (_centre - a.global_position) if _centre.is_finite() else _face
		inward.y = 0.0
		var look := to if to.length() < 9.0 else inward
		if look.length() > 0.1: a.rotation.y = lerp_angle(a.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-4.0 * dt))
		var g: float = a.get_meta("gesture", 0.0) - dt
		if g < -2.4: g = randf_range(3.0, 9.0)
		a.set_meta("gesture", g)
		_clip(a, ("wave" if mode == "pose" or i % 2 == 0 else "talk") if g < 0.0 else "idle")

func _step(a: Node3D, d: Vector2, v: float, dt: float, p: Node3D):
	if v < 0.05 or d.length() < 0.05:
		_clip(a, "idle")
		return
	var mv := d.normalized() * minf(v * dt, d.length())
	var at := a.global_position + Vector3(mv.x, 0.0, mv.y)
	var footing := _ground(at, a.global_position.y)
	if not footing.is_finite():
		_clip(a, "idle")
		return
	a.global_position = footing
	a.rotation.y = atan2(-mv.x, -mv.y)
	_clip(a, "walk")
	var ap: AnimationPlayer = _anim(a)
	if ap: ap.speed_scale = clampf(v / 1.4, 0.8, 2.2)

func _anim(a: Node3D) -> AnimationPlayer:
	for ch in a.get_children():
		if ch.has_meta("anim"): return ch.get_meta("anim")
	return null

func _clip(a: Node3D, c: String):
	var ap := _anim(a)
	if ap and ap.has_animation(c) and ap.current_animation != c:
		ap.play(c, 0.3)
		if c != "walk": ap.speed_scale = 1.0

# --- b93 A Greenville Welcome: a beat directs the group ------------------------------------------
# The beat `by` takes the group: built here if needed (at most MAX_PEOPLE), standing round `at` facing `face`.
# Returns the people; the beat moves them with walk_toward / face_toward / play until undirect().
func direct(by: Object, at: Vector3, face: Vector3) -> Array:
	director = by
	_face = Vector3(face.x, 0.0, face.z).normalized() if Vector2(face.x, face.z).length() > .1 else Vector3.FORWARD
	if mode != "directed" or people.is_empty():
		_clear()
		anchor = at
		for i in mini(ROWS.size(), MAX_PEOPLE):
			var row: Dictionary = ROWS[i].duplicate()
			row.id = "boston_delegate_%d" % i
			row.outfit_style = "business"
			var a := Node3D.new()
			a.name = row.id
			var body: Node3D = preload("res://content/content.gd").npc_body(row)
			a.add_child(body)
			var lod = body.get_meta("lod1", null)
			if lod is Node3D: a.add_child(lod); body.remove_meta("lod1")
			content.add_child(a)
			people.append(a)
			var r: Vector2 = RING[i % RING.size()]
			var spot := at + Vector3(cos(deg_to_rad(r.y)), 0.0, sin(deg_to_rad(r.y))) * (r.x + 1.0)
			var g := _ground(spot, at.y)
			a.global_position = g if g.is_finite() else at
			a.rotation.y = atan2(-_face.x, -_face.z)
			_clip(a, "idle")
	mode = "directed"
	return people

func undirect():
	director = null
	_clear()

# One step toward `goal` at up to `v` m/s on real footing; true once there (within 0.35 m).
func walk_toward(a: Node3D, goal: Vector3, v: float, dt: float) -> bool:
	if not is_instance_valid(a) or not goal.is_finite(): return true
	var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z)
	if d.length() < .35:
		_clip(a, "idle")
		return true
	if d.length() > SNAP_M:
		var landing := _ground(goal, goal.y)
		if landing.is_finite(): a.global_position = landing
		return true
	_step(a, d, minf(v, d.length() / maxf(dt, .001)), dt, content.main.me())
	return false

func face_toward(a: Node3D, at: Vector3, dt: float):
	if not is_instance_valid(a): return
	var to := at - a.global_position
	if Vector2(to.x, to.z).length() > .2: a.rotation.y = lerp_angle(a.rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-6.0 * dt))

func play(a: Node3D, c: String):
	if is_instance_valid(a): _clip(a, c)

func footing(at: Vector3) -> Vector3:
	var g := _ground(at, at.y)
	return g if g.is_finite() else at
