extends RefCounted
# Steve's concert and Mary's parade per tier, live (from check_b39_rhythm.gd): the concert panel has 2 / 3 / 4 lanes with
# their buttons, colours and shapes, the goal ratio per tier and the pass / fail boundary; the parade goal per tier is
# reachable by relaxed varied riding but not by one-trick spam; a scripted parade run on the real scene passes, shows
# one trick button per lane, unlocks tricks and restores the world.

func run(s) -> void:
	var host: Node = s.host
	var life = host.lifestyle
	var track = load("res://ui/concert_track.gd")
	var parade = load("res://ui/parade_track.gd")
	s.fresh_story_save()
	if not life.concert_return.is_empty(): life.end_story_concert()
	if life.panel: life.close_panel()
	host.content.set_physics_process(false)  # as check_b39_rhythm: no quest ticks / rider physics under the scripted runs
	host.me().set_physics_process(false)
	life.set_process(false)
	for level in 3:
		host.save["difficulty"] = level
		var lanes: int = level + 2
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
		# parade calibration (stand-alone panels)
		var goal: int = parade.goal_for(host, lanes)
		for ride in ["bike", "skates"]:
			var scores := {}
			for style in ["spam", "relaxed"]:
				var pt = parade.new()
				pt.life = life
				pt.mode = ride
				life.layer.add_child(pt)
				pt.set_process(false)
				var next := 1.0
				var k := 0
				while not pt.finished:
					if pt.elapsed >= next:
						pt.trick(0 if style == "spam" else k % pt.tricks.size())
						k += 1
						next += 1.0 if style == "spam" else 1.5
					pt.step(1.0 / 30.0)
				scores[style] = pt.points
				pt.queue_free()
			s.check(goal > 0 and scores.relaxed >= goal * 1.5 and scores.spam < goal, "tier %d %s parade: goal %d, relaxed varied riding %d passes with room, one-trick spam %d does not" % [level, ride, goal, scores.relaxed, scores.spam])
		await s.frames(1)
		# the real parade scene, scripted
		host.save.quests = {"q_mary_parade": {"step": 0, "n": 0.0}}
		host.save.flags = []
		host.save.story_completed = []
		host.save.done = []
		life.start_story_parade("bike")
		await s.frames(1)
		var pt = life.panel
		if not s.check(pt != null and pt.name == "ParadeTrack" and pt.tricks.size() == lanes and pt.trick_buttons.size() == lanes, "tier %d: the parade has %d tricks and buttons" % [level, lanes]):
			if pt: life.close_panel()
			continue
		pt.set_process(false)
		var stage = life.outdoor_stage
		# b40 EVENTS: the parade runs on the real Main St: the world stays up, Main St is closed, the rider is on the route
		var ev_ = s.root.get_node_or_null("Events")
		var wd = s.host.get_node_or_null("World")
		var rp: Vector3 = s.host.me().global_position
		s.check(wd != null and wd.visible and ev_ != null and not ev_.closed.is_empty() and "route" in stage and ev_.dist_to_path(stage.route, Vector2(rp.x, rp.z)) < 2.5,
			"tier %d: the parade rides the real Main St (world up, street closed, rider on the route)" % level)
		var next := 1.0
		var k := 0
		while is_instance_valid(pt) and not pt.finished:
			if pt.elapsed >= next:
				pt.trick(pt.tricks.find(pt.request_kind) if pt.request_kind != "" else k % pt.tricks.size())
				k += 1
				next += 1.2
			pt.step(1.0 / 30.0)
			if k % 10 == 0 and is_instance_valid(stage): stage._process(1.0 / 30.0)
		await s.frames(1)
		s.check(life.actions.tricks_unlocked() and "bwg_tricks" in host.save.flags, "tier %d: passing the parade unlocks tricks" % level)
		s.check(life.concert_return.is_empty() and life.outdoor_stage == null, "tier %d: the world is restored after the parade" % level)
		life.close_panel()
		await s.frames(1)
	host.save.erase("difficulty")
	host.content.set_physics_process(true)
	if host.me(): host.me().set_physics_process(true)
	life.set_process(true)
	s.fresh_story_save()
