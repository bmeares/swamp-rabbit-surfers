# Events calendar, standalone (no world build): Fall for Greenville on the second Saturday of October at
# 12:00 (active, food tents along Main St, road closed to ambient traffic, max crowd), a summer Friday at 21:30
# (fireworks bursts over Fluor Field), December 20 at 19:00 (Liberty Bridge lights on, Ice on Main rink),
# a plain March weekday (nothing active); plus rule spot checks (market, parade, New Year past midnight).
# Run: godot --headless --path game -s ../tools/check_events.gd
extends SceneTree

var ev: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-10s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func nth(y: int, m: int, wd: int, n: int) -> int:  # day of month of the n-th weekday wd (0 = Sunday)
	var w1: int = Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": 1, "hour": 12})).weekday
	return 1 + (wd - w1 + 7) % 7 + 7 * (n - 1)

func year_for(m: int) -> int:
	return ev.epoch.year if m >= ev.epoch.month else ev.epoch.year + 1

func at(m: int, d: int, h: float):
	ev.set_date(year_for(m), m, d, h)
	for i in 20:
		await process_frame

func _initialize():
	ev = root.get_node_or_null("Events")
	if ev == null:  # until registered as an autoload
		ev = load("res://events/events.gd").new()
		root.add_child(ev)
	await process_frame
	ok("data", ev.defs.size() == 9 and ev.defs.values().all(func(e): return not e.content.is_empty()), "%d events, content merged; epoch %s" % [ev.defs.size(), ev.epoch])
	# Fall for Greenville
	await at(10, nth(year_for(10), 10, 6, 2), 12.0)
	var path: PackedVector2Array = ev.main_st_path(["hyatt_regency", "fluor_field"])
	var tents: Array = ev.props.get("fall_for_greenville", []).filter(func(n): return n.get_meta("kind") == "food_tent")
	var off: float = tents.map(func(n): return ev.dist_to_path(path, Vector2(n.position.x, n.position.z))).max() if tents.size() else INF
	var mid: Vector2 = ev.path_at(path, ev.path_len(path) / 2)[0]
	ok("ffg", "fall_for_greenville" in ev.active and ev.banner == "This weekend: Fall for Greenville", "%s  active=%s  banner='%s'" % [ev.date_text(), ev.active, ev.banner])
	ok("ffg_tents", tents.size() >= 150 and off < 8.0, "%d food tents along %d m of Main St (Hyatt to Fluor Field), max %.1f m off the centerline, %d stages" % [tents.size(), ev.path_len(path), off, ev.props.fall_for_greenville.filter(func(n): return n.get_meta("kind") == "stage").size()])
	var tent_mesh: MeshInstance3D = tents[0].find_child("FestivalMesh", true, false) if tents else null
	var twin_mesh: MeshInstance3D = tents[1].find_child("FestivalMesh", true, false) if tents.size() > 1 else null
	ok("festival_art", tent_mesh != null and tent_mesh.mesh.get_surface_count() > 0 and twin_mesh != null and twin_mesh.mesh == tent_mesh.mesh and tents[0].find_children("*", "Label3D", true, false).is_empty(),
		"authored canopy/counter geometry shared by tent row, no placeholder labels")
	ok("ffg_road", ev.road_closed(mid) and ev.is_road_closed(mid) and not ev.is_road_closed(mid + Vector2(600, 0)) and ev.crowd_at(mid) == 1.0, "Main St closed to ambient traffic at %s, open 600 m east; crowd %.1f" % [mid.round(), ev.crowd_at(mid)])
	# summer Friday fireworks at Fluor Field
	await at(7, nth(year_for(7), 7, 5, 2), 21.5)
	var ff: Vector2 = ev.xz_of("fluor_field")
	var fw: Array = root.get_tree().get_nodes_in_group("fireworks").filter(func(p): return p is GPUParticles3D and Vector2(p.global_position.x, p.global_position.z).distance_to(ff) < 200.0 and p.global_position.y > 60.0)
	ok("fireworks", "drive_game_night" in ev.active and fw.size() > 0, "%s 21:30  %d GPUParticles3D bursts over Fluor Field (launched %d), stadium lights %d" % [ev.date_text(), fw.size(), ev.fireworks, ev.props.drive_game_night.filter(func(n): return n.get_meta("kind") == "stadium_lights" and n.visible).size()])
	var au := root.get_node_or_null("Audio")
	ok("audio", au == null or (au.ballgames and au.played.any(func(x): return x.begins_with("fireworks_burst"))), "Audio.ballgames=%s, fireworks_burst played=%s" % [au.ballgames if au else "-", au.played.any(func(x): return x.begins_with("fireworks_burst")) if au else "-"])
	await at(7, nth(year_for(7), 7, 4, 2), 21.5)
	ok("no_fw_thu", "drive_game_night" in ev.active and ev.props.drive_game_night.filter(func(n): return n.get_meta("kind") == "fireworks" and n.visible).is_empty(), "Thursday game night: no fireworks launcher")
	# December 20, 19:00
	await at(12, 20, 19.0)
	var bridge: Array = ev.props.get("holiday_lights", []).filter(func(n): return n.get_meta("kind") == "string_lights" and n.visible and Vector2(n.position.x, n.position.z).length() < 60.0)
	ok("december", "holiday_lights" in ev.active and "ice_on_main" in ev.active and bridge.size() >= 12 and ev.lights_on(), "%s 19:00  bridge light strands on=%d  active=%s" % [ev.date_text(), bridge.size(), ev.active])
	ok("rink", ev._rink("ice_on_main") != null, "Ice on Main rink at %s (Peace Center plaza)" % [ev._rink("ice_on_main").position.round() if ev._rink("ice_on_main") else null])
	# a plain March weekday
	await at(3, nth(year_for(3), 3, 3, 2), 12.0)
	ok("march", (au == null or not au.ballgames) and ev.active.is_empty() and ev.banner == "" and ev.closed.is_empty() and root.get_tree().get_nodes_in_group("event_prop").filter(func(n): return not n.is_queued_for_deletion()).is_empty(), "%s  active=%s" % [ev.date_text(), ev.active])
	# rule spot checks
	var rules := [[5, nth(year_for(5), 5, 6, 3), 9.0, "saturday_market", true], [3, nth(year_for(3), 3, 6, 2), 9.0, "saturday_market", false],
		[5, nth(year_for(5), 5, 0, 2), 15.0, "artisphere", true], [12, nth(year_for(12), 12, 0, 1), 18.5, "christmas_parade", true],
		[1, 1, 0.2, "new_year_fireworks", true], [1, 20, 12.0, "ice_on_main", true], [2, 5, 12.0, "ice_on_main", false], [6, nth(year_for(6), 6, 6, 1), 20.0, "jazz_fest", true]]
	var hits := 0
	for r in rules:
		ev.set_date(year_for(r[0]), r[0], r[1], r[2])
		hits += int((r[3] in ev.active) == r[4])
		if (r[3] in ev.active) != r[4]: print("   rule miss: %s %s -> %s" % [ev.date_text(), r[3], ev.active])
	ok("rules", hits == rules.size(), "%d/%d (market May Sat / not March, Artisphere 2nd-weekend Sun, parade 1st Sun Dec 18:30, New Year 00:12 Jan 1, rink Jan / not Feb, Jazz Fest)" % [hits, rules.size()])
	ok("season", ev.season_for(10) == "fall" and ev.season_for(12) == "winter" and ev.season_for(7) == "summer" and ev.season_for(4) == "spring", "month -> season")
	# Free-play Events panel: every existing calendar event is selectable, with the normal world lifecycle.
	await at(3, nth(year_for(3), 3, 3, 2), 12.0)
	var options: Array = ev.event_options()
	var starts := []
	var ends := []
	ev.started.connect(func(id): starts.append(id))
	ev.ended.connect(func(id): ends.append(id))
	var override_ok: bool = ev.set_festival_override("fall_for_greenville")
	var first: bool = ev.active == ["fall_for_greenville"] and ev.props.get("fall_for_greenville", []).size() > 150 and ev.closed.size() > 0
	var first_props: Array = ev.props.get("fall_for_greenville", []).duplicate()
	ev.set_festival_override("artisphere")
	await process_frame
	var switched: bool = ev.active == ["artisphere"] and not ev.props.has("fall_for_greenville") and first_props.all(func(n): return not is_instance_valid(n))
	ok("override", override_ok and options.size() == ev.defs.size() and first and switched and "fall_for_greenville" in starts and "fall_for_greenville" in ends,
		"%d choices; Fall for Greenville -> Artisphere; prior props cleaned=%s road closures=%d" % [options.size(), switched, ev.closed.size()])
	var saved = JSON.parse_string(FileAccess.get_file_as_string(ev.OVERRIDE))
	var replay: Node = load("res://events/events.gd").new()
	replay.name = "EventsReload"
	root.add_child(replay)
	await process_frame
	var reloaded: bool = replay.festival_override == "artisphere"
	replay.queue_free()
	await process_frame
	ok("persist", saved is Dictionary and saved.get("id", "") == "artisphere" and reloaded, "saved override %s; new autoload reads it=%s" % [saved, reloaded])
	var rejected: bool = not ev.set_festival_override("not_an_event") and ev.active == ["artisphere"]
	ev.set_festival_override("")
	await process_frame
	ok("auto", rejected and ev.festival_override == "" and ev.active.is_empty() and ev.closed.is_empty() and ev.props.is_empty() and "artisphere" in ends,
		"invalid id rejected=%s; Auto restored March calendar active=%s props=%d" % [rejected, ev.active, ev.props.size()])
	print("EVENTS %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
