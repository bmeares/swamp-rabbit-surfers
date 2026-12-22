# Free Play has everything (content/free_play_unlocks.gd, Bennett 2026-10-10): a new Free Play slot and an old Free Play
# save with partial progress both load with every ride, perk, hop, sprint ring, shortcut and house; a Story slot is
# untouched; nothing story-side (cutscene, unlock toasts) fires; a local co-op guest gets the hops and perks too.
# Run: XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/check_freeplay_unlocks.gd
extends SceneTree

var fails := 0
func ok(c: bool, what: String):
	print(("PASS " if c else "FAIL ") + what)
	if not c: fails += 1

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await physics_frame

func has_all(have, want: Array) -> bool:
	if not have is Array: return false
	for id in want:
		if id not in have: return false
	return true

func run():
	# --- the grant on plain dictionaries -------------------------------------------------------------------------------
	# Load after the game autoloads are present. The player uses ControllerUI.
	var FPU = load("res://content/free_play_unlocks.gd")
	var g: Dictionary = FPU.ids()
	var store_ids: Array = []
	var life_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	for it in life_json.store + life_json.progression.items: store_ids.append(it.id)
	ok(has_all(g.owned, store_ids) and "plane" in g.owned and "jetpack" in g.owned, "the grant covers every store item (%d) plus the plane" % store_ids.size())
	ok(g.owned.filter(func(x): return str(x).begins_with("souvenir_")).is_empty(), "keepsakes are not granted")
	var story := {"bucks": 100, "owned": ["bike"], "found": [], "free_play": false, "rabbit_ears": ["q_mike_pizza"]}
	var story_copy := story.duplicate(true)
	ok(not FPU.grant(story) and story == story_copy, "a Story save is never touched")
	var partial := {"bucks": 40, "owned": ["bike", "hat_cap"], "found": [], "free_play": true, "rabbit_ears": ["q_mike_pizza", "ear_tr_depot"], "rabbit_tails": ["tail_peace"], "quests": {}}
	ok(FPU.grant(partial), "a partial Free Play save is topped up")
	var ears: Array = partial.rabbit_ears
	ok(ears.filter(func(k): return not str(k).begins_with("ear_") and not str(k).begins_with("shop_")).size() == 6, "six story ears, the earned quest ear counted as one")
	ok(not FPU.grant(partial), "a second grant adds nothing (idempotent)")
	ok(partial.get("story_completed", []).is_empty() and partial.get("done", []).is_empty() and (partial.quests as Dictionary).is_empty(), "no story mission marked done")
	# --- an old Free Play save with partial progress, loaded into the world -------------------------------------------
	var f := FileAccess.open("user://slot_1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"bucks": 40, "owned": ["bike"], "found": [], "outfit": "casual", "free_play": true, "schema": 2,
		"rabbit_ears": ["ear_tr_depot"], "rabbit_tails": [], "appearance": {"gear": {"head": "hat_straw_market"}}}))
	f.close()
	FileAccess.open("user://slots.json", FileAccess.WRITE).store_string(JSON.stringify({"active": 1, "legacy_migrated": true}))
	load("res://world/env.gd").save_quality("Basic")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	ok(main.free_play(), "slot 1 is Free Play")
	main._offline()
	main.menus.hide_title()
	main.get_viewport().disable_3d = false
	await frames(90)
	var p: Node = main.me()
	ok(p != null and main.world_ready, "world ready, rider spawned")
	ok(has_all(main.save.get("owned"), g.owned), "on load the save owns every item")
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string("user://slot_1.json"))
	ok(on_disk is Dictionary and has_all(on_disk.get("owned"), store_ids) and (on_disk.get("rabbit_ears", []) as Array).size() >= 14, "the slot file is written with the grant")
	ok(has_all(p.allowed, ["bike", "ebike", "skates", "scooter", "trishaw", "cargo_bike", "jetpack", "walk"]), "every vehicle usable: %s" % [p.allowed])
	ok(int(p.air_hops_max) == 14, "max hops: 14 midair ears = 15 hops (%d)" % int(p.air_hops_max))
	ok(int(p.stamina_rings) == 11, "all 10 tails: 11 sprint rings (%d)" % int(p.stamina_rings))
	var life: Node = main.lifestyle
	var pg: Node = life.progression
	var locked := []
	for it in life.catalog.store:
		if pg.lock_reason(it) != "": locked.append(it.id)
	ok(locked.is_empty(), "nothing in the store is locked: %s" % [locked])
	life.apply_gear()
	ok(p.gear_jump > 1.2 and p.gear_regen > 1.5 and p.gear_endurance < 0.6 and is_equal_approx(p.gear_fuel, .65) and is_equal_approx(p.gear_fuel * p.gear_climb_fuel, .30) and p.gear_walk_endurance < 0.7, "perks at strength: jump x%.2f regen x%.2f endurance x%.2f fuel x%.2f foot x%.2f" % [p.gear_jump, p.gear_regen, p.gear_endurance, p.gear_fuel, p.gear_walk_endurance])
	ok(float(pg.stats.get("magnet", 0.0)) >= 6.0 and float(pg.stats.get("tricks", 0.0)) > 0.2, "magnet and trick wax on")
	var ear_node: Node = main.get_tree().get_first_node_in_group("rabbit_ears")
	var tail_node: Node = main.get_tree().get_first_node_in_group("rabbit_tails")
	ok(ear_node != null and ear_node.next_price() < 0 and ear_node.count() == 14, "Ear Keeper's Cart sold out, 14 ears")
	ok(tail_node != null and tail_node.next_price() < 0, "tail shop sold out")
	var sc: Node = main.get_tree().get_first_node_in_group("shortcuts")
	ok(sc != null and sc.open_count() == sc.order.size(), "every shortcut open (%d / %d)" % [sc.open_count() if sc else -1, sc.order.size() if sc else -1])
	var ls: Dictionary = life.state()
	ok(has_all(ls.owned, ["mchan_5", "mchan_9", "mchan_4"]), "every McHan house owned")
	var home: Node = main.get_tree().get_first_node_in_group("home")
	if home and home.has_method("has_key"): ok(home.has_key() or home._key_due(), "cottage key due in Free Play")
	await frames(240)  # two evaluate_unlocks passes
	ok(pg._toasts.is_empty() and not str(main.msg).begins_with("Unlocked"), "no unlock toasts (msg %s)" % main.msg)
	ok(main.cutscenes == null or not main.cutscenes.active(), "no story cutscene")
	ok(int(main.save.get("bucks", 0)) <= 40 + 1000, "no milestone bucks flood (%d)" % int(main.save.get("bucks", 0)))
	# --- local co-op guest -----------------------------------------------------------------------------------------------
	var coop: Node = main.local_coop()
	var m: Dictionary = coop.join(1, 0)
	ok(not m.is_empty(), "pad 1 joins as a guest")
	await frames(30)
	var p2: Node = coop.members[0].rider if coop.members.size() > 0 else null
	ok(p2 != null and int(p2.air_hops_max) == 14 and int(p2.stamina_rings) == 11, "co-op guest: 15 hops, 11 rings")
	ok(p2 != null and "jetpack" in p2.allowed and p2.gear_jump > 1.2 and p2.gear_regen > 1.5, "co-op guest: every vehicle, perks on")
	coop.leave_all()
	await frames(5)
	# --- slot creation -----------------------------------------------------------------------------------------------------
	ok(main.create_slot(2, "free"), "new Free Play slot created")
	var s2 = JSON.parse_string(FileAccess.get_file_as_string("user://slot_2.json"))
	ok(s2 is Dictionary and has_all(s2.owned, g.owned) and (s2.rabbit_ears as Array).size() >= 14 and bool(s2.new_slot), "new Free Play slot file starts with everything")
	ok(main.create_slot(3, "story"), "new Story slot created")
	var s3 = JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json"))
	ok(s3 is Dictionary and (s3.owned as Array).is_empty() and not s3.has("rabbit_ears") and not s3.has("shortcuts"), "new Story slot unchanged")
	# --- a Story save through the same door ----------------------------------------------------------------------------
	main.hello.rpc_id(1, {"bucks": 10, "owned": [], "found": [], "free_play": false})
	await process_frame
	ok((main.econ[1].owned as Array).is_empty() and not main.econ[1].has("rabbit_ears"), "a Story save passes hello untouched")
	print("RESULT %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
