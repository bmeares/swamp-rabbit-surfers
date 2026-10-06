extends SceneTree
# b36 FIXES: a scripted playtest of Knox's timed crew ride ("Round up the opening crew", the q_knox_district step whose
# activity is "timed_route"), driven only through the real controls and physics: Input actions into the player's own
# _drive, no teleports once a run starts. The rider follows the mission guidance route (content/road_guidance.gd, the
# same route the blue arrows show), slows to a stop in each marker, and world_missions._tick_route judges it.
# (The bunting climb stage was dropped from this tool: Knox's chapter is being restructured and the hop arena removed.
# --stage=climb is accepted and skipped.)
# Players are modelled with noise:
#   casual - keyboard W (no sprint), wider heading wobble, eases off early for bends, a few seconds' map glance on most
#            legs, reads each friend's note before setting off, brakes late and sometimes overshoots the marker.
#   keen   - sprints on straights while stamina allows, tight line, brakes into the marker, sets off straight away.
# Both get stuck on street furniture / pedestrians like a person does: back up, swing wide, try again.
# The run is timed by the route's own clock (r.elapsed, which world_missions advances in _process). By default the
# in-memory time limit is lifted so every run finishes and its raw time is reported; the medal is then judged against
# the shipped (or --spec-json) thresholds. --honest-limit keeps the real limit (a slow run fails as in play).
# Run (headless):
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/playtest_b36_knox.gd -- \
#       [--trials=2] [--styles=casual,keen] [--spec-json='{"time_limit":330,"silver_seconds":230,"gold_seconds":185}']
#       [--honest-limit] [--frames=/abs/dir] [--quality=Basic|High]
# Prints one KNOX_PLAYTEST {...} JSON line per run and a KNOX_SUMMARY line.
var host: Node
var p: CharacterBody3D
var wm: Node
var rng := RandomNumberGenerator.new()
var frames_dir := ""
var frame_n := 0
var Q: Dictionary
const KNOX := "q_knox_district"
const CHAIN := ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]

func _initialize(): call_deferred("run")

func arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + name: return "1"
		if a.begins_with("--" + name + "="): return a.split("=", true, 1)[1]
	return fallback

func run():
	var stage := arg("stage", "ride")
	var trials := int(arg("trials", "2"))
	var styles: Array = Array(arg("styles", "casual,keen").split(","))
	frames_dir = arg("frames", "")
	if frames_dir != "": DirAccess.make_dir_recursive_absolute(frames_dir)
	if stage == "climb":
		print("KNOX_PLAYTEST {\"stage\":\"climb\",\"skipped\":\"hop arena removed from Knox's chapter\"}")
		print("KNOX_SUMMARY {}")
		quit(0)
		return
	load("res://world/env.gd").save_quality(arg("quality", "Basic" if frames_dir == "" else "High"))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	host.SAVE = "user://b36_knox_playtest.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	host.content.zones_enabled = false
	host.env.load_state({"season": "fall", "hour": 15.0, "frozen": true})
	p = host.me()
	wm = host.world_missions
	Q = host.content.data.quests
	var step := route_step()
	if step < 0:
		print("KNOX_PLAYTEST {\"stage\":\"ride\",\"skipped\":\"no timed_route step in q_knox_district\"}")
		print("KNOX_SUMMARY {}")
		quit(0)
		return
	var judge: Dictionary = (Q[KNOX].steps[step] as Dictionary).duplicate(true)  # thresholds the medal is judged on
	var over = JSON.parse_string(arg("spec-json", "{}"))
	if over is Dictionary: judge.merge(over, true)
	var spec: Dictionary = Q[KNOX].steps[step]
	if arg("honest-limit", "") == "": spec.time_limit = 9999.0  # in memory only: let every run finish
	else: spec.time_limit = judge.time_limit
	spec.gold_seconds = judge.gold_seconds
	spec.silver_seconds = judge.silver_seconds
	var results := []
	for style in styles:
		for t in trials:
			rng.seed = hash("%s|%d|knox-ride" % [style, t])
			results.append(await ride(style, t, step, judge))
	var sum := {}
	for r in results:
		var s: Dictionary = sum.get_or_add(r.style, {"runs": 0, "done": 0, "times": [], "medals": {}, "stalls": 0})
		s.runs += 1
		s.stalls += int(r.stalls)
		if r.done:
			s.done += 1
			s.times.append(r.time)
			s.medals[r.medal] = int(s.medals.get(r.medal, 0)) + 1
	print("KNOX_SUMMARY ", JSON.stringify({"judge": {"time_limit": judge.time_limit, "silver": judge.silver_seconds, "gold": judge.gold_seconds}, "styles": sum}))
	quit(0)

func route_step() -> int:
	var steps: Array = Q.get(KNOX, {}).get("steps", [])
	for i in steps.size():
		if steps[i].get("activity", "") == "timed_route": return i
	return -1

# --------------------------------------------------------------------------------------------------- helpers

func prepare(step: int):
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	host.save.done = CHAIN.duplicate()
	host.save.story_completed = CHAIN.duplicate()
	host.save.owned = ["bike"]
	host.econ[1] = host.save
	host.content._repaired = {}
	host.content.start_quest(KNOX)
	for i in step: host.content.advance(KNOX)
	var ov = host.content.victory()
	ov.queue.clear()
	if ov.active(): ov.dismiss()
	host.lifestyle.director.queue.clear()
	if host.lifestyle.panel: host.lifestyle.close_panel()
	host.content.close_talk()

func release_all():
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint"]: Input.action_release(a)

func steer_to(target: Vector2, gain := 2.5) -> float:  # heading error (rad); presses left / right like a stick
	var here := Vector2(p.global_position.x, p.global_position.z)
	var d := target - here
	if d.length() < 0.05: return 0.0
	var want := atan2(-d.x, -d.y)  # player forward is -Z: yaw 0 faces -Z; steer left (+) turns rotation.y up
	var err := wrapf(want - p.rotation.y, -PI, PI)
	var s := clampf(err * gain, -1.0, 1.0)
	Input.action_release("move_left"); Input.action_release("move_right")
	if s > 0.02: Input.action_press("move_left", s)
	elif s < -0.02: Input.action_press("move_right", -s)
	return err

func tick() -> void:
	await physics_frame
	if frames_dir != "" and Engine.get_physics_frames() % 4 == 0:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(frames_dir.path_join("f%05d.jpg" % frame_n), 0.85)
		frame_n += 1

func medal(sp: Dictionary, t: float) -> String:
	if t > float(sp.get("time_limit", 300.0)): return "fail"
	if t <= float(sp.get("gold_seconds", 0.0)): return "gold"
	if t <= float(sp.get("silver_seconds", 0.0)): return "silver"
	return "bronze"

# The smallest turn (rad; Vector2.rotated in x,z: + = to the right) off `dir` whose 0.45 m sphere sweeps `ahead` metres at hip height without hitting
# anything (the rider's own body excluded); 0 if straight on is clear or nothing nearby is.
func clear_heading(dir: Vector2, ahead: float) -> float:
	if dir.length() < 0.1: return 0.0
	var space := p.get_world_3d().direct_space_state
	var sh := SphereShape3D.new(); sh.radius = 0.45
	var qp := PhysicsShapeQueryParameters3D.new(); qp.shape = sh
	qp.exclude = [p.get_rid()]
	qp.transform = Transform3D(Basis(), p.global_position + Vector3.UP * 0.9)
	var best := 0.0
	var best_free := -1.0
	for k in [0.0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8, 1.15, -1.15, 1.5, -1.5]:
		var d := dir.normalized().rotated(k) * ahead
		qp.motion = Vector3(d.x, 0.0, d.y)
		var f: float = space.cast_motion(qp)[0]
		if f >= 0.999: return k
		if f > best_free + 0.05: best_free = f; best = k
	return best

# --------------------------------------------------------------------------------------------------- the crew ride

func ride(style: String, trial: int, step: int, judge: Dictionary) -> Dictionary:
	var casual := style == "casual"
	prepare(step)
	var sp: Dictionary = Q[KNOX].steps[step]
	var start: Vector3 = host.content.place(sp.place)
	await host.teleport(start)  # set-up only: the run itself is driven
	for i in 30: await physics_frame
	p.mode = "bike"
	p.stamina = 1.0
	var at := p.global_position
	host.save.quests[KNOX][wm.ROUTE_KEY] = {"step": step, "index": 0, "distance": 0.0, "elapsed": 0.0, "dwell": 0.0, "recovering": false, "last_position": [at.x, at.y, at.z]}
	wm._last_route = ""
	var road = load("res://content/road_guidance.gd").new()
	var hz := float(Engine.physics_ticks_per_second)
	var dt := 1.0 / hz
	var game_t := 0.0
	var max_t := 900.0
	var last_index := 0
	var legs := []                  # route-clock seconds at each stop
	var aim_noise := 0.0
	var noise_t := 0.0
	var hist: Array[Vector2] = []   # positions over the last second (stall check)
	var stalls := 0
	var reverse := 0.0
	var detour := 0.0
	var detour_side := 1.0
	var detour_mag := 0.8
	var pause := rng.randf_range(1.0, 2.5) if casual else rng.randf_range(0.2, 0.5)  # reading the brief / setting off
	var glance_at := rng.randf_range(0.25, 0.75)  # casual: the fraction of a leg where they check the map
	var glanced := false
	var leg_len := 1.0
	var brake_at := 0.0
	var paused_total := 0.0
	var max_speed := 0.0
	var r: Dictionary = {}
	var rec: Dictionary = {}
	var look_t := 0.0
	var avoid := 0.0
	var key := "%s:%d" % [KNOX, step]
	# off the route and boxed in (e.g. dropped off the Falls Park tier's 1.7 m edge, with the guidance aiming back up
	# it): a person turns round and rides back the way they came, or heads on along the route instead
	var crumbs: Array = []          # [game_t, xz] every second
	var stall_spots: Array = []     # [game_t, xz] of recent stalls
	var recover_t := 0.0
	var recover_aim := Vector2.INF
	var clusters := 0
	while game_t < max_t:
		var qs: Dictionary = host.save.quests.get(KNOX, {})
		if int(qs.get("step", 0)) != step or not qs.has(wm.ROUTE_KEY): break
		r = qs[wm.ROUTE_KEY]
		var idx := int(r.index)
		var here := Vector2(p.global_position.x, p.global_position.z)
		var dest: Vector3 = host.content.place(sp.checkpoints[mini(idx, sp.checkpoints.size() - 1)].place)
		var goal := Vector2(dest.x, dest.z)
		if idx != last_index or legs.is_empty() and game_t == 0.0:
			if idx != last_index:
				legs.append(snappedf(float(r.elapsed), 0.1))
				pause = rng.randf_range(1.5, 3.5) if casual else rng.randf_range(0.2, 0.6)  # the friend's note
			last_index = idx
			leg_len = maxf(1.0, here.distance_to(goal))
			glanced = false
			glance_at = rng.randf_range(0.25, 0.75)
			var rad := float(sp.checkpoints[mini(idx, sp.checkpoints.size() - 1)].radius)
			brake_at = rad - (rng.randf_range(4.0, 7.5) if casual else rng.randf_range(2.0, 3.5))  # marker centre zone
		var dist := here.distance_to(goal)
		max_speed = maxf(max_speed, absf(p.speed))
		var aim: Vector2 = road.update(here, goal, dt)
		if crumbs.is_empty() or game_t - float(crumbs[-1][0]) >= 1.0:
			crumbs.append([game_t, here])
			if crumbs.size() > 60: crumbs.pop_front()
		if recover_t > 0.0:
			recover_t -= dt
			if here.distance_to(recover_aim) < 3.0: recover_t = 0.0
			else: aim = recover_aim
		noise_t -= dt
		if noise_t <= 0.0:
			noise_t = rng.randf_range(1.0, 2.0)
			aim_noise = rng.randf_range(-0.12, 0.12) if casual else rng.randf_range(-0.04, 0.04)
		if casual and not glanced and dist > 30.0 and 1.0 - dist / leg_len > glance_at and rng.randf() < 0.75:
			glanced = true
			pause = rng.randf_range(2.0, 4.5)  # stops to check the map
		elif casual and not glanced and 1.0 - dist / leg_len > glance_at:
			glanced = true
		hist.append(here)
		if hist.size() > int(hz): hist.pop_front()
		var rot := (aim - here).rotated(aim_noise) + here
		Input.action_release("move_forward"); Input.action_release("move_back"); Input.action_release("sprint")
		if pause > 0.0:
			pause -= dt
			paused_total += dt
			Input.action_release("move_left"); Input.action_release("move_right")
			if p.speed > 0.5: Input.action_press("move_back", 0.7)
			hist.clear()
		elif reverse > 0.0:  # backed into something: roll back, turned away from the side we'll swing out to
			reverse -= dt
			Input.action_press("move_back")
			var away := (rot - here).rotated(detour_side * detour_mag)
			steer_to(here - away, 2.0)
			hist.clear()
		elif dist < brake_at:  # in the marker: ease to a stop and hold still
			Input.action_release("move_left"); Input.action_release("move_right")
			if p.speed > 0.8: Input.action_press("move_back", 1.0 if not casual else 0.7)
			hist.clear()
		else:
			var tgt := rot
			look_t -= dt
			if look_t <= 0.0:  # a rider sees the bollard / bench / tree ahead and picks a gap toward the aim
				look_t = 0.2 if casual else 0.12
				avoid = clear_heading(rot - here, 3.5 if casual else 4.5)
			if avoid != 0.0: tgt = here + (rot - here).normalized().rotated(avoid) * 8.0
			if detour > 0.0:
				detour -= dt
				tgt = here + (rot - here).normalized().rotated(detour_side * detour_mag) * 10.0
			var err := steer_to(tgt)
			var bend := absf(err) > (0.6 if casual else 0.9)
			var near := dist < (25.0 if casual else 16.0)
			# keyboard rider: W held, let off for a sharp bend; a casual rider also coasts in to the marker
			var thr := 1.0
			if bend: thr = (0.0 if absf(p.speed) > 3.0 else 0.4) if casual else 0.5  # a bike only turns while rolling: pedal gently from a stand
			elif near and dist < brake_at + 8.0: thr = 0.5 if casual else 0.7
			if thr > 0.0: Input.action_press("move_forward", thr)
			if not casual and not bend and not near and p.stamina > 0.0: Input.action_press("sprint")
			if hist.size() >= int(hz) and hist[0].distance_to(here) < 1.2 and thr > 0.0:
				stalls += 1
				hist.clear()
				stall_spots.append([game_t, here])
				stall_spots = stall_spots.filter(func(e): return game_t - float(e[0]) < 30.0)
				if stall_spots.size() >= 3 and stall_spots.all(func(e): return (e[1] as Vector2).distance_to(here) < 10.0) and recover_t <= 0.0:
					clusters += 1
					stall_spots.clear()
					recover_t = 8.0
					if clusters % 2 == 1:  # back to where we were riding freely ~15 s ago
						recover_aim = here
						for c in crumbs:
							if game_t - float(c[0]) >= 15.0 and (c[1] as Vector2).distance_to(here) > 12.0: recover_aim = c[1]
					else:  # or on along the route, past the point the guidance projects us onto
						recover_aim = road._at(minf(road.progress + 40.0, road.length())) if road.path.size() > 1 else goal
				reverse = rng.randf_range(0.6, 1.0)
				detour = rng.randf_range(1.0, 1.8)
				detour_side = -detour_side if rng.randf() < 0.7 else detour_side
				detour_mag = clampf(0.6 + 0.2 * float(stalls % 4), 0.6, 1.3)
		if Engine.get_physics_frames() % int(hz * 10.0) == 0:
			print("KNOX_RIDE_DBG t=%.0f idx=%d elapsed=%.1f dwell=%.1f dist=%.1f speed=%.1f stam=%.2f pos=%s aim=%s stalls=%d rec=%d" % [game_t, idx, float(r.elapsed), float(r.dwell), dist, p.speed, p.stamina, here.snappedf(0.1), aim.snappedf(0.1), stalls, clusters])
		await tick()
		game_t += dt
	release_all()
	road.shutdown()
	rec = wm.state().get("world_mission_routes", {}).get(key, {})
	var done := int(host.save.quests.get(KNOX, {}).get("step", step)) > step
	var t := float(rec.get("seconds", r.get("elapsed", game_t)))
	if done: legs.append(snappedf(t, 0.1))
	var splits := []
	for i in legs.size(): splits.append(snappedf(float(legs[i]) - (float(legs[i - 1]) if i > 0 else 0.0), 0.1))
	var out := {"stage": "ride", "style": style, "trial": trial, "done": done, "time": snappedf(t, 0.1), "medal": medal(judge, t) if done else "none",
		"game_medal": rec.get("medal", ""), "limit": judge.time_limit, "silver": judge.silver_seconds, "gold": judge.gold_seconds, "stalls": stalls,
		"paused": snappedf(paused_total, 0.1), "max_speed": snappedf(max_speed, 0.1), "legs": legs, "splits": splits, "physics_hz": hz}
	print("KNOX_PLAYTEST ", JSON.stringify(out))
	return out
