extends SceneTree
## env -u TMUX -u TMUX_PANE XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://games/tests/check_gameplay.gd
## Deterministic close calls that a wandering controller in play_check may never encounter.

const CATALOG := preload("res://games/catalog.gd")
const DT := 1.0 / 60.0

class QuietHost extends Node:
	func cue(_event): pass

var host := QuietHost.new()
var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("PARTY GAMEPLAY FAIL ", what)

func stage(id: String, players := 2):
	var info := CATALOG.of(id)
	var seat_script = load("res://games/seat.gd")
	var g = load(info.script).new()
	host.add_child(g)
	g.host = host
	g.teams = info.teams
	g.clock = info.secs
	g.set_meta("info", info)
	g.rng.seed = 42
	for i in players:
		var seat = seat_script.new()
		seat.id = i
		seat.team = i % 2
		if i > 0: seat.kind = seat_script.CPU
		g.seats.append(seat)
	g.build()
	return g

func goal(g, team: int):
	var b = g.balls[0]
	b.pos = Vector3(13.75 if team == 0 else -13.75, g.R, 0)
	b.vel = Vector3.ZERO
	g.tick(DT)

func soccer():
	var g = stage("soccer")
	var s = g.seats[0]
	var a = g.av[0]
	s.put(Vector2.RIGHT, ["a"])
	g.steer(s, a, DT)
	var state: Dictionary = bytes_to_var(var_to_bytes(g.save_state()))
	g._charge[0] = 0.0
	g.load_state(state)
	g.frame(DT)
	check(a.ring.scale.x > 1.0, "kick power is visible online")
	s.put(Vector2.RIGHT)
	g.steer(s, a, DT)
	s.put(Vector2.LEFT)
	g.steer(s, a, DT)
	g.balls[0].pos = a.position + Vector3(1.5, g.R, 0)
	g.tick(DT)
	check(g.balls[0].vel.x > 0, "a buffered kick keeps its aim on release")
	goal(g, 0)
	var before: float = g.clock
	for i in 80:
		g.clock -= DT
		g.tick(DT)
	check(g.team_score == [1, 0], "one score per goal")
	check(is_equal_approx(g.clock, before - 80 * DT), "clock runs during goal breaks")
	check(g._pause <= 0 and g.balls[0].pos.x > 0, "quick restart on the conceding side")
	var receiver = g.seats[1]
	receiver.put(Vector2.ZERO, ["a"])
	g.steer(receiver, g.av[1], DT)
	receiver.put(Vector2.ZERO)
	g.steer(receiver, g.av[1], DT)
	g.tick(DT)
	check(g.balls[0].last == 1 and g.balls[0].vel.x < 0, "conceding side can tap a kickoff without moving")
	g.clock = .1
	goal(g, 0)
	g.clock = 0
	g.tick(DT)
	check(g.clock == 0 and not g._golden and g.balls[0].pos.x > g.HALF.x, "no kickoff after a last-second winner")
	g._again()
	g.clock = 60
	g.team_score = [4, 0]
	goal(g, 0)
	check(g.ended and g.team_score == [5, 0], "five-goal lead ends the game")
	g.free()

	g = stage("soccer")
	g.clock = 29.0
	g.tick(DT)
	check(g.balls.size() == 2, "two balls in the final stretch")
	g.team_score = [4, 3]
	g.clock = .1
	goal(g, 1)
	g.clock = 0.0
	g.tick(DT)
	check(g._golden and g.clock == 30 and not g.ended, "equalizer during the last second gets overtime")
	check(g.balls[0].pos.z < 0 and g.balls[1].pos.z > 0, "split restart")
	for b in g.balls: check(b.node.position == b.pos and b.pos.x < 0, "visible restart agrees with physics")
	goal(g, 1)
	check(g.ended and g.team_score == [4, 5], "next goal wins")
	g.free()

func market():
	var g = stage("market")
	for s in g.seats:
		var st = g._stalls[s.team]
		st.order = ["melon", "tomato"]
		var a = g.av[s.id]
		a.position = Vector3(st.sx * 3.0, 0, g.STALL_Z)
		var item = g._create_item("melon", a.position, Vector3.ZERO, g.CARRIED)
		item.holder = s.id
		g._carrying[s.id] = item
		g._throw_item(s, a, item, Vector3.RIGHT * st.sx)
		for i in 60: g._tick_items(DT)
		check(g.team_score[s.team] == 2 and item not in g._items, "slow counter throw scores once on team %d" % s.team)
	g.free()

func fort():
	var g = stage("fort")
	var b = g.balls[0]
	b.pos = g.av[1].position + Vector3(-.5, 1, 0)
	b.hot = 1.0
	b.vel = Vector3.RIGHT * 10
	g._tick_balls(DT)
	check(g.av[1].floored > 0 and b.hot == 0 and b.vel.x < 0, "foam ball rebounds on impact")
	g.free()

func lily():
	var g = stage("lily", 3)
	g.av[0].position = Vector3.ZERO
	g.av[1].position = Vector3.RIGHT
	g.av[2].position = Vector3.BACK
	for id in [0, 1]:
		g._bump[id].dir = Vector3.RIGHT if id == 0 else Vector3.LEFT
		g._bump[id].dur = .2
	g._tick_bumps()
	check(g._bump[0].dur == 0 and g.av[2].floored == 0, "clash ends a bump before a bystander is hit")
	g.free()

func dark():
	var g = stage("dark")
	g._ff.clear()
	g.av[0].position = Vector3.LEFT * .95
	g.av[1].position = Vector3.RIGHT * .1
	g._spawn_firefly(Vector3.ZERO)
	g._tick_fireflies(DT)
	var f = g._ff[0]
	check(f.owner == 1, "nearer guest gets the firefly regardless of seat order")
	g.score[1] = 4
	g._bank[1].streak = 4
	f.owner = -2
	f.stream_seat = 1
	f.jar = 1
	g._spawn_firefly(Vector3.ZERO)
	g._ff[1].owner = 1
	g.clock = 0.0
	g._tick_banking(DT)
	check(g.score[1] == 7 and g._carried_count(1) == 1, "final deposit and bonus count, carried fireflies do not")
	g.free()

func cup():
	var g = stage("cup_trail")
	var a = g.karts[0]
	var b = g.karts[1]
	g.time = 100.0
	a.v = 15.0
	a.give_boost(1.0)
	a.drive(0, 0, 1, false, false, DT)
	check(a.v < 15.0, "brake overrides a boost")
	# Both finish this tick. The second seat crosses earlier despite moving less far past the line.
	for k in [a, b]:
		k.lap = 2
		k.s = g.track.main.length - (.25 if k == a else .05)
		k.put(0, .15 if k == a else .1, 0.0)
		k._lap(DT)
	g._rules(DT)
	check(b.done_at < a.done_at and b.place == 1 and a.place == 2, "photo finish follows crossing times")
	a.way_s += 50.0
	g._rules(DT)
	check(g.points()[1] > g.points()[0], "coasting cannot change finishing order")
	g.free()

func run():
	root.add_child(host)
	for test in [soccer, market, fort, lily, dark, cup]:
		test.call()
		check(host.get_child_count() == 0, "%s did not finish" % test.get_method())
	host.free()
	print("PARTY GAMEPLAY ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
