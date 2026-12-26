extends SceneTree
## XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 30 --path game -s res://games/tests/check_options.gd -- --fakepads
## Exercises the lobby, ready cards, rematches and Cup with an isolated party profile.
var show: Node
var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("PARTY OPTIONS FAIL ", what)

func until(condition: Callable, what: String) -> bool:
	for frame in 600:
		if condition.call(): return true
		await process_frame
	check(false, what)
	quit(1)
	return false

func move_cursor(lobby, stick: Vector2):
	var s = show.leader()
	s.put(stick)
	lobby._what_input(.3)
	s.put(Vector2.ZERO)

func toggle(lobby, key: String):
	for i in lobby._lines().size() + 1:
		if lobby._line > 0 and lobby._lines()[lobby._line - 1] == key:
			move_cursor(lobby, Vector2.RIGHT)
			return
		move_cursor(lobby, Vector2.DOWN)
	check(false, key + " unreachable")

func check_teams():
	var seat = load("res://games/seat.gd")
	var a = show.add_seat(seat.HUMAN)
	var b = show.add_seat(seat.HUMAN)
	show._make_teams(true)
	check(a.team != b.team and show.seats.size() == 2, "default opponents")
	show.plan = {"together": true, "level": 2}
	b.kind = seat.FAR
	show._make_teams(true)
	check(a.team != b.team, "online guest stays an opponent")
	b.kind = seat.HUMAN
	show.link = load("res://games/link.gd").new()
	show._make_teams(true)
	check(a.team != b.team, "room host ignores couch preference")
	show.link.free()
	show.link = null
	for n in range(2, 13):
		show.fill(n, 2)
		for rematch in 2:
			show._make_teams(true)
			var gold: Array = show.seats.filter(func(s): return s.team == 1)
			check(a.team == 0 and b.team == 0, "people stay on Blue")
			check(gold.size() * 2 == show.seats.size() and gold.size() >= 2, "balanced field of %d" % n)
			check(gold.all(func(s): return not s.human() and s.level == 2), "computer opponents")
	show.seats.clear()

func run():
	var crew = load("res://games/crew.gd")
	if FileAccess.file_exists(crew.PATH):
		print("Use an empty XDG_DATA_HOME for this check.")
		quit(1)
		return
	change_scene_to_file("res://games/show.tscn")
	if not await until(func(): return current_scene and current_scene.place and not current_scene.curtain.closed, "lobby opens"): return
	show = current_scene
	check_teams()
	var lobby = show.place
	lobby._join(0)
	lobby._join(1)
	lobby._go_what()
	check("together" in lobby._lines() and not lobby._together(), "Party Night opt-in")
	lobby._opt.total = 2
	toggle(lobby, "together")
	toggle(lobby, "keep_hints")
	check(lobby._total() == 4, "lobby includes computer opponents")
	lobby._mode = 2
	lobby._opt.game = lobby._one_games().find("lily")
	lobby._draw_what()
	check("together" not in lobby._lines() and lobby._total() == 2, "solo game ignores preference")
	# Run each team game and replay Big Ball from the places board.
	show.auto = {"secs": 60}
	var games := ["soccer", "soccer", "fort", "market"]
	for i in games.size():
		var game: String = games[i]
		if show.phase == "lobby":
			lobby = show.place
			lobby._opt.game = lobby._one_games().find(game)
			lobby._draw_what()
			lobby._start()
		if not await until(func(): return show.phase == "card" and show.stage != null, game + " card"): return
		check(show.game == game and show.seats.size() == 4, game + " lineup")
		check(show.curtain._ready_marks.size() == 2, game + " ready buttons")
		if not await until(func(): return show.phase == "play", game + " starts"): return
		check(show.humans().all(func(s): return s.team == 0 and show.stage.av[s.id].tag.text.contains("Blue")), game + " tags")
		check(show.hud._members(0).contains(show.leader().name) and show.hud._members(1) == "2 CPUs", game + " roster")
		show.hud._process(12.0)
		check(show.hud.hints.visible, game + " persistent hints")
		if i == 0:
			show.hud.set_up(show.stage, load("res://games/catalog.gd").of(game))
			show.hud._process(12.0)
			check(not show.hud.hints.visible, "default hints time out")
		show.stage.team_score = [2, 1]
		check(show.reward()[show.leader().id] == 4, game + " scoring")
		show.stage.finish()
		if not await until(func(): return show.phase == "places", game + " places"): return
		var board = show.get_children().filter(func(c): return c.has_method("_count_up"))[0]
		board.done.emit("again" if i == 0 else "")
		if i > 0 and not await until(func(): return show.phase == "lobby" and show.place and not show.curtain.closed, "lobby returns"): return
	lobby = show.place
	lobby._mode = 1
	lobby._opt.total = 4
	lobby._draw_what()
	check("together" not in lobby._lines() and not lobby._opt.auto_gas and not lobby._opt.strong_steering, "Cup defaults")
	toggle(lobby, "auto_gas")
	toggle(lobby, "strong_steering")
	lobby._start()
	if not await until(func(): return show.phase == "play", "Cup starts"): return
	var saved: Dictionary = crew.read().options
	for key in ["together", "keep_hints", "auto_gas", "strong_steering"]: check(saved[key] == 1, "saved " + key)
	var race = show.stage
	var driver = show.leader()
	var kart = race.karts[driver.id]
	check(race.eyes.size() == 2 and show.hud.hints.visible, "split-screen Cup hints")
	check(kart.help > .34 and race.karts[2].help == 0, "steering help only for humans")
	driver.put(Vector2.ZERO)
	kart.v = 0
	race.steer(driver, null, 1.0 / 60)
	check(kart.v > 0, "auto gas")
	driver.put(Vector2.ZERO, [], 0, 1)
	kart.v = 5
	race.steer(driver, null, 1.0 / 60)
	check(kart.v < 5, "brake overrides auto gas")
	kart.v = 0
	race.steer(driver, null, 1.0 / 60)
	check(kart.v < 0, "reverse overrides auto gas")
	race.auto_gas = false
	kart.v = 0
	driver.put(Vector2.ZERO)
	race.steer(driver, null, 1.0 / 60)
	check(kart.v == 0, "manual throttle stays idle")
	print("PARTY OPTIONS ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
