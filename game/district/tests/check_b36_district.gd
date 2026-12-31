extends SceneTree
# b36 DISTRICT checks (docs/CHECKPOINT-b36-district.md), b93: the site fit, the before / site / built world states and
# the FIXES lot API, the sign prompt, a free-play build through the finale's jobs (district/jobs/: wrecking ball,
# bulldozer, excavator, crane drops, turf, trees, paths) driven through each job's own methods (the input-level run is
# tools/check_b93_knox_finale.gd), leaving and resuming, the save on disk, old saves (mark_built), the collection
# provider, Knox's chapter at the lot (the groundbreaking hands over to the wrecking ball), the meeting zones, and the
# plaque's rebuild.
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://district/tests/check_b36_district.gd
# Stills (a GPU: the Mac): add `-- --render --out=/abs/dir`.
const RULES = preload("res://district/jobs/rules.gd")
var main: Node
var p: Node3D
var dist: Node
var fin: Node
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

	# ------------------------------------------------------------------ a free-play build through the jobs (with a checkpoint)
	fin = main.content.district_finale
	dist.unlock()
	check(dist.prompt(p).begins_with("F: Build the District"), "unlocked: 'F: Build the District · Clear the old lot'")
	check(dist.use(p) and dist.active() and fin.free_active(), "Use at the sign starts a build: the finale's jobs")
	var t1 := Time.get_ticks_msec()
	while fin.job_id != "wreck" and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(fin.job_id == "wreck" and p.parked and fin.job.cam.current, "the build opens on the wrecking ball, the rider in the cab")
	check(dist.presentation() == "site", "the world shows the construction site")
	check(w.district_hidden("cars", q_lot) and w.district_hidden("lamps", dist.poles[0].xz), "the lot is closed and empty: the World hides its cars (no replicas, no towing) and lamps %s %s" % [q_lot, dist._host_parts])
	check(dist.view.items.has("closed_sign") and dist.view.items.has("sign"), "a 'Lot closed for construction' sign stands by the Future home sign")
	for mk in ["wrecker", "bulldozer", "dump_truck", "excavator"]:
		var mn: Node3D = dist.VIEW.KIT.call(mk)
		check(mn != null and mn.get_child_count() >= 1, "the %s kit builds" % mk)
		mn.free()
	var jw = fin.job
	check(jw.targets.size() == dist.kiosks.size() + dist.olds.size(), "five wrecking-ball targets: the kiosks and the old buildings, the pole stands go down with them (%d)" % jw.targets.size())
	if render:
		await settle(2.0)
		await shot("03_wreck_start")
	jw._strike("perfect")
	jw._strike("good")
	check(int(jw.saved.hits) == 2 and dist.state().done.has(jw.targets[0].id), "each hit is saved at once")
	# leave mid-job (the map's fast travel ends a job): the checkpoint holds
	fin.abort_free()
	await frames(10)
	check(not dist.active() and not p.parked, "leaving a build frees the rider")
	var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk is Dictionary and disk.get("district", {}).get("done", {}).has(jw.targets[0].id), "the checkpoint is on disk")
	check(dist.presentation() == "site" and w.district_hidden("cars", q_lot), "after leaving mid-clear the world keeps the half-cleared site")
	check(dist.use(p) and fin.free_active(), "start again")
	t1 = Time.get_ticks_msec()
	while fin.job_id != "wreck" and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(fin.job_id == "wreck" and fin.job.targets.size() == jw.targets.size() - 2, "resumed with the two targets already down (%d left)" % fin.job.targets.size())
	await _drive("wreck")
	check(dist.kiosks.all(func(k): return dist.state().done.has(k.id)) and dist.poles.all(func(q): return dist.state().done.has(q.id)), "kiosks, old buildings and every pole stand are down")
	t1 = Time.get_ticks_msec()
	while fin.job_id != "dozer" and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(fin.job_id == "dozer" and fin.job.groups.size() == 3, "the bulldozer takes the asphalt in three drainage groups")
	var g0: Array = fin.job.groups[0]
	var lowest := INF
	for z in dist.zones: lowest = minf(lowest, float(z.y))
	check(g0.any(func(z): return is_equal_approx(float(z.y), lowest)), "the low end of the lot is lit first (rain drains toward the Reedy)")
	await _drive("dozer")
	check(dist.progress().surface_spaces == 0 and dist.stage() == "dig", "no surface spaces left; on to the garage")
	check(w.district_hidden("buildings", dist.olds[0].xz), "the old low buildings are hidden in the World")
	t1 = Time.get_ticks_msec()
	while fin.job_id != "dig" and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(fin.job_id == "dig" and fin.job.order == ["g_b", "g_a", "g_d", "g_c"], "the garage is dug from the Calvin St ramp outward (%s)" % [fin.job.order if fin.job else []])
	if render:
		await settle(1.0)
		await shot("05_dig")
	await _drive("dig")
	check(dist.progress().underground == 1250, "the garage is dug: 1,250 spaces underground")
	for task in ["raise_center", "raise_homes"]:
		t1 = Time.get_ticks_msec()
		while not (fin.job_id == "crane" and fin.job_task == task) and Time.get_ticks_msec() - t1 < 10000: await process_frame
		check(fin.job_id == "crane" and fin.job_task == task, "the tower crane raises %s" % task)
		await _drive("crane")
	var gold := true
	for b in dist.data.buildings:
		var pl = dist.state().placed.get(b.id)
		if not pl is Dictionary or pl.medal != "gold" or not is_equal_approx(float(pl.u), float(b.pad.u)): gold = false
	check(gold and int(dist.state().stars) == 3 * dist.data.buildings.size(), "centered drops: every building on its pad, gold fits, %d stars" % int(dist.state().stars))
	check(dist.view.items.has("skybridge"), "the sky bridge joins the Hotel Annex to the hotel across Falls St")
	for job in ["turf", "trees", "paths"]:
		t1 = Time.get_ticks_msec()
		while fin.job_id != job and Time.get_ticks_msec() - t1 < 10000: await process_frame
		check(fin.job_id == job, "the park: %s" % job)
		if render and job == "trees":
			await settle(1.0)
			await shot("09_park_trees")
		await _drive(job)
	t1 = Time.get_ticks_msec()
	while fin.free_active() and Time.get_ticks_msec() - t1 < 10000: await process_frame
	check(dist.is_built() and dist.state().stage == "done" and not fin.free_active(), "the park is done: the district is built and saved")
	var md: Dictionary = dist.district_medal()
	check(int(main.save.bucks) == 100 + int(dist.data.meter.medals.bucks[str(md.medal)]), "the %s district medal paid %d Rabbit Bucks once (%d stars, clear %s, %d people)" % [md.medal, int(main.save.bucks) - 100, md.stars, md.clear, md.people])
	check(not p.parked, "the rider is free once the district opens")
	check(dist.state().get("drawn", {}).size() == 2, "the finished park keeps the paths as drawn")

	# ------------------------------------------------------------------ after
	check(dist.presentation() == "built", "the world shows the finished district")
	check(w.district_hidden("cars", q_lot) and w.district_hidden("buildings", dist.olds[0].xz) and w.district_hidden("lamps", dist.poles[0].xz), "the lot, its cars, lamps and old buildings are gone from the World")
	print("B36D lawn shade trees: ", dist.view.lawn_trees)
	check(dist.view.lawn_trees >= 8, "the lawns carry shade trees (%d)" % dist.view.lawn_trees)
	check(not dist.view.items.has("sign") and dist.view.items.has("plaque") and dist.view.items.has("overlook"), "the plaque and overlook remain after the build")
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
	# At the mouth of the garage the terrain falls away below the paved surface.
	var ramp: Node3D = dist.view.items.get("ramp")
	check(is_instance_valid(ramp), "the garage entrance remains after the build")
	if ramp:
		var origin := ramp.to_global(Vector3(0, .2, 0))
		for target in [Vector3.DOWN, Vector3(0, .2, -5), Vector3(0, .2, 5), Vector3(-12, .2, 0)]:
			hit = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, ramp.to_global(target)))
			check(hit.get("collider") == dist.view.body, "garage driveway, side walls and gate are solid toward %s" % target)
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

	# ------------------------------------------------------------------ old saves, collection
	var sections: Array = dist.collection_sections()
	check(sections.size() == 3 and sections[0].rows.size() == dist.data.stages.size(), "collection_sections: stages, buildings, the meter")
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	check(dist.presentation() == "before" and not w.district_hidden("cars", q_lot), "a reset save shows the real lot again")
	dist.mark_built()
	check(dist.is_built() and dist.presentation() == "built" and dist.state().placed.size() == dist.data.buildings.size(), "mark_built (old saves that finished Knox): the planners' layout stands")
	# ------------------------------------------------------------------ Knox's chapter at the lot (end to end through the finale)
	main.save.erase("district")
	dist.state()
	dist.refresh_world()
	var c = main.content
	main.save.done = ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
	main.save.story_completed = main.save.done.duplicate()
	main.save.quests = {"q_knox_district": {"step": 1, "n": 0.0, "v": 36}}
	c._repaired = {}; c.st()
	main._ensure_cutscenes()
	var cs2 = main.cutscenes
	main.save.get_or_add("cutscenes_seen", []).erase("district:groundbreaking")
	var site_at: Vector2 = fin.gate() + Vector2(0, -30)
	await main.teleport(main.ground(site_at))
	await frames(10)
	await secs(0.7)
	check(dist.presentation() == "site" and dist.view.pres == "site" and dist.view.items.has("closed_sign") and w.district_hidden("cars", q_lot), "Knox's Break ground step: the lot is already closed and empty before the groundbreaking (%s)" % dist.view.pres)
	check(dist.prompt(p) == "", "at the sign the Knox step owns the prompt")
	t1 = Time.get_ticks_msec()
	while not cs2.active() and Time.get_ticks_msec() - t1 < 8000: await process_frame
	check(cs2.playing == "district:groundbreaking", "riding up to the gate plays the groundbreaking first (%s)" % cs2.playing)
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
	while fin.job_id != "wreck" and Time.get_ticks_msec() - t1 < 10000: await process_frame
	check(fin.job_id == "wreck" and not fin.free_active(), "then the wrecking ball: the story's own job")
	await _drive("wreck")
	await _drive("dozer")
	await _drive("dig")
	t1 = Time.get_ticks_msec()
	while int(main.save.quests.get("q_knox_district", {}).get("step", -1)) != 2 and Time.get_ticks_msec() - t1 < 10000: await process_frame
	check(int(main.save.quests.get("q_knox_district", {}).get("step", -1)) == 2, "Knox's chapter moves on to the conference center (step %s)" % [main.save.quests.get("q_knox_district", {}).get("step", -1)])
	fin._end_job()
	t1 = Time.get_ticks_msec()  # the next step opens with the plan review: let it start, then leave it as a player does
	while cs2.playing != "district:plan_review" and Time.get_ticks_msec() - t1 < 4000: await process_frame
	t1 = Time.get_ticks_msec()
	while cs2.active() and Time.get_ticks_msec() - t1 < 8000:
		if is_instance_valid(cs2.view): cs2.view.skipped.emit()
		await process_frame
	main.save.quests = {}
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
	check(dist.start_build({"replay": true}) and fin.free_active() and fin.free_run.replay, "a built district can be rebuilt for a better medal (the plaque)")
	await frames(10)
	check(dist.presentation(fin.free_run.state) == "site" and dist.is_built(), "the rebuild works on a scratch copy; the save stays built")
	fin.abort_free()
	await frames(5)
	check(dist.is_built() and dist.presentation() == "built", "leaving a rebuild keeps the built district")
	b37_tests()
	_finish()

# Finish the current job through its own methods (the input-level run is tools/check_b93_knox_finale.gd).
func _drive(job_id: String):
	var t0 := Time.get_ticks_msec()
	while fin.job_id != job_id and Time.get_ticks_msec() - t0 < 10000: await process_frame
	var j = fin.job
	if j == null or fin.job_id != job_id: return
	match job_id:
		"wreck":
			while fin.job == j and j.index < j.targets.size(): j._strike("perfect")
		"dozer":
			while fin.job == j and j.gi < j.groups.size():
				for sl in j.slabs:
					if not sl.loaded: j._load(sl)
				await frames(2)
		"dig":
			while fin.job == j and j.bi < j.order.size():
				j._scoop(); j.scoop_on = true; j.t = 0.0
				j._dump()
		"crane":
			while fin.job == j and j.di < j.drops.size():
				if j.rising > 0.0 or j.lowering >= 0.0: await frames(2); continue
				j.hook = dist.to_world_uv(j.pad) - RULES.sway(j.t, j.level, j.drop_base + j.di) - j.gust
				j._touchdown()
				await frames(2)
		"turf":
			for entry in j.lawns.duplicate():
				for i in entry.cells.size(): j._show_cell(entry, i)
				j._lawn_done(entry)
		"trees":
			j.planted = j.goal
		"paths":
			while fin.job == j and j.path_i < j.paths.size():
				var entry: Dictionary = j.paths[j.path_i]
				entry.nodes.append(entry.end)
				j._connect(entry)
	t0 = Time.get_ticks_msec()
	while fin.job == j and Time.get_ticks_msec() - t0 < 15000: await process_frame

# ------------------------------------------------------------------ the plan's pads and massing
func b37_tests():
	print("B37D --- pads and massing")
	var KIT = dist.VIEW.KIT
	var pads := {}
	for b in dist.data.buildings:
		var polys: Array = []
		for poly in KIT.footprints(b):
			var pp := PackedVector2Array()
			for q in poly: pp.append(Vector2(float(b.pad.u), float(b.pad.v)) + q.rotated(deg_to_rad(float(b.pad.rot))))
			polys.append(pp)
		pads[str(b.id)] = polys
	var overlap := false
	var on_park := false
	for a in pads:
		for b in pads:
			if a >= b: continue
			for pa in pads[a]:
				for pb in pads[b]:
					for inter in Geometry2D.intersect_polygons(pa, pb):
						if RULES.poly_area(inter) > 0.5: overlap = true
		for l in dist.data.park.lawns:
			for pa in pads[a]:
				for inter in Geometry2D.intersect_polygons(pa, dist.lawn_poly(l)):
					if RULES.poly_area(inter) > 0.5: on_park = true
	check(not overlap and not on_park, "the planners' pads never overlap each other or the park land, so every crane drop seats")
	# massing (Bennett: the finished district read as generic tall boxes): conference 3-4 storeys, offices 8-12, homes 5-7
	var st_ok := true
	for pair in [["grand_ballroom", 3.0, 4.5], ["junior_ballroom", 3.0, 4.5], ["office_1", 8.0, 12.0], ["office_2", 8.0, 12.0], ["multifamily", 5.0, 7.0]]:
		var sp: Dictionary = dist.spec(pair[0])
		var storeys: float = float(sp.height) / float(sp.win[1])
		if storeys < pair[1] or storeys > pair[2]: st_ok = false
		print("B37D massing ", pair[0], " ", sp.height, " m, ", snappedf(storeys, 0.1), " storeys")
	check(st_ok, "massing: conference 3-4 storeys, offices 8-12, multifamily 5-7")

func _finish():
	print("B36D DONE %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
