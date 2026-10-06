# Run with isolated XDG_DATA_HOME / XDG_CONFIG_HOME. Exercises actual native
# content/UI plus puzzle rules and route continuity; never touch a player's save.
extends SceneTree
var host: Node
var failures := 0
var module
var content
var player
var life

func check(ok: bool, label: String):
	print("WORLD_MISSIONS ", "PASS " if ok else "FAIL ", label)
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
	host.save.tracked_world_mission = q.id
	var sp: Dictionary = q.steps[index]
	player.mode = sp.get("allowed_modes", [sp.get("mode", "walk")])[0]
	if sp.has("place"): player.position = content.place(sp.place)

func run():
	var wm = load("res://content/world_missions.gd")
	check(wm != null, "module parses with native autoloads")
	if wm == null: quit(1); return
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
	life = host.lifestyle
	module = host.world_missions
	player = host.me()
	player.set_physics_process(false)
	content.set_physics_process(false)
	module.set_process(false)
	content.zones_enabled = false
	life.director.set_process(false)
	check(module.missions().size() == 6, "six branch missions loaded")
	for q in module.missions():
		check(content.quest_reachable(q), "reachable quest " + q.id)
		check(module.available(q), "available after Mike: " + q.id)
		for sp in q.steps:
			if sp.get("activity") == "plan":
				var solutions := 0
				for mask in 1 << sp.items.size():
					var selection: Array = []
					for i in sp.items.size():
						if mask & (1 << i): selection.append(i)
					if wm.plan_valid(sp, selection): solutions += 1
				check(solutions > 0 and not wm.plan_valid(sp, []), "planner has feasible nonempty solution: " + sp.label)
			if sp.get("activity") == "stencil":
				var cells: Array = sp.target.duplicate()
				for i in sp.scramble: cells = wm.stencil_press(cells, i)
				check(not wm.stencil_matches(cells, sp.target), "stencil starts unsolved: " + sp.label)
				for i in wm.stencil_solution(cells, sp.target): cells = wm.stencil_press(cells, i)
				check(wm.stencil_matches(cells, sp.target), "stencil hint solver reaches target: " + sp.label)
	content.spawn_npcs()
	await process_frame
	for q in module.missions():
		check(content.npcs.has(q.giver), "all-day fictional character spawned: " + q.giver)
		if content.npcs.has(q.giver):
			var at: Vector3 = content.npcs[q.giver].position
			check(at.is_finite() and content._dry(at), "NPC has finite dry meeting point: " + q.giver)
	# Cheap geometry scan first, including suggestions for authored site adjustments.
	var world = host.get_node("World")
	for id in content.story_places:
		if not id.begins_with("world_"): continue
		var resolved = content.place("story:" + id)
		if not resolved is Vector3:
			check(false, "destination inside playable focus: " + id)
			continue
		var at: Vector3 = resolved
		var point := Vector2(at.x, at.z)
		var dry: bool = content._dry(at)
		var building: bool = not world._poly_at(point).is_empty()
		var safe: Vector2 = host._travel_open_xz(point)
		print("WORLD_SITE ", id, " at=", at, " dry=", dry, " building=", building, " suggested=", safe)
		check(at.is_finite() and dry and not building, "outdoor destination: " + id)
		if "--check-footing" in OS.get_cmdline_user_args():
			player.position = at + Vector3.UP * 0.15
			world.terrain.cam.global_position = at + Vector3.UP
			for frame in 35: await physics_frame
			var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 8.0, at - Vector3.UP * 4.0, 1)
			ray.exclude = [player.get_rid()]
			var hit: Dictionary = preload("res://world/ground_ray.gd").intersect(space, ray)
			if hit.is_empty():
				check(false, "physical support exists: " + id)
				continue
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.36
			capsule.height = 1.8
			var shape := PhysicsShapeQueryParameters3D.new()
			shape.shape = capsule
			shape.collision_mask = 1
			shape.exclude = [player.get_rid()]
			shape.transform.origin = hit.position + Vector3.UP * 1.0
			var clear: bool = space.intersect_shape(shape, 1).is_empty()
			print("WORLD_FOOTING ", id, " destination=", at, " support=", hit.position, " normal=", hit.normal, " clear=", clear)
			check(absf(hit.position.y - at.y) < 0.6 and hit.normal.y > 0.55 and clear, "walkable physical footing matches: " + id)
	if "--sites-only" in OS.get_cmdline_user_args():
		print("WORLD_MISSIONS COMPLETE failures=", failures)
		host.queue_free(); await process_frame; quit(int(failures > 0)); return
	var q: Dictionary = content.data.quests.q_world_unity_welcome
	module.track(q.id, false)
	check(not host.save.quests.has(q.id), "board tracking does not accept remotely")
	check(module.tracked_marks()[0].position.distance_to(content.npcs[q.giver].position) < 0.1, "available mission guides to actual NPC")
	at_step(q, 0)
	check(module.use_step(q.id), "custom civic activity opens at its physical marker")
	check(module.submit_button.disabled, "planner cannot submit an incomplete load")
	for i in [0, 1, 2]: module.activity_buttons[i].pressed.emit()
	check(not module.submit_button.disabled, "valid load enables planner submit")
	module.submit_button.pressed.emit()
	check(int(host.save.quests[q.id].step) == 1, "planner advances exactly one quest step")
	module._submit_plan()
	check(int(host.save.quests[q.id].step) == 1, "stale planner callback cannot advance again")
	q = content.data.quests.q_world_west_end_print
	at_step(q, 2)
	module.use_step(q.id)
	check(module.submit_button.disabled, "stencil cannot submit an unmatched proof")
	for i in wm.stencil_solution(module.session.cells, module.session.spec.target): module.activity_buttons[i].pressed.emit()
	check(not module.submit_button.disabled, "stencil becomes completable after real switch presses")
	module.submit_button.pressed.emit()
	check(int(host.save.quests[q.id].step) == 3, "stencil advances once")
	# Echo wrong notes, untimed entry, all phrases, and completion cancellation.
	q = content.data.quests.q_world_furman_echoes
	at_step(q, 1)
	module.use_step(q.id)
	await process_frame
	module.playback_serial += 1
	module.session.playing = false
	module._echo_input(1)
	check(module.session.input.is_empty() and int(module.session.round) == 0, "incorrect echo restarts current phrase")
	for phrase in q.steps[1].rounds:
		module.session.playing = false
		for note in phrase: module._echo_input(int(note))
		module.playback_serial += 1
	check(not module.submit_button.disabled, "all three echo phrases required")
	module._submit_echo()
	check(int(host.save.quests[q.id].step) == 2, "echo saves the melody exactly once")
	await process_frame
	# A walking circuit must collect every stop after real movement and a dwell.
	q = content.data.quests.q_world_cleveland_pollinators
	at_step(q, 0)
	module.use_step(q.id)
	module._start_route()
	var initial: Vector3 = player.position
	var first: Vector3 = content.place(q.steps[0].checkpoints[0].place)
	player.position = first
	module._tick_route(q.id, 0.1)
	check(host.save.quests[q.id].world_route.recovering, "teleport cannot complete a route leg")
	player.position = initial
	module._last_position = initial
	module._tick_route(q.id, 0.1)
	check(not host.save.quests[q.id].world_route.recovering, "previous stop resumes interrupted leg")
	var serialized := JSON.stringify(host.save.quests[q.id])
	host.save.quests[q.id] = JSON.parse_string(serialized)
	check(module.step_running(q.id), "route phase survives save serialization")
	for stop in q.steps[0].checkpoints:
		var dest: Vector3 = content.place(stop.place)
		while Vector2(player.position.x - dest.x, player.position.z - dest.z).length() > 0.05:
			player.position = player.position.move_toward(dest, 0.8)
			module._tick_route(q.id, 0.1)
		for tick in 17: module._tick_route(q.id, 0.1)
	check(int(host.save.quests[q.id].step) == 1, "all ordered walking checkpoints and stops advance circuit")
	check(host.save.world_mission_routes.has(q.id + ":0"), "completed route record persists")
	# Completion, relationship, collection deduplication and free practice.
	q = content.data.quests.q_world_unity_welcome
	at_step(q, q.steps.size() - 1)
	var bucks_before: int = host.save.bucks
	content.event("talk_to", q.giver)
	check(module.completed(q.id) and host.save.bucks == bucks_before + int(q.reward_bucks), "full mission gives its one-time reward")
	check(int(host.save.friendships.get(q.giver, 0)) == 1 and q.souvenir.id in host.save.world_souvenirs, "completion grows friendship and stores keepsake")
	check(module.tracked_id().is_empty(), "completed selection returns main-story guidance")
	var bucks_after: int = host.save.bucks
	module.record_completion(q)
	module.record_completion(q)
	check(host.save.world_souvenirs.count(q.souvenir.id) == 1, "keepsake receipt is idempotent")
	module._open_activity(q.id, 0, true)
	for i in [0, 1, 2]: module.activity_buttons[i].pressed.emit()
	module.submit_button.pressed.emit()
	check(host.save.bucks == bucks_after and int(host.save.friendships[q.giver]) == 1 and not host.save.quests.has(q.id), "practice cannot mint currency, friendship, or another quest")
	clean_panels()
	content.start_quest(q.id)
	check(not host.save.quests.has(q.id), "finished branch cannot be restarted for payouts")
	host.save.free_play = true
	module.open_board()
	check(life.panel.detail.contains("Story save") and module.tracked_marks().is_empty(), "Free Play board clearly explains Story requirement")
	clean_panels()
	print("WORLD_MISSIONS COMPLETE failures=", failures)
	host.queue_free()
	await process_frame
	quit(int(failures > 0))
