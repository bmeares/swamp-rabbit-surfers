extends SceneTree
# b36 DISTRICT checks (docs/CHECKPOINT-b36-district.md): the site fit, the before / site / built world states and the
# FIXES lot API, the sign prompt, Build the District stage by stage (clear, garage, conference, hotel, offices, homes,
# park, reveal), checkpoints (leave and resume), placement rules (pads, stars, park land, overlaps, a clear spot
# always exists), until_stage, the save on disk, old saves (mark_built), the collection provider, and replay.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://district/tests/check_b36_district.gd
# Stills (a GPU: the Mac): add `-- --render --out=/abs/dir`.
var main: Node
var p: Node3D
var dist: Node
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b36_district"

func check(ok: bool, label: String):
	print("B36D ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func secs(t: float):
	var end := Time.get_ticks_msec() + t * 1000.0
	while Time.get_ticks_msec() < end: await process_frame

func settle(t := 3.0):
	if not render: return
	await secs(t)
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func shot(name: String, hide_ui := false):
	if not render: return
	var hidden := []
	if hide_ui:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				hidden.append(c)
				c.visible = false
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("B36D still ", name)
	for c in hidden: c.visible = true

func look(from: Vector3, at: Vector3, fov := 55.0):
	if not render: return
	var cam = main.get_node_or_null("b36d_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b36d_cam"
		cam.far = 4000.0
		main.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func unlook():
	var cam = main.get_node_or_null("b36d_cam")
	if cam: cam.free()

func w3(uv: Vector2, h := 0.0) -> Vector3:
	var q: Vector2 = dist.to_world_uv(uv)
	return Vector3(q.x, dist.gy(q) + h, q.y)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	root.disable_3d = false
	await frames(5)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.0)
	main.env.set_season("fall")
	main.save.erase("district")
	main.save.done = []
	main.save.free_play = false
	main.save.bucks = 100
	main.econ[1] = main.save
	dist = get_first_node_in_group("district")
	check(dist != null and dist.is_in_group("collection_provider"), "the District node is in groups district + collection_provider")
	if dist == null:
		_finish()
		return
	var t0 := Time.get_ticks_msec()
	while not dist._ready_world and Time.get_ticks_msec() - t0 < 20000: await process_frame
	check(dist._ready_world, "the district saw the world ready")
	var w: Node = main.get_node("World")

	# ------------------------------------------------------------------ the site fit
	dist._ensure_site()
	check(absf(float(dist.site.acres) - 6.0) < 0.5, "the parcel is about six acres (%.2f)" % float(dist.site.acres))
	check(not ("cars" in dist) and not ("jobs" in dist) and not dist.has_method("tow_blocker"), "no towing anywhere: the District has no cars or tow jobs")
	check(dist.patches.size() >= 8, "asphalt patches %d" % dist.patches.size())
	# drainage order: every patch drains to a strictly lower one (or is a low end); the chains end; the lowest is free
	var low_ends := 0
	var chains_ok := true
	var by_id := {}
	for pa in dist.patches: by_id[pa.id] = pa
	for pa in dist.patches:
		if str(pa.below) == "": low_ends += 1
		else:
			var nb: Dictionary = by_id[pa.below]
			if not (dist._drain_key(nb) < dist._drain_key(pa)): chains_ok = false
	check(chains_ok and low_ends >= 1 and low_ends < dist.patches.size(), "drainage order: each patch drains downhill; %d low ends of %d patches" % [low_ends, dist.patches.size()])
	var zones_ok: bool = dist.zones.size() >= 4 and dist.zones.size() < dist.patches.size()
	for z in dist.zones:
		var zb: Dictionary = dist.zone_by_id(str(z.below))
		if not zb.is_empty() and not (dist._zone_key(zb) < dist._zone_key(z)): zones_ok = false
	check(zones_ok and dist.pole_groups.size() >= 2 and dist.pole_groups.size() < dist.poles.size(), "b37 fewer, bigger jobs: %d asphalt zones (of %d patches), %d pole stands (of %d poles), every zone drains downhill" % [dist.zones.size(), dist.patches.size(), dist.pole_groups.size(), dist.poles.size()])
	check(dist.poles.size() > 5 and dist.olds.size() == 3 and dist.kiosks.size() == 2, "poles %d, old buildings %d, kiosks %d" % [dist.poles.size(), dist.olds.size(), dist.kiosks.size()])
	var inside := true
	for b in dist.data.buildings:
		var pad := Vector2(float(b.pad.u), float(b.pad.v))
		for poly in dist.VIEW.KIT.footprints(b):
			for q in poly:
				if not Geometry2D.is_point_in_polygon(pad + q, dist.ring_local): inside = false
	check(inside, "every planned footprint is inside the site ring")
	var world_cars: Array = w.district_cars_in(dist.ring) if w.has_method("district_cars_in") else []
	var q_lot: Vector2 = Vector2(world_cars[0].origin.x, world_cars[0].origin.z) if not world_cars.is_empty() else dist.patches[0].xz
	check(w.has_method("set_district_cleared"), "FIXES's World.set_district_cleared exists")

	# ------------------------------------------------------------------ before
	check(dist.presentation() == "before" and dist.view != null and dist.view.items.has("sign") and dist.view.items.has("kiosk_0"), "before: the real lot plus kiosks and the Future home sign")
	check(not (w.has_method("district_hidden") and w.district_hidden("cars", q_lot)), "before: the World's own parked cars are shown")
	var sign: Node3D = dist.view.items.get("sign")
	var lbls := sign.find_children("*", "Label3D", true, false) if sign else []
	var stext := ""
	for l in lbls: stext += str(l.text) + " "
	check("Future home of the" in stext and "Falls Park Conference District" in stext, "the sign reads 'Future home of the Falls Park Conference District'")
	var sq: Vector2 = dist.sign_xz()
	await main.teleport(Vector3(sq.x, dist.gy(sq) + 0.4, sq.y + 3.0))
	await frames(20)
	check(dist.prompt(p).contains("Future home"), "near the sign before the story: the prompt names the future district (%s)" % dist.prompt(p))
	check(not dist.use(p), "Use at the sign does nothing before it is unlocked")
	if render:
		main.env.set_hour(15.0)
		look(w3(Vector2(170, 175), 70.0), w3(Vector2(70, 30)), 50.0)
		await settle(4.0)
		await shot("01_before_lot", true)
		look(w3(Vector2(66, 132), 2.0), Vector3(sq.x, dist.gy(sq) + 2.2, sq.y), 45.0)
		await settle(1.0)
		await shot("02_future_home_sign", true)
		unlook()

	# ------------------------------------------------------------------ clear (with a checkpoint)
	dist.unlock()
	check(dist.prompt(p).begins_with("F: Build the District"), "unlocked: 'F: Build the District · Clear the old lot'")
	check(dist.use(p) and dist.active(), "Use at the sign opens Build the District")
	await frames(10)
	var m: Node = dist.mode
	check(main.lifestyle.panel == m.ui and root.get_node("ControllerUI").blocks_gameplay(), "the mode's UI is the open screen (gameplay blocked)")
	check(p.parked, "the rider is parked while building")
	check(dist.presentation() == "site", "the world shows the construction site")
	check(w.district_hidden("cars", q_lot) and w.district_hidden("lamps", dist.poles[0].xz), "the lot is closed and empty: the World hides its cars (no replicas, no towing) and lamps %s %s" % [q_lot, dist._host_parts])
	check(dist.view.items.has("closed_sign") and dist.view.items.has("sign"), "a 'Lot closed for construction' sign stands by the Future home sign")
	check(not dist.view.items.has("bin_lamp_yard"), "no salvage bins any more: the machines haul everything")
	for mk in ["wrecker", "bulldozer", "dump_truck"]:
		var mn: Node3D = dist.VIEW.KIT.call(mk)
		check(mn != null and mn.get_child_count() >= 1, "the %s kit builds" % mk)
		mn.free()
	check(m.stage == "clear" and m.tasks.size() >= 8 and m.tasks.size() <= 30 and m.tasks.all(func(t): return t.kind in ["poles", "kiosk", "old", "zone"]), "stage 1: clear, %d big jobs (wrecking ball and bulldozer), none of them towing" % m.tasks.size())
	var blocked: Array = m.tasks.filter(func(t): return t.kind == "zone" and t.get("blocked", false))
	check(not blocked.is_empty(), "an uphill zone waits for the zone below it (%d)" % blocked.size())
	if render:
		await settle(2.0)
		await shot("03_mode_clear_start")
	# work half the stage, then leave
	check(str(blocked[0].get("why", "")).contains("zone below"), "a waiting zone says why (%s)" % blocked[0].get("why", ""))
	var free_asp: Array = m.tasks.filter(func(t): return t.kind == "zone" and not t.get("blocked", false))
	check(not free_asp.is_empty(), "the low end can come up straight away (%d zones)" % free_asp.size())
	var before_done: int = dist.state().done.size()
	m.cursor = blocked[0].xz
	m.hover = blocked[0]
	m.act()
	check(dist.state().done.size() == before_done, "an uphill zone stays put (free retry, nothing lost)")
	# a wrecking-ball job saves at once and the machines play it out
	var pole_t: Dictionary = m.tasks.filter(func(t): return t.kind == "poles")[0]
	m.cursor = pole_t.xz
	m.hover = pole_t
	m._hold_cd = 0.0
	m.act()
	check(pole_t.members.all(func(i): return dist.state().done.has(i)) and m._anim_jobs >= 1, "one tap: the wrecking ball takes the whole pole stand (%d poles) and a truck is on its way" % pole_t.members.size())
	var half: int = m.tasks.size() / 2
	for i in half:
		await _do_next(m, ["poles", "kiosk", "old"])
	var done_n: int = dist.state().done.size()
	check(done_n >= half - 1, "half the clear stage done (%d saved)" % done_n)
	if render:
		await secs(1.0)
		await shot("04_mode_clear_half")
	m.leave()
	await frames(10)
	check(not dist.active() and not p.parked and main.lifestyle.panel == null, "Leave closes the mode and frees the rider")
	var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk is Dictionary and disk.get("district", {}).get("done", {}).size() == done_n, "the checkpoint is on disk (%d tasks)" % done_n)
	check(dist.presentation() == "site" and w.district_hidden("cars", q_lot), "after leaving mid-clear the world keeps the half-cleared site")
	check(dist.view.items.has("sign") and dist.view.items.has("closed_sign"), "the Future home sign and the Lot closed sign stay up during construction")
	if render:
		look(w3(Vector2(52, 150), 2.2), w3(Vector2(70, 130), 2.0), 50.0)
		await settle(2.0)
		await shot("04b_lot_closed_sign", true)
		look(w3(Vector2(170, 175), 70.0), w3(Vector2(70, 30)), 50.0)
		await settle(2.0)
		await shot("04c_lot_closed_empty", true)
		unlook()
	check(dist.start_build({}) and dist.active(), "start again")
	await frames(10)
	m = dist.mode
	check(m.stage == "clear" and m.tasks.size() > 0, "resumed in clear with %d left" % m.tasks.size())
	var guard := 0
	while m.stage == "clear" and guard < 4000 and is_instance_valid(m):
		await _do_next(m, [])
		guard += 1
	check(m.stage == "dig", "the clear stage is done -> the garage (%d steps)" % guard)
	check(dist.progress().surface_spaces == 0, "no surface spaces left")
	check(w.district_hidden("buildings", dist.olds[0].xz), "the old low buildings are hidden in the World")

	# ------------------------------------------------------------------ dig
	if render:
		await settle(1.0)
		await shot("05_mode_dig_start")
	guard = 0
	var dig_blocked: Array = m.tasks.filter(func(t): return t.get("blocked", false))
	check(dig_blocked.size() == 2, "two bays wait until a bay that reaches the Calvin St ramp is dug (%d)" % dig_blocked.size())
	while m.stage == "dig" and guard < 200:
		var open_bays: Array = m.tasks.filter(func(t): return not t.get("blocked", false))
		if open_bays.is_empty(): break
		var t: Dictionary = open_bays[0]
		m.cursor = t.xz
		for k in 8:
			m._dig_hold(t, 0.3)
			if m.stage != "dig" or not m.tasks.any(func(x): return x.id == t.id): break
		await frames(2)
		if guard == 1 and render:
			await shot("06_mode_dig_half")
		guard += 1
	check(dist.progress().underground == 1250, "the garage is dug: 1,250 spaces underground")
	check(m.stage == "conference", "-> raise the conference center")

	# ------------------------------------------------------------------ the buildings
	var stages_seen := []
	guard = 0
	var off_pad_done := false
	while m.building_stage() and guard < 40:
		if not stages_seen.has(m.stage): stages_seen.append(m.stage)
		var id: String = m.sel_building
		var b: Dictionary = dist.spec(id)
		# rule checks once, on the first building
		if guard == 0:
			check(m.placement_problem(id, 300.0, 0.0, 0.0) != "", "off the site: refused (%s)" % m.placement_problem(id, 300.0, 0.0, 0.0))
			var lawn: Vector2 = dist.lawn_centre(dist.data.park.lawns[0])
			check(m.placement_problem(id, lawn.x, lawn.y, 0.0).length() > 0, "on park land: refused")
		if guard == 0:
			check(fposmod(m.g_rot - float(b.pad.rot), 360.0) > 1.0, "a new building arrives turned: orientation is part of the fit")
			m.cursor = dist.to_world_uv(Vector2(float(b.pad.u) + 1.0, float(b.pad.v) - 0.8))
			m._mouse_used = true
			m._ghost_follow()
			check(m.ghost_medal != "gold", "on the pad but turned wrong: no gold (%s, %.2f)" % [m.ghost_medal, m.ghost_iou])
		if id == "office_2" and not off_pad_done:
			# anything is fine: put Office 2 eight metres off its pad (a lesser fit), the rest on their pads
			var spot := {"u": float(b.pad.u) - 4.0, "v": float(b.pad.v), "rot": float(b.pad.rot)}
			if m.placement_problem(id, spot.u, spot.v, spot.rot) != "": spot = m.find_spot(id)
			m.cursor = dist.to_world_uv(Vector2(spot.u, spot.v))
			m.g_rot = spot.rot
			off_pad_done = true
		else:
			m.cursor = dist.to_world_uv(Vector2(float(b.pad.u) + 0.7, float(b.pad.v) - 0.6))  # near enough: the magnet settles it
			m.g_rot = float(b.pad.rot)
		m._mouse_used = true
		m._ghost_follow()
		var stars_before := int(m.S.stars)
		var medal: String = m.ghost_medal
		while m.busy > 0.0: await process_frame
		if not m.ghost_ok: print("B36D placement problem for ", id, ": ", m.ghost_reason)
		m.place()
		check(m.S.placed.has(id), "%s placed (%s fit, %.2f)" % [b.name, medal if medal != "" else "no", float(m.S.placed[id].get("iou", 0.0)) if m.S.placed.has(id) else 0.0])
		check(int(m.S.stars) == stars_before + dist.medal_stars(medal), "stars follow the fit medal")
		if id != "office_2": check(medal == "gold", "%s: gold on its pad" % b.name)
		if render and guard < 3:
			await secs(1.6)
			await shot("07_rising_%s" % id)
		await secs(0.7 if not render else 3.8)
		if not m.building_stage() or m.sel_building == "":
			await secs(5.8)
		guard += 1
	check(stages_seen == ["conference", "hotel", "offices", "homes"], "the plan order: %s" % [stages_seen])
	check(dist.view.items.has("skybridge"), "the sky bridge joins the Hotel Annex to the hotel across Falls St")
	check(m.stage == "park", "-> grow the Open Park")
	# a clear spot always exists, even with the pads taken
	var any_spot: Dictionary = m.find_spot("office_1")
	check(not any_spot.is_empty(), "find_spot still finds somewhere (pads taken): %s" % [any_spot])

	# ------------------------------------------------------------------ park
	if render:
		await settle(1.0)
		await shot("08_mode_park_start")
	var ov: Array = m.tasks.filter(func(t): return t.kind == "overlook")
	check(not ov.is_empty() and ov[0].get("blocked", false), "the overlook waits for the path to the Reedy")
	var dec: Array = []
	var decoy_tested := false
	guard = 0
	while m.stage == "park" and not m.finished and guard < 200:
		dec = m.tasks.filter(func(t): return t.get("decoy", false))
		if not dec.is_empty() and not decoy_tested:
			var before_paths: Dictionary = m.S.paths.duplicate()
			m.cursor = dec[0].xz
			m.hover = dec[0]
			m.act()
			check(m.S.paths == before_paths and int(m.S.get("path_missteps", 0)) >= 1, "a leg steeper than 1:12 is refused (%s, %.0f%%)" % [dec[0].label, 100.0 * dist.path_grade(dist._v2(dist.data.park.paths[1].nodes[int(m.S.paths.get(dec[0].path, 0))]), dist._v2(dec[0].uv))])
			decoy_tested = true
		var real: Array = m.tasks.filter(func(t): return not t.get("decoy", false))
		m.tasks = real
		await _do_next(m, ["lawn", "tree", "path"])
		if guard == 8 and render:
			await secs(1.0)
			await shot("09_mode_park_trees")
		guard += 1
	check(m.finished, "the park is done -> the reveal (%d steps)" % guard)
	check(dist.is_built() and dist.state().stage == "done", "the district is built and saved")
	check(m.ui.summary_open(), "the summary card is up")
	var md: Dictionary = dist.district_medal()
	check(int(main.save.bucks) == 100 + int(dist.data.meter.medals.bucks[str(md.medal)]), "the %s district medal paid %d Rabbit Bucks once (%d stars, clear %s, %d people)" % [md.medal, int(main.save.bucks) - 100, md.stars, md.clear, md.people])
	if render:
		await secs(3.0)
		await shot("10_mode_summary")
	m.ui.close_summary()
	await frames(10)
	check(not dist.active() and not p.parked, "Open the district closes the mode")

	# ------------------------------------------------------------------ after
	check(dist.presentation() == "built", "the world shows the finished district")
	check(w.district_hidden("cars", q_lot) and w.district_hidden("buildings", dist.olds[0].xz) and w.district_hidden("lamps", dist.poles[0].xz), "the lot, its cars, lamps and old buildings are gone from the World")
	print("B36D lawn shade trees: ", dist.view.lawn_trees)
	check(dist.view.lawn_trees >= 8, "the lawns carry shade trees (%d)" % dist.view.lawn_trees)
	check(not dist.view.items.has("sign") and dist.view.items.has("plaque") and dist.view.items.has("overlook"), "the sign is replaced by the district plaque; the overlook stands")
	var nb := 0
	for id in dist.state().placed:
		if dist.view.items.has("bld_" + str(id)): nb += 1
	check(nb == dist.data.buildings.size(), "all %d buildings stand" % nb)
	disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk is Dictionary and bool(disk.get("district", {}).get("built", false)), "built is on disk")
	# colliders: a ray down onto the Grand Ballroom roof hits it
	var gb: Vector3 = w3(Vector2(68, 34), 80.0)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(gb, gb + Vector3.DOWN * 120.0))
	check(not hit.is_empty() and hit.position.y > dist.gy(Vector2(gb.x, gb.z)) + 10.0, "the Grand Ballroom has a solid roof (%s)" % (str(hit.position.y) if not hit.is_empty() else "no hit"))
	if render:
		main.env.set_hour(15.5)
		look(w3(Vector2(160, 190), 90.0), w3(Vector2(70, 30)), 50.0)
		await settle(4.0)
		await shot("11_built_day", true)
		look(w3(Vector2(122, 178), 26.0), w3(Vector2(80, 112), 2.0), 55.0)
		await settle(2.0)
		await shot("12_open_park", true)
		look(w3(Vector2(78, 232), 9.0), w3(Vector2(97, 192), 2.0), 55.0)
		await settle(2.0)
		await shot("13_reedy_overlook", true)
		look(w3(Vector2(215, 160), 52.0), w3(Vector2(100, 120), 0.0), 60.0)
		await settle(2.0)
		await shot("13b_falls_park_expansion", true)
		look(w3(Vector2(8, 150), 15.0), w3(Vector2(10, 98), 9.0), 58.0)
		await settle(2.0)
		await shot("14_sky_bridge", true)
		main.env.set_hour(21.5)
		await secs(1.0)
		look(w3(Vector2(160, 190), 90.0), w3(Vector2(70, 30)), 50.0)
		await settle(3.0)
		await shot("15_built_night", true)
		look(w3(Vector2(122, 178), 26.0), w3(Vector2(80, 112), 2.0), 55.0)
		await settle(1.0)
		await shot("16_open_park_night", true)
		main.env.set_hour(15.0)
		unlook()

	# ------------------------------------------------------------------ the crew's quotes and the district tour (stills)
	if render:
		main._ensure_cutscenes()
		var cs = main.cutscenes
		await main.teleport(Vector3(sq.x + 2.0, dist.gy(sq) + 0.4, sq.y + 3.0))
		await frames(20)
		for pair in [["district:plan_review", 1, "17_shannon_quote"], ["post:q_knox_district", 2, "18_knox_quote"]]:
			cs.play(pair[0], Callable(), true)
			var tw := Time.get_ticks_msec()
			while not (cs.active() and cs.view) and Time.get_ticks_msec() - tw < 8000: await process_frame
			for k in int(pair[1]):
				await secs(2.0)
				cs.view.finish_typing()
				cs.view.advanced.emit()
			await secs(3.5)
			cs.view.finish_typing()
			await secs(0.6)
			await shot(str(pair[2]))
			cs.view.skipped.emit()
			tw = Time.get_ticks_msec()
			while cs.active() and Time.get_ticks_msec() - tw < 8000: await process_frame
		cs.tour_wait_ms = 14000
		cs.play("district:one_more", Callable(), true)
		var last := ""
		var tt := Time.get_ticks_msec()
		while cs.active() and Time.get_ticks_msec() - tt < 240000:
			if cs.tour_shot != "" and cs.tour_shot != last:
				last = cs.tour_shot
				var tf := Time.get_ticks_msec()
				while cs.view and cs.view.fade.color.a > 0.05 and Time.get_ticks_msec() - tf < 20000: await process_frame
				await secs(2.5)
				await shot("19_tour_" + last)
			await process_frame
		while cs.active(): await process_frame

	# ------------------------------------------------------------------ old saves, until_stage, collection, replay
	var sections: Array = dist.collection_sections()
	check(sections.size() == 3 and sections[0].rows.size() == dist.data.stages.size(), "collection_sections: stages, buildings, the meter")
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	check(dist.presentation() == "before" and not w.district_hidden("cars", q_lot), "a reset save shows the real lot again")
	dist.mark_built()
	check(dist.is_built() and dist.presentation() == "built" and dist.state().placed.size() == dist.data.buildings.size(), "mark_built (old saves that finished Knox): the planners' layout stands")
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	var stage_cb := []
	check(dist.start_build({"until_stage": "clear", "on_stage": func(s): stage_cb.append(s)}), "start with until_stage = clear")
	await frames(5)
	m = dist.mode
	guard = 0
	while dist.active() and guard < 4000:
		await _do_next(m, [])
		guard += 1
	await secs(2.0)
	check(not dist.active() and stage_cb == ["clear"] and dist.stage() == "dig", "until_stage stops after the clear stage (%s, stage %s)" % [stage_cb, dist.stage()])
	# ------------------------------------------------------------------ Knox's chapter drives the mode (end to end)
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	var c = main.content
	main.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
	main.save.story_completed = main.save.done.duplicate()
	main.save.quests = {"q_knox_district": {"step": 1, "n": 0.0, "v": 36}}
	main._ensure_cutscenes()
	var cs2 = main.cutscenes
	main.save.get_or_add("cutscenes_seen", []).erase("district:groundbreaking")
	var site_at = c.place("story:district_site")
	await main.teleport(site_at)
	await frames(10)
	await secs(0.7)
	check(dist.presentation() == "site" and dist.view.pres == "site" and dist.view.items.has("closed_sign") and w.district_hidden("cars", q_lot), "Knox's Break ground step: the lot is already closed and empty before the groundbreaking (%s)" % dist.view.pres)
	check(main.lifestyle.civic_target(p) == "q_knox_district" and dist.prompt(p) == "", "at the sign the Knox step owns the prompt (%s)" % main.lifestyle.prompt(p))
	check(main.world_missions.use_step("q_knox_district"), "Use at the sign starts Break ground")
	var t1 := Time.get_ticks_msec()
	while not cs2.active() and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(cs2.playing == "district:groundbreaking", "the groundbreaking scene plays first (%s)" % cs2.playing)
	var mus = root.get_node("Audio").get("music")
	check((mus != null and mus.has_method("stop_story") and not mus._stack.is_empty()) or (dist._amb != null and dist._amb.playing), "a calm track plays under the crew scene (AUDIO's one-track arbiter, ambience only)")
	await secs(0.5)
	check(dist.meeting_zones.has("district_scene"), "the crew scene keeps walkers out round the sign (zones %s)" % [dist.meeting_zones.keys()])
	var stray := 0
	for id in main.content.npcs:
		var nn: Node3D = main.content.npcs[id]
		if id not in dist.CREW and is_instance_valid(nn) and nn.visible and Vector2(nn.global_position.x, nn.global_position.z).distance_to(dist.sign_xz()) < dist.SCENE_R: stray += 1
	check(stray == 0, "no wandering resident inside the scene zone (%d)" % stray)
	await secs(1.0)
	if cs2.view: cs2.view.skipped.emit()
	t1 = Time.get_ticks_msec()
	while not dist.active() and Time.get_ticks_msec() - t1 < 10000: await process_frame
	check(dist.active() and dist.mode.stage == "clear", "then Build the District opens on the clear stage")
	m = dist.mode
	guard = 0
	while dist.active() and guard < 4000:
		await _do_next(m, [])
		guard += 1
	await secs(2.5)
	check(not dist.active() and dist.stage() == "conference", "it closes after the garage (stage %s)" % dist.stage())
	check(int(main.save.quests.get("q_knox_district", {}).get("step", -1)) == 2, "Knox's chapter moves on to the conference center (step %s)" % [main.save.quests.get("q_knox_district", {}).get("step", -1)])
	await secs(0.5)
	check(not dist.meeting_zones.has("district_scene"), "the zone lifts after the scene")
	# the walk-up to Knox's last talk: a zone round Knox while the rider is near
	main.save.quests = {"q_knox_district": {"step": 5, "n": 0.0, "v": 36}}
	var kxz: Vector2 = dist._knox_spot()
	await main.teleport(main.ground(kxz + Vector2(20, 0)))
	await secs(0.6)
	check(dist.meeting_zones.has("knox_meeting"), "walking up to Knox for the last talk clears his meeting area (%s)" % [dist.meeting_zones.keys()])
	# the zone is live in the Crowd: a walker placed inside it is removed, one outside stays (zone counts alone proved nothing)
	var crowd := root.get_node_or_null("Crowd")
	check(crowd != null and crowd.exclusion_zones().has("knox_meeting"), "the Crowd holds the knox_meeting exclusion zone while the meeting is due")
	if crowd:
		var in_a: Dictionary = crowd._agent("ped", "sidewalk", kxz + Vector2(10, 5))
		var out_a: Dictionary = crowd._agent("ped", "sidewalk", kxz + Vector2(140, 0))
		var n0: int = crowd.agents.size()
		await secs(1.5)
		check(in_a.dead and not out_a.dead, "a walker placed in the active zone is removed (dead %s), one 140 m away stays (dead %s)" % [in_a.dead, out_a.dead])
		check(crowd.in_exclusion(kxz + Vector2(10, 5)) and not crowd.in_exclusion(kxz + Vector2(140, 0)), "in_exclusion agrees (%d agents before, %d after)" % [n0, crowd.agents.size()])
		crowd.despawn(out_a)
	await main.teleport(main.ground(kxz + Vector2(400, 0)))
	await secs(0.6)
	check(not dist.meeting_zones.has("knox_meeting"), "riding away lifts it")
	main.save.quests = {}
	dist.mark_built()
	check(dist.start_build({"replay": true}) and dist.mode.replay, "a built district can be rebuilt for fun (replay)")
	await frames(5)
	dist.mode.leave()
	await frames(5)
	check(dist.is_built() and dist.presentation() == "built", "leaving a replay keeps the built district")
	await b37_tests()
	_finish()

# Work the nearest job of the preferred kinds (any kind if none): cursor on it, act.
func _do_next(m: Node, kinds: Array):
	if not is_instance_valid(m) or m.tasks.is_empty():
		await frames(2)
		return
	var pick := {}
	for t in m.tasks:
		if t.get("blocked", false): continue
		if kinds.is_empty() or t.kind in kinds:
			pick = t
			break
	if pick.is_empty():
		for t in m.tasks:
			if not t.get("blocked", false):
				pick = t
				break
	if pick.is_empty():
		await frames(2)
		return
	m.cursor = pick.xz
	m._mouse_used = true
	m.hover = pick
	if str(pick.get("bin", "")) != "": m.bin = str(pick.bin)
	m._hold_cd = 0.0
	if pick.kind == "dig":
		for k in 8: m._dig_hold(pick, 0.3)
	else:
		m.act()
	await frames(2)


# ------------------------------------------------------------------ b37: placement can never block a building
func b37_tests():
	print("B37D --- placement guarantee")
	var ids: Array = []
	for b in dist.data.buildings: ids.append(str(b.id))
	var empty_plan: Dictionary = dist.plan_layout({}, ids)
	check(bool(empty_plan.ok) and empty_plan.layout.size() == ids.size(), "every building has a home on the empty site (its own pad)")
	var pads_ok := true
	var cur := {}
	for id in ids:
		var pp: Dictionary = dist.pad_placement(id)
		if dist.placement_problem_in(cur, id, pp.u, pp.v, pp.rot) != "": pads_ok = false
		cur[id] = pp
	check(pads_ok, "the planners' pads are inside the site, off the park land and never overlap each other")
	# massing (Bennett: the finished district read as generic tall boxes): conference 3-4 storeys, offices 8-12, homes 5-7
	var st_ok := true
	for pair in [["grand_ballroom", 3.0, 4.5], ["junior_ballroom", 3.0, 4.5], ["office_1", 8.0, 12.0], ["office_2", 8.0, 12.0], ["multifamily", 5.0, 7.0]]:
		var sp: Dictionary = dist.spec(pair[0])
		var storeys: float = float(sp.height) / float(sp.win[1])
		if storeys < pair[1] or storeys > pair[2]: st_ok = false
		print("B37D massing ", pair[0], " ", sp.height, " m, ", snappedf(storeys, 0.1), " storeys")
	check(st_ok, "massing: conference 3-4 storeys, offices 8-12, multifamily 5-7")
	# exhaustive: random placement orders, positions and turns; each placement is only taken if everything left still fits
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var rb: Rect2 = dist._local_bounds()
	var trials := 14
	var bad := 0
	var refused := 0
	var solved := 0
	var office_last := 0
	var t0 := Time.get_ticks_msec()
	for t in trials:
		var order: Array = ids.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp = order[i]
			order[i] = order[j]
			order[j] = tmp
		var placed := {}
		for oi in order.size():
			var id: String = order[oi]
			var left: Array = order.slice(oi + 1)
			var done := false
			var pp: Dictionary = dist.pad_placement(id)
			for tries in 8:
				var u: float
				var v: float
				if tries % 2 == 0:
					u = snappedf(pp.u + rng.randf_range(-30.0, 30.0), 2.0)
					v = snappedf(pp.v + rng.randf_range(-30.0, 30.0), 2.0)
				else:
					u = snappedf(rng.randf_range(rb.position.x, rb.end.x), 2.0)
					v = snappedf(rng.randf_range(rb.position.y, rb.end.y), 2.0)
				var rot: float = [0.0, 90.0, 180.0, 270.0][rng.randi() % 4]
				if dist.placement_problem_in(placed, id, u, v, rot) != "": continue
				var p2 := placed.duplicate()
				p2[id] = {"u": u, "v": v, "rot": rot}
				if not dist.can_still_place(p2, left):
					refused += 1
					continue
				placed[id] = p2[id]
				done = true
				break
			if not done:
				var res: Dictionary = dist.plan_layout(placed, [id])
				if res.ok:
					placed[id] = res.layout[id]
					solved += 1
				else:
					bad += 1
		if placed.size() != ids.size(): bad += 1
		for id in placed:
			var others := placed.duplicate()
			others.erase(id)
			if dist.placement_problem_in(others, id, placed[id].u, placed[id].v, placed[id].rot, true) != "": bad += 1
		if order[-1] == "office_1": office_last += 1
	print("B37D random orders: %d trials, %d placements refused as blocking, %d took the solver's spot, %d ms" % [trials, refused, solved, Time.get_ticks_msec() - t0])
	check(bad == 0, "%d random placement orders (%d with Office 1 last): every building could always be placed, none overlap (%d bad)" % [trials, office_last, bad])
	# the old-save recovery: overlapping or boxed-in placements are repaired on load
	main.save.erase("district")
	var d: Dictionary = dist.state()
	var pad1: Dictionary = dist.pad_placement("office_1")
	d.placed = {"office_2": {"u": pad1.u, "v": pad1.v, "rot": 0.0, "medal": "bronze", "iou": 0.5}, "office_1": {"u": pad1.u + 2.0, "v": pad1.v, "rot": 0.0, "medal": "bronze", "iou": 0.5}}
	d.stage = "homes"
	d.stars = 2
	var changed: bool = dist.repair_placements()
	check(changed and dist.can_still_place(d.placed, dist.unplaced_ids(d.placed)), "an old save with two buildings on top of each other is repaired on load")
	var star_sum := 0
	for id in d.placed: star_sum += dist.medal_stars(str(d.placed[id].get("medal", "")))
	check(int(d.stars) == star_sum and str(d.stage) == "conference", "stars are recomputed and an owed earlier stage re-opens (stage %s)" % d.stage)
	# a boxed-in save: search for a layout of the other five that leaves Office 1 nowhere, then repair it
	var boxed := {}
	var found := false
	for att in 14:
		var pl := {}
		for id in ids:
			if id == "office_1": continue
			for tries in 40:
				var pp2: Dictionary = dist.pad_placement(id)
				var u2 := snappedf(rng.randf_range(rb.position.x, rb.end.x), 2.0)
				var v2 := snappedf(rng.randf_range(rb.position.y, rb.end.y), 2.0)
				if att % 2 == 0:
					u2 = snappedf(pp2.u + rng.randf_range(-15.0, 15.0), 2.0)
					v2 = snappedf(pp2.v + rng.randf_range(-15.0, 15.0), 2.0)
				var rot2: float = [0.0, 90.0][rng.randi() % 2]
				if dist.placement_problem_in(pl, id, u2, v2, rot2) == "":
					pl[id] = {"u": u2, "v": v2, "rot": rot2, "medal": "", "iou": 0.2}
					break
		if pl.size() == ids.size() - 1 and not dist.can_still_place(pl, ["office_1"]):
			boxed = pl
			found = true
			break
	print("B37D boxed-in layout for Office 1 found: ", found)
	if found:
		main.save.erase("district")
		d = dist.state()
		d.placed = boxed
		d.stage = "homes"
		check(dist.repair_placements() and dist.can_still_place(d.placed, dist.unplaced_ids(d.placed)), "a boxed-in save (Office 1 had nowhere to go) is repaired: the blockers go back to their pads")
	# a known boxed-in save: the Junior Ballroom put across Office 1's pad leaves the rest with no layout
	main.save.erase("district")
	d = dist.state()
	d.placed = {"junior_ballroom": {"u": 104.0, "v": 55.0, "rot": 0.0, "medal": "", "iou": 0.1}}
	d.stage = "hotel"
	var was_boxed: bool = not dist.can_still_place(d.placed, dist.unplaced_ids(d.placed))
	var fixed: bool = dist.repair_placements()
	check(was_boxed and fixed and dist.can_still_place(d.placed, dist.unplaced_ids(d.placed)) and is_equal_approx(float(d.placed.junior_ballroom.u), float(dist.pad_placement("junior_ballroom").u)), "a save with a blocking placement (boxed in: %s) is auto-resolved on load: the building goes back to its pad" % was_boxed)
	# --- the mode: rearranging, undo, reset, auto-place and snapping, in a replay (nothing saved)
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	check(dist.start_build({"replay": true}), "open a replay to try the rearranging tools")
	await frames(5)
	var m: Node = dist.mode
	m.S.stage = "conference"
	m._enter_stage("conference")
	await frames(3)
	check(m.building_stage() and m.sel_building != "", "a build stage: a building is selected")
	var ok_all := true
	# place the Junior Ballroom on its pad, pick it up, undo
	m._select("junior_ballroom")
	var jp: Dictionary = dist.pad_placement("junior_ballroom")
	m.cursor = dist.to_world_uv(Vector2(jp.u, jp.v))
	m.g_rot = jp.rot
	m._mouse_used = true
	m._ghost_follow()
	m.busy = 0.0
	m.place()
	check(m.S.placed.has("junior_ballroom") and int(m.S.stars) == 3, "Junior Ballroom placed on its pad (gold)")
	m.pick_up("junior_ballroom")
	check(not m.S.placed.has("junior_ballroom") and m.sel_building == "junior_ballroom" and m.ghost != null and int(m.S.stars) == 0, "a placed building can be picked up: it comes back as the ghost where it stood")
	m.undo()
	check(m.S.placed.has("junior_ballroom") and int(m.S.stars) == 3, "Undo puts the picked-up building back")
	m.undo()
	check(not m.S.placed.has("junior_ballroom"), "Undo steps back through the placement too")
	m._select("junior_ballroom")
	m.cursor = dist.to_world_uv(Vector2(jp.u, jp.v))
	m.g_rot = jp.rot
	m._ghost_follow()
	m.busy = 0.0
	m.place()
	# a click on a placed building picks it up (a ghost that cannot be placed there anyway)
	m._select("grand_ballroom")
	m.cursor = dist.to_world_uv(Vector2(jp.u, jp.v))
	m._ghost_follow()
	check(not m.ghost_ok, "the ghost over a placed building is not placeable")
	m.act()
	check(not m.S.placed.has("junior_ballroom") and m.sel_building == "junior_ballroom", "clicking a placed building picks it up")
	m.busy = 0.0
	m._ghost_follow()
	m.place()
	# reset this stage takes two presses
	m.reset_stage()
	check(m.S.placed.has("junior_ballroom"), "Reset this stage asks twice (first press only warns)")
	m.reset_stage()
	check(not m.S.placed.has("junior_ballroom") and int(m.S.stars) == 0, "Reset this stage picks the stage's buildings up")
	# auto-place: hidden at first, offered after a while or a few blocked tries, never fails
	check(not m.auto_ready(), "Auto-place remaining is not offered at the start")
	m._stage_secs = 80.0
	check(m.auto_ready(), "Auto-place remaining appears after a while")
	m.auto_place()
	check(m.S.placed.size() < dist.stage_buildings("conference").size(), "Auto-place asks before it acts")
	m.auto_place()
	await frames(3)
	var owed_left: Array = m._owed()
	check(owed_left.is_empty() and m.S.placed.size() == dist.stage_buildings("conference").size(), "Auto-place put the remaining conference buildings where they fit")
	for id in m.S.placed:
		var others: Dictionary = m.S.placed.duplicate()
		others.erase(id)
		if dist.placement_problem_in(others, str(id), m.S.placed[id].u, m.S.placed[id].v, m.S.placed[id].rot, true) != "": ok_all = false
	check(ok_all and dist.can_still_place(m.S.placed, dist.unplaced_ids(m.S.placed)), "auto-placed buildings do not overlap and leave room for the rest")
	m._clear_token += 1
	# the mode's own rules, many random orders: every building always gets placed (the mode's place() refuses anything that blocks)
	m.S.placed = {}
	m.S.stars = 0
	m.stage = "homes"
	var mode_bad := 0
	var mode_refused := 0
	var mt0 := Time.get_ticks_msec()
	for t in 6:
		m.S.placed = {}
		m.S.stars = 0
		m._undo.clear()
		m._plan_cache.clear()
		var order2: Array = ids.duplicate()
		for i in range(order2.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp2 = order2[i]
			order2[i] = order2[j]
			order2[j] = tmp2
		if t % 3 == 0:  # office_1 last on purpose
			order2.erase("office_1")
			order2.append("office_1")
		for id in order2:
			m._select(id)
			var placed_it := false
			for tries in 8:
				var b: Dictionary = dist.spec(id)
				var qu := float(b.pad.u) + rng.randf_range(-35.0, 35.0)
				var qv := float(b.pad.v) + rng.randf_range(-35.0, 35.0)
				if tries % 3 == 2:
					qu = rng.randf_range(rb.position.x, rb.end.x)
					qv = rng.randf_range(rb.position.y, rb.end.y)
				m.cursor = dist.to_world_uv(Vector2(qu, qv))
				m.g_rot = [0.0, 90.0, 180.0, 270.0][rng.randi() % 4]
				m._mouse_used = true
				m._locked = Vector3(INF, INF, 0.0)
				m._ghost_follow()
				m.busy = 0.0
				m.place()
				if m.S.placed.has(id):
					placed_it = true
					break
				mode_refused += 1
			if not placed_it:  # Snap to pad always finds a home
				for k in 12:
					m.snap_to_pad()
					m._ghost_follow()
					m.busy = 0.0
					m.place()
					if m.S.placed.has(id):
						placed_it = true
						break
			if not placed_it: mode_bad += 1
		if m.S.placed.size() != ids.size(): mode_bad += 1
		m._clear_token += 1
		if t % 4 == 3:
			m.busy = 0.0
			dist.refresh_world(m.S)
	print("B37D mode: 6 random orders, %d refused tries, %d ms" % [mode_refused, Time.get_ticks_msec() - mt0])
	check(mode_bad == 0, "the mode's own placement (snap and place) put all six buildings down in 6 random orders (%d stuck)" % mode_bad)
	m.leave()
	await frames(5)
	main.save.erase("district")
	dist.state()
	dist.refresh_world()

static func STAGE_OK(d: Dictionary) -> bool:
	return true

func _finish():
	print("B36D DONE %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
