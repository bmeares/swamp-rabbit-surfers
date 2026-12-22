# b34 (Bennett, 2.12.0: "When biking on street, the blue navigation arrows flicker" / "When biking, the street lights
# flash and flicker (just like navigation arrows)"). Rides the real rider, on a bike, at night, up S Main St along a
# guide route, through the real physics (CharacterBody3D, colliders, the follow camera) and the real guide / lamp pool,
# and measures per rendered frame what the renderer would draw:
#   - arrows: the MultiMesh instance -> arrow mapping (an instance index that changes arrow mid-flight is drawn, under
#     physics interpolation, between the two arrows' spots), visible-count / visibility toggles, opacity pops, and the
#     interpolated draw position of every instance vs. its arrow's true spot;
#   - lamps: per pool retarget, how many lights jump to another lamp (teleports), how many lamps switch on / off at once
#     (pops), and under interpolation how far a light is drawn from any lamp (a light sliding between two lamps);
#   - Mobile renderer light budget: omni / spot lights whose range touches each street piece near the rider (the Mobile
#     renderer lights a mesh with at most 8 of each; more and pieces drop lights);
#   - the camera's per-frame step (judder).
# Headless, from game/ (two configs: desktop High = 60 Hz ticks, no interpolation; Deck / Low = 30 Hz + interpolation):
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 90 --path . -s ../tools/check_b34_flicker.gd -- --cam [--deck] [--strict]
# --strict exits 1 when a calm-ness bound fails (used after the fix).
extends SceneTree

var main: Node
var w: Node
var p: CharacterBody3D
var guide
var deck := false
var strict := false
var fails := 0

func check(ok: bool, what: String):
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a == "--deck": deck = true
		elif a == "--strict": strict = true
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	while main.menus == null or main.menus.title_ui == null:
		await process_frame
	var tw := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < tw:
		await process_frame
	main.save = {"bucks": 0, "owned": ["bike"], "found": [], "free_play": false, "time": {"season": "fall", "hour": 21.25, "frozen": true}}
	var done := [false]
	var go := func(): await main.begin(false); done[0] = true
	go.call()
	var tb := Time.get_ticks_msec()
	while not done[0] and Time.get_ticks_msec() - tb < 240000:
		await process_frame
	print("B34 begin %s after %d s" % ["done" if done[0] else "TIMED OUT", (Time.get_ticks_msec() - tb) / 1000])
	w = main.get_node("World")
	p = main.me()
	guide = main.lifestyle.guide
	# the tier's physics: desktop High = 60 Hz, no interpolation; Deck / Low = 30 Hz + interpolation (main._apply_physics_tier)
	Engine.physics_ticks_per_second = 30 if deck else 60
	Engine.max_physics_steps_per_frame = 3 if deck else 8
	physics_interpolation = deck
	main.env.load_state({"season": "fall", "hour": 21.25, "frozen": true})
	var wx = root.get_node_or_null("Weather")
	if wx: wx.force("clear")
	# the rider on a bike at the foot of S Main St, a guide target 400 m up the street
	var start := Vector2(186.0, -560.0)
	var goal := Vector2(96.6, -212.3)
	p.allowed = ["walk", "bike"]
	p.mode = "bike"
	p.parked = false
	p.global_position = main.ground(start) + Vector3.UP * 0.4
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.reset_physics_interpolation()
	main.save["mission_guidance_hidden"] = false
	guide.timer = 1e9  # keep our target (the story marks would replace it every 0.25 s)
	guide.target = main.ground(goal)
	for i in 30: await process_frame
	for i in 600:
		if guide.road.ready and guide.road.path.size() > 1: break
		await process_frame
	print("B34 route ready=%s nodes=%d len=%.0f m night=%.2f lamps=%d/%d cobras=%d renderer=%s ticks=%d interp=%s" % [guide.road.ready,
		guide.road.path.size(), guide.road.length(), float(main.env.night), w.lit_lamps, w.lamp_pool.size(), w.lit_cobras,
		RenderingServer.get_current_rendering_method(), Engine.physics_ticks_per_second, physics_interpolation])
	await _ride()
	print("B34 FLICKER %s (%d fails)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails and strict else 0)

# ---- the ride ------------------------------------------------------------------------------------------------------
var _steer_on := false
func _steer():  # each physics tick, before the rider's own tick: face a point 8 m ahead on the route, pedal
	if not _steer_on or not guide.road.ready or guide.road.path.size() < 2:
		return
	var at := Vector2(p.global_position.x, p.global_position.z)
	var aim: Vector2 = guide.road.sample(guide.road.progress + 8.0, 3.0)[0]
	var d := aim - at
	if d.length() > 0.5:
		var want := atan2(-d.x, -d.y)
		p.rotation.y = lerp_angle(p.rotation.y, want, 0.25)
	_snap_prev()

# physics interpolation as the renderer does it: the state at the last tick is "prev", what _process writes is "curr"
var _mm_prev := {}     # instance index -> Vector3 at the last tick
var _light_prev := {}  # light -> Vector3 at the last tick
func _snap_prev():
	var mm: MultiMesh = guide.road_arrows.multimesh
	_mm_prev.clear()
	for i in mm.visible_instance_count:
		_mm_prev[i] = mm.get_instance_transform(i).origin
	_light_prev.clear()
	for l in w.lamp_pool + w.cobra_pool + w.porch_pool:
		if l.visible: _light_prev[l] = l.global_position

func _ride():
	physics_frame.connect(_steer)
	_steer_on = true
	Input.action_press("move_forward")
	var st := {"frames": 0, "arrow_remap": 0, "arrow_remap_frames": 0, "arrow_draw_err_max": 0.0, "arrow_draw_err_frames": 0,
		"arrow_alpha_pop": 0.0, "arrow_count_jumps": 0, "arrow_vis_toggles": 0, "arrows_shown_max": 0,
		"lamp_retargets": 0, "lamp_teleports": 0, "lamp_pops": 0, "lamp_pops_max": 0, "lamp_slide_max": 0.0, "lamp_slide_frames": 0,
		"omni_per_piece_max": 0, "spot_per_piece_max": 0, "over_budget_frames": 0, "budget_flips": 0,
		"cam_step_cv": 0.0, "speed_max": 0.0}
	var prev_ids := {}        # instance index -> arrow id last frame
	var prev_alpha := {}      # arrow id -> alpha last frame
	var prev_n := -1
	var prev_vis := true
	var prev_lamp := {}       # light -> lamp spot it served (Vector3) at the last retarget
	var prev_lit := {}        # lamp spot (snapped key) -> true
	var prev_over := false
	var cam_steps: Array[float] = []
	var last_cam := Vector3.INF
	var pieces: Array = []
	var t_end := Time.get_ticks_msec() + 0
	var lamp_pos_all: Array = []
	for k in w.lamp_grid: for h in w.lamp_grid[k]: lamp_pos_all.append(h)
	for f in int(32.0 * 90.0):  # ~32 s of riding at 90 fps
		await process_frame
		var dt := 1.0 / 90.0
		st.frames += 1
		st.speed_max = maxf(st.speed_max, p.speed)
		var frac := Engine.get_physics_interpolation_fraction() if physics_interpolation else 1.0
		# --- arrows
		var mm: MultiMesh = guide.road_arrows.multimesh
		var n := mm.visible_instance_count
		st.arrows_shown_max = maxi(st.arrows_shown_max, n)
		var vis: bool = guide.road_arrows.is_visible_in_tree()
		if vis != prev_vis: st.arrow_vis_toggles += 1
		prev_vis = vis
		if prev_n >= 0 and absi(n - prev_n) > 1: st.arrow_count_jumps += 1
		prev_n = n
		var live: Array = guide.arrows
		var ids := {}
		var remap := 0
		var err_max := 0.0
		for ar: Dictionary in live:
			var i: int = ar.slot  # the instance this arrow owns for its whole life
			ids[i] = ar.id
			if prev_ids.has(i) and prev_ids[i] != ar.id and float(ar.a) > 0.02: remap += 1
			if guide.road_arrows.is_physics_interpolated() and _mm_prev.has(i):  # where the renderer draws instance i this frame
				var drawn: Vector3 = (_mm_prev[i] as Vector3).lerp(mm.get_instance_transform(i).origin, frac)
				var e := drawn.distance_to(ar.pos) * float(ar.a)
				err_max = maxf(err_max, e)
			if prev_alpha.has(ar.id): st.arrow_alpha_pop = maxf(st.arrow_alpha_pop, absf(float(ar.a) - float(prev_alpha[ar.id])))
		prev_alpha.clear()
		for ar in live: prev_alpha[ar.id] = ar.a
		prev_ids = ids
		st.arrow_remap += remap
		if remap > 0: st.arrow_remap_frames += 1
		st.arrow_draw_err_max = maxf(st.arrow_draw_err_max, err_max)
		if err_max > 0.25: st.arrow_draw_err_frames += 1
		# --- lamps: a retarget happened when any pool light's spot changed
		var cur_lamp := {}
		var cur_lit := {}
		for l in w.lamp_pool + w.cobra_pool + w.porch_pool:
			if l.visible and l.light_energy > 0.001:
				cur_lamp[l] = l.global_position
				cur_lit[l.global_position.snapped(Vector3.ONE * 0.5)] = true
				if physics_interpolation and _light_prev.has(l):
					var drawn: Vector3 = (_light_prev[l] as Vector3).lerp(l.global_position, frac)
					var slide := drawn.distance_to(l.global_position)
					st.lamp_slide_max = maxf(st.lamp_slide_max, slide)
					if slide > 0.5: st.lamp_slide_frames += 1
		var changed := false
		var tele := 0
		for l in cur_lamp:
			if prev_lamp.has(l) and (prev_lamp[l] as Vector3).distance_to(cur_lamp[l]) > 0.5:
				tele += 1; changed = true
		var pops := 0
		for k in cur_lit: if not prev_lit.has(k): pops += 1
		for k in prev_lit: if not cur_lit.has(k): pops += 1
		if pops > 0: changed = true
		if changed and not prev_lit.is_empty():
			st.lamp_retargets += 1
			st.lamp_teleports += tele
			st.lamp_pops += pops
			st.lamp_pops_max = maxi(st.lamp_pops_max, pops)
		prev_lamp = cur_lamp
		prev_lit = cur_lit
		# --- Mobile per-mesh light budget on the street pieces round the rider (every 9th frame: it walks the tree)
		if f % 9 == 0:
			pieces = w.find_children("streets*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree() and m.global_position.distance_to(p.global_position) < 400.0)
			var lights: Array = []
			for l in root.find_children("*", "Light3D", true, false):
				if (l is OmniLight3D or l is SpotLight3D) and l.is_visible_in_tree() and l.light_energy > 0.0:
					lights.append(l)
			var over := false
			for m: MeshInstance3D in pieces:
				var bb: AABB = m.global_transform * m.get_aabb()
				if bb.get_center().distance_to(p.global_position) > 60.0 + bb.size.length() * 0.5: continue
				var no := 0
				var ns := 0
				var who: Array = []
				for l: Light3D in lights:
					var r: float = l.omni_range if l is OmniLight3D else l.spot_range
					var c: Vector3 = l.global_position
					var q := Vector3(clampf(c.x, bb.position.x, bb.end.x), clampf(c.y, bb.position.y, bb.end.y), clampf(c.z, bb.position.z, bb.end.z))
					if q.distance_to(c) <= r:
						if l is OmniLight3D: no += 1
						else: ns += 1
						who.append("%s %s r%.1f" % [str(l.get_path()).trim_prefix("/root/Main/"), c.round(), r])
				st.omni_per_piece_max = maxi(st.omni_per_piece_max, no)
				st.spot_per_piece_max = maxi(st.spot_per_piece_max, ns)
				if no > 8 or ns > 8:
					if not over and st.over_budget_frames < 3: print("B34 too many lamps on ", m.name, " ", bb, ": ", who)
					over = true
			if over: st.over_budget_frames += 1
			if over != prev_over: st.budget_flips += 1
			prev_over = over
		# --- camera judder: the drawn camera's step this frame
		var cpos: Vector3 = (p.cam.get_global_transform_interpolated().origin if physics_interpolation else p.cam.global_position) if p.cam else p.cam_xf.origin
		if last_cam.is_finite() and p.speed > 4.0: cam_steps.append(cpos.distance_to(last_cam))
		last_cam = cpos
		if f % 450 == 0:
			print("B34 t=%.1f s pos=%s speed=%.1f progress=%.0f/%.0f arrows=%d lit=%d+%d+%d" % [f / 90.0, p.global_position.snapped(Vector3.ONE * 0.1),
				p.speed, guide.road.progress, guide.road.length(), n, w.lit_lamps, w.lit_cobras, w.lit_porches])
	Input.action_release("move_forward")
	_steer_on = false
	if cam_steps.size() > 10:
		var mean := 0.0
		for s in cam_steps: mean += s
		mean /= cam_steps.size()
		var v := 0.0
		for s in cam_steps: v += (s - mean) * (s - mean)
		st.cam_step_cv = sqrt(v / cam_steps.size()) / maxf(mean, 1e-6)
		st["cam_step_mean"] = mean
	print("B34 STATS deck=%s %s" % [deck, st])
	check(st.speed_max > 5.0, "rode the bike (top speed %.1f m/s)" % st.speed_max)
	check(st.arrows_shown_max >= 6, "arrows on the route (max %d)" % st.arrows_shown_max)
	check(st.arrow_remap == 0, "no MultiMesh instance changes arrow while drawn (%d remaps in %d frames)" % [st.arrow_remap, st.arrow_remap_frames])
	check(st.arrow_draw_err_max < 0.25, "interpolated arrows drawn on their spot (max error %.2f m, %d frames > 0.25 m)" % [st.arrow_draw_err_max, st.arrow_draw_err_frames])
	check(st.arrow_vis_toggles == 0, "arrows never toggle visibility (%d)" % st.arrow_vis_toggles)
	check(st.arrow_alpha_pop <= 1.8 / 90.0 + 1e-3, "arrow opacity fades (max step %.3f/frame)" % st.arrow_alpha_pop)
	check(st.lamp_teleports == 0, "a lit lamp light never jumps to another lamp (%d jumps in %d retargets)" % [st.lamp_teleports, st.lamp_retargets])
	check(st.lamp_slide_max < 0.5, "interpolated lamp lights never slide between lamps (max %.1f m, %d frames)" % [st.lamp_slide_max, st.lamp_slide_frames])
	check(st.over_budget_frames == 0, "street pieces within the Mobile 8 omni / 8 spot budget (max %d omni / %d spot, %d samples over, %d flips)" % [
		st.omni_per_piece_max, st.spot_per_piece_max, st.over_budget_frames, st.budget_flips])
