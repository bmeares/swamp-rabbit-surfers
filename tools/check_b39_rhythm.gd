extends SceneTree
# b39 RHYTHM: difficulty tiers for Steve's concert (2/3/4 lanes) and Mary's trick-show parade (2/3/4 tricks).
#   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless -s res://../tools/check_b39_rhythm.gd
var failures := 0
func check(ok: bool, label: String):
	print("B39R ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")

# The 2.17 (97107f7) gentle chart, verbatim, to prove Easy is unchanged.
func chart_217(source: Array) -> Array:
	var chart: Array = []
	for source_note in source:
		if not chart.is_empty() and float(source_note.t)-float(chart.back().t)<1.2: continue
		chart.append({"t":float(source_note.t),"lane":int(source_note.lane)})
	for i in range(7,chart.size()-1,8):
		chart[i]["hold"] = minf(1.0,float(chart[i+1].t)-float(chart[i].t)-.4)
	return chart

func run():
	var track = load("res://ui/concert_track.gd")
	var parade = load("res://ui/parade_track.gd")
	var source: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/concert_chart.json")).notes
	var authored := {}
	for n in source: authored[float(n.t)] = true
	# ---- charts ----
	var easy: Array = track.chart_for(source, 2)
	check(JSON.stringify(easy) == JSON.stringify(chart_217(source)), "Easy chart identical to 2.17 (%d notes)" % easy.size())
	var sizes := {}
	for lanes in [2, 3, 4]:
		var chart: Array = track.chart_for(source, lanes)
		sizes[lanes] = chart.size()
		var counts := []
		counts.resize(lanes); counts.fill(0)
		var ok_slots := true; var ok_sync := true; var ok_gap := true; var ok_hold := true; var max_run := 0; var run_len := 0
		var min_gap := 99.0
		for i in chart.size():
			var s: int = track.slot_for(chart[i])
			if s < 0 or s >= lanes: ok_slots = false
			else: counts[s] += 1
			if not authored.has(float(chart[i].t)): ok_sync = false
			if i > 0:
				var gap := float(chart[i].t) - float(chart[i-1].t)
				min_gap = minf(min_gap, gap)
				if gap < (1.2 if lanes < 4 else .6): ok_gap = false
				run_len = run_len + 1 if track.slot_for(chart[i]) == track.slot_for(chart[i-1]) else 1
				max_run = maxi(max_run, run_len)
			if chart[i].has("hold") and i + 1 < chart.size() and float(chart[i].t) + float(chart[i].hold) > float(chart[i+1].t) - .3: ok_hold = false
		var balanced: bool = counts.min() >= chart.size() / (lanes * 3)
		check(ok_slots and balanced, "%d lanes: every lane used, balanced %s" % [lanes, str(counts)])
		check(ok_sync, "%d lanes: every note on an authored song timestamp" % lanes)
		check(ok_gap, "%d lanes: readable spacing (min gap %.2fs)" % [lanes, min_gap])
		check(ok_hold, "%d lanes: holds release before the next note" % lanes)
		check(max_run <= 3, "%d lanes: no long same-lane runs (max %d)" % [lanes, max_run])
	check(sizes[3] == sizes[2] and sizes[4] > sizes[3] and sizes[4] < sizes[2] * 1.6, "density: Medium = Easy (%d), Hard a bit denser (%d)" % [sizes[3], sizes[4]])
	# ---- host ----
	load("res://world/env.gd").save_quality("Basic")
	var host = load("res://main.tscn").instantiate(); root.add_child(host); await process_frame
	host._offline(); await process_frame; host.menus.hide_title(); host.save.free_play = false
	host.content.set_physics_process(false); host.me().set_physics_process(false)
	var life = host.lifestyle; life.set_process(false)
	check(ResourceLoader.exists("res://content/difficulty.gd"), "difficulty.gd present")
	for level in 3:
		host.save["difficulty"] = level
		var lanes: int = level + 2
		# concert: scripted perfect run, through the real input path for lane mapping
		host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
		life.start_story_concert("q_steve_concert"); await process_frame
		var ui = life.panel; ui.set_process(false)
		check(ui.lanes == lanes and ui.lane_buttons.size() == lanes and ui.colors.size() == lanes and ui.shapes.size() == lanes, "tier %d concert: %d lanes, buttons, colours, shapes" % [level, lanes])
		check(is_equal_approx(ui.pass_ratio, [0.40, 0.42, 0.45][level]), "tier %d concert goal ratio %.2f" % [level, ui.pass_ratio])
		var shapes_unique := {}
		for s in ui.shapes: shapes_unique[s] = true
		check(shapes_unique.size() == lanes, "tier %d: every lane has its own shape" % level)
		var real_notes: Array = ui.notes
		# every lane through keyboard and pad events
		var kb_ok := true; var pad_ok := true
		var keys: Array = {2: [KEY_D, KEY_J], 3: [KEY_D, KEY_F, KEY_J], 4: [KEY_D, KEY_F, KEY_J, KEY_K]}[lanes]
		var pads: Array = {2: [JOY_BUTTON_A, JOY_BUTTON_X], 3: [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B], 4: [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_Y]}[lanes]
		for kind in ["key", "pad"]:
			for slot in lanes:
				ui.notes = [{"t": 10.0, "lane": slot, "slot": slot}]; ui.judged.clear(); ui.next_miss = 0; life.hits = []
				life.concert_time = 10.1
				var e: InputEvent
				if kind == "key":
					e = InputEventKey.new(); e.physical_keycode = keys[slot]; e.pressed = true
				else:
					e = InputEventJoypadButton.new(); e.button_index = pads[slot]; e.pressed = true
				root.push_input(e, true); await process_frame
				var up = e.duplicate(); up.pressed = false; root.push_input(up, true); await process_frame
				if life.panel != ui or life.hits.size() != 1:
					if kind == "key": kb_ok = false
					else: pad_ok = false
		check(kb_ok, "tier %d: every lane plays from the keyboard (%s)" % [level, " ".join(ui.key_labels)])
		check(pad_ok, "tier %d: every lane plays from the pad without exiting (%s)" % [level, " ".join(ui.pad_labels)])
		# touch buttons
		ui.notes = [{"t": 10.0, "lane": lanes - 1, "slot": lanes - 1}]; ui.judged.clear(); ui.next_miss = 0; life.hits = []
		life.concert_time = 10.0; ui.lane_buttons[lanes - 1].button_down.emit(); ui.lane_buttons[lanes - 1].button_up.emit()
		check(life.hits.size() == 1, "tier %d: touch button for the last lane scores" % level)
		# perfect scripted run of the real chart
		ui.notes = real_notes; ui.judged.clear(); ui.next_miss = 0; life.hits = []
		for i in real_notes.size():
			var n: Dictionary = real_notes[i]
			life.concert_time = float(n.t)
			ui.strike(track.slot_for(n))
			if n.has("hold"):
				life.concert_time = float(n.t) + float(n.hold)
				ui.release_lane(track.slot_for(n))
		check(life.hits.size() == real_notes.size(), "tier %d: scripted run lands all %d notes" % [level, real_notes.size()])
		life.finish_story_concert(); await process_frame
		check(int(host.save.quests.q_steve_concert.step) == 1, "tier %d: concert passes and advances the quest" % level)
		life.close_panel(); await process_frame
		# threshold boundary
		for pass_test in [false, true]:
			host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
			life.start_story_concert("q_steve_concert"); await process_frame
			life.panel.set_process(false)
			var goal: int = ceili(life.panel.notes.size() * [0.40, 0.42, 0.45][level])
			life.hits = range(goal if pass_test else goal - 1)
			life.finish_story_concert(); await process_frame
			check((int(host.save.quests.q_steve_concert.step) == 1) == pass_test, "tier %d: concert threshold boundary %s (goal %d)" % [level, str(pass_test), goal])
			life.close_panel(); await process_frame
		# ---- parade: calibration (stand-alone panels, no scene) ----
		for ride in ["bike", "skates"]:
			var scores := {}
			for style in ["spam", "casual", "relaxed", "engaged"]:
				var pt = parade.new(); pt.life = life; pt.mode = ride; life.layer.add_child(pt); pt.set_process(false)
				var next := 1.0
				var k := 0
				while not pt.finished:
					if pt.elapsed >= next:
						var idx := 0
						if style in ["relaxed", "casual"]: idx = k % pt.tricks.size()
						elif style == "engaged": idx = pt.tricks.find(pt.request_kind) if pt.request_kind != "" else k % pt.tricks.size()
						pt.trick(idx); k += 1
						next += {"spam": 1.0, "casual": 2.5, "relaxed": 1.5, "engaged": 1.1}[style]
					pt.step(1.0 / 30.0)
				scores[style] = pt.points
				if style == "engaged": check(pt.requests_met >= 3 and pt.hype_level == 3, "tier %d %s: engaged rider meets requests (%d) and the crowd roars" % [level, ride, pt.requests_met])
				pt.queue_free()
			await process_frame
			var goal: int = parade.goal_for(host, lanes)
			print("B39R PARADE tier=%d ride=%s goal=%d spam=%d casual=%d relaxed=%d engaged=%d" % [level, ride, goal, scores.spam, scores.casual, scores.relaxed, scores.engaged])
			check(scores.relaxed >= goal * 1.5 and scores.spam < goal, "tier %d %s: relaxed varied riding passes with room (%d >= %d), one-trick spam does not (%d)" % [level, ride, scores.relaxed, goal, scores.spam])
		# ---- parade: real scene, scripted run passes and unlocks tricks ----
		for ride in ["bike", "skates"]:
			host.save.quests = {"q_mary_parade": {"step": 0, "n": 0.0}}; host.save.flags = []
			host.save.story_completed = []; host.save.done = []
			check(not life.actions.tricks_unlocked(), "tier %d %s: tricks locked before the parade" % [level, ride])
			life.start_story_parade(ride); await process_frame
			var pt = life.panel; pt.set_process(false)
			check(pt.name == "ParadeTrack" and pt.tricks.size() == lanes and pt.trick_buttons.size() == lanes, "tier %d %s: %d tricks %s" % [level, ride, lanes, str(pt.tricks)])
			var stage = life.outdoor_stage
			check(stage.confetti.size() == 2 and stage.audience.size() == 72, "tier %d %s: curbside confetti and the 72-strong crowd" % [level, ride])
			# B (and every trick button) is a trick here, never Leave
			var b := InputEventJoypadButton.new(); b.button_index = JOY_BUTTON_B if lanes != 2 else JOY_BUTTON_X; b.pressed = true
			root.push_input(b, true); await process_frame
			var bu = b.duplicate(); bu.pressed = false; root.push_input(bu, true); await process_frame
			check(life.panel == pt and pt.tricks_done == 1, "tier %d %s: pad face button performs a trick without leaving" % [level, ride])
			var p = host.me()
			var kind0: String = stage.pose_kind
			stage._process(.25)
			var posed: bool = p.visual.transform != Transform3D.IDENTITY
			for i in 12: stage._process(.1)
			check(kind0 != "" and posed and p.visual.transform == Transform3D.IDENTITY and stage.pose_kind == "", "tier %d %s: the rider strikes the %s pose, then lands back upright" % [level, ride, kind0])
			check(stage.crowd_rows.multimesh.instance_count > 300 and stage.crowd_mat != null, "tier %d %s: two-deep standing crowd (%d)" % [level, ride, stage.crowd_rows.multimesh.instance_count])
			var next := 1.0; var k := 0
			var saw_burst := false
			while is_instance_valid(pt) and not pt.finished:
				if pt.elapsed >= next:
					pt.trick(pt.tricks.find(pt.request_kind) if pt.request_kind != "" else k % pt.tricks.size()); k += 1; next += 1.2
				pt.step(1.0 / 30.0)
				if is_instance_valid(stage) and stage.burst_at > 0: saw_burst = true
				if k % 10 == 0 and is_instance_valid(stage): stage._process(1.0 / 30.0)
			check(saw_burst, "tier %d %s: the crowd burst into cheers" % [level, ride])
			await process_frame
			check(life.actions.tricks_unlocked() and "bwg_tricks" in host.save.flags, "tier %d %s: passing unlocks tricks (actions.tricks_unlocked)" % [level, ride])
			check(not host.save.quests.has("q_mary_parade") or host.content.step("q_mary_parade").type != "parade", "tier %d %s: parade steps advanced" % [level, ride])
			check(life.concert_return.is_empty() and life.outdoor_stage == null, "tier %d %s: world restored" % [level, ride])
			life.close_panel(); await process_frame
	host.save["difficulty"] = 0
	print("B39R COMPLETE failures=", failures, " notes=", sizes)
	host.queue_free(); await process_frame
	quit(1 if failures else 0)
