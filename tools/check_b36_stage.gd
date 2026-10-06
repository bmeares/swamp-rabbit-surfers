extends SceneTree
# b36 STAGE: the Steve Eager concert (TD Stage) and its pad input.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b36_stage.gd
# 1. LB (map) during the concert encore triggers the encore and never opens the map; LB outside it still does.
# 3. The TD Stage: built near the player, deck + column collision (no membrane collision), the OSM box cleared,
#    Steve's meeting spot on its lawn, the concert played on its deck in the world, a passing score advances the quest.
# 2. While q_steve_concert is active the map never opens (LB, M, a direct open) and a toast says why.
var failures := 0
var host: Node

func check(ok: bool, label: String):
	print("B36STAGE ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func pad(button: int, pressed: bool):
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)  # the real hardware path: updates Input's action state and reaches _input

func _key(k: int, pressed: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = pressed
	return e

func tap(button: int):
	pad(button, true)
	for i in 3: await process_frame
	pad(button, false)
	for i in 3: await process_frame

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	for i in 10: await process_frame
	var life = host.lifestyle
	# control: with no concert, LB toggles the map (so the test can see a regression)
	host.map.visible = false
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(host.map.visible, "control: LB opens the map in free roam")
	host.map.visible = false
	for i in 3: await process_frame
	host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
	life.start_story_concert("q_steve_concert")
	for i in 3: await process_frame
	var ui = life.panel
	check(ui != null and ui.name == "ConcertTrack", "concert started")
	check(ui.is_in_group("shoulder_capture") and ui.is_capturing_shoulder_input(), "concert track captures the shoulders")
	ui.energy = 100
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(not host.map.visible, "LB during the concert does not open the map")
	check(ui.energy == 0 and ui.encore_until > life.concert_time, "LB during the concert fires the encore")
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(not host.map.visible, "LB again (no energy) still no map")
	check(ui.encore.text.ends_with("LB") or ui.encore.text.ends_with("Space") or ui.encore.text.begins_with("Encore"), "encore prompt: " + ui.encore.text)
	life.end_story_concert()
	life.close_panel()
	for i in 3: await process_frame
	# 2. no map at all while Steve's mission is under way (Bennett), by any path, with a gentle toast
	host.msg = ""
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(not host.map.visible and "Steve" in host.msg, "LB with Steve's mission active: no map, toast '%s'" % host.msg)
	host.msg = ""
	Input.parse_input_event(_key(KEY_M, true)); for i in 3: await process_frame
	Input.parse_input_event(_key(KEY_M, false)); for i in 3: await process_frame
	check(not host.map.visible and "Steve" in host.msg, "M key with Steve's mission active: no map")
	host.map.visible = true  # the pause menu's Mission map / a minimap tap set it directly
	await process_frame
	check(not host.map.visible, "direct map open (pause menu / minimap) is refused during the mission")
	host.save.quests.erase("q_steve_concert")
	await tap(JOY_BUTTON_LEFT_SHOULDER)
	check(host.map.visible, "mission finished: LB opens the map again")
	host.map.visible = false
	await stage_phase()
	print("B36STAGE COMPLETE failures=", failures)
	host.queue_free()
	await process_frame
	quit(1 if failures else 0)

func ray(x: float, z: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -20, z))
	var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
	return {"y": hit.position.y, "name": str(hit.collider.name), "path": str(hit.collider.get_path())} if hit else {}

func stage_phase():
	var stage = host.get_node_or_null("TdStage")
	check(stage != null and stage.is_in_group("td_stage") and stage.is_in_group("map_blockers"), "TdStage spawned by main.gd")
	if stage == null: return
	var meet: Vector2 = stage.meeting_xz()
	var places: Dictionary = host.content.story_places
	var fs: Array = places.festival_stage.xz
	check(Vector2(fs[0], fs[1]).distance_to(meet) < 0.1, "story_places festival_stage = the TD Stage meeting spot %s" % meet)
	await host.teleport(host.ground(meet))
	var w = host.get_node("World")
	var t0 := Time.get_ticks_msec()
	while (not stage.built or w.ring_progress(meet, 120.0, true) < 0.98) and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	for i in 60: await process_frame
	for i in 4: await physics_frame
	check(stage.built, "the stage builds when the player is near")
	var dc: Vector2 = stage._deck_center()
	var h := ray(dc.x, dc.y)
	check(not h.is_empty() and h.name == "TD_Stage_deck_collision" and absf(h.y - stage.deck_y) < 0.05, "a ray from over the canopy lands on the deck (no membrane collision): %s deck_y=%.2f" % [h, stage.deck_y])
	var hd := ray(-76.0, -171.0)  # inside the OSM footprint, off the deck
	check(hd.is_empty() or not hd.path.contains("tile_") or hd.y < stage.base_y + 1.5, "the OSM footprint box is gone (no building collider): %s" % [hd])
	var cols = stage.get_node_or_null("TD_Stage_columns_collision")
	check(cols != null and cols.get_child_count() == 8, "8 column colliders")
	var sm: Vector3 = host.content.story_meeting("steve_eager")
	check(Vector2(sm.x, sm.z).distance_to(meet) < 6.0, "Steve's meeting point is on the TD Stage lawn: %s" % sm)
	print("B36STAGE info meet=", meet, " story_meeting=", sm, " deck_y=", stage.deck_y, " base_y=", stage.base_y)
	var life = host.lifestyle
	var p = host.me()
	host.save.quests = {"q_steve_concert": {"step": 0, "n": 0}}
	p.global_position = sm + Vector3.UP * 0.1
	for i in 3: await process_frame
	check(life.civic_target(p) == "q_steve_concert", "standing by Steve on the lawn offers the concert")
	life.start_story_concert("q_steve_concert")
	for i in 5: await process_frame
	var set = life.outdoor_stage
	check(set != null and set.stage == stage, "the concert set is on the TD Stage")
	check(w.visible and w.process_mode != Node.PROCESS_MODE_DISABLED, "the World stays shown and streaming during the show")
	check(Vector2(p.global_position.x, p.global_position.z).distance_to(dc) < 3.0 and absf(p.global_position.y - stage.deck_y) < 0.4, "the player performs on the deck: %s" % p.global_position)
	check(stage.showing and set.camera.current, "show lights on, the lawn camera current")
	check(set.audience.size() == 22 and set.get_node_or_null("SteveOnStage") != null, "Steve on stage and a lawn crowd")
	var lawn_ok := true
	for a in set.audience:
		if absf(a.global_position.y - stage.lawn_y(Vector2(a.global_position.x, a.global_position.z))) > 0.2: lawn_ok = false
	check(lawn_ok, "the audience stands on the lawn")
	for i in 30: await process_frame
	life.panel.set_process(false)
	life.hits = range(ceili(life.panel.notes.size() * .4))
	life.finish_story_concert()
	for i in 3: await process_frame
	check(int(host.save.quests.q_steve_concert.step) == 1, "a passing show advances to 'talk to Steve'")
	check(not stage.showing and p.global_position.distance_to(sm) < 2.0, "after the show: lights back to normal, the player back on the lawn")
	life.close_panel()
