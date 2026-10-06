extends Node3D
# b36 DISTRICT: "Build the District", a SimCity / MySims-style placement mode over the real lot
# (docs/CHECKPOINT-b36-district.md). district.gd start_build() creates it; it owns an isometric camera, a ground cursor,
# task markers, the animations, and district/build_ui.gd (lifestyle.panel while open, so the game treats it as a screen).
# Stages (district.json "stages"): clear (the lot is already closed and empty: tear up the asphalt in drainage order,
# wrecking ball the pole stands, kiosks and old buildings, bulldozers push the asphalt into piles, dump trucks haul it) -> dig (each garage bay) -> build (place the four buildings; the highlighted pad earns a star, any clear
# spot works) -> park (lawns, trees, the paths to Falls Park and the Reedy, the overlook) -> the reveal.
# Every action is saved at once (district.commit), so leaving at any point resumes there. Nothing can fail; no timer.
#   Keyboard + mouse  mouse aims · click (hold and sweep) works · WASD / arrows pan · Q / E turn · wheel or Z / X zoom ·
#                     R rotate · P pick up a building · U / Ctrl+Z undo · Delete reset this stage · N auto-place · Tab / Shift+Tab next / previous task (or building) · G snap to the pad · H brief · Esc leave
#   Pad / Deck        left stick aim · A works (hold and sweep) · right stick turn / zoom · Y rotate · X snap to the pad ·
#                     LB / RB previous / next task or building · Start brief · B leave
#   Touch             tap a task to work it · drag to pan · pinch to zoom · bar: ◀ ▶ · Rotate · Snap · Place · Leave
const KIT = preload("res://district/district_kit.gd")
const UI_PATH := "res://district/build_ui.gd"
const PROMPTS_PATH := "res://ui/input_prompts.gd"  # loaded at run time: the ui scripts need the autoloads to compile
var PROMPTS: Script
const PITCH := deg_to_rad(-52.0)
const GRID := 2.0
const SNAP_R := 6.0
const MAGNET_R := 1.6           # within this of the pad (and turned to match) the ghost settles exactly on it
const FIT_R := 3.0

var district: Node
var opts := {}
var replay := false
var S: Dictionary = {}           # the working state (the save's district dict; a scratch copy in a replay)
var stage := "clear"
var cam: Camera3D
var target := Vector3.ZERO
var yaw := deg_to_rad(20.0)  # b37: from the Camperdown (park) side, where the buildings are low
var dist := 190.0
var _cam_target := Vector3.ZERO
var _cam_dist := 190.0
var _cam_yaw := 0.0
var cursor := Vector2.ZERO        # world xz
var hover := {}                   # the task under the cursor
var tasks: Array = []
var task_i := -1
var ui: Control
var marker_root: Node3D
var cursor_node: MeshInstance3D
var ghost: Node3D
var ghost_ok := false
var ghost_fit := false
var ghost_iou := 0.0
var ghost_medal := ""
var ghost_reason := ""
var pad_marks: Node3D
var sel_building := ""
var g_u := 0.0
var g_v := 0.0
var g_rot := 0.0
var holding := false
var _hold_cd := 0.0
var _mouse_used := false
var _drag_from := Vector2.INF
var _dragged := false
var _touches := {}
var _pinch0 := 0.0
var _dist0 := 0.0
var busy := 0.0                   # an animation is playing (input still works; the camera eases)
var excavator: Node3D
var _dig_id := ""
var _dig_built_f := {}
var banner_t := 0.0
var finished := false
var _closing := false
var _was_cam: Camera3D
var _rider: Node3D
var _hud_vis := true

func _ready():
	name = "BuildMode"
	PROMPTS = load(PROMPTS_PATH)
	add_to_group("shoulder_capture")  # main.gd: LB / RB pick jobs here, not the map
	add_to_group("map_blockers")
	var main: Node = district.main
	S = district.state() if not replay else {"v": 1, "stage": "clear", "done": {}, "dig": {}, "placed": {}, "paths": {}, "stars": 0, "built": false}
	stage = str(S.stage)
	if stage == "done": stage = "park"  # a save that finished every task but missed the reveal
	_rider = main.me()
	if _rider:
		_rider.parked = true
		_was_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.name = "DistrictCam"
	cam.fov = 40.0
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	marker_root = Node3D.new()
	marker_root.name = "markers"
	add_child(marker_root)
	_make_cursor()
	district.refresh_world(S)
	var c := _site_centre()
	target = Vector3(c.x, district.gy(c), c.y)
	cursor = c
	_cam_target = target
	_cam_dist = dist
	_cam_yaw = yaw
	_place_cam(true)
	ui = load(UI_PATH).new()
	ui.mode = self
	main.lifestyle.close_panel()
	main.lifestyle.layer.add_child(ui)
	main.lifestyle.panel = ui
	if _rider: _rider.parked = true
	_enter_stage(stage, true)
	_sfx("ui_confirm")

func is_capturing_shoulder_input() -> bool:
	return not _closing

func map_blocked() -> String:
	return "" if _closing else "Leave Build the District first (your progress is saved)."

func _site_centre() -> Vector2:
	var c := Vector2.ZERO
	for p in district.ring: c += p
	return c / maxf(1.0, district.ring.size())

func _sfx(n: String, at = null, db := 0.0):
	var a := get_node_or_null("/root/Audio")
	if a and a.has_method("play_event"): a.play_event(n, at, db)

func commit():
	if not replay: district.commit("")

# --- camera ------------------------------------------------------------------------------------------------------------
func _place_cam(instant := false):
	var k := 1.0 if instant else 0.0
	if not instant:
		var dt := get_process_delta_time()
		k = 1.0 - exp(-dt * 6.0)
	_cam_target = _cam_target.lerp(target, k)
	_cam_dist = lerpf(_cam_dist, dist, k)
	_cam_yaw = lerp_angle(_cam_yaw, yaw, k)
	# b37: closer in, the camera tips more top-down, so the tall buildings round the lot never block the work
	var pitch := lerpf(deg_to_rad(-74.0), PITCH, clampf((_cam_dist - 55.0) / 135.0, 0.0, 1.0))
	var off := Vector3(sin(_cam_yaw) * cos(pitch), -sin(pitch), cos(_cam_yaw) * cos(pitch)) * _cam_dist
	cam.global_position = _cam_target + off
	cam.look_at(_cam_target, Vector3.UP)

func focus_on(xz: Vector2, d := -1.0):
	target = Vector3(xz.x, district.gy(xz), xz.y)
	if d > 0.0: dist = d

func _clamp_target():
	var c := _site_centre()
	var q := Vector2(target.x, target.z)
	if q.distance_to(c) > 190.0:
		q = c + (q - c).normalized() * 190.0
	target = Vector3(q.x, district.gy(q), q.y)
	dist = clampf(dist, 45.0, 320.0)

func pan(v: Vector2):  # screen-relative: x right, y up
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var q := Vector2(target.x, target.z) + (right * v.x + fwd * v.y) * dist * 0.012
	target = Vector3(q.x, target.y, q.y)
	_clamp_target()

func ray_ground(screen: Vector2) -> Vector2:
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if absf(d.y) < 1e-3: return cursor
	var y := target.y
	var q := Vector2(o.x, o.z)
	for i in 3:
		var t := (y - o.y) / d.y
		var p := o + d * t
		q = Vector2(p.x, p.z)
		y = district.gy(q)
	return q

# --- the cursor and markers --------------------------------------------------------------------------------------------
func _make_cursor():
	cursor_node = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.2
	tm.outer_radius = 2.8
	tm.rings = 24
	tm.ring_segments = 6
	cursor_node.mesh = tm
	cursor_node.material_override = KIT.flat_mat(Color(1.0, 0.92, 0.6), 0.9, true)
	cursor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cursor_node)

func _refresh_markers():
	for c in marker_root.get_children(): c.free()
	tasks = district.tasks(stage, S) if stage != "done" else []
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.1
	cone.height = 2.0
	cone.radial_segments = 6
	cone.rings = 1
	for t in tasks:
		if t.kind == "building": continue
		var m := MeshInstance3D.new()
		m.mesh = cone
		m.rotation.x = PI
		var col := Color(1.0, 0.85, 0.35) if not t.get("blocked", false) else Color(0.7, 0.7, 0.7)
		if t.kind in ["lawn", "tree", "path", "overlook"]: col = Color(0.55, 0.95, 0.5) if not t.get("blocked", false) else col
		if t.kind == "dig": col = Color(0.95, 0.65, 0.3)
		if t.kind in ["poles", "kiosk", "old"]: col = Color(1.0, 0.6, 0.3)  # the wrecking ball
		if t.kind == "zone": col = Color(1.0, 0.85, 0.35) if not t.get("blocked", false) else Color(0.7, 0.7, 0.7)
		m.material_override = KIT.flat_mat(col, 0.95, true)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var y := _task_top(t)
		m.position = Vector3(t.xz.x, y + 3.5, t.xz.y)
		m.set_meta("id", t.id)
		m.set_meta("y", y + 3.5)
		marker_root.add_child(m)
	if tasks.is_empty(): task_i = -1
	else: task_i = clampi(task_i, 0, tasks.size() - 1)

func _task_top(t: Dictionary) -> float:
	var y: float = district.gy(t.xz)
	match str(t.kind):
		"poles": y += 9.5
		"old":
			for o in district.olds:
				if o.id == t.id: y += float(o.h)
		"kiosk": y += 3.0
	return y

func _pick() -> Dictionary:
	if building_stage(): return {}
	var r := 6.0 + _cam_dist * 0.025
	var best := {}
	var bd := INF
	var l: Vector2 = district.to_local_uv(cursor)
	for t in tasks:
		var d: float = cursor.distance_to(t.xz)
		match str(t.kind):
			"dig":
				for g in district.data.garage.sections:
					if str(g.id) == t.id and _in_rect(l, g.rect): d = 0.0
			"lawn":
				for g in district.data.park.lawns:
					if str(g.id) == t.id and Geometry2D.is_point_in_polygon(l, district.lawn_poly(g)): d = 0.0
			"zone":
				for pid in t.get("members", []):
					var pa: Dictionary = district.patch_by_id(str(pid))
					if not pa.is_empty() and not S.done.has(pid) and _in_rect(l, pa.rect): d = minf(d, 3.0)
			"poles":
				for pid in t.get("members", []):
					if not S.done.has(pid): d = minf(d, cursor.distance_to(_pole_xz(str(pid))))
			"old":
				for o in district.olds:
					if o.id == t.id and Geometry2D.is_point_in_polygon(cursor, o.pts): d = 0.0
		if d < r and d < bd:
			bd = d
			best = t
	return best

static func _in_rect(l: Vector2, r: Array) -> bool:
	return l.x >= float(r[0]) and l.x <= float(r[2]) and l.y >= float(r[1]) and l.y <= float(r[3])

# --- stages ------------------------------------------------------------------------------------------------------------
func stage_info(id: String) -> Dictionary:
	for s in district.data.stages:
		if str(s.id) == id: return s
	return {"id": id, "name": "Opening day", "short": "Open", "brief": ""}

func _enter_stage(id: String, first := false):
	stage = id
	if not replay and district.STAGES.find(str(S.stage)) < district.STAGES.find(id): S.stage = id
	_refresh_markers()
	if ghost: ghost.queue_free()
	ghost = null
	if pad_marks: pad_marks.queue_free()
	pad_marks = null
	match id:
		"clear": focus_on(_site_centre(), 200.0)
		"dig": focus_on(district.to_world_uv(Vector2(92, 86)), 150.0)
		"park": focus_on(district.to_world_uv(Vector2(86, 110)), 170.0)
		_:
			if building_stage():
				focus_on(_site_centre(), 210.0)
				_make_pads()
				_next_building(0)
	_stage_secs = 0.0
	_fails = 0
	_pending_clear = false
	banner_t = 4.5
	if ui: ui.show_banner(stage_info(id), first)
	if tasks.is_empty() and not building_stage(): call_deferred("_stage_cleared")
	elif building_stage() and _remaining_buildings().is_empty(): call_deferred("_stage_cleared")

func building_stage() -> bool:
	return district.is_build_stage(stage)

func _stage_cleared():
	if finished or _closing: return
	var done_id := stage
	_sfx("quest_complete")
	if not replay: district._stage_complete(done_id)
	var on_stage = opts.get("on_stage")
	if on_stage is Callable and on_stage.is_valid(): on_stage.call(done_id)
	var i: int = district.STAGES.find(done_id)
	var nxt: String = district.STAGES[i + 1]
	if str(opts.get("until_stage", "")) == done_id and nxt != "done":
		if ui: ui.flash("%s done. Progress saved." % str(stage_info(done_id).name))
		await get_tree().create_timer(1.6).timeout
		close()
		return
	if nxt == "done":
		_reveal()
		return
	S.stage = nxt
	commit()
	district.refresh_world(S)
	if excavator: excavator.queue_free()
	excavator = null
	_enter_stage(nxt)

# --- input -------------------------------------------------------------------------------------------------------------
func _over_ui(p: Vector2) -> bool:
	return ui != null and ui.over(p)

func _handled():
	get_viewport().set_input_as_handled()

func _input(e: InputEvent):
	if _closing: return
	PROMPTS.note_event(e)
	if ui and ui.summary_open():
		if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_SPACE, KEY_F, KEY_ESCAPE, KEY_KP_ENTER]) or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B]):
			ui.close_summary()
			_handled()
		return
	if e is InputEventScreenTouch:
		_touch(e)
		return
	if e is InputEventScreenDrag:
		_touch_drag(e)
		return
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		_mouse_used = true
		if e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			if e.button_mask & MOUSE_BUTTON_MASK_RIGHT: yaw -= e.relative.x * 0.006
			else: pan(Vector2(-e.relative.x, e.relative.y) * 0.25)
			_handled()
			return
		if not _over_ui(e.position): cursor = ray_ground(e.position)
		return
	if e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		if _over_ui(e.position): return
		if e.pressed:
			match e.button_index:
				MOUSE_BUTTON_LEFT:
					cursor = ray_ground(e.position)
					holding = true
					act()
				MOUSE_BUTTON_WHEEL_UP: dist *= 0.9
				MOUSE_BUTTON_WHEEL_DOWN: dist *= 1.1
				_: return
			_clamp_target()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			holding = false
		_handled()
		return
	if e is InputEventKey:
		var k: int = e.physical_keycode
		if not e.pressed:
			if k in [KEY_SPACE, KEY_ENTER, KEY_F, KEY_KP_ENTER]: holding = false
			return
		match k:
			KEY_SPACE, KEY_ENTER, KEY_F, KEY_KP_ENTER:
				if not e.echo:
					holding = true
					act()
			KEY_Q: yaw += 0.2
			KEY_E: yaw -= 0.2
			KEY_Z, KEY_EQUAL, KEY_KP_ADD:
				if k == KEY_Z and (e.ctrl_pressed or e.meta_pressed):
					if not e.echo: undo()
				else: dist *= 0.88
			KEY_X, KEY_MINUS, KEY_KP_SUBTRACT: dist *= 1.12
			KEY_R: if not e.echo: rotate_ghost(1)
			KEY_TAB: if not e.echo: next_task(-1 if e.shift_pressed else 1)
			KEY_C: if not e.echo: next_task(1)
			KEY_P: if not e.echo: pick_up()
			KEY_U: if not e.echo: undo()
			KEY_BACKSPACE, KEY_DELETE: if not e.echo: reset_stage()
			KEY_N: if not e.echo: auto_place()
			KEY_G: if not e.echo: snap_to_pad()
			KEY_H: if not e.echo and ui: ui.show_banner(stage_info(stage), false)
			KEY_ESCAPE:
				district.main._pause_escape_frame = Engine.get_process_frames()
				if not e.echo: leave()
			KEY_W, KEY_UP, KEY_S, KEY_DOWN, KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT: pass  # polled in _process
			_: return
		_clamp_target()
		_handled()
		return
	if e is InputEventJoypadButton:
		if not e.pressed:
			if e.button_index == JOY_BUTTON_A: holding = false
			_handled()
			return
		match e.button_index:
			JOY_BUTTON_A:
				holding = true
				_mouse_used = false
				act()
			JOY_BUTTON_Y: rotate_ghost(1)
			JOY_BUTTON_BACK: undo()
			JOY_BUTTON_RIGHT_STICK: pick_up()
			JOY_BUTTON_X: snap_to_pad() if building_stage() else next_task(1)
			JOY_BUTTON_LEFT_SHOULDER: next_task(-1)
			JOY_BUTTON_RIGHT_SHOULDER: next_task(1)
			JOY_BUTTON_START: if ui: ui.show_banner(stage_info(stage), false)
			JOY_BUTTON_B:
				district.main._pause_escape_frame = Engine.get_process_frames()
				leave()
			JOY_BUTTON_DPAD_UP: pan(Vector2(0, 6))
			JOY_BUTTON_DPAD_DOWN: pan(Vector2(0, -6))
			JOY_BUTTON_DPAD_LEFT: pan(Vector2(-6, 0))
			JOY_BUTTON_DPAD_RIGHT: pan(Vector2(6, 0))
			_: return
		for action in ["jump", "use", "interact", "cycle_mode", "photo", "map", "pause", "read_book", "bell"]:
			if InputMap.has_action(action): Input.action_release(action)
		_handled()
		return
	if e is InputEventJoypadMotion:
		_handled()

func _touch(e: InputEventScreenTouch):
	if e.pressed:
		if _over_ui(e.position): return
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_drag_from = e.position
			_dragged = false
		elif _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch0 = (ps[0] as Vector2).distance_to(ps[1])
			_dist0 = dist
		_handled()
	else:
		var was_single := _touches.size() == 1
		_touches.erase(e.index)
		if was_single and not _dragged and _drag_from.is_finite():
			var q := ray_ground(e.position)
			if building_stage():
				var before := Vector2(g_u, g_v)
				cursor = q
				_ghost_follow()
				if before.distance_to(Vector2(g_u, g_v)) < 0.1: act()
			else:
				cursor = q
				hover = _pick()
				act()
		_drag_from = Vector2.INF
		_handled()

func _touch_drag(e: InputEventScreenDrag):
	if not _touches.has(e.index): return
	_touches[e.index] = e.position
	if _touches.size() == 1:
		if _drag_from.is_finite() and e.position.distance_to(_drag_from) > 14.0: _dragged = true
		if _dragged: pan(Vector2(-e.relative.x, e.relative.y) * 0.3)
	elif _touches.size() == 2:
		var ps: Array = _touches.values()
		var dd := (ps[0] as Vector2).distance_to(ps[1])
		if _pinch0 > 1.0: dist = clampf(_dist0 * _pinch0 / maxf(dd, 1.0), 45.0, 320.0)
		_dragged = true
	_handled()

var _trig := [false, false]

# RT = Auto-place remaining, LT = Reset this stage (each asks twice); read as edges so a held trigger fires once.
func _poll_triggers():
	if ui and ui.summary_open(): return
	var rt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.7
	var lt := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.7
	if rt and not _trig[0]: auto_place()
	if lt and not _trig[1]: reset_stage()
	_trig = [rt, lt]

func _process(dt: float):
	if _closing: return
	busy = maxf(0.0, busy - dt)
	_confirm_t = maxf(0.0, _confirm_t - dt)
	if not (ui and ui.summary_open()) and not finished: _stage_secs += dt
	if _pending_clear and _anim_jobs <= 0 and busy <= 0.0 and not finished:
		_pending_clear = false
		_stage_cleared()
	_poll_triggers()
	if stage == "clear" and not finished and not (ui and ui.summary_open()):
		S.clear_secs = float(S.get("clear_secs", 0.0)) + dt  # a gentle clock: menus pause it, it only grades the medal
	_hold_cd = maxf(0.0, _hold_cd - dt)
	banner_t = maxf(0.0, banner_t - dt)
	# keyboard pan (polled so it is smooth) and the pad sticks
	var kv := Vector2.ZERO
	if not (ui and ui.summary_open()):
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): kv.y += 1
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): kv.y -= 1
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): kv.x -= 1
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): kv.x += 1
	var ls := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if ls.length() < 0.2: ls = Vector2.ZERO
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if rs.length() < 0.25: rs = Vector2.ZERO
	var mv := kv + ls
	if mv.length() > 0.0:
		_mouse_used = false
		pan(mv.limit_length(1.0) * dt * 70.0)
	if rs != Vector2.ZERO:
		yaw -= rs.x * dt * 1.8
		dist = clampf(dist * (1.0 + rs.y * dt * 1.2), 45.0, 320.0)
	if not _mouse_used and _touches.is_empty():
		cursor = Vector2(target.x, target.z)
	_place_cam()
	# the cursor ring, the hover, the sweep
	if building_stage():
		_ghost_follow()
		hover = {}
	else:
		hover = _pick()
		if holding and _hold_cd <= 0.0 and not hover.is_empty() and hover.kind != "dig":
			act()
		if holding and not hover.is_empty() and hover.kind == "dig":
			_dig_hold(hover, dt)
	var cy: float = district.gy(cursor)
	cursor_node.global_position = Vector3(cursor.x, cy + 0.4, cursor.y)
	var s := 1.0 + _cam_dist / 160.0
	cursor_node.scale = Vector3(s, 1.0, s)
	cursor_node.visible = (not building_stage() or sel_building == "") and not finished
	var now := Time.get_ticks_msec() / 1000.0
	for m in marker_root.get_children():
		var hot: bool = not hover.is_empty() and hover.id == m.get_meta("id")
		var bob := sin(now * 3.0 + m.position.x * 0.1) * 0.5
		m.position.y = float(m.get_meta("y")) + bob + (1.0 if hot else 0.0)
		var k := (1.0 + _cam_dist / 140.0) * (1.5 if hot else 1.0)
		m.scale = Vector3(k, k, k)
	if excavator and is_instance_valid(excavator):
		var arm := excavator.get_node_or_null("arm")
		if arm: arm.rotation.x = sin(now * 2.4) * 0.35 * (1.0 if holding else 0.2)
	if ui: ui.refresh()

# --- the work ----------------------------------------------------------------------------------------------------------
func act():
	if finished: return
	if building_stage():
		if not ghost_ok:  # a click on a placed building picks it up (a blocked spot is no use for placing anyway)
			var under := _placed_under(cursor)
			if under != "":
				pick_up(under)
				return
		place()
		return
	var t := hover if not hover.is_empty() else _pick()
	if t.is_empty():
		return
	if t.get("blocked", false):
		if ui:
			if t.has("why"): ui.flash(str(t.why))
			else:
				match str(t.kind):
					"zone": ui.flash("The zone below this one goes first.")
					"overlook": ui.flash("Finish the path to the Reedy first.")
					_: ui.flash("Not yet.")
		_sfx("ui_back")
		_hold_cd = 0.4
		return
	_hold_cd = 0.16
	match str(t.kind):
		"poles", "kiosk", "old": _do_wreck(t)
		"zone": _do_zone(t)
		"dig":
			_dig_hold(t, 0.35)
			return
		"lawn": _do_lawn(t)
		"tree": _do_tree(t)
		"path": _do_path(t)
		"overlook": _do_overlook(t)
	_after_task()

func _mark(id: String):
	S.done[id] = true
	commit()

func _after_task():
	_refresh_markers()
	if tasks.is_empty(): _pending_clear = true  # the stage ends once the machines are done (_process)

func _node(id: String) -> Node3D:
	var n = district.view.items.get(id)
	return n if n is Node3D and is_instance_valid(n) else null

func _dust_at(p: Vector3, amount := 36, size := 2.2):
	var d := KIT.dust(amount, size)
	add_child(d)
	d.global_position = p
	d.emitting = true
	get_tree().create_timer(2.5).timeout.connect(d.queue_free)

# --- demolition (b37): a wrecking ball, bulldozers and dump trucks; fewer, bigger jobs ----------------------------------
# A job is one tap (or one held sweep). It is saved at once; the machines then play it out, and the stage moves on only when
# every machine has finished (_anim_jobs). No sorting, no towing, nothing to get wrong.
const MS := 1.6  # machine scale: toy-size so the work reads from the isometric camera
const SFX_FALLBACK := {"demo_wrecking_ball": "thunder_distant_1", "demo_bulldozer_push": "step_gravel_1", "demo_debris_crash": "step_gravel_2", "demo_dump_truck_dump": "step_gravel_3"}
var _anim_jobs := 0
var _pending_clear := false

# AUDIO's positional one-shots (Audio.sfx), falling back to the existing events while that API is not there.
func _sfx2(id: String, at = null, db := 0.0):
	var a := get_node_or_null("/root/Audio")
	if a == null: return null
	if a.has_method("sfx"): return a.sfx(id, at, db)
	_sfx(str(SFX_FALLBACK.get(id, "step_gravel_1")), at, db - 3.0)
	return null

func _loop_on(id: String, parent: Node3D):
	var a := get_node_or_null("/root/Audio")
	if a != null and a.has_method("sfx_loop"): return a.sfx_loop(id, parent, -6.0)
	return null

func _loop_off(p):
	var a := get_node_or_null("/root/Audio")
	if p != null and is_instance_valid(p) and a != null and a.has_method("sfx_stop"): a.sfx_stop(p, 0.5)

func _put(n: Node3D, q: Vector2):
	if is_instance_valid(n): n.global_position = Vector3(q.x, district.gy(q) + 0.05, q.y)

func _face(n: Node3D, dir: Vector2):
	if is_instance_valid(n) and dir.length() > 0.01: n.rotation.y = atan2(dir.x, dir.y)

# Drive a machine from a to b (ground-following), facing the way it goes.
func _drive(tw: Tween, n: Node3D, a: Vector2, b: Vector2, secs: float):
	tw.tween_callback(func(): _face(n, b - a))
	tw.tween_method(func(t: float): _put(n, a.lerp(b, t)), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# The way out: a point outside the hoarding nearest to q (the dump trucks come and go by it).
func _gate(q: Vector2) -> Vector2:
	var best := q
	var bd := INF
	var r: PackedVector2Array = district.ring
	for i in r.size():
		var c := Geometry2D.get_closest_point_to_segment(q, r[i], r[(i + 1) % r.size()])
		if c.distance_to(q) < bd:
			bd = c.distance_to(q)
			best = c
	var out := (best - _site_centre()).normalized()
	return best + out * 34.0

func _enter_job():
	_anim_jobs += 1

func _leave_job():
	_anim_jobs = maxi(0, _anim_jobs - 1)

# A dump truck comes in, loads the debris (it lifts into the bed) and leaves.
func _haul(at: Vector2, debris: Array, delay := 0.0):
	var gate := _gate(at)
	var truck := KIT.dump_truck()
	truck.scale = Vector3.ONE * MS
	add_child(truck)
	_put(truck, gate)
	_face(truck, at - gate)
	var stop := at + (gate - at).normalized() * 8.0 * MS
	var tw := truck.create_tween()
	var loop_p := [null]  # a holder: lambdas copy plain variables
	if delay > 0.0: tw.tween_interval(delay)
	tw.tween_callback(func(): loop_p[0] = _loop_on("demo_dump_truck_loop", truck))
	_drive(tw, truck, gate, stop, clampf(gate.distance_to(stop) / 24.0, 0.8, 2.6))
	tw.tween_callback(func():
		_loop_off(loop_p[0])
		_sfx2("demo_debris_crash", Vector3(stop.x, district.gy(stop) + 1.0, stop.y), -2.0)
		var bed: Node3D = truck.get_node_or_null("bed")
		var spot := truck.global_position + Vector3(0, 3.2 * MS, 0) - truck.global_basis.z * 2.0 * MS
		for n in debris:
			if is_instance_valid(n):
				var d: Tween = n.create_tween()
				d.tween_property(n, "global_position", spot, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				d.parallel().tween_property(n, "scale", n.scale * 0.25, 0.55)
				d.tween_callback(n.queue_free)
		if bed:
			var bt := bed.create_tween()
			bt.tween_property(bed, "rotation:x", -0.45, 0.35)
			bt.tween_property(bed, "rotation:x", 0.0, 0.4)
		_dust_at(truck.global_position + Vector3(0, 1.0, 0), 22, 3.0))
	tw.tween_interval(0.9)
	tw.tween_callback(func(): loop_p[0] = _loop_on("demo_dump_truck_loop", truck))
	_drive(tw, truck, stop, gate, clampf(gate.distance_to(stop) / 24.0, 0.8, 2.4))
	tw.tween_callback(func():
		_loop_off(loop_p[0])
		_sfx2("demo_dump_truck_dump", null, -4.0)
		truck.queue_free()
		_leave_job())

func _pending(t: Dictionary) -> Array:
	var out := []
	for m in t.get("members", []):
		if not S.done.has(m): out.append(str(m))
	return out

func _pole_xz(id: String) -> Vector2:
	for p in district.poles:
		if p.id == id: return p.xz
	return Vector2.ZERO

# The wrecking ball: a crawler crane drives in, swings, and the target goes (a pole stand, a pay kiosk, an old building).
func _do_wreck(t: Dictionary):
	var ids := _pending(t)
	if ids.is_empty(): return
	var kind := str(t.kind)
	var targets := []   # {id, xz, node}
	for id in ids:
		var xz: Vector2 = _pole_xz(id) if kind == "poles" else t.xz
		targets.append({"id": id, "xz": xz, "node": _node(id)})
		S.done[id] = true
		district.view.items.erase(id)
	S.done[str(t.id)] = true
	commit()
	_enter_job()
	var w := KIT.wrecker()
	w.scale = Vector3.ONE * MS
	add_child(w)
	var swing: Node3D = w.get_node("swing")
	var first: Vector2 = targets[0].xz
	var from := (first - _site_centre()).normalized()
	if from.length() < 0.1: from = Vector2.RIGHT
	var here: Vector2 = first + from * 30.0
	_put(w, here)
	var tw := w.create_tween()
	var loop_p := [null]  # a holder: lambdas copy plain variables
	var debris := []
	for tg in targets:
		var pt: Vector2 = tg.xz
		var dir := (pt - here).normalized()
		var stand := pt - dir * 12.5 * MS
		var node: Node3D = tg.node
		tw.tween_callback(func(): loop_p[0] = _loop_on("demo_dump_truck_loop", w))  # the crane's own engine
		_drive(tw, w, here, stand, clampf(here.distance_to(stand) / 22.0, 0.35, 1.2))
		tw.tween_callback(func(): _loop_off(loop_p[0]))
		tw.tween_property(swing, "rotation:x", 0.85, 0.28).set_trans(Tween.TRANS_SINE)
		var hits := 2 if kind == "old" else 1
		for h in hits:
			tw.tween_property(swing, "rotation:x", -0.34, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(func(): _hit(kind, pt, dir, node, debris))
			if h < hits - 1: tw.tween_property(swing, "rotation:x", 0.7, 0.3)
		tw.tween_property(swing, "rotation:x", 0.0, 0.25)
		here = stand
	tw.tween_callback(func():
		var centre := Vector2.ZERO
		for tg in targets: centre += tg.xz
		centre /= float(targets.size())
		_haul(centre, debris, 0.1)
		var out := create_tween()
		var n2 := w
		out.tween_interval(0.5)
		_drive(out, w, here, here + (here - _site_centre()).normalized() * 50.0, 1.5)
		out.tween_callback(func():
			if is_instance_valid(n2): n2.queue_free()))

func _hit(kind: String, pt: Vector2, dir: Vector2, node: Node3D, debris: Array):
	var at := Vector3(pt.x, district.gy(pt) + 3.0, pt.y)
	_sfx2("demo_wrecking_ball", at)
	_dust_at(at, 30, 3.0)
	if kind == "poles":
		if is_instance_valid(node):
			node.rotation.y = atan2(dir.x, dir.y)
			var tw := node.create_tween()
			tw.tween_property(node, "rotation:x", deg_to_rad(84.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(func():
				_sfx2("demo_debris_crash", node.global_position, -6.0)
				_dust_at(node.global_position + node.global_basis.y * 5.0, 18, 1.6))
			debris.append(node)
	elif kind == "kiosk":
		if is_instance_valid(node):
			var tw2 := node.create_tween()
			tw2.tween_property(node, "global_position", node.global_position + Vector3(dir.x * 5.0, 2.5, dir.y * 5.0), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw2.parallel().tween_property(node, "rotation:x", 1.3, 0.4)
			tw2.tween_property(node, "global_position:y", district.gy(pt) + 0.4, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw2.tween_callback(func(): _sfx2("demo_debris_crash", node.global_position, -4.0))
			debris.append(node)
	else:  # an old building: the walls come in, a heap is left
		if is_instance_valid(node):
			var cs = node.get_meta("collider", null)
			if cs is CollisionShape3D and is_instance_valid(cs): cs.disabled = true
			var base: float = node.get_meta("base", 0.0)
			for k in 3: _dust_at(Vector3(pt.x + (k - 1) * 6.0, base + 2.0, pt.y), 46, 5.0)
			var pivot := Node3D.new()
			add_child(pivot)
			pivot.global_position = Vector3(0, base, 0)
			node.reparent(pivot)
			var tw3 := pivot.create_tween()
			tw3.tween_property(pivot, "scale:y", 0.02, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw3.tween_callback(pivot.queue_free)
			var heap := KIT.rubble(5.0, int(abs(pt.x)), Color("8a8579"))
			heap.position = Vector3(pt.x, district.gy(pt), pt.y)
			add_child(heap)
			debris.append(heap)
			_sfx2("demo_debris_crash", at, -2.0)

# The bulldozer: drives patch to patch across the zone, tears each up and pushes it into one pile; a dump truck hauls the pile.
func _do_zone(t: Dictionary):
	var ids := _pending(t)
	if ids.is_empty(): return
	var pats := []
	for id in ids:
		var pa: Dictionary = district.patch_by_id(id)
		if not pa.is_empty(): pats.append(pa)
		S.done[id] = true
	S.done[str(t.id)] = true
	commit()
	if pats.is_empty(): return
	_enter_job()
	var low: Dictionary = pats[0]
	for pa in pats:
		if float(pa.y) < float(low.y): low = pa
	var pile_xz: Vector2 = low.xz
	pats.sort_custom(func(a, b): return a.xz.distance_to(pile_xz) > b.xz.distance_to(pile_xz))
	var dz := KIT.bulldozer()
	dz.scale = Vector3.ONE * MS
	add_child(dz)
	var first: Vector2 = pats[0].xz
	var away := (first - pile_xz).normalized()
	if away.length() < 0.1: away = Vector2.RIGHT
	var here: Vector2 = first + away * 26.0
	_put(dz, here)
	var pile := KIT.rubble(3.2, int(abs(pile_xz.x)))
	add_child(pile)
	pile.position = Vector3(pile_xz.x, district.gy(pile_xz), pile_xz.y)
	pile.scale = Vector3.ONE * 0.05
	var tw := dz.create_tween()
	var loop_p := [null]  # a holder: lambdas copy plain variables
	var blade: Node3D = dz.get_node("blade")
	tw.tween_callback(func(): loop_p[0] = _loop_on("demo_bulldozer_loop", dz))
	var k := 0
	for pa in pats:
		var pq: Vector2 = pa.xz
		var pid := str(pa.id)
		_drive(tw, dz, here, pq, clampf(here.distance_to(pq) / 20.0, 0.3, 0.9))
		tw.tween_callback(func():
			_sfx2("demo_bulldozer_push", Vector3(pq.x, district.gy(pq), pq.y), -3.0)
			_dust_at(Vector3(pq.x, district.gy(pq) + 0.5, pq.y), 28, 6.0)
			var old := _node(pid)
			if old: old.queue_free()
			var torn: Node3D = district.view._patch(pa, true)
			district.view.add_child(torn)
			district.view.items[pid] = torn
			# the broken asphalt rides the blade to the pile
			var chunk := KIT.rubble(2.4, k)
			add_child(chunk)
			chunk.global_position = Vector3(pq.x, district.gy(pq), pq.y)
			var ct := chunk.create_tween()
			ct.tween_property(chunk, "global_position", Vector3(pile_xz.x, district.gy(pile_xz) + 0.8, pile_xz.y), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			ct.tween_callback(chunk.queue_free)
			var pt2 := pile.create_tween()
			pt2.tween_property(pile, "scale", Vector3.ONE * minf(1.0, 0.3 + 0.7 * float(k + 1) / float(pats.size())), 0.5).set_delay(0.5)
			blade.rotation.x = 0.12)
		tw.tween_property(blade, "rotation:x", -0.12, 0.2)
		_drive(tw, dz, pq, pile_xz + (pq - pile_xz).normalized() * 5.0, 0.4)
		tw.tween_callback(func(): blade.rotation.x = 0.0)
		here = pile_xz + (pq - pile_xz).normalized() * 5.0
		k += 1
	tw.tween_callback(func():
		_loop_off(loop_p[0])
		_haul(pile_xz + Vector2(0, 0), [pile], 0.2)
		var out := create_tween()
		out.tween_interval(0.4)
		_drive(out, dz, here, here + (here - _site_centre()).normalized() * 6.0, 1.0)
		out.tween_callback(func():
			if is_instance_valid(dz): dz.queue_free()))

func _dig_hold(t: Dictionary, dt: float):
	var id := str(t.id)
	var f := clampf(float(S.dig.get(id, 0.0)) + dt / 1.6, 0.0, 1.0)
	S.dig[id] = f
	if excavator == null or _dig_id != id:
		if excavator: excavator.queue_free()
		excavator = KIT.excavator()
		add_child(excavator)
		_dig_id = id
		var q: Vector2 = t.xz
		excavator.global_position = Vector3(q.x, district.gy(q) + 0.1, q.y)
		excavator.rotation.y = yaw + PI
	var step := floorf(f * 4.0) / 4.0
	if step != float(_dig_built_f.get(id, -1.0)):
		_dig_built_f[id] = step
		var old := _node(id)
		var g := {}
		for s in district.data.garage.sections:
			if str(s.id) == id: g = s
		if old: old.queue_free()
		var nn: Node3D = district.view.dig_node(g, step if f < 1.0 else 1.0)
		district.view.add_child(nn)
		district.view.items[id] = nn
		_sfx("step_gravel_%d" % (1 + int(step * 4.0) % 4), Vector3(t.xz.x, district.gy(t.xz), t.xz.y))
		_dust_at(Vector3(t.xz.x, district.gy(t.xz) + 1.0, t.xz.y), 20, 5.0)
		commit()
	if f >= 1.0:
		holding = false
		if excavator: excavator.queue_free()
		excavator = null
		_dig_id = ""
		if ui: ui.flash("Bay dug: room for %d cars below." % int(float(district.data.garage.spaces) / district.data.garage.sections.size()))
		commit()
		_after_task()

func _grow(n: Node3D, pivot_xf: Transform3D, axis := "x", secs := 0.9, trans := Tween.TRANS_SINE):
	var pivot := Node3D.new()
	pivot.name = "grow_" + n.name
	district.view.add_child(pivot)
	pivot.global_transform = pivot_xf
	n.reparent(pivot)
	pivot.scale = Vector3(0.02 if axis == "x" else 1.0, 0.02 if axis in ["y", "all"] else 1.0, 0.02 if axis == "all" else 1.0)
	if axis == "all": pivot.scale = Vector3.ONE * 0.02
	var tw := create_tween()
	tw.tween_property(pivot, "scale", Vector3.ONE, secs).set_trans(trans).set_ease(Tween.EASE_OUT)

func _do_lawn(t: Dictionary):
	_mark(t.id)
	var l := {}
	for g in district.data.park.lawns:
		if str(g.id) == t.id: l = g
	var n: Node3D = district.view.lawn_node(l)
	district.view.add_child(n)
	district.view.items[t.id] = n
	var lp: PackedVector2Array = district.lawn_poly(l)
	var lo := lp[0]
	for q in lp: lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
	var a: Vector2 = district.to_world_uv(lo)
	_grow(n, Transform3D(district.frame.basis, Vector3(a.x, district.gy(a), a.y)), "x", 1.1)
	_sfx("step_grass_2", Vector3(t.xz.x, district.gy(t.xz), t.xz.y))
	if not district.view.items.has("plaza"):
		district.view._plaza()

func _do_tree(t: Dictionary):
	_mark(t.id)
	var i := int(str(t.id).trim_prefix("tree_"))
	var n: Node3D = district.view.tree_node(i)
	district.view.add_child(n)
	district.view.items[t.id] = n
	_grow(n, Transform3D(Basis(), n.global_position), "all", 1.3, Tween.TRANS_ELASTIC)
	_sfx("leaves_rustle_fall", n.global_position, -6.0)
	_dust_at(n.global_position + Vector3(0, 0.5, 0), 10, 0.8)

func _do_path(t: Dictionary):
	var pid := str(t.path)
	var k := int(S.paths.get(pid, 0)) + 1
	var p := {}
	for pp in district.data.park.paths:
		if str(pp.id) == pid: p = pp
	# the grade check: a leg steeper than 1:12 is refused (free retry: another way works)
	var from_uv: Vector2 = district._v2(p.nodes[k - 1])
	var to_uv: Vector2 = district._v2(t.uv) if t.get("decoy", false) else district._v2(p.nodes[k])
	var grade: float = district.path_grade(from_uv, to_uv)
	var lim := float(district.data.park.get("max_grade", 0.0833))
	if t.get("decoy", false) and grade > lim:
		S.path_missteps = int(S.get("path_missteps", 0)) + 1
		if ui: ui.flash("Too steep: a %d%% grade. Paths stay under 1:12 (8%%) so strollers and wheelchairs can use them. Try another way." % roundi(grade * 100.0))
		_sfx("ui_back")
		_hold_cd = 0.6
		_show_grade(from_uv, to_uv, false)
		return
	if t.get("decoy", false):  # a decoy that turned out gentle (the ground changed): fine, take the planned leg
		pass
	S.paths[pid] = k
	commit()
	_show_grade(from_uv, district._v2(p.nodes[k]), true)
	var n: Node3D = district.view.path_node(p, k)
	district.view.add_child(n)
	district.view.items[t.id] = n
	var a: Vector2 = n.get_meta("a")
	var b: Vector2 = n.get_meta("b")
	var dir := (b - a).normalized()
	_grow(n, Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(a.x, district.gy(a), a.y)), "x", 0.8)
	_sfx("step_gravel_3", Vector3(b.x, district.gy(b), b.y))
	if k == p.nodes.size() - 1 and ui: ui.flash("%s: connected!" % str(p.end_label))
	focus_on(b)

# A short-lived dashed line for the leg just tried: green when it is gentle, red when it is too steep.
func _show_grade(a: Vector2, b: Vector2, ok: bool):
	var st := KIT.begin()
	var wa: Vector2 = district.to_world_uv(a)
	var wb: Vector2 = district.to_world_uv(b)
	var n := maxi(2, int(wa.distance_to(wb) / 3.0))
	for i in n:
		if i % 2 == 1: continue
		KIT.ribbon(st, [wa.lerp(wb, float(i) / n), wa.lerp(wb, float(i + 1) / n)], 1.2, Callable(district, "gy"), 0.5, Color.WHITE, 3.0)
	var mi := KIT.mesh_node(st, KIT.flat_mat(Color(0.5, 0.95, 0.5) if ok else Color(1.0, 0.4, 0.3), 0.85, true), "grade", false)
	add_child(mi)
	get_tree().create_timer(2.5).timeout.connect(mi.queue_free)

func _do_overlook(t: Dictionary):
	_mark(t.id)
	var n: Node3D = district.view.overlook_node()
	district.view.add_child(n)
	district.view.items["overlook"] = n
	_grow(n, Transform3D(Basis(), n.global_position), "all", 1.0, Tween.TRANS_BACK)
	_sfx("park_discovered", n.global_position)
	if ui: ui.flash("The Reedy River overlook is open.")

# --- the build stage ---------------------------------------------------------------------------------------------------
# b37 (Bennett: "I cannot fit the buildings, the game cannot progress"): every building always has a home. A placement is only
# confirmed when every building still to place can still be placed (district.plan_layout); a placed building can be picked up
# (click it, P, R3 or the Pick up button) and moved or turned; Undo steps back; "Reset this stage" picks the stage's buildings
# up; "Auto-place remaining" appears after a while (or after a few blocked tries) and puts the rest where they fit.
var _undo: Array = []
var _clear_token := 0
var _stage_secs := 0.0
var _fails := 0
var _confirm := ""                # "reset" or "auto": waiting for the second press
var _confirm_t := 0.0
var _snap_i := 0
var _locked := Vector3(INF, INF, 0.0)   # a snapped spot the ghost holds until the cursor moves away
var ghost_warn := ""
var _warn_key := ""
var _plan_cache := {}

func _owed() -> Array:
	var out := []
	var si: int = district.STAGES.find(stage)
	for b in district.data.buildings:
		if S.placed.has(b.id): continue
		if district.STAGES.find(str(b.stage)) <= si: out.append(str(b.id))
	return out

func _remaining_buildings() -> Array:
	return _owed()

func _make_pads():
	if pad_marks: pad_marks.free()
	pad_marks = Node3D.new()
	pad_marks.name = "pads"
	add_child(pad_marks)
	var owed := _owed()
	for id in district.unplaced_ids(S.placed):
		var mine: bool = id in owed
		var b: Dictionary = district.spec(id)
		var st := KIT.begin()
		var pad := Vector2(float(b.pad.u), float(b.pad.v))
		for poly in KIT.footprints(b):
			var w := []
			for q in poly: w.append(district.to_world_uv(pad + q))
			w.append(w[0])
			KIT.ribbon(st, w, 1.0 if mine else 0.6, Callable(district, "gy"), 0.3, Color(1, 1, 1), 3.0)
		var mi := KIT.mesh_node(st, KIT.flat_mat(Color(1.0, 0.85, 0.4) if mine else Color(0.85, 0.9, 0.95), 0.85 if mine else 0.45, true), "pad_" + id, false)
		mi.set_meta("id", id)
		pad_marks.add_child(mi)
		if mine:
			var lbl := Label3D.new()
			lbl.text = str(b.name)
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.font_size = 96
			lbl.pixel_size = 0.05
			lbl.outline_size = 18
			lbl.modulate = Color(1.0, 0.93, 0.75)
			lbl.outline_modulate = Color(0.1, 0.16, 0.13)
			lbl.no_depth_test = true
			var cw: Vector2 = district.to_world_uv(pad)
			lbl.position = Vector3(cw.x, district.gy(cw) + 8.0, cw.y)
			lbl.set_meta("id", id)
			pad_marks.add_child(lbl)
	# park land, outlined so the player sees where buildings cannot go
	var st2 := KIT.begin()
	for l in district.data.park.lawns:
		var w2 := []
		for q in district.lawn_poly(l): w2.append(district.to_world_uv(q))
		w2.append(w2[0])
		KIT.ribbon(st2, w2, 0.6, Callable(district, "gy"), 0.25, Color(1, 1, 1), 3.0)
	pad_marks.add_child(KIT.mesh_node(st2, KIT.flat_mat(Color(0.5, 0.9, 0.45), 0.7, true), "park_land", false))

func _select(id: String, u := NAN, v := NAN, rot := NAN):
	sel_building = id
	_snap_i = 0
	_locked = Vector3(INF, INF, 0.0)
	if ghost: ghost.queue_free()
	ghost = null
	if id == "": return
	var b: Dictionary = district.spec(id)
	g_rot = fposmod(float(b.pad.rot) + 90.0, 360.0) if is_nan(rot) else rot  # it arrives turned: orientation is part of the fit
	ghost = Node3D.new()
	ghost.name = "ghost"
	add_child(ghost)
	ghost.add_child(KIT.ghost(b, true))
	var at: Vector2 = district.to_world_uv(Vector2(float(b.pad.u), float(b.pad.v))) if is_nan(u) else district.to_world_uv(Vector2(u, v))
	focus_on(at)
	cursor = at
	_mouse_used = false
	_ghost_follow()

func _next_building(step: int):
	var left := _owed()
	if left.is_empty():
		_select("")
	else:
		var i := left.find(sel_building)
		i = 0 if i < 0 else posmod(i + step, left.size())
		_select(left[i])
	for m in pad_marks.get_children() if pad_marks else []:
		if m.has_meta("id"): m.visible = m.get_meta("id") == sel_building or not S.placed.has(m.get_meta("id"))

func next_task(step: int):
	if building_stage():
		_next_building(step)
		_sfx("ui_click")
		return
	if tasks.is_empty(): return
	# from the nearest unblocked task to the camera, step through the list
	var order := tasks.filter(func(t): return not t.get("blocked", false))
	if order.is_empty(): order = tasks
	var here := Vector2(target.x, target.z)
	order.sort_custom(func(a, b): return a.xz.distance_to(here) < b.xz.distance_to(here))
	var t: Dictionary = order[0] if step > 0 else order[order.size() - 1]
	if order.size() > 1 and t.xz.distance_to(here) < 1.0: t = order[1] if step > 0 else order[order.size() - 2]
	focus_on(t.xz)
	cursor = t.xz
	_mouse_used = false
	_sfx("ui_click")

func rotate_ghost(step: int):
	if not building_stage() or sel_building == "": return
	g_rot = fposmod(g_rot + 90.0 * step, 360.0)
	_locked = Vector3(INF, INF, 0.0)
	_sfx("ui_click")

# Show the planners' pad, or the next pad that fits: the first press goes to the building's own pad, the next ones to the
# other free pads (the footprint centred on that pad, turned to fit). A held spot is exact.
func snap_to_pad():
	if not building_stage() or sel_building == "": return
	var b: Dictionary = district.spec(sel_building)
	var cands := [district.pad_placement(sel_building).merged({"own": true})]
	for ob in district.data.buildings:
		if str(ob.id) != sel_building and not S.placed.has(ob.id):
			for sp in district.slot_placements(sel_building, str(ob.id)): cands.append(sp.merged({"slot": str(ob.id)}))
	var n := cands.size()
	for k in n:
		var i := (_snap_i + k) % n
		var c: Dictionary = cands[i]
		if placement_problem(sel_building, c.u, c.v, c.rot) != "": continue
		if not _safe(sel_building, c.u, c.v, c.rot).ok: continue
		_snap_i = (i + 1) % n
		var q: Vector2 = district.to_world_uv(Vector2(c.u, c.v))
		g_rot = c.rot
		_locked = Vector3(c.u, c.v, c.rot)
		focus_on(q)
		cursor = q
		_mouse_used = false
		if ui:
			if c.has("own"): ui.flash("The planners' pad: the %s fits here exactly. (%s: next pad that fits)" % [str(b.short), _snap_hint()])
			else: ui.flash("The %s's pad also fits the %s. (%s: next pad)" % [str(district.spec(str(c.slot)).short), str(b.short), _snap_hint()])
		return
	var spot := find_spot(sel_building)
	if spot.is_empty(): return
	var q2: Vector2 = district.to_world_uv(Vector2(spot.u, spot.v))
	g_rot = spot.rot
	_locked = Vector3(spot.u, spot.v, spot.rot)
	focus_on(q2)
	cursor = q2
	_mouse_used = false
	if ui: ui.flash("Here's a clear spot that still leaves room for the others.")

func _ghost_follow():
	if sel_building == "" or ghost == null: return
	var b: Dictionary = district.spec(sel_building)
	var l: Vector2 = district.to_local_uv(cursor)
	g_u = snappedf(l.x, district.GRID)
	g_v = snappedf(l.y, district.GRID)
	var pad := Vector2(float(b.pad.u), float(b.pad.v))
	if _locked.x != INF and l.distance_to(Vector2(_locked.x, _locked.y)) <= 2.6 and absf(fposmod(g_rot - _locked.z, 360.0)) < 1.0:
		g_u = _locked.x
		g_v = _locked.y
	elif Vector2(g_u, g_v).distance_to(pad) <= MAGNET_R and _rot_match(b, g_rot):
		g_u = pad.x
		g_v = pad.y
	else:
		_locked = Vector3(INF, INF, 0.0)
	ghost_iou = district.fit_iou(sel_building, g_u, g_v, g_rot)
	ghost_medal = district.fit_medal(ghost_iou)
	ghost_fit = ghost_medal == "gold"
	ghost_reason = placement_problem(sel_building, g_u, g_v, g_rot)
	ghost_ok = ghost_reason == ""
	ghost_warn = ""
	if ghost_ok:
		var key := "%s|%s|%s|%s|%d" % [sel_building, g_u, g_v, g_rot, S.placed.size()]
		if key != _warn_key:
			_warn_key = key
			_warn_cache = _quick_blocks(sel_building, g_u, g_v, g_rot)
		ghost_warn = _warn_cache
	var xf: Transform3D = district.view.building_xf(b, g_u, g_v, g_rot)
	ghost.global_transform = xf
	var gm := ghost.get_child(0) as MeshInstance3D
	if gm: gm.material_override = KIT.ghost_mat(ghost_ok)

var _warn_cache := ""

func _rot_match(b: Dictionary, r: float) -> bool:
	var d := fposmod(r - float(b.pad.rot), 360.0)
	return d < 1.0 or d > 359.0

func footprint_local(id: String, u: float, v: float, rot: float) -> Array:
	return district.footprint_local(id, u, v, rot)

func placement_problem(id: String, u: float, v: float, rot: float, relaxed := false) -> String:
	return district.placement_problem_in(S.placed, id, u, v, rot, relaxed)

# The name of the first building still to place whose own pad this placement would cover ("" if none): a cheap, soft hint.
func _quick_blocks(id: String, u: float, v: float, rot: float) -> String:
	var placed2: Dictionary = S.placed.duplicate()
	placed2[id] = {"u": u, "v": v, "rot": rot}
	for rid in district.unplaced_ids(placed2):
		var pp: Dictionary = district.pad_placement(str(rid))
		if district.placement_problem_in(placed2, str(rid), pp.u, pp.v, pp.rot) != "": return str(district.spec(str(rid)).name)
	return ""

# Would every other building still fit after this one is placed here? {ok, name}. Cached per layout.
func _safe(id: String, u: float, v: float, rot: float) -> Dictionary:
	var key := "%s|%s|%s|%s|%s" % [id, u, v, rot, str(S.placed.keys())]
	if _plan_cache.has(key): return _plan_cache[key]
	var out := {"ok": true, "name": ""}
	var nm := _quick_blocks(id, u, v, rot)
	if nm != "":
		var placed2: Dictionary = S.placed.duplicate()
		placed2[id] = {"u": u, "v": v, "rot": rot}
		var res: Dictionary = district.plan_layout(placed2, district.unplaced_ids(placed2))
		out = {"ok": bool(res.ok), "name": nm}
	if _plan_cache.size() > 80: _plan_cache.clear()
	_plan_cache[key] = out
	return out

# The pad, or the nearest clear spot to it that still leaves room for the others (relaxing the park land if the site is full).
func find_spot(id: String) -> Dictionary:
	var b: Dictionary = district.spec(id)
	var pu := float(b.pad.u)
	var pv := float(b.pad.v)
	var pr := float(b.pad.rot)
	if placement_problem(id, pu, pv, pr) == "" and _safe(id, pu, pv, pr).ok: return {"u": pu, "v": pv, "rot": pr, "pad": true}
	for relaxed in [false, true]:
		for ring_i in range(1, 60):
			for k in range(-ring_i, ring_i + 1):
				for side in 4:
					var du := float(k)
					var dv := float(ring_i)
					match side:
						1: dv = -dv
						2:
							du = float(ring_i)
							dv = float(k)
						3:
							du = -float(ring_i)
							dv = float(k)
					for rot in [pr, pr + 90.0]:
						var u: float = pu + du * district.GRID
						var v: float = pv + dv * district.GRID
						if placement_problem(id, u, v, fposmod(rot, 360.0), relaxed) == "" and (relaxed or _safe(id, u, v, fposmod(rot, 360.0)).ok):
							return {"u": u, "v": v, "rot": fposmod(rot, 360.0)}
	var any: Dictionary = district.plan_layout(S.placed, district.unplaced_ids(S.placed))
	if any.ok and any.layout.has(id): return any.layout[id]
	return {}

func _placed_under(q: Vector2) -> String:
	var l: Vector2 = district.to_local_uv(q)
	for id in S.placed:
		var p: Dictionary = S.placed[id]
		for fp in district.footprint_local(str(id), float(p.u), float(p.v), float(p.get("rot", 0.0))):
			if Geometry2D.is_point_in_polygon(l, fp): return str(id)
	return ""

func _nearest_placed(q: Vector2) -> String:
	var l: Vector2 = district.to_local_uv(q)
	var best := ""
	var bd := INF
	for id in S.placed:
		var p: Dictionary = S.placed[id]
		var d := Vector2(float(p.u), float(p.v)).distance_to(l)
		if d < bd:
			bd = d
			best = str(id)
	return best

func _push_undo():
	_undo.append({"placed": S.placed.duplicate(true), "stars": int(S.get("stars", 0))})
	if _undo.size() > 30: _undo.pop_front()

func _after_rearrange():
	_clear_token += 1
	_plan_cache.clear()
	_warn_key = ""
	_make_pads()

# Pick a placed building up to move or turn it; it comes back as the ghost where it stood.
func pick_up(id := ""):
	if not building_stage() or finished: return
	if id == "": id = _placed_under(cursor)
	if id == "": id = _nearest_placed(cursor)
	if id == "" or not S.placed.has(id):
		if ui: ui.flash("Nothing placed yet to pick up.")
		return
	_push_undo()
	var pl: Dictionary = S.placed[id]
	S.placed.erase(id)
	district.recompute_stars(S)
	commit()
	district.refresh_world(S)
	_after_rearrange()
	_select(id, float(pl.u), float(pl.v), float(pl.get("rot", 0.0)))
	_sfx("ui_click")
	if ui: ui.flash("Picked up the %s: move it, turn it (%s), place it again. Undo (%s) puts it back." % [str(district.spec(id).short), _rot_name(), _undo_name()])

func undo():
	if not building_stage() or finished: return
	if _undo.is_empty():
		if ui: ui.flash("Nothing to undo.")
		_sfx("ui_back")
		return
	var snap: Dictionary = _undo.pop_back()
	S.placed = snap.placed
	S.stars = snap.stars
	commit()
	district.refresh_world(S)
	_after_rearrange()
	_next_building(0)
	_sfx("ui_back")
	if ui: ui.flash("Undone.")

func _arm(what: String, msg: String) -> bool:
	if _confirm == what and _confirm_t > 0.0:
		_confirm = ""
		return true
	_confirm = what
	_confirm_t = 4.0
	if ui: ui.flash(msg)
	_sfx("ui_click")
	return false

# Start this stage over: a build stage picks its buildings up; the clear, dig and park stages undo their work. (Two presses.)
func reset_stage():
	if finished: return
	if not _arm("reset", "Press Reset again to start this stage over."): return
	if building_stage():
		var any := false
		for id in district.stage_buildings(stage):
			if S.placed.has(id): any = true
		if not any:
			if ui: ui.flash("Nothing placed in this stage yet.")
			return
		_push_undo()
		for id in district.stage_buildings(stage): S.placed.erase(id)
		district.recompute_stars(S)
	else:
		match stage:
			"clear":
				for p in district.poles: S.done.erase(p.id)
				for k in district.kiosks: S.done.erase(k.id)
				for o in district.olds: S.done.erase(o.id)
				for pa in district.patches: S.done.erase(pa.id)
				for g in district.pole_groups: S.done.erase(g.id)
				for z in district.zones: S.done.erase(z.id)
				S.clear_secs = 0.0
			"dig": S.dig = {}
			"park":
				for k in S.done.keys():
					var ks := str(k)
					if ks.begins_with("tree_") or ks == "overlook" or ks.begins_with("lawn"): S.done.erase(k)
				S.paths = {}
	commit()
	_stage_secs = 0.0
	_fails = 0
	_anim_jobs = 0
	_pending_clear = false
	if excavator: excavator.queue_free()
	excavator = null
	district.refresh_world(S)
	_refresh_markers()
	if building_stage():
		_after_rearrange()
		_next_building(0)
	_sfx("ui_back")
	if ui: ui.flash("This stage starts over. Everything else is kept.")

func auto_ready() -> bool:
	return building_stage() and not finished and not _owed().is_empty() and (_stage_secs >= 75.0 or _fails >= 3)

# "Auto-place remaining": the rest go where they fit (their own pads when free), a gentle fit grade, never a failure.
func auto_place():
	if not building_stage() or finished or _owed().is_empty(): return
	if not auto_ready():
		if ui: ui.flash("Auto-place shows up after a little while, or after a few blocked tries.")
		return
	if not _arm("auto", "Press Auto-place again to put the remaining buildings where they fit."): return
	_push_undo()
	var left: Array = district.unplaced_ids(S.placed)
	var res: Dictionary = district.plan_layout(S.placed, left, 4000)
	var lay: Dictionary = res.layout
	var owed := _owed()
	if not res.ok:  # never fails: everything back on the planners' pads
		S.placed = {}
		lay = {}
		for b in district.data.buildings: lay[str(b.id)] = district.pad_placement(str(b.id))
		owed = []
		for b in district.data.buildings:
			if district.STAGES.find(str(b.stage)) <= district.STAGES.find(stage): owed.append(str(b.id))
	var new_ids := []
	for id in owed:
		var pp: Dictionary = lay[id]
		var iou: float = district.fit_iou(id, pp.u, pp.v, pp.rot)
		var md: String = district.fit_medal(iou)
		S.placed[id] = {"u": pp.u, "v": pp.v, "rot": pp.rot, "fit": md == "gold", "iou": snappedf(iou, 0.001), "medal": md, "auto": true}
		new_ids.append(id)
	district.recompute_stars(S)
	commit()
	_clear_token += 1
	_plan_cache.clear()
	if not res.ok:
		district.refresh_world(S)
	else:
		for id in new_ids: _raise(id, S.placed[id])
	_select("")
	_make_pads()
	_sfx("quest_complete")
	if ui: ui.flash("Placed the remaining buildings where they fit.")
	_schedule_stage_clear(5.5)

func _schedule_stage_clear(secs: float):
	var st_id := stage
	var tok := _clear_token
	if not _owed().is_empty(): return
	get_tree().create_timer(secs).timeout.connect(func():
		if not _closing and stage == st_id and tok == _clear_token and _owed().is_empty(): _stage_cleared())

func place():
	if sel_building == "" or busy > 0.0: return
	if not ghost_ok:
		_fails += 1
		if ui: ui.flash(ghost_reason + "  (" + _snap_hint() + " finds a clear spot)")
		_sfx("ui_back")
		return
	var sf := _safe(sel_building, g_u, g_v, g_rot)
	if not sf.ok:
		_fails += 1
		if ui: ui.flash("That would leave no room for the %s. Move it, or press %s to snap to a pad that fits." % [sf.name, _snap_hint()])
		_sfx("ui_back")
		return
	var id := sel_building
	var fit := ghost_fit
	var medal := ghost_medal
	_push_undo()
	S.placed[id] = {"u": g_u, "v": g_v, "rot": g_rot, "fit": fit, "iou": snappedf(ghost_iou, 0.001), "medal": medal}
	district.recompute_stars(S)
	commit()
	_clear_token += 1
	_plan_cache.clear()
	_fails = 0
	if ghost: ghost.queue_free()
	ghost = null
	for m in pad_marks.get_children():
		if m.has_meta("id") and m.get_meta("id") == id: m.queue_free()
	_raise(id, S.placed[id])
	var b: Dictionary = district.spec(id)
	if ui:
		match medal:
			"gold": ui.flash("★★★ Gold fit! The %s sits right on the planners' pad." % str(b.name))
			"silver": ui.flash("★★ Silver fit (%d%% on the pad). The %s is going up." % [roundi(ghost_iou * 100.0), str(b.name)])
			"bronze": ui.flash("★ Bronze fit (%d%% on the pad). The %s is going up." % [roundi(ghost_iou * 100.0), str(b.name)])
			_: ui.flash("The %s is going up, off the plan: it'll serve fewer people." % str(b.name))
		ui.show_fact(str(b.name), str(b.get("fact", "")))
	_sfx("coin_pickup" if fit else "ui_confirm")
	busy = 0.6
	sel_building = ""
	_make_pads()
	if _owed().is_empty():
		_schedule_stage_clear(5.0)
		if ui: ui.flash(ui.toast.text + "  Pick any building up to move it, or wait to go on.")
	else:
		_next_building(0)

func _rot_name() -> String:
	match PROMPTS.device():
		"pad": return "Y"
		"touch": return "Rotate"
	return "R"

func _undo_name() -> String:
	match PROMPTS.device():
		"pad": return "Back"
		"touch": return "Undo"
	return "U"

func _snap_hint() -> String:
	match PROMPTS.device():
		"pad": return "X"
		"touch": return "Snap"
	return "G"

func _raise(id: String, pl: Dictionary):
	var v: Node3D = district.view
	var n: Node3D = v.building_node(id, pl)
	v.add_child(n)
	v.items["bld_" + id] = n
	var b: Dictionary = district.spec(id)
	var fb: Rect2 = KIT.footprint_bounds(b)
	var sc: MeshInstance3D = KIT.scaffold(fb.size.x, fb.size.y, float(b.height))
	v.add_child(sc)
	sc.global_transform = n.global_transform * Transform3D(Basis(), Vector3(fb.get_center().x, 0, fb.get_center().y))
	var cr := KIT.crane(float(b.height) + 16.0, 30.0)
	v.add_child(cr)
	cr.global_position = n.global_transform * Vector3(fb.end.x + 6.0, 0, fb.get_center().y)
	var base := n.global_transform
	var pivot := Node3D.new()
	v.add_child(pivot)
	pivot.global_transform = base
	n.reparent(pivot)
	pivot.scale = Vector3(1, 0.02, 1)
	sc.scale = Vector3(1, 0.02, 1)
	for k in 3:
		_dust_at(base.origin + n.global_basis.z * (k - 1) * 8.0 + Vector3(0, 1.5, 0), 30, 5.0)
	var tw := pivot.create_tween().set_parallel(true)  # bound to the pivot: a rebuilt view kills it cleanly
	tw.tween_property(sc, "scale", Vector3.ONE, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pivot, "scale", Vector3.ONE, 3.2).set_delay(0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cr.get_node("slew"), "rotation:y", 2.6, 3.6).from(0.2)
	tw.chain().tween_callback(func():
		if is_instance_valid(n): n.reparent(v)
		if is_instance_valid(pivot): pivot.queue_free()
		if not is_instance_valid(v) or not is_instance_valid(n): return  # the view was rebuilt meanwhile (it drew this building)
		v.add_colliders(n)
		if is_instance_valid(sc) and is_instance_valid(cr):
			var t2 := sc.create_tween()
			t2.tween_property(sc, "scale", Vector3(1, 0.02, 1), 0.6)
			t2.parallel().tween_property(cr, "scale", Vector3(1, 0.02, 1), 0.8).set_delay(0.3)
			t2.tween_callback(func():
				if is_instance_valid(sc): sc.queue_free()
				if is_instance_valid(cr): cr.queue_free())
		if district.spec(id).has("skybridge") and not v.items.has("skybridge"):
			v.skybridge_for(id, S)
			var sbn: Node3D = v.items.get("skybridge")
			if sbn:
				_grow(sbn, sbn.global_transform, "x", 1.0)
				if ui: ui.flash("The glass sky bridge reaches the hotel across Falls Street.")
		)

# --- the reveal and leaving ---------------------------------------------------------------------------------------------
func _reveal():
	finished = true
	holding = false
	for c in marker_root.get_children(): c.queue_free()
	if ghost: ghost.queue_free()
	if pad_marks: pad_marks.queue_free()
	var summary: Dictionary = district._finish(S)
	district.view.build("built", district.state(), true)
	# the district medal: building fits (stars), the clear-out time, and the land put to work; Rabbit Bucks once per level
	var md: Dictionary = district.district_medal(S)
	var table: Dictionary = district.data.meter.medals.bucks
	var d: Dictionary = district.state()
	var had := str(d.get("best_medal", ""))
	var bucks := 0
	if district.medal_stars(str(md.medal)) > district.medal_stars(had):
		bucks = int(table.get(str(md.medal), 0)) - int(table.get(had, 0))
		d.best_medal = str(md.medal)
		district.main.save.bucks = int(district.main.save.get("bucks", 0)) + bucks
		district.commit("")
	summary.bucks = bucks
	summary.medal = md
	_sfx("fireworks_burst_1")
	focus_on(_site_centre(), 230.0)
	var tw := create_tween()
	tw.tween_property(self, "yaw", yaw + TAU * 0.35, 7.0).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(self, "dist", 170.0, 7.0)
	if ui: ui.show_summary(summary)
	var on_done = opts.get("on_done")
	_done_cb = on_done if on_done is Callable else Callable()
	_done_summary = summary

var _done_cb := Callable()
var _done_summary := {}

func summary_closed():
	close()
	if _done_cb.is_valid(): _done_cb.call(_done_summary)

func leave():
	if finished:
		if ui and ui.summary_open(): ui.close_summary()
		return
	if ui: ui.flash("Progress saved.")
	commit()
	close()

func close():
	if _closing: return
	_closing = true
	holding = false
	var main: Node = district.main
	if is_instance_valid(ui):
		if main.lifestyle and main.lifestyle.panel == ui: main.lifestyle.panel = null
		ui.queue_free()
	if _rider and is_instance_valid(_rider):
		_rider.parked = false
		if _rider.get("cam"): _rider.cam.make_current()
		elif _was_cam and is_instance_valid(_was_cam): _was_cam.make_current()
	district._mode_closed()
	queue_free()

func _exit_tree():
	if not _closing and district and is_instance_valid(district):
		_closing = true
		district.mode = null
