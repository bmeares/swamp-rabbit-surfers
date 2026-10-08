# b40 FINALE stills (Mac, Metal): the real finale on a plain night (March 22:00), fast through the tour, stills of the
# main_street shot (now dressed for the festival) and of the closing festival shot (start / middle / end of its glide,
# evening), then the same closing shot by day (14:00). Prints the frame time of the frame that opens the festival
# (under the black) and the worst visible frame of the closing shot.
# Mac: tools/mac_isolated_run.sh Godot --path . --rendering-driver metal --resolution 1280x800 -s res://../tools/render_b40_finale.gd -- --out=DIR
extends SceneTree

var host: Node
var out := "/tmp/srs_finale_out"

func frames(n := 2):
	for i in n: await process_frame

func shot(name: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.88)
	print("B40FS still ", name)

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	host.lifestyle.director.set_process(false)
	var t_up := Time.get_ticks_msec() + 180000
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() < t_up: await process_frame
	host.save.free_play = false
	host.save.erase("story_festival")
	root.get_node("Weather").force("clear")
	var ev: Node = root.get_node("Events")
	var y: int = ev.epoch.year + (0 if ev.epoch.month <= 3 else 1)
	ev.set_date(y, 3, 10, 22.0)
	host.env.frozen = true
	var cs = host._ensure_cutscenes()
	var w: Node = host.get_node("World")
	await host.teleport(host.ground(Vector2(190, 60)))  # where Knox's ribbon-cutting leaves the rider
	var t_end := Time.get_ticks_msec() + 30000
	while w.stream_pending() > 0 and Time.get_ticks_msec() < t_end: await process_frame
	await frames(60)
	cs._pre_stream([cs.scenes.finale.tour[0]])
	await frames(120)
	cs.tour_wait_ms = 14000
	var done := [false]
	cs.play("finale", func(): done[0] = true, true)
	var last_t := Time.get_ticks_usec()
	var open_ms := -1.0
	var worst := 0.0
	var fest_t0 := -1
	var took := {}
	var hard := Time.get_ticks_msec() + 600000
	while not done[0] and Time.get_ticks_msec() < hard:
		await process_frame
		var now := Time.get_ticks_usec()
		var fms := (now - last_t) / 1000.0
		last_t = now
		if open_ms < 0.0 and ev.is_active("fall_for_greenville"): open_ms = fms
		var v = cs.view
		var a := float(v.fade.color.a) if v and is_instance_valid(v) else 1.0
		var sh: String = str(cs.tour_shot)
		if sh == "festival" and a < 0.05:
			worst = maxf(worst, fms)
			if fest_t0 < 0: fest_t0 = Time.get_ticks_msec()
			var el := (Time.get_ticks_msec() - fest_t0) / 1000.0
			for k in [["festival_night_a", 0.3], ["festival_night_b", 4.5], ["festival_night_c", 9.0]]:
				if el >= k[1] and not took.has(k[0]):
					took[k[0]] = true
					await shot(k[0])
			continue  # let the closing shot glide in full
		if sh == "main_street" and a < 0.05 and not took.has("main_street"):
			took["main_street"] = true
			await frames(30)
			await shot("tour_main_street")
		if sh == "credits" and not took.has("credits"):
			took["credits"] = true
			await frames(20)
			await shot("credits")
		if v and is_instance_valid(v) and sh != "" and sh != "festival" and v.typed() and a < 0.2:
			v.advanced.emit()
	print("B40FS festival-open frame %.1f ms (under black), worst visible closing-shot frame %.1f ms" % [open_ms, worst])
	await frames(30)
	await shot("free_roam_after")
	# the same closing shot by day
	var epi: Dictionary = cs.epilogue_shot(cs.scenes.finale)
	host.env.set_hour(14.0)
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 4000.0
	root.add_child(cam)
	cam.make_current()
	cam.global_transform = cs.tour_pose(epi, 0.0)
	await frames(90)
	await shot("festival_day_a")
	cam.global_transform = cs.tour_pose(epi, 1.0)
	await frames(60)
	await shot("festival_day_c")
	print("B40FS done")
	quit(0)
