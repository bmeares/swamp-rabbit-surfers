extends SceneTree
# b39 RHYTHM: difficulty tiers for Steve's concert (charts for 2, 3 and 4 lanes; the game plays 3, 4 and 4).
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

func _until(done: Callable, seconds: float):
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < end: await process_frame

# Before the song and after it: every button once, "1, 2, 3, 4", the short version on Easy, the applause, and only then home.
func _show(host, life):
	host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
	life.start_story_concert("q_steve_concert")
	life.set_process(true)
	var ui = life.panel
	var pre = ui.prelude
	check(life.concert_phase == "ready" and not life.backing.playing and pre.phase == "try", "the song waits until she has tried the buttons")
	check(ui.song.ends_with("greenville_short.ogg") and life.concert_duration < 112.0 and float(ui.notes.back().t) < life.concert_duration, "Easy plays the short version with its own notes (%d)" % ui.notes.size())
	for slot in ui.lanes:
		await _until(func(): return pre.lane == slot, 4.0)
		var e := InputEventJoypadButton.new(); e.button_index = ui.LANE_SETS[ui.lanes].buttons[slot]; e.pressed = true
		root.push_input(e, true); await process_frame
		var up = e.duplicate(); up.pressed = false; root.push_input(up, true)
	check(pre.lane == ui.lanes and life.hits.is_empty(), "each lane answers to its own button, and none of it counts as a note")
	await _until(func(): return pre.phase == "count", 4.0)
	check(ui.clock() < -1.5, "the first notes are on their way while Steve counts (%.2f s)" % ui.clock())
	await _until(func(): return life.concert_phase == "song", 6.0)
	check(pre.number == 4 and life.backing.playing and ui.next_miss == 0, "Steve counts to four, then the song begins")
	life.hits = range(ui.notes.size())
	life.backing.stop()
	life.concert_time = life.concert_duration
	await _until(func(): return life.concert_phase == "applause", 2.0)
	check(life.concert_phase == "applause" and int(host.save.quests.q_steve_concert.step) == 0 and is_instance_valid(life.outdoor_stage), "the lawn claps before anybody goes home")
	await _until(func(): return life.concert_phase == "", 9.0)
	check(int(host.save.quests.q_steve_concert.step) == 1 and life.panel == null and life.concert_return.is_empty() and not host.me().parked, "then she stands beside Steve, free to talk to him")
	life.start_story_concert("q_steve_concert"); await process_frame
	check(life.concert_phase == "", "the song is not played twice")

func run():
	var track = load("res://ui/concert_track.gd")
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
		var lanes: int = [3, 4, 4][level]        # content/difficulty.gd lanes()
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
	host.save["difficulty"] = 0
	await _show(host, life)
	print("B39R COMPLETE failures=", failures, " notes=", sizes)
	host.queue_free(); await process_frame
	quit(1 if failures else 0)
