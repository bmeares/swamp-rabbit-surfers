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

func simulate_leg(id: String, dest: Vector3):
	while Vector2(player.position.x - dest.x, player.position.z - dest.z).length() > 0.05:
		player.position = player.position.move_toward(dest, 0.8)
		module._tick_route(id, 0.1)
	module._tick_route(id, 0.1)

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
	check(module.missions().size() == 12, "all twelve missions are there")
	var mike: Dictionary = content.data.quests.q_mike_pizza
	at_step(mike, 0)
	check(BRIEFING.instruction(host, mike.id).begins_with("Pick up the hot pizza"), "delivery says in one short line what to fetch")
	host.save.quests[mike.id].n = 1.0
	var bring: String = BRIEFING.instruction(host, mike.id)
	check(bring != "" and not bring.begins_with("Pick up"), "delivery instruction reflects cargo phase")
	check(module._mission_id_for_help() == mike.id, "Help falls back to active main story without a world selection")
	module.open_help()
	check(life.panel.title.contains(mike.title) and life.panel.detail.contains(bring.left(12)), "main-story Help opens actual task instructions")
	var q: Dictionary = content.data.quests.q_world_unity_welcome
	clean_panels()
	host.save.quests = {}
	for id in content.STORY_CHAIN: if id not in host.save.done: host.save.done.append(id)   # her friends are in town by now
	host.save.story_completed = host.save.done.duplicate()
	content.spawn_npcs()
	module.track(q.id, false)
	check(not host.save.quests.has(q.id) and module.tracked_marks()[0].position.distance_to(content.npcs[q.giver].position) < 0.1, "board selection still navigates to the character without remote acceptance")
	# Loading, planting and printing are done by hand in the world (content/handwork/, tools/check_handwork.gd).
	at_step(q, 0)
	host.save.quests[q.id].world_activity = {"version": 1, "step": 0, "type": "plan", "selected": [0, 3]}
	var there: Vector3 = module.hands.spot("cart")
	check(BRIEFING.instruction(host, q.id) == module.hands.SITES.SITES.cart.far and module.tracked_marks()[0].position.distance_to(there) < 0.1, "the card and the mark lead to the welcome cart")
	module.use_step(q.id)
	check(life.panel == null and int(host.save.quests[q.id].step) == 0, "no list opens for something done by hand")
	module.hands.finish("cart")
	check(int(host.save.quests[q.id].step) == 1 and not host.save.quests[q.id].has("world_activity"), "the loaded cart advances once and clears what the old list had kept")
	module.hands.finish("cart")
	check(int(host.save.quests[q.id].step) == 1, "finishing twice does not skip a step")
	# The bells stand by the lake (content/stops/bells.gd): nothing opens, a wrong bell costs nothing, tunes she has are kept.
	q = content.data.quests.q_world_furman_echoes
	at_step(q, 1)
	module.use_step(q.id)
	check(life.panel == null and BRIEFING.instruction(host, q.id) == module.stops.goal(q.id), "the bells need no form, and the card says what to do")
	player.position = module.stops.stand_spot(q.id, 1)
	module.stops._set_up()
	var bells: Node3D = module.stops._stands[q.id + ":1"]
	check(bells.press(player) and bells.busy() and player.parked, "one press and she stands at the bells")
	bells._turn("hers")
	bells.hit_bell(2)
	check(bells.got.is_empty() and bells._act == "tune", "a wrong bell only plays the tune again")
	for round in 2:
		bells._turn("hers")
		bells._at = 0
		for note in q.steps[1].rounds[round]: bells.hit_bell(int(note))
	check(bells.got.size() == 2 and int(host.save.quests[q.id].step) == 1, "two tunes are kept")
	host.save.quests[q.id] = JSON.parse_string(JSON.stringify(host.save.quests[q.id]))
	module.stops._clear_stands()
	check(not player.parked, "she is free again when she is called away")
	module.stops._set_up()
	bells = module.stops._stands[q.id + ":1"]
	check(bells.got.size() == 2, "a saved game goes on with the third tune")
	bells.press(player)
	bells._turn("hers")
	bells._at = 0
	for note in q.steps[1].rounds[2]: bells.hit_bell(int(note))
	for tick in 30: bells.tick(0.1)
	check(int(host.save.quests[q.id].step) == 2 and not host.save.quests[q.id].has("world_stand") and not player.parked, "the third tune moves the mission on exactly once")
	module.stops._clear_stands()
	# The ramps and the oak: every balloon and every picture counts once.
	for row in [["q_world_unity_welcome", 4, 5], ["q_world_reedy_field_notes", 4, 3]]:
		q = content.data.quests[row[0]]
		at_step(q, row[1])
		player.position = module.stops.stand_spot(q.id, row[1])
		module.stops._set_up()
		var stand: Node3D = module.stops._stands["%s:%d" % [q.id, row[1]]]
		check(stand.count() == row[2] and module.tracked_marks().size() == 1, q.id + " stands there and the mark leads to it")
		stand.did(0)
		stand.did(0)
		check(int(host.save.quests[q.id].step) == row[1] and host.save.quests[q.id].world_stand.got == [0], q.id + " counts each one once")
		for i in range(1, row[2]): stand.did(i)
		check(int(host.save.quests[q.id].step) == row[1] + 1, q.id + " goes on when all of them are done")
		module.stops._clear_stands()
	q = content.data.quests.q_world_furman_echoes
	at_step(q, 2)
	check(BRIEFING.instruction(host, q.id).to_lower().contains("camera") and BRIEFING.help(host, q.id).contains(BRIEFING.action("photo_save")), "photo briefing specifies camera and device-specific save action")
	# Stops where she does something (content/stops/stops.gd): they begin by themselves and wait for her, whatever she rides.
	q = content.data.quests.q_world_cleveland_pollinators
	at_step(q, 0)
	module._open_route(q.id)
	check(module.step_running(q.id) and module.made_by_hand(q.id) and life.panel == null, "the sketching begins by itself")
	check(module.tracked_marks()[0].position.distance_to(module.stops.spot(q.id, 0, 0)) < 0.1 and module.tracked_text().contains(q.steps[0].checkpoints[0].label), "the mark and the card name the first stop")
	player.position = content.place(q.steps[0].checkpoints[0].place)
	module._tick_route(q.id, 0.1)
	check(int(host.save.quests[q.id].world_route.index) == 0, "arriving is not enough: the stop is hers to do")
	module.stop_reached(q.id)
	check(int(host.save.quests[q.id].world_route.index) == 1 and module.guidance_progress().value >= 1, "a finished stop counts and the next one is clear")
	host.save.quests[q.id] = JSON.parse_string(JSON.stringify(host.save.quests[q.id]))
	check(module.step_running(q.id), "a started walk goes on after loading")
	for i in 2: module.stop_reached(q.id)
	check(int(host.save.quests[q.id].step) == 1 and host.save.world_mission_routes.has(q.id + ":0"), "the last stop moves the mission on")
	check(not module.guidance_progress().visible, "route progress clears on the following task")
	for id in module.stops.TABLE.ROUTES:
		for step in module.stops.TABLE.ROUTES[id]:
			check(module.stops.TABLE.row(id, step).at.size() == content.data.quests[id].steps[step].checkpoints.size(), "%s step %d: something stands at every stop" % [id, step])
	# The relay is ridden through its gates without stopping.
	q = content.data.quests.q_world_reedy_relay
	at_step(q, 0)
	module.use_step(q.id)
	check(module.step_running(q.id) and life.panel == null, "one press starts the relay")
	for stop in q.steps[0].checkpoints: simulate_leg(q.id, content.place(stop.place))
	check(int(host.save.quests[q.id].step) == 1, "six gates finish it")
	q = content.data.quests.q_world_unity_welcome
	at_step(q, q.steps.size() - 1)
	var bucks_before := int(host.save.bucks)
	content.event("talk_to", q.giver)
	check(module.completed(q.id) and int(host.save.bucks) == bucks_before + int(q.reward_bucks) and module.tracked_id().is_empty(), "story completion still pays once and restores main guidance")
	var bucks_after := int(host.save.bucks)
	module._open_activity(q.id, 0, true)
	check(int(host.save.bucks) == bucks_after and int(host.save.friendships[q.giver]) == 1 and not host.save.quests.has(q.id), "practice neither writes quest progress nor duplicates story rewards")
	clean_panels()
	host.save.free_play = true
	module.open_board()
	check(life.panel.title == "District clubs" and not module.guidance_progress().visible, "Free Play opens the district clubs")
	clean_panels()
	print("B24_WORLD COMPLETE assertions=", assertions, " failures=", failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
