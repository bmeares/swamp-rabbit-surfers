extends RefCounted
# Steve's concert per tier, live (from check_b39_rhythm.gd): the concert panel has 2 / 3 / 4 lanes with their buttons,
# colours and shapes, the goal ratio per tier and the pass / fail boundary. Then a whole day at Mary's bike valet, played
# with the Use button (valet_day.gd), with a break in the middle as from a save.

func run(s) -> void:
	var host: Node = s.host
	var life = host.lifestyle
	var track = load("res://ui/concert_track.gd")
	s.fresh_story_save()
	if not life.concert_return.is_empty(): life.end_story_concert()
	if life.panel: life.close_panel()
	host.content.set_physics_process(false)  # as check_b39_rhythm: no quest ticks / rider physics under the scripted runs
	host.me().set_physics_process(false)
	life.set_process(false)
	for level in 3:
		host.save["difficulty"] = level
		var lanes: int = [3,4,4][level]
		var ratio: float = [0.40, 0.42, 0.45][level]
		host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
		life.start_story_concert("q_steve_concert")
		await s.frames(1)
		var ui = life.panel
		if not s.check(ui != null and ui.get("lanes") == lanes, "tier %d: the concert opens with %d lanes (panel %s, return %s, step %s)" % [level, lanes, ui, life.concert_return.keys(), host.content.step("q_steve_concert").get("type", "?")]):
			if ui: life.close_panel()
			continue
		ui.set_process(false)
		var shapes := {}
		for sh in ui.shapes: shapes[sh] = true
		s.check(ui.lane_buttons.size() == lanes and ui.colors.size() == lanes and shapes.size() == lanes and is_equal_approx(ui.pass_ratio, ratio),
			"tier %d concert: %d buttons, colours, distinct shapes, goal %.2f" % [level, lanes, ui.pass_ratio])
		var real_notes: Array = ui.notes
		ui.judged.clear()
		ui.next_miss = 0
		life.hits = []
		for n in real_notes:
			life.concert_time = float(n.t)
			ui.strike(track.slot_for(n))
			if n.has("hold"):
				life.concert_time = float(n.t) + float(n.hold)
				ui.release_lane(track.slot_for(n))
		s.check(life.hits.size() == real_notes.size(), "tier %d: a scripted run lands all %d notes" % [level, real_notes.size()])
		life.finish_story_concert()
		await s.frames(1)
		s.check(int(host.save.quests.q_steve_concert.step) == 1 and life.concert_return.is_empty(), "tier %d: the concert passes, advances the quest and restores the world" % level)
		life.close_panel()
		await s.frames(1)
		for pass_test in [false, true]:
			host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
			life.start_story_concert("q_steve_concert")
			await s.frames(1)
			life.panel.set_process(false)
			var goal: int = ceili(life.panel.notes.size() * ratio)
			life.hits = range(goal if pass_test else goal - 1)
			life.finish_story_concert()
			await s.frames(1)
			s.check((int(host.save.quests.q_steve_concert.step) == 1) == pass_test, "tier %d: concert %s at %d of goal %d" % [level, "passes" if pass_test else "fails", goal if pass_test else goal - 1, goal])
			life.close_panel()
			await s.frames(1)
	await _bike_valet(s, host, life)
	for action in ["gear","jet_down","dive","pause"]: Input.action_release(action)
	if is_instance_valid(host.menus.pause_ui): host.menus.close_pause()
	host.save.erase("difficulty")
	host.content.set_physics_process(true)
	if host.me(): host.me().set_physics_process(true)
	life.set_process(true)
	s.fresh_story_save()

# Mary's chapter by hand, on a save from the middle of the step as an older version wrote it.
func _bike_valet(s, host: Node, life) -> void:
	var valet: Node3D = life.valet
	var me: Node3D = host.me()
	s.fresh_story_save()
	host.save.erase("bike_valet")
	host.save.quests = {"q_mary_parade": {"step": 0, "n": 0.0, "v": 62}}
	me.mode = "walk"
	me.global_position = host.ground(valet.SITE.STAND.spot(.9, 1.4))
	var bot = load("res://../tools/smoke/valet_day.gd").new(s, valet, me)
	var hinted: String = valet.prompt()
	life.choose_bike_valet()
	await s.until(func(): return valet.act == "come" and not valet.evening.veiled(), 6.0)
	if not s.check(valet.act == "come" and hinted == "F to help Mary at the stand", "the bike valet begins at Mary's stand (%s, %s)" % [valet.act, hinted]): return
	var row := func(): return host.save.quests.q_mary_parade.valet_shift
	var half: bool = await bot.play(func(): return valet.RULES.count(valet.day, "parked") >= 3)
	s.check(half and life.panel == null and int(row.call().own) >= 0, "her own bike and three others are in the wheel stands, without any window")
	# Quit and Continue
	var kept = JSON.parse_string(JSON.stringify(host.save.quests.q_mary_parade))
	var stands: Array = valet.RULES.taken(valet.day)
	valet._fold()
	host.save.quests.q_mary_parade = kept
	bot.tick(1.0)
	s.check(valet.act == "come" and valet.RULES.taken(valet.day) == stands and valet.guests.values().filter(func(g): return is_instance_valid(g.bike)).size() == 3, "after a break the same bikes stand in the same places")
	var friends_before: int = host.content.friends.pts("nan_whitaker")
	var over: bool = await bot.play(func(): return valet.act == "done", true)
	s.check(over and valet.RULES.all_home(valet.day) and bot.refused == 1, "everybody has the right bike back, and a wrong one was only refused (%s, %d refused, %d presses)" % [valet.act, bot.refused, bot.presses])
	for line in ["F to cut the ribbon", "F to take the handlebars", "F to park it here", "F to pump", "F to wipe"]:
		s.check(bot.lines.has(line), "the screen offered \"%s\"" % line)
	await s.until(func(): return int(host.save.quests.get("q_mary_parade", {}).get("step", 0)) == 1, 9.0)
	s.check(int(host.save.quests.q_mary_parade.step) == 1 and not host.save.quests.q_mary_parade.has("valet_shift") and life.actions.tricks_unlocked(), "then the chapter goes on to Mary, and the riding tricks are there")
	s.check(int(host.save.bike_valet.days) == 1 and int(host.save.bike_valet.bow) == valet.RULES.HERS and host.content.friends.pts("nan_whitaker") == friends_before + valet.FRIENDSHIP, "a ribbon for her bike, and Nan likes her a little more")
	# and any Saturday from then on
	host.save.story_completed.append("q_mary_parade")
	host.save.quests = {}
	var today: int = host.env.day
	var events: Node = s.root.get_node("Events")
	while int(events.date().weekday) != 6: host.env.day += 1
	me.global_position = host.ground(valet.SITE.STAND.spot(.9, 1.4))
	s.check(valet.open_today() and valet.choices("mary_mcgowan").size() == 1 and valet.choices("steve_eager").is_empty(), "on a Saturday Mary offers the stand again")
	var bucks: int = int(host.save.bucks)
	valet.begin_open()
	await s.until(func(): return valet.act == "come" and not valet.evening.veiled(), 6.0)
	over = await bot.play(func(): return valet.act == "done")
	s.check(over and int(host.save.bike_valet.days) == 2 and int(host.save.bucks) == bucks + valet.TIP and not host.save.bike_valet.has("day"), "an open Saturday runs to its end, with the tip jar")
	host.env.day += 1
	s.check(not valet.open_today(), "on Sunday the stand is closed")
	host.env.day = today
	valet._fold()
	host.save.erase("bike_valet")
