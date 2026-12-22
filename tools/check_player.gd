# Spawns a player on flat ground, drives each ground mode forward for 2 s, asserts it moved, reports top speed.
# Run: godot --headless --path game -s ../tools/check_player.gd
extends SceneTree

func _initialize():
	var floor := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = WorldBoundaryShape3D.new()
	floor.add_child(s)
	root.add_child(floor)
	var p: CharacterBody3D = load("res://player/player.gd").new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	var bad := 0
	var axis := Vector3.ZERO
	Input.action_press("move_forward")
	for m in p.MODES:
		if m == "plane":
			continue  # throttle-driven: tools/check_movement.gd flies it
		p.mode = m
		p.speed = 0
		var start := p.global_position
		for i in 120:
			await physics_frame
			if m == "bike" and i >= 60 and axis == Vector3.ZERO:  # >= 1 s of riding
				var k: int = p.veh_skel.find_bone("wheel_rear")
				var q: Quaternion = (p.veh_skel.get_bone_global_pose(k).basis * p.veh_skel.get_bone_global_rest(k).basis.inverse()).get_rotation_quaternion()
				if q.get_angle() > 0.1:
					axis = q.get_axis()
		var d := start.distance_to(p.global_position)
		var glb: bool = p.veh_skel != null or m == "walk"
		print("%-8s moved=%.1fm speed=%.1f anim=%s vehicle_glb=%s rider_glb=%s" % [m, d, p.speed, p.rider_anim.current_animation if p.rider_anim else "-", glb, p.rider_skel != null])
		bad += int(d < 1.0)
	Input.action_release("move_forward")
	print("bike wheel_rear skeleton-space spin axis=%s (want +-X)" % axis.snappedf(0.001))
	bad += int(absf(axis.x) < 0.99)
	# A held selector includes locked rides, while a tap still cycles only through allowed ground modes.
	p.allowed = ["walk", "bike"]
	p.mode = "walk"
	var picker: CanvasLayer = load("res://ui/vehicle_selector.gd").new(p)
	root.add_child(picker)
	await process_frame
	p.selector = picker
	picker.open_selector(p.vehicle_choices())
	# b36: nine rides now (walk, bike, ebike, cargo bike, scooter, skates, trishaw, jetpack, plane); looked up by id
	var ids: Array = picker.choices.map(func(c): return c.id)
	var plane_i: int = ids.find("plane")
	var listed: bool = picker.choices.size() == p.vehicle_choices().size() and picker.choices.size() >= 7 and picker.selected_id() == "walk" and plane_i >= 0 and not picker.choices[plane_i].available
	picker.hide_selector()
	Input.action_press("cycle_mode")
	await physics_frame
	await physics_frame
	Input.action_release("cycle_mode")
	await physics_frame
	await physics_frame
	var tapped: bool = p.mode == "bike"
	p.allowed = ["walk", "bike", "jetpack"]
	Input.action_press("cycle_mode")
	for i in 20:
		await physics_frame
	var held: bool = picker.is_open
	picker.selected = picker.choices.map(func(c): return c.id).find("jetpack")
	var let_go := InputEventAction.new()  # the list chooses at the button's own event (a finger on the glass sends none)
	let_go.action = "cycle_mode"
	Input.parse_input_event(let_go)
	await physics_frame
	await physics_frame
	var released: bool = p.mode == "jetpack" and not picker.is_open
	p.parked = true
	var blocked: bool = not p.select_vehicle("walk")
	p.parked = false
	print("vehicle picker: %d entries=%s story plane locked=%s quick tap=%s held=%s release=%s parked blocked=%s" % [picker.choices.size(), listed, plane_i >= 0 and not picker.choices[plane_i].available, tapped, held, released, blocked])
	bad += int(not listed or not tapped or not held or not released or not blocked)
	# Free play holds full fuel under continuous thrust and strafe moves the rider sideways.
	p.free_play = true
	var plane_requests := [0]
	p.plane_requested.connect(func(): plane_requests[0] += 1)
	var plane_select: bool = p.select_vehicle("plane") and plane_requests[0] == 1 and p.mode == "jetpack"
	p.fuel = 0.3
	var side0 := p.global_position
	Input.action_press("move_right")
	Input.action_press("move_forward")  # lean needs W (a strafe alone no longer pitches the rider)
	Input.action_press("jump")
	for i in 90:
		await physics_frame
	var bank: float = p.visual.rotation.z
	var pitch: float = p.visual.rotation.x
	var strafe: float = p.jet_strafe
	Input.action_release("jump")
	Input.action_release("move_right")
	for i in 5:
		await physics_frame
	var eased: float = p.jet_strafe
	var lateral := Vector2(p.global_position.x - side0.x, p.global_position.z - side0.z).length()
	print("free jetpack: plane request=%s fuel=%.2f lateral flight=%.1f m strafe=%.2f eased=%.2f bank=%.2f pitch=%.2f" % [plane_select, p.fuel, lateral, strafe, eased, bank, pitch])
	bad += int(not plane_select or absf(p.fuel - 0.3) > 0.01 or lateral < 3.0 or strafe < 3.0 or eased <= 0.0 or eased >= strafe or absf(bank) < 0.05 or pitch > -0.12)
	# Jetpack rules (Bennett): forward input holds level flight and pitches; Space (power) climbs without pitching;
	# idle (no forward, no climb) does NOT hover, gravity applies. jet_down is an optional controlled descent.
	for i in 30:
		await physics_frame
	var y_hold0: float = p.global_position.y
	var pitch_fwd: float = p.visual.rotation.x
	for i in 120:
		await physics_frame
	var drift: float = absf(p.global_position.y - y_hold0)
	pitch_fwd = minf(pitch_fwd, p.visual.rotation.x)
	Input.action_release("move_forward")
	var y_climb0: float = p.global_position.y
	Input.action_press("jump")
	for i in 60:
		await physics_frame
	var pitch_climb: float = p.visual.rotation.x
	Input.action_release("jump")
	var climbed: float = p.global_position.y - y_climb0
	for i in 50:  # the climb's momentum bleeds off under gravity (apex ~0.5 s)
		await physics_frame
	var y_idle0: float = p.global_position.y
	for i in 30:
		await physics_frame
	var fell: float = y_idle0 - p.global_position.y
	for i in 240:
		await physics_frame
	var landed: bool = p.is_on_floor()
	print("jetpack: level drift=%.2f m over 2 s forward (pitch %.2f), climb=%.1f m (pitch %.2f), idle fell=%.1f m in 0.5 s, landed=%s" % [drift, pitch_fwd, climbed, pitch_climb, fell, landed])
	bad += int(y_hold0 < 1.0 or drift > 0.3 or pitch_fwd > -0.12 or climbed < 2.0 or absf(pitch_climb) > 0.05 or fell < 0.8 or not landed)
	# Shift descends the jetpack (the sprint action): a climb first, then Shift alone must lose >= 1.5 m in 1 s with no Space,
	# and the jetpack never takes the sprint speed.
	p.fuel = 1.0
	Input.action_press("jump")
	for i in 100:
		await physics_frame
	Input.action_release("jump")
	Input.action_press("sprint")
	Input.action_press("move_forward")
	for i in 20:  # the climb's momentum turns into the descent
		await physics_frame
	var y_shift0: float = p.global_position.y
	var sprint_speed := 0.0
	for i in 60:
		await physics_frame
		sprint_speed = maxf(sprint_speed, absf(p.speed))
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var shift_drop: float = y_shift0 - p.global_position.y
	print("jetpack: Shift held descended %.1f m in 1 s, sprinting=%s max speed %.1f" % [shift_drop, p.sprinting, sprint_speed])
	bad += int(shift_drop < 1.5 or p.sprinting or sprint_speed > p.MODES.jetpack.speed * 1.02)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
