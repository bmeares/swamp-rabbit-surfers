extends Node
# b48 (Bennett: "Add a small crowd of NPCs to represent the Boston delegates during the Shannon Lavrin mission"):
# q_shannon_tour's visiting delegation, six anonymous extras (the same npc_body kit as every resident; never
# named, never talkable: only the six real people are characters). 2.62 (Bennett: "These are supposed to be
# delegates from Harvard but they are acting like children"): a delegation from Harvard, adult faculty and
# graduate researchers in plain professional clothes (blazers, suits, a cardigan; set hair, never a cap). They
# stand, talk and walk; they never wave, hop or wander.
# The chapter's tour (content/greenville_welcome/tour.gd) directs them (direct(): they walk the gold line
# behind the rider, gather at each stop, line up for the photo, wait at the trolley). While it directs them
# this node only builds, moves and clears the people. Where no tour runs (an online guest), they stand at the
# current step's stop. Gone when the quest is not under way, and while the rider is more than SHOW_M away.
const QUEST := "q_shannon_tour"
const MAX_PEOPLE := 6        # b93: the performance cap (ROWS has six; the welcome chapter never builds more)
const SHOW_M := 260.0
const WALK_V := 1.5          # m/s idle drift into a slot
const CATCH_V := 5.5         # m/s at most while catching up with the rider
const SNAP_M := 45.0         # farther than this behind the rider: they reappear just behind (out of a long sprint)
# b95 (owner: "make the delegates walk faster"): while the tour directs them they move on the rider's own procedural
# gaits (player/locomotion.gd, baked on their rig), stepped at the cadence their speed needs, so feet plant instead of
# sliding: the long-stride walk while settling into place, an easy upright jog at the tour's pace.
const LOCO = preload("res://player/locomotion.gd")
const JOG_FROM_V := 2.2      # m/s: the jog above this, the walk below (with a little hysteresis)
const GAIT_SCALE := Vector2(0.55, 1.6)   # cadence limits (x the clip's own): never a slow-motion jog or a frantic one
const ROWS := [
	{"sex": "female", "age_band": "adult", "body_type": "slim", "outfit_colour": "#2F3B52", "hair": "bob"},
	{"sex": "male", "age_band": "adult", "body_type": "average", "outfit_colour": "#3A3D42"},
	{"sex": "male", "age_band": "senior", "body_type": "sturdy", "outfit_colour": "#5A4632"},
	{"sex": "female", "age_band": "young_adult", "body_type": "average", "outfit_colour": "#7A2E3A", "hair": "ponytail"},
	{"sex": "male", "age_band": "young_adult", "body_type": "athletic", "outfit_colour": "#26415E"},
	{"sex": "female", "age_band": "senior", "body_type": "average", "outfit_colour": "#6B6F76", "hair": "crop"},
]
# 2.62: the delegation's own look over ROWS (the community-ride neighbours reuse ROWS in running kit): plain
# professional clothes from the kit's wardrobe and a set hairstyle each (a random pick could be a cap).
const LOOK := [
	{"outfit_style": "blazer", "hair": "bob"},
	{"outfit_style": "business", "hair": "crop"},
	{"outfit_style": "blazer", "hair": "swept"},
	{"outfit_style": "pantsuit", "hair": "lowbun", "outfit_colour": "#4A3A44"},
	{"outfit_style": "business", "hair": "crop", "body_type": "slim"},
	{"outfit_style": "cardigan", "hair": "crop"},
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
var mode := ""     # "", "pose" (an online guest's view), "directed" (the tour); "follow" (ride_neighbors.gd)
var anchor := Vector3.INF
var _face := Vector3.FORWARD
var _t := 0.0
var _still := 0.0
var _last := Vector3.INF
var _centre := Vector3.INF
var director: Object = null   # the Greenville Welcome tour directing the group (it moves them; see direct())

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
		var sp: Dictionary = c.step(QUEST)
		want = "pose"   # 2.62: the tour directs them; here (an online guest) they stand at the current step's stop
		at = c.place(str(sp.get("place", "")))
	if want == "" or not at is Vector3 or not (at as Vector3).is_finite() \
			or Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() > SHOW_M:
		_clear()
		return
	if want != mode or (at as Vector3).distance_to(anchor) > 1.0:
		mode = want
		anchor = at
		var d: Vector3 = p.global_position - anchor  # the group faces where the rider comes from
		d.y = 0.0
		_face = d.normalized() if d.length() > 0.5 else Vector3.FORWARD
		_spawn_at_slots(p)

func _spawn_at_slots(p: Node3D):
	if people.is_empty():
		for i in ROWS.size():
			var row: Dictionary = ROWS[i].duplicate()
			row.merge(LOOK[i], true)
			row.id = "harvard_delegate_%d" % i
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
		# standing: face the rider when near, else the group's facing; now and then a word with a colleague
		var to: Vector3 = p.global_position - a.global_position
		to.y = 0.0
		var inward: Vector3 = (_centre - a.global_position) if _centre.is_finite() else _face
		inward.y = 0.0
		var look := to if to.length() < 9.0 else inward
		if look.length() > 0.1: a.rotation.y = lerp_angle(a.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-4.0 * dt))
		var g: float = a.get_meta("gesture", 0.0) - dt
		if g < -2.4: g = randf_range(3.0, 9.0)
		a.set_meta("gesture", g)
		_clip(a, "talk" if g < 0.0 and i % 2 == 0 else "idle")

func _step(a: Node3D, d: Vector2, v: float, dt: float, p: Node3D, gait := false):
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
	if gait and _gait(a, mv.length() / maxf(dt, .001), dt): return
	_clip(a, "walk")
	var ap: AnimationPlayer = _anim(a)
	if ap: ap.speed_scale = clampf(v / 1.4, 0.8, 2.2)

func _anim(a: Node3D) -> AnimationPlayer:
	for ch in a.get_children():
		if ch.has_meta("anim"): return ch.get_meta("anim")
	return null

func _animators(a: Node3D) -> Array:
	return a.get_meta("tour_players") if a.has_meta("tour_players") else [_anim(a)]

func _clip(a: Node3D, c: String):
	for ap: AnimationPlayer in _animators(a):
		if ap and ap.has_animation(c) and ap.current_animation != c:
			ap.play(c, 0.3)
			if c != "walk": ap.speed_scale = 1.0

# Match the distance covered this step, including the character kit's forward scale outside the rig.
# The tour smooths movement itself. Mateo's race still smooths its playback speed here.
func _gait(a: Node3D, v: float, dt: float) -> bool:
	var players := _animators(a)
	var ap: AnimationPlayer = players[0]
	var sk = a.get_meta("gait_skeleton") if a.has_meta("gait_skeleton") else null
	if ap == null or not sk is Skeleton3D or not ap.has_animation("motion/run"): return false
	if director != null:
		v /= sk.global_basis.z.length()
	else:
		v = lerpf(float(a.get_meta("gait_v", v)), v, 1.0 - exp(-8.0 * dt))
		a.set_meta("gait_v", v)
	var jog := v > (JOG_FROM_V - .3 if ap.current_animation == "motion/run" else JOG_FROM_V)
	var clip := "motion/run" if jog else "motion/walk"
	var rate := clampf(LOCO.cadence(sk, clip.trim_prefix("motion/"), v), GAIT_SCALE.x, GAIT_SCALE.y)
	for player: AnimationPlayer in players:
		if player.current_animation != clip:
			var phase := LOCO.transition_phase(player, clip) if director != null else -1.0
			player.play(clip, .25)
			if phase >= 0.0: LOCO.restore_phase(player, clip, phase)
		player.speed_scale = rate
	return true

# The near and distant bodies share a rig. Install the cached gaits on both so the distant one walks too.
func _install_gait(a: Node3D):
	var players: Array[AnimationPlayer] = []
	for body in a.get_children():
		if not body.has_meta("anim"): continue
		var ap: AnimationPlayer = body.get_meta("anim")
		if ap == null: continue
		var found := body.find_children("*", "Skeleton3D", true, false)
		if found.is_empty(): continue
		var sk: Skeleton3D = found[0]
		for bone in ["hips", "spine", "neck", "head", "thigh.L", "shin.L", "foot.L", "toe.L", "upper_arm.L", "forearm.L", "hand.L"]:
			if sk.find_bone(bone) < 0: return   # not the shared rig: keep the body's own walk
		LOCO.install(ap, sk)
		if players.is_empty(): a.set_meta("gait_skeleton", sk)
		if director == null: return
		players.append(ap)
	if not players.is_empty(): a.set_meta("tour_players", players)

# --- A Greenville Welcome: the tour directs the group ------------------------------------------
# The tour `by` takes the group: built here if needed (at most MAX_PEOPLE), standing round `at` facing `face`.
# Returns the people; the tour moves them with walk_toward / face_toward / play until undirect().
func direct(by: Object, at: Vector3, face: Vector3) -> Array:
	director = by
	_face = Vector3(face.x, 0.0, face.z).normalized() if Vector2(face.x, face.z).length() > .1 else Vector3.FORWARD
	if mode != "directed" or people.is_empty():
		_clear()
		anchor = at
		for i in mini(ROWS.size(), MAX_PEOPLE):
			var row: Dictionary = ROWS[i].duplicate()
			row.merge(LOOK[i], true)
			row.id = "harvard_delegate_%d" % i
			var a := Node3D.new()
			a.name = row.id
			var body: Node3D = preload("res://content/content.gd").npc_body(row)
			a.add_child(body)
			var lod = body.get_meta("lod1") if body.has_meta("lod1") else null
			if lod is Node3D: a.add_child(lod); body.remove_meta("lod1")
			content.add_child(a)
			people.append(a)
			var r: Vector2 = RING[i % RING.size()]
			var spot := at + Vector3(cos(deg_to_rad(r.y)), 0.0, sin(deg_to_rad(r.y))) * (r.x + 1.0)
			var g := _ground(spot, at.y)
			a.global_position = g if g.is_finite() else at
			a.rotation.y = atan2(-_face.x, -_face.z)
			_install_gait(a)
			_clip(a, "idle")
	mode = "directed"
	return people

func undirect():
	director = null
	_clear()

# Stop within 0.35 m of a fixed goal. A moving place in the group can come that close on the inside
# of a bend; keep stepping through it so the walker doesn't switch to idle for a frame.
func walk_toward(a: Node3D, goal: Vector3, v: float, dt: float, moving_goal := false) -> bool:
	if not is_instance_valid(a) or not goal.is_finite(): return true
	var d := Vector2(goal.x - a.global_position.x, goal.z - a.global_position.z)
	if not moving_goal and d.length() < .35:
		_clip(a, "idle")
		return true
	if d.length() > SNAP_M:
		var landing := _ground(goal, goal.y)
		if landing.is_finite(): a.global_position = landing
		return true
	_step(a, d, minf(v, d.length() / maxf(dt, .001)), dt, content.main.me(), true)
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
