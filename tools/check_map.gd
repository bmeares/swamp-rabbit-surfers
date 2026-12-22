# Map screen (offline session): a tap on the map drops a pin, its "Fast travel" button teleports the rider to that
# point at terrain height; the search box filters landmarks; travel is refused during a mini-game (time trial).
# Labels by zoom band (ui/map_screen.gd BANDS): wide = neighbourhood names + the six top landmarks only; mid adds
# parks and landmarks (no restaurants / stops); close adds restaurants, kiosks and stops; overlapping points
# become cluster pills, and at every band no two visible labels overlap by more than 20% of the smaller one.
# A cluster tap zooms into it; pinch (two ScreenDrag fingers) zooms about the fingers; a drag pans without
# dropping a pin; "You are here" is on screen; a trailhead kiosk opens the map centred on the kiosk (close band).
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_map.gd
extends SceneTree

var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func click(map: Control, at: Vector2):
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		map._gui_input(e)

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()  # b35 integration: the title screen otherwise owns input
	var p: Node3D = main.me()
	var map: Control = main.map
	map.size = Vector2(1280, 720)
	map.visible = true
	for i in 3: await process_frame
	# tap the KGMU apron area -> pin + card; the card's Fast travel goes there
	map._view()
	var px_m: float = 1.0 / map._k()
	var want := Vector2(main.lm.kgmu_downtown_airport.x, main.lm.kgmu_downtown_airport.z)
	for dx in range(0, 40):  # an empty spot next to KGMU (a tap on a label pins that place instead)
		var q: Vector2 = want + Vector2(dx * 60.0, 300.0)
		if not map.placed.any(func(e): return e.r.grow(8.0).has_point(map.to_map(q))):
			want = q
			break
	click(map, map.to_map(want))
	var card: Control = map.get_node("PinCard")
	var pinned: bool = card.visible and map.pending.distance_to(want) < px_m * 1.5 and map.visible
	card.find_child("Travel", true, false).pressed.emit()
	for i in 5: await physics_frame
	for i in 900:  # b36: teleport() is async now (travel cover fade + landing-area stream)
		if not main.travel_pending: break
		await process_frame
	for i in 3: await physics_frame
	var got := Vector2(p.global_position.x, p.global_position.z)
	var ground: float = main.get_node("World").terrain.height(got.x, got.y)
	var err := got.distance_to(want)
	ok("travel", pinned and err < px_m * 1.5 and absf(p.global_position.y - ground) <= 1.5 and not map.visible,
		"tap -> pin %s (card %s); Fast travel -> %s, %.1f m from the tap (map px ~%.1f m), y-terrain=%.2f, map closed=%s msg=%s" % [
		map.pending.snappedf(0.1) if map.pending != Vector2.INF else "-", card.visible, got.snappedf(0.1), err, px_m, p.global_position.y - ground, not map.visible, main.msg])
	map.visible = true
	for i in 3: await process_frame
	map.search.text = "kgmu"
	map._filter()
	ok("search", map.shown.size() == 1, "'kgmu' -> %s" % [map.shown.map(func(s): return s[0])])
	map.search.text = "101 N Main St"
	map._filter()
	var address_ok: bool = map.shown.any(func(s): return s[0] == "101 North Main Street")
	map.search.text = "99999 N Main St"
	map._filter()
	address_ok = address_ok and map.shown.is_empty()
	map.search.text = "Swamp Rabit Cafe"
	map._filter()
	var fuzzy_ok: bool = map.shown.any(func(s): return s[0] == "Swamp Rabbit Cafe")
	map.search.text = "Judson Mill"
	map._filter()
	var outside_ok: bool = not map.shown.any(func(s): return s[0] == "Judson Mill")
	ok("lookup", address_ok and fuzzy_ok and outside_ok, "real 101 N Main St alias=%s, nonexistent number refused=%s, fuzzy cafe=%s, out-of-focus mill hidden=%s" % [address_ok, address_ok, fuzzy_ok, outside_ok])
	map.search.text = ""
	map._filter()
	# zoom bands: whole map, mid and close over downtown
	var down := Vector2(120, -450)
	var st := {}
	for z in [1.0, 4.0, 12.0]:
		map.zoom = z
		map.focus = down if z > 1.0 else Vector2.INF
		map._view()
		st[z] = map.label_stats()
	var k1: Dictionary = st[1.0].kinds
	var k2: Dictionary = st[4.0].kinds
	var k3: Dictionary = st[12.0].kinds
	# b36: landmarks.json "map_band": 0 puts a landmark on the wide band on purpose
	var wide_lms: int = (JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")) as Array).filter(func(l): return int(l.get("map_band", 1)) == 0).size()
	var wide_ok: bool = k1.keys().all(func(k): return k in ["top", "hood", "cluster", "landmark"]) and k1.get("landmark", 0) <= wide_lms and k1.get("top", 0) + k1.get("cluster", 0) >= 5 and k1.get("hood", 0) >= 6 and st[1.0].labels <= 60
	var mid_ok: bool = k2.get("park", 0) + k2.get("landmark", 0) >= 3 and not k2.has("food") and not k2.has("stop") and st[4.0].labels <= 70
	var close_ok: bool = k3.get("food", 0) + k3.get("stop", 0) + k3.get("cluster", 0) >= 5 and (k3.has("food") or k3.has("stop"))
	var worst: float = [st[1.0].worst_overlap, st[4.0].worst_overlap, st[12.0].worst_overlap].max()
	ok("bands", wide_ok and mid_ok and close_ok and st[1.0].band == 0 and st[4.0].band == 1 and st[12.0].band == 2,
		"wide %d labels %s | mid %d %s | close %d %s" % [st[1.0].labels, k1, st[4.0].labels, k2, st[12.0].labels, k3])
	ok("overlap", worst <= 0.2, "worst overlap between two visible labels %.0f%% (limit 20%%)" % (worst * 100.0))
	# A close pan should use the retained view and translated labels, while only
	# nearby geometry is selected for drawing.
	map.zoom = 12.0
	map.focus = down
	map._view()
	var visible_lines: int = map._lines.filter(func(line): return map._base_view.intersects(line[2])).size()
	var visible_polys: int = map._polys.filter(func(poly): return map._base_view.intersects(poly[2])).size()
	var label_origin: Vector2 = map._label_center
	map._gesture = true
	var pan_started := Time.get_ticks_msec()
	for i in 60:
		map.focus += Vector2(1.0 / map._k(), 0)
		map._view()
	var pan_ms := Time.get_ticks_msec() - pan_started
	var retained: bool = map._label_center == label_origin and map.labels.position.length() > 0.0
	map._gesture = false
	map._view()
	ok("pan", visible_lines > 0 and visible_lines < map._lines.size() / 2 and visible_polys > 0 and visible_polys < map._polys.size() / 4 and retained and pan_ms < 1000,
		"visible geometry %d/%d lines, %d/%d polys; 60 pan updates in %d ms, labels translated=%s" % [visible_lines, map._lines.size(), visible_polys, map._polys.size(), pan_ms, retained])
	# a cluster tap zooms in on it
	var cl: Array = map.placed.filter(func(e): return e.members.size() > 1 and Rect2(Vector2.ZERO, map.size).encloses(e.r))
	var z0: float = map.zoom
	if cl:
		map._tap(cl[0].r.get_center())
		for i in 40: await process_frame
	ok("cluster", cl.size() > 0 and map.zoom > z0 * 1.4 and not map.get_node("PinCard").visible,
		"%d clusters at close zoom; tap one of %d -> zoom %.1f -> %.1f" % [cl.size(), cl[0].members.size() if cl else 0, z0, map.zoom])
	# pinch: two fingers spreading 100 -> 200 px zoom 2x about their midpoint; a drag pans, no pin
	map.zoom = 2.0
	map.focus = down
	map._view()
	var mid := Vector2(500, 360)
	var anchor: Vector2 = map.to_world(mid)
	for f in [[0, mid - Vector2(50, 0)], [1, mid + Vector2(50, 0)]]:
		var t := InputEventScreenTouch.new()
		t.index = f[0]
		t.position = f[1]
		t.pressed = true
		map._gui_input(t)
	for step in 5:
		for f in 2:
			var d := InputEventScreenDrag.new()
			d.index = f
			d.position = mid + Vector2((50.0 + step * 12.5) * (1 if f else -1), 0)
			map._gui_input(d)
	for f in 2:
		var t := InputEventScreenTouch.new()
		t.index = f
		t.pressed = false
		map._gui_input(t)
	var drift: float = map.to_world(mid).distance_to(anchor) * map._k()  # px
	var pinch_ok: bool = absf(map.zoom - 4.0) < 0.3 and drift < 2.0
	var c0: Vector2 = map.center()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(600, 400)
	map._gui_input(e)
	var mm := InputEventMouseMotion.new()
	mm.position = Vector2(700, 400)
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	map._gui_input(mm)
	e = e.duplicate()
	e.pressed = false
	e.position = mm.position
	map._gui_input(e)
	var panned: float = (c0 - map.center()).x * map._k()
	ok("gestures", pinch_ok and absf(panned - 100.0) < 2.0 and map.pending == Vector2.INF,
		"pinch 100 -> 200 px: zoom 2.0 -> %.2f, point under the fingers moved %.1f px; drag 100 px -> panned %.1f px, pin=%s" % [
		map.zoom, drift, panned, map.pending != Vector2.INF])
	# Aerial: the toggle (in the zoom column) swaps the paper relief for the aerial rasters (8 m + 2 m core), shows the
	# imagery credit and saves the choice in settings.json; labels still never overlap; off restores the relief. No PNGs
	# (regenerable, gitignored): no toggle.
	var abtn: Button = map.aerial_btn  # (the canvas also has a Node2D named "Aerial")
	if map.aerial_available():
		map.zoom = 4.0
		map.focus = down
		map._view()
		abtn.pressed.emit()
		await process_frame
		var st_on = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		var ast: Dictionary = map.label_stats()
		var credit: Label = map.get_node("AerialCredit")
		var on_ok: bool = map.aerial_on and map.aerial.visible and not map.relief.visible and map._aer.size() == 2 and credit.visible \
			and credit.text == map.AERIAL_CREDIT.to_upper() and Rect2(Vector2.ZERO, map.size).encloses(Rect2(credit.position, credit.size)) and not Rect2(credit.position, credit.size).intersects(Rect2(map.legend.position, map.legend.size)) \
			and st_on is Dictionary and st_on.get("map_aerial") == true and ast.worst_overlap <= 0.2 and map.aerial.scale == map.base.scale and map.aerial.position == map.base.position
		abtn.pressed.emit()
		await process_frame
		var st_off = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
		ok("aerial", abtn.is_visible_in_tree() and on_ok and not map.aerial_on and map.relief.visible and not credit.visible and st_off.get("map_aerial") == false,
			"toggle shown; on: %d rasters %s, relief hidden, credit \"%s\" at %s, settings map_aerial=%s, label overlap %.0f%%; off: relief back, credit hidden, saved %s" % [
			map._aer.size(), map._aer.map(func(e): return e[0].get_size()), credit.text, credit.position.snappedf(1), st_on.get("map_aerial") if st_on is Dictionary else "-",
			ast.worst_overlap * 100.0, st_off.get("map_aerial") if st_off is Dictionary else "-"])
	else:
		ok("aerial", abtn != null and not abtn.visible, "no aerial PNGs (tools/bwg/export_aerial.py): toggle hidden")
	# you are here, and a kiosk opens on the kiosk
	var me_at: Vector2 = map.to_map(Vector2(p.global_position.x, p.global_position.z))
	var ks: Array = main.get_node("World").kiosks
	var kxz: Vector2 = ks[0][1] if ks else Vector2.ZERO
	map.visible = false
	map.open_at(kxz)
	for i in 3: await process_frame
	var kat: Vector2 = map.to_map(kxz)
	var kst: Dictionary = map.label_stats()
	ok("kiosk", ks.size() > 0 and map.visible and map.band() == 2 and kat.distance_to(map._view_px_center()) < 1.0 and kst.kinds.get("kiosk", 0) + kst.clusters > 0,
		"%d kiosks; open_at %s: band %d, kiosk at %s (view centre %s), labels %s" % [ks.size(), kxz.snappedf(0.1), map.band(), kat.snappedf(0.1), map._view_px_center(), kst.kinds])
	map.zoom = 3.0
	map.focus = Vector2(p.global_position.x, p.global_position.z)
	map._view()
	me_at = map.to_map(Vector2(p.global_position.x, p.global_position.z))
	ok("you", map._player() == p and Rect2(Vector2.ZERO, map.size).has_point(me_at), "You are here at %s" % me_at.snappedf(0.1))
	map.visible = false
	# during the Unity Park time trial: the trip goes ahead and ends the trial (b75: only a story chapter keeps her here)
	p.global_position = main.checkpoints[0]
	for i in 120:  # b36: the trial starts on the server tick once the rider is in the first ring
		await physics_frame
		if main.busy(1): break
	var at := p.global_position
	map.travel.emit(want)
	for i in 900:
		await physics_frame
		if not main.busy(1) and p.global_position.distance_to(at) > 1.0: break
	var left: bool = not main.busy(1) and p.global_position.distance_to(at) > 1.0
	ok("trial", left, "busy=%s moved=%.1f m msg=%s" % [main.busy(1), p.global_position.distance_to(at), main.msg])
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
