extends SceneTree
# RETIRED 2026-10-06 (b39 release): stale after b39 CAST: invented givers removed; superseded by check_b39_cast.
# b30 in-world mission games: hop, tricks and build replace every tabletop layout.
# godot --headless --path game --script ../tools/check_b30_games.gd [-- --render]
const OUT := "res://../build/b30-qa/"
var failures := 0
var assertions := 0
var host: Node
var render := false

func check(ok: bool, text: String):
	assertions += 1
	print("B30_GAMES ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await physics_frame

func collect(world, item: Dictionary):
	# Stand on the item's platform until the round registers it (streaming hitches skip ticks).
	var player = host.me()
	for i in 240:
		player.global_position = item.at - Vector3.UP * 0.9
		world.arena._last_pos = player.global_position
		await process_frame
		if item.taken or not world.arena.active(): return

func settle_round(world):  # a finished round closes after its short celebration (0.9-1.2 s of game time)
	var until := Time.get_ticks_msec() + 6000
	while world.arena.active() and world.arena.run.get("finish_in", -1.0) >= 0.0 and Time.get_ticks_msec() < until:
		await process_frame
	await pframes(5)

func pframes(n: int):  # arena.sync runs in _process: a slow rendered frame can hold several physics ticks
	for i in n: await process_frame

func shot(name: String, player: Node3D, offset := Vector3(9, 7, 11), look := Vector3.ZERO):
	if not render: return
	var cam := Camera3D.new()
	host.add_child(cam)
	var c: Vector3 = host.world_missions.arena.run.center if host.world_missions.arena.active() else player.global_position
	cam.global_position = c + offset
	cam.look_at(c + Vector3(0, 2.0, 0) + look)
	cam.current = true
	for frame in 40: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")
	cam.queue_free()

func arrive(at: Vector3):
	var player = host.me()
	for i in 900:
		player.global_position = at + Vector3.UP * 0.5
		player.velocity = Vector3.ZERO
		await physics_frame
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3, at - Vector3.UP * 4, 1, [player.get_rid()]))
		if not hit.is_empty() and i > 20: break
	await frames(60 if render else 2)

func begin(world, id: String, index: int, practice := false, bonus: Dictionary = {}) -> bool:
	var q: Dictionary = host.content.data.quests[id]
	var sp: Dictionary = q.steps[index] if bonus.is_empty() else bonus
	var player = host.me()
	await arrive(world._place(sp.place))
	world._open_activity(id, index, practice, bonus)
	check(world._session_valid(), id + " opens its briefing panel")
	world._start_arena()
	await process_frame
	return world.arena.active()

func run():
	render = "--render" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render: root.size = Vector2i(1280, 720)
	host.lifestyle.director.set_process(false)
	host.lifestyle.director.queue.clear()
	if host.lifestyle.director.panel: host.lifestyle.director.finish(false)
	host.SAVE = "user://b30_games_fixture.json"
	host.save.free_play = false
	host.save.done = ["q_mike_pizza"]
	host.save.story_completed = ["q_mike_pizza"]
	host.save.owned = []
	host.save.quests = {}
	host.econ[1] = host.save
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var world = host.world_missions
	var content = host.content
	content.zones_enabled = false
	var player = host.me()

	# Data: no layout puzzles or trivia remain.
	var layouts := 0
	var trivia := 0
	var kinds := {}
	for q in content.data.quests.values():
		var steps: Array = q.steps.duplicate()
		if q.has("district_practice"): steps.append_array(q.district_practice.activities)
		for sp in steps:
			if sp.get("activity", "") == "layout": layouts += 1
			if sp.get("activity", "") in ["hop", "tricks", "build"]: kinds[sp.activity] = int(kinds.get(sp.activity, 0)) + 1
			if JSON.stringify(sp).to_lower().contains("trivia"): trivia += 1
	check(layouts == 0, "every tabletop layout was replaced")
	check(trivia == 0, "no mission step mentions trivia")
	check(kinds == {"hop": 3, "tricks": 2, "build": 1}, "three hops, two trick jams, one build (b36: Knox's bunting climb and commons build became Build the District): %s" % str(kinds))

	# Hop: Shannon's pennants. Walk-jump reachability, then collect for real.
	var shannon: Dictionary = content.data.quests.q_shannon_tour
	var hop_spec: Dictionary = shannon.steps[1]
	for i in range(1, hop_spec.course.size()):
		var a: Array = hop_spec.course[i - 1]
		var b: Array = hop_spec.course[i]
		var gap := Vector2(float(b[0]) - float(a[0]), float(b[2]) - float(a[2])).length() - float(a[3])
		check(float(b[1]) - float(a[1]) <= 0.75 and gap <= 1.8, "hop step %d is a comfortable walking jump" % i)
	host.save.quests[shannon.id] = {"step": 1, "n": 0}
	player.mode = "bike"
	check(await begin(world, shannon.id, 1), "hop round starts at the bridge")
	check(player.mode == "walk", "hop puts the rider on foot")
	check(world.tracked_text() == "" and world.tracked_marks().size() == 1, "round owns the mission card and marks the next pennant")
	await frames(30)
	check(world.arena.active(), "hop round survives its first second: " + str(host.msg))
	if not world.arena.active():
		quit(1)
		return
	await shot("hop-shannon", player, Vector3(12, 9, 14))
	# Stand on the first platform: physics must support the rider on the stone.
	var first: Array = hop_spec.course[0]
	var fxz: Vector2 = world.arena._local(float(first[0]), float(first[2]))
	player.global_position = Vector3(fxz.x, world.arena.run.center.y + float(first[1]) + 1.2, fxz.y)
	player.velocity = Vector3.ZERO
	world.arena._last_pos = player.global_position  # a test teleport, not fast travel
	await frames(60)
	check(player.is_on_floor() and player.global_position.y > world.arena.run.center.y + float(first[1]) - 0.3, "platform collision supports the rider")
	var bucks_before := int(host.save.bucks)
	for item in world.arena._items.duplicate():
		await collect(world, item)
	await settle_round(world)
	check(not world.arena.active(), "collecting every pennant finishes the round")
	check(int(host.save.quests[shannon.id].step) == 2, "Shannon advances exactly one step")
	await frames(10)

	# Build: Tina's play yard, solved by carrying pieces onto real tiles.
	var tina: Dictionary = content.data.quests.q_tima_daycare
	host.save.quests[tina.id] = {"step": 0, "n": 0}
	check(await begin(world, tina.id, 0), "build round starts at the daycare")
	var build_spec: Dictionary = tina.steps[0]
	check(world.arena._tiles.size() == int(build_spec.width) * int(build_spec.height), "every grid tile is drawn in the world")
	check(world.arena.run.carry == build_spec.pieces[0].id, "the first piece is carried")
	var solution := solve(build_spec)
	check(not solution.is_empty(), "the yard has a legal arrangement")
	# A blocked tile refuses placement and keeps the piece in hand.
	world.arena.run.target = int(build_spec.entry)
	world.arena.use(player)
	check(world.arena.run.positions.is_empty() and world.arena.run.carry == build_spec.pieces[0].id, "IN tile stays clear")
	for piece in build_spec.pieces:
		if piece == build_spec.pieces.back(): await shot("build-tina", player, Vector3(8, 9, 10))
		world.arena.run.carry = piece.id
		world.arena.run.target = int(solution[piece.id])
		world.arena.use(player)
	check(world.arena.run.finish_in >= 0.0, "a valid yard queues completion")
	await settle_round(world)
	check(not world.arena.active() and int(host.save.quests[tina.id].step) == 1, "Tina's yard advances to the delivery")
	# b36: Knox's commons build is gone; his chapter is now Build the District (district/build_mode.gd, checked by
	# district/tests/check_b36_district.gd). No Knox step is an arena build any more.
	var knox: Dictionary = content.data.quests.q_knox_district
	check(knox.steps.slice(1, 5).all(func(st): return str(st.get("activity", "")) == "district" and not st.has("pieces")), "Knox's steps 1-4 are Build the District stages, not arena builds")

	# Tricks: Devon's ramps with a loaner bike, a real kicker launch and a spin.
	var devon: Dictionary = content.data.quests.q_world_unity_welcome
	host.save.quests[devon.id] = {"step": 4, "n": 0}
	player.mode = "walk"
	var allowed_before: Array = player.allowed.duplicate()
	check(await begin(world, devon.id, 4), "trick jam starts at Unity Park")
	check(player.mode == "bike" and world.arena.run.get("loaner", false), "a bike is lent for the jam")
	check(world.arena._ramps.size() == 4 and world.arena._items.size() == 5, "four kickers and five letters")
	await frames(20)
	await shot("tricks-devon", player, Vector3(16, 11, 18))
	var ramp: Dictionary = world.arena._ramps[0]
	player.global_position = ramp.origin - ramp.forward * 9.0 + Vector3.UP * 0.4
	world.arena._last_pos = player.global_position
	player.look_at(player.global_position + ramp.forward, Vector3.UP)
	player.velocity = Vector3.ZERO
	await frames(20)
	Input.action_press("move_forward")
	var peak := -INF
	var airborne := false
	for i in 180:
		await physics_frame
		peak = maxf(peak, player.global_position.y - ramp.origin.y)
		if not player.is_on_floor() and player.global_position.y - ramp.origin.y > 1.6:
			airborne = true
			Input.action_press("move_left")
		if airborne and player.is_on_floor(): break
	Input.action_release("move_left")
	Input.action_release("move_forward")
	check(airborne and peak > 2.0, "the kicker throws the rider into the air (peak %.2f m)" % peak)
	await frames(30)
	check(int(world.arena.run.combo_points) > 0 or int(world.arena.run.score) > 0 or str(world.arena.popup.text).contains("Bail"), "landing scores or bails: %s" % world.arena.popup.text)
	check(absf(player.air_spin) < 0.05, "spin settles after landing")
	world.arena.run.score = int(world.arena.run.spec.target)
	world.arena.run.time_left = 0.05
	await frames(40)
	check(not world.arena.active() and int(host.save.quests[devon.id].step) == 5, "reaching the target score advances Devon")
	check(player.allowed == allowed_before and player.mode == "walk" and not player.air_tricks and player.speed_mult == 1.0, "the loaner, speed and air spin are returned")
	var record: Dictionary = host.save.get("world_mission_arena", {}).get("%s:4:tricks" % devon.id, {})
	check(int(record.get("best_score", 0)) >= int(devon.steps[4].target), "best score is recorded")

	# A failed jam never advances or charges.
	host.save.quests[devon.id] = {"step": 4, "n": 0}
	var wallet := int(host.save.bucks)
	check(await begin(world, devon.id, 4), "jam restarts for free")
	world.arena.run.time_left = 0.05
	await frames(30)
	check(int(host.save.quests[devon.id].step) == 4 and int(host.save.bucks) == wallet, "a short score keeps the step and the wallet")

	# Nell: story hop plus both district bonuses in Free Play practice.
	var nell: Dictionary = content.data.quests.q_world_reedy_field_notes
	host.save.quests[nell.id] = {"step": 4, "n": 0}
	check(await begin(world, nell.id, 4), "Nell's exhibition climb starts")
	await frames(30)
	await shot("hop-nell", player, Vector3(11, 8, 13))
	for item in world.arena._items.duplicate():
		await collect(world, item)
	await settle_round(world)
	check(int(host.save.quests[nell.id].step) == 5, "hanging every print advances Nell")
	host.save.free_play = true
	for qid in ["q_world_reedy_field_notes", "q_knox_district"]:
		var q: Dictionary = content.data.quests[qid]
		var bonus: Dictionary = q.district_practice.activities[0]
		var steps_before: Dictionary = host.save.quests.duplicate(true)
		check(await begin(world, qid, 0, true, bonus), "bonus %s starts in Free Play" % bonus.label)
		await frames(30)
		await shot("bonus-" + bonus.activity + "-" + qid, player, Vector3(14, 10, 16))
		if bonus.activity == "hop":
			for item in world.arena._items.duplicate():
				await collect(world, item)
			await settle_round(world)
		else:
			world.arena.run.score = int(bonus.target)
			world.arena.run.time_left = 0.05
			await frames(30)
		check(not world.arena.active() and host.save.quests == steps_before, "bonus practice never touches story steps")
	host.save.free_play = false

	# Food trucks: none parked by day; each comes out on an occasional evening only.
	var w = host.get_node("World")
	var hold_day: int = host.env.day
	var hold_hour: float = host.env.hour
	var evenings := 0
	var noon_out := 0
	for day in 10:
		host.env.day = day
		host.env.hour = 12.0
		for i in w.food_trucks.size(): if content.food_truck_out(i): noon_out += 1
		host.env.hour = 19.0
		for i in w.food_trucks.size(): if content.food_truck_out(i): evenings += 1
	check(w.food_trucks.size() > 0 and noon_out == 0, "no food truck is parked during the day")
	check(evenings > 0 and evenings < w.food_trucks.size() * 10, "trucks come out on some evenings, not all (%d of %d)" % [evenings, w.food_trucks.size() * 10])
	host.env.hour = 12.0
	content._sync_food_trucks()
	var truck: Node = w.get_node_or_null("food_truck_0")
	check(truck == null or not truck.visible, "a daytime truck is hidden")
	check(content.near_restaurant(Vector3(w.food_trucks[0][2].x, 0, w.food_trucks[0][2].z)) != "food_truck_0", "a hidden truck sells nothing")
	host.env.day = hold_day
	host.env.hour = hold_hour
	print("B30_GAMES %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", assertions, failures])
	quit(1 if failures else 0)

func solve(sp: Dictionary) -> Dictionary:
	var LAYOUT = load("res://content/mission_layout.gd")
	var open: Array = []
	var fixed: Array = LAYOUT.indices(sp.get("blocked", [])) + LAYOUT.indices(sp.get("reserved", []))
	for cell in int(sp.width) * int(sp.height):
		if cell not in fixed and cell not in [int(sp.entry), int(sp.exit)]: open.append(cell)
	return _search(LAYOUT, sp, open, 0, {})

func _search(LAYOUT, sp: Dictionary, open: Array, index: int, positions: Dictionary) -> Dictionary:
	if index == sp.pieces.size(): return positions.duplicate() if LAYOUT.valid(sp, positions) else {}
	for cell in open:
		if cell in positions.values(): continue
		positions[sp.pieces[index].id] = cell
		var found := _search(LAYOUT, sp, open, index + 1, positions)
		if not found.is_empty(): return found
	positions.erase(sp.pieces[index].id)
	return {}
