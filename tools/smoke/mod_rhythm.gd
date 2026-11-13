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
			s.check(int(valet.config.customers) >= 12 and int(valet.config.goal) <= int(valet.config.customers) / 2 and float(valet.config.gap[1]) < float(valet.config.gap[0]) and float(valet.config.duration) <= 150.0, "valet is a short shift with rising tempo and a forgiving goal")
			valet.set_process(false)
			if level==0:
				var start:=InputEventKey.new();start.physical_keycode=KEY_SPACE;start.pressed=true
				valet.pad_input(start)
				s.check(valet.running and valet.use_button.text.begins_with("Space") and valet.action_button.text.begins_with("Tab") and valet.leave_button.text.begins_with("Esc"),"Mary's keyboard labels match the actual Space / Tab / Esc controls")
			valet.begin_shift()
			if level==0:
				var original: Vector2i=valet.courier
				var motion:=InputEventJoypadMotion.new()
				motion.device=7; motion.axis=JOY_AXIS_LEFT_X; motion.axis_value=.85
				Input.parse_input_event(motion)
				await s.frames(1)
				Input.action_release("move_right")  # the shared modal router releases gameplay aliases
				valet._process(.14)
				s.check(valet.courier==original+Vector2i.RIGHT,"valet receives nonzero-device stick input through the modal router after gameplay aliases are released")
				motion.axis_value=.10; Input.parse_input_event(motion)
				await s.frames(1)
				var stopped: Vector2i=valet.courier
				valet._process(.3)
				s.check(valet.courier==stopped,"valet stick dead zone stops movement")
				motion.axis_value=-.85; valet.pad_input(motion)
				valet.route.clear(); valet.route.append(Vector2i(7,3)); valet._process(.14)
				s.check(valet.courier==original and valet.route.is_empty(),"manual stick movement cancels automatic routing")
				valet.pad_connection(7,false)
				stopped=valet.courier; valet._process(.3)
				s.check(valet.courier==stopped and valet.stick==Vector2.ZERO,"controller disconnect clears held valet movement")
				var button:=InputEventJoypadButton.new()
				button.device=7; button.button_index=JOY_BUTTON_DPAD_UP; button.pressed=true; valet.pad_input(button)
				valet._process(.14)
				button.pressed=false; valet.pad_input(button)
				stopped=valet.courier; valet._process(.3)
				s.check(stopped==original+Vector2i.UP and valet.courier==stopped,"valet D-pad press and release move once and stop")
				valet.reset_movement()
				s.check(valet.manages_pad_focus() and valet.use_button.visible and valet.movement_hint.visible,"valet keeps movement and direct controller action prompts visible")
				s.check(valet.use_button.text.begins_with("A  ") and valet.action_button.text.begins_with("Y  ") and valet.leave_button.text.begins_with("B  "),"Mary's controller input switches the visible labels to A / Y / B")
			valet.courier = Vector2i(0,3); valet.interact()
			var job = valet.job(valet.carrying)
			valet.courier = valet.rack_cell(1)+Vector2i.DOWN; valet.interact()
			s.check(valet.served==0 and job.state=="parked", "parking alone does not complete a valet return")
			valet.tick(float(valet.config.visit[1])+.1)
			valet.interact(); valet.courier=Vector2i(8,3); valet.interact()
			s.check(valet.served==1 and job.state=="done", "matching pickup returns a parked bike to its owner")
			life.finish_bike_valet(true, int(valet.config.goal), 0)
			await s.frames(1)
			s.check(int(host.save.quests.q_mary_parade.step)==1 and life.concert_return.is_empty() and not life.backing.playing and life.actions.tricks_unlocked(), "valet success advances to Mary, retains tricks reward and restores rider")
		life.close_panel()
		await s.frames(1)
	# Back is handled by the valet itself, ahead of ControllerUI's shared Back.
	# Its gameplay aliases must be released before rider physics resumes.
	host.save.quests={"q_mary_parade":{"step":0,"n":0.0,"v":62}}
	life.start_bike_valet()
	await s.frames(1)
	var leaving=life.panel
	var back:=InputEventJoypadButton.new()
	back.device=7; back.button_index=JOY_BUTTON_START; back.pressed=true
	for action in ["gear","jet_down","dive","pause"]: Input.action_press(action)
	s.check(leaving.pad_input(back),"valet owns controller Start/Back")
	await s.frames(1)
	s.check(["gear","jet_down","dive","pause"].all(func(a): return not Input.is_action_pressed(a))
		and life.concert_return.is_empty() and not is_instance_valid(life.panel),"valet exit releases gameplay aliases and restores the rider")
	s.check(not is_instance_valid(host.menus.pause_ui),"leaving valet with Start does not reopen pause")
	# Review B2: Esc during the SHIFT DONE banner must not discard a passed shift.
	host.save.quests={"q_mary_parade":{"step":0,"n":0.0,"v":62}}
	life.start_bike_valet()
	await s.frames(1)
	var done=life.panel
	if s.check(done!=null and done.name=="BikeValet","valet reopens for the finish-banner Back test"):
		done.set_process(false); done.begin_shift()
		done.rules.tutorial=false; done.rules.served=int(done.config.goal); done.rules.spawned=int(done.config.customers); done.rules.jobs.clear()
		done.tick(.1)
		var esc:=InputEventKey.new(); esc.keycode=KEY_ESCAPE; esc.physical_keycode=KEY_ESCAPE; esc.pressed=true
		Input.parse_input_event(esc)
		await s.frames(1)
		esc=esc.duplicate(); esc.pressed=false; Input.parse_input_event(esc)
		await s.until(func(): return int(host.save.quests.q_mary_parade.step)==1, done.FINISH_DELAY+1.5)
		s.check(not is_instance_valid(host.menus.pause_ui),"Esc during the valet finish banner does not open Pause")
		s.check(int(host.save.quests.q_mary_parade.step)==1 and life.concert_return.is_empty(),"Esc during the valet finish banner still records the pass and advances Mary's chapter")
		life.close_panel()
		await s.frames(1)
	# Keep a failed input assertion from leaking a live modal into later modules.
	if is_instance_valid(life.panel) and life.panel.name=="BikeValet": life.panel.cancel()
	for action in ["gear","jet_down","dive","pause"]: Input.action_release(action)
	if is_instance_valid(host.menus.pause_ui): host.menus.close_pause()
	host.save.erase("difficulty")
	host.content.set_physics_process(true)
	if host.me(): host.me().set_physics_process(true)
	life.set_process(true)
	s.fresh_story_save()
