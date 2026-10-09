extends PanelContainer
# b36 HOME placement mode: the bar along the bottom and every input path (docs/CHECKPOINT-b36-home.md). It is
# lifestyle.panel while open, so ControllerUI treats it as a screen (gameplay paused, B / Esc close it) but it drives its
# own pad input (manages_pad_focus). The 3D cursor, ghost and overview camera live in home/home.gd.
#   Keyboard + mouse  mouse or WASD / arrows move · click / Enter / F place or pick up · R / wheel rotate · Q / Delete store
#                     · Tab / E next piece · Shift+Tab previous · C walls · V floor · K catalog · Esc put back / done
#   Pad / Deck        left stick / D-pad move · A place or pick up · Y rotate · X store · LB / RB piece · LT walls · RT floor
#                     · Start catalog · B put back / done
#   Touch             tap a spot (tap it again to place or pick up) · the buttons on the bar
const PROMPTS = preload("res://ui/input_prompts.gd")
var home: Node
var hint: Label
var line: Label
var piece: Label
var bar: HFlowContainer
var _stick_t := 0.0
var _trig := [false, false]
var _rs := false
var _flash := 0.0
var _flash_text := ""

func manages_pad_focus() -> bool: return true
# main.gd skips its LB map toggle while a "shoulder_capture" node says so (LB / RB cycle pieces here)
func is_capturing_shoulder_input() -> bool: return is_instance_valid(home) and home.placing == self

func _ready():
	name = "HomePlacement"
	add_to_group("shoulder_capture")
	mouse_filter = Control.MOUSE_FILTER_STOP
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = home.main.menus.touch_theme(dp)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("10251ee8")
	sb.border_color = Color("e4bc75")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12 * dp)
	add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6 * dp)
	add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	var title := Label.new()
	title.text = "Decorating"
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", int(22 * dp))
	top.add_child(title)
	line = Label.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 160 * dp
	line.add_theme_color_override("font_color", Color("e4bc75"))
	top.add_child(line)
	bar = HFlowContainer.new()
	bar.add_theme_constant_override("separation", 6 * dp)
	col.add_child(bar)
	_btn("◀", func(): home.cycle_held(-1))
	piece = Label.new()
	piece.custom_minimum_size.x = 180 * dp
	piece.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	piece.clip_text = true
	bar.add_child(piece)
	_btn("▶", func(): home.cycle_held(1))
	_btn("Rotate", func(): home.rotate_held(1))
	_btn("Place / pick up", func(): _primary())
	_btn("Store", func(): home.store())
	_btn("Turn", func(): home.cycle_view())
	_btn("Walls", func(): _say("Walls: " + home.cycle_wall(1)))
	_btn("Floor", func(): _say("Floor: " + home.cycle_floor(1)))
	_btn("Catalog", func(): _catalog())
	_btn("Done", func(): _done())
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", int(14 * dp))
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	col.add_child(hint)
	get_viewport().size_changed.connect(_layout)
	resized.connect(_position_bar)
	minimum_size_changed.connect(func(): _fit_height.call_deferred())
	_layout()
	_refresh()

func _btn(text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(func(): f.call(); _refresh())
	bar.add_child(b)
	return b

func _layout():
	var view := get_viewport().get_visible_rect().size
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	var w := minf(view.x - 24 * dp, 1180 * dp)
	size.x = w
	_fit_height.call_deferred()
	position = Vector2((view.x - w) * 0.5, view.y - size.y - 14 * dp)
	for b in bar.get_children():
		if b is Button: b.custom_minimum_size.y = 46 * dp

func _fit_height():
	size.y = get_combined_minimum_size().y
	_position_bar()

func _position_bar():
	position.y = maxf(12.0, get_viewport().get_visible_rect().size.y - size.y - 14.0)

func _exit_tree():
	if home and home.placing == self: home.end_placement()

func _say(t: String):
	_flash_text = t
	_flash = 2.2

func _primary():
	var had: bool = not home.held.is_empty()
	var ok: bool = home.primary()
	if ok and had: _say("Placed.")
	elif not ok and home.last_reason != "": _say(home.last_reason)

func _catalog():
	var h := home
	h.end_placement()
	h.open_catalog()

func _done():
	var life = home.main.lifestyle
	home.end_placement()
	if life: life.close_panel()

func _refresh():
	if not is_instance_valid(home) or home.placing != self: return
	var s: Dictionary = home.status()
	if s.held != "": piece.text = s.held
	elif s.hover != "": piece.text = "· " + s.hover + " ·"
	else: piece.text = "%d in storage" % int(s.storage) if int(s.storage) > 0 else "Storage is empty"
	var r: Dictionary = home.rating()
	var msg: String = _flash_text if _flash > 0.0 else (s.reason if s.reason != "" and s.held != "" and not s.ok else "")
	line.text = (msg + "   ·   " if msg != "" else "") + "%s · %d cozy" % [r.tier_name, r.score]
	var pad := PROMPTS.device() == "pad"
	var labels := ["LB ◀", "RB ▶", "Y Rotate", "A Place / pick up", "X Store", "R-stick Turn", "LT Walls", "RT Floor", "Start Catalog", "B Done"] if pad else ["◀", "▶", "Rotate", "Place / pick up", "Store", "Turn", "Walls", "Floor", "Catalog", "Done"]
	var bi := 0
	for button in bar.get_children():
		if button is Button:
			button.text = labels[bi]
			bi += 1
	match PROMPTS.device():
		"pad": hint.text = "Stick / D-pad move · A place or pick up · Y rotate · X store · LB / RB piece · R-stick turn view · LT walls · RT floor · Start catalog · B done"
		"touch": hint.text = "Tap a spot, tap it again to place or pick up · ◀ ▶ choose a piece from storage · Turn to look behind things"
		_: hint.text = "Mouse / WASD move · Click / Enter place or pick up · R or wheel rotate · Q store · Tab next piece · Z / X turn view · C walls · V floor · K catalog · Esc done"

func _process(dt: float):
	_flash = maxf(0.0, _flash - dt)
	# the left stick: one cell per nudge, repeating while held
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if v.length() > 0.5:
		_stick_t -= dt
		if _stick_t <= 0.0:
			_stick_t = 0.16
			var d := Vector2i(roundi(v.x), 0) if absf(v.x) > absf(v.y) else Vector2i(0, roundi(v.y))
			home.move_cursor(d)
	else:
		_stick_t = 0.0
	# the right stick turns the overview a step either way (b40)
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(rx) > 0.7 and not _rs:
		_rs = true
		home.turn_view(1 if rx > 0.0 else -1)
	elif absf(rx) < 0.3: _rs = false
	for i in 2:
		var a := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT if i == 0 else JOY_AXIS_TRIGGER_RIGHT)
		if a > 0.6 and not _trig[i]:
			_trig[i] = true
			_say(("Walls: " + home.cycle_wall(1)) if i == 0 else ("Floor: " + home.cycle_floor(1)))
		elif a < 0.3: _trig[i] = false
	_refresh()

func _over_bar(p: Vector2) -> bool:
	return get_global_rect().has_point(p)

func _handled():
	get_viewport().set_input_as_handled()

func _input(e: InputEvent):
	if not is_instance_valid(home) or home.placing != self: return
	PROMPTS.note_event(e)
	# touch: tap = move the cursor there; a second tap on the same spot = place / pick up
	if e is InputEventScreenTouch and e.pressed:
		if _over_bar(e.position): return
		var before: Dictionary = home.cursor.duplicate()
		if home.cursor_from_screen(e.position) and before == home.cursor: _primary()
		_handled()
		return
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if not _over_bar(e.position): home.cursor_from_screen(e.position)
		return
	if e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION:
		if _over_bar(e.position): return
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				home.cursor_from_screen(e.position)
				_primary()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP: home.rotate_held(1)
			MOUSE_BUTTON_WHEEL_DOWN: home.rotate_held(-1)
		_handled()
		return
	if e is InputEventKey and e.pressed:
		var k: int = e.physical_keycode
		match k:
			KEY_W, KEY_UP: home.move_cursor(Vector2i(0, -1))
			KEY_S, KEY_DOWN: home.move_cursor(Vector2i(0, 1))
			KEY_A, KEY_LEFT: home.move_cursor(Vector2i(-1, 0))
			KEY_D, KEY_RIGHT: home.move_cursor(Vector2i(1, 0))
			KEY_R: home.rotate_held(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F: if not e.echo: _primary()
			KEY_Q, KEY_DELETE, KEY_BACKSPACE: if not e.echo: home.store()
			KEY_TAB: if not e.echo: home.cycle_held(-1 if e.shift_pressed else 1)
			KEY_E: if not e.echo: home.cycle_held(1)
			KEY_Z: if not e.echo: home.turn_view(-1)
			KEY_X: if not e.echo: home.turn_view(1)
			KEY_C: if not e.echo: _say("Walls: " + home.cycle_wall(1))
			KEY_V: if not e.echo: _say("Floor: " + home.cycle_floor(1))
			KEY_K: if not e.echo: _catalog()
			KEY_ESCAPE:
				if home.cancel():
					_say("Put back.")
					home.main._pause_escape_frame = Engine.get_process_frames()
				else: _done()
				home.main._pause_escape_frame = Engine.get_process_frames()
			_: return
		_refresh()
		_handled()
		return
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_UP: home.move_cursor(Vector2i(0, -1))
			JOY_BUTTON_DPAD_DOWN: home.move_cursor(Vector2i(0, 1))
			JOY_BUTTON_DPAD_LEFT: home.move_cursor(Vector2i(-1, 0))
			JOY_BUTTON_DPAD_RIGHT: home.move_cursor(Vector2i(1, 0))
			JOY_BUTTON_A: _primary()
			JOY_BUTTON_Y: home.rotate_held(1)
			JOY_BUTTON_X: home.store()
			JOY_BUTTON_LEFT_SHOULDER: home.cycle_held(-1)
			JOY_BUTTON_RIGHT_SHOULDER: home.cycle_held(1)
			JOY_BUTTON_START: _catalog()
			JOY_BUTTON_B:
				if home.cancel(): _say("Put back.")
				else: _done()
				home.main._pause_escape_frame = Engine.get_process_frames()
			_: return
		for action in ["jump", "use", "interact", "cycle_mode", "photo", "map", "pause", "read_book", "bell"]: Input.action_release(action)
		_refresh()
		_handled()
		return
	if e is InputEventJoypadMotion:
		_handled()
