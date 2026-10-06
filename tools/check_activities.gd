# Round B content, one offline session: loading tip, NPCs at 18:30, a dialogue choice and its effect,
# the whole first main-arc quest (q_first_wheels), a restaurant meal (buff + bucks), a hammock between two
# scattered trees, a Greenlink bus ride > 50 m, a BCycle rental, a photo file, the Cafe wardrobe.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_activities.gd
extends SceneTree

var main: Node
var p: Node3D
var c: Node3D
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s  (t=%ds)" % [name, "ok  " if pass_ else "FAIL", info, Time.get_ticks_msec() / 1000])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func goto(v: Vector3):
	p.global_position = v + Vector3.UP * 0.5
	p.velocity = Vector3.ZERO
	await frames(3)

# Shortest choice path from the dialogue start to the node carrying `effect`.
func path_to(dlg: Dictionary, effect: String) -> Array:
	var q := [[dlg.start, []]]
	var seen := {}
	while q:
		var e: Array = q.pop_front()
		if seen.has(e[0]): continue
		seen[e[0]] = true
		var node: Dictionary = dlg.nodes[e[0]]
		if effect in node.effects: return e[1]
		var vis: Array = c.choices(node)
		for i in vis.size():
			if vis[i].get("next") != null: q.append([vis[i].next, e[1] + [i]])
	return []

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tip: String = main.loading_tip()
	ok("tips", c == null and data_tips().has(tip), "loading tip: " + tip.left(60))
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()  # b35 integration: the title screen otherwise owns F (ControllerUI)
	p = main.me()
	c = main.content
	main.env.frozen = true  # the 20-minute day would move NPCs and the hour mid-check
	main.env.set_hour(18.5)
	await frames(2)
	ok("npcs", c.npcs.size() >= 20, "hour %.1f: %d of %d NPCs placed (rest at home in neighborhoods)" % [main.hour, c.npcs.size(), c.data.npcs.npcs.size()])
	# b35: First Wheels is a Rabbit Bucks gig now, open once the six story chapters (Knox last) are done
	main.save.done = Array(c.STORY_CHAIN).duplicate()
	main.save.story_completed = main.save.done.duplicate()
	c.spawn_npcs()
	await frames(2)
	# dialogue: June at 18:30 wanders the downtown SRT; walk up, F, follow choices to give_quest:q_first_wheels
	await goto(c.npcs.june_okafor.global_position + Vector3(1.0, 0, 0))
	Input.action_press("use"); await process_frame; Input.action_release("use"); await process_frame
	var dlg: Dictionary = c.data.dialogue[c.npc("june_okafor").dialogue_id]
	var route := path_to(dlg, "give_quest:q_first_wheels")
	var opened: bool = c.talk.visible and c.talk_npc == "june_okafor"
	for i in route:
		c.choose(i)
	ok("dialogue", opened and c.st().quests.has("q_first_wheels"), "F opened=%s choices %s -> active quests %s" % [opened, route, c.st().quests.keys()])
	c.close_talk()
	# quest: deliver cafe -> Unity Park, walk 2000 m, go to Travelers Rest, talk to Bev
	var b0: int = main.save.bucks
	await goto(c.place("swamp_rabbit_cafe"))
	await goto(c.place("unity_park"))
	var start := p.global_position
	p.mode = "walk"
	var walked := 0.0
	p.set_physics_process(false)  # scripted straight line: no collision push-back from the Unity Park landmarks
	while c.st().quests.has("q_first_wheels") and c.step("q_first_wheels").type == "ride_mode_distance" and walked < 2500:
		p.global_position += Vector3(0, 0, -0.5)  # 30 m/s scripted walk (under the 60 m/s teleport cap)
		walked += 0.5
		await physics_frame
	p.set_physics_process(true)
	await goto(c.place("travelers_rest_main_st"))
	var bev: Node3D = c.npcs.get("bev_tolliver")
	if bev: await goto(bev.global_position + Vector3(1.0, 0, 0))
	if bev: c.open_talk("bev_tolliver")
	c.close_talk()
	ok("quest", "q_first_wheels" in c.st().done and "bike" in main.save.owned, "q_first_wheels done=%s walked=%.0f m bucks +%d owned=%s msg=%s" % [
		"q_first_wheels" in c.st().done, walked, main.save.bucks - b0, main.save.owned, main.msg.left(70)])
	# restaurant: Swamp Rabbit Cafe cold brew (speed buff from the menu data)
	main.econ[1].bucks += 50
	var rid := "swamp_rabbit_cafe"
	var rp: Array = c.places.restaurants[rid]
	await goto(main.ground(Vector2(rp[0], rp[1])))
	var before: int = main.econ[1].bucks
	var near: String = c.near_restaurant(p.global_position)
	var i := 1
	c.buy(rid, i)
	await frames(2)
	var it: Dictionary = c.data.restaurants[rid].menu[i]  # the menu's own price and speed buff (Cold brew)
	ok("food", near == rid and it.buff.stat == "speed" and main.save.bucks == before - int(it.price) and absf(p.speed_mult - (1.0 + it.buff.amount / 100.0)) < 0.001, "at %s bought %s: bucks %d -> %d speed_mult=%.2f buff for %.0f s" % [
		near, c.data.restaurants[rid].menu[i].item, before, main.save.bucks, p.speed_mult, c.buff_until - main.clock])
	# hammock: two scattered trees 3-6 m apart
	var trees: PackedVector2Array = main.get_node("World").tree_spots
	var pair := []
	for a in trees.size():
		for b in range(a + 1, mini(a + 40, trees.size())):
			var d := trees[a].distance_to(trees[b])
			if d >= 3.0 and d <= 6.0 and not pair:
				pair = [trees[a], trees[b]]
	var h0: float = main.hour
	p.stamina = 0.2
	for t in pair:
		await goto(main.ground(t + Vector2(1.0, 0)))
		c.tree_use(p)
	await frames(2)
	var hglb: bool = not c.hammock.is_empty() and c.hammock.cloth.find_child("attach_a", true, false) != null
	ok("hammock", hglb and not c.hammock.is_empty() and p.hold_clip == "lie" and p.stamina == 1.0 and "Tip:" in main.msg,  # b36: resting no longer skips an hour (content.hang)
		"trees %s apart %.1f m -> resting=%s clip=%s stamina=%.1f hour %.1f->%.1f" % [pair.map(func(v): return v.snappedf(0.1)), pair[0].distance_to(pair[1]) if pair else -1.0,
		not c.hammock.is_empty(), p.rider_anim.current_animation if p.rider_anim else "-", p.stamina, h0, main.hour])
	c.use(p)  # get up
	# bus: wait at the first stop of the first route for a paused bus, board, ride
	var bus: Dictionary = c.buses[0]
	var t := 0
	while bus.pause <= 0.0 and t < 60 * 600:
		await physics_frame
		t += 1
	await goto(bus.node.global_position + Vector3(4, 0, 0))
	var boarded: bool = c.use(p) and c.riding == bus
	var from := p.global_position
	t = 0
	var steer := 0.0
	while t < 60 * 60 and (from.distance_to(p.global_position) < 60 or t < 60 * 30):
		await physics_frame
		steer = maxf(steer, absf(bus.steer))
		t += 1
	var rode := Vector2(from.x, from.z).distance_to(Vector2(p.global_position.x, p.global_position.z))
	c.use(p)  # get off at the next stop
	t = 0
	while c.riding and t < 60 * 300:
		await physics_frame
		t += 1
	# b36: the ride above can be a straight stretch (steer 0 there); the steering itself is checked along the whole route
	var probe := {"pts": bus.pts, "cum": bus.cum, "s": 0.0}
	while probe.s < bus.cum[-1]:
		steer = maxf(steer, absf(c.steer_angle(probe)))
		probe.s += 2.0
	var bus_em: int = bus.get("em", []).size()
	ok("bus", bus_em > 0 and boarded and rode > 50 and c.riding == null and bus.skel != null and steer > 0.01 and steer <= deg_to_rad(35.0) + 1e-4,
		"route %s glb=%s boarded=%s rode %.0f m, max steer %.1f deg, off at the next stop=%s" % [bus.route.name, bus.skel != null, boarded, rode, rad_to_deg(steer), c.riding == null])
	# Honor Tower elevator (F at the base -> deck, F on the deck -> base) and a playground slide
	var el: Array = main.get_node("World").elevators[0]
	await goto(el[0] + Vector3(2, 0, 2))
	c.use(p)
	await frames(2)
	var up_ok: bool = p.global_position.distance_to(el[1]) < 1.5
	var up_y: float = p.global_position.y - el[0].y
	c.use(p)
	await frames(2)
	var down_ok: bool = Vector2(p.global_position.x - el[0].x, p.global_position.z - el[0].z).length() < 6.0 and p.global_position.y < el[0].y + 3.0
	var sl: Array = main.get_node("World").slides[0]
	p.mode = "walk"
	p.global_position = sl[0]
	await frames(3)
	var riding: bool = not c.sliding.is_empty()
	await frames(120)
	var slid: bool = c.sliding.is_empty() and p.global_position.y < sl[0].y - 2.0
	ok("tower", up_ok and down_ok and riding and slid, "elevator up %.1f m -> deck=%s, down=%s; slide ride started=%s ended %.1f m lower" % [up_y, up_ok, down_ok, riding, sl[0].y - p.global_position.y])
	# museum visit (+25 once per game day) and the library book return (+10)
	var b1: int = main.save.bucks
	await goto(main.anchor("sigal_music_museum", "entrance", Vector3.ZERO) + Vector3(0.5, 0, 0))
	p.global_position = main.anchor("sigal_music_museum", "entrance", Vector3.ZERO) + Vector3(0.5, 0.2, 0)
	c.use(p)
	c.use(p)
	var b2: int = main.save.bucks
	p.global_position = main.anchor("hughes_main_library", "book_return", Vector3.ZERO) + Vector3(0.5, 0.2, 0)
	c.use(p)
	await frames(2)
	ok("visits", b2 - b1 == 25 and main.save.bucks - b2 == 10, "Sigal Music Museum twice -> +%d (once per day), book return -> +%d; %s" % [b2 - b1, main.save.bucks - b2, main.msg])
	# street props: a food truck menu, no trail counters (removed), a bench seat, the Saturday Market
	var wb: Node3D = main.get_node("World")
	main.econ[1].bucks += 30
	var ft: Array = wb.food_trucks[0]
	p.global_position = ft[2] + Vector3(0, 0.3, 0)
	var truck_rid: String = c.near_restaurant(p.global_position)
	var fb: int = c.st().bucks  # paid exactly the menu price (a park discovery at the truck may pay out in the same frames)
	var bought: bool = c.buy(truck_rid, 0)
	var paid: int = fb - c.st().bucks
	await frames(2)
	var truck_ok: bool = truck_rid.begins_with("food_truck") and bought and paid == int(c.data.restaurants[truck_rid].menu[0].price)
	var counter_ok: bool = wb.counters.is_empty() and not c.has_method("counter_text")  # world-content round: trail counters removed everywhere
	var seat: Array = wb.seats[0]
	p.global_position = seat[0] + Vector3(0.3, 0, 0)
	c.use(p)
	var sat: bool = p.hold_clip == "sit" and c.sitting
	c.use(p)
	var ev: Node = main.get_node_or_null("/root/Events")  # Events owns the calendar: the first market Saturday
	var sat_day := 5
	if ev:
		for d in 400:
			if ev.match_when(ev.defs.saturday_market.when, d, 9.0):
				sat_day = d
				break
	main.env.day = sat_day
	main.env.set_hour(9.0)
	await frames(30)  # Events refreshes every 0.25 s
	var open_ok: bool = wb.market_tents.all(func(t): return t.visible) and (ev == null or ev.is_active("saturday_market"))
	main.env.set_hour(13.0)
	await frames(30)
	var closed_ok: bool = wb.market_tents.all(func(t): return not t.visible)
	main.env.day = 0
	main.env.set_hour(18.5)
	ok("props", truck_ok and counter_ok and sat and open_ok and closed_ok, "%s menu bought (%d -> %d, paid %d); %s; bench sit=%s; Saturday Market day %d 9:00 open=%s 13:00 closed=%s" % [
		ft[0], fb, main.save.bucks, paid, main.msg.left(50), sat, sat_day, open_ok, closed_ok])
	# Park Finder: Ella Mae Logan Park pays once (pocket 150), the checklist counts it, total = the parks file
	var em_park = c.park("Ella Mae Logan Park")
	var ec: Vector2 = Vector2(em_park.c[0], em_park.c[1])
	p.global_position = main.ground(ec) + Vector3.UP * 0.5
	var pb: int = main.save.bucks
	var pf0: Array = c.parks_found()
	await frames(70)
	var got1: int = main.save.bucks - pb
	var pf1: Array = c.parks_found()
	var banner_txt: String = c.banner.text
	p.global_position = main.ground(ec + Vector2(300, 300)) + Vector3.UP * 0.5
	await frames(70)
	p.global_position = main.ground(ec) + Vector3.UP * 0.5
	await frames(70)
	var got2: int = main.save.bucks - pb - got1
	main.map.visible = true
	main.map.refresh_parks()
	var total_file: int = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")).parks.size()
	var focus_script = load("res://world/focus.gd")
	var focused_parks: bool = c.places.parks.all(func(pk): return focus_script.contains(Vector2(pk.c[0], pk.c[1])))
	ok("parks", got1 == 150 and got2 == 0 and pf1[0] == pf0[0] + 1 and c.places.parks.size() == total_file and total_file == 65 and focused_parks and c.park("Monaghan Park") == null and "Ella Mae Logan" in banner_txt,
		"Ella Mae Logan Park +%d then +%d; found %d -> %d of %d; map checklist '%s'; banner '%s'" % [got1, got2, pf0[0], pf1[0], total_file, main.map.park_count.text, banner_txt.replace("\n", " / ").left(70)])
	main.map.visible = false
	# neighborhood banner on first entry this session, NPC neighborhood schedule points resolve inside polygons
	var nbp = c.neighborhood("north_main")
	var inside: bool = nbp != null and c.in_rings(nbp.rings, c._point_in(nbp))
	c.seen_nb.clear()
	p.global_position = main.ground(c._point_in(nbp)) + Vector3.UP * 0.5
	await frames(70)
	ok("hoods", inside and c.banner.text.begins_with("Now entering"), "neighborhood:north_main -> %s (point inside=%s); banner '%s'" % [
		nbp.name if nbp else "-", inside, c.banner.text.replace("\n", " / ").left(80)])
	# BCycle
	var st: Array = c.places.bcycle[0].xz
	await goto(main.ground(Vector2(st[0], st[1])))
	p.mode = "walk"
	main.econ[1].owned.erase("bike")
	p.allowed = ["walk"]
	var docked0: int = main.get_node("World").bcycle_docks[0][1].filter(func(b): return b.visible).size()
	var rented: bool = c.use(p) and p.mode in ["bike", "ebike"] and p.mode in p.allowed and main.save.get("bcycle_rented", false)  # BCycle's fleet is e-bikes now  # b36: rentals have no time limit now
	var docked1: int = main.get_node("World").bcycle_docks[0][1].filter(func(b): return b.visible).size()
	ok("bcycle", rented and docked1 == docked0 - 1, "%s -> mode=%s rental %.0f s, docked bikes %d -> %d" % [c.places.bcycle[0].name, p.mode, c.rental_until - main.clock, docked0, docked1])
	# photo mode
	var n0: int = DirAccess.get_files_at("user://photos").size() if DirAccess.dir_exists_absolute("user://photos") else 0
	c.toggle_photo(p)
	var hud_off: bool = not main.hud.get_parent().visible
	await c.toggle_photo(p)
	var n1: int = DirAccess.get_files_at("user://photos").size()
	ok("photo", hud_off and n1 == n0 + 1 and main.hud.get_parent().visible, "HUD hidden=%s files %d -> %d, %s" % [hud_off, n0, n1, main.msg])
	# wardrobe at the Cafe counter
	await goto(main.counter())
	main.wear.rpc_id(1, "furman")
	await frames(2)
	ok("wardrobe", p.outfit == "furman" and main.save.outfit == "furman" and main.shop.visible, "shop visible=%s outfit=%s" % [main.shop.visible, p.outfit])
	# Off-corridor legacy content remains in source JSON but cannot become a new or
	# active travel target in the focused world. Keep the in-corridor main arc.
	var focus_places: bool = ["judson_mill", "poe_mill", "union_bleachery", "dunean_mill"].all(func(id): return c.place(id) == null)
	var off_quest: Dictionary = c.data.quests.q_barista_rush
	var focused_arc: bool = c.quest_reachable(c.data.quests.q_first_wheels) and c.quest_reachable(c.data.quests.q_pilot_licence)
	var quest_gate: bool = not c.quest_reachable(off_quest) and not c.quest_reachable(c.data.quests.q_sightseeing_flight)
	c.start_quest(off_quest.id)
	quest_gate = quest_gate and not c.st().quests.has(off_quest.id)
	c.st().quests[off_quest.id] = {"step": 1, "n": 0.0}  # old save, already headed to Poe Mill
	c._quest_tick(p, 0.016)
	quest_gate = quest_gate and c.st().quests.has(off_quest.id) and c.st().quests[off_quest.id].step == 1
	c.st().quests.erase(off_quest.id)
	ok("focus", focus_places and focused_arc and quest_gate, "off-map landmarks blocked=%s, current arc=%s, unavailable and stale quests inert=%s" % [focus_places, focused_arc, quest_gate])
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)

func data_tips() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips.map(func(t): return t.text)
