# Photo mode (P / RB; docs/CHECKPOINT-explore.md). The world eases to a stop: Engine.time_scale glides 1 -> 0 over
# 0.7 s of real time (NPCs, crowds, wildlife, water particles and the day clock hold; the clock is also frozen) and
# every other CanvasLayer hides. A free camera orbits the rider: A/D (left stick) orbit, W/S tilt, Shift + W/S dolly
# 3-14 m, Z/X or LB/RB (mouse wheel) zoom gameplay-wide through 70 mm (full-frame vertical FOV), V / D-pad right cycles the grade
# (Natural, Warm film, Dusk, b40 Mono and Faded: a screen shader), N / D-pad left the postcard frame (unlocked at hidden spots), H / Y the
# rule-of-thirds grid. Enter / RT saves a postcard: the frame and a caption (Fraunces place name from the nearest spot,
# landmark, park or neighborhood; small-caps date, season and time; a Greenville postmark) are drawn over the graded
# view for one frame and the viewport goes to user://postcards/postcard_<stamp>.png (+ a 384 px _thumb.png). Headless
# (no framebuffer) the capture is a no-op but the metadata is still recorded in save.json journal.postcards.
# P again (or Esc, which opens the pause menu) leaves; time eases back up.
extends Node

signal eased(to: float)              # the time-scale ease finished (see easing())
signal postcard_saved(meta: Dictionary)

const MENUS = preload("res://ui/menus.gd")
const ART = preload("res://ui/hud_art.gd")
const BASKET = preload("res://explore/flower_basket.gd")
const P = preload("res://ui/palette.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const GUIDE = preload("res://ui/camera_guide.gd")
const GRADES := ["Natural", "Warm film", "Dusk", "Mono", "Faded"]  # b40 UX: + Mono and Faded
const MM_MIN := 12.0 / tan(deg_to_rad(65.0) * 0.5) # Same 65-degree vertical view as gameplay.
const MM_MAX := 70.0
const DIR := "user://postcards"
const EASE_IN := 0.7
const EASE_OUT := 0.45
const GRADE_SHADER := "shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform int grade = 0;
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float l = luma(c);
	vec3 o = c;
	float vig = 0.14;
	if (grade == 1) {  // warm film: a touch desaturated, warm lift in the shadows, soft S-curve, fine grain
		o = mix(vec3(l), c, 0.82);
		o = o * vec3(1.07, 1.0, 0.86) + vec3(0.035, 0.02, 0.0);
		o = mix(o, o * o * (3.0 - 2.0 * o), 0.35);
		o = max(o, vec3(0.055, 0.04, 0.03));
		o += (hash(SCREEN_UV * 900.0 + TIME) - 0.5) * 0.035;
		vig = 0.34;
	} else if (grade == 2) {  // dusk: violet shadows, peach highlights, a little lower
		vec3 sh = vec3(0.36, 0.3, 0.52);
		vec3 hi = vec3(1.08, 0.84, 0.66);
		vec3 tone = mix(sh, hi, smoothstep(0.05, 0.75, l));
		o = mix(c, vec3(l) * tone * 1.25, 0.55) * 0.95;
		vig = 0.3;
	} else if (grade == 3) {  // b40 mono: a soft silver print, gentle contrast, faint grain
		float m = mix(l, l * l * (3.0 - 2.0 * l), 0.4);
		o = vec3(m) * vec3(1.02, 1.0, 0.97);
		o += (hash(SCREEN_UV * 700.0 + TIME) - 0.5) * 0.03;
		vig = 0.32;
	} else if (grade == 4) {  // b40 faded: lifted blacks, pastel, a little cool, a postcard left in the sun
		o = mix(vec3(l), c, 0.7);
		o = o * 0.84 + vec3(0.11, 0.11, 0.13);
		o *= vec3(0.98, 1.0, 1.03);
		vig = 0.1;
	}
	float d = distance(SCREEN_UV, vec2(0.5));
	o *= 1.0 - smoothstep(0.35, 0.95, d) * vig;
	COLOR = vec4(clamp(o, 0.0, 1.0), 1.0);
}"

var ex: Node
var hide_player := false
const PHOTO_ONLY_LAYER := 1 << 19
var _photo_rider: Node3D
var _companion: Node3D
var _photo_layers := {}
var _session := 0
var active := false
var _leave_requested := false
var cam: Camera3D
var yaw := 0.0
var pitch := 0.22
var dist := 6.5
var focal := 50.0
var grade := 0
var grid := false
var frame_i := 0
var saved := 0
var last := {}            # the last postcard's metadata
var layer := CanvasLayer.new()
var grade_rect: ColorRect
var grid_ctl: Control
var card: Control
var pressed: Control
var chrome: Control
var flash: ColorRect
var _hidden: Array[CanvasLayer] = []
var _layers: Array = []          # every CanvasLayer of the game while the view is open
var _tw: Tween
var _was_frozen := false
var _was_parked := false
var _was_map := false
var _saving := false
var _t_usec := 0
var _drag := false
var _touch_drag := -1
var _touch_last := Vector2.ZERO
var _touches := {}
var _pinch_distance := 0.0
var _subject_cache: Array = []
var _subject_cache_at := -1000
var _pad_device := -1
var _saved_fade: Tween
var _zoom_at_entry := false
var _riding_hand := false    # the thumb that was steering when the camera came out: it frames only after a rest

func _ready():
	layer.layer = 50
	layer.visible = false
	add_child(layer)
	var root := Control.new()
	root.name = "Photo"
	root.theme = ex.theme
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	grade_rect = ColorRect.new()
	grade_rect.name = "Grade"
	grade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade_rect.material = MENUS._shader(GRADE_SHADER)
	root.add_child(grade_rect)
	grid_ctl = Thirds.new()
	grid_ctl.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid_ctl.visible = false
	root.add_child(grid_ctl)
	card = _make_card()
	root.add_child(card)
	pressed = preload("res://ui/pressed_flowers.gd").new()
	pressed.postcard = true
	pressed.set_anchors_preset(Control.PRESET_FULL_RECT)
	pressed.hide()
	root.add_child(pressed)
	chrome = _make_chrome()
	root.add_child(chrome)
	flash = ColorRect.new()
	flash.color = Color(1, 0.97, 0.9, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)

# --- enter / leave -------------------------------------------------------------------------------

func can_enter() -> bool:
	if not ex.bind() or ex.rider() == null or get_tree().paused or ControllerUI.blocks_gameplay():
		return false
	var m: Node = ex.main
	if m.menus and (m.menus.title_ui or m.menus.pause_ui):
		return false
	if m.map and m.map.visible:
		return false
	if is_instance_valid(ex.rider().carried_by) and ex.rider().carried_by.mode == "trishaw": return false   # the passenger's own picture (coop/seat.gd)
	if get_tree().get_nodes_in_group("coffee").any(func(cup): return cup.wants_camera()): return false      # a postcard from the bench (explore/coffee_break.gd)
	var c: Node = m.content
	var welcome = c.get("greenville_welcome") if c else null  # b93: the group photo owns the camera while it is taken
	if welcome != null and is_instance_valid(welcome) and welcome.owns_camera():
		return false
	return not (c and (c.talk.visible or c.menu.visible))

func enter(selected_frame := "") -> bool:
	if active or _saving or not can_enter():
		return false
	var p: Node3D = ex.rider()
	active = true
	# RB opens the view and is also Zoom in. A held entry press must never zoom.
	_zoom_at_entry = Input.is_action_pressed("photo_zoom_in")
	_riding_hand = true
	_session += 1
	_subject_cache_at = -1000
	_photo_rider = p
	_was_parked = p.parked
	p.parked = true
	_was_frozen = ex.main.env.frozen
	ex.main.env.frozen = true
	_was_map = ex.main.map != null and ex.main.map.visible
	var from := get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.name = "PhotoCam"
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.cull_mask &= ~PHOTO_ONLY_LAYER
	cam.far = 4000.0
	ex.main.add_child(cam)
	if from:  # start where the view already is
		var off: Vector3 = from.global_position - _pivot(p)
		dist = clampf(off.length(), 3.0, 14.0)
		yaw = atan2(off.x, off.z)
		pitch = clampf(asin(clampf(off.y / maxf(off.length(), 0.01), -1.0, 1.0)), -0.15, 1.2)
	else:
		yaw = p.rotation.y + 0.5
		pitch = 0.22
		dist = 6.5
	focal = clampf(12.0 / tan(deg_to_rad(from.fov if from else 65.0) * 0.5), MM_MIN, max_focal())
	var available := frames()
	frame_i = clampi(frame_i, 0, available.size() - 1)
	var fresh: String = ex.spots.take_suggestion(p.global_position)
	if not fresh.is_empty():
		for i in available.size():
			if available[i].id==fresh:
				frame_i=i
				break
	_frame_pair(p)
	_face_subject(p)
	# A deliberate stamp choice takes precedence over a nearby discovery.
	if selected_frame != "":
		for i in available.size():
			if available[i].id == selected_frame:
				frame_i = i
				if selected_frame == BASKET.FRAME.id: _frame_basket(p)
				break
	_pose(p)
	cam.make_current()
	_apply_photo_visibility()
	if ex.main.content:
		ex.main.content.photo_cam = cam  # events / lore / net hide their UI while this is set
	_find_layers()
	_hide_layers()
	layer.visible = true
	pressed.hide()
	card.visible = false
	chrome.visible = true
	chrome.get_node("Box/Saved").modulate.a = 0.0
	if not chrome.has_node("TouchActions"): chrome.get_node("Keys").device = ""
	_refresh_chrome()
	_t_usec = Time.get_ticks_usec()
	_ease(0.0, EASE_IN)
	return true

# instant: time back to 1 at once (the compat path, a pause over photo mode).
func exit(instant := false):
	if not active:
		return
	active = false
	_leave_requested = false
	_session += 1
	_restore_photo_layers()
	_touch_drag = -1
	_touches.clear()
	_pinch_distance = 0.0
	_drag = false
	var p: Node3D = _photo_rider if is_instance_valid(_photo_rider) else (ex.rider() if is_instance_valid(ex) and is_instance_valid(ex.main) else null)
	_photo_rider = null
	_companion = null
	if instant:
		if _tw: _tw.kill()
		Engine.time_scale = 1.0
	else:
		_ease(1.0, EASE_OUT)
	if get_tree() and get_tree().node_added.is_connected(_layer_added): get_tree().node_added.disconnect(_layer_added)
	_layers.clear()
	for l in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	layer.visible = false
	if is_instance_valid(ex) and is_instance_valid(ex.main):
		if is_instance_valid(ex.main.env): ex.main.env.frozen = _was_frozen
		if is_instance_valid(ex.main.map): ex.main.map.visible = _was_map
		if is_instance_valid(ex.main.content): ex.main.content.photo_cam = null
	if p:
		p.parked = _was_parked and p.parked
		if is_instance_valid(p.cam): p.cam.make_current()
	if cam and is_instance_valid(cam):
		cam.queue_free()
	cam = null

func _ease(to: float, secs: float):
	if _tw: _tw.kill()
	_tw = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tw.tween_method(func(v: float): Engine.time_scale = v, Engine.time_scale, to, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tw.finished.connect(func(): eased.emit(to))

# Engine.time_scale has reached `to` (the ease in on enter, out on exit). tools/check_interact waits on it: the ease is a
# real-time tween, and a fixed wait read 0.74 under box load.
func easing() -> bool:
	return _tw != null and _tw.is_valid() and _tw.is_running()

# The game holds tens of thousands of nodes, so the layers are looked up once when the view opens and the tree tells of new ones.
func _find_layers():
	_layers = get_tree().root.find_children("*", "CanvasLayer", true, false)
	if not get_tree().node_added.is_connected(_layer_added): get_tree().node_added.connect(_layer_added)

func _layer_added(node: Node):
	if node is CanvasLayer: _layers.append(node)

func _hide_layers():
	for l in _layers:
		if is_instance_valid(l) and l != layer and l.visible:
			l.visible = false
			if l not in _hidden:
				_hidden.append(l)

# --- per frame (real time) --------------------------------------------------------------------------

# The bike binds both triggers to movement. While the shutter or dolly
# modifier is down, read stick Y on its own so the trigger cannot move the lens.
static func framing_axis(stick_y: float, left_trigger: float, right_trigger: float, bound_axis: float, sprint: bool) -> Vector2:
	if left_trigger > 0.0 or right_trigger > 0.0:
		var y := signf(stick_y) * clampf((absf(stick_y) - 0.2) / 0.8, 0.0, 1.0)
		return Vector2(0, y) if left_trigger > 0.2 else Vector2(y, 0)
	return Vector2(0, bound_axis) if sprint else Vector2(bound_axis, 0)

func _framing_motion() -> Vector2:
	var ws := Input.get_axis("move_forward", "move_back")
	var sprint := Input.is_action_pressed("sprint")
	if _pad_device < 0:
		return framing_axis(0, 0, 0, ws, sprint)
	return framing_axis(Input.get_joy_axis(_pad_device, JOY_AXIS_LEFT_Y),
		Input.get_joy_axis(_pad_device, JOY_AXIS_TRIGGER_LEFT),
		Input.get_joy_axis(_pad_device, JOY_AXIS_TRIGGER_RIGHT), ws, sprint)

func _process(_dt):
	if preload("res://ui/input_guard.gd").competition_active(ex.main):
		if active: exit(true)
		return
	if not active:
		if Input.is_action_just_pressed("photo") and not _saving:
			enter()
		return
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _t_usec) / 1e6, 0.0, 0.1)
	_t_usec = now
	var p: Node3D = ex.rider()
	if p == null or not is_instance_valid(p):
		exit(true)
		return
	if not p.parked:      # what held her (a dog, a present) has let go: she stands still for the picture and walks afterwards
		p.parked = true
		_was_parked = false
	_apply_photo_visibility()
	_hide_layers()  # main.gd re-shows its HUD layer every frame
	var swallowed := int(Engine.get_meta("coop_swallowed_cancel_frame", -1))
	var cancel := Input.is_action_just_pressed("ui_cancel") and (swallowed < 0 or Engine.get_process_frames() - swallowed > 1)
	if (cancel or _leave_requested) and not _saving:
		Input.action_release("gear")
		Input.action_release("jet_down")
		Input.action_release("dive")
		exit()
		return
	if _saving:
		if cancel: _leave_requested = true  # as soon as the card is written
		return
	var turn := Input.get_axis("move_left", "move_right")
	var motion := _framing_motion()
	if _riding_hand:
		_riding_hand = not (is_zero_approx(turn) and motion.is_zero_approx())
		turn = 0.0
		motion = Vector2.ZERO
	yaw -= turn * 1.4 * dt
	dist = clampf(dist + motion.y * 4.0 * dt, 3.0, max_distance())
	pitch = clampf(pitch - motion.x * 0.9 * dt, -0.15, 1.2)
	if _zoom_at_entry and not Input.is_action_pressed("photo_zoom_in"): _zoom_at_entry = false
	var zoom_in := 0.0 if _zoom_at_entry else Input.get_action_strength("photo_zoom_in")
	adjust_zoom((zoom_in - Input.get_action_strength("photo_zoom_out")) * 30.0 * dt)
	if Input.is_action_just_pressed("photo_grade"):
		grade = (grade + 1) % GRADES.size()
	if Input.is_action_just_pressed("photo_grid"):
		grid = not grid
	if Input.is_action_just_pressed("photo_frame"):
		frame_i = (frame_i + 1) % frames().size()
	_pose(p)
	grade_rect.material.set_shader_parameter("grade", grade)
	grid_ctl.visible = grid
	_refresh_chrome()
	if Input.is_action_just_pressed("photo_save"):
		save_postcard()

func _unhandled_input(e: InputEvent):
	if not active or _saving:
		return
	if e is InputEventJoypadButton and Engine.has_meta("coop_pads") and e.device in Engine.get_meta("coop_pads"):
		return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_STICK:
		focal = MM_MIN
		get_viewport().set_input_as_handled()
	if e is InputEventJoypadButton and e.pressed and not e.is_echo() and e.button_index == JOY_BUTTON_A:
		_set_hide_player(not hide_player)
		get_viewport().set_input_as_handled()
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_O:
		_set_hide_player(not hide_player)
		get_viewport().set_input_as_handled()
	if e is InputEventScreenTouch and e.pressed:
		_touches[e.index] = e.position
		_touch_drag = e.index
		_touch_last = e.position
		_reset_pinch()
	elif e is InputEventScreenDrag and _touches.has(e.index):
		var delta: Vector2 = e.position - Vector2(_touches[e.index])
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var separation: float = Vector2(pts[0]).distance_to(pts[1])
			if _pinch_distance > 1: adjust_zoom(focal * (separation / _pinch_distance - 1.0))
			_pinch_distance = separation
		else:
			yaw -= delta.x * 0.005
			pitch = clampf(pitch + delta.y * 0.004, -0.15, 1.2)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			adjust_zoom(5.0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			adjust_zoom(-5.0)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch + e.relative.y * 0.004, -0.15, 1.2)

# Release cleanup runs even when a finger ends over a GUI button.
func _input(e: InputEvent):
	if active and e.is_action_pressed("ui_cancel") and not (e is InputEventJoypadButton and Engine.has_meta("coop_pads") and e.device in Engine.get_meta("coop_pads")):
		Engine.set_meta("coop_swallowed_cancel_frame", -1)
	if (e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.12)) and not (Engine.has_meta("coop_pads") and e.device in Engine.get_meta("coop_pads")):
		_pad_device = e.device
	if e is InputEventScreenTouch and not e.pressed:
		_touches.erase(e.index)
		_reset_pinch()
	if active and not _saving and e is InputEventKey and e.pressed and not e.echo and e.is_action_pressed("photo"):
		_leave_requested = true
		get_viewport().set_input_as_handled()

func _reset_pinch():
	_pinch_distance = 0.0
	if _touches.size() >= 2:
		var pts: Array = _touches.values()
		_pinch_distance = Vector2(pts[0]).distance_to(pts[1])

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touches.clear()
		_pinch_distance = 0.0
		_drag = false

func max_focal() -> float:
	return 120.0 if ex and ex.main and "perk_reedy_lens" in ex.main.save.get("owned", []) else MM_MAX

func max_distance() -> float:
	return 22.0 if ex and ex.main and "perk_falls_tripod" in ex.main.save.get("owned", []) else 14.0

func adjust_zoom(amount: float):
	focal = clampf(focal + amount, MM_MIN, max_focal())

static func fov_for(mm: float) -> float:  # full-frame 24 mm sensor height
	return rad_to_deg(2.0 * atan(12.0 / mm))

# A photo at the end of a guided ride starts on the front of the
# two real bikes. Orbit, focus, hiding the rider and leaving all work
# exactly as they do in an ordinary photo session.
func _frame_pair(p: Node3D):
	_companion = null
	if not ex.get("minigames"): return
	var ride: Node = ex.minigames.get("outing")
	if not is_instance_valid(ride) or not ride.done or ride.closed: return
	var friend: Node3D = ride.guide
	var gap := friend.global_position.distance_to(p.global_position)
	if gap>6.5 or hide_player: return
	_companion = friend
	var fwd := -friend.global_basis.z
	var across := friend.global_position-p.global_position
	across.y = 0.
	var facing := Vector3.UP.cross(across).normalized()
	if facing.dot(fwd)<0.: facing = -facing
	var eye := fwd.lerp(facing,.56)
	yaw = atan2(eye.x,eye.z)
	pitch = .098
	var viewport := get_viewport().get_visible_rect().size
	dist = clampf((4.17+maxf(0.,gap-1.5)*.61)*maxf(1.,viewport.y/viewport.x),3.7,max_distance())
	focal = minf(29.,max_focal())
	for i in frames().size():
		if frames()[i].id=="reedy_ride": frame_i = i

# Only the dedicated button in the Journal suggests a three-quarter view.
# Cycling frames in the camera never changes a composition. Try the other
# side by a wall, and keep the rider's view if neither side has room.
func _frame_basket(p: Node3D):
	if hide_player or is_instance_valid(_companion) or not BASKET.on(p) or _mission_subject() != null: return
	var window := get_viewport().get_visible_rect().size
	var reach := minf(4.42 * maxf(1.,.84 * window.y/window.x), max_distance())
	var center := _pivot(p)
	var space := p.get_world_3d().direct_space_state
	for side: float in [.91, -.91]:
		var angle := p.rotation.y + side
		var eye := center + Vector3(sin(angle),.13,cos(angle)).normalized()*reach
		var ray := PhysicsRayQueryParameters3D.create(center,eye,1,[p.get_rid()])
		if not space.intersect_ray(ray).is_empty(): continue
		yaw = angle
		pitch = .13
		dist = reach
		focal = 27.
		break

# An errand's photo: the camera opens towards what it is about, with her beside it and not in front of it.
func _face_subject(p: Node3D):
	var at = _mission_subject()
	if at == null: return
	var way: Vector3 = at - p.global_position
	way.y = 0.0
	if way.length() < 2.0 or way.length() > 60.0: return
	yaw = atan2(-way.x, -way.z) + .3
	pitch = .1

func _mission_subject():
	var content: Node = ex.main.content if ex.main else null
	if content == null: return null
	for id in content.st().get("quests", {}):
		if not content.data.quests.has(id): continue
		var step: Dictionary = content.step(id)
		if step.type == "photo" and not step.has("species_any"): return content.photo_subject(step)
	return null

# Is that place in the picture? A statue, or something as tall as a mill: any height of it will do.
func in_frame(at: Vector3) -> bool:
	if not is_instance_valid(cam): return false
	var away := Vector2(cam.global_position.x - at.x, cam.global_position.z - at.z).length()
	if away < 5.0: return true
	var rect := get_viewport().get_visible_rect()
	rect = rect.grow(-minf(rect.size.x, rect.size.y) * .04)
	for up in [1.5, 4.0, 8.0]:
		var point: Vector3 = at + Vector3.UP * up
		if not cam.is_position_behind(point) and rect.has_point(cam.unproject_position(point)): return true
	return false

func _pivot(p: Node3D) -> Vector3:
	if is_instance_valid(_companion) and not hide_player:
		return p.global_position.lerp(_companion.global_position,.5)+Vector3.UP*.89
	return p.global_position + Vector3.UP * 1.25

func _pose(p: Node3D):
	var piv := _pivot(p)
	var at := piv + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	for floor_y: float in [ex.world.terrain.height(at.x, at.z), ex.main.ground(Vector2(at.x, at.z)).y]:
		if is_finite(floor_y): at.y = maxf(at.y, floor_y + 0.35)  # the terrain has no height where it is cut open (Falls Park)
	# An extended orbit must stop at a facade instead of putting the camera
	# inside a building. Exclude the photographed player from this sweep.
	var ray := PhysicsRayQueryParameters3D.create(piv, at, 1, [p.get_rid()])
	var obstruction := p.get_world_3d().direct_space_state.intersect_ray(ray)
	if not obstruction.is_empty() and Vector3(obstruction.position).is_finite():   # no height where the terrain is cut open
		at = Vector3(obstruction.position) - (at-piv).normalized() * .35
	cam.fov = fov_for(focal)
	cam.global_position = at
	if at.distance_to(piv) > 0.1:
		cam.look_at(piv, Vector3.UP)

# --- frames (spots.json rewards) ------------------------------------------------------------------

func frames() -> Array:  # the default frame, then each unlocked one in the order found
	var out: Array = [ex.spots.default_frame]
	for id in ex.journal().frames:
		var f: Dictionary = ex.spots.frame(id)
		if f: out.append(f)
	return out

func frame() -> Dictionary:
	var f := frames()
	return f[clampi(frame_i, 0, f.size() - 1)]

# --- postcard -----------------------------------------------------------------------------------------

func save_postcard() -> Dictionary:
	if not active or _saving:
		return {}
	_saving = true
	_touches.clear()
	_pinch_distance = 0.0
	_drag = false
	var session := _session
	var p: Node3D = ex.rider()
	var f := frame()
	var framed := framed_subjects(true)
	var target: Dictionary = ex.main.world_missions.photo_target() if ex.main.world_missions and ex.main.world_missions.has_method("photo_target") else {}
	var pr: Node = _requests()
	var met: Array = pr.matching(cam, hide_player) if pr else []  # b36: residents' photo requests this view meets
	var meta: Dictionary = ex.when()
	if f.id == BASKET.FRAME.id: meta.flowers = pressed.stems.duplicate()
	meta.merge({"place": ex.place_name(p.global_position), "grade": GRADES[grade], "frame": f.id, "frame_name": f.name,
		"subjects": framed, "photo_target": target.duplicate(true), "camera_position": [cam.global_position.x,cam.global_position.y,cam.global_position.z], "camera_forward": [-cam.global_basis.z.x,-cam.global_basis.z.y,-cam.global_basis.z.z], "focal_mm": int(round(focal)), "x": snappedf(p.global_position.x, 0.1), "z": snappedf(p.global_position.z, 0.1), "file": "", "thumb": ""})
	if "mary_mcgowan" in framed and is_instance_valid(_companion) and not hide_player:
		meta.place = "Along the Reedy"
		meta.ride = "along_the_reedy"
	if DisplayServer.get_name() != "headless":
		_compose(meta, f)
		chrome.visible = false
		grid_ctl.visible = false
		card.visible = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw  # the card is in this frame for sure
		if not active or session != _session:
			_saving = false
			return {}
		var img := get_viewport().get_texture().get_image()
		card.visible = false
		chrome.visible = true
		grid_ctl.visible = grid
		if img and not img.is_empty():
			# Flash and shutter answer the button; writing the picture takes a third of a second on a handheld and goes on beside it.
			_flash()
			if ex.main.content: ex.main.content.photos += 1  # Audio's shutter, Events' photo activities
			DirAccess.make_dir_recursive_absolute(DIR)
			var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
			var path := DIR + "/postcard_%s.png" % stamp
			var written: Array = []
			var task := WorkerThreadPool.add_task(_write_card.bind(img, path, written), true, "postcard")
			while not WorkerThreadPool.is_task_completed(task): await get_tree().process_frame
			WorkerThreadPool.wait_for_task_completion(task)
			if written.size() > 0: meta.file = written[0]
			if written.size() > 1: meta.thumb = written[1]
			if not is_instance_valid(ex.main):
				_saving = false
				return {}
		if str(meta.file).is_empty():
			_saving = false
			chrome.get_node("Box/Saved").text = "Could not save photo · Check available storage and try again"
			chrome.get_node("Box/Saved").modulate.a = 1.0
			return {}
	elif ex.main.content: ex.main.content.photos += 1
	if pr and not met.is_empty():
		meta.photo_requests = met.duplicate()
		pr.record(met, meta)
	ex.journal().postcards.append(meta)
	ex.commit()
	saved += 1
	last = meta
	postcard_saved.emit(meta)
	var c: Node = ex.main.content
	if c:
		c.event("photo", "")  # ordinary quest photo steps
		if c.has_method("photo_captured"): c.photo_captured(meta)
	elif get_node_or_null("/root/Audio"):
		get_node("/root/Audio").play_event("photo_shutter")
	chrome.get_node("Box/Saved").text = "POSTCARD SAVED  ·  %s" % meta.place.to_upper()
	if not met.is_empty():  # b36: say who it is for
		var who: Array = met.map(func(id): return pr.npc_name(str(pr.req(id).get("npc", ""))))
		chrome.get_node("Box/Saved").text = "PHOTO FOR %s  ·  DELIVER IT IN PERSON" % " & ".join(PackedStringArray(who)).to_upper()
	chrome.get_node("Box/Saved").modulate.a = 1.0
	if _saved_fade and _saved_fade.is_valid(): _saved_fade.kill()
	_saved_fade = create_tween().set_ignore_time_scale(true)
	_saved_fade.tween_property(chrome.get_node("Box/Saved"), "modulate:a", 0.0, 0.55).set_delay(2.0)
	_saving = false
	return meta

# On a worker thread.
static func _write_card(img: Image, path: String, written: Array):
	if img.save_png(path) != OK: return
	written.append(path)
	var small: Image = img.duplicate()
	small.resize(384, maxi(1, int(384.0 * img.get_height() / img.get_width())), Image.INTERPOLATE_LANCZOS)
	if small.save_png(path.get_basename() + "_thumb.png") == OK: written.append(path.get_basename() + "_thumb.png")

func _flash():
	flash.color.a = 0.55
	create_tween().set_ignore_time_scale(true).tween_property(flash, "color:a", 0.0, 0.35)

# --- chrome: what you are about to make, and the keys ---------------------------------------------------

func _set_hide_player(value: bool):
	hide_player = value
	var p: Node3D = ex.rider()
	if active and p:
		_apply_photo_visibility()
	if chrome:
		chrome.get_node("HidePlayer").set_pressed_no_signal(hide_player)

func _make_chrome() -> Control:
	var c := Control.new()
	c.name = "Chrome"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sheet := Panel.new()
	sheet.name = "Paper"
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_theme_stylebox_override("panel", ART.sign(P.PAPER, 19, 0, 0))
	c.add_child(sheet)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	for spec in [["Place", ART.heading(), 25, P.INK], ["Meta", ART.bold(), 16, P.LEATHER], ["Objective", ART.body(), 16, P.INK], ["Saved", ART.bold(), 17, P.MOSS]]:
		var l := Label.new()
		l.name = spec[0]
		ART.type(l,spec[1],spec[2],spec[3])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if l.name == "Saved":
			l.modulate.a = 0.0
			l.hide()
		box.add_child(l)
	c.add_child(box)
	var hide := CheckButton.new()
	hide.name = "HidePlayer"
	hide.theme_type_variation = "ChipButton"
	hide.focus_mode = Control.FOCUS_NONE
	hide.custom_minimum_size = Vector2(148, 42)
	hide.add_theme_font_size_override("font_size", 16)
	hide.button_pressed = hide_player
	hide.toggled.connect(_set_hide_player)
	c.add_child(hide)
	var wide := Button.new()
	wide.name = "WideAngle"
	wide.theme_type_variation = "ChipButton"
	wide.focus_mode = Control.FOCUS_NONE
	wide.text = "Wide angle"
	wide.custom_minimum_size = Vector2(108, 42)
	wide.add_theme_font_size_override("font_size", 16)
	wide.pressed.connect(func(): focal = MM_MIN)
	c.add_child(wide)
	if not preload("res://ui/touch_controls.gd").wanted():
		var guide := GUIDE.new()
		c.add_child(guide)
		var buttons := VBoxContainer.new()
		buttons.name = "Shutter"
		buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
		buttons.add_theme_constant_override("separation", 8)
		for id in ["Save","Done"]:
			var b := Button.new()
			b.name = id
			b.focus_mode = Control.FOCUS_NONE
			b.theme_type_variation = "ChipButton"
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.custom_minimum_size = Vector2(0, 45)
			b.add_theme_font_size_override("font_size", 17)
			b.icon = ART.ICONS.texture("postcard" if id == "Save" else "back", 22, P.INK if id == "Save" else P.PAPER)
			b.add_theme_constant_override("h_separation", 9)
			if id == "Save":
				for state in ["normal","hover","pressed"]:
					b.add_theme_stylebox_override(state,MENUS._box(P.GOLD if state == "normal" else P.HONEY,P.PAPER,2,17,16,7))
					b.add_theme_color_override("font_"+("" if state == "normal" else state+"_")+"color",P.INK)
				b.pressed.connect(func(): save_postcard())
			else:
				b.size_flags_horizontal = Control.SIZE_SHRINK_END
				b.pressed.connect(func(): exit())
			buttons.add_child(b)
		c.add_child(buttons)
	else:
		hide.hide()
		wide.hide()
		var keys := Label.new()
		keys.name = "Keys"
		keys.text = "Drag to frame    ·    Pinch to zoom"
		ART.type(keys, ART.bold(), 16, P.PAPER)
		keys.add_theme_stylebox_override("normal", MENUS._box(Color(P.INK,.92),P.EDGE,0,13,6,5))
		keys.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		keys.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		c.add_child(keys)
		var actions := HBoxContainer.new()
		actions.name = "TouchActions"
		actions.anchor_left = 1.0
		actions.anchor_right = 1.0
		actions.offset_left = -336.0
		actions.offset_right = -24.0
		actions.offset_top = 24.0
		actions.offset_bottom = 78.0
		actions.mouse_filter = Control.MOUSE_FILTER_STOP
		actions.add_theme_constant_override("separation", 8)
		for spec in [["Grade", "FILTER"], ["Hide", "HIDE"], ["ZoomOut", "−"], ["ZoomIn", "+"], ["Save", "SAVE"], ["Leave", "DONE"]]:
			var button := Button.new()
			button.name = spec[0]
			button.text = str(spec[1]).capitalize()
			button.custom_minimum_size = Vector2(72, 54)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(button)
		actions.get_node("Grade").pressed.connect(func(): grade = (grade + 1) % GRADES.size())
		actions.get_node("Hide").pressed.connect(func(): _set_hide_player(not hide_player))
		actions.get_node("ZoomOut").pressed.connect(func(): adjust_zoom(-8.0))
		actions.get_node("ZoomIn").pressed.connect(func(): adjust_zoom(8.0))
		actions.get_node("Save").pressed.connect(func(): save_postcard())
		actions.get_node("Leave").pressed.connect(func(): exit())
		c.add_child(actions)
		var dolly := HBoxContainer.new()
		dolly.name = "Dolly"
		dolly.mouse_filter = Control.MOUSE_FILTER_STOP
		var label := Label.new();label.name="Distance";label.text="Camera distance"
		ART.type(label, ART.bold(), 16, P.PAPER)
		label.add_theme_stylebox_override("normal", MENUS._box(Color(P.INK,.92),P.EDGE,0,13,9,5))
		dolly.add_child(label)
		var slider := HSlider.new();slider.name="Slider";slider.min_value=3;slider.max_value=max_distance();slider.step=.1
		slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		slider.value=dist
		slider.value_changed.connect(func(value):dist=value)
		dolly.add_child(slider)
		c.add_child(dolly)
	get_viewport().size_changed.connect(_layout_chrome)
	_layout_chrome.call_deferred()
	return c

func _refresh_chrome():
	var p: Node3D = ex.rider()
	var box: VBoxContainer = chrome.get_node("Box")
	box.get_node("Place").text = ex.place_name(p.global_position) if p else ""
	var chosen := frame()
	if chosen.id == BASKET.FRAME.id:
		if not pressed.visible: pressed.show_bunch(BASKET.last_bouquet(ex.st()))
	else: pressed.hide()
	box.get_node("Meta").text = "%d mm  ·  %s  ·  %s" % [roundi(focal), GRADES[grade], str(chosen.name)]
	var objective: Label = box.get_node("Objective")
	var saved: Label = box.get_node("Saved")
	saved.visible = saved.modulate.a > 0.03
	objective.text = _photo_objective()
	objective.visible = not objective.text.is_empty() and not saved.visible
	if chrome.has_node("Dolly"):
		var slider: HSlider = chrome.get_node("Dolly/Slider")
		slider.max_value = max_distance()
		slider.set_value_no_signal(dist)
		chrome.get_node("Dolly/Distance").text = "Distance · " + preload("res://ui/units.gd").distance(dist)
		chrome.get_node("TouchActions/Hide").text = "Show" if hide_player else "Hide"
	else:
		var guide: GUIDE = chrome.get_node("Keys")
		var mode := PROMPTS.device()
		if mode != guide.device:
			guide.rebuild(mode)
			chrome.get_node("WideAngle").text = "Wide angle   R3" if guide.pad else "Wide angle"
			chrome.get_node("HidePlayer").text = "Hide rider   %s" % ("A" if guide.pad else "O")
			chrome.get_node("Shutter/Save").text = "%s   Save postcard" % guide.key("photo_save")
			chrome.get_node("Shutter/Done").text = "%s   Done" % ("B" if guide.pad else guide.key("photo"))
			_layout_chrome()
	_fit_camera_card()

func _fit_camera_card():
	var box: VBoxContainer = chrome.get_node("Box")
	var sheet: Panel = chrome.get_node("Paper")
	var margins := box.position - sheet.position
	box.size.y = box.get_combined_minimum_size().y
	sheet.size = box.size + margins * 2.0
	var hide: CheckButton = chrome.get_node("HidePlayer")
	if hide.visible:
		hide.position = sheet.position + Vector2(0, sheet.size.y + 8)
		var wide: Button = chrome.get_node("WideAngle")
		wide.position = hide.position + Vector2(hide.size.x + 7, 0)

# --- the postcard: frame border, inner rule, caption strip, postmark ---------------------------------------

func _make_card() -> Control:
	var c := Control.new()
	c.name = "Card"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.visible = false
	var border := Panel.new()
	border.name = "Border"
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(border)
	var rule := Panel.new()
	rule.name = "Rule"
	rule.set_anchors_preset(Control.PRESET_FULL_RECT)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(rule)
	var cap := VBoxContainer.new()
	cap.name = "Caption"
	cap.anchor_top = 1.0
	cap.anchor_bottom = 1.0
	cap.add_theme_constant_override("separation", 0)
	var place := Label.new()
	place.name = "Place"
	place.theme_type_variation = "Heading"
	place.add_theme_constant_override("shadow_outline_size", 0)
	place.add_theme_constant_override("shadow_offset_y", 0)
	cap.add_child(place)
	var line := Label.new()
	line.name = "Line"
	line.theme_type_variation = "SmallCaps"
	line.add_theme_constant_override("shadow_outline_size", 0)
	line.add_theme_constant_override("shadow_offset_y", 0)
	cap.add_child(line)
	c.add_child(cap)
	var pm := Postmark.new()
	pm.name = "Postmark"
	pm.anchor_left = 1.0
	pm.anchor_right = 1.0
	pm.anchor_top = 1.0
	pm.anchor_bottom = 1.0
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(pm)
	return c

# Border 3% of the height on three sides, 14% at the bottom for the caption; the inner rule 6 px inside the picture.
func _compose(meta: Dictionary, f: Dictionary):
	var sz: Vector2 = card.get_parent().size if card.get_parent() else Vector2(1280, 720)
	var side := roundf(sz.y * 0.03)
	var bottom := roundf(sz.y * 0.14)
	var ink := Color(f.ink)
	var bsb := StyleBoxFlat.new()
	bsb.draw_center = false
	bsb.border_color = Color(f.border)
	bsb.border_width_left = int(side)
	bsb.border_width_right = int(side)
	bsb.border_width_top = int(side)
	bsb.border_width_bottom = int(bottom)
	card.get_node("Border").add_theme_stylebox_override("panel", bsb)
	var rsb := StyleBoxFlat.new()
	rsb.draw_center = false
	rsb.border_color = Color(f.rule, 0.9)
	rsb.set_border_width_all(1)
	var rule: Panel = card.get_node("Rule")
	rule.add_theme_stylebox_override("panel", rsb)
	rule.offset_left = side + 6
	rule.offset_top = side + 6
	rule.offset_right = -side - 6
	rule.offset_bottom = -bottom - 6
	var cap: VBoxContainer = card.get_node("Caption")
	cap.offset_left = side + 10
	cap.offset_right = maxf(cap.offset_left + 1., sz.x-side-29.-bottom*1.79)
	cap.offset_top = -bottom + bottom * 0.14
	cap.offset_bottom = -side * 0.5
	var place: Label = cap.get_node("Place")
	place.text = meta.place
	_size_caption(place, cap.offset_right - cap.offset_left, bottom*.4)
	place.add_theme_color_override("font_color", ink)
	var line: Label = cap.get_node("Line")
	line.text = ("%s  ·  %s  ·  %s" % [meta.date, str(meta.season).capitalize(), meta.clock]).to_upper()
	_size_caption(line, cap.offset_right - cap.offset_left, bottom*.16)
	line.add_theme_color_override("font_color", Color(ink, 0.82))
	var pm: Postmark = card.get_node("Postmark")
	var r := bottom * 0.36
	pm.offset_left = -side - 10 - r * 2.0
	pm.offset_right = -side - 10
	pm.offset_top = -bottom * 0.5 - r
	pm.offset_bottom = -bottom * 0.5 + r
	pm.ink = Color(ink, 0.55)
	pm.font = ex.theme.get_font("font", "SmallCaps")
	pm.lines = ["GREENVILLE", str(meta.get("short", "")).to_upper(), "S.C."]
	pm.frame = f
	pm.queue_redraw()

func _size_caption(label: Label, width: float, target: float):
	var font := label.get_theme_font("font")
	var requested := maxi(1,int(target))
	var length := font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,requested).x
	var px := clampi(floori(requested*width/maxf(1.,length)),maxi(1,roundi(.63*requested)),requested)
	label.add_theme_font_size_override("font_size",px)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true

class Thirds extends Control:
	func _draw():
		var c := Color(0.97, 0.92, 0.83, 0.38)
		for i in [1, 2]:
			draw_line(Vector2(size.x * i / 3.0, 0), Vector2(size.x * i / 3.0, size.y), c, 1.0)
			draw_line(Vector2(0, size.y * i / 3.0), Vector2(size.x, size.y * i / 3.0), c, 1.0)
		for i in [1, 2]:  # small crosses at the four power points
			for j in [1, 2]:
				var q := Vector2(size.x * i / 3.0, size.y * j / 3.0)
				draw_circle(q, 3.0, Color(0.88, 0.68, 0.42, 0.7))
	func _notification(what):
		if what == NOTIFICATION_RESIZED:
			queue_redraw()

# A round town postmark: double ring, three small-caps lines, wavy cancel lines to its left.
class Postmark extends Control:
	var ink := Color(0.2, 0.15, 0.1, 0.55)
	var font: Font
	var lines: Array = []
	var frame := {}
	func _draw():
		var r := size.y * 0.5
		var c := Vector2(size.x - r, r)
		draw_arc(c, r - 1.0, 0.0, TAU, 64, ink, 1.6, true)
		draw_arc(c, r - 5.0, 0.0, TAU, 64, ink, 0.8, true)
		for k in 3:
			var pts := PackedVector2Array()
			for i in 25:
				var x := c.x - r - 8.0 - (24 - i) * r * 0.1
				pts.append(Vector2(x, c.y - r * 0.4 + k * r * 0.4 + sin(i * 0.9) * 2.5))
			draw_polyline(pts, ink, 1.2, true)
		if frame:
			var center := c - Vector2(r*2.67,0)
			draw_circle(center,r*.98,Color(frame.border),true,-1.,true)
			preload("res://ui/greenville_stamps.gd").imprint(self,center,r,frame)
		if font == null or lines.is_empty():
			return
		var fs := [int(r * 0.26), int(r * 0.22), int(r * 0.22)]
		for i in lines.size():
			var w := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs[i]).x
			draw_string(font, Vector2(c.x - w * 0.5, c.y - r * 0.18 + (i - 0.5) * r * 0.42 + fs[i] * 0.35), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs[i], ink)

# Hiding the subject changes only the postcard camera's view. Never hide the
# CharacterBody or its gameplay camera; restore every mesh on all exit paths.
func _apply_photo_visibility():
	if not active or not is_instance_valid(_photo_rider): return
	if not hide_player:
		_restore_photo_layers()
		return
	for mesh in _photo_rider.find_children("*", "GeometryInstance3D", true, false):
		if not _photo_layers.has(mesh): _photo_layers[mesh] = mesh.layers
		mesh.layers = PHOTO_ONLY_LAYER
func _restore_photo_layers():
	for mesh in _photo_layers:
		if is_instance_valid(mesh): mesh.layers = _photo_layers[mesh]
	_photo_layers.clear()
func _exit_tree():
	if active: exit(true)
	_restore_photo_layers()

func _photo_objective() -> String:
	if not ex.main or not ex.main.content or not ex.rider():return ""
	var content=ex.main.content
	if ex.main.world_missions and ex.main.world_missions.has_method("photo_target"):
		var target: Dictionary = ex.main.world_missions.photo_target()
		if not target.is_empty():
			var subjects := framed_subjects()
			var place = content.place(str(target.get("place", "")))
			var distance := INF
			if place is Vector3: distance = Vector2(place.x-ex.rider().position.x,place.z-ex.rider().position.z).length()
			var near: bool = distance <= float(target.get("radius",35.0))
			var ready: bool = near and target.get("species_any", []).any(func(id): return id in subjects)
			var help := "In frame · Save your photo" if ready else "Find the marked animal · Frame it clearly, then Save"
			if not near: help = "Move closer to the observation stop · " + preload("res://ui/units.gd").distance(distance)
			return str(target.get("label", "Wildlife portrait")) + "\n" + help
	for id in content.st().get("quests",{}):
		if not content.data.quests.has(id):continue
		var step:Dictionary=content.step(id)
		if step.type!="photo" or step.has("species_any"):continue
		var at=content.place(step.place)
		if at==null:continue
		var distance:float=Vector2(at.x-ex.rider().position.x,at.z-ex.rider().position.z).length()
		var help: String = "Move closer · " + preload("res://ui/units.gd").distance(distance)
		if distance < 60: help = "In the picture · " + preload("res://ui/input_prompts.gd").action("photo_save") if in_frame(content.photo_subject(step)) else "Turn until it is in the picture"
		return content._name(step.place) + "\n" + help
	var pr: Node = _requests()  # b36: a resident's photo request
	if pr and is_instance_valid(cam):
		var request: String = pr.objective(cam, hide_player)
		return request.trim_prefix("Photo request · ")
	return ""

func _requests() -> Node:
	var c = ex.main.content if ex and ex.main else null
	return c.get("photo_requests") if c else null

func _layout_chrome():
	if not chrome: return
	var view := get_viewport().get_visible_rect().size
	var box: VBoxContainer = chrome.get_node("Box")
	var paper: Panel = chrome.get_node("Paper")
	if not chrome.has_node("TouchActions"):
		var guide: GUIDE = chrome.get_node("Keys")
		guide.arrange()
		var buttons: VBoxContainer = chrome.get_node("Shutter")
		buttons.reset_size()
		buttons.position = Vector2(view.x - buttons.size.x - 18.0, 18.0)
		paper.position = Vector2(18, 18)
		box.position = paper.position + Vector2(16, 10)
		box.size.x = clampf(minf(view.x * 0.28, buttons.position.x - 66), 238, 342)
		_fit_camera_card()
		return
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport())
	paper.position = Vector2(14, 14) * dp
	box.position = Vector2(28, 22) * dp
	box.size.x = minf(view.x - 56.0 * dp, 356.0 * dp)
	for label in box.get_children():
		label.add_theme_font_size_override("font_size", int((22 if label.name == "Place" else 15) * dp))
	_fit_camera_card()
	var actions:HBoxContainer=chrome.get_node("TouchActions")
	actions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	actions.offset_left=16*dp;actions.offset_right=-16*dp;actions.offset_top=-70*dp;actions.offset_bottom=-16*dp
	for button in actions.get_children():
		button.custom_minimum_size=Vector2(0,48*dp);button.add_theme_font_size_override("font_size",int(15*dp))
	var dolly: HBoxContainer = chrome.get_node("Dolly")
	dolly.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dolly.offset_left=24*dp;dolly.offset_right=-24*dp;dolly.offset_top=-174*dp;dolly.offset_bottom=-128*dp
	dolly.get_node("Distance").add_theme_font_size_override("font_size",int(15*dp))
	dolly.get_node("Slider").custom_minimum_size.y=44*dp
	var keys:Label=chrome.get_node("Keys")
	keys.offset_left=16*dp;keys.offset_right=-16*dp;keys.offset_top=-116*dp;keys.offset_bottom=-76*dp;keys.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;keys.add_theme_font_size_override("font_size",int(14*dp))

# Record only subjects actually framed by the photo camera, with an unobstructed
# view. Looking near an animal or pointing through a building does not count.
func framed_subjects(force := false) -> Array:
	var now := Time.get_ticks_msec()
	if not force and now - _subject_cache_at < 150: return _subject_cache
	_subject_cache_at = now
	var subjects: Array = []
	if not is_instance_valid(cam): return subjects
	var candidates: Array = []
	if ex.main.wildlife: candidates.append_array(ex.main.wildlife.sightable())
	if is_instance_valid(_companion): candidates.append(["mary_mcgowan",_companion])
	if ex.main.world_missions and ex.main.world_missions.has_method("photo_subjects"):
		candidates.append_array(ex.main.world_missions.photo_subjects())
	var rect := get_viewport().get_visible_rect()
	for candidate in candidates:
		var node = candidate[1]
		if not is_instance_valid(node) or not node.is_visible_in_tree(): continue
		if hide_player and is_instance_valid(_photo_rider) and _photo_rider.is_ancestor_of(node): continue
		var at: Vector3 = node.global_position + Vector3.UP * (1.23 if node==_companion else .25)
		if cam.global_position.distance_to(at) > 30 or cam.is_position_behind(at): continue
		# Keep a margin around the frame so tiny clipped subjects don't count.
		if not rect.grow(-minf(rect.size.x,rect.size.y)*.06).has_point(cam.unproject_position(at)): continue
		var query := PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)
		if ex.rider(): query.exclude = [ex.rider().get_rid()]
		var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and Vector3(hit.position).distance_to(at) > .65: continue
		if str(candidate[0]) not in subjects: subjects.append(str(candidate[0]))
	_subject_cache = subjects
	return subjects
