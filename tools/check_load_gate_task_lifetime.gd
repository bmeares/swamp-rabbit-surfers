extends SceneTree
const GATE = preload("res://world/load_gate.gd")
func _initialize(): call_deferred("run")
func run():
	# Consume before any gate pump: this ordering previously left a stale ID and
	# every later status/fetch call printed Invalid Task ID and lost a load slot.
	for repeat in 4:
		var id := GATE.track(WorkerThreadPool.add_task(func(): return))
		assert(GATE._tasks.has(id))
		GATE.wait(id)
		assert(not GATE._tasks.has(id))
		GATE.pump()
		assert(GATE._busy() == 0)
	# Pump sees completion first: owner still waits exactly once and consumes it.
	var id := GATE.track(WorkerThreadPool.add_task(func(): return))
	while not WorkerThreadPool.is_task_completed(id): await process_frame
	GATE.pump()
	assert(not GATE._tasks.has(id))
	GATE.wait(id)
	GATE.pump()
	assert(GATE._busy() == 0 and GATE.room())
	print("PASS: load gate preserves slots and task IDs for owner-first and pump-first completion")
	quit()
