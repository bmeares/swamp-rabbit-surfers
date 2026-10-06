extends SceneTree
# b36 helper (trail / road crossings): a scripted bike ride across trail x road crossings with the real player physics.
# For each sampled crossing (tools/check_b36_crossings.gd find_sites: "cross" sites first, then "touch"), the rider is
# placed on the trail 30 m before it (set-up teleport only), faces along the trail, and rides through to 30 m past it
# driven only through the Input actions (move_forward, left / right steering toward a point 4 m ahead on the trail line),
# like a person holding W. Measured per crossing, within 12 m of it:
#   vy_spike  max change of the body's vertical velocity between physics frames (m/s; a kerb / step / ledge is > 0.6)
#   air       physics frames off the floor (a ledge launch or a drop)
#   curb      curb-step events (player._move_with_curb_step raised the body: _step_smooth jumped down)
#   lift_pop  max change of the visual's ride height (ground_lift + _step_smooth) between frames (m; > 0.03 reads as a pop)
#   stall     the bike lost over half its cruising speed with W held (caught on something)
# Prints CROSS_RIDE per crossing and CROSS_RIDE_SUMMARY. A bump = vy_spike > 0.6 or air > 2 or curb > 0 or stall.
# Run (headless):
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s res://../tools/playtest_b36_crossings.gd \
#       [-- --n=16] [--json=/abs/out.json]
var host: Node
var p: CharacterBody3D
var w: Node
var C: GDScript

func _initialize(): call_deferred("run")

func steer_to(target: Vector2, gain := 2.5) -> float:
	var here := Vector2(p.global_position.x, p.global_position.z)
	var d := target - here
	if d.length() < 0.05: return 0.0
	var want := atan2(-d.x, -d.y)
	var err := wrapf(want - p.rotation.y, -PI, PI)
	var s := clampf(err * gain, -1.0, 1.0)
	Input.action_release("move_left"); Input.action_release("move_right")
	if s > 0.02: Input.action_press("move_left", s)
	elif s < -0.02: Input.action_press("move_right", -s)
	return err

func release_all():
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint"]: Input.action_release(a)

func ride(s: Dictionary, line: PackedVector2Array) -> Dictionary:
	var s0 := float(s.s) - 30.0
	var s1 := float(s.s) + 30.0
	var total := 0.0
	for i in line.size() - 1: total += line[i].distance_to(line[i + 1])
	s0 = maxf(s0, 0.5)
	s1 = minf(s1, total - 0.5)
	var start = C.line_at(line, s0)
	if start == null: return {"skip": "line"}
	var st: Vector2 = start[0]
	var dir: Vector2 = start[1]
	release_all()
	await host.teleport(host.ground(st) + Vector3.UP * 0.3)
	p.set_physics_process(true)
	p.mode = "bike"
	p.rotation.y = atan2(-dir.x, -dir.y)
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	for i in 40: await physics_frame
	p.rotation.y = atan2(-dir.x, -dir.y)
	var at: Vector2 = s.at
	var r := {"vy_spike": 0.0, "air": 0, "curb": 0, "lift_pop": 0.0, "stall": false, "min_speed": INF, "cruise": 0.0, "reached": false, "max_dev": 0.0}
	var prev_vy := NAN
	var prev_lift := NAN
	var prev_step := 0.0
	var cur_s := s0
	var frames := 0
	while frames < 60 * 40:
		frames += 1
		var here := Vector2(p.global_position.x, p.global_position.z)
		# progress: the nearest arclength near cur_s
		var best := [INF, cur_s]
		var k := -2.0
		while k <= 6.0:
			var q = C.line_at(line, cur_s + k)
			if q != null and (q[0] as Vector2).distance_to(here) < best[0]: best = [(q[0] as Vector2).distance_to(here), cur_s + k]
			k += 0.5
		cur_s = best[1]
		if cur_s >= s1 - 1.0:
			r.reached = true
			break
		var aim = C.line_at(line, minf(cur_s + 4.0, s1))
		if aim == null: break
		steer_to(aim[0])
		Input.action_press("move_forward", 1.0)
		await physics_frame
		var near := here.distance_to(at) < 12.0
		var vy := p.velocity.y
		var lift: float = p.ground_lift + p._step_smooth
		if near:
			r.max_dev = maxf(r.max_dev, best[0])
			if not is_nan(prev_vy): r.vy_spike = maxf(r.vy_spike, absf(vy - prev_vy))
			if not p.is_on_floor(): r.air += 1
			if p._step_smooth < prev_step - 0.02: r.curb += 1
			if not is_nan(prev_lift): r.lift_pop = maxf(r.lift_pop, absf(lift - prev_lift))
			r.min_speed = minf(r.min_speed, absf(p.speed))
		elif here.distance_to(at) > 14.0 and cur_s < float(s.s):
			r.cruise = maxf(r.cruise, absf(p.speed))
		prev_vy = vy
		prev_lift = lift
		prev_step = p._step_smooth
	release_all()
	r.stall = r.cruise > 2.0 and r.min_speed < r.cruise * 0.5
	r.vy_spike = snappedf(r.vy_spike, 0.01)
	r.lift_pop = snappedf(r.lift_pop, 0.001)
	r.min_speed = snappedf(r.min_speed, 0.1)
	r.cruise = snappedf(r.cruise, 0.1)
	r.max_dev = snappedf(r.max_dev, 0.1)
	r.bump = r.vy_spike > 0.6 or r.air > 2 or r.curb > 0 or r.stall
	return r

func run():
	C = load(get_script().resource_path.get_base_dir().path_join("check_b36_crossings.gd"))
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	host.SAVE = "user://b36_crossings_playtest.json"
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	host.content.zones_enabled = false
	host.env.load_state({"season": "fall", "hour": 12.0, "frozen": true})
	host.save.owned = ["bike"]
	p = host.me()
	w = host.get_node("World")
	var lines: Array = C.trail_lines()
	var sites: Array = C.find_sites(w, lines).filter(func(s): return s.kind != "walk_end" and s.skip == "")
	sites.sort_custom(func(a, b): return (0 if a.kind == "cross" else 1) < (0 if b.kind == "cross" else 1))
	var n := int(C.arg("n", "16"))
	# spread the sample over the trail: every k-th crossing
	var cross := sites.filter(func(s): return s.kind == "cross")
	var pick := []
	var step := maxf(1.0, float(cross.size()) / float(mini(n, cross.size())))
	var f := 0.0
	while int(f) < cross.size() and pick.size() < n:
		pick.append(cross[int(f)])
		f += step
	var rows := []
	var bumps := 0
	var stalls := 0
	for s in pick:
		var r: Dictionary = await ride(s, lines[s.li])
		var line := "CROSS_RIDE (%.1f, %.1f) roads=%s reg=%s %s" % [s.at.x, s.at.y, ",".join(PackedStringArray(s.roads)), s.registered, JSON.stringify(r)]
		print(line)
		bumps += int(r.get("bump", false))
		stalls += int(r.get("stall", false))
		rows.append({"at": [s.at.x, s.at.y], "roads": s.roads, "r": r})
	var summary := {"rides": rows.size(), "bumps": bumps, "stalls": stalls, "reached": rows.filter(func(e): return e.r.get("reached", false)).size(),
		"max_vy_spike": rows.reduce(func(m, e): return maxf(m, float(e.r.get("vy_spike", 0.0))), 0.0),
		"max_lift_pop": rows.reduce(func(m, e): return maxf(m, float(e.r.get("lift_pop", 0.0))), 0.0)}
	print("CROSS_RIDE_SUMMARY ", JSON.stringify(summary))
	var jp: String = C.arg("json", "")
	if jp != "":
		var fo := FileAccess.open(jp, FileAccess.WRITE)
		if fo: fo.store_string(JSON.stringify({"summary": summary, "rows": rows}, "\t"))
	quit(0)
