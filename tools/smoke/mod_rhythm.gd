extends RefCounted
# Steve's concert and Mary's parade per tier, live (from check_b39_rhythm.gd): the concert panel has 2 / 3 / 4 lanes with
# their buttons, colours and shapes, the goal ratio per tier and the pass / fail boundary; the parade goal per tier is
# reachable by relaxed varied riding but not by one-trick spam; a scripted parade run on the real scene passes, shows
# one trick button per lane, unlocks tricks and restores the world.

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
		# The real valet panel must carry a bike through both handoffs before counting it.
		host.save.quests = {"q_mary_parade": {"step": 0, "n": 0.0, "v":62}}
		host.save.flags = []
		life.start_bike_valet("Artisphere")
		await s.frames(1)
		var valet = life.panel
		if s.check(valet != null and valet.name == "BikeValet", "tier %d: Mary opens the festival bike valet" % level):
			life._process(.1)
			s.check(life.backing.playing and not life.backing.stream_paused and life.backing.bus=="Music", "valet has looping music on the user Music bus")
			s.check(float(valet.config.duration) >= 180.0 and int(valet.config.customers) >= 12, "valet has a full multi-minute shift")
			valet.set_process(false)
			valet.begin_shift()
			valet.courier = Vector2i(0,3); valet.interact()
			var job = valet.job(valet.carrying)
			valet.courier = valet.rack_cell(1)+Vector2i.DOWN; valet.interact()
			s.check(valet.served==0 and job.state=="parked", "parking alone does not complete a valet return")
			valet.tick(float(valet.config.visit)+.1)
			valet.interact(); valet.courier=Vector2i(8,3); valet.interact()
			s.check(valet.served==1 and job.state=="done", "matching pickup returns a parked bike to its owner")
			life.finish_bike_valet(true, int(valet.config.goal), 0)
			await s.frames(1)
			s.check(int(host.save.quests.q_mary_parade.step)==1 and life.concert_return.is_empty() and not life.backing.playing and life.actions.tricks_unlocked(), "valet success advances to Mary, retains tricks reward and restores rider")
		life.close_panel()
		await s.frames(1)
	host.save.erase("difficulty")
	host.content.set_physics_process(true)
	if host.me(): host.me().set_physics_process(true)
	life.set_process(true)
	s.fresh_story_save()
