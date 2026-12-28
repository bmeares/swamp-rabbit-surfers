extends CanvasLayer
# Two or three small signs at home: which button decorates, which one changes between the whole room and her own eyes.
# On a pad or keyboard they stand at the bottom right; for fingers they are buttons under the clock.
signal chosen(action: String)
const ART = preload("res://ui/hud_art.gd")
const HUD = preload("res://ui/hud.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const P = preload("res://ui/palette.gd")

var main_hud: Node                       # ui/hud.gd: it fades away while she rests, and these go with it
var _row := BoxContainer.new()
var _said := ""

func _ready():
	name = "HouseHints"
	layer = 3
	_row.add_theme_constant_override("separation", 10)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	get_viewport().size_changed.connect(_place)

func _process(_dt: float):
	if visible and is_instance_valid(main_hud): _row.modulate.a = main_hud._fade

# Whoever has just woken up wants to read what there is to read.
func wake():
	if is_instance_valid(main_hud): main_hud._idle = 0.0

# signs: [[action, words], ...]. Built again only when something about them has changed.
func say(signs: Array):
	var device := PROMPTS.device()
	var now := device + str(signs)
	visible = not signs.is_empty()
	if now == _said: return
	_said = now
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	_row.vertical = device == "touch"
	for s in signs: _row.add_child(_sign(str(s[0]), str(s[1]), device))
	_place()

func _place():
	var view := get_viewport().get_visible_rect().size
	var ins: Array = HUD.safe_insets(get_viewport())
	_row.size = Vector2.ZERO
	_row.size = _row.get_combined_minimum_size()
	var touch := PROMPTS.device() == "touch"
	var dp := SCROLL.dp(get_viewport()) if touch else 1.
	_row.scale = Vector2.ONE * dp
	_row.position = Vector2(view.x - ins[2] - 20 - _row.size.x * dp, ins[1] + 150 if touch else view.y - ins[3] - 32 - _row.size.y)

func _sign(action: String, words: String, device: String) -> Control:
	var sign := PanelContainer.new()
	var decorate := action == "cycle_mode"
	var paper := ART.sign(P.HONEY if decorate else Color(ART.PAPER, .94), 22, 14, 6)
	paper.content_margin_left = 7
	sign.add_theme_stylebox_override("panel", paper)
	sign.accessibility_name = words
	sign.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if device == "touch": sign.custom_minimum_size.y = 46
	sign.mouse_filter = Control.MOUSE_FILTER_STOP
	sign.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
			sign.accept_event()
			chosen.emit(action))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key := PROMPTS.key(action) if device != "touch" else ""
	var mark := Control.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = Vector2(maxf(30, ART.bold().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 16), 30)
	if key == "D-pad left":
		mark.custom_minimum_size = Vector2(30, 30)
		mark.draw.connect(_draw_pad.bind(mark))
	else: mark.draw.connect(func(): HUD.key_glyph(mark, mark.size * .5, device, key))
	line.add_child(mark)
	var label := Label.new()
	ART.type(label, ART.bold() if decorate else ART.body(), 17, ART.INK)
	label.text = words
	line.add_child(label)
	sign.add_child(line)
	return sign

# The direction pad with its left arm lit.
func _draw_pad(mark: Control):
	var c := mark.size * .5
	for way in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var arm := Rect2(c + way * 9 - Vector2(5, 5), Vector2(10, 10))
		mark.draw_rect(arm, ART.JADE if way == Vector2.LEFT else Color(ART.INK, .55))
	mark.draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color(ART.INK, .55))
	mark.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 0), c + Vector2(-7, -4), c + Vector2(-7, 4)]), ART.PAPER)
