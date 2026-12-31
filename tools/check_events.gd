# Events calendar, standalone (no world build): Fall for Greenville on the second Saturday of October at
# 12:00 (active, food tents along Main St, road closed to ambient traffic, max crowd), a summer Friday at 21:30
# (fireworks bursts over Fluor Field), December 20 at 19:00 (Liberty Bridge lights on, Ice on Main rink),
# a plain March weekday (nothing active); plus rule spot checks (market, parade, New Year past midnight).
# Run: godot --headless --path game -s ../tools/check_events.gd
extends SceneTree
const LIBERTY := preload("res://world/liberty.gd")

var ev: Node
var bad := 0

func descendants(n: Node) -> Dictionary:
	var count := {"nodes": 1, "meshes": int(n is MeshInstance3D), "visible_meshes": int(n is MeshInstance3D and n.is_visible_in_tree()), "multimeshes": int(n is MultiMeshInstance3D)}
	for child in n.get_children():
		var part := descendants(child)
		for key in count: count[key] += part[key]
	return count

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
	var path: PackedVector2Array = ev.main_st_path(["Augusta Street", "North Street"])
	var tents: Array = ev.props.get("fall_for_greenville", []).filter(func(n): return n.get_meta("kind") == "food_tent")
	var off: float = tents.map(func(n): return ev.dist_to_path(path, Vector2(n.position.x, n.position.z))).max() if tents.size() else INF
	var mid: Vector2 = ev.path_at(path, ev.path_len(path) / 2)[0]
	ok("ffg", "fall_for_greenville" in ev.active and ev.banner == "This weekend: Fall for Greenville", "%s  active=%s  banner='%s'" % [ev.date_text(), ev.active, ev.banner])
	ok("ffg_tents", tents.size() >= 150 and off < 8.0, "%d food tents along %d m of Main St (Augusta St to North St), max %.1f m off the centerline, %d stages" % [tents.size(), ev.path_len(path), off, ev.props.fall_for_greenville.filter(func(n): return n.get_meta("kind") == "stage").size()])
	# b40: static festival furniture is batched: one MultiMesh per mesh per 96 m cell (events._batch_props)
	var batches: Array = ev.props.get("fall_for_greenville", []).filter(func(n): return n.get_meta("kind") == "_batch")
	var batched := 0
	for bt: MultiMeshInstance3D in batches: batched += bt.multimesh.instance_count
	var sign: Label3D = tents[0].find_child("EventSign", true, false) if tents else null
	var loose: int = tents.filter(func(n): return n.find_child("FestivalMesh", true, false) != null).size()
	ok("festival_art", batches.size() > 0 and batches.size() < 80 and batched >= tents.size() and loose == 0 and sign != null and sign.text.contains("FALL FOR GREENVILLE"),
		"%d props drawn by %d batched MultiMeshes (no per-tent mesh), branded event sign" % [batched, batches.size()])
	var fall_stages: Array = ev.props.get("fall_for_greenville",[]).filter(func(n): return n.get_meta("kind") == "stage")
	ok("stage cast",fall_stages.size() == 3 and fall_stages.all(func(n): return n.find_children("FestivalPerformer_*","Node3D",true,false).size() == 3),
		"%d festival stages with three dressed performers each" % fall_stages.size())
	var food_trucks: Array = ev.props.get("fall_for_greenville",[]).filter(func(n): return n.get_meta("kind") == "food_truck")
	print("FOOD SIGNS %d/%d" % [food_trucks.filter(func(n): return n.find_child("FallFoodTruckSign",true,false) != null).size(),food_trucks.size()])
	ok("food brand",food_trucks.size() >= 10 and food_trucks.all(func(n): return n.find_child("FallFoodTruckSign",true,false) != null),
		"%d Fall food trucks with readable event menus" % food_trucks.size())
	ok("ffg_road", ev.road_closed(mid) and ev.is_road_closed(mid) and not ev.is_road_closed(mid + Vector2(600, 0)) and ev.crowd_at(mid) == 1.0, "Main St closed to ambient traffic at %s, open 600 m east; crowd %.1f" % [mid.round(), ev.crowd_at(mid)])
	var near_camera := Camera3D.new()
	root.add_child(near_camera)
	near_camera.global_position = Vector3(mid.x,5.0,mid.y)
	near_camera.make_current()
	await process_frame
	if not ev.ablate_event_cast: ev._sync_nearby_cast()
	var near_cast: Array = ev.festival_cast.get("fall_for_greenville",[])
	var near_indices: Array = ev.festival_cast_indices.get("fall_for_greenville",[])
	var cast_ok: bool = near_cast.is_empty() and near_indices.is_empty() and ev.festival_walkers.has("fall_for_greenville")
	var mm: MultiMesh = ev.festival_crowds.fall_for_greenville.multimesh
	var before: Array = ev.festival_crowd_xforms.fall_for_greenville.duplicate()
	ev._clock += 2.0
	ev._update_festival_walkers()
	var moved := 0
	for i in before.size(): moved += int(ev.festival_crowd_xforms.fall_for_greenville[i].origin.distance_to(before[i].origin) > .5)
	ok("walking crowd", moved > 0 and mm.mesh.get_faces().size()/3<300, "%d festival figures near the camera move along the street (far ones stand, b40), fewer than 300 triangles each" % moved)
	ok("near cast",cast_ok,
		"%d dressed cast nodes replace %d nearby pooled figures (ablate=%s)" % [near_cast.size(),near_indices.size(),ev.ablate_event_cast])
	var budget := descendants(ev.root3d)
	print("EVENT BUDGET Fall: %d nodes, %d MeshInstance3D (%d visible), %d MultiMeshInstance3D; %d pooled figures, %d dressed cast visible" %
		[budget.nodes,budget.meshes,budget.visible_meshes,budget.multimeshes,ev.festival_crowds.fall_for_greenville.multimesh.instance_count,near_indices.size()])
	if not near_cast.is_empty():
		var one := descendants(near_cast[0])
		print("EVENT CAST SLOT: %d nodes, %d meshes (%d visible)" % [one.nodes,one.meshes,one.visible_meshes])
	near_camera.queue_free()
	# summer Friday fireworks at Fluor Field
	await at(7, nth(year_for(7), 7, 5, 2), 21.5)
	var ff: Vector2 = ev.xz_of("fluor_field")
	var fw: Array = root.get_tree().get_nodes_in_group("fireworks").filter(func(p): return p is GPUParticles3D and Vector2(p.global_position.x, p.global_position.z).distance_to(ff) < 200.0 and p.global_position.y > 60.0)
	ok("fireworks", "drive_game_night" in ev.active and fw.size() > 0, "%s 21:30  %d GPUParticles3D bursts over Fluor Field (launched %d), stadium lights %d" % [ev.date_text(), fw.size(), ev.fireworks, ev.props.drive_game_night.filter(func(n): return n.get_meta("kind") == "stadium_lights" and n.visible).size()])
	var drive_crowd: Node = ev.festival_crowds.get("drive_game_night")
	var fans: MultiMeshInstance3D = drive_crowd.get_node_or_null("FluorFieldFans") if drive_crowd else null
	var field_players: Array = drive_crowd.find_children("DriveFieldPlayer_*","Node3D",true,false) if drive_crowd else []
	# Dummy/headless RenderingServer does not return uploaded MultiMesh instance
	# transforms; the terrace positions need Metal image review.
	ok("drive fans",fans != null and fans.multimesh.instance_count == 576 and field_players.size() == 9,
		"%d terrace spectators; field cast=%d (placement awaits Metal)" % [fans.multimesh.instance_count if fans else 0,field_players.size()])
	var stadium: Transform3D = ev._lm_xf("fluor_field")
	var stand_camera := Camera3D.new()
	root.add_child(stand_camera)
	stand_camera.global_position = stadium * Vector3(30,5,41)
	stand_camera.make_current()
	await process_frame
	if not ev.ablate_event_cast:
		for i in ev._near_cast_cap(): ev._sync_nearby_cast()  # they are dressed one or two at a time
	var dressed_fans: Array = ev.festival_cast_indices.get("drive_game_night",[])
	ok("stand cast",dressed_fans.is_empty() if ev.ablate_event_cast or ev._near_cast_cap()==0 else dressed_fans.size() >= mini(8,ev._near_cast_cap()),
		"%d nearby seated fans use the dressed cast pool" % dressed_fans.size())
	stand_camera.queue_free()
	var au := root.get_node_or_null("Audio")
	ok("audio", au == null or (au.ballgames and au.played.any(func(x): return x.begins_with("fireworks_burst"))), "Audio.ballgames=%s, fireworks_burst played=%s" % [au.ballgames if au else "-", au.played.any(func(x): return x.begins_with("fireworks_burst")) if au else "-"])
	await at(7, nth(year_for(7), 7, 4, 2), 21.5)
	ok("no_fw_thu", "drive_game_night" in ev.active and ev.props.drive_game_night.filter(func(n): return n.get_meta("kind") == "fireworks" and n.visible).is_empty(), "Thursday game night: no fireworks launcher")
	# December 20, 19:00
	await at(12, 20, 19.0)
	var bridge_at: Vector2 = ev.xz_of("liberty_bridge")
	var bridge: Array = ev.props.get("holiday_lights", []).filter(func(n): return n.get_meta("kind") == "string_lights" and n.visible and Vector2(n.position.x, n.position.z).distance_to(bridge_at) < 60.0)
	ok("december", "holiday_lights" in ev.active and "ice_on_main" in ev.active and bridge.size() >= 12 and ev.lights_on(), "%s 19:00  bridge light strands on=%d  active=%s" % [ev.date_text(), bridge.size(), ev.active])
	ok("rink", ev._rink("ice_on_main") != null, "Ice on Main rink at %s (Peace Center plaza)" % [ev._rink("ice_on_main").position.round() if ev._rink("ice_on_main") else null])
	var rink_crowd: Node = ev.festival_crowds.get("ice_on_main")
	var skaters: MultiMeshInstance3D = rink_crowd.get_node_or_null("IceOnMainSkaters") if rink_crowd else null
	ok("rink skaters",skaters != null and skaters.multimesh.instance_count == 14,"%d skaters on rink" % [skaters.multimesh.instance_count if skaters else 0])
	var rink_camera := Camera3D.new()
	root.add_child(rink_camera)
	rink_camera.make_current()
	rink_camera.position = ev.ground(ev.xz_of(ev.defs.ice_on_main.place.point,ev.defs.ice_on_main.place.get("offset"))) + Vector3(-1, 3, 4)
	if not ev.ablate_event_cast and ev._near_cast_cap() > 0:
		for i in ev._near_cast_cap(): ev._sync_nearby_cast()
		var old_slots := {}
		for actor in ev.festival_cast.ice_on_main:
			if actor.visible: old_slots[actor.get_meta("spectator")] = actor
		rink_camera.position.x += 2.0
		ev._sync_nearby_cast()
		var shared := 0
		var stable := true
		for actor in ev.festival_cast.ice_on_main:
			if not actor.visible: continue
			var index: int = actor.get_meta("spectator")
			if not old_slots.has(index): continue
			shared += 1
			stable = stable and old_slots[index] == actor
		ok("rink cast",shared > 1 and stable,"%d spectators keep their actors as distance order changes" % shared)
	rink_camera.queue_free()
	# a plain March weekday
	await at(3, nth(year_for(3), 3, 3, 2), 12.0)
	ok("march", (au == null or not au.ballgames) and ev.active.is_empty() and ev.banner == "" and ev.closed.is_empty() and root.get_tree().get_nodes_in_group("event_prop").filter(func(n): return not n.is_queued_for_deletion()).is_empty(), "%s  active=%s" % [ev.date_text(), ev.active])
	# rule spot checks
	var rules := [[5, nth(year_for(5), 5, 6, 3), 9.0, "saturday_market", true], [3, nth(year_for(3), 3, 6, 2), 9.0, "saturday_market", false],
		[5, nth(year_for(5), 5, 0, 2), 15.0, "artisphere", true], [12, nth(year_for(12), 12, 6, 1), 18.5, "christmas_parade", true], [12, nth(year_for(12), 12, 0, 1), 18.5, "christmas_parade", false], [10, nth(year_for(10), 10, 6, 2), 9.0, "saturday_market", false], [5, nth(year_for(5), 5, 0, 2) - 2, 13.0, "artisphere", true],
		[1, 1, 0.2, "new_year_fireworks", true], [1, 20, 12.0, "ice_on_main", true], [2, 5, 12.0, "ice_on_main", false], [6, nth(year_for(6), 6, 6, 1), 20.0, "jazz_fest", true]]
	var hits := 0
	for r in rules:
		ev.set_date(year_for(r[0]), r[0], r[1], r[2])
		hits += int((r[3] in ev.active) == r[4])
		if (r[3] in ev.active) != r[4]: print("   rule miss: %s %s -> %s" % [ev.date_text(), r[3], ev.active])
	ok("rules", hits == rules.size(), "%d/%d (market May Sat / not March, Artisphere 2nd-weekend Sun, parade 1st Sat Dec 18:30 / not Sun, no market on the FFG Saturday, Artisphere Mother's Day Fri, New Year 00:12 Jan 1, rink Jan / not Feb, Jazz Fest)" % [hits, rules.size()])
	await at(6,nth(year_for(6),6,6,1),20.0)
	var jazz_stage: Node3D = ev.props.get("jazz_fest",[]).filter(func(n): return n.get_meta("kind") == "stage").front()
	ok("jazz brand",jazz_stage.find_child("JazzFestBackdrop",true,false) != null,"Jazz Fest stage backdrop at the Peace Center")
	var jazz_inv: Transform3D = jazz_stage.global_transform.affine_inverse()
	var jazz_audience: Array = ev.festival_crowd_xforms.get("jazz_fest",[])
	ok("jazz crowd",jazz_audience.size() >= 38 and jazz_audience.all(func(xf): return (jazz_inv*xf.origin).z < -6.0),
		"%d spectators gathered in front of the stage" % jazz_audience.size())
	await at(1,1,0.2)
	var bridge_inv: Transform3D = ev._lm_xf("liberty_bridge").affine_inverse()
	var bridge_figures: Array = ev.festival_crowd_xforms.get("new_year_fireworks",[])
	var on_bridge: bool = bridge_figures.size() >= 30 and bridge_figures.all(func(xf):
		var q: Vector3 = bridge_inv * xf.origin
		var a: Vector2 = LIBERTY.where(q)
		return a.x > LIBERTY.EAST and a.x < LIBERTY.WEST and absf(q.y-LIBERTY.deck_y(a.x)) < 0.1 and absf(a.y) > 1.1 and absf(a.y) < LIBERTY.WALK)
	ok("NYE bridge",on_bridge,"%d spectators along both rails of the Liberty Bridge, its middle free" % bridge_figures.size())
	await at(12, nth(year_for(12),12,6,1),18.5)
	var band: Array = ev.props.get("christmas_parade",[]).filter(func(n): return n.get_meta("kind") == "marcher")
	ok("parade band",band.size() == 36 and band.all(func(n): return n.find_child("ParadeBandMember",true,false) != null and n.find_child("ParadeInstrument",true,false) != null),
		"%d dressed band members with instruments" % band.size())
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
	var first_crowd: Node = ev.festival_crowds.get("fall_for_greenville")
	ok("festival crowd", first_crowd is MultiMeshInstance3D and first_crowd.multimesh.instance_count >= 100,
		"%d pooled spectators" % [first_crowd.multimesh.instance_count if first_crowd else 0])
	var first_props: Array = ev.props.get("fall_for_greenville", []).duplicate()
	ev.set_festival_override("artisphere")
	await process_frame
	var switched: bool = ev.active == ["artisphere"] and not ev.props.has("fall_for_greenville") and first_props.all(func(n): return not is_instance_valid(n)) and not is_instance_valid(first_crowd)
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
