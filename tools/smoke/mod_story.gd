extends RefCounted
# Story chain and missions, live (from check_b35_story.gd and check_b39_cast.gd section 3): a new story starts with Mike,
# next_mission walks the seven chapters in order and each grants its ear, gigs wait for Mike's first shift and for their
# giver's chapter, every World Mission and reachable gig starts and completes at Easy / Medium / Hard with the final talk
# to its real giver standing in town, every quest place resolves, the briefings name no invented people.

var s
var host: Node
var c

func run(smoke) -> void:
	s = smoke
	host = s.host
	c = s.c
	var ears = s.stub_ears()
	s.fresh_story_save()
	c.spawn_npcs()
	var Q: Dictionary = c.data.quests
	var trail_people_ok := true
	for id in ["ty_houck", "calin_owens"]:
		var person: Dictionary = c.npc(id)
		var path: String = c.npc_glb(preload("res://content/char_kit.gd").look(person))
		trail_people_ok = trail_people_ok and person.get("story", false) and c.npcs.has(id) and path.ends_with(id + "_male.glb") and ResourceLoader.exists(path)
	s.check(trail_people_ok, "Ty and Calin are accessible Story residents with their authored character models")
	var ride_work := load("res://content/community_ride.gd")
	var prior_loop := {"quests":{"q_community_ride":{"step":3,"ride_work":{"version":1,"scouted":[true,true],"delivered":[true,true],"route":2}}}}
	var current_setup := {"quests":{"q_community_ride":{"step":2}}}
	s.check(ride_work.work(prior_loop).prepared and ride_work.work(prior_loop).route == 2 and not ride_work.work(current_setup).prepared, "shared welcome setup preserves b88 loop progress and remains meaningful for a new crew")
	# every place every quest step names resolves on the map
	var unresolved: Array = []
	var off_map := 0
	for q in Q.values():
		if not c.quest_reachable(q):
			off_map += 1
			continue
		for sp in q.steps:
			for k in ["place", "from", "to"]:
				if sp.get(k) is String and not str(sp[k]).begins_with(("wander:")) and not str(sp[k]).begins_with("neighborhood:") and c.place(sp[k]) == null: unresolved.append("%s %s" % [q.id, sp[k]])
	s.check(unresolved.is_empty(), "every reachable quest's places resolve (%d quests, %d outside the map and hidden)%s" % [Q.size(), off_map, s.list(unresolved)])
	# the chain
	s.check(c.next_mission().get("id", "") == "q_mike_pizza" and not c.story_complete(), "a new story starts with Mike; story not complete")
	var seq: Array = []
	for id in s.CHAIN:
		seq.append(c.next_mission().get("id", ""))
		if id == "q_tima_daycare": s.check(not c.quest_available(Q.q_knox_district), "Knox waits for Tina")
		s.finish_quest(id)
		s.clear_ui()
	s.check(seq == s.CHAIN, "next_mission walks the chain in order: %s" % [seq])
	# b93 Room to Grow: Tina's three steps are the played beats, each keeping its sourced lore card.
	var tina_steps: Array = Q.q_tima_daycare.steps
	s.check(tina_steps.map(func(sp): return str(sp.get("task", ""))) == ["yard", "kit_run", "opening"] and tina_steps.all(func(sp): return sp.type == "room_to_grow" and sp.has("lore")) and Q.q_tima_daycare.vehicle_reward == "cargo_bike" and is_instance_valid(c.get("room_to_grow")), "Room to Grow plays yard raising, kit run and opening day, lore kept")
	s.check(ears.granted == s.CHAIN, "each chapter granted its ear: %s" % [ears.granted])
	s.check(c.story_complete() and not c.next_gig().is_empty(), "story complete; gigs open")
	# b40 FINALE: the finale opens Fall for Greenville (a story hold on the real event, Main St closed, a closing shot on it)
	var ev: Node = host.get_node_or_null("/root/Events")
	var cs = host._ensure_cutscenes()
	var intro: Dictionary = cs.scenes["pre:q_knox_district"]
	s.check(intro.actors == ["knox_white"] and intro.lines.all(func(line): return line.speaker == "knox_white"), "Knox's first scene contains only Knox and the rider")
	host.save.quests = {"q_knox_district": {"step": 0, "n": 0.0}}
	s.check(c.gathering_crew("mary_mcgowan") and c.gathering_crew("tima_belge") and not c.gathering_crew("knox_white"), "gathering disables crew conversations but keeps Knox available")
	host.save.quests.q_knox_district.step = 1
	s.check(not c.gathering_crew("mary_mcgowan") and cs.scenes["district:groundbreaking"].actors.size() == 8, "crew dialogue returns for the group groundbreaking (b93: the whole convoy, Ty and Calin too)")
	host.save.quests = {}
	var fin: Dictionary = cs.scenes.get("finale", {})
	if ev and ev.has_method("hold_story_festival"):
		var held: bool = ev.hold_story_festival(str(fin.get("festival", "")))
		var on: bool = held and ev.is_active("fall_for_greenville") and not ev.closed.is_empty() and ev.banner.begins_with("Now on") and not cs.epilogue_shot(fin).is_empty()
		ev.release_story_festival()
		s.check(on and ev.story_held().is_empty() and not host.save.has("story_festival"), "the finale opens Fall for Greenville: held, Main St closed, closing shot on its street; released cleanly")
	# b40 STORYTEXT ("I couldn't read it"): every victory card stays up for its reading time, at least 4 s + 60 ms a word
	var MC = load("res://ui/mission_complete.gd")
	var short: Array = []
	for q in Q.values():
		var e: Dictionary = c.victory_entry(q.id, "", false)
		var txt := " ".join([str(e.get("title", "")), " ".join(e.get("rewards", [])), str(e.get("line", "")), str(e.get("next", ""))])
		var words := txt.split(" ", false).size()
		if MC.hold_for(txt) < 4.0 + 0.06 * words: short.append("%s (%d words)" % [q.id, words])
	var ov = c.victory()
	ov.celebrate(c.victory_entry("q_mike_pizza", "", false))
	var live_ok: bool = ov.active() and ov.hold >= 4.0 + 0.06 * ov.card_text().split(" ", false).size() and ov.hold >= MC.READ_MIN_S and MC.SKIP_AFTER >= 0.8
	s.clear_ui()
	s.check(short.is_empty() and live_ok, "victory cards hold for their reading time (>= 4 s + 60 ms a word; confirm only after %.1f s)%s" % [MC.SKIP_AFTER, s.list(short)])
	var rows: Array = load("res://ui/journal.gd").mission_rows(c)
	s.check(rows.size() == s.CHAIN.size() and str(rows[-1].title).begins_with("Final Chapter") and rows.all(func(r): return r.status == "done"), "journal: all seven story rows, the last the Final Chapter")
	# gating after Mike's first shift (b39 CAST)
	_reset(["q_mike_pizza"])
	var gate_bad: Array = []
	for q in Q.values():
		if not c.is_gig(q) or not c.quest_reachable(q) or q.has("requires") and q.requires != null and q.requires != "q_mike_pizza" and not q.requires in s.CHAIN: continue
		var expect_open: bool = q.giver in ["main_st_mike", "cameron_campbell", "shanna_raines", "ty_houck"] and c.quest_requirements(q).all(func(r): return r == "q_mike_pizza")
		if c.quest_available(q) != expect_open: gate_bad.append(q.id)
	s.check(gate_bad.is_empty(), "after Mike's first shift Mike's, Cameron's, Shanna's and Ty's optional gigs open; the others wait for their giver's chapter%s" % s.list(gate_bad))
	# start + complete everything at every tier
	s.check(Q.values().all(func(q): return q.steps.all(func(sp): return sp.get("activity", "") != "cleanup" and not sp.has("litter"))), "Story objectives contain no litter pickups")
	_reset(s.CHAIN)
	c.spawn_npcs()
	var present: Array = s.CAST.filter(func(id): return c.npcs.has(id))
	s.check(present.size() == s.CAST.size(), "after the story all verified real residents stand in town: %s" % [present])
	var world_ids: Array = Q.values().filter(func(q): return q.get("world_mission", false)).map(func(q): return q.id)
	var gig_ids: Array = Q.values().filter(func(q): return c.is_gig(q) and not q.get("world_mission", false) and c.quest_reachable(q)).map(func(q): return q.id)
	for l in 3:
		_reset(s.CHAIN)
		if l > 0: s.DIFF.set_level(host, l)
		var failed: Array = []
		var unpaid: Array = []
		for id in world_ids + gig_ids:
			var q: Dictionary = Q[id]
			for r in c.quest_requirements(q):
				if not c.quest_completed(r) and Q.has(r):
					s.finish_quest(r)
					s.clear_ui()
			if not c.quest_available(q):
				failed.append(id + " (not available)")
				continue
			c.start_quest(id)
			if not host.save.quests.has(id):
				failed.append(id + " (did not start)")
				continue
			var b0 := int(host.save.bucks)
			var guard := 0
			while host.save.quests.has(id) and int(host.save.quests[id].step) < q.steps.size() - 1 and guard < 12:
				c.advance(id)
				guard += 1
			var last: Dictionary = q.steps[-1]
			if host.save.quests.has(id) and last.type == "talk_to":
				if not c.npcs.has(last.npc): failed.append(id + " (giver not in town)")
				c.event("talk_to", str(last.npc))
			elif host.save.quests.has(id):
				c.advance(id)
			s.clear_ui()
			if host.save.quests.has(id) or not c.quest_completed(id):
				failed.append(id + " (not completed)")
				continue
			if int(host.save.bucks) - b0 != s.DIFF.bucks(host, int(q.get("reward_bucks", 0)), l): unpaid.append(id)
		s.check(failed.is_empty() and unpaid.is_empty(), "%s: all %d World Missions and %d gigs start, complete with the real giver, and pay their tier%s" % [s.DIFF.name(l), world_ids.size(), gig_ids.size(), s.list(failed + unpaid.map(func(x): return x + " (pay)"))])
	s.DIFF.set_level(host, 0)
	host.save.erase("difficulty")
	# the Accept greeting caps at three offers, plus Just chat
	_reset(["q_mike_pizza"])
	c.spawn_npcs()
	c.open_talk("cameron_campbell")
	var accepts := 0
	var chat := false
	for ch in c.talk.get_children():
		if ch is Button:
			if ch.text.begins_with("Accept: "): accepts += 1
			if ch.text == "Just chat": chat = true
	c.close_talk()
	s.check(accepts >= 1 and accepts <= 3 and chat, "Cameron's greeting: %d Accept buttons (max 3) and Just chat" % accepts)
	# briefings as the game builds them name no invented people
	var names := ["Mira", "Devon", "Nell", "Kit Morales", "Ellis Cho", "Ravi", "June Bell", "Coach Lena", "Tima"]
	var hits: Array = []
	var MB = load("res://content/mission_briefing.gd")
	for id in Q:
		var t: String = MB.instruction(host, id)
		for nm in names:
			if RegEx.create_from_string("\\b" + nm + "\\b").search(t): hits.append("%s: %s" % [id, nm])
	s.check(hits.is_empty(), "mission briefings name only real people%s" % s.list(hits))
	# b62: retain old Mary's chapter progress while replacing the removed parade.
	var legacy: Dictionary = host.save.duplicate(true)
	legacy.quests = {"q_mary_parade":{"step":1,"n":0.0,"v":36}}
	legacy.done=[]; legacy.story_completed=[]
	c._repair_quests(legacy)
	s.check(int(legacy.quests.q_mary_parade.step)==0 and int(legacy.quests.q_mary_parade.v)==62,"an unfinished legacy parade becomes the valet shift")
	legacy.quests.q_mary_parade={"step":3,"n":0.0,"v":36}
	c._repair_quests(legacy)
	s.check(int(legacy.quests.q_mary_parade.step)==1,"a completed legacy activity still proceeds to Mary's final conversation")
	var mary: Vector3=c.story_meeting("mary_mcgowan")
	var under: Vector3=host.ground(Vector2(-40.0,-25.4),true)
	print("VALET feet=",mary," trail=",under," street=",host.ground(Vector2(mary.x,mary.z)))
	s.check(mary.distance_to(under)<.1 and host.ground(Vector2(mary.x,mary.z)).y>mary.y+2.0,"Mary stands beside the trail under Main Street, below its bridge deck")
	host.save.quests={"q_mary_parade":{"step":0,"n":0.0,"v":62}}
	host.travel.hide(); host._travel_menu()
	host.map._set_pending(Vector2(40,-170),"Liberty Bridge")
	var travel_option: Node=host.map.pin_card.find_child("Travel",true,false)
	s.check(not host._travel_allowed(host.multiplayer.get_unique_id()) and not host.travel.visible and travel_option!=null and not travel_option.visible,"active missions hide trail fast travel and the map's travel button")
	host.map._set_pending(Vector2.INF,"")
	await _powerup_shop()

	s.fresh_story_save()

func _powerup_shop():
	s.fresh_story_save()
	for key in ["rabbit_legs", "rabbit_tails", "rabbit_ears", "rabbit_powerup_purchases"]: host.save.erase(key)
	host.save.bucks = 400
	host.save.quests = {"q_steve_concert": {"step": 1, "n": 0.0, "v": 66}}
	var was_processing: bool = c.is_physics_processing()
	c.set_physics_process(false)
	var legs: Node = host.get_tree().get_first_node_in_group("rabbit_legs")
	if not s.check(legs != null, "Swamp Rabbit Legs are live in the exploration world"):
		c.set_physics_process(was_processing)
		return
	legs.mission_gift("q_mike_pizza")
	s.check(legs.count() == 1 and not c.powerup_purchased(), "a free mission pair is not a purchase")
	host.map.hide()
	s.clear_ui()
	host.menus.open_pause()
	await s.frames(1)
	var shortcut: Node = host.menus.pause_ui.find_child("ReedyRidesButton", true, false) if host.menus.pause_ui else null
	if s.check(shortcut != null, "pause Game has a prominent Reedy Rides shop button"):
		shortcut.pressed.emit()
		await s.frames(1)
		var store: Node = host.lifestyle.panel
		if s.check(store != null and store.name == "ReedyRides", "Reedy Rides opens during an active story mission"):
			s.check(store.category == "Gear" and store.CATEGORIES.slice(0, 2) == ["Gear", "Vehicles"] and store.items[0].kind == "legs", "shop opens on Gear with Vehicles second and Legs ready to buy")
			store.purchase.pressed.emit()
			s.check(legs.count() == 1 and store.purchase.text == "Yes, buy for 250", "the first press on Buy only asks")
			store.purchase.pressed.emit()
			s.check(legs.count() == 2 and int(host.save.bucks) == 150 and c.powerup_purchased() and int(host.save.quests.q_steve_concert.step) == 1, "buying the first 250-Buck pair counts, and Steve's chapter still waits at the talk")
	host.lifestyle.close_panel()
	if host.menus.pause_ui: host.menus.close_pause()
	var rows: Array = s.raw("res://explore/secrets.json").legs
	var clear := true
	for row in rows:
		var at := Vector2(row.pos[0], row.pos[2])
		clear = clear and host.FOCUS.contains(at) and not s.w._wet_at(at) and s.w._poly_at(at).is_empty()
	s.check(rows.size() == 3 and clear, "all three world pairs stand on dry reachable ground outside buildings")
	for key in ["rabbit_legs", "rabbit_tails", "rabbit_ears", "rabbit_powerup_purchases"]: host.save.erase(key)
	legs._apply_capacity()
	var progression: Node = host.lifestyle.progression
	var before_owned: Array = host.save.owned.duplicate()
	host.save.owned = ["jetpack"] + progression.FUEL_TIERS
	progression.apply(host.me())
	var top: Dictionary = progression.item("perk_swamp_tank_4")
	s.check(progression.FUEL_TIERS.size() == 4 and is_equal_approx(host.me().gear_fuel, 0.65) and is_equal_approx(host.me().gear_fuel * host.me().gear_climb_fuel, 0.30) and progression.lock_reason(top, {"owned": ["jetpack", "perk_swamp_tank"]}).contains("Tier 3"), "four Flight Reserve tiers improve climb efficiency while preserving cruise and purchase order")
	host.save.owned = before_owned
	progression.apply(host.me())
	c.set_physics_process(was_processing)

func _reset(done: Array):
	s.fresh_story_save()
	host.save.done = done.duplicate()
	host.save.story_completed = done.duplicate()
