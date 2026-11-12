extends SceneTree
# b93 Knox White's finale stills in the actual Story world (software renderer under Xvfb):
#   python3 tools/render_b93_cup_ui.py render_b93_knox_finale.gd build/b93/knox-finale/stills --display=:198
# 01 the rally: Mary in her gold ring where she stands, then invited (b95: nobody rides along), 02 the wrecking ball mid-swing with a CRASH pop, 03 the dozer pushing a slab,
# 04 the excavator's pit, 05 a crane load over its gold outline, 06 a gold fit, 07 floors stacking, 08 turf unrolling,
# 09 the kids pointing at tree spots, 10 a red too-steep path leg and the green path, 11 the ribbon-cutting with the
# whole cast, 12 the victory lap. Layout and readability evidence only, not frame rate.
const RULES = preload("res://district/jobs/rules.gd")
const ROUTES = preload("res://district/jobs/routes.gd")
const Q := "q_knox_district"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var fin: Node
var dist: Node
var out := ""
var cam: Camera3D
var only := ""

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func physics(n := 1):
	for i in n: await physics_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()
func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)

func teleport(at: Vector2, yaw := 0.0):
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = host.ground(at) + Vector3.UP * .3; rider.rotation.y = yaw
	await until(func(): return world.ring_progress(at, 60, false) >= .999, 60)
	world.update_colliders([rider.global_position])
	await frames(10)

func shot(name: String, settle := 20):
	await frames(settle)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("KNOX_SHOT ", name)

func look(from: Vector3, at: Vector3, fov := 58.0):
	if cam == null:
		cam = Camera3D.new(); host.add_child(cam)
	cam.fov = fov; cam.far = 3000.0
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true

func game_camera():
	if cam: cam.current = false
	var pc = rider.get("cam")
	if pc is Camera3D: pc.current = true

func clear_ui():
	var cuts = host.cutscenes
	if cuts and cuts.active():
		cuts._skip = true
		if cuts.view: cuts.view.advanced.emit()
		await until(func(): return not cuts.active(), 15)
	var v = content.get("mission_complete")
	if is_instance_valid(v) and v.active(): v.dismiss()
	host.lifestyle.director.queue.clear()
	if is_instance_valid(host.lifestyle.director.panel): host.lifestyle.director.finish()
	if is_instance_valid(host.lifestyle.panel): host.lifestyle.close_panel()
	await frames(5)

func want(name: String) -> bool:
	return only == "" or name in only.split(",")

func set_step(step: int, seen: Array):
	host.save.quests = {Q: {"step": step, "n": 0.0, "v": 36, "df_v": RULES.VERSION, "df": {}}}
	host.save.cutscenes_seen = ["pre:" + Q] + seen
	content._repaired = {}; content.st()

func job_is(id: String, seconds := 15.0) -> bool:
	return await until(func(): return fin.job_id == id, seconds)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-knox-render.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 1
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15.5); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); fin = content.district_finale
	dist = host.get_node("District")
	await until(func(): return dist._ready_world, 60)
	if host.get("tutorial"): host.tutorial = null
	host._ensure_cutscenes()
	rider.mode = "bike"
	# ---- 01 the rally (b95): Mary waits where she stands at the bike valet, in her gold ring; nobody rides along
	set_step(0, [])
	var mary: Node3D = content.npcs.get("mary_mcgowan")
	var mxz := xz(mary.global_position) if mary else Vector2(-40.0, -25.4)
	await teleport(mxz + Vector2(0, 16), 0.0)
	await job_is("convoy")
	var cj = fin.job
	game_camera()
	await shot("00_rally_gamecam", 40)
	var mat: Vector3 = mary.global_position if mary else host.ground(mxz, true, false)
	look(mat + Vector3(7, 3.0, 10), mat + Vector3.UP * 1.0, 55.0)
	await shot("01_rally_mary_ring", 30)
	var my: float = mary.global_position.y if mary else host.ground(mxz, true, false).y
	rider.global_position = Vector3(mxz.x, my + .1, mxz.y + 5.0)   # on the trail beside her (not the S Main St deck above)
	await until(func(): return "mary_mcgowan" in cj.saved.visited, 6)
	await shot("01b_rally_mary_invited", 10)
	fin._end_job()
	if only == "rally":  # b95: -- --only=rally renders just the rally stills
		print("KNOX_RENDER_DONE"); host.free(); await frames(); quit(0); return
	# ---- 02-04 break ground
	set_step(1, ["district:groundbreaking"])
	await teleport(fin.gate() + Vector2(0, -8), 0.0)
	await job_is("wreck", 20)
	var w = fin.job
	await frames(60)
	var per: float = RULES.lv(w.level, RULES.SWING_PERIOD)
	w.slew = 0.0
	w.t = per * 0.25 - 0.05
	await physics(3)
	w._strike("perfect")
	await frames(3)
	await shot("02_wreck_crash", 1)
	await frames(30)
	w.t = per * 0.05
	await shot("02b_wreck_swing", 10)
	while fin.job == w and w.index < w.targets.size():
		w._strike("perfect"); await frames(2)
	await job_is("dozer", 20)
	var dz = fin.job
	await frames(30)
	var sl: Dictionary = dz.slabs[0]
	var bed: Vector2 = dz._bed()
	var to_bed: Vector2 = (bed - sl.xz).normalized()
	dz.pos = sl.xz - to_bed * 5.0
	dz.heading = to_bed
	Input.action_press("move_forward", .5)
	await physics(25)
	Input.action_release("move_forward")
	await shot("03_dozer_push", 3)
	while fin.job == dz and dz.gi < dz.groups.size():
		for s in dz.slabs:
			if not s.loaded: dz._load(s)
		await frames(3)
	await job_is("dig", 20)
	var dg = fin.job
	for k in 6:
		dg._scoop(); dg.scoop_on = true; dg._dump(); await frames(4)
	dg._scoop()
	await frames(20)
	await shot("04_excavator_pit", 5)
	while fin.job == dg and dg.bi < dg.order.size():
		dg._scoop(); dg.scoop_on = true; dg.t = 0.0; dg._dump()
	await until(func(): return fin.job != dg, 10)
	# ---- 05-07 the crane
	await clear_ui()
	await job_is("crane", 30)
	var cr = fin.job
	await frames(40)
	cr.hook = dist.to_world_uv(cr.pad) + Vector2(9, -4)
	await physics(30)
	await shot("05_crane_hanging", 5)
	cr.hook = dist.to_world_uv(cr.pad) - RULES.sway(cr.t, cr.level, cr.drop_base + cr.di) - cr.gust
	cr._touchdown()
	await frames(6)
	await shot("06_crane_gold_fit", 2)
	await until(func(): return cr.rising <= 0.0, 10)
	# the Grand Ballroom: a sloppy, nudged drop for contrast, then its floors stacking up
	await frames(20)
	cr.hook = dist.to_world_uv(cr.pad) + Vector2(7, 5)
	cr._touchdown()
	await frames(4)
	await shot("06b_crane_nudge", 1)
	await frames(14)
	await shot("07_floors_stacking", 1)
	while fin.job == cr and cr.di < cr.drops.size():
		if cr.rising > 0.0: await frames(2); continue
		cr.hook = dist.to_world_uv(cr.pad) - RULES.sway(cr.t, cr.level, cr.drop_base + cr.di) - cr.gust
		cr._touchdown(); await frames(2)
	await until(func(): return fin.job != cr, 15)
	await clear_ui()
	await job_is("crane", 30)
	cr = fin.job
	host.save.difficulty = 2
	await frames(30)
	cr.gust_warn = 0.8; cr.gust_dir = Vector2(1, 0)
	await physics(20)
	await shot("05b_crane_wind", 2)
	while fin.job == cr and cr.di < cr.drops.size():
		if cr.rising > 0.0: await frames(2); continue
		cr.hook = dist.to_world_uv(cr.pad) - RULES.sway(cr.t, cr.level, cr.drop_base + cr.di) - cr.gust
		cr._touchdown(); await frames(2)
	await until(func(): return fin.job != cr, 15)
	host.save.difficulty = 1
	await clear_ui()
	# ---- 08-10 the park
	await teleport(dist.to_world_uv(Vector2(70, 110)), 0.0)
	await job_is("turf", 30)
	var tf = fin.job
	await frames(20)
	var a: Vector2 = dist.to_world_uv(Vector2(58, 112)); var b: Vector2 = dist.to_world_uv(Vector2(108, 112))
	for k in 60:
		var q := a.lerp(b, k / 60.0)
		rider.global_position = host.ground(q) + Vector3.UP * .1
		rider.rotation.y = atan2(-(b - a).x, -(b - a).y)
		rider.velocity = Vector3((b - a).normalized().x, 0, (b - a).normalized().y) * 7.0
		await physics(1)
	rider.velocity = Vector3.ZERO
	var mid := a.lerp(b, .55)
	look(host.ground(mid + Vector2(-6, 26)) + Vector3.UP * 16.0, host.ground(mid) + Vector3.UP * .5, 60.0)
	await shot("08_turf_unrolling", 20)
	game_camera()
	for entry in tf.lawns.duplicate():
		for i in entry.cells.size(): tf._show_cell(entry, i)
		tf._lawn_done(entry)
	await job_is("trees", 15)
	var tr = fin.job
	await until(func(): return tr.kids.size() == 3, 5)
	await frames(150)
	var kid_spot: Vector2 = dist.to_world_uv(tr.trees[tr.kids[0].spot]) if tr.kids[0].spot >= 0 else dist.to_world_uv(Vector2(90, 120))
	look(host.ground(kid_spot + Vector2(5, 7)) + Vector3.UP * 4.0, host.ground(kid_spot) + Vector3.UP * .8, 60.0)
	await shot("09_kids_point", 10)
	tr.planted = tr.goal
	await job_is("paths", 15)
	var pj = fin.job
	var entry: Dictionary = pj.paths[0]
	for k in range(1, 4): entry.nodes.append((entry.nodes[0] as Vector2).lerp(entry.end, k / 4.0))
	pj._redraw_green()
	entry.nodes.append(entry.end); pj._connect(entry)
	await frames(10)
	var e2: Dictionary = pj.paths[1]
	var start: Vector2 = e2.nodes[-1]
	# green along the planners' gentle line, then a rider trying the bump straight at the overlook: red
	for k in range(1, mini(pj.hint.size(), 6)): e2.nodes.append(pj.hint[k])
	pj._redraw_green()
	start = e2.nodes[-1]
	var steep: Vector2 = dist.to_world_uv(Vector2(104, 176))
	await teleport(steep, 0.0)
	pj._show_red(start, steep)
	for k in 3: pj._show_red(start, steep)
	await frames(10)
	var midp := (start + steep) * .5
	look(host.ground(midp + Vector2(-22, 18)) + Vector3.UP * 13.0, host.ground(midp), 58.0)
	await shot("10_path_red_and_hint", 10)
	pj._clear_red()
	for k in range(6, pj.hint.size()): e2.nodes.append(pj.hint[k])
	pj._redraw_green()
	await shot("10b_path_green", 10)
	e2.nodes.append(e2.end); pj._connect(e2)
	await until(func(): return int(content.st().quests.get(Q, {}).get("step", -1)) == 5, 20)
	await clear_ui()
	# ---- 11 the ribbon-cutting
	var knox: Node3D = content.npcs.get("knox_white")
	await teleport(xz(content.conversation_spot(knox, rider)), rider.rotation.y)
	content.event("talk_to", "knox_white")
	var cs = host.cutscenes
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		var v = content.get("mission_complete")
		if is_instance_valid(v) and v.active():
			await frames(30); v.dismiss()
		if cs.active() and cs.playing == "post:" + Q: break
		await frames(5)
	await frames(90)
	if cs.view: cs.view.finish_typing()
	await shot("11_ribbon_cutting", 30)
	if cs.view: cs.view.advanced.emit()
	await frames(60)
	if cs.view: cs.view.finish_typing()
	await shot("11b_ribbon_cutting_knox", 20)
	await clear_ui()
	await until(func(): return not cs.active(), 120)
	await clear_ui()
	# ---- 12 the victory lap
	await teleport(fin.lap_start() + Vector2(0, -12), 0.0)
	await frames(30)
	await shot("12a_lap_gate", 10)
	await teleport(fin.lap_start(), 0.0)
	await job_is("lap", 10)
	var lap = fin.job
	await until(func(): return lap.parade.riders.size() == 8, 10)
	for k in 90:
		var at2 := RULES.at(lap.route, 10.0 + k)
		rider.global_position = host.ground(at2) + Vector3.UP * .1
		var al := RULES.tangent(lap.route, 10.0 + k)
		rider.rotation.y = atan2(-al.x, -al.y)
		await physics(1)
	var hd := RULES.at(lap.route, 108.0)
	var tb := RULES.tangent(lap.route, 92.0)
	look(host.ground(RULES.at(lap.route, 92.0)) + Vector3(0, 22, 0) - Vector3(tb.x, 0, tb.y) * 26.0 + Vector3(tb.y, 0, -tb.x) * 8.0, host.ground(RULES.at(lap.route, 92.0)) + Vector3.UP * 1.0, 55.0)
	await shot("12_victory_lap", 20)
	game_camera()
	await shot("12b_victory_lap_gamecam", 10)
	print("KNOX_RENDER_DONE")
	host.free(); await frames()
	quit(0)
