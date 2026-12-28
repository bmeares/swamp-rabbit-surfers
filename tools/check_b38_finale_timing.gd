extends SceneTree
# b38 CINE: (Mac, Metal) frame sequence of the finale transitions: a small jpg every 100 ms for the first --secs=45 s plus the
# fade alpha and shot id per frame. godot --path game --rendering-driver metal -s res://../tools/check_b38_finale_timing.gd -- --frames --out=/abs/dir
# (also the headless timing log of the finale cinematic. Plays the finale (as if after Knox) and samples every frame:
# which shot is up, the fade alpha (black = alpha >= 0.95). Prints per shot the black time around it and the time the
# next shot waited for the world, and the total duration, the longest black gap, and whether every shot was shown.
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b38_finale_timing.gd [-- --fast]
# --fast: do not wait for the text to be read (press confirm as soon as a line is typed); default is the natural pace.
var host: Node
var fails := 0

func check(ok: bool, label: String):
	print("B38T ", "PASS " if ok else "FAIL ", label)
	if not ok: fails += 1

# This check covers builds with the tile cache (every windowed version except web). Headless runs have it off unless
# SRS_TILE_CACHE is set, and then measure every tile built from its source. The web edition has no tile cache: there the
# finale can still go dark for about 1.5 s between shots (TOUR_DIP_WAIT_MS in content/cutscenes.gd).
func _init(): OS.set_environment("SRS_TILE_CACHE", "1")   # before the world is loaded and reads it

func _initialize(): call_deferred("run")

func run():
	var frames := "--frames" in OS.get_cmdline_user_args()
	var out := ""
	var secs_cap := 45.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--secs="): secs_cap = float(a.trim_prefix("--secs="))
	if frames:
		DirAccess.make_dir_recursive_absolute(out)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		root.size = Vector2i(1280, 720)
	load("res://world/env.gd").save_quality("High" if frames else "Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	host.save.free_play = false
	host.env.load_state({"season": "fall", "hour": 14.0, "frozen": true})
	var cs = host._ensure_cutscenes()
	var p = host.me()
	var w = host.get_node("World")
	# the rider stands where Knox's last scene leaves it (the district); the tour starts from there
	await host.teleport(host.ground(Vector2(190, 60)))
	var t_end := Time.get_ticks_msec() + 20000
	while w.stream_pending() > 0 and Time.get_ticks_msec() < t_end: await process_frame
	for i in 30: await process_frame
	# Knox's last scene runs first in play and pre-streams the finale's first place: do the same here
	cs._pre_stream([cs.scenes.finale.tour[0]])
	t_end = Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < t_end: await process_frame
	var fast := "--fast" in OS.get_cmdline_user_args()
	print("B38T start (fast=%s) tour shots=%d" % [fast, cs.scenes.finale.tour.size()])
	var t0 := Time.get_ticks_msec()
	var done := [false]
	cs.play("finale", func(): done[0] = true, true)
	var log: Array = []   # [t_ms, shot, alpha]
	var shown := {}
	var last_shot := ""
	var last_cap := -1000
	var hard := Time.get_ticks_msec() + (int(secs_cap * 1000) + 5000 if frames else 420000)
	while not done[0] and Time.get_ticks_msec() < hard:
		await process_frame
		var v = cs.view
		var a := float(v.fade.color.a) if v and is_instance_valid(v) else 1.0
		var sh: String = str(cs.tour_shot)
		log.append([Time.get_ticks_msec() - t0, sh, a])
		if sh != "": shown[sh] = true
		if frames and log[-1][0] / 1000.0 < secs_cap and log[-1][0] - last_cap >= 100:
			last_cap = log[-1][0]
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(480, 270)
			im.save_jpg(out.path_join("f%05d_%s_a%03d.jpg" % [last_cap / 100, sh if sh != "" else "none", int(a * 100)]), 0.7)
		if fast and v and is_instance_valid(v) and sh != "" and v.typed() and a < 0.2 and (Time.get_ticks_msec() - t0) % 7 == 0:
			v.advanced.emit()
	var total := (Time.get_ticks_msec() - t0) / 1000.0
	check(done[0], "the finale finished (%.1f s)" % total)
	# black intervals (alpha >= 0.95)
	var gaps: Array = []
	var gs := -1
	var gshot := ""
	for i in log.size():
		var black: bool = log[i][2] >= 0.95
		if black and gs < 0:
			gs = log[i][0]
			gshot = str(log[i][1])
		elif not black and gs >= 0:
			gaps.append([gs, log[i][0] - gs, gshot, str(log[i][1])])
			gs = -1
	if gs >= 0: gaps.append([gs, log[log.size() - 1][0] - gs, gshot, "end"])
	var longest := 0.0
	for g in gaps:
		print("B38T black at %6.1fs for %5.2fs (before shot %s, after %s)" % [g[0] / 1000.0, g[1] / 1000.0, g[3], g[2]])
		# the opening fade-in / the closing fade-out are not shot changes
		if g[2] != "" and g[3] != "end": longest = maxf(longest, g[1] / 1000.0)
	var ids: Array = cs.scenes.finale.tour.map(func(s): return str(s.id))
	for id in ids: check(shown.has(id), "shot %s was shown" % id)
	var shot_t := {}
	for e in log:
		if e[1] != "": shot_t[e[1]] = shot_t.get(e[1], 0.0) + 0.0
	var first := {}
	var lastt := {}
	for e in log:
		if e[1] == "": continue
		if not first.has(e[1]): first[e[1]] = e[0]
		lastt[e[1]] = e[0]
	for id in first: print("B38T shot %-14s on screen %6.1f s .. %6.1f s (%.1f s)" % [id, first[id] / 1000.0, lastt[id] / 1000.0, (lastt[id] - first[id]) / 1000.0])
	var blk_total := 0.0
	for g in gaps: blk_total += g[1] / 1000.0
	print("B38T TOTAL %.1f s, black total %.2f s over %d gaps, longest between shots %.2f s" % [total, blk_total, gaps.size(), longest])
	check(longest <= 0.5, "no black gap between shots longer than 0.5 s (%.2f)" % longest)
	print("B38T ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
