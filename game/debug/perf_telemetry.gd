extends Node
# Performance telemetry (autoload "PerfTelemetry"; docs/PERF.md). Always on: a HITCH line for every frame >= 50 ms in
# user://logs/perf.log (previous run: perf.prev.log) and in godot.log. With --perf (user arg), SRS_PERF=1 or a
# user://perf_on file (checked every 2 s: `touch` / `rm` it over SSH): one PERF line per second as well.
# Subsystems time themselves with PerfTelemetry.span_begin(&"x") / span_end(&"x") or add(&"x", usec); the spans of a
# frame are listed on its HITCH line, so a freeze says which system took the time.

const HITCH_MS := 50.0
# b39 perf pass A / B switch: `-- --b39-off` runs every b39 streaming / frame-time change as it was before (bench pairs)
var b39_off: bool = "--b39-off" in preload("res://debug/user_args.gd").get_args()
# b40 DECKCPU A / B switch: `-- --deckcpu-off` runs the Deck CPU cuts as before (static world nodes out of physics
# interpolation, far traffic cars without model nodes, the cached walk-row merge in one pump item)
var deckcpu_off: bool = "--deckcpu-off" in preload("res://debug/user_args.gd").get_args()
var hitch_ms := HITCH_MS   # b39: the bench lowers it to 33.3 so 30 fps drops are broken down too
const LOG := "user://logs/perf.log"
const ENABLE_FILE := "user://perf_on"
const GLB_LOG_MS := 8.0

var enabled := false
var _android := OS.has_feature("android")
# Bench hooks (debug/bench.gd): Callables run per frame (ms, spans_ms) / hitch (Dictionary) / second (Dictionary).
var on_frame := Callable()
var on_hitch := Callable()
var on_second := Callable()
var run_span_us := {}   # name -> usec over the whole run
var run_frames := 0

var _f: FileAccess
var _t_start := 0
var _last_us := 0
var _fr := {}           # this frame's spans: name -> usec
var _t0 := {}           # open spans: name -> start usec
var _sec_span := {}     # this second's spans: name -> usec
var _ft := PackedFloat32Array()
var _sec_t := 0.0
var _slow := []         # world_builder.slow_steps drained this frame
var _world: Node
var _main: Node
var _vp: RID
var _measure := false
var _adaptive_measure := false
var _enable_poll := 0.0
var _prims_avg := 0.0
var _pipe_seen := 0
var _pipe_hitch := 0
var _draws_max := 0
var _prims_max := 0
var _process_ms := 0.0
var _physics_ms := 0.0
var _sec_process_ms := 0.0
var _sec_physics_ms := 0.0
var _phase_clock := {}
var _pipe_sync_hitch := 0
var _pipe_sample_total := 0
var _pipe_sample_specialization := 0

# Engine TIME_PROCESS / TIME_PHYSICS_PROCESS are rolling one-second maxima,
# not the frame that just stalled. Measure the script callbacks themselves.
class PhaseBoundary extends Node:
	var clock: Dictionary
	var first := false
	func _process(_dt):
		if first: clock.start = Time.get_ticks_usec()
		else:
			var now := Time.get_ticks_usec()
			clock.process_us = now - clock.get("start", now)
			clock.handed_us = now - clock.get("handed", now)  # from the last picture handed over for drawing to this one: what she sees as even or uneven
			clock.handed = now
	func _physics_process(_dt):
		if first: clock.physics_start = Time.get_ticks_usec()
		else: clock.physics_us = clock.get("physics_us", 0) + Time.get_ticks_usec() - clock.get("physics_start", Time.get_ticks_usec())

func _ready() -> void:
	process_priority = -1000   # first _process of every frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	var ua := preload("res://debug/user_args.gd").get_args()
	enabled = "--perf" in ua or "--bench" in ua or OS.get_environment("SRS_PERF") == "1"
	for a in ua:
		if a.begins_with("--bench="):
			enabled = true
	_t_start = Time.get_ticks_usec()
	_last_us = _t_start
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://logs"))
	var g := ProjectSettings.globalize_path(LOG)
	if FileAccess.file_exists(LOG):
		var prev := g.get_base_dir() + "/perf.prev.log"
		if FileAccess.file_exists(prev):
			DirAccess.remove_absolute(prev)
		DirAccess.rename_absolute(g, prev)
	_f = FileAccess.open(LOG, FileAccess.WRITE)
	_vp = get_viewport().get_viewport_rid()
	var gpu_profile := "--gpu-profile" in ua or OS.get_environment("SRS_GPU_PROFILE") == "1" or "--bench" in ua
	for arg: String in ua: gpu_profile = gpu_profile or arg.begins_with("--bench=")
	if gpu_profile and DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(_vp, true)
		_measure = true
	_log("HEADER " + header())
	for first in [true, false]:
		var boundary := PhaseBoundary.new()
		boundary.clock = _phase_clock
		boundary.first = first
		boundary.process_mode = Node.PROCESS_MODE_ALWAYS
		boundary.process_priority = -2000000 if first else 2000000
		boundary.process_physics_priority = boundary.process_priority
		add_child(boundary)
	if enabled:
		_log("PERF logging on (per-second lines)")

# --- span API (cheap enough for shipping code) ------------------------------------------------------------------------

# Auto resolution needs GPU timestamps to distinguish pixel cost from CPU stalls.
# Explicit resolutions leave capture off unless profiling was requested.
func set_adaptive_gpu_timing(active: bool) -> void:
	_adaptive_measure = active and DisplayServer.get_name() != "headless"
	RenderingServer.viewport_set_measure_render_time(_vp, _measure or _adaptive_measure)

func span_begin(n: StringName) -> void:
	_t0[n] = Time.get_ticks_usec()

func span_end(n: StringName) -> void:
	var t: int = _t0.get(n, 0)
	if t > 0:
		add(n, Time.get_ticks_usec() - t)

func add(n: StringName, usec: int) -> void:
	_fr[n] = _fr.get(n, 0) + usec

# A threaded glb load that took long to reach the main thread, or an instantiate that stalled it.
func note_glb(what: String, path: String, usec: int, kind := "instantiate") -> void:
	add(&"glb", usec)
	if usec >= int(GLB_LOG_MS * 1000.0):
		_log("GLB t=%.2f %s ms=%.1f name=%s path=%s" % [_now(), kind, usec / 1000.0, what, path])

func log_line(s: String) -> void:
	_log(s)

# --- log -------------------------------------------------------------------------------------------------------------

func _now() -> float:
	return (Time.get_ticks_usec() - _t_start) / 1e6

func _log(s: String) -> void:
	if _android and (s.begins_with("PERF t=") or s.begins_with("HEADER") or s.begins_with("CONFIG")):
		print(s)   # a release APK's user dir is unreadable: the per-second lines go to logcat too
	if _f:
		_f.store_line(s)
		_f.flush()

func header() -> String:
	var ws := DisplayServer.window_get_size()
	var tm = ProjectSettings.get_setting("rendering/driver/threads/thread_model", 1)
	var cl := " ".join(OS.get_cmdline_args())
	var thread: String = ["single-unsafe", "safe", "separate"][clampi(int(tm), 0, 2)] if tm is int else str(tm)
	if not RenderingServer.is_on_render_thread(): thread = "separate"
	if cl.contains("--render-thread"):
		thread += (" (cmdline: " + cl.substr(cl.find("--render-thread"), 24).get_slice(" ", 1) + ")")
	var quality := "?"
	var scale := get_viewport().scaling_3d_scale
	var w := _find_world()
	if w and "fx_quality" in w:
		quality = str(w.fx_quality)
	var st := "?"
	if w and "stats" in w and w.stats.has("quality"):
		st = str(w.stats.quality)
	return "engine=%s renderer=%s driver=%s gpu=\"%s\" vendor=\"%s\" api=%s thread_model=%s quality=%s (%s) res_scale=%.3f window=%dx%d vsync=%d physics_hz=%d max_fps=%d os=%s cores=%d cmdline=\"%s\"" % [
		Engine.get_version_info().string, RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(), (RenderingServer.call("get_video_adapter_api_version") if RenderingServer.has_method("get_video_adapter_api_version") else "WebGL 2"),
		thread, quality, st, scale, ws.x, ws.y, DisplayServer.window_get_vsync_mode(), Engine.physics_ticks_per_second, Engine.max_fps,
		OS.get_name(), OS.get_processor_count(), cl]

func _find_world() -> Node:
	if is_instance_valid(_world):
		return _world
	_main = get_tree().current_scene
	_world = _main.get_node_or_null("World") if _main else null
	if _world:
		_log("CONFIG t=%.2f %s" % [_now(), header()])
	return _world

# --- per frame ---------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0   # previous frame start -> this one: the spans in _fr all fall inside it
	_last_us = now
	_process_ms = _phase_clock.get("process_us", 0) / 1000.0
	_physics_ms = _phase_clock.get("physics_us", 0) / 1000.0
	_phase_clock.physics_us = 0
	_sample_pipelines()
	run_frames += 1
	var spans_ms := {}
	for k in _fr:
		var us: int = _fr[k]
		run_span_us[k] = run_span_us.get(k, 0) + us
		if enabled:
			_sec_span[k] = _sec_span.get(k, 0) + us
		if us >= 50:
			spans_ms[k] = us / 1000.0
	_fr.clear()
	var w := _find_world()
	if w and "slow_steps" in w and not w.slow_steps.is_empty():
		_slow.append_array(w.slow_steps)
		w.slow_steps.clear()
		if _slow.size() > 20:
			_slow.sort_custom(func(a, b): return a[0] > b[0])
			_slow.resize(10)
	if on_frame.is_valid():
		on_frame.call(ms, spans_ms)
	if ms >= hitch_ms:
		_hitch(ms, spans_ms)
	# Deltas belong to this frame, rather than accumulating since the last hitch.
	_pipe_hitch = _pipe_total()
	_pipe_sync_hitch = _pipe_sync_total()
	_slow.clear()
	if enabled:
		_ft.append(ms)
		_sec_process_ms += _process_ms
		_sec_physics_ms += _physics_ms
		_sec_t += ms / 1000.0
		_pipe_watch()
		if _sec_t >= 1.0:
			_second()
	_enable_poll += delta
	if _enable_poll >= 2.0:
		_enable_poll = 0.0
		var on := OS.get_environment("SRS_PERF") == "1" or "--perf" in preload("res://debug/user_args.gd").get_args() or FileAccess.file_exists(ENABLE_FILE) or "--bench" in preload("res://debug/user_args.gd").get_args()
		for a in preload("res://debug/user_args.gd").get_args():
			on = on or a.begins_with("--bench=")
		if on != enabled:
			enabled = on
			_ft.clear()
			_sec_span.clear()
			_sec_process_ms = 0.0
			_sec_physics_ms = 0.0
			_sec_t = 0.0
			_log("PERF logging %s t=%.2f" % ["on" if on else "off", _now()])

func _cam_pos() -> String:
	var cam := get_viewport().get_camera_3d()
	var p := Vector3.ZERO
	if cam:
		p = cam.global_position
	else:
		var r := get_tree().get_first_node_in_group("collide_focus")
		if r == null:
			return "none"
		p = r.global_position
	return "%d,%d" % [roundi(p.x), roundi(p.z)]

func _mon(m: Performance.Monitor) -> float:
	return Performance.get_monitor(m)

func _pipe_total() -> int:
	return _pipe_sample_total

func _sample_pipelines() -> void:
	_pipe_sample_total = 0
	for i in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		var count := int(RenderingServer.get_rendering_info(i))
		_pipe_sample_total += count
		if i == RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION: _pipe_sample_specialization = count

func _pipe_sync_total() -> int:
	# Specialization compiles in the background; its counter is not evidence of
	# a blocking shader compilation. Surface/mesh activity is still only a clue.
	return _pipe_sample_total - _pipe_sample_specialization

# Enabled mode: a shader / pipeline compile shows as a jump of the engine's compilation counters, a primitive jump as a spike.
func _pipe_watch() -> void:
	var pt := _pipe_total()
	if pt > _pipe_seen:
		if _pipe_seen > 0:
			_log("PIPELINE t=%.2f compiled=%d total=%d pos=%s" % [_now(), pt - _pipe_seen, pt, _cam_pos()])
		_pipe_seen = pt
	var prims := _mon(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_draws_max = maxi(_draws_max, int(_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_prims_max = maxi(_prims_max, int(prims))
	if _prims_avg > 0.0 and prims > _prims_avg * 1.6 and prims - _prims_avg > 300000.0:
		_log("PRIMJUMP t=%.2f prims=%d avg=%d draws=%d pos=%s" % [_now(), prims, _prims_avg, _mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _cam_pos()])
	_prims_avg = prims if _prims_avg == 0.0 else lerpf(_prims_avg, prims, 0.05)

func _fmt_spans(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return d[a] > d[b])
	var parts := PackedStringArray()
	for k in keys:
		parts.append("%s:%.1f" % [k, d[k]])
	return "{" + ",".join(parts) + "}"

func _hitch(ms: float, spans_ms: Dictionary) -> void:
	var proc := _process_ms
	var phys := _physics_ms
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_vp) if _measure or _adaptive_measure else 0.0
	var cpur := RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu() if _measure or _adaptive_measure else 0.0
	var pt := _pipe_total()
	var sync_new := _pipe_sync_total() - _pipe_sync_hitch
	var slow := PackedStringArray()
	for s in _slow:
		slow.append("%s:%.1f" % [s[1], s[0] / 1000.0])
	var sum := 0.0
	for k in spans_ms:
		sum += spans_ms[k]
	# A guess at what stalled: the GPU, script + physics (top span named), or something outside both (a pipeline / shader
	# compile, a driver or loader stall, GC, the OS).
	var cause := "other(no span, cpu, gpu match: pipeline compile / driver / IO / scheduler?)"
	if gpu >= ms * 0.7:
		cause = "gpu"
	elif cpur >= ms * 0.7:
		cause = "render_cpu"
	elif proc + phys >= ms * 0.6:
		cause = "script" + ("(" + str(spans_ms.keys()[spans_ms.values().find(spans_ms.values().max())]) + ")" if not spans_ms.is_empty() else "")
	elif sync_new > 0:
		cause = "pipeline_activity"
	var line := "HITCH t=%.2f frame_ms=%.1f process_ms=%.1f physics_ms=%.1f gpu_ms=%.1f cpu_render_ms=%.1f spans=%s span_sum_ms=%.1f slow_steps=[%s] pipe_new=%d pipe_sync_new=%d pipe_specialization_new=%d draws=%d prims=%d cause=%s pos=%s" % [
		_now(), ms, proc, phys, gpu, cpur, _fmt_spans(spans_ms), sum, ",".join(slow), pt - _pipe_hitch,
		sync_new, pt - _pipe_hitch - sync_new,
		_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _mon(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), cause, _cam_pos()]
	print(line)
	_log(line)
	if on_hitch.is_valid():
		on_hitch.call({"t": snappedf(_now(), 0.01), "frame_ms": snappedf(ms, 0.1), "process_ms": snappedf(proc, 0.1), "physics_ms": snappedf(phys, 0.1),
			"gpu_ms": snappedf(gpu, 0.1), "cpu_render_ms": snappedf(cpur, 0.1), "spans_ms": spans_ms.duplicate(), "slow_steps": _slow.duplicate(),
			"pipe_sync_new": sync_new, "pipe_specialization_new": pt - _pipe_hitch - sync_new,
			"cause": cause, "pos": _cam_pos()})

func _second() -> void:
	var n := _ft.size()
	var sorted := _ft.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in _ft:
		sum += v
	var avg := sum / maxf(n, 1)
	var p99: float = sorted[mini(n - 1, int(ceil(n * 0.99)) - 1)] if n > 0 else 0.0
	var mx: float = sorted[n - 1] if n > 0 else 0.0
	var sp := {}
	for k in _sec_span:
		sp[k] = _sec_span[k] / 1000.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_vp) if _measure or _adaptive_measure else 0.0
	var cpur := RenderingServer.viewport_get_measured_render_time_cpu(_vp) if _measure or _adaptive_measure else 0.0
	var st := ""
	var w := _find_world()
	if w and "stats" in w:
		var s: Dictionary = w.stats
		st = " tiles_built=%d tiles_queued=%d glbs_loaded=%d collider_tiles_on=%d" % [s.get("tiles_built", 0), s.get("tiles_queued", 0), s.get("glbs_loaded", 0), s.get("collider_tiles_on", 0)]
	var line := "PERF t=%.0f fps=%.1f frame_ms_avg=%.1f frame_ms_p99=%.1f frame_ms_max=%.1f process_ms=%.1f physics_ms=%.1f gpu_ms=%.1f cpu_render_ms=%.1f draws=%d prims=%d objs=%d vram_mb=%.0f nodes=%d orphans=%d mem_mb=%.0f phys_active=%d pipe_total=%d%s spans_ms=%s pos=%s" % [
		_now(), n / maxf(_sec_t, 0.001), avg, p99, mx, _sec_process_ms / maxi(1, n), _sec_physics_ms / maxi(1, n), gpu, cpur,
		_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), _mon(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), _mon(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		_mon(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _mon(Performance.OBJECT_NODE_COUNT), _mon(Performance.OBJECT_ORPHAN_NODE_COUNT),
		_mon(Performance.MEMORY_STATIC) / 1048576.0, _mon(Performance.PHYSICS_3D_ACTIVE_OBJECTS), _pipe_seen, st, _fmt_spans(sp), _cam_pos()]
	_log(line)
	if on_second.is_valid():
		on_second.call({"fps": n / maxf(_sec_t, 0.001), "avg": avg, "p99": p99, "max": mx, "draws_max": _draws_max, "prims_max": _prims_max, "gpu_ms": gpu, "cpu_render_ms": cpur, "nodes": int(_mon(Performance.OBJECT_NODE_COUNT)), "objects": int(_mon(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), "spans_ms": sp, "position": _cam_pos()})
	_ft.clear()
	_sec_span.clear()
	_sec_t = 0.0
	_sec_process_ms = 0.0
	_sec_physics_ms = 0.0
	_draws_max = 0
	_prims_max = 0
