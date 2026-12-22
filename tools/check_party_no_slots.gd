extends SceneTree
# Isolated full-session check: tools/run_check.sh check_party_no_slots
# Only fixtures in the runner's temporary user:// are written.
var fails := 0
var host: Node
var entry_context := {}

func _initialize(): call_deferred("run")

func ok(condition: bool, label: String):
	print("PARTY_NO_SLOTS ", "PASS " if condition else "FAIL ", label)
	if not condition: fails += 1

func frames(count := 3):
	for i in count: await process_frame

func session_files() -> Dictionary:
	var result := {}
	for name in DirAccess.get_files_at("user://"):
		if name == "save.json" or name == "slots.json" or name.begins_with("slot_"):
			result[name] = FileAccess.get_file_as_bytes("user://" + name)
	return result

func choose_party() -> bool:
	host.menus.show_friends()
	await frames()
	var button: Button = host.menus.title_ui.find_child("Competitive", true, false)
	ok(button != null, "title exposes Party Mode")
	if button == null: return false
	entry_context = {"path": host.SAVE, "save": host.save.duplicate(true), "econ": host.econ.duplicate(true), "time": host.env.state() if host.env else {}}
	button.pressed.emit()
	ok(host.party_session and not host.begin_pending, "Party opens staging immediately without loading or a save picker")
	ok(is_instance_valid(host.party.panel), "staging is available before a player spawns")
	var started: bool = await host.launch_party("soccer","unity",{}) # b93: was the unreachable ring "race"
	await frames(5)
	ok(started and not host.begin_pending and host.me() != null, "staged match loads and starts")
	if host.begin_pending or host.me() == null: return false
	ok(host.menus.title_ui == null and host.party.engaged(), "launch proceeds directly to the selected match")
	return true

func return_to_title():
	# Close the lobby before quitting, matching the pause-menu return flow.
	if is_instance_valid(host.party.panel): host.party._close_menu()
	host.to_title()
	if not entry_context.econ.is_empty() and host.econ != entry_context.econ:
		print("PARTY_NO_SLOTS ECON immediate expected=", entry_context.econ, " actual=", host.econ)
	await frames()
	ok(not host.party_session and host.menus.title_ui != null, "return restores the normal title context")

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await frames()
	var fresh_files := session_files()
	var saved_context: Dictionary=host.save.duplicate(true)
	host.begin_party()
	ok(not host.has_node("World") and not host.begin_pending and is_instance_valid(host.party.panel), "cold Party staging needs no world construction")
	host.cancel_party_setup()
	ok(not host.party_session and host.save==saved_context and session_files()==fresh_files, "canceling cold setup restores context without touching saves")
	if not await choose_party(): quit(1); return
	host.save_time()
	ok(host.free_play() and not host.save.has("new_slot"), "Party has a fresh playable session without story setup")
	var archive: Dictionary = host.save.get("info_cards", {}).duplicate(true)
	host.get_node("InfoCards").remember("event:test", "Ice on Main", "Mid-round calendar change")
	ok(host.save.get("info_cards", {}) == archive, "Party event notices cannot write a personal Scrapbook")
	await return_to_title()
	ok(session_files() == fresh_files, "fresh Party creates no game save or slot index")

	# Every slot is occupied, including an active story save with mission progress.
	var original := {"bucks": 917, "owned": ["bike"], "found": ["story_marker"], "flags": [], "done": [], "tips": [], "quests": {"q_mike_pizza": {"step": 0, "n": 0.0, "v": 36, "tier": 0}}, "appearance": {"outfit": "cycling"}, "free_play": false, "time": {"hour": 10.5, "season": "spring", "day": 8},
		# A complete district block, as every save since 2.14 carries: District.state() fills a missing one in place on
		# its first read after Party returns, which made "return restores normal economy" depend on frame timing.
		"district": {"v": 1, "stage": "clear", "done": {}, "dig": {}, "placed": {}, "paths": {}, "stars": 0, "built": false}}
	for id in range(1, 7):
		FileAccess.open("user://slot_%d.json" % id, FileAccess.WRITE).store_string(JSON.stringify(original))
		FileAccess.open("user://slot_%d_thumb.jpg" % id, FileAccess.WRITE).store_string("thumbnail fixture %d" % id)
	FileAccess.open(host.SLOT_INDEX, FileAccess.WRITE).store_string("{\"active\":4}")
	FileAccess.open("user://save.json", FileAccess.WRITE).store_string("legacy fixture")
	host.SAVE = "user://slot_4.json"
	host.save = original.duplicate(true)
	host.econ = {1: original.duplicate(true)}
	host.env.load_state(original.time)
	var saved_files := session_files()
	if not await choose_party(): quit(1); return
	ok(host.save.bucks != 917 and not host.save.get("quests", {}).has("q_mike_pizza") and "story_marker" not in host.save.get("found", []), "Party does not load active story progress")
	host.save.bucks = 123456
	host.set_save(host.save, "Party changes stay in memory")
	host.save_time()
	host.menus.commit_look({"outfit": "casual"})
	load("res://content/difficulty.gd").set_level(host, 2)
	if host.lifestyle: host.lifestyle.save() # b93: a standalone Party session boots without the lifestyle layer
	host.coop.save_profiles()
	# Exercise direct client persistence branches as well as main.set_save.
	host.econ.clear()
	# b93: a standalone Party session boots without some story layers; exercise the ones that exist.
	if host.get_node_or_null("ExploreSecrets"): host.get_node("ExploreSecrets").commit(host.save)
	if root.get_node_or_null("Interact") and root.get_node("Interact").get("explore"): root.get_node("Interact").explore.commit()
	if host.get_node_or_null("Home"): host.get_node("Home").commit()
	if host.get_node_or_null("District"): host.get_node("District").commit()
	ok(not load("res://ui/slot_info.gd").can_capture(host), "Party cannot replace a game slot thumbnail")
	ok(session_files() == saved_files, "Party persistence paths preserve every slot, index, thumbnail and legacy save byte for byte")
	if is_instance_valid(host.party.panel): host.party._close_menu()
	ok(host.party.start_round("soccer"), "standalone Party can start a round") # b93: was the unreachable ring "race"
	await frames()
	host.save_time()
	await return_to_title()
	ok(host.SAVE == entry_context.path, "return restores active slot path")
	ok(host.save == entry_context.save, "return restores active save")
	ok(host.econ == entry_context.econ, "return restores normal economy")
	if host.econ != entry_context.econ:
		print("PARTY_NO_SLOTS ECON expected=", entry_context.econ, " actual=", host.econ)
	var restored_clock: Dictionary = host.env.state()
	var expected_clock: Dictionary = entry_context.time.duplicate()
	expected_clock.frozen = true  # The title always holds the clock still.
	ok(restored_clock == expected_clock, "return restores normal clock and freezes it on the title")
	ok(session_files() == saved_files, "quitting Party preserves all saved files")
	# The restored save still persists through the ordinary lifecycle.
	host.save.bucks = 918
	host.save_time()
	var restored = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	ok(restored is Dictionary and int(restored.bucks) == 918 and not restored.free_play, "normal story saving still works after Party")
	print("PARTY_NO_SLOTS COMPLETE failures=", fails)
	quit(int(fails > 0))
