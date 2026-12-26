extends SceneTree
# b40 FEEL checks (docs/CHECKPOINT-b40-feel.md) on a bare test floor (no world): coyote jump off a ledge, a buffered
# jump just before landing, bike lean into a turn, landing squash, the sprint FOV kick and speed lines, Settings >
# Reduce motion turning those off, and toggle sprint.
# tools/run_check.sh --fps game/player/tests/check_b40_feel.gd
var p: CharacterBody3D
var fails := 0

func check(ok: bool, label: String):
	print("B40F ", "PASS " if ok else "FAIL ", label)
	fails += int(not ok)

func frames(n: int):
	for i in n: await physics_frame

func box(size: Vector3, at: Vector3):
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = size
	b.add_child(s)
	b.position = at
	root.add_child(b)

func release_all():
	for a in ["move_forward", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)

func place(at: Vector3, mode := "walk"):
	release_all()
	p.mode = mode
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.rotation = Vector3.ZERO
	p.global_position = at
	await frames(20)

func _initialize(): call_deferred("run")

func run():
	var FEEL = load("res://player/feel_prefs.gd")
	FEEL.set_reduce_motion(false)
	FEEL.set_sprint_toggle(false)
	box(Vector3(400, 1, 400), Vector3(0, -3.5, 0))      # ground, top y = -3
	box(Vector3(10, 1, 10), Vector3(0, -0.5, 0))        # ledge, top y = 0, edge at z = -5
	p = load("res://player/player.gd").new()
	p.name = "1"
	root.add_child(p)
	await frames(10)

	# coyote: walk off the ledge, press Jump 3 frames (50 ms) after leaving it
	await place(Vector3(0, 0.05, -3.5))
	Input.action_press("move_forward")
	var left := false
	for i in 120:
		await physics_frame
		if not p.grounded():
			left = true
			break
	await frames(3)
	Input.action_press("jump")
	await frames(20)  # Hold for a full-height jump. A tap cuts the ascent short.
	Input.action_release("jump")
	var top := p.global_position.y
	for i in 40:
		await physics_frame
		top = maxf(top, p.global_position.y)
	check(left and top > 0.8, "coyote: Jump 50 ms after walking off the ledge still jumps (apex %.2f m over the ledge)" % top)
	release_all()

	# jump buffer: dropped from 2.5 m, Jump pressed ~0.1 s before touchdown jumps again on landing
	await place(Vector3(0, -0.5 + 2.0, 40))
	var pressed := false
	var landed_t := -1
	top = -99.0
	for i in 180:
		await physics_frame
		if not pressed and not p.grounded() and p.velocity.y < 0.0 and p.global_position.y < -3.0 + 0.55:
			Input.action_press("jump")
			pressed = true
		elif landed_t >= 0 and i == landed_t + 20:
			Input.action_release("jump")
		if pressed and landed_t < 0 and p.grounded():
			landed_t = i
		if landed_t >= 0:
			top = maxf(top, p.global_position.y)
	check(pressed and top > -3.0 + 1.0, "buffer: Jump pressed just before landing jumps on touchdown (rose %.2f m)" % (top + 3.0))
	release_all()

	# lean: bike, full throttle + steer left
	await place(Vector3(0, -2.95, 60), "bike")
	Input.action_press("move_forward")
	await frames(90)
	Input.action_press("move_left")
	var max_lean := 0.0
	for i in 60:
		await physics_frame
		max_lean = maxf(max_lean, p.visual.rotation.z)
	check(rad_to_deg(max_lean) > 6.0 and rad_to_deg(max_lean) <= float(p.LEAN_MAX.bike) + 0.5, "lean: the bike leans into a left turn (%.1f deg, cap %.0f)" % [rad_to_deg(max_lean), p.LEAN_MAX.bike])
	Input.action_release("move_left")
	await frames(90)
	check(absf(p.visual.rotation.z) < 0.03, "lean: upright again on a straight (%.2f deg)" % rad_to_deg(p.visual.rotation.z))
	release_all()

	# squash: dropped from 5 m on foot
	await place(Vector3(0, 2.0, 80))
	var min_y := 1.0
	var impact := [0.0]
	p.landed.connect(func(v): impact[0] = v)
	for i in 120:
		await physics_frame
		min_y = minf(min_y, p.visual.scale.y)
	check(min_y < 0.95 and min_y > 0.84, "squash: a 5 m drop squashes the rider (scale.y %.3f, impact %.1f m/s)" % [min_y, impact[0]])
	check(p.visual.scale.is_equal_approx(Vector3.ONE), "squash: springs back to 1")

	# sprint FOV kick + speed lines
	await place(Vector3(0, -2.95, 100))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var fov_max := 0.0
	var lines := 0.0
	for i in 120:
		await physics_frame
		fov_max = maxf(fov_max, p.cam_fov)
		lines = maxf(lines, p.speed_lines)
	check(fov_max > p.CAM_FOV + p.FOV_KICK - 1.0 and fov_max <= p.CAM_FOV + p.FOV_KICK + 0.1, "fov: sprinting widens the view %.1f -> %.1f deg" % [p.CAM_FOV, fov_max])
	check(lines > 0.3, "speed lines appear at sprint speed (%.2f)" % lines)
	Input.action_release("sprint")
	await frames(150)
	check(absf(p.cam_fov - p.CAM_FOV) < 0.3 and p.speed_lines == 0.0, "fov/lines ease back after the sprint (%.2f deg, %.2f)" % [p.cam_fov, p.speed_lines])
	release_all()

	# reduce motion
	FEEL.set_reduce_motion(true)
	await place(Vector3(0, -2.95, 140))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	fov_max = 0.0
	lines = 0.0
	for i in 120:
		await physics_frame
		fov_max = maxf(fov_max, p.cam_fov)
		lines = maxf(lines, p.speed_lines)
	check(fov_max < p.CAM_FOV + 0.05 and lines == 0.0, "reduce motion: no FOV kick (%.2f) and no speed lines" % fov_max)
	release_all()
	await place(Vector3(0, 2.0, 160))
	min_y = 1.0
	for i in 120:
		await physics_frame
		min_y = minf(min_y, p.visual.scale.y)
	check(min_y > 0.999, "reduce motion: no landing squash")
	FEEL.set_reduce_motion(false)

	# toggle sprint
	FEEL.set_sprint_toggle(true)
	await place(Vector3(0, -2.95, 180))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(2)
	Input.action_release("sprint")
	await frames(30)
	var on: bool = p.sprinting
	Input.action_press("sprint")
	await frames(2)
	Input.action_release("sprint")
	await frames(10)
	check(on and not p.sprinting, "toggle sprint: one tap sprints without holding, the next tap stops")
	Input.action_press("sprint")
	await frames(2)
	Input.action_release("sprint")
	await frames(10)
	Input.action_release("move_forward")
	await frames(40)
	check(not p.sprinting and not p._sprint_latch, "toggle sprint: letting go of forward ends it")
	FEEL.set_sprint_toggle(false)
	release_all()

	print("B40F done fails=%d" % fails)
	quit(1 if fails else 0)
