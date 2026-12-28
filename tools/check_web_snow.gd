extends SceneTree
# Focused regression check for Workstream C:
#  - WebTerrain inline ShaderMaterial (OpenGL3 + Vulkan clean compile, seasonal-only tint, weather_snow dusting)
#  - WebTerrain extra look-point pre-queuing
#  - terrain.startup_sources() includes unity_trail_bridges.gd
#  - story_pipeline_warmup.gd 1-frame abort on should_abort

var fails := 0

func check(ok: bool, label: String) -> void:
	print("WEBSNOW ", "PASS " if ok else "FAIL ", label)
	if not ok:
		fails += 1

class AbortWorld extends Node3D:
	var detail_bubble_center := Vector2(5, 10)
	var detail_bubble_radius := 80.0
	var dt_tiles := {}
	var dt_shown := {}
	var dt_detail_shown := {}
	func ring_progress(_p: Vector2, _r: float, _g := true) -> float: return 0.0
	func set_detail_bubble(c: Vector2, r: float) -> void:
		detail_bubble_center = c
		detail_bubble_radius = r

class AbortMain extends Node3D:
	var save := {"new_slot": true, "free_play": false}
	func ground(p: Vector2) -> Vector3: return Vector3(p.x, 0.0, p.y)

class DummyWorld extends Node3D:
	var stream_extra: Array = []
	var season := ""

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var driver := RenderingServer.get_current_rendering_driver_name()
	var method := RenderingServer.get_current_rendering_method()
	var headless := DisplayServer.get_name() == "headless"
	print("WEBSNOW driver=%s method=%s headless=%s" % [driver, method, headless])

	# 1. terrain.startup_sources() includes unity_trail_bridges.gd
	var terrain_script = load("res://world/terrain.gd")
	var sources: Array = terrain_script.startup_sources()
	check("res://world/unity_trail_bridges.gd" in sources, "terrain.startup_sources() includes unity_trail_bridges.gd")

	# 2. WebTerrain shader + seasonal-only tint + snow rendering + extra pre-queue
	var camera := Camera3D.new()
	var origin := Vector2(-1117.2, -708.7)
	camera.position = Vector3(origin.x, 45.0, origin.y)
	camera.rotation.x = -1.2
	root.add_child(camera)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 20.0, 0.0)
	sun.light_energy = 1.2
	root.add_child(sun)

	var dw := DummyWorld.new()
	root.add_child(dw)
	var terrain = terrain_script.new(true)
	terrain.use_terrain3d = false
	terrain.radius = 2250.0
	terrain.focus0 = origin
	dw.add_child(terrain)
	if terrain._web == null:
		for c in terrain.get_children():
			c.free()
		terrain._web_terrain()
	var web: Node3D = terrain._web
	check(web != null, "WebTerrain created")
	var mat := web._mat as ShaderMaterial
	check(mat != null and mat.shader != null, "WebTerrain._mat is inline ShaderMaterial")
	check(mat.get_shader_parameter("grain_tex") is Texture2D, "WebTerrain grain_tex bound")

	# Seasonal-only tint: snow parameter must not double-snow season_tint
	terrain.apply_season("winter", 0.0)
	var winter_dry: Color = mat.get_shader_parameter("season_tint")
	terrain.apply_season("winter", 1.0)
	var winter_snow: Color = mat.get_shader_parameter("season_tint")
	terrain.apply_season("fall", 0.0)
	var fall_tint: Color = mat.get_shader_parameter("season_tint")
	var expected_winter: Color = terrain.tint(0, "winter", 0.0)
	expected_winter = Color(expected_winter.r, expected_winter.g, expected_winter.b, 1.0).lerp(Color.WHITE, 0.35)
	check(winter_dry.is_equal_approx(expected_winter), "winter season_tint matches seasonal-only tint")
	check(winter_dry.is_equal_approx(winter_snow), "season_tint ignores snow arg (no double-snow)")
	check(not winter_dry.is_equal_approx(fall_tint), "fall and winter produce distinct season_tint")

	# Extra look-point pre-queuing + terrain.gd forwarding stream_extra & camera focus
	var remote := Vector2(-82.0, -1278.0)  # Hughes Main Library (remote from Unity Park)
	var remote_chunk := Vector2i((remote / web.CH_M).floor())
	var moved_cam := Vector2(-420.0, -900.0)
	camera.position = Vector3(moved_cam.x, 30.0, moved_cam.y)
	dw.stream_extra = [remote]
	for _i in 45:
		await physics_frame
		if web._chunks.has(remote_chunk) and terrain._web_at.distance_to(moved_cam) < 1.0:
			break
	check(web._chunks.has(remote_chunk), "WebTerrain pre-queues near chunk for stream_extra look point")
	check(terrain._web_at.distance_to(moved_cam) < 1.0, "terrain._terrain_tick follows moved active Camera3D XZ during tour (got %s)" % [terrain._web_at])
	camera.position = Vector3(origin.x, 30.0, origin.y)
	dw.stream_extra = []

	# Live shader render check when not headless (e.g. --rendering-driver opengl3)
	if not headless:
		var wx := root.get_node_or_null("Weather")
		if wx: wx.set_process(false)
		var gy: float = terrain.height(origin.x, origin.y)
		camera.position = Vector3(origin.x, gy + 30.0, origin.y)
		camera.rotation = Vector3(-1.55, 0.0, 0.0)
		terrain.apply_season("winter", 0.0)
		for _i in 8: await process_frame
		RenderingServer.global_shader_parameter_set("weather_snow", 0.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var img_dry: Image = root.get_texture().get_image()
		RenderingServer.global_shader_parameter_set("weather_snow", 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var img_snow: Image = root.get_texture().get_image()
		RenderingServer.global_shader_parameter_set("weather_snow", 0.0)
		if wx: wx.set_process(true)
		var out_dir := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--out="): out_dir = a.trim_prefix("--out=")
		if out_dir != "":
			img_dry.save_png(out_dir.path_join("dry.png"))
			img_snow.save_png(out_dir.path_join("snow.png"))
		var avg_rgb := func(im: Image) -> Color:
			var r := 0.0; var g := 0.0; var b := 0.0; var n := 0
			for y in range(im.get_height() / 4, im.get_height() * 3 / 4, 8):
				for x in range(im.get_width() / 4, im.get_width() * 3 / 4, 8):
					var c := im.get_pixel(x, y)
					r += c.r; g += c.g; b += c.b; n += 1
			return Color(r / maxf(n, 1), g / maxf(n, 1), b / maxf(n, 1))
		var c0: Color = avg_rgb.call(img_dry)
		var c1: Color = avg_rgb.call(img_snow)
		var d0: float = 0.2126 * c0.r + 0.7152 * c0.g + 0.0722 * c0.b
		var d1: float = 0.2126 * c1.r + 0.7152 * c1.g + 0.0722 * c1.b
		print("WEBSNOW gy=%.2f dry=%s (luma=%.4f) snow=%s (luma=%.4f) delta=%.4f" % [gy, c0, d0, c1, d1, d1 - d0])
		check(d1 > d0 + 0.15, "weather_snow visibly brightens WebTerrain under %s (%.4f -> %.4f)" % [driver, d0, d1])

	dw.queue_free()
	camera.queue_free()
	sun.queue_free()
	await process_frame

	# 3. story_pipeline_warmup.gd 1-frame abort
	var sm := AbortMain.new()
	var sw := AbortWorld.new()
	var sc := Camera3D.new()
	root.add_child(sm)
	sm.add_child(sw)
	sm.add_child(sc)
	sm.set_process(true)
	sc.position = Vector3(1, 2, 3)
	var orig_xf := sc.global_transform
	var flag := [false]
	var frames0 := Engine.get_process_frames()
	var done := [false]
	var story_warmup = load("res://world/story_pipeline_warmup.gd")
	var runner := func():
		await story_warmup.run(self, sm, sw, sc, 12000, func(): return flag[0])
		done[0] = true
	runner.call()
	await process_frame
	flag[0] = true
	var f_abort := Engine.get_process_frames()
	for _i in 4:
		if done[0]: break
		await process_frame
	var f_end := Engine.get_process_frames()
	check(done[0] and (f_end - f_abort) <= 2, "story_pipeline_warmup aborts immediately on disconnect (frames=%d, total=%d)" % [f_end - f_abort, f_end - frames0])
	check(sc.global_transform == orig_xf and sm.is_processing() and sw.detail_bubble_center == Vector2(5, 10) and sw.detail_bubble_radius == 80.0,
		"story_pipeline_warmup restores camera, detail bubble and main processing on abort")
	sm.free()

	print("WEBSNOW ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
