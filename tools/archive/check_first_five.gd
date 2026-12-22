# The first five minutes, scripted through the real UI and input paths: title -> New Game -> Game Slots -> an empty
# slot -> Story (the slot's scene reload is emulated on this instance: tools/harness_slots.gd) -> the opening scene
# starts over the loading screen and is skipped like a player holding Esc -> it fades into Hot Pizza, Cool Ride
# (q_mike_pizza) already accepted, the rider beside Main St Mike at 18:30 in fall (loading tip shown; the calendar
# pinned to Tue 1 Sep 2026, so tonight is a Greenville Drive game night) -> the first-steps welcome panel, skipped ->
# walk to Mike and talk (F) -> map fast travel to Unity Park -> F at the Honor Tower base (elevator) -> jump off the
# deck and glide down (map fast travel refused in the air) -> swim in a Reedy reach by the park and climb out -> fast
# travel to Fluor Field (the game night's go_to bonus, exactly +60 once) -> map "Call a Bike Taxi" -> the listed
# destination with the shortest ride -> F to board -> ride, exact fare -> the Springer St tunnel (crowd trail walkers
# there are on the SRT connector, on the tunnel floor under S Church St) -> fast travel near the Cafe and walk the
# rest -> buy a coffee -> hang a hammock between two trees (a rest no longer skips the clock) -> the pause menu's
# time of day to 21:30 -> stars on and lamps lit -> save; under 300 s of game time.
# Then co-op: Esc -> Quit to title -> Save and return -> Co-op -> Host co-op; a second headless process (this script
# with -- --ff-join=<dir>, started at the beginning so its title is up meanwhile) joins by the six-letter code, builds
# its world after joining, and must get the host's season, events and clock (< 1 s). Every step is timed in game
# seconds (physics clock). Backs up and restores user://save.json, the slot files, calendar.json and events_shared.json.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_first_five.gd
extends SceneTree

var main: Node
var p: Node3D
var c: Node3D
var bad := 0
var t0 := 0.0

func step(name: String, pass_: bool, info: String):
	print("%-9s %s  t=%5.1f s  %s" % [name, "ok  " if pass_ else "FAIL", main.clock - t0, info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func until(cond: Callable, secs: float) -> bool:  # real seconds (the co-op peer runs in real time)
	var t := Time.get_ticks_msec() + secs * 1000
	while not cond.call():
		if Time.get_ticks_msec() > t:
			return false
		await physics_frame
	return true

func put(v: Vector3):
	p.global_position = v
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(8)

func face(d: Vector2):
	p.rotation = Vector3(0, atan2(-d.x, -d.y), 0)

var other_finds := []  # found entries since the last finds_paid() that are neither parks nor lore cards
func finds_paid(found0: Array) -> int:  # bucks for what the rider discovered on the way since found0: Park Finder + lore cards
	var n := 0
	other_finds = []
	for f in main.save.get("found", []):
		if f in found0:
			continue
		if f.begins_with("park:"):
			n += int(c.PARK_BUCKS.get(c.park(f)["class"], 0))
		elif f.begins_with("lore:"):
			n += load("res://events/lore.gd").BUCKS  # b36: load, not preload (a preload compiled ui/hud.gd before the autoload globals under -s)
		else:
			other_finds.append(f)
	return n

func press(action: String):
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)
	await physics_frame

# A rider-wide (0.45 m sphere) straight path between two points, 1 m up, hits nothing.
func clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = 0.45
	q.transform = Transform3D(Basis(), a)
	q.motion = b - a
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.cast_motion(q)[0] >= 1.0

# Walk (walk mode, sprint held) toward a point along the ground; returns meters covered.
func walk_to(target: Vector3, stop: float) -> float:
	var d0 := 0.0
	var start := p.global_position
	p.mode = "walk"
	var n := 0
	var best := INF
	var stuck := 0
	var side := 1.0
	while Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length() > stop and n < 60 * 60:
		var to := Vector2(target.x - p.global_position.x, target.z - p.global_position.z).normalized()
		var left := Vector2(p.global_position.x - target.x, p.global_position.z - target.z).length()
		if left < best - 0.05:
			best = left
			stuck = 0
		else:
			stuck += 1
		if stuck > 20:  # blocked (a trunk, a bench, a wall): step around it like a player would
			to = (to + to.orthogonal() * side * 1.5).normalized()
			if stuck > 60:
				side = -side
				stuck = 0
		var next := Vector2(p.global_position.x, p.global_position.z) + to * 9.0 / 60.0  # sprint pace, scripted
		p.global_position = main.ground(next) + Vector3.UP * 0.1
		p.rotation.y = atan2(-to.x, -to.y)
		n += 1
		await physics_frame
	return start.distance_to(p.global_position)

const KEEP := ["user://save.json", "user://calendar.json", "user://events_shared.json", "user://slots.json",
	"user://slot_1.json", "user://slot_2.json", "user://slot_3.json", "user://slot_4.json", "user://slot_5.json", "user://slot_6.json"]

func _initialize():
	# a script error stops this coroutine but not the SceneTree: never sit until an outer timeout
	create_timer(3300.0).timeout.connect(func(): print("first_five: watchdog, a step stalled or errored (see SCRIPT ERROR above)\nFAIL"); quit(1))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ff-join="):
			await _join(a.trim_prefix("--ff-join="))
			return
	var backup := {}
	for f in KEEP:
		backup[f] = FileAccess.get_file_as_string(f) if FileAccess.file_exists(f) else null
	for f in KEEP:
		if f != "user://calendar.json": DirAccess.remove_absolute(f)
	FileAccess.open("user://calendar.json", FileAccess.WRITE).store_string(JSON.stringify({"year": 2026, "month": 9}))
	var ev: Node = root.get_node("Events")
	ev.epoch = {"year": 2026, "month": 9}  # the autoload read calendar.json before this script ran
	var dir := OS.get_user_data_dir().path_join("first_five_coop")
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["code", "client.json", "host.done", "client.log"]:
		DirAccess.remove_absolute(dir.path_join(f))
	var me_script := ProjectSettings.globalize_path("res://").path_join("../tools/check_first_five.gd").simplify_path()
	var pid := OS.create_process("sh", ["-c", "exec '%s' --headless --path '%s' -s '%s' -- --ff-join='%s' > '%s' 2>&1" % [OS.get_executable_path(),
		ProjectSettings.globalize_path("res://"), me_script, dir, dir.path_join("client.log")]])
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tip: String = main.menus.get_node("Loading/Tip").text if main.menus.has_node("Loading/Tip") else ""
	var n := 0
	while main.menus.title_ui == null and n < 900:
		await process_frame
		n += 1
	t0 = main.clock
	step("title", main.menus.title_ui != null and main.menus.title_ui.find_child("Continue", true, false).disabled, "title up, Continue disabled with no save, loading tip: %s" % tip.left(50))
	# b36: New Game -> Game Slots -> an empty slot -> Story; the slot's scene reload is done on this instance
	var started: bool = load("res://../tools/harness_slots.gd").new_game(self, main, "Story")
	if not started: print("first_five: the title's New Game flow did not reach begin()")
	# the opening scene starts over the loading screen (content/cutscenes.gd start_opening)
	var cs: Node = main.cutscenes
	var saw_tip := false
	var saw_cards := false
	n = 0
	while (main.me() == null or main.begin_pending) and n < 6000:
		saw_tip = saw_tip or (main.menus.has_node("Loading/Tip") and main.menus.get_node("Loading/Tip").text != "" and main.menus.has_node("Loading/Status/Text"))  # one fact line + the status line (ui/menus.gd)
		saw_cards = saw_cards or (cs != null and cs.phase == "cards")
		await process_frame
		n += 1
	p = main.me()
	c = main.content
	cs = main.cutscenes
	# skip it like a player holding Esc once the world beats begin (the skip pill emits `skipped`)
	await until(func(): return cs == null or cs.phase in ["world", ""], 120)
	var in_world: bool = cs != null and cs.phase == "world"
	if cs and cs.active() and cs.view: cs.view.skipped.emit()
	var ended: bool = await until(func(): return cs == null or not cs.active(), 60)
	await frames(2)
	step("opening", started and saw_cards and in_world and ended and c.st().get("quests", {}).has("q_mike_pizza") and "opening" in main.save.get("cutscenes_seen", []) and not p.parked,
		"cards over the loading screen=%s, world beats=%s, skipped -> ended=%s, quests %s" % [saw_cards, in_world, ended, c.st().get("quests", {}).keys()])
	var found_parks: Array = main.save.get("found", []).filter(func(f): return f.begins_with("park:"))
	var park_paid := 0  # spawning inside a park discovers it (Park Finder)
	for f in found_parks:
		park_paid += int(c.PARK_BUCKS.get(c.park(f)["class"], 0))
	var mike: Node3D = c.npcs.get("main_st_mike")
	var at_mike: float = Vector2(p.global_position.x - mike.global_position.x, p.global_position.z - mike.global_position.z).length() if mike else INF
	step("spawn", p != null and at_mike < 20.0 and main.env.season == "fall" and absf(main.env.hour - 18.5) < 0.25 and saw_tip and main.save.bucks == main.STARTER_BUCKS + park_paid and not main.free_play(),
		"%.0f m from Main St Mike (a Story slot starts at the first mission), %s %.2f h, loading tip seen=%s, bucks=%d (starter %d + Park Finder %s %d)" % [at_mike, main.env.season, main.env.hour, saw_tip, main.save.bucks, main.STARTER_BUCKS, found_parks, park_paid])
	# the first-steps welcome panel (ui/onboarding.gd): offered once on a fresh slot; Skip tips, like a player who knows the keys
	var ob = main.lifestyle.guide.onboarding if main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.get("onboarding") else null
	var offered: bool = ob != null and await until(func(): return ob.stage == "welcome" and ob.panel.visible, 15)
	var welcome_parks: bool = offered and p.parked
	if offered: ob.secondary.pressed.emit()
	await frames(3)
	step("welcome", offered and welcome_parks and ob.stage == "done" and not p.parked and main.save.get("first_steps", "") == "skipped",
		"welcome panel offered=%s (rider held=%s), Skip tips -> stage %s, first_steps=%s" % [offered, welcome_parks, ob.stage if ob else "-", main.save.get("first_steps", "")])
	await frames(20)  # Events refreshes every 0.25 s
	step("event", ev.date_text() == "Tue Sep 1" and ev.active == ["drive_game_night"] and ev.banner == "Tonight: Greenville Drive at Fluor Field",
		"%s: active %s, banner \"%s\"" % [ev.date_text(), ev.active, ev.banner])
	# walk up to Mike and talk (F): the mission he handed over in the opening is under way
	var walked := await walk_to(mike.global_position, 2.0)
	await press("use")
	var talking: bool = c.talk.visible and c.talk_npc == "main_st_mike"
	step("walk+talk", talking, "walked %.0f m to %s, dialogue open" % [walked, c.npc("main_st_mike").name])
	c.close_talk()
	await frames(3)
	step("quest", c.st().quests.size() == 1 and c.st().quests.has("q_mike_pizza") and not c.talk.visible, "on %s (%s)" % [c.st().quests.keys(), c.data.quests.q_mike_pizza.title])
	# map fast travel to Unity Park, by the Honor Tower
	var w0t: Node3D = main.get_node("World")
	var tower0: Array = w0t.elevators[0] if w0t.elevators else [main.lm.unity_park, main.lm.unity_park]
	main.map.travel.emit(Vector2(tower0[0].x, tower0[0].z) + Vector2(12, 12))
	await frames(10)
	# the Honor Tower: F at the base takes the elevator up; jump off the deck and glide down
	var ix: Node = root.get_node("Interact")
	ix.enabled = true  # inert under --headless unless a check turns it on
	var w: Node3D = main.get_node("World")
	var tower: Array = w.elevators[0] if w.elevators else [Vector3.ZERO, Vector3.ZERO]
	walked = await walk_to(tower[0], 4.0)
	await press("use")
	var up_ok: bool = p.global_position.distance_to(tower[1]) < 1.0
	var g: Node = ix.glide
	await frames(10)
	face(Vector2(tower[1].x - tower[0].x, tower[1].z - tower[0].z).normalized())
	var l0: int = g.landings
	await press("jump")
	var launched: bool = g.active
	var air_at := p.global_position
	main.map.travel.emit(Vector2(main.lm.swamp_rabbit_cafe.x, main.lm.swamp_rabbit_cafe.z))  # refused mid-glide
	await frames(3)
	var blocked: bool = g.active and p.global_position.distance_to(air_at) < 40.0 and main.msg == "No fast travel during a mini-game."
	n = 0
	while g.active and n < 60 * 90:
		await physics_frame
		n += 1
	step("glide", w.elevators.size() > 0 and up_ok and launched and blocked and not g.active and g.landings == l0 + 1 and -g.last_vy < 3.0 and g.hard == 0,
		"walked %.0f m to the Honor Tower, elevator to the deck (y %.1f)=%s, launched=%s, map travel refused mid-air=%s; landed after %.1f s %.0f m out at %.2f m/s down" % [
		walked, tower[1].y, up_ok, launched, blocked, n / 60.0, Vector2(p.global_position.x - tower[1].x, p.global_position.z - tower[1].z).length(), -g.last_vy])
	# a swim in the Reedy by the park: into a deep reach, climb out at the bank
	var sw: Node = ix.swim
	var reach := Vector2.ZERO
	var bank := Vector2.ZERO
	var up2 := Vector2(main.lm.unity_park.x, main.lm.unity_park.z)
	for line in main.wj.river:
		for k in range(0, line.size() - 1):
			var a := Vector2(line[k][0], line[k][1])
			var a2 := Vector2(line[k + 1][0], line[k + 1][1])
			if a.distance_to(up2) > 900.0 or a.distance_to(a2) < 8.0 or sw.water_at(a).kind != "river" or sw.water_at(a).depth < 1.9:
				continue
			var side := (a2 - a).normalized().orthogonal()
			if sw.water_at(a + side * 10.0).depth == 0.0 and w.terrain.height(a.x + side.x * 10.0, a.y + side.y * 10.0) - sw.water_at(a).surface < 0.8:
				reach = a
				bank = side
				break
		if reach != Vector2.ZERO:
			break
	p.mode = "walk"
	await put(main.ground(reach - bank * 0.5) + Vector3.UP * 0.15)
	var swimming: bool = sw.swimming
	var ex0: int = sw.exits
	face(bank)
	Input.action_press("move_forward")
	n = 0
	while (sw.swimming or sw._clip_t > 0.0) and n < 60 * 25:
		await physics_frame
		n += 1
	Input.action_release("move_forward")
	await frames(5)
	step("swim", reach != Vector2.ZERO and reach.distance_to(up2) <= 900.0 and swimming and not sw.swimming and sw.exits == ex0 + 1 and sw.water_at(Vector2(p.global_position.x, p.global_position.z)).depth < 1.2,
		"Reedy reach %.0f m from Unity Park: swimming=%s, climbed out after %.1f s (exits %d)" % [reach.distance_to(up2), swimming, n / 60.0, sw.exits])
	# tonight's calendar event: fast travel to Fluor Field, the game night pays its Fly Ball go_to bonus once
	var ekey: String = ev._key("drive_game_night", "Fly Ball")
	var bk2: int = main.save.bucks
	var found2: Array = main.save.get("found", []).duplicate()
	main.map.travel.emit(Vector2(main.lm.fluor_field.x, main.lm.fluor_field.z))
	n = 0
	while ekey not in main.save.get("found", []) and n < 600:
		await physics_frame
		n += 1
	await frames(30)
	var bonus: int = main.save.bucks - bk2 - finds_paid(found2)
	step("gamenight", ev.is_active("drive_game_night") and other_finds == [ekey] and bonus == 60 and not load("res://interact/fly_ball.gd").on_grass(main.lmx.fluor_field, p.global_position) and not main.fly.has(1),
		"%.2f h at Fluor Field (infield, no Fly Ball round started): %s claimed once, +%d Rabbit Bucks" % [main.env.hour, ekey, bonus])
	# crowds, downtown: the map's "Call a Bike Taxi" -> the listed destination with the shortest ride -> F -> ride, exact fare
	var crowd: Node = root.get_node("Crowd")
	var cab: Node = crowd.pedicab
	var agents_here: int = crowd.agents.filter(func(ag): return ag.xz.distance_to(Vector2(p.global_position.x, p.global_position.z)) < crowd.RING).size()
	main.map.visible = true
	var call_btn: Button = main.map.find_children("*", "Button", true, false).filter(func(b): return b.text == "Call a Bike Taxi")[0]
	call_btn.pressed.emit()
	main.map.visible = false
	var dests: Array = cab.phone.find_children("*", "Button", true, false).filter(func(b): return b.text != "Close") if cab.phone else []
	var here2 := Vector2(p.global_position.x, p.global_position.z)
	var ride_m := func(b: Button) -> float:  # the phone lists landmarks by name: pick the shortest ride, like a player eyeing the map
		for id in cab.names:
			if b.text.begins_with(cab.names[id] + "  (") and main.lm.has(id):
				return cab.route(here2, Vector2(main.lm[id].x, main.lm[id].z)).len
		return INF
	dests.sort_custom(func(x, y): return ride_m.call(x) < ride_m.call(y))
	var dest_label: String = dests[0].text if dests else "-"
	var bk1: int = main.save.bucks
	var found1: Array = main.save.get("found", []).duplicate()
	if dests: dests[0].pressed.emit()
	var t_call := 0
	while cab.job.get("state") == "dispatch" and t_call < 60 * 70:
		await physics_frame
		t_call += 1
	var waiting: bool = cab.job.get("state") == "wait"
	await press("use")
	var riding: bool = cab.job.get("state") == "ride"
	var fare: int = cab.job.get("fare", -1)
	var ride_len: float = cab.job.cab.line.len if riding else 0.0
	var dest_id: String = cab.job.get("dest", "")
	var t_ride := 0
	while cab.job.get("state") == "ride" and t_ride < 60 * 240:
		await physics_frame
		t_ride += 1
	await frames(3)
	var drop_d: float = Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(main.lm[dest_id].x, main.lm[dest_id].z)) if dest_id else INF
	var paid: int = bk1 - main.save.bucks + finds_paid(found1)
	step("taxi", agents_here > 0 and dests.size() > 1 and waiting and t_call <= 60 * 60 and riding and fare == maxi(cab.MIN_FARE, roundi(ride_len / 1000.0 * cab.PER_KM)) and cab.job.is_empty() \
		and cab.rides_done == 1 and paid == fare and other_finds.is_empty() and cab.last_fare == fare and drop_d < 40.0 and not p.parked,
		"%d crowd agents around Fluor Field; called \"%s\" from the map, cab here in %.1f s, boarded with F, %.0f m ride in %.1f s, fare %d (paid %d net of finds %s), dropped %.0f m from %s" % [
		agents_here, dest_label, t_call / 60.0, ride_len, t_ride / 60.0, fare, paid, main.save.found.filter(func(f): return f not in found1), drop_d, dest_id])
	# the Springer St tunnel is on the trail network now: crowd trail walkers spawned there are on the SRT connector,
	# and a walker in the tunnel is on its floor, under S Church St's embankment
	var tun: Node3D = w.landmarks.springer_street_tunnel
	var txz := Vector2(tun.global_position.x, tun.global_position.z)
	var conn: int = main.wj.get("connectors", [-1])[0]
	var a0: int = crowd.agents.size()
	for i in 6:
		crowd.spawn("trail", txz, 0.0)
	var mine: Array = crowd.agents.slice(a0)
	var y_floor: float = main.ground(txz, true).y
	var y_road: float = main.ground(txz).y
	for ag in mine:
		crowd.agents.erase(ag)
	step("tunnel", mine.size() > 0 and mine.all(func(ag): return ag.li == conn) and absf(y_floor - (tun.global_position.y + 0.16)) < 0.02 and y_road - y_floor > 4.5,
		"%d trail walkers spawned at the tunnel, on the connector (line %d): %s; trail ground in the tunnel %.2f m (floor %.2f), road ground over it %.2f m" % [
		mine.size(), conn, mine.all(func(ag): return ag.li == conn), y_floor, tun.global_position.y, y_road])
	# to the Cafe: map fast travel to 150 m out, then on foot
	var front: Vector3 = main.lmx.swamp_rabbit_cafe * Vector3(0, 0, -20)  # the open (patio) side of the Cafe
	# drop point: 60..130 m out with a clear line of walk to the Cafe front, like a player picking a map spot
	var out := (Vector2(front.x, front.z) - Vector2(main.lm.swamp_rabbit_cafe.x, main.lm.swamp_rabbit_cafe.z)).normalized()
	var drop := Vector2(front.x, front.z) + out * 130.0
	var space := p.get_world_3d().direct_space_state
	for r in [130.0, 100.0, 80.0, 60.0]:
		var found := false
		for k in 24:
			var cand: Vector2 = Vector2(front.x, front.z) + out.rotated((k - 12) * 0.13) * r
			var from: Vector3 = main.ground(cand) + Vector3.UP * 1.0
			var ray := PhysicsRayQueryParameters3D.create(from, front + Vector3.UP * 1.0)
			ray.exclude = [p.get_rid()]
			if space.intersect_ray(ray).is_empty():
				drop = cand
				found = true
				break
		if found:
			break
	main.map.travel.emit(drop)
	await frames(3)
	var tw := 0
	while tw < 1200 and Vector2(p.global_position.x, p.global_position.z).distance_to(drop) > 40.0:  # b36: travel awaits the async teleport
		await process_frame
		tw += 1
	walked = await walk_to(front, 1.0)
	walked += await walk_to(main.door(), 1.0)
	step("cafe", c.near_restaurant(p.global_position) == "swamp_rabbit_cafe", "map travel + %.0f m on foot to the Cafe" % walked)
	await press("use")
	var menu_open: bool = c.menu.visible
	var coffee := -1
	var items: Array = c.data.restaurants.swamp_rabbit_cafe.menu
	for i in items.size():
		if "brew" in items[i].item.to_lower() or "coffee" in items[i].item.to_lower(): coffee = i
	var b0: int = main.save.bucks
	(c.menu.get_child(coffee + 1) as Button).pressed.emit()
	await frames(2)
	step("coffee", menu_open and main.save.bucks == b0 - items[coffee].price and p.speed_mult > 1.0, "menu opened with F, bought %s: bucks %d -> %d, speed x%.2f" % [items[coffee].item, b0, main.save.bucks, p.speed_mult])
	# hammock between the two nearest trees 3-6 m apart
	var trees: PackedVector2Array = main.get_node("World").tree_spots
	await walk_to(front, 1.0)  # back out the open side before heading to the trees
	var here := Vector2(p.global_position.x, p.global_position.z)
	var pair := []
	var bestd := INF
	for a in trees.size():
		if trees[a].distance_to(here) > 800: continue
		if trees[a].distance_to(here) > bestd: continue
		var ta: Vector3 = main.ground(trees[a] + Vector2(1.0, 0)) + Vector3.UP * 1.0
		if not clear(p.global_position + Vector3.UP, ta): continue  # a clear walk, like a player would pick
		var clear_b := -1
		for b2 in trees.size():
			if b2 != a and trees[b2].distance_to(trees[a]) >= 3.0 and trees[b2].distance_to(trees[a]) <= 6.0:
				if clear(ta, main.ground(trees[b2] + Vector2(1.0, 0)) + Vector3.UP * 1.0) or clear(p.global_position + Vector3.UP, main.ground(trees[b2] + Vector2(1.0, 0)) + Vector3.UP * 1.0):
					clear_b = b2
					break
		if clear_b < 0:  # no swept-clear partner: take the nearest one and let walk_to step around
			for b4 in trees.size():
				if b4 != a and trees[b4].distance_to(trees[a]) >= 3.0 and trees[b4].distance_to(trees[a]) <= 6.0:
					clear_b = b4
					break
		if clear_b < 0: continue
		pair = [trees[a], trees[clear_b]]
		bestd = trees[a].distance_to(here)
		continue
		for b in trees.size():
			if a != b and trees[b].distance_to(trees[a]) >= 3.0 and trees[b].distance_to(trees[a]) <= 6.0 and trees[a].distance_to(here) < bestd:
				pair = [trees[a], trees[b]]
				bestd = trees[a].distance_to(here)
	if pair.is_empty() or bestd > 200.0:  # perf round: the city tree inventory's trunks block the swept test near the Cafe
		# (colliders exist only within 300 m of the rider, so the first "clear" pair lay beyond, out of lamp range): the
		# nearest 3-6 m pair, and walk_to steps round what is in the way
		# nearest 3-6 m pair within 200 m with a clear ray from the rider (a trunk beside the rider fails every sphere cast)
		var w0: Node = main.get_node("World")
		var ray_space := p.get_world_3d().direct_space_state
		var cand := []
		for a2 in trees.size():
			if trees[a2].distance_to(here) <= 200.0:
				cand.append(a2)
		cand.sort_custom(func(x, y): return trees[x].distance_to(here) < trees[y].distance_to(here))
		for a2 in cand:
			var tq := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP, main.ground(trees[a2] + Vector2(1.0, 0)) + Vector3.UP * 1.0, 0xFFFFFFFF, [p.get_rid()])
			if not ray_space.intersect_ray(tq).is_empty():
				continue
			var partner := -1
			for b3 in (w0.trees_near(trees[a2], 6.0) if w0.has_method("trees_near") else []):
				if b3 != a2 and b3 < trees.size() and trees[b3].distance_to(trees[a2]) >= 3.0:
					partner = b3
					break
			if partner >= 0:
				pair = [trees[a2], trees[partner]]
				bestd = trees[a2].distance_to(here)
				break
	var h_walk: float = main.env.hour
	for tr in pair:
		await walk_to(main.ground(tr + Vector2(1.0, 0)), 0.5)
		await press("use")
	var h_hang: float = main.env.hour
	step("hammock", not c.hammock.is_empty() and p.hold_clip == "lie" and h_hang - h_walk < 0.1,
		"walked to two trees %.1f m apart (%.0f m from the Cafe), resting; hour %.2f -> %.2f (b36: a rest no longer skips an hour)" % [pair[0].distance_to(pair[1]) if pair else -1.0, bestd, h_walk, h_hang])
	await press("use")  # get up
	# night: Esc -> World -> the time of day slider to 21:30 (the clock no longer jumps on a rest)
	await press("pause")
	var pu: Control = main.menus.pause_ui
	if pu and pu.find_child("WorldTab", true, false): pu.find_child("WorldTab", true, false).pressed.emit()
	var sl: HSlider = main.menus.slider
	var slider_shown: bool = sl != null and sl.is_visible_in_tree()
	if sl: sl.value = 21.5
	if pu and pu.find_child("Resume", true, false): pu.find_child("Resume", true, false).pressed.emit()
	await frames(20)  # lamp pool re-targets every 0.25 s
	var wn: Node3D = main.get_node("World")
	var lit: int = wn.lit_lamps + wn.lit_cobras + wn.lit_porches + wn._hero_lit(p.cam.global_position if p.get("cam") else p.global_position)  # pool lamps, cobras, porches, hero lights (Mobile: 8 per mesh)
	step("night", slider_shown and main.menus.pause_ui == null and not paused and main.env.stars_alpha() > 0.0 and lit > 0,
		"pause World slider shown=%s -> %.2f h, sun %.1f deg, stars %.2f, lamps lit nearby %d" % [slider_shown, main.env.hour, main.env.sun_elevation(), main.env.stars_alpha(), lit])
	main.save_time()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	var ok_save: bool = saved is Dictionary and saved.time.season == "fall" and absf(saved.time.hour - main.env.hour) < 0.01 and saved.quests.size() == 1 \
		and int(saved.time.day) == 0 and ev.date_text() == "Tue Sep 1" and main.SAVE.begins_with("user://slot_")
	step("save", ok_save, "%s time=%s (%s) quests=%s bucks=%d" % [main.SAVE, saved.time if saved is Dictionary else {}, ev.date_text(), saved.get("quests", {}).keys() if saved is Dictionary else [], saved.bucks if saved is Dictionary else -1])
	var total: float = main.clock - t0
	step("total", total < 300.0, "%.1f s of game time (limit 300: the first five minutes)" % total)
	# co-op: Esc -> Quit to title -> Co-op -> Host co-op; the friend's process joins with the code
	var net: Node = root.get_node("Net")
	net.my_name = "Host"
	await press("pause")
	var quit_btn: Button = main.menus.pause_ui.find_child("Quittotitle", true, false) if main.menus.pause_ui else null
	if quit_btn: quit_btn.pressed.emit()
	await frames(2)
	var conf: Node = main.menus.pause_ui.find_child("Confirm", true, false) if main.menus.pause_ui else null  # b36: Quit to title asks first
	var sure: Button = conf.find_child("Ok", true, false) if conf else null
	if sure: sure.pressed.emit()
	await frames(5)
	var tb: Array = main.menus.title_ui.find_children("*", "Button", true, false) if main.menus.title_ui else []
	var coop_btn: Array = tb.filter(func(b): return b.text == "Co-op")
	var host_btn: Array = tb.filter(func(b): return b.text.begins_with("Host co-op"))
	if coop_btn: coop_btn[0].pressed.emit()
	var shown: bool = host_btn.size() == 1 and host_btn[0].is_visible_in_tree()
	if host_btn: host_btn[0].pressed.emit()
	var hosted := await until(func(): return net.is_host() and main.me() != null and main.menus.title_ui == null, 180)
	FileAccess.open(dir.path_join("code"), FileAccess.WRITE).store_string(net.code)
	step("host", shown and hosted and net.code.length() == 6 and net.decode(net.code) == net.host_ip,
		"title -> Co-op -> Host co-op shown=%s: hosting=%s, code %s -> %s, host rider back at %.2f h" % [shown, hosted, net.code, net.decode(net.code), main.env.hour])
	var joined := await until(func(): return FileAccess.file_exists(dir.path_join("client.json")) and main.econ.size() == 2 and main.players.get_child_count() == 2, 420)
	var cj = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("client.json"))) if joined else {}
	var cid: int = int(cj.get("id", -1)) if cj is Dictionary else -1
	step("join", joined and cj is Dictionary and cid > 1 and main.econ.has(cid) and main.players.has_node(str(cid)) and net.names.get(cid, "") == "Friend" \
		and cj.season == main.env.season and cj.active == ev.active and cj.banner == ev.banner and float(cj.time_delta_s) >= 0.0 and float(cj.time_delta_s) < 1.0,
		"friend %d joined by code: host econ %s, riders %d, names %s; friend sees %s" % [cid, main.econ.keys(), main.players.get_child_count(), net.names, cj])
	FileAccess.open(dir.path_join("host.done"), FileAccess.WRITE).store_string("ok")
	await until(func(): return not OS.is_process_running(pid), 60)
	if OS.is_process_running(pid):
		OS.kill(pid)
	main.multiplayer.multiplayer_peer.close()
	main.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if bad:
		print(FileAccess.get_file_as_string(dir.path_join("client.log")).right(2000))
	for f in KEEP:
		if backup[f] != null: FileAccess.open(f, FileAccess.WRITE).store_string(backup[f])
		else: DirAccess.remove_absolute(f)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)

# The friend (a second headless process): wait for the host's code, join, report what the host shared.
func _join(dir: String):
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var net: Node = root.get_node("Net")
	var ev: Node = root.get_node("Events")
	net.my_name = "Friend"
	await until(func(): return main.menus != null and main.menus.title_ui != null, 400)
	await until(func(): return FileAccess.file_exists(dir.path_join("code")), 3000)
	print("FRIEND join ", net.join(FileAccess.get_file_as_string(dir.path_join("code"))))
	# b36: title-first: the friend's world builds after joining (net.gd _on_joined -> main.begin(false, true))
	await until(func(): return main.me() != null and not net.last_world.is_empty() and main.world_ready and not main.begin_pending, 400)
	if main.content: main.content.zones_enabled = false  # content.gd on clients commits via the host-only set_save
	await create_timer(1.0).timeout
	net.ping_rpc.rpc_id(1)
	await until(func(): return net.time_delta_s >= 0.0 and ev.banner == net.last_world.get("banner", ""), 15)
	var out := {"id": main.multiplayer.get_unique_id(), "season": main.env.season, "active": ev.active, "banner": ev.banner, "time_delta_s": net.time_delta_s,
		"host": net.names.get(1, net.names.get("1", ""))}
	print("FRIEND ", out)
	FileAccess.open(dir.path_join("client.json"), FileAccess.WRITE).store_string(JSON.stringify(out))
	await until(func(): return FileAccess.file_exists(dir.path_join("host.done")), 120)
	quit(0)
