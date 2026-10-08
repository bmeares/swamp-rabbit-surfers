extends SceneTree
# b40 HOME: asserts (headless) and stills (--render, the Mac) for the moved cottage, mail from the cast, the memory board,
# the cosy interior pass (before / after: room.gd LOOK_B40) and the door triggers (before / after).
#   tools/run_check.sh --timeout=300 render_b40_home
#   Mac: godot --path game -s res://../tools/render_b40_home.gd -- --render --out=/abs/dir
var main: Node
var p: CharacterBody3D
var home: Node
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b40_home"
const ROOM = preload("res://home/room.gd")

func check(ok: bool, label: String):
	print("B40H ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func settle(secs := 3.0):
	if not render: return
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await process_frame
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.visible and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

var hud_off := false
var only: Array = []   # --only=01_cottage,10_interior_day: reshoot just these (prefixes)
func shot(name: String):
	if not render: return
	if not only.is_empty() and not only.any(func(o): return name.begins_with(o)): return
	var hidden := []
	if hud_off:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible and c.layer != 22:
				hidden.append(c)
				c.visible = false
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("B40H still ", name)
	for c in hidden: c.visible = true

func look(from: Vector3, at: Vector3, fov := 55.0):
	if not render: return
	var cam = main.get_node_or_null("b40h_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b40h_cam"
		main.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func unlook():
	var cam = main.get_node_or_null("b40h_cam")
	if cam:
		cam.free()
		if p and p.get("cam"): p.cam.make_current()

func go(at: Vector3, exact := false):
	await main.teleport(at + Vector3.UP * 0.25, exact)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(30)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="): only = Array(a.trim_prefix("--only=").split(","))
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	root.disable_3d = false
	await frames(5)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.0)
	main.env.set_season("fall")
	home = get_first_node_in_group("home")
	var life = main.lifestyle
	var w: Node = main.get_node("World")
	check(home != null, "the Home node exists")
	if home == null:
		_finish()
		return
	# ---------------------------------------------------------------- the new lot
	var bad := []
	for x in range(-4, 5, 2):
		for z in range(-5, 11, 2):
			var q: Vector3 = home.lot(Vector3(x, 0, z))
			var q2 := Vector2(q.x, q.z)
			if z < 6 and w.in_carriageway(q2, 0.5): bad.append("road@%d,%d" % [x, z])
			if not main.FOCUS.contains(q2): bad.append("map@%d,%d" % [x, z])
			for poly in w.bld_grid.get(w._gcell(q2), []):
				var pc := Vector2.ZERO
				for v in poly: pc += v / poly.size()
				if pc.distance_to(home.SITE) < 1.0: continue  # the cottage's own keep ring (world_builder HOME_LOT_R)
				if Geometry2D.is_point_in_polygon(q2, poly): bad.append("building@%d,%d" % [x, z])
	check(bad.is_empty(), "the cottage lot is in the map, off the carriageway and every footprint %s" % [bad])
	var kit_near := 99.0
	for id in w.kits:
		if not (str(id).begins_with("house") or str(id).begins_with("mill")): continue
		for xf: Transform3D in w.kits[id]: kit_near = minf(kit_near, Vector2(xf.origin.x, xf.origin.z).distance_to(home.SITE))
	check(kit_near > 12.0, "no house kit stands on the lot (nearest %.1f m)" % kit_near)
	# the cottage's whole footprint (house, porch, steps, back yard line) against every nearby house kit's visual bounds
	var cot := PackedVector2Array()
	for c in [Vector3(-4.6, 0, -6.0), Vector3(4.6, 0, -6.0), Vector3(4.6, 0, 5.3), Vector3(-4.6, 0, 5.3)]:
		var q: Vector3 = home.lot(c)
		cot.append(Vector2(q.x, q.z))
	var hits := []
	for id in w.kits:
		if not str(id).begins_with("house_"): continue
		var md: Dictionary = w.house_catalog.get(id, {})
		if md.is_empty(): continue
		var b: Array = md.visual_bounds_godot_m
		for xf: Transform3D in w.kits[id]:
			if Vector2(xf.origin.x, xf.origin.z).distance_to(home.SITE) > 45.0: continue
			var kp := PackedVector2Array()
			for c in [Vector3(b[0][0], 0, b[0][2]), Vector3(b[1][0], 0, b[0][2]), Vector3(b[1][0], 0, b[1][2]), Vector3(b[0][0], 0, b[1][2])]:
				var q: Vector3 = xf * c
				kp.append(Vector2(q.x, q.z))
			var gap := INF
			for a in cot:
				for i in kp.size(): gap = minf(gap, a.distance_to(Geometry2D.get_closest_point_to_segment(a, kp[i], kp[(i + 1) % 4])))
			print("B40H neighbour %s at %.1f m, gap to the cottage %.1f m" % [id, Vector2(xf.origin.x, xf.origin.z).distance_to(home.SITE), gap])
			if not Geometry2D.intersect_polygons(cot, kp).is_empty(): hits.append(str(id))
	var mbq: Vector3 = home.lot(home.MAILBOX)
	check(not w.in_carriageway(Vector2(mbq.x, mbq.z), 0.3), "the mailbox stands on the verge, out of the road")
	var wq: Vector3 = home.lot(Vector3(home.STEP_X, 0, home.WALK_END - 0.3))
	check(not w.in_carriageway(Vector2(wq.x, wq.z), 1.0), "the front walk ends short of the road")
	check(hits.is_empty(), "no neighbouring house overlaps the cottage's footprint %s" % [hits])
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var hood := ""
	for n in places.neighborhoods:
		for ring in n.rings:
			var poly := PackedVector2Array()
			for v in ring: poly.append(Vector2(v[0], v[1]))
			if Geometry2D.is_point_in_polygon(home.SITE, poly): hood = n.name
	check(hood == home.HOOD_NAME, "the lot is in %s (%s)" % [home.HOOD_NAME, hood])
	var falls := Vector2(0, 96)
	print("B40H lot ", home.SITE, " to Liberty Bridge %.0f m" % home.SITE.distance_to(falls))
	check(home.SITE.distance_to(falls) < 1800.0, "an easy ride from Falls Park and Main St (%.0f m from the Liberty Bridge)" % home.SITE.distance_to(falls))
	# ---------------------------------------------------------------- save migration (an old save by the Traction St lot)
	main.save.erase("home")
	main.save.home = {"key": true, "owned": {}, "placed": []}
	main.save.position = [-2597.0, 30.0, -200.0]
	home._fix_saved_position()
	var np: Array = main.save.position
	check(Vector2(float(np[0]), float(np[2])).distance_to(home.travel_xz()) < 12.0 and int(main.save.home.site) == home.SITE_V, "an old save by the Traction St lot wakes on the new porch")
	main.save.erase("home")
	main.save.erase("position")
	# ---------------------------------------------------------------- key from Mike, mail from the cast
	main.save.done = []
	main.save.free_play = false
	main.save.bucks = 60000
	main.econ[1] = main.save
	home._toasts.clear()
	main.content.st().get_or_add("done", []).append("q_mike_pizza")
	home._slow_tick()
	check(home.has_key(), "the key comes with chapter 1 (q_mike_pizza)")
	check(home.mail().has("mail_cameron_welcome") and home.unread_n() == 1, "Cameron's welcome letter arrives with the key")
	check(home.owned_n("map_print") >= 1, "with its gift in storage (map print)")
	for q in ["q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district", "q_mill_memories"]:
		main.content.st().done.append(q)
	home._slow_tick()
	check(home.delivered().size() == 7 and home.unread_n() == 7, "a letter from each of the cast after their chapter (%d)" % home.delivered().size())
	home._slow_tick()
	check(home.delivered().size() == 7, "and never twice")
	var speakers := {}
	for l in home.letters: speakers[str(l.from)] = true
	var real := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "shanna_raines", "cameron_campbell"]
	check(speakers.keys().all(func(k): return k in real), "only the real cast write letters %s" % [speakers.keys()])
	for l in home.letters: check(home.items.has(str(l.gift)), "letter %s's gift %s is a catalog piece" % [l.id, l.gift])
	var cs = main.get("cutscenes")
	var mike_key := false
	if cs:
		for ln in cs.scenes.get("post:q_mike_pizza", {}).get("lines", []):
			if "key" in str(ln.text).to_lower(): mike_key = true
	check(mike_key, "chapter 1's closing scene has Mike hand over the key")
	# ---------------------------------------------------------------- the mailbox and the door outside
	home._build_exterior()
	await frames(5)
	var mb: Vector3 = home.lot(home.MAILBOX + Vector3(0.0, 0.0, -1.0))  # standing on the sidewalk
	await go(Vector3(mb.x, main.ground(Vector2(mb.x, mb.z)).y, mb.z), true)
	check(home.near_mailbox(p) and home.prompt(p).contains("mailbox"), "at the mailbox: '%s'" % home.prompt(p))
	if render:
		hud_off = true
		look(home.lot(Vector3(-6.5, 3.2, 17.0)), home.lot(Vector3(0.5, 1.6, 0.0)), 50.0)
		await settle(4.0)
		await shot("01_cottage_new_lot_day")
		main.env.set_hour(19.8)
		await settle(1.0)
		await shot("02_cottage_new_lot_dusk")
		main.env.set_hour(15.0)
		look(home.lot(Vector3(-24.0, 22.0, 40.0)), home.lot(Vector3(0.0, 0.0, 2.0)), 55.0)
		await settle(1.5)
		await shot("03_cottage_street_context")
		unlook()
		hud_off = false
	home.use(p)
	await frames(3)
	check(life.panel != null and life.panel.name == "VillageCatalog" and life.panel.tab == "Mail", "F at the mailbox opens the letters")
	if render:
		await settle(0.6)
		await shot("04_mail_letter")
	life.close_panel()
	await frames(3)
	# door trigger: on the porch yes, out on the walk no
	p.global_transform = home.door_out()
	await frames(5)
	check(home.prompt(p).contains("Go inside"), "on the porch at the door: '%s'" % home.prompt(p))
	var walk: Vector3 = home.lot(Vector3(home.DOOR_LOCAL.x, 0, 7.0))
	p.global_position = Vector3(walk.x, main.ground(Vector2(walk.x, walk.z)).y + 0.1, walk.z)
	await frames(3)
	check(not home.prompt(p).contains("Go inside"), "out on the front walk, no door prompt")
	# ---------------------------------------------------------------- inside: furnish, the memory board, before / after
	p.global_transform = home.door_out()
	await frames(3)
	await home.enter_home(true)
	await frames(10)
	check(home.inside and is_instance_valid(home.room), "inside the cottage")
	_furnish()
	home.rebuild_decor()
	await frames(3)
	check(home.room.memory_root != null and home.room.memory_root.get_child_count() >= 7, "the memory board pins the letters' postcards (%d)" % (home.room.memory_root.get_child_count() if home.room.memory_root else 0))
	if render:
		hud_off = true
		for mode in ["after", "before"]:
			ROOM.LOOK_B40 = mode == "after"
			home.leave_home(true)
			await frames(5)
			p.global_transform = home.door_out()
			await home.enter_home(true)
			await frames(10)
			for h in [15.0, 21.5]:
				main.env.set_hour(h)
				await frames(3)
				look(home.room.to_global(Vector3(3.9, 2.25, 3.2)), home.room.to_global(Vector3(-1.2, 0.8, -1.6)), 64.0)
				await settle(1.2)
				await shot("%s_interior_%s" % ["10" if mode == "after" else "11", "day" if h < 18.0 else "night"])
			main.env.set_hour(18.0)
			await frames(3)
			look(home.room.to_global(Vector3(-3.6, 1.8, 3.0)), home.room.to_global(Vector3(1.5, 1.0, -2.6)), 60.0)
			await settle(0.8)
			await shot("%s_interior_golden_corner" % ("10" if mode == "after" else "11"))
		ROOM.LOOK_B40 = true
		home.leave_home(true)
		await frames(5)
		p.global_transform = home.door_out()
		await home.enter_home(true)
		await frames(10)
		main.env.set_hour(10.0)
		look(home.room.to_global(Vector3(1.6, 1.55, 0.6)), home.room.to_global(Vector3(-0.25, 1.45, 3.5)), 52.0)
		await settle(1.0)
		await shot("12_memory_board")
		main.env.set_hour(15.0)
		unlook()
		hud_off = false
	# placement: the view turns
	home.begin_placement()
	await frames(3)
	check(home.placing != null, "decorate opens")
	var cam0: Transform3D = home.place_cam.global_transform
	home.turn_view(1)
	if render: await settle(0.6)
	else: await frames(30)
	check(home.place_cam.global_transform.origin.distance_to(cam0.origin) > 2.0, "Z / X / the right stick turn the overview")
	if render:
		if home.stored_n("record_console") > 0: home.hold_new("record_console")
		home.cursor = {"wall": -1, "c": Vector2i(12, 4), "u": 0}
		await settle(0.5)
		await shot("13_placement_turned")
	home.turn_view(-1)
	home.end_placement()
	await frames(3)
	home.leave_home(true)
	await frames(10)
	check(not home.inside, "back out")
	# ---------------------------------------------------------------- door trigger stills (before / after) downtown
	if render:
		await _door_stills(w, life)
	_finish()

func _furnish():
	for id in ["armchair", "rag_rug", "fern", "fiddle_fig", "side_table", "table_lamp", "srt_sign", "string_lights", "unity_poster", "candles", "cat_bed", "wool_rug", "dining_table", "dining_chair", "dining_chair", "bed", "runner", "trolley_model", "fluor_pennant", "wall_clock", "floor_lamp", "sofa", "coffee_table"]:
		home.buy(id)
	var plan := [["wool_rug", 7, 3, 0], ["sofa", 7, 1, 0], ["coffee_table", 8, 4, 0], ["armchair", 4, 5, 3], ["rag_rug", 2, 9, 0], ["fiddle_fig", 16, 0, 0], ["fern", 0, 10, 0],
		["side_table", 5, 1, 0], ["record_console", 12, 0, 0], ["floor_lamp", 11, 2, 0], ["srt_sign", 14, 0, -1, 0], ["string_lights", 6, 0, -1, 0], ["unity_poster", 8, 0, -1, 2],
		["dining_table", 12, 8, 0], ["dining_chair", 11, 8, 1], ["dining_chair", 16, 8, 3], ["bed", 3, 9, 0], ["runner", 8, 9, 1],
		["falls_print", 2, 0, -1, 0], ["fluor_pennant", 9, 0, -1, 1], ["wall_clock", 4, 0, -1, 2], ["cat_bed", 5, 4, 0], ["bike_mount", 10, 0, -1, 2], ["bookshelf", 16, 4, 3]]
	for pl in plan:
		if home.stored_n(pl[0]) <= 0: continue
		var it: Dictionary = home.items[pl[0]]
		var r := {"uid": 0, "id": pl[0], "x": pl[1], "z": pl[2], "rot": pl[3] if pl[3] >= 0 else 0, "on": -1, "wall": -1, "u": 0}
		if str(it.place) == "wall": r = {"uid": 0, "id": pl[0], "x": 0, "z": 0, "rot": 0, "on": -1, "wall": pl[4], "u": pl[1]}
		if home.can_place(r) == "":
			r.uid = home._new_uid()
			home.state().placed.append(r)
		else: print("B40H layout skip ", pl[0], " ", home.can_place(r))
	for small in [["candles", "dining_table"], ["magnolia_vase", "dining_table"], ["liberty_model", "record_console"], ["trolley_model", "coffee_table"]]:
		var s: Array = home.state().placed.filter(func(r): return r.id == small[1])
		if s.is_empty() or home.stored_n(small[0]) <= 0: continue
		for c in home.rec_cells(s[0]):
			var r := {"uid": 0, "id": small[0], "x": c.x, "z": c.y, "rot": 0, "on": int(s[0].uid), "wall": -1, "u": 0}
			if home.can_place(r) == "":
				r.uid = home._new_uid()
				home.state().placed.append(r)
				break

# One downtown building and one neighbourhood house: the b39 trigger (red ring, 5 m round the old point) against the
# b40 zone (green box at the door).
func _door_stills(w: Node, life: Node):
	var picks := []
	for v in life.all_entries():
		if str(v.id).begins_with("visit_dt") and picks.filter(func(x): return str(x.id).begins_with("visit")).is_empty() and Vector2(float(v.x), float(v.z)).distance_to(Vector2(120, -420)) < 140.0 and _no_house_near(life, v): picks.append(v)
		if str(v.id).begins_with("house_") and picks.filter(func(x): return str(x.id).begins_with("house")).is_empty() and Vector2(float(v.x), float(v.z)).distance_to(home.SITE) < 160.0: picks.append(v)
	var i := 0
	for v in picks:
		var door := Vector2(float(v.x), float(v.z))
		var n := Vector2(float(v.nx), float(v.nz))
		var gy: float = float(v.y) if v.has("y") else main.ground(door, false, false).y
		var old := door + n * (1.5 if str(v.id).begins_with("visit") else 0.0)
		if str(v.id).begins_with("house"): old = door + n * 3.8  # b39: 0.8 m past the stairs' foot
		var marks := Node3D.new()
		main.add_child(marks)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 4.85
		tm.outer_radius = 5.0
		ring.mesh = tm
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(1, 0.3, 0.25)
		ring.material_override = rm
		ring.position = Vector3(old.x, main.ground(old, false, false).y + 0.08, old.y)
		marks.add_child(ring)
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(life.DOOR_HALF * 2.0, 0.06, life.DOOR_DEPTH + life.DOOR_BACK)
		box.mesh = bm
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.albedo_color = Color(0.3, 1, 0.4, 0.55)
		box.material_override = gm
		var c: Vector2 = door + n * (float(life.DOOR_DEPTH) - float(life.DOOR_BACK)) * 0.5
		box.global_transform = Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(c.x, gy + 0.05, c.y))
		marks.add_child(box)
		var at := door + n * 0.8
		await go(Vector3(at.x, gy, at.y), true)
		p.global_basis = Basis(Vector3.UP, atan2(-n.x, -n.y))
		var side := Vector2(-n.y, n.x)
		var cam := door + n * 11.0 + side * 5.0
		look(Vector3(cam.x, gy + 6.5, cam.y), Vector3(door.x, gy + 1.0, door.y), 50.0)
		await settle(3.0)
		await shot("2%d_door_trigger_%s" % [i, "downtown" if str(v.id).begins_with("visit") else "house"])
		unlook()
		marks.queue_free()
		i += 1

func _no_house_near(life: Node, v: Dictionary) -> bool:  # a downtown door with no house kit door within 20 m (a clean still)
	var q := Vector2(float(v.x), float(v.z))
	for e in life.all_entries():
		if str(e.id).begins_with("house_") and Vector2(float(e.x), float(e.z)).distance_to(q) < 20.0: return false
	return true

func _finish():
	print("B40H RESULT %d passed, %d failed" % [passes, fails])
	quit(0 if fails == 0 else 1)
