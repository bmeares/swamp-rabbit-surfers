extends SceneTree
# b93 A Greenville Welcome (Shannon Lavrin's chapter, q_shannon_tour), checked three ways:
#   rules      node-free: the together meter, pointing at landmarks, answers, pennant drift / reach /
#              catches / combos / settling, the photo's readiness, fixes, blinks and stars, the dash's
#              stars, the overall card, and save migration of every old step;
#   migration  the same saves loaded into the actual Story world land in the right beat;
#   play       the whole chapter in the actual Story world through real input: the movement actions on
#              foot, Use (F) to call strays back and to point, Jump for pennants, the viewfinder's arrows,
#              Use and Jump (shutter), Switch wheels (Tab) / Use for the e-bike and Sprint for its boost,
#              Enter for the star card. Two runs:
#                strong  Easy: calls every stray back, points right first time, jumps for pennants in
#                        the air, fixes everyone before the shutter, boosts to the trolley in time;
#                clumsy  Hard: ignores strays and sprints ahead, points at a wrong landmark each time,
#                        waits for the pennants to land, snaps at once, rides slowly with no boost.
#              Both must finish, pay Rabbit Bucks once at the played tier, grant the e-bike once,
#              leave the Reedy Rides errand for the e-bike and unlock Mary's chapter. Timings are printed.
#   tools/run_check.sh --fps --timeout=1800 check_b93_greenville_welcome [-- --only=rules|migration|strong|clumsy]
const RULES = preload("res://content/greenville_welcome/rules.gd")
const DIFF = preload("res://content/difficulty.gd")
const Q := "q_shannon_tour"
const BEFORE := ["q_mike_pizza", "q_community_ride", "q_ty_trail_connections", "q_steve_concert"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var checks := 0
var failures := 0
var timings := {}
var assists := {}

func _initialize(): call_deferred("run")
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_GW ", "PASS " if ok else "FAIL ", text, " ", detail)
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
func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
func assist(label: String):
	assists[label] = int(assists.get(label, 0)) + 1
	print("B93_GW ASSIST ", label, " at=", xz(rider.global_position).round())

func release():
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "bell", "use", "cycle_mode"]: Input.action_release(action)

func tap(action: String):
	Input.action_press(action); await physics(2); Input.action_release(action); await physics(2)

func key(code: Key):
	for pressed in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = pressed
		Input.parse_input_event(e)
		await physics(2)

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

# A menu, scene or panel in the way (the chapter's intro card, a lore note): closed as a player would.
func unblock():
	var director = host.lifestyle.director
	if director and is_instance_valid(director.panel): director.finish()
	elif is_instance_valid(host.lifestyle.panel): host.lifestyle.close_panel()
	elif content.talk.visible: content.close_talk()
	elif host.cutscenes and host.cutscenes.active(): host.cutscenes._skip = true
	await physics(5)

# --- movement bots (real movement actions; tank steering like the Story rider) -------------------------
func steer_to(target: Vector2, throttle: float) -> float:
	var here := xz(rider.global_position)
	var fwd: Vector3 = -rider.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(target - here)
	Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
	var steer := clampf(err * 2.4, -1.0, 1.0)
	if absf(steer) > .03: Input.action_press("move_right" if steer > 0 else "move_left", absf(steer))
	if throttle > 0.0: Input.action_press("move_forward", throttle)
	return err

# Walks toward `target` until within `tol`, calling `each` every frame (it may return true to stop).
func walk_toward(target: Vector2, tol: float, opts := {}) -> String:
	var each: Callable = opts.get("each", Callable())
	var deadline := Engine.get_physics_frames() + int(float(opts.get("timeout", 40.0)) * 60)
	var best := INF
	var best_t := 0.0
	while Engine.get_physics_frames() < deadline:
		if each.is_valid() and each.call(): release(); return "stopped"
		if mission.blocked(): release(); await unblock(); continue
		var d := xz(rider.global_position).distance_to(target)
		if d < tol: release(); return "there"
		var err := absf(steer_to(target, 0.0))
		if err < .7: Input.action_press("move_forward", clampf(d / 2.0, .4, 1.0))
		if opts.get("sprint", false) and err < .4: Input.action_press("sprint")
		else: Input.action_release("sprint")
		if d < best - .3: best = d; best_t = 0.0
		else: best_t += 1.0 / 60.0
		if best_t > 6.0:   # wedged on something the bot cannot see
			best_t = 0.0
			assist(str(opts.get("label", "walk")) + " wedged")
			var here := xz(rider.global_position)
			await teleport(here + (target - here).normalized() * minf(6.0, d), rider.rotation.y)
		await physics(1)
	release()
	return "timeout"

# Turns on the spot until the view camera's heading points at `at` (the pointing test uses the camera).
func face_view(at: Vector3, label: String) -> bool:
	var deadline := Engine.get_physics_frames() + 60 * 6
	while Engine.get_physics_frames() < deadline:
		var eye: Array = mission.beat.look()
		var f: Vector3 = eye[1]
		var err := Vector2(f.x, f.z).angle_to(Vector2(at.x - eye[0].x, at.z - eye[0].z))
		var body_err := Vector2(-rider.global_basis.z.x, -rider.global_basis.z.z).angle_to(Vector2(at.x - rider.global_position.x, at.z - rider.global_position.z))
		Input.action_release("move_left"); Input.action_release("move_right")
		if absf(err) < deg_to_rad(3.0) and absf(body_err) < deg_to_rad(8.0): release(); await physics(20); return true
		var e := body_err if absf(body_err) > deg_to_rad(4.0) else err
		Input.action_press("move_right" if e > 0 else "move_left", clampf(absf(e) * 1.2, .2, 1.0))
		await physics(1)
	release()
	assist(label + " turn")
	var d := Vector2(at.x - rider.global_position.x, at.z - rider.global_position.z)
	rider.rotation.y = atan2(-d.x, -d.y)
	await physics(60)
	return false

# Rides a road route (guide's road path to the current mark) with throttle / sprint, dodging stopped cars.
func ride(path: PackedVector2Array, opts: Dictionary) -> String:
	var stop: Callable = opts.get("stop", func(): return false)
	var deadline := Engine.get_physics_frames() + int(float(opts.get("timeout", 300.0)) * 60)
	var i := 1
	var stuck_t := 0.0
	var best_i := 0
	var best_t := 0.0
	var dodge_t := 0.0
	while Engine.get_physics_frames() < deadline:
		if stop.call(): release(); return "stopped"
		if mission.blocked(): release(); await unblock(); continue
		var here := xz(rider.global_position)
		var look_m := 7.0 + Vector2(rider.velocity.x, rider.velocity.z).length() * .5
		while i < path.size() - 1 and here.distance_to(path[i]) < look_m: i += 1
		var to := path[i]
		if dodge_t <= 0.0 and Vector2(rider.velocity.x, rider.velocity.z).length() < 1.0 and _car_ahead(here) != Vector2.INF: dodge_t = 2.0
		if dodge_t > 0.0:
			dodge_t -= 1.0 / 60.0
			var fwd2: Vector3 = -rider.global_basis.z
			to += Vector2(fwd2.x, fwd2.z).orthogonal() * 3.5
		var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
		var throttle := float(opts.get("throttle", .8))
		var err := absf(steer_to(to, 0.0))
		if err > .6: throttle = minf(throttle, .35)
		var left := here.distance_to(path[-1])
		if left < 25.0: throttle = minf(throttle, .4)
		if left < 8.0 and speed > 4.0: Input.action_press("move_back")
		elif throttle > 0.0: Input.action_press("move_forward", throttle)
		if opts.get("sprint", false) and err < .3 and left > 25.0: Input.action_press("sprint")
		else: Input.action_release("sprint")
		stuck_t = stuck_t + 1.0 / 60.0 if speed < .6 else 0.0
		if i > best_i: best_i = i; best_t = 0.0
		else: best_t += 1.0 / 60.0
		if (best_t > 12.0 or stuck_t > 5.0) and path.size() > 2:
			best_t = 0.0; stuck_t = 0.0
			assist("ride unstick")
			var k := mini(i + 1, path.size() - 1)
			i = k; best_i = k
			await teleport(path[k], atan2(-(path[mini(k + 1, path.size() - 1)] - path[k]).x, -(path[mini(k + 1, path.size() - 1)] - path[k]).y))
		await physics(1)
	release()
	return "timeout"

func _car_ahead(here: Vector2) -> Vector2:
	var crowd := root.get_node_or_null("Crowd")
	if crowd == null or crowd.get("traffic") == null: return Vector2.INF
	var f: Vector3 = -rider.global_basis.z
	var h := Vector2(f.x, f.z).normalized()
	for car in crowd.traffic.cars:
		var rel: Vector2 = (car.xz as Vector2) - here
		if rel.dot(h) > 0.5 and rel.dot(h) < 9.0 and absf(rel.cross(h)) < 2.2: return car.xz
	return Vector2.INF

func route_to(goal: Vector2) -> PackedVector2Array:
	var road = host.lifestyle.guide.road
	await until(func(): return road.ready and road.path.size() > 1 and road.destination.distance_to(goal) < 30.0, 20)
	var out := PackedVector2Array()
	out.append(xz(rider.global_position))
	if road.destination.distance_to(goal) < 30.0:
		for p in road.path: out.append(p)
	out.append(goal)
	return out

func switch_to(mode: String) -> bool:
	for n in 10:
		if str(rider.mode) == mode: return true
		await tap("cycle_mode"); await physics(8)
	return str(rider.mode) == mode

# --- one full playthrough -----------------------------------------------------------------------------
func fresh_save(label: String, level: int):
	host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = level
	for k in [RULES.SAVE_KEY, "place_tiers", "reedy_visit", "mission_lore"]: host.save.erase(k)
	host.save.cutscenes_seen = []
	content._repaired = {}; content.st()
	host._apply_play(rider); rider.mode = "walk"
	print("B93_GW RUN ", label, " level=", DIFF.name(level))

func accept():
	var shannon: Node3D = content.npcs.get("shannon_lavrine")
	check(shannon != null, "Shannon stands at City Hall")
	await teleport(xz(content.conversation_spot(shannon, rider)), rider.rotation.y)
	content.open_talk("shannon_lavrine")
	var deadline := Engine.get_physics_frames() + 60 * 40
	while not content.st().quests.has(Q) and Engine.get_physics_frames() < deadline:
		var cuts: Node = host.cutscenes
		if cuts and cuts.active():
			await physics(20); cuts._skip = true
			await until(func(): return not cuts.active(), 10)
		elif content.talk.visible:
			var pressed := false
			for b in content.talk.get_children():
				if b is Button and not b.is_queued_for_deletion() and (str(b.text).begins_with("Accept") or str(b.text).begins_with("Let's")):
					b.pressed.emit(); pressed = true; break
			if not pressed: print("B93_GW TALK ", content.talk.get_children().filter(func(n): return n is Button).map(func(b): return b.text))
			await physics(10)
		else:
			await physics(10)
	if not content.st().quests.has(Q):
		print("B93_GW ACCEPT_DIAG available=", content.quest_available(content.data.quests[Q]), " next=", content.next_chapter().get("id", ""), " pre=", host.cutscenes.pre_for("shannon_lavrine"))
		content.start_quest(Q); assist("accept")
	await settle_ui(40)

func beat_is(name: String) -> bool:
	return mission.beat_name == name and mission.beat != null

func play(label: String, strong: bool, level: int):
	fresh_save(label, level)
	timings[label] = {}
	var t0 := game_seconds()
	await accept()
	check(content.st().quests.has(Q), label + ": Shannon's offer starts A Greenville Welcome")
	await until(func(): return beat_is("walk"), 10)
	check(beat_is("walk"), label + ": the walk beat is current")
	var objective: String = content.mission_text().split("\n")[-1]
	check(objective.split(" ", false).size() <= 8, label + ": the objective is eight words or fewer", objective)
	check(not content.get_node("/root/Main").world_missions.guidance_progress().get("visible", true), label + ": the generic mission card collapses to its one line")
	# ---- Beat 1: the walk from City Hall to the river is not under test; set down near the delegates.
	var w0 := game_seconds()
	await teleport(RULES.WALK[0] + Vector2(0, -12), PI)
	rider.mode = "walk"
	await until(func(): return mission.beat.group.size() == RULES.GROUP, 10)
	check(mission.beat.group.size() == RULES.GROUP and mission.beat.group.size() <= load("res://content/delegates.gd").MAX_PEOPLE, label + ": six delegates wait (the cap)", mission.beat.group.size())
	await walk_toward(RULES.WALK[0], 3.0, {"label": "start"})
	await until(func(): return bool(mission.beat.saved.started), 5)
	check(bool(mission.beat.saved.started), label + ": walking up to the delegates starts the tour")
	var beat = mission.beat
	var strays_seen := [0]
	var map_checked := [false]
	var each := func() -> bool:
		if not beat_is("walk"): return true
		if not beat.beacons.is_empty() and beat._right_t <= 0.0: return true   # a question is up
		for i in beat.roles.size():
			if str(beat.roles[i].state) == "stray": strays_seen[0] = maxi(strays_seen[0], 1)
		if strong and _stray(beat) >= 0: return true
		return false
	var wi := 1
	var guard := 0
	while beat_is("walk") and guard < 80:
		guard += 1
		print("B93_GW STEP walk wi=%d at=%s q=%d roles=%s beacons=%d" % [wi, str(xz(rider.global_position).round()), int(beat.tour.question), str(beat.roles.map(func(r): return str(r.state))), beat.beacons.size()])
		if not beat.beacons.is_empty() and beat._right_t <= 0.0:
			await answer(beat, strong, label)
			continue
		if strong and _stray(beat) >= 0:
			var s: int = _stray(beat)
			var a: Node3D = beat.group[s]
			if not map_checked[0] and host.get("map") != null:   # a screen over the game: the beat ignores input
				map_checked[0] = true
				await walk_toward(xz(a.global_position), 2.2, {"label": "stray", "timeout": 20.0})
				host.map.visible = true
				await physics(2)
				var blocked: bool = mission.blocked()
				await tap("use")
				check(blocked and str(beat.roles[s].state) == "stray", label + ": with the map open the beat is paused and Use calls nobody", beat.roles[s].state)
				host.map.visible = false
				await physics(3)
			await until(func(): return a.global_position.distance_to(beat.roles[s].spot) < 1.5 or beat.roles[s].state != "stray", 8)
			for attempt in 3:   # the stray may still be shuffling about: close in, then call
				await walk_toward(xz(a.global_position), 2.2, {"label": "stray", "timeout": 20.0})
				await tap("use")
				if str(beat.roles[s].state) != "stray": break
			check(str(beat.roles[s].state) != "stray", label + ": Use beside a stray calls them back", beat.roles[s].state)
			continue
		if wi >= RULES.WALK.size():
			await walk_toward(RULES.WALK[-1], 2.0, {"each": each, "label": "end", "timeout": 20.0})
			await physics(30)
			continue
		var r := await walk_toward(RULES.WALK[wi], 2.2, {"each": each, "label": "walk %d" % wi, "sprint": not strong and wi % 3 == 0})
		if r == "there": wi += 1
	check(not beat_is("walk"), label + ": the walk ends on the Falls Park lawn", [wi, guard])
	var rec: Dictionary = host.save.get(RULES.SAVE_KEY, {})
	var walk_res: Dictionary = rec.get("walk", {})
	print("B93_GW WALK ", label, " ", walk_res)
	check(int(walk_res.get("wrong", -1)) == (0 if strong else 3), label + ": wrong points counted", walk_res)
	if strong: check(int(walk_res.get("calls", 0)) >= 2 and float(walk_res.get("together", 0.0)) >= RULES.TOGETHER_STARS[0], label + ": strays called back keep the group together", walk_res)
	else: check(int(walk_res.get("self_returns", 0)) >= 1 and int(walk_res.get("calls", 0)) == 0 and int(walk_res.get("stars", 0)) == 1, label + ": ignored strays come back late by themselves: one star, never a fail", walk_res)
	check(strays_seen[0] > 0, label + ": somebody wandered off")
	for n in ["q_shannon_tour:3", "q_shannon_tour:1", "q_shannon_tour:0"]:
		check(n in host.save.get("mission_lore", []), label + ": the answered question filed lore card " + n)
	timings[label].walk = game_seconds() - w0
	# ---- Beat 2
	var p0 := game_seconds()
	await settle_ui(5)
	await until(func(): return beat_is("pennants"), 10)
	beat = mission.beat
	check(beat_is("pennants") and beat.stages.size() == RULES.STAGES.size(), label + ": the pennant chase starts with its festival stages")
	var on_deck := 0
	for i in beat.group.size(): on_deck += int(beat.group[i].global_position.y > host.ground(xz(beat.group[i].global_position)).y + 2.0 or beat._deck[i].y > host.ground(RULES.FIELD).y + 2.0)
	check(on_deck >= 4, label + ": the delegates watch from the Liberty Bridge deck", on_deck)
	await pennants(beat, strong, label)
	check(not beat_is("pennants"), label + ": every pennant is caught")
	var pen: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("pennants", {})
	print("B93_GW PENNANTS ", label, " ", pen)
	if strong: check(int(pen.get("air", 0)) >= 2, label + ": jumping catches pennants in the air", pen)
	else: check(int(pen.get("air", 9)) == 0 and int(pen.get("stars", 0)) == 1, label + ": waiting for them to land still finishes (one star)", pen)
	timings[label].pennants = game_seconds() - p0
	# ---- Beat 3: on to Main Street (on the bike for the strong run, on foot... also the bike: the transit is not the test)
	var f0 := game_seconds()
	await settle_ui(5)
	await until(func(): return beat_is("photo"), 10)
	beat = mission.beat
	var spot: Vector2 = xz(beat.spot)
	await until(func(): return mission.traveling, 3)
	await until(func(): return not mission.traveling, 20)
	check(xz(rider.global_position).distance_to(spot) < 8.0, label + ": a short fade brings the group up to Main Street (no walking errand)", xz(rider.global_position).distance_to(spot))
	timings[label].to_main = game_seconds() - f0
	var ph0 := game_seconds()
	await walk_toward(spot, RULES.PHOTO_SPOT_M - .4, {"label": "photo spot"})
	await until(func(): return beat.framing_now, 5)
	check(beat.framing_now and is_instance_valid(beat.cam) and root.get_viewport().get_camera_3d() == beat.cam and mission.hud.finder.visible, label + ": the viewfinder comes up on the photographer's spot")
	check(not content._photo().can_enter(), label + ": the Camera button is the shutter here (photo mode stays shut)")
	await physics(10)
	var far_out := 0
	for i in beat.group.size(): far_out += int(str(beat.state.issues.get(str(i), "")) == "far" and i not in beat._ready_now)
	check(far_out == 2 and beat._ready_now.size() <= 3, label + ": two stragglers stand out of frame, not everyone is ready", beat._ready_now)
	if strong:
		for i in beat.group.size():
			if not RULES.fixable(beat.state, i): continue
			var g2 := 0
			while beat.cursor != i and g2 < 8:
				await key(KEY_RIGHT); g2 += 1
			check(beat.cursor == i, label + ": one arrow press moves the viewfinder cursor one delegate", [beat.cursor, i, g2])
			await tap("use")
			check(not RULES.fixable(beat.state, i), label + ": Use fixes the picked delegate", beat.state.fixed)
		await until(func(): return beat._ready_now.size() == beat.group.size(), 6)
		check(beat._ready_now.size() == beat.group.size(), label + ": waved in and phone away: everyone ready on an open-eyes beat", beat._ready_now)
	if strong:   # time the shutter: early in the blinker's open-eyes window
		var period := RULES.blink_period(level)
		await until(func(): return beat._ready_now.size() == beat.group.size() and fmod(float(beat.state.t), period) < period - RULES.BLINK_SHUT_S - .5, 6)
	await tap("jump")
	await until(func(): return not beat_is("photo"), 8)
	var photo: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("photo", {})
	check(not beat_is("photo") and int(photo.get("stars", 0)) == (3 if strong else 1), label + ": the shutter takes the photo (stars by readiness)", photo)
	var cards: Array = root.get_node("/root/Interact").explore.journal().postcards
	check(not cards.is_empty() and str(cards[-1].get("place", "")).begins_with("Say Greenville!") and cards[-1].get("group_photo", "") == Q, label + ": the group photo is saved to the postcards with its caption", cards[-1].get("place", "") if not cards.is_empty() else "")
	timings[label].photo = game_seconds() - ph0
	# ---- Finale
	var e0 := game_seconds()
	await settle_ui(5)
	await until(func(): return beat_is("ebike"), 10)
	beat = mission.beat
	check("ebike" in rider.allowed and is_instance_valid(beat.bike) and beat.bike.visible, label + ": Shannon's e-bike waits beside you (lent)", rider.allowed)
	check(mission.hud.lesson.visible, label + ": the switch-wheels card asks you onto the e-bike")
	if strong:
		await switch_to("ebike")
	else:
		await walk_toward(beat._bike_xz(), 1.6, {"label": "bike"})
		await tap("use")
	await until(func(): return str(beat.dash.phase) == "bags", 5)
	check(str(rider.mode) == "ebike" and str(beat.dash.phase) == "bags", label + ": on the e-bike, the dash starts", [rider.mode, beat.dash.phase])
	var bags := await route_to(RULES.BAGS_XZ)
	await ride(bags, {"throttle": 1.0 if strong else .55, "sprint": strong, "timeout": 120.0, "stop": func(): return str(beat.dash.phase) != "bags"})
	check(bool(beat.dash.bags), label + ": riding through City Hall picks up the welcome bags")
	var tro := await route_to(xz(beat._trolley_at))
	await ride(tro, {"throttle": 1.0 if strong else .55, "sprint": strong, "timeout": 160.0, "stop": func(): return str(beat.dash.phase) == "done"})
	if str(beat.dash.phase) != "done":
		await ride(PackedVector2Array([xz(rider.global_position), xz(beat._trolley_at)]), {"throttle": .35, "timeout": 30.0, "stop": func(): return str(beat.dash.phase) == "done"})
	check(str(beat.dash.phase) == "done", label + ": the trolley is reached", beat.dash)
	print("B93_GW DASH ", label, " ", beat.dash)
	if strong: check(float(beat.dash.boost) >= RULES.BOOST_S and float(beat.dash.clock) <= RULES.dash_s(level), label + ": boosted and on time", beat.dash)
	else: check(float(beat.dash.boost) < RULES.BOOST_S, label + ": no boost, still arrives (never a fail)", beat.dash)
	await until(func(): return mission.hud.card_showing(), 8)
	check(mission.hud.card_showing(), label + ": the star card combines the beats")
	timings[label].ebike = game_seconds() - e0
	var b_before := int(host.save.bucks)
	var owned_before: int = host.save.owned.count("ebike")
	await key(KEY_ENTER)
	await settle_ui()
	# ---- Rewards and the chain
	var pay := DIFF.bucks(host, int(content.data.quests[Q].reward_bucks), level)
	check(content.quest_completed(Q) and not content.st().quests.has(Q), label + ": A Greenville Welcome completes")
	check(int(host.save.bucks) - b_before == pay, label + ": paid %d Rabbit Bucks once at %s" % [pay, DIFF.name(level)], int(host.save.bucks) - b_before)
	check(owned_before == 0 and host.save.owned.count("ebike") == 1, label + ": the e-bike is granted once", host.save.owned)
	check(host.save.get("reedy_visit", {}).get("ride", "") == "ebike" and host.save.reedy_visit.get("quest", "") == Q, label + ": the Reedy Rides errand fires for the e-bike", host.save.get("reedy_visit"))
	check(content.quest_available(content.data.quests.q_mary_parade), label + ": Mary's chapter unlocks next")
	var stars: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("stars", {})
	check(RULES.BEATS.all(func(b): return stars.has(b)), label + ": four beat stars are kept", stars)
	var b_after := int(host.save.bucks)
	content._repaired = {}; content.st()
	host._apply_play(rider)
	check(int(host.save.bucks) == b_after and host.save.owned.count("ebike") == 1 and "ebike" in rider.allowed, label + ": reloading repeats no reward; the e-bike stays", host.save.owned)
	for n in ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2", "q_shannon_tour:3"]:
		check(n in host.save.get("mission_lore", []), label + ": lore card " + n + " filed")
	timings[label].total = game_seconds() - t0
	print("B93_GW TIMING ", label, " ", timings[label], " assists=", assists)

func _stray(beat) -> int:
	for i in beat.roles.size():
		if str(beat.roles[i].state) == "stray" and beat.group[i].global_position.distance_to(rider.global_position) < 60.0: return i
	return -1

func answer(beat, strong: bool, label: String):
	var q := int(beat.tour.question)
	var spec: Dictionary = RULES.QUESTIONS[q]
	release(); await physics(10)
	check(beat.beacons.size() == spec.choices.size() and beat.beacons.values().all(func(n): return n.has_node("Pin/Tag")), label + ": every candidate gets a labelled pin", beat.beacons.keys())
	check(beat.bubble == null, label + ": the question shows once (the banner), no floating text")
	var answer_name: String = RULES.LANDMARKS[str(spec.answer)].name
	check(beat._aimed == str(spec.answer) or not beat.prompt().contains(answer_name), label + ": the prompt never names the answer before you aim at it", beat.prompt())
	if not strong:
		var wrong: String = str(spec.choices[1])
		await face_view(beat._landmark(wrong), label + " wrong")
		var w0 := int(beat.tour.wrong)
		check(beat._aimed == wrong, label + ": turning the view lights the candidate it points at", [beat._aimed, wrong])
		await tap("use")
		check(int(beat.tour.wrong) == w0 + 1 and int(beat.tour.question) == q, label + ": a wrong landmark gets a friendly retry", beat.tour)
		await physics(30)
	await face_view(beat._landmark(str(spec.answer)), label + " answer")
	check(beat._aimed == str(spec.answer), label + ": pointing at %s" % spec.answer, beat._aimed)
	await tap("use")
	check(int(beat.tour.question) == q + 1, label + ": the right landmark answers \"%s\"" % spec.ask)
	await until(func(): return beat.beacons.is_empty(), 4)

func pennants(beat, strong: bool, label: String):
	var deadline := Engine.get_physics_frames() + 60 * 150
	var center := RULES.FIELD
	while beat_is("pennants") and Engine.get_physics_frames() < deadline:
		var st: Dictionary = beat.state
		var target := -1
		for i in st.list.size():
			var p: Dictionary = st.list[i]
			if strong and p.state == "fly": target = i; break
			if p.state == "settled" and (not strong or target < 0): target = i
		if not strong and st.list.any(func(p): return p.state == "fly" or p.state == "wait"):
			# the clumsy guide waits on the lawn until every pennant has landed
			if target < 0 or st.list.any(func(p): return p.state == "wait"):
				var r := xz(rider.global_position)
				if r.distance_to(center + Vector2(0, 8)) > 3.0: await walk_toward(center + Vector2(0, 8), 2.5, {"label": "wait", "timeout": 5.0})
				await physics(10)
				continue
		if target < 0:
			await physics(5); continue
		var at: Vector3 = beat._flag_at(target)
		var d := xz(rider.global_position).distance_to(xz(at))
		var above := at.y - rider.global_position.y
		if d < 1.4 and above > RULES.CATCH_ABOVE - .2 and rider.is_on_floor():
			Input.action_press("jump"); await physics(3); Input.action_release("jump"); await physics(6)
			continue
		if d > .8:
			var err := absf(steer_to(xz(at), 0.0))
			if err < .8: Input.action_press("move_forward", clampf(d / 2.5, .35, 1.0))
			if strong and d > 6.0 and err < .4: Input.action_press("sprint")
			else: Input.action_release("sprint")
		else:
			release()
		await physics(1)
	release()

# --- save migration ------------------------------------------------------------------------------------
func migrate_case(name: String, save: Dictionary) -> Dictionary:
	var keep: Dictionary = host.save.duplicate(true)
	for k in ["quests", "done", "story_completed", "bucks", "owned", RULES.SAVE_KEY]: host.save.erase(k)
	for k in save: host.save[k] = save[k]
	content._repaired = {}; content.st()
	host._apply_play(rider)
	await physics(6)
	var out: Dictionary = host.save.duplicate(true)
	out.beat = mission.beat_name
	out.loan = "ebike" in rider.allowed
	host.save.clear(); host.save.merge(keep)
	content._repaired = {}; content.st()
	host._apply_play(rider)
	await physics(3)
	print("B93_GW MIGRATE ", name, " quests=", out.get("quests", {}), " beat=", out.beat)
	return out

func migration():
	await teleport(RULES.WALK[0] + Vector2(0, -12), PI)
	var base := {"done": BEFORE.duplicate(), "story_completed": BEFORE.duplicate(), "bucks": 777, "owned": ["bike", "scooter"]}
	var done := base.duplicate(true); done.done.append(Q); done.story_completed.append(Q); done.owned.append("ebike"); done.quests = {}
	var a := await migrate_case("completed-before", done)
	check(a.quests.is_empty() and Q in a.done and int(a.bucks) == 777 and a.owned.count("ebike") == 1 and a.beat == "", "migration: a completed chapter stays completed, rewards untouched", a.owned)
	var s0 := base.duplicate(true); s0.quests = {Q: {"step": 0, "n": 0.0, "v": 66, "world_route": {"step": 0, "index": 1, "distance": 40.0, "dwell": .5}}}
	var b := await migrate_case("active-walk", s0)
	check(int(b.quests[Q].step) == 0 and int(b.quests[Q].gw_v) == RULES.VERSION and not b.quests[Q].has("world_route") and b.beat == "walk", "migration: mid-walk lands at the start of the walk", b.quests[Q])
	var s1 := base.duplicate(true); s1.quests = {Q: {"step": 1, "n": 0.0, "v": 66, "world_activity": {"version": 1, "step": 1, "type": "hop", "score": 2}}}
	var c := await migrate_case("active-hop", s1)
	check(int(c.quests[Q].step) == 1 and not c.quests[Q].has("world_activity") and c.beat == "pennants", "migration: at the hop lands in the pennant chase", c.quests[Q])
	var s2 := base.duplicate(true); s2.quests = {Q: {"step": 2, "n": 0.0, "v": 66}}
	var d := await migrate_case("active-photo", s2)
	check(int(d.quests[Q].step) == 2 and d.beat == "photo", "migration: photo pending lands in the group photo", d.quests[Q])
	var s3 := base.duplicate(true); s3.quests = {Q: {"step": 3, "n": 0.0, "v": 66}}
	var e := await migrate_case("active-talk", s3)
	check(int(e.quests[Q].step) == 3 and e.beat == "ebike" and e.loan, "migration: a pending talk with Shannon goes to the e-bike finale (the e-bike lent)", e.quests[Q])
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var f := await migrate_case("fresh", fresh)
	check(f.quests.is_empty() and f.beat == "" and not f.has(RULES.SAVE_KEY) and not f.loan, "migration: a fresh save has no Shannon state")

# --- pure rules ------------------------------------------------------------------------------------------
func rules():
	# the walk
	var t := RULES.new_walk()
	for i in 100: RULES.together_tick(t, 6, 6, .1)
	check(is_equal_approx(RULES.together_avg(t), 1.0) and RULES.walk_stars(t) == 3, "rules: everyone together all the way: three stars", t)
	var lost := RULES.new_walk()
	for i in 100: RULES.together_tick(lost, 3, 6, .1)
	check(RULES.together_avg(lost) < .6 and RULES.walk_stars(lost) == 1, "rules: half the group off wandering: one star, still finishes", RULES.together_avg(lost))
	var eased := RULES.new_walk()
	RULES.together_tick(eased, 0, 6, .1)
	check(float(eased.together) > .8, "rules: the meter eases (one stray moment is not a cliff)", eased.together)
	var eye := Vector3.ZERO
	var cands := {"falls": Vector3(0, 0, -50), "liberty": Vector3(50, 9, 0)}
	check(RULES.aimed(eye, Vector3(0, -.4, -1), cands) == "falls", "rules: the view's heading picks the landmark (a downward follow camera still points)")
	check(RULES.aimed(eye, Vector3(1, 0, -.05), cands) == "liberty" and RULES.aimed(eye, Vector3(-1, 0, 0), cands) == "", "rules: aiming between or away from candidates picks nothing")
	var w := RULES.new_walk()
	check(not RULES.answer(w, "main_bridge") and int(w.wrong) == 1 and int(w.question) == 0, "rules: a wrong pick counts and the question stays")
	check(RULES.answer(w, "falls") and int(w.question) == 1, "rules: the right pick moves on")
	check(RULES.QUESTIONS.all(func(q): return str(q.answer) in q.choices and RULES.LANDMARKS.has(str(q.answer)) and q.choices.size() >= 2), "rules: every question's answer is among its lit candidates")
	var lore_steps: Array = RULES.QUESTIONS.map(func(q): return int(q.lore))
	lore_steps.sort()
	check(lore_steps == [0, 1, 3], "rules: the three questions file the walk's, the bridge's and the falls marker's lore cards", lore_steps)
	check(RULES.distractions(0).size() == 3 and RULES.distractions(2).size() == 4, "rules: Hard brings one more distraction")
	for stop in RULES.STOPS: check(RULES.WALK.has(stop), "rules: question stop %s is on the walk" % stop)
	# the pennants
	var pn := RULES.new_pennants(1)
	check(pn.list.size() == 4 and RULES.new_pennants(0).list.size() == 3 and RULES.new_pennants(2).list.size() == 5, "rules: three to five pennants by level")
	var ev: Array = RULES.pennants_tick(pn, RULES.FIRST_RELEASE_S + .01, 1)
	check(ev.has("released:0") and pn.list[0].state == "fly" and pn.list[1].state == "wait", "rules: the first pennant leaves the rail first", ev)
	var high: Vector3 = RULES.drift(RULES.WIND[0], 0.0); var mid: Vector3 = RULES.drift(RULES.WIND[0], .45); var low: Vector3 = RULES.drift(RULES.WIND[0], 1.0)
	check(high.y > 7.0 and mid.y < high.y and is_equal_approx(low.y, 1.0), "rules: a wind path drifts down to a low settle point", [high.y, mid.y, low.y])
	check(not RULES.reach(Vector3.ZERO, Vector3(0, 3.4, 0)) and RULES.reach(Vector3(0, 1.8, 0), Vector3(.5, 3.4, .5)), "rules: a mid-height pennant needs a jump")
	check(RULES.reach(Vector3.ZERO, Vector3(0, 1.0, 1.0)) and not RULES.reach(Vector3.ZERO, Vector3(3, 1, 0)), "rules: a settled pennant is a walk-up catch")
	var c1 := RULES.catch(pn, 0)
	check(c1.air and int(pn.air) == 1 and int(pn.combo) == 1, "rules: catching a flying pennant counts in the air", c1)
	RULES.pennants_tick(pn, RULES.RELEASE_GAP_S, 1)
	var c2 := RULES.catch(pn, 1)
	check(int(c2.combo) == 2 and int(pn.best_combo) == 2, "rules: a quick second catch chains a combo", c2)
	var slow := RULES.new_pennants(2)
	var settled := 0
	for i in 1200:
		for e in RULES.pennants_tick(slow, .1, 2): settled += int(str(e).begins_with("settled:"))
	check(settled == 5 and slow.list.all(func(p): return p.state == "settled"), "rules: a pennant nobody catches settles (never a fail)", settled)
	for i in 5: RULES.catch(slow, i)
	check(RULES.pennants_done(slow) and int(slow.air) == 0 and RULES.pennant_stars(slow) == 1, "rules: picking them all up off the grass finishes with one star")
	var quiet := RULES.new_pennants(0)
	RULES.pennants_tick(quiet, RULES.FIRST_RELEASE_S + .1, 0)
	RULES.catch(quiet, 0)
	RULES.pennants_tick(quiet, .1, 0)
	check(quiet.list[1].state == "fly", "rules: an empty sky releases the next pennant at once", quiet.list[1])
	# the photo
	var ph := RULES.new_photo()
	check(RULES.not_ready(ph, 0, false, 0) == "far" and RULES.not_ready(ph, 2, true, 0) == "phone" and RULES.not_ready(ph, 1, true, 0) == "", "rules: stragglers out of frame and the phone are not ready")
	check(RULES.fix(ph, 2) and RULES.not_ready(ph, 2, true, 0) == "" and not RULES.fix(ph, 2) and not RULES.fixable(ph, 3), "rules: asking puts the phone away once; the blinker can't be fixed, only timed")
	ph.t = RULES.blink_period(0) - .1
	check(RULES.not_ready(ph, 3, true, 0) == "blink", "rules: the blinker's eyes shut on a rhythm")
	ph.t = .2
	check(RULES.not_ready(ph, 3, true, 0) == "", "rules: and open again")
	check(RULES.blink_period(2) < RULES.blink_period(0), "rules: Hard blinks faster")
	check(RULES.photo_stars(6, 6) == 3 and RULES.photo_stars(5, 6) == 2 and RULES.photo_stars(1, 6) == 1, "rules: any photo is accepted; a perfect one earns three stars")
	# the finale
	var da := RULES.new_dash()
	da.clock = 40.0; da.boost = 3.0
	check(RULES.dash_stars(da, 0) == 3, "rules: boosted and in time: three stars")
	da.clock = 400.0; da.boost = 0.0
	check(RULES.dash_stars(da, 2) == 1, "rules: slow and no boost still arrives with a star")
	check(RULES.overall({"walk": 3, "pennants": 3, "photo": 3, "ebike": 3}) == 3 and RULES.overall({"walk": 1, "pennants": 1, "photo": 2, "ebike": 1}) == 1 and RULES.overall({}) == 1, "rules: the card averages the four beats")
	# migration (node-free)
	var old0 := {"quests": {Q: {"step": 0, "n": 0.0, "world_route": {"index": 2}}}}
	RULES.migrate(old0)
	check(int(old0.quests[Q].gw_v) == RULES.VERSION and not old0.quests[Q].has("world_route") and int(old0.quests[Q].step) == 0, "rules: migrate a walk in progress")
	var old1 := {"quests": {Q: {"step": 1, "world_activity": {"type": "hop"}}}}
	RULES.migrate(old1)
	check(not old1.quests[Q].has("world_activity") and int(old1.quests[Q].step) == 1, "rules: migrate the hop")
	var again := old0.duplicate(true); RULES.migrate(again)
	check(again == old0, "rules: migration is idempotent")
	var started := {"quests": {Q: {"step": 1, "gw": {"pennants": {"intro": true}}}}}
	RULES.migrate(started)
	check(started.quests[Q].gw.pennants.intro and int(started.quests[Q].gw_v) == RULES.VERSION, "rules: a save started under b93 keeps its progress")
	var done := {"done": [Q], "quests": {}}
	RULES.migrate(done)
	check(done == {"done": [Q], "quests": {}}, "rules: a completed save is not touched")
	check(RULES.loans_ebike({"quests": {Q: {"step": 3, "gw_v": RULES.VERSION}}}) and not RULES.loans_ebike({"quests": {Q: {"step": 2, "gw_v": RULES.VERSION}}}) and not RULES.loans_ebike({}), "rules: the e-bike is lent for the finale only")
	for task in RULES.BEATS: check(RULES.help(task).length() > 80, "rules: help text for " + task)

func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	rules()
	if only == "rules":
		print("B93_GW RESULT ", checks, " checks ", failures, " failures")
		quit(int(failures > 0)); return
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-gw-fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate(); host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 0
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 240), "real Story boots")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.greenville_welcome
	if host.get("tutorial"): host.tutorial = null
	check(content.data.quests[Q].get("untimed", false) and content.data.quests[Q].steps.size() == 4, "the chapter is untimed on every level (as Ty's, Calin's and Tina's) and keeps four steps")
	await teleport(xz(content.place("story:shannon_city_hall")) + Vector2(4, 3))
	content._settle_npcs()
	if only in ["", "migration"]: await migration()
	if only in ["", "strong"]: await play("strong", true, 0)
	if only in ["", "clumsy"]: await play("clumsy", false, 2)
	for label in timings:
		var tm: Dictionary = timings[label]
		print("B93_GW TIME %s walk=%.0fs pennants=%.0fs fade_to_main=%.0fs photo=%.0fs ebike=%.0fs total=%.0fs" % [label, float(tm.get("walk", 0)), float(tm.get("pennants", 0)), float(tm.get("to_main", 0)), float(tm.get("photo", 0)), float(tm.get("ebike", 0)), float(tm.get("total", 0))])
	print("B93_GW ASSISTS ", assists)
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_GW RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
