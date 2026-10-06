# Isolated imported rigs only; run with fresh XDG_DATA_HOME and --headless --path game.
extends SceneTree
const MOTION = preload("res://player/locomotion.gd")
var failures: Array[String] = []
var max_slip := 0.0
var max_length_error := 0.0
var max_lod_error := 0.0
var pose_samples := 0
var references := {}

func check(ok: bool, message: String):
	if not ok and message not in failures:
		failures.append(message)
		push_error(message)

func _initialize(): call_deferred("run")

func pose_at(animator: AnimationPlayer, skeleton: Skeleton3D, clip: String, time: float) -> Array[Transform3D]:
	animator.play("motion/" + clip, 0)
	animator.seek(time, true)
	animator.advance(0)
	skeleton.force_update_all_bone_transforms()
	var poses: Array[Transform3D] = []
	for bone in skeleton.get_bone_count(): poses.append(skeleton.get_bone_global_pose(bone))
	return poses

func inspect_rig(name: String):
	var rig: Node3D = load("res://assets/v2/rider/" + name + ".glb").instantiate()
	root.add_child(rig)
	var skeleton: Skeleton3D = rig.find_children("*", "Skeleton3D", true, false)[0]
	var animator: AnimationPlayer = rig.find_children("*", "AnimationPlayer", true, false)[0]
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	MOTION.install(animator, skeleton)
	var rest: Array[Transform3D] = []
	for bone in skeleton.get_bone_count(): rest.append(skeleton.get_bone_global_rest(bone))
	for clip in ["walk", "run", "sprint", "fall", "land"]:
		var animation: Animation = animator.get_animation("motion/" + clip)
		check(animation != null, name + ": installed " + clip)
		for step in 129:
			var time: float = animation.length * float(step) / 128
			var poses := pose_at(animator, skeleton, clip, time)
			pose_samples += 1
			for bone in skeleton.get_bone_count():
				var pose := poses[bone]
				check(pose.is_finite() and absf(pose.basis.determinant()-1) < .001, name + ": finite rigid transform " + clip + "/" + skeleton.get_bone_name(bone))
				var parent := skeleton.get_bone_parent(bone)
				if parent >= 0:
					var expected: float = rest[bone].origin.distance_to(rest[parent].origin)
					var measured: float = pose.origin.distance_to(poses[parent].origin)
					max_length_error = maxf(max_length_error, absf(expected-measured))
					check(absf(expected-measured) < .005, name + ": bone length " + clip + "/" + skeleton.get_bone_name(bone))
			var key: String = name.trim_suffix("_lod1") + ":" + clip + ":" + str(step)
			if name.ends_with("_lod1"):
				check(references.has(key), "LOD reference available")
				for bone in skeleton.get_bone_count():
					var error: float = poses[bone].origin.distance_to(references[key][bone].origin)
					max_lod_error = maxf(max_lod_error, error)
					check(error < .001, name + ": LOD pose matches " + clip)
			else: references[key] = poses
		if clip not in ["walk", "run", "sprint"]: continue
		for speed in [1.4, -1.4, 4.8, -4.8, 8.64]:
			var rate: float = MOTION.cadence(skeleton, clip, speed)
			check(is_finite(rate) and signf(rate) == signf(speed), name + ": signed cadence " + clip)
			var stance: float = MOTION.GAITS[clip][1]
			for side in ["L", "R"]:
				var foot := skeleton.find_bone("foot." + side)
				var offset := 0.0 if side == "L" else .5
				# Interior stance avoids contact/swing interpolation at the two boundary keys.
				var t0 := (offset + stance*.12) * animation.length
				var t1 := (offset + stance*.88) * animation.length
				if rate < 0:
					var swap := t0; t0 = t1; t1 = swap
				var a := pose_at(animator, skeleton, clip, t0)[foot].origin
				for part in range(1, 17):
					var t := lerpf(t0,t1,float(part)/16)
					var b := pose_at(animator, skeleton, clip, t)[foot].origin
					var world_delta := b-a + Vector3(0,0,-speed*(t-t0)/rate)
					max_slip = maxf(max_slip, world_delta.length())
					check(world_delta.length() < .01, name + ": stance foot planted " + clip + "/" + side + "/" + str(speed) + " slip=" + str(world_delta.length()))
	print("LOCOMOTION_RIG ", name, " checked")
	rig.free()

func run():
	for base in ["rider_casual", "rider_wardrobe_male", "rider_wardrobe_female"]:
		inspect_rig(base)
		inspect_rig(base + "_lod1")
	await inspect_player()
	print("B19_LOCOMOTION ", "PASS" if failures.is_empty() else "FAIL", " pose_samples=",pose_samples," max_slip_m=",max_slip," max_bone_length_error_m=",max_length_error," max_lod_error_m=",max_lod_error," failures=",failures.size())
	quit(int(not failures.is_empty()))

func collider(parent: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body

func inspect_player():
	var scene := Node3D.new()
	root.add_child(scene)
	collider(scene, Vector3(0,-.5,0), Vector3(100,1,100))
	var player: CharacterBody3D = load("res://player/player.gd").new()
	player.name = "1"
	player.mode = "walk"
	player.position = Vector3(0,.1,0)
	scene.add_child(player)
	player.set_physics_process(false)
	player.rider_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for scenario in [[1.4,false,"motion/walk"],[4.8,false,"motion/run"],[8.64,true,"motion/sprint"],[-1.4,false,"motion/walk"],[-4.8,false,"motion/run"],[0.0,false,"idle"]]:
		player.sprinting = scenario[1]
		player.speed = scenario[0]
		for frame in 24:
			await physics_frame
			player.velocity = Vector3(0,-1,-scenario[0])
			player.move_and_slide()
			player._animate(1.0/60)
			player.rider_anim.advance(1.0/60)
		check(player.rider_anim.current_animation == scenario[2], "Player measured gait " + str(scenario))
		if scenario[0] != 0:
			check(signf(player.rider_anim.speed_scale) == signf(scenario[0]), "Player playback direction " + str(scenario))
			var before: float = player.rider_anim.current_animation_position
			var length: float = player.rider_anim.current_animation_length
			player.rider_anim.advance(.01)
			var expected := fposmod(before + player.rider_anim.speed_scale * .01, length)
			check(absf(player.rider_anim.current_animation_position-expected) < .0001, "Player advances signed playback " + str(scenario))
		print("LOCOMOTION_PLAYER ",scenario," actual=",player.get_real_velocity()," clip=",player.rider_anim.current_animation," rate=",player.rider_anim.speed_scale)
	player.parked = true
	player.speed = 4.8
	player._animate(1.0/60)
	check(player.rider_anim.current_animation == "idle", "Parked player ignores stale commanded speed")
	player.parked = false
	player.position = Vector3(0,.01,0)
	collider(scene, Vector3(0,1.5,-3), Vector3(8,3,.4))
	for frame in 90:
		await physics_frame
		player.velocity = Vector3(0,-1,-4.8)
		player.move_and_slide()
		player._animate(1.0/60)
	check(absf(player.get_real_velocity().z) < .01, "Wall fixture blocks translation")
	check(player.rider_anim.current_animation == "idle", "Wall-blocked player idles despite commanded speed")
	print("LOCOMOTION_PLAYER wall actual=",player.get_real_velocity()," clip=",player.rider_anim.current_animation)
	scene.free()
