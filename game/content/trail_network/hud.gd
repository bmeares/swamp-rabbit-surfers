extends CanvasLayer
# Trail Network presentation: short walkie captions, the arrow chooser, the
# race strip and the countdown. Every piece is placed by the shared HUD overlap
# arbiter and works with keyboard, gamepad and touch.
signal chosen(id: String)
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const COLORS = preload("res://content/trail_network/props.gd").COLORS
const CAPTION_SECONDS := 4.5
const STICK := .65
var main: Node
var caption: Label
var choice_box: VBoxContainer
var choice_title: Label
var choice_row: HBoxContainer
var race: Control
var race_label: Label
var countdown: Label
var meter: Label
var _queue: Array = []
var _caption_t := 0.0
var _options: Array = []
var _stick_ready := true
var race_you := 0.0
var race_rival := 0.0

func _init(owner_main: Node):
	main = owner_main
	name = "TrailNetworkHud"
	layer = 6
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready():
	var root := Control.new(); root.name = "Root"; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if main and main.get("MENUS"): root.theme = main.MENUS.make_theme()
	add_child(root)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(420, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 19); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	choice_box = VBoxContainer.new(); choice_box.visible = false; choice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_box.add_theme_constant_override("separation", 8)
	root.add_child(choice_box); LAYOUT.add(choice_box, "bc", 4)
	choice_title = Label.new(); choice_title.theme_type_variation = "HudPill"; choice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choice_title.add_theme_font_size_override("font_size", 20)
	choice_box.add_child(choice_title)
	choice_row = HBoxContainer.new(); choice_row.alignment = BoxContainer.ALIGNMENT_CENTER; choice_row.add_theme_constant_override("separation", 14)
	choice_box.add_child(choice_row)
	meter = Label.new(); meter.theme_type_variation = "HudPillCaps"; meter.visible = false; meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_font_size_override("font_size", 20)
	root.add_child(meter); LAYOUT.add(meter, "tc", 5)
	race = Control.new(); race.custom_minimum_size = Vector2(420, 54); race.visible = false; race.mouse_filter = Control.MOUSE_FILTER_IGNORE
	race.draw.connect(_draw_race); root.add_child(race); LAYOUT.add(race, "tc", 4)
	race_label = Label.new(); race_label.theme_type_variation = "HudPillCaps"; race_label.position = Vector2(0, 30)
	race_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; race_label.size = Vector2(420, 24); race.add_child(race_label)
	countdown = Label.new(); countdown.visible = false; countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown.set_anchors_preset(Control.PRESET_CENTER); countdown.size = Vector2(360, 160); countdown.position = -countdown.size * .5
	countdown.pivot_offset = countdown.size * .5
	countdown.add_theme_font_size_override("font_size", 120); countdown.add_theme_color_override("font_color", COLORS.gold)
	countdown.add_theme_color_override("font_outline_color", Color("253f40")); countdown.add_theme_constant_override("outline_size", 18)
	root.add_child(countdown)

func _exit_tree():
	for c in [caption, choice_box, race, meter]: LAYOUT.remove(c)

# The task's own score, always on screen while it runs: "Count 7/10 · Streak x2".
func show_meter(text: String):
	meter.visible = text != ""
	if meter.text != text: meter.text = text

# A short pop of the score pill when it changes for the better.
func pulse_meter(color := Color("8fe08a")):
	meter.pivot_offset = meter.size * .5
	var tween := meter.create_tween()
	meter.scale = Vector2.ONE * 1.25; meter.modulate = color
	tween.tween_property(meter, "scale", Vector2.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(meter, "modulate", Color.WHITE, .5)

# --- captions ---------------------------------------------------------------------
func say(speaker: String, text: String, seconds := CAPTION_SECONDS):
	_queue.append([speaker, text, seconds])
	if not caption.visible: _next_caption()

func _next_caption():
	if _queue.is_empty():
		caption.visible = false; return
	var line: Array = _queue.pop_front()
	caption.text = ("%s · %s" % [line[0], line[1]]) if str(line[0]) != "" else str(line[1])
	_caption_t = float(line[2]); caption.visible = true

func clear_captions():
	_queue.clear(); caption.visible = false

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
	if race.visible: race.queue_redraw()

# --- chooser ------------------------------------------------------------------------
# options: [{id, glyph, label, key}] left to right (two or three).
func choose(title: String, options: Array):
	_options = options
	for c in choice_row.get_children(): c.queue_free()
	choice_title.text = title
	for option in options:
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE
		b.text = "%s\n%s" % [option.glyph, option.label]
		var hint := _hint(option)
		if hint != "": b.text += "\n" + hint
		b.custom_minimum_size = Vector2(138, 112); b.add_theme_font_size_override("font_size", 22)
		b.button_down.connect(_pick.bind(str(option.id)))
		choice_row.add_child(b)
	choice_box.visible = true
	_stick_ready = false

func choosing() -> bool:
	return choice_box.visible

func close_choice():
	choice_box.visible = false; _options = []

func _hint(option: Dictionary) -> String:
	match PROMPTS.device():
		"touch": return ""
		"pad": return {"left": "D-pad ◀", "straight": "D-pad ▲", "right": "D-pad ▶"}.get(str(option.get("key", "")), "")
	return {"left": "← / A", "straight": "↑ / W", "right": "→ / D"}.get(str(option.get("key", "")), "")

func _pick(id: String):
	if not choice_box.visible: return
	chosen.emit(id)

func _key_option(key: String) -> String:
	for option in _options:
		if str(option.get("key", "")) == key: return str(option.id)
	return ""

func _input(e: InputEvent):
	if not choice_box.visible: return
	var key := ""
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_LEFT, KEY_A, KEY_1: key = "left"
			KEY_UP, KEY_W, KEY_2: key = "straight"
			KEY_RIGHT, KEY_D, KEY_3: key = "right"
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_LEFT: key = "left"
			JOY_BUTTON_DPAD_UP: key = "straight"
			JOY_BUTTON_DPAD_RIGHT: key = "right"
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if absf(e.axis_value) < .3: _stick_ready = true
		elif _stick_ready and absf(e.axis_value) > STICK:
			_stick_ready = false
			key = ("left" if e.axis_value < 0 else "right") if e.axis == JOY_AXIS_LEFT_X else ("straight" if e.axis_value < 0 else "")
	if key == "": return
	var id := _key_option(key)
	if id == "": return
	get_viewport().set_input_as_handled()
	_pick(id)

# Brief shake for a wrong answer: the buttons wobble, nothing is lost.
func wobble():
	var tween := choice_row.create_tween()
	var x := choice_row.position.x
	for offset in [14.0, -12.0, 9.0, -6.0, 0.0]: tween.tween_property(choice_row, "position:x", x + offset, .05)

# --- race ---------------------------------------------------------------------------
func show_race(on: bool, you := 0.0, rival := 0.0, status := ""):
	race.visible = on
	race_you = you; race_rival = rival; race_label.text = status; race_label.visible = status != ""

func _draw_race():
	var w := race.size.x; var y := 16.0
	race.draw_rect(Rect2(0, y - 5, w, 10), Color(0.12, 0.1, 0.08, .78))
	race.draw_rect(Rect2(0, y - 5, w * race_you, 10), Color(COLORS.gold, .95))
	var font := race.get_theme_font("font", "Label")
	for dot in [[race_rival, Color("d9793b"), "CALIN"], [race_you, COLORS.gold, "YOU"]]:
		var x: float = clampf(float(dot[0]), 0, 1) * w
		race.draw_circle(Vector2(x, y), 9.0, dot[1]); race.draw_arc(Vector2(x, y), 9.0, 0, TAU, 20, Color("253f40"), 2.0)
		if font: race.draw_string(font, Vector2(x - 22, y - 12), str(dot[2]), HORIZONTAL_ALIGNMENT_CENTER, 44, 13, Color("f4e6bd"))
	race.draw_rect(Rect2(w - 3, y - 12, 3, 24), Color("f4e6bd"))

func count(text: String):
	countdown.text = text; countdown.visible = text != ""
	if text == "": return
	countdown.scale = Vector2.ONE * 1.6; countdown.modulate.a = 1.0
	var tween := countdown.create_tween()
	tween.tween_property(countdown, "scale", Vector2.ONE, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if text == "GO!": tween.tween_property(countdown, "modulate:a", 0.0, .5).set_delay(.4)
