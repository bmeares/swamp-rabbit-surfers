extends SceneTree
# Bike Valet rework (rules + panel), headless:
#   tools/run_check.sh check_valet_fun
# 1. Rules: tempo, colour bonus, mix-ups, walkouts, Mary covering, full racks,
#    hint delay, streak multiplier, challenges, seeded variety.
# 2. Full shifts through the real panel input path at every tier and two seeds:
#    a strong player (D-pad + A, reads tickets, colour-matches) and a weak player
#    (held keyboard moves + Space, slow reactions, ignores colours, grabs wrong
#    bikes, serves the drop line first). Both must finish; both must pass.
# 3. An idle shift ends by itself and fails without deadlock; Y and tap routing.
const Rules := preload("res://ui/bike_valet_rules.gd")
const DT := 1.0 / 30.0
var failures := 0
var weak_mixups := 0

class MainStub extends Node:
	var save := {"difficulty": 0}
	var _pause_escape_frame := 0
class LifeStub extends Node:
	var main: Node
	var result := {}
	func finish_bike_valet(passed: bool, returned: int, mistakes: int): result = {"passed": passed, "returned": returned, "mistakes": mistakes}
	var panel: Node
	var closed_by_back := false
	func end_story_concert(): pass
	func close_panel():
		if is_instance_valid(panel): panel.queue_free()
		panel = null
	# Mirrors lifestyle._input: Back/Esc/Start closes whatever panel is open.
	func _input(event):
		if (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")) and is_instance_valid(panel):
			closed_by_back = true; close_panel(); get_viewport().set_input_as_handled()

func check(ok: bool, label: String) -> bool:
	print("VALET_FUN ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
	return ok

func _initialize(): call_deferred("run")

func run():
	rules_checks()
	var lengths := []
	for tier in 3:
		for seed_value in [11, 4242]:
			for style in ["strong", "weak"]:
				var r: Dictionary = await play(tier, seed_value, style)
				lengths.append(r.length)
	await back_during_banner_check()
	await idle_check()
	await assist_checks()
	check(weak_mixups > 0, "weak players' mix-ups (%d in all) never block a shift" % weak_mixups)
	print("VALET_FUN shift lengths (s, incl. tutorial): ", lengths)
	print("VALET_FUN DONE failures=", failures)
	quit(1 if failures else 0)

# ---- Rules -----------------------------------------------------------------------
func fresh(tier := 0, seed_value := 7):
	var r = Rules.new(); r.setup(tier, seed_value); r.begin()
	return r

func walk(r, at: Vector2i): r.courier = at

func finish_tutorial(r):
	walk(r, Vector2i(1, 3)); r.interact()
	walk(r, r.rack_front(0)); r.interact()
	r.tick(0.0); r.interact()
	walk(r, Vector2i(7, 3)); r.interact()

func rules_checks():
	var prev_riders := 0
	for tier in 3:
		var c := Rules.config_for(tier)
		check(int(c.customers) > prev_riders and int(c.goal) <= int(c.customers) / 2, "tier %d: more riders, goal needs only a handful (%d of %d)" % [tier, c.goal, c.customers])
		check(float(c.gap[1]) < float(c.gap[0]), "tier %d: arrivals speed up across the shift" % tier)
		prev_riders = int(c.customers)
	var r = fresh()
	r.tick(500.0)
	check(r.elapsed == 0.0 and r.jobs.size() == 1, "first bike is untimed and alone")
	walk(r, Vector2i(1, 3)); r.interact()
	check(r.carrying == 0 and r.jobs[0].state == "carry_in", "collect at drop-off tags a bike")
	walk(r, Vector2i(7, 3)); r.interact()
	check(r.served == 0 and r.carrying == 0, "an unparked bike cannot be handed over")
	var color := int(r.jobs[0].color)
	walk(r, r.rack_front(color)); r.interact()
	check(r.score > 0 and r.combo == 1 and r.jobs[0].state == "parked", "parking scores and starts the streak")
	r.take_events()
	r.tick(0.0)
	check(r.jobs[0].state == "pickup" and r.hint_visible(r.jobs[0]), "tutorial owner returns at once and the rack is shown")
	r.interact(); walk(r, Vector2i(7, 3)); r.interact()
	check(r.served == 1 and not r.tutorial and r.combo == 2, "return ends practice and grows the streak")
	var kinds = r.take_events().map(func(e): return e.kind)
	check("serve" in kinds and "go" in kinds, "return emits serve + shift start feedback")
	# Mix-up: take a bike whose owner is still away to PICKUP.
	r = fresh(1, 3); finish_tutorial(r)
	r.tick(0.0)
	walk(r, Vector2i(1, 3)); r.interact()
	var j: Dictionary = r.job(r.carrying)
	var slot := int(j.color)
	walk(r, r.rack_front(slot)); r.interact()
	check(r.take_events().any(func(e): return e.kind == "park" and e.match), "parking in the bike's own colour rack is a colour match")
	r.interact()
	walk(r, Vector2i(7, 3)); var streak = r.combo; r.interact()
	check(r.mixups == 1 and r.combo == 0 and streak > 0 and r.carrying == int(j.id), "wrong bike at pickup is a mix-up, breaks the streak, bike stays in hand")
	walk(r, r.rack_front(slot)); r.interact()
	check(j.state == "parked" and r.racks[slot] == int(j.id), "a mixed-up bike can be re-parked")
	# Owner patience: Mary covers the return; rack frees; streak resets.
	r.tick(float(r.config.visit[1]) + .1)
	check(j.state == "pickup" and j.waiting, "owner comes back after their visit")
	check(r.config.hint > 0 and not r.hint_visible(j), "Medium hides the rack hint at first")
	r.tick(float(r.config.hint) + .05)
	check(r.hint_visible(j), "the hint appears after the search delay")
	r.tick(float(r.config.patience))
	check(j.state == "missed" and r.racks[slot] == -1 and r.walkouts >= 1, "an owner who waits too long is covered by Mary and frees the rack")
	# Full racks: collecting is refused instead of deadlocking.
	r = fresh(0, 5); finish_tutorial(r)
	for i in 30:
		r.tick(1.0)
		if r.drop_line().size() >= 1 and r.open_racks() > 0:
			walk(r, Vector2i(1, 3)); r.interact()
			var free = r.best_rack(-1)
			walk(r, r.rack_front(free)); r.interact()
		if r.open_racks() == 0 and not r.drop_line().is_empty(): break
	if check(r.open_racks() == 0 and not r.drop_line().is_empty(), "racks can fill up while riders wait"):
		walk(r, Vector2i(1, 3)); r.interact()
		check(r.carrying == -1, "collecting with every rack full is refused (no deadlock)")
	# Multiplier and caps.
	r = fresh(); r.combo = 100
	check(is_equal_approx(r.multiplier(), 1.0 + Rules.STREAK_STEP * Rules.STREAK_CAP), "streak multiplier caps")
	# Seeded variety and determinism.
	var a = fresh(2, 1); var b = fresh(2, 1); var c2 = fresh(2, 99)
	for x in [a, b, c2]:
		finish_tutorial(x)
		for i in 60: x.tick(.5)
	var sig := func(x): return str(x.challenge) + str(x.jobs.map(func(q): return [q.color, q.rush]))
	check(sig.call(a) == sig.call(b), "same seed, same shift")
	check(sig.call(a) != sig.call(c2), "different seeds vary colours, rush riders and challenge")
	var seen := {}
	for s in 40: seen[fresh(0, s).challenge] = true
	check(seen.size() == Rules.CHALLENGES.size(), "every Mary challenge can come up")

# ---- Full shifts through the panel's input path ----------------------------------
func make_panel(tier: int, seed_value: int) -> Array:
	var main := MainStub.new(); main.save.difficulty = tier; root.add_child(main)
	var life := LifeStub.new(); life.main = main; root.add_child(life)
	var valet = load("res://ui/bike_valet.gd").new(); valet.life = life
	valet.rules.setup(tier, seed_value)
	root.add_child(valet); valet.set_process(false)
	return [valet, life, main]

func key(code: Key, pressed := true) -> InputEventKey:
	var e := InputEventKey.new(); e.physical_keycode = code; e.pressed = pressed
	return e

func pad(button: JoyButton, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new(); e.button_index = button; e.pressed = pressed
	return e

const DPAD := {Vector2i.LEFT: JOY_BUTTON_DPAD_LEFT, Vector2i.RIGHT: JOY_BUTTON_DPAD_RIGHT, Vector2i.UP: JOY_BUTTON_DPAD_UP, Vector2i.DOWN: JOY_BUTTON_DPAD_DOWN}
const KEYS := {Vector2i.LEFT: "move_left", Vector2i.RIGHT: "move_right", Vector2i.UP: "move_forward", Vector2i.DOWN: "move_back"}

var mixups_seen := 0
var searched := -1
var search_wait := 0.0

# Where a player stands to work a station, and what they want next.
func plan(v, style: String, rng: RandomNumberGenerator) -> Vector2i:
	var r = v.rules
	if r.carrying >= 0:
		var j: Dictionary = r.job(r.carrying)
		if j.state == "carry_in":
			if style == "weak":
				for s in r.racks.size():
					if int(r.racks[s]) < 0: return r.rack_front(s)  # first open rack, colours ignored
			return r.rack_front(r.best_rack(int(j.color)))
		# Weak players carry whatever they grabbed to PICKUP until told it is wrong.
		if j.get("waiting", false) or (style == "weak" and int(r.mixups) == mixups_seen): return Vector2i(7, 3)
		mixups_seen = int(r.mixups)
		return r.rack_front(r.best_rack(-1))  # mixed up: re-park
	var owners: Array = r.waiting_owners().filter(func(q): return q.state == "pickup")
	var line: Array = r.drop_line()
	var serve_drop_first: bool = style == "weak" and not line.is_empty() and r.open_racks() > 0
	if not owners.is_empty() and not serve_drop_first:
		var j: Dictionary = owners[0]
		# Weak players sometimes misread a claim tag and grab a neighbouring bike.
		if style == "weak" and rng.randf() < .3:
			for s in r.racks.size():
				if int(r.racks[s]) >= 0 and int(r.racks[s]) != int(j.id): return r.rack_front(s)
		# Without the glowing hint, even a good player needs a moment to spot the tag.
		if not r.hint_visible(j) and searched != int(j.id):
			searched = int(j.id); search_wait = rng.randf_range(.6, 1.2)
			return Vector2i(-1, -1)
		return r.rack_front(int(j.slot))
	if not line.is_empty() and r.open_racks() > 0: return Vector2i(1, 3)
	return Vector2i(-1, -1)

func play(tier: int, seed_value: int, style: String) -> Dictionary:
	var made := make_panel(tier, seed_value)
	var v = made[0]; var life = made[1]
	var rng := RandomNumberGenerator.new(); rng.seed = seed_value * 7 + tier
	var strong := style == "strong"
	mixups_seen = 0
	if strong: v._input(pad(JOY_BUTTON_A))  # A begins the shift
	else: v._input(key(KEY_SPACE))
	check(v.running, "%s t%d s%d: %s begins the shift" % [style, tier, seed_value, "A" if strong else "Space"])
	var wall := 0.0
	var think := 0.0
	var target := Vector2i(-1, -1)
	var held := Vector2i.ZERO
	var deadline := 400.0
	while not v.finished and wall < deadline:
		wall += DT
		think -= DT
		if think <= 0.0 and target.x < 0:
			target = plan(v, style, rng)
			if target.x >= 0: think = 0.0
			elif search_wait > 0.0: think = search_wait; search_wait = 0.0
			else: think = .3
		var dir := Vector2i.ZERO
		if target.x >= 0 and v.courier != target:
			var path: Array = v.rules.path_to(target)
			if not path.is_empty(): dir = path[0] - v.courier
		if dir != held:
			# Release the old direction, press the new one, through the real input path.
			if held != Vector2i.ZERO:
				if strong: v._input(pad(DPAD[held], false))
				else: Input.action_release(KEYS[held])
			if dir != Vector2i.ZERO:
				if strong: v._input(pad(DPAD[dir]))
				else: Input.action_press(KEYS[dir])
			held = dir
		if target.x >= 0 and v.courier == target and held == Vector2i.ZERO and think <= 0.0:
			if strong: v._input(pad(JOY_BUTTON_A))
			else: v._input(key(KEY_SPACE))
			target = Vector2i(-1, -1)
			think = rng.randf_range(.3, .5) if strong else rng.randf_range(.9, 1.6)  # human reaction; weak players hesitate
		v._process(DT)
	if held != Vector2i.ZERO and not strong: Input.action_release(KEYS[held])
	for a in KEYS.values(): Input.action_release(a)
	var length: float = v.elapsed
	var stats := "score=%d served=%d/%d mixups=%d walkouts=%d best_streak=%d stars=%d challenge=%s:%s length=%.1fs wall=%.1fs" % [v.score, v.served, v.config.customers, v.rules.mixups, v.rules.walkouts, v.rules.best_combo, v.stars(), v.rules.challenge, v.rules.challenge_done, length, wall]
	print("VALET_FUN run ", style, " tier=", tier, " seed=", seed_value, " ", stats)
	check(v.finished and wall < deadline, "%s t%d s%d: shift finishes on its own (%.0fs)" % [style, tier, seed_value, wall])
	check(v.rules.passed(), "%s t%d s%d: passes the story step" % [style, tier, seed_value])
	check(wall >= 45.0 and wall <= 110.0, "%s t%d s%d: total play time %.0fs is short (45-110s)" % [style, tier, seed_value, wall])
	if strong:
		check(v.stars() >= 2 and v.rules.mixups == 0, "strong t%d s%d: earns 2+ stars cleanly (%d)" % [tier, seed_value, v.stars()])
	else:
		weak_mixups += int(v.rules.mixups)
	await create_timer(v.FINISH_DELAY + .3).timeout
	check(not life.result.is_empty() and life.result.passed == v.rules.passed() and int(life.result.returned) == v.served, "%s t%d s%d: results reach Mary after the finish banner" % [style, tier, seed_value])
	var out := {"length": snappedf(wall, .1), "score": v.score, "stars": v.stars()}
	for n in made: n.queue_free()
	await process_frame
	return out

# Review B2: Back/Esc during the SHIFT DONE banner must not throw away a pass.
func back_during_banner_check():
	for via in ["esc", "start", "closed"]:
		var main := MainStub.new(); root.add_child(main)
		var life := LifeStub.new(); life.main = main; root.add_child(life)
		var v = load("res://ui/bike_valet.gd").new(); v.life = life; v.rules.setup(0, 3)
		life.add_child(v); life.panel = v; v.set_process(false)  # panels live under lifestyle, as in game
		v.begin_shift()
		v.courier = Vector2i(1, 3); v.interact()
		v.courier = v.rules.rack_front(0); v.interact()
		v.tick(0.0); v.interact(); v.courier = Vector2i(7, 3); v.interact()
		# Fast-forward to a passed finish: enough returns, every rider resolved.
		v.rules.served = int(v.config.goal); v.rules.spawned = int(v.config.customers); v.rules.jobs.clear()
		v.tick(.1)
		check(v.finish_scheduled and v.rules.passed(), "%s: shift finished with a pass, banner showing" % via)
		var back: InputEvent
		if via == "closed":
			back = null
		elif via == "esc":
			back = InputEventKey.new(); back.keycode = KEY_ESCAPE; back.physical_keycode = KEY_ESCAPE; back.pressed = true
		else:
			back = InputEventJoypadButton.new(); back.button_index = JOY_BUTTON_START; back.pressed = true
		var delay: float = v.FINISH_DELAY
		if back: root.push_input(back)
		else: life.close_panel()  # any other path closing the panel mid-banner
		await process_frame
		await create_timer(delay + .3).timeout
		if back: check(not life.closed_by_back, "%s during the finish banner does not close the valet" % via)
		check(not life.result.is_empty() and life.result.passed, "%s during the finish banner still records the pass" % via)
		if is_instance_valid(v): v.queue_free()
		life.queue_free(); main.queue_free()
		await process_frame

func idle_check():
	var made := make_panel(1, 8)
	var v = made[0]; var life = made[1]
	v.begin_shift()
	# Finish practice, then do nothing at all.
	v.courier = Vector2i(1, 3); v.interact()
	v.courier = v.rack_cell(0) + Vector2i.DOWN; v.interact()
	v.tick(0.0); v.interact(); v.courier = Vector2i(7, 3); v.interact()
	var t := 0.0
	while not v.finished and t < 200.0: t += .25; v._process(.25)
	check(v.finished and t < 150.0 and not v.rules.passed(), "idle shift ends by itself in %.0fs and does not pass" % t)
	await create_timer(v.FINISH_DELAY + .3).timeout
	check(not life.result.is_empty() and not life.result.passed, "idle result offers a retry")
	for n in made: n.queue_free()
	await process_frame

func assist_checks():
	var made := make_panel(0, 2)
	var v = made[0]
	v._input(pad(JOY_BUTTON_Y))
	check(v.running, "Y also begins the shift")
	# Practice: Y demonstrates the whole handoff.
	for step in 4:
		v._input(pad(JOY_BUTTON_Y))
		for i in 40: v._process(DT)
	check(v.served == 1 and not v.tutorial, "Y walks and works every station during the untimed first bike")
	# Timed shift: Y only walks; A is the player's call.
	for i in 300:
		v._process(DT)
		if not v.rules.drop_line().is_empty(): break
	v._input(pad(JOY_BUTTON_Y))
	for i in 60: v._process(DT)
	check(v.courier.distance_to(Vector2i(0, 3)) <= 1.0 and v.carrying == -1, "in the timed shift Y walks to the station without acting")
	# Tap/click logic: a tapped station routes to its aisle and works it.
	v.route_to(Vector2i(0, 3))
	for i in 10: v._process(DT)
	check(v.carrying >= 0, "tapping DROP-OFF works the station")
	var slot: int = v.rules.best_rack(-1)
	v.route_to(v.rack_cell(slot))
	for i in 60: v._process(DT)
	check(v.carrying == -1 and int(v.racks[slot]) >= 0, "tapping a rack walks around racks and parks")
	v._input(pad(JOY_BUTTON_START))
	check(v.finished and v.cancelled, "Start leaves the valet")
	for n in made: n.queue_free()
	await process_frame
