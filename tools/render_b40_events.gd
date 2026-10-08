extends SceneTree
# b40 EVENTS stills + frame timing (needs a GPU: the Mac). Each first-wave event on its real date, from the street, and
# Mary's trick parade on the real Main St, at Steam Deck 1280x800. Timing: mean / p95 frame ms over 150 frames with the
# event on, then the same camera with the calendar on a plain day (event off), printed as B40EV_PERF lines.
#   Godot --path game --rendering-driver metal --resolution 1280x800 -s res://../tools/render_b40_events.gd -- --out=/abs/dir [--quality=High] [--only=a,b]
var host: Node
var ev: Node
var out := ""
var only := []
var quality := "High"

func _initialize(): call_deferred("run")

func shot(name: String):
	if DisplayServer.get_name() == "headless":
		await process_frame
		print("B40EV (headless, no image) ", name)
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.88)
	print("B40EV STILL ", name)

func frames(n: int):
	for i in n: await process_frame

func nth(y: int, m: int, wd: int, n: int) -> int:
	var w1: int = Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": 1, "hour": 12})).weekday
	return 1 + (wd - w1 + 7) % 7 + 7 * (n - 1)

func year_for(m: int) -> int:
	return ev.epoch.year if m >= ev.epoch.month else ev.epoch.year + 1

func timing(label: String):
	var ts := []
	var last := Time.get_ticks_usec()
	for i in 150:
		await process_frame
		var now := Time.get_ticks_usec()
		ts.append((now - last) / 1000.0)
		last = now
	ts.sort()
	var mean := 0.0
	for t in ts: mean += t
	mean /= ts.size()
	print("B40EV_PERF %-28s mean=%.2f ms p95=%.2f ms draws=%d prims=%d" % [label, mean, ts[int(ts.size() * .95)],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])

func stream_at(q: Vector2):
	await host.teleport(host.ground(q))
	var w = host.get_node("World")
	var t0 := Time.get_ticks_msec()
	await frames(20)
	while w.ring_progress(q, 220.0, true) < 0.98 and Time.get_ticks_msec() - t0 < 60000: await process_frame
	await frames(30)

func view(cam: Camera3D, path: PackedVector2Array, s: float, lateral: float, up: float, ahead: float, look_lat := 0.0):
	var a: Array = ev.path_at(path, s)
	var q: Vector2 = a[0] + a[1].orthogonal() * lateral
	var g: Vector3 = host.ground(q)
	cam.global_position = g + Vector3.UP * up
	var b: Array = ev.path_at(path, s + ahead)
	var t: Vector2 = b[0] + b[1].orthogonal() * look_lat
	cam.look_at(host.ground(t) + Vector3.UP * 1.4)

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=").split(",")
		if a.begins_with("--quality="): quality = a.trim_prefix("--quality=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	var nt := 0
	while (host.menus == null or host.menus.title_ui == null) and not host.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await host.begin(true)
	if host.me() == null: host._offline()
	await frames(10)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	host.SAVE = "user://b40_events_shots.json"
	host.save.free_play = false
	root.get_node("Weather").force("clear")
	ev = root.get_node("Events")
	var hud = host.get_node_or_null("HUD")
	var cam := Camera3D.new()
	cam.fov = 62
	root.add_child(cam)
	var pc: Camera3D = host.me().cam if host.me().cam else root.get_viewport().get_camera_3d()
	if pc:
		cam.far = pc.far
		cam.attributes = pc.attributes
	# [id, month, day, hour, main_st, [[name, s fraction, lateral, up, ahead, look lateral]...]]
	var y := 0
	var cases := [
		["saturday_market", 10, func(): return nth(year_for(10), 10, 6, 1), 9.6, [["street", .15, 3.0, 1.7, 40.0, -2.0], ["stall", .55, 2.0, 1.6, 9.0, 6.5]]],
		["artisphere", 5, func(): return nth(year_for(5), 5, 0, 2) - 1, 13.5, [["street", .78, 2.5, 1.7, 45.0, -1.0], ["performer", .5, -1.0, 1.7, 14.0, 3.0], ["tents", .86, 4.0, 1.6, 10.0, 7.0]]],
		["fall_for_greenville", 10, func(): return nth(year_for(10), 10, 6, 2), 13.5, [["street", .62, 2.0, 1.8, 45.0, -1.5], ["grill", .66, 3.5, 1.6, 8.0, 6.5]]],
		["fall_for_greenville_night", 10, func(): return nth(year_for(10), 10, 6, 2), 20.6, [["street", .62, 2.0, 1.8, 45.0, -1.5]]],
		["christmas_parade", 12, func(): return nth(year_for(12), 12, 6, 1), 19.2, [["curbs", .7, 0.0, 2.2, 40.0, 0.0], ["floats", .6, 6.0, 1.7, -25.0, 0.0]]],
	]
	for c in cases:
		var id: String = c[0].trim_suffix("_night")
		if not only.is_empty() and not c[0] in only: continue
		ev.set_date(year_for(c[1]), c[1], c[2].call(), c[3])
		host.env.frozen = true
		var path: PackedVector2Array = ev.main_st_path(ev.defs[id].place.main_st)
		var L: float = ev.path_len(path)
		var first: Array = c[4][0]
		await stream_at(ev.path_at(path, L * float(first[1]))[0])
		if hud: hud.visible = false
		cam.make_current()
		for v in c[4]:
			view(cam, path, L * float(v[1]), float(v[2]), float(v[3]), float(v[4]), float(v[5]))
			if v[0] == "floats":  # frame a float of the procession wherever it is now, from the curb ahead of it
				var fl: Array = ev.props.get(id, []).filter(func(n): return n.get_meta("kind", "") == "parade_float" and n.visible)
				if not fl.is_empty():
					var f: Node3D = fl[0]
					await stream_at(Vector2(f.global_position.x, f.global_position.z))
					cam.make_current()
					var fw: Vector3 = -f.global_basis.z
					cam.global_position = f.global_position + fw * 14.0 + f.global_basis.x * 6.5 + Vector3.UP * 1.8
					cam.look_at(f.global_position + Vector3.UP * 1.5)
			await frames(40)
			await shot("%s_%s" % [c[0], v[0]])
		view(cam, path, L * float(first[1]), float(first[2]), float(first[3]), float(first[4]), float(first[5]))
		await timing(c[0] + " on")
		ev.set_festival_override("")
		ev.set_date(year_for(3), 3, 10, c[3])  # a plain March weekday at the same hour: nothing on
		await frames(20)
		await timing(c[0] + " off")
		if hud: hud.visible = true
	# b40: Mary's new meeting spot, the West End sidewalk across S Main from Fluor Field
	if only.is_empty() or "mary_spot" in only:
		ev.set_date(year_for(3), 3, 10, 15.5)
		var spot: Vector3 = host.content.story_meeting("mary_mcgowan")
		await stream_at(Vector2(spot.x, spot.z) + Vector2(4, 9))
		await frames(30)
		var mary: Node3D = host.content.npcs.get("mary_mcgowan")
		if mary == null:  # her chapter is not open on this save: stand a stand-in of her at the spot for the still
			mary = host.content.npc_body(host.content.npc("mary_mcgowan"))
			root.add_child(mary)
			mary.global_position = spot
			var fx: Array = host.content.story_places.parade_start.get("face_xz", [])
			if fx.size() == 2: mary.rotation.y = atan2(-(float(fx[0]) - spot.x), -(float(fx[1]) - spot.z))
		if hud: hud.visible = false
		cam.make_current()
		var to_st := Vector3(0.322, 0, 0.947)  # S Main lies this way from her sidewalk
		var along := Vector3(0.948, 0, -0.316)
		for v in [["street", to_st * 7.0 + along * 1.5 + Vector3.UP * 1.6], ["wide", to_st * 14.0 - along * 8.0 + Vector3.UP * 4.0]]:
			cam.global_position = spot + v[1]
			cam.look_at(spot + Vector3.UP * 1.0)
			await frames(40)
			await shot("mary_spot_%s" % v[0])
		print("B40EV mary at %s (npc node %s)" % [spot, mary.global_position if mary else "-"])
		if hud: hud.visible = true
	# Mary's parade on the real Main St
	if only.is_empty() or "story_parade" in only:
		ev.set_date(year_for(3), 3, 10, 12.0)
		var life = host.lifestyle
		await stream_at(Vector2(160, -520))
		if pc: pc.make_current()
		for spec in [[1, "bike"], [2, "skates"]]:
			host.save["difficulty"] = spec[0]
			host.save.quests["q_mary_parade"] = {"step": 0, "n": 0.0}
			life.start_story_parade(spec[1])
			await frames(10)
			var pt = life.panel
			var k := 0
			var next := 0.6
			var shots := 0
			while pt.elapsed < 40.0:
				if pt.elapsed >= next:
					pt.trick(pt.tricks.find(pt.request_kind) if pt.request_kind != "" and k % 3 == 0 else k % pt.tricks.size())
					k += 1
					next += 1.05
				await process_frame
				if shots == 0 and pt.elapsed > 8.0 and pt.big_born > pt.elapsed - .15:
					await shot("story_parade_%s_combo" % spec[1]); shots += 1
				elif shots == 1 and pt.elapsed > 20.0 and pt.hype_level >= 2 and pt.big_born > pt.elapsed - .2:
					await shot("story_parade_%s_roaring" % spec[1]); shots += 1
					await timing("story_parade_" + spec[1])
			if shots < 2: await shot("story_parade_%s_late" % spec[1])
			pt.points = maxi(pt.points, pt.target + 1)
			pt.elapsed = pt.DURATION - .05
			await frames(10)
			life.close_panel()
			await frames(10)
	print("B40EV DONE")
	quit(0)
