# Rendered stills of the real game (main.tscn, its world build, Env, Weather, Crowd, the player's camera) at
# fixed poses, time and season. Needs a GPU (the Mac Mini): headless has no renderer.
# Run from game/: Godot --path . --rendering-driver metal --fullscreen -s ../tools/render_stills.gd
#   (--fullscreen: a 1920x1080 screen gives true 1920x1080; a window is clamped by the menu bar)
#   [-- --out=/abs/dir] [--only=name,name]   (default out: ../build/renders)
# Poses: the first-launch loading screen, the title screen and its vista (fall 18:30), Falls Park from the east lawn, the Swamp Rabbit Trail
# near Furman and at its densest tree cover (summer morning), the Reedy at Unity Park (spring), Main St at
# night and midday (and a junction from above), a painted mile code on the trail, the Hyatt, Sirrine (a football
# Friday) and Hampton Station at night, snow on the trail by the Swamp Rabbit Cafe (winter), a Paris Mountain
# overlook at golden hour, the downtown trolley.
extends SceneTree

const SETTLE_S := 5.0   # real seconds per pose: LOD, shadows, Terrain3D clipmap and auto exposure settle
var main: Node
var w: Node3D
var p: Node3D
var cam: Camera3D
var out := ProjectSettings.globalize_path("res://").path_join("../build/renders").simplify_path()
var only := []
var hide_ui := false  # true after the title_screen shot (that one is the untouched title as players see it)
var follow := Callable()  # per-frame camera update (the moving trolley)
var benchmark_output_size := Vector2i.ZERO
var spike_trace := false
var wait_for_city := false
var clear_foreground := false
var city_radius := 350.0

func frames(n: int):
	for i in n:
		await process_frame

# A long jump can finish the time-based settle while only the coarse city is
# visible. For reference captures, check the same local ring as Continue,
# then finish the nearby shopfronts, independent of GPU and disk speed.
func prepare_look(eye: Vector3, target: Vector3) -> bool:
	var mid := eye.lerp(target, 0.5)
	var center := Vector2(mid.x, mid.z)
	var radius := clampf(eye.distance_to(target) * .5 + 40., 105., 200.)
	# Long road approaches need the distant blocks as well as the subject.
	# Never request tiles beyond the selected quality tier's stream radius.
	radius = minf(w.tier.stream, maxf(radius, city_radius))
	var was_disabled := root.disable_3d
	var budget: float = w.pump_budget_ms
	root.disable_3d = true
	# main also streams around the player each frame. Keep both requests
	# on the same tile and on the same side of every visibility threshold.
	var anchor := Vector3(center.x, g(center).y + .1, center.y)
	p.global_position = anchor
	p.reset_physics_interpolation()
	w.pump_budget_ms = 300.
	var deadline := Time.get_ticks_msec() + 240000
	var ready := false
	for i in 4800:
		# A parked rider can still be nudged aside by the world. Even a
		# two-metre drift can leave a distant building outside the load radius.
		p.global_position = anchor
		w.stream_focus = center
		w.set_detail_bubble(center, 150.)
		w.terrain.stream(center)
		w.stream([center])
		if i == 90:
			w._stream_glbs([center])
		await process_frame
		if i > 1 and w.ring_progress(center, radius, true) >= .999:
			ready = true
			break
		if Time.get_ticks_msec() > deadline: break
	if ready:
		w.set_detail_bubble(center, 150.)
		w._dt_fill(-1.)
		w._dt_stream([center], true)
		w._detail_mm_update(true)
		if w.terrain.get("_web"): w.terrain._web.stream_now(center)
	else:
		push_warning("Capture at %s still loading after %d frames (ground %.3f, scenery %.3f)" % [
			center, Engine.get_process_frames(), w.ring_progress(center, radius, false), w.ring_progress(center, radius, true)])
	w.pump_budget_ms = budget
	root.disable_3d = was_disabled
	return ready

func settle(secs := SETTLE_S):
	var t := Time.get_ticks_msec() + secs * 1000.0
	var n := 0
	while Time.get_ticks_msec() < t or n < 30:
		if follow.is_valid():
			follow.call()
		await process_frame
		n += 1
	# perf round: then until the world round the pose has streamed in (tiles queued for the per-frame budget, glbs
	# loading on threads), at most 25 s more: the pose is measured as a player standing there sees it, not the first
	# seconds after a teleport (those are the frame proxy's and the hitch list's business)
	var wb: Node = main.get_node_or_null("World") if main else null
	var t2 := Time.get_ticks_msec() + 25000
	while wb and wb.has_method("stream_pending") and (wb.stream_pending() > 0 or not wb._glb_req.is_empty() or not wb._save_q.is_empty() or not wb._dt_fill_q.is_empty() or (wb.terrain and wb.terrain.aerial_pending() > 0) or not wb._bc_late.is_empty()) and Time.get_ticks_msec() < t2:
		if follow.is_valid():
			follow.call()
		await process_frame
	if wb and wb.has_method("stream_pending"):
		print("RENDER settled: %d tiles still queued, %d glbs loading, %d tile cache saves, %d downtown fills" % [wb.stream_pending(), wb._glb_req.size(), wb._save_q.size(), wb._dt_fill_q.size()])

var hidden := {}  # CanvasLayer -> true: the layers _pre_draw hid (shown again when hide_ui goes false)
func _pre_draw():  # hide every HUD/menu layer right before the frame draws (main._process re-shows the HUD)
	if hide_ui:
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				hidden[c] = true
				c.visible = false
	else:
		for c in hidden:
			if is_instance_valid(c):
				c.visible = true
		hidden.clear()

# For survey pairs, keep a passing cyclist or floating collectible out of
# the lens. Do this after simulation has updated visibility for this frame.
func survey_shot(name: String):
	await RenderingServer.frame_pre_draw
	var hidden: Array[Node3D] = []
	var finds := main.get_node_or_null("ExploreSecrets/TrailFinds") as Node3D
	if finds != null and finds.visible:
		hidden.append(finds)
	var crowd := root.get_node_or_null("Crowd")
	if crowd:
		for a in crowd.agents:
			var body := a.node as Node3D
			if is_instance_valid(body) and body.is_visible_in_tree() and body.global_position.distance_squared_to(cam.global_position) < 9.:
				hidden.append(body)
	for obj in hidden:
		obj.hide()
	await RenderingServer.frame_post_draw
	shot(name)
	for obj in hidden:
		if is_instance_valid(obj):
			obj.show()

func shot(name: String):
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("RENDER %s %s -> %s" % [name, img.get_size(), out.path_join(name + ".png")])

# Frame time at each pose (perf budget, DESIGN.md: 60 fps at 1080p on the M1, both renderers): after the settle, 120
# frames of real delta; per frame the main thread's process and physics time (marker nodes at the lowest / highest
# priority, so every node's _process / _physics_process lies between them), the viewport's measured render CPU / GPU
# time (RenderingServer.viewport_set_measure_render_time), draw calls and primitives of the last frame. One POSE line
# each and <out>/frametimes.json (rewritten after every pose, so a killed run keeps what it measured).
# Note: Performance.TIME_PROCESS / TIME_PHYSICS_PROCESS are the MAX over the last second (Godot main.cpp), not a
# frame's time: `cpu_ms` of the earlier rounds summed those maxima (hitches), `proc_ms` / `phys_ms` here are means.
var frametimes := {}
# Continue profile (pack round, Ultra on 8 GB): frame count, worst frames and a 5 s trace of streaming + memory
var _cont_on := false
var _cont_stats := {}
func _cont_sample(tc: int):
	var n := 0
	var worst: Array = []
	var last := Time.get_ticks_usec()
	var next_print := tc + 5000
	while _cont_on:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		n += 1
		worst.append(snappedf(ms, 0.1))
		if Time.get_ticks_msec() >= next_print:
			next_print += 5000
			var wd: Node = root.get_node_or_null("Main/World")
			print("CONT t=%.1f s frames=%d last_ms=%.0f pending=%s rss=%d MB vram=%d MB" % [(Time.get_ticks_msec() - tc) / 1000.0, n, ms,
				wd.stream_pending() if wd and wd.has_method("stream_pending") else -1, OS.get_static_memory_usage() / 1048576,
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	worst.sort()
	_cont_stats = {"frames": n, "p50_ms": worst[worst.size() / 2] if worst.size() else 0.0, "worst_ms": worst.slice(maxi(0, worst.size() - 8))}
	print("CONT done frames=%d p50=%s worst=%s" % [n, _cont_stats.p50_ms, _cont_stats.worst_ms])
var _mk := {}  # marker -> ticks (usec) of this frame
class Mark extends Node:
	var tag := ""
	var sink: Dictionary
	func _process(_d): sink[tag] = Time.get_ticks_usec()
	func _physics_process(_d):
		sink[tag + "_p"] = Time.get_ticks_usec()
		if tag == "b":  # physics end: accumulate this frame's physics time (0..n steps per frame)
			sink["phys"] = sink.get("phys", 0) + (sink["b_p"] - sink.get("a_p", sink["b_p"]))
func _markers():
	for tg in ["a", "b"]:
		var m := Mark.new()
		m.tag = tg
		m.sink = _mk
		m.name = "PerfMark_" + tg
		m.process_priority = -1000000 if tg == "a" else 1000000
		m.process_physics_priority = -1000000 if tg == "a" else 1000000
		m.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child.call_deferred(m)

func _mean(a: Array) -> float:
	return a.reduce(func(x, v): return x + v, 0.0) / maxf(1.0, a.size())

func _pct(a: Array, q: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[mini(s.size() - 1, int(s.size() * q))] if s.size() else 0.0

func sample(frames_n := 120) -> Dictionary:
	_apply_scale()
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var dts := []
	var proc := []
	var phys := []
	var rcpu := []
	var rgpu := []
	var monitor_process := []
	var monitor_physics := []
	var physics_steps := []
	var spikes := []
	var last := Time.get_ticks_usec()
	var last_physics_frame := Engine.get_physics_frames()
	for i in frames_n:
		if follow.is_valid():
			follow.call()
		_mk["phys"] = 0
		await process_frame
		var now := Time.get_ticks_usec()
		var frame_ms := (now - last) / 1000.0
		var physics_frame := Engine.get_physics_frames()
		var steps := physics_frame - last_physics_frame
		last_physics_frame = physics_frame
		physics_steps.append(steps)
		dts.append(frame_ms)
		last = now
		proc.append(maxf(0.0, (_mk.get("b", 0) - _mk.get("a", 0)) / 1000.0))
		phys.append(_mk.get("phys", 0) / 1000.0)
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
		rgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		monitor_process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		monitor_physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if spike_trace and frame_ms > 33.0:
			var wb: Node = main.get_node_or_null("World") if main else null
			spikes.append({"frame":i,"ms":snappedf(frame_ms,0.01),
				"physics_steps":steps,
				"proc_ms":snappedf(proc[-1],0.01),"phys_ms":snappedf(phys[-1],0.01),
				"render_cpu_ms":snappedf(rcpu[-1],0.01),"gpu_ms":snappedf(rgpu[-1],0.01),
				"tiles_pending":wb.stream_pending() if wb and wb.has_method("stream_pending") else -1,
				"glbs_loading":wb._glb_req.size() if wb else -1,
				"tile_cache_saves":wb._save_q.size() if wb else -1,
				"downtown_fills":wb._dt_fill_q.size() if wb else -1,
				"collider_late":wb._bc_late.size() if wb else -1,
				"slow_steps":wb.slow_steps.slice(maxi(0,wb.slow_steps.size()-5)) if wb else []})
	var avg := _mean(dts)
	# On macOS with canvas stretch, ViewportTexture's reported width can be
	# scaled a second time. Read the presented image after timing has finished.
	var output_size := root.get_texture().get_image().get_size()
	return {"fps": snappedf(1000.0 / avg, 0.1), "avg_ms": snappedf(avg, 0.01), "p95_ms": snappedf(_pct(dts, 0.95), 0.01),
		"max_ms": snappedf(_pct(dts, 1.0), 0.01), "proc_ms": snappedf(_mean(proc), 0.01), "proc_max_ms": snappedf(_pct(proc, 1.0), 0.01),
		"phys_ms": snappedf(_mean(phys), 0.01), "phys_max_ms": snappedf(_pct(phys, 1.0), 0.01),
		"render_cpu_ms": snappedf(_mean(rcpu), 0.01), "gpu_ms": snappedf(_mean(rgpu), 0.01),
		"monitor_process_ms": snappedf(_mean(monitor_process), 0.01), "monitor_physics_ms": snappedf(_mean(monitor_physics), 0.01),
		"physics_steps_per_frame": snappedf(_mean(physics_steps), 0.01),
		"physics_steps_max": _pct(physics_steps, 1.0),
		"physics_steps_total": physics_steps.reduce(func(sum, steps): return sum + steps, 0),
		"visible_primitives": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_primitives": RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"quality": main.ENV.load_quality() if main else "", "renderer": RenderingServer.get_current_rendering_method(),
		"output_px": [output_size.x, output_size.y],
		"internal_px": [roundi(output_size.x * root.scaling_3d_scale), roundi(output_size.y * root.scaling_3d_scale)],
		"static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
		"video_memory_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"size": str(root.get_viewport().get_visible_rect().size), "spikes_over_33ms":spikes}

func _save_json():
	var f := FileAccess.open(out.path_join("frametimes.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(frametimes, "\t"))

func measure(name: String):
	var e := await sample()
	frametimes[name] = e
	print("POSE %s fps=%.1f p95_ms=%.2f max_ms=%.2f proc_ms=%.2f phys_ms=%.2f render_cpu_ms=%.2f gpu_ms=%.2f draw_calls=%d objects=%d primitives=%d quality=%s" % [
		name, e.fps, e.p95_ms, e.max_ms, e.proc_ms, e.phys_ms, e.render_cpu_ms, e.gpu_ms, e.draw_calls, e.objects, e.primitives, e.quality])
	_save_json()
	var wb: Node = main.get_node_or_null("World") if main else null
	if wb and "slow_steps" in wb and not wb.slow_steps.is_empty():
		wb.slow_steps.sort_custom(func(a, b): return a[0] > b[0])
		print("SLOW %s %s" % [name, wb.slow_steps.slice(0, 8).map(func(e): return "%s %.1f ms" % [e[1], e[0] / 1000.0])])
		wb.slow_steps.clear()
	if name in ablate:
		await _ablate(name)

# WP9: time real frames while a scripted gesture changes the full-screen map.
# The preceding map operation is paired with the following frame interval, so
# a >33 ms frame can be traced to view/label work or a redraw spike.
var map_interactions := {}
func _map_trace(name: String, duration_s: float, action: Callable):
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var start := Time.get_ticks_usec()
	var last := start
	var previous_op_ms := 0.0
	var frame_ms := []
	var op_ms := []
	var hitches := []
	while Time.get_ticks_usec() - start < duration_s * 1000000.0:
		await process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - last) / 1000.0
		last = now
		frame_ms.append(delta)
		op_ms.append(previous_op_ms)
		if delta > 33.0:
			hitches.append({"frame": frame_ms.size(), "elapsed_s": snappedf((now - start) / 1000000.0, 0.01),
			"frame_ms": snappedf(delta, 0.01), "preceding_map_op_ms": snappedf(previous_op_ms, 0.01),
			"render_cpu_ms": snappedf(RenderingServer.viewport_get_measured_render_time_cpu(vp), 0.01),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))})
		var t0 := Time.get_ticks_usec()
		action.call((now - start) / 1000000.0)
		previous_op_ms = (Time.get_ticks_usec() - t0) / 1000.0
	var result := {"frames": frame_ms.size(), "duration_s": snappedf((last - start) / 1000000.0, 0.01),
		"avg_ms": snappedf(_mean(frame_ms), 0.01), "p95_ms": snappedf(_pct(frame_ms, 0.95), 0.01),
		"max_ms": snappedf(_pct(frame_ms, 1.0), 0.01), "max_map_op_ms": snappedf(_pct(op_ms, 1.0), 0.01),
		"over_33_ms": hitches, "end_draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"end_primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}
	map_interactions[name] = result
	var f := FileAccess.open(out.path_join("map_interactions.json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(map_interactions, "\t"))
	print("MAP_INTERACTION %s frames=%d avg=%.2f p95=%.2f max=%.2f max_op=%.2f hitches=%d draw=%d" % [
		name, result.frames, result.avg_ms, result.p95_ms, result.max_ms, result.max_map_op_ms, hitches.size(), result.end_draw_calls])

# --ablate=pose,pose: after the pose's measurement, one feature at a time is switched off (then restored) and the pose
# measured again for 60 frames: attributes the frame to GPU effects, shadows, content classes and script systems.
var ablate := []
var ablate_tags := []  # optional --ablate-tags keeps an M1 breakdown to the requested effects
var ablate_paired := false  # bracket each active sample with unchanged controls to catch time drift
var exclusive := false
var scale3d := 1.0
var target_h := 0.0
var uncapped := false
var tile_inventory := false

func _tile_class(n: String) -> String:
	if n.begins_with("nature_") or n.begins_with("litter"):
		return "trees"
	if n.begins_with("buildings_") or n.begins_with("storefront") or n.begins_with("house") or n.begins_with("kit_"):
		return "buildings"
	if n.begins_with("streets_") or n.begins_with("trail_") or n.begins_with("shoulder_") or n.begins_with("marks"):
		return "roads_trails"
	if n.begins_with("props_") or n.begins_with("prop_") or n.begins_with("lamp") or n.begins_with("fence"):
		return "props"
	return "other"

func _tile_inventory(name: String):
	var world: Node = w if w else main.get_node("World")
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var here := Vector2(camera.global_position.x, camera.global_position.z)
	var rows := []
	for key in world.tiles.keys():
		var center := Vector2(key) * 256.0 + Vector2.ONE * 128.0
		if center.distance_to(here) > 700.0:
			continue
		var tile: Node3D = world.tiles[key]
		await frames(2)
		var before: Dictionary = await sample(6)
		tile.visible = false
		await frames(3)
		var hidden: Dictionary = await sample(6)
		tile.visible = true
		rows.append({"tile": str(key), "distance_m": roundi(center.distance_to(here)),
			"visible_primitives": int(before.visible_primitives) - int(hidden.visible_primitives),
			"shadow_primitives": int(before.shadow_primitives) - int(hidden.shadow_primitives),
			"draw_calls": int(before.draw_calls) - int(hidden.draw_calls), "key": key})
	rows.sort_custom(func(a, b): return a.visible_primitives > b.visible_primitives)
	var top := []
	for row in rows.slice(0, 5):
		var tile: Node3D = world.tiles[row.key]
		var classes := {}
		for node in tile.get_children():
			if node is GeometryInstance3D and node.visible:
				classes.get_or_add(_tile_class(String(node.name)), []).append(node)
		var split := {}
		for cls in classes:
			await frames(2)
			var before: Dictionary = await sample(6)
			for node in classes[cls]: node.visible = false
			await frames(3)
			var hidden: Dictionary = await sample(6)
			for node in classes[cls]: node.visible = true
			split[cls] = {"nodes": classes[cls].size(),
				"visible_primitives": int(before.visible_primitives) - int(hidden.visible_primitives),
				"shadow_primitives": int(before.shadow_primitives) - int(hidden.shadow_primitives),
				"draw_calls": int(before.draw_calls) - int(hidden.draw_calls)}
		top.append({"tile": row.tile, "visible_primitives": row.visible_primitives,
			"shadow_primitives": row.shadow_primitives, "draw_calls": row.draw_calls, "classes": split})
	frametimes[name + "_tile_inventory"] = {"scanned_tiles": rows.size(), "top_five": top,
		"all": rows.map(func(row): return {"tile": row.tile, "distance_m": row.distance_m,
			"visible_primitives": row.visible_primitives, "shadow_primitives": row.shadow_primitives,
			"draw_calls": row.draw_calls})}
	_save_json()
	print("TILE_INVENTORY %s scanned=%d top=%s" % [name, rows.size(), JSON.stringify(top)])
func _apply_scale():  # after env.apply (Settings / probe) and before each measure
	if scale3d != 1.0 and main and main.env:
		var vp := root.get_viewport()
		var q: String = main.env.quality
		var tier_k: float = main.ENV.scale_3d(q, RenderingServer.get_current_rendering_method(), 720.0 * scale3d)  # as at the emulated output
		var k: float = tier_k * float(vp.get_meta("abl_k", 1.0))
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if k < 1.0 or vp.get_meta("abl_fsr", false) else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = scale3d * k
var vista_try := []
var looks := []
func _hide_suffix(w3: Node, suffix: String, on: bool):  # nature MultiMeshes whose name (before _x_y) ends with suffix
	for t in w3.tiles.values():
		for g in t.get_children():
			if g is MultiMeshInstance3D and String(g.name).rsplit("_", true, 2)[0].ends_with(suffix):
				if on: g.set_meta("abl_vis", g.visible); g.visible = false
				else: g.visible = g.get_meta("abl_vis", true)

var _tree_shadow_keep := {}
func _lod0_shadow(w3: Node, cast: bool):
	for t in w3.tiles.values():
		for g in t.get_children():
			var nm := String(g.name).rsplit("_", true, 2)[0]
			if g is MultiMeshInstance3D and nm.begins_with("nature_") and (nm.ends_with("_young") or nm.ends_with("_medium") or nm.ends_with("_mature")):
				if not cast:
					_tree_shadow_keep[g] = g.cast_shadow
					g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				elif _tree_shadow_keep.has(g):
					g.cast_shadow = _tree_shadow_keep[g]
	if cast:
		_tree_shadow_keep.clear()

var _win_keep := {}
func _windows(w3: Node, off: bool):  # the night window overlay pass on buildings and kits
	for g in w3.find_children("*", "GeometryInstance3D", true, false):
		if off and g.material_overlay != null:
			_win_keep[g] = g.material_overlay
			g.material_overlay = null
		elif not off and _win_keep.has(g):
			g.material_overlay = _win_keep[g]
	if not off:
		_win_keep.clear()

var _lit := []
func _lights(off: bool):  # every omni / spot light (lamp pools, hero lights): their clustered cost
	if off:
		_lit = root.find_children("*", "Light3D", true, false).filter(func(l): return l.visible and not l is DirectionalLight3D)
		print("ABLATE lights visible: %d" % _lit.size())
	for l in _lit:
		l.visible = not off

func _terrain_light(w3: Node, on: bool):  # Terrain3D's extras/shaders/lightweight.gdshader as the material's override
	var t3d = w3.terrain.t3d
	if t3d == null:
		return
	if on:
		t3d.material.shader_override = load("res://addons/terrain_3d/extras/shaders/lightweight.gdshader")
	t3d.material.enable_shader_override(on)

var _full_keep := {}
func _full_at(w3: Node, m: float):  # the LOD0 / LOD1 tree switch at m (-1: back)
	for t in w3.tiles.values():
		for g in t.get_children():
			if not g is MultiMeshInstance3D:
				continue
			var nm := String(g.name).rsplit("_", true, 2)[0]
			if not nm.begins_with("nature_"):
				continue
			var lod0 := nm.ends_with("_young") or nm.ends_with("_medium") or nm.ends_with("_mature") or nm.ends_with("_shadow")
			var mid := nm.ends_with("_mid")
			if m < 0.0:
				if _full_keep.has(g):
					g.visibility_range_begin = _full_keep[g][0]
					g.visibility_range_end = _full_keep[g][1]
				continue
			_full_keep[g] = [g.visibility_range_begin, g.visibility_range_end]
			if lod0:
				g.visibility_range_end = m
			elif mid:
				g.visibility_range_begin = m

var _detile_keep := {}
func _detile(w3: Node, on: bool):
	var t3d = w3.terrain.t3d
	if t3d == null or t3d.assets == null:
		return
	for i in 6:
		var ta = t3d.assets.get_texture(i)
		if ta == null:
			continue
		if not on:
			_detile_keep[i] = [ta.detiling_rotation, ta.detiling_shift]
			ta.detiling_rotation = 0.0
			ta.detiling_shift = 0.0
		elif _detile_keep.has(i):
			ta.detiling_rotation = _detile_keep[i][0]
			ta.detiling_shift = _detile_keep[i][1]

func _hide_lod0(w3: Node, on: bool):  # the LOD0 tree tier (nature_<id>, nature_f_<id>)
	for t in w3.tiles.values():
		for g in t.get_children():
			var nm := String(g.name).rsplit("_", true, 2)[0]
			if g is MultiMeshInstance3D and nm.begins_with("nature_") and (nm.ends_with("_young") or nm.ends_with("_medium") or nm.ends_with("_mature")):
				if on: g.set_meta("abl_vis", g.visible); g.visible = false
				else: g.visible = g.get_meta("abl_vis", true)

var _opaque_card_mats := {}
func _opaque_cards(w3: Node, on: bool):
	for t in w3.tiles.values():
		for g in t.get_children():
			if not g is MultiMeshInstance3D or not String(g.name).contains("_card_") or g.multimesh == null or g.multimesh.mesh == null:
				continue
			var mat: Material = g.multimesh.mesh.surface_get_material(0)
			if mat is BaseMaterial3D:
				if on and not _opaque_card_mats.has(mat):
					_opaque_card_mats[mat] = mat.transparency
					mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				elif not on and _opaque_card_mats.has(mat):
					mat.transparency = _opaque_card_mats[mat]
	if not on:
		_opaque_card_mats.clear()

var _building_shader_keep := {}
func _simple_buildings(w3: Node, on: bool):
	if not on:
		for g in _building_shader_keep:
			if is_instance_valid(g):
				g.material_override = _building_shader_keep[g]
		_building_shader_keep.clear()
		return
	var flat := StandardMaterial3D.new()
	flat.vertex_color_use_as_albedo = true
	for g in w3.find_children("*", "GeometryInstance3D", true, false):
		if g.material_override is ShaderMaterial and (g.material_override as ShaderMaterial).shader.resource_path.ends_with("building.gdshader"):
			_building_shader_keep[g] = g.material_override
			g.material_override = flat

func _ablate(name: String):
	var env: Environment = main.env.world_env.environment
	var sun: DirectionalLight3D = main.env.sun
	var w3 := w if w else main.get_node("World")
	var hide_kind := func(prefixes: Array, on: bool):
		for t in w3.tiles.values():
			for g in t.get_children():
				if g is GeometryInstance3D and prefixes.any(func(pf): return g.name.begins_with(pf)):
					if on: g.set_meta("abl_vis", g.visible); g.visible = false
					else: g.visible = g.get_meta("abl_vis", true)
	var sys := ["Crowd", "Wildlife", "Interact", "Audio", "Events", "Weather", "Net"]
	var sys_nodes := func(nm: String) -> Array:
		var out := []
		for n in [root.get_node_or_null(nm), main.get_node_or_null(nm)]:
			if n: out.append(n)
		if nm == "World": out = [w3]
		if nm == "Content" and main.content: out = [main.content]
		if nm == "Terrain" : out = [w3.terrain]
		return out
	var toggles := [
		["no_sdfgi", func(on): env.sdfgi_enabled = not on if on else env.get_meta("abl_sdfgi", env.sdfgi_enabled)],
		["no_ssr", func(on): env.ssr_enabled = not on if on else env.get_meta("abl_ssr", env.ssr_enabled)],
		["no_volfog", func(on): env.volumetric_fog_enabled = not on if on else env.get_meta("abl_vf", env.volumetric_fog_enabled)],
		["no_ssao", func(on): env.ssao_enabled = not on if on else env.get_meta("abl_ssao", env.ssao_enabled)],
		["no_glow", func(on): env.glow_enabled = not on if on else env.get_meta("abl_glow", env.glow_enabled)],
		["shadow_ortho", func(on): sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if on else sun.get_meta("abl_sm", sun.directional_shadow_mode)],
		["no_fxaa", func(on): root.get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if on else root.get_viewport().get_meta("abl_aa", root.get_viewport().screen_space_aa)],
		["lod_px8", func(on): root.get_viewport().mesh_lod_threshold = 8.0 if on else root.get_viewport().get_meta("abl_lod", 4.0)],
		["no_terrain_vis", func(on): if w3.terrain.t3d: w3.terrain.t3d.visible = not on],
		["no_north_vista", func(on):
			var vista: Node3D = w3.terrain.get_node_or_null("NorthVista")
			if vista: vista.visible = not on],
		["no_downtown_model", func(on): if w3.dt_root: w3.dt_root.visible = not on],
		["no_falls_scene", func(on):
			for n in w3.get_children():
				if n is FallsDistrict: n.visible = not on],
		["no_tile_geometry", func(on):
			for t in w3.tiles.values():
				if t is Node3D: t.visible = not on],
		["no_content_geometry", func(on):
			if main.content:
				for g in main.content.find_children("*", "GeometryInstance3D", true, false):
					if on: g.set_meta("abl_vis", g.visible); g.visible = false
					else: g.visible = g.get_meta("abl_vis", true)],
		["no_cards", func(on): _hide_suffix(w3, "_card", on)],
		["opaque_cards", func(on): _opaque_cards(w3, on)],
		["no_trees_lod0", func(on): _hide_lod0(w3, on)],
		["lod0_no_shadow", func(on): _lod0_shadow(w3, not on)],
		["terrain_no_detile", func(on): _detile(w3, not on)],
		["terrain_light", func(on): _terrain_light(w3, on)],
		["no_lights", func(on): _lights(on)],
		["no_fog", func(on): env.fog_enabled = false if on else env.get_meta("abl_fog", env.fog_enabled)],
		["no_adjust", func(on): env.adjustment_enabled = not on],
		["half_res", func(on):
			root.get_viewport().set_meta("abl_k", 0.5 if on else 1.0)
			if scale3d == 1.0: root.get_viewport().scaling_3d_scale = 0.5 if on else 1.0],
		["no_windows", func(on): _windows(w3, on)],
		["trees_full30", func(on): _full_at(w3, 30.0 if on else -1.0)],
		["fsr_075", func(on):
			root.get_viewport().set_meta("abl_fsr", on)
			root.get_viewport().set_meta("abl_k", 0.75 if on else 1.0)
			if scale3d == 1.0:
				root.get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on else Viewport.SCALING_3D_MODE_BILINEAR
				root.get_viewport().scaling_3d_scale = 0.75 if on else 1.0],
		["fsr_08", func(on):
			root.get_viewport().set_meta("abl_fsr", on)
			root.get_viewport().set_meta("abl_k", 0.8 if on else 1.0)
			if scale3d == 1.0:
				root.get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if on else Viewport.SCALING_3D_MODE_BILINEAR
				root.get_viewport().scaling_3d_scale = 0.8 if on else 1.0],
		["scale_07", func(on):
			root.get_viewport().scaling_3d_scale = 0.7 if on else 0.8],
		["no_shadows", func(on): sun.shadow_enabled = not on],
		["shadow_35m", func(on): sun.directional_shadow_max_distance = 35.0 if on else sun.get_meta("abl_shadow_m", sun.directional_shadow_max_distance)],
		["shadow_20m", func(on): sun.directional_shadow_max_distance = 20.0 if on else sun.get_meta("abl_shadow_m", sun.directional_shadow_max_distance)],
		["simple_buildings", func(on): _simple_buildings(w3, on)],
		["no_foliage", func(on): hide_kind.call(["nature_", "litter"], on)],
		["no_buildings", func(on): hide_kind.call(["buildings_", "storefront", "house", "mill_", "kit_", "warehouse", "townhouse", "mixed_use", "musign", "wsign", "sf_", "doors_"], on)],
		["no_props", func(on): hide_kind.call(["props_", "prop_", "lamp", "fence", "mailbox"], on)],
		["no_streets", func(on): hide_kind.call(["streets_", "trail_", "shoulder_", "river", "riverbank", "marks"], on)],
	]
	for nm in sys + ["World", "Content", "Terrain"]:
		toggles.append(["no_" + nm.to_lower(), func(on):
			for n in sys_nodes.call(nm):
				n.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT])
	root.get_viewport().set_meta("abl_aa", root.get_viewport().screen_space_aa); root.get_viewport().set_meta("abl_lod", root.get_viewport().mesh_lod_threshold)
	env.set_meta("abl_sdfgi", env.sdfgi_enabled); env.set_meta("abl_ssr", env.ssr_enabled); env.set_meta("abl_vf", env.volumetric_fog_enabled)
	env.set_meta("abl_ssao", env.ssao_enabled); env.set_meta("abl_glow", env.glow_enabled); env.set_meta("abl_fog", env.fog_enabled)
	sun.set_meta("abl_sm", sun.directional_shadow_mode)
	sun.set_meta("abl_shadow_m", sun.directional_shadow_max_distance)
	var res := {}
	for tg in toggles:
		if not ablate_tags.is_empty() and not tg[0] in ablate_tags:
			continue
		var control_before := {}
		if ablate_paired:
			await frames(20)
			control_before = await sample(60)
		tg[1].call(true)
		await frames(20)
		var e := await sample(60)
		tg[1].call(false)
		await frames(10)
		if ablate_paired:
			await frames(10)
			var control_after := await sample(60)
			res[tg[0]] = {"active": e, "before": control_before, "after": control_after}
			print("ABLATE_PAIR %s %s before=%.2f active=%.2f after=%.2f delta_ms=%.2f" % [
				name, tg[0], control_before.avg_ms, e.avg_ms, control_after.avg_ms,
				(control_before.avg_ms + control_after.avg_ms) * 0.5 - e.avg_ms])
		else:
			res[tg[0]] = e
		print("ABLATE %s %s fps=%.1f proc_ms=%.2f phys_ms=%.2f render_cpu_ms=%.2f gpu_ms=%.2f draw_calls=%d objects=%d primitives=%d" % [
			name, tg[0], e.fps, e.proc_ms, e.phys_ms, e.render_cpu_ms, e.gpu_ms, e.draw_calls, e.objects, e.primitives])
	frametimes[name + "_ablate"] = res
	_save_json()

func want(name: String) -> bool:
	return only.is_empty() or name in only

func g(xz: Vector2) -> Vector3:
	return main.ground(xz)

# Camera at `at` looking at `look`, the (hidden, parked) rider under it so the crowd, colliders and lamps
# stream around the view like in play.
func pose(at: Vector3, look: Vector3, fov := 70.0):
	# the (hidden) rider stands 6 m right of the view, not under the camera: in a lane the trolley and the pedicabs
	# pulled up to it and stopped with the bell in front of the lens (main_street_day / night)
	var f := Vector2(look.x - at.x, look.z - at.z).normalized()
	p.global_position = g(Vector2(at.x, at.z) + Vector2(-f.y, f.x) * 6.0) + Vector3.UP * 0.1
	if p.visual:
		p.visual.visible = false  # every pose: the rider's visual came back (teal helmet / handlebar in the eye-level stills)
	p.velocity = Vector3.ZERO
	cam.fov = fov
	cam.global_transform = Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
	cam.make_current()

func state(season: String, hour: float, weather := "clear"):
	# load_state defaults to day zero. Preserve the requested calendar date.
	var calendar_override := OS.get_environment("SRS_SEASON_DATE") != "" or OS.get_environment("SRS_SEASON_EVENT") != ""
	main.env.load_state({"day":main.env.day if calendar_override else 0, "season": season, "hour": hour, "frozen": true})
	root.get_node("Weather").force(weather)

func nearest_line_point(lines: Array, q: Vector2) -> Array:  # [point, unit tangent]
	var best := [Vector2.INF, Vector2.RIGHT]
	for l in lines:
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			var c := Geometry2D.get_closest_point_to_segment(q, a, b)
			if c.distance_to(q) < best[0].distance_to(q) and a.distance_to(b) > 0.1:
				best = [c, (b - a).normalized()]
	return best

# [trail point, unit tangent, trees in the 50 m square around it]: the trail vertex within r of c with the most trees.
func densest_trail(c: Vector2, r: float) -> Array:
	var cell := {}
	for id in w.nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) not in ["young", "medium", "mature"]:
			continue  # trees only (ground cover ids have no age suffix)
		for tr: Transform3D in w.nature[id]:
			var k := Vector2i((Vector2(tr.origin.x, tr.origin.z) / 10.0).floor())
			cell[k] = cell.get(k, 0) + 1
	var best := [c, Vector2.RIGHT, -1]
	for l in main.wj.trail:
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			if a.distance_to(c) > r or a.distance_to(b) < 1.0:
				continue
			var cnt := 0
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					cnt += cell.get(Vector2i((a / 10.0).floor()) + Vector2i(dx, dz), 0)
			if cnt > best[2]:
				best = [a, (b - a).normalized(), cnt]
	return best

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--vista_try="):  # x,y,z,lx,ly,lz,fov[;...] in the Liberty Bridge frame: title camera candidates
			vista_try = a.trim_prefix("--vista_try=").split(";")
		elif a.begins_with("--target-height="):  # the 3D resolution of this output height, whatever the window (1080 = 1080p)
			target_h = float(a.trim_prefix("--target-height="))
		elif a.begins_with("--scale3d="):  # 3D resolution over the window (the Mac's window stays 1280 x 720: 1.5 = 1080p)
			scale3d = float(a.trim_prefix("--scale3d="))
		elif a == "--exclusive":  # true 1080p on the Mac's 1920 x 1080 screen (a --fullscreen window stayed 1280 x 720)
			exclusive = true
		elif a.begins_with("--ablate="):
			ablate = a.trim_prefix("--ablate=").split(",")
		elif a.begins_with("--ablate-tags="):
			ablate_tags = a.trim_prefix("--ablate-tags=").split(",")
		elif a == "--ablate-paired":
			ablate_paired = true
		elif a == "--uncapped":
			uncapped = true
		elif a == "--spike-trace":
			spike_trace = true
		elif a.begins_with("--physics-ticks="):
			Engine.physics_ticks_per_second = int(a.trim_prefix("--physics-ticks="))
		elif a.begins_with("--physics-step-cap="):
			Engine.max_physics_steps_per_frame = int(a.trim_prefix("--physics-step-cap="))
		elif a == "--physics-interpolation":
			physics_interpolation = true
		elif a == "--tile-inventory":
			tile_inventory = true
		elif a == "--wait-for-city":
			wait_for_city = true
		elif a == "--clear-foreground":
			clear_foreground = true
		elif a.begins_with("--city-radius="):  # --city-radius=520 for long street views
			wait_for_city = true
			city_radius = float(a.trim_prefix("--city-radius="))
		elif a.begins_with("--look="):  # debug views: name:x,y,z:lx,ly,lz[:fov[:season[:hour]]] ; separated (world xz, y above ground)
			looks = a.trim_prefix("--look=").split(";")
		elif a.begins_with("--quality="):  # the desktop tier to render at (user://settings.json, as the Settings menu writes it)
			load("res://world/env.gd").save_quality(a.trim_prefix("--quality="))
	DirAccess.make_dir_recursive_absolute(out)
	print("RENDER renderer=%s driver=%s adapter=%s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()])
	print("RENDER pacing: vsync=%d max_fps=%d" % [DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	print("RENDER physics: ticks=%d step_cap=%d interpolation=%s" % [Engine.physics_ticks_per_second,
		Engine.max_physics_steps_per_frame, physics_interpolation])
	if uncapped:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		print("RENDER pacing uncapped: vsync=%d max_fps=%d" % [DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	var t0 := Time.get_ticks_msec()
	# On compositors that restore a maximized project window, the CLI resolution is
	# ignored. Apply the benchmark output size directly before loading the scene.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--output-size="):
			var parts := a.trim_prefix("--output-size=").split("x")
			if parts.size() == 2:
				var size := Vector2i(int(parts[0]), int(parts[1]))
				if size.x > 0 and size.y > 0:
					benchmark_output_size = size
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
					DisplayServer.window_set_size(size)
					root.content_scale_size = size
	if exclusive:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	print("RENDER surface: mode=%d vsync=%d max_fps=%d requested_vulkan_present=%s (actual Vulkan present mode is not exposed by DisplayServer)" % [
		DisplayServer.window_get_mode(), DisplayServer.window_get_vsync_mode(), Engine.max_fps,
		["IMMEDIATE", "FIFO", "FIFO_RELAXED", "MAILBOX"][clampi(DisplayServer.window_get_vsync_mode(), 0, 3)]])
	_markers()
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	if want("loading_mid"):  # mid-build captures: the fact cross-fade must run while the world build blocks
		node_added.connect(_loading_capture)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	if want("loading_screen"):  # first launch: the bundled still + scrim + tip, drawn before the world build blocks
		await frames(2)
		shot("loading_screen")
	var n := 0
	while (main.menus == null or main.menus.title_ui == null) and n < 20000:
		await process_frame
		n += 1
	print("RENDER world ready (title up) in %d ms" % (Time.get_ticks_msec() - t0))
	if benchmark_output_size != Vector2i.ZERO:
		# KWin may restore the project's maximized mode after startup. Once it has
		# settled, reapply the size before any pose or frame-time measurement.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if exclusive else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(benchmark_output_size)
		await frames(2)
	if target_h > 0.0:
		scale3d = target_h / float(DisplayServer.window_get_size().y)
	_apply_scale()
	print("RENDER display: window %s screen %s scale %.2f, viewport texture %s, 3D scale %.2f (3D %s)" % [DisplayServer.window_get_size(), DisplayServer.screen_get_size(),
		DisplayServer.screen_get_scale(), root.get_viewport().get_texture().get_size(), root.get_viewport().scaling_3d_scale,
		Vector2(root.get_viewport().get_texture().get_size()) * root.get_viewport().scaling_3d_scale])
	frametimes["pacing"] = {"vsync_mode": DisplayServer.window_get_vsync_mode(), "max_fps": Engine.max_fps,
		"window_mode": DisplayServer.window_get_mode(), "window_px": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"requested_vulkan_present": ["IMMEDIATE", "FIFO", "FIFO_RELAXED", "MAILBOX"][clampi(DisplayServer.window_get_vsync_mode(), 0, 3)],
		"actual_vulkan_present": "not exposed by Godot DisplayServer"}
	# launch-to-title: engine start (Time ticks start with the process) to the title screen being up
	frametimes["launch_to_title_ms"] = Time.get_ticks_msec()
	print("LAUNCH to title %d ms (quality %s, renderer %s)" % [Time.get_ticks_msec(), main.ENV.load_quality(), RenderingServer.get_current_rendering_method()])
	w = main.get_node_or_null("World")  # The title no longer constructs the city; begin() below does.
	root.get_node("Weather").force("clear")
	await settle(8.0)
	if want("title_screen"):
		await measure("title_screen")
		shot("title_screen")
		for c in root.find_children("*", "CanvasLayer", true, false):
			if c.visible:
				print("RENDER title layer %s (%s) layer=%d children=%s" % [c.get_path(), c.get_script().resource_path.get_file() if c.get_script() else "-", c.layer,
					c.get_children().filter(func(x): return x is CanvasItem and x.visible).map(func(x): return "%s:%s" % [x.name, x.get_class()])])
	if want("wardrobe"):  # the Wardrobe screen over the title vista, a feminine build mid-turntable (docs/CHECKPOINT-wardrobe.md)
		main.menus.open_wardrobe()
		await frames(2)
		var wd: Control = main.menus.wardrobe_ui
		for kv in [["build", "female"], ["skin_tone", 5], ["hair", "curls"], ["hair_colour", 0], ["glasses", "round"], ["outfit", "flannel"]]:
			wd.set_value(kv[0], kv[1])
		await settle(2.5)
		shot("wardrobe")
		wd.queue_free()  # not finish(): the still must not write the Mac's save
		await frames(2)
	hide_ui = true
	await frames(3)
	if want("title_vista"):
		await measure("title_vista")
		shot("title_vista")
	for i in vista_try.size():  # title camera candidates (polish: the falls vista)
		var v: PackedFloat64Array = PackedFloat64Array(Array(vista_try[i].split(",")).map(func(x): return float(x)))
		var fr: Transform3D = main.get_node("World").landmarks.liberty_bridge.global_transform
		var at: Vector3 = fr * Vector3(v[0], v[1], v[2])
		var look: Vector3 = fr * Vector3(v[3], v[4], v[5])
		main.menus.cam_base = Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
		main.menus.title_cam.fov = v[6]
		main.menus.title_cam.global_transform = main.menus.cam_base
		await settle(2.5)
		shot("title_vista_try%d" % i)
	# Continue from the title (main.begin: loading screen until the place round the rider has streamed in), timed
	hide_ui = false
	var tc := Time.get_ticks_msec()
	_cont_on = true
	_cont_sample(tc)
	await main.begin(false)
	w = main.get_node("World")
	_cont_on = false
	frametimes["continue_to_play_ms"] = Time.get_ticks_msec() - tc
	frametimes["continue_frames"] = _cont_stats
	print("CONTINUE to play %d ms" % (Time.get_ticks_msec() - tc))
	hide_ui = true
	await frames(5)
	# Continue restores the slot clock after Seasonal's first frame. Reapply
	# the capture date here, before visiting any of the comparison cameras.
	if OS.get_environment("SRS_SEASON_DATE") != "" or OS.get_environment("SRS_SEASON_EVENT") != "":
		call_group("seasonal_events","_apply_env_override")
		print("RENDER calendar ",root.get_node("Events").date_text())
	p = main.me()
	p.parked = true
	p.visual.visible = false
	cam = p.cam
	cam.far = 4000.0
	print("RENDER player spawned at %d ms" % (Time.get_ticks_msec() - t0))
	var vc0 := root.get_viewport().get_camera_3d()
	print("RENDER current camera after spawn: %s at %s (rider at %s)" % [vc0.get_path() if vc0 else "none", vc0.global_position if vc0 else Vector3.ZERO, p.global_position])

	for lk: String in looks:  # --look debug views (ground-relative heights)
		var f := lk.split(":")
		var a3 := Array(f[1].split(",")).map(func(x): return float(x))
		var b3 := Array(f[2].split(",")).map(func(x): return float(x))
		state(f[4] if f.size() > 4 else "summer", float(f[5]) if f.size() > 5 else 11.0)
		var at: Vector3 = g(Vector2(a3[0], a3[2])) + Vector3.UP * a3[1]
		var lk_look: Vector3 = g(Vector2(b3[0], b3[2])) + Vector3.UP * b3[1]
		if f[0].begins_with("loc_") and w.falls != null:  # name loc_*: x,y,z in the Falls core's local frame (y over the core's origin; deck plane 3.6..7.8)
			at = w.falls * Vector3(a3[0], a3[1], a3[2])
			lk_look = w.falls * Vector3(b3[0], b3[1], b3[2])
		pose(at, lk_look, float(f[3]) if f.size() > 3 else 65.0)
		var tl: OmniLight3D = null
		if f.size() > 6 and f[6] == "lamp":  # debug: one plain omni light 10 m ahead, 4 m up
			tl = OmniLight3D.new()
			tl.omni_range = 25.0
			tl.light_energy = 4.0
			root.add_child(tl)
			tl.global_position = at + (Vector3(b3[0], 0, b3[2]) - Vector3(a3[0], 0, a3[2])).normalized() * 10.0 + Vector3.UP * 2.0
		var wl0: Node = main.get_node_or_null("World")
		if f.size() > 6 and f[6] == "mask" and wl0:  # debug: the lamp pool lighting every layer
			for l in wl0.lamp_pool: l.light_cull_mask = 0xFFFFFFFF
		if f.size() > 6 and f[6].begins_with("pool") and wl0:  # debug: only the N nearest lamp-pool lights
			var keep := int(f[6].trim_prefix("pool"))
			for i in range(keep, wl0.lamp_pool.size()): wl0.lamp_pool[i].visible = false
			wl0.lamp_pool.resize(keep)
		if f.size() > 6 and f[6] == "energy" and wl0:  # debug: the lamp pool at 4x energy, 1.0 attenuation
			for l in wl0.lamp_pool:
				l.light_energy = 4.0
				l.omni_attenuation = 1.0
		if wait_for_city:
			if not await prepare_look(at, lk_look):
				push_error("Incomplete city around %s, skipping the capture" % f[0])
				quit(1)
				return
			pose(at, lk_look, cam.fov)
			p.reset_physics_interpolation()
			await frames(6)
		else:
			await settle()
		var wl: Node = main.get_node_or_null("World")
		if wl:
			print("RENDER look %s: lit lamps %d cobras %d porches %d night_on %s" % [f[0], wl.lit_lamps, wl.lit_cobras, wl.lit_porches, wl.night_on])
		if clear_foreground:
			await survey_shot("look_" + f[0])
		else:
			shot("look_" + f[0])
		if tl:
			tl.queue_free()
	if not looks.is_empty() and "none" in only:
		quit()
		return

	if want("falls_park_lawn"):  # east lawn, looking west-northwest at the cascade and the Liberty Bridge
		state("fall", 16.5)
		var at := g(Vector2(58, 62)) + Vector3.UP * 1.7
		pose(at, g(Vector2(8, 30)) + Vector3.UP * 3.0, 65.0)
		await settle()
		await measure("falls_park_lawn")
		shot("falls_park_lawn")

	if want("falls_photo"):
		var falls_plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
		for photo: Dictionary in falls_plan.get("photo_poses", []):
			var xz: Array = photo["xz"]
			var target_xz: Array = photo["target_xz"]
			var name: String = "falls_" + str(photo["id"])
			state("summer", 11.0)
			pose(g(Vector2(xz[0], xz[1])) + Vector3.UP * float(photo.get("eye_height_m", 1.65)),
				g(Vector2(target_xz[0], target_xz[1])) + Vector3.UP * 1.5, float(photo.get("fov_deg", 65.0)))
			await settle()
			await measure(name)
			shot(name)
			print("RENDER reference %s -> %s" % [name, photo.get("photo", "")])

	# WP1: three ground-level views across the actual focus polygon's outer edge.
	# Each camera is inside the polygon and looks beyond it. These are fixed world
	# coordinates so later boundary/vista iterations can be compared directly.
	for boundary in [
		["boundary_west_city", Vector2(-2958, -342), Vector2(-3125, -320)],
		["boundary_west_mcdowell", Vector2(-2952, -680), Vector2(-3140, -658)],
		["boundary_north_tr", Vector2(-5200, -15370), Vector2(-5230, -15480)],
		["boundary_south", Vector2(-1028, 3814), Vector2(-1028, 3974)],
	]:
		if not want(boundary[0]):
			continue
		state("summer", 10.0)
		pose(g(boundary[1]) + Vector3.UP * 1.7, g(boundary[2]) + Vector3.UP * 1.5, 65.0)
		await settle()
		await measure(boundary[0])
		shot(boundary[0])

	if want("foundation_before"):  # WP4 fixed cameras; reuse unchanged for the after gallery
		for lot in [
			["flat_downtown", Vector3(-365.89, 19.90, 128.97), Vector3(-359.40, 15.40, 115.45)],
			["hillside_north_main_downhill", Vector3(777.00, 5.00, -3212.00), Vector3(788.00, 13.00, -3245.00)],
			["hillside_north_main_street", Vector3(808.00, 18.30, -3266.00), Vector3(788.00, 14.00, -3245.00)],
			["gentle_downtown", Vector3(-707.00, 30.50, 283.00), Vector3(-722.20, 26.00, 279.30)],
			["moderate_downtown", Vector3(-223.31, 18.28, 95.47), Vector3(-218.21, 13.78, 109.58)],
			["moderate_downhill", Vector3(705.00, -9.80, 355.00), Vector3(661.00, -7.40, 315.00)],
			["steep_street", Vector3(5047.87, 54.91, -1863.12), Vector3(5033.85, 50.41, -1868.45)],
			["steep_street_downhill", Vector3(4970.00, 39.10, -1895.00), Vector3(5008.00, 43.00, -1882.00)],
			["steep_corner", Vector3(-70.00, 12.20, 50.00), Vector3(-110.00, 13.00, 35.00)],
			["steep_corner_close", Vector3(-86.00, 12.20, 52.00), Vector3(-110.00, 12.00, 35.00)],
		]:
			state("summer", 11.0)
			pose(lot[1], lot[2], 65.0)
			await settle()
			shot("foundation_" + lot[0])

	# WP0: two adjacent park saddle contacts and the Main Street seam. These
	# fixed poses let the physical triangle fix be reviewed in the rendered world.
	for contact in [
		["jank_park42_high", Vector2(-1405, -1001), Vector2(-1386, -986)],
		["jank_park42_high_clear", Vector2(-1363, -1002), Vector2(-1386, -986)],
		["jank_park42_low", Vector2(-1371, -1000), Vector2(-1390, -986)],
		["jank_main_street", Vector2(407, -1192), Vector2(425.2365, -1206.7239)],
	]:
		if not want(contact[0]):
			continue
		state("summer", 11.0)
		pose(g(contact[1]) + Vector3.UP * 2.4,
			g(contact[2]) + Vector3.UP * 0.4, 60.0)
		await settle()
		shot(contact[0])

	# WP0 rendered-road mesh pilot: ten distinct failures on frozen depth-three
	# Main tile. Absolute eye/target coordinates are reused for the after gallery.
	if want("jank_mesh_before"):
		for item in [
			["jank_mesh_01", Vector3(294.399, 14.389, -1251.304), Vector3(280.399, 10.889, -1263.304)],
			["jank_mesh_02", Vector3(274.899, 17.083, -1184.304), Vector3(260.899, 13.583, -1196.304)],
			["jank_mesh_03", Vector3(443.631, 21.301, -1195.984), Vector3(429.631, 17.801, -1207.984)],
			["jank_mesh_04", Vector3(494.024, 11.867, -1279.544), Vector3(480.024, 8.367, -1291.544)],
			["jank_mesh_05", Vector3(296.575, 16.798, -1192.869), Vector3(282.575, 13.298, -1204.869)],
			["jank_mesh_06", Vector3(298.083, 22.888, -1083.142), Vector3(284.083, 19.388, -1095.142)],
			["jank_mesh_07", Vector3(334.534, 27.028, -1042.139), Vector3(320.534, 23.528, -1054.139)],
			["jank_mesh_08", Vector3(358.256, 27.205, -1051.900), Vector3(344.256, 23.705, -1063.900)],
			["jank_mesh_09", Vector3(305.845, 14.517, -1227.128), Vector3(291.845, 11.017, -1239.128)],
			["jank_mesh_10", Vector3(273.982, 21.374, -1094.461), Vector3(259.982, 17.874, -1106.461)],
		]:
			state("summer", 11.0)
			pose(item[1], item[2], 60.0)
			await settle()
			shot(item[0])

	# WP0 reposes: same six failure targets, with street-side eyes that avoid
	# the tree/building occlusions in the immutable first before gallery.
	if want("jank_mesh_before_v2"):
		for item in [
			["jank_mesh_v2_02", Vector3(248.899, 18.683, -1180.304), Vector3(260.899, 13.583, -1196.304)],
			["jank_mesh_v2_05", Vector3(275.575, 16.798, -1197.869), Vector3(282.575, 13.298, -1204.869)],
			["jank_mesh_v2_06", Vector3(274.083, 22.888, -1081.142), Vector3(284.083, 19.388, -1095.142)],
			["jank_mesh_v2_07", Vector3(330.534, 26.000, -1066.139), Vector3(320.534, 23.528, -1054.139)],
			["jank_mesh_v2_09", Vector3(276.845, 14.517, -1223.128), Vector3(291.845, 11.017, -1239.128)],
			["jank_mesh_v2_10", Vector3(249.982, 21.374, -1090.461), Vector3(259.982, 17.874, -1106.461)],
		]:
			state("summer", 11.0)
			pose(item[1], item[2], 60.0)
			await settle()
			shot(item[0])

	if want("trail_furman_summer"):  # the densest tree cover on the SRT within 900 m of Furman, summer 08:30
		var best := densest_trail(Vector2(-3549.7, -9138.7), 900.0)
		print("RENDER Furman trail at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		await measure("trail_furman_summer")
		shot("trail_furman_summer")

	if want("unity_park_trail_summer"):  # the densest tree cover anywhere on the trail network, summer 08:30
		var best := densest_trail(Vector2.ZERO, 1e9)
		print("RENDER trail tunnel at %s (%d trees within ~25 m)" % [best[0], best[2]])
		state("summer", 8.5)
		pose(g(best[0]) + Vector3.UP * 1.6, g(best[0] + best[1] * 40.0) + Vector3.UP * 1.4)
		await settle()
		await measure("unity_park_trail_summer")
		shot("unity_park_trail_summer")

	if want("unity_park_paving"):  # the SRT where it meets Unity Park's paths and parking (the old ribbon tears), summer 09:00
		var u: Vector3 = main.lm.unity_park
		var r := nearest_line_point(main.wj.trail, Vector2(u.x, u.z))
		state("summer", 9.0)
		pose(g(r[0] - r[1] * 12.0) + Vector3.UP * 3.5, g(r[0] + r[1] * 20.0), 65.0)
		await settle()
		await measure("unity_park_paving")
		shot("unity_park_paving")

	if want("bcycle_rusty"):  # world-content round: the Unity Park - Rusty Rabbit BCycle station by the curved spur, off the trail
		var rz: Vector2 = w.landmarks_xz.rusty_the_rabbit
		var best := [INF, Vector2.ZERO]
		for d in w.bcycle_docks:
			if d[0].distance_to(rz) < best[0]:
				best = [d[0].distance_to(rz), d[0]]
		var sp: Vector2 = best[1]
		var node: Node3D = w.get_node_or_null("bcycle_%d" % w.bcycle_docks.map(func(d): return d[0]).find(sp))
		var fr := -Vector2(node.transform.basis.z.x, node.transform.basis.z.z) if node else Vector2(0, -1)
		print("RENDER bcycle station by Rusty at %s (%.1f m from the statue)" % [sp, best[0]])
		state("summer", 10.0)
		var eye: Vector2 = sp + fr * 9.0 + fr.orthogonal() * 6.0
		pose(g(eye) + Vector3.UP * 2.2, g(sp) + Vector3.UP * 0.8, 62.0)
		await settle()
		await measure("bcycle_rusty")
		shot("bcycle_rusty")

	if want("unity_commons"):  # world-content round: The Commons warehouse (was a gothic "church") and the Roger C. Peace Center, from the park
		var cp := Vector2(-1209.0, -884.3)
		var up: Vector2 = w.landmarks_xz.get("unity_park", Vector2(-1091, -734))
		var eye: Vector2 = w.safe_spawn(cp + (up - cp).normalized() * 60.0)
		state("fall", 16.0)
		pose(g(eye) + Vector3.UP * 38.0, g(cp) + Vector3.UP * 3.0, 55.0)
		await settle()
		await measure("unity_commons")
		shot("unity_commons")

	if want("rider_bike_trail"):  # world-content round: the rider on the bike on the trail, wheels on the asphalt (not sunk into it)
		var r0 := nearest_line_point(main.wj.trail, Vector2(main.lm.unity_park.x, main.lm.unity_park.z))
		state("summer", 11.0)
		var was := [p.mode, p.parked, p.visual.visible]
		p.mode = "bike"
		p.parked = false  # driven (no input): gravity settles it on the terrain collider, the lift eases in
		p.global_position = g(r0[0]) + Vector3.UP * 0.5
		p.rotation = Vector3(0, atan2(-r0[1].x, -r0[1].y), 0)
		p.visual.visible = true
		for i in 30:
			await physics_frame
		var side: Vector2 = r0[1].orthogonal()
		pose(p.global_position + Vector3(side.x, 0, side.y) * 3.2 + Vector3.UP * 0.9, p.global_position + Vector3.UP * 0.45, 50.0)
		p.visual.visible = true  # pose() hides it
		p.global_position = g(r0[0]) + Vector3.UP * 0.05  # pose() moved the rider under the camera: back on the trail
		for i in 30:
			await physics_frame
		await settle(3.0)
		print("RENDER rider on the bike: lift %.2f m over the terrain collider (ribbon top %.2f)" % [p.ground_lift, w.lift_at(Vector2(p.global_position.x, p.global_position.z))])
		shot("rider_bike_trail")
		p.mode = was[0]  # the later eye-level poses stand the (hidden) rider under the camera: its head was in frame
		p.parked = was[1]
		p.visual.visible = was[2]
		p.visual.visible = false
		p.mode = "walk"
		p.parked = true

	if want("paperclip"):  # the Paperclip switchbacks (SRT Green Line) from the bottom, looking up them, summer 17:30
		var pcx := Vector2(1640.0, -617.0)  # the hairpin legs (world.json trail line 34), 110 m west of the counter
		var lo := [INF, Vector2.ZERO]
		var hi := [-INF, Vector2.ZERO]
		for l in main.wj.trail:
			for q in l:
				var v := Vector2(q[0], q[1])
				if v.distance_to(pcx) < 70.0:
					var y: float = w.terrain.height(v.x, v.y)
					if y < lo[0]: lo = [y, v]
					if y > hi[0]: hi = [y, v]
		print("RENDER paperclip bottom %s (%.1f) top %s (%.1f)" % [lo[1], lo[0], hi[1], hi[0]])
		state("summer", 17.5)
		pose(g(lo[1] + (lo[1] - hi[1]).normalized() * 12.0) + Vector3.UP * 3.0, g(hi[1]) + Vector3.UP * 1.0, 65.0)
		await settle()
		await measure("paperclip")
		shot("paperclip")

	if want("unity_reedy_spring"):  # the Reedy from the Unity Park bridge deck, spring 10:30
		var b: Vector3 = main.lm.unity_park_bridge
		var r := nearest_line_point(main.wj.river, Vector2(b.x, b.z))
		state("spring", 10.5)
		var at := g(r[0]) + Vector3.UP * 1.7
		at.y = maxf(at.y, b.y + 1.7)
		pose(at, g(r[0] + r[1] * 90.0) + Vector3.UP * 0.5, 65.0)
		await settle()
		await measure("unity_reedy_spring")
		shot("unity_reedy_spring")

	if want("main_street_night"):  # S Main St between the Hyatt and Court St, looking north-northwest, 21:15
		state("fall", 21.25)
		var a := Vector2(186.0, -560.0)
		var at := g(a + Vector2(4.5, 0)) + Vector3.UP * 1.7
		pose(at, g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0, 65.0)
		await settle(7.0)
		await measure("main_street_night")
		shot("main_street_night")

	if want("main_street_day"):  # the same stretch of S Main St at midday: lanes, parking, brick crosswalks, curb extensions
		state("fall", 12.5)
		var a := Vector2(186.0, -560.0)
		var at := g(a + Vector2(4.5, 0)) + Vector3.UP * 1.7
		pose(at, g(Vector2(149.2, -461.6)) + Vector3.UP * 4.0, 65.0)
		await settle()
		await measure("main_street_day")
		shot("main_street_day")
		if tile_inventory:
			await _tile_inventory("main_street_day")

	if want("main_street_crosswalk"):  # looking down at a Main St junction from 9 m: patch, brick crosswalks, curb extensions
		state("fall", 12.5)
		var c := Vector2(149.2, -461.6)
		var best := Vector2.INF
		for q in w.main_junctions:
			if q.distance_to(c) < best.distance_to(c):
				best = q
		c = best if best != Vector2.INF else c
		print("RENDER Main St junction at %s" % c)
		# over Main St's centreline 22 m back, 18 m up: from the kerb band (12, 16) the eye sat inside a street tree's crown
		var mains: Array = main.wj.roads.filter(func(r): return r.get("name", "") in ["North Main Street", "South Main Street"]).map(func(r): return r.pts)
		var md: Array = nearest_line_point(mains, c)
		var e2: Vector2 = c + md[1] * 22.0 if md[0] != Vector2.INF else c + Vector2(12, 16)
		var eh := 18.0
		var clear := 0.0  # the Main St oaks meet over the street: the eye with the most room from any tree
		for k in 16:
			for dd in [18.0, 24.0, 30.0]:
				var q: Vector2 = c + Vector2.from_angle(k * TAU / 16.0) * dd
				if not w._on_street(q):
					continue  # over a carriageway: the sight line down to the junction runs between the kerb-band crowns
				var room := INF
				for tp: Vector2 in w.tree_spots:
					if absf(tp.x - q.x) < 20.0 and absf(tp.y - q.y) < 20.0:
						room = minf(room, tp.distance_to(q))
				if room > clear:
					clear = room
					e2 = q
					eh = 26.0 + dd * 0.3
		print("RENDER crosswalk eye %s, %.1f m from the nearest tree" % [e2.snappedf(0.1), clear])
		pose(g(e2) + Vector3.UP * eh, g(c) + Vector3.UP * 0.2, 50.0)
		await settle()
		await measure("main_street_crosswalk")
		shot("main_street_crosswalk")

	if want("trail_code_summer"):  # a painted mile code on the SRT near downtown, from 7 m behind it, summer 10:00
		var best := []  # the code nearest the Unity Park trail pose (open, flat)
		for e in w.painted:
			if best.is_empty() or e[0].distance_to(Vector2(-934, -487)) < best[0].distance_to(Vector2(-934, -487)):
				best = e
		if best:
			print("RENDER painted code %s at %s" % [best[2], best[0]])
			state("summer", 10.0)
			pose(g(best[0] - best[1] * 7.0) + Vector3.UP * 1.7, g(best[0] + best[1] * 2.0), 60.0)
			await settle()
			await measure("trail_code_summer")
			shot("trail_code_summer")

	if want("hero_hyatt_night"):  # the Hyatt Regency's canopy and atrium from above N Main St, fall 20:30
		var hx: Transform3D = w.landmarks.hyatt_regency.global_transform
		state("fall", 20.5)
		pose(hx * Vector3(70, 60, -130), hx * Vector3(0, 14, 0), 55.0)
		await settle(7.0)
		await measure("hero_hyatt_night")
		shot("hero_hyatt_night")

	if want("hero_sirrine_friday"):  # Sirrine Stadium on a football Friday (2 Oct 2026, 20:30): floodlights on
		var sx: Transform3D = w.landmarks.sirrine_stadium.global_transform
		state("fall", 20.5)
		root.get_node("Events").set_date(2026, 10, 2, 20.5)
		pose(sx * Vector3(90, 65, -160), sx * Vector3(0, 0, 0), 55.0)
		await settle(7.0)
		await measure("hero_sirrine_friday")
		shot("hero_sirrine_friday")

	if want("hero_hampton_dusk"):  # Hampton Station's courtyard festoons and dock lights, summer 20:45
		var hs: Transform3D = w.landmarks.hampton_station.global_transform
		state("summer", 20.75)
		pose(hs * Vector3(-70, 38, -175), hs * Vector3(0, 3, 0), 60.0)
		await settle(7.0)
		await measure("hero_hampton_dusk")
		shot("hero_hampton_dusk")

	if want("hero_ruin_golden"):  # the fire tower ruin itself from its trail arrival, fall 17:45
		var rx: Transform3D = w.landmarks.paris_mountain_fire_tower_ruin.global_transform if w.landmarks.has("paris_mountain_fire_tower_ruin") else Transform3D()
		state("fall", 17.75)
		pose(rx * Vector3(6, 4.5, 22), rx * Vector3(0, 1.2, -3), 60.0)
		await settle()
		await measure("hero_ruin_golden")
		shot("hero_ruin_golden")

	if want("hero_furman_night"):  # the Furman bell tower uplit across the lake, fall 20:00
		var fx: Transform3D = w.landmarks.furman_bell_tower.global_transform
		state("fall", 20.0)
		pose(fx * Vector3(18, 6, -70), fx * Vector3(0, 12, 0), 55.0)
		await settle(7.0)
		await measure("hero_furman_night")
		shot("hero_furman_night")

	if want("trail_snow_winter"):  # the SRT by the Swamp Rabbit Cafe in light snow, winter 11:00
		var c: Vector3 = main.lm.swamp_rabbit_cafe
		var r := nearest_line_point(main.wj.trail, Vector2(c.x, c.z) + Vector2(0, 60))
		state("winter", 11.0, "snow")
		var at := g(r[0]) + Vector3.UP * 1.6
		pose(at, g(r[0] + r[1] * 50.0) + Vector3.UP * 1.2)
		await settle(7.0)
		await measure("trail_snow_winter")
		shot("trail_snow_winter")
		root.get_node("Weather").force("clear")

	if want("paris_mountain_golden"):  # highest ground within 1.5 km of the state park, toward downtown, fall 18:20
		var pm: Vector3 = main.lm.paris_mountain_state_park
		var top := Vector3(pm.x, -INF, pm.z)
		for ix in range(-30, 31):
			for iz in range(-30, 31):
				var q := Vector2(pm.x + ix * 50.0, pm.z + iz * 50.0)
				var y: float = w.terrain.height(q.x, q.y)
				if y > top.y:
					top = Vector3(q.x, y, q.y)
		print("RENDER Paris Mountain top at %s" % top)
		state("fall", 18.33)
		var toward := (Vector2(0, 0) - Vector2(top.x, top.z)).normalized()
		var edge := Vector2(top.x, top.z) + toward * 60.0  # step off the summit toward the view
		var at := g(edge) + Vector3.UP * 4.0
		var vp: Vector3 = w.anchors.get("paris_mountain_fire_tower_ruin", {}).get("viewpoint", Vector3.INF)
		if vp != Vector3.INF:  # the fire tower ruin's overlook slab (Codex layout: eye 1.6 m, facing downtown)
			print("RENDER fire tower ruin viewpoint at %s" % vp)
			at = vp + Vector3.UP * 1.6
		pose(at, Vector3(0, g(Vector2.ZERO).y + 40.0, 0), 60.0)
		await settle()
		await measure("paris_mountain_golden")
		shot("paris_mountain_golden")

	if want("trolley_downtown"):  # the downtown trolley on Main St, from 16 m ahead, fall 17:00
		var cr: Node = root.get_node("Crowd")
		state("fall", 17.0)
		if cr.trolley and cr.trolley.t.has("xz"):
			var geo := preload("res://crowd/geo.gd")
			follow = func():
				var x: Vector2 = cr.trolley.t.xz
				var fw: Vector2 = geo.tangent(cr.trolley.line, cr.trolley.t.s)
				var eye := x + fw * 16.0 + geo.right(fw) * 2.0  # over the lane edge (5 m out was inside a kerb tree's crown)
				p.global_position = g(x + fw * 12.0) + Vector3.UP * 0.1
				p.visual.visible = false
				cam.fov = 60.0
				cam.global_transform = Transform3D(Basis.looking_at(g(x) + Vector3.UP * 1.8 - (g(eye) + Vector3.UP * 1.7), Vector3.UP), g(eye) + Vector3.UP * 1.7)
			follow.call()
			cam.make_current()
			await settle(6.0)
			follow = Callable()
			await measure("trolley_downtown")
			shot("trolley_downtown")
		else:
			print("RENDER trolley not spawned (Crowd.trolley=%s)" % cr.trolley)

	if want("hud_touch") or want("hud_prompt") or want("hud_map") or want("map_interaction"):
		await _ux_poses()
	await load("res://../tools/render_v3_controls.gd").run(self)

	var wbc: Node = main.get_node_or_null("World")
	if wbc and "cache_stats" in wbc:
		print("RENDER tile cache %s: loaded %d tiles, saved %d" % [wbc.stats.get("tile_cache", "off"), wbc.cache_stats.loaded, wbc.cache_stats.saved])
		frametimes["tile_cache"] = {"set": wbc.stats.get("tile_cache", "off"), "loaded": wbc.cache_stats.loaded, "saved": wbc.cache_stats.saved}
		_save_json()
	print("RENDER done in %d ms, static mem %.0f MB, video mem %.0f MB" % [Time.get_ticks_msec() - t0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	quit()

# --- mobile UX (docs/CHECKPOINT-mobile.md) -----------------------------------------------------------------

var _cap_at := [2.5, 5.4, 7.5]  # s after the loading screen appears: fact 1, mid cross-fade, fact 2
var _cap_t0 := 0
func _loading_capture(_n):
	if _cap_at.is_empty() or main == null or main.menus == null or not main.menus.has_node("Loading"):
		return
	if _cap_t0 == 0:
		_cap_t0 = Time.get_ticks_msec()
	var t := (Time.get_ticks_msec() - _cap_t0) / 1000.0
	if t >= _cap_at[0]:
		var tag: float = _cap_at.pop_front()
		RenderingServer.force_draw(true)
		shot("loading_mid_%d" % int(tag * 10))
		print("RENDER loading t=%.1f s draws=%d fact changes=%d" % [t, main.menus.load_draws, main.menus.load_changes])
		if _cap_at.is_empty():
			node_added.disconnect(_loading_capture)

# The HUD with the touch controls forced on, the real rider camera following while the joystick is held up for
# 2 s, a trailhead prompt, and the map at its three zoom bands.
func _ux_poses():
	hide_ui = false
	await frames(2)
	var hud: CanvasLayer = main.get_node_or_null("HUD")
	if hud == null:
		hud = load("res://ui/hud.gd").new(main, true)
		main.add_child(hud)
	elif hud.touch == null:
		hud.touch = load("res://ui/touch_controls.gd").new()
		hud.root.add_child(hud.touch)
		hud.device = "touch"
		hud._layout()  # the compass row moves the banner / card down
	await frames(2)
	p.parked = false
	p.visual.visible = true
	cam.fov = 65.0
	cam.make_current()
	if want("hud_touch"):  # on the trail at Unity Park, stick up for 2 s: rider walks away from the camera
		state("fall", 17.25)
		var r := nearest_line_point(main.wj.trail, Vector2(main.lm.unity_park.x, main.lm.unity_park.z))
		p.global_position = g(r[0]) + Vector3.UP * 0.3
		p.rotation = Vector3(0, atan2(-r[1].x, -r[1].y), 0)
		await settle(3.0)
		var z0: Vector3 = p.global_position
		main.msg = "Welcome to Unity Park"
		hud.touch.set_stick(Vector2(0, -1))
		await settle(2.0)
		var fwd := -p.global_transform.basis.z
		var cur := root.get_viewport().get_camera_3d()
		print("RENDER hud_touch: moved %.1f m along forward (%.1f m total), camera %.2f m above ground, current camera is the rider's=%s (%s), fov %.0f" % [
			(p.global_position - z0).dot(fwd), p.global_position.distance_to(z0), cur.global_position.y - w.terrain.height(cur.global_position.x, cur.global_position.z),
			cur == p.cam, cur.get_path(), cur.fov])
		shot("hud_touch")
		hud.touch.set_stick(Vector2.ZERO)
		if want("hud_card"):  # the title card over the view (a neighbourhood entry)
			var c: Node = main.content
			if c: c.show_banner("Now entering Southernside", "Unity Park is the new neighbor; the churches were here first.")
			await settle(1.0)
			shot("hud_card")
	if want("hud_prompt") and w.kiosks.size() > 0:  # standing at a trailhead kiosk: the prompt pill
		state("fall", 11.0)
		var k: Array = w.kiosks[0]
		p.global_position = k[0] + Vector3.UP * 0.2
		var to: Vector3 = Vector3(k[1].x, p.global_position.y, k[1].y) - p.global_position
		p.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
		p.velocity = Vector3.ZERO
		p.speed = 0.0
		p.stamina = 0.55
		await settle(3.0)
		shot("hud_prompt")
	if want("hud_map"):
		state("fall", 11.0)
		main.map.visible = true
		await frames(3)
		for z in [[1.0, "wide"], [4.0, "mid"], [12.0, "close"]]:
			main.map.zoom = z[0]
			main.map.focus = Vector2(120, -450) if z[0] > 1.0 else Vector2.INF
			main.map._view()
			await settle(1.0)
			print("RENDER map %s: %s" % [z[1], main.map.label_stats()])
			await measure("hud_map_" + z[1])
			shot("hud_map_" + z[1])
		if main.map.aerial_available():  # the Aerial toggle on (docs/CHECKPOINT-aerial.md), mid and close over downtown
			main.map.set_aerial(true, false)
			for z in [[4.0, "aerial"], [12.0, "aerial_close"]]:
				main.map.zoom = z[0]
				main.map.focus = Vector2(120, -450)
				main.map._view()
				await settle(1.0)
				await measure("hud_map_" + z[1])
				shot("hud_map_" + z[1])
			main.map.set_aerial(false, false)
		main.map.visible = false
	if want("map_interaction"):
		state("fall", 11.0)
		var active_map: Control = main.map
		active_map.visible = true
		active_map.zoom = 1.0
		active_map.focus = Vector2(120, -450)
		active_map._view()
		await settle(2.0)
		await measure("map_interaction_wide")
		shot("map_interaction_wide")
		active_map.zoom = 12.0
		active_map.focus = Vector2(-360, -450)
		active_map._gesture = true
		active_map._view()
		await frames(12)
		await _map_trace("pan_close_5s", 5.0, func(t: float):
			active_map.focus = Vector2(lerpf(-360.0, 600.0, clampf(t / 5.0, 0.0, 1.0)), -450)
			active_map._view())
		active_map._gesture = false
		active_map._view()
		shot("map_interaction_close")
		active_map.zoom = 1.0
		active_map.focus = Vector2(120, -450)
		active_map._view()
		await frames(12)
		active_map._gesture = true  # continuous pinch/magnify, not 180 separate wheel clicks
		await _map_trace("zoom_wide_close_wide_3s", 3.0, func(t: float):
			var up := clampf(minf(t, 3.0 - t) / 1.5, 0.0, 1.0)
			var target_zoom := exp(log(12.0) * up)
			active_map.zoom_by(target_zoom / active_map.zoom, active_map._view_px_center()))
		active_map._gesture = false
		active_map._view()
		active_map.zoom = 12.0
		active_map.focus = Vector2(120, -450)
		active_map.search.text = ""
		active_map._view()
		await frames(12)
		var typed := [0]
		var address := "101 N Main St"
		await _map_trace("type_address_3s", 3.0, func(t: float):
			var count := mini(address.length(), int(t / 0.17) + 1)
			if count != typed[0]:
				typed[0] = count
				active_map.search.text = address.substr(0, count)
				# LineEdit.text_changed invokes _filter() exactly as a real keystroke does.
		)
		print("MAP_INTERACTION search_result=%s viewport_disable_3d=%s" % [
			active_map.shown.map(func(s): return s[0]).slice(0, 4), root.get_viewport().disable_3d])
		active_map.visible = false
