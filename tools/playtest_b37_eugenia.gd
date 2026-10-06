extends SceneTree
# b37: a scripted bike ride over the Eugenia Duke Bridge, both directions, with the real player physics: from 30 m of the
# west approach walk (gis_272_0) over the deck to 30 m of the east approach (gis_19_0), driven only through the Input
# actions (hold W, steer toward a point 4 m ahead on the line). Measured over the whole ride: vy_spike (max change of the
# body's vertical velocity between physics frames), air (frames off the floor), curb (step-smoothing events), lift_pop,
# stall (lost half its cruising speed). PASS = reached the far end, no air, no curb event, no stall, vy_spike <= 0.6.
# Run (headless): XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 \
#   -s res://../tools/playtest_b37_eugenia.gd
const A := Vector2(-79.5, -104.1)
const B := Vector2(-34.9, -88.6)
var host: Node
var p: CharacterBody3D
var w: Node

func _initialize(): call_deferred("run")

func release_all():
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint"]: Input.action_release(a)

func steer_to(target: Vector2) -> void:
	var here := Vector2(p.global_position.x, p.global_position.z)
	var d := target - here
	var want := atan2(-d.x, -d.y)
	var err := wrapf(want - p.rotation.y, -PI, PI)
	var s := clampf(err * 2.5, -1.0, 1.0)
	Input.action_release("move_left"); Input.action_release("move_right")
	if s > 0.02: Input.action_press("move_left", s)
	elif s < -0.02: Input.action_press("move_right", -s)

func at_s(line: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		if acc + l >= s: return line[i].lerp(line[i + 1], (s - acc) / maxf(l, 0.001))
		acc += l
	return line[line.size() - 1]

func ride(line: PackedVector2Array, label: String) -> Dictionary:
	var total := 0.0
	for i in line.size() - 1: total += line[i].distance_to(line[i + 1])
	release_all()
	var st := at_s(line, 0.5)
	var nxt := at_s(line, 3.0)
	await host.teleport(host.ground(st, true) + Vector3.UP * 0.3)
	p.global_position = Vector3(st.x, w.surface_y(st, true) + 0.3, st.y)  # (teleport lands on the S Main deck above the east approach)
	p.set_physics_process(true)
	p.mode = "bike"
	p.rotation.y = atan2(-(nxt - st).x, -(nxt - st).y)
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	for i in 40: await physics_frame
	var r := {"vy_spike": 0.0, "air": 0, "curb": 0, "lift_pop": 0.0, "min_speed": INF, "cruise": 0.0, "reached": false, "max_dev": 0.0, "max_y_jump": 0.0}
	var prev_vy := NAN
	var prev_lift := NAN
	var prev_step := 0.0
	var prev_y := NAN
	var cur_s := 0.5
	var frames := 0
	while frames < 60 * 60:
		frames += 1
		var here := Vector2(p.global_position.x, p.global_position.z)
		var best := [INF, cur_s]
		var k := -1.0
		while k <= 5.0:
			var q := at_s(line, cur_s + k)
			if q.distance_to(here) < best[0]: best = [q.distance_to(here), cur_s + k]
			k += 0.5
		cur_s = best[1]
		if cur_s >= total - 1.0:
			r.reached = true
			break
		steer_to(at_s(line, minf(cur_s + 4.0, total)))
		Input.action_press("move_forward", 1.0)
		await physics_frame
		var vy := p.velocity.y
		var lift: float = p.ground_lift + p._step_smooth
		r.max_dev = maxf(r.max_dev, best[0])
		if not is_nan(prev_vy): r.vy_spike = maxf(r.vy_spike, absf(vy - prev_vy))
		if not p.is_on_floor(): r.air += 1
		if p._step_smooth < prev_step - 0.02: r.curb += 1
		if not is_nan(prev_lift): r.lift_pop = maxf(r.lift_pop, absf(lift - prev_lift))
		if not is_nan(prev_y):
			if absf(p.global_position.y - prev_y) > 0.3: print("EUG_JUMP frame ", frames, " s=", cur_s, " pos=", p.global_position, " prev_y=", prev_y, " mode=", p.mode, " speed=", p.speed)
			r.max_y_jump = maxf(r.max_y_jump, absf(p.global_position.y - prev_y))
		if cur_s > 6.0: r.min_speed = minf(r.min_speed, absf(p.speed))
		r.cruise = maxf(r.cruise, absf(p.speed))
		prev_vy = vy
		prev_lift = lift
		prev_step = p._step_smooth
		prev_y = p.global_position.y
	release_all()
	for k in ["vy_spike", "lift_pop", "max_y_jump"]: r[k] = snappedf(r[k], 0.001)
	r.min_speed = snappedf(r.min_speed, 0.1)
	r.cruise = snappedf(r.cruise, 0.1)
	r.max_dev = snappedf(r.max_dev, 0.1)
	r.stall = r.cruise > 2.0 and r.min_speed < r.cruise * 0.5
	r.pass = r.reached and r.air == 0 and r.curb == 0 and not r.stall and r.vy_spike <= 0.6
	print("EUG_RIDE ", label, " ", JSON.stringify(r))
	return r

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	host.SAVE = "user://b37_eugenia_playtest.json"
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	host.content.zones_enabled = false
	host.env.load_state({"season": "fall", "hour": 12.0, "frozen": true})
	host.save.owned = ["bike"]
	p = host.me()
	w = host.get_node("World")
	var mid := (A + B) * 0.5
	w.stream_focus = mid
	w.stream([mid])
	for i in 400: await process_frame
	var fd: Node = null
	for c in w.get_children():
		if c.get("bench_profiles") != null: fd = c
	var line := PackedVector2Array()
	var tail := PackedVector2Array()
	for pf in fd.bench_profiles:
		var P: PackedVector2Array = pf.P
		if pf.id == "gis_272_0":
			var acc := 0.0
			var pts := []
			for k in range(P.size() - 1, -1, -1):
				if k < P.size() - 1: acc += P[k].distance_to(P[k + 1])
				if acc > 30.0: break
				pts.push_front(P[k])
			line.append_array(PackedVector2Array(pts))
		if pf.id == "gis_19_0":
			var acc := 0.0
			for k in P.size():
				if k > 0: acc += P[k].distance_to(P[k - 1])
				if acc > 30.0: break
				tail.append(P[k])
	line.append(A)
	line.append(B)
	line.append_array(tail)
	var back := PackedVector2Array()
	for i in range(line.size() - 1, -1, -1): back.append(line[i])
	var r1: Dictionary = await ride(line, "west_to_east")
	var r2: Dictionary = await ride(back, "east_to_west")
	print("EUG_RIDE_SUMMARY pass=", r1.pass and r2.pass)
	quit(0)
