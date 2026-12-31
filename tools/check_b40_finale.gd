# b40 FINALE: the finale opens Fall for Greenville (boots main.tscn offline at Basic, like the smoke suite).
#  1. A plain March night (no festival on the calendar), rider on Main St with traffic round it: the finale plays (fast,
#     confirm pressed through every line); Fall for Greenville comes on under the black before the first shot, Main St is
#     closed at once (no car left inside 2.5 s later, no parked bays), the dressing is in place before the first shot,
#     the closing "festival" shot comes after the credits on the festival street, still at night, then free roam.
#  2. After: the clock is back to the night hour, the festival is still on (Events + seasonal taste tour), the HUD banner
#     says "Now on", the hold is in the save until midnight (min 4 game hours), music's festival flag is on.
#  3. The hold ends at its time (Main St reopens); a save without the key (an old save past the finale) has no festival.
# Run: tools/run_check.sh --timeout=300 check_b40_finale.gd   (-- --print-shot: prints the closing shot's camera)
extends SceneTree

var host: Node
var ev: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("B40F %-16s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n := 2):
	for i in n: await process_frame

func until(f: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < t:
		if f.call(): return true
		await process_frame
	return f.call()

func _initialize():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	ev = root.get_node("Events")
	var up: bool = await until(func(): return host.world_ready and host.me() != null, 150.0)
	ok("boot", up, "world ready")
	if host.content: host.content.zones_enabled = false
	host.save.free_play = false
	host.save.erase("story_festival")
	var p: Node3D = host.me()
	var sea: Node = null
	for n in root.find_children("Seasonal", "", true, false):
		if n.has_method("season_year"): sea = n
	var cs = host._ensure_cutscenes()
	var fin: Dictionary = cs.scenes.get("finale", {})
	ok("data", str(fin.get("festival", "")) == "fall_for_greenville" and not fin.get("epilogue", {}).is_empty(), "finale.festival + finale.epilogue")
	var ribbon: Array = cs.scenes.get("post:q_knox_district", {}).get("lines", [])
	ok("knox line", ribbon.any(func(l): return l.speaker == "knox_white" and "Fall for Greenville is open" in str(l.text)), "Knox declares the festival open in the ribbon-cutting")
	# a plain March weekday at night: nothing on the calendar
	var y: int = ev.epoch.year + (0 if ev.epoch.month <= 3 else 1)
	ev.set_date(y, 3, 10, 22.0)
	host.env.frozen = true
	await frames(3)
	ok("calendar", not ev.is_active("fall_for_greenville") and ev.closed.is_empty(), "%s: nothing on (%s)" % [ev.date_text(), ev.active])
	var path: PackedVector2Array = ev.main_st_path(ev.defs.fall_for_greenville.place.main_st)
	var mid: Array = ev.path_at(path, ev.path_len(path) * 0.5)
	await host.teleport(host.ground(mid[0] + mid[1].orthogonal() * 14.0))
	var w: Node = host.get_node("World")
	var t_end := Time.get_ticks_msec() + 30000
	while w.stream_pending() > 0 and Time.get_ticks_msec() < t_end: await process_frame
	await frames(120)
	var crowd_n: Node = root.get_node_or_null("Crowd")
	var trf: Node = crowd_n.traffic if crowd_n and "traffic" in crowd_n else null
	var near_cars: int = trf.cars.filter(func(cr): return cr.xz.distance_to(mid[0]) < 200.0).size() if trf and "cars" in trf else -1
	print("B40F traffic: %d cars within 200 m of mid Main St before the finale" % near_cars)
	var day0: int = host.env.day
	# --- 1: the finale -------------------------------------------------------------------------------------------------
	cs.tour_wait_ms = 2500
	var done := [false]
	var t0 := Time.get_ticks_msec()
	cs.play("finale", func(): done[0] = true, true)
	var on_at := -1.0          # fade alpha when the festival came on
	var first_shot_props := -1
	var instant_seen := false
	var cars_checked := false
	var epi := {}
	var epi_hour := -1.0
	var shots: Array = []
	var hard := Time.get_ticks_msec() + 300000
	var worst_ms := 0.0
	var worst_shot := ""
	var last_t := Time.get_ticks_usec()
	while not done[0] and Time.get_ticks_msec() < hard:
		await process_frame
		var now := Time.get_ticks_usec()
		var fms := (now - last_t) / 1000.0
		last_t = now
		var v = cs.view
		var a := float(v.fade.color.a) if v and is_instance_valid(v) else 1.0
		if fms > worst_ms and a < 0.95:
			worst_ms = fms
			worst_shot = str(cs.tour_shot)
		if on_at < 0.0 and ev.is_active("fall_for_greenville"):
			on_at = a
		if ev.closure_instant(): instant_seen = true
		if not cars_checked and on_at >= 0.0 and Time.get_ticks_msec() - t0 > 3500 and trf and "cars" in trf:
			cars_checked = true
			var inside: int = trf.cars.filter(func(cr): return ev.is_road_closed(cr.xz)).size()
			ok("cars", inside == 0, "%d of %d cars inside the closed Main St 2.5 s+ after the festival opened" % [inside, trf.cars.size()])
			ok("parked", w._parked_shut(mid[0]) and w._parked_shut(path[0]) and w._parked_shut(path[path.size() - 1]), "no parked bays along the footprint (middle and both ends)")
		var sh: String = str(cs.tour_shot)
		if sh != "" and (shots.is_empty() or shots.back() != sh):
			shots.append(sh)
			if shots.size() == 1: first_shot_props = ev.props.get("fall_for_greenville", []).size()
			if sh == "festival":
				epi = cs.epilogue_shot(fin)
				epi_hour = float(host.env.hour)
		if v and is_instance_valid(v) and sh != "" and v.typed() and a < 0.2:
			v.advanced.emit()
	ok("finished", done[0], "the finale finished in %.1f s, shots %s" % [(Time.get_ticks_msec() - t0) / 1000.0, shots])
	ok("under black", on_at >= 0.99, "the festival came on under the black (fade alpha %.2f)" % on_at)
	ok("instant", instant_seen, "the closure was instant (traffic drops the cars inside, none drive out on camera)")
	ok("dressed early", first_shot_props > 50, "%d festival props in place when the first shot was shown" % first_shot_props)
	ok("closing shot", shots.size() >= 3 and shots[-1] == "festival" and shots[-2] == "credits", "the festival street is the closing shot, after the credits")
	ok("night", absf(epi_hour - 22.0) < 0.05 and host.env.frozen, "closing shot keeps the night hour (%.2f)" % epi_hour)
	ok("park to falls", "library" not in shots and shots.find("district_park") >= 0 and shots.find("falls_wide") == shots.find("district_park") + 1, "the new park leads straight back to the falls")
	if not epi.is_empty():
		var c: Vector2 = Vector2(float(epi.from[0]), float(epi.from[1]))
		ok("on street", ev.dist_to_path(path, c) < 2.0 and ev.is_road_closed(Vector2(float(epi.look[0]), float(epi.look[1]))), "closing shot camera %s -> %s looking at %s" % [epi.from, epi.to, epi.look])
		if "--print-shot" in OS.get_cmdline_user_args(): print("B40F SHOT ", JSON.stringify(epi))
	print("B40F worst visible frame %.1f ms (shot %s); headless Basic, not a GPU timing" % [worst_ms, worst_shot])
	# --- 2: after ------------------------------------------------------------------------------------------------------
	await frames(10)
	ok("clock", absf(float(host.env.hour) - 22.0) < 0.05 and host.env.day == day0, "the clock is back to %.2f" % host.env.hour)
	ok("still on", ev.is_active("fall_for_greenville") and not ev.closed.is_empty(), "Fall for Greenville stays on after the finale (%s)" % ev.whats_on_line())
	var hold: Dictionary = host.save.get("story_festival", {})
	ok("saved", str(hold.get("id", "")) == "fall_for_greenville" and float(hold.get("until", 0)) >= day0 * 24.0 + 26.0, "save.story_festival %s (day %d)" % [hold, day0])
	ok("banner", ev.banner == "Now on: Fall for Greenville", "HUD banner '%s'" % ev.banner)
	if sea:
		await frames(40)
		ok("taste tour", sea.is_active("fall_for_greenville") and sea.act_def("fall_for_greenville", "taste_tour").size() > 0, "the seasonal taste tour is on")
		var tents: Array = ev.props.get("fall_for_greenville", []).filter(func(n): return n.get_meta("kind", "") == "food_tent" and n.visible)
		var got := 0
		for tnt in tents.slice(0, 3):
			await host.teleport(tnt.global_position + Vector3(1.0, 0.0, 1.0))
			await frames(2)
			var tt := Time.get_ticks_msec() + 6000
			while Time.get_ticks_msec() < tt: await process_frame
			got += 1
		ok("taste done", sea.is_done("fall_for_greenville", "taste_tour"), "lingered at %d food tents: taste tour complete" % got)
	var mu = root.get_node_or_null("Audio/Music")
	if mu and "festival" in mu: ok("music", bool(mu.festival), "Audio.music.festival is on (the festival set plays downtown / on Main St)")
	# --- 3: the hold ends; an old save has none ----------------------------------------------------------------------
	host.env.day = day0 + 1
	host.env.set_hour(3.0)
	await frames(30)
	ok("ends", not ev.is_active("fall_for_greenville") and ev.closed.is_empty(), "past the hold (day %d 03:00): festival off, Main St open" % (day0 + 1))
	host.env.day = day0
	host.env.set_hour(12.0)
	host.save.erase("story_festival")
	if host.content: host.content.st().erase("story_festival")
	await frames(30)
	ok("old save", not ev.is_active("fall_for_greenville") and ev.story_held().is_empty(), "no story_festival key: the calendar decides (nothing on)")
	print("B40F ", "PASS" if bad == 0 else "%d FAILED" % bad)
	quit(0 if bad == 0 else 1)
