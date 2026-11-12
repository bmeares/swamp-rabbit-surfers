extends SceneTree
# b93 Greenville Welcome: top-down overview stills of the chapter's places (layout planning evidence).
#   python3 tools/render_b93_cup_ui.py render_b93_gw_overview.gd build/b93/greenville-welcome/overview --display=:198
var host: Node
var world: Node
var out := ""

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()

func stream_at(at: Vector2):
	var p: Node3D = host.me()
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	p.global_position = host.ground(at) + Vector3.UP * .3
	await until(func(): return world.ring_progress(at, 80, true) >= .98, 60)
	await frames(10)

func top(center: Vector2, size: float, name: String, marks: Array):
	var cam := Camera3D.new(); host.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = size; cam.far = 600
	cam.global_position = Vector3(center.x, 220, center.y); cam.rotation = Vector3(-PI * .5, 0, 0)
	cam.current = true
	var pins: Array = []
	for m in marks:
		var l := Label3D.new(); l.text = str(m[1]); l.font_size = 64; l.pixel_size = .02 * size / 100.0; l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true; l.modulate = Color(1, .2, .2); l.outline_size = 12
		host.add_child(l); l.global_position = Vector3(m[0].x, 60, m[0].y); pins.append(l)
	await frames(40)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	for l in pins: l.queue_free()
	cam.queue_free()

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-gw-overview.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(13); host.env.frozen = true
	world = host.get_node("World")
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	if only in ["", "falls"]:
		var grid := []
		for x in range(-140, 100, 20):
			for z in range(-180, 160, 20):
				if (x / 20 + z / 20) % 2 == 0: grid.append([Vector2(x, z), "%d,%d" % [x, z]])
		for c in [Vector2(-40, -120), Vector2(-40, 0), Vector2(-40, 110)]: await stream_at(c)
		await top(Vector2(-30, -10), 340, "falls_top", grid)
		await top(Vector2(-30, 100), 110, "bridge_top", [[Vector2(-10, 121.6), "OLD HOP"], [Vector2(0, 95.6), "LB"], [Vector2(21, 75.6), "FALLS"], [Vector2(-54, 78.8), "OVERLOOK"], [Vector2(-70, 100), "TOUR_FALLS"]])
	if only in ["", "main"]:
		for c in [Vector2(80, -330), Vector2(140, -480), Vector2(160, -640)]: await stream_at(c)
		var grid2 := []
		for x in range(0, 260, 40):
			for z in range(-760, -260, 40): grid2.append([Vector2(x, z), "%d,%d" % [x, z]])
		await top(Vector2(120, -510), 520, "main_top", grid2 + [[Vector2(83, -326), "CITY HALL"], [Vector2(134.2, -482.8), "TOUR_MAIN"], [Vector2(164, -716), "1CITYPLZ"]])
		await top(Vector2(134, -483), 90, "photo_top", [[Vector2(134.2, -482.8), "TOUR_MAIN"], [Vector2(139.6, -494.8), "LM"]])
	if only in ["", "poinsett"]:
		for c in [Vector2(80, -220), Vector2(80, -320)]: await stream_at(c)
		var grid3 := []
		for x in range(20, 140, 10):
			for z in range(-260, -170, 10): grid3.append([Vector2(x, z), "%d,%d" % [x, z]])
		await top(Vector2(80, -215), 100, "poinsett_top", grid3 + [[Vector2(96.6, -212.3), "STATUE"]])
		await top(Vector2(110, -420), 300, "dash_top", [[Vector2(83, -326), "CITY HALL"], [Vector2(96.6, -212.3), "STATUE"], [Vector2(226, -682), "TROLLEY"]])
		var p: Node3D = host.me()
		for spec in [[Vector3(70, 6, -222), Vector3(100, 8, -205), "poinsett_east"], [Vector3(100, 6, -205), Vector3(60, 8, -225), "poinsett_west"], [Vector3(75, 6, -195), Vector3(85, 6, -240), "poinsett_south"]]:
			var cam := Camera3D.new(); host.add_child(cam); cam.fov = 62
			cam.global_position = spec[0] + Vector3.UP * host.ground(Vector2(spec[0].x, spec[0].z)).y
			cam.look_at(spec[1] + Vector3.UP * host.ground(Vector2(spec[1].x, spec[1].z)).y, Vector3.UP); cam.current = true
			await frames(30); await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(str(spec[2]) + ".png")); cam.queue_free()
	if only in ["", "lawn"]:
		await stream_at(Vector2(-34, 121))
		for spec in [[Vector3(-34, 6, 150), Vector3(-20, 4, 95), "lawn_to_bridge"], [Vector3(-20, 12, 80), Vector3(-34, -2, 121), "bridge_to_lawn"], [Vector3(-10, 5, 0), Vector3(-30, 2, 60), "brick_path"]]:
			var cam := Camera3D.new(); host.add_child(cam); cam.fov = 62
			cam.global_position = spec[0] + Vector3.UP * host.ground(Vector2(spec[0].x, spec[0].z)).y
			cam.look_at(spec[1] + Vector3.UP * host.ground(Vector2(spec[1].x, spec[1].z)).y, Vector3.UP); cam.current = true
			await frames(30); await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(str(spec[2]) + ".png")); cam.queue_free()
	print("GW_OVERVIEW DONE")
	host.free(); await frames()
	quit(0)
