extends SceneTree
# b40 ROBUST: ride the whole Swamp Rabbit Trail (Unity Park -> Travelers Rest, or back with --reverse) at a fixed speed
# in game time and assert that the trail asphalt and the trees never go missing near the rider.
#   tools/run_check.sh --timeout=600 check_b40_srt_stream -- --quality=High --speed=30
#   godot --headless --path game --fixed-fps 60 -s res://../tools/check_b40_srt_stream.gd -- --speed=45 --cpu=0.5
# Options: --quality=Basic|Low|High|Ultra  --speed=M (m/s)  --fps=N (game frames per s, default 60; 30 models a slow GPU)
#   --cpu=F  scale the world's per-frame streaming budget by F (0.5 models a CPU half as fast as this box)
#   --ahead=M  how far ahead along the trail must be ready (default 250)  --reverse  --secs=S (cap)
# Each frame, every trail point from 40 m behind the rider to `ahead` m in front (16 m steps) must have:
#   trail   the trail ribbon on screen: its tile's meshes built (a tile still mid-build counts as missing), or the
#           persistent trail layer (world/srt_layer.gd) covering it
#   trees   the tile's tree cells built, or its far-field stand-in (impostor cards) present
# Prints SRT_STREAM lines and a JSON summary; exit 1 on any miss. Writes only user:// (use a temp XDG_DATA_HOME).
const SEQ := [[10, 1], [7, -1], [6, -1], [4, -1], [75, -1], [70, -1], [71, -1], [73, -1]]  # world.json trail lines
const TR_MAIN := Vector2(-3838.3, -13560.2)

var w: Node
var host: Node
var pts: Array[Vector2] = []
var cum := PackedFloat32Array()
var srt_off := "--no-srt-layer" in OS.get_cmdline_user_args()

func arg(name: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return fallback

func _initialize(): call_deferred("run")

func route() -> void:
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for s in SEQ:
		var line: Array = wj.trail[s[0]].duplicate()
		if s[1] < 0: line.reverse()
		for i in line.size():
			if i == 0 and not pts.is_empty(): continue
			pts.append(Vector2(line[i][0], line[i][1]))
	var best := 0
	for i in pts.size():
		if pts[i].distance_to(TR_MAIN) < pts[best].distance_to(TR_MAIN): best = i
	pts.resize(best + 1)
	if "--reverse" in OS.get_cmdline_user_args(): pts.reverse()
	cum.resize(pts.size())
	for i in range(1, pts.size()): cum[i] = cum[i - 1] + pts[i].distance_to(pts[i - 1])

func seg_of(d: float) -> int:  # index i of the route segment (pts[i - 1], pts[i]) holding distance d
	d = clampf(d, 0.0, cum[cum.size() - 1])
	return clampi(cum.bsearch(d), 1, pts.size() - 1)

func at(d: float) -> Vector2:
	d = clampf(d, 0.0, cum[cum.size() - 1])
	var i := cum.bsearch(d)
	if i <= 0: return pts[0]
	return pts[i - 1].lerp(pts[i], (d - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 0.001))

func tile_ready(k: Vector2i) -> bool:
	return w._built.has(k) and not (not w._cur.is_empty() and w._cur.k == k)

# The trail ribbon of a segment is emitted into the tile of the segment's midpoint (world_builder._ribbons / _st).
func trail_ok(d: float) -> bool:
	var i := seg_of(d)
	var k: Vector2i = w._tkey((pts[i - 1] + pts[i]) / 2.0)
	var layer = w.get("srt_layer")
	if layer != null and not srt_off: return layer.covers(k)
	return tile_ready(k)

func trees_ok(p: Vector2) -> bool:
	var k: Vector2i = w._tkey(p)
	if tile_ready(k): return true
	var ff = w.far_field
	return ff != null and ff.nodes.has(k)

func run() -> void:
	var q := arg("quality", "High")
	var speed := float(arg("speed", "30"))
	var fps := float(arg("fps", "60"))
	var cpu := float(arg("cpu", "1"))
	var ahead := float(arg("ahead", "250"))
	var cap := float(arg("secs", "0"))
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = int(fps)
	load("res://world/env.gd").save_quality(q)
	route()
	print("SRT_STREAM route %d pts %.0f m quality=%s speed=%.1f fps=%.0f cpu=%.2f ahead=%.0f" % [pts.size(), cum[cum.size() - 1], q, speed, fps, cpu, ahead])
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	for i in 2: await process_frame
	host._offline()
	for i in 2: await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	host.SAVE = "user://srt_stream_fixture.json"
	host.lifestyle.director.set_process(false)
	var ev := root.get_node_or_null("Events")
	if ev:
		ev.active = []
		ev.set_process(false)
	var t0 := Time.get_ticks_msec()
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() - t0 < 180000: await process_frame
	w = host.get_node("World")
	var p: CharacterBody3D = host.me()
	p.set_physics_process(false)
	if "mode" in p: p.mode = "ebike"
	# the launch ring at the start, as the loading screen would
	p.global_position = host.ground(pts[0]) + Vector3.UP * 0.3
	w.pump_budget_ms = 24.0
	t0 = Time.get_ticks_msec()
	while w.ring_progress(pts[0], 450.0, false) < 1.0 and Time.get_ticks_msec() - t0 < 120000: await process_frame
	var base_budget: float = w.STREAM_BUDGET_MS
	w.pump_budget_ms = base_budget * cpu
	print("SRT_STREAM ready at start in %d ms" % (Time.get_ticks_msec() - t0))
	var dt := 1.0 / fps
	var realtime := "--realtime" in OS.get_cmdline_user_args()  # the Mac: move by the real frame time (no --fixed-fps)
	var shots := arg("shots", "")  # --shots=S: a viewport PNG every S s of game time to user://srt_shots/
	var shot_t := 0.0
	if shots != "": DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://srt_shots"))
	var d := 0.0
	var total: float = cum[cum.size() - 1]
	var frames := 0
	var miss_trail := 0
	var miss_trees := 0
	var worst_trail := []
	var worst_trees := []
	var miss_log := []
	var frame_ms := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var gt := 0.0
	while d < total and (cap <= 0.0 or gt < cap):
		var xz := at(d)
		var nxt := at(d + 2.0)
		var dir := (nxt - xz).normalized() if nxt != xz else Vector2.UP
		p.global_position = host.ground(xz) + Vector3.UP * 0.3
		p.velocity = Vector3(dir.x, 0, dir.y) * speed
		p.rotation.y = atan2(-dir.x, -dir.y)
		var cam := root.get_viewport().get_camera_3d()
		if cam and cam.top_level:
			cam.global_position = p.global_position - Vector3(dir.x, 0, dir.y) * 6.0 + Vector3.UP * 2.5
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		if realtime: dt = clampf((now - last) / 1e6, 0.0005, 0.1)
		last = now
		frames += 1
		gt += dt
		if shots != "":
			shot_t += dt
			if shot_t >= float(shots):
				shot_t = 0.0
				var img := root.get_viewport().get_texture().get_image()
				if img: img.save_png("user://srt_shots/%04d_d%05d.png" % [frames, int(d)])
		# what is on screen now, near the rider
		var s := -40.0
		var ft := 0
		var fr := 0
		var first_t := INF
		var first_r := INF
		while s <= ahead:
			var q2 := at(d + s)
			if not trail_ok(d + s):
				ft += 1
				first_t = minf(first_t, s)
			if not trees_ok(q2):
				fr += 1
				first_r = minf(first_r, s)
			s += 16.0
		if ft > 0:
			miss_trail += 1
			worst_trail.append(first_t)
		if fr > 0:
			miss_trees += 1
			worst_trees.append(first_r)
		if frames % int(fps * 30.0) == 0:
			print("SRT_STREAM progress t=%.0f d=%.0f m, trail-missing frames %d, trees-missing frames %d, queued %d, last frame %.1f ms" % [gt, d, miss_trail, miss_trees, w.stream_pending(), frame_ms[frame_ms.size() / 2]])
		if (ft > 0 or fr > 0) and (miss_log.size() < 15 or (ft > 0 and first_t < 120.0 and miss_log.size() < 40)):
			miss_log.append("t=%.1f d=%.0f at (%.0f, %.0f) trail_missing=%d from %+.0f m trees_missing=%d from %+.0f m queued=%d" % [gt, d, xz.x, xz.y, ft, first_t, fr, first_r, w.stream_pending()])
		d += speed * dt
	var h33 := 0
	var h50 := 0
	var h100 := 0
	for f in frame_ms:
		h33 += int(f > 33.3)
		h50 += int(f > 50.0)
		h100 += int(f > 100.0)
	frame_ms.sort()
	var p99 := frame_ms[int(frame_ms.size() * 0.99)] if frame_ms.size() > 0 else 0.0
	for l in miss_log: print("SRT_STREAM miss ", l)
	worst_trail.sort()
	worst_trees.sort()
	var res := {"quality": q, "speed": speed, "fps": fps, "cpu": cpu, "ahead": ahead, "meters": snappedf(minf(d, total), 1), "frames": frames,
		"frames_trail_missing": miss_trail, "frames_trees_missing": miss_trees,
		"nearest_trail_miss_m": worst_trail[0] if worst_trail else null, "nearest_trees_miss_m": worst_trees[0] if worst_trees else null,
		"wall_p50_ms": snappedf(frame_ms[frame_ms.size() / 2], 0.01) if frame_ms.size() else 0.0, "wall_p99_ms": snappedf(p99, 0.01),
		"wall_p95_ms": snappedf(frame_ms[int(frame_ms.size() * 0.95)], 0.01) if frame_ms.size() else 0.0, "hitches_33_50_100": [h33, h50, h100],
		"game_s": snappedf(gt, 0.1), "flags": " ".join(OS.get_cmdline_user_args()),
		"tiles_built": w._built.size(), "stats": {"far_field": w.far_field.stats if w.far_field else null}}
	if w.get("srt_layer") != null: res.srt_layer = w.srt_layer.stats
	res.tile_cache = w.cache_stats
	res.slow_steps = w.slow_steps.slice(0, 8)
	print("SRT_STREAM result ", JSON.stringify(res))
	var ok := miss_trail == 0 and miss_trees == 0
	print("SRT_STREAM %s trail-missing frames %d, trees-missing frames %d of %d" % ["PASS" if ok else "FAIL", miss_trail, miss_trees, frames])
	quit(0 if ok else 1)
