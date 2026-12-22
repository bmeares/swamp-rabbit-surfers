extends "res://content/room_to_grow/beat.gd"
# BEAT 3 · OPENING DAY. At the neighborhood play space the children come up one at a time and
# show what they want (a bubble: ball, blocks, paint or books). Hand over the matching kit
# with one press; matches in a row build a combo, a mix-up only earns a shake of the head.
# The play area fills as each child runs off with a kit. Then a short celebration with
# Tina and the chapter's star card; Continue completes the quest (reward through content).
const PROMPTS = preload("res://ui/input_prompts.gd")
const DIFF = preload("res://content/difficulty.gd")
const START_M := 14.0          # the hand-out begins when the rider is this close to the daycare
const ASK_M := 2.8             # the front child stands this far in front of the rider
const QUEUE_GAP := 1.3
const SPAWN_M := 9.0
const BODIES := 5              # children built at most (the rest re-use them)
const CELEBRATE_S := 2.6
const CRATE_SIDE := 1.7
const CANOPY = preload("res://camera/canopy.gd")
const VIEW_RECHECK_S := 1.0
const VIEW_RECHECKS := 4      # the first few seconds only (it scans the planted trees)    # trees stream in around a newly reached site: the view is re-checked this often
const TREE_CLEAR_M := 2.6      # the opening-day view keeps trunks this far off its line of sight (crowns are wide)
var built := false
var started := false
var handout: Dictionary = {}
var kids: Array = []           # [{node, state, kind, bubble}] built bodies
var line_up: Array = []        # indices into kids, front first
var crates := {}
var tina: Node3D
var site := Vector2.INF
var play_dir := Vector2(0, 1)
var _next_request := 0
var _celebrate_t := -1.0
var _card := false
var _cam_aim := Vector3.ZERO
var _view_t := 0.0
var _rechecks := 0
var cam: Camera3D           # the hand-out view: over the rider's shoulder, the queue and the play area in frame

func begin():
	var at = mission.content.place(str(step.get("place", "story:daycare_main")))
	if at is Vector3: site = Vector2(at.x, at.z)
	mission.hud.continued.connect(_continue)
	mission.hud.chosen.connect(_chosen)

func _build():
	built = true
	play_dir = _open_side()
	var side := play_dir.orthogonal()
	for i in RULES.KIT_TYPES.size():
		var kind: String = RULES.KIT_TYPES[i]
		var crate: Node3D = PROPS.kit(kind)
		add(crate, site - play_dir * .6 + side * (CRATE_SIDE + .6 * i) - side * .0, facing_yaw(site, site + play_dir))
		crates[kind] = crate
	for i in 3:   # the play area: mats where the children play with their kits
		var mat: Node3D = PROPS.piece("play") if i == 1 else PROPS.piece("garden") if i == 2 else PROPS.piece("seat")
		add(mat, site + play_dir * 6.5 + side * (float(i) - 1.0) * 3.2, facing_yaw(site + play_dir * 6.5, site))
	var tina_at := site - side * 2.6 + play_dir * 1.6
	person(mission.tina_row(), ground(tina_at), facing_yaw(tina_at, site + play_dir * 3.0), _got_tina, "wave")

func _got_tina(n: Node3D):
	tina = n
	mission.tina = n

# Over the rider's shoulder, the queue in frame: of a ring of candidate views, the one whose line of sight keeps
# farthest from every trunk (park trees have no colliders) and that nothing solid blocks.
func _clear_view(aim: Vector3) -> Vector3:
	var space := root.get_world_3d().direct_space_state
	var p := rider()
	var best := ground(site - play_dir * 2.5) + Vector3.UP * 6.5
	var best_score := -INF
	for turn in [0.0, -.5, .5, -1.0, 1.0, -1.6, 1.6]:
		var back := play_dir.rotated(turn)
		var side := back.orthogonal()
		for back_up in [[2.0, 5.0], [3.2, 4.0], [4.2, 3.2]]:
			for lateral in [-.8, .8]:
				var at: Vector3 = ground(site - back * float(back_up[0]) + side * float(lateral)) + Vector3.UP * float(back_up[1])
				var q := PhysicsRayQueryParameters3D.create(aim, at)
				if p: q.exclude = [p.get_rid()]
				if not space.intersect_ray(q).is_empty(): continue
				var score := _clearance(Vector2(at.x, at.z), Vector2(aim.x, aim.z)) - absf(float(turn)) * .4   # prefer behind the rider
				if CANOPY.is_in_canopy(at) or CANOPY.occluded_by_canopy(at, aim): score -= 3.0
				if score > best_score: best_score = score; best = at
	return best

# The sight line's distance to the nearest trunk (a trunk right by the camera counts double).
func _clearance(from: Vector2, to: Vector2) -> float:
	var clear := 99.0
	for t in _site_trees():
		clear = minf(clear, minf(Geometry2D.get_closest_point_to_segment(t, from, to).distance_to(t), t.distance_to(from) * .5))
	return clear

func _trees_in_view(from: Vector2, to: Vector2) -> bool:
	for t in _site_trees():
		if t.distance_to(from) < TREE_CLEAR_M * 2.0: return true   # a canopy round the camera
		if Geometry2D.get_closest_point_to_segment(t, from, to).distance_to(t) < TREE_CLEAR_M: return true
	return false

# Trunks around the site: scattered trees (world.tree_spots), the lazy forest and planted trees (world.nature), once.
var _trees: Array = []
var _trees_ready := false
func _site_trees() -> Array:
	if _trees_ready: return _trees
	_trees_ready = true
	var w: Node = mission.content.main.get_node_or_null("World")
	if w == null: return _trees
	if w.has_method("trees_near"):
		for i in w.trees_near(site, 30.0): _trees.append(w.tree_spots[i])
	if w.has_method("forest_data"):   # the lazy park / aerial forest (no colliders, not in tree_spots)
		var forest: Dictionary = w.forest_data(site, 30.0)
		for id in forest:
			for xf in forest[id]:
				var f: Vector3 = (xf as Transform3D).origin
				if Vector2(f.x, f.z).distance_to(site) < 30.0: _trees.append(Vector2(f.x, f.z))
	var nature = w.get("nature")
	if nature is Dictionary:
		for id in nature:
			for xf in nature[id]:
				var o: Vector3 = (xf as Transform3D).origin
				if Vector2(o.x, o.z).distance_to(site) < 30.0: _trees.append(Vector2(o.x, o.z))
	return _trees

func _open_side() -> Vector2:
	var w: Node = mission.content.main.get_node_or_null("World")
	var best := Vector2(0, 1); var best_score := -1
	for k in 8:
		var dir := Vector2.from_angle(TAU * k / 8.0)
		var score := 0
		for r in [2.0, 4.0, 6.0, 8.0, 10.0]:
			for lateral in [-2.5, 0.0, 2.5]:
				var q: Vector2 = site + dir * float(r) + dir.orthogonal() * float(lateral)
				if w == null or (w._poly_at(q).is_empty() and not w._wet_at(q) and not w.in_carriageway(q, .3)): score += 1
		if score > best_score: best_score = score; best = dir
	return best

# --- per frame ---------------------------------------------------------------------------------
func tick(dt: float):
	if not site.is_finite(): return
	var d := rider_xz().distance_to(site)
	if not built:
		if d < 150.0: _build()
		return
	if not started:
		if d < START_M: _start()
		return
	var p := rider()
	p.parked = true; p.velocity = Vector3.ZERO
	saved.seconds = float(saved.seconds) + dt
	handout.seconds = float(handout.seconds) + dt
	_fill_queue()
	_walk_queue(dt)
	_view_t += dt
	if is_instance_valid(cam) and _view_t >= VIEW_RECHECK_S and _rechecks < VIEW_RECHECKS:
		_view_t = 0.0; _rechecks += 1
		var at := cam.global_position
		_trees_ready = false; _trees.clear()   # trees stream in around a newly reached site
		if _trees_in_view(Vector2(at.x, at.z), Vector2(_cam_aim.x, _cam_aim.z)) or CANOPY.occluded_by_canopy(at, _cam_aim):
			cam.global_position = _clear_view(_cam_aim); cam.look_at(_cam_aim, Vector3.UP)
	if _celebrate_t >= 0.0:
		_celebrate_t -= dt
		if _celebrate_t < 0.0 and not _card: _show_card()

func _start():
	started = true
	handout = RULES.new_handout(RULES.kids(mission.level()), int(Time.get_ticks_usec() % 100000), mission.level())
	var p := rider()
	p.velocity = Vector3.ZERO; p.speed = 0.0
	p.rotation.y = facing_yaw(rider_xz(), rider_xz() + play_dir)
	p.global_position = ground(site) + Vector3.UP * .05
	p.parked = true
	cam = Camera3D.new(); cam.name = "OpeningDayCam"; cam.fov = 60.0; root.add_child(cam)
	var aim: Vector3 = ground(site + play_dir * 3.4) + Vector3.UP * 1.0
	_cam_aim = aim
	cam.global_position = _clear_view(aim)
	cam.look_at(aim, Vector3.UP)
	cam.current = true
	mission.hud.show_banner(true, "OPENING DAY", "")
	mission.hud.show_meter(false); mission.hud.set_signals({})
	mission.hud.show_chooser(true, "Give each child the kit they show you")
	_update_hud()
	if is_instance_valid(tina): mission.clip(tina, "talk")
	say("Here they come! Give each child the kit they ask for.", 4.4)
	var audio := mission.get_node_or_null("/root/Audio")
	if audio and audio.has_method("sfx_loop"):
		# The bed sits under the effects: its mean level is -23 dB (ffmpeg volumedetect), so -2 dB puts it near the
		# -25 dB the district's bulldozer bed plays at (-17 dB sample, -8 dB gain); +8 dB was a sign slip.
		var loop = audio.sfx_loop("playground_kids_distant", root, -2.0)
		if loop and "bus" in loop: loop.bus = "Ambience"

# Keep up to KIDS_AT_ONCE children walking up; bodies are re-used once the play area is busy.
func _fill_queue():
	while line_up.size() < RULES.KIDS_AT_ONCE and _next_request < handout.wants.size():
		var kid := _free_kid()
		if kid.is_empty(): return
		kid.kind = str(handout.wants[_next_request]); kid.index = _next_request; kid.ask_t = 0.0; _next_request += 1
		kid.state = "walking"
		for c in kid.node.get_children():
			if c.has_meta("toy"): c.queue_free()
		var from := site + play_dir * SPAWN_M + play_dir.orthogonal() * randf_range(-2.0, 2.0)
		kid.node.global_position = ground(from)
		mission.clip(kid.node, "walk")
		line_up.append(kids.find(kid))

func _free_kid() -> Dictionary:
	for kid in kids:
		if kid.state == "idle": return kid
	if kids.size() < BODIES:
		var entry := {"node": null, "state": "building", "kind": "", "bubble": null}
		kids.append(entry)
		var row: Dictionary = PROPS.KID_ROWS[(kids.size() - 1) % PROPS.KID_ROWS.size()].duplicate()
		row.id = "rtg_open_kid_%d" % kids.size()
		person(row, ground(site + play_dir * SPAWN_M), 0.0, _kid_built.bind(entry), "walk")
		return {}
	for kid in kids:   # the busiest play area sends its first child back for another turn
		if kid.state == "playing": return kid
	return {}

func _kid_built(node: Node3D, entry: Dictionary):
	playful.append(node)
	entry.node = node
	entry.state = "idle"

func _queue_spot(i: int) -> Vector2:
	return rider_xz() + play_dir * (ASK_M + QUEUE_GAP * i) + play_dir.orthogonal() * (.5 * float(i % 2))

func _walk_queue(dt: float):
	for i in line_up.size():
		var kid: Dictionary = kids[line_up[i]]
		var node: Node3D = kid.node
		if not is_instance_valid(node): continue
		var to := _queue_spot(i)
		var at := Vector2(node.global_position.x, node.global_position.z)
		if at.distance_to(to) > .15:
			var step_m := minf(at.distance_to(to), RULES.walk_speed(int(handout.served)) * dt)
			var next := at + (to - at).normalized() * step_m
			node.global_position = ground(next)
			node.rotation.y = facing_yaw(at, to)
			if kid.state != "walking":
				kid.state = "walking"
				mission.clip(node, "walk")
		elif i == 0 and kid.state != "asking":
			kid.state = "asking"
			node.rotation.y = facing_yaw(at, rider_xz())
			mission.clip(node, "wave")
			_show_bubble(kid)
		elif i == 0 and kid.state == "asking":
			kid.ask_t = float(kid.get("ask_t", 0.0)) + dt
			var art: Node3D = kid.bubble.get_node_or_null("Icon") if is_instance_valid(kid.bubble) else null
			if art: art.rotation.y += dt * 1.6
			if float(kid.ask_t) >= RULES.MIND_AFTER_S:
				var changed := RULES.change_mind(handout, int(kid.get("index", -1)))
				if changed != "":   # "Ooh, actually...": the bubble swaps to another kit
					kid.kind = changed
					PROPS.pop_text(root, node.global_position + Vector3.UP * 3.0, "Wait! That one!", PROPS.GOLD, 46)
					PROPS.hop(node, true)
					mission.sound("party_pop", null, -4.0, 1.3)
					_show_bubble(kid)
		elif i > 0 and kid.state == "walking":
			kid.state = "waiting"
			node.rotation.y = facing_yaw(at, rider_xz())
			mission.clip(node, "idle")

func _show_bubble(kid: Dictionary):
	if is_instance_valid(kid.bubble): kid.bubble.queue_free()
	var bubble: Node3D = PROPS.bubble(kid.kind)
	kid.node.add_child(bubble); bubble.position = Vector3(0, 2.15, 0)
	bubble.scale = Vector3.ONE * .2
	bubble.create_tween().tween_property(bubble, "scale", Vector3.ONE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	kid.bubble = bubble
	_update_hud()

# --- a hand-out --------------------------------------------------------------------------------
func _chosen(kind: String):
	if not started or line_up.is_empty() or _celebrate_t >= 0.0: return
	var kid: Dictionary = kids[line_up[0]]
	if kid.state != "asking": return
	if RULES.hand(handout, kind):
		line_up.pop_front()
		_served(kid, kind)
	else:
		mission.hud.flash(kind, false)
		mission.sound("party_bump", null, -6.0)
		PROPS.pop_text(root, kid.node.global_position + Vector3.UP * 2.9, "Not that one!", PROPS.RED, 46)
		PROPS.hop(kid.node, false)
		if is_instance_valid(kid.bubble):
			var b: Node3D = kid.bubble
			var tween := b.create_tween()
			for x in [.15, -.12, .08, 0.0]: tween.tween_property(b, "position:x", x, .05)
	_update_hud()

func _served(kid: Dictionary, kind: String):
	var combo := int(handout.combo)
	mission.hud.flash(kind, true)
	mission.sound("coin_pickup", null, -3.0, 1.0 + .07 * mini(combo, 8))
	if is_instance_valid(kid.bubble): kid.bubble.queue_free()
	kid.bubble = null
	var crate: Node3D = crates.get(kind)
	var toy: Node3D = PROPS.icon(kind, 1.2); root.add_child(toy); toy.set_meta("toy", true)
	var from: Vector3 = (crate.global_position if is_instance_valid(crate) else rider().global_position) + Vector3.UP * .6
	var spot := site + play_dir * randf_range(4.5, 8.0) + play_dir.orthogonal() * randf_range(-4.0, 4.0)
	toy.global_position = from
	var tween := toy.create_tween()
	tween.tween_method(_arc.bind(toy, from, kid.node.global_position + Vector3.UP * 1.0), 0.0, 1.0, .35)
	tween.tween_callback(_attach.bind(toy, kid.node))
	PROPS.pop_text(root, kid.node.global_position + Vector3.UP * 2.6, ("Yes! ×%d" % combo) if combo > 1 else "Yes!", PROPS.GREEN, 56)
	if combo >= 3: mission.hud.popup("Combo ×%d!" % combo)
	PROPS.hop(kid.node, true)
	kid.state = "playing"
	_run_off(kid, spot)
	if RULES.handout_done(handout): _celebrate()

func _attach(toy: Node3D, kid: Node3D):
	if is_instance_valid(toy) and is_instance_valid(kid):
		toy.reparent(kid)
		toy.position = Vector3(.25, .9, -.25)

func _arc(t: float, node: Node3D, from: Vector3, to: Vector3):
	if is_instance_valid(node): node.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * .9

func _run_off(kid: Dictionary, spot: Vector2):
	var node: Node3D = kid.node
	var to := ground(spot)
	node.rotation.y = facing_yaw(Vector2(node.global_position.x, node.global_position.z), spot)
	mission.clip(node, "walk")
	var tween := node.create_tween()
	tween.tween_interval(.25)
	tween.tween_property(node, "global_position", to, maxf(.6, Vector2(node.global_position.x, node.global_position.z).distance_to(spot) / 3.2))
	tween.tween_callback(func(): mission.clip(node, "wave"))

func _celebrate():
	_celebrate_t = CELEBRATE_S
	mission.hud.show_chooser(false)
	mission.hud.popup("Opening day!")
	mission.sound("victory_chime")   # b95: one happy chime (was a fireworks bang under the Party cup sting)
	PROPS.confetti(root, ground(site + play_dir * 5.0) + Vector3.UP * 2.5, 90)
	for kid in kids:
		if is_instance_valid(kid.node): PROPS.hop(kid.node, true)
	if is_instance_valid(tina): mission.clip(tina, "wave")
	say("Look at them go. Thank you for this.", 3.5)

func _show_card():
	_card = true
	var rec: Dictionary = mission.record()
	var stars: Dictionary = rec.stars.duplicate()
	stars.opening = RULES.open_stars(handout)
	var total := RULES.overall(stars)
	var pay: int = mission.content.quest_reward(RULES.QUEST)
	var note := DIFF.text(mission.content.main, "+%d Rabbit Bucks · Tina's cargo bike is yours to keep. Your play yard stands at the Alta Vista house: come and see it any time." % pay)
	mission.hud.show_card([["Yard raising", int(stars.get("yard", 1))], ["Kit run", int(stars.get("kit_run", 1))], ["Opening day", int(stars.opening)]], total, note)
	say("The yard you built is open too. The families will love it.", 5.0)

func _continue():
	if not _card: return
	var result := {"stars": RULES.open_stars(handout), "misses": int(handout.misses), "best_combo": int(handout.best_combo),
		"kids": handout.wants.size(), "seconds": snappedf(float(handout.seconds), .1)}
	_unpark()
	mission.complete(result)

func _update_hud():
	if handout.is_empty(): return
	mission.hud.show_banner(true, "OPENING DAY", "", RULES.open_stars(handout))
	var front: String = "" if line_up.is_empty() or kids[line_up[0]].state != "asking" else RULES.KIT_NAMES[kids[line_up[0]].kind]
	var combo := "  ·  Combo ×%d" % int(handout.combo) if int(handout.combo) > 1 else ""
	mission.hud.set_line(("Child %d of %d%s" % [int(handout.served) + 1, handout.wants.size(), combo]) if front != "" else "%d of %d children playing" % [int(handout.served), handout.wants.size()])

func _unpark():
	var p := rider()
	if is_instance_valid(p):
		p.parked = false
		if is_instance_valid(cam) and cam.current and p.get("cam") is Camera3D: p.cam.current = true
	if is_instance_valid(cam): cam.queue_free()
	cam = null

# --- guidance ------------------------------------------------------------------------------------
func instruction() -> String:
	return "Bring the kits to the play space" if not started else "Opening day: give each child their kit"

func marks() -> Array:
	# Once the hand-out starts there is no marker: standing on one holds the full mission card open.
	return [mark(site, "Play space", "Opening day")] if site.is_finite() and not started else []

func progress() -> Dictionary:
	return {"visible": false}   # the banner counts the children

# The play space stays as it is, with the children in it, until she has gone.
func bow_out():
	end()
	_over = true
	_pending.clear()

func end():
	_unpark()
	if mission.hud.continued.is_connected(_continue): mission.hud.continued.disconnect(_continue)
	if mission.hud.chosen.is_connected(_chosen): mission.hud.chosen.disconnect(_chosen)
