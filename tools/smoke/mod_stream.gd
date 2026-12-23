extends RefCounted
# 30 s of real streaming: the rider is carried round a 4.7 km loop (Falls Park → Main St → Court Square → downtown →
# out west and north to McHan St → east to Cleveland Park → back) at ~160 m/s, a streaming stress; the world keeps streaming with physics, traffic, crowd,
# wildlife and the clock running. No script error (the runner counts them), frames keep coming, the rider stays
# above ground and the place round the rider finishes loading once it stops.

const ROUTE := [Vector2(-40, 49), Vector2(36, -210), Vector2(116, -326), Vector2(-108, -151), Vector2(-700, 300), Vector2(-321, 905), Vector2(400, 300), Vector2(900, -150), Vector2(-40, 49)]
const SECONDS := 30.0

class HandoffWorld extends Node3D:
	var _built := {Vector2i.ZERO: true}
	var _cur := {}
	func _cm_item(): pass
	func _tile_surface_commit(): pass
	func _trees_emit(): pass

func check_handoff(s):
	var world := HandoffWorld.new()
	var layer = load("res://world/srt_layer.gd").new(world, "main_st")
	world._cur = {"k":Vector2i.ZERO,"i":0,"items":[world._tile_surface_commit,world._trees_emit]}
	var waits: bool = not layer.tile_ready(Vector2i.ZERO)
	world._cur.items = [world._cm_item,world._trees_emit]
	waits = waits and not layer.tile_ready(Vector2i.ZERO)
	world._cur.i = 1
	var handed: bool = layer.tile_ready(Vector2i.ZERO)
	world._cur.items.append(world._cm_item)
	world._cur.i = 2
	s.check(waits and handed and layer.tile_ready(Vector2i.ZERO), "Main St stand-in yields after ground uploads and stays hidden during furniture uploads")
	layer.free()
	world.free()

func work_summary(w) -> String:
	var ranked := []
	for kind in w.stream_plan_metrics.get("work",{}):
		var row: Array=w.stream_plan_metrics.work[kind]
		ranked.append([row[0]/1000.0,kind,row[1],row[2]/1000.0])
	ranked.sort_custom(func(a,b): return a[0]>b[0])
	return str(ranked)

# Sampling must compare the physics pose with the surface at that same XZ.
# The next carried route point can already be several metres uphill on a slow frame.
static func _ground_sample(host: Node, rider: Node3D) -> Dictionary:
	var position := rider.global_position
	var xz := Vector2(position.x, position.z)
	var support: Vector3 = host.ground(xz, false, true, position.y)
	return {"xz":xz,"rider_y":position.y,"ground_y":support.y,"below":position.y < support.y - 3.0}

func run(s) -> void:
	check_handoff(s)
	var lobby_preload = load("res://party/lobby_preload.gd")
	var lobby_paths: Array = lobby_preload.landmark_paths(JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")), lobby_preload.ROUTES.start_xz("unity"))
	s.check("res://assets/v3/falls_core.glb" in lobby_paths and "res://assets/v2/landmarks/unity_park_playground.glb" in lobby_paths, "Party lobby preloads the authored landmark scenes without creating a World")
	var host: Node = s.host
	var w: Node = s.w
	var textures = w.terrain.t3d.assets if w.terrain.t3d else null
	s.check(textures == null or (textures.get_texture_count() == w.terrain.MATS.size() and range(textures.get_texture_count()).all(func(i): return textures.get_texture(i).id == i)), "Terrain keeps all authored layers in the correct order after batched publication")
	var p: Node3D = host.me()
	var ordinary := maxf(3.0 if Engine.max_fps <= 60 else 2.0, 4.0 if w._hurry_left > 0 else 0.0)
	if w.pump_budget_ms > w.STREAM_BUDGET_MS * 2.0: ordinary = w.pump_budget_ms
	w.QUIET.off = true  # the plain allowance, not the share of this one picture
	s.check(is_equal_approx(w._stream_frame_budget(0),ordinary) and not w._party_stream_ready,"Story keeps its full streaming allowance after Party policy checks")
	w.QUIET.off = false
	var street_layer = w.main_st_layer
	s.check(street_layer != null and not street_layer._segs.is_empty(), "Main St has persistent surface coverage while detailed tiles load")
	w.slow_steps.clear()
	w.stream_plan_metrics["work"]={}
	host.lifestyle.director.set_process(true)
	var total := 0.0
	for i in range(1, ROUTE.size()): total += ROUTE[i - 1].distance_to(ROUTE[i])
	var speed := total / SECONDS
	# Previous modules may leave the rider anywhere; start this route on its own supported pose.
	p.global_position = host.ground(ROUTE[0], false, true, p.global_position.y) + Vector3.UP * 0.3
	p.velocity = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	var frames := 0
	var below := 0
	var at := ROUTE[0]
	while Time.get_ticks_msec() - t0 < int(SECONDS * 1000.0):
		var d := speed * (Time.get_ticks_msec() - t0) / 1000.0
		var i := 1
		while i < ROUTE.size() - 1 and d > ROUTE[i - 1].distance_to(ROUTE[i]):
			d -= ROUTE[i - 1].distance_to(ROUTE[i])
			i += 1
		at = ROUTE[i - 1].lerp(ROUTE[i], clampf(d / maxf(ROUTE[i - 1].distance_to(ROUTE[i]), 0.01), 0.0, 1.0))
		if frames % 10 == 0:
			var sample := _ground_sample(host, p)
			if sample.below:
				below += 1
				s.note("under the ground at %s: rider y %.1f, ground %.1f" % [sample.xz, sample.rider_y, sample.ground_y])
		var g: Vector3 = host.ground(at, false, true, p.global_position.y)  # b41: the surface nearest the rider (a deck overhead is not "the ground" under the SRT)
		p.global_position = g + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		frames += 1
		await s.process_frame
	var fps := frames / SECONDS
	s.note("%.0f m in %.0f s, %d frames (%.1f fps headless)" % [total, SECONDS, frames, fps])
	s.check(frames > SECONDS * 3, "frames keep coming while streaming (%d in %.0f s)" % [frames, SECONDS])
	s.check(below == 0, "the rider never ended up under the ground (%d samples)" % below)
	s.note("ride work [total_ms,kind,calls,max_ms]: "+work_summary(w))
	w.stream_plan_metrics.work.clear()
	var t1 := Time.get_ticks_msec()
	s.note("stopping stream: pending=%d urgent=%d current=%s active_workers=%d orphan_jobs=%d" % [w.stream_pending(),w._hurry_left,w._cur.get("k",Vector2i.ZERO),w._cm_inflight(),w._cm_orphans.size()])
	# 19 s on an otherwise idle server; several parts of the release check run side by side there
	var loaded: bool = await s.until(func(): return w.ring_progress(at, 100.0, false) >= 1.0, 32.0)
	s.note("settling work [total_ms,kind,calls,max_ms]: "+work_summary(w))
	if not loaded:
		var current: Dictionary = w.get("_cur")
		s.note("unfinished stream: queued=%d, current=%s, item=%d/%d, urgent=%d" % [w.get("_queue").size(), current.get("k", Vector2i.ZERO), current.get("i", 0), current.get("items", []).size(), w.get("_hurry_left")])
		var items: Array = current.get("items", [])
		var index: int = current.get("i",0)
		if index<items.size(): s.note("waiting item: %s args=%s" % [items[index].get_method(),items[index].get_bound_arguments()])
		for job_id in w._cm_jobs:
			var job: Dictionary=w._cm_jobs[job_id]
			# Keep the real stalled mesh/height data outside user:// for a fast replay.
			if job.get("stage",0) == 1 and job.get("out",[]).size() > 0:
				var capture_dir := ProjectSettings.globalize_path("res://../build/b52-audit")
				DirAccess.make_dir_recursive_absolute(capture_dir)
				var capture := FileAccess.open(capture_dir + "/street-conform-%s.var" % job_id, FileAccess.WRITE)
				if capture:
					var captured_heights: Dictionary = job.hc.duplicate()
					captured_heights[&"miss"] = []  # the running worker owns its mutable missing list
					capture.store_var({"key":job.key,"arrays":job.out[0],"hc":captured_heights,"falls_clip":w._falls_sidewalk_clip,"walk_ends":w._walk_ends,"falls":w.falls})
			s.note("commit job %s key=%s stage=%s task_done=%s out=%d reruns=%s" % [job_id,job.get("key",""),job.get("stage",-1),job.get("task",-1)<0 or WorkerThreadPool.is_task_completed(job.task),job.get("out",[]).size(),job.get("reruns",-1)])
			s.note("commit profile="+str(job.get("profile",[])))
			if job.get("out",[]).size()>0 and job.out[0] is Array:
				s.note("commit vertices=%d missing_heights=%d" % [job.out[0][Mesh.ARRAY_VERTEX].size(),job.get("hc",{}).get(&"miss",[]).size()])
		if w._cm_jobs.is_empty():
			# A tile can still be emitting when the deadline expires. Capture its
			# largest street buffer too, rather than requiring a pending worker.
			var largest_key := ""
			var largest_arrays := []
			for key in w.sts:
				var entry: Array = w.sts[key]
				if entry[4] != current.get("k",Vector2i.ZERO) or not str(entry[3]).begins_with("streets"): continue
				entry[0].generate_normals()
				var arrays: Array = entry[0].commit_to_arrays()
				if largest_arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX].size() > largest_arrays[Mesh.ARRAY_VERTEX].size():
					largest_key = key
					largest_arrays = arrays
			if not largest_arrays.is_empty():
				var hc := {&"miss":[]}
				for point in w._walk_conform_need(largest_arrays): hc[point] = w.surface_y(point)
				var capture_dir := ProjectSettings.globalize_path("res://../build/b52-audit")
				DirAccess.make_dir_recursive_absolute(capture_dir)
				var capture := FileAccess.open(capture_dir+"/street-conform-emitting.var",FileAccess.WRITE)
				if capture: capture.store_var({"key":largest_key,"arrays":largest_arrays,"hc":hc,"falls_clip":w._falls_sidewalk_clip,"walk_ends":w._walk_ends,"falls":w.falls})
		w.slow_steps.sort_custom(func(a,b): return a[0]>b[0])
		s.note("commit orphan profiles="+str(w._cm_orphans.map(func(j): return [j.get("key",""),j.get("profile",[])])))
		s.note("slowest stream steps (us): "+str(w.slow_steps.slice(0,12)))
	s.check(loaded, "the place round the rider finishes loading after the ride (%.0f %%, %.1f s)" % [100.0 * w.ring_progress(at, 100.0, false), (Time.get_ticks_msec() - t1) / 1000.0])
	# What lies behind her must not pile up either: it stays in memory until it is taken apart. A trip across town leaves
	# some 20,000 parts; at the city's own pace alone they took over a minute, and the next trip added to them.
	for i in 120:
		var body := StaticBody3D.new()
		for j in 170: body.add_child(CollisionShape3D.new())
		w._zombies.append([body, body.get_children(), 0])
	var t2 := Time.get_ticks_msec()
	var cleared: bool = await s.until(func(): return w._zombies.is_empty(), 12.0)
	s.check(cleared, "what a trip across town leaves behind is cleared away within 12 s (%.1f s, %d blocks still wait)" % [(Time.get_ticks_msec() - t2) / 1000.0, w._zombies.size()])
	host.lifestyle.director.set_process(false)
