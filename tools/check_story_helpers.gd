extends SceneTree
# tools/run_check.sh --fps --timeout=420 check_story_helpers -- --cam
# A second local pad in a real Story world. Drive the chapter tasks explicitly
# so two players can be placed on the same objective in the same physics tick.
const HELP = preload("res://content/story_helpers.gd")
const TRAIL = preload("res://content/trail_network/rules.gd")
const PATH = preload("res://content/trail_network/routes.gd")
const TOUR = preload("res://content/greenville_welcome/rules.gd")
const KITS = preload("res://content/room_to_grow/rules.gd")
const MIKE := "q_mike_pizza"
var main: Node
var c: Node
var session: Node
var seat: Dictionary
var p1: CharacterBody3D
var p2: CharacterBody3D
var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	print("STORY_HELP ", "PASS " if ok else "FAIL ", what)
	if not ok: failures += 1

func frames(n := 2):
	for i in n: await physics_frame

func run():
	load("res://world/env.gd").save_quality("Basic")
	root.size = Vector2i(1280, 800)
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://story-helpers.json"
	root.add_child(main)
	current_scene = main
	await frames(3)
	main.save.merge({"free_play": false, "new_slot": false, "quests": {}, "owned": ["bike"], "first_steps": "done", "difficulty": 0}, true)
	await main.begin(false)
	await frames(12)
	p1 = main.me()
	c = main.content
	if main.menus.title_ui: main.menus.hide_title()
	main.lifestyle.director.set_process(false)
	c.zones_enabled = false
	c.set_physics_process(false)
	c.trail_network.set_physics_process(false)
	c.greenville_welcome.set_physics_process(false)
	c.room_to_grow.set_physics_process(false)
	session = main.get_node("StoryCoop")
	seat = main.coop.join(1, 0)
	p2 = seat.get("rider")
	check(is_instance_valid(p2) and session.shared(), "second local rider in Story")
	if not p2: quit(1); return
	await frames(3)
	await pizza()
	trail()
	concert()
	welcome()
	rescue()
	main.coop.leave_all()
	check(HELP.friends(main).is_empty(), "leaving returns control to P1")
	main.queue_free()
	await process_frame
	await process_frame
	print("STORY_HELP RESULT failures=", failures)
	quit(int(failures > 0))

func set_chapter(id: String, step: int):
	var order: Array = c.STORY_CHAIN
	var state: Dictionary = c.st()
	state.done = order.slice(0, order.find(id))
	state.story_completed = state.done.duplicate()
	state.quests = {id: {"step": step, "n": 0.0, "v": TRAIL.LAYOUT_VERSION, "tier": 0}}
	state.erase("tracked_world_mission")
	p1.parked = false
	p2.parked = false
	p1.knock_t = 0.0
	p2.knock_t = 0.0
	p1.velocity = Vector3.ZERO
	p2.velocity = Vector3.ZERO

func pizza():
	set_chapter(MIKE, 0)
	var door: Node = c.first_hour.door
	var qs: Dictionary = c.st().quests[MIKE]
	p2.global_position = c.place(c.step(MIKE).from)
	for i in 2: session._contribute(1.1, c)
	check(qs.n == 0 and not qs.has("cargo"), "P2 cannot bypass Mike's greeting")
	qs.n = 1.0
	qs.cargo = 1
	p2.global_position = c.place(c.step(MIKE).to)
	for i in 2: session._contribute(1.1, c)
	check(qs.step == 0 and HELP.action(main, p2, false) == "", "P2 cannot skip P1's bike lesson")
	qs.on_bike = true
	main._apply_play(p1)
	main._apply_play(p2)
	p1.mode = "bike"
	p2.mode = "bike"
	p2.global_position = p1.global_position + Vector3.RIGHT * 2
	check(load("res://content/mission_briefing.gd").help(main, MIKE).contains("press X beside P1"), "Help explains P2's handoff")
	check(HELP.action(main, p2, false) == "Carry the pizza", "P2 offered the box by P1")
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_X
	e.device = 1
	e.pressed = true
	Input.parse_input_event(e)
	await frames(3)
	e.pressed = false
	Input.parse_input_event(e)
	await frames(2)
	check(door.carrier() == p2 and qs.cargo == 1, "P2 X takes the single pizza")
	for prop in c.get_children():
		if prop.get_script() == load("res://content/pizza_prop.gd"):
			prop._process(1.0)
			check(is_instance_valid(prop.box) and p2.is_ancestor_of(prop.box), "the box is on P2's bike")
	seat.disconnected = true
	check(door.carrier() == p1 and HELP.action(main, p2, true) == "", "unplugging gives P1 the box back")
	seat.disconnected = false
	HELP.action(main, p2, true)
	p2.global_position = door.foot()
	for i in 2: session._contribute(1.1, c)
	check(qs.step == 0 and qs.cargo == 1 and not main.cutscenes.active(), "no automatic delivery at the marker")
	HELP.action(main, p2, true)
	check(door.on_porch() and not main.cutscenes.active() and qs.step == 0, "delivery waits for P1 to arrive")
	p1.global_position = door.foot() + Vector3.RIGHT * 5
	check(HELP.action(main, p2, true) == "Ring Walt's bell" and main.cutscenes.active(), "P2 rings for the real handoff scene")
	main.cutscenes._skip = true
	if main.cutscenes.view: main.cutscenes.view.advanced.emit()
	for i in 240:
		if not main.cutscenes.active(): break
		await process_frame
	await frames(4)
	check(qs.step == 1 and qs.cargo == 0 and door.FLAG in c.st().flags and c.st().tomato, "only the door scene consumes the pizza and gives Walt's tomato")
	check(c.step(MIKE).type == "talk_to" and not door.on_porch(), "P1 still has to speak to Mike")
	var before := int(c.st().bucks)
	var pay := int(c.quest_reward(MIKE))
	seat.save = {"bucks": 17, "quests": {"personal": {"step": 2}}}
	main.coop._snapshot()
	session._detect_completions(c)
	c.event("talk_to", "main_st_mike")
	for i in 2:
		main.coop._share()
		session._detect_completions(c)
	check(c.st().bucks == before + pay and seat.save.bucks == 17 + pay, "one payout per rider, including after a second sharing tick")
	check(seat.save.quests == {"personal": {"step": 2}} and seat.save.get("coop_story_log", []).size() == 1 and seat.note.contains("assist"), "the helper keeps personal progress and gets credit")
	var overlay = c.victory()
	check(str(overlay.last.kicker).contains("P2"), "P2 is thanked on the shared victory card")
	overlay.queue.clear()
	if overlay.active(): overlay.dismiss()
	while overlay.active(): await process_frame
	main.lifestyle.director.queue.clear()
	c.close_talk()

func trail():
	set_chapter(TRAIL.QUEST, 0)
	var mission: Node = c.trail_network
	p1.global_position = main.ground(PATH.GREEN[0])
	p2.global_position = p1.global_position + Vector3.RIGHT
	mission._begin_task(mission.current())
	var listen = mission.task
	for i in 5: listen.tick(.016)
	session._build_snapshot(c)
	var goal: Dictionary = session.guidance(p2)
	check(goal.can_help and goal.target != session.summary().target and goal.objective.contains("Dana"), "each pane can lead to a different unheard neighbor")
	p2.global_position = listen.people[1].node.global_position
	seat.disconnected = true
	listen.tick(.016)
	seat.disconnected = false
	p2.global_position.y += 4.0
	listen.tick(.016)
	check(listen.saved.heard.is_empty(), "disconnected and overhead riders cannot collect")
	p2.global_position = listen.people[1].node.global_position
	p1.global_position = listen.people[0].node.global_position
	listen.tick(.016)
	check(listen.saved.heard == [0, 1] and seat.note.contains("Dana"), "P1 and P2 hear separate wishes in one tick")
	p1.global_position = p2.global_position
	listen.tick(.016)
	check(listen.saved.heard == [0, 1], "one neighbor cannot count twice")
	mission._end_task()
	mission._begin_task(mission.current())
	listen = mission.task
	check(listen.saved.heard == [0, 1], "reopening the task keeps both wishes")
	for i in 5: listen.tick(.016)
	for i in [4, 2, 3]:
		p2.global_position = listen.people[i].node.global_position
		listen.tick(.016)
	check(c.st().quests[TRAIL.QUEST].step == 1 and mission.record().listen.heard == 5, "P2 can finish the county half in any order")
	mission._begin_task(mission.current())
	var shuttle = mission.task
	p1.global_position = shuttle.passenger.global_position
	shuttle.tick(.016)
	p2.global_position = main.ground(PATH.SLOW_ZONES[0].at)
	check(HELP.action(main, p2, true) == "Signal slow zone" and HELP.action(main, p2, true) == "", "one signal per zone while P1 drives")
	p1.global_position = p2.global_position
	shuttle.saved.comfort.comfort = 75.0
	shuttle._zones()
	shuttle._zones()
	check(shuttle.saved.comfort.comfort == 75.0 + TRAIL.SLOW_COST, "a smooth entry recovers comfort once")
	p2.global_position = main.ground(PATH.SLOW_ZONES[1].at)
	HELP.action(main, p2, true)
	p1.global_position = p2.global_position
	p1.velocity = Vector3.RIGHT * 12.0
	shuttle._zones()
	p1.velocity = Vector3.ZERO
	check(shuttle.saved.zones.size() == 2 and shuttle.saved.comfort.comfort == 75.0 + TRAIL.SLOW_COST, "a warning cushions a fast entry at the second zone")
	shuttle._arrive()
	mission._begin_task(mission.current())
	var link = mission.task
	p1.global_position = main.ground(PATH.GOLD[0])
	p2.global_position = main.ground(PATH.GOLD[-1])
	link.tick(.016)
	check(link._lit == 0 and mission.task == link, "an idle P2 at the board does not skip the city link")
	for s in link.spots:
		p2.global_position = main.ground(PATH.at(PATH.GOLD, s))
		link.tick(.016)
	check(link._lit == link.spots.size(), "P2 can light all lamp pairs")
	p2.global_position = main.ground(PATH.GOLD[-1])
	link.tick(.016)
	check(c.step(TRAIL.QUEST).type == "talk_to" and mission.task == null, "P2 can finish the ride, P1 owns the final conversation")

func button(device: int, which: int, down: bool):
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = which
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func concert():
	set_chapter("q_steve_concert", 0)
	var life: Node = main.lifestyle
	life.start_story_concert("q_steve_concert")
	var track = life.panel
	button(1, JOY_BUTTON_START, true)
	button(1, JOY_BUTTON_START, false)
	check(life.concert_phase == "ready", "the helper cannot leave the show")
	# Sample two inputs on the live track without playing the soundtrack.
	life.concert_phase = "song"
	track.prelude.phase = "song"
	var buttons: Array = track.LANE_SETS[track.lanes].buttons
	var slot: int = track.slot_for(track.notes[0])
	life.concert_time = track.notes[0].t
	seat.disconnected = true
	button(1, buttons[slot], true)
	button(1, buttons[slot], false)
	seat.disconnected = false
	check(life.hits.is_empty(), "a disconnected pad cannot play as P1")
	button(1, buttons[slot], true)
	check(life.hits == [0] and track.feedback.contains("P2"), "P2 scores on the shared track")
	button(0, buttons[slot], true)
	button(0, buttons[slot], false)
	button(1, buttons[slot], false)
	check(life.hits == [0] and track.combo == 1, "two pads striking the same note score once and keep the combo")
	var index: int = track.notes.find_custom(func(row): return row.has("hold"))
	slot = track.slot_for(track.notes[index])
	life.concert_time = track.notes[index].t
	button(1, buttons[slot], true)
	button(0, buttons[slot], true)
	button(0, buttons[slot], false)
	check(track.held.has(slot), "P1 cannot cut P2's hold short")
	life.concert_time += track.notes[index].hold
	button(1, buttons[slot], false)
	check(life.hits == [0, index], "the helper finishes the hold once")
	life.end_story_concert()
	life.close_panel()

func welcome():
	set_chapter(TOUR.QUEST, 3)
	var m: Node = c.greenville_welcome
	var state: Dictionary = m.progress()
	state.at = TOUR.PHOTO
	state.done = true
	p1.global_position = main.ground(TOUR.STOPS[TOUR.PHOTO].xz)
	m._physics_process(.016)
	var tour = m.tour
	p2.global_position = main.ground(TOUR.STOPS[5].xz)
	p2.mode = "bike"
	check(tour.phase == "mount" and HELP.action(main, p2, true) == "", "P1 mounts Shannon's e-bike")
	tour._mount()
	p2.mode = "walk"
	tour._ride(.016)
	check(state.at == TOUR.PHOTO, "the bags wait for a bike")
	p2.mode = "bike"
	tour._ride(.016)
	check(state.at == 5 and p2.is_ancestor_of(tour.bags_rack), "P2 picks up the welcome bags at City Hall")
	seat.disconnected = true
	tour._ride(.016)
	seat.disconnected = false
	check(state.at == 5 and p1.is_ancestor_of(tour.bags_rack), "P1 keeps the collected bags when P2 disconnects")
	p2.global_position = main.ground(tour._stop(TOUR.LAST).xz)
	tour._ride(.016)
	check(state.at == TOUR.LAST and tour.phase == "stop", "P2 hands the bags to the delegation")
	m._end()

func rescue():
	set_chapter(KITS.QUEST, 1)
	var m: Node = c.room_to_grow
	m._begin_beat(m.current())
	var beat = m.beat
	p1.mode = "cargo_bike"
	p2.mode = "bike"
	beat.saved.loaded = true
	beat.saved.load.aboard = KITS.KITS - 1
	beat._spill(p1)
	p2.global_position = main.ground(beat.spilled[0].xz)
	beat._scoop(p2)
	beat._scoop()
	check(beat.saved.load.aboard == KITS.KITS and beat.saved.load.scooped == 1 and beat.saved.spilled.is_empty(), "the crew rescues a spilled kit once")
	var spot := Vector2(p2.global_position.x, p2.global_position.z)
	beat.families = [{"done": false, "zone_xz": spot, "spot": spot, "parent": null, "ring": null}]
	p2.velocity = Vector3.RIGHT * 12
	HELP.action(main, p2, true)
	check(beat.saved.load.flyers == 0, "racing past cannot deliver a flyer")
	p2.velocity = Vector3.ZERO
	HELP.action(main, p2, true)
	HELP.action(main, p2, true)
	check(beat.saved.load.flyers == 1 and beat.saved.waved == [0], "a slow P2 hands out a single flyer")
	m._end_beat()
