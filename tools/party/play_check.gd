extends SceneTree
## Plays one party game from the card to the places with one wandering person and CPUs, faster than real time, without pictures.
## Started by play_check.sh: --game=ID --guests=N. Fails when somebody leaves the place, stands still, nobody ever scores,
## the game never ends, or the places are not complete.
const SPEED := 3.0
var fails := 0

func arg(n: String, or_else := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.substr(n.length() + 3)
	return or_else
func check(ok: bool, what: String):
	if not ok: fails += 1; print("PLAY %s/%s FAIL %s" % [arg("game"), arg("guests"), what])
func _initialize(): run.call_deferred()

func until(what: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		if what.call(): return true
		await process_frame
	return false

func run():
	var game := arg("game")
	var n := int(arg("guests", "8"))
	load("res://games/show.gd").auto = {"game": game, "humans": 1, "cpus": n - 1}
	change_scene_to_file("res://games/show.tscn")
	await process_frame; await process_frame
	var show := current_scene
	if not await until(func(): return show.stage != null and show.stage.playing, 60):
		check(false, "it never starts (phase %s)" % show.phase); quit(1); return
	Engine.time_scale = SPEED
	var stage: Node = show.stage
	var info: Dictionary = load("res://games/catalog.gd").of(game)
	check(stage.seats.size() == n, "%d guests, not %d" % [stage.seats.size(), n])
	var walked := {}
	var last := {}
	var at0 := {}
	var low := INF
	var far := 0.0
	var teams := [0, 0]
	for s in stage.seats:
		walked[s.id] = 0.0
		teams[s.team] += 1
	if info.teams: check(absi(teams[0] - teams[1]) <= 1, "teams of %s" % str(teams))
	var began := Time.get_ticks_msec()
	var turn := 0.0
	var limit := 150.0 if info.secs == 0 else (float(info.secs) + 60) / SPEED + 25
	while is_instance_valid(stage) and show.phase == "play" and Time.get_ticks_msec() - began < limit * 1000:
		turn += .02
		_stick(sin(turn * 1.3), -.7 + cos(turn) * .5)      # a person who tries, but is no good
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		if int(turn * 50) % 40 == 0: _button(JOY_BUTTON_A, true)
		if int(turn * 50) % 40 == 12: _button(JOY_BUTTON_A, false)
		if int(turn * 50) % 90 == 0: _button(JOY_BUTTON_X, true)
		if int(turn * 50) % 90 == 5: _button(JOY_BUTTON_X, false)
		for s in stage.seats:
			var a = stage.av.get(s.id)
			if a == null or not is_instance_valid(a): continue
			var p: Vector3 = a.global_position
			if not p.is_finite(): check(false, "%s is nowhere" % s.name); quit(1); return
			if last.has(s.id): walked[s.id] += minf(p.distance_to(last[s.id]), 3)
			else: at0[s.id] = p
			last[s.id] = p
			if a.visible and not a.out:
				low = minf(low, p.y)
				far = maxf(far, p.distance_to(at0[s.id]))
		await process_frame
	var secs := (Time.get_ticks_msec() - began) / 1000.0 * SPEED
	check(show.phase != "play", "it never ends (%.0f s)" % secs)
	if not is_instance_valid(stage): check(false, "the stage is gone"); quit(1); return
	var points: Dictionary = stage.points()
	Engine.time_scale = 1
	check(await until(func(): return show.phase == "places", 20), "no places (phase %s)" % show.phase)
	check(points.size() == n, "points of %d guests" % points.size())
	check(points.values().any(func(v): return v != 0), "nobody ever scored")
	for s in stage.seats: check(walked[s.id] > 6, "%s only moved %.1f m" % [s.name, walked[s.id]])
	check(low > -25, "somebody fell to %.0f m" % low)
	print("PLAY %s/%d %s · %.0f s · points %s · walked %.0f–%.0f m · lowest %.1f · %d nodes" % [game, n, "ok" if fails == 0 else "%d FAILED" % fails, secs, str(points.values()),
		walked.values().min(), walked.values().max(), low, get_node_count()])
	quit(1 if fails else 0)

func _button(b: int, on: bool):
	var e := InputEventJoypadButton.new()
	e.device = 0; e.button_index = b; e.pressed = on
	Input.parse_input_event(e)
func _axis(a: int, v: float):
	var e := InputEventJoypadMotion.new()
	e.device = 0; e.axis = a; e.axis_value = v
	Input.parse_input_event(e)
func _stick(x: float, y: float): _axis(0, x); _axis(1, y)
