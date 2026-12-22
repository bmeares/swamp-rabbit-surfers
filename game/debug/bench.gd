extends Node
# Deterministic benchmark (autoload "Bench"; docs/PERF.md). Inert unless the user args hold --bench[=city|north].
#   godot --path game -- --bench                 or   ./swamp_rabbit_surfers.x86_64 -- --bench --quality=Low
# Waits for the title, presses Continue with a throwaway in-memory save (noon, fall, free play; the real save.json,
# settings.json and renderer_override.cfg are backed up first and put back at the end), then moves the rider along a
# fixed route at ebike-sprint speed by game time (so every run streams the same tiles): Falls Park / Liberty Bridge ->
# Main St -> the Swamp Rabbit Trail to Unity Park -> north up the trail. Writes user://logs/bench_<timestamp>.json.
#   --bench=city   (default) about 120 s, to just past Unity Park
#   --bench=north  the whole route north to Reedy River (4 km) and back to Unity Park
#   --bench=first_mission  new Story at Mike's, Main St to Falls Park and back (use --no-opening --bench-warmup=0)
#   --bench=sweep  b39: a fast jetpack loop 30 m up at 45 m/s (Falls, Main St, Heritage Green, Hampton Station, Unity Park,
#                  Fluor Field, Sirrine, the zoo, back to the Hyatt), about 9 km: the worst case for streaming
#   --bench-shots  instead of the route, park the rider at SHOTS waypoints and save viewport PNGs to user://logs/shots/
#   --bench-secs=N cap the run; --bench-speed=M m/s; --quality=Low|High|Ultra; --hour=H; --bench-season=fall|winter|spring|summer; --bench-warmup=S (default 8)
#   --bench-hide=nature  b39 diagnostic: hide every tree / grass MultiMesh ("nature_*") during the run (the foliage fill cost)
#   --bench-popin  also sample the pop-in probe (debug/popin_probe.gd) every 0.25 s of game time: user://logs/popin_<timestamp>.json
#                  (it costs main-thread time, so take fps numbers from a run without it)

const ROUTE: Array[Vector2] = [
	Vector2(-25, 66), Vector2(140, -495),   # start on the dry trail under the Liberty Bridge (0, 96 is the plunge pool)
	 Vector2(-166, -282), Vector2(-174, -312),
	Vector2(-192, -336), Vector2(-209, -364), Vector2(-248, -394), Vector2(-275, -355),
	Vector2(-305, -337), Vector2(-339, -330), Vector2(-383, -315), Vector2(-412, -307),
	Vector2(-448, -301), Vector2(-489, -303), Vector2(-528, -311), Vector2(-570, -325),
	Vector2(-629, -352), Vector2(-668, -373), Vector2(-730, -409), Vector2(-831, -469),
	Vector2(-866, -478), Vector2(-907, -480), Vector2(-948, -492), Vector2(-984, -516),
	Vector2(-1008, -543), Vector2(-1028, -580), Vector2(-1036, -614), Vector2(-1048, -642),
	Vector2(-1073, -669), Vector2(-1102, -696), Vector2(-1135, -720), Vector2(-1167, -751),
	Vector2(-1188, -781), Vector2(-1233, -825), Vector2(-1309, -899), Vector2(-1347, -939),
	Vector2(-1374, -969), Vector2(-1397, -994), Vector2(-1408, -1036), Vector2(-1508, -1112),
	Vector2(-1541, -1140), Vector2(-1577, -1175), Vector2(-1612, -1215), Vector2(-1648, -1268),
	Vector2(-1673, -1313), Vector2(-1686, -1342), Vector2(-1720, -1424), Vector2(-1736, -1464),
	Vector2(-1760, -1522), Vector2(-1780, -1573), Vector2(-1809, -1647), Vector2(-1828, -1739),
	Vector2(-1834, -1797), Vector2(-1834, -1831), Vector2(-1832, -1867), Vector2(-1817, -2054),
	Vector2(-1812, -2109), Vector2(-1811, -2149), Vector2(-1813, -2193), Vector2(-1823, -2253),
	Vector2(-1834, -2292)]
# name, position, look-at point (the rider faces it; the follow camera sits behind). Poses 02/04/05/07/09/10 re-picked on rog
# (build 3 playtest fix): the old ones put the camera inside a building; these stand on open street / trail / riverwalk.
const SHOTS := [
	["falls_lower_pool", Vector2(-10, 103), Vector2(14, 60)], ["liberty_bridge", Vector2(0, 150), Vector2(0, 96)],
	["riverplace_plaza", Vector2(-95, -140), Vector2(-125, -124)], ["s_main_underpass", Vector2(-38, -27), Vector2(-38, -80)],
	["river_st_underpass", Vector2(-172, -306), Vector2(-186, -326)], ["main_st", Vector2(111.5, -360.8), Vector2(149.2, -461.6)],
	["academy_viaduct", Vector2(-266, -368), Vector2(-240, -330)], ["auro_bridge", Vector2(-1008, -543), Vector2(-1036, -614)],
	["residential_trees", Vector2(1000, 1000), Vector2(1050, 1050)], ["4_mchan_st", Vector2(-230, 888), Vector2(-330, 905)],
	["ella_mae_logan_playground", Vector2(-262, 846), Vector2(-240, 841)], ["paris_mountain", Vector2(2438, -8558), Vector2(2000, -9000)]]
# b39: --bench=sweep (fast vehicle / jetpack streaming stress), flown SWEEP_H m over the ground
const SWEEP: Array[Vector2] = [Vector2(0, 96), Vector2(140, -495), Vector2(-62, -1240), Vector2(-1340, -2265),
	Vector2(-1088, -736), Vector2(-637, 349), Vector2(317, 808), Vector2(1176, -20), Vector2(370, -862)]
const SWEEP_H := 30.0
const FIRST_MISSION: Array[Vector2] = [Vector2(139,-600),Vector2(158,-600),Vector2(111,-361),Vector2(36,-210),Vector2(-40,49),Vector2(36,-210),Vector2(111,-361),Vector2(158,-600),Vector2(139,-600)]
const BACKUP := "user://bench_backup/"
const FILES := ["settings.json", "save.json", "renderer_override.cfg"]
const BUCKETS := [8.3, 11.1, 16.7, 22.2, 33.3, 50.0, 100.0]

var active := false
var route_name := "city"
var speed := 24.3   # ebike 18 m/s x sprint 1.35
var secs := 120.0
var warmup := 8.0
var hour := 12.0
var season := "fall"
var state := "wait"   # wait -> loading -> warmup -> run -> done   (shots: warmup -> shots)
var shots := false
var _shots: Array = []   # SHOTS, or user://shots.json ([[name, [x, z], [look_x, look_z]], ...]) to try poses without a new export
var _shot_i := 0
var _shot_t := 0.0
var main: Node
var player: Node3D
var _pts: Array[Vector2] = []
var _cum: PackedFloat32Array = []
var _dist := 0.0
var _seg := 0
var _game_t := 0.0
var _wall0 := 0
var _load0 := 0
var _wait_t := 0.0
var _frames := PackedFloat32Array()
var _handed := PackedFloat32Array()  # milliseconds between two pictures handed over for drawing (the row's picture is the one before)
var _cpu := PackedFloat32Array()  # two a frame: scripts' milliseconds in the frame, and in its physics ticks
var _hitches := []
var _draws_max := 0
var _prims_max := 0
var _timing_samples := []
var _span0 := {}
var _frames0 := 0
var _stamp := ""
var _quality := ""
var popin_on := false
var _popin = null
var _popin_t := 0.0
var _sweep = null
var _sweep_t := 0.0

func _probe_xf() -> Array:  # [camera transform, fov]: the follow camera, or (headless) the view 5 m behind the rider
	var cam := get_viewport().get_camera_3d()
	var xf := cam.global_transform if cam else Transform3D()
	if cam == null or not xf.origin.is_finite() or xf.origin.distance_to(player.global_position) > 30.0:
		var fwd := -player.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
		xf = Transform3D(Basis.looking_at(fwd, Vector3.UP), player.global_position - fwd * 5.0 + Vector3.UP * 2.2)
	return [xf, cam.fov if cam else 70.0]

func _sweep_step(dt: float) -> void:
	_sweep_t += dt
	if is_instance_valid(player):
		player.rotation.y += TAU / 8.0 * dt
		player.velocity = Vector3.ZERO
	_popin_t += dt
	if _popin_t >= 0.25 and is_instance_valid(player):
		_popin_t = 0.0
		var c := _probe_xf()
		_sweep.sample(_sweep_t, c[0], c[1])
	if _sweep_t >= 8.0:
		_finish()
var _hide := ""
var _hide_t := 0.0
var _res := "Auto"   # render resolution for the run (the tier's own scale); the user's setting is restored afterwards

func _ready() -> void:
	_restore()   # a bench that was killed before it could put the user's files back
	var ua := preload("res://debug/user_args.gd").get_args()
	for a in ua:
		if a == "--bench" or a.begins_with("--bench="):
			active = true
			if a.begins_with("--bench="):
				route_name = a.get_slice("=", 1)
		elif a == "--bench-shots":
			active = true
			shots = true
			_shots = SHOTS
			if FileAccess.file_exists("user://shots.json"):
				var j = JSON.parse_string(FileAccess.get_file_as_string("user://shots.json"))
				if j is Array and not j.is_empty():
					_shots = j.map(func(e): return [e[0], Vector2(e[1][0], e[1][1]), Vector2(e[2][0], e[2][1])])
		elif a.begins_with("--bench-secs="):
			secs = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-speed="):
			speed = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-warmup="):
			warmup = float(a.get_slice("=", 1))
		elif a.begins_with("--hour="):
			hour = float(a.get_slice("=", 1))
		elif a.begins_with("--bench-season="):  # a new game begins in the season of the calendar, so winter counts as much as fall
			season = a.get_slice("=", 1)
		elif a.begins_with("--quality="):
			_quality = a.get_slice("=", 1)
		elif a.begins_with("--bench-res="):
			_res = a.get_slice("=", 1)
		elif a == "--bench-popin":
			popin_on = true
		elif a.begins_with("--bench-hide="):
			_hide = a.get_slice("=", 1)
	if not active:
		set_process(false)
		set_physics_process(false)
		return
	if route_name == "north":
		secs = 0.0 if not "--bench-secs=" in " ".join(ua) else secs
	_pts = ROUTE.duplicate()
	if route_name == "first_mission":
		_pts = FIRST_MISSION.duplicate()
		speed = 12.0 if not "--bench-speed=" in " ".join(ua) else speed
	if route_name == "sweep":
		_pts = SWEEP.duplicate()
		speed = 45.0 if not "--bench-speed=" in " ".join(ua) else speed
		secs = 0.0 if not "--bench-secs=" in " ".join(ua) else secs
	if route_name == "north":
		var back := ROUTE.duplicate()
		back.reverse()
		_pts.append_array(back.slice(1, 40))   # back down the trail to Unity Park
	_cum.resize(_pts.size())
	for i in range(1, _pts.size()):
		_cum[i] = _cum[i - 1] + _pts[i].distance_to(_pts[i - 1])
	process_physics_priority = 1000   # after the player's own move, so the route wins
	_backup()
	if _quality != "":
		if _quality in ["Basic", "Low", "High", "Ultra"]:
			load("res://world/env.gd").save_quality(_quality)   # backed up above, restored at the end
		else:
			push_warning("bench: unknown --quality=%s" % _quality)
	if _res in load("res://world/env.gd").RENDER_RESOLUTIONS:
		load("res://world/env.gd").save_render_resolution(_res)   # backed up above (settings.json), restored at the end
	_stamp = Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	PerfTelemetry.enabled = true
	PerfTelemetry.hitch_ms = 33.3   # b39: break down every frame under 30 fps
	PerfTelemetry.on_frame = _on_frame
	PerfTelemetry.on_hitch = func(h): _hitches.append(h)
	PerfTelemetry.on_second = func(s): _draws_max = maxi(_draws_max, s.draws_max); _prims_max = maxi(_prims_max, s.prims_max); _timing_samples.append(s)
	PerfTelemetry.log_line("BENCH start route=%s speed=%.1f secs=%.0f quality=%s hour=%.1f" % [route_name, speed, secs, _quality, hour])
	print("BENCH start route=%s length=%.0f m speed=%.1f m/s" % [route_name, _cum[_cum.size() - 1], speed])

func _exit_tree() -> void:
	_restore()

# --- the user's files -----------------------------------------------------------------------------------------------

func _backup() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP))
	for f in FILES:
		var src: String = "user://" + f
		if FileAccess.file_exists(src):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(BACKUP + f))
		else:
			FileAccess.open(BACKUP + f + ".absent", FileAccess.WRITE).close()

func _restore() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(BACKUP)):
		return
	for f in FILES:
		var src: String = "user://" + f
		if FileAccess.file_exists(BACKUP + f + ".absent"):
			if FileAccess.file_exists(src):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(src))
		elif FileAccess.file_exists(BACKUP + f):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(BACKUP + f), ProjectSettings.globalize_path(src))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP + f))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP + f + ".absent"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP))

# --- driver ---------------------------------------------------------------------------------------------------------

func _on_frame(ms: float, _spans: Dictionary) -> void:
	if state == "run":
		_frames.append(ms)
		_cpu.append(PerfTelemetry._process_ms)
		_cpu.append(PerfTelemetry._physics_ms)
		_handed.append(PerfTelemetry._phase_clock.get("handed_us", 0) / 1000.0)

func _process(dt: float) -> void:
	match state:
		"shots":
			_shots_step(dt)
		"wait":   # the title is up once main has its world, env and menus and no rider yet
			main = get_tree().current_scene
			_wait_t += dt
			if main and main.has_method("begin") and main.get("menus") and main.menus.title_ui and main.me() == null and _wait_t > 3.0:
				state = "loading"
				main.save = {"bucks": 0, "owned": [], "found": [], "free_play": true, "time": {"season": season, "hour": hour, "frozen": true}}
				if route_name == "first_mission":
					main.save.free_play = false
					main.save.new_slot = true
				_load0 = Time.get_ticks_msec()
				await main.begin(false)
				if route_name == "first_mission": main.content.start_quest("q_mike_pizza")
				print("BENCH loaded in %d ms" % (Time.get_ticks_msec() - _load0))
				var gate = preload("res://world/load_gate.gd")
				print("BENCH load_gate cap=%d %s" % [gate.cap(), str(gate.stats)])
				player = main.me()
				if player == null:
					push_error("bench: no rider after Continue")
					_finish()
					return
				if "mode" in player:
					player.mode = "bike" if route_name == "first_mission" else ("jetpack" if route_name == "sweep" else "ebike")
				_place(0.0)
				_wait_t = 0.0
				state = "warmup"
		"warmup":   # let the first tiles / glbs at the start pose stream in before measuring
			_wait_t += dt
			_place(0.0)
			if _wait_t >= warmup and shots:
				_wait_t = 0.0
				state = "shots"
				return
			if _wait_t >= warmup:
				_frames.clear()
				_hitches.clear()
				_timing_samples.clear()
				_draws_max = 0
				_prims_max = 0
				_span0 = PerfTelemetry.run_span_us.duplicate()
				_frames0 = PerfTelemetry.run_frames
				_wall0 = Time.get_ticks_msec()
				if popin_on:
					_popin = preload("res://debug/popin_probe.gd").new(main.get_node("World"))
				state = "run"
				print("BENCH run")

func _shot_pose() -> void:
	var w: Array = _shots[_shot_i]
	var dir: Vector2 = (w[2] - w[1]).normalized()
	player.global_position = main.ground(w[1]) + Vector3.UP * 0.3
	player.rotation.y = atan2(-dir.x, -dir.y)
	player.velocity = Vector3.ZERO

func _shots_step(dt: float) -> void:
	if _shot_i >= _shots.size():
		state = "done"
		PerfTelemetry.log_line("BENCH shots done")
		print("BENCH shots done")
		_restore()
		if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
			get_tree().quit()
		else:
			OS.kill(OS.get_process_id())
		return
	_shot_pose()
	_shot_t += dt
	if _shot_t >= (12.0 if _shot_i in [0, _shots.size() - 1] else 7.0) and not _shot_busy:
		_shot_busy = true
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://logs/shots"))
		var img := get_viewport().get_texture().get_image()
		var path := "user://logs/shots/%02d_%s.png" % [_shot_i, _shots[_shot_i][0]]
		img.save_png(path)
		PerfTelemetry.log_line("SHOT %s pos=%s" % [path, str(_shots[_shot_i][1])])
		_shot_i += 1
		_shot_t = 0.0
		_shot_busy = false

var _shot_busy := false

func _physics_process(dt: float) -> void:
	if state == "shots" and is_instance_valid(player) and _shot_i < _shots.size():
		_shot_pose()
	if state == "sweep":
		_sweep_step(dt)
		return
	if state != "run":
		return
	if _hide == "nature":
		_hide_t -= dt
		if _hide_t <= 0.0:
			_hide_t = 0.5
			for g in main.get_node("World").find_children("nature_*", "MultiMeshInstance3D", true, false):
				g.visible = false
	_game_t += dt
	_dist += speed * dt
	if _popin != null:
		_popin_t += dt
		if _popin_t >= 0.25 and is_instance_valid(player):
			_popin_t = 0.0
			var c := _probe_xf()
			_popin.sample(_game_t, c[0], c[1])
	var total: float = _cum[_cum.size() - 1]
	if _dist >= total or (secs > 0.0 and _game_t >= secs):
		if _popin != null:  # the pop-in probe ends with a 360 degree camera sweep where the route stopped (8 s)
			_sweep = preload("res://debug/popin_probe.gd").new(main.get_node("World"))
			_sweep_t = 0.0
			state = "sweep"
			return
		_finish()
		return
	_place(_dist)

func _place(d: float) -> void:
	if not is_instance_valid(player):
		return
	while _seg < _pts.size() - 2 and _cum[_seg + 1] < d:
		_seg += 1
	var a := _pts[_seg]
	var b := _pts[_seg + 1]
	var f := clampf((d - _cum[_seg]) / maxf(_cum[_seg + 1] - _cum[_seg], 0.001), 0.0, 1.0)
	var xz := a.lerp(b, f)
	var dir := (b - a).normalized()
	player.global_position = main.ground(xz) + Vector3.UP * (SWEEP_H if route_name == "sweep" else 0.3)
	player.rotation.y = atan2(-dir.x, -dir.y)
	if d > 0.0:
		player.velocity = Vector3(dir.x, 0, dir.y) * speed
		if "speed" in player:
			player.speed = speed

# --- result ---------------------------------------------------------------------------------------------------------

func _finish() -> void:
	state = "done"
	var wall := (Time.get_ticks_msec() - _wall0) / 1000.0
	var n := _frames.size()
	var res := {"bench": {"route": route_name, "speed_mps": speed, "seconds_game": snappedf(_game_t, 0.01), "seconds_wall": snappedf(wall, 0.01),
		"distance_m": snappedf(_dist, 1.0), "hour": hour, "quality_arg": _quality, "warmup_s": warmup}, "header": PerfTelemetry.header(), "frames": n}
	if n > 0:
		var sorted := _frames.duplicate()
		sorted.sort()
		var sum := 0.0
		for v in _frames:
			sum += v
		res.fps_avg = snappedf(1000.0 * n / sum, 0.1)
		res.frame_ms_avg = snappedf(sum / n, 0.01)
		res.frame_ms_p50 = snappedf(sorted[n / 2], 0.01)
		res.frame_ms_p95 = snappedf(sorted[mini(n - 1, int(n * 0.95))], 0.01)
		res.frame_ms_p99 = snappedf(sorted[mini(n - 1, int(n * 0.99))], 0.01)
		res.frame_ms_max = snappedf(sorted[n - 1], 0.01)
		res.fps_1pct_low = snappedf(1000.0 / _tail_mean(sorted, 0.01), 0.1)      # 1000 / mean of the worst 1 % of frames
		res.fps_01pct_low = snappedf(1000.0 / _tail_mean(sorted, 0.001), 0.1)
		var hist := {}
		var lo := 0.0
		var counts: Array = []
		counts.resize(BUCKETS.size() + 1)
		counts.fill(0)
		for v in _frames:
			var i := 0
			while i < BUCKETS.size() and v >= BUCKETS[i]:
				i += 1
			counts[i] += 1
		for i in counts.size():
			var label := ("<%.1f" % BUCKETS[0]) if i == 0 else ((">=%.1f" % BUCKETS[i - 1]) if i == BUCKETS.size() else ("%.1f-%.1f" % [BUCKETS[i - 1], BUCKETS[i]]))
			hist[label + " ms"] = counts[i]
		res.frame_histogram = hist
		res.frame_rows = range(n).map(func(i): return [snappedf(_frames[i], 0.1), snappedf(_cpu[i * 2], 0.1), snappedf(_cpu[i * 2 + 1], 0.1), snappedf(_handed[i], 0.1)])  # [frame, process, physics, handed over] ms
		var paced := _handed.duplicate()
		paced.sort()
		res.paced = {"p50": snappedf(paced[n / 2], 0.01), "p90": snappedf(paced[int(n * 0.9)], 0.01), "p95": snappedf(paced[int(n * 0.95)], 0.01), "p99": snappedf(paced[int(n * 0.99)], 0.01), "over_16_7": snappedf(100.0 * Array(paced).filter(func(v): return v > 16.7).size() / n, 0.1), "low_1pct": snappedf(1000.0 / _tail_mean(paced, 0.01), 0.1)}
		var h33 := 0
		var h50 := 0
		var h100 := 0
		for v in _frames:
			h33 += int(v >= 33.3)
			h50 += int(v >= 50.0)
			h100 += int(v >= 100.0)
		res.hitches_33ms = h33
		res.hitches_50ms = h50
		res.hitches_100ms = h100
	_hitches.sort_custom(func(a, b): return a.frame_ms > b.frame_ms)
	# b39: what the >= 33 ms frames spent their time on: the biggest span of each (or the telemetry's cause guess)
	var by_cause := {}
	for h in _hitches:
		var sp: Dictionary = h.spans_ms
		var top: String = h.cause
		if not sp.is_empty():
			var k = sp.keys()[sp.values().find(sp.values().max())]
			if float(sp[k]) >= float(h.frame_ms) * 0.25:
				top = "span:" + str(k)
		var e: Array = by_cause.get_or_add(top, [0, 0.0])
		e[0] += 1
		e[1] += float(h.frame_ms)
	res.hitch_causes = by_cause
	res.top_hitches = _hitches.slice(0, 20)
	var sp := {}
	var frames_run := maxi(PerfTelemetry.run_frames - _frames0, 1)
	for k in PerfTelemetry.run_span_us:
		var us: int = PerfTelemetry.run_span_us[k] - _span0.get(k, 0)
		sp[k] = {"ms_per_frame": snappedf(us / 1000.0 / frames_run, 0.001), "ms_per_second": snappedf(us / 1000.0 / maxf(wall, 0.001), 0.1)}
	res.subsystem_avg = sp
	res.timing_samples = _timing_samples
	res.render_scale_end = snappedf(get_viewport().scaling_3d_scale, 0.01)  # b39: the adaptive 3D scale where the run ended
	res.max_draw_calls = _draws_max
	res.max_primitives = _prims_max
	if _popin != null:
		var pf := FileAccess.open("user://logs/popin_%s.json" % _stamp, FileAccess.WRITE)
		if pf:
			var pr: Dictionary = _popin.result()
			if _sweep != null:
				pr.sweep = _sweep.result()
			pf.store_string(JSON.stringify(pr, "  "))
			pf.close()
			print("BENCH popin in=%d out=%d within250=%d samples=%d" % [pr.pop_in_total, pr.pop_out_total, pr.pops_within_250m, pr.samples])
	var path := "user://logs/bench_%s.json" % _stamp
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(res, "  "))
		f.close()
	var line := "BENCH done fps_avg=%s p50=%s p95=%s p99=%s fps_1pct_low=%s fps_01pct_low=%s hitches33=%s hitches50=%s hitches100=%s frames=%d file=%s" % [res.get("fps_avg"), res.get("frame_ms_p50"), res.get("frame_ms_p95"), res.get("frame_ms_p99"), res.get("fps_1pct_low"), res.get("fps_01pct_low"), res.get("hitches_33ms"), res.get("hitches_50ms"), res.get("hitches_100ms"), n, ProjectSettings.globalize_path(path)]
	print(line)
	print("BENCH paced ", JSON.stringify(res.get("paced", {})))  # the same ride as she sees it: between two pictures handed over
	PerfTelemetry.log_line(line)
	_restore()
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		get_tree().quit()
	else:
		OS.kill(OS.get_process_id())   # like main.quit_now: freeing the streamed world takes seconds

func _tail_mean(sorted: PackedFloat32Array, frac: float) -> float:
	var n := sorted.size()
	var k := maxi(1, int(ceil(n * frac)))
	var s := 0.0
	for i in range(n - k, n):
		s += sorted[i]
	return s / k
