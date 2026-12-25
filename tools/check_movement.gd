# Movement on flat ground: sprint/walk speed ratio (1.8x, stamina drains), a held jump 1.7..2.1 m,
# a tapped one much lower, the bike's bunny hop a little lower, jetpack climbs on fuel, plane autopilot takes off, lands (<3 m/s down) and a
# steep dive counts as a crash. Exit 0 = pass.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_movement.gd
extends SceneTree

var p: CharacterBody3D

func frames(n: int):
	for i in n:
		await physics_frame

func tap(action: String):
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)

# Max height reached after one jump press, relative to the start.
func jump_height(held := 24) -> float:
	var y0 := p.global_position.y
	var top := y0
	Input.action_press("jump")
	for i in 120:
		await physics_frame
		if i == held: Input.action_release("jump")
		top = maxf(top, p.global_position.y)
	return top - y0

func _initialize():
	var floor := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = WorldBoundaryShape3D.new()
	floor.add_child(s)
	root.add_child(floor)
	p = load("res://player/player.gd").new()
	p.name = "1"
	root.add_child(p)
	await frames(10)
	var bad := 0
	# sprint
	Input.action_press("move_forward")
	await frames(90)
	var walk: float = p.speed
	Input.action_press("sprint")
	await frames(90)
	var run: float = p.speed
	var stam: float = p.stamina
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await frames(60)
	print("walk=%.2f sprint=%.2f ratio=%.2f stamina after 1.5 s sprint=%.2f" % [walk, run, run / walk, stam])
	bad += int(absf(run / walk - 1.8) > 0.05 or stam > 0.9)
	# jump
	var jh := await jump_height()
	var tapped := await jump_height(2)
	p.mode = "bike"
	await frames(5)
	var hop := await jump_height()
	print("jump height=%.2f m tapped=%.2f m bike hop=%.2f m" % [jh, tapped, hop])
	bad += int(jh < 1.7 or jh > 2.1 or tapped > .6 * jh or hop >= jh or hop < 0.1)
	# jetpack
	p.mode = "jetpack"
	await frames(5)
	var y0 := p.global_position.y
	Input.action_press("jump")
	await frames(120)
	Input.action_release("jump")
	var climbed := p.global_position.y - y0
	var burnt: float = p.fuel
	await frames(50)  # climb momentum bleeds off under gravity
	var idle0 := p.global_position.y
	await frames(30)
	var idle_fall := idle0 - p.global_position.y  # no forward, no climb = no hover: gravity applies
	await frames(400)  # falls and lands (refuels)
	var landed: bool = p.is_on_floor()
	await frames(60)
	print("jetpack 2 s thrust climbed=%.1f m fuel=%.2f idle fall=%.1f m landed=%s -> after landing fuel=%.2f" % [climbed, burnt, idle_fall, landed, p.fuel])
	bad += int(climbed < 3.0 or burnt > 0.8 or p.fuel <= burnt or idle_fall < 0.8 or not landed)
	# plane
	p.mode = "plane"
	p.rotation = Vector3.ZERO
	await frames(5)
	var phase := "takeoff"
	var t := 0
	var top := 0.0
	var ground_y := p.global_position.y
	while t < 60 * 120 and phase != "done":
		t += 1
		var alt := p.global_position.y - ground_y
		top = maxf(top, alt)
		var want_pitch := 0.0
		var want_thr := 1.0
		match phase:
			"takeoff":
				want_pitch = 10.0 if p.speed > 26.0 else 0.0
				if alt > 40.0: phase = "descend"
			"descend":
				want_pitch = -4.0
				want_thr = 0.5
				if p.landings > 0: phase = "rollout"
			"rollout":
				want_thr = 0.0
				if p.speed < 1.0: phase = "done"
		_stick(want_pitch, want_thr)
		await physics_frame
	print("plane: phase=%s max alt=%.1f m landings=%d crashes=%d speed=%.1f in %.1f s" % [phase, top, p.landings, p.crashes, p.speed, t / 60.0])
	bad += int(phase != "done" or top < 40.0 or p.landings != 1 or p.crashes != 0)
	# crash: climb out, then dive at -25 deg
	phase = "takeoff"
	t = 0
	while t < 60 * 120 and p.crashes == 0:
		t += 1
		var alt := p.global_position.y - ground_y
		if phase == "takeoff" and alt > 40.0:
			phase = "dive"
		_stick((10.0 if p.speed > 26.0 else 0.0) if phase == "takeoff" else -25.0, 1.0)
		await physics_frame
	print("dive: crashes=%d last vertical speed=%.1f m/s" % [p.crashes, p.last_vy])
	bad += int(p.crashes != 1)
	for a in ["pitch_up", "pitch_down", "throttle_up", "throttle_down"]:
		Input.action_release(a)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)

# Autopilot: proportional pitch toward want (deg), throttle toward want_thr, via the real input actions.
func _stick(want_pitch: float, want_thr: float):
	var e := deg_to_rad(want_pitch) - p.rotation.x
	Input.action_press("pitch_up", clampf(e * 4.0, 0.0, 1.0)) if e > 0.002 else Input.action_release("pitch_up")
	Input.action_press("pitch_down", clampf(-e * 4.0, 0.0, 1.0)) if e < -0.002 else Input.action_release("pitch_down")
	Input.action_press("throttle_up") if p.thr < want_thr - 0.01 else Input.action_release("throttle_up")
	Input.action_press("throttle_down") if p.thr > want_thr + 0.01 or want_thr == 0.0 else Input.action_release("throttle_down")
