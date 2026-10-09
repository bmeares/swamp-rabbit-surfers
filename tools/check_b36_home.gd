extends SceneTree
# b36 HOME checks (docs/CHECKPOINT-b36-home.md): the lot, the key (fresh and old saves), purchases through Reedy Rides,
# grid placement (overlap, windows, the mantel, surfaces, rotate, store, cancel), save / load, the rating, trophies, the
# map marker, the collection provider, and in / out (door, teleport).
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_b36_home.gd
# Stills (a GPU: the Mac): add `-- --render --out=/abs/dir`.
var main: Node
var p: CharacterBody3D
var home: Node
var fails := 0
var passes := 0
var render := false
var out_dir := "user://b36_home"

func check(ok: bool, label: String):
	print("B36H ", "PASS " if ok else "FAIL ", label)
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
func shot(name: String):
	if not render: return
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
	print("B36H still ", name)
	for c in hidden: c.visible = true

func look(from: Vector3, at: Vector3, fov := 55.0):
	if not render: return
	var cam = main.get_node_or_null("b36h_cam")
	if cam == null:
		cam = Camera3D.new()
		cam.name = "b36h_cam"
		main.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()

func unlook():
	var cam = main.get_node_or_null("b36h_cam")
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
	DirAccess.make_dir_recursive_absolute(out_dir if out_dir.is_absolute_path() else ProjectSettings.globalize_path(out_dir))
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	root.disable_3d = false
	await frames(5)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(15.0)
	main.env.set_season("fall")
	home = get_first_node_in_group("home")
	check(home != null and home.is_in_group("collection_provider"), "the Home node is in groups home + collection_provider")
	if home == null:
		_finish()
		return
	main.save.erase("home")
	main.save.done = []
	main.save.free_play = false
	main.save.bucks = 5000
	main.econ[1] = main.save
	await frames(3)
	var life = main.lifestyle

	# ------------------------------------------------------------------ the lot
	var w: Node = main.get_node("World")
	var bad := []
	for x in range(-4, 5, 2):
		for z in range(-5, 11, 2):
			var q: Vector3 = home.lot(Vector3(x, 0, z))
			var q2 := Vector2(q.x, q.z)
			if z < 6 and w.in_carriageway(q2, 0.5): bad.append("road@%d,%d" % [x, z])
			if not main.FOCUS.contains(q2): bad.append("outside the map@%d,%d" % [x, z])
			for poly in w.bld_grid.get(w._gcell(q2), []):
				var pc := Vector2.ZERO
				for v in poly: pc += v / poly.size()
				if pc.distance_to(home.SITE) < 1.0: continue  # the cottage's own keep ring (world_builder HOME_LOT_R)
				if Geometry2D.is_point_in_polygon(q2, poly): bad.append("building@%d,%d" % [x, z])
	check(bad.is_empty(), "the cottage lot is inside the map, off every carriageway and building footprint %s" % [bad])
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var hood := ""
	for n in places.neighborhoods:
		for ring in n.rings:
			var poly := PackedVector2Array()
			for v in ring: poly.append(Vector2(v[0], v[1]))
			if Geometry2D.is_point_in_polygon(home.SITE, poly) and str(n.name) == home.HOOD_NAME: hood = n.name
	check(hood == home.HOOD_NAME, "the lot is in %s (%s) (b40: moved from Traction St)" % [home.HOOD_NAME, hood])
	await frames(5)
	check(is_instance_valid(home.exterior) and home.exterior.get_node_or_null("House") != null, "the exterior cottage is built")
	var trees: PackedInt32Array = w.trees_near(home.SITE, 7.0)
	check(trees.size() == 0, "no scattered tree stands in the cottage (%d)" % trees.size())

	# ------------------------------------------------------------------ the key: none on a fresh save, gift after Mike
	check(not home.has_key() and home.home_marker().is_empty(), "a fresh save has no key and no map marker")
	check(home.buy("sofa") != "", "no buying decor before the key")
	await go(home.door_out().origin)
	p.global_transform = home.door_out()
	await frames(5)
	check(home.prompt(p).contains("locked"), "at the door before the key: '%s'" % home.prompt(p))
	if render:
		hud_off = true
		var d: Vector3 = home.door_world()
		look(home.lot(Vector3(-6.5, 3.2, 17.0)), home.lot(Vector3(0.5, 1.6, 0.0)), 50.0)
		await settle(5.0)
		await shot("01_exterior_day")
		main.env.set_hour(19.6)
		await frames(10)
		home._exterior_tick()
		await settle(1.5)
		await shot("02_exterior_dusk_locked")
		main.env.set_hour(15.0)
	main.save.done = ["q_mike_pizza"]   # an older save already past the first chapter
	main.content.st()
	home._slow_tick()
	await frames(3)
	check(home.has_key(), "the key is auto-granted once q_mike_pizza is done (old saves)")
	check(home.owned_n("armchair") == 1 and home.placed_n("rag_rug") == 1 and home.placed_n("table_lamp") == 1, "the starter pieces arrive placed (rug, chair, side table + lamp, fern)")
	var m: Dictionary = home.home_marker()
	check(not m.is_empty() and m.pos is Vector3 and m.travel is Vector2 and m.label == "Home", "home_marker() -> {pos, label, travel}")
	var mo = load("res://ui/map_overlay.gd")
	var ov = mo.new()
	ov.map = main.map
	root.add_child(ov)
	await frames(1)
	if ov.has_method("home_marker"):
		var hm: Dictionary = ov.home_marker()
		check(not hm.is_empty() and hm._style == "home", "ui/map_overlay.gd picks the marker up (%s)" % [hm.get("label", "")])
	ov.free()
	home.state().placed.clear()   # an empty room for the next stills and checks
	home.state().erase("tiers")
	main.content.st()
	var granted := []
	home.grant_key()   # idempotent
	check(home.has_key(), "grant_key() is safe to call again")

	# ------------------------------------------------------------------ purchases
	main.save.bucks = 1000
	check(home.buy("sofa") == "" and int(main.save.bucks) == 350 and home.owned_n("sofa") == 1, "buy the sofa: 1000 -> 350 Rabbit Bucks, one owned")
	check(home.buy("kayak") != "" and int(main.save.bucks) == 350, "the 2000 RB kayak is refused at 350 RB")
	check(home.buy("trophy_story") != "", "trophies are not for sale")
	var cat_n: int = home.store_items().size()
	check(cat_n >= 40, "the catalog sells %d pieces (40+)" % cat_n)
	var prices: Array = home.store_items().map(func(it): return int(it.price))
	check(prices.min() >= 50 and prices.max() <= 2000 and prices.min() <= 60 and prices.max() >= 2000, "prices run %d .. %d Rabbit Bucks" % [prices.min(), prices.max()])
	var gville := ["falls_print", "liberty_model", "srt_sign", "mill_quilt", "fluor_pennant", "mice_figurine", "fishing_rod", "unity_poster"]
	check(gville.all(func(id): return home.items.has(id)), "the Greenville pieces are all in the catalog")
	var built_ok := true
	for it in home.data.items:
		var n: Node3D = home.KIT.build(it)
		var mesh: MeshInstance3D = n.get_node_or_null("Mesh")
		if mesh == null or mesh.mesh == null or mesh.mesh.get_surface_count() == 0: built_ok = false; print("B36H no mesh for ", it.id)
		n.free()
	check(built_ok, "every catalog id builds a low-poly mesh")
	# Reedy Rides' Interior Design department
	main.save.bucks = 1000
	life.shop()
	await frames(3)
	var rr: Node = life.panel
	check(rr != null and rr.tab_buttons.has("Interior Design"), "Reedy Rides has an Interior Design department")
	if rr and rr.tab_buttons.has("Interior Design"):
		rr.category = "Interior Design"
		rr.index = 0
		rr.refresh()
		check(rr.items.size() == cat_n and rr.items[0].kind == "decor", "the Interior Design department lists the decor (%d)" % rr.items.size())
		var first: Dictionary = rr.items[0]
		var before := int(main.save.bucks)
		rr._primary()
		check(home.owned_n(str(first.id)) >= 1 and int(main.save.bucks) == before - int(first.price), "buying %s in Reedy Rides" % first.name)
		if render:
			hud_off = false
			await settle(0.5)
			await shot("03_reedy_rides_home_tab")
	life.close_panel()
	await frames(3)

	# ------------------------------------------------------------------ in through the door
	p.global_transform = home.door_out()
	await frames(5)
	check(home.prompt(p).contains("Go inside"), "at the door with the key: '%s'" % home.prompt(p))
	await home.enter_home(true)
	await frames(10)
	check(home.inside and life.inside and life.current.id == home.HOME_ID and is_instance_valid(home.room), "inside: lifestyle suspends the city, the room is ours")
	check(main.ground(Vector2(0, 0)).y == life.ROOM_Y, "main.ground answers the room floor while inside")
	check(absf(p.global_position.y - life.ROOM_Y) < 1.0, "the rider stands on the cottage floor")
	await frames(20)
	check(absf(p.global_position.y - life.ROOM_Y) < 0.4, "and stays there (floor collider) y=%.2f" % (p.global_position.y - life.ROOM_Y))
	check(home.prompt(p).contains("Step out"), "by the door inside: '%s'" % home.prompt(p))
	if render:
		hud_off = true
		look(home.room.to_global(Vector3(3.6, 2.4, 3.3)), home.room.to_global(Vector3(-1.5, 0.9, -1.2)), 62.0)
		await settle(1.5)
		await shot("04_interior_empty")
		unlook()

	# ------------------------------------------------------------------ placement
	home.begin_placement()
	await frames(3)
	check(home.placing != null and life.panel == home.placing and root.get_node("ControllerUI").blocks_gameplay(), "Decorate opens placement mode (a ControllerUI screen)")
	check(home.hold_new("sofa"), "hold the sofa from storage")
	home.cursor = {"wall": -1, "c": Vector2i(9, 2), "u": 0}
	var cnd: Dictionary = home.candidate()
	check(home.can_place(cnd) == "", "the sofa fits at the back of the room")
	check(home.primary() and home.placed_n("sofa") == 1, "A / click places it")
	var sofa: Dictionary = home.state().placed.filter(func(r): return r.id == "sofa")[0]
	main.save.bucks = 5000
	for id in ["coffee_table", "floor_lamp", "falls_print", "mill_quilt", "liberty_model", "bookshelf", "trophy_story"]:
		if not id.begins_with("trophy"): home.buy(id)
	check(home.hold_new("coffee_table"), "hold the coffee table")
	home.cursor = {"wall": -1, "c": Vector2i(9, 2), "u": 0}
	check(not home.primary() and home.last_reason != "", "it won't go on top of the sofa (%s)" % home.last_reason)
	home.cursor = {"wall": -1, "c": Vector2i(9, 5), "u": 0}
	check(home.primary(), "it goes down in front of the sofa")
	var table: Dictionary = home.state().placed.filter(func(r): return r.id == "coffee_table")[0]
	check(home.hold_new("liberty_model"), "hold the Liberty Bridge model")
	home.cursor = {"wall": -1, "c": Vector2i(9, 5), "u": 0}
	var on_c: Dictionary = home.candidate()
	check(int(on_c.on) == int(table.uid), "a small piece over a table snaps onto its top")
	check(home.primary(), "the model sits on the coffee table")
	var model_rec: Dictionary = home.state().placed.filter(func(r): return r.id == "liberty_model")[0]
	check(absf(home.rec_xf(model_rec).origin.y - 0.45) < 0.01, "at the table's height (%.2f)" % home.rec_xf(model_rec).origin.y)
	home.cursor = {"wall": -1, "c": Vector2i(9, 6), "u": 0}
	check(home.hovered().get("uid", -1) == table.uid, "the cursor over the table edge finds the table")
	home.cursor = {"wall": -1, "c": Vector2i(9, 5), "u": 0}
	check(home.hovered().get("uid", -1) == model_rec.uid, "the cursor over the model finds the model first")
	home.cursor = {"wall": -1, "c": Vector2i(8, 6), "u": 0}
	check(not home.primary() and home.last_reason.contains("Clear"), "a table with things on it can't be picked up (%s)" % home.last_reason)
	# wall pieces: windows refuse, a free stretch takes it
	check(home.hold_new("falls_print"), "hold the Falls Park print")
	home.cursor = {"wall": 0, "u": 4, "c": Vector2i(4, 0)}
	check(home.can_place(home.candidate()) == "That's a window.", "not over the back window")
	home.cursor = {"wall": 0, "u": 8, "c": Vector2i(8, 0)}
	check(home.primary(), "the print hangs between the back windows")
	var print_rec: Dictionary = home.state().placed.filter(func(r): return r.id == "falls_print")[0]
	check(int(print_rec.wall) == 0 and home.rec_xf(print_rec).origin.z < -3.4, "on the back wall")
	check(home.hold_new("mill_quilt"), "hold the quilt")
	home.cursor = {"wall": 0, "u": 9, "c": Vector2i(9, 0)}
	check(not home.primary(), "not over the print")
	home.cursor = {"wall": -1, "c": Vector2i(1, 2), "u": 0}   # on the floor by the left wall: it goes to the nearest wall
	var q2: Dictionary = home.candidate()
	check(int(q2.wall) == 1, "near the left wall the quilt goes onto the left wall")
	check(home.primary(), "the quilt hangs on the left wall")
	# rotate, the fixtures, store, cancel
	check(home.hold_new("bookshelf"), "hold the bookshelf")
	home.cursor = {"wall": -1, "c": Vector2i(0, 6), "u": 0}
	check(not home.primary() and home.last_reason.contains("fireplace"), "not in front of the fireplace (%s)" % home.last_reason)
	home.cursor = {"wall": -1, "c": Vector2i(14, 13), "u": 0}
	check(not home.primary() and home.last_reason.contains("door"), "not in the door's way (%s)" % home.last_reason)
	home.rotate_held(1)
	home.cursor = {"wall": -1, "c": Vector2i(17, 9), "u": 0}
	var bs: Dictionary = home.candidate()
	check(int(bs.rot) == 1 and home.footprint(home.items.bookshelf, 1) == Vector2i(1, 2), "rotate swaps its footprint")
	check(home.primary(), "the bookshelf stands against the right wall, turned")
	check(home.hold_new("floor_lamp"), "hold the floor lamp")
	home.cursor = {"wall": -1, "c": Vector2i(15, 2), "u": 0}
	check(home.primary(), "the lamp by the sofa")
	var n_before: int = home.state().placed.size()
	home.cursor = {"wall": -1, "c": Vector2i(15, 2), "u": 0}
	check(home.primary() and not home.held.is_empty(), "pick the lamp back up")
	home.cursor = {"wall": -1, "c": Vector2i(16, 4), "u": 0}
	check(home.cancel() and home.state().placed.size() == n_before, "cancel puts it back where it was")
	home.cursor = {"wall": -1, "c": Vector2i(15, 2), "u": 0}
	check(home.store() and home.stored_n("floor_lamp") == 1, "store sends it back to storage")
	check(home.hold_new("floor_lamp") and home.primary(), "and out again")
	# trophies arrive on the mantel
	main.save.rabbit_ears = ["a", "b", "c", "d", "e"]
	home._check_trophies()
	check("trophy_ears_5" in home.state().trophies and home.placed_n("trophy_ears_5") == 1, "5 ears: the bronze ear trophy appears by itself")
	var tr: Dictionary = home.state().placed.filter(func(r): return r.id == "trophy_ears_5")[0]
	check(int(tr.on) == home.MANTEL, "on the mantel")
	main.save.rabbit_ears = []
	# SOCIAL's friendship keepsakes
	check(home.has_method("grant_item"), "grant_item(id) exists for SOCIAL")
	home.grant_item("friend_test_keepsake")
	home.grant_item("friend_test_keepsake")
	check(home.owned_n("friend_test_keepsake") == 1 and home.placed_n("friend_test_keepsake") == 1, "a keepsake arrives once and goes on show by itself")
	check(home.buy("friend_test_keepsake") != "" and home.store_items().all(func(it): return not it.has("gift")), "keepsakes are not for sale")
	check(home.placing.is_in_group("shoulder_capture") and home.placing.is_capturing_shoulder_input(), "placement captures LB / RB (no map toggle)")
	# colours
	var w0: String = home.state().wall
	home.cycle_wall(1)
	check(home.state().wall != w0, "walls change colour")
	home.set_colors("sage", "heartpine")
	# a cosy room: the rest of the stills' layout
	main.save.bucks = 60000
	for id in ["armchair", "rag_rug", "fern", "fiddle_fig", "side_table", "table_lamp", "srt_sign", "string_lights", "unity_poster", "record_console", "candles", "mice_figurine", "cat_bed", "wool_rug", "dining_table", "dining_chair", "dining_chair", "magnolia_vase", "bed", "runner", "trolley_model", "fishing_rod", "fluor_pennant", "wall_clock", "piano"]:
		home.buy(id)
	var plan := [["wool_rug", 7, 3, 0], ["armchair", 4, 5, 3], ["rag_rug", 2, 9, 0], ["fiddle_fig", 16, 0, 0], ["fern", 0, 10, 0],
		["side_table", 6, 2, 0], ["record_console", 9, 0, 0], ["srt_sign", 14, 0, -1, 0], ["string_lights", 6, 0, -1, 0], ["unity_poster", 8, 0, -1, 2],
		["dining_table", 12, 8, 0], ["dining_chair", 11, 8, 1], ["dining_chair", 16, 8, 3], ["bed", 3, 9, 0], ["runner", 8, 9, 1],
		["fishing_rod", 10, 0, -1, 2], ["fluor_pennant", 9, 0, -1, 1], ["wall_clock", 4, 0, -1, 2], ["cat_bed", 5, 1, 0]]
	for pl in plan:
		var it: Dictionary = home.items[pl[0]]
		var r := {"uid": 0, "id": pl[0], "x": pl[1], "z": pl[2], "rot": pl[3] if pl[3] >= 0 else 0, "on": -1, "wall": -1, "u": 0}
		if str(it.place) == "wall": r = {"uid": 0, "id": pl[0], "x": 0, "z": 0, "rot": 0, "on": -1, "wall": pl[4], "u": pl[1]}
		if home.can_place(r) == "":
			r.uid = home._new_uid()
			home.state().placed.append(r)
		else: print("B36H layout skip ", pl[0], " ", home.can_place(r))
	for small in [["table_lamp", "side_table"], ["candles", "dining_table"], ["magnolia_vase", "dining_table"], ["mice_figurine", "record_console"], ["trolley_model", "dining_table"]]:
		var s: Array = home.state().placed.filter(func(r): return r.id == small[1])
		if s.is_empty(): continue
		for c in home.rec_cells(s[0]):
			var r := {"uid": 0, "id": small[0], "x": c.x, "z": c.y, "rot": 0, "on": int(s[0].uid), "wall": -1, "u": 0}
			if home.can_place(r) == "":
				r.uid = home._new_uid()
				home.state().placed.append(r)
				break
	home.rebuild_decor()
	var placed_total: int = home.state().placed.size()
	check(placed_total >= 25, "a furnished room: %d pieces placed" % placed_total)
	if render:
		home.held = {}
		home.hold_new("piano")
		home.cursor = {"wall": -1, "c": Vector2i(13, 4), "u": 0}
		hud_off = false
		await settle(1.0)
		await shot("05_placement_mode")
		home.cursor = {"wall": -1, "c": Vector2i(9, 2), "u": 0}
		await settle(0.3)
		await shot("06_placement_blocked")
		home.cancel()
	# ------------------------------------------------------------------ rating
	var r1: Dictionary = home.rating()
	check(int(r1.score) > 50 and int(r1.tier) >= 0, "the furnished room rates %s (%d)" % [r1.tier_name, r1.score])
	var b_before := int(main.save.bucks)
	home.end_placement()
	await frames(3)
	check(home.placing == null and not root.get_node("ControllerUI").blocks_gameplay(), "Done closes placement mode")
	var paid := int(main.save.bucks) - b_before
	check(paid > 0 and home.state().tiers.size() == int(r1.tier) + 1, "rating tiers pay once (+%d Rabbit Bucks)" % paid)
	b_before = int(main.save.bucks)
	home._check_rating()
	check(int(main.save.bucks) == b_before, "and never twice")
	if render:
		hud_off = true
		look(home.room.to_global(Vector3(3.9, 2.25, 3.2)), home.room.to_global(Vector3(-1.2, 0.8, -1.6)), 64.0)
		await settle(1.5)
		await shot("07_interior_decorated_day")
		look(home.room.to_global(Vector3(-3.6, 1.8, 3.0)), home.room.to_global(Vector3(1.5, 1.0, -2.6)), 60.0)
		await settle(0.6)
		await shot("08_interior_decorated_corner")
		main.env.set_hour(21.5)
		await frames(5)
		look(home.room.to_global(Vector3(3.9, 2.25, 3.2)), home.room.to_global(Vector3(-1.2, 0.8, -1.6)), 64.0)
		await settle(1.0)
		await shot("09_interior_decorated_night")
		look(home.room.to_global(Vector3(-1.9, 1.95, 1.7)), home.room.to_global(Vector3(-4.3, 1.4, 0.0)), 45.0)
		await settle(0.5)
		await shot("10_mantel_trophy")
		main.env.set_hour(15.0)
		unlook()
		hud_off = false
		home.open_catalog()
		await settle(0.8)
		await shot("11_cottage_catalog")
		life.panel.tab = "Rating"
		life.panel.refresh()
		await settle(0.3)
		await shot("12_catalog_rating")
		life.close_panel()
	# ------------------------------------------------------------------ save / load
	home.commit("")
	placed_total = home.state().placed.size()
	var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk is Dictionary and disk.get("home") is Dictionary and disk.home.placed.size() == placed_total and disk.home.wall == "sage", "the save file holds the layout (%d pieces) and colours" % placed_total)
	var snap: Dictionary = disk.home.duplicate(true)
	main.save.home = {}
	home.rebuild_decor()
	check(home.nodes.size() == 0, "an empty home state draws nothing")
	main.save.home = JSON.parse_string(JSON.stringify(snap))  # numbers come back as floats, as from disk
	main.econ[1] = main.save
	home.rebuild_decor()
	check(home.nodes.size() == placed_total, "reloaded from JSON: every piece is drawn again (%d)" % home.nodes.size())
	var rr2: Array = home.state().placed.filter(func(r): return r.id == "liberty_model")
	check(not rr2.is_empty() and absf(home.rec_xf(rr2[0]).origin.y - 0.45) < 0.01, "a reloaded surface piece keeps its table")
	# ------------------------------------------------------------------ collection
	var secs: Array = home.collection_sections()
	check(secs.size() >= 3 and secs.all(func(s): return s.has("title") and s.rows is Array) and home.collection_tab_title() == "Home", "collection_sections(): cottage, decor, trophies (+ keepsakes)")
	# ------------------------------------------------------------------ out the door, and teleport out
	p.global_position = home.room.to_global(home.ROOM.SPAWN)
	await frames(3)
	await home.leave_home(true)
	await frames(10)
	check(not home.inside and not life.inside, "out through the door")
	check(p.global_position.distance_to(home.door_out().origin) < 1.0, "on the porch")
	await home.enter_home(true)
	await frames(5)
	await main.teleport(Vector3(0, 0, 100))
	await frames(10)
	check(not home.inside and not life.inside and home.placing == null, "a teleport from inside leaves the cottage cleanly")
	await frames(60)
	while main.travel_pending: await process_frame
	print("B36H before travel pos=", p.global_position, " focus=", main.FOCUS.contains(home.travel_xz()), " pending=", main.travel_pending, " parked=", p.parked)
	await go(Vector3(home.travel_xz().x, 0, home.travel_xz().y))
	print("B36H after travel pos=", p.global_position)
	print("B36H msg after travel: ", main.msg)
	check(Vector2(p.global_position.x, p.global_position.z).distance_to(home.travel_xz()) < 2.0, "fast travel to the home pin lands on the front walk (%.1f m, travel_pending %s)" % [Vector2(p.global_position.x, p.global_position.z).distance_to(home.travel_xz()), main.travel_pending])
	if render:
		main.env.set_hour(20.4)
		await frames(5)
		home._exterior_tick()
		hud_off = true
		look(home.lot(Vector3(4.5, 1.9, 13.0)), home.lot(Vector3(0.0, 1.5, 1.0)), 52.0)
		await settle(3.0)
		await shot("13_exterior_evening_home")
		unlook()
	_finish()

func _finish():
	print("B36H RESULT %d passed, %d failed" % [passes, fails])
	quit(0 if fails == 0 else 1)
