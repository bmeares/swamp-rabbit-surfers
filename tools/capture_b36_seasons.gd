extends SceneTree
# b36 SEASONS stills (needs a GPU: the Mac Mini). Every seasonal event's decorations on a forced date, and the
# shortcuts: zip lines (mat, cable, mid-ride), the Liberty Bridge rope, a locked gate, the broken and mended
# Cleveland Park footbridge, a BCycle Express kiosk.
# Run from game/: Godot --path . --rendering-driver metal --resolution 1600x900 -s ../tools/capture_b36_seasons.gd -- --out=/abs/dir
var main: Node
var p: CharacterBody3D
var cam: Camera3D
var sea: Node
var sc: Node
var out := "/tmp/srs-b36-seasons"
var only := ""

func frames(n: int):
	for i in n: await process_frame

func _initialize(): call_deferred("run")

func settle(secs := 4.0):
	var t := Time.get_ticks_msec() + secs * 1000.0
	while Time.get_ticks_msec() < t: await process_frame
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame
	await frames(20)

var _ui := {}  # CanvasLayer -> visible, as the game had it before the first 3D still hid them
func shot(name: String):
	for c in root.find_children("*", "CanvasLayer", true, false):
		if not _ui.has(c): _ui[c] = c.visible
		c.visible = false
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("SHOT ", out.path_join(name + ".png"))

func g(x: float, z: float) -> Vector3:
	return main.ground(Vector2(x, z))

# rider at r (free, so pickups and decor stream around them), camera at eye looking at look
func pose(r: Vector3, eye: Vector3, look: Vector3, hour := 12.0, secs := 5.0, hide_rider := false):
	main.env.set_hour(hour)
	await main.teleport(r + Vector3.UP * 0.3, true)
	p.parked = false
	await settle(secs)
	p.visible = not hide_rider
	p.parked = true
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	cam.make_current()
	await frames(12)

func event(eid: String, hour: float):
	sea.force_event(eid)
	main.env.set_hour(hour)
	await frames(5)

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and not main.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await main.begin(true)
	if main.me() == null: main._offline()
	await frames(10)
	p = main.me()
	main.env.frozen = true
	sea = get_first_node_in_group("seasonal_events")
	sc = get_first_node_in_group("shortcuts")
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 5000.0
	root.add_child(cam)
	if only == "" or only == "events": await events_shots()
	if only == "" or only == "shortcuts": await shortcut_shots()
	if only == "redo": await redo_shots()
	if only == "views": await views_shots()
	print("CAPTURE done")
	quit(0)

func events_shots():
	# Rows of kerbside decorations are shot down the sidewalk (row); rings and set pieces from a chosen side (ring).
	await event("fall_for_greenville", 15.0)
	await row("fall_for_greenville", "harvest_display", 15.0, "e01_fall_for_greenville_main_st")
	await event("pumpkin_season", 19.6)
	await row("pumpkin_season", "jack_trio", 19.6, "e02_pumpkin_season_main_st_dusk")
	var pk := g(-36, 56)
	await pose(pk + Vector3(3, 0, 3), pk + Vector3(3.5, 1.8, 3.5), pk + Vector3(0, 0.4, 0), 17.0, 5.0, true)
	await shot("e03_hidden_pumpkin_falls_park")
	await event("trail_leaves", 11.0)
	var t := g(-1274.4, -2269.5)
	await pose(t + Vector3(10, 0, 4), t + Vector3(12, 2.8, 6), t + Vector3(-2, 1.0, -1), 10.5, 7.0, true)
	await shot("e04_trail_leaves_golden_leaf_hampton")
	var lp := g(-1052, -716)
	await pose(lp + Vector3(4, 0, 4), lp + Vector3(5, 2.4, 5), lp + Vector3(0, 0.4, 0), 11.0, 5.0, true)
	await shot("e05_leaf_pile_unity_park")
	await event("holidays_on_main", 20.5)
	var i6 := 0
	for dv in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		i6 += 1
		await ring("holidays_on_main", Vector2(98, -369), dv, 15.0, 8.0, 4.5, 20.5, "e06_%d_holiday_tree_m_judson_night" % i6)
	await ring("holidays_on_main", Vector2(98, -369), Vector2(1, 0), 15.0, 8.0, 4.5, 13.0, "e07_holiday_tree_m_judson_day")
	await row("holidays_on_main", "lit_planter_tree", 20.5, "e07b_holidays_main_st_planters_night")
	await event("ice_on_main", 20.0)
	await ring("ice_on_main", Vector2(104.9, -256.3), Vector2(-1, -1), 30.0, 10.0, 0.0, 20.0, "e07c_ice_on_main_rink_from_nw")
	await ring("ice_on_main", Vector2(104.9, -256.3), Vector2(1, 1), 30.0, 10.0, 0.0, 20.0, "e07d_ice_on_main_rink_from_se")
	await ring("ice_on_main", Vector2(104.9, -256.3), Vector2(0, 1), 24.0, 1.8, 0.8, 20.0, "e07e_ice_on_main_rink_low_edge")
	await event("artisphere", 13.0)
	await row("artisphere", "easel", 13.0, "e08_artisphere_main_st")
	await event("duck_derby", 14.75)
	await pose(g(-30, 64), Vector3(-26, 8.0, 104), Vector3(14, -8.0, 60), 14.75, 7.0, true)
	await shot("e09_duck_derby_over_the_falls")
	await ring("duck_derby", Vector2(-40, 48), Vector2(-0.6, 1), 15.0, 4.0, 1.5, 14.75, "e10_duck_derby_booths")
	await event("noma_concerts", 19.5)
	await ring("noma_concerts", Vector2(334, -866), Vector2(-1, 0.25), 20.0, 4.5, 1.5, 19.5, "e11_noma_square_concert")
	await ring("noma_concerts", Vector2(334, -866), Vector2(1, -0.6), 40.0, 12.0, 1.5, 19.5, "e11b_noma_square_wide")
	await event("fourth_at_unity", 21.8)
	var u := g(-1088, -742)
	await pose(u + Vector3(12, 0, 12), u + Vector3(22, 4.0, 26), u + Vector3(40, 50.0, 40), 21.8, 8.0)
	await shot("e12_fourth_at_unity_fireworks")
	await ring("fourth_at_unity", Vector2(-1084, -738), Vector2(1, 0.4), 34.0, 7.0, 0.5, 18.5, "e13_fourth_at_unity_picnic")

# Four sides each, high enough to clear the roofs: pick the clear one by eye.
func redo_shots():
	await event("duck_derby", 14.75)
	var n := 0
	for dv in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		n += 1
		await ring("duck_derby", Vector2(-40, 48), dv, 16.0, 8.0, 1.5, 14.75, "r10_%d_duck_derby_booths" % n)
	await event("noma_concerts", 19.5)
	n = 0
	for dv in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		n += 1
		await ring("noma_concerts", Vector2(334, -866), dv, 24.0, 9.0, 1.5, 19.5, "r11_%d_noma_square" % n)
	await event("fourth_at_unity", 18.5)
	n = 0
	for dv in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		n += 1
		await ring("fourth_at_unity", Vector2(-1084, -738), dv, 30.0, 10.0, 0.5, 18.5, "r13_%d_fourth_at_unity" % n)

# Pick cameras that see the target: ray from the eye to the aim point (and short rays round the eye) must hit no collider.
func _clear(eye: Vector3, aim: Vector3) -> bool:
	var sp := root.world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, aim)
	q.exclude = [p.get_rid()]
	if not sp.intersect_ray(q).is_empty(): return false
	for d in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
		var q2 := PhysicsRayQueryParameters3D.create(eye, eye + d * 1.6)
		q2.exclude = [p.get_rid()]
		if not sp.intersect_ray(q2).is_empty(): return false
	return true

func best_views(c2: Vector2, aim_up: float, hour: float, name: String, n: int, dists := [16.0, 22.0, 30.0], ups := [5.0, 8.0, 12.0]):
	var c: Vector3 = g(c2.x, c2.y)
	await pose(c, c + Vector3(0, 30, 0), c, hour, 6.0, true)  # stream and settle round the centre
	var cands := []
	for k in 16:
		var ang := TAU * k / 16.0
		for d in dists:
			for u in ups:
				var e2: Vector2 = c2 + Vector2.from_angle(ang) * d
				var eye: Vector3 = g(e2.x, e2.y) + Vector3.UP * u
				var aim := c + Vector3.UP * aim_up
				if _clear(eye, aim): cands.append([ang, d, u, eye])
	var picked := []
	for cd in cands:
		var ok := true
		for pk in picked:
			if absf(angle_difference(cd[0], pk[0])) < 1.0: ok = false
		if ok and picked.size() < n: picked.append(cd)
	print("FRAME views ", name, " candidates ", cands.size(), " picked ", picked.size())
	var i := 0
	for pk in picked:
		i += 1
		cam.global_position = pk[3]
		cam.look_at(c + Vector3.UP * aim_up, Vector3.UP)
		cam.make_current()
		await frames(10)
		await shot("%s_%d" % [name, i])

func views_shots():
	await event("duck_derby", 14.75)
	await best_views(Vector2(-30, 58), 1.0, 14.75, "v10_duck_derby", 3)
	await event("noma_concerts", 19.5)
	await best_views(Vector2(328, -866), 1.2, 19.5, "v11_noma_audience", 3)
	await event("fourth_at_unity", 18.5)
	await best_views(Vector2(-1080, -735), 0.8, 18.5, "v13_fourth_picnic", 3, [20.0, 30.0, 40.0], [6.0, 10.0, 15.0])

func _decor_pts(eid: String, look: String) -> Array:
	var out := []
	var dn: Node = sea.decor.get(eid)
	if dn == null: return out
	for mmi in dn.get_children():
		if mmi is MultiMeshInstance3D and mmi.has_meta("xforms") and str(mmi.name).begins_with("Decor_" + look):
			for xf: Transform3D in mmi.get_meta("xforms"): out.append(xf.origin)
	return out

# Down the sidewalk along a row of one decoration: the instance with the most of its own kind within 40 m, looking
# toward its nearest neighbour on the same side, from a little behind and beside it at eye height.
func row(eid: String, look: String, hour: float, name: String):
	var pts := _decor_pts(eid, look)
	if pts.is_empty():
		print("FRAME nothing placed for ", eid, "/", look)
		return
	var best: Vector3 = pts[0]
	var bn := -1
	for a: Vector3 in pts:
		var n := 0
		for b: Vector3 in pts:
			if a.distance_to(b) < 40.0: n += 1
		if n > bn:
			bn = n
			best = a
	var nb: Vector3 = best
	var nd := INF
	for b: Vector3 in pts:
		var d := best.distance_to(b)
		if d > 4.0 and d < nd:
			nd = d
			nb = b
	var dir := ((nb - best) * Vector3(1, 0, 1)).normalized()
	if dir == Vector3.ZERO: dir = Vector3.FORWARD
	var side := dir.cross(Vector3.UP)
	var eye_xz := best - dir * 6.0 + side * 1.2
	var eye: Vector3 = main.ground(Vector2(eye_xz.x, eye_xz.z)) + Vector3.UP * 1.7
	await pose(best - dir * 3.0, eye, best + dir * 5.0 + Vector3.UP * 0.5, hour, 6.0, true)
	print("FRAME row ", name, " at ", best, " n ", bn)
	await shot(name)

# From one side of a centre (a set piece, a ring of decorations), dist back and up metres high.
func ring(eid: String, c2: Vector2, from: Vector2, dist: float, up: float, aim_y: float, hour: float, name: String):
	var c: Vector3 = g(c2.x, c2.y)
	var e2 := c2 + from.normalized() * dist
	var eye: Vector3 = g(e2.x, e2.y) + Vector3.UP * up
	await pose(g(e2.x, e2.y), eye, c + Vector3.UP * aim_y, hour, 6.0, true)
	print("FRAME ring ", name, " at ", c)
	await shot(name)

func shortcut_shots():
	for id in sc.order: sc.open(id, true)
	# zip line from the Falls Tower roof: the mat and the cable over the Reedy
	var ft: Vector3 = sc.pt("zip_falls_tower", "top")
	var fb: Vector3 = sc.pt("zip_falls_tower", "bottom")
	var fdir: Vector3 = ((fb - ft) * Vector3(1, 0, 1)).normalized()
	await pose(ft + Vector3(0, 0, 0), ft - fdir * 5.0 + Vector3(1.5, 4.5, 0), ft + fdir * 45.0 + Vector3(0, -22, 0), 16.0, 6.0)
	await shot("s01_zip_falls_tower_mat_and_cable")
	# the Honor Tower zip mid-ride
	var ht: Vector3 = sc.pt("zip_honor_tower", "top")
	await pose(ht, ht + Vector3(4, 3, 6), ht + Vector3(30, -10, 15), 10.0, 6.0)
	sc.start_zip("zip_honor_tower")
	await secs_wait(7.0)
	cam.make_current()
	var rp := p.global_position
	cam.global_position = rp + Vector3(-6, 2.0, 8)
	cam.look_at(rp + Vector3(0, 0.5, 0), Vector3.UP)
	await frames(2)
	await shot("s02_zip_honor_tower_mid_ride")
	while sc.riding(): await process_frame
	# the rope off the Liberty Bridge, seen from the rocks below
	var rb: Vector3 = sc.pt("rope_liberty_bridge", "bottom")
	await pose(rb + Vector3(1, 0, 1), rb + Vector3(-3.0, 2.0, 7.0), rb + Vector3(0, 9.0, -2.0), 12.0, 7.0, true)
	await shot("s04_rope_liberty_bridge")
	# the Peace Center gate (locked) and the Cleveland Park footbridge broken then mended
	main.save.shortcuts.open.erase("gate_peace_center")
	main.save.shortcuts.open.erase("bridge_cleveland_park")
	for id in ["gate_peace_center", "bridge_cleveland_park"]:
		if is_instance_valid(sc.built.get(id)):
			sc.built[id].queue_free()
			sc.built.erase(id)
	var ga: Vector3 = sc.pt("gate_peace_center", "a")
	var gb: Vector3 = sc.pt("gate_peace_center", "b")
	var gm := ga.lerp(gb, 0.5)
	await pose(gb + Vector3(3, 0, -3), gm + Vector3(9, 4.0, 9), ga.lerp(gb, 0.15), 11.0, 6.0, true)
	await shot("s05_gate_peace_center_locked")
	var ca: Vector3 = sc.pt("bridge_cleveland_park", "a")
	var cb: Vector3 = sc.pt("bridge_cleveland_park", "b")
	var cm := ca.lerp(cb, 0.5)
	await pose(ca + Vector3(-3, 0, -3), cm + Vector3(12, 5.0, -8), cm, 11.0, 6.0, true)
	await shot("s06_cleveland_footbridge_broken")
	sc.open("bridge_cleveland_park", true)
	await pose(ca + Vector3(-3, 0, -3), cm + Vector3(12, 5.0, -8), cm, 11.0, 3.0, true)
	await shot("s07_cleveland_footbridge_mended")
	# BCycle Express kiosk by the Swamp Rabbit Cafe station
	var k: Vector3 = sc.pt("bcycle_cafe_cityhall", "kiosk_a")
	await pose(k + Vector3(2, 0, 2), k + Vector3(3.5, 2.0, 4.0), k + Vector3(0, 1.6, 0), 11.0, 5.0)
	await shot("s08_bcycle_express_kiosk_cafe")
	# the map with the shortcut diamonds (open, and one still locked)
	await map_shots()
	# last: the long trip to Paris Mountain (the city streams back slowly after it)
	# Paris Mountain: the mast on the summit, the long cable down the south slope, and a rider partway down
	var pm: Vector3 = sc.pt("zip_paris_summit", "top")
	var pb: Vector3 = sc.pt("zip_paris_summit", "bottom")
	var pdir: Vector3 = ((pb - pm) * Vector3(1, 0, 1)).normalized()
	await pose(pm - pdir * 3.0, pm - pdir * 8.0 + Vector3(0, 16.0, 0), pm + pdir * 90.0 + Vector3(0, -30, 0), 9.5, 7.0)
	await shot("s03_zip_paris_summit_mast")
	await pose(pm - pdir * 3.0, pm - pdir * 16.0 + Vector3(5, 3.0, 0), pm + Vector3(0, 20.0, 0), 9.5, 6.0)
	await shot("s03c_zip_paris_mast_from_ground")
	await pose(pm, pm - pdir * 5.0 + Vector3(3, 3, 0), pm + pdir * 40.0, 9.5, 3.0)
	sc.start_zip("zip_paris_summit")
	await secs_wait(22.0)
	cam.make_current()
	var pr := p.global_position
	cam.global_position = pr - pdir * 9.0 + Vector3(4, 2.5, 0)
	cam.look_at(pr + pdir * 6.0, Vector3.UP)
	await frames(2)
	await shot("s03b_zip_paris_mid_ride")
	while sc.riding(): await process_frame

func map_shots():
	main.save.shortcuts.open = sc.order.duplicate()
	main.save.shortcuts.open.erase("gate_rusty")  # one still locked, to show both glyphs
	var m = main.get("map")
	if m == null or not m.has_method("open_at"): return
	p.visible = true
	p.parked = false
	for v in [[Vector2(-300, -250), 6.0, "s09_map_shortcuts_downtown"], [Vector2(-600, -500), 3.0, "s10_map_shortcuts_city"]]:
		m.open_at(v[0], v[1])
		await frames(30)
		await secs_wait(1.5)
		await shot_ui(v[2])
	m.visible = false

func shot_ui(name: String):  # keeps the UI layers (the map)
	for c in _ui:
		if is_instance_valid(c): c.visible = _ui[c]
	await frames(4)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("SHOT ", out.path_join(name + ".png"))

func secs_wait(t: float):
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end: await process_frame
