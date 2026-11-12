extends SceneTree
# b95 lighting / night-window evidence: the real Story world (main.tscn) at fixed places and sun elevations, for a
# like-for-like engine or before/after comparison. Needs a real renderer (quits 77 headless).
#   godot --path game --display-driver x11 --rendering-method mobile -s res://../tools/render_b95_lighting.gd -- --out=DIR
#   --set=day (default: midday / morning / dusk at each place), windows (night: a still burst + a slow dolly per place), all
#   --only=<substring>  --quality=High|Low|Ultra  --dump (write env.json: every Environment / sun property + project rendering settings)
# Software renderer: picture evidence, never performance evidence.
var host: Node
var world: Node
var rider: Node3D
var out := "/tmp/srs-b95-light"
var only := ""
var report := []
func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < deadline: await process_frame
	return test.call()
func gy(xz: Vector2) -> float:
	var p: Vector3 = host.ground(xz)
	return p.y if is_finite(p.y) else 0.0
func stream(xz: Vector2, radius := 80.0) -> bool:  # as render_b93_world_tour.stream: travel like a player, wait for the ring
	var began := Time.get_ticks_msec()
	host.teleport(Vector3(xz.x, 0, xz.y))
	await frames(2)
	await until(func(): return not host.travel_pending, 60)
	if host.menus and is_instance_valid(host.menus._travel_cover): host.menus._travel_cover.hide()
	var ready := false
	var play_budget: float = world.STREAM_BUDGET_MS
	while Time.get_ticks_msec() - began < 420000:
		world.pump_budget_ms = 500.0
		world.terrain.stream(xz); world.stream([xz]); await frames(2)
		var here: Vector3 = rider.global_position
		if Vector2(here.x, here.z).distance_to(xz) < 3.0 and world.ring_progress(xz, radius, false) >= .999 and world._cm_jobs.is_empty(): ready = true; break
	var extra := Time.get_ticks_msec()
	while ready and Time.get_ticks_msec() - extra < 20000 and not (world.ring_progress(xz, radius, true) >= .999 and world._dt_fill_q.is_empty()):
		world.pump_budget_ms = 500.0; world.stream([xz]); await frames(2)
	world.pump_budget_ms = play_budget
	world._dt_stream([xz], true)
	world.update_colliders([Vector3(xz.x, 0, xz.y)])
	for i in 4: await physics_frame
	await frames(4)
	return ready
# The most open horizontal direction from `at` (a street or trail axis), so the camera looks down the street, not at a wall.
func open_heading(at: Vector3) -> float:
	var space := rider.get_world_3d().direct_space_state
	var best := 0.0; var far := -1.0
	for i in 24:
		var h := TAU * i / 24.0
		var d := Vector3(-sin(h), 0, -cos(h))
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.UP * 2.2 + d * 120.0)
		q.exclude = [rider.get_rid()] if rider is CollisionObject3D else []
		var hit := space.intersect_ray(q)
		var back := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.UP * 2.2 - d * 12.0)
		back.exclude = q.exclude
		var free: float = (hit.position - at).length() if hit else 120.0
		if space.intersect_ray(back): free *= 0.5  # room behind for the camera too
		if free > far: far = free; best = h
	return best
var cam: Camera3D
func aim(eye: Vector3, target: Vector3):
	if cam == null:
		cam = Camera3D.new(); host.add_child(cam); cam.fov = 60.0; cam.far = 4000
	cam.global_position = eye
	cam.look_at(target, Vector3.UP)
	cam.make_current(); root.canvas_cull_mask = 0
	for n in host.find_children("*", "CanvasLayer", true, false): n.visible = false
	for n in host.find_children("*", "Label3D", true, false): n.visible = false
func snap(name: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func hour_at(e_deg: float, morning: bool) -> float:  # the clock hour the sun stands at e_deg (before / after solar noon)
	var env = host.env
	var noon: float = env.NOON[env.season]
	var best := noon; var err := 1e9
	for i in 1440:
		var h := i / 60.0
		if (h < noon) != morning: continue
		var d := absf(env.solar(h).x - e_deg)
		if d < err: err = d; best = h
	return best
var tweaks := {}  # --tweak=sdfgi_energy=1.5,ssao_enabled=false: Environment properties forced after every hour change (experiments only)
func tweak():
	for k in tweaks: host.env.world_env.environment.set(k, tweaks[k])
	if not tweaks.is_empty(): host.env._update()
func env_row() -> Dictionary:
	var e: Environment = host.env.world_env.environment
	var s: DirectionalLight3D = host.env.sun
	return {"hour": snappedf(host.env.hour, .01), "elev": snappedf(host.env.sun_elevation(), .1), "ambient_e": snappedf(e.ambient_light_energy, .001),
		"ambient_c": e.ambient_light_color.to_html(false), "sky_contrib": e.ambient_light_sky_contribution, "sdfgi": e.sdfgi_enabled, "sdfgi_e": e.sdfgi_energy, "ssao": e.ssao_enabled, "sun_e": snappedf(s.light_energy, .001),
		"shadow_opacity": s.shadow_opacity, "exposure": snappedf(host.env.world_env.camera_attributes.exposure_multiplier, .001), "night": snappedf(host.env.night, .001)}
func dump():
	var d := {"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "env": {}, "sun": {}, "sky": {}, "camattr": {}, "project": {}}
	var targets := {"env": host.env.world_env.environment, "sun": host.env.sun, "sky": host.env.world_env.environment.sky, "camattr": host.env.world_env.camera_attributes}
	for k in targets:
		for p in targets[k].get_property_list():
			if p.usage & PROPERTY_USAGE_STORAGE and p.type not in [TYPE_OBJECT, TYPE_NIL]: d[k][p.name] = str(targets[k].get(p.name))
	for p in ProjectSettings.get_property_list():
		if str(p.name).begins_with("rendering/"): d.project[p.name] = str(ProjectSettings.get_setting(p.name))
	FileAccess.open(out.path_join("env.json"), FileAccess.WRITE).store_string(JSON.stringify(d, "  ", true))
func run():
	var set_name := "day"; var quality := "High"; var want_dump := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
		if arg.begins_with("--set="): set_name = arg.trim_prefix("--set=")
		if arg.begins_with("--quality="): quality = arg.trim_prefix("--quality=")
		if arg == "--dump": want_dump = true
		if arg.begins_with("--tweak="):
			for kv in arg.trim_prefix("--tweak=").split(","): tweaks[kv.get_slice("=", 0)] = str_to_var(kv.get_slice("=", 1))
	if DisplayServer.get_name() == "headless": quit(77); return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://ui/display_prefs.gd").write("fullscreen", false); load("res://world/env.gd").save_quality(quality)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED; root.size = Vector2i(1280, 800); DisplayServer.window_set_size(root.size)
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b95-light.json"; root.add_child(host); await frames(2)
	host.save.free_play = true; host.save.new_slot = false; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]
	await host.begin(false)
	if not await until(func(): return host.world_ready and host.me() != null and host.content != null, 240): print("B95 FAIL boot"); quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_season("fall"); host.env.set_hour(13); host.env.frozen = true; host.lifestyle.director.set_process(false)
	var wx := root.get_node_or_null("Weather")
	if wx: wx.set_process(false); wx.set("overcast", 0.0); wx.set("snow", 0.0)
	world = host.get_node("World")
	rider = host.me(); rider.set_physics_process(false)
	if want_dump: dump()
	var S: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var lm := {}
	for x: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")): lm[x.id] = Vector2(float(x.x), float(x.z))
	var sp := func(k: String) -> Vector2: return Vector2(float(S[k].xz[0]), float(S[k].xz[1]))
	# headings: the open street direction found once by open_heading (fixed, so runs compare like for like); NAN = search
	var places := [["main", lm.main_street, 1.83], ["trail", sp.call("srt_falls_trailhead"), 3.67], ["hood", sp.call("pizza_4"), 3.67], ["plaza", sp.call("tina_one_city_plaza"), 3.93],
		["tower", Vector2(52.1 + 45.0, -86.5), PI * .5], ["district", sp.call("district_site"), NAN]]  # Falls Tower (hero_glass), Conference District (district_facade)
	for p: Array in places:
		if only != "" and not only.split("+").has(str(p[0])): continue
		host.env.set_hour(13)
		var xz: Vector2 = p[1]
		var ok: bool = await stream(xz)
		var y := gy(xz)
		rider.global_position = Vector3(xz.x, y, xz.y)
		var at := rider.global_position
		var heading: float = p[2] if not is_nan(p[2]) else open_heading(at); var fwd := Vector3(-sin(heading), 0, -cos(heading))
		rider.rotation = Vector3(0, heading, 0)
		print("B95 place ", p[0], " at ", at, " heading ", snappedf(heading, .01))
		var eye := at - fwd * 6.0 + Vector3.UP * 2.6; var look := at + fwd * 18 + Vector3.UP * 1.4
		if set_name in ["day", "all"]:
			for t: Array in [["midday", host.env.NOON.fall], ["morning", hour_at(22.0, true)], ["dusk", hour_at(5.0, false)]]:
				host.env.set_hour(t[1]); tweak(); aim(eye, look)
				await frames(90)  # incremental sky radiance and SDFGI: let the ambient settle
				host.env._update(); await frames(3)
				await snap("%s-%s" % [p[0], t[0]])
				aim(at - fwd * 26 + Vector3.UP * 22 + fwd.cross(Vector3.UP) * 6, at + fwd * 14)  # oblique: street, walls and tree shade together
				await frames(4); await snap("%s-%s-oblique" % [p[0], t[0]])
				var row := env_row(); row.name = "%s-%s" % [p[0], t[0]]; row.ready = ok; report.append(row)
				print("B95 ", JSON.stringify(row))
		if set_name in ["windows", "all"]:
			host.env.set_hour(22.5); tweak(); aim(eye, look)
			await until(func(): return world.night_on, 10)
			await frames(40)
			for i in 4:  # nothing moves: any difference between these is temporal flicker
				await frames(1); await snap("%s-night-still%d" % [p[0], i])
			var side := fwd.cross(Vector3.UP)
			for i in 10:  # a slow walk: 0.12 m a frame along the street, 0.04 m sideways
				aim(eye + fwd * 0.12 * i + side * 0.04 * i, look + fwd * 0.12 * i)
				await frames(1); await snap("%s-night-walk%02d" % [p[0], i])
			aim(at - fwd * 38 + Vector3.UP * 30 + side * 12, at)
			await frames(6); await snap("%s-night-aerial" % p[0])
			var row := env_row(); row.name = "%s-night" % p[0]; row.ready = ok; report.append(row)
			print("B95 ", JSON.stringify(row))
	FileAccess.open(out.path_join("report.json"), FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("B95_DONE shots=", report.size())
	host.free(); await frames()
	quit(0)
