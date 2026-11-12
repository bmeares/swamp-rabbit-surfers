extends SceneTree
# b93 Trail Network chapters, played in the actual asynchronous Story world.
# A steering bot drives the real rider through Input actions (move_*, sprint,
# bell, jump) and answers choices with real key events. Two full runs:
#   strong: polite count, right blazes, a smooth trishaw ride, a winning race;
#   clumsy: buzzes walkers, wrong blazes, a bumpy trishaw, loses the race
#           (retries once, then rides on).
# Both must finish both chapters, pay each reward once, light the board line by
# line and unlock Steve's concert. Save migration cases run first.
#   tools/run_check.sh --fps --timeout=2400 check_b93_trail_network [-- --only=strong|clumsy|migration]
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const Q1 := "q_community_ride"
const Q2 := "q_ty_trail_connections"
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

func fresh_save(label: String):
	host.save.quests = {}; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]
	host.save.owned = ["bike"]; host.save.bucks = 400; host.save.difficulty = 0
	host.save.erase("trail_network"); host.save.erase("reedy_visit")
	for key in ["cutscenes_seen"]: host.save[key] = []
	content._repaired = {}; content.st()
	rider.allowed = ["walk", "bike"]; rider.mode = "bike"
	print("B93_TRAIL RUN ", label)

func play(label: String, strong: bool):
	fresh_save(label)
	var bucks0 := int(host.save.bucks)
	var t0 := game_seconds()
	timings[label] = {}
	# Chapter 1 — Ty's board briefing accepts the chapter.
	await talk("ty_houck")
	await settle_ui()
	await until(func(): return content.st().quests.has(Q1), 5)
	check(content.st().quests.has(Q1), label + ": Ty's short board briefing starts One Trail, Many Lines")
	check(board_lit().values().count(true) == 0, label + ": the board starts dark", board_lit())
	await until(func(): return mission.task_name == "count", 10)
	var objective: String = content.mission_text().split("\n")[-1]
	check(mission.task_name == "count" and objective.split(" ", false).size() <= 8, label + ": Green task objective is eight words or fewer", objective)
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
	# Return to Ty along Delano Drive.
	var r0 := game_seconds()
	var stand := xz(content.conversation_spot(content.npcs.ty_houck, rider))
	var back: Array = ROUTES.ORANGE.duplicate(); back.reverse()
	var trail_back: Array = ROUTES.COUNT.duplicate(); trail_back.reverse()
	await drive(back + trail_back.slice(1) + [stand], {"throttle": .7, "timeout": 120, "stop": func(): return xz(rider.global_position).distance_to(stand) < 7.0})
	print("B93_TRAIL DEBUG return distance ", xz(rider.global_position).distance_to(stand))
	timings[label].return = [0.0, game_seconds() - r0]
	var before1 := int(host.save.bucks)
	await talk("ty_houck")
	await settle_ui()
	check(content.quest_completed(Q1) and not content.st().quests.has(Q1), label + ": One Trail, Many Lines completes at Ty")
	var paid1 := int(host.save.bucks) - before1
	timings[label].chapter1 = game_seconds() - t0
	# Chapter 2 — Calin's offer.
	var t1 := game_seconds()
	await talk("calin_owens")
	await settle_ui()
	await until(func(): return content.st().quests.has(Q2), 5)
	check(content.st().quests.has(Q2), label + ": Calin's short board scene starts Connections for Everyone")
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
	var before2 := int(host.save.bucks)
	await talk("calin_owens")
	var celebrated := false
	var pair := false
	for i in 1500:
		var victory = content.get("mission_complete")
		if is_instance_valid(victory) and victory.active() and i % 120 == 119: victory.dismiss()
		if host.cutscenes.active():
			pair = host.cutscenes.actors.has("ty_houck") and host.cutscenes.actors.has("calin_owens")
			celebrated = content.get_node("UnityDestinations")._celebrate_t > 0.0
			if pair and celebrated: break
		await physics(1)
	check(pair and celebrated, label + ": the finale keeps both collaborators in frame while the network lights up", [pair, celebrated])
	await settle_ui()
	timings[label].chapter2 = game_seconds() - t1
	check(content.quest_completed(Q2) and board_lit().values().count(true) == 4, label + ": all four lines lit after the finale", board_lit())
	check(content.next_mission().get("id", "") == "q_steve_concert" or content.quest_available(content.data.quests.q_steve_concert), label + ": Steve's concert unlocks", content.next_mission().get("id", ""))
	var paid2 := int(host.save.bucks) - before2
	check(paid1 == 240 and paid2 == 120 and host.save.done.count(Q1) == 1 and host.save.done.count(Q2) == 1 and host.save.owned.count("souvenir_community_ride") == 1, label + ": rewards are granted once (240 + 120)", [paid1, paid2, int(host.save.bucks) - bucks0])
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
func migrate_case(name: String, save: Dictionary) -> Dictionary:
	var keep: Dictionary = host.save.duplicate(true)
	for k in ["quests", "done", "story_completed", "trail_story_version", "community_ride_keepsake", "trail_network", "bucks", "owned"]: host.save.erase(k)
	for k in save: host.save[k] = save[k]
	content._repaired = {}; content.st()
	var out: Dictionary = host.save.duplicate(true)
	out.task = mission.current().get("task", "")
	out.lit = RULES.lit_lines(host.save)
	out.legacy = content.community_ride.complete_in(host.save)
	out.phase = content.community_ride.phase()
	host.save.clear(); host.save.merge(keep)
	content._repaired = {}
	print("B93_TRAIL MIGRATE ", name, " quests=", out.get("quests", {}), " task=", out.task)
	return out

func migration():
	var base := {"done": ["q_mike_pizza"], "story_completed": ["q_mike_pizza"], "bucks": 777, "owned": ["bike"]}
	var done := base.duplicate(true); done.done += [Q1, Q2]; done.story_completed += [Q1, Q2]; done.owned = ["bike", "souvenir_community_ride"]; done.quests = {}; done.trail_story_version = 92
	var a := migrate_case("completed-before", done)
	check(a.quests.is_empty() and Q1 in a.done and Q2 in a.done and int(a.bucks) == 777 and a.lit.values().count(true) == 4 and "souvenir_community_ride" in a.owned, "migration: completed chapters stay completed, rewards intact, all lines lit", a.lit)
	var b92_one := base.duplicate(true); b92_one.quests = {Q1: {"step": 1, "n": 0.0, "v": 92}}; b92_one.trail_story_version = 92
	var b := migrate_case("active-b92-chapter-1", b92_one)
	check(int(b.quests[Q1].step) == 0 and int(b.quests[Q1].v) == 93 and b.task == "count", "migration: a b92 chapter-1 conversation restarts at the trail count", b.quests)
	var b92_two := base.duplicate(true); b92_two.done += [Q1]; b92_two.story_completed += [Q1]; b92_two.quests = {Q2: {"step": 1, "n": 0.0, "v": 92}}
	var c := migrate_case("active-b92-chapter-2", b92_two)
	check(int(c.quests[Q2].step) == 0 and c.task == "trishaw" and c.lit.green and c.lit.orange and not c.lit.blue, "migration: a b92 chapter-2 conversation restarts at the trishaw ride, chapter 1 lines lit", c.lit)
	var legacy := base.duplicate(true); legacy.quests = {Q1: {"step": 3, "v": 88, "ride_work": {"version": 2, "scouted": [true, true], "delivered": [true, true], "prepared": true, "route": 2}}, Q2: {"step": 2, "v": 88}}
	var d := migrate_case("legacy-pre-b92-active", legacy)
	check(int(d.quests[Q1].step) == 0 and not d.quests[Q1].has("ride_work") and not d.quests.has(Q2) and d.task == "count" and int(d.trail_story_version) == 92 and d.phase == -1, "migration: legacy b88 errands restart at the count; the early photo errand waits its turn", d.quests)
	var keepsake := base.duplicate(true); keepsake.done += [Q1]; keepsake.story_completed += [Q1]; keepsake.quests = {}; keepsake.community_ride_keepsake = {"version": 2, "route": 4}; keepsake.erase("trail_story_version")
	var e := migrate_case("legacy-pre-b92-completed", keepsake)
	check(e.legacy and e.lit.green and e.lit.orange and e.has("community_ride_keepsake"), "migration: a legacy community-ride keepsake still shows, chapter 1 lines lit", e.lit)
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var f := migrate_case("fresh", fresh)
	check(f.quests.is_empty() and f.lit.values().count(true) == 0 and f.task == "", "migration: a fresh save has a dark board and no task", f.lit)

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
	if only in ["", "migration"]: migration()
	if only in ["", "strong"]: await play("strong", true)
	if only in ["", "clumsy"]: await play("clumsy", false)
	for label in timings:
		var t: Dictionary = timings[label]
		print("B93_TRAIL TIME %s chapter1=%.0fs chapter2=%.0fs count=%s blaze=%s return=%s trishaw=%s race=%s" % [label, float(t.get("chapter1", 0)), float(t.get("chapter2", 0)), t.get("count"), t.get("blaze"), t.get("return"), t.get("trishaw"), t.get("race")])
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_TRAIL RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
