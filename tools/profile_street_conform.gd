extends SceneTree
func _initialize(): call_deferred("run")
func job(w,fixture,out):
	var hc: Dictionary=fixture.hc.duplicate(true)
	hc[&"miss"] = []
	var t0 := Time.get_ticks_usec()
	var res = w._walk_conform_arrays(fixture.arrays,fixture.key,{},hc)
	var conform_us := Time.get_ticks_usec()-t0
	t0 = Time.get_ticks_usec()
	w._walk_collect_scan(fixture.arrays if res == null else res)
	out.append([conform_us,Time.get_ticks_usec()-t0,hc[&"miss"].size()])
func run():
	var path := "res://../build/b52-audit/street-conform-128.var"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): path = arg.trim_prefix("--fixture=")
	var fixture = FileAccess.open(path,FileAccess.READ).get_var()
	var script := GDScript.new()
	# A replay uses captured vertex heights and a constant fallback solely for
	# timing terrain-independent work. Full smoke verifies actual terrain.
	script.source_code = 'extends "res://world/world_builder.gd"\nvar replay_heights := {}\nfunc surface_y(p: Vector2, under := false) -> float:\n\treturn float(replay_heights.get(p,0.0))\n'
	assert(script.reload()==OK)
	var w = script.new()
	w._walk_ends = fixture.walk_ends
	w.falls = fixture.falls
	w.replay_heights = fixture.hc
	for n in [1,4,7]:
		var tasks := []
		var outputs := []
		var start := Time.get_ticks_usec()
		for i in n:
			var out := []
			outputs.append(out)
			tasks.append(WorkerThreadPool.add_task(job.bind(w,fixture,out)))
		for task in tasks: WorkerThreadPool.wait_for_task_completion(task)
		print("PROFILE workers=",n," wall_ms=",(Time.get_ticks_usec()-start)/1000.0," [conform_us,scan_us,missing]=",outputs)
	w.free()
	quit()
