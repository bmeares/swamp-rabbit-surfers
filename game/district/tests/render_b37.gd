extends SceneTree
# b37 DISTRICT stills (the Mac: needs a GPU): the demolition machines, rearranging, and the finished district.
# Godot --path game -s res://district/tests/render_b37.gd -- --out=/abs/dir
var main: Node
var p: Node3D
var dist: Node
var out := "user://b37_district"
var only := ""

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func secs(t: float):
	var end := Time.get_ticks_msec() + t * 1000.0
	while Time.get_ticks_msec() < end: await process_frame

func settle(t := 3.0):
	await secs(t)
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func shot(name: String, hide_ui := false):
	var hidden := []
	if hide_ui:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				hidden.append(c)
				c.visible = false
	for i in 8: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B37D still ", name)
	for c in hidden: c.visible = true

func look(from: Vector3, at: Vector3, fov := 55.0):
	var cam = main.get_node_or_null("b37_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b37_cam"
		cam.far = 4000.0
		main.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func unlook():
	var cam = main.get_node_or_null("b37_cam")
	if cam: cam.free()
	if main.me() and main.me().cam: main.me().cam.make_current()

func w3(uv: Vector2, h := 0.0) -> Vector3:
	var q: Vector2 = dist.to_world_uv(uv)
	return Vector3(q.x, dist.gy(q) + h, q.y)

func fresh_state(stage := "clear"):
	main.save.erase("district")
	var d: Dictionary = dist.state()
	d.started = true
	d.stage = stage
	if stage != "clear":
		for pl in dist.poles: d.done[pl.id] = true
		for k in dist.kiosks: d.done[k.id] = true
		for o in dist.olds: d.done[o.id] = true
		for pa in dist.patches: d.done[pa.id] = true
		for g in dist.data.garage.sections: d.dig[g.id] = 1.0
	dist.refresh_world()

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out if out.is_absolute_path() else ProjectSettings.globalize_path(out))
	load("res://world/env.gd").save_quality("High")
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
	main.env.set_hour(14.5)
	main.env.set_season("fall")
	main.save.done = []
	main.save.free_play = false
	main.econ[1] = main.save
	dist = get_first_node_in_group("district")
	var t0 := Time.get_ticks_msec()
	while not dist._ready_world and Time.get_ticks_msec() - t0 < 30000: await process_frame
	dist._ensure_site()
	var sq: Vector2 = dist.sign_xz()
	await main.teleport(Vector3(sq.x, dist.gy(sq) + 0.4, sq.y + 3.0))
	await settle(4.0)

	# ------------------------------------------------------------------ the demolition
	if only == "" or only == "demo": await demo()
	if only == "" or only == "rearr": await rearr()
	if only == "" or only == "built": await built()
	dist.mode = null
	print("B37D DONE")
	quit(0)

func demo():
	fresh_state("clear")
	dist.unlock()
	dist.start_build({})
	await frames(10)
	var m: Node = dist.mode
	var jobs: Array = m.tasks
	print("B37D clear jobs: ", jobs.size())
	await settle(2.0)
	await shot("b37_00_clear_start")
	var pole_t: Dictionary = jobs.filter(func(t): return t.kind == "poles")[0]
	m.focus_on(pole_t.xz, 95.0)
	m.dist = 95.0
	await secs(1.2)
	m.cursor = pole_t.xz
	m.hover = pole_t
	m._hold_cd = 0.0
	m.act()
	await secs(2.3)
	await shot("b37_01_wrecking_ball")
	await secs(1.4)
	await shot("b37_01b_wrecking_ball_poles_down")
	var zone_t: Dictionary = {}
	for t in m.tasks:
		if t.kind == "zone" and not t.get("blocked", false):
			zone_t = t
			break
	m.focus_on(zone_t.xz, 95.0)
	m.dist = 95.0
	await secs(1.0)
	m.cursor = zone_t.xz
	m.hover = zone_t
	m._hold_cd = 0.0
	m.act()
	await secs(2.0)
	await shot("b37_02_bulldozer")
	await secs(1.8)
	await shot("b37_02b_bulldozer_pile")
	var tw := Time.get_ticks_msec() + 25000
	while m.find_children("dump_truck*", "Node3D", false, false).is_empty() and Time.get_ticks_msec() < tw: await process_frame
	await secs(1.0)
	await shot("b37_03_dump_truck")
	# a busy site: the kiosks and the old buildings too, machines everywhere
	for t in m.tasks.duplicate():
		if t.kind in ["kiosk", "old"] or (t.kind == "zone" and not t.get("blocked", false)):
			m.cursor = t.xz
			m.hover = t
			m._hold_cd = 0.0
			m.act()
	m.focus_on(Vector2(zone_t.xz.x, zone_t.xz.y), 150.0)
	m.dist = 150.0
	await secs(2.2)
	await shot("b37_04_busy_site")
	m.leave()
	await frames(5)
	await settle(1.0)


func rearr():
	var m: Node
	# ------------------------------------------------------------------ rearranging
	fresh_state("conference")
	dist.start_build({})
	await frames(10)
	m = dist.mode
	await settle(2.0)
	for id in ["junior_ballroom", "grand_ballroom"]:
		m._select(id)
		var pd: Dictionary = dist.pad_placement(id)
		m.cursor = dist.to_world_uv(Vector2(pd.u, pd.v))
		m.g_rot = pd.rot
		m._mouse_used = true
		m._ghost_follow()
		m.busy = 0.0
		m.place()
		await secs(0.4)
	await secs(4.0)
	m.pick_up("grand_ballroom")
	m.dist = 130.0
	await secs(1.5)
	await shot("b37_05_pick_up_to_rearrange")
	m._stage_secs = 80.0
	m._fails = 3
	m.cursor = dist.to_world_uv(Vector2(64, 44))
	m._ghost_follow()
	await secs(1.0)
	await shot("b37_06_auto_place_offered")
	m.leave()
	await frames(5)


func built():
	# ------------------------------------------------------------------ the finished district
	dist.mark_built()
	await frames(5)
	main.env.set_hour(15.5)
	look(w3(Vector2(165, 195), 90.0), w3(Vector2(70, 40)), 50.0)
	await settle(4.0)
	await shot("b37_10_built_day", true)
	look(w3(Vector2(84, 150), 9.0), w3(Vector2(72, 60), 9.0), 62.0)
	await settle(2.0)
	await shot("b37_11_conference_center_from_the_park", true)
	look(w3(Vector2(120, 165), 24.0), w3(Vector2(88, 112), 6.0), 62.0)
	await settle(2.0)
	await shot("b37_12_open_park", true)
	look(w3(Vector2(172, 215), 55.0), w3(Vector2(98, 116), 2.0), 62.0)
	await settle(2.0)
	await shot("13b_falls_park_expansion", true)
	look(w3(Vector2(66, 134), 20.0), w3(Vector2(33, 97), 10.0), 60.0)
	await settle(2.0)
	await shot("14_sky_bridge", true)
	look(w3(Vector2(-12, 138), 15.0), w3(Vector2(30, 97), 10.0), 60.0)
	await settle(1.5)
	await shot("14b_sky_bridge_from_falls_st", true)
	main.env.set_hour(21.5)
	await secs(1.0)
	look(w3(Vector2(165, 195), 90.0), w3(Vector2(70, 40)), 50.0)
	await settle(3.0)
	await shot("b37_15_built_night", true)
	look(w3(Vector2(84, 150), 9.0), w3(Vector2(72, 60), 9.0), 62.0)
	await settle(1.5)
	await shot("b37_16_conference_center_night", true)
	unlook()

