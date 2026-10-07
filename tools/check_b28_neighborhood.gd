extends SceneTree
# b39: Cleanville is Tina's and the Reedy Relay is Mary's (CAST, invented givers removed);
# both now open after the giver's chapter, so the fixture completes the chapters through q_tima_daycare.
var failures := 0
var assertions := 0
var host: Node
func check(ok: bool, text: String):
	assertions += 1
	print("B28_NEIGHBOR ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	host.lifestyle.director.set_process(false)
	host.lifestyle.director.queue.clear()
	if host.lifestyle.director.panel: host.lifestyle.director.finish(false)
	host.SAVE = "user://b28_neighborhood_fixture.json"
	host.save.free_play = false
	host.save.story_completed = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
	host.save.done = host.save.story_completed.duplicate()
	host.save.owned = ["bike"]
	host.save.quests = {}
	host.save.cleanville_stops = {}
	host.save.world_mission_routes = {}
	host.econ[1] = host.save
	var world = host.world_missions
	var content = host.content
	var player = host.me()
	player.set_physics_process(false)
	content.set_physics_process(false)
	world.set_process(false)
	content.zones_enabled = false
	content.spawn_npcs()
	if "--render" in OS.get_cmdline_user_args() or "--render-only" in OS.get_cmdline_user_args():
		root.size = Vector2i(1280, 720)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var clean_wallet := int(host.save.bucks)
	var clean: Dictionary = content.data.quests.q_world_cleanville
	content.start_quest(clean.id)
	for stop in 3:
		check(int(host.save.quests[clean.id].get("cleanup_count", 0)) == 0, "new cleanup stop starts empty")
		player.mode = "walk"
		player.global_position = world._place(clean.steps[stop].place)
		world.cleanup_game.sync()
		check(world.cleanup_game.pieces.size() == clean.steps[stop].litter.size(), "visible litter matches stop")
		var piece_instance: int = world.cleanup_game.pieces[0].get_instance_id()
		var bag_instance: int = world.cleanup_game.bag.get_instance_id()
		world.cleanup_game.sync(1.1)
		check(world.cleanup_game.pieces[0].get_instance_id() == piece_instance and world.cleanup_game.bag.get_instance_id() == bag_instance, "bounded support refresh keeps litter and carried bag stable")
		if stop == 0 and ("--render" in OS.get_cmdline_user_args() or "--render-only" in OS.get_cmdline_user_args()):
			var cam := Camera3D.new()
			host.add_child(cam)
			cam.global_position = player.global_position + Vector3(7, 6, 8)
			cam.look_at(player.global_position + Vector3(0, 0.4, 0))
			cam.current = true
			for frame in 15: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/home/bmeares/projects/swamp-rabbit-surfers/build/b28-qa/cleanville-render.png")
			cam.queue_free()

		for piece in clean.steps[stop].litter.size():
			player.global_position = world.cleanup_game.target(clean.id)
			world.use_step(clean.id)
		check(host.save.cleanville_stops.get(clean.steps[stop].place, false), "cleaner stop persists")
	check(int(host.save.quests[clean.id].step) == 3, "all twelve physical pickups reach return conversation")
	var encoded: Dictionary = JSON.parse_string(JSON.stringify(host.save))
	check(encoded.cleanville_stops.size() == 3, "cleaned scene survives save serialization")
	clean_wallet = int(host.save.bucks)
	content.event("talk_to", clean.steps[-1].npc)
	check(int(host.save.bucks) == clean_wallet + 450 and "perk_trail_flask" in host.save.owned, "cleanup pays exactly 450 and awards useful permanent flask")
	content.event("talk_to", clean.steps[-1].npc)
	check(int(host.save.bucks) == clean_wallet + 450, "repeated cleanup talk cannot pay twice")
	var relay_wallet := int(host.save.bucks)
	var relay: Dictionary = content.data.quests.q_world_reedy_relay
	content.start_quest(relay.id)
	player.mode = "bike"
	player.global_position = world._place(relay.steps[0].place)
	world._open_activity(relay.id, 0)
	world._start_route()
	var elapsed := 0.0
	var wet_samples := 0
	var map_world = host.get_node("World")
	check(root.get_node("Interact")._bind(), "interaction world binding succeeds for course audit")
	check(not root.get_node("Interact").swim._segs.is_empty(), "river segments initialized for course audit")
	if "--probe-route" in OS.get_cmdline_user_args():
		var candidates := {
			"east_loop": [Vector2(-1069.8,-721.5),Vector2(-1060,-791),Vector2(-1014,-780),Vector2(-975,-758),Vector2(-983,-705),Vector2(-1040,-716),Vector2(-1069.8,-721.5)],
			"welcome_triangle": [Vector2(-1069.8,-721.5),Vector2(-1065,-757),Vector2(-1060,-791),Vector2(-1037,-785.5),Vector2(-1014,-780),Vector2(-1042,-750),Vector2(-1069.8,-721.5)],
			"north_loop": [Vector2(-1069.8,-721.5),Vector2(-1060,-791),Vector2(-1014,-780),Vector2(-1003.9,-662.8),Vector2(-1147.6,-629.9),Vector2(-1108,-676),Vector2(-1069.8,-721.5)]}
		for candidate in candidates:
			var points: Array = candidates[candidate]
			var water := 0
			var blocked := 0
			var length := 0.0
			for leg in range(1, points.size()):
				var a: Vector2 = points[leg - 1]
				var b: Vector2 = points[leg]
				length += a.distance_to(b)
				var wet := 0
				for sample in range(ceili(a.distance_to(b)) + 1):
					var xz := a.lerp(b, float(sample) / maxf(1, ceili(a.distance_to(b))))
					if map_world._wet_at(xz) and not is_finite(map_world.deck_y(xz)): wet += 1
					if not map_world._poly_at(xz).is_empty(): blocked += 1
				water += wet
				print("B28_CANDIDATE_LEG ", candidate, " ", leg, " wet=", wet)
			print("B28_CANDIDATE ", candidate, " length=", length, " wet=", water, " building_samples=", blocked)
		quit(0)
		return
	var wet_seen := {}
	for stop in relay.steps[0].checkpoints:
		var dest: Vector3 = world._place(stop.place)
		while player.global_position.distance_to(dest) > 0.35:
			player.global_position = player.global_position.move_toward(dest, 0.4)
			var xz := Vector2(player.global_position.x, player.global_position.z)
			if map_world._wet_at(xz) and not is_finite(map_world.deck_y(xz)):
				wet_samples += 1
				if not wet_seen.has(stop.place):
					wet_seen[stop.place] = true
					print("B28_NEIGHBOR WATER_LEG ", stop.place, " at=", xz)
			world._tick_route(relay.id, 0.1)
			elapsed += 0.1
		for frame in 12: world._tick_route(relay.id, 0.1)
	print("B28_NEIGHBOR UNSUPPORTED_WATER_SAMPLES ", wet_samples)
	check(wet_samples == 0, "directed circuit follows dry ground or supported bridge decks")
	check(int(host.save.quests[relay.id].step) == 1, "six-checkpoint timed loop advances at steady four metres per second")
	var record: Dictionary = host.save.world_mission_routes[relay.id + ":0"]
	check(record.passed and record.best_seconds < 240, "generous Bronze threshold fits authored circuit")
	print("B28_NEIGHBOR COURSE_SECONDS ", elapsed, " recorded=", record)
	var trial = load("res://content/mission_time_trial.gd")
	var failed: Dictionary = trial.result(relay.steps[0], 241.0, record)
	check(not failed.passed and failed.best_seconds == record.best_seconds, "slow retry preserves best")
	var gold: Dictionary = trial.result(relay.steps[0], 54.0, failed)
	check(gold.medal == "Gold" and gold.best_seconds == 54.0, "optional medals improve personal best")
	relay_wallet = int(host.save.bucks)
	content.event("talk_to", relay.steps[-1].npc)
	check(int(host.save.bucks) == relay_wallet + 500 and "perk_bwg_bearings" in host.save.owned, "relay pays exactly 500 and awards permanent bearings")
	content.event("talk_to", relay.steps[-1].npc)
	check(int(host.save.bucks) == relay_wallet + 500, "repeated relay talk cannot pay twice")
	host.save.owned.erase("perk_trail_flask")
	host.save.owned.erase("perk_bwg_bearings")
	world._repair_keepsakes()
	check(int(host.save.bucks) == relay_wallet + 500 and "perk_trail_flask" in host.save.owned and "perk_bwg_bearings" in host.save.owned, "completed-save entitlement repair never repeats cash")
	# Completed practice uses a separate state and cannot replay story advancement.
	host.save.quests.erase(relay.id)
	if relay.id not in host.save.story_completed: host.save.story_completed.append(relay.id)
	player.global_position = world._place(relay.steps[0].place)
	var before := int(host.save.bucks)
	world._open_activity(relay.id, 0, true)
	world._start_route()
	check(world.step_running(relay.id) and not host.save.quests.has(relay.id), "completed trial practice starts with isolated state")
	check(world.tracked_marks().size() == 1 and world.tracked_text().contains("Practice"), "practice has visible next checkpoint and timer")
	for stop in relay.steps[0].checkpoints:
		var dest: Vector3 = world._place(stop.place)
		while player.global_position.distance_to(dest) > 0.35:
			player.global_position = player.global_position.move_toward(dest, 0.4)
			world._tick_route(relay.id, 0.1)
		for frame in 12: world._tick_route(relay.id, 0.1)
	check(world.trial_practice.is_empty() and not host.save.quests.has(relay.id) and int(host.save.bucks) == before, "completed practice updates records without duplicate story reward")
	player.global_position = world._place(relay.steps[0].place)
	world._open_activity(relay.id, 0, true)
	world._start_route()
	world.retry_trial(relay.id)
	check(world.trial_practice.is_empty() and int(host.save.bucks) == before, "practice retry never touches money")
	if "--footing" in OS.get_cmdline_user_args():
		var sites: Array = ["story:world_cleanville_desk", "story:world_cleanville_picnic", "story:world_cleanville_play", "story:world_cleanville_finish", "story:world_fluor_coach"]
		for stop in relay.steps[0].checkpoints: sites.append(stop.place)
		for site in sites:
			var at: Vector3 = world._place(site)
			var xz := Vector2(at.x, at.z)
			map_world.terrain.stream(xz)
			map_world.stream([xz], -1.0)
			player.global_position = at + Vector3.UP * 0.1
			map_world.terrain.cam.global_position = at + Vector3.UP
			for frame in 30:
				map_world.update_colliders([player.global_position])
				await physics_frame
			var space: PhysicsDirectSpaceState3D = map_world.get_world_3d().direct_space_state
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 8, at - Vector3.UP * 4, 1)
			ray.exclude = [player.get_rid()]
			var hit := preload("res://world/ground_ray.gd").intersect(space, ray)
			check(not hit.is_empty(), "streamed physical support " + site)
			if not hit.is_empty():
				var capsule := CapsuleShape3D.new()
				capsule.radius = 0.36
				capsule.height = 1.8
				var shape := PhysicsShapeQueryParameters3D.new()
				shape.shape = capsule
				shape.collision_mask = 1
				shape.exclude = [player.get_rid()]
				shape.transform.origin = hit.position + Vector3.UP
				check(absf(hit.position.y - at.y) < 0.6 and hit.normal.y > 0.55 and space.intersect_shape(shape, 1).is_empty(), "walkable support and capsule clearance " + site)
	world.cleanup_game.clear()
	print("B28_NEIGHBOR COMPLETE assertions=", assertions, " failures=", failures)
	quit(int(failures > 0))
