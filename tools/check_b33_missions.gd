extends SceneTree
# b33 missions end when they are done (Bennett: "The first mission keeps repeating, but it should end after the
# first pizza is delivered ... prevent player from starting it again. Make dialog clear that mission is over.
# Do same for all missions.") Also the victory card (ui/mission_complete.gd) and the rider's celebration.
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b33_missions.gd
# Still:     godot --path game -s res://../tools/check_b33_missions.gd -- --render   (build/b33-qa/*.png)
var failures := 0
var passes := 0
var render := false
var host: Node
const OUT := "res://../build/b33-qa/"

func check(ok: bool, label: String):
	print("B33 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func still(name: String):
	if not render: return
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("B33 STILL ", name)

func fresh_story_save():
	host.save.free_play = false
	host.save.done = []
	host.save.story_completed = []
	host.save.owned = []
	host.save.quests = {}
	host.save.found = []
	host.save.flags = []
	host.save.erase("mission_lore")
	host.save.erase("friendships")
	host.econ[1] = host.save

func accept():
	var e := InputEventAction.new()
	e.action = "ui_accept"
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)
	var r := InputEventAction.new()
	r.action = "ui_accept"
	r.pressed = false
	Input.parse_input_event(r)
	await frames(1)

func talk_text(content) -> String:
	return (content.talk.get_child(0) as Label).text if content.talk.get_child_count() > 0 else ""

func run():
	render = "--render" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
		root.size = Vector2i(1280, 800)
	host.SAVE = "user://b33_missions_fixture.json"
	host.lifestyle.director.set_process(false)
	host.lifestyle.director.queue.clear()
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	fresh_story_save()
	var content = host.content
	content.zones_enabled = false
	content.set_physics_process(false)
	content.spawn_npcs()
	var p = host.me()
	p.set_physics_process(false)
	var Q: Dictionary = content.data.quests

	# ---------------------------------------------------------------- data
	var pizza: Dictionary = Q.q_mike_pizza
	check(pizza.steps.size() == 2 and pizza.steps[0].type == "deliver" and pizza.steps[1].type == "talk_to", "Mike's shift is one delivery then back to Mike")
	check(pizza.steps[0].to == "story:pizza_5" and not pizza.steps[0].has("batch_size"), "one pizza, to 5 McHan St")
	check(not pizza.get("repeatable", false), "the pizza run is not repeatable")
	check(pizza.get("vehicle_reward", "") == "bike" and int(pizza.reward_bucks) == 400, "bike and 400 bucks kept")
	var cards: Array = []
	for sp in pizza.steps: cards += sp.lore.cards
	check(cards.has("lore_main_trees") and cards.has("lore_mice") and cards.has("lore_hyatt"), "every card of the old shift is still awarded: %s" % [cards])
	check(not str(pizza.description).contains("another"), "description no longer invites another shift")
	check(Q.values().all(func(q): return not q.get("repeatable", false)), "no quest is repeatable")

	# ---------------------------------------------------------------- Mike: accept, deliver, return
	check(content.npcs.has("main_st_mike"), "Mike is out on Main Street")
	check(content.quest_available(pizza), "the pizza run is offered on a fresh save")
	check(content.npc_tag_text(content.npc("main_st_mike")).contains("New mission"), "Mike's tag: " + content.npc_tag_text(content.npc("main_st_mike")).replace("\n", " / "))
	await host.teleport(content.npcs.main_st_mike.global_position + Vector3(1.5, 0, 0))
	await frames(2)
	check(content.npc_prompt(p).contains("new mission"), "talk prompt near Mike: " + content.npc_prompt(p))
	content.open_talk("main_st_mike")
	check(content.choices(content.data.dialogue.main_st_mike.nodes.start).any(func(c): return c.next == "brief"), "Mike offers the job")
	content.show_node("brief")
	check(talk_text(content).contains("5 McHan"), "brief names the one doorstep: " + talk_text(content))
	content.show_node("accept")
	content.close_talk()
	check(host.save.quests.has("q_mike_pizza"), "pizza run started")
	check(p.mode == "walk" and "bike" not in p.allowed, "the shift starts on foot (content/first_ride.gd)")
	host.cutscenes.mark("meet:q_mike_pizza")  # Mike has said hello at his oven
	p.global_position = content.place("story:mikes_pizza")
	content._quest_tick(p, 0.05)
	check(float(host.save.quests.q_mike_pizza.n) == 1.0 and int(host.save.quests.q_mike_pizza.get("cargo", 0)) == 1, "picked up one pizza")
	check("bike" in p.allowed, "Mike lends the bike")
	p.mode = "bike"
	content._quest_tick(p, 0.05)
	var door: Node = content.first_hour.door
	p.global_position = door.foot()
	content._quest_tick(p, 0.05)
	check(int(host.save.quests.q_mike_pizza.step) == 0 and door.use(p), "at 5 McHan she rings the bell (content/first_door.gd)")
	host.cutscenes._skip = true
	host.cutscenes.view.advanced.emit()
	for i in 900: if host.cutscenes.active(): await process_frame
	check(int(host.save.quests.q_mike_pizza.step) == 1 and content.step("q_mike_pizza").type == "talk_to", "delivered: back to Mike next")
	check(content.mission_text().contains("Main St Mike") or content.mission_text().to_lower().contains("mike"), "mission card points back to Mike")
	var overlay = content.victory()
	var shown0: int = overlay.shown
	var bucks0 := int(host.save.bucks)
	p.mode = "walk"
	host.lifestyle.director.queue.clear()  # the accepted mission's intro scene
	p.global_position = content.npcs.main_st_mike.global_position + Vector3(1.5, 0, 0)
	content.open_talk("main_st_mike")
	await frames(2)
	check(not host.save.quests.has("q_mike_pizza") and content.quest_completed("q_mike_pizza"), "returning to Mike completes the mission")
	check(int(host.save.bucks) == bucks0 + 400 and "bike" in host.save.owned, "400 bucks and the bike")
	check(overlay.shown == shown0 + 1 and overlay.active() and overlay.root.visible, "victory card is up")
	check(overlay.last.title == "Hot Pizza, Cool Ride" and int(overlay.last.bucks) == 400, "card names the mission and its bucks")
	check(overlay.last.rewards.has("Bike unlocked"), "card lists the bike: %s" % [overlay.last.rewards])
	check(overlay.kicker.text.to_lower().contains("mission accomplished"), "card says MISSION ACCOMPLISHED")
	check(str(overlay.last.next) != "" and str(overlay.next_l.text).begins_with("Next"), "card points to the next mission: " + overlay.next_l.text)
	check(overlay.last.lore.size() >= 1, "card lists lore cards: %s" % [overlay.last.lore])
	check(p.trick_kind == "celebrate", "rider celebrates")
	# b37: completing a mission with a scene skips the dialogue tree (the card and the scene carry it); the ordinary
	# chat still says the job is over when you talk to him again
	check(not content.talk.visible, "b37: finishing Mike's mission opens no dialogue")
	content.open_talk("main_st_mike")
	await frames(2)
	check(talk_text(content).contains("That's the job done") or content.data.quests.values().any(func(g): return str(g.get("intro", "")).length() > 30 and talk_text(content).contains(str(g.intro).substr(1, 30)) and str(g.id) != "q_mike_pizza"), "Mike's dialogue says the mission is over: " + talk_text(content))
	check(not content.choices(content.data.dialogue.main_st_mike.nodes.start).any(func(c): return c.next == "brief"), "Mike no longer offers the job")
	await still("b33_mission_accomplished")
	await create_timer(overlay.SKIP_AFTER + 0.1).timeout
	check(overlay.active(), "the card is still up before its time runs out")
	await accept()  # skip with confirm
	await create_timer(overlay.FADE_S + 0.2).timeout
	check(not overlay.active() and not overlay.root.visible, "confirm dismisses the card")
	check(content.talk.visible, "the dialogue under the card was not clicked away")
	check(p.parked == content.talk.visible, "the card leaves parking to the conversation")
	check(not host.lifestyle.director.queue.is_empty(), "the chapter scene follows the card")
	host.lifestyle.director.queue.clear()
	content.show_node("brief")
	check(talk_text(content).contains("That's the job done"), "brief now says it's over")
	check(content.choices(content.data.dialogue.main_st_mike.nodes.brief).size() == 1, "brief offers only goodbye")
	content.show_node("directions")
	check(talk_text(content).contains("Next up"), "'what next' points to the next mission: " + talk_text(content).get_slice("\n\n", 1))
	content.close_talk()
	check(not p.parked, "the rider is free again after the conversation")
	content.start_quest("q_mike_pizza")
	check(not host.save.quests.has("q_mike_pizza") and host.msg.contains("already complete"), "start_quest refuses a finished mission: " + host.msg)
	check(not content.quest_available(pizza) and not content.quest_available(pizza, true), "never available again")
	check(not content.npc_tag_text(content.npc("main_st_mike")).contains("ission"), "Mike's tag: his name, no mission any more")
	check(content.npc_prompt(p).contains("mission complete") or content.npc_prompt(p).contains("gig"), "talk prompt: " + content.npc_prompt(p))
	check(not content.story_marks().any(func(m): return str(m.label) == "Main St Mike"), "guidance moved on from Mike")
	check(host.save.done.count("q_mike_pizza") == 1, "completed once")

	# ---------------------------------------------------------------- legacy saves
	var replay: Dictionary = host.save.duplicate(true)
	replay.quests = {"q_mike_pizza": {"step": 3, "n": 0.0, "cargo": 1}}
	replay.done = ["q_mike_pizza", "q_mike_pizza"]
	host.save = replay
	host.econ[1] = replay
	content.st()
	check(not replay.quests.has("q_mike_pizza") and replay.done == ["q_mike_pizza"], "an old replayed shift is closed on load")
	var midway: Dictionary = host.save.duplicate(true)
	midway.done = []
	midway.story_completed = []
	midway.quests = {"q_mike_pizza": {"step": 2, "n": 1.0, "cargo": 1}}
	host.save = midway
	host.econ[1] = midway
	content.st()
	check(int(midway.quests.q_mike_pizza.step) == 1 and content.step("q_mike_pizza").type == "talk_to", "an old mid-shift save goes back to Mike")

	# ---------------------------------------------------------------- every quest: once done, never again
	fresh_story_save()
	host.save = host.save.duplicate(true)
	host.econ[1] = host.save
	fresh_story_save()
	var victories := 0
	for id in Q:
		var q: Dictionary = Q[id]
		host.save.quests = {}
		host.save.done = []
		host.save.story_completed = []
		for other in Q: if other != id: host.save.story_completed.append(other)  # prerequisites met
		host.econ[1] = host.save
		var before: int = overlay.shown + overlay.queue.size()
		host.save.quests[id] = {"step": 0, "n": 0.0}
		var guard := 0
		while host.save.quests.has(id) and guard < 12:
			content.advance(id)
			guard += 1
		var celebrated: bool = overlay.shown + overlay.queue.size() == before + 1
		if celebrated: victories += 1
		else: check(false, "%s: victory card on completion" % id)
		content.start_quest(id)
		if host.save.quests.has(id) or content.quest_available(q) or not content.quest_completed(id):
			check(false, "%s restarts after completion" % id)
			host.save.quests.erase(id)
	check(victories == Q.size(), "all %d missions end with the victory card (%d)" % [Q.size(), victories])
	overlay.queue.clear()
	if overlay.active(): overlay.dismiss()
	await create_timer(overlay.FADE_S + 0.2).timeout
	host.lifestyle.director.queue.clear()

	# Every conversation, with every mission finished: walking any visible choice never starts a mission again,
	# and every giver's opening says a mission is complete.
	host.save.quests = {}
	host.save.done = Q.keys()
	host.save.story_completed = Q.keys()
	host.econ[1] = host.save
	var givers := {}
	for q in Q.values(): givers[q.giver] = true
	var restarted := []
	var unclear := []
	for giver in givers:
		var n: Dictionary = content.npc(giver)
		var tree: Dictionary = content.data.dialogue[n.dialogue_id]
		content.talk_npc = giver
		content.show_node(tree.start)
		var opening := talk_text(content)
		if not (opening.contains("complete") or opening.contains("done") or opening.contains("finished") or opening.contains("over") or opening.contains("is lit now")):
			unclear.append(giver + ": " + opening.left(160))
		var seen := {}
		var todo: Array = [tree.start]
		while not todo.is_empty():
			var node_id = todo.pop_front()
			if node_id == null or seen.has(node_id) or not tree.nodes.has(node_id): continue
			seen[node_id] = true
			content.talk_npc = giver
			content.show_node(node_id)
			if not host.save.quests.is_empty():
				restarted.append("%s.%s" % [giver, node_id])
				host.save.quests = {}
			for c in content.choices(tree.nodes[node_id]): todo.append(c.get("next"))
		content.close_talk()
		check(content.giver_done(giver) and not content.npc_tag_text(n).contains("ission"), "%s: no mission on the name tag" % giver)
	check(restarted.is_empty(), "no conversation restarts a finished mission %s" % [restarted])
	check(unclear.is_empty(), "every giver's opening says the mission is over %s" % [unclear])

	# Gifts are once per conversation node (June's "on the house for a first-timer").
	host.save.flags.erase("gift:june_okafor:coffee")
	var b0 := int(host.save.bucks)
	content.talk_npc = "june_okafor"
	content.show_node("coffee")
	content.show_node("coffee")
	content.close_talk()
	check(int(host.save.bucks) == b0 + 10, "a dialogue gift pays once")

	# The journal's mission log.
	var JOURNAL = load("res://ui/journal.gd")
	check(JOURNAL.has_method("mission_rows"), "journal has a mission log")
	if JOURNAL.has_method("mission_rows"):
		var rows: Array = JOURNAL.mission_rows(content)
		check(rows.size() >= 6 and rows.all(func(r): return r.status == "done"), "mission log lists the story, all done: %d rows" % rows.size())

	print("B33 %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", passes + failures, failures])
	quit(1 if failures else 0)
