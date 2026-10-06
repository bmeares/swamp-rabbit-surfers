extends SceneTree
# b36 FIXES (docs/CHECKPOINT-b36-fixes.md): the far-detail residents wave with the attached-arm clip (LOD1 == LOD0
# wave), traffic holds still and hides near a cutscene camera and comes back after, the Collection renders every
# "collection_provider" as its own tab, the map draws HOME's home_marker() (with a Home button that pins it for Fast
# travel) and SEASONS' shortcut map_markers() defensively, the Falls Tower roof HVAC is a shade darker.
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b36_fixes.gd
# Stills:    Godot --path game -s res://../tools/check_b36_fixes.gd -- --render --out=/abs/dir   (the Mac)
var failures := 0
var passes := 0
var render := false
var out := ""
var host: Node

class Provider extends Node:
	func _ready(): add_to_group("collection_provider")
	func collection_tab_title() -> String: return "B36 stub"
	func collection_sections() -> Array:
		return [{"title": "Stub home", "text": "Your place in Greenville.", "rows": [{"label": "Front porch swing", "value": "Placed", "done": true},
			{"label": "Reading lamp", "value": "120 Rabbit Bucks", "done": false}, {"label": "Garden bed", "value": "2 / 3 seedlings", "done": false, "fill": 0.66}]},
			{"title": "Visitors", "rows": [{"label": "Mike stopped by", "value": "Tuesday", "done": true}]}, "not a section", {"rows": "bad rows"}]

class BadProvider extends Node:  # a provider returning junk must not break the screen
	func _ready(): add_to_group("collection_provider")
	func collection_sections(): return "nope"

class HomeStub extends Node:
	var at := Vector3.ZERO
	func _ready(): add_to_group("home")
	func home_marker() -> Dictionary: return {"pos": at, "label": "Home"}

class Shortcuts extends Node:
	var pts: Array = []
	func _ready(): add_to_group("shortcuts")
	func map_markers() -> Array:  # like shortcuts.gd: kind shortcut_*, open + glyph (">" open, "?" locked)
		var out := []
		for i in pts.size():
			out.append({"pos": pts[i], "label": "Shortcut gate", "kind": "shortcut_gate", "open": i % 2 == 0, "glyph": ">" if i % 2 == 0 else "?"})
		return out + [{"no_pos": true}, 7]

func check(ok: bool, label: String):
	print("B36F ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func still(name: String):
	if not render: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B36F STILL ", name)

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 20: await process_frame

func run():
	var args := OS.get_cmdline_user_args()
	render = "--render" in args
	for a in args: if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://../build/b36-fixes")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("Basic" if not render else "High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	if render:
		root.disable_3d = false  # _offline() skips begin(): the 3D view would stay off (grey first stills)
		if host.has_node("World"): host.get_node("World").visible = true
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
		root.size = Vector2i(1280, 800)
	host.SAVE = "user://b36_fixes_fixture.json"
	host.lifestyle.director.set_process(false)
	host.content.zones_enabled = false
	host.env.load_state({"season": "fall", "hour": 14.0, "frozen": true})
	var p: Node3D = host.me()
	await lod_wave()
	print("B36F map after lod: ", host.map)
	await traffic_cutscene(p)
	print("B36F map after traffic: ", host.map)
	await collection()
	print("B36F map after collection: ", host.map)
	await map_markers(p)
	await hvac(p)
	print("B36F COMPLETE passes=%d failures=%d" % [passes, failures])
	quit(1 if failures else 0)

# --- 1. far residents wave with the new clip -------------------------------------------------------------------
func _anim(path: String, clip: String) -> Animation:
	var n: Node = load(path).instantiate()
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false).front() if n.find_children("*", "AnimationPlayer", true, false) else null
	var a: Animation = ap.get_animation(clip).duplicate() if ap and ap.has_animation(clip) else null
	n.free()
	return a

func _same(a: Animation, b: Animation) -> bool:
	if a == null or b == null or a.get_track_count() != b.get_track_count(): return false
	var tracks := {}
	for i in a.get_track_count(): tracks["%s|%d" % [a.track_get_path(i), a.track_get_type(i)]] = i
	for j in b.get_track_count():
		var k := "%s|%d" % [b.track_get_path(j), b.track_get_type(j)]
		if not tracks.has(k): return false
		var i: int = tracks[k]
		if a.track_get_key_count(i) != b.track_get_key_count(j): return false
		for q in a.track_get_key_count(i):
			var va = a.track_get_key_value(i, q)
			var vb = b.track_get_key_value(j, q)
			if typeof(va) != typeof(vb): return false
			if va is Quaternion and not (va as Quaternion).is_equal_approx(vb): return false
			if va is Vector3 and not (va as Vector3).is_equal_approx(vb): return false
	return true

func lod_wave():
	var bodies := ["athletic_female", "athletic_male", "average_female", "average_male", "slim_female", "slim_male", "sturdy_female", "sturdy_male", "child", "elder"]
	var same := 0
	var bad := []
	for b in bodies:
		var l0 := "res://assets/v2/npc/%s.glb" % b
		var l1 := "res://assets/v2/npc/%s_lod1.glb" % b
		if not ResourceLoader.exists(l0) or not ResourceLoader.exists(l1):
			bad.append(b + " missing")
			continue
		if _same(_anim(l0, "wave"), _anim(l1, "wave")): same += 1
		else: bad.append(b)
	check(same == bodies.size(), "the 10 far-detail (LOD1) resident libraries wave with the LOD0 attached-arm clip (%d/10, differ: %s)" % [same, bad])
	if not render: return
	# a resident 55 m out (LOD1 range 40-120 m), waving, through a long lens
	var at: Vector3 = host.ground(Vector2(host.lm.unity_park.x, host.lm.unity_park.z) + Vector2(-60, 40))
	var row := {"id": "b36_wave", "body_type": "average", "sex": "female", "age_band": "adult", "outfit_style": "casual", "outfit": "b36"}
	row = root.get_node("Crowd").pick_look(row)
	var g: Node3D = host.content.npc_body(row)
	host.add_child(g)
	g.global_position = at
	var l1: Node3D = g.get_meta("lod1") if g.has_meta("lod1") else null
	if l1:
		host.add_child(l1)
		l1.global_position = at
	for n in [g, l1]:
		if n == null: continue
		for ap: AnimationPlayer in n.find_children("*", "AnimationPlayer", true, false):
			if ap.has_animation("wave"):
				ap.get_animation("wave").loop_mode = Animation.LOOP_LINEAR
				ap.play("wave")
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.fov = 6.0
	cam.global_transform = Transform3D(Basis(), at + Vector3(0, 1.4, 55)).looking_at(at + Vector3.UP * 1.1, Vector3.UP)
	cam.make_current()
	await settle(10)
	for k in 3:
		await create_timer(0.35).timeout
		await still("01_far_lod1_wave_%d" % k)
	cam.queue_free()
	g.queue_free()
	if l1: l1.queue_free()
	if host.me().cam: host.me().cam.make_current()

# --- 2. traffic stops and hides near a cutscene camera ------------------------------------------------------------
func traffic_cutscene(p: Node3D):
	var crowd: Node = root.get_node_or_null("Crowd")
	var tr: Node = crowd.traffic if crowd else null
	if tr == null:
		check(false, "Crowd traffic present")
		return
	# Main Street by the Peace Center: busy downtown traffic
	var spot := Vector2(host.lm.main_street.x, host.lm.main_street.z) if host.lm.has("main_street") else Vector2(120, -450)
	await host.teleport(host.ground(spot))
	host.env.load_state({"season": "fall", "hour": 17.5, "frozen": true})
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		await physics_frame
		if tr.cars.filter(func(c): return not c.dead and c.node != null and c.xz.distance_to(spot) < 120.0).size() >= 4: break
	var near0: Array = tr.cars.filter(func(c): return not c.dead and c.node != null and c.xz.distance_to(spot) < 120.0)
	if render:
		await settle(15)
		await still("02_main_st_before_cutscene")
	host._ensure_cutscenes()
	host.cutscenes.play("post:q_mike_pizza", Callable(), true)
	var ok_on := false
	for i in 300:
		await process_frame
		if host.cutscenes.active() and tr.cut_hold: ok_on = true; break
	for i in 10: await physics_frame
	var cam := root.get_viewport().get_camera_3d()
	var cc: Vector3 = cam.global_position if cam else Vector3.INF
	var shown_near := 0
	var pos_a := {}
	for c in tr.cars:
		if c.dead or c.node == null: continue
		pos_a[c.id] = c.xz
		if c.node.visible and (Vector2(cc.x, cc.z).distance_to(c.xz) < tr.CUT_R or c.xz.distance_to(Vector2(p.global_position.x, p.global_position.z)) < tr.CUT_RIDER_R): shown_near += 1
	for i in 60: await physics_frame
	var moved := 0
	for c in tr.cars:
		if not c.dead and pos_a.has(c.id) and (c.xz as Vector2).distance_to(pos_a[c.id]) > 0.05: moved += 1
	check(ok_on and shown_near == 0 and moved == 0 and tr.cut_hidden >= 0,
		"cutscene playing: traffic held (%d cars near before; %d hidden near the camera, %d still visible near it, %d moved in 1 s)" % [near0.size(), tr.cut_hidden, shown_near, moved])
	if render:
		await create_timer(1.5).timeout
		await still("02_cutscene_no_traffic_a")
		if host.cutscenes.view: host.cutscenes.view.finish_typing(); host.cutscenes.view.advanced.emit()
		await create_timer(2.0).timeout
		await still("02_cutscene_no_traffic_b")
	if host.cutscenes.view: host.cutscenes.view.skipped.emit()
	for i in 600:
		await process_frame
		if not host.cutscenes.active(): break
	for i in 120: await physics_frame
	var vis: int = tr.cars.filter(func(c): return not c.dead and c.node != null and c.node.visible).size()
	var moving := 0
	for c in tr.cars:
		if not c.dead and pos_a.has(c.id) and (c.xz as Vector2).distance_to(pos_a[c.id]) > 0.5: moving += 1
	check(not tr.cut_hold and vis > 0 and moving > 0, "after the scene: traffic shows (%d visible) and drives on (%d moved)" % [vis, moving])

# --- 3. the Collection renders every provider ---------------------------------------------------------------------
func collection():
	var prov := Provider.new()
	prov.name = "HomeProviderStub"
	root.add_child(prov)
	var junk := BadProvider.new()
	junk.name = "JunkProvider"
	root.add_child(junk)
	await process_frame
	host.lifestyle.open_collection()
	await frames(3)
	var cs: Node = host.lifestyle.panel
	var tabs: Array = cs.tabs_row.get_children().map(func(b): return b.text)
	check("B36 stub" in tabs and tabs.find("B36 stub") < tabs.find("Milestones") and "Secrets" in tabs and "Junk Provider" in tabs, "provider tabs render before Milestones: %s" % [tabs])
	cs.tab = "B36 stub"
	cs.refresh()
	await frames(2)
	var rows: Array = cs.list.get_children().map(func(b): return (b.find_children("*", "Label", true, false).front() as Label).text)
	check(rows == ["Stub home", "Front porch swing", "Reading lamp", "Garden bed", "Visitors", "Mike stopped by"], "the Home tab lists its sections and rows: %s" % [rows])
	check(cs.entries.values().filter(func(e): return e.kind == "provider" and e.owned).size() == 2, "done rows read as owned (gold dot)")
	if render:
		cs.select("prov:HomeProviderStub:1:3")
		await frames(4)
		await still("03_collection_provider_tab")
	host.lifestyle.close_panel()
	prov.queue_free()
	junk.queue_free()
	await frames(2)

# --- 4. the map draws home and shortcut markers; Home pins Fast travel --------------------------------------------
func map_markers(p: Node3D):
	var home := HomeStub.new()
	home.at = host.ground(Vector2(host.lm.falls_park.x, host.lm.falls_park.z) + Vector2(140, -60)) if host.lm.has("falls_park") else Vector3(100, 0, -200)
	root.add_child(home)
	var sc := Shortcuts.new()
	sc.pts = [home.at + Vector3(260, 0, 140), Vector2(home.at.x - 250, home.at.z + 150)]  # far from HOME's cottage and SEASONS' gates
	root.add_child(sc)
	await process_frame
	var map: Control = host.map
	if map == null:  # b36 debug: where did main.map go?
		for n in root.find_children("*", "Control", true, false):
			if n.get_script() and str(n.get_script().resource_path).ends_with("map_screen.gd"): map = n
		print("B36F main.map was null; found map_screen node: ", map)
	if map == null:
		check(false, "the map screen exists")
		return
	map.visible = true
	await frames(4)
	var ov: Control = map.overlay
	ov._poll_secrets()
	var styles: Array = ov._markers.map(func(m): return str(m.get("_style", "secret")) if m is Dictionary else "?")
	check(styles.count("home") == 1 and styles.count("shortcut") >= 2 and ov._markers.all(func(m): return m is Dictionary and m.has("pos")), "map markers: home 1 (the first home provider), shortcuts >= 2 (stubs + SEASONS' gates; junk ignored): %s" % [styles])
	map._tick_home_button(1.0)
	check(map.home_btn != null and map.home_btn.visible, "the Home button shows once HOME reports a home")
	map.home_btn.pressed.emit()
	await frames(2)
	var hm: Dictionary = ov.home_marker()
	check(map.pending.distance_to(hm.travel) < 1.0 and map.pending_name == "Home", "Home pins the home for Fast travel (%s, \"%s\")" % [map.pending, map.pending_name])
	map._set_pending(Vector2.INF, "")
	if map.get("_tween") and map._tween.is_valid(): map._tween.kill()  # the Home button's fly-to would move the view under the tap
	map.zoom = 6.0
	map.focus = Vector2(home.at.x, home.at.z)
	map._view()
	await frames(2)
	var at: Vector2 = map.to_map(Vector2(sc.pts[1].x, sc.pts[1].y))
	map._tap(at)
	check(map.pending.distance_to(sc.pts[1]) < 1.0 and map.pending_name == "Shortcut gate", "a tap on a shortcut marker pins it (%s)" % map.pending_name)
	map._set_pending(Vector2.INF, "")
	if render:
		await frames(6)
		await still("04_map_home_and_shortcuts")
		map.home_btn.pressed.emit()
		await create_timer(1.0).timeout
		await still("04_map_home_pinned")
	map.travel.emit(Vector2(home.at.x, home.at.z))
	for i in 900:
		await process_frame
		if not host.travel_pending and Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(home.at.x, home.at.z)) < 25.0: break
	check(Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(home.at.x, home.at.z)) < 25.0, "Fast travel to Home lands there (%.1f m)" % Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(home.at.x, home.at.z)))
	map.visible = false
	home.queue_free()
	sc.queue_free()
	await frames(2)
	map._tick_home_button(1.0)

# --- 5. HVAC a shade darker ----------------------------------------------------------------------------------------
func hvac(p: Node3D):
	var src := FileAccess.get_file_as_string("res://world/falls_tower_roof.gd")
	check("Color(\"878b8b\")" in src and not "Color(\"a3a7a7\")" in src, "Falls Tower roof HVAC body a3a7a7 -> 878b8b (and grille, duct, cooling tower a shade darker)")
	if not render: return
	var tower: Node3D = get_first_node_in_group(&"falls_tower_collision") as Node3D
	var at: Vector3 = tower.global_position if tower else Vector3(18, 76, -360)
	var top := at
	var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 200, at + Vector3.DOWN * 50))
	if not hit.is_empty(): top = hit.position
	await host.teleport(top + Vector3.UP * 0.5, true)
	host.env.load_state({"season": "fall", "hour": 13.0, "frozen": true})
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.fov = 55
	cam.global_transform = Transform3D(Basis(), top + Vector3(-22, 16, 22)).looking_at(top, Vector3.UP)
	cam.make_current()
	await settle(15)
	await still("05_falls_tower_hvac_sun")
	cam.queue_free()
	if p.get("cam"): p.cam.make_current()
