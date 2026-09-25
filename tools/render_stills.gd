# Rendered stills of the real game (main.tscn, its world build, Env, Weather, Crowd, the player's camera) at
# fixed poses, time and season. Needs a GPU (the Mac Mini): headless has no renderer.
# Run from game/: Godot --path . --rendering-driver metal --fullscreen -s ../tools/render_stills.gd
#   (--fullscreen: a 1920x1080 screen gives true 1920x1080; a window is clamped by the menu bar)
#   [-- --out=/abs/dir] [--only=name,name]   (default out: ../build/renders)
# Poses: the first-launch loading screen, the title screen and its vista (fall 18:30), Falls Park from the east lawn, the Swamp Rabbit Trail
# near Furman and at its densest tree cover (summer morning), the Reedy at Unity Park (spring), Main St at
# night, snow on the trail by the Swamp Rabbit Cafe (winter), a Paris Mountain overlook at golden hour, the
# downtown trolley.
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
		shot("title_screen")
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				print("RENDER title layer %s (%s) layer=%d children=%s" % [c.get_path(), c.get_script().resource_path.get_file() if c.get_script() else "-", c.layer,
					c.get_children().filter(func(x): return x is CanvasItem and x.visible).map(func(x): return "%s:%s" % [x.name, x.get_class()])])
	hide_ui = true
	await frames(3)
	if want("title_vista"):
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

	if want("falls_park_lawn"):  # east lawn, looking west-northwest at the cascade and the Liberty Bridge
		state("fall", 16.5)
		var at := g(Vector2(58, 62)) + Vector3.UP * 1.7
		pose(at, g(Vector2(8, 30)) + Vector3.UP * 3.0, 65.0)
		await settle()
		shot("falls_park_lawn")

	if want("trail_furman_summer"):  # the densest tree cover on the SRT within 900 m of Furman, summer 08:30
		var best := densest_trail(Vector2(-3549.7, -9138.7), 900.0)
		print("RENDER Furman trail at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		shot("trail_furman_summer")

	if want("unity_park_trail_summer"):  # the densest tree cover anywhere on the trail network, summer 08:30
		var best := densest_trail(Vector2.ZERO, 1e9)
		print("RENDER trail tunnel at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		shot("unity_park_trail_summer")

	if want("unity_reedy_spring"):  # the Reedy from the Unity Park bridge deck, spring 10:30
		var b: Vector3 = main.lm.unity_park_bridge
		var r := nearest_line_point(main.wj.river, Vector2(b.x, b.z))
		state("spring", 10.5)
		var at := g(r[0]) + Vector3.UP * 1.7
		at.y = maxf(at.y, b.y + 1.7)
		pose(at, g(r[0] + r[1] * 90.0) + Vector3.UP * 0.5, 65.0)
		await settle()
		shot("unity_reedy_spring")

	if want("main_street_night"):  # S Main St between the Hyatt and Court St, looking north-northwest, 21:15
		state("fall", 21.25)
		var a := Vector2(186.0, -560.0)
		var at := g(a + Vector2(4.5, 0)) + Vector3.UP * 1.7
		pose(at, g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0, 65.0)
		await settle(7.0)
		shot("main_street_night")

	if want("trail_snow_winter"):  # the SRT by the Swamp Rabbit Cafe in light snow, winter 11:00
		var c: Vector3 = main.lm.swamp_rabbit_cafe
		var r := nearest_line_point(main.wj.trail, Vector2(c.x, c.z) + Vector2(0, 60))
		state("winter", 11.0, "snow")
		var at := g(r[0]) + Vector3.UP * 1.6
		pose(at, g(r[0] + r[1] * 50.0) + Vector3.UP * 1.2)
		await settle(7.0)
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
		pose(at, Vector3(0, g(Vector2.ZERO).y + 40.0, 0), 60.0)
		await settle()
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
			shot("trolley_downtown")
		else:
			print("RENDER trolley not spawned (Crowd.trolley=%s)" % cr.trolley)

	print("RENDER done in %d ms, static mem %.0f MB, video mem %.0f MB" % [Time.get_ticks_msec() - t0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	quit()
