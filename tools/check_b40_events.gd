# b40 EVENTS: the Greenville year on the real world (boots main.tscn offline like the smoke suite).
#  1. Each first-wave event on its real date: active, its props batched, its crowd, Main St closed, the what's-on lines.
#  2. Its one calm activity completes by lingering at three stalls/tents (seasonal.gd visit_props); the market basket
#     puts peaches in the gift bag.
#  3. Mary's parade on the real Main St: the world stays up, Main St is closed while it runs, 72 spectators + the standing
#     rows on the real sidewalks, the rider rides the route from McBee Ave to North St with the trick show's clock and is
#     never off it, a scripted run passes at every tier and restores the world, closure, hour and rider.
# Run: tools/run_check.sh --timeout=300 check_b40_events.gd   (or: cd game && godot --headless -s ../tools/check_b40_events.gd)
extends SceneTree

var host: Node
var ev: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("B40E %-14s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n := 2):
	for i in n: await process_frame

func until(f: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < t:
		if f.call(): return true
		await process_frame
	return f.call()

func nth(y: int, m: int, wd: int, n: int) -> int:
	var w1: int = Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": 1, "hour": 12})).weekday
	return 1 + (wd - w1 + 7) % 7 + 7 * (n - 1)

func year_for(m: int) -> int:
	return ev.epoch.year if m >= ev.epoch.month else ev.epoch.year + 1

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
	var p: Node3D = host.me()
	var sea: Node = root.find_child("Seasonal", true, false)
	# --- 1 + 2: the events -----------------------------------------------------------------------------------------
	var cases := [["saturday_market", 10, nth(year_for(10), 10, 6, 1), 9.5, "produce_stall"],
		["artisphere", 5, nth(year_for(5), 5, 0, 2) - 1, 13.0, "booth_tent"],
		["fall_for_greenville", 10, nth(year_for(10), 10, 6, 2), 14.0, "food_tent"],
		["christmas_parade", 12, nth(year_for(12), 12, 6, 1), 19.0, ""]]
	for cs in cases:
		var id: String = cs[0]
		ev.set_date(year_for(cs[1]), cs[1], cs[2], cs[3])
		await frames(3)
		var path: PackedVector2Array = ev.main_st_path(ev.defs[id].place.main_st)
		var prs: Array = ev.props.get(id, [])
		var batches: Array = prs.filter(func(n): return n.get_meta("kind", "") == "_batch")
		var crowd: MultiMeshInstance3D = ev.festival_crowds.get(id)
		var mid: Array = ev.path_at(path, ev.path_len(path) * 0.5)
		ok(id, id in ev.active and not ev.closed.is_empty() and ev.closure_name(mid[0]) != "" and batches.size() > 0 and crowd != null,
			"%s %s: %d m of Main St closed, %d props in %d batches, crowd %d, hw at middle %.1f m" % [ev.date_text(), ev.whats_on_line(), int(ev.path_len(path)), prs.size(), batches.size(), crowd.multimesh.instance_count if crowd else 0, ev.kerb_hw(mid[0])])
		var crowd_n: Node = root.get_node_or_null("Crowd")
		var trf: Node = crowd_n.traffic if crowd_n and "traffic" in crowd_n else null
		if trf and "cars" in trf:
			var t1 := Time.get_ticks_msec() + 2500
			while Time.get_ticks_msec() < t1: await process_frame
			var inside: int = trf.cars.filter(func(cr): return ev.is_road_closed(cr.xz)).size()
			ok(id + " cars", inside == 0, "%d of %d cars inside the closed street 2.5 s after an instant closure (b40 closure_instant)" % [inside, trf.cars.size()])
		var wb: Node = host.get_node("World")
		var trol: Node = root.find_child("Trolley", true, false)
		ok(id + " closed", wb._parked_shut(mid[0]) and wb._parked_shut(path[0]) and wb._parked_shut(path[path.size() - 1]) and ev.segment_closed(mid[0], mid[0] + mid[1] * 5.0),
			"no parked cars along the footprint (middle and both ends), traffic/bus/trolley closure test true (trolley node %s)" % [trol != null])
		ok(id + " next", ev.next_line().begins_with("Next: ") and ev.upcoming(3).size() == 3, "%s | %s" % [ev.next_line(), ev.upcoming(3).map(func(u): return "%s %s" % [u.name, u.date_text])])
		if cs[4] != "" and sea:
			var stalls: Array = prs.filter(func(n): return n.get_meta("kind", "") == cs[4])
			var aid: String = sea.defs.get(id, {}).get("activities", [{}])[0].get("id", "")
			var bag0: int = int(host.save.get("gift_bag", {}).get("peaches", 0))
			for i in 3:
				var n: Node3D = stalls[i * 5 % stalls.size()]
				p.global_position = n.global_position + n.global_basis.z * -2.2 + Vector3.UP * 0.2
				p.velocity = Vector3.ZERO
				var t0 := Time.get_ticks_msec()
				var got: int = sea.state().year_found.get(sea.akey(id, aid) + "@" + str(sea.season_year()), []).size()
				while Time.get_ticks_msec() - t0 < 9000 and sea.state().year_found.get(sea.akey(id, aid) + "@" + str(sea.season_year()), []).size() == got and not sea.is_done(id, aid):
					p.global_position = n.global_position + n.global_basis.z * -2.2 + Vector3.UP * 0.2
					await process_frame
			var done: bool = sea.is_done(id, aid)
			ok(id + " activity", done and (id != "saturday_market" or int(host.save.get("gift_bag", {}).get("peaches", 0)) == bag0 + 1),
				"%s: %s (%d %s nearby), peaches %d" % [aid, "done" if done else "NOT done", stalls.size(), cs[4], int(host.save.get("gift_bag", {}).get("peaches", 0))])
	# --- 3: the parade -----------------------------------------------------------------------------------------------
	ev.set_date(year_for(3), 3, 10, 12.0)  # a plain day: nothing on, nothing closed
	await frames(3)
	var life: Node = host.lifestyle
	var track = load("res://ui/parade_track.gd")
	var diff = load("res://content/difficulty.gd")
	for level in [0, 1, 2]:
		host.save["difficulty"] = level
		host.save.quests = {"q_mary_parade": {"step": 0, "n": 0.0}}
		host.save.flags = []
		host.save.story_completed = []
		host.save.done = []
		var back: Transform3D = p.global_transform
		var hour0: float = host.env.hour
		life.start_story_parade("bike" if level != 1 else "skates")
		await frames(2)
		var pt = life.panel
		var stage = life.outdoor_stage
		var w: Node = host.get_node("World")
		ok("parade %d world" % level, w.visible and w.process_mode != Node.PROCESS_MODE_DISABLED and ev.closure_name(stage.route[stage.route.size() / 2]) != "" and absf(host.env.hour - hour0) > 0.01,
			"world up, Main St closed (%s), hour %.2f -> %.2f, route %d m" % [ev.closure_name(stage.route[stage.route.size() / 2]), hour0, host.env.hour, int(stage.route_len)])
		ok("parade %d crowd" % level, stage.audience.size() == 72 and stage.crowd_rows.multimesh.instance_count > 300 and stage.confetti.size() == 2,
			"72 spectators, %d standing, %d lamps wreathed, %d trees lit" % [stage.crowd_rows.multimesh.instance_count, stage._lamps.size(), stage._trees.size()])
		var on_kerb := 0
		for b: Node3D in stage.audience:
			var q := Vector2(b.global_position.x, b.global_position.z)
			if ev.dist_to_path(stage.route, q) >= ev.kerb_hw(q) - 0.2: on_kerb += 1
		ok("parade %d kerb" % level, on_kerb >= 68, "%d/72 spectators behind the kerb" % on_kerb)
		pt.set_process(false)
		var worst := 0.0
		var dy := 0.0
		var next := 1.0
		var k := 0
		while is_instance_valid(pt) and not pt.finished:
			if pt.elapsed >= next:
				pt.trick(pt.tricks.find(pt.request_kind) if pt.request_kind != "" else k % pt.tricks.size())
				k += 1
				next += 1.2
			pt.step(1.0 / 30.0)
			if is_instance_valid(stage) and not pt.finished:
				stage._process(1.0 / 30.0)
				var q := Vector2(p.global_position.x, p.global_position.z)
				worst = maxf(worst, ev.dist_to_path(stage.route, q))
				dy = maxf(dy, absf(p.global_position.y - host.ground(q).y))
		await frames(2)
		var s: Dictionary = host.save
		ok("parade %d run" % level, worst < 2.5 and dy < 1.6 and life.actions.tricks_unlocked() and "bwg_tricks" in s.flags,
			"%s: rider within %.2f m of the route, %.2f m of the ground (tricks lift), tricks unlocked" % [diff.name(level), worst, dy])
		ok("parade %d restore" % level, life.concert_return.is_empty() and life.outdoor_stage == null and ev.closed.is_empty() and absf(host.env.hour - hour0) < 0.01 and p.global_position.distance_to(back.origin) < 0.5,
			"world restored, closure released, hour %.2f, rider back %.2f m" % [host.env.hour, p.global_position.distance_to(back.origin)])
		life.close_panel()
		await frames(2)
	host.save.erase("difficulty")
	print("B40E COMPLETE failures=%d" % bad)
	host.queue_free()
	await frames(2)
	quit(1 if bad else 0)
