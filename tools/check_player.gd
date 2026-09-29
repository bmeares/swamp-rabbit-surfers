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
	var listed: bool = picker.choices.size() == 7 and picker.selected_id() == "walk" and not picker.choices[6].available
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
	picker.selected = 5  # jetpack
	Input.action_release("cycle_mode")
	await physics_frame
	await physics_frame
	var released: bool = p.mode == "jetpack" and not picker.is_open
	p.parked = true
	var blocked: bool = not p.select_vehicle("walk")
	p.parked = false
	print("vehicle picker: seven entries=%s story plane locked=%s quick tap=%s held=%s release=%s parked blocked=%s" % [picker.choices.size() == 7, not picker.choices[6].available, tapped, held, released, blocked])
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
	# Altitude hold: Space released + forward flight keeps the height (< 0.3 m drift over 2 s); Space climbs; jet_down descends.
	for i in 30:
		await physics_frame
	var y_hold0: float = p.global_position.y
	for i in 120:
		await physics_frame
	var drift: float = absf(p.global_position.y - y_hold0)
	var y_climb0: float = p.global_position.y
	Input.action_press("jump")
	for i in 60:
		await physics_frame
	Input.action_release("jump")
	var climbed: float = p.global_position.y - y_climb0
	var y_desc0: float = p.global_position.y
	Input.action_press("jet_down")
	for i in 60:
		await physics_frame
	Input.action_release("jet_down")
	var descended: float = y_desc0 - p.global_position.y
	Input.action_release("move_forward")
	print("jetpack altitude hold: height=%.1f drift=%.2f m over 2 s forward flight, climb=%.1f m, descend=%.1f m" % [y_hold0, drift, climbed, descended])
	bad += int(y_hold0 < 1.0 or drift > 0.3 or climbed < 2.0 or descended < 2.0)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
