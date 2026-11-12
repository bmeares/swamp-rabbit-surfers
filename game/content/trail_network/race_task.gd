extends "res://content/trail_network/task.gd"
# GOLD LINE · Beat the traffic. From the Hudson Street trailhead, Calin drives
# the streets around the river while you ride the trail's direct line back to
# the board, through four gold hoops. His drive is scripted (rules.gd: pace,
# three red lights, a catch-up brake), so a decent ride wins and a slow one
# loses narrowly. Losing offers an instant retry or riding on: never a block.
const CAR := "res://assets/v2/vehicles/sedan.glb"
const START_REACH_M := 16.0
const READY_DELAY := 2.5
var length := 0.0
var calin_length := 0.0
var checkpoints: Array = []
var phase := "ready"         # ready, count, run, lost
var race: Dictionary = {}
var next_cp := 0
var _s := 0.0
var _count_t := 0.0
var _ready_t := 0.0
var _car: Node3D
var _hoops: Array = []
var _flying_said := false
var _last_stop := -1

func begin():
	length = ROUTES.length(ROUTES.GOLD)
	calin_length = ROUTES.length(ROUTES.CALIN)
	checkpoints = ROUTES.GOLD_CHECKPOINTS.map(func(f): return float(f) * length)
	if not saved.has("attempts"): saved.attempts = 0
	root.add_child(PROPS.dashed_line(ROUTES.GOLD, PROPS.COLORS.gold, ground, 10.0, length - 4.0))
	var first: Vector2 = ROUTES.tangent(ROUTES.GOLD, 2.0)
	add(PROPS.arch("gold", "RACE START", 4.4), ROUTES.at(ROUTES.GOLD, 1.0), atan2(first.x, first.y))
	for i in checkpoints.size() - 1:
		var along: Vector2 = ROUTES.tangent(ROUTES.GOLD, checkpoints[i])
		_hoops.append(add(PROPS.hoop("gold"), ROUTES.at(ROUTES.GOLD, checkpoints[i]), atan2(along.x, along.y)))
	var last: Vector2 = ROUTES.tangent(ROUTES.GOLD, length)
	add(PROPS.arch("gold", "FINISH · NETWORK BOARD", 4.4), ROUTES.at(ROUTES.GOLD, length - 1.5), atan2(last.x, last.y))
	if ResourceLoader.exists(CAR):
		_car = load(CAR).instantiate(); root.add_child(_car)
		var tag := Label3D.new(); tag.text = "Calin"; tag.position = Vector3.UP * 2.4
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.visibility_range_end = 400.0
		mission.content.style_tag(tag); _car.add_child(tag)
	_reset()

func _reset():
	phase = "ready"; next_cp = 0; _s = 0.0; _ready_t = 0.0; _flying_said = false; _last_stop = -1
	race = RULES.new_race(length)
	_place_car(0.0)
	for hoop in _hoops: hoop.visible = true
	_set_calin_home(true)
	mission.hud.show_race(false)

func _place_car(f: float):
	if not is_instance_valid(_car): return
	var s := clampf(f, 0.0, 1.0) * calin_length
	var at: Vector2 = ROUTES.at(ROUTES.CALIN, s); var dir: Vector2 = ROUTES.tangent(ROUTES.CALIN, s)
	_car.global_position = ground(at); _car.rotation.y = atan2(-dir.x, -dir.y)
	# Off the drawn streets (outside the city's built corridor) Calin only shows on the race strip.
	var world: Node = mission.content.main.get_node_or_null("World")
	_car.visible = world == null or not world.has_method("in_carriageway") or world.in_carriageway(at, 2.0)

# While Calin drives, he is not also standing at the board.
func _set_calin_home(home: bool):
	var calin: Node3D = mission.npc("calin_owens")
	if calin: calin.visible = home

func tick(dt: float):
	var p := rider()
	match phase:
		"ready":
			_ready_t += dt
			if _ready_t > READY_DELAY and rider_xz().distance_to(ROUTES.GOLD[0]) < START_REACH_M and not flying(): _countdown(p)
		"count":
			_count_t -= dt
			p.velocity = Vector3.ZERO
			var shown := str(ceili(_count_t)) if _count_t > 0.0 else "GO!"
			if mission.hud.countdown.text != shown:
				mission.hud.count(shown)
				mission.sound("party_go" if shown == "GO!" else "party_countdown")
			if _count_t <= 0.0:
				phase = "run"; p.parked = false
				_set_calin_home(false)
				saved.attempts = int(saved.attempts) + 1
				saved.attempt_start = float(saved.seconds)
		"run", "lost":
			clock(dt)
			_advance_rider()
			if phase == "run":
				RULES.rival_step(race, dt, _s / length)
				if int(race.stop) != _last_stop:
					_last_stop = int(race.stop)
					mission.say("Calin", "Red light on %s!" % ROUTES.RIVAL_STOP_NAMES[_last_stop], 2.5)
				if float(race.rival) >= 1.0: _lost(p)
			_place_car(float(race.rival))
			mission.hud.show_race(true, _s / length, float(race.rival), "Calin is stopped at a red light" if float(race.stop_left) > 0.0 else ("Calin is there!" if phase == "lost" else ""))
			if next_cp >= checkpoints.size(): _finish(phase == "run")

func _countdown(p: Node3D):
	phase = "count"; _count_t = RULES.COUNTDOWN_SECONDS + .01
	p.parked = true; p.velocity = Vector3.ZERO; p.speed = 0.0
	var along: Vector2 = ROUTES.tangent(ROUTES.GOLD, 2.0)
	p.rotation.y = atan2(-along.x, -along.y)
	mission.hud.show_race(true, 0.0, 0.0, "Get ready")

# Progress counts only up to the next hoop: a shortcut cannot skip one.
func _advance_rider():
	if flying():
		if not _flying_said:
			_flying_said = true
			mission.say("Calin", "No flying! The trail is the point.", 3.0)
		return
	var here := rider_xz()
	var limit: float = checkpoints[mini(next_cp, checkpoints.size() - 1)]
	var hit: Dictionary = ROUTES.project(ROUTES.GOLD, here, maxf(0.0, _s - 30.0), limit)
	if float(hit.off) < 18.0: _s = maxf(_s, float(hit.s))
	if next_cp < checkpoints.size() and here.distance_to(ROUTES.at(ROUTES.GOLD, checkpoints[next_cp])) < RULES.CHECKPOINT_RADIUS:
		_s = maxf(_s, checkpoints[next_cp])
		if next_cp < _hoops.size(): _hoops[next_cp].visible = false
		next_cp += 1
		mission.sound("party_ring")
		if next_cp < checkpoints.size(): PROPS.pop_text(root, rider().global_position + Vector3.UP * 2.6, "Hoop %d/%d" % [next_cp, checkpoints.size() - 1], PROPS.COLORS.gold, 60)

func _lost(p: Node3D):
	phase = "lost"
	race.lost_at = float(race.elapsed)
	mission.sound("party_finish")
	p.parked = true; p.velocity = Vector3.ZERO; p.speed = 0.0
	mission.say("Calin", "Made it! Just barely. Again, or ride on in?", 4.0)
	mission.hud.choose("Calin got there first", [
		{"id": "retry", "key": "left", "glyph": "↺", "label": "Retry"},
		{"id": "ride", "key": "right", "glyph": "▶", "label": "Ride on"}])

func on_choice(id: String):
	if phase != "lost": return
	mission.hud.close_choice()
	var p := rider()
	p.parked = false
	if id == "retry": _retry(p)

func _retry(p: Node3D):
	_reset()
	var start: Vector2 = ROUTES.at(ROUTES.GOLD, 0.0)
	var main: Node = mission.content.main
	if main.has_method("teleport"): main.teleport(ground(start) + Vector3.UP * .2, true)
	else: p.global_position = ground(start)
	_ready_t = READY_DELAY

func on_blocked(blocked: bool):
	if blocked and phase == "lost": mission.hud.close_choice()
	elif not blocked and phase == "lost" and rider().parked: _lost(rider())

func _finish(won: bool):
	var ride_time := float(saved.seconds) - float(saved.get("attempt_start", 0.0))
	var calin_time := float(race.get("lost_at", 0.0)) if not won else RULES.rival_seconds(length)
	var result := {"won": won, "seconds": float(saved.seconds), "last_attempt": snappedf(ride_time, .1), "attempts": int(saved.attempts), "calin_seconds": snappedf(calin_time, .1), "margin": snappedf(calin_time - ride_time, .1)}
	_set_calin_home(true)
	mission.complete(result)
	mission.sound("party_cup" if won else "party_finish")
	if won: mission.say("Calin", "You beat me! The trail really is the quick way across town.", 5.0)
	else: mission.say("Calin", "Close enough! I had to drive all the way around the river.", 5.0)
	mission.say("Ty", "Come on over: all four lines are ready to light.", 4.5)

func instruction() -> String:
	match phase:
		"ready": return "Ride to the gold race start"
		"count": return "Get ready…"
		"lost": return "Retry, or ride on to the board"
	return "Beat Calin to the board"

func marks() -> Array:
	if phase in ["ready", "count"]: return [mark(ROUTES.GOLD[0], "Race start", "Wait for the countdown")]
	var i := mini(next_cp, checkpoints.size() - 1)
	return [mark(ROUTES.at(ROUTES.GOLD, checkpoints[i]), "Finish at the board" if i == checkpoints.size() - 1 else "Gold hoop %d" % (i + 1), "Ride through")]

func progress() -> Dictionary:
	if phase not in ["run", "lost"]: return {"visible": false}
	return {"visible": true, "value": _s, "max": length, "label": "You %d%% · Calin %d%%" % [roundi(100 * _s / length), roundi(100 * float(race.rival))]}

func end():
	_set_calin_home(true)
	var p := rider()
	if is_instance_valid(p) and phase in ["count", "lost"]: p.parked = false
	mission.hud.show_race(false)
	mission.hud.count("")
