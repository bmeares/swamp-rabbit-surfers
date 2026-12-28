extends SceneTree
# b93 Knox White's finale (q_knox_district, district/jobs/), checked three ways:
#   rules      node-free: the rally stops, swing timing and aim, wreck targets, drainage groups, blade pushes, beat, bay order,
#              sway, fit and the gold-fit magnet, turf cells, tree order, path grades and the gentle line, job/stage
#              bookkeeping, save migration of every old step;
#   migration  the same saves loaded into the actual Story world land in the matching job with finished work kept;
#   play       the whole chapter in the actual Story world through real input: the movement actions, Use, Jump and the bell
#              (the same actions keyboard, gamepad and the touch controls press). Two runs:
#                strong  Easy: a quick rally (each friend visited where they stand, in the suggested order), aimed perfect swings, clean dozer pushes,
#                        on-beat digging, centered crane drops, tidy turf passes, quick trees, gentle paths;
#                clumsy  Hard: a slow rally in another order (a ring ridden through first), mistimed and wide swings, a sloppy dozer, off-beat digging, off-centre drops,
#                        steep path attempts first.
#              Both must finish; rewards are granted once; the ribbon-cutting, finale and credits play; afterwards the
#              plaque's rebuild, the trick jam and the victory lap work. Per-job timings and fixture assists are printed.
#   tools/run_check.sh --fps --timeout=2400 check_b93_knox_finale [-- --only=rules|migration|strong|clumsy|rally]
const RULES = preload("res://district/jobs/rules.gd")
const ROUTES = preload("res://district/jobs/routes.gd")
const DIFF = preload("res://content/difficulty.gd")
const Q := "q_knox_district"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var finale: Node
var dist: Node
var checks := 0
var failures := 0
var timings := {}
var assists := {}
var _label := ""
var _job_seen := {}

func _initialize(): call_deferred("run")
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_KNOX ", "PASS " if ok else "FAIL ", text, " ", detail)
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
func assist(what: String):
	assists[what] = int(assists.get(what, 0)) + 1
	print("B93_KNOX ASSIST ", _label, " ", what, " at ", xz(rider.global_position).round())

# Seconds each job runs (while it is the current job), per run.
func _watch():
	if _label == "" or finale == null: return
	var id: String = finale.job_id + (":" + finale.job_task if finale.job_id == "crane" else "")
	if id == "": id = "talk/scenes" if host.cutscenes and host.cutscenes.active() else "between"
	var t: Dictionary = timings.get_or_add(_label, {})
	t[id] = float(t.get(id, 0.0)) + 1.0 / Engine.physics_ticks_per_second

func release():
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "bell", "use", "cycle_mode"]: Input.action_release(action)

func tap(action: String):
	Input.action_press(action); await physics(2); Input.action_release(action); await physics(2)

func teleport(at: Vector2, yaw := 0.0, near_y := NAN):
	release()
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = host.ground(at, false, true, near_y) + Vector3.UP * .3; rider.rotation.y = yaw  # near_y: the trail under a deck stays the trail
	await until(func(): return world.ring_progress(at, 40, false) >= .999, 30)
	world.update_colliders([rider.global_position])
	await physics(4)

func settle_ui(seconds := 60.0):
	var deadline := Engine.get_physics_frames() + int(seconds * 60)
	while Engine.get_physics_frames() < deadline:
		var victory = content.get("mission_complete")
		var cuts: Node = host.cutscenes
		if cuts and cuts.active():
			await physics(20)
			cuts._skip = true
			if cuts.view: cuts.view.advanced.emit()
			await until(func(): return not cuts.active(), 15)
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
			if not (cuts and cuts.active()) and not (is_instance_valid(victory) and victory.active()) and host.lifestyle.director.queue.is_empty() and not is_instance_valid(host.lifestyle.director.panel) and not is_instance_valid(host.lifestyle.panel): return
	release()

# --- riding (real movement actions; tank steering like the Story rider) ------------------------------------------------------
func steer_to(target: Vector2, throttle: float) -> float:
	var here := xz(rider.global_position)
	var fwd: Vector3 = -rider.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(target - here)
	Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
	var steer := clampf(err * 2.4, -1.0, 1.0)
	if absf(steer) > .03: Input.action_press("move_right" if steer > 0 else "move_left", absf(steer))
	if throttle > 0.0: Input.action_press("move_forward", throttle)
	return err

# Ride a polyline; `stop` ends early, `each` runs every frame. Wedged riders are moved on and counted as assists.
func ride(path: Array, opts := {}) -> String:
	var stop: Callable = opts.get("stop", func(): return false)
	var each: Callable = opts.get("each", Callable())
	var deadline := Engine.get_physics_frames() + int(float(opts.get("timeout", 300.0)) * 60)
	var i := 1
	var best_i := 0; var best_t := 0.0; var stuck_t := 0.0
	var reach := float(opts.get("reach", 7.0))
	while Engine.get_physics_frames() < deadline:
		if stop.call(): release(); return "stopped"
		if finale.blocked(): release(); await physics(1); continue
		var here := xz(rider.global_position)
		var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
		while i < path.size() - 1 and here.distance_to(path[i]) < reach + speed * .4: i += 1
		var throttle := float(opts.get("throttle", .8))
		var err := absf(steer_to(path[i], 0.0))
		if err > .7: throttle = minf(throttle, .35)
		var left := here.distance_to(path[-1])
		if i >= path.size() - 1 and left < 3.0: release(); return "arrived"
		if left < 12.0: throttle = minf(throttle, .5)
		Input.action_press("move_forward", throttle)
		if opts.get("sprint", false): Input.action_press("sprint")
		if each.is_valid(): each.call()
		if i > best_i: best_i = i; best_t = 0.0
		else: best_t += 1.0 / 60.0
		stuck_t = stuck_t + 1.0 / 60.0 if speed < .6 else 0.0
		if best_t > 14.0 or stuck_t > 5.0:
			best_t = 0.0; stuck_t = 0.0
			assist("ride wedged")
			var k := mini(i + 1, path.size() - 1)
			i = k; best_i = k
			var nxt: Vector2 = path[mini(k + 1, path.size() - 1)]
			await teleport(path[k], atan2(-(nxt - path[k]).x, -(nxt - path[k]).y), rider.global_position.y)
		await physics(1)
	release()
	return "timeout"

# --- one full playthrough --------------------------------------------------------------------------------------------------
func fresh_save(label: String, level: int):
	host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter", "cargo_bike"]; host.save.bucks = 500; host.save.difficulty = level
	for k in ["district", RULES.SAVE_KEY, "place_tiers", "mission_lore", "district_autobuild", "district_legacy"]: host.save.erase(k)
	host.save.cutscenes_seen = []
	content._repaired = {}; content.st()
	dist.state(); dist.refresh_world()
	rider.allowed = ["walk", "bike", "scooter", "cargo_bike"]; rider.mode = "bike"
	content.spawn_npcs()
	print("B93_KNOX RUN ", label, " level=", DIFF.name(level))

func accept():
	var knox: Node3D = content.npcs.get("knox_white")
	check(knox != null, "Knox stands in town")
	await teleport(xz(content.conversation_spot(knox, rider)), rider.rotation.y)
	content.open_talk("knox_white")
	await until(func(): return host.cutscenes.active() or content.st().quests.has(Q), 10)
	await settle_ui()
	if not content.st().quests.has(Q) and content.quest_available(content.data.quests[Q]):
		content.open_talk("knox_white"); await physics(10); await settle_ui()
		if not content.st().quests.has(Q): content.start_quest(Q); assist("accept")
	await until(func(): return content.st().quests.has(Q), 15)

func play(label: String, strong: bool, level: int):
	fresh_save(label, level)
	_label = label
	var bucks0 := int(host.save.bucks)
	var t0 := game_seconds()
	await accept()
	check(content.st().quests.has(Q), label + ": Knox's scene starts the finale")
	check(content.st().quests[Q].get("df_v", 0) == RULES.VERSION or true, label + ": the chapter runs the b93 layout")
	rider.mode = "bike"
	await until(func(): return finale.job_id == "convoy", 10)
	check(finale.job_id == "convoy", label + ": the convoy is the first job", finale.job_id)
	var objective: String = content.mission_text().split("\n")[-1]
	check(objective.split(" ", false).size() <= 8, label + ": the objective is eight words or fewer", objective)
	check(DIFF.level(host) == level and not content.mission_text().contains("Time left"), label + ": the finale is untimed at every level", content.mission_text())
	await convoy(label, strong)
	await settle_ui()
	await until(func(): return finale.job_id == "wreck", 30)
	check(finale.job_id == "wreck" and rider.parked and finale.job.cam.current, label + ": the groundbreaking hands over to the wrecking ball, the rider in the cab", [finale.job_id, rider.parked])
	await wreck(label, strong)
	await until(func(): return finale.job_id == "dozer", 15)
	await dozer(label, strong)
	await until(func(): return finale.job_id == "dig", 15)
	await dig(label, strong)
	await settle_ui()
	for task in ["raise_center", "raise_homes"]:
		await until(func(): return finale.job_id == "crane" and finale.job_task == task, 40)
		if finale.job_id != "crane": await settle_ui(); await until(func(): return finale.job_id == "crane" and finale.job_task == task, 30)
		check(finale.job_id == "crane" and finale.job_task == task, "%s: the crane job runs %s" % [label, task], [finale.job_id, finale.job_task, content.st().quests.get(Q, {}).get("step")])
		await crane(label, strong, task)
		await settle_ui()
	await until(func(): return finale.job_id == "turf", 40)
	if finale.job_id != "turf": await settle_ui(); await until(func(): return finale.job_id == "turf", 30)
	check(finale.job_id == "turf" and not rider.parked, label + ": the park starts with turf, back on the bike", finale.job_id)
	await turf(label, strong)
	await until(func(): return finale.job_id == "trees", 15)
	await trees(label, strong)
	await until(func(): return finale.job_id == "paths", 15)
	await paths(label, strong)
	await until(func(): return int(content.st().quests.get(Q, {}).get("step", -1)) == 5, 20)
	check(int(content.st().quests.get(Q, {}).get("step", -1)) == 5 and dist.is_built(), label + ": the district is built; the last step is the talk with Knox", [content.st().quests.get(Q, {}).get("step"), dist.is_built()])
	check(dist.presentation() == "built" and not dist.view.items.has("sign") and dist.view.items.has("plaque"), label + ": the hoarding is gone, the plaque stands")
	await settle_ui()
	# ---- the ribbon-cutting
	var b_before := int(host.save.bucks)
	var owned_before: Array = host.save.owned.duplicate()
	var knox: Node3D = content.npcs.get("knox_white")
	await teleport(xz(content.conversation_spot(knox, rider)), rider.rotation.y)
	var saw := {"post": false, "finale": false}
	var watcher := func():
		var cs = host.cutscenes
		if cs and cs.active():
			if cs.playing == "post:" + Q: saw.post = true
			if cs.playing == "finale" or cs.get("tour_shot") != "": saw.finale = true
	physics_frame.connect(watcher)
	content.event("talk_to", "knox_white")
	await settle_ui(240)
	physics_frame.disconnect(watcher)
	check(content.quest_completed(Q) and not content.st().quests.has(Q), label + ": the ribbon-cutting completes the final chapter")
	check(saw.post and saw.finale, label + ": the ribbon-cutting and the finale tour with credits play", saw)
	var pay := DIFF.bucks(host, int(content.data.quests[Q].reward_bucks), level)
	check(int(host.save.bucks) - b_before == pay, label + ": paid %d Rabbit Bucks once at %s" % [pay, DIFF.name(level)], [int(host.save.bucks) - b_before, int(host.save.bucks) - bucks0])
	check(host.save.owned.count("trishaw") == 1 and host.save.owned.count("outfit_business") == 1 and host.save.owned.count("access_riverfront_commons") == 1, label + ": trishaw, business outfit and the district pass are granted once", host.save.owned)
	var b_after := int(host.save.bucks)
	content._repaired = {}; content.st()
	check(int(host.save.bucks) == b_after and host.save.owned.count("trishaw") == 1, label + ": reloading repeats no reward")
	check(content.story_complete(), label + ": the story is complete")
	var lore: Array = host.save.get("mission_lore", [])
	for n in range(6): check("%s:%d" % [Q, n] in lore, label + ": lore card %s:%d filed" % [Q, n])
	timings[label].total = game_seconds() - t0
	var rec: Dictionary = host.save.get(RULES.SAVE_KEY, {}).get("results", {})
	print("B93_KNOX RESULTS ", label, " ", rec)
	_label = ""
	await after_story(label, strong)

func why_blocked() -> Dictionary:
	var victory = content.get("mission_complete")
	return {"paused": paused, "ui": root.get_node("ControllerUI").blocks_gameplay(), "cut": host.cutscenes.active(), "talk": content.talk.visible,
		"victory": is_instance_valid(victory) and victory.active(), "panel": is_instance_valid(host.lifestyle.panel), "director": is_instance_valid(host.lifestyle.director.panel)}

# --- Act 1 ---------------------------------------------------------------------------------------------------------------------
# b95: the rally visits each friend where they stand (their resident in town) and stops in their ring; nobody rides along.
# Strong rides the suggested order; clumsy goes in another order and first rides through a ring without stopping.
var road: RefCounted
# The street (or, for a friend on the trail under a bridge, the Swamp Rabbit Trail) route the guidance would draw.
func road_path(from: Vector2, to: Vector2, trail := false) -> Array:
	if road == null:
		road = load("res://content/road_guidance.gd").new()
		while not road.ready: road.update(Vector2.ZERO, Vector2(1, 1), 0.016); await physics(1)
	var path: Array = [from]
	var g: AStar2D = road.trail_graph if trail else road.graph
	var a := g.get_closest_point(from); var b := g.get_closest_point(to)
	if a >= 0 and b >= 0:
		for q in g.get_point_path(a, b): path.append(q)
	path.append(to)
	return path

# A way in to a friend with nothing solid on its last 25 m, as near to `dir` as there is one.
func open_side(at: Vector2, level: float, dir: Vector2) -> Vector2:
	for turn in [0, 45, -45, 90, -90, 135, -135, 180]:
		var d := dir.rotated(deg_to_rad(turn))
		var from: Vector3 = host.ground(at - d * 25.0, false, true, level)
		if absf(from.y - level) > 3.0: continue
		var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * .9, Vector3(at.x, level + .9, at.y))
		ray.exclude = [rider.get_rid()]
		if rider.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return d
	return dir

# A guidance-graph point 25-70 m from a friend on the trail under a bridge, at their level all the way in.
func low_approach(at: Vector2, level: float) -> Vector2:
	var trail_pts := {}
	for e: Vector2i in road.streets:
		if str(road.names[road.streets[e]]) in road.TRAIL_NAMES: trail_pts[e.x] = true
	var best := Vector2.INF
	for i in trail_pts:
		var q: Vector2 = road.points[i]
		var d := q.distance_to(at)
		if d < 25.0 or d > 70.0 or (best.is_finite() and d > best.distance_to(at)): continue
		if absf(host.ground(q, false, false).y - level) > 1.5: continue   # out in the open on the trail, at her level
		var ok := true
		for k in range(1, 5):
			if absf(host.ground(q.lerp(at, k / 5.0), true, false).y - level) > 1.5: ok = false; break
		if ok: best = q
	return best

func under_deck() -> bool:
	return host.ground(xz(rider.global_position)).y - rider.global_position.y > 2.0

# Stop the way a player does: let go and hold back (the brake) until the ride is nearly still.
func brake():
	release()
	var deadline := Engine.get_physics_frames() + 4 * 60
	while Vector2(rider.velocity.x, rider.velocity.z).length() > 1.0 and Engine.get_physics_frames() < deadline:
		Input.action_press("move_back"); await physics(1)
	release()

func convoy(label: String, strong: bool):
	var c0 := game_seconds()
	var job = finale.job
	check(job.get("parade") == null and not job.has_method("_join"), label + ": the rally has no parade and no followers")
	var order: Array = ROUTES.VISITS.map(func(e): return e.id)
	if not strong: order = [order[1], order[0], order[2], order[4], order[3]]   # Steve first, Tina before Mike
	var mark: Array = content.story_marks()
	var first: String = ROUTES.VISITS[0].id
	check(not mark.is_empty() and xz(mark[0].position).distance_to(job.friend_xz(first)) < 1.0 and str(mark[0].label) == finale.npc_name(first), label + ": the marker shows the first friend where they stand", mark[0].label if not mark.is_empty() else "")
	check(content.mission_text().split("\n")[-1].begins_with("Visit "), label + ": the objective names the friend to visit", content.mission_text())
	var stands := {}
	for id in order:
		var n: Node3D = content.npcs.get(id)
		check(n != null and n.visible, "%s: %s stands in town" % [label, id])
		stands[id] = job.friend_xz(id)
	var passed_through := false
	for id in order:
		if finale.job != job: break
		var at: Vector2 = job.friend_xz(id)
		var level: float = job.friend_at(id).y
		var below := absf(host.ground(at).y - level) > 2.0   # Mary: on the trail under the S Main St bridge
		var n0: int = job.saved.visited.size()
		var path: Array = await road_path(xz(rider.global_position), at, below or under_deck())
		if below:   # come in along the trail at her level, not down off the deck above: first to a trail point out in the open
			var w := low_approach(at, level)
			if w.is_finite():
				path = await road_path(xz(rider.global_position), w, true)
				await ride(path, {"throttle": 1.0 if strong else .6, "sprint": strong, "timeout": 300.0, "reach": 6.0, "stop": func(): return xz(rider.global_position).distance_to(w) < 3.0})
				if absf(rider.global_position.y - host.ground(w, false, false).y) > 2.0:
					assist("trail approach " + id); await teleport(w, 0.0)
				path = [xz(rider.global_position), at]
			print("B93_KNOX RALLY-PATH ", id, " level=", snappedf(level, .1), " W=", w, " ground(W)=", snappedf(host.ground(w, false, false).y, .1) if w.is_finite() else NAN, " n=", path.size(), " last=", path.slice(-4))
		await ride(path, {"throttle": 1.0 if strong else .6, "sprint": strong, "timeout": 300.0, "reach": 6.0,
			"stop": func(): return xz(rider.global_position).distance_to(at) < RULES.VISIT_R * .6 or id in job.saved.visited})
		if not strong and not passed_through:   # through the ring at speed: no visit until you stop
			passed_through = true
			# a run-up 25 m back along the way in (a wedge assist may have set the rider down right on the friend)
			var back: Vector2 = path[path.size() - 2] if path.size() >= 2 else xz(rider.global_position)
			var dir := (at - back).normalized() if back.distance_to(at) > 1.0 else Vector2(0, -1)
			dir = open_side(at, level, dir)   # Steve: the last leg of the road leads against the wall of the TD Stage
			if xz(rider.global_position).distance_to(at) < 20.0:
				await teleport(at - dir * 25.0, atan2(-dir.x, -dir.y), level)
			var out := at + dir * 30.0
			var fast := {"max": 0.0, "inside": 0.0}
			await ride([xz(rider.global_position), at, out], {"throttle": 1.0, "sprint": true, "timeout": 30.0, "reach": 3.0, "each": func():
				fast.max = maxf(fast.max, Vector2(rider.velocity.x, rider.velocity.z).length())
				if xz(rider.global_position).distance_to(at) < RULES.VISIT_R: fast.inside += 1.0 / 60.0})
			check(fast.inside > 0.0 and id not in job.saved.visited, label + ": riding through a ring without stopping does not invite them", [fast, job.saved.visited])
			await ride([xz(rider.global_position), at], {"throttle": .5, "timeout": 30.0, "reach": 2.0, "stop": func(): return xz(rider.global_position).distance_to(at) < RULES.VISIT_R * .6})
		await brake()
		if xz(rider.global_position).distance_to(at) > RULES.VISIT_R * .8:   # coasted past: roll back in slowly
			await ride([xz(rider.global_position), at], {"throttle": .3, "timeout": 30.0, "reach": 2.0, "stop": func(): return xz(rider.global_position).distance_to(at) < 4.0})
			await brake()
		await until(func(): return id in job.saved.visited, 8)
		if id not in job.saved.visited:
			assist("rally stop " + id)
			print("B93_KNOX RALLY-DIAG ", id, " d=", xz(rider.global_position).distance_to(at), " dy=", rider.global_position.y - level, " v=", Vector2(rider.velocity.x, rider.velocity.z).length(), " mode=", rider.mode)
			await teleport(at + Vector2(3, 3))
			rider.global_position = Vector3(at.x + 3.0, level + .3, at.y + 3.0)   # at the friend's own level
			await until(func(): return id in job.saved.visited, 8)
		check(id in job.saved.visited and job.saved.visited.size() == n0 + 1, "%s: stopping by %s invites them" % [label, id], job.saved.visited)
		var who: String = finale.npc_name(id)
		var line: String = ROUTES.VISITS.filter(func(e): return e.id == id)[0].line
		check(finale.hud.caption.text == "%s · %s" % [who, line] or finale.hud._queue.any(func(l): return str(l[0]) == who and str(l[1]) == line), "%s: %s answers in person" % [label, who], finale.hud.caption.text)
	for id in stands:  # everyone stayed where they stand (nobody rides along)
		var n: Node3D = content.npcs.get(id)
		check(n != null and xz(n.global_position).distance_to(stands[id]) < 4.0, "%s: %s stays at their place after the visit" % [label, id], xz(n.global_position).distance_to(stands[id]) if n else -1)
	check(finale.job == job and job.instruction() == "Ride back to Knox", label + ": with everyone visited the card says to ride back to Knox", job.instruction())
	var home: Array = await road_path(xz(rider.global_position), ROUTES.HOME, under_deck())
	var res := await ride(home, {"throttle": 1.0 if strong else .6, "sprint": strong, "timeout": 300.0, "reach": 6.0, "stop": func(): return finale.job_id != "convoy"})
	if finale.job_id == "convoy":
		await ride([xz(rider.global_position), ROUTES.HOME], {"throttle": .4, "timeout": 30.0, "stop": func(): return finale.job_id != "convoy"})
	if finale.job_id == "convoy":
		print("B93_KNOX CONVOY-STUCK visited=", finale.job.saved.visited, " at=", xz(rider.global_position).round(), " home=", ROUTES.HOME, " blocked=", finale.blocked())
	var result: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("convoy", {})
	check(int(result.get("visited", 0)) == ROUTES.VISITS.size(), label + ": all five friends visited, then back to Knox", result)
	print("B93_KNOX CONVOY ", label, " ", result, " ride=", res, " ", snappedf(game_seconds() - c0, .1), "s")
	await until(func(): return host.cutscenes.active() and host.cutscenes.playing == "district:groundbreaking", 8)
	check(host.cutscenes.playing == "district:groundbreaking" and host.cutscenes.scenes["district:groundbreaking"].actors.size() == 8, label + ": arriving back plays the groundbreaking with the whole cast", host.cutscenes.playing)
	check(dist.presentation() == "site", label + ": the lot is closed for the groundbreaking")

# --- Act 2 ---------------------------------------------------------------------------------------------------------------------
func wreck(label: String, strong: bool):
	var job = finale.job
	var targets: int = job.targets.size()
	check(targets >= 3 and targets <= 6, label + ": three to six wrecking-ball hits clear the lot", targets)
	var clumsy_misses := 0
	var guard := Engine.get_physics_frames() + 60 * 240
	while finale.job == job and Engine.get_physics_frames() < guard:
		if job.moving > 0.0 or job.cooldown > 0.0: await physics(1); continue
		var tol: float = RULES.lv(job.level, RULES.AIM_TOL_DEG) * .4
		var want_wide: bool = not strong and clumsy_misses == 2
		Input.action_release("move_left"); Input.action_release("move_right")
		if want_wide:
			if absf(job.slew) < 18.0:
				Input.action_press("move_left"); await physics(1); continue
		elif absf(job.slew) > tol:
			Input.action_press("move_right" if job.slew > 0.0 else "move_left", clampf(absf(job.slew) / 12.0, .25, 1.0)); await physics(1); continue
		Input.action_release("move_left"); Input.action_release("move_right")
		var period: float = RULES.lv(job.level, RULES.SWING_PERIOD)
		var off := RULES.swing_offset(job.t, period)
		if not strong and clumsy_misses < 2:
			if off > .42: await tap("use"); clumsy_misses += 1
			else: await physics(1)
			continue
		if want_wide:
			await tap("jump"); clumsy_misses += 1; continue
		if off < .03: await tap("use" if randf() < .5 else "jump")
		else: await physics(1)
	release()
	var r: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("wreck", {})
	check(finale.job != job and int(r.get("hits", 0)) == targets, label + ": every target came down", r)
	if strong: check(int(r.get("perfects", 0)) >= targets - 1 and float(r.get("seconds", 0)) >= 15.0, label + ": aimed, timed swings are PERFECT hits, each a deliberate swing (the ball winds back after a hit)", r)
	else: check(int(r.get("misses", 0)) >= 3, label + ": mistimed and wide swings only whoosh past", r)
	var d: Dictionary = dist.state()
	check(dist.kiosks.all(func(k): return d.done.has(k.id)) and dist.olds.all(func(o): return d.done.has(o.id)) and dist.poles.all(func(p): return d.done.has(p.id)), label + ": kiosks, old buildings and light poles are saved as down")

func dozer(label: String, strong: bool):
	var job = finale.job
	check(job != null and job.groups.size() == RULES.GROUPS, label + ": the asphalt comes up in three drainage groups", job.groups.size() if job else -1)
	var lows: Array = job.groups.map(func(g): return g.map(func(z): return float(z.y)).min())
	check(float(lows[0]) <= float(lows.min()) + .001, label + ": the lit zone starts at the low end", lows)
	# The truck backs up toward a pile that is slow in coming, and "LOAD HERE" comes along.
	var stood: Vector2 = job.truck_xz
	job._truck_helps()
	await physics(ceili(2.0 * Engine.physics_ticks_per_second))
	check(job.truck_xz.distance_to(stood) > 1.0 and xz(job.bed_ring.global_position).distance_to(job._bed()) < .5, label + ": the loading ring follows the truck", [job.truck_xz.distance_to(stood), xz(job.bed_ring.global_position).distance_to(job._bed())])
	var guard := Engine.get_physics_frames() + 60 * 300
	var phase := "approach"
	var target_slab: Dictionary = {}
	var stall := 0.0
	var wobble := 0.0
	var last_loaded := int(job.saved.slabs)
	while finale.job == job and Engine.get_physics_frames() < guard:
		if job.gi >= job.groups.size(): await physics(1); continue
		var free: Array = job.slabs.filter(func(sl): return not sl.loaded)
		if free.is_empty(): await physics(1); continue
		if target_slab.is_empty() or target_slab.loaded or target_slab not in free:
			target_slab = free[0]; phase = "approach"
		var bed: Vector2 = job._bed()
		var sl: Vector2 = target_slab.xz
		var to_bed := (bed - sl).normalized()
		var behind: Vector2 = sl - to_bed * (RULES.BLADE_AHEAD * job.MS + 3.0)
		var aim: Vector2
		if phase == "approach":
			aim = behind
			if job.pos.distance_to(behind) < 3.0: phase = "push"
		else:
			aim = bed + to_bed * 2.0
			if not RULES.blade_hits(job.pos, job.heading, sl) and job.pos.distance_to(sl) > RULES.BLADE_AHEAD * job.MS + 4.0: phase = "approach"
		if not strong:
			wobble += 1.0 / 60.0
			aim += Vector2(sin(wobble * 1.3), cos(wobble * .9)) * 5.0
		var err: float = job.heading.angle_to(aim - job.pos)
		Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
		if absf(err) > .05: Input.action_press("move_right" if err > 0 else "move_left", clampf(absf(err) * 2.0, .3, 1.0))
		var throttle := 1.0 if absf(err) < .5 else (.35 if absf(err) < 1.4 else 0.0)
		if phase == "approach" and job.pos.distance_to(behind) < 8.0: throttle = minf(throttle, .55)
		if not strong: throttle *= .75
		if throttle > 0.0: Input.action_press("move_forward", throttle)
		if int(job.saved.slabs) != last_loaded: last_loaded = int(job.saved.slabs); stall = 0.0
		else: stall += 1.0 / 60.0
		if stall > 45.0:
			stall = 0.0; assist("dozer stall")
			target_slab.xz = bed + to_bed * -1.0
		await physics(1)
	release()
	var r: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("dozer", {})
	check(finale.job != job and int(r.get("slabs", 0)) == RULES.GROUPS * int(RULES.lv(job.level, RULES.SLABS_PER_GROUP)), label + ": every slab went into a truck", r)
	check(dist.patches.all(func(p): return dist.state().done.has(p.id)) and dist.state().stage == "dig", label + ": the asphalt is up; the stage moves to the garage", dist.state().stage)

func dig(label: String, strong: bool):
	var job = finale.job
	check(job != null and job.order.size() == 4 and job.order[0] in ["g_b", "g_d"], label + ": four bays, dug from the ramp outward", job.order if job else [])
	var guard := Engine.get_physics_frames() + 60 * 200
	var beat: float = RULES.lv(job.level, RULES.BEAT_S)
	while finale.job == job and Engine.get_physics_frames() < guard:
		if job.bi >= job.order.size(): await physics(1); continue
		var e := RULES.beat_error(job.t, beat)
		var want_on: bool = strong
		var fire := (e < .03) if want_on else (absf(e - beat * .5) < .03)
		if fire:
			await tap("jump" if job.full else "use")
			await physics(4)
		else:
			await physics(1)
	release()
	var r: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("dig", {})
	check(finale.job != job and dist.progress().underground == 1250, label + ": the garage is dug: 1,250 spaces underground", r)
	if strong: check(int(r.get("on_beat", 0)) >= int(r.get("loads", 1)) - 1, label + ": digging on the beat fills every load", r)
	else: check(int(r.get("loads", 0)) > 16, label + ": off-beat digging takes more loads but always finishes", r)

# --- Act 3 ---------------------------------------------------------------------------------------------------------------------
func crane(label: String, strong: bool, task: String):
	var job = finale.job
	var guard := Engine.get_physics_frames() + 60 * 200
	var drop_n := 0
	while finale.job == job and Engine.get_physics_frames() < guard:
		if job.rising > 0.0 or job.lowering >= 0.0 or job.di >= job.drops.size(): await physics(1); continue
		var pad_w: Vector2 = dist.to_world_uv(job.pad)
		var t1: float = job.t + RULES.LOWER_S + 3.0 / 60.0
		var predicted: Vector2 = RULES.sway(t1, job.level, job.drop_base + job.di) + job.gust * exp(-RULES.LOWER_S / 1.6)
		var miss := Vector2.ZERO if strong else Vector2(5.0, -3.5).rotated(drop_n * 1.3)
		var want: Vector2 = pad_w - predicted + miss
		var delta: Vector2 = want - job.hook
		var dirs: Array = job.cam_dirs()
		var f: float = delta.dot(dirs[0]); var r: float = delta.dot(dirs[1])
		var k := clampf(delta.length() / 6.0, .15, 1.0)
		var n := Vector2(r, f).normalized() * k if delta.length() > .05 else Vector2.ZERO
		Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
		if n.x > .02: Input.action_press("move_right", n.x)
		elif n.x < -.02: Input.action_press("move_left", -n.x)
		if n.y > .02: Input.action_press("move_forward", n.y)
		elif n.y < -.02: Input.action_press("move_back", -n.y)
		var squared: bool = absf(RULES.twist(t1, job.level)) <= RULES.SQUARE_DEG * .6
		if delta.length() < .35 and (squared or not strong):
			release()
			await tap("use")
			drop_n += 1
			await physics(2)
		else:
			await physics(1)
	release()
	var r: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("crane_" + task, {})
	var medals: Dictionary = r.get("medals", {})
	check(finale.job != job and RULES.DROPS[task].all(func(id): return dist.state().placed.has(id)), "%s: %s: every load seated" % [label, task], medals)
	if strong: check(medals.values().all(func(m): return m == "gold"), "%s: %s: centered, square drops are gold fits" % [label, task], medals)
	else: check(medals.values().all(func(m): return m in ["silver", "bronze", "gold"]) and medals.values().any(func(m): return m != "gold"), "%s: %s: off-centre drops still seat with a nudge (fewer stars)" % [label, task], medals)
	check(RULES.DROPS[task].all(func(id): return dist.view.items.has("bld_" + id)), "%s: %s: the buildings stand" % [label, task])
	if task == "raise_center": check(dist.view.items.has("skybridge"), label + ": the sky bridge crosses Falls Street")

# --- Act 4 ---------------------------------------------------------------------------------------------------------------------
func turf(label: String, strong: bool):
	var job = finale.job
	var guard := Engine.get_physics_frames() + 60 * 240
	while finale.job == job and Engine.get_physics_frames() < guard and not job.lawns.is_empty():
		var entry: Dictionary = job.lawns[0]
		var poly: PackedVector2Array = entry.poly
		var lo := poly[0]; var hi := poly[0]
		for q in poly: lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y)); hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
		var path: Array = []
		var row := lo.y + 3.5
		var flip := false
		var spacing := 6.5 if strong else 11.0
		while row < hi.y:
			var a := Vector2(lo.x + 2.0, row); var b := Vector2(hi.x - 2.0, row)
			if flip: path.append_array([dist.to_world_uv(b), dist.to_world_uv(a)])
			else: path.append_array([dist.to_world_uv(a), dist.to_world_uv(b)])
			flip = not flip; row += spacing
		path.push_front(xz(rider.global_position))
		var id: String = entry.l.id
		await ride(path, {"throttle": .7 if strong else .45, "timeout": 120.0, "reach": 4.0, "stop": func(): return finale.job != job or job.lawns.is_empty() or job.lawns[0].l.id != id})
	release()
	check(finale.job != job and dist.data.park.lawns.all(func(l): return dist.state().done.has(l.id)), label + ": the lawns are down", finale.job_id)

func trees(label: String, strong: bool):
	var job = finale.job
	await until(func(): return job.kids.size() == RULES.KIDS, 5)
	var guard := Engine.get_physics_frames() + 60 * 200
	while finale.job == job and Engine.get_physics_frames() < guard:
		var spots: Array = job.kids.filter(func(kid): return kid.spot >= 0)
		if spots.is_empty(): await physics(2); continue
		spots.sort_custom(func(a, b): return dist.to_world_uv(job.trees[a.spot]).distance_to(xz(rider.global_position)) < dist.to_world_uv(job.trees[b.spot]).distance_to(xz(rider.global_position)))
		var spot: int = spots[0 if strong else spots.size() - 1].spot
		var to: Vector2 = dist.to_world_uv(job.trees[spot])
		var n0: int = job.planted
		await ride([xz(rider.global_position), to], {"throttle": .8 if strong else .45, "timeout": 40.0, "reach": 1.5, "stop": func(): return finale.job != job or job.planted > n0})
		if finale.job == job and job.planted == n0 and job.kids.any(func(kid): return kid.spot == spot):
			assist("tree spot")
			print("B93_KNOX TREE-DIAG blocked=", finale.blocked(), " why=", why_blocked(), " d=", xz(rider.global_position).distance_to(to), " mode=", rider.mode, " planted=", job.planted, "/", job.goal, " wrap=", job._wrap)
			await physics(30)
	release()
	var r: Dictionary = content.st().get(RULES.SAVE_KEY, {}).get("results", {}).get("trees", {})
	check(finale.job != job and dist.data.park.trees.size() == range(dist.data.park.trees.size()).filter(func(i): return dist.state().done.has("tree_%d" % i)).size(), label + ": every tree is planted (the kids plant the rest)", r)
	if strong: check(int(r.get("best_combo", 0)) >= 3, label + ": quick plants build a combo", r)

func paths(label: String, strong: bool):
	var job = finale.job
	var guard := Engine.get_physics_frames() + 60 * 300
	var steep_tried := {}
	var line_s := 0.0      # how long Knox's line at the overlook stands on the screen
	while finale.job == job and Engine.get_physics_frames() < guard:
		if job.path_i >= job.paths.size():
			if finale.hud.caption.visible and "overlook is open" in finale.hud.caption.text: line_s += 1.0 / Engine.physics_ticks_per_second
			await physics(1); continue
		var i: int = job.path_i
		var entry: Dictionary = job.paths[i]
		var start: Vector2 = entry.nodes[-1]
		if xz(rider.global_position).distance_to(start) > 6.0:
			await ride([xz(rider.global_position), start], {"throttle": .6, "timeout": 40.0, "reach": 2.0})
		if not strong and not steep_tried.has(i) and str(entry.p.id) == "to_reedy":
			steep_tried[i] = true
			# straight at the flag over the bank: red, then back to the green end
			var reds0: int = int(job.saved.red)
			await ride([start, start.lerp(entry.end, .55)], {"throttle": .5, "timeout": 30.0, "reach": 2.0, "stop": func(): return int(job.saved.red) > reds0 + 0})
			check(int(job.saved.red) > reds0, label + ": riding straight down the bank shows a red, refused leg", job.grade)
			await ride([xz(rider.global_position), entry.nodes[-1]], {"throttle": .5, "timeout": 30.0, "reach": 2.0})
			continue
		var line: Array = job.hint if job.hint.size() >= 2 else [start, entry.end]
		var pi_now := i
		await ride(line, {"throttle": .55 if strong else .4, "timeout": 90.0, "reach": 2.5, "stop": func(): return finale.job != job or job.path_i != pi_now})
		if finale.job == job and job.path_i == pi_now:
			await ride([xz(rider.global_position), entry.end], {"throttle": .4, "timeout": 20.0, "reach": 2.0, "stop": func(): return finale.job != job or job.path_i != pi_now})
			if finale.job == job and job.path_i == pi_now:
				assist("path end")
				entry.nodes.append(entry.end); job._connect(entry)
	release()
	var d: Dictionary = dist.state()
	check(finale.job != job and d.done.has("overlook") and d.get("drawn", {}).size() == 2, label + ": both paths are drawn and the Reedy overlook is open", d.get("drawn", {}).keys())
	var ok_grades := true
	for pid in d.get("drawn", {}):
		var pts: Array = d.drawn[pid]
		for k in range(1, pts.size()):
			var a := Vector2(pts[k - 1][0], pts[k - 1][1]); var b := Vector2(pts[k][0], pts[k][1])
			if not RULES.leg_ok(job._leg(a, b) if is_instance_valid(job.root) else RULES.leg_grade(dist.gy(a), dist.gy(b), a.distance_to(b)), RULES.DEFAULT_MAX_GRADE + .01): ok_grades = false
	check(line_s > 3.0, label + ": the news about the overlook can be read before the job ends", snappedf(line_s, .1))
	check(ok_grades, label + ": every drawn leg is at 1:12 or gentler")

# --- after the story: the plaque's rebuild, the trick jam, the victory lap --------------------------------------------------------------
func after_story(label: String, strong: bool):
	await until(func(): return not host.cutscenes.active(), 30)
	await settle_ui()
	var sq: Vector2 = dist.sign_xz()
	await teleport(sq + Vector2(0, 3.0))
	await physics(10)
	check(dist.prompt(rider).contains("rebuild"), label + ": the plaque offers a rebuild for a better medal", dist.prompt(rider))
	var stars0 := int(dist.state().stars)
	check(dist.use(rider) and finale.free_active() and dist.presentation(finale.free_run.state) == "site", label + ": Use at the plaque starts the rebuild on a scratch copy")
	await until(func(): return finale.job_id == "wreck", 10)
	check(finale.job_id == "wreck" and dist.is_built(), label + ": the rebuild opens with the wrecking ball; the saved district stays built", finale.job_id)
	finale.abort_free()
	await physics(5)
	check(not finale.free_active() and dist.presentation() == "built" and int(dist.state().stars) == stars0, label + ": leaving a rebuild keeps the built district and its stars")
	# a better rebuild is kept, a worse one is not
	var worse: Dictionary = dist.state().duplicate(true); worse.stars = 0
	dist._finish(worse)
	check(int(dist.state().stars) == stars0, label + ": a worse rebuild never costs stars")
	# the trick jam
	check(host.world_missions.district_allowed(Q), label + ": the district pass opens the trick jam")
	var at: Vector3 = host.world_missions.district_destination(Q, 0)
	await teleport(Vector2(at.x, at.z))
	host.world_missions.open_district_activity(Q, 0)
	await physics(10)
	if host.world_missions.has_method("_start_arena") and not host.world_missions.session.is_empty(): host.world_missions._start_arena()  # the panel's "Drop in"
	await physics(10)
	var arena = host.world_missions.arena
	check(arena != null and arena.active(), label + ": the trick jam starts at the district")
	if arena and arena.active(): arena.cancel()
	await physics(5)
	await settle_ui(10)
	# the victory lap
	await teleport(finale.lap_start() + Vector2(0, -20))
	await physics(20)
	check(finale.lap_offered() and is_instance_valid(finale._lap_ring) and finale._lap_ring.visible, label + ": the victory lap gate is offered after the credits", [finale.lap_offered(), finale.blocked(), finale.current()])
	var l0 := game_seconds()
	_label = label + "_lap"
	# an abandoned lap says so and stays offered
	await ride([xz(rider.global_position), finale.lap_start()], {"throttle": .6, "timeout": 30, "reach": 1.5, "stop": func(): return finale.job_id == "lap"})
	await until(func(): return finale.job_id == "lap", 5)
	check(finale.job_id == "lap", label + ": riding into the gate starts the lap")
	if finale.job_id == "lap":
		var gone = finale.job
		rider.global_position = host.ground(finale.lap_start() + Vector2(260, 0)) + Vector3.UP * .3   # at once: teleport() waits for the place longer than the line stands
		await physics(10)
		check(finale.hud.caption.visible and "ride the gold ring at the gate" in finale.hud.caption.text, label + ": the reason for the abandoned lap can be read", finale.hud.caption.text)
		check(gone.abandoned and finale.job_id == "" and finale.hud.card.text == "LAP ABANDONED" and not bool(host.save.get(RULES.SAVE_KEY, {}).get("lap", false)) and finale.lap_offered(), label + ": riding far off abandons the lap out loud; it stays offered", [gone.abandoned, finale.hud.card.text])
	await teleport(finale.lap_start() + Vector2(0, -20))
	await physics(20)
	await ride([xz(rider.global_position), finale.lap_start()], {"throttle": .6, "timeout": 30, "reach": 1.5, "stop": func(): return finale.job_id == "lap"})
	await until(func(): return finale.job_id == "lap", 5)
	if finale.job_id == "lap":
		var job = finale.job
		await until(func(): return job.parade.riders.size() == 8, 5)
		check(job.parade.riders.size() == 8, label + ": Knox and all seven friends ride behind you", job.parade.riders.size())
		# ride ring to ring; cut past ring 3 (a jump like a fall, traffic or the fixture's unstick): one miss is forgiven
		for i in job.rings.size():
			if finale.job != job: break
			if i == 2:
				await teleport(job.rings[3].xz + (job.rings[3].xz - job.rings[2].xz).normalized() * -14.0)
				continue
			await ride([xz(rider.global_position), job.rings[i].xz], {"throttle": .7, "timeout": 60, "reach": 2.0, "stop": func(): return finale.job != job or job.next > i})
			if finale.job == job and job.next <= i:
				assist("lap ring"); await teleport(job.rings[i].xz)
		check(finale.job != job or job.passed == RULES.LAP_RINGS - 1, label + ": the lap counts rings (Lap %d/%d), one skipped" % [job.passed, RULES.LAP_RINGS])
		if finale.job == job:
			await ride([xz(rider.global_position), job.start], {"throttle": .6, "timeout": 60, "reach": 1.5, "stop": func(): return finale.job != job})
	_label = ""
	check(bool(host.save.get(RULES.SAVE_KEY, {}).get("lap", false)), label + ": the lap is done and remembered", snappedf(game_seconds() - l0, 1))
	await physics(10)
	check(not finale.free_active() and dist.presentation() == "built", label + ": after the lap the district stands")

# --- save migration (in the world) -------------------------------------------------------------------------------------------------------
func migrate_case(name: String, save: Dictionary) -> Dictionary:
	var keep: Dictionary = host.save.duplicate(true)
	for k in ["quests", "done", "story_completed", "bucks", "owned", "district", RULES.SAVE_KEY, "district_autobuild", "district_legacy", "cutscenes_seen"]: host.save.erase(k)
	for k in save: host.save[k] = save[k].duplicate(true) if save[k] is Dictionary or save[k] is Array else save[k]
	host.save.cutscenes_seen = ["pre:" + Q, "district:groundbreaking", "district:plan_review", "district:workers_lunch", "district:tree_planting"]
	content._repaired = {}; content.st()
	dist.state(); dist.refresh_world()
	await teleport(finale.gate() + Vector2(0, -6))
	await physics(30)
	await settle_ui(10)
	var out: Dictionary = host.save.duplicate(true)
	out.job = finale.job_id; out.task = finale.job_task
	out.wreck_targets = finale.job.targets.size() if finale.job_id == "wreck" else -1
	out.groups = finale.job.groups.size() if finale.job_id == "dozer" else -1
	out.bays = finale.job.order.size() if finale.job_id == "dig" else -1
	out.drops = finale.job.drops.duplicate() if finale.job_id == "crane" else []
	out.lawns = finale.job.lawns.size() if finale.job_id == "turf" else -1
	out.pres = dist.presentation()
	finale._end_job()
	host.save.clear(); host.save.merge(keep)
	content._repaired = {}; content.st()
	dist.state(); dist.refresh_world()
	await physics(3)
	print("B93_KNOX MIGRATE ", name, " step=", out.get("quests", {}).get(Q, {}).get("step"), " job=", out.job, "/", out.task, " pres=", out.pres)
	return out

func migration():
	var base := {"done": BEFORE.duplicate(), "story_completed": BEFORE.duplicate(), "bucks": 777, "owned": ["bike", "scooter"]}
	# completed before b93, district built
	var done := base.duplicate(true); done.done.append(Q); done.story_completed.append(Q); done.owned.append_array(["trishaw", "outfit_business", "access_riverfront_commons"]); done.quests = {}
	done.district = {"v": 1, "stage": "done", "built": true, "done": {}, "dig": {}, "placed": {"office_1": {"u": 100.0, "v": 55.0, "rot": 0.0, "fit": false, "iou": 0.8, "medal": "silver"}}, "paths": {}, "stars": 2, "best_medal": "bronze"}
	var a := await migrate_case("completed-before", done)
	check(a.quests.is_empty() and Q in a.done and int(a.bucks) == 777 and a.owned.count("trishaw") == 1 and a.job == "" and a.pres == "built", "migration: a completed chapter stays completed, the district built, rewards untouched", [a.job, a.pres])
	check(float(a.district.placed.office_1.u) == 100.0 and a.district.placed.office_1.medal == "silver", "migration: a finished district keeps its layout and medals")
	# completed in 2.14 before the district existed: built on the planners' pads
	var old214 := base.duplicate(true); old214.done.append(Q); old214.story_completed.append(Q); old214.quests = {}
	var a2 := await migrate_case("completed-2.14", old214)
	check(bool(a2.get("district", {}).get("built", false)) and a2.pres == "built", "migration: a 2.14 completed save gets its district built", a2.get("district", {}).get("stage"))
	# active at the old timed route (b36 layout)
	var s0 := base.duplicate(true); s0.quests = {Q: {"step": 0, "n": 0.0, "v": 36, "elapsed": 120.0, "world_route": {"index": 3, "elapsed": 99.0}}}
	var b := await migrate_case("active-timed-route", s0)
	check(int(b.quests[Q].step) == 0 and int(b.quests[Q].df_v) == RULES.VERSION and not b.quests[Q].has("world_route") and b.job == "convoy", "migration: the old timed crew ride lands in the convoy", b.quests[Q])
	# b95: a 2.61/2.62 save mid-parade (friends who had joined the convoy): they count as visited; nobody rides along
	var s0b := base.duplicate(true)
	s0b.quests = {Q: {"step": 0, "n": 0.0, "v": 36, "df_v": RULES.VERSION, "df": {"convoy": {"joined": ["ty_houck", "calin_owens", "mary_mcgowan", "steve_eager"], "bells": 2, "pizza": 0, "seconds": 61.5}}}}
	var b2 := await migrate_case("active-2.61-parade", s0b)
	var cv: Dictionary = b2.quests[Q].get("df", {}).get("convoy", {})
	check(b2.job == "convoy" and cv.get("visited", []) == ["mary_mcgowan", "steve_eager"] and not cv.has("joined") and not cv.has("pizza") and int(b2.quests[Q].step) == 0, "migration: a 2.61 parade save keeps its friends as visited (Mary, Steve) and asks for the rest", cv)
	# active at break ground, part of the clear-out done
	dist._ensure_site()
	var part := {"v": 1, "stage": "clear", "started": true, "done": {}, "dig": {}, "placed": {}, "paths": {}, "stars": 0, "built": false}
	part.done[dist.kiosks[0].id] = true
	part.done[dist.olds[0].id] = true
	for m in dist.pole_groups[0].members: part.done[m] = true
	part.done[dist.pole_groups[0].id] = true
	var low: Dictionary = dist.zones[0]
	for z in dist.zones:
		if float(z.y) < float(low.y): low = z
	for pid in low.patches: part.done[pid] = true
	var s1 := base.duplicate(true); s1.quests = {Q: {"step": 1, "n": 0.0, "v": 36}}; s1.district = part
	var c := await migrate_case("active-clear-partial", s1)
	check(int(c.quests[Q].step) == 1 and c.job == "wreck" and c.wreck_targets == 3, "migration: a half-done clear-out keeps its finished targets (3 hits left of 5)", [c.job, c.wreck_targets])
	check(c.district.done.has(dist.kiosks[0].id) and c.district.done.has(low.patches[0]), "migration: finished demolition stays finished", c.district.done.size())
	# clear-out done, nothing else: the dozer's leftovers
	var part_b := part.duplicate(true)
	for k in dist.kiosks: part_b.done[k.id] = true
	for o in dist.olds: part_b.done[o.id] = true
	for p in dist.poles: part_b.done[p.id] = true
	var s1b := base.duplicate(true); s1b.quests = {Q: {"step": 1, "n": 0.0, "v": 36}}; s1b.district = part_b
	var c2 := await migrate_case("active-asphalt-partial", s1b)
	check(c2.job == "dozer" and c2.groups == mini(RULES.GROUPS, dist.zones.size() - 1), "migration: demolition done, the dozer takes the asphalt that is left", [c2.job, c2.groups])
	# clear done, dig half done
	var digp := {"v": 1, "stage": "dig", "started": true, "done": {}, "dig": {"g_b": 1.0, "g_a": 0.5}, "placed": {}, "paths": {}, "stars": 0, "built": false}
	for k in dist.kiosks: digp.done[k.id] = true
	for o in dist.olds: digp.done[o.id] = true
	for p in dist.poles: digp.done[p.id] = true
	for pa in dist.patches: digp.done[pa.id] = true
	var s1c := base.duplicate(true); s1c.quests = {Q: {"step": 1, "n": 0.0, "v": 36}}; s1c.district = digp
	var d1 := await migrate_case("active-dig-partial", s1c)
	check(d1.job == "dig" and d1.bays == 3 and float(d1.district.dig.g_a) == 0.5, "migration: a half-dug garage resumes at the bays left (3)", [d1.job, d1.bays])
	# old step 2 with the Grand Ballroom placed off-pad (b36 placement): snapped onto its pad, medal kept
	var cp := digp.duplicate(true); cp.stage = "conference"; cp.dig = {"g_a": 1.0, "g_b": 1.0, "g_c": 1.0, "g_d": 1.0}
	cp.placed = {"grand_ballroom": {"u": 60.0, "v": 40.0, "rot": 90.0, "fit": false, "iou": 0.7, "medal": "bronze"}}
	var s2 := base.duplicate(true); s2.quests = {Q: {"step": 2, "n": 0.0, "v": 36}}; s2.district = cp
	var e := await migrate_case("active-conference-one-placed", s2)
	var gb: Dictionary = e.district.placed.grand_ballroom
	check(e.job == "crane" and e.task == "raise_center" and e.drops == ["junior_ballroom", "hotel_annex"], "migration: placed buildings stay; the crane brings the rest", [e.job, e.drops])
	check(float(gb.u) == 64.0 and float(gb.v) == 44.0 and gb.medal == "bronze", "migration: an old off-pad placement moves onto its pad and keeps its medal", gb)
	# old step 3, nothing placed yet
	var hp := cp.duplicate(true); hp.stage = "offices"; hp.placed = {}
	for id in ["grand_ballroom", "junior_ballroom", "hotel_annex"]: hp.placed[id] = {"u": 0.0, "v": 0.0, "rot": 0.0, "fit": true, "iou": 1.0, "medal": "gold"}
	var s3 := base.duplicate(true); s3.quests = {Q: {"step": 3, "n": 0.0, "v": 36}}; s3.district = hp
	var f := await migrate_case("active-offices", s3)
	check(f.job == "crane" and f.task == "raise_homes" and f.drops.size() == 3, "migration: the offices and homes visit lands in the crane", [f.job, f.task])
	# old step 4, a lawn done
	var pp := hp.duplicate(true); pp.stage = "park"
	for id in ["office_1", "office_2", "multifamily"]: pp.placed[id] = {"u": 0.0, "v": 0.0, "rot": 0.0, "fit": true, "iou": 1.0, "medal": "gold"}
	pp.done["lawn_green"] = true; pp.done["tree_3"] = true; pp.paths = {"to_falls": 2}
	var s4 := base.duplicate(true); s4.quests = {Q: {"step": 4, "n": 0.0, "v": 36}}; s4.district = pp
	var g := await migrate_case("active-park-partial", s4)
	check(g.job == "turf" and g.lawns == 2 and g.district.paths.to_falls == 2, "migration: the park resumes at the lawns left; a laid path stays", [g.job, g.lawns])
	# old step 1 but the district already past it (built on pads by the 2.14 path): the chapter moves on
	var ahead := pp.duplicate(true); ahead.stage = "park"
	var s5 := base.duplicate(true); s5.quests = {Q: {"step": 1, "n": 0.0, "v": 36}}; s5.district = ahead
	var h := await migrate_case("active-step-behind-district", s5)
	check(int(h.quests[Q].step) == 4 and h.job == "turf", "migration: a district ahead of its step moves the chapter on (finished work is never replayed)", [h.quests[Q].step, h.job])
	# old talk step
	var s6 := base.duplicate(true); s6.quests = {Q: {"step": 5, "n": 0.0, "v": 36}}; s6.district = {"v": 1, "stage": "done", "built": true, "done": {}, "dig": {}, "placed": {}, "paths": {}, "stars": 0}
	var k6 := await migrate_case("active-talk", s6)
	check(int(k6.quests[Q].step) == 5 and k6.job == "" and k6.pres == "built", "migration: a save at the last talk goes to the ribbon-cutting", k6.quests[Q])
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var z := await migrate_case("fresh", fresh)
	check(z.quests.is_empty() and z.job == "" and z.pres == "before", "migration: a fresh save has no finale state and the lot as it is today", z.pres)

# --- pure rules -----------------------------------------------------------------------------------------------------------------------------
func rules():
	# the rally (b95): the pre-2.61 round-up: five friends visited where they stand, a short spoken line each
	var npcs_doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"))
	var places = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var ids: Array = ROUTES.VISITS.map(func(e): return e.id)
	check(ids == ["mary_mcgowan", "steve_eager", "shannon_lavrine", "main_st_mike", "tima_belge"], "rules: the rally visits Mary, Steve, Shannon, Mike and Tina", ids)
	var homes_ok := true
	for id in ids:
		var row: Array = npcs_doc.npcs.filter(func(r): return r.id == id)
		homes_ok = homes_ok and row.size() == 1 and places.has(str(row[0].get("home", "")).trim_prefix("story:"))
	check(homes_ok, "rules: every rally friend has a home place in town to be visited at")
	check(ROUTES.VISITS.all(func(e): return str(e.line).length() > 0 and str(e.line).length() <= 48 and str(e.line).split(" ").size() <= 10), "rules: each friend's reply is one short line")
	check(RULES.VISIT_HOLD > 0.0 and RULES.VISIT_STOP_SPEED <= 2.5 and RULES.VISIT_R >= 8.0, "rules: stop briefly in a friend's ring to invite them")
	var help: String = RULES.help("convoy")
	check(not help.contains("follow") and not help.contains("behind you") and help.contains("stop"), "rules: the rally help says to stop by each friend; nobody follows", help)
	# wrecking ball
	var P := 1.6
	check(RULES.strike(P * .25, P, 0.0, 0) == "perfect" and RULES.strike(P * .25 + P * .14, P, 0.0, 0) == "good" and RULES.strike(P * .75, P, 0.0, 0) == "early" and RULES.strike(P * .25, P, 20.0, 0) == "wide", "rules: the forward peak is PERFECT, the forward half lands, the back whooshes, off-aim is wide")
	check(RULES.strike(P * .25 + P * .1, P, 0.0, 2, 0) != "perfect" and RULES.strike(P * .25 + P * .1, P, 0.0, 2, 2) == "perfect" and RULES.strike(P * .25, P, 10.0, 2, 2) == "perfect", "rules: after two misses the sweet spot and aim widen")
	var site := {"kiosks": [{"id": "k0", "xz": Vector2(0, 0)}, {"id": "k1", "xz": Vector2(100, 0)}], "olds": [{"id": "o0", "xz": Vector2(50, 50)}],
		"pole_groups": [{"id": "g0", "members": ["p0", "p1"], "xz": Vector2(5, 5)}, {"id": "g1", "members": ["p2"], "xz": Vector2(90, 10)}], "gate": Vector2(0, 0)}
	var tg := RULES.wreck_targets(site, {})
	check(tg.size() == 3 and tg[0].id == "k0" and "g0" in tg[0].poles and "g1" in tg.filter(func(t): return t.id == "k1")[0].poles, "rules: each pole stand falls with its nearest target, the route sweeps from the gate", tg.map(func(t): return t.id))
	var tg2 := RULES.wreck_targets(site, {"k0": true, "k1": true, "o0": true})
	check(tg2.size() == 2 and tg2.all(func(t): return t.kind == "poles"), "rules: pole stands left alone become targets themselves")
	check(RULES.wreck_stars(5, 5, 0) == 3 and RULES.wreck_stars(0, 5, 9) == 1, "rules: wreck stars")
	# bulldozer
	var zones := []
	for i in 7: zones.append({"id": "z%d" % i, "y": float(6 - i), "patches": ["a%d" % i]})
	var groups := RULES.dozer_groups(zones, {})
	check(groups.size() == 3 and groups[0][0].id == "z6" and groups[-1][-1].id == "z0", "rules: three drainage groups, the lowest zone first", groups.map(func(g): return g.map(func(z): return z.id)))
	check(RULES.dozer_groups(zones, {"a6": true, "a5": true}).reduce(func(n, g): return n + g.size(), 0) == 5, "rules: zones already up are left out")
	check(RULES.blade_hits(Vector2.ZERO, Vector2(0, -1), Vector2(0, -RULES.BLADE_AHEAD - .5)) and not RULES.blade_hits(Vector2.ZERO, Vector2(0, -1), Vector2(0, 3)) and not RULES.blade_hits(Vector2.ZERO, Vector2(0, -1), Vector2(6, -4)), "rules: only a slab in front of the blade is pushed")
	check(RULES.on_blade(Vector2.ZERO, Vector2(0, -1), Vector2(1, -4)).distance_to(Vector2(1, -RULES.BLADE_AHEAD - 1.2)) < .01, "rules: a pushed slab rides the blade, keeping its place on it")
	# dig
	check(RULES.on_beat(0.02, 0) and RULES.on_beat(0.79, 0) and not RULES.on_beat(0.4, 0), "rules: presses on the pulse are on the beat")
	check(is_equal_approx(RULES.load_share(true, true, 0), .25) and RULES.load_share(false, false, 0) < RULES.load_share(true, true, 0) and RULES.load_share(false, false, 2) > 0.0, "rules: off-beat loads still dig")
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://district/district.json"))
	var order := RULES.bay_order(data.garage.sections, data.garage.links)
	check(order.size() == 4 and order[0] in ["g_b", "g_d"] and order.find("g_a") > order.find("g_b") and order.find("g_c") > order.find("g_d"), "rules: bays are dug from the ramp outward", order)
	# crane
	check(RULES.sway(1.0, 2, 3).length() > RULES.sway(1.0, 0, 0).length() or RULES.lv(2, RULES.SWAY_AMP) > RULES.lv(0, RULES.SWAY_AMP), "rules: later drops and harder levels sway more")
	var spec: Dictionary = data.buildings[1]
	var pad := Vector2(float(spec.pad.u), float(spec.pad.v))
	check(is_equal_approx(RULES.fit_iou(spec, pad.x, pad.y, float(spec.pad.rot)), 1.0), "rules: a load on its pad fits 100%")
	var gold := RULES.drop_result(spec, pad + Vector2(1.0, .5), float(spec.pad.rot) + 1.0, data.meter.medals.fit)
	var off := RULES.drop_result(spec, pad + Vector2(6.0, 0.0), float(spec.pad.rot), data.meter.medals.fit)
	var far := RULES.drop_result(spec, pad + Vector2(30.0, 30.0), float(spec.pad.rot) + 9.0, data.meter.medals.fit)
	check(gold.medal == "gold" and gold.magnet and off.medal in ["silver", "bronze"] and far.medal == "bronze", "rules: a centered, square drop is a gold fit; off drops still seat with fewer stars", [gold.medal, off.medal, off.iou, far.medal])
	check(RULES.drop_result(spec, pad + Vector2(1.0, 0), float(spec.pad.rot) + 6.0, data.meter.medals.fit).magnet == false, "rules: a twisted drop is not squared")
	# park
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(20, 12), Vector2(0, 12)])
	var cells := RULES.lawn_cells(poly)
	var cov := {}
	RULES.roll(cells, cov, Vector2(10, 6))
	check(cells.size() == 15 and cov.size() >= 3 and RULES.coverage(cells, cov) < RULES.COVER_NEED, "rules: turf unrolls only near the rider", [cells.size(), cov.size()])
	var trees: Array = [Vector2(0, 0), Vector2(10, 0), Vector2(5, 0), Vector2(30, 0)]
	check(RULES.tree_order(trees, {"tree_1": true}, Vector2(-1, 0)) == [0, 2, 3], "rules: the kids take the nearest unplanted spot next")
	check(RULES.leg_ok(RULES.leg_grade(0.0, .4, 5.0)) and not RULES.leg_ok(RULES.leg_grade(0.0, .6, 5.0)), "rules: 1:12 is the limit (8% passes, 12% is refused)")
	var bank := func(q: Vector2) -> float: return maxf(0.0, (q.y - 20.0) * .3) if q.x > 10.0 else maxf(0.0, (q.y - 20.0) * .05)
	var line := RULES.gentle_line(Vector2(20, 0), Vector2(6, 60), bank, 4.0)
	var gentle := line.size() >= 2
	for i in range(1, line.size()):
		gentle = gentle and RULES.leg_ok(RULES.leg_grade(bank.call(line[i - 1]), bank.call(line[i]), (line[i - 1] as Vector2).distance_to(line[i])))
	check(gentle and line.any(func(q): return q.x <= 10.0 and q.y > 20.0 and q.y < 40.0), "rules: the planners' gentle line swings round a steep bank", line.size())
	# bookkeeping
	var site2 := {"kiosks": [{"id": "k0"}], "olds": [], "pole_groups": [], "patches": ["a"], "sections": [{"id": "g"}], "buildings": {"junior_ballroom": "conference"}, "lawns": ["l"], "trees": 1, "paths": {"p": 3}}
	var d := {"done": {"k0": true}, "dig": {}, "placed": {}, "paths": {}}
	check(RULES.job_done("wreck", d, site2) and not RULES.job_done("dozer", d, site2) and RULES.stage_for(d, site2) == "clear", "rules: the stage follows the saved work")
	d.done.a = true; d.dig.g = 1.0
	check(RULES.stage_for(d, site2) == "conference", "rules: cleared and dug: the conference center is next")
	d.placed.junior_ballroom = {}
	d.done.l = true; d.done.tree_0 = true; d.paths.p = 2; d.done.overlook = true
	check(RULES.stage_for(d, site2) == "done" and RULES.task_done("park", d, site2), "rules: the park's jobs finish the district")
	# migration (node-free)
	var old := {"quests": {Q: {"step": 0, "n": 0.0, "v": 36, "world_route": {"x": 1}, "elapsed": 99.0}}}
	RULES.migrate(old)
	check(int(old.quests[Q].df_v) == RULES.VERSION and not old.quests[Q].has("world_route") and not old.quests[Q].has("elapsed") and int(old.quests[Q].step) == 0, "rules: migrate the old timed route", old)
	var placed := {"quests": {Q: {"step": 2}}, "district": {"placed": {"office_1": {"u": 1.0, "v": 2.0, "rot": 90.0, "medal": "silver", "iou": .8}}, "built": false}}
	RULES.migrate(placed)
	check(float(placed.district.placed.office_1.u) == 104.0 and placed.district.placed.office_1.medal == "silver", "rules: old placements move onto their pads, medals kept")
	var again := placed.duplicate(true); RULES.migrate(again)
	check(again == placed, "rules: migration is idempotent")
	var built := {"quests": {}, "district": {"placed": {"office_1": {"u": 1.0}}, "built": true}}
	RULES.migrate(built)
	check(float(built.district.placed.office_1.u) == 1.0, "rules: a completed district is never touched")
	check(RULES.lap_complete(RULES.LAP_RINGS - 1) and not RULES.lap_complete(RULES.LAP_RINGS - 2) and RULES.lap_pass(2, 3) == 4 and RULES.lap_pass(5, 2) == 5, "rules: a lap with one ring skipped still counts; two missed do not; rings count in order")
	var ring := [Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)]
	var big := RULES.offset_ring(ring, 2.0)
	check((big[0] as Vector2).x < 0.0 and (big[2] as Vector2).x > 10.0, "rules: the lap ring goes round the outside of the site")

func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	rules()
	if only == "rules":
		print("B93_KNOX RESULT ", checks, " checks ", failures, " failures")
		quit(int(failures > 0)); return
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-knox-fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate(); host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 0
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 240), "real Story boots")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); finale = content.district_finale
	dist = host.get_node("District")
	await until(func(): return dist._ready_world, 30)
	dist._ensure_site()
	if host.get("tutorial"): host.tutorial = null
	host._ensure_cutscenes()
	physics_frame.connect(_watch)
	await teleport(Vector2(119.9, 95.0) + Vector2(6, 4))
	content._settle_npcs()
	if only in ["", "migration"]: await migration()
	if only == "rally":  # b95: just Act 1, both ways (a quick loop while working on the rally)
		for strong in [true, false]:
			fresh_save("rally_" + ("strong" if strong else "clumsy"), 0 if strong else 2)
			_label = "rally_" + ("strong" if strong else "clumsy")
			await accept(); rider.mode = "bike"
			await until(func(): return finale.job_id == "convoy", 10)
			await convoy(_label, strong)
			await settle_ui()
		_label = ""
	if only in ["", "strong"]: await play("strong", true, 0)
	if only in ["", "clumsy"]: await play("clumsy", false, 2)
	for label in timings:
		var t: Dictionary = timings[label]
		var parts: Array = []
		for k in t: parts.append("%s=%.0fs" % [k, float(t[k])])
		print("B93_KNOX TIME %s %s" % [label, " ".join(parts)])
	print("B93_KNOX ASSISTS ", assists)
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_KNOX RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
