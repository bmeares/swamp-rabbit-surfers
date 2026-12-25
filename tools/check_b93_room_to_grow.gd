extends SceneTree
# b93 Room to Grow (Tina Belge's chapter, q_tima_daycare), checked three ways:
#   rules      node-free: yard signals and stars, Tina's tip, wobble / spill / scoop,
#              kit matching and combos, overall stars, save migration of every old step;
#   migration  the same saves loaded into the actual Story world land in the right beat;
#   play       the whole chapter in the actual Story world through real input: Use (F) and
#              the movement actions on foot, Switch wheels (Tab) / Use for the cargo bike,
#              the bell, and arrow keys / Enter for opening day. Two runs:
#                strong  Easy: the good yard (auto-opens), a smooth kit run with flyers, no mix-ups;
#                clumsy  Hard: a bad yard opened at the gate bell after a tip, hard braking and
#                        hops that spill kits (one scooped back), mix-ups at opening day.
#              Both must finish, pay Rabbit Bucks once at the played tier, grant the cargo bike once,
#              keep the built yard and unlock Knox's chapter. Per-beat timings are printed.
#   tools/run_check.sh --fps --timeout=1800 check_b93_room_to_grow [-- --only=rules|migration|strong|clumsy]
const RULES = preload("res://content/room_to_grow/rules.gd")
const DIFF = preload("res://content/difficulty.gd")
const Q := "q_tima_daycare"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var checks := 0
var failures := 0
var timings := {}
var assists := {}
var kits := {}

func _initialize():
	load("res://ui/comfort_prefs.gd").set_on("walk_point", false)  # walk_to() turns and pushes the rider with the steering keys
	call_deferred("run")
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_RTG ", "PASS " if ok else "FAIL ", text, " ", detail)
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

# --- walking and riding bots (real movement actions; tank steering like the Story rider) ------------
func steer_to(target: Vector2, throttle: float) -> float:
	var here := xz(rider.global_position)
	var fwd: Vector3 = -rider.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(target - here)
	Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
	var steer := clampf(err * 2.4, -1.0, 1.0)
	if absf(steer) > .03: Input.action_press("move_right" if steer > 0 else "move_left", absf(steer))
	if throttle > 0.0: Input.action_press("move_forward", throttle)
	return err

# Walk to a world point, then turn to face `face` (a ground direction). Turning in place uses the
# steering keys; a rider that will not settle within 4 s is turned directly and counted as an assist.
func walk_to(target: Vector2, face: Vector2, label: String, tolerance := .45) -> void:
	var deadline := Engine.get_physics_frames() + 60 * 25
	while Engine.get_physics_frames() < deadline:
		var d := xz(rider.global_position).distance_to(target)
		if d < tolerance: break
		var err := absf(steer_to(target, 0.0))
		if err < .6: Input.action_press("move_forward", clampf(d / 2.0, .35, 1.0))
		await physics(1)
	release()
	if xz(rider.global_position).distance_to(target) >= tolerance * 2.0:
		assists[label] = int(assists.get(label, 0)) + 1
		rider.global_position = host.ground(target) + Vector3.UP * .1
	deadline = Engine.get_physics_frames() + 60 * 4
	while Engine.get_physics_frames() < deadline:
		var fwd: Vector3 = -rider.global_basis.z
		var err := Vector2(fwd.x, fwd.z).angle_to(face)
		if absf(err) < .12: break
		Input.action_release("move_left"); Input.action_release("move_right")
		Input.action_press("move_right" if err > 0 else "move_left", clampf(absf(err) * 1.5, .25, 1.0))
		await physics(1)
	release()
	var fwd2: Vector3 = -rider.global_basis.z
	if absf(Vector2(fwd2.x, fwd2.z).angle_to(face)) >= .3:
		assists[label + " turn"] = int(assists.get(label + " turn", 0)) + 1
		rider.rotation.y = atan2(-face.x, -face.y)
	rider.velocity = Vector3.ZERO
	await physics(3)

func yard_world(local: Vector2) -> Vector2:
	return mission.yard_xz(local)

# Pick a piece from the pile and set it on `cell` facing `f`, all with Use (F).
func carry(piece: String, cell: int, f: int, label: String):
	var beat = mission.beat
	var pile: Vector2 = beat.PILE[piece]
	var stand := pile + Vector2(0, 1.6)
	await walk_to(yard_world(stand), (pile - stand).normalized(), label + " pile")
	await tap("use")
	check(str(beat.saved.carry) == piece, "%s: Use at the pile picks up the %s" % [label, piece], beat.saved.carry)
	var dir := Vector2(RULES.DIRS[f])
	var spot := RULES.cell_local(cell) - dir * RULES.CELL_M * .8
	await walk_to(yard_world(spot), dir, label + " place")
	await physics(2)
	var tgt: int = beat.target
	await tap("use")
	var placed: Array = beat.saved.layout.get(piece, [])
	check(not placed.is_empty() and int(placed[0]) == cell and int(placed[1]) == f, "%s: Use sets the %s on cell %d facing %d" % [label, piece, cell, f], [tgt, placed])

# Ride a polyline with real inputs (throttle, steering, sprint, brake taps, hops, the bell).
func ride(path: PackedVector2Array, opts: Dictionary) -> String:
	var stop: Callable = opts.get("stop", func(): return false)
	var deadline := Engine.get_physics_frames() + int(float(opts.get("timeout", 300.0)) * 60)
	var i := 1
	var stuck_t := 0.0
	var brake_every := float(opts.get("brake_every", 0.0))
	var brake_t := 0.0
	var hop_every := float(opts.get("hop_every", 0.0))
	var hop_t := 0.0
	var spills_seen := -1
	var causes_seen := {}
	var best_i := 0
	var best_t := 0.0
	var dodge_t := 0.0
	while Engine.get_physics_frames() < deadline:
		var load_now: Dictionary = mission.beat.saved.get("load", {}) if mission.beat else {}
		if not load_now.is_empty() and int(load_now.spills) != spills_seen:
			if spills_seen >= 0:
				var delta := {}
				for k in load_now.causes: delta[k] = snappedf(float(load_now.causes[k]) - float(causes_seen.get(k, 0.0)), .01)
				print("B93_RTG SPILL #%d at=%s speed=%.1f path_i=%d causes_since_last=%s" % [int(load_now.spills), str(xz(rider.global_position).round()), Vector2(rider.velocity.x, rider.velocity.z).length(), i, delta])
			spills_seen = int(load_now.spills); causes_seen = load_now.causes.duplicate()
		if stop.call(): release(); return "stopped"
		if mission.blocked(): release(); await physics(1); continue
		var here := xz(rider.global_position)
		var look_m := 7.0 + Vector2(rider.velocity.x, rider.velocity.z).length() * .6   # look farther ahead at speed
		while i < path.size() - 1 and here.distance_to(path[i]) < look_m: i += 1
		var to := path[i]
		if path.size() > 2 and i > 0:   # keep right like a cyclist: route lines run down the middle of the street (islands, poles)
			var seg := (path[i] - path[i - 1]).normalized()
			to += seg.orthogonal() * -float(opts.get("keep_right", 2.0))
		# A rider goes round a car waiting in the lane (traffic yields to the player, so it would wait for ever).
		if dodge_t <= 0.0 and Vector2(rider.velocity.x, rider.velocity.z).length() < 1.0 and _car_ahead(here) != Vector2.INF: dodge_t = 2.0
		if dodge_t > 0.0:
			dodge_t -= 1.0 / 60.0
			var fwd2: Vector3 = -rider.global_basis.z
			to += Vector2(fwd2.x, fwd2.z).orthogonal() * 3.5   # orthogonal() is to the left: pass on the left
		var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
		var throttle := float(opts.get("throttle", .7))
		var err := absf(steer_to(to, 0.0))
		if err > .6: throttle = minf(throttle, .35)
		if opts.get("corner_slow", false):   # a careful rider eases off before a corner
			var j := i
			while j < path.size() - 1 and here.distance_to(path[j]) < 16.0: j += 1
			var now_dir := (path[i] - here).normalized(); var next_dir := (path[j] - path[i]).normalized()
			if path[j].distance_to(path[i]) > 1.0 and absf(now_dir.angle_to(next_dir)) > .5 and here.distance_to(path[i]) < 16.0: throttle = minf(throttle, .4)
		var left := here.distance_to(path[-1])
		if left < 30.0: throttle = minf(throttle, .3)
		var extra: Callable = opts.get("each", Callable())
		var gentle_brake := false
		if extra.is_valid():
			var t = extra.call()
			if t is float and t < 0.0: gentle_brake = true; throttle = 0.0
			elif t is float: throttle = minf(throttle, t)
		Input.action_release("move_back")
		if gentle_brake and speed > RULES.WAVE_SPEED - .8: Input.action_press("move_back", .3)
		if brake_every > 0.0:
			brake_t += 1.0 / 60.0
			if brake_t > brake_every and speed > 7.0:
				brake_t = 0.0
				for k in 22:
					Input.action_release("move_forward"); Input.action_press("move_back"); await physics(1)
				Input.action_release("move_back")
		if hop_every > 0.0:
			hop_t += 1.0 / 60.0
			if hop_t > hop_every and speed > 5.0:
				hop_t = 0.0; await tap("jump")
		if left < 9.0 and speed > 2.5: Input.action_press("move_back")
		elif throttle > 0.0: Input.action_press("move_forward", throttle)
		if opts.get("sprint", false): Input.action_press("sprint")
		stuck_t = stuck_t + 1.0 / 60.0 if speed < .6 else 0.0
		# Wedged against something (the bot cannot see kerbs, rails or parked cars): no new route point for 12 s.
		if i > best_i: best_i = i; best_t = 0.0
		else: best_t += 1.0 / 60.0
		if best_t > 12.0 and path.size() > 2:
			best_t = 0.0
			assists["ride wedged"] = int(assists.get("ride wedged", 0)) + 1
			print("B93_RTG ASSIST wedged at=%s path_i=%d" % [str(xz(rider.global_position).round()), i])
			var k := mini(i + 1, path.size() - 1)
			i = k; best_i = k
			await teleport(path[k], atan2(-(path[mini(k + 1, path.size() - 1)] - path[k]).x, -(path[mini(k + 1, path.size() - 1)] - path[k]).y))
		if Engine.get_physics_frames() % 600 == 0:
			print("B93_RTG RIDING i=%d/%d at=%s left=%.0f speed=%.1f wobble=%.2f aboard=%s" % [i, path.size(), str(here.round()), left, speed, float(mission.beat.saved.get("load", {}).get("wobble", 0.0)) if mission.beat else 0.0, str(mission.beat.saved.get("load", {}).get("aboard", "")) if mission.beat else ""])
		if stuck_t > 4.0:
			stuck_t = 0.0
			assists["ride unstick"] = int(assists.get("ride unstick", 0)) + 1
			var crowd := root.get_node_or_null("Crowd")
			var near_cars := 0
			if crowd and crowd.get("traffic"):
				for car in crowd.traffic.cars: near_cars += int((car.xz as Vector2).distance_to(here) < 9.0)
			print("B93_RTG ASSIST unstick at=%s path_i=%d cars_within_9m=%d obstacle_ahead=%s floor=%s" % [str(here.round()), i, near_cars, str(_car_ahead(here)), rider.is_on_floor()])
			var j := mini(i + 1, path.size() - 1)
			await teleport(path[j], atan2(-(path[j] - here).x, -(path[j] - here).y))
		await physics(1)
	release()
	return "timeout"

# Opening day: what the child in front wants is in the picture, whole, over that child, and nothing of the interface covers it,
# the child, or anybody else in the line who is in view.
func on_screen() -> Array:
	var out: Array = []
	for b in load("res://ui/ui_layout.gd").boards:
		if is_instance_valid(b[0]) and load("res://ui/ui_layout.gd").showing(b[0]): out.append([str(b[0].name), b[1]])
	for kind in mission.hud._buttons:
		if mission.hud.choosing(): out.append([kind, mission.hud._buttons[kind].get_global_rect()])
	return out

func body_rect(child: Node3D) -> Rect2:
	var lens := root.get_viewport().get_camera_3d()
	var foot := lens.unproject_position(child.global_position); var head := lens.unproject_position(child.global_position + Vector3.UP * 1.22)
	var wide := absf(foot.y - head.y) * .2
	return Rect2(head.x - wide, head.y, wide * 2.0, foot.y - head.y)

func wish_shown(label: String, open: RefCounted, front: Dictionary):
	var hud = mission.hud
	var bubble := Rect2(hud.wish.global_position, hud.WISH)
	var view := root.get_visible_rect()
	var over: Array = on_screen().filter(func(b): return b[1].intersects(bubble) or b[1].intersects(body_rect(front.node)))
	var eye := root.get_camera_3d().global_position
	check(not open.space.walled(xz(eye), xz(front.node.global_position)), label + ": no house between the lens and child %d" % (int(front.index) + 1), eye)
	check(hud.wish.is_visible_in_tree() and hud.wish_kind == front.kind and view.encloses(bubble) and over.is_empty() and not bubble.intersects(body_rect(front.node).grow_individual(0, -4, 0, 0)),
		label + ": child %d shows the wish for %s, whole and uncovered" % [int(front.index) + 1, front.kind], [bubble, body_rect(front.node), over])

func wishes_seen(label: String, open: RefCounted):
	var view := root.get_visible_rect()
	var covered: Array = []
	for i in mini(4, open.line_up.size()):
		var at := body_rect(open.kids[open.line_up[i]].node)
		if i < 2 and not view.encloses(at): covered.append(["outside", i, at])
		for b in on_screen(): if b[1].intersects(at): covered.append([b[0], i])
	check(covered.is_empty(), label + ": the children in line are in the picture, nothing lies over them", covered)

func why_blocked() -> Dictionary:
	var director = host.lifestyle.director
	var cuts: Node = host.cutscenes
	var victory = content.get("mission_complete")
	return {"beat": mission.beat_name, "blocked": mission.blocked(), "paused": paused, "ui": root.get_node("ControllerUI").blocks_gameplay(), "cut": cuts != null and cuts.active(),
		"talk": content.talk.visible, "victory": is_instance_valid(victory) and victory.active(), "director": director != null and is_instance_valid(director.panel),
		"finish_t": mission.beat.get("_finish_t") if mission.beat else null}

func _car_ahead(here: Vector2) -> Vector2:
	var crowd := root.get_node_or_null("Crowd")
	if crowd == null or crowd.get("traffic") == null: return Vector2.INF
	var f: Vector3 = -rider.global_basis.z
	var h := Vector2(f.x, f.z).normalized()
	var spots: Array = []
	for car in crowd.traffic.cars: spots.append(car.xz)
	var parked = world.get("_parked_pos")   # parked cars by 3 m cell (world_builder.gd)
	if parked is Dictionary:
		var c := Vector2i(floori(here.x / 3.0), floori(here.y / 3.0))
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				for o in parked.get(c + Vector2i(dx, dz), []): spots.append(o)
	for at in spots:
		var rel: Vector2 = (at as Vector2) - here
		if rel.dot(h) > 0.5 and rel.dot(h) < 9.0 and absf(rel.cross(h)) < 2.2: return at
	return Vector2.INF

func route_to_drop() -> PackedVector2Array:
	var road = host.lifestyle.guide.road
	await until(func(): return road.ready and road.path.size() > 1 and road.destination.distance_to(drop_xz()) < 30.0, 20)
	var out := PackedVector2Array()
	out.append(xz(rider.global_position))
	for p in road.path: out.append(p)
	out.append(drop_xz())
	return out

func drop_xz() -> Vector2:
	return xz(content.place("story:rtg_play_space"))

# --- one full playthrough --------------------------------------------------------------------
func fresh_save(label: String, level: int):
	host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = level
	for k in [RULES.SAVE_KEY, "place_tiers", "reedy_visit", "mission_lore"]: host.save.erase(k)
	host.save.cutscenes_seen = []
	content._repaired = {}; content.st()
	rider.allowed = ["walk", "bike", "scooter"]; rider.mode = "bike"
	print("B93_RTG RUN ", label, " level=", DIFF.name(level))

func accept():
	var tina: Node3D = content.npcs.get("tima_belge")
	check(tina != null, "Tina stands in town")
	await teleport(xz(content.conversation_spot(tina, rider)), rider.rotation.y)
	content.open_talk("tima_belge")   # b37: Tina's scene is the offer; the chapter starts straight from it
	await until(func(): return host.cutscenes.active() or content.st().quests.has(Q), 10)
	await settle_ui()
	await until(func(): return content.st().quests.has(Q), 15)

func play(label: String, strong: bool, level: int):
	fresh_save(label, level)
	timings[label] = {}
	var bucks0 := int(host.save.bucks)
	var t0 := game_seconds()
	await accept()
	check(content.st().quests.has(Q), label + ": Tina's short scene starts Room to Grow")
	await until(func(): return mission.beat_name == "yard", 10)
	check(mission.beat_name == "yard", label + ": the yard beat is current")
	var objective: String = content.mission_text().split("\n")[-1]
	check(objective.split(" ", false).size() <= 8, label + ": the objective is eight words or fewer", objective)
	# ---- Beat 1
	var y0 := game_seconds()
	await teleport(yard_world(Vector2(-7.5, -1.0)), PI * .5)
	rider.mode = "walk"
	await until(func(): return mission.beat.built and mission.beat.kids.size() == 3, 10)
	check(mission.beat.built and mission.beat.kids.size() == 3 and is_instance_valid(mission.beat.carer), label + ": the yard, its three children and their carer are there")
	if strong:
		for piece in ["pickup", "play", "seat", "garden"]:
			await carry(piece, int(RULES.GOOD_LAYOUT[piece][0]), int(RULES.GOOD_LAYOUT[piece][1]), label)
		check(RULES.greens(mission.beat.saved.layout) == 3, label + ": the good yard shows three green signals", RULES.signals(mission.beat.saved.layout))
		await until(func(): return mission.beat_name == "kit_run", 8)
		check(mission.beat_name == "kit_run", label + ": three greens open the yard by themselves", why_blocked())
	else:
		await carry("play", 8, 0, label)
		check(RULES.path(mission.beat.saved.layout).state == "wait", label + ": no path signal before the desk is down")
		await carry("garden", 9, 0, label)
		check(RULES.quiet(mission.beat.saved.layout).state == "red", label + ": the garden beside play turns its ripple red", RULES.quiet(mission.beat.saved.layout))
		await carry("seat", 15, 2, label)
		check(RULES.sight(mission.beat.saved.layout).state == "red", label + ": seats facing away turn the sight fan red")
		await walk_to(yard_world(RULES.cell_local(5) + Vector2(0, .2)), Vector2(0, -1), label + " tip")
		await tap("use")
		check(int(mission.beat.saved.tips) == 1 and mission.beat.tip_arrow.visible, label + ": Use with empty hands gets Tina's tip and a pointer", mission.beat._tip)
		await carry("pickup", 0, 0, label)
		check(RULES.path(mission.beat.saved.layout).state == "red", label + ": the path through the play corner is red", RULES.path(mission.beat.saved.layout))
		check(mission.beat_name == "yard", label + ": a weak yard waits for the gate bell")
		await walk_to(yard_world(RULES.gate_local() + Vector2(-.6, 0)), Vector2(1, 0), label + " bell")
		await tap("use")
		await until(func(): return mission.beat_name == "kit_run", 8)
		check(mission.beat_name == "kit_run", label + ": the gate bell opens any finished yard", why_blocked())
	var rec: Dictionary = host.save.get(RULES.SAVE_KEY, {})
	check(int(rec.get("stars", {}).get("yard", 0)) == (3 if strong else 1), label + ": yard stars", rec.get("stars"))
	check(RULES.built_layout(host.save) == rec.get("layout"), label + ": the built layout is kept for the house", rec.get("layout"))
	timings[label].yard = game_seconds() - y0
	# ---- Beat 2
	var k0 := game_seconds()
	await settle_ui(5)
	await until(func(): return mission.beat_name == "kit_run" and mission.beat.built, 10)
	var beat = mission.beat
	check("cargo_bike" in rider.allowed, label + ": Tina lends the cargo bike", rider.allowed)
	check(mission.instruction() == "Hop on Tina's cargo bike", label + ": the goal line asks you onto the cargo bike", mission.instruction())
	# Tina's bike waits out front on the street (the house stands between it and the yard): the walk
	# round the house is not under test, so the rider is set down beside it.
	var bike_at: Vector2 = beat._bike_xz()
	check(bike_at.distance_to(mission.yard_xz(Vector2.ZERO)) < 90.0, label + ": the cargo bike waits near the yard", bike_at)
	if strong:
		await teleport(bike_at + Vector2(4.5, 0), PI * .5)
		await walk_to(bike_at + Vector2(3.5, 0), Vector2(-1, 0), label + " bike")
		for n in 8:
			if str(rider.mode) == "cargo_bike": break
			await tap("cycle_mode"); await physics(6)
	else:
		await teleport(bike_at + Vector2(2.5, 0), PI * .5)
		await walk_to(bike_at + Vector2(1.6, 0), Vector2(-1, 0), label + " bike")
		await tap("use")
	await until(func(): return bool(beat.saved.loaded), 5)
	check(str(rider.mode) == "cargo_bike" and bool(beat.saved.loaded) and is_instance_valid(beat.stack) and beat.stack.get_child_count() == RULES.KITS, label + ": on the cargo bike, six kits stacked on the deck", rider.mode)
	var path: PackedVector2Array = await route_to_drop()
	await until(func(): return beat.saved.get("families") is Array, 5)
	var fams: Array = beat.saved.get("families", [])
	check(fams.size() >= 2, label + ": waving families stand along the route", fams.size())
	print("B93_RTG ROUTE ", label, " ", snappedf(xz(rider.global_position).distance_to(drop_xz()), 1), " m straight, route ", snappedf(host.lifestyle.guide.road.length(), 1), " m, ", path.size(), " points")
	var scooped := [false]
	var opts := {"stop": func(): return mission.beat_name != "kit_run", "timeout": 420.0}
	if strong:
		opts.throttle = .65
		var closest := {}
		opts.each = func():   # a considerate rider: ease off beside a waving family, ring, ride on once past
			for f in beat.families:
				if f.done: continue
				var d: float = xz(rider.global_position).distance_to(f.zone_xz)
				var key := str(f.zone_xz)
				closest[key] = minf(float(closest.get(key, INF)), d)
				if d > float(closest[key]) + 3.0: continue
				if d < 40.0:
					if d < 16.0 and mission.bell_age() > 3.0: host.ring_bell_action()
					var v := Vector2(rider.velocity.x, rider.velocity.z).length()
					if d >= 26.0: return 0.0              # coast in ...
					return -1.0 if v > RULES.WAVE_SPEED - .8 else 0.3   # ... squeeze the brake, then roll past at walking pace
			return 1.0
	else:
		opts.throttle = 1.0; opts.sprint = true; opts.brake_every = 10.0; opts.hop_every = 14.0
	var spills0 := 0
	if not strong:
		# Clumsy: ride, and the first time a kit falls, turn back and scoop it.
		opts.stop = func(): return mission.beat_name != "kit_run" or (not scooped[0] and not beat.spilled.is_empty())
		var r := await ride(path, opts)
		if mission.beat_name == "kit_run" and not beat.spilled.is_empty() :
			spills0 = int(beat.saved.load.spills)
			var kit_xz: Vector2 = beat.spilled[0].xz
			var scooped0 := int(beat.saved.load.scooped)
			await ride(PackedVector2Array([xz(rider.global_position), kit_xz + (kit_xz - xz(rider.global_position)).normalized() * 6.0]), {"throttle": .4, "timeout": 60.0, "stop": func(): return int(beat.saved.load.scooped) > scooped0})
			scooped[0] = true
			print("B93_RTG SCOOP turned back for the first spilled kit: scooped=", beat.saved.load.scooped)
			opts.stop = func(): return mission.beat_name != "kit_run"
			path = await route_to_drop()
		opts.stop = func(): return mission.beat_name != "kit_run"
		print("B93_RTG RIDE1 ", r)
	var res := await ride(path, opts)
	if mission.beat_name == "kit_run":   # arrived but rolling, or the route ended short: a gentle stop at the daycare
		await ride(PackedVector2Array([xz(rider.global_position), drop_xz()]), {"throttle": .3, "timeout": 40.0, "stop": func(): return mission.beat_name != "kit_run"})
	check(mission.beat_name != "kit_run", label + ": the kit run arrives downtown", res)
	var kit: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("kit_run", {})
	print("B93_RTG KIT ", label, " ", kit)
	kits[label] = kit
	if strong:
		# The bot steers street corners worse than a person (it cannot see kerbs or parked cars), so a crash may
		# still spill a kit: the bar is two stars and a flyer handed over; spills and their causes are printed.
		check(int(kit.get("flyers", 0)) >= 1 and float(kit.get("causes", {}).get("swerve", 9.0)) < 2.0, label + ": a careful ride hands out flyers without swerving the stack", kit)
	else:
		check(int(kit.get("spills", 0)) >= 1 and int(kit.get("scooped", 0)) >= 1, label + ": rough riding spills kits, never fails", kit)
	timings[label].kit_run = game_seconds() - k0
	# ---- Beat 3
	var o0 := game_seconds()
	await until(func(): return mission.beat_name == "opening" and mission.beat.started, 20)
	var open = mission.beat
	check(open.started and rider.parked and mission.hud.choosing(), label + ": opening day starts at the play space, the chooser is up")
	wishes_seen(label + " (staged)", open)
	# Pad: D-pad up gives blocks and is consumed (it is also the mission-card button).
	var wrongs := 0
	if strong:
		await until(func(): return not open.line_up.is_empty() and open.kids[open.line_up[0]].state == "asking", 10)
		var first_want: String = open.kids[open.line_up[0]].kind
		var pad := InputEventJoypadButton.new(); pad.button_index = JOY_BUTTON_DPAD_UP; pad.pressed = true
		Input.parse_input_event(pad); await physics(1)
		var peek_before: float = float(host.lifestyle.guide.peek_t)
		await frames(2)
		check(float(host.lifestyle.guide.peek_t) > 0.1, label + ": D-pad up picks a kit and does not re-peek the mission card (a peek resets the timer to 0)", [peek_before, host.lifestyle.guide.peek_t])
		pad = pad.duplicate(); pad.pressed = false; Input.parse_input_event(pad); await physics(3)
		if first_want != "blocks": wrongs += 1
	var keys := {"ball": KEY_LEFT, "blocks": KEY_UP, "paint": KEY_RIGHT, "books": KEY_DOWN}
	var guard := Engine.get_physics_frames() + 60 * 120
	while mission.beat_name == "opening" and not open._card and Engine.get_physics_frames() < guard:
		if open.line_up.is_empty() or open.kids[open.line_up[0]].state != "asking":
			await physics(2); continue
		var front: Dictionary = open.kids[open.line_up[0]]
		await physics(20)   # it has popped up
		wish_shown(label, open, front)
		if open.handout.served == 0: check(rider.rider_anim.current_animation == "idle", label + ": the rider stands easy behind the table", rider.rider_anim.current_animation)
		if not strong and open.handout.switch.has(int(front.get("index", -1))):
			var before: String = front.kind
			await physics(int(RULES.MIND_AFTER_S * 60) + 20)   # a slow hand: this child changes their mind first
			check(front.kind != before and str(open.handout.wants[int(front.index)]) == front.kind, label + ": a child changes their mind once and the bubble shows the new kit", [before, front.kind])
			await physics(20)
			wish_shown(label, open, front)
		var want: String = front.kind
		if not strong and wrongs < 3:
			var wrong: String = RULES.KIT_TYPES[(RULES.KIT_TYPES.find(want) + 1) % 4]
			await key(keys[wrong]); wrongs += 1
			check(open.kids[open.line_up[0]].kind == want, label + ": a mix-up only gets a shake of the head")
		await key(keys[want])
		await physics(4)
	await until(func(): return open._card and mission.hud.card_showing(), 8)
	check(mission.hud.card_showing(), label + ": the star card shows after the celebration")
	check(int(open.handout.misses) == wrongs, label + ": mix-ups are counted, not punished", open.handout)
	if not strong: check(int(open.handout.get("changed", 0)) >= 1, label + ": at least one child changed their mind", open.handout.get("changed"))
	var b_before := int(host.save.bucks)
	await key(KEY_ENTER)
	await settle_ui()
	timings[label].opening = game_seconds() - o0
	# ---- Rewards and the chain
	var pay := DIFF.bucks(host, int(content.data.quests[Q].reward_bucks), level)
	check(content.quest_completed(Q) and not content.st().quests.has(Q), label + ": Room to Grow completes")
	# Measured across the hand-over: coins and caches picked up on the ride are the player's own.
	check(int(host.save.bucks) - b_before == pay, label + ": paid %d Rabbit Bucks once at %s" % [pay, DIFF.name(level)], [int(host.save.bucks) - b_before, int(host.save.bucks) - bucks0])
	var b_after := int(host.save.bucks)
	check(host.save.owned.count("cargo_bike") == 1, label + ": the cargo bike is granted once", host.save.owned)
	check(content.quest_available(content.data.quests.q_knox_district) and content.next_mission().get("id", "") == "q_knox_district", label + ": Knox's chapter unlocks next", content.next_mission().get("id", ""))
	var stars: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("stars", {})
	check(stars.has("yard") and stars.has("kit_run") and stars.has("opening"), label + ": three beat stars are kept", stars)
	content._repaired = {}; content.st()
	check(int(host.save.bucks) == b_after and host.save.owned.count("cargo_bike") == 1, label + ": reloading the save repeats no reward")
	for n in ["q_tima_daycare:0", "q_tima_daycare:1", "q_tima_daycare:2"]:
		check(n in host.save.get("mission_lore", []), label + ": lore card " + n + " filed")
	await teleport(yard_world(Vector2(-12, 0)))
	await physics(10)
	var standing: Array = mission._yard.get_children().map(func(n): return str(n.name)) if is_instance_valid(mission._yard) else []
	check(RULES.PIECES.all(func(id): return id in standing) and "Gate" in standing and standing.filter(func(n): return n.begins_with("fence_")).size() == 4, label + ": the finished play yard stands at the house, fenced on all four sides", standing)
	var space = host.lifestyle.civic_scenery.get("rtg_play_space")
	check(is_instance_valid(space) and space.has_node("table"), label + ": the play space of opening day stays")
	timings[label].total = game_seconds() - t0
	print("B93_RTG TIMING ", label, " ", timings[label], " assists=", assists)

# --- save migration ------------------------------------------------------------------------
func migrate_case(name: String, save: Dictionary) -> Dictionary:
	var keep: Dictionary = host.save.duplicate(true)
	for k in ["quests", "done", "story_completed", "bucks", "owned", RULES.SAVE_KEY]: host.save.erase(k)
	for k in save: host.save[k] = save[k]
	content._repaired = {}; content.st()
	await physics(4)
	var out: Dictionary = host.save.duplicate(true)
	out.beat = mission.beat_name
	out.loan = "cargo_bike" in rider.allowed
	out.bike = mission.beat.saved.get("bike", []) if mission.beat else []
	host.save.clear(); host.save.merge(keep)
	content._repaired = {}; content.st()
	await physics(3)
	print("B93_RTG MIGRATE ", name, " quests=", out.get("quests", {}), " beat=", out.beat)
	return out

# Opening day at each level's place: whatever direction an earlier place left in the save, the picture is free of houses.
func spaces():
	check(not root.get_node("Crowd").exclusion_zones().has("room_to_grow"), "no part of the mission leaves the passers-by locked out")
	var SPACE = load("res://content/room_to_grow/play_space.gd")
	for level in 3:
		var row: Dictionary = DIFF.places()[DIFF.tier_key(host, "rtg_play_space", level)]
		var at := Vector2(row.xz[0], row.xz[1])
		for old in [[9, 1], [9, 1, 0.0, 0.0]]:
			mission.record().space = old
			var space = SPACE.new(mission, at)
			var turns := 0
			while not space.think(): turns += 1
			var hidden: Array = [Vector2.ZERO, SPACE.LINE, space.in_line(2)].filter(func(to): return space.walled(space.spot(SPACE.LENS), space.spot(to)))
			check(turns > 0 and hidden.is_empty(), "opening day (%s): it looks round anew, no house before the lens" % DIFF.name(level), [mission.record().space, space._best])
		var again = SPACE.new(mission, at)
		check(again.think() and Vector2(mission.record().space[2], mission.record().space[3]).distance_to(at) < 1.0, "opening day (%s): the same place keeps its layout" % DIFF.name(level))
	mission.record().erase("space")

func resume_case(name: String, save: Dictionary, at: Vector2, ready: Callable, holds: Callable):
	var keep: Dictionary = host.save.duplicate(true)
	await teleport(at)
	for k in ["quests", "done", "story_completed", "bucks", "owned", RULES.SAVE_KEY]: host.save.erase(k)
	for k in save: host.save[k] = save[k]
	content._repaired = {}; content.st()
	await until(func(): return mission.beat != null and ready.call(mission.beat), 15)
	check(mission.beat != null and holds.call(mission.beat), "resume: " + name + " goes on where it was", mission.beat.saved if mission.beat else {})
	host.save.clear(); host.save.merge(keep)
	content._repaired = {}; content.st()
	await physics(3)

func migration():
	var base := {"done": BEFORE.duplicate(), "story_completed": BEFORE.duplicate(), "bucks": 777, "owned": ["bike", "scooter"]}
	var done := base.duplicate(true); done.done.append(Q); done.story_completed.append(Q); done.owned.append("cargo_bike"); done.quests = {}
	var a := await migrate_case("completed-before", done)
	check(a.quests.is_empty() and Q in a.done and int(a.bucks) == 777 and a.owned.count("cargo_bike") == 1 and a.beat == "", "migration: a completed chapter stays completed, rewards untouched", a.owned)
	check(RULES.built_layout(a) == RULES.GOOD_LAYOUT, "migration: an older completed save shows the default good yard")
	var s0 := base.duplicate(true); s0.quests = {Q: {"step": 0, "n": 0.0, "v": 62, "world_activity": {"version": 1, "step": 0, "type": "build"}}}
	var b := await migrate_case("active-build", s0)
	check(int(b.quests[Q].step) == 0 and int(b.quests[Q].rtg_v) == RULES.VERSION and not b.quests[Q].has("world_activity") and b.beat == "yard", "migration: a build in progress lands in the yard raising", b.quests[Q])
	var s1 := base.duplicate(true); s1.quests = {Q: {"step": 1, "n": 0.0, "v": 62}}
	var c := await migrate_case("active-deliver-before-pickup", s1)
	check(int(c.quests[Q].step) == 1 and c.beat == "kit_run" and c.loan and not c.quests[Q].get("rtg", {}).get("kit_run", {}).has("spawn_here"), "migration: a delivery not yet picked up starts the kit run at the yard", c.quests[Q])
	var s1b := base.duplicate(true); s1b.quests = {Q: {"step": 1, "n": 1.0, "cargo": 1, "via": 0, "v": 62}}
	var d := await migrate_case("active-deliver-carrying", s1b)
	var bike_at: Array = d.bike
	var near := not bike_at.is_empty() and Vector2(float(bike_at[0]), float(bike_at[1])).distance_to(xz(rider.global_position)) < 4.0
	check(int(d.quests[Q].step) == 1 and d.beat == "kit_run" and not d.quests[Q].has("cargo") and near, "migration: kits already aboard: the loaded cargo bike meets the rider", d.bike)
	var s2 := base.duplicate(true); s2.quests = {Q: {"step": 2, "n": 0.0, "v": 62}}
	var e := await migrate_case("active-talk", s2)
	check(int(e.quests[Q].step) == 2 and e.beat == "opening", "migration: a pending talk with Tina goes to opening day", e.quests[Q])
	# Saved in the middle of a part by the version before: the yard half built, a kit on the road.
	var half := base.duplicate(true); half.quests = {Q: {"step": 0, "n": 0.0, "v": 62, "rtg_v": RULES.VERSION, "rtg": {"yard": {"layout": {"play": [3, 0], "seat": [7, 0]}, "carry": "garden", "tips": 1, "seconds": 41.5, "intro": true, "tip_hint": true}}}}
	await resume_case("the yard half built", half, yard_world(Vector2(-7.5, -1.0)), func(b): return b.built and is_instance_valid(b.carer), func(b):
		return b.saved.layout.size() == 2 and str(b.saved.carry) == "" and b.pieces.play.global_position.distance_to(mission.yard_ground(RULES.cell_local(3))) < .3 and b.pieces.garden.global_position.distance_to(mission.yard_ground(b.PILE.garden)) < .4)
	var road_kit := xz(rider.global_position) + Vector2(12, 0)
	var ride_load := RULES.new_load(); ride_load.aboard = 5; ride_load.spills = 1; ride_load.seconds = 30.0
	var riding := base.duplicate(true); riding.quests = {Q: {"step": 1, "n": 0.0, "v": 62, "rtg_v": RULES.VERSION, "rtg": {"kit_run": {"load": ride_load, "loaded": true, "intro": true, "waved": [], "seconds": 30.0, "bike": [0.0, 0.0], "spilled": [{"kind": "books", "xz": [road_kit.x, road_kit.y]}]}}}}
	await resume_case("the kits on their way", riding, xz(rider.global_position), func(b): return b.built and is_instance_valid(b.stack), func(b):
		return b.spilled.size() == 1 and b.stack.get_child_count() == 5 and b._bike_xz().distance_to(xz(rider.global_position)) < 4.0)
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var f := await migrate_case("fresh", fresh)
	check(f.quests.is_empty() and f.beat == "" and not f.has(RULES.SAVE_KEY), "migration: a fresh save has no Tina state")

# --- pure rules ---------------------------------------------------------------------------
# B4 (review): the opening-day chooser and star card answer only while play is not blocked (map, pause, scenes).
class FakeMission extends Node3D:
	var stop := true
	func blocked() -> bool: return stop

func chooser_guard():
	var fake := FakeMission.new(); root.add_child(fake)
	var hud = load("res://content/room_to_grow/hud.gd").new(null)
	fake.add_child(hud); await frames(2)
	var picks: Array = []
	var cont: Array = []
	hud.chosen.connect(func(k): picks.append(k))
	hud.continued.connect(func(): cont.append(1))
	hud.show_chooser(true)
	for code in [KEY_LEFT, KEY_UP, KEY_ENTER]: await key(code)
	var pad := InputEventJoypadButton.new(); pad.button_index = JOY_BUTTON_DPAD_DOWN; pad.pressed = true
	Input.parse_input_event(pad); await frames(2)
	pad = pad.duplicate(); pad.pressed = false; Input.parse_input_event(pad); await frames(2)
	check(picks.is_empty(), "guard: arrows and the D-pad hand out nothing behind the map / pause", picks)
	fake.stop = false
	await key(KEY_LEFT)
	check(picks == ["ball"], "guard: the same arrow hands out a kit once play resumes", picks)
	# The pad's own press holds off the mission card and the Actions menu (owns_dpad): the keyboard leaves them alone.
	var before_frame: int = hud.pad_frame
	await key(KEY_UP); await key(KEY_J)
	check(hud.pad_frame == before_frame, "guard: keyboard up / J never claim the mission-card button")
	for want in [[JOY_BUTTON_DPAD_UP, "blocks"], [JOY_BUTTON_DPAD_RIGHT, "paint"]]:
		hud.pad_frame = -1
		var press := InputEventJoypadButton.new(); press.button_index = want[0]; press.pressed = true
		Input.parse_input_event(press); await frames(2)
		check(hud.pad_frame >= 0 and picks.back() == want[1], "guard: the pad's press picks %s and claims that frame" % want[1], hud.pad_frame)
		press = press.duplicate(); press.pressed = false; Input.parse_input_event(press); await frames(2)
	hud.show_card("Opening day", 3)
	fake.stop = true
	await key(KEY_ENTER)
	check(cont.is_empty() and hud.card_showing(), "guard: Enter cannot complete the chapter behind another screen")
	fake.stop = false
	await key(KEY_ENTER)
	check(cont.size() == 1, "guard: Enter continues once play resumes")
	# A child anywhere, even at the edge of the picture: the bubble stays whole inside and beside the chooser.
	var room := Rect2(18, 74, 1014, 564)
	var tiles := Rect2(18, 410, 228, 228)
	var bad: Array = []
	for x in range(-100, 1200, 25):
		for y in range(-50, 760, 25):
			var at: Rect2 = hud.wish_rect(Vector2(x, y), room, [tiles])
			if not room.encloses(at) or at.intersects(tiles): bad.append([x, y, at])
	check(bad.is_empty(), "wish: at every place of the picture, its edges too, the bubble is whole and beside the chooser", bad.slice(0, 3))
	fake.free()

func rules():
	var good: Dictionary = RULES.GOOD_LAYOUT.duplicate(true)
	check(RULES.greens(good) == 3 and RULES.yard_stars(good) == 3, "rules: the reference yard is three green signals, three stars", RULES.signals(good))
	var away := good.duplicate(true); away.seat = [7, 2]
	check(RULES.sight(away).state == "red" and RULES.sight(away).hint.split(" ").size() <= 6, "rules: seats facing away from play: sight red, a short hint", RULES.sight(away))
	var diag := good.duplicate(true); diag.seat = [6, 1]
	check(RULES.sees(diag.seat, 3), "rules: the fan covers a diagonal neighbour in front")
	var gate_play := good.duplicate(true); gate_play.play = [8, 0]; gate_play.pickup = [5, 0]
	check(RULES.path(gate_play).state == "red" and RULES.path(gate_play).hint == "Path cuts through play", "rules: play on the gate tile: the path cuts through play", RULES.path(gate_play))
	var far := good.duplicate(true); far.pickup = [15, 0]
	check(RULES.path(far).state == "red" and RULES.path(far).hint == "Pickup closer to the gate", "rules: a far pickup desk is a long walk", RULES.path(far))
	var noisy := good.duplicate(true); noisy.garden = [2, 0]
	check(RULES.quiet(noisy).state == "red", "rules: a garden beside play is not quiet")
	check(RULES.yard_stars({"play": [8, 0], "garden": [9, 0], "seat": [15, 2], "pickup": [0, 0]}) == 1, "rules: any finished yard opens with at least one star")
	for sig in RULES.signals({}).values(): check(sig.state == "wait" and sig.hint.split(" ").size() <= 6, "rules: an empty yard waits: " + sig.hint)
	var lay := {"play": [3, 0]}
	var hand := RULES.place(lay, "seat", 3, 0)
	check(hand == "play" and not lay.has("play") and int(lay.seat[0]) == 3, "rules: setting a piece on another from the pile swaps it into your hands", lay)
	lay = {"play": [3, 0], "seat": [7, 0]}
	hand = RULES.place(lay, "seat", 3, 1)
	check(hand == "" and int(lay.play[0]) == 7 and int(lay.seat[0]) == 3, "rules: moving a placed piece onto another swaps their cells", lay)
	var mess := {"play": [8, 0], "garden": [9, 0], "seat": [15, 2], "pickup": [0, 0]}
	var moves := 0
	while RULES.greens(mess) < 3 and moves < 6:
		var tip := RULES.tip(mess)
		if tip.is_empty(): break
		RULES.place(mess, tip.piece, tip.cell, tip.facing); moves += 1
	check(RULES.greens(mess) == 3 and moves <= 4, "rules: following Tina's tips fixes the worst yard in %d moves" % moves, mess)
	check(RULES.tip({}).get("piece", "") != "", "rules: an empty yard's tip names a piece to place")
	# kit run
	var smooth := RULES.new_load()
	var events := []
	for i in 300: events.append(RULES.ride_sample(smooth, 0.0, 2.0, 8.0, 0.0, .1, 0))
	check(int(smooth.aboard) == RULES.KITS and int(smooth.best_streak) >= 3 and events.count("streak") >= 3, "rules: thirty smooth seconds keep every kit and build a streak", smooth)
	var harsh := RULES.new_load()
	var spilled := false
	var v := 15.0
	while v > 0.0:   # a full stop from a sprint with the all-or-nothing brake (36 m/s²)
		v = maxf(0.0, v - 3.6)
		spilled = RULES.ride_sample(harsh, -36.0, 0.0, v, 0.0, .1, 1) == "spill" or spilled
	check(spilled and int(harsh.aboard) == RULES.KITS - 1, "rules: slamming to a stop from a sprint spills one kit and the stack settles", harsh)
	var dab := RULES.new_load()
	RULES.ride_sample(dab, -36.0, 0.0, 6.4, 0.0, .1, 2)
	for i in 10: RULES.ride_sample(dab, 0.0, 0.0, 6.4, 0.0, .1, 2)
	RULES.ride_sample(dab, -36.0, 0.0, 2.8, 0.0, .1, 2)
	check(float(dab.causes.brake) == 0.0 and int(dab.aboard) == RULES.KITS, "rules: short dabs of the brake shake nothing, even on Hard", dab)
	var cruise_stop := RULES.new_load()
	v = 10.0
	while v > 0.0:
		v = maxf(0.0, v - 3.6)
		RULES.ride_sample(cruise_stop, -36.0, 0.0, v, 0.0, .1, 0)
	check(int(cruise_stop.aboard) == RULES.KITS and float(cruise_stop.wobble) > .3, "rules: on Easy a full stop from cruising wobbles but keeps the kits", cruise_stop.wobble)
	var crash := RULES.new_load()
	RULES.ride_sample(crash, -90.0, 0.0, 0.0, 0.0, .1, 1)
	check(int(crash.aboard) == RULES.KITS - 1, "rules: hitting something at speed knocks a kit off (Medium)", crash)
	var soft_crash := RULES.new_load()
	RULES.ride_sample(soft_crash, -90.0, 0.0, 0.0, 0.0, .1, 0)
	check(int(soft_crash.aboard) == RULES.KITS and float(soft_crash.wobble) > .5, "rules: on Easy the same knock only wobbles the stack", soft_crash.wobble)
	var hop := RULES.new_load()
	RULES.ride_sample(hop, 0.0, 0.0, 6.0, .5, .1, 1)
	check(is_equal_approx(float(hop.wobble), RULES.HOP_KICK) and int(hop.streak) == 0, "rules: a curb hop kicks the stack", hop)
	var swerve := RULES.new_load()
	for i in 10: RULES.ride_sample(swerve, 0.0, 16.0, 10.0, 0.0, .1, 1)
	check(float(swerve.wobble) > .5, "rules: swerving hard at speed wobbles the stack", swerve.wobble)
	var nudge := RULES.new_load()
	for i in 20: RULES.ride_sample(nudge, -15.0, 0.0, .5, 0.0, .1, 2)
	check(float(nudge.wobble) == 0.0 and int(nudge.aboard) == RULES.KITS, "rules: bumping something at walking pace shakes nothing", nudge.wobble)
	var easy := RULES.new_load(); var hard := RULES.new_load()
	for i in 3:
		RULES.ride_sample(easy, -36.0, 0.0, 12.0 - 3.6 * (i + 1), 0.0, .1, 0); RULES.ride_sample(hard, -36.0, 0.0, 12.0 - 3.6 * (i + 1), 0.0, .1, 2)
	check(float(easy.wobble) < float(hard.wobble), "rules: Hard shakes the stack more than Easy", [easy.wobble, hard.wobble])
	RULES.scoop(harsh)
	check(int(harsh.aboard) == RULES.KITS and int(harsh.scooped) == 1, "rules: scooping puts the kit back")
	var none := RULES.new_load(); none.aboard = 0; none.spills = 6
	for i in 5: RULES.ride_sample(none, -20.0, 0.0, 8.0, 0.0, .1, 2)
	check(int(none.aboard) == 0 and float(none.wobble) <= RULES.SPILL_AT and RULES.kit_stars(none) == 1, "rules: an empty deck never goes negative, its wobble stays bounded, it still earns a star")
	var perfect := RULES.new_load(); perfect.flyers = 1
	check(RULES.kit_stars(perfect) == 3 and RULES.kit_stars({"aboard": 5, "spills": 2, "flyers": 3}) == 2 and RULES.kit_stars({"aboard": 6, "spills": 3, "flyers": 0}) == 2 and RULES.kit_stars({"aboard": 6, "spills": 3, "flyers": 2}) == 3 and RULES.kit_stars({"aboard": 0, "spills": 7, "flyers": 3}) == 1, "rules: kit stars: kits aboard first, then a clean ride or flyers")
	check(RULES.wave_ok(3.0, 1.0) and not RULES.wave_ok(7.0, 1.0) and not RULES.wave_ok(3.0, 30.0), "rules: a flyer needs slow riding and a recent bell")
	# opening day
	var wants := RULES.requests(8, 42)
	var repeats := 0
	for i in range(1, wants.size()): repeats += int(wants[i] == wants[i - 1])
	check(wants.size() == 8 and repeats == 0 and wants.slice(0, 4).duplicate().all(func(k): return k in RULES.KIT_TYPES) and RULES.KIT_TYPES.all(func(k): return k in wants.slice(0, 4)), "rules: children ask for every kit early, never the same twice running", wants)
	check(RULES.requests(8, 42) == wants, "rules: requests are reproducible from their seed")
	var h := RULES.new_handout(4, 7)
	var first: String = h.wants[0]
	var other: String = RULES.KIT_TYPES[(RULES.KIT_TYPES.find(first) + 1) % 4]
	check(not RULES.hand(h, other) and int(h.served) == 0 and int(h.misses) == 1, "rules: a wrong kit is a miss, the child still waits")
	for k in h.wants.duplicate(): RULES.hand(h, k)
	check(RULES.handout_done(h) and int(h.best_combo) == 4 and RULES.open_stars(h) == 3, "rules: four matches in a row: combo 4, three stars", h)
	var fickle := RULES.new_handout(8, 11, 2)
	var keys: Array = fickle.switch.keys()
	check(keys.size() == 2 and keys.all(func(i): return int(i) >= 4 and fickle.switch[i] != fickle.wants[i]), "rules: two later children change their mind on Hard, to a different kit", fickle.switch)
	var first_fickle := int(keys.min())
	for i in first_fickle: RULES.hand(fickle, fickle.wants[i])
	var was: String = fickle.wants[first_fickle]
	var now := RULES.change_mind(fickle, first_fickle)
	check(now != "" and now != was and not RULES.hand(fickle, was) and RULES.hand(fickle, now) and RULES.change_mind(fickle, first_fickle) == "", "rules: a changed mind wants the new kit, once", [was, now])
	check(RULES.new_handout(6, 3, 0).switch.size() == 1 and RULES.walk_speed(5) > RULES.walk_speed(0), "rules: Easy has one change of mind; later children come faster")
	check(RULES.open_stars({"misses": 3}) == 2 and RULES.open_stars({"misses": 9}) == 1, "rules: opening stars fall with mix-ups, never below one")
	check(RULES.overall({"yard": 3, "kit_run": 3, "opening": 3}) == 3 and RULES.overall({"yard": 1, "kit_run": 2, "opening": 1}) == 1 and RULES.overall({}) == 1, "rules: overall stars average the beats")
	check(RULES.kids(0) < RULES.kids(2), "rules: Hard brings more children")
	# migration (node-free)
	var old0 := {"quests": {Q: {"step": 0, "n": 0.0, "world_activity": {"x": 1}}}}
	RULES.migrate(old0)
	check(int(old0.quests[Q].rtg_v) == RULES.VERSION and not old0.quests[Q].has("world_activity"), "rules: migrate an old build step")
	var old1 := {"quests": {Q: {"step": 1, "n": 1.0, "cargo": 1, "via": 1}}}
	RULES.migrate(old1)
	check(old1.quests[Q].rtg.kit_run.get("spawn_here", false) and not old1.quests[Q].has("cargo") and not old1.quests[Q].has("via"), "rules: migrate a delivery already carrying the kits", old1)
	var again := old0.duplicate(true); RULES.migrate(again)
	check(again == old0, "rules: migration is idempotent")
	var started := {"quests": {Q: {"step": 0, "rtg": {"yard": {"layout": {"play": [3, 0]}}}}}}
	RULES.migrate(started)
	check(started.quests[Q].rtg.yard.layout.has("play"), "rules: a save started under b93 keeps its yard in progress")
	check(RULES.loans_cargo_bike({"quests": {Q: {"step": 1, "rtg_v": RULES.VERSION}}}) and not RULES.loans_cargo_bike({"quests": {Q: {"step": 0, "rtg_v": RULES.VERSION}}}) and not RULES.loans_cargo_bike({}), "rules: the cargo bike is lent from the kit run on")

func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	rules()
	await chooser_guard()
	if only == "rules":
		print("B93_RTG RESULT ", checks, " checks ", failures, " failures")
		quit(int(failures > 0)); return
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-rtg-fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate(); host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 0
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 240), "real Story boots")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.room_to_grow
	if host.get("tutorial"): host.tutorial = null
	await teleport(xz(content.place("story:tina_one_city_plaza")) + Vector2(4, 3))
	content._settle_npcs()
	if only in ["", "migration"]: await migration(); spaces()
	if only in ["", "strong"]: await play("strong", true, 0)
	if only in ["", "clumsy"]: await play("clumsy", false, 2)
	for label in timings:
		print("B93_RTG TIME %s yard=%.0fs kit_run=%.0fs opening=%.0fs total=%.0fs" % [label, float(timings[label].get("yard", 0)), float(timings[label].get("kit_run", 0)), float(timings[label].get("opening", 0)), float(timings[label].get("total", 0))])
	print("B93_RTG ASSISTS ", assists)
	if kits.has("strong") and kits.has("clumsy"):   # the stack answers to riding: careful shakes it far less than rough
		var shake := func(k: Dictionary) -> float: return float(k.causes.brake) + float(k.causes.swerve) + float(k.causes.hop)
		check(int(kits.strong.spills) < int(kits.clumsy.spills) and shake.call(kits.strong) * 3.0 < shake.call(kits.clumsy), "careful riding shakes the stack far less than rough riding", [shake.call(kits.strong), shake.call(kits.clumsy)])
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_RTG RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
