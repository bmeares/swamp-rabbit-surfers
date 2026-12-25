extends "res://content/room_to_grow/beat.gd"
# BEAT 3 · OPENING DAY. The children wait in line at the new play space. Whoever is first shows the toy they wish for in a
# bubble over their head; one press hands it over, and off they go to play with it. A mix-up only earns a shake of the head.
# The lens sees rider, child and wish from the side, the play area behind them. Then a short celebration with Tina and the
# chapter's stars; Continue completes the quest (reward through content). Where everything stands: play_space.gd.
const SPACE = preload("res://content/room_to_grow/play_space.gd")
const CANOPY = preload("res://camera/canopy.gd")
const START_M := 14.0          # the hand-out begins when the rider is this close
const BUILD_M := 150.0
const CELEBRATE_S := 2.6
const LISTEN_S := 3.4          # Tina's words first, then the first wish
const RUN := 2.7               # m/s to the play area
const TOY_HELD := Vector3(0, .60, -.30)
var built := false
var started := false
var handout: Dictionary = {}
var kids: Array = []           # [{node, state, kind, index, ask_t, way, toy}]: state building, waiting, walking, asking, playing, there
var line_up: Array = []        # indices into kids, front first
var tina: Node3D
var site := Vector2.INF
var space: RefCounted
var stands: Node3D             # the play space itself
var cam: Camera3D
var _bike: Node3D
var _mode := ""                # how she came
var _starting := false
var _t := 0.0
var _celebrate_t := -1.0
var _card := false
var _leaving := 0.0
var _played := {}              # kind -> how many children play with it

func begin():
	var at = mission.content.place(str(step.get("place", "story:daycare_main")))
	if at is Vector3: site = Vector2(at.x, at.z)
	mission.hud.continued.connect(_continue)
	mission.hud.chosen.connect(_chosen)

func _build():
	built = true
	var life: Node = mission.content.main.lifestyle
	var old = life.civic_scenery.get("rtg_play_space")
	if is_instance_valid(old): old.queue_free()
	life.civic_scenery.erase("rtg_play_space")
	stands = space.stand(life)
	handout = RULES.new_handout(RULES.kids(mission.level()), int(Time.get_ticks_usec() % 100000), mission.level())
	person(mission.tina_row(), space.ground(SPACE.TINA), space.yaw_to(SPACE.TINA, SPACE.LINE), _got_tina, "wave")
	for i in handout.wants.size():
		var kid := {"node": null, "state": "building", "kind": str(handout.wants[i]), "index": i, "ask_t": 0.0, "way": []}
		kids.append(kid); line_up.append(i)
		var row: Dictionary = PROPS.KID_ROWS[i % PROPS.KID_ROWS.size()].duplicate(); row.id = "rtg_open_kid_%d" % i
		var spot: Vector2 = space.in_line(i + 1)      # one step back: the first walks up when it begins
		person(row, space.ground(spot), space.yaw_to(spot, Vector2.ZERO), _kid_built.bind(kid), "wave" if i % 3 == 1 else "idle")

func _got_tina(n: Node3D):
	tina = n
	mission.tina = n

func _kid_built(node: Node3D, kid: Dictionary):
	kid.node = node; kid.state = "waiting"

# --- per frame ---------------------------------------------------------------------------------
func tick(dt: float):
	if not site.is_finite(): return
	var d := rider_xz().distance_to(site)
	if not built:
		if d > BUILD_M: return
		if space == null: space = SPACE.new(mission, site)
		if space.think(): _build()
		return
	if started and d > START_M * 2.0:     # the map has carried her off: the children wait for her
		mission.hud.hide_all()
		_unpark()
		started = false; _starting = false; _t = 0.0
		if not line_up.is_empty() and kids[line_up[0]].state == "asking": kids[line_up[0]].state = "waiting"
	if not started:
		if d < START_M and not _starting and kids.all(func(k): return k.state != "building"):
			_starting = true
			rider().parked = true; rider().velocity = Vector3.ZERO
			mission.hud.blink(_start)
		return
	var p := rider()
	p.parked = true; p.velocity = Vector3.ZERO
	if d > .5: _place(p)
	p.rotation.y = space.yaw_to(Vector2.ZERO, SPACE.LINE)      # a journey that ends just now turns her as well
	if not cam.current: cam.current = true
	_t += dt
	saved.seconds = float(saved.seconds) + dt
	handout.seconds = float(handout.seconds) + dt
	_walk_line(dt)
	for kid in kids: if kid.state == "playing": _run(kid, dt)
	romp(dt)
	if _celebrate_t >= 0.0:
		_celebrate_t -= dt
		if _celebrate_t < 0.0 and not _card: _show_card()

func _start():
	if _over or started or not is_instance_valid(root): return
	var p := rider()
	if not is_instance_valid(p) or mission.blocked() or rider_xz().distance_to(site) > START_M * 2.0:
		_unpark(); _starting = false
		return
	started = true
	_mode = str(p.mode)
	p.mode = "walk"
	_place(p)
	p.parked = true; p.hold_clip = "idle"      # held still a hand above the lawn she would fall, knees bent, all day
	_bike = PROPS.cargo_bike(); add(_bike, space.spot(SPACE.BIKE), space.yaw_to(SPACE.BIKE, SPACE.BIKE + Vector2(1, .35)))
	space.look_again()
	cam = Camera3D.new(); cam.name = "OpeningDayCam"; cam.fov = SPACE.FOV; root.add_child(cam)
	cam.global_position = space.best_lens([p.get_rid()] as Array[RID])
	cam.look_at(space.aim(), Vector3.UP)
	cam.current = true
	cam.reset_physics_interpolation()
	CANOPY.stage = Vector2(cam.global_position.distance_to(space.aim()), 5.0)
	mission.hud.show_chooser(true, not space.runs_right())
	keep_clear(true, space.spot(Vector2(1.8, 1.0)))
	if is_instance_valid(tina): mission.clip(tina, "talk")
	say("Give each child the kit they ask for.", LISTEN_S - .4)
	var audio := mission.get_node_or_null("/root/Audio")
	if audio and audio.has_method("sfx_loop"):
		# The bed sits under the effects: its mean level is -23 dB (ffmpeg volumedetect), so -2 dB puts it near the
		# -25 dB the district's bulldozer bed plays at (-17 dB sample, -8 dB gain); +8 dB was a sign slip.
		var loop = audio.sfx_loop("playground_kids_distant", root, -2.0)
		if loop and "bus" in loop: loop.bus = "Ambience"

func _place(p: Node3D):
	p.velocity = Vector3.ZERO; p.speed = 0.0
	p.rotation.y = space.yaw_to(Vector2.ZERO, SPACE.LINE)
	p.global_position = ground(site) + Vector3.UP * .02
	p.reset_physics_interpolation()

func keeps_quiet() -> bool:
	return started and not _over

# --- the line ------------------------------------------------------------------------------------
# Step toward `to`; true when there.
func _step(node: Node3D, to: Vector2, speed: float, dt: float) -> bool:
	var at := Vector2(node.global_position.x, node.global_position.z)
	if at.distance_to(to) < .06: return true
	node.global_position = ground(at.move_toward(to, speed * dt))
	node.rotation.y = lerp_angle(node.rotation.y, facing_yaw(at, to), 1.0 - exp(-12.0 * dt))
	return false

func _walk_line(dt: float):
	_leaving -= dt
	if _leaving > 0.0: return     # whoever has a toy goes first
	for i in line_up.size():
		var kid: Dictionary = kids[line_up[i]]
		var node: Node3D = kid.node
		if not is_instance_valid(node): continue
		if not _step(node, space.spot(space.in_line(i)), RULES.walk_speed(int(handout.served)), dt):
			if kid.state != "walking":
				kid.state = "walking"
				mission.clip(node, "walk")
			continue
		if kid.state == "walking" or kid.state == "waiting":
			node.rotation.y = lerp_angle(node.rotation.y, facing_yaw(space.spot(space.in_line(i)), rider_xz()), 1.0 - exp(-14.0 * dt))
		if kid.state == "walking":
			kid.state = "waiting"
			mission.clip(node, "idle")
		if i > 0: continue
		if kid.state == "waiting":
			if _t < LISTEN_S: continue     # Tina first
			mission.voices.hush()
			kid.state = "asking"; kid.ask_t = 0.0
			mission.clip(node, "wave")
			mission.hud.show_wish(node, kid.kind)
			mission.sound("party_pop", null, -10.0, 1.2)
		elif kid.state == "asking":
			kid.ask_t = float(kid.ask_t) + dt
			if float(kid.ask_t) < RULES.MIND_AFTER_S: continue
			var changed := RULES.change_mind(handout, int(kid.index))
			if changed == "": continue
			kid.kind = changed      # oh, that one: the bubble pops up anew
			PROPS.hop(node, true)
			mission.sound("party_pop", null, -4.0, 1.3)
			mission.hud.show_wish(node, changed)

# --- a hand-out --------------------------------------------------------------------------------
func _chosen(kind: String):
	if not started or line_up.is_empty() or _celebrate_t >= 0.0: return
	var kid: Dictionary = kids[line_up[0]]
	if kid.state != "asking": return
	if RULES.hand(handout, kind):
		line_up.pop_front()
		_served(kid, kind)
		return
	mission.hud.flash(kind, false)
	mission.hud.shake_wish()
	mission.sound("party_bump", null, -6.0)
	PROPS.hop(kid.node, false)

func _served(kid: Dictionary, kind: String):
	mission.hud.flash(kind, true)
	mission.hud.hide_wish()
	mission.sound("coin_pickup", null, -3.0, 1.0 + .07 * mini(int(handout.combo), 8))
	var node: Node3D = kid.node
	var toy: Node3D = PROPS.toy(kind); root.add_child(toy); kid.toy = toy
	var supply: Node3D = stands.get_node_or_null("table/" + kind)
	var from: Vector3 = supply.global_position if supply else rider().global_position + Vector3.UP
	toy.global_position = from
	var tween := toy.create_tween()
	tween.tween_method(_arc.bind(toy, from, node.global_transform * TOY_HELD), 0.0, 1.0, .32)
	tween.tween_callback(_hand_over.bind(toy, node))
	kid.state = "playing"
	var n := int(_played.get(kind, 0)); _played[kind] = n + 1
	var places: Array = SPACE.PLAY[kind]
	kid.way = [space.spot(SPACE.AWAY), space.spot(places[n % places.size()])]
	if kind == "blocks": kid.way.insert(1, space.spot(SPACE.ROUND_TINA))
	kid.wait = .5
	_leaving = .8
	if RULES.handout_done(handout): _celebrate()

func _arc(t: float, node: Node3D, from: Vector3, to: Vector3):
	if is_instance_valid(node): node.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * .5

func _hand_over(toy: Node3D, node: Node3D):
	if not is_instance_valid(toy) or not is_instance_valid(node): return
	toy.reparent(node, false)
	toy.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .85), TOY_HELD)
	PROPS.hop(node, true)

# With the toy in their arms to the play area, and there it is set down.
func _run(kid: Dictionary, dt: float):
	var node: Node3D = kid.node
	if kid.wait > 0.0:
		kid.wait -= dt
		if kid.wait <= 0.0: mission.clip(node, "walk")
		return
	if not _step(node, kid.way[0], RUN, dt): return
	kid.way.pop_front()
	if not kid.way.is_empty(): return
	kid.state = "there"
	node.rotation.y = space.front() + (.5 if int(kid.index) % 2 == 0 else -.6)
	mission.clip(node, "idle")
	playful.append(node)
	var toy: Node3D = kid.toy
	if is_instance_valid(toy):
		toy.reparent(root)
		var ahead := -node.global_basis.z * .6
		toy.global_transform = Transform3D(Basis(Vector3.UP, node.rotation.y), ground(Vector2(node.global_position.x + ahead.x, node.global_position.z + ahead.z)))

func _celebrate():
	_celebrate_t = CELEBRATE_S
	mission.hud.show_chooser(false)
	mission.sound("victory_chime")   # b95: one happy chime (was a fireworks bang under the Party cup sting)
	PROPS.confetti(root, space.ground(Vector2(2.2, 3.0)) + Vector3.UP * 2.2, 90)
	if is_instance_valid(tina): mission.clip(tina, "wave")
	say("Look at them go. Thank you for this.", CELEBRATE_S - .2)

func _show_card():
	_card = true
	mission.voices.hush()
	var stars: Dictionary = mission.record().stars.duplicate()
	stars.opening = RULES.open_stars(handout)
	mission.hud.show_card("Opening day", RULES.overall(stars))

func _continue():
	if not _card or not started: return
	var result := {"stars": RULES.open_stars(handout), "misses": int(handout.misses), "best_combo": int(handout.best_combo),
		"kids": handout.wants.size(), "seconds": snappedf(float(handout.seconds), .1)}
	_unpark()
	mission.complete(result)

func _unpark():
	var p := rider()
	if is_instance_valid(p):
		if started or _starting: p.parked = false
		if started and p.hold_clip == "idle": p.hold_clip = ""
		if started and _mode in p.allowed: p.mode = _mode
		if is_instance_valid(cam) and cam.current and p.get("cam") is Camera3D: p.cam.current = true
	if is_instance_valid(_bike): _bike.queue_free()
	if is_instance_valid(cam):
		cam.queue_free()
		CANOPY.stage = Vector2.ZERO
	if started: keep_clear(false)
	cam = null; _mode = ""

# --- guidance ------------------------------------------------------------------------------------
func instruction() -> String:
	return "Bring the kits to the play space" if not started else "Give each child the kit they ask for"

func marks() -> Array:
	return [mark(site, "Play space", "Opening day")] if site.is_finite() and not started else []

# The play space stays for good, and the children in it until she has gone.
func bow_out():
	end()
	_over = true
	_pending.clear()
	if is_instance_valid(stands): mission.content.main.lifestyle.civic_scenery["rtg_play_space"] = stands
	stands = null

func teardown():
	super()
	if is_instance_valid(stands): stands.queue_free()
	stands = null

func end():
	_unpark()
	mission.hud.hide_wish()
	if mission.hud.continued.is_connected(_continue): mission.hud.continued.disconnect(_continue)
	if mission.hud.chosen.is_connected(_chosen): mission.hud.chosen.disconnect(_chosen)
