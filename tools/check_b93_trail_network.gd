extends SceneTree
# b93 Trail Network chapter, played in the actual asynchronous Story world. 2.61.x: Ty Houck's county half and Calin
# Owens's city half are one chapter, "County and City, One Trail" (q_ty_trail_connections; q_community_ride retired).
# A steering bot drives the real rider through Input actions (move_*, sprint, bell, jump) and answers choices with
# real key events. Two full runs:
#   strong: polite count, right blazes, a smooth trishaw ride, a winning race; finishes by talking to Calin;
#   clumsy: buzzes walkers, wrong blazes, a bumpy trishaw, loses the race (retries once, then rides on); finishes
#           by talking to Ty.
# Both must play the four tasks as one mission (no card, pay or second offer between the halves), light the board line
# by line, pay the chapter once, show the standard chapter reward panel and unlock Steve's concert.
# Save migration cases (old two-quest saves) run first, two of them completed live.
#   tools/run_check.sh --fps --timeout=2400 check_b93_trail_network [-- --only=strong|clumsy|migration]
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const Q := "q_ty_trail_connections"
const OLD := "q_community_ride"
const REWARD := 360
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var checks := 0
var failures := 0
var timings := {}
var _bell_t := 0.0

func _initialize(): call_deferred("run")
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_TRAIL ", "PASS " if ok else "FAIL ", text, " ", detail)
func frames(count := 3):
	for i in count: await process_frame
func physics(count := 1):
	for i in count: await physics_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second)
	while not test.call() and Engine.get_physics_frames() < deadline: await physics_frame
	return test.call()
func game_seconds() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second

func release():
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "bell", "use"]: Input.action_release(action)

func key(code: Key):
	for pressed in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = pressed
		Input.parse_input_event(e)
		await physics(2)

func ring():
	Input.action_press("bell"); await physics(1); Input.action_release("bell")

func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)

func teleport(at: Vector2, yaw := 0.0):
	release()
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	var g: Vector3 = host.ground(at)
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = g + Vector3.UP * .3; rider.rotation.y = yaw
	await until(func(): return world.ring_progress(at, 40, false) >= .999, 30)
	world.update_colliders([rider.global_position])
	await physics(4)

func settle_ui(seconds := 40.0):
	var deadline := Engine.get_physics_frames() + int(seconds * 60)
	while Engine.get_physics_frames() < deadline:
		var victory = content.get("mission_complete")
		var cuts: Node = host.cutscenes
		if cuts and cuts.active():
			await physics(20)
			cuts._skip = true
			await until(func(): return not cuts.active(), 10)
		elif is_instance_valid(victory) and victory.active():
			await physics(40); victory.dismiss(); await physics(30)
		elif host.lifestyle.director and is_instance_valid(host.lifestyle.director.panel):
			host.lifestyle.director.finish(); await physics(5)
		elif is_instance_valid(host.lifestyle.panel):
			host.lifestyle.close_panel(); await physics(5)
		elif not host.lifestyle.director.queue.is_empty():
			await physics(10)
		elif content.talk.visible:
			content.close_talk(); await physics(3)
		else:
			await physics(10)
			if not (cuts and cuts.active()) and not (is_instance_valid(victory) and victory.active()) and host.lifestyle.director.queue.is_empty() and not is_instance_valid(host.lifestyle.director.panel): return
	release()

func talk(id: String):
	var npc: Node3D = content.npcs[id]
	await teleport(xz(content.conversation_spot(npc, rider)), rider.rotation.y)
	content.open_talk(id)
	await physics(10)

func race_phase() -> String:
	return str(mission.task.phase) if mission.task_name == "race" and mission.task else ""

func mount(mode := "bike"):
	if str(rider.mode) != mode and mode in rider.allowed: rider.mode = mode

func step() -> int:
	return int(content.st().quests.get(Q, {}).get("step", -1))

# --- the steering bot -------------------------------------------------------------
# Follows a polyline with real inputs. opts: throttle, sprint, polite (bell and
# slow behind people), buzz (aim at people's lane), corner_slow, zone_slow,
# brake_at ([s, ...] hard brakes), hop_at ([s, ...] jumps), coast_end, offset,
# stop (Callable: true ends the drive), timeout.
func drive(route: Array, opts := {}) -> bool:
	var length: float = ROUTES.length(route)
	var s := float(ROUTES.project(route, xz(rider.global_position)).s)
	var stop: Callable = opts.get("stop", func(): return false)
	var deadline := Engine.get_physics_frames() + int(float(opts.get("timeout", 240.0)) * 60)
	var brakes: Array = opts.get("brake_at", []).duplicate()
	var hops: Array = opts.get("hop_at", []).duplicate()
	var brake_t := 0
	var stuck_t := 0.0
	var dodge_t := 0
	var dodge := 2.5
	while Engine.get_physics_frames() < deadline:
		if stop.call(): release(); return true
		if mission.blocked() or rider.parked:
			release(); await physics(1); continue
		var here := xz(rider.global_position)
		s = float(ROUTES.project(route, here, maxf(0.0, s - 15.0), s + 30.0).s)
		if s >= length - 2.0 and not opts.has("stop"): release(); return true
		var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
		var ahead := clampf(4.0 + speed * .55, 4.0, 12.0)
		var target: Vector2 = ROUTES.at(route, minf(length, s + ahead))
		# Like a person, step around someone standing in the way (the crowd body-blocks a trishaw).
		if speed < .6 and brake_t <= 0: stuck_t += 1.0 / 60.0
		else: stuck_t = 0.0
		if stuck_t > 1.5 and dodge_t <= 0: dodge_t = 150; dodge = -dodge; stuck_t = 0.0
		var lane: Vector2 = ROUTES.tangent(route, s + ahead).orthogonal() * -(float(opts.get("offset", 0.0)) + (dodge if dodge_t > 0 else 0.0))
		if dodge_t > 0: dodge_t -= 1
		var people := _people_ahead(here)
		if opts.get("buzz", false) and not people.is_empty(): lane = (people[0].xz as Vector2) - ROUTES.at(route, s + ahead) + ROUTES.tangent(route, s + ahead) * 0.0
		target += lane
		var fwd: Vector3 = -rider.global_basis.z
		var err := Vector2(fwd.x, fwd.z).angle_to(target - here)
		Input.action_release("move_left"); Input.action_release("move_right")
		var steer := clampf(err * 2.2, -1.0, 1.0)
		if absf(steer) > .03: Input.action_press("move_right" if steer > 0 else "move_left", absf(steer))
		var throttle := float(opts.get("throttle", 1.0))
		if opts.get("corner_slow", false):
			var turn := absf(ROUTES.tangent(route, s + 2.0).angle_to(ROUTES.tangent(route, s + 12.0)))
			if turn > .45: throttle = minf(throttle, .32)
		if opts.get("zone_slow", false):
			for zone in ROUTES.SLOW_ZONES:
				var hit: float = float(ROUTES.project(route, zone.at).s)
				if s > hit - float(zone.radius) - 12.0 and s < hit + float(zone.radius): throttle = minf(throttle, .38)
		if opts.get("polite", false) and not people.is_empty():
			var person: Dictionary = people[0]
			if person.same and float(person.ahead) < 22.0:
				if game_seconds() - _bell_t > 3.0: _bell_t = game_seconds(); await ring()
				if float(person.ahead) < 12.0: throttle = minf(throttle, float(opts.get("pass_throttle", .42)))
		if opts.has("stop") and length - s < 14.0 and not opts.get("coast_end", false): throttle = minf(throttle, .3)
		if opts.get("coast_end", false) and length - s < 14.0: throttle = 0.0 if speed > 1.2 else .2
		if not brakes.is_empty() and s >= float(brakes[0]): brakes.pop_front(); brake_t = 40
		if not hops.is_empty() and s >= float(hops[0]):
			hops.pop_front(); Input.action_press("jump"); await physics(2); Input.action_release("jump")
		if brake_t > 0:
			brake_t -= 1; Input.action_release("move_forward"); Input.action_press("move_back", 1.0)
		else:
			Input.action_release("move_back")
			if throttle > 0.0: Input.action_press("move_forward", throttle)
			else: Input.action_release("move_forward")
		if opts.get("sprint", false): Input.action_press("sprint")
		else: Input.action_release("sprint")
		await physics(1)
	release()
	return false

# Trail users ahead of the rider, nearest first: staged mission walkers and the live crowd.
func _people_ahead(here: Vector2) -> Array:
	var fwd: Vector3 = -rider.global_basis.z
	var h := Vector2(fwd.x, fwd.z).normalized()
	var out: Array = []
	var task = mission.task
	var users = task.get("users") if task else null
	var list: Array = []
	if users: list.append_array(users.users.map(func(u): return {"xz": u.xz, "v": u.velocity}))
	var crowd := root.get_node_or_null("Crowd")
	if crowd:
		for a in crowd.agents:
			if not a.dead and a.kind == "trail" and float(a.dp) < 30.0: list.append({"xz": a.xz, "v": Vector2.ZERO})
	for p in list:
		var rel: Vector2 = p.xz - here
		var ahead := rel.dot(h)
		if ahead > 1.0 and ahead < 30.0 and absf(rel.cross(h)) < 4.0:
			out.append({"xz": p.xz, "ahead": ahead, "same": (p.v as Vector2).dot(h) > 0.2 or (p.v as Vector2).length() < .1})
	out.sort_custom(func(a, b): return a.ahead < b.ahead)
	return out

# --- one full playthrough -----------------------------------------------------------
func board_lit() -> Dictionary:
	var park: Node = content.get_node_or_null("UnityDestinations")
	var out := {}
	for line in RULES.LINES: out[line] = bool(park.network[line].lit)
	return out

func board_status() -> String:
	var park: Node = content.get_node_or_null("UnityDestinations")
	return str(park.network_status.text) if park and park.network_status else ""

func fresh_save(label: String):
	host.save.quests = {}; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]
	host.save.owned = ["bike"]; host.save.bucks = 400; host.save.difficulty = 0
	for key in ["trail_network", "reedy_visit", "rabbit_ears", "friendships", "trail_merge", "community_ride_reward", "ear_gifts"]: host.save.erase(key)
	for key in ["cutscenes_seen"]: host.save[key] = []
	content._repaired = {}; content.st()
	rider.allowed = ["walk", "bike"]; rider.mode = "bike"
	print("B93_TRAIL RUN ", label)

func tag(id: String) -> String:
	return content.npc_tag_text(content.npc(id))

func texts(node: Node, kind: String) -> Array:
	return node.find_children("*", kind, true, false).map(func(n): return str(n.text))

func play(label: String, strong: bool):
	fresh_save(label)
	var bucks0 := int(host.save.bucks)
	var t0 := game_seconds()
	timings[label] = {}
	# The offer, as for every chapter giver: a "!" over both, the map card's chapter line, the pair's board scene.
	var offer: Dictionary = content.active_mission_summary()
	check(tag("ty_houck").ends_with("! New mission") and tag("calin_owens").ends_with("! New mission"), label + ": Ty and Calin both carry the standard new-mission tag", [tag("ty_houck"), tag("calin_owens")])
	check(offer.get("id", "") == Q and offer.get("step_text", "") == "Chapter 2 of 7" and offer.get("title", "") == "County and City, One Trail", label + ": map card offers Chapter 2 of 7", offer)
	await talk("ty_houck")
	var pair := false
	for i in 300:
		if host.cutscenes.active():
			pair = host.cutscenes.playing == "pre:" + Q and host.cutscenes.actors.has("ty_houck") and host.cutscenes.actors.has("calin_owens")
			break
		await physics(1)
	check(pair, label + ": the offer is the pair's board scene, both in frame", host.cutscenes.playing)
	await settle_ui()
	await until(func(): return content.st().quests.has(Q), 5)
	check(content.st().quests.has(Q) and step() == 0 and int(content.st().quests[Q].v) == RULES.LAYOUT_VERSION, label + ": the scene starts County and City, One Trail at the trail count", content.st().quests.get(Q))
	check(board_lit().values().count(true) == 0 and board_status() == "COUNTY 0 / 2  ·  CITY 0 / 2", label + ": the board starts dark, county and city halves shown", [board_lit(), board_status()])
	await until(func(): return mission.task_name == "count", 10)
	var objective: String = content.mission_text().split("\n")[-1]
	var running: Dictionary = content.active_mission_summary()
	check(mission.task_name == "count" and objective.split(" ", false).size() <= 8, label + ": Green task objective is eight words or fewer", objective)
	check(running.get("step_text", "") == "Chapter 2 · Step 1 of 5", label + ": map card shows the chapter step", running.get("step_text", ""))
	mount()
	var c0 := game_seconds()
	await teleport(ROUTES.COUNT[0] + Vector2(1.5, 1.5), atan2(-(ROUTES.COUNT[1] - ROUTES.COUNT[0]).x, -(ROUTES.COUNT[1] - ROUTES.COUNT[0]).y))
	if strong: await drive(ROUTES.COUNT, {"throttle": .45, "polite": true, "pass_throttle": .38, "stop": func(): return mission.task_name != "count"})
	else: await drive(ROUTES.COUNT, {"throttle": 1.0, "sprint": true, "buzz": true, "stop": func(): return mission.task_name != "count"})
	var count_result: Dictionary = mission.record().get("count", {})
	timings[label].count = [float(mission.record().times.get("count", -1)), game_seconds() - c0]
	check(not count_result.is_empty(), label + ": the count completes", count_result)
	if strong: check(int(count_result.get("count", 0)) >= int(count_result.get("target", 99)) and int(count_result.get("best_streak", 0)) >= 3, label + ": polite passes reach the target with a streak", count_result)
	else: check(int(count_result.get("buzzed", 0)) >= 1, label + ": buzzing walkers breaks streaks but still finishes", count_result)
	check(board_lit().green and not board_lit().orange, label + ": Green lights first", board_lit())
	# Orange.
	var o0 := game_seconds()
	await until(func(): return mission.task_name == "blaze", 10)
	var wrongs := 0
	for leg in ROUTES.ORANGE.size() - 1:
		var piece := [ROUTES.ORANGE[leg], ROUTES.ORANGE[leg + 1]]
		if leg == 0: piece.push_front(ROUTES.COUNT[-1] - (ROUTES.COUNT[-1] - ROUTES.COUNT[-2]).normalized())
		await drive(piece, {"throttle": .45 if strong else .8, "stop": func(): return mission.hud.choosing() or mission.task_name != "blaze", "timeout": 60})
		if mission.hud.choosing():
			var right: String = RULES.decisions(ROUTES.ORANGE)[leg]
			if not strong:
				var wrong := "left" if right != "left" else "right"
				await key({"left": KEY_LEFT, "straight": KEY_UP, "right": KEY_RIGHT}[wrong]); wrongs += 1
				check(mission.hud.choosing(), label + ": a wrong arrow only wobbles and lets you retry")
			await key({"left": KEY_LEFT, "straight": KEY_UP, "right": KEY_RIGHT}[right])
			check(not mission.hud.choosing() and mission.planted_blazes() == leg + 1, label + ": blaze %d planted (%s)" % [leg + 1, right])
	timings[label].blaze = [float(mission.record().times.get("blaze", -1)), game_seconds() - o0]
	check(board_lit().green and board_lit().orange and not board_lit().blue, label + ": Orange lights after three blazes", board_lit())
	check(int(mission.record().get("blaze", {}).get("wrong", -1)) == wrongs, label + ": wrong picks are counted, not punished", mission.record().get("blaze", {}))
	# The halves join: no card, no pay, no second offer; the city's half is simply the next step.
	await physics(30)
	var victory = content.get("mission_complete")
	check(step() == RULES.COUNTY_STEPS and int(host.save.bucks) - bucks0 < 100 and not (is_instance_valid(victory) and victory.active()) and not host.cutscenes.active() and not content.quest_completed(Q),
		label + ": the county's half hands straight on to the city's half (no card, pay or scene)", [step(), int(host.save.bucks) - bucks0])
	check(board_status() == "COUNTY 2 / 2  ·  CITY 0 / 2" and content.get_node("UnityDestinations")._celebrate_t > 0.0, label + ": the board cheers the county's half", board_status())
	# Back to the board along the trail, where the trishaw waits.
	var r0 := game_seconds()
	var stand := xz(content.conversation_spot(content.npcs.ty_houck, rider))
	var back: Array = ROUTES.ORANGE.duplicate(); back.reverse()
	var trail_back: Array = ROUTES.COUNT.duplicate(); trail_back.reverse()
	await drive(back + trail_back.slice(1) + [stand], {"throttle": .7, "timeout": 120, "stop": func(): return xz(rider.global_position).distance_to(stand) < 7.0})
	timings[label].return = [0.0, game_seconds() - r0]
	# Blue.
	await until(func(): return mission.task_name == "trishaw", 10)
	mount()
	var b0 := game_seconds()
	var task = mission.task
	await teleport(xz(task.passenger.global_position) + Vector2(-1, 1), rider.rotation.y)
	await physics(20)
	check(not bool(task.saved.get("aboard", false)), label + ": passing by on another ride does not board her", rider.mode)
	mount("walk")  # she boards from the trishaw or from someone on foot beside it
	await teleport(xz(task.passenger.global_position) + Vector2(-3, 2), rider.rotation.y)
	check(not bool(task.saved.get("aboard", false)), label + ": arriving is not boarding yet")
	await drive([xz(rider.global_position), xz(task.passenger.global_position)], {"throttle": .3, "timeout": 20, "stop": func(): return bool(task.saved.get("aboard", false))})
	check(bool(task.saved.get("aboard", false)) and str(rider.mode) == "trishaw", label + ": riding up to the trishaw seats the passenger and lends the trishaw", rider.mode)
	if strong: await drive(ROUTES.BLUE, {"throttle": .72, "polite": true, "pass_throttle": .5, "corner_slow": true, "zone_slow": true, "coast_end": true, "stop": func(): return mission.task_name != "trishaw", "timeout": 300})
	else: await drive(ROUTES.BLUE, {"throttle": 1.0, "sprint": true, "brake_at": [60.0, 200.0, 380.0], "hop_at": [120.0, 300.0], "coast_end": true, "stop": func(): return mission.task_name != "trishaw", "timeout": 300})
	if mission.task_name == "trishaw":   # arrived but still rolling: a gentle stop finishes it
		release(); await until(func(): return mission.task_name != "trishaw", 15)
	var ride: Dictionary = mission.record().get("trishaw", {})
	if ride.is_empty(): print("B93_TRAIL DEBUG trishaw ", rider.global_position, " mode=", rider.mode, " task=", mission.task_name, " s=", mission.task.get("_s") if mission.task else -1, " end=", ROUTES.BLUE[-1])
	timings[label].trishaw = [float(mission.record().times.get("trishaw", -1)), game_seconds() - b0]
	check(not ride.is_empty() and int(ride.get("stars", 0)) >= 1, label + ": the trishaw ride always completes with a rating", ride)
	if strong: check(int(ride.get("stars", 0)) >= 2, label + ": a smooth ride earns at least two stars", ride)
	else: check(int(ride.get("stars", 3)) < 3 and int(ride.get("jolts", 0)) + int(ride.get("hops", 0)) >= 2, label + ": a bumpy ride costs comfort", ride)
	check(str(rider.mode) != "trishaw" and "trishaw" not in host.save.owned, label + ": the loaned trishaw goes back after the ride", rider.mode)
	check(board_lit().blue and not board_lit().gold, label + ": Blue lights after the ride", board_lit())
	# Gold.
	var g0 := game_seconds()
	await until(func(): return mission.task_name == "race", 10)
	await until(func(): return mission.task_name == "race" and race_phase() in ["count", "run"], 30)
	check(race_phase() in ["count", "run"], label + ": the race counts down at the trailhead", race_phase())
	await until(func(): return race_phase() == "run", 8)
	if strong:
		await drive(ROUTES.GOLD, {"throttle": 1.0, "sprint": true, "corner_slow": true, "stop": func(): return mission.task_name != "race", "timeout": 200})
	else:
		await drive(ROUTES.GOLD, {"throttle": .4, "stop": func(): return mission.task_name != "race" or race_phase() == "lost", "timeout": 220})
		check(mission.task_name == "race" and race_phase() == "lost" and mission.hud.choosing(), label + ": a slow ride loses to Calin and offers retry or ride on")
		var retry0 := game_seconds()
		await key(KEY_LEFT)
		await physics(2)
		await until(func(): return not host.travel_pending and race_phase() in ["ready", "count"], 30)
		check(race_phase() in ["ready", "count"] and xz(rider.global_position).distance_to(ROUTES.GOLD[0]) < 20.0, label + ": retry is instant, back at the start line", game_seconds() - retry0)
		await until(func(): return race_phase() == "run", 20)
		await drive(ROUTES.GOLD, {"throttle": .4, "stop": func(): return mission.task_name != "race" or race_phase() == "lost", "timeout": 220})
		if mission.task_name == "race" and race_phase() == "lost":
			await key(KEY_RIGHT)
			check(not mission.hud.choosing() and not rider.parked, label + ": riding on after a loss is never blocked")
			await drive(ROUTES.GOLD, {"throttle": .6, "stop": func(): return mission.task_name != "race", "timeout": 200})
	var race: Dictionary = mission.record().get("race", {})
	timings[label].race = [float(mission.record().times.get("race", -1)), game_seconds() - g0]
	check(not race.is_empty(), label + ": the race completes", race)
	check(bool(race.get("won", false)) == strong, label + (": a decent ride beats Calin" if strong else ": a slow ride loses narrowly but finishes"), race)
	check(board_lit().gold, label + ": Gold lights after the race", board_lit())
	check(step() == 4 and content.step(Q).type == "talk_to", label + ": one talk at the board remains", step())
	# One talk at the board finishes the chapter: with Calin (strong) or Ty (clumsy), both stand at the board.
	var finisher := "calin_owens" if strong else "ty_houck"
	var bucks1 := int(host.save.bucks)  # pickups on the way (tokens, tips) are not the chapter's pay
	await talk(finisher)
	var celebrated := false
	pair = false
	var buttons: Array = []
	var labels: Array = []
	var card: Dictionary = {}
	for i in 3000:
		victory = content.get("mission_complete")
		if is_instance_valid(victory) and victory.active():
			if card.is_empty(): card = content.victory_entry(Q, "longboard", true)
			if i % 120 == 119: victory.dismiss()
		if host.cutscenes.active():
			pair = pair or (host.cutscenes.actors.has("ty_houck") and host.cutscenes.actors.has("calin_owens"))
			celebrated = celebrated or content.get_node("UnityDestinations")._celebrate_t > 0.0
			if i % 240 == 239: host.cutscenes._skip = true
		var panel = host.lifestyle.panel
		if is_instance_valid(panel) and panel.find_child("ReedyRidesButton", true, false):
			buttons = texts(panel, "Button"); labels = texts(panel, "Label")
			break
		if not host.cutscenes.active() and host.lifestyle.director and is_instance_valid(host.lifestyle.director.panel) and not host.lifestyle.director.get("borrowed") and i % 120 == 60: host.lifestyle.director.finish()
		await physics(1)
	check(pair and celebrated, label + ": the finale keeps both collaborators in frame while the network lights up", [pair, celebrated])
	var panel_text := " ".join(labels)
	check(buttons.filter(func(b): return b != "Close") == ["Go to Reedy Rides"] and panel_text.contains("Chapter complete!") and panel_text.contains("+%d Rabbit Bucks" % REWARD) and panel_text.contains("Ty Houck and Calin Owens") and panel_text.contains("Longboard unlocked"),
		label + ": the standard chapter reward panel: one Go to Reedy Rides, the pay, both friendships and the ride", [buttons, panel_text.left(260)])
	check(int(card.get("bucks", -1)) == REWARD and Array(card.get("rewards", [])).has("Longboard unlocked") and Array(card.get("rewards", [])).has("Swamp Rabbit ear · +1 midair hop"), label + ": the star card lists the pay, the longboard and the ear", card.get("rewards", card))
	await settle_ui()
	timings[label].total = game_seconds() - t0
	check(content.quest_completed(Q) and board_lit().values().count(true) == 4 and board_status().begins_with("NETWORK OPEN"), label + ": all four lines lit after the finale", [board_lit(), board_status()])
	check(content.next_mission().get("id", "") == "q_steve_concert" or content.quest_available(content.data.quests.q_steve_concert), label + ": Steve's concert unlocks", content.next_mission().get("id", ""))
	var paid := int(host.save.bucks) - bucks1
	var ears: Array = host.save.get("rabbit_ears", [])
	var hearts: Dictionary = host.save.get("friendships", {})
	check(paid == REWARD and host.save.done.count(Q) == 1 and OLD not in host.save.done and host.save.owned.count("souvenir_community_ride") == 1 and host.save.owned.count("longboard") == 1,
		label + ": the chapter pays once (%d), keeps the pennant and grants the longboard" % REWARD, [paid, host.save.owned])
	check(ears.count(Q) == 1 and OLD not in ears and int(hearts.get("ty_houck", 0)) == 1 and int(hearts.get("calin_owens", 0)) == 1, label + ": one ear for the chapter; Ty's and Calin's friendships both grow", [ears, hearts])
	check(tag("ty_houck").ends_with("✓ Mission complete") and tag("calin_owens").ends_with("✓ Mission complete"), label + ": both name tags show the chapter complete", [tag("ty_houck"), tag("calin_owens")])
	await talk("ty_houck")
	var line: String = ""
	for c in content.talk.get_children(): if c is Label: line = c.text
	check(line.contains("lit"), label + ": Ty's repeat conversation mentions the lit board", line)
	content.close_talk()
	await talk("calin_owens")
	for c in content.talk.get_children(): if c is Label: line = c.text
	check(line.contains("lit"), label + ": Calin's repeat conversation mentions the lit board", line)
	content.close_talk()
	print("B93_TRAIL TIMING ", label, " ", timings[label])

# --- save migration -------------------------------------------------------------------
const MIGRATED := ["quests", "done", "story_completed", "trail_story_version", "community_ride_keepsake", "trail_network", "bucks", "owned", "rabbit_ears", "friendships", "trail_merge", "community_ride_reward", "reedy_visit", "cutscenes_seen", "ear_gifts"]
var _kept := {}
func load_case(save: Dictionary):
	_kept = host.save.duplicate(true)
	for k in MIGRATED: host.save.erase(k)
	for k in save: host.save[k] = save[k].duplicate(true) if save[k] is Dictionary or save[k] is Array else save[k]
	content._repaired = {}; content.st()

func restore_case():
	host.save.clear(); host.save.merge(_kept)
	content._repaired = {}; content.st()

func migrate_case(name: String, save: Dictionary) -> Dictionary:
	load_case(save)
	var out: Dictionary = host.save.duplicate(true)
	out.task = mission.current().get("task", "")
	out.lit = RULES.lit_lines(host.save)
	out.legacy = content.community_ride.complete_in(host.save)
	out.phase = content.community_ride.phase()
	content._repaired = {}; content.st()  # a second load changes nothing
	out.again = host.save.duplicate(true)
	restore_case()
	print("B93_TRAIL MIGRATE ", name, " quests=", out.get("quests", {}), " task=", out.task)
	return out

# Plays a migrated save to the end through the real completion path (tasks finished by their hook) and reports what
# the completion paid and granted.
func finish_live(save: Dictionary) -> Dictionary:
	load_case(save)
	var out := {"bucks0": int(host.save.bucks)}
	if not host.save.quests.has(Q): content.start_quest(Q)
	out.start_step = step()
	out.first_task = mission.current().get("task", "")
	var guard := 0
	while host.save.quests.has(Q) and guard < 8:
		await until(func(): return mission.task != null or content.step(Q).type == "talk_to", 5)
		if content.step(Q).type == "talk_to": content.event("talk_to", "calin_owens")
		else: mission.complete({"seconds": 0.0})
		await physics(3); guard += 1
	out.card = content.victory_entry(Q, "longboard", true)
	await settle_ui()
	out.save = host.save.duplicate(true)
	out.paid = int(host.save.bucks) - int(out.bucks0)
	restore_case()
	return out

func migration():
	var base := {"done": ["q_mike_pizza"], "story_completed": ["q_mike_pizza"], "bucks": 777, "owned": ["bike"], "rabbit_ears": ["q_mike_pizza"], "friendships": {"main_st_mike": 1}, "quests": {}}
	# (a) the county half finished as its own quest, the city half not started.
	var a_save := base.duplicate(true); a_save.done += [OLD]; a_save.story_completed += [OLD]; a_save.owned += ["souvenir_community_ride"]
	a_save.community_ride_reward = 240; a_save.rabbit_ears += [OLD]; a_save.friendships.ty_houck = 1; a_save.trail_network = {"lines": ["green", "orange"], "times": {}}
	a_save.cutscenes_seen = ["pre:" + OLD, "post:" + OLD]
	var a := migrate_case("a-county-done", a_save)
	check(a.quests.is_empty() and a.lit.green and a.lit.orange and not a.lit.blue and int(a.bucks) == 777 and a.again.quests == a.quests and int(a.trail_merge) == RULES.LAYOUT_VERSION, "migration (a): a finished county half stays finished and lit; nothing started", a.lit)
	load_case(a_save)
	var pre_lines: Array = host.cutscenes.scenes["pre:" + Q].lines.filter(func(l): return host.cutscenes.line_ok(l)).map(func(l): return l.text)
	restore_case()
	check(pre_lines.size() == 3 and str(pre_lines[0]).begins_with("Welcome back") and not " ".join(pre_lines).contains("Ride the county's two"), "migration (a): the pair's scene welcomes back a rider who did the county's half", pre_lines)
	var a_live: Dictionary = await finish_live(a_save)
	var asv: Dictionary = a_live.save
	check(int(a_live.start_step) == RULES.COUNTY_STEPS and a_live.first_task == "trishaw", "migration (a): accepting starts at the city's trishaw ride, not the count", [a_live.start_step, a_live.first_task])
	check(int(a_live.paid) == 120 and int(a_live.card.bucks) == 120 and Q in asv.done and asv.done.count(OLD) == 1 and asv.owned.count("souvenir_community_ride") == 1 and "longboard" in asv.owned,
		"migration (a): finishing pays only the city's half (120), keeps the pennant once, grants the longboard", [a_live.paid, a_live.card.bucks, asv.owned])
	check(Q not in asv.rabbit_ears and asv.rabbit_ears.count(OLD) == 1 and int(asv.friendships.get("ty_houck", 0)) == 1 and int(asv.friendships.get("calin_owens", 0)) == 1 and not Array(a_live.card.rewards).has("Swamp Rabbit ear · +1 midair hop"),
		"migration (a): no second ear or Ty heart for the county half; Calin's friendship grows", [asv.rabbit_ears, asv.friendships, a_live.card.rewards])
	# (b) the county half in progress, at each of its steps (2.61.0 layout, v 93).
	var tasks := ["count", "blaze", "trishaw"]
	for i in 3:
		var b_save := base.duplicate(true); b_save.quests = {OLD: {"step": i, "n": 0.0, "v": 93, "tier": 0, "tn": {"blaze": {"planted": 1, "wrong": 0, "seconds": 9.0}} if i == 1 else {}}}
		if i == 2: b_save.trail_network = {"lines": ["green", "orange"], "times": {"count": 30.0, "blaze": 40.0}}
		var b := migrate_case("b-county-step-%d" % i, b_save)
		var qs: Dictionary = b.quests.get(Q, {})
		var kept: bool = i != 1 or int(qs.get("tn", {}).get("blaze", {}).get("planted", 0)) == 1
		check(not b.quests.has(OLD) and int(qs.get("step", -1)) == i and int(qs.get("v", 0)) == RULES.LAYOUT_VERSION and b.task == tasks[i] and kept and b.again.quests == b.quests and (i < 2 or (b.lit.green and b.lit.orange)),
			"migration (b): a county half at step %d continues the one chapter at %s, work kept" % [i, tasks[i]], b.quests)
	var b_old := base.duplicate(true); b_old.quests = {OLD: {"step": 1, "n": 0.0, "v": 92}}
	var bo := migrate_case("b-county-b92", b_old)
	check(int(bo.quests.get(Q, {}).get("step", -1)) == 0 and bo.task == "count", "migration (b): a b92 county conversation restarts at the trail count", bo.quests)
	var legacy := base.duplicate(true); legacy.quests = {OLD: {"step": 3, "v": 88, "ride_work": {"version": 2, "scouted": [true, true], "delivered": [true, true], "prepared": true, "route": 2}}, Q: {"step": 2, "v": 88}}
	var d0 := migrate_case("b-legacy-pre-b92", legacy)
	check(int(d0.quests.get(Q, {}).get("step", -1)) == 0 and not d0.quests.has(OLD) and not d0.quests[Q].has("ride_work") and d0.task == "count" and int(d0.trail_story_version) == 92 and d0.phase == -1, "migration (b): legacy b88 errands restart at the count; the early photo errand is dropped", d0.quests)
	var b_live: Dictionary = await finish_live(b_save_at(base, 2))
	check(int(b_live.paid) == REWARD and Q in b_live.save.rabbit_ears and int(b_live.save.friendships.get("ty_houck", 0)) == 1, "migration (b): an unpaid county half finishes with the whole chapter's pay (%d) and its ear" % REWARD, [b_live.paid, b_live.save.rabbit_ears])
	# (c) the old city quest in progress (county half done), at each of its steps.
	var c_tasks := ["trishaw", "race", ""]
	for i in 3:
		var c_save := base.duplicate(true); c_save.done += [OLD]; c_save.story_completed += [OLD]; c_save.owned += ["souvenir_community_ride"]; c_save.community_ride_reward = 240
		c_save.trail_network = {"lines": ["green", "orange"] + (["blue"] if i >= 1 else []) + (["gold"] if i >= 2 else []), "times": {}}
		c_save.quests = {Q: {"step": i, "n": 0.0, "v": 93, "tier": 0}}
		var cc := migrate_case("c-city-step-%d" % i, c_save)
		check(int(cc.quests.get(Q, {}).get("step", -1)) == i + RULES.COUNTY_STEPS and cc.task == c_tasks[i] and cc.again.quests == cc.quests and cc.lit.green and cc.lit.orange, "migration (c): a city half at step %d keeps its task (%s)" % [i, c_tasks[i] if c_tasks[i] != "" else "board talk"], cc.quests)
	var c92 := base.duplicate(true); c92.done += [OLD]; c92.story_completed += [OLD]; c92.quests = {Q: {"step": 1, "n": 0.0, "v": 92}}
	var cb := migrate_case("c-city-b92", c92)
	check(int(cb.quests.get(Q, {}).get("step", -1)) == RULES.COUNTY_STEPS and cb.task == "trishaw", "migration (c): a b92 city conversation restarts at the trishaw ride", cb.quests)
	var c_live_save := base.duplicate(true); c_live_save.done += [OLD]; c_live_save.story_completed += [OLD]; c_live_save.owned += ["souvenir_community_ride"]; c_live_save.community_ride_reward = 300; c_live_save.rabbit_ears += [OLD]
	c_live_save.quests = {Q: {"step": 1, "n": 0.0, "v": 93, "tier": 0}}
	var c_live: Dictionary = await finish_live(c_live_save)
	check(int(c_live.paid) == REWARD - 300 and c_live.save.owned.count("souvenir_community_ride") == 1 and Q not in c_live.save.rabbit_ears, "migration (c): finishing pays what the county half had not (360 - 300 paid at its tier)", [c_live.paid])
	# (d) both halves finished before the merge.
	var d_save := base.duplicate(true); d_save.done += [OLD, Q]; d_save.story_completed += [OLD, Q]; d_save.owned += ["souvenir_community_ride"]; d_save.trail_story_version = 92; d_save.rabbit_ears += [OLD, Q]
	var d := migrate_case("d-both-done", d_save)
	check(d.quests.is_empty() and Q in d.done and OLD in d.done and int(d.bucks) == 777 and d.lit.values().count(true) == 4 and "souvenir_community_ride" in d.owned and d.rabbit_ears.size() == 3, "migration (d): both halves stay complete, pay and ears intact, all lines lit", d.lit)
	check(d.owned.count("longboard") == 1 and d.again.owned.count("longboard") == 1 and int(d.trail_merge) == RULES.LAYOUT_VERSION, "migration (d): the chapter's longboard arrives once", d.owned)
	load_case(d_save)
	check(content.next_mission().get("id", "") == "q_steve_concert" and not content.quest_available(content.data.quests[Q]), "migration (d): the story continues at Steve; the chapter is not offered again")
	restore_case()
	var keepsake := base.duplicate(true); keepsake.done += [OLD]; keepsake.story_completed += [OLD]; keepsake.community_ride_keepsake = {"version": 2, "route": 4}
	var k := migrate_case("legacy-pre-b92-completed", keepsake)
	check(k.legacy and k.lit.green and k.lit.orange and k.has("community_ride_keepsake"), "migration: a legacy community-ride keepsake still shows, county lines lit", k.lit)
	# (e) a fresh save.
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var f := migrate_case("e-fresh", fresh)
	check(f.quests.is_empty() and f.lit.values().count(true) == 0 and f.task == "" and not f.has("trail_merge") and RULES.first_step(f) == 0, "migration (e): a fresh save has a dark board, no task, and starts at the count", f.lit)

func b_save_at(base: Dictionary, i: int) -> Dictionary:
	var save := base.duplicate(true)
	save.quests = {OLD: {"step": i, "n": 0.0, "v": 93, "tier": 0}}
	save.trail_network = {"lines": ["green", "orange"], "times": {}}
	return save

# --- pure rules ----------------------------------------------------------------------
func rules():
	check(RULES.decisions(ROUTES.ORANGE) == ["straight", "left", "right"], "rules: the Orange spur asks straight, left, right", RULES.decisions(ROUTES.ORANGE))
	var tally := RULES.new_count()
	for f in ["", "", "", "too close", "", ""]: RULES.score_pass(tally, f)
	check(int(tally.count) == 1 + 1 + 2 + 1 + 1 and int(tally.best) == 3 and int(tally.buzzed) == 1, "rules: streaks multiply, a buzz resets without failing", tally)
	check(RULES.pass_fault(9.0, 2.0, false, 0.0) == "too fast" and RULES.pass_fault(5.0, .5, false, 0.0) == "too close" and RULES.pass_fault(5.0, 2.0, true, 30.0) == "no bell" and RULES.pass_fault(5.0, 2.0, true, 2.0) == "", "rules: courtesy needs room, a sane speed and a bell when overtaking")
	var race := RULES.new_race(600.0)
	var t := 0.0
	while float(race.rival) < 1.0 and t < 500.0: RULES.rival_step(race, .1, minf(1.0, t * 11.0 / 600.0)); t += .1
	check(t > 600.0 / 11.0, "rules: a 11 m/s ride beats Calin", [t, 600.0 / 11.0])
	var slow := RULES.new_race(600.0); t = 0.0
	while float(slow.rival) < 1.0 and t < 500.0: RULES.rival_step(slow, .1, minf(1.0, t * 6.0 / 600.0)); t += .1
	check(t < 600.0 / 6.0 and 600.0 / 6.0 - t < 25.0, "rules: a 6 m/s ride loses by a narrow margin", [t, 600.0 / 6.0])
	var q: Dictionary = content.data.quests.get(Q, {})
	check(not content.data.quests.has(OLD) and q.get("chapter", 0) == 2 and content.chapter_number(Q) == 2 and content.STORY_CHAIN.size() == 7 and q.steps.map(func(sp): return sp.get("task", sp.type)) == ["count", "blaze", "trishaw", "race", "talk_to"],
		"data: one chapter (Chapter 2 of 7), four tasks then the board", q.get("steps", []).map(func(sp): return sp.get("task", sp.type)))
	check(q.steps.all(func(sp): return sp.has("label") and sp.has("brief") and sp.get("lore", {}).has("source") and sp.get("lore", {}).has("url")) and not q.has("region") and not q.has("outro") and not q.has("duration") and q.get("vehicle_reward", "") == "longboard",
		"data: every step has a label, brief and sourced lore; no World Mission fields; the ride is the longboard")
	var numbers := {}
	for id in content.STORY_CHAIN: numbers[id] = [int(content.data.quests[id].get("chapter", 0)), content.chapter_number(id)]
	check(numbers.values().all(func(pair): return pair[0] == pair[1]), "data: every chapter field matches the chapter number the game shows", numbers)
	check(load("res://audio/mission_music.gd").MISSION_TRACKS.has(Q) and not load("res://audio/mission_music.gd").MISSION_TRACKS.has(OLD), "music: one score row for the chapter")

func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-trail-fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]; host.save.bucks = 400; host.save.difficulty = 0
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 240), "real Story boots")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(16); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.trail_network
	if host.get("tutorial"): host.tutorial = null
	await teleport(xz(content.place("story:ty_trail_hub")) + Vector2(4, -3))
	content._settle_npcs()
	rules()
	if only in ["", "migration"]: await migration()
	if only in ["", "strong"]: await play("strong", true)
	if only in ["", "clumsy"]: await play("clumsy", false)
	for label in timings:
		var t: Dictionary = timings[label]
		print("B93_TRAIL TIME %s total=%.0fs count=%s blaze=%s return=%s trishaw=%s race=%s" % [label, float(t.get("total", 0)), t.get("count"), t.get("blaze"), t.get("return"), t.get("trishaw"), t.get("race")])
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_TRAIL RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
