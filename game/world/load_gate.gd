extends RefCounted
# b33: one gate for every threaded resource load and every worker that instantiates a scene.
#
# Why (docs/CHECKPOINT-b33-deadlock.md): a threaded load of a .glb / .scn / .tres builds its materials on the worker that
# loads it. A material whose shader variant is new compiles it there, inside the renderer's shader lock, and that
# compile is split into WorkerThreadPool group tasks the lock holder then waits for. When every pool thread is running a
# load (8 on an M1 Mac or a Steam Deck), the other loads queue on that lock and no thread is left for the compile: the
# main thread blocks on the same lock next frame and the game hangs for good (Mac: 3 of 3 Forward+ boots).
#
# So no more than `cap()` loads (plus scene-instantiate tasks) are ever in flight; the rest of the pool always has free
# threads for the engine's own work. Requests over the cap wait here and are handed to ResourceLoader as slots free up
# (pumped every frame and by every status() call). The API mirrors ResourceLoader's:
#   request(path, hint, sub_threads, cache_mode)  load_threaded_request
#   status(path)                                   load_threaded_get_status (THREAD_LOAD_IN_PROGRESS while queued here)
#   fetch(path)                                    load_threaded_get (a still-queued path loads synchronously)
#   room() / track(task) / wait(task)              for WorkerThreadPool scene tasks (owners must wait through this gate)
# Main thread only (like the call sites). project.godot stays as it is (it is part of the updater ABI hash).

const STALL_S := 12.0  # nothing finished for this long while loads are in flight: drop to one load at a time

static var _q: Array[String] = []          # waiting paths, oldest first
static var _args := {}                     # path -> [type_hint, use_sub_threads, cache_mode] while queued
static var _fly := {}                      # path -> true while ResourceLoader is loading it
static var _tasks := {}                    # WorkerThreadPool task id -> true while running
static var _cap := 0
static var _hooked := false
static var _last_progress_ms := 0
static var _last_pump_ms := 0
static var _stalled := false
static var stats := {"requests": 0, "queued": 0, "max_fly": 0, "sync_fallback": 0, "stalls": 0}

static func cap() -> int:
	if _cap == 0:
		var n := int(ProjectSettings.get_setting("threading/worker_pool/max_threads", -1))
		if n <= 0:
			n = OS.get_processor_count()
		_cap = clampi(int((n - 2) / 2.0), 1, 3)  # 8 pool threads -> 3 (5 left free), 4 -> 1, 16+ -> 3
		var o := OS.get_environment("SRS_LOAD_CAP")  # diagnostics only
		if o.is_valid_int():
			_cap = maxi(1, int(o))
	return 1 if _stalled else _cap

static func _busy() -> int:
	return _fly.size() + _tasks.size()

static func _hook():
	if _hooked:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.process_frame.connect(pump)
		_hooked = true

static func request(path: String, type_hint := "", use_sub_threads := false, cache_mode := ResourceLoader.CACHE_MODE_REUSE) -> Error:
	if _fly.has(path) or _args.has(path):
		return OK
	stats.requests += 1
	_hook()
	pump()
	if _busy() < cap():
		return _start(path, type_hint, use_sub_threads, cache_mode)
	_q.append(path)
	_args[path] = [type_hint, use_sub_threads, cache_mode]
	stats.queued += 1
	return OK

static func _start(path: String, type_hint: String, use_sub_threads: bool, cache_mode: int) -> Error:
	var err := ResourceLoader.load_threaded_request(path, type_hint, use_sub_threads, cache_mode)
	if err == OK:
		if _fly.is_empty() and _tasks.is_empty():
			_last_progress_ms = Time.get_ticks_msec()
		_fly[path] = true
		stats.max_fly = maxi(stats.max_fly, _busy())
	return err

static func status(path: String) -> ResourceLoader.ThreadLoadStatus:
	if _args.has(path):
		pump()
		if _args.has(path):
			return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var st := ResourceLoader.load_threaded_get_status(path)
	if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS and _fly.has(path):
		_fly.erase(path)
		_last_progress_ms = Time.get_ticks_msec()
	return st

static func fetch(path: String) -> Resource:
	if _args.has(path):  # never dispatched: load it here, as the caller needs it now
		var a: Array = _args[path]
		_args.erase(path)
		_q.erase(path)
		stats.sync_fallback += 1
		return ResourceLoader.load(path, a[0], a[2])
	var r := ResourceLoader.load_threaded_get(path)
	if _fly.erase(path):
		_last_progress_ms = Time.get_ticks_msec()
	pump()
	return r

# A WorkerThreadPool task that instantiates a scene (it builds materials too) takes a slot like a load.
static func room() -> bool:
	pump()
	return _busy() < cap()

static func track(task_id: int) -> int:
	_hook()
	if _fly.is_empty() and _tasks.is_empty():
		_last_progress_ms = Time.get_ticks_msec()
	_tasks[task_id] = true
	stats.max_fly = maxi(stats.max_fly, _busy())
	return task_id

# wait_for_task_completion consumes the engine's task ID. Forget it before the
# owner waits, otherwise the next status/fetch pump polls a destroyed task and
# permanently keeps its load slot occupied. Completed tasks may already have
# been removed by pump(); they still need the owner's wait to release results.
static func wait(task_id: int) -> void:
	_tasks.erase(task_id)
	WorkerThreadPool.wait_for_task_completion(task_id)
	_last_progress_ms = Time.get_ticks_msec()

static func pump():
	var now := Time.get_ticks_msec()
	if now - _last_pump_ms > 2000:
		_last_progress_ms = now  # the main thread itself was busy (a long build frame): not a stalled load
	_last_pump_ms = now
	for p: String in _fly.keys():
		if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_fly.erase(p)  # done (held by ResourceLoader until fetched), failed, or fetched elsewhere
			_last_progress_ms = Time.get_ticks_msec()
	for t: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(t):
			_tasks.erase(t)  # owner later calls wait() to consume the completed engine task ID
			_last_progress_ms = Time.get_ticks_msec()
	if not _stalled and _busy() > 0 and Time.get_ticks_msec() - _last_progress_ms > STALL_S * 1000.0:
		_stalled = true  # safety net: a load that never finishes; keep at most one in flight from here on
		stats.stalls += 1
		push_warning("LOADGATE stall: %d loads / %d tasks unfinished for %.0f s; one load at a time from now on (%s)" % [
			_fly.size(), _tasks.size(), STALL_S, ", ".join(_fly.keys().map(func(p): return String(p).get_file()))])
	while not _q.is_empty() and _busy() < cap():
		var p: String = _q.pop_front()
		var a: Array = _args[p]
		_args.erase(p)
		if _start(p, a[0], a[1], a[2]) != OK:
			push_warning("LOADGATE request failed: " + p)
