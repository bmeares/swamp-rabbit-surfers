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

func frames(n: int):
	for i in n:
		await process_frame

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
	var last := Time.get_ticks_usec()
	for i in frames_n:
		if follow.is_valid():
			follow.call()
		_mk["phys"] = 0
		await process_frame
		var now := Time.get_ticks_usec()
		dts.append((now - last) / 1000.0)
		last = now
		proc.append(maxf(0.0, (_mk.get("b", 0) - _mk.get("a", 0)) / 1000.0))
		phys.append(_mk.get("phys", 0) / 1000.0)
		rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
		rgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	var avg := _mean(dts)
	return {"fps": snappedf(1000.0 / avg, 0.1), "avg_ms": snappedf(avg, 0.01), "p95_ms": snappedf(_pct(dts, 0.95), 0.01),
		"max_ms": snappedf(_pct(dts, 1.0), 0.01), "proc_ms": snappedf(_mean(proc), 0.01), "proc_max_ms": snappedf(_pct(proc, 1.0), 0.01),
		"phys_ms": snappedf(_mean(phys), 0.01), "phys_max_ms": snappedf(_pct(phys, 1.0), 0.01),
		"render_cpu_ms": snappedf(_mean(rcpu), 0.01), "gpu_ms": snappedf(_mean(rgpu), 0.01),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"quality": main.ENV.load_quality() if main else "", "renderer": RenderingServer.get_current_rendering_method(),
		"output_px": [root.get_viewport().get_texture().get_width(), root.get_viewport().get_texture().get_height()],
		"internal_px": [roundi(root.get_viewport().get_texture().get_width() * root.scaling_3d_scale), roundi(root.get_viewport().get_texture().get_height() * root.scaling_3d_scale)],
		"static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1),
		"video_memory_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"size": str(root.get_viewport().get_visible_rect().size)}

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

# --ablate=pose,pose: after the pose's measurement, one feature at a time is switched off (then restored) and the pose
# measured again for 60 frames: attributes the frame to GPU effects, shadows, content classes and script systems.
var ablate := []
var exclusive := false
var scale3d := 1.0
var target_h := 0.0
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

func _lod0_shadow(w3: Node, cast: bool):
	for t in w3.tiles.values():
		for g in t.get_children():
			var nm := String(g.name).rsplit("_", true, 2)[0]
			if g is MultiMeshInstance3D and nm.begins_with("nature_") and (nm.ends_with("_young") or nm.ends_with("_medium") or nm.ends_with("_mature")):
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
		["no_cards", func(on): _hide_suffix(w3, "_card", on)],
		["no_trees_lod0", func(on): _hide_lod0(w3, on)],
		["lod0_no_shadow", func(on): _lod0_shadow(w3, not on)],
		["terrain_no_detile", func(on): _detile(w3, not on)],
		["terrain_light", func(on): _terrain_light(w3, on)],
		["no_lights", func(on): _lights(on)],
		["no_fog", func(on): env.fog_enabled = not on],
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
		["no_shadows", func(on): sun.shadow_enabled = not on],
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
	env.set_meta("abl_ssao", env.ssao_enabled); env.set_meta("abl_glow", env.glow_enabled); sun.set_meta("abl_sm", sun.directional_shadow_mode)
	var res := {}
	for tg in toggles:
		tg[1].call(true)
		await frames(20)
		var e := await sample(60)
		tg[1].call(false)
		await frames(10)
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
	main.env.load_state({"season": season, "hour": hour, "frozen": true})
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
		elif a.begins_with("--look="):  # debug views: name:x,y,z:lx,ly,lz[:fov[:season[:hour]]] ; separated (world xz, y above ground)
			looks = a.trim_prefix("--look=").split(";")
		elif a.begins_with("--quality="):  # the desktop tier to render at (user://settings.json, as the Settings menu writes it)
			load("res://world/env.gd").save_quality(a.trim_prefix("--quality="))
	DirAccess.make_dir_recursive_absolute(out)
	print("RENDER renderer=%s driver=%s adapter=%s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()])
	var t0 := Time.get_ticks_msec()
	if exclusive:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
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
	if target_h > 0.0:
		scale3d = target_h / float(DisplayServer.window_get_size().y)
	_apply_scale()
	print("RENDER display: window %s screen %s scale %.2f, viewport texture %s, 3D scale %.2f (3D %s)" % [DisplayServer.window_get_size(), DisplayServer.screen_get_size(),
		DisplayServer.screen_get_scale(), root.get_viewport().get_texture().get_size(), root.get_viewport().scaling_3d_scale,
		Vector2(root.get_viewport().get_texture().get_size()) * root.get_viewport().scaling_3d_scale])
	# launch-to-title: engine start (Time ticks start with the process) to the title screen being up
	frametimes["launch_to_title_ms"] = Time.get_ticks_msec()
	print("LAUNCH to title %d ms (quality %s, renderer %s)" % [Time.get_ticks_msec(), main.ENV.load_quality(), RenderingServer.get_current_rendering_method()])
	w = main.get_node("World")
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
		for kv in [["build", "female"], ["skin_tone", 5], ["hair", "curls"], ["hair_colour", 0], ["face", "glasses"], ["outfit", "flannel"]]:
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
	_cont_on = false
	frametimes["continue_to_play_ms"] = Time.get_ticks_msec() - tc
	frametimes["continue_frames"] = _cont_stats
	print("CONTINUE to play %d ms" % (Time.get_ticks_msec() - tc))
	hide_ui = true
	await frames(5)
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
		pose(at, g(Vector2(b3[0], b3[2])) + Vector3.UP * b3[1], float(f[3]) if f.size() > 3 else 65.0)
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
		await settle()
		var wl: Node = main.get_node_or_null("World")
		if wl:
			print("RENDER look %s: lit lamps %d cobras %d porches %d night_on %s" % [f[0], wl.lit_lamps, wl.lit_cobras, wl.lit_porches, wl.night_on])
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

	if want("hud_touch") or want("hud_prompt") or want("hud_map"):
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
			shot("hud_map_" + z[1])
		if main.map.aerial_available():  # the Aerial toggle on (docs/CHECKPOINT-aerial.md), mid and close over downtown
			main.map.set_aerial(true, false)
			for z in [[4.0, "aerial"], [12.0, "aerial_close"]]:
				main.map.zoom = z[0]
				main.map.focus = Vector2(120, -450)
				main.map._view()
				await settle(1.0)
				shot("hud_map_" + z[1])
			main.map.set_aerial(false, false)
		main.map.visible = false
