# Photo mode (P / R3; docs/CHECKPOINT-explore.md). The world eases to a stop: Engine.time_scale glides 1 -> 0 over
# 0.7 s of real time (NPCs, crowds, wildlife, water particles and the day clock hold; the clock is also frozen) and
# every other CanvasLayer hides. A free camera orbits the rider: A/D (left stick) orbit, W/S tilt, Shift + W/S dolly
# 3-14 m, Z/X or LB/RB (mouse wheel) zoom 40-70 mm (full-frame vertical FOV), V / D-pad right cycles the grade
# (Natural, Warm film, Dusk: a screen shader), N / D-pad left the postcard frame (unlocked at hidden spots), H / Y the
# rule-of-thirds grid. Enter / RT saves a postcard: the frame and a caption (Fraunces place name from the nearest spot,
# landmark, park or neighborhood; small-caps date, season and time; a Greenville postmark) are drawn over the graded
# view for one frame and the viewport goes to user://postcards/postcard_<stamp>.png (+ a 384 px _thumb.png). Headless
# (no framebuffer) the capture is a no-op but the metadata is still recorded in save.json journal.postcards.
# P again (or Esc, which opens the pause menu) leaves; time eases back up.
extends Node

signal eased(to: float)              # the time-scale ease finished (see easing())
signal postcard_saved(meta: Dictionary)

const MENUS = preload("res://ui/menus.gd")
const GRADES := ["Natural", "Warm film", "Dusk"]
const MM_MIN := 40.0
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
	}
	float d = distance(SCREEN_UV, vec2(0.5));
	o *= 1.0 - smoothstep(0.35, 0.95, d) * vig;
	COLOR = vec4(clamp(o, 0.0, 1.0), 1.0);
}"

var ex: Node
var active := false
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
var chrome: Control
var flash: ColorRect
var _hidden: Array[CanvasLayer] = []
var _tw: Tween
var _was_frozen := false
var _was_parked := false
var _was_map := false
var _saving := false
var _t_usec := 0
var _drag := false
var _touch_drag := -1
var _touch_last := Vector2.ZERO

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
	chrome = _make_chrome()
	root.add_child(chrome)
	flash = ColorRect.new()
	flash.color = Color(1, 0.97, 0.9, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)

# --- enter / leave -------------------------------------------------------------------------------

func can_enter() -> bool:
	if not ex.bind() or ex.rider() == null or get_tree().paused:
		return false
	var m: Node = ex.main
	if m.menus and (m.menus.title_ui or m.menus.pause_ui):
		return false
	if m.map and m.map.visible:
		return false
	var c: Node = m.content
	return not (c and (c.talk.visible or c.menu.visible))

func enter() -> bool:
	if active or not can_enter():
		return false
	var p: Node3D = ex.rider()
	active = true
	_was_parked = p.parked
	p.parked = true
	_was_frozen = ex.main.env.frozen
	ex.main.env.frozen = true
	_was_map = ex.main.map != null and ex.main.map.visible
	var from := get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.name = "PhotoCam"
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
	focal = 50.0
	frame_i = clampi(frame_i, 0, frames().size() - 1)
	_pose(p)
	cam.make_current()
	if ex.main.content:
		ex.main.content.photo_cam = cam  # events / lore / net hide their UI while this is set
	_hide_layers()
	layer.visible = true
	card.visible = false
	chrome.visible = true
	_refresh_chrome()
	_t_usec = Time.get_ticks_usec()
	_ease(0.0, EASE_IN)
	return true

# instant: time back to 1 at once (the compat path, a pause over photo mode).
func exit(instant := false):
	if not active:
		return
	active = false
	_touch_drag = -1
	var p: Node3D = ex.rider()
	if instant:
		if _tw: _tw.kill()
		Engine.time_scale = 1.0
	else:
		_ease(1.0, EASE_OUT)
	for l in _hidden:
		if is_instance_valid(l):
			l.visible = true
	_hidden.clear()
	layer.visible = false
	if ex.main and is_instance_valid(ex.main):
		ex.main.env.frozen = _was_frozen
		if ex.main.map: ex.main.map.visible = _was_map
		if ex.main.content: ex.main.content.photo_cam = null
	if p:
		p.parked = _was_parked
		if p.cam: p.cam.make_current()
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

func _hide_layers():
	for l: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if l != layer and l.visible:
			l.visible = false
			if l not in _hidden:
				_hidden.append(l)

# --- per frame (real time) --------------------------------------------------------------------------

func _process(_dt):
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
	_hide_layers()  # main.gd re-shows its HUD layer every frame
	if Input.is_action_just_pressed("photo") and not _saving:
		exit()
		return
	if _saving:
		return
	yaw -= Input.get_axis("move_left", "move_right") * 1.4 * dt
	var ws := Input.get_axis("move_forward", "move_back")
	if Input.is_action_pressed("sprint"):
		dist = clampf(dist + ws * 4.0 * dt, 3.0, 14.0)
	else:
		pitch = clampf(pitch - ws * 0.9 * dt, -0.15, 1.2)
	focal = clampf(focal + (Input.get_action_strength("photo_zoom_in") - Input.get_action_strength("photo_zoom_out")) * 18.0 * dt, MM_MIN, MM_MAX)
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
	if not active:
		return
	if e is InputEventScreenTouch:
		if e.pressed and _touch_drag < 0:
			_touch_drag = e.index
			_touch_last = e.position
		elif not e.pressed and e.index == _touch_drag:
			_touch_drag = -1
	elif e is InputEventScreenDrag and e.index == _touch_drag:
		var delta: Vector2 = e.position - _touch_last
		_touch_last = e.position
		yaw -= delta.x * 0.005
		pitch = clampf(pitch + delta.y * 0.004, -0.15, 1.2)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			focal = clampf(focal + 2.5, MM_MIN, MM_MAX)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			focal = clampf(focal - 2.5, MM_MIN, MM_MAX)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		yaw -= e.relative.x * 0.005
		pitch = clampf(pitch + e.relative.y * 0.004, -0.15, 1.2)

static func fov_for(mm: float) -> float:  # full-frame 24 mm sensor height
	return rad_to_deg(2.0 * atan(12.0 / mm))

func _pivot(p: Node3D) -> Vector3:
	return p.global_position + Vector3.UP * 1.25

func _pose(p: Node3D):
	var piv := _pivot(p)
	var at := piv + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	var floor_y: float = maxf(ex.world.terrain.height(at.x, at.z), ex.main.ground(Vector2(at.x, at.z)).y) + 0.35
	at.y = maxf(at.y, floor_y)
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
	var p: Node3D = ex.rider()
	var f := frame()
	var meta: Dictionary = ex.when()
	meta.merge({"place": ex.place_name(p.global_position), "grade": GRADES[grade], "frame": f.id, "frame_name": f.name,
		"focal_mm": int(round(focal)), "x": snappedf(p.global_position.x, 0.1), "z": snappedf(p.global_position.z, 0.1), "file": "", "thumb": ""})
	if DisplayServer.get_name() != "headless":
		_compose(meta, f)
		chrome.visible = false
		grid_ctl.visible = false
		card.visible = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw  # the card is in this frame for sure
		var img := get_viewport().get_texture().get_image()
		card.visible = false
		chrome.visible = true
		grid_ctl.visible = grid
		if img and not img.is_empty():
			DirAccess.make_dir_recursive_absolute(DIR)
			var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
			var path := DIR + "/postcard_%s.png" % stamp
			if img.save_png(path) == OK:
				meta.file = path
				var th: Image = img.duplicate()
				th.resize(384, maxi(1, int(384.0 * img.get_height() / img.get_width())), Image.INTERPOLATE_LANCZOS)
				if th.save_png(path.get_basename() + "_thumb.png") == OK:
					meta.thumb = path.get_basename() + "_thumb.png"
		_flash()
	ex.journal().postcards.append(meta)
	ex.commit()
	saved += 1
	last = meta
	postcard_saved.emit(meta)
	var c: Node = ex.main.content
	if c:
		c.photos += 1  # Audio's shutter, Events' photo activities
		c.event("photo", "")  # quest photo steps
	elif get_node_or_null("/root/Audio"):
		get_node("/root/Audio").play_event("photo_shutter")
	chrome.get_node("Box/Saved").text = "POSTCARD SAVED  ·  %s" % meta.place.to_upper()
	chrome.get_node("Box/Saved").modulate.a = 1.0
	create_tween().set_ignore_time_scale(true).tween_property(chrome.get_node("Box/Saved"), "modulate:a", 0.0, 1.2).set_delay(2.0)
	_saving = false
	return meta

func _flash():
	flash.color.a = 0.55
	create_tween().set_ignore_time_scale(true).tween_property(flash, "color:a", 0.0, 0.35)

# --- chrome: what you are about to make, and the keys ---------------------------------------------------

func _make_chrome() -> Control:
	var c := Control.new()
	c.name = "Chrome"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := TextureRect.new()  # a soft warm scrim behind the top-left block
	top.texture = MENUS._gradient(Vector2(0, 1), [[0.0, Color(MENUS.INK, 0.55)], [1.0, Color(MENUS.INK, 0.0)]])
	top.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top.stretch_mode = TextureRect.STRETCH_SCALE
	top.anchor_right = 1.0
	top.offset_bottom = 150
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(top)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.position = Vector2(48, 30)
	box.add_theme_constant_override("separation", 2)
	var k := Label.new()
	k.text = "PHOTO MODE"
	k.theme_type_variation = "SmallCaps"
	box.add_child(k)
	var place := Label.new()
	place.name = "Place"
	place.theme_type_variation = "Heading"
	place.add_theme_font_size_override("font_size", 30)
	box.add_child(place)
	var meta := Label.new()
	meta.name = "Meta"
	meta.theme_type_variation = "SmallCaps"
	meta.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.85))
	box.add_child(meta)
	var saved_l := Label.new()
	saved_l.name = "Saved"
	saved_l.theme_type_variation = "SmallCaps"
	saved_l.add_theme_color_override("font_color", MENUS.GOLD)
	saved_l.modulate.a = 0.0
	box.add_child(saved_l)
	c.add_child(box)
	var bot := TextureRect.new()
	bot.texture = MENUS._gradient(Vector2(0, 1), [[0.0, Color(MENUS.INK, 0.0)], [1.0, Color(MENUS.INK, 0.6)]])
	bot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bot.stretch_mode = TextureRect.STRETCH_SCALE
	bot.anchor_top = 1.0
	bot.anchor_right = 1.0
	bot.anchor_bottom = 1.0
	bot.offset_top = -90
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bot)
	var keys := Label.new()
	keys.name = "Keys"
	keys.theme_type_variation = "SmallCaps"
	keys.add_theme_font_size_override("font_size", 13)
	keys.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys.anchor_top = 1.0
	keys.anchor_right = 1.0
	keys.anchor_bottom = 1.0
	keys.offset_top = -44
	keys.offset_bottom = -22
	c.add_child(keys)
	if OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args():
		var actions := HBoxContainer.new()
		actions.name = "TouchActions"
		actions.anchor_left = 1.0
		actions.anchor_right = 1.0
		actions.offset_left = -330.0
		actions.offset_right = -24.0
		actions.offset_top = 24.0
		actions.offset_bottom = 78.0
		actions.mouse_filter = Control.MOUSE_FILTER_STOP
		actions.add_theme_constant_override("separation", 8)
		for spec in [["Grade", "GRADE"], ["Save", "SAVE"], ["Leave", "DONE"]]:
			var button := Button.new()
			button.name = spec[0]
			button.text = spec[1]
			button.custom_minimum_size = Vector2(92, 54)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(button)
		actions.get_node("Grade").pressed.connect(func(): grade = (grade + 1) % GRADES.size())
		actions.get_node("Save").pressed.connect(func(): save_postcard())
		actions.get_node("Leave").pressed.connect(func(): exit())
		c.add_child(actions)
	return c

func _refresh_chrome():
	var p: Node3D = ex.rider()
	chrome.get_node("Box/Place").text = ex.place_name(p.global_position) if p else ""
	chrome.get_node("Box/Meta").text = "%d MM  ·  %s  ·  %s FRAME" % [int(round(focal)), GRADES[grade].to_upper(), str(frame().name).to_upper()]
	var pad := not Input.get_connected_joypads().is_empty()
	chrome.get_node("Keys").text = ("DRAG TO ORBIT · TILT     TAP DONE TO EXPLORE" if OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args() else
		"LEFT STICK ORBIT · TILT     L3 + STICK DOLLY     LB RB ZOOM     D-PAD GRADE · FRAME     Y GRID     RT POSTCARD     R3 LEAVE" if pad
		else "A D ORBIT     W S TILT     SHIFT DOLLY     Z X ZOOM     V GRADE     N FRAME     H GRID     ENTER POSTCARD     P LEAVE")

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
	cap.offset_right = sz.x * 0.7
	cap.offset_top = -bottom + bottom * 0.14
	cap.offset_bottom = -side * 0.5
	var place: Label = cap.get_node("Place")
	place.text = meta.place
	place.add_theme_font_size_override("font_size", int(bottom * 0.4))
	place.add_theme_color_override("font_color", ink)
	var line: Label = cap.get_node("Line")
	line.text = ("%s  ·  %s  ·  %s" % [meta.date, str(meta.season).capitalize(), meta.clock]).to_upper()
	line.add_theme_font_size_override("font_size", int(bottom * 0.16))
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
	pm.queue_redraw()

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
		if font == null or lines.is_empty():
			return
		var fs := [int(r * 0.26), int(r * 0.22), int(r * 0.22)]
		for i in lines.size():
			var w := font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs[i]).x
			draw_string(font, Vector2(c.x - w * 0.5, c.y - r * 0.18 + (i - 0.5) * r * 0.42 + fs[i] * 0.35), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs[i], ink)
