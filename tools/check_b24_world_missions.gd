# Actual-host regression. Always run with isolated XDG_DATA_HOME / CONFIG_HOME.
# Covers observable gameplay, save/reload, stale callbacks and phone-sized UI.
extends SceneTree
var host: Node
var module
var content
var life
var player
var failures := 0
var assertions := 0
var BRIEFING

func check(ok: bool, label: String):
	assertions += 1
	print("B24_WORLD ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func clean_panels():
	module._cancel_session()
	life.close_panel()
	if life.director.panel: life.director.finish(false)
	life.director.queue.clear()
	content.close_talk()

func at_step(q: Dictionary, index: int):
	clean_panels()
	host.save.quests = {q.id: {"step": index, "n": 0.0}}
	host.econ[1] = host.save
	host.save.tracked_world_mission = q.id if q.get("world_mission", false) else ""
	var sp: Dictionary = q.steps[index]
	player.mode = sp.get("allowed_modes", [sp.get("mode", "walk")])[0]
	if sp.has("place"): player.position = content.place(sp.place)

func reopen(q: Dictionary, index: int):
	life.close_panel()
	await process_frame
	host.save.quests[q.id] = JSON.parse_string(JSON.stringify(host.save.quests[q.id]))
	module._open_activity(q.id, index)
	await process_frame

func wait_for_phrase():
	var wait := 0.0
	while not module.session.is_empty() and module.session.playing and wait < 12.0:
		await create_timer(0.05).timeout
		wait += 0.05
	check(not module.session.is_empty() and not module.session.playing, "phrase playback completes and releases input")

func simulate_leg(id: String, dest: Vector3):
	while Vector2(player.position.x - dest.x, player.position.z - dest.z).length() > 0.05:
		player.position = player.position.move_toward(dest, 0.8)
		module._tick_route(id, 0.1)
	for tick in 17: module._tick_route(id, 0.1)

func run():
	BRIEFING = load("res://content/mission_briefing.gd")
	var wm = load("res://content/world_missions.gd")
	check(wm != null, "module and shared briefing parse with native autoloads")
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	host.save.story_completed = ["q_mike_pizza"]
	host.save.done = ["q_mike_pizza"]
	host.save.owned = ["bike"]
	host.save.quests = {}
	host.save.friendships = {}
	host.save.world_souvenirs = []
	host.save.world_mission_routes = {}
	host.econ[1] = host.save
	content = host.content
	content.spawn_npcs()
	life = host.lifestyle
	module = host.world_missions
	player = host.me()
	player.set_physics_process(false)
	content.set_physics_process(false)
	module.set_process(false)
	content.zones_enabled = false
	life.director.set_process(false)
	check(module.missions().size() == 6, "existing six branches and IDs preserved")
	for quest in module.missions():
		for sp in quest.steps:
			if sp.get("activity", "") != "plan": continue
			var hints_work := true
			for mask in 1 << sp.items.size():
				var selection: Array = []
				for i in sp.items.size():
					if mask & (1 << i): selection.append(i)
				for move in sp.items.size() + 1:
					if wm.plan_valid(sp, selection): break
					var hint: Dictionary = wm.plan_next_change(sp, selection)
					if hint.is_empty(): break
					if hint.add: selection.append(int(hint.index))
					else: selection.erase(int(hint.index))
				if not wm.plan_valid(sp, selection): hints_work = false
			check(hints_work, "useful plan hints recover from every possible selection: " + sp.label)
	var mike: Dictionary = content.data.quests.q_mike_pizza
	at_step(mike, 0)
	check(BRIEFING.instruction(host, mike.id).contains("automatically") and BRIEFING.instruction(host, mike.id).contains("Collect"), "delivery explicitly explains automatic pickup")
	host.save.quests[mike.id].n = 1.0
	check(BRIEFING.instruction(host, mike.id).contains("Bring"), "delivery instruction reflects cargo phase")
	check(module._mission_id_for_help() == mike.id, "Help falls back to active main story without a world selection")
	module.open_help()
	check(life.panel.title.contains(mike.title) and life.panel.detail.contains("hand it over automatically"), "main-story Help opens actual task instructions")
	var q: Dictionary = content.data.quests.q_world_unity_welcome
	clean_panels()
	host.save.quests = {}
	module.track(q.id, false)
	check(not host.save.quests.has(q.id) and module.tracked_marks()[0].position.distance_to(content.npcs[q.giver].position) < 0.1, "board selection still navigates to the character without remote acceptance")
	at_step(q, 0)
	module.use_step(q.id)
	check(module.submit_button.disabled and not life.panel.scroll.is_ancestor_of(module.submit_button), "incomplete planner blocks submission; primary action stays outside scroll")
	module._submit_plan()
	check(int(host.save.quests[q.id].step) == 0, "incomplete plan cannot advance even through a callback")
	module.activity_buttons[0].pressed.emit()
	check(host.save.quests[q.id].world_activity.selected == [0], "plan move snapshots unfinished work")
	await reopen(q, 0)
	check(module.session.selected == [0] and module.status_label.text.contains("Still needed"), "planner resumes selection and missing-needs feedback after serialized reload")
	for i in [3, 4]: module.activity_buttons[i].pressed.emit()
	check(module.status_label.text.contains("Over capacity") and module.submit_button.disabled, "over-capacity load gives actionable feedback")
	module._hint_plan()
	check(module.hint_label.text.contains("Try removing"), "planner hint explains a useful removal without changing selection")
	for attempt in 8:
		if not module.submit_button.disabled: break
		var hint: Dictionary = wm.plan_next_change(module.session.spec, module.session.selected)
		module.activity_buttons[int(hint.index)].pressed.emit()
	check(not module.submit_button.disabled, "player can follow hints to a valid load")
	module.submit_button.pressed.emit()
	module._submit_plan()
	check(int(host.save.quests[q.id].step) == 1 and not host.save.quests[q.id].has("world_activity"), "planner advances once and removes unfinished work")
	q = content.data.quests.q_world_west_end_print
	at_step(q, 2)
	module.use_step(q.id)
	var initial: Array = module.session.cells.duplicate()
	module.activity_buttons[0].pressed.emit()
	var changed: Array = module.session.cells.duplicate()
	await reopen(q, 2)
	check(wm.stencil_matches(changed, module.session.cells) and not module.undo_button.disabled, "stencil cells and undo history survive serialized reload")
	module.undo_button.pressed.emit()
	check(wm.stencil_matches(initial, module.session.cells), "undo restores the exact prior proof")
	module._press_stencil(1)
	module._reset_stencil()
	check(wm.stencil_matches(initial, module.session.cells) and module.undo_button.disabled, "reset restores authored scramble and clean history")
	module._hint_stencil()
	check(module.hint_label.text.contains("Try pad") and module.activity_buttons[0].text.contains("\n"), "stencil has explicit per-pad targets and a useful hint")
	for i in wm.stencil_solution(module.session.cells, module.session.spec.target): module.activity_buttons[i].pressed.emit()
	check(module.activity_progress.value == 9 and not module.submit_button.disabled, "matching all nine pads enables the print action")
	module.submit_button.pressed.emit()
	check(int(host.save.quests[q.id].step) == 3, "real pad presses still complete the stencil")
	q = content.data.quests.q_world_furman_echoes
	at_step(q, 1)
	module.use_step(q.id)
	module._echo_input(0)
	check(module.session.input.is_empty() and module.activity_buttons[0].disabled, "echo requires intentional listening before note entry")
	module.replay_button.pressed.emit()
	module._echo_input(0)
	check(module.session.input.is_empty() and module.session.playing, "watch phase blocks early note presses")
	await wait_for_phrase()
	module._echo_input(1)
	check(module.session.input.is_empty() and module.status_label.text.contains("Try this phrase again"), "wrong note explains retry and keeps completed progress")
	module._echo_input(0)
	module._toggle_score()
	module._toggle_echo_speed()
	await reopen(q, 1)
	check(module.session.input == [0] and module.session.written and module.session.slow and module.session.phase == "input", "echo saves correct partial input and accessibility choices")
	check(module.played_label.text.contains("C") and module.score_label.visible, "echo displays entered notes and optional written sequence")
	for i in [2, 1]: module._echo_input(i)
	check(int(module.session.round) == 1 and module.session.phase == "listen" and module.activity_buttons[0].disabled, "completed phrase waits for explicit next playback")
	module._toggle_echo_speed()
	module.replay_button.pressed.emit()
	await create_timer(0.12).timeout
	await reopen(q, 1)
	await create_timer(0.8).timeout
	check(int(module.session.round) == 1 and not module.session.playing and module.session.phase == "listen", "closing playback cancels old coroutine without changing the reopened activity")
	for phrase in q.steps[1].rounds.slice(1):
		module.replay_button.pressed.emit()
		await wait_for_phrase()
		for note in phrase: module.activity_buttons[int(note)].pressed.emit()
	check(not module.submit_button.disabled and int(module.session.round) == 3, "all three played phrases are required before save")
	await reopen(q, 1)
	check(not module.submit_button.disabled, "completed melody survives closing before submission")
	module.submit_button.pressed.emit()
	check(int(host.save.quests[q.id].step) == 2, "melody submission advances exactly once")
	check(BRIEFING.instruction(host, q.id).contains("camera") and BRIEFING.help(host, q.id).contains(BRIEFING.action("photo_save")), "photo briefing specifies camera and device-specific save action")
	q = content.data.quests.q_world_cleveland_pollinators
	at_step(q, 0)
	module.use_step(q.id)
	module._start_route()
	var origin: Vector3 = player.position
	player.mode = "bike"
	check(module.route_status(q.id).phase == "mode" and module.tracked_text().contains(BRIEFING.action("cycle_mode")), "wrong travel mode has an explicit device-specific correction")
	player.mode = "walk"
	var dest: Vector3 = content.place(q.steps[0].checkpoints[0].place)
	player.position = dest
	module._tick_route(q.id, 0.1)
	check(module.route_status(q.id).phase == "recovery", "fast travel explains return-to-previous-stop recovery")
	player.position = origin
	module._last_position = origin
	module._tick_route(q.id, 0.1)
	check(module.route_status(q.id).phase == "travel", "previous stop visibly resumes the route")
	while Vector2(player.position.x - dest.x, player.position.z - dest.z).length() > 0.05:
		player.position = player.position.move_toward(dest, 0.8)
		module._tick_route(q.id, 0.1)
	module._last_position = dest - Vector3(0.8, 0, 0)
	module._tick_route(q.id, 0.1)
	check(module.route_status(q.id).phase == "slow", "checkpoint explains slowing down before hold can start")
	for tick in 7: module._tick_route(q.id, 0.1)
	var progress: Dictionary = module.guidance_progress()
	check(module.route_status(q.id).phase == "hold" and progress.value > 0 and progress.value < 1 and progress.label.contains("Hold still"), "visible progress fills during the required stop")
	player.position = dest + Vector3(12, 0, 0)
	module._tick_route(q.id, 0.1)
	check(float(host.save.quests[q.id].world_route.dwell) == 0.0, "leaving checkpoint resets the hold requirement")
	simulate_leg(q.id, dest)
	check(int(host.save.quests[q.id].world_route.index) == 1 and module.guidance_progress().value >= 1, "completed checkpoint stays counted and next stop is clear")
	host.save.quests[q.id] = JSON.parse_string(JSON.stringify(host.save.quests[q.id]))
	check(module.step_running(q.id), "running route remains compatible with serialized saves")
	for stop in q.steps[0].checkpoints.slice(1): simulate_leg(q.id, content.place(stop.place))
	check(int(host.save.quests[q.id].step) == 1 and host.save.world_mission_routes.has(q.id + ":0"), "full route still advances and records completion")
	check(not module.guidance_progress().visible, "route progress clears on the following task")
	q = content.data.quests.q_world_unity_welcome
	at_step(q, q.steps.size() - 1)
	var bucks_before := int(host.save.bucks)
	content.event("talk_to", q.giver)
	check(module.completed(q.id) and int(host.save.bucks) == bucks_before + int(q.reward_bucks) and module.tracked_id().is_empty(), "story completion still pays once and restores main guidance")
	var bucks_after := int(host.save.bucks)
	module._open_activity(q.id, 0, true)
	for i in [0, 1, 2]: module.activity_buttons[i].pressed.emit()
	module.submit_button.pressed.emit()
	check(int(host.save.bucks) == bucks_after and int(host.save.friendships[q.giver]) == 1 and not host.save.quests.has(q.id), "practice neither writes quest progress nor duplicates story rewards")
	clean_panels()
	host.save.free_play = true
	module.open_board()
	check(life.panel.detail.contains("Story save") and not module.guidance_progress().visible, "Free Play requirement stays explicit")
	clean_panels()
	print("B24_WORLD COMPLETE assertions=", assertions, " failures=", failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
