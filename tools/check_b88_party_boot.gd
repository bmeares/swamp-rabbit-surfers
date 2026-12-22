extends SceneTree
# A real retained-World lifecycle, with isolated save bytes and live menu widgets.
var host: Node
var failures := 0
var checks := 0
var timings := {}

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func check(ok: bool, label: String, detail: Variant = ""):
	checks += 1
	if not ok: failures += 1
	print("B88_PARTY_BOOT ", "PASS " if ok else "FAIL ", label, " " + str(detail) if not ok else "")
func labels(node: Node) -> Array:
	var result := []
	if node is Label or node is Button: result.append(node.text)
	for child in node.get_children(): result.append_array(labels(child))
	return result
func session_bytes() -> Dictionary:
	var result := {}
	for file in DirAccess.get_files_at("user://"):
		if file == "save.json" or file == "slots.json" or file.begins_with("slot_"):
			result[file] = FileAccess.get_file_as_bytes("user://" + file)
	return result

func run():
	var profile := ProjectSettings.globalize_path("user://")
	if not (profile.begins_with("/tmp/") or "/build/" in profile): printerr("isolated XDG_DATA_HOME required"); quit(2); return
	load("res://world/env.gd").save_quality("Ultra")
	var ground_lobby := "--lobby-ground" in OS.get_cmdline_user_args()
	if ground_lobby:
		# The isolated user dir can exercise the real tile-signature path even
		# with DummyRenderer. No generated arrays leave this test directory.
		OS.set_environment("SRS_TILE_CACHE", "1")
		# Exercise the native lobby branch under the headless test renderer. All
		# preparation, Main lifecycle and World handoff remain production code.
		var fixture := GDScript.new()
		fixture.source_code = "extends \"res://main.gd\"\nfunc _party_seed_applicable(quality: String) -> bool: return quality == \"Ultra\"\n"
		if fixture.reload() != OK: quit(2); return
		host = fixture.new(); host.name = "Main"
	else: host = load("res://main.tscn").instantiate()
	root.add_child(host); current_scene = host; await frames()
	host.SAVE = "user://slot_3.json"
	host.save = {"bucks":917,"owned":["bike"],"found":["story_marker"],"quests":{},"done":[],"free_play":false,"time":{"hour":10.5,"season":"spring","day":8,"frozen":false}}
	host.econ = {1:host.save.duplicate(true)}
	FileAccess.open(host.SAVE,FileAccess.WRITE).store_string(JSON.stringify(host.save))
	FileAccess.open(host.SLOT_INDEX,FileAccess.WRITE).store_string("{\"active\":3}")
	var before := session_bytes()
	var context: Dictionary = host.save.duplicate(true)
	host.begin_party()
	check(not host.has_node("World") and is_instance_valid(host.party.panel),"cold staging remains instant and world-free")
	var prepared_terrain: WeakRef
	if ground_lobby:
		var deadline := Time.get_ticks_msec() + 15000
		while host._party_ground_preparation == null and Time.get_ticks_msec() < deadline: await process_frame
		check(host._party_ground_preparation != null and paused, "paused native-eligible lobby starts its real ground worker")
		if host._party_ground_preparation == null: host.free(); quit(1); return
		while not host._party_ground_preparation.ready() and Time.get_ticks_msec() < deadline: await process_frame
		check(host._party_ground_preparation.ready(), "background terrain completes before the normal launch handoff")
		# The worker retains exactly one unattached terrain instance. Main must
		# adopt that object, not accidentally repeat grading or retain a clone.
		prepared_terrain = weakref(host._party_ground_preparation._result.get("terrain"))
	var start := Time.get_ticks_msec()
	var started: bool = await host.launch_party("soccer","unity",{"format":"practice"})
	timings.party_to_countdown_ms = Time.get_ticks_msec() - start
	await frames(5)
	check(started and host.me() != null and host.party.engaged(),"actual first match reaches countdown")
	if not started: quit(1); return
	var world: Node = host.get_node("World")
	if ground_lobby:
		check(prepared_terrain != null and world.terrain == prepared_terrain.get_ref() and host._party_ground_preparation == null and world._prepared_party_ground.is_empty(), "actual Main consumes the prepared terrain exactly once")
		check(world.cache_stats.get("signature", {}).get("prepared", false) and world._cache_dir != "", "actual Main uses the background hashes before consuming the ground handoff")
		print("B88_PARTY_BOOT_SIGNATURE ", JSON.stringify(world.cache_stats.get("signature", {})))
		await frames(3)
		check(not process_frame.is_connected(host._party_lobby_frame), "World readiness disconnects the temporary paused-lobby callback")
	check(not host._exploration_ready and host.content == null and host.lifestyle == null and host.world_missions == null and host.wildlife == null and host.zoo == null and host.airport == null,"Party defers Story simulations")
	check(host.map == null and not host.has_node("MapLayer"),"Party defers the exploration map while keeping the event HUD")
	check(host.has_node("District") and host.has_node("TdStage") and host.has_node("UnitySign") and world.terrain != null,"city terrain and landmark systems remain present")
	host.menus.open_pause(); await frames(2)
	var pause_labels := labels(host.menus)
	check("Party lobby" in pause_labels and "World Missions" not in pause_labels and "Actions" not in pause_labels and "Mission help" not in pause_labels,"Party pause exposes match actions instead of Story activities")
	# b93: the per-kind lines come from the soccer descriptor (its HUD hint words and its help paragraph).
	var soccer: Dictionary=load("res://party/game_kinds.gd").of("soccer")
	check(pause_labels.any(func(text): return str(soccer.help) in text and ": Kick" in text and ": Dive" in text and "power shot" in text),"pause controls describe the active match")
	host.menus.close_pause()
	await frames(2)
	var interactions: Node = root.get_node("Interact")
	# Interact is normally inert in headless checks; exercise its real binding
	# and sampling path explicitly, then restore the normal fixture setting.
	interactions.enabled = true
	interactions._field_dt = 0.0
	var field_time: float = interactions.field.t
	interactions._physics_process_body(1.0 / 60.0)
	check(is_equal_approx(interactions.field.t,field_time),"Party foliage skips alternate 60 Hz samples")
	interactions._physics_process_body(1.0 / 60.0)
	check(is_equal_approx(interactions.field.t,field_time + 1.0 / 30.0),"Party foliage preserves accumulated simulation time")
	interactions.enabled = false
	host.save_time(); host.to_title(); await frames(4)
	check(not host.party_session and host.save == context and session_bytes() == before,"Party exit restores the active Story save without writing slots")
	check(host.get_node("World") == world and not host._exploration_ready,"title retains city without eagerly creating Story systems")
	start = Time.get_ticks_msec()
	await host.begin(false); await frames(6)
	timings.retained_world_story_ms = Time.get_ticks_msec() - start
	check(host.me() != null and host._exploration_ready and host.content != null and host.lifestyle != null and host.world_missions != null,"Story initializes on the retained Party world")
	check(host.has_node("Home") and host.has_node("ExploreSecrets") and host.wildlife != null and host.zoo != null and host.airport != null and is_instance_valid(host.trishaw.lady),"exploration restores home, secrets, animals, aircraft and passenger")
	check(host.map != null and host.has_node("MapLayer") and not host.map.pins.is_empty(),"Story restores the full exploration map and location index")
	check(host.content.npcs.has("ty_houck") and host.content.npcs.has("calin_owens") and host.content.community_ride != null,"new Community Ride NPCs and quest are available after Party")
	var original_content: Node = host.content
	var original_passenger: Node = host.trishaw.lady
	var child_count: int = host.get_child_count()
	await host._start_exploration(true)
	check(host.get_child_count() == child_count and host.content == original_content and host.trishaw.lady == original_passenger,"repeat Story preparation is idempotent")
	host.menus.open_pause(); await frames(2)
	pause_labels = labels(host.menus)
	check("World Missions" in pause_labels and "Actions" in pause_labels and "Party lobby" not in pause_labels,"Story pause restores its useful mission controls")
	host.menus.close_pause()
	var rider: Node3D = host.me()
	var before_round: Vector3 = rider.global_position
	check(host.party.start_round("soccer","unity",{"format":"practice"}),"Story can enter a Party round")
	await frames(5); host.party.stop_round(); await frames(3)
	check(host.content == original_content and rider.global_position.distance_to(before_round) < 2.0 and not rider.party_locked,"Story rider and systems recover after an in-world Party round")
	host.save.bucks = 918; host.save_time()
	var restored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	check(int(restored.bucks) == 918 and not restored.free_play,"ordinary Story persistence still works")
	print("B88_PARTY_BOOT_TIMINGS ",JSON.stringify(timings))
	print("B88_PARTY_BOOT_RESULT checks=",checks," failures=",failures)
	host.free(); await frames(2); quit(int(failures > 0))
