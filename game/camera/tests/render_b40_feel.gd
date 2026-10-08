extends SceneTree
# b40 FEEL stills (docs/CHECKPOINT-b40-feel.md): bike lean (before / after), landing squash, sprint FOV kick + speed
# lines, and the follow camera under SRT canopies (the b38 avoidance vs the plain arm) and under / on bridges.
# Headless dry run (finds the spots, checks the camera stays out of crowns and above / below decks):
#   tools/run_check.sh --fps --timeout=400 game/camera/tests/render_b40_feel.gd -- --cam
# Stills (Mac, Metal): add `--render --out=/abs/dir`.
var CANOPY: GDScript  # loaded at run time: a SceneTree script compiles before the autoloads exist
var PL: GDScript
var main: Node
var p: CharacterBody3D
var render := false
var out_dir := "user://b40_feel"
var fails := 0

func check(ok: bool, label: String):
	print("B40R ", "PASS " if ok else "FAIL ", label)
	fails += int(not ok)

func frames(n: int):
	for i in n: await physics_frame

func shot(name: String, settle := 10):
	if not render: return
	for i in settle: await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("B40R still ", name)

func release_all():
	for a in ["move_forward", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)

func place(at: Vector3, yaw: float, mode := "walk"):
	release_all()
	p.mode = mode
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	p.rotation = Vector3(0, yaw, 0)
	p.global_position = at + Vector3.UP * 0.3
	p.cam_yaw = 0.0
	p.cam_pitch = deg_to_rad(PL.CAM_PITCH0)
	p._cam_fresh = true
	await frames(30)

func go(xz: Vector2):  # stream an area in (main.teleport holds the travel cover until the ring is loaded)
	await main.teleport(main.ground(xz) + Vector3.UP)
	await frames(240)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	CANOPY = load("res://camera/canopy.gd")
	PL = load("res://player/player.gd")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main  # Audio finds main through current_scene (the b40 score check)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	if render:
		root.disable_3d = false
		var wn := main.get_node_or_null("World")
		if wn: wn.visible = true
	await frames(10)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(16.5)
	main.save.allowed = ["walk", "bike", "ebike"]
	p.allowed = ["walk", "bike", "ebike"]
	var w: Node = main.get_node("World")
	var falls := Vector2(main.lm.reedy_river_falls.x, main.lm.reedy_river_falls.z)

	# ---------------------------------------------------------------- movement juice, on the open Falls Park lawn
	var lawn: Vector2 = Vector2(main.lm.falls_park.x, main.lm.falls_park.z) + Vector2(60, 0)
	await go(lawn)
	for feel in [false, true]:
		PL.FEEL_ON = feel
		var tag := "after" if feel else "before"
		await place(main.ground(lawn), 0.0, "bike")
		Input.action_press("move_forward")
		await frames(60)
		Input.action_press("move_left")
		await frames(40)
		if feel: check(rad_to_deg(p.visual.rotation.z) > 8.0, "bike lean in a left turn %.1f deg" % rad_to_deg(p.visual.rotation.z))
		await shot("lean_bike_" + tag, 2)
		release_all()
		# landing squash, side view: dropped from 5 m, shot on the touchdown frame
		await place(main.ground(lawn), 0.0, "walk")
		p.cam_yaw = PI * 0.5
		await frames(20)
		p.global_position += Vector3.UP * 5.0
		p.velocity = Vector3.ZERO
		var squashed := 1.0
		var was_air := false
		for i in 150:
			await physics_frame
			if not p.grounded(): was_air = true
			elif was_air: break
		squashed = p.visual.scale.y
		if feel: check(squashed < 0.95, "landing squash scale.y %.3f" % squashed)
		await shot("squash_" + tag, 0)
		# ear-hop puff: three ears, jump, hop near the apex, shot as the puff blooms
		if feel:
			main.save.rabbit_ears = ["test_0", "test_1", "test_2"]
			main.econ[1] = main.save
			await place(main.ground(lawn), 0.0, "walk")
			p.cam_yaw = 0.5
			Input.action_press("jump")
			await frames(2)
			Input.action_release("jump")
			await frames(30)
			Input.action_press("jump")
			await frames(2)
			Input.action_release("jump")
			await frames(4)
			check(p.air_hops_used == 1, "an ear hop fired (puff)")
			await shot("ear_hop_puff", 0)
			await frames(90)
			main.save.rabbit_ears = []
			main.econ[1] = main.save
		# sprint on foot: FOV kick + speed lines
		await place(main.ground(lawn), PI * 0.5, "walk")
		Input.action_press("move_forward")
		Input.action_press("sprint")
		await frames(110)
		print("B40R %s sprint fov %.1f lines %.2f" % [tag, p.cam_fov, p.speed_lines])
		await shot("sprint_" + tag, 2)
		release_all()
	PL.FEEL_ON = true

	# ---------------------------------------------------------------- canopy along the SRT (Falls Park, then Unity)
	var segs: Array = w.seg_entries().filter(func(e): return e[3])
	var areas := {"falls": falls}
	if main.lm.has("unity_park"): areas["unity"] = Vector2(main.lm.unity_park.x, main.lm.unity_park.z)
	for area in areas:
		var c: Vector2 = areas[area]
		await go(c)
		var mu = root.get_node("Audio").music  # b40 score: C downtown (the Falls are in the core), A out on the trail (Unity)
		var want_track: String = "keys_day" if area == "falls" else "porch_day"
		for i in 120:
			if mu.mood == want_track: break
			await frames(5)
		check(mu.score_on and mu.mood == want_track and mu.players[mu.cur].playing, "music at %s: %s (want %s), gains %s" % [area, mu.mood, want_track, mu.gain])
		var found := []
		for e in segs:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			if a.distance_to(c) > 380.0 and b.distance_to(c) > 380.0: continue
			var n := maxi(1, int(a.distance_to(b) / 8.0))
			for i in n:
				var q := a.lerp(b, float(i) / n)
				if found.any(func(f): return f[0].distance_to(q) < 45.0): continue
				var d := (b - a).normalized()
				var yaw := atan2(-d.x, -d.y)
				var g: Vector3 = main.ground(q)
				var pivot: Vector3 = g + Vector3.UP * (PL.CAM_HIP + PL.CAM_LIFT)
				var back := Basis(Vector3.UP, yaw) * Vector3(0, sin(deg_to_rad(PL.CAM_PITCH0)), cos(deg_to_rad(PL.CAM_PITCH0)))
				if CANOPY.is_in_canopy(pivot + back * PL.CAM_DIST.bike, w) or CANOPY.occluded_by_canopy(pivot + back * PL.CAM_DIST.bike, pivot + back * 0.6, w):
					found.append([q, yaw])
			if found.size() >= 3: break
		print("B40R %s: %d canopy spots on the trail" % [area, found.size()])
		var k := 0
		for f in found:
			k += 1
			for feel in [false, true]:  # false: the b38 avoidance as shipped (walk the arm in); true: b40 (dip first)
				PL.FEEL_ON = feel
				await place(main.ground(f[0]), f[1], "bike")
				await frames(60)
				var lens: Vector3 = p.cam_xf.origin
				var pivot: Vector3 = p.cam_pivot
				var head_in: bool = CANOPY.in_crown(pivot, w)
				var clear: bool = not CANOPY.is_in_canopy(lens, w) and not CANOPY.occluded_by_canopy(lens, pivot + (lens - pivot).normalized() * 0.6, w)
				var arm := lens.distance_to(pivot)
				print("B40R %s canopy %d %s: arm %.1f dip %.1f deg head_in_crown %s clear %s" % [area, k, "b40" if feel else "b38", arm, rad_to_deg(p._canopy_dip), head_in, clear])
				if feel: check(clear or head_in or arm <= PL.CANOPY_MIN_ARM + 0.3, "%s canopy %d (%.0f, %.0f): lens out of the crowns, or the head itself is in one (arm %.1f m of %.1f)" % [area, k, f[0].x, f[0].y, arm, PL.CAM_DIST.bike])
				await shot("canopy_%s_%d_%s" % [area, k, "b40" if feel else "b38"], 2)
				if render and feel:  # the plain spring arm at the same heading (no canopy avoidance at all)
					var tmp := Camera3D.new()
					tmp.fov = PL.CAM_FOV
					tmp.far = 3000
					root.add_child(tmp)
					var dir := (lens - pivot).normalized()
					var d0 := Basis(Vector3.UP, atan2(dir.x, dir.z)) * Vector3(0, sin(p.cam_pitch), cos(p.cam_pitch))
					tmp.global_transform = Transform3D(Basis.looking_at(-d0, Vector3.UP), pivot + d0 * PL.CAM_DIST.bike)
					tmp.make_current()
					await shot("canopy_%s_%d_plain" % [area, k], 2)
					tmp.queue_free()
					p.cam.make_current()
		PL.FEEL_ON = true

	# ---------------------------------------------------------------- bridges: the trail under the decks, and on top
	await go(falls)
	var space := p.get_world_3d().direct_space_state
	var under := []
	for e in segs:
		for t in [0.0, 0.5]:
			var q: Vector2 = e[0].lerp(e[1], t)
			if q.distance_to(falls) > 260.0 or under.any(func(u): return u[0].distance_to(q) < 60.0): continue
			var g: Vector3 = main.ground(q)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 2.2, g + Vector3.UP * 20.0))
			if hit:
				var d: Vector2 = (e[1] - e[0]).normalized()
				under.append([q, atan2(-d.x, -d.y), hit.position.y - g.y])
	print("B40R %d trail spots under a deck near the falls" % under.size())
	var j := 0
	for u in under.slice(0, 3):
		j += 1
		await place(main.ground(u[0]), u[1], "bike")
		Input.action_press("move_forward")
		await frames(20)
		release_all()
		await frames(30)
		var lens: Vector3 = p.cam_xf.origin
		var sight := PhysicsRayQueryParameters3D.create(p.cam_pivot, lens)
		sight.exclude = [p.get_rid()]
		var blocked := space.intersect_ray(sight)
		var ball := PhysicsShapeQueryParameters3D.new()
		ball.shape = SphereShape3D.new()
		ball.shape.radius = 0.15
		ball.transform = Transform3D(Basis(), lens)
		ball.exclude = [p.get_rid()]
		var inside := space.intersect_shape(ball, 1)
		var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 1.0, p.global_position + Vector3.UP * 30.0))
		check(blocked.is_empty() and inside.is_empty(), "under deck %d (%.0f, %.0f; deck %s m over the rider): clear sight to the rider, lens in open air (arm %.1f m)" % [j, p.global_position.x, p.global_position.z, ("%.1f" % (over.position.y - p.global_position.y)) if over else "none", lens.distance_to(p.cam_pivot)])
		await shot("bridge_under_%d" % j, 2)
	if main.lm.has("liberty_bridge"):
		var lb: Vector3 = main.lm.liberty_bridge
		await place(main.ground(Vector2(lb.x, lb.z)), 0.0, "walk")
		Input.action_press("move_forward")
		await frames(40)
		release_all()
		await frames(20)
		await shot("bridge_on_liberty", 2)

	print("B40R done fails=%d" % fails)
	quit(1 if fails else 0)
