extends CanvasLayer
# A Greenville Welcome HUD: the one group indicator (a small top banner: how close the delegation is),
# short captions (the delegates, Shannon), a pop line, the switch-wheels card for Shannon's e-bike.
# Everything registers with the shared overlap arbiter (ui/ui_layout.gd) and works with
# keyboard, gamepad and touch.
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const CAPTION_SECONDS := 4.0
const POP_SECONDS := 1.6
const NEAR_SECONDS := 5.0    # with everybody around you the banner goes: you see them yourself
const INK := Color("1f2a2b")
const TEXT := Color("f4e6bd")
const NEAR := Color("5fc46a")
const FAR := Color("e0a24a")
var main: Node
var root: Control
var caption: Label
var banner: PanelContainer
var title: Label
var line: Label
var meter: Control
var pop: Label
var lesson: PanelContainer
var lesson_kicker: Label
var lesson_title: Label
var lesson_body: Label
var meter_value := 1.0
var _queue: Array = []
var _caption_t := 0.0
var _pop_t := 0.0
var _near_t := 0.0

func _init(owner_main: Node):
	main = owner_main
	name = "GreenvilleWelcomeHud"
	layer = 6
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready():
	root = Control.new(); root.name = "Root"; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if main and main.get("MENUS"): root.theme = main.MENUS.make_theme()
	add_child(root)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(460, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 20); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	_build_banner()
	pop = Label.new(); pop.set_anchors_preset(Control.PRESET_CENTER); pop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pop.grow_vertical = Control.GROW_DIRECTION_BOTH; pop.position.y = -150; pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop.add_theme_font_size_override("font_size", 34); pop.add_theme_color_override("font_color", PROPS.GOLD)
	pop.add_theme_color_override("font_outline_color", INK); pop.add_theme_constant_override("outline_size", 10)
	pop.mouse_filter = Control.MOUSE_FILTER_IGNORE; pop.modulate.a = 0.0
	root.add_child(pop)
	_build_lesson()

func _exit_tree():
	for c in [caption, banner, lesson]: LAYOUT.remove(c)

func _panel(bg := Color(INK, .82), border := Color(PROPS.GOLD, .55)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new(); sb.bg_color = bg; sb.border_color = border; sb.set_border_width_all(2)
	sb.set_corner_radius_all(14); sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 8; sb.content_margin_bottom = 10
	return sb

func _label(parent: Control, size: int, color: Color, caps := false) -> Label:
	var l := Label.new(); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color)
	if caps: l.theme_type_variation = "SmallCaps"
	parent.add_child(l)
	return l

# --- the group indicator ----------------------------------------------------------------------
func _build_banner():
	banner = PanelContainer.new(); banner.mouse_filter = Control.MOUSE_FILTER_IGNORE; banner.visible = false
	banner.add_theme_stylebox_override("panel", _panel())
	root.add_child(banner); LAYOUT.add(banner, "tc", 2)
	var col := VBoxContainer.new(); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_theme_constant_override("separation", 3)
	banner.add_child(col)
	title = _label(col, 14, PROPS.GOLD, true)
	title.text = "THE DELEGATION"
	line = _label(col, 20, TEXT)
	meter = Control.new(); meter.custom_minimum_size = Vector2(300, 14); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_meter); col.add_child(meter)

# closeness 0..1 (RULES.closeness); words from RULES.indicator_words.
func show_group(on: bool, closeness := 1.0, words := ""):
	if not on: _near_t = 0.0
	elif closeness < .999: _near_t = 2.5
	elif _near_t > 0.0: _near_t -= get_physics_process_delta_time()
	banner.visible = on and _near_t > 0.0
	if not banner.visible: return
	line.text = words
	line.add_theme_color_override("font_color", TEXT if closeness >= .999 else FAR.lerp(TEXT, closeness))
	if absf(meter_value - closeness) > .002:
		meter_value = clampf(closeness, 0.0, 1.0)
		meter.queue_redraw()

func _draw_meter():
	var w := meter.size.x
	meter.draw_rect(Rect2(0, 2, w, 10), Color(0.08, 0.07, 0.06, .85))
	meter.draw_rect(Rect2(2, 4, (w - 4) * meter_value, 6), FAR.lerp(NEAR, meter_value))

# --- captions & pops ------------------------------------------------------------------
func say(speaker: String, text: String, seconds := CAPTION_SECONDS):
	_queue.append([speaker, text, seconds])
	if not caption.visible: _next_caption()

func _next_caption():
	if _queue.is_empty():
		caption.visible = false; return
	var entry: Array = _queue.pop_front()
	caption.size = Vector2.ZERO   # the last line may have been a taller one
	caption.text = ("%s · %s" % [entry[0], entry[1]]) if str(entry[0]) != "" else str(entry[1])
	_caption_t = float(entry[2]); caption.visible = true

func clear_captions():
	_queue.clear(); caption.visible = false

func popup(text: String, color := PROPS.GOLD, seconds := POP_SECONDS):
	pop.text = text; pop.add_theme_color_override("font_color", color)
	_pop_t = seconds; pop.modulate.a = 1.0

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
	if _pop_t > 0.0:
		_pop_t -= dt
		pop.modulate.a = clampf(_pop_t / .4, 0.0, 1.0)

# --- the switch-wheels card (the same words and glyphs as Mike's first ride) ------------------------
func _build_lesson():
	lesson = PanelContainer.new(); lesson.visible = false; lesson.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lesson.add_theme_stylebox_override("panel", _panel(Color(INK, .9)))
	root.add_child(lesson); LAYOUT.add(lesson, "tc", 3)
	var col := VBoxContainer.new(); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; lesson.add_child(col)
	lesson_kicker = _label(col, 14, PROPS.GOLD, true)
	lesson_title = _label(col, 24, TEXT)
	lesson_body = _label(col, 18, Color(TEXT, .9))
	lesson_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; lesson_body.custom_minimum_size = Vector2(420, 0)

func show_lesson(on: bool, kicker := "", heading := "", body := ""):
	lesson.visible = on
	if on: lesson_kicker.text = kicker; lesson_title.text = heading; lesson_body.text = body

func flash():
	var f := ColorRect.new(); f.color = Color(1, .97, .9, .7); f.set_anchors_preset(Control.PRESET_FULL_RECT); f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(f)
	var t := f.create_tween(); t.tween_property(f, "color:a", 0.0, .4); t.tween_callback(f.queue_free)

func hide_all():
	clear_captions(); show_group(false); show_lesson(false)
