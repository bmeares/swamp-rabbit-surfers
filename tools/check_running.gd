extends SceneTree
var failures := 0
func check(ok: bool, label: String):
	print("RUN ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)
func _initialize(): call_deferred("run")
func run():
	var player_script = load("res://player/player.gd")
	var p = player_script.new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	p.set_physics_process(false)
	var sk: Skeleton3D = p.rider_skel
	var ap: AnimationPlayer = p.rider_anim
	var samples := {}
	for clip in ["walk", "run", "sprint"]:
		ap.play("motion/" + clip, 0.0)
		var animation := ap.get_animation("motion/" + clip)
		var baseline := sk.get_bone_global_rest(sk.find_bone("foot.L")).origin.y
		var flight := 0
		var high := 0.0
		var hands := []
		for i in 32:
			ap.seek(float(i) / 32.0 * animation.length, true)
			ap.advance(0.0)
			sk.force_update_all_bone_transforms()
			var a := sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.y - baseline
			var b := sk.get_bone_global_pose(sk.find_bone("foot.R")).origin.y - baseline
			if minf(a, b) > 0.04: flight += 1
			high = maxf(high, maxf(a, b))
			hands.append(sk.get_bone_global_pose(sk.find_bone("hand.L")).origin.z)
		samples[clip] = {"flight": flight, "high": high, "arms": hands.max() - hands.min()}
	check(samples.walk.flight == 0 and samples.run.flight > 0 and samples.sprint.flight > 0, "Running has airborne strides; walking keeps a foot planted: " + str(samples))
	check(samples.run.high > samples.walk.high + 0.15 and samples.run.arms > samples.walk.arms + 0.1, "Running has higher heel recovery and stronger bent-arm swing")
	p.mode = "walk"
	p.speed = 9.0
	p.stamina = 0.0
	p.velocity = Vector3(0, 4, -9)
	Input.action_release("sprint")
	Input.action_press("move_forward")
	p._drive(0.1)
	check(absf(p.speed - 9.0) < .001, "Airborne speed survives sprint release and exhausted stamina")
	Input.action_release("move_forward")
	p._drive(0.1)
	check(absf(p.speed - 8.1) < .001, "Letting go of the stick in the air shortens the jump")
	sk = p.rider_skel
	ap = p.rider_anim
	var actions = load("res://content/actions.gd").new()
	root.add_child(actions)
	for kind in ["book", "laptop", "knit", "cup", "cook"]:
		var item: Array = actions.ITEMS.filter(func(row): return row[3] == kind)[0]
		actions.make_clip(p, item)
		ap.play("activity/pose")
		ap.seek(0.5, true)
		ap.advance(0.0)
		sk.force_update_all_bone_transforms()
		var shoulder: Vector3 = sk.get_bone_global_pose(sk.find_bone("upper_arm.R")).origin
		var wrist: Vector3 = sk.get_bone_global_pose(sk.find_bone("hand.R")).origin
		check(wrist.z < shoulder.z - 0.1, "Activity reaches in front of the rider: " + kind + " " + str(wrist))
	actions.queue_free()
	check(not InputMap.has_action("route_toggle"), "Three Parks route shortcut is removed")
	p.queue_free()
	await process_frame
	quit(1 if failures else 0)
