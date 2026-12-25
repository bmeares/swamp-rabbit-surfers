extends SceneTree
# b32 progression: gear and accessories, permanent upgrades, snack buffs, unlock rules, collection screen.
# Headless:  XDG_DATA_HOME=... godot --headless --path game -s res://../tools/check_b32_progression.gd
# Stills:    DISPLAY=:97 godot --path game --rendering-method gl_compatibility -s res://../tools/check_b32_progression.gd -- --render
var failures := 0
var passes := 0
var render := false
const OUT := "res://../build/b32-qa/"
func check(ok: bool, label: String):
	print("B32 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1
func _initialize(): call_deferred("run")
func items_of(life, kind: String) -> Array: return life.catalog.store.filter(func(it): return it.kind == kind)
func by_id(life, id: String) -> Dictionary: return life.progression.item(id)
func frames(n := 2):
	for i in n: await process_frame
func shot(name: String):
	if not render: return
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name)
	print("B32 STILL ", name)
func pad(button: int):
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = pressed
		e.device = 0
		Input.parse_input_event(e)
		await process_frame
		await process_frame
func drive(p, seconds: float, sprint: bool) -> void:
	Input.action_press("move_forward")
	if sprint: Input.action_press("sprint")
	var t := 0.0
	var home: Vector3 = p.global_position
	while t < seconds:
		p._drive(0.05)
		p.global_position = home  # drive in place: no walls, no stuck-recovery
		t += 0.05
	Input.action_release("move_forward")
	Input.action_release("sprint")

func run():
	render = "--render" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	load("res://world/env.gd").save_quality("Basic")
	var host = load("res://main.tscn").instantiate();root.add_child(host);await process_frame
	host._offline();await process_frame;host.menus.hide_title();root.disable_3d=false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(Vector2i(1280,800));root.size=Vector2i(1280,800)
	await host.teleport(Vector3(15,0,-652))
	var p = host.me();p.set_physics_process(false)
	host.content.set_physics_process(false)
	host.save.free_play=false;host.save.owned=[];host.save.bucks=10000
	host.save.erase("progression");host.save.erase("appearance")
	var life = host.lifestyle
	var pg = life.progression
	# ---------------------------------------------------------------- data
	var acc: Array = items_of(life, "accessory")
	var upg: Array = items_of(life, "upgrade")
	check(acc.size() >= 24, "at least 24 new wearable / ride-kit accessories (%d)" % acc.size())
	check(upg.size() >= 6, "at least six new permanent upgrades (%d)" % upg.size())
	check(items_of(life, "perk").size() == 6, "classic six perks unchanged")
	var slots := {}
	for it in acc: slots[it.slot] = true
	for s in ["head","helmet","neck","back","jersey","bell","light","basket","flag","paint","wheels","deck","streamers"]:
		check(slots.has(s), "accessory slot covered: " + s)
	var rules: Array = pg.data.unlock_rules
	check(rules.size() >= 12, "unlock rules table (%d rules)" % rules.size())
	var ok_rules := true
	for it in life.catalog.store:
		if it.has("unlock") and pg.rule(str(it.unlock)).is_empty(): ok_rules = false; print("  missing rule ", it.unlock)
	for r in rules:
		# b37: story_complete gates the jetpack through "requires" (a purchase gate), not "unlock".
		var gated: bool = life.catalog.store.any(func(it): return str(it.get("requires", "")) == str(r.id))
		if pg.rule_items(r.id).is_empty() and not gated and int(r.get("bucks", 0)) == 0: ok_rules = false; print("  rule without reward ", r.id)
	check(ok_rules, "every earned item has a rule and every rule a reward")
	var vendors: Array = pg.vendors()
	check(vendors.size() == 7, "seven fictional snack vendors")
	var menus_ok := true
	for v in vendors:
		for id in v.menu:
			if pg.snack(str(id)).is_empty(): menus_ok = false
	check(menus_ok and pg.data.snacks.size() >= 14, "vendor menus reference real snack rows (%d snacks)" % pg.data.snacks.size())
	var ids := {}
	var dup := false
	for it in life.catalog.store:
		if ids.has(it.id): dup = true
		ids[it.id] = true
	check(not dup, "store ids unique after merge")
	# ---------------------------------------------------------------- purchases
	var hat: Dictionary = by_id(life, "hat_bucket_reedy")
	var bucks: int = host.save.bucks
	life.buy_item(hat);await frames()
	check(host.save.bucks == bucks - int(hat.price) and hat.id in host.save.owned, "buy an accessory charges once")
	check(host.save.appearance.get("gear", {}).get("head", "") == hat.id and p.appearance.get("gear", {}).get("head", "") == hat.id, "bought accessory is worn and on the rider look")
	check(p.visual.find_children("Gear_head", "", true, false).size() >= 1, "hat mesh attached to the rider's head bone")
	life.buy_item(hat);await frames()
	check(host.save.bucks == bucks - int(hat.price) and host.save.owned.count(hat.id) == 1, "owned accessory cannot charge or duplicate twice")
	var fins: Dictionary = by_id(life, "upg_swim_fins")
	bucks = host.save.bucks
	life.buy_item(fins);await frames()
	life.buy_item(fins);await frames()
	check(host.save.bucks == bucks - int(fins.price) and host.save.owned.count(fins.id) == 1, "upgrade charges once")
	var ranger: Dictionary = by_id(life, "hat_ranger")
	bucks = host.save.bucks
	life.buy_item(ranger);await frames()
	check(host.save.bucks == bucks and ranger.id not in host.save.owned, "earned-only item cannot be bought")
	check(pg.lock_reason(ranger).begins_with("Earn it: Discover 5 parks"), "lock reason names the requirement")
	life.equip_item(ranger, true);await frames()
	check(host.save.appearance.get("gear", {}).get("head", "") == hat.id, "cannot wear an item you do not own")
	life.equip_item(hat, false);await frames()
	check(not host.save.get("appearance", {}).get("gear", {}).has("head") and p.visual.find_children("Gear_head", "", true, false).is_empty(), "take off removes the hat")
	# ---------------------------------------------------------------- gear stats
	life.apply_gear()
	check(p.gear_regen == 1.0 and p.gear_endurance == 1.0 and p.gear_walk_endurance == 1.0 and p.gear_speed == 1.0, "baseline multipliers with nothing worn")
	# b40 MOVE: vehicle perks and ride kit need their vehicle first (UI and the purchase code)
	for v in ["bike", "jetpack"]: pg.st().get("owned", []).erase(v)
	var tank: Dictionary = by_id(life, "perk_swamp_tank")
	host.save.bucks = 5000
	check(pg.lock_reason(tank) == "Unlock the jetpack first.", "jetpack perk locked before the jetpack (%s)" % pg.lock_reason(tank))
	life.buy_item(tank);await frames()
	check(tank.id not in host.save.owned and host.save.bucks == 5000, "the purchase code refuses a perk for a locked vehicle")
	check(pg.lock_reason(by_id(life, "basket_wicker")) == "Unlock a bike or the e-bike first.", "ride kit names its rides (%s)" % pg.lock_reason(by_id(life, "basket_wicker")))
	check(pg.lock_reason(by_id(life, "perk_bwg_bearings")) == "Unlock a ride with wheels first.", "wheel perk: any ride with wheels")
	check(pg.effect_lines(tank).size() == 1 and pg.effect_lines(tank)[0].begins_with("Powered climb: 6.") and pg.effect_lines(tank)[0].ends_with("→ 9.6 s") and pg.effect_lines(tank)[0].begins_with("Powered climb: 6.3"), "before → after line (%s)" % str(pg.effect_lines(tank)))
	for v in ["bike", "jetpack"]: pg.st().owned.append(v)
	check(pg.lock_reason(tank) == "", "unlocked with the jetpack")
	for id in ["back_daypack_bwg", "hat_straw_market", "basket_wicker"]:
		life.buy_item(by_id(life, id));await frames()
	p.mode = "walk";life.apply_gear()
	check(is_equal_approx(p.gear_endurance, 0.85) and is_equal_approx(p.gear_walk_endurance, 0.85), "daypack: 15%% less sprint drain (%.3f / %.3f)" % [p.gear_endurance, p.gear_walk_endurance])
	check(is_equal_approx(p.gear_regen, 1.15), "straw hat +15%% recovery on foot only (%.3f)" % p.gear_regen)
	p.mode = "bike";life.apply_gear()
	check(is_equal_approx(p.gear_regen, 1.12), "basket +12%% recovery on a bike; hat bonus off while riding (%.3f)" % p.gear_regen)
	p.mode = "walk";p._build_visual();life.apply_gear()
	# real drain through player._drive
	life.close_panel();await frames()
	p.stamina = 1.0;p.speed = 0
	await drive(p, 1.0, true)
	var drained_a: float = 1.0 - p.stamina
	life.buy_item(by_id(life, "upg_paris_lungs"));await frames()
	life.close_panel();await frames()
	life.apply_gear()
	check(is_equal_approx(p.gear_walk_endurance, 1.0 - 0.50), "climber's lungs stack with the daypack on foot (%.3f)" % p.gear_walk_endurance)
	p.stamina = 1.0;p.speed = 0
	await drive(p, 1.0, true)
	var drained_b: float = 1.0 - p.stamina
	check(drained_a > 0.05 and drained_b < drained_a * 0.85, "on-foot sprint really drains less (%.3f -> %.3f)" % [drained_a, drained_b])
	# speed through _drive
	p.stamina = 1.0;p.speed = 0
	await drive(p, 4.0, false)
	var walk_top: float = p.speed
	host.save.found = ["park:a","park:b","park:c","park:d","park:e"]
	var got: Array = pg.evaluate_unlocks()
	check(ranger.id in host.save.owned and "Greenville Parks Explorer Hat" in got, "five parks unlocks the explorer hat")
	life.equip_item(ranger, true);await frames()
	life.close_panel();await frames()
	life.apply_gear()
	check(is_equal_approx(p.gear_speed, 1.08), "explorer hat +8%% on foot (%.3f)" % p.gear_speed)
	p.speed = 0
	await drive(p, 4.0, false)
	check(p.speed > walk_top * 1.06, "walking top speed really rises (%.2f -> %.2f)" % [walk_top, p.speed])
	life.buy_item(by_id(life, "upg_spring_soles"));await frames()
	life.close_panel();await frames()
	life.apply_gear()
	check(is_equal_approx(p.gear_jump, 1.25), "spring soles +25% jump")
	# swim refund
	var ix = root.get_node("Interact")
	var was_swimming: bool = ix.swim.swimming
	ix.swim.swimming = true;p.sprinting = true;p.stamina = 0.5
	pg._swim_refund(p, 1.0)
	check(is_equal_approx(p.stamina, 0.5 + 0.125 * 0.45), "swim fins refund 45%% of sprint-swim drain (%.4f)" % p.stamina)
	ix.swim.swimming = was_swimming;p.sprinting = false
	# legacy perks still compose exactly
	for id in ["perk_trail_flask","perk_bwg_bearings","perk_swamp_tank"]:
		life.buy_item(by_id(life, id));await frames()
	life.close_panel();await frames()
	p.mode = "bike";life.apply_gear()
	check(is_equal_approx(p.gear_regen, 1.5 * 1.12) and is_equal_approx(p.gear_endurance, 0.65 * 0.85) and is_equal_approx(p.gear_fuel, 0.65), "legacy perks are the base the new gear multiplies")
	p.mode = "walk";life.apply_gear()
	# ---------------------------------------------------------------- snack buffs
	host.save.bucks = 1000
	pg.buffs.clear()
	var clock0: float = host.clock
	check(pg.buy_snack(pg.snack("peach_slush")) and host.save.bucks == 994, "peach slush costs 6")
	check(pg.buffs.has("speed") and is_equal_approx(float(pg.buffs.speed.until) - clock0, 240.0), "speed buff lasts 4 minutes")
	check(pg.buff_rows().any(func(r): return r.name == "Peach Slush" and r.left > 200.0), "HUD rows list the buff with time left")
	var before_speed: float = p.gear_speed
	check(is_equal_approx(before_speed, 1.08 + 0.10), "snack speed adds to gear speed (%.3f)" % before_speed)
	pg.buy_snack(pg.snack("cold_brew_tonic"))
	check(pg.buffs.size() == 1 and is_equal_approx(float(pg.buffs.speed.amount), 12.0) and is_equal_approx(float(pg.buffs.speed.until) - clock0, 240.0), "same group: stronger effect kept, timer never shortened")
	pg.buy_snack(pg.snack("sweet_tea_jar"))
	pg.buy_snack(pg.snack("peanuts_cajun"))
	check(pg.buffs.size() == 3, "different groups stack")
	pg.buffs.regen.until = host.clock + 5.0
	pg.buy_snack(pg.snack("lemon_ice"))
	check(pg.buffs.size() == 3 and pg.buffs.has("jump") and not pg.buffs.has("regen"), "a fourth snack replaces the buff closest to running out")
	check("upg_foodie_card" in host.save.owned, "five different snacks unlock the Foodie Punch Card")
	var t0: float = host.clock
	pg.buffs.erase("jump")
	pg.buy_snack(pg.snack("muscadine_pop"))
	check(is_equal_approx(float(pg.buffs.jump.until) - t0, 360.0), "foodie card: snack buffs last 50%% longer (%.1f s)" % (float(pg.buffs.jump.until) - t0))
	host.content.buff_until = host.clock + 180.0
	pg._foodie_restaurant(host.clock)
	check(is_equal_approx(host.content.buff_until - host.clock, 270.0), "foodie card stretches restaurant buffs too")
	pg._foodie_restaurant(host.clock)
	check(is_equal_approx(host.content.buff_until - host.clock, 270.0), "restaurant buff is stretched only once")
	check(pg.buff_rows().any(func(r): return r.group == "restaurant"), "HUD rows include the restaurant treat")
	host.content.buff_until = 0.0;pg._foodie_restaurant(host.clock)
	host.clock += 400.0
	await frames(2)
	check(pg.buffs.is_empty(), "snack buffs expire on the game clock")
	life.apply_gear()
	check(is_equal_approx(p.gear_speed, 1.08), "expired snack no longer changes speed")
	var hud = host.get_node_or_null("HUD")
	if hud:
		pg.buy_snack(pg.snack("peach_slush"))
		hud._buff_t = 0.0;hud._update_buffs(0.1)
		check(hud.buffs_l.visible and hud.buffs_l.text.contains("Peach Slush") and hud.buffs_l.text.contains(":"), "HUD shows the buff and remaining time")
	# ---------------------------------------------------------------- unlock rules
	host.save.progression.ridden_m = 10001.0
	got = pg.evaluate_unlocks()
	check("neck_trail_medal" in host.save.owned and "ride_10k" in host.save.progression.unlocked, "10 km ridden unlocks the trail medal")
	got = pg.evaluate_unlocks()
	check(got.is_empty() and host.save.owned.count("neck_trail_medal") == 1, "a met rule never grants twice")
	host.save.world_mission_arena = {"q_world_unity_welcome:4:tricks": {"best_score": 3600, "attempts": 2}}
	pg.evaluate_unlocks()
	check("deck_grip" in host.save.owned and "helmet_falls_crest" not in host.save.owned, "trick-jam best 3,600 unlocks the grip deck, not the 7,000 crest")
	# odometer
	p.mode = "bike";pg._last_pos = p.global_position
	var r0: float = host.save.progression.ridden_m
	p.global_position += Vector3(5, 0, 0);pg._odometer(p, 0.2)
	p.global_position += Vector3(500, 0, 0);pg._odometer(p, 0.2)
	check(is_equal_approx(host.save.progression.ridden_m - r0, 5.0), "odometer counts riding and ignores teleports")
	p.global_position -= Vector3(505, 0, 0);p.mode = "walk";pg._last_pos = Vector3.INF
	# festival
	var ev = root.get_node_or_null("Events")
	if ev:
		var was_active: Array = ev.active.duplicate()
		ev.active.append("jazz_fest")
		pg._festivals();pg.evaluate_unlocks()
		ev.active = was_active
		check("jazz_fest" in host.save.progression.festivals and "streamers_festival" in host.save.owned, "being in town for a festival unlocks streamers")
	# photo club via postcards
	var journal: Dictionary = host.save.get_or_add("journal", {})
	journal.get_or_add("postcards", [])
	for i in 10: journal.postcards.append({"stamp": i})
	pg.evaluate_unlocks()
	check("upg_photo_club" in host.save.owned, "ten postcards unlock the Photo Club Pass")
	life.apply_gear()
	pg._postcards_seen = -1;pg._photo_club()
	bucks = host.save.bucks
	journal.postcards.append({"stamp": 11});journal.postcards.append({"stamp": 12})
	pg._photo_club()
	check(host.save.bucks == bucks + 50, "photo club pays 25 per new postcard")
	# trick bonus
	life.buy_item(by_id(life, "upg_trick_wax"));await frames()
	life.close_panel();await frames()
	life.apply_gear()
	var arena = host.world_missions.arena
	arena.run = {"kind": "tricks", "score": 0}
	pg._trick_bonus()
	arena.run.score = 1000;pg._trick_bonus()
	check(int(arena.run.score) == 1250, "board wax adds 25%% to banked trick points (%d)" % int(arena.run.score))
	arena.run.score = int(arena.run.score) + 500;pg._trick_bonus()
	check(int(arena.run.score) == 1875, "bonus applies only to new points (%d)" % int(arena.run.score))
	pg.apply(p)
	check(p.gear_speed == 1.0, "no gear speed during a Trick Jam (its own speed cap rules)")
	arena.run = {};pg._trick_bonus();life.apply_gear()
	# old-save repair + save/load survival
	var old := {"bucks": 777, "owned": ["bike", "perk_trail_flask", "hat_cap"], "found": [], "outfit": "casual",
		"story_completed": ["q_world_unity_wetlands", "q_world_cleanville", "q_world_reedy_relay"], "quests": {}, "flags": [], "done": [], "tips": []}
	host.set_save(old, "old save");host.econ[1] = host.save;await frames()
	life.apply_gear()
	got = pg.evaluate_unlocks()
	check("jersey_liberty_gold" in host.save.owned and "upg_second_wind" in host.save.owned, "old save with 3 World Missions is repaired with its earned rewards")
	check(host.save.bucks == 777 and "bike" in host.save.owned and "perk_trail_flask" in host.save.owned and "hat_cap" in host.save.owned, "old save keeps its bucks and everything it owned")
	check(is_equal_approx(p.gear_regen, 1.5 * 1.3), "second wind applies on the repaired save (%.3f)" % p.gear_regen)
	life.save()
	var disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	check("upg_second_wind" in disk.owned and "missions_3" in disk.progression.unlocked, "unlocks survive on disk")
	host.set_save(disk, "reload");host.econ[1] = host.save;await frames()
	got = pg.evaluate_unlocks()
	check(got.is_empty() and host.save.owned.count("upg_second_wind") == 1 and host.save.bucks == 777, "reloaded save is not granted twice")
	# settings-mirror gear never shows on a slot that does not own it
	host.save.appearance = {"gear": {"back": "back_daypack_bwg"}}
	p.appearance = host.PLAYER.normalize(host.save.appearance)
	pg._strip_unowned(p)
	check(not p.appearance.has("gear"), "unowned worn gear is removed from the look")
	# magnet near a real coin
	host.save = {"bucks": 100, "owned": [], "found": [], "outfit": "casual", "quests": {}, "flags": [], "done": [], "tips": []}
	host.econ[1] = host.save
	var token: Dictionary = life.rabbit_tokens.tokens.filter(func(t): return t.id == "unity_playground")[0]
	var site: Vector2 = life.rabbit_tokens.authored_xz(token)
	await host.teleport(Vector3(site.x + 4.0, 0, site.y))
	await frames(10)
	var at: Vector3 = life.rabbit_tokens.position_for(token, true)
	p.global_position = at + Vector3(4.0, 0.1, 0)
	host.save.bucks = 100  # arrival can pay a small discovery reward; reset before the magnet checks
	pg.magnet_claim(token.id, 6.0)
	check(token.id not in life.rabbit_tokens.collected(host.save) and host.save.bucks == 100, "no magnet source: coin stays put")
	host.save.owned.append("upg_token_magnet")
	pg.magnet_claim(token.id, 6.0)
	check(token.id in life.rabbit_tokens.collected(host.save) and host.save.bucks == 300, "coin magnet collects a coin 4 m away (+200)")
	pg.magnet_claim(token.id, 6.0)
	check(host.save.bucks == 300, "magnet never pays a coin twice")
	host.save.owned.erase("upg_token_magnet")
	# ---------------------------------------------------------------- vendor at Unity
	var vend: Dictionary = vendors.filter(func(v): return v.id == "vendor_shaved_ice")[0]
	var gnd: Vector3 = host.ground(Vector2(vend.x, vend.z))
	check(gnd.is_finite() and absf(gnd.y - at.y) < 6.0, "Unity shaved-ice cart sits on the ground (y %.2f)" % gnd.y)
	p.global_position = gnd + Vector3(1.5, 0.1, 1.5);p.mode = "walk"
	life.entries_ready = false;life.entry_grid.clear()
	check(life.entry(p).get("id", "") == vend.id and life.prompt(p).begins_with("F to buy a snack"), "walking up to a cart offers snacks")
	host.save.bucks = 50
	life.use(p);await frames()
	check(is_instance_valid(life.panel) and life.panel.title == vend.name, "Use opens the vendor menu")
	pg._carts(p)
	check(pg.carts.has(vend.id) and pg.carts[vend.id].visible, "cart model built nearby")
	life.close_panel();await frames()
	# ---------------------------------------------------------------- rider in gear (still)
	host.save.owned.append_array(["hat_straw_market", "neck_bandana_peach", "back_daypack_bwg", "jersey_swamp_green", "helmet_rabbit_ears", "paint_swamp_green", "basket_wicker", "bell_brass", "flag_safety", "light_trail_beam", "streamers_festival"])
	for id in ["hat_straw_market", "neck_bandana_peach", "back_daypack_bwg", "jersey_swamp_green"]:
		life.equip_item(by_id(life, id), true);await frames()
	life.close_panel();await frames()
	p.mode = "walk";p._build_visual()
	var rider_parts: int = 0
	for s in ["Gear_head", "Gear_neck", "Gear_back"]: rider_parts += p.visual.find_children(s, "", true, false).size()
	check(rider_parts >= 3, "hat, bandana and daypack attached on foot (%d mounts)" % rider_parts)
	p.global_position = gnd + Vector3(3.5, 0.05, 4.5);p.rotation.y = 0.4
	if render:
		life.guide.visible = false
		p.cam.global_position = p.global_position + p.global_basis * Vector3(1.6, 1.7, -2.6)
		p.cam.look_at(p.global_position + Vector3.UP * 1.25)
		p.cam.make_current()
		pg.buy_snack(pg.snack("blue_ridge_snowball"))
		await shot("rider-gear-walk.png")
		p.cam.global_position = p.global_position + p.global_basis * Vector3(-1.0, 1.9, 2.2)
		p.cam.look_at(p.global_position + Vector3.UP * 1.2)
		await shot("rider-gear-walk-back.png")
	for id in ["helmet_rabbit_ears", "paint_swamp_green", "basket_wicker", "bell_brass", "flag_safety", "light_trail_beam"]:
		life.equip_item(by_id(life, id), true);await frames()
	host.save.owned.append("bike");p.allowed.append("bike")
	p.mode = "bike";p._build_visual()
	check(p.visual.find_children("Gear_bars", "", true, false).size() == 1 and p.visual.find_children("Gear_helmet", "", true, false).size() >= 1, "bike kit and helmet ears attached while riding")
	check(p.visual.find_children("Gear_head", "", true, false).is_empty(), "hat hides under the riding helmet")
	var head = p.visual.get_node_or_null("CycleHeadlight")
	check(head != null and is_equal_approx(head.spot_range, 31.0), "trail beam headlight reaches farther")
	if render:
		for i in 20: p._animate(0.05)
		p.cam.global_position = p.global_position + p.global_basis * Vector3(2.4, 1.6, -2.4)
		p.cam.look_at(p.global_position + Vector3.UP * 0.95)
		await shot("rider-gear-bike.png")
		p.cam.global_position = p.global_position + p.global_basis * Vector3(-1.2, 1.2, 1.6) + Vector3.UP * 0.5
		p.cam.look_at(p.global_position + Vector3.UP * 1.2)
		await shot("rider-gear-bike-back.png")
		life.guide.visible = true
	# ---------------------------------------------------------------- store
	host.save.bucks = 5000
	life.shop();await frames()
	var store = life.panel
	check(store.name == "ReedyRides", "store opens")
	store.category = "Ride kit";store.index = 0;store.refresh()
	check(store.items.size() >= 12 and store.items.all(func(it): return it.kind == "accessory"), "Ride kit tab lists bike/skate/scooter add-ons (%d)" % store.items.size())
	store.category = "Gear";store.refresh()
	var ears: int = store.items.filter(func(it): return it.kind == "ear" or it.id in ["rabbit_legs", "rabbit_tail"]).size()  # b35: the Swamp Rabbit ear is sold on this tab
	check(store.items.size() - ears == 6 + upg.size(), "Gear tab lists classic perks and new upgrades %s" % [[store.items.size(), ears, upg.size(), store.items.map(func(it): return it.id)]])
	var crest_i: int = -1
	store.category = "Accessories";store.refresh()
	for i in store.items.size():
		if store.items[i].id == "helmet_falls_crest": crest_i = i
	store.index = crest_i;store.refresh()
	check(store.purchase.disabled and store.purchase.text == "Earned in play" and store.detail.text.contains("Trick Jam"), "locked showpiece shows its requirement in the store")
	store.category = "Ride kit";store.index = 0;store.refresh()
	for i in store.items.size():
		if store.items[i].id == "basket_wicker": store.index = i
	store.refresh()
	check(store.purchase.text in ["Wear", "Take off"], "owned ride kit offers wear / take off")
	await shot("store-ride-kit.png")
	store.category = "Gear";store.index = 0;store.refresh()
	for i in store.items.size():
		if store.items[i].id == "upg_token_magnet": store.index = i
	store.refresh()
	await shot("store-gear-upgrade.png")
	# ---------------------------------------------------------------- collection screen + joypad
	life.close_panel();await frames()
	host.save.get_or_add("progression", {})["ridden_m"] = 10001.0
	pg.evaluate_unlocks()
	life.open_collection();await frames(3)
	var col = life.panel
	check(col != null and col.name == "Collection" and root.get_node("ControllerUI").screen() == col, "collection screen is the controller's active screen")
	check(col.entries.size() >= 10, "Gear tab lists worn items and wardrobe (%d)" % col.entries.size())
	var fo: Control = col.get_viewport().gui_get_focus_owner()
	check(fo != null and col.is_ancestor_of(fo), "a control inside the collection has focus")
	var first_key: String = col.selected
	var start_focus: Control = col.get_viewport().gui_get_focus_owner()
	await pad(JOY_BUTTON_DPAD_DOWN)
	var after: Control = col.get_viewport().gui_get_focus_owner()
	check(after != start_focus and col.is_ancestor_of(after), "D-pad down moves focus")
	check(col.selected != first_key or not col.rows.values().has(after), "focus on a row selects it for the detail card")
	# put focus on an owned accessory row and press A twice (select, then toggle)
	var key := "neck_bandana_peach"
	if col.rows.has(key):
		col.rows[key].grab_focus();await frames()
		var worn_before: bool = col._worn(key)
		await pad(JOY_BUTTON_A)
		check(col._worn(key) != worn_before, "A on a focused owned accessory toggles wearing it")
		await pad(JOY_BUTTON_A)
		check(col._worn(key) == worn_before, "A again toggles it back")
	else:
		check(false, "bandana row present")
	# tabs by pad: focus the Perks tab and press A
	var perks_tab: Button = col.tabs_row.get_node("PerksTab")
	perks_tab.grab_focus();await frames()
	await pad(JOY_BUTTON_A)
	check(col.tab == "Perks" and col.entries.size() == 6 + upg.size(), "A on the Perks tab switches tab")
	check(col.entries.values().any(func(e): return e.locked and str(e.status).begins_with("Earn it:")), "locked perks show their requirement")
	await shot("collection-perks.png")
	col.tab = "Keepsakes";col.refresh();await frames()
	check(col.entries.size() >= 10, "keepsakes tab lists World Mission keepsakes (%d)" % col.entries.size())
	col.tab = "Milestones";col.refresh();await frames()
	check(col.entries.size() == rules.size() and col.entries.values().any(func(e): return e.owned) and col.entries.values().any(func(e): return e.locked), "milestones tab shows done and pending rules")
	await shot("collection-milestones.png")
	col.tab = "Gear";col.refresh();await frames()
	# mouse/touch: pressing a row selects it
	var any_key: String = col.rows.keys()[2]
	col.rows[any_key].pressed.emit()
	check(col.selected == any_key, "tapping a row selects it")
	if render:
		col.select("helmet_falls_crest")
		await shot("collection-gear.png")
		var view: Rect2 = root.get_visible_rect()
		check(view.encloses(col.get_global_rect().grow(-1)), "collection fits 1280x800")
	await pad(JOY_BUTTON_B)
	check(life.panel == null and not p.parked, "B closes the collection and frees the rider")
	# pause entry
	host.menus.open_pause();await frames()
	var entry: Array = host.menus.pause_ui.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Collection") or b.text.begins_with("Scrapbook"))  # b40 UX: Collection lives in the Scrapbook
	check(entry.size() == 1, "pause menu has a Collection entry")
	if entry.size() == 1 and entry[0].text.begins_with("Collection"):  # b40 UX: the Scrapbook entry has its own checks
		entry[0].pressed.emit();await frames(3)
		check(host.menus.pause_ui == null and life.panel != null and life.panel.name == "Collection", "pause entry opens the collection")
	else: host.menus.close_pause();await frames()
	life.close_panel();await frames()
	# unlock toast
	pg._toasts.clear()
	if is_instance_valid(pg._toast): pg._toast.free()
	pg._toast = null
	pg.toast("Unlocked!", "Test Toast");pg._toast_tick(0.0);pg._toast_tick(1.0)
	check(is_instance_valid(pg._toast) and pg._toast.modulate.a > 0.5, "unlock toast appears")
	if render:
		await shot("unlock-toast.png")
		# phone portrait: the detail card moves under the list and everything stays on screen
		DisplayServer.window_set_size(Vector2i(720,1280));root.size=Vector2i(720,1280)
		await frames(3)
		life.open_collection("Milestones");await frames(4)
		var col2 = life.panel
		check(col2.body.vertical, "portrait stacks the detail card under the list")
		check(root.get_visible_rect().encloses(col2.get_global_rect().grow(-1)), "collection fits a 720x1280 portrait screen")
		await shot("collection-portrait.png")
		life.close_panel();await frames()
	print("B32 COMPLETE passes=", passes, " failures=", failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
