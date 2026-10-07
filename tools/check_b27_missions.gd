# Reuses the isolated actual-host setup helpers from the b24 regression suite.
extends "res://../tools/check_b24_world_missions.gd"
# RETIRED 2026-10-06 (b39 release): stale after b39 CAST: invented givers removed; superseded by check_b39_cast.

func run():
	BRIEFING = load("res://content/mission_briefing.gd")
	var layout = load("res://content/mission_layout.gd")
	var solutions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/b27-worldqa/layout-solutions.json"))
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.SAVE = "user://b28_legacy_missions_fixture.json"
	# Exact currency ledger: calendar photo rewards are separate activities.
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	host.save.free_play = false
	host.save.story_completed = ["q_mike_pizza"]
	host.save.done = ["q_mike_pizza"]
	host.save.owned = ["bike"]
	host.save.quests = {}
	host.save.friendships = {}
	host.save.dialogue_memory = {}
	host.econ[1] = host.save
	content = host.content
	life = host.lifestyle
	module = host.world_missions
	player = host.me()
	player.set_physics_process(false)
	content.set_physics_process(false)
	module.set_process(false)
	content.zones_enabled = false
	life.director.set_process(false)
	content.spawn_npcs()
	check(module.missions().size() == 10, "ten world projects include wildlife and optional neighborhood chapters")
	for q in content.data.quests.values():
		for sp in q.steps:
			if sp.has("question") or sp.has("correct"): check(false, "quiz remains in " + q.id)
	for key in solutions:
		if key.contains(":bonus:"): continue
		var id: String = key.get_slice(":", 0)
		var index := int(key.get_slice(":", 1))
		var q: Dictionary = content.data.quests[id]
		at_step(q, index)
		check(module.use_step(id) and module.layout_game != null, "actual layout activity opens: " + id)
		check(module.submit_button.disabled, "empty model cannot complete: " + id)
		var first_piece: String = q.steps[index].pieces[0].id
		var first_cell := int(solutions[key][0][first_piece])
		module.layout_game.select(first_piece)
		module.layout_game.cells[first_cell].pressed.emit()
		await reopen(q, index)
		check(int(module.session.layout_positions.get(first_piece, -1)) == first_cell, "layout placement survives close/JSON reload: " + id)
		module.layout_game.undo_move()
		check(module.session.layout_positions.is_empty(), "saved undo restores empty model: " + id)
		module.layout_game.select(first_piece)
		module.layout_game.place_piece(int(q.steps[index].entry))
		check(module.session.layout_positions.is_empty(), "entrance cannot be covered: " + id)
		for blocked in q.steps[index].get("blocked", []):
			module.layout_game.place_piece(int(blocked))
			check(module.session.layout_positions.is_empty() and module.layout_game.cells[int(blocked)].text == "River", "JSON river tile remains visible and rejects placement: " + id)
		for solution in solutions[key]: check(layout.valid(q.steps[index], solution), "distinct authored solution satisfies spatial rules: " + id)
		for piece in solutions[key][0]:
			module.layout_game.select(piece)
			module.layout_game.cells[int(solutions[key][0][piece])].pressed.emit()
		check(not module.submit_button.disabled, "real tile placements meet all layout goals: " + id)
		var stale = module.layout_game
		module.submit_button.pressed.emit()
		stale.finish()
		check(int(host.save.quests[id].step) == index + 1 and not host.save.quests[id].has("world_activity"), "layout advances exactly once and clears saved work: " + id)
	var q: Dictionary = content.data.quests.q_shannon_tour
	at_step(q, 0)
	module.use_step(q.id)
	module._start_route()
	host.save.tracked_world_mission = ""
	check(module.guidance_progress().visible and module.tracked_text().contains("Stop 1/3"), "main-story route remains guided without selected world mission")
	check(module.tracked_marks()[0].position.distance_to(content.place(q.steps[0].checkpoints[0].place)) < 0.1, "main-story route marks the next real checkpoint")
	for stop in q.steps[0].checkpoints: simulate_leg(q.id, content.place(stop.place))
	check(int(host.save.quests[q.id].step) == 1, "actual movement and dwell complete the tour route")
	clean_panels()
	var knox: Dictionary = content.data.quests.q_knox_district
	host.save.quests = {}
	host.save.tracked_world_mission = ""
	host.save.done = ["q_mary_parade"]
	host.save.story_completed = []
	check(not content.quest_available(knox) and not content.quest_prerequisites(knox), "Mary alone no longer opens the finale")
	content.start_quest(knox.id)
	check(not host.save.quests.has(knox.id), "direct start cannot bypass finale requirements")
	check(not content.npc_available(content.npc("knox_white")), "Knox appearance shares the quest prerequisite predicate")
	check(not content.mission_text().contains(knox.title) and not content.quest_log().contains("available: " + knox.title), "guide and log do not advertise locked finale")
	host.save.done = knox.requires_all.duplicate()
	check(content.quest_available(knox), "all twelve finished projects open finale even with empty story_completed")
	content.start_quest(knox.id)
	check(host.save.quests.has(knox.id), "eligible finale starts normally")
	clean_panels()
	host.save.done = []
	host.save.story_completed = []
	host.save.quests[knox.id].step = 3
	check(content.quest_prerequisites(knox) and content.npc_available(content.npc("knox_white")), "old active Knox save keeps its exact step and contact")
	check(int(host.save.quests[knox.id].step) == 3, "grandfathering never resets an existing objective")
	host.save.quests = {}
	host.save.done = [knox.id]
	check(content.quest_prerequisites(knox) and content.npc_available(content.npc("knox_white")) and not content.quest_available(knox), "old completed finale stays completed and cannot repay")
	var money := int(host.save.bucks)
	module._repair_keepsakes()
	check("access_riverfront_commons" in host.save.owned and int(host.save.bucks) == money, "old finale earns district entitlement without duplicate money")
	host.save.done = knox.requires_all.duplicate()
	host.save.done.append(knox.id)
	content.spawn_npcs()
	for npc_id in ["main_st_mike","steve_eager","shannon_lavrine","tima_belge","mary_mcgowan","knox_white","mira_sutton","devon_pratt","nell_calder","ellis_cho","kit_morales","ravi_mercer"]:
		content.open_talk(npc_id)
		content.show_node("quiet")
		content.show_node("catchup")
		check(host.save.dialogue_memory.get(npc_id, "") == "quiet" and content.talk.get_child(0).text.contains("remember"), "optional conversation choice has remembered follow-up: " + npc_id)
		content.show_node("bold")
		check(host.save.dialogue_memory[npc_id] == "bold", "conversation preference can change without farming rewards: " + npc_id)
		content.close_talk()
	check(int(host.save.bucks) == money, "optional dialogue never grants currency")
	host.save.dialogue_memory = JSON.parse_string(JSON.stringify(host.save.dialogue_memory))
	check(content.dialogue_condition("memory:nell_calder=bold"), "conversation memory survives JSON reload")
	q = content.data.quests.q_world_reedy_field_notes
	at_step(q, 1)
	host.save.tracked_world_mission = q.id
	host.save.done.erase(q.id)
	var subjects: Array = module.photo_subjects()
	check(subjects.size() == 1 and subjects[0][0] == "cardinal", "directed bird exists at its authored stop")
	var capture := {"photo_target": module.photo_target(), "subjects": [], "x": player.position.x, "z": player.position.z}
	content.event("photo", "")
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 1, "ordinary landscape capture cannot complete a wildlife step")
	capture.subjects = ["swamp_rabbit"]
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 1, "wrong photographed species does not count")
	capture.subjects = ["cardinal"]
	capture.x += 100.0
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 1, "correct species from outside assigned area does not count")
	capture.x = player.position.x
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 2, "correct captured subject, area and exact step advances once")
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 2, "replayed capture metadata cannot advance a following objective")
	player.position = content.place(q.steps[2].place)
	subjects = module.photo_subjects()
	check(subjects.size() == 1 and subjects[0][0] == "swamp_rabbit", "next observation leg supplies a rabbit rather than the old bird")
	capture = {"photo_target": module.photo_target(), "subjects": ["swamp_rabbit"], "x": player.position.x, "z": player.position.z}
	content.photo_captured(capture)
	check(int(host.save.quests[q.id].step) == 3 and module.photo_subjects().is_empty(), "rabbit photograph completes its own step and releases encounter visuals")
	clean_panels()
	host.save.quests = {}
	host.save.done.append(q.id)
	module._repair_keepsakes()
	check("access_reedy_field_club" in host.save.owned and "helmet_west_end" in host.save.owned and "helmet_falls_mist" in host.save.owned, "earned clubs and riding accessories restore from completion history")
	for id in [q.id, knox.id]:
		var at: Vector3 = module.district_destination(id, 0)
		check(at.is_finite() and module.district_allowed(id), "earned club has an actual mapped destination: " + id)
		player.position = at + Vector3(80,0,0)
		module.open_district_activity(id,0)
		check(not is_instance_valid(life.panel), "bonus workshop cannot open away from its district: " + id)
		player.position = at
		module.open_district_activity(id,0)
		check(module.session.get("bonus", false), "distinct district bonus opens at its location: " + id)
		var key: String = str(id) + ":bonus:0"
		for piece in solutions[key][0]: module.layout_game.select(piece); module.layout_game.place_piece(int(solutions[key][0][piece]))
		check(not module.submit_button.disabled, "distinct bonus layout is playable: " + id)
		module.submit_button.pressed.emit()
		check(int(host.save.bucks) == money, "district practice cannot duplicate money: " + id)
		clean_panels()
	host.save.free_play = true
	host.save.owned = []
	check(module.district_allowed(knox.id), "Free Play has district workshop access")
	player.position = module.district_destination(knox.id,0)
	module.open_district_activity(knox.id,0)
	check(module._session_valid() and module.session.get("bonus", false), "Free Play can actually play the district workshop")
	clean_panels()
	print("B27_MISSIONS COMPLETE assertions=", assertions, " failures=", failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
