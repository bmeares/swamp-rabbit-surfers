extends SceneTree
# Actual crowd rigs: shared procedural clips, shoe fit and pooled lifecycle.
# Optional native review: -- --render --out=/absolute/directory
var PLAYER: Script
var failures := 0
var rendering := false
var output := ""
var crowd: Node3D
var trace_file: FileAccess

func _initialize(): call_deferred("run")

func trace_step(label: String):
	if trace_file:
		trace_file.store_line("%d %s" % [Time.get_ticks_msec(), label])
		trace_file.flush()  # Keep the final completed step even if a release engine crashes.

func check(ok: bool, label: String):
	trace_step(("PASS " if ok else "FAIL ") + label)
	print("CROWD_SKATES ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func fitted(n: Node3D) -> bool:
	var riders: Array = n.get_meta("skate_riders", [])
	var rigs: Array = n.get_meta("vrigs", [])
	if riders.is_empty() or rigs.is_empty(): return false
	for lod in mini(riders.size(), rigs.size()):
		var rider: Skeleton3D = riders[lod]
		var skates: Skeleton3D = rigs[lod][0]
		if not is_instance_valid(rider) or not is_instance_valid(skates): return false
		for side in ["foot.L", "foot.R"]:
			var ri := rider.find_bone(side)
			var vi := skates.find_bone(side)
			if ri < 0 or vi < 0: return false
			var actual := skates.global_transform * skates.get_bone_global_pose(vi)
			var expected := rider.global_transform * rider.get_bone_global_pose(ri)
			if rider.has_meta("kit_head_fit"):
				# The skate footbed maps exactly onto the kit shoe sole throughout a push.
				var bed: Vector3 = PLAYER.SKATE_BED
				var sole: Vector3 = PLAYER.SKATE_SOLE
				if side == "foot.R": bed.x *= -1; sole.x *= -1
				var actual_bed: Vector3 = actual * skates.get_bone_global_rest(vi).affine_inverse() * bed
				var expected_sole: Vector3 = expected * rider.get_bone_global_rest(ri).affine_inverse() * sole
				if actual_bed.distance_to(expected_sole) > 0.002: return false
				if absf(actual.basis.get_scale().x - expected.basis.get_scale().x * PLAYER.SKATE_FIT_SCALE) > 0.002: return false
			elif actual.origin.distance_to(expected.origin) > 0.002: return false
	return true

func snapshot(label: String):
	if not rendering: return
	trace_step("snapshot begin " + label)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label + ".png"))
	trace_step("snapshot complete " + label)

func run():
	PLAYER = load("res://player/player.gd")
	for arg in OS.get_cmdline_user_args():
		if arg == "--render": rendering = true
		elif arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		trace_file = FileAccess.open(output.path_join("skaters-trace.log"), FileAccess.WRITE)
	if rendering:
		if DisplayServer.get_name() == "headless" or output.is_empty():
			push_error("Native --render requires a display and --out directory")
			quit(2); return
		trace_step("render setup")
		root.size = Vector2i(1000, 800)
		var environment := WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color("#52686c")
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color.WHITE
		environment.environment.ambient_light_energy = 0.8
		root.add_child(environment)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, -30, 0)
		root.add_child(sun)
		var camera := Camera3D.new()
		root.add_child(camera)
		camera.position = Vector3(2.8, 1.35, -3.2)
		camera.look_at(Vector3(0, 0.85, 0))
		camera.current = true
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.mesh = PlaneMesh.new()
		floor_mesh.mesh.size = Vector2(20, 20)
		root.add_child(floor_mesh)
	crowd = load("res://crowd/crowd.gd").new()
	root.add_child(crowd)
	crowd.enabled = false
	crowd.set_physics_process(false)
	var kit: Script = load("res://content/char_kit.gd")
	var original: bool = kit.on
	for modern in [true, false]:
		trace_step("build begin modern=%s" % modern)
		kit.on = modern
		crowd.rng.seed = 837
		var n: Node3D = crowd.build("skater")
		trace_step("build complete modern=%s" % modern)
		crowd.add_child(n)
		var aps: Array = n.get_meta("aps")
		# The release deliberately omits obsolete legacy LOD1. The active kit always
		# has two generated LODs; the fallback tests every asset actually shipped.
		var expected_lods := 2 if modern or ResourceLoader.exists("res://assets/v2/rider/rider_skater_lod1.glb") else 1
		var riders: Array = n.get_meta("skate_riders", [])
		check(aps.size() == expected_lods and riders.size() == expected_lods and aps.all(func(ap): return ap.has_animation("motion/skate") and ap.has_animation("motion/skate_stand") and ap.has_animation("motion/skate_sprint")), "%d %s rider LODs share player skating clips" % [expected_lods, "kit" if modern else "legacy"])
		if riders.size() != expected_lods or riders.any(func(r): return not is_instance_valid(r)):
			check(false, "all expected rider LOD skeletons exist before posing")
			quit(1); return
		var a := {"type":"skater", "node":n, "v":4.0, "hold":"", "wheel":0.0, "yaw":0.0, "bar":0.0, "slots":[]}
		var valid_fit := true
		var lods_agree := true
		var left_positions := []
		for phase in [0.0, 0.22, 0.45, 0.73]:
			trace_step("phase begin modern=%s phase=%s" % [modern, phase])
			crowd._pose(a, 1.0 / 60.0)
			for ap: AnimationPlayer in aps: ap.seek(phase, true)
			for frame in 2: await process_frame
			valid_fit = valid_fit and fitted(n)
			var rider: Skeleton3D = riders[0]
			if riders.any(func(r): return not is_instance_valid(r)):
				check(false, "all rider LOD skeletons remain valid after pose")
				quit(1); return
			for side in ["foot.L", "foot.R"]:
				var near_foot: Vector3 = (rider.global_transform * rider.get_bone_global_pose(rider.find_bone(side))).origin
				for lod in range(1, riders.size()):
					var distant: Skeleton3D = riders[lod]
					var distant_foot: Vector3 = (distant.global_transform * distant.get_bone_global_pose(distant.find_bone(side))).origin
					lods_agree = lods_agree and near_foot.distance_to(distant_foot) < 0.002
			left_positions.append(rider.get_bone_global_pose(rider.find_bone("foot.L")).origin)
		check(valid_fit, "%s boots track both shoe soles through the complete stride without a frame of lag" % ("kit" if modern else "legacy"))
		check(lods_agree, "rider LOD transition keeps both shoes aligned with the same skate model") if expected_lods > 1 else check(fitted(n), "shipped single-LOD legacy rider keeps both shoes aligned")
		check(left_positions[0].distance_to(left_positions[2]) > 0.03 and aps.all(func(ap): return ap.current_animation == "motion/skate" and is_equal_approx(ap.speed_scale, 0.55)), "cruising actually moves the feet with speed-scaled player strokes")
		await snapshot("kit-cruise" if modern else "legacy-cruise")
		a.v = 0.0
		crowd._pose(a, 1.0 / 60.0)
		for frame in 2: await process_frame
		check(aps.all(func(ap): return ap.current_animation == "motion/skate_stand" and is_equal_approx(ap.speed_scale, 1.0)) and fitted(n), "stopped skater keeps the crouched stance and fitted boots")
		await snapshot("kit-stand" if modern else "legacy-stand")
		a.v = 14.0
		trace_step("sprint begin modern=%s" % modern)
		crowd._pose(a, 1.0 / 60.0)
		check(aps.all(func(ap): return ap.current_animation == "motion/skate_sprint" and ap.speed_scale > 1.0), "fast skating selects the shared speed-skater stride")
		var rider: Skeleton3D = n.get_meta("skate_riders")[0]
		if not is_instance_valid(rider):
			check(false, "rider skeleton remains valid before pooling")
			quit(1); return
		var signals_before := rider.skeleton_updated.get_connections().size()
		crowd._nodes = 1
		for cycle in 3:
			trace_step("pool give modern=%s cycle=%d" % [modern, cycle])
			crowd._give(a)
			await process_frame
			trace_step("pool take modern=%s cycle=%d" % [modern, cycle])
			crowd._take(a)
			a.v = 4.0
			crowd._pose(a, 1.0 / 60.0)
			for frame in 2: await process_frame
		check(a.node == n and rider.skeleton_updated.get_connections().size() == signals_before and fitted(n), "three pool reuses preserve same-frame fitting without duplicate callbacks")
		crowd.remove_child(n)
		trace_step("free begin modern=%s" % modern)
		n.free()
		trace_step("free complete modern=%s" % modern)
		crowd._nodes = 0
	kit.on = original
	load("res://content/char_kit.gd").finish()
	crowd.free()
	print("CROWD_SKATES failures: ", failures)
	quit(1 if failures else 0)
