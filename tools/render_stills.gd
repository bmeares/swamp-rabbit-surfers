# Rendered stills of the real game (main.tscn, its world build, Env, Weather, Crowd, the player's camera) at
# fixed poses, time and season. Needs a GPU (the Mac Mini): headless has no renderer.
# Run from game/: Godot --path . --rendering-driver metal --fullscreen -s ../tools/render_stills.gd
#   (--fullscreen: a 1920x1080 screen gives true 1920x1080; a window is clamped by the menu bar)
#   [-- --out=/abs/dir] [--only=name,name]   (default out: ../build/renders)
# Poses: the first-launch loading screen, the title screen and its vista (fall 18:30), Falls Park from the east lawn, the Swamp Rabbit Trail
# near Furman and at its densest tree cover (summer morning), the Reedy at Unity Park (spring), Main St at
# night and midday (and a junction from above), a painted mile code on the trail, the Hyatt, Sirrine (a football
# Friday) and Hampton Station at night, snow on the trail by the Swamp Rabbit Cafe (winter), a Paris Mountain
# overlook at golden hour, the downtown trolley.
extends SceneTree

const SETTLE_S := 5.0   # real seconds per pose: LOD, shadows, Terrain3D clipmap and auto exposure settle
var main: Node
var w: Node3D
var p: Node3D
var cam: Camera3D
var out := ProjectSettings.globalize_path("res://").path_join("../build/renders").simplify_path()
var only := []
var hide_ui := false  # true after the title_screen shot (that one is the untouched title as players see it)
var follow := Callable()  # per-frame camera update (the moving trolley)

func frames(n: int):
	for i in n:
		await process_frame

func settle(secs := SETTLE_S):
	var t := Time.get_ticks_msec() + secs * 1000.0
	var n := 0
	while Time.get_ticks_msec() < t or n < 30:
		if follow.is_valid():
			follow.call()
		await process_frame
		n += 1

var hidden := {}  # CanvasLayer -> true: the layers _pre_draw hid (shown again when hide_ui goes false)
func _pre_draw():  # hide every HUD/menu layer right before the frame draws (main._process re-shows the HUD)
	if hide_ui:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				hidden[c] = true
				c.visible = false
	else:
		for c in hidden:
			if is_instance_valid(c):
				c.visible = true
		hidden.clear()

func shot(name: String):
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("RENDER %s %s -> %s" % [name, img.get_size(), out.path_join(name + ".png")])

# Frame time at each pose (perf budget, DESIGN.md: 60 fps at 1080p on the M1, both renderers): after the settle, 120
# frames of real delta, TIME_PROCESS + TIME_PHYSICS_PROCESS, draw calls and primitives of the last frame; one POSE line
# each and <out>/frametimes.json (rewritten after every pose, so a killed run keeps what it measured).
var frametimes := {}
func measure(name: String):
	var dts := []
	var cpu := 0.0
	var last := Time.get_ticks_usec()
	for i in 120:
		if follow.is_valid():
			follow.call()
		await process_frame
		var now := Time.get_ticks_usec()
		dts.append((now - last) / 1000.0)
		last = now
		cpu += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	var srt := dts.duplicate()
	srt.sort()
	var avg: float = dts.reduce(func(a, v): return a + v, 0.0) / dts.size()
	var e := {"fps": snappedf(1000.0 / avg, 0.1), "avg_ms": snappedf(avg, 0.01), "p95_ms": snappedf(srt[int(srt.size() * 0.95)], 0.01),
		"cpu_ms": snappedf(cpu / 120.0, 0.01), "draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"renderer": RenderingServer.get_current_rendering_method(), "size": root.get_viewport().get_visible_rect().size}
	frametimes[name] = e
	print("POSE %s fps=%.1f p95_ms=%.2f draw_calls=%d primitives=%d cpu_ms=%.2f" % [name, e.fps, e.p95_ms, e.draw_calls, e.primitives, e.cpu_ms])
	var f := FileAccess.open(out.path_join("frametimes.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(frametimes, "\t"))

func want(name: String) -> bool:
	return only.is_empty() or name in only

func g(xz: Vector2) -> Vector3:
	return main.ground(xz)

# Camera at `at` looking at `look`, the (hidden, parked) rider under it so the crowd, colliders and lamps
# stream around the view like in play.
func pose(at: Vector3, look: Vector3, fov := 70.0):
	p.global_position = g(Vector2(at.x, at.z)) + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
	cam.make_current()

func state(season: String, hour: float, weather := "clear"):
	main.env.load_state({"season": season, "hour": hour, "frozen": true})
	root.get_node("Weather").force(weather)

func nearest_line_point(lines: Array, q: Vector2) -> Array:  # [point, unit tangent]
	var best := [Vector2.INF, Vector2.RIGHT]
	for l in lines:
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			var c := Geometry2D.get_closest_point_to_segment(q, a, b)
			if c.distance_to(q) < best[0].distance_to(q) and a.distance_to(b) > 0.1:
				best = [c, (b - a).normalized()]
	return best

# [trail point, unit tangent, trees in the 50 m square around it]: the trail vertex within r of c with the most trees.
func densest_trail(c: Vector2, r: float) -> Array:
	var cell := {}
	for id in w.nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) not in ["young", "medium", "mature"]:
			continue  # trees only (ground cover ids have no age suffix)
		for tr: Transform3D in w.nature[id]:
			var k := Vector2i((Vector2(tr.origin.x, tr.origin.z) / 10.0).floor())
			cell[k] = cell.get(k, 0) + 1
	var best := [c, Vector2.RIGHT, -1]
	for l in main.wj.trail:
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			if a.distance_to(c) > r or a.distance_to(b) < 1.0:
				continue
			var cnt := 0
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					cnt += cell.get(Vector2i((a / 10.0).floor()) + Vector2i(dx, dz), 0)
			if cnt > best[2]:
				best = [a, (b - a).normalized(), cnt]
	return best

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	print("RENDER renderer=%s driver=%s adapter=%s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()])
	var t0 := Time.get_ticks_msec()
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	if want("loading_mid"):  # mid-build captures: the fact cross-fade must run while the world build blocks
		node_added.connect(_loading_capture)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	if want("loading_screen"):  # first launch: the bundled still + scrim + tip, drawn before the world build blocks
		await frames(2)
		shot("loading_screen")
	var n := 0
	while (main.menus == null or main.menus.title_ui == null) and n < 20000:
		await process_frame
		n += 1
	print("RENDER world ready (title up) in %d ms" % (Time.get_ticks_msec() - t0))
	w = main.get_node("World")
	root.get_node("Weather").force("clear")
	await settle(8.0)
	if want("title_screen"):
		await measure("title_screen")
		shot("title_screen")
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				print("RENDER title layer %s (%s) layer=%d children=%s" % [c.get_path(), c.get_script().resource_path.get_file() if c.get_script() else "-", c.layer,
					c.get_children().filter(func(x): return x is CanvasItem and x.visible).map(func(x): return "%s:%s" % [x.name, x.get_class()])])
	hide_ui = true
	await frames(3)
	if want("title_vista"):
		await measure("title_vista")
		shot("title_vista")
	main.menus.hide_title()
	main._offline()
	await frames(5)
	p = main.me()
	p.parked = true
	p.visual.visible = false
	cam = p.cam
	cam.far = 4000.0
	print("RENDER player spawned at %d ms" % (Time.get_ticks_msec() - t0))
	var vc0 := root.get_viewport().get_camera_3d()
	print("RENDER current camera after spawn: %s at %s (rider at %s)" % [vc0.get_path() if vc0 else "none", vc0.global_position if vc0 else Vector3.ZERO, p.global_position])

	if want("falls_park_lawn"):  # east lawn, looking west-northwest at the cascade and the Liberty Bridge
		state("fall", 16.5)
		var at := g(Vector2(58, 62)) + Vector3.UP * 1.7
		pose(at, g(Vector2(8, 30)) + Vector3.UP * 3.0, 65.0)
		await settle()
		await measure("falls_park_lawn")
		shot("falls_park_lawn")

	if want("trail_furman_summer"):  # the densest tree cover on the SRT within 900 m of Furman, summer 08:30
		var best := densest_trail(Vector2(-3549.7, -9138.7), 900.0)
		print("RENDER Furman trail at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		await measure("trail_furman_summer")
		shot("trail_furman_summer")

	if want("unity_park_trail_summer"):  # the densest tree cover anywhere on the trail network, summer 08:30
		var best := densest_trail(Vector2.ZERO, 1e9)
		print("RENDER trail tunnel at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		await measure("unity_park_trail_summer")
		shot("unity_park_trail_summer")

	if want("unity_park_paving"):  # the SRT where it meets Unity Park's paths and parking (the old ribbon tears), summer 09:00
		var u: Vector3 = main.lm.unity_park
		var r := nearest_line_point(main.wj.trail, Vector2(u.x, u.z))
		state("summer", 9.0)
		pose(g(r[0] - r[1] * 12.0) + Vector3.UP * 3.5, g(r[0] + r[1] * 20.0), 65.0)
		await settle()
		await measure("unity_park_paving")
		shot("unity_park_paving")

	if want("paperclip"):  # the Paperclip switchbacks (SRT Green Line) from the bottom, looking up them, summer 17:30
		var pcx := Vector2(1640.0, -617.0)  # the hairpin legs (world.json trail line 34), 110 m west of the counter
		var lo := [INF, Vector2.ZERO]
		var hi := [-INF, Vector2.ZERO]
		for l in main.wj.trail:
			for q in l:
				var v := Vector2(q[0], q[1])
				if v.distance_to(pcx) < 70.0:
					var y: float = w.terrain.height(v.x, v.y)
					if y < lo[0]: lo = [y, v]
					if y > hi[0]: hi = [y, v]
		print("RENDER paperclip bottom %s (%.1f) top %s (%.1f)" % [lo[1], lo[0], hi[1], hi[0]])
		state("summer", 17.5)
		pose(g(lo[1] + (lo[1] - hi[1]).normalized() * 12.0) + Vector3.UP * 3.0, g(hi[1]) + Vector3.UP * 1.0, 65.0)
		await settle()
		await measure("paperclip")
		shot("paperclip")

	if want("unity_reedy_spring"):  # the Reedy from the Unity Park bridge deck, spring 10:30
		var b: Vector3 = main.lm.unity_park_bridge
		var r := nearest_line_point(main.wj.river, Vector2(b.x, b.z))
		state("spring", 10.5)
		var at := g(r[0]) + Vector3.UP * 1.7
		at.y = maxf(at.y, b.y + 1.7)
		pose(at, g(r[0] + r[1] * 90.0) + Vector3.UP * 0.5, 65.0)
		await settle()
		await measure("unity_reedy_spring")
		shot("unity_reedy_spring")

	if want("main_street_night"):  # S Main St between the Hyatt and Court St, looking north-northwest, 21:15
		state("fall", 21.25)
		var a := Vector2(186.0, -560.0)
		var at := g(a + Vector2(4.5, 0)) + Vector3.UP * 1.7
		pose(at, g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0, 65.0)
		await settle(7.0)
		await measure("main_street_night")
		shot("main_street_night")

	if want("main_street_day"):  # the same stretch of S Main St at midday: lanes, parking, brick crosswalks, curb extensions
		state("fall", 12.5)
		var a := Vector2(186.0, -560.0)
		var at := g(a + Vector2(4.5, 0)) + Vector3.UP * 1.7
		pose(at, g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0, 65.0)
		await settle()
		await measure("main_street_day")
		shot("main_street_day")

	if want("main_street_crosswalk"):  # looking down at a Main St junction from 9 m: patch, brick crosswalks, curb extensions
		state("fall", 12.5)
		var c := Vector2(149.2, -461.6)
		var best := Vector2.INF
		for q in w.main_junctions:
			if q.distance_to(c) < best.distance_to(c):
				best = q
		c = best if best != Vector2.INF else c
		print("RENDER Main St junction at %s" % c)
		pose(g(c + Vector2(12, 16)) + Vector3.UP * 16.0, g(c) + Vector3.UP * 0.2, 60.0)
		await settle()
		await measure("main_street_crosswalk")
		shot("main_street_crosswalk")

	if want("trail_code_summer"):  # a painted mile code on the SRT near downtown, from 7 m behind it, summer 10:00
		var best := []  # the code nearest the Unity Park trail pose (open, flat)
		for e in w.painted:
			if best.is_empty() or e[0].distance_to(Vector2(-934, -487)) < best[0].distance_to(Vector2(-934, -487)):
				best = e
		if best:
			print("RENDER painted code %s at %s" % [best[2], best[0]])
			state("summer", 10.0)
			pose(g(best[0] - best[1] * 7.0) + Vector3.UP * 1.7, g(best[0] + best[1] * 2.0), 60.0)
			await settle()
			await measure("trail_code_summer")
			shot("trail_code_summer")

	if want("hero_hyatt_night"):  # the Hyatt Regency's canopy and atrium from above N Main St, fall 20:30
		var hx: Transform3D = w.landmarks.hyatt_regency.global_transform
		state("fall", 20.5)
		pose(hx * Vector3(70, 60, -130), hx * Vector3(0, 14, 0), 55.0)
		await settle(7.0)
		await measure("hero_hyatt_night")
		shot("hero_hyatt_night")

	if want("hero_sirrine_friday"):  # Sirrine Stadium on a football Friday (2 Oct 2026, 20:30): floodlights on
		var sx: Transform3D = w.landmarks.sirrine_stadium.global_transform
		state("fall", 20.5)
		root.get_node("Events").set_date(2026, 10, 2, 20.5)
		pose(sx * Vector3(90, 65, -160), sx * Vector3(0, 0, 0), 55.0)
		await settle(7.0)
		await measure("hero_sirrine_friday")
		shot("hero_sirrine_friday")

	if want("hero_hampton_dusk"):  # Hampton Station's courtyard festoons and dock lights, summer 20:45
		var hs: Transform3D = w.landmarks.hampton_station.global_transform
		state("summer", 20.75)
		pose(hs * Vector3(-70, 38, -175), hs * Vector3(0, 3, 0), 60.0)
		await settle(7.0)
		await measure("hero_hampton_dusk")
		shot("hero_hampton_dusk")

	if want("hero_ruin_golden"):  # the fire tower ruin itself from its trail arrival, fall 17:45
		var rx: Transform3D = w.landmarks.paris_mountain_fire_tower_ruin.global_transform if w.landmarks.has("paris_mountain_fire_tower_ruin") else Transform3D()
		state("fall", 17.75)
		pose(rx * Vector3(6, 4.5, 22), rx * Vector3(0, 1.2, -3), 60.0)
		await settle()
		await measure("hero_ruin_golden")
		shot("hero_ruin_golden")

	if want("hero_furman_night"):  # the Furman bell tower uplit across the lake, fall 20:00
		var fx: Transform3D = w.landmarks.furman_bell_tower.global_transform
		state("fall", 20.0)
		pose(fx * Vector3(18, 6, -70), fx * Vector3(0, 12, 0), 55.0)
		await settle(7.0)
		await measure("hero_furman_night")
		shot("hero_furman_night")

	if want("trail_snow_winter"):  # the SRT by the Swamp Rabbit Cafe in light snow, winter 11:00
		var c: Vector3 = main.lm.swamp_rabbit_cafe
		var r := nearest_line_point(main.wj.trail, Vector2(c.x, c.z) + Vector2(0, 60))
		state("winter", 11.0, "snow")
		var at := g(r[0]) + Vector3.UP * 1.6
		pose(at, g(r[0] + r[1] * 50.0) + Vector3.UP * 1.2)
		await settle(7.0)
		await measure("trail_snow_winter")
		shot("trail_snow_winter")
		root.get_node("Weather").force("clear")

	if want("paris_mountain_golden"):  # highest ground within 1.5 km of the state park, toward downtown, fall 18:20
		var pm: Vector3 = main.lm.paris_mountain_state_park
		var top := Vector3(pm.x, -INF, pm.z)
		for ix in range(-30, 31):
			for iz in range(-30, 31):
				var q := Vector2(pm.x + ix * 50.0, pm.z + iz * 50.0)
				var y: float = w.terrain.height(q.x, q.y)
				if y > top.y:
					top = Vector3(q.x, y, q.y)
		print("RENDER Paris Mountain top at %s" % top)
		state("fall", 18.33)
		var toward := (Vector2(0, 0) - Vector2(top.x, top.z)).normalized()
		var edge := Vector2(top.x, top.z) + toward * 60.0  # step off the summit toward the view
		var at := g(edge) + Vector3.UP * 4.0
		var vp: Vector3 = w.anchors.get("paris_mountain_fire_tower_ruin", {}).get("viewpoint", Vector3.INF)
		if vp != Vector3.INF:  # the fire tower ruin's overlook slab (Codex layout: eye 1.6 m, facing downtown)
			print("RENDER fire tower ruin viewpoint at %s" % vp)
			at = vp + Vector3.UP * 1.6
		pose(at, Vector3(0, g(Vector2.ZERO).y + 40.0, 0), 60.0)
		await settle()
		await measure("paris_mountain_golden")
		shot("paris_mountain_golden")

	if want("trolley_downtown"):  # the downtown trolley on Main St, from 16 m ahead, fall 17:00
		var cr: Node = root.get_node("Crowd")
		state("fall", 17.0)
		if cr.trolley and cr.trolley.t.has("xz"):
			var geo := preload("res://crowd/geo.gd")
			follow = func():
				var x: Vector2 = cr.trolley.t.xz
				var fw: Vector2 = geo.tangent(cr.trolley.line, cr.trolley.t.s)
				var eye := x + fw * 16.0 + geo.right(fw) * 5.0
				p.global_position = g(x + fw * 12.0) + Vector3.UP * 0.1
				cam.fov = 60.0
				cam.global_transform = Transform3D(Basis.looking_at(g(x) + Vector3.UP * 1.8 - (g(eye) + Vector3.UP * 1.7), Vector3.UP), g(eye) + Vector3.UP * 1.7)
			follow.call()
			cam.make_current()
			await settle(6.0)
			follow = Callable()
			await measure("trolley_downtown")
			shot("trolley_downtown")
		else:
			print("RENDER trolley not spawned (Crowd.trolley=%s)" % cr.trolley)

	if want("hud_touch") or want("hud_prompt") or want("hud_map"):
		await _ux_poses()

	print("RENDER done in %d ms, static mem %.0f MB, video mem %.0f MB" % [Time.get_ticks_msec() - t0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	quit()

# --- mobile UX (docs/CHECKPOINT-mobile.md) -----------------------------------------------------------------

var _cap_at := [2.5, 5.4, 7.5]  # s after the loading screen appears: fact 1, mid cross-fade, fact 2
var _cap_t0 := 0
func _loading_capture(_n):
	if _cap_at.is_empty() or main == null or main.menus == null or not main.menus.has_node("Loading"):
		return
	if _cap_t0 == 0:
		_cap_t0 = Time.get_ticks_msec()
	var t := (Time.get_ticks_msec() - _cap_t0) / 1000.0
	if t >= _cap_at[0]:
		var tag: float = _cap_at.pop_front()
		RenderingServer.force_draw(true)
		shot("loading_mid_%d" % int(tag * 10))
		print("RENDER loading t=%.1f s draws=%d fact changes=%d" % [t, main.menus.load_draws, main.menus.load_changes])
		if _cap_at.is_empty():
			node_added.disconnect(_loading_capture)

# The HUD with the touch controls forced on, the real rider camera following while the joystick is held up for
# 2 s, a trailhead prompt, and the map at its three zoom bands.
func _ux_poses():
	hide_ui = false
	await frames(2)
	var hud: CanvasLayer = main.get_node_or_null("HUD")
	if hud == null:
		hud = load("res://ui/hud.gd").new(main, true)
		main.add_child(hud)
	elif hud.touch == null:
		hud.touch = load("res://ui/touch_controls.gd").new()
		hud.root.add_child(hud.touch)
		hud.device = "touch"
		hud._layout()  # the compass row moves the banner / card down
	await frames(2)
	p.parked = false
	p.visual.visible = true
	cam.fov = 65.0
	cam.make_current()
	if want("hud_touch"):  # on the trail at Unity Park, stick up for 2 s: rider walks away from the camera
		state("fall", 17.25)
		var r := nearest_line_point(main.wj.trail, Vector2(main.lm.unity_park.x, main.lm.unity_park.z))
		p.global_position = g(r[0]) + Vector3.UP * 0.3
		p.rotation = Vector3(0, atan2(-r[1].x, -r[1].y), 0)
		await settle(3.0)
		var z0: Vector3 = p.global_position
		main.msg = "Welcome to Unity Park"
		hud.touch.set_stick(Vector2(0, -1))
		await settle(2.0)
		var fwd := -p.global_transform.basis.z
		var cur := root.get_viewport().get_camera_3d()
		print("RENDER hud_touch: moved %.1f m along forward (%.1f m total), camera %.2f m above ground, current camera is the rider's=%s (%s), fov %.0f" % [
			(p.global_position - z0).dot(fwd), p.global_position.distance_to(z0), cur.global_position.y - w.terrain.height(cur.global_position.x, cur.global_position.z),
			cur == p.cam, cur.get_path(), cur.fov])
		shot("hud_touch")
		hud.touch.set_stick(Vector2.ZERO)
		if want("hud_card"):  # the title card over the view (a neighbourhood entry)
			var c: Node = main.content
			if c: c.show_banner("Now entering Southernside", "Unity Park is the new neighbor; the churches were here first.")
			await settle(1.0)
			shot("hud_card")
	if want("hud_prompt") and w.kiosks.size() > 0:  # standing at a trailhead kiosk: the prompt pill
		state("fall", 11.0)
		var k: Array = w.kiosks[0]
		p.global_position = k[0] + Vector3.UP * 0.2
		var to: Vector3 = Vector3(k[1].x, p.global_position.y, k[1].y) - p.global_position
		p.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
		p.velocity = Vector3.ZERO
		p.speed = 0.0
		p.stamina = 0.55
		await settle(3.0)
		shot("hud_prompt")
	if want("hud_map"):
		state("fall", 11.0)
		main.map.visible = true
		await frames(3)
		for z in [[1.0, "wide"], [4.0, "mid"], [12.0, "close"]]:
			main.map.zoom = z[0]
			main.map.focus = Vector2(120, -450) if z[0] > 1.0 else Vector2.INF
			main.map._view()
			await settle(1.0)
			print("RENDER map %s: %s" % [z[1], main.map.label_stats()])
			shot("hud_map_" + z[1])
		main.map.visible = false
