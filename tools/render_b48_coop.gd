extends SceneTree
# b48 LOCAL CO-OP (coop/coop.gd): stills of the real window (HUD and all) in single view, 2-way split, 4-way split and the
# shared camera, with frame times per layout and quality (vsync off). Mac (Metal):
# Godot --path game --rendering-driver metal -s res://../tools/render_b48_coop.gd -- --out=/abs/dir [--quality=Ultra,High]
var main: Node
var out := ""
var qualities := ["Ultra", "High"]
var results := []

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func settle(secs: float):
	var w: Node = main.get_node("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	await frames(20)
	while w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	await frames(30)

func measure(tag: String, secs := 8.0) -> Dictionary:
	var ft := PackedFloat32Array()
	var t0 := Time.get_ticks_usec()
	var last := t0
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await process_frame
		var now := Time.get_ticks_usec()
		ft.append((now - last) / 1000.0)
		last = now
	var s := ft.duplicate()
	s.sort()
	var avg := 0.0
	for f in ft: avg += f
	avg /= maxf(1.0, ft.size())
	var r := {"tag": tag, "avg_ms": snappedf(avg, 0.01), "fps": snappedf(1000.0 / avg, 0.1), "p95_ms": snappedf(s[int(s.size() * 0.95)], 0.01), "frames": ft.size()}
	print("COOP_FPS ", JSON.stringify(r))
	results.append(r)
	return r

func shoot(name: String):
	await frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join("%s.jpg" % name), 0.9)
	print("COOP_STILL ", name)

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--quality="): qualities = Array(a.trim_prefix("--quality=").split(","))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality(qualities[0])
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	main.menus.hide_title()
	main.get_viewport().disable_3d = false
	main.env.set_hour(16.5)
	main.env.frozen = true
	var p1: Node3D = main.me()
	# Unity Park's open lawns: trees, paths and the skyline in every view
	var at := Vector2(main.lm.unity_park.x + 40.0, main.lm.unity_park.z + 30.0)
	p1.global_position = main.ground(main._travel_open_xz(at)) + Vector3.UP * 0.1
	p1.rotation.y = PI * 0.15
	await settle(25.0)
	var coop: Node = main.local_coop()
	main.env.apply(qualities[0])
	await settle(6.0)
	await measure("warmup_discard", 12.0)  # pipelines compile, the far field streams
	for q in qualities:
		main.env.apply(q)
		Engine.max_fps = 0
		await settle(4.0)
		await measure("%s_settle" % q, 5.0)
		coop.set_shared(false)
		await frames(30)
		await measure("%s_single" % q)
		await shoot("%s_single" % q)
		coop.join(1, 0)
		await frames(10)
		if coop.members.size() > 0 and is_instance_valid(coop.members[0].rider):
			coop.members[0].rider.rotation.y = p1.rotation.y + PI * 0.8  # a different view
		await settle(4.0)
		await measure("%s_split2" % q)
		await shoot("%s_split2" % q)
		coop.set_shared(true)
		await frames(40)
		await measure("%s_shared2_settle" % q, 5.0)  # the full effects come back (SDFGI warms up again)
		await measure("%s_shared2" % q)
		await shoot("%s_shared2" % q)
		coop.set_shared(false)
		if coop.max_players() >= 4:
			coop.join(2, 0)
			coop.join(3, 0)
			await frames(10)
			for i in coop.members.size():
				var r: Node3D = coop.members[i].rider
				if is_instance_valid(r): r.rotation.y = p1.rotation.y + PI * (0.5 * (i + 1))
			await settle(4.0)
			await measure("%s_split4" % q)
			await shoot("%s_split4" % q)
		coop.leave_all()
		await frames(20)
	# the Steam Deck's screen (1280 x 800), two players, at the first quality
	DisplayServer.window_set_size(Vector2i(1280, 800))
	main.env.apply(qualities[0])
	await settle(4.0)
	await measure("deck800_settle", 4.0)
	await measure("deck800_%s_single" % qualities[0])
	await shoot("deck800_single")
	coop.join(1, 0)
	await frames(10)
	if coop.members.size() > 0 and is_instance_valid(coop.members[0].rider):
		coop.members[0].rider.rotation.y = p1.rotation.y + PI * 0.8
	await settle(4.0)
	await measure("deck800_%s_split2" % qualities[0])
	await shoot("deck800_split2")
	coop.leave_all()
	var f := FileAccess.open(out.path_join("coop_fps.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(results, "  "))
	print("COOP_RENDER DONE")
	quit(0)
