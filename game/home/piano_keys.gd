extends PanelContainer
# Seven notes on the buttons under her thumbs (or 1 to 7, or her fingers). They sound well together in any order.
# A panel like the record player's, so none of these buttons does anything else meanwhile. Two pads may play at once.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
const HUD = preload("res://ui/hud.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const PAD := [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_A]
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7]
const LETTERS := {4: "X", 5: "Y", 6: "A"}
const STEP := 66.0
const HIGH := 112.0

var player: Node                         # home/at_home.gd
var stay: Dictionary
var _lit := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _dp := 1.0
var _device := ""
var _let_go := false
var _leave: Button
var _over := Control.new()               # what hangs above the keys; the container leaves its places alone

func _ready():
	name = "PianoKeys"
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_over)
	if preload("res://ui/touch_controls.gd").wanted(): _dp = preload("res://ui/touch_scroll.gd").dp(get_viewport())
	mouse_filter = Control.MOUSE_FILTER_STOP
	_leave = Button.new()
	_leave.focus_mode = Control.FOCUS_NONE
	P.primary_button(_leave, _dp)
	_leave.add_theme_font_override("font", ART.bold())
	_leave.add_theme_font_size_override("font_size", roundi(17 * _dp))
	_leave.pressed.connect(close)
	_over.add_child(_leave)
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout():
	var view := get_viewport().get_visible_rect().size
	var ins: Array = HUD.safe_insets(get_viewport())
	_device = PROMPTS.device()
	_leave.text = "Stand up" if _device == "touch" else PROMPTS.key("gear") + "  Stand up"
	_leave.size = Vector2.ZERO
	_leave.size = _leave.get_combined_minimum_size()
	size = Vector2(STEP * 7 + 40, HIGH) * _dp
	position = Vector2((view.x - size.x) * .5, view.y - ins[3] - size.y - 26 * _dp)
	_leave.position = Vector2((size.x - _leave.size.x) * .5, -_leave.size.y - 12 * _dp)
	queue_redraw()

func light(index: int):
	_lit[index] = 1.0
	queue_redraw()

func close():
	if is_instance_valid(player): player.stop(stay.p)

func _process(dt: float):
	if PROMPTS.device() != _device: _layout()
	var glowing := false
	for i in 7:
		if _lit[i] > 0.0:
			_lit[i] = maxf(0.0, _lit[i] - dt * 2.6)
			glowing = true
	if glowing: queue_redraw()
	var p: Node3D = stay.p
	if not is_instance_valid(p): return
	var push := Vector2(p._iax("move_left", "move_right"), p._iax("move_forward", "move_back")).length()
	if push < .25: _let_go = true
	elif _let_go and push > .6: close()

func press(index: int):
	player.note(stay, index)

# ui/controller_ui.gd asks here first.
func pad_input(e: InputEvent) -> bool:
	if e is InputEventJoypadButton:
		if e.pressed:
			if e.button_index in PAD: press(PAD.find(e.button_index))
			elif e.button_index == JOY_BUTTON_B: close()
			elif e.button_index == JOY_BUTTON_START: return false
		return true
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode in KEYS: press(KEYS.find(e.keycode))
		elif e.is_action("use") or e.is_action("gear"): close()
		else: return false
		return true
	return false

func _gui_input(e: InputEvent):
	if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		var i := floori((e.position.x - 20 * _dp) / (STEP * _dp))
		if i >= 0 and i < 7: press(i)
		accept_event()

func _draw():
	draw_style_box(ART.sign(P.WALNUT, roundi(24 * _dp)), Rect2(Vector2.ZERO, size))
	for i in 7:
		var on: float = _lit[i]
		var tint := Color.from_hsv(.02 + i * .085, .60, .90)
		var key := Rect2(Vector2(20 + i * STEP + 4, 14 + 5 * on) * _dp, Vector2(STEP - 8, HIGH - 28) * _dp)
		draw_style_box(ART.sign(P.PAPER.lerp(tint, on * .85), roundi(12 * _dp)), key)
		var c := key.position + Vector2(key.size.x * .5, key.size.y - 26 * _dp)
		draw_circle(c, 17 * _dp, tint, true, -1, true)
		_mark(i, c)

func _mark(i: int, c: Vector2):
	if _device == "touch":
		draw_circle(c, 6 * _dp, P.PAPER, true, -1, true)
		return
	if _device == "pad" and i < 4:
		var way: Vector2 = [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN][i] * _dp
		var side := way.orthogonal()
		draw_colored_polygon(PackedVector2Array([c + way * 9, c - way * 5 + side * 8, c - way * 5 - side * 8]), P.PAPER)
		return
	var text: String = LETTERS[i] if _device == "pad" else str(i + 1)
	draw_string(ART.bold(), c + Vector2(-17, 7) * _dp, text, HORIZONTAL_ALIGNMENT_CENTER, 34 * _dp, roundi(19 * _dp), P.PAPER)
