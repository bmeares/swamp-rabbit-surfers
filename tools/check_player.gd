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
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
