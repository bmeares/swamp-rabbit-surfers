extends CanvasLayer
# A Greenville Welcome HUD: one readout per beat in a top banner (the together meter, pennants caught,
# the group's readiness, the trolley countdown), short captions (Shannon, the delegates), a big pop
# line, the e-bike lesson card, the pointing reticle, the viewfinder (frame, a ready chip over each
# delegate, a SNAP button for touch) and the closing star card. Everything registers with the shared
# overlap arbiter (ui/ui_layout.gd) and works with keyboard, gamepad and touch.
signal continued
signal chip_tapped(i: int)
signal snap_tapped
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const CAPTION_SECONDS := 4.0
const POP_SECONDS := 1.3
const INK := Color("1f2a2b")
const TEXT := Color("f4e6bd")
const CHIP_COLORS := {"ready": Color("5fc46a"), "far": Color("e0a24a"), "phone": Color("e0564a"), "blink": Color("8d8a80")}
const CHIP_WORDS := {"ready": "Ready", "far": "Too far", "phone": "On phone", "blink": "Blinking"}
var main: Node
var root: Control
var caption: Label
var banner: PanelContainer
var title: Label
var banner_stars: Control
var line: Label
var meter: Control
var pop: Label
var lesson: PanelContainer
var lesson_kicker: Label
var lesson_title: Label
var lesson_body: Label
var reticle: Control
var reticle_label: Label
var finder: Control
var finder_hint: Label
var snap_button: Button
var chips: Array = []          # one Button per delegate in the viewfinder
var card: CenterContainer
var card_panel: PanelContainer
var card_rows: VBoxContainer
var card_button: Button
var meter_value := 1.0
var meter_label := ""
var meter_mode := "together"   # together | countdown
var _queue: Array = []
var _caption_t := 0.0
var _pop_t := 0.0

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
	_build_finder()
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(460, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 20); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	_build_banner()
	_build_reticle()
	pop = Label.new(); pop.set_anchors_preset(Control.PRESET_CENTER); pop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pop.grow_vertical = Control.GROW_DIRECTION_BOTH; pop.position.y = -150; pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop.add_theme_font_size_override("font_size", 44); pop.add_theme_color_override("font_color", PROPS.GOLD)
	pop.add_theme_color_override("font_outline_color", INK); pop.add_theme_constant_override("outline_size", 12)
	pop.mouse_filter = Control.MOUSE_FILTER_IGNORE; pop.modulate.a = 0.0
	root.add_child(pop)
	_build_lesson()
	_build_card()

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

# --- banner: one readout per beat -------------------------------------------------------------
func _build_banner():
	banner = PanelContainer.new(); banner.mouse_filter = Control.MOUSE_FILTER_IGNORE; banner.visible = false
	banner.add_theme_stylebox_override("panel", _panel())
	root.add_child(banner); LAYOUT.add(banner, "tc", 2)
	var col := VBoxContainer.new(); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_theme_constant_override("separation", 4)
	banner.add_child(col)
	var head := HBoxContainer.new(); head.alignment = BoxContainer.ALIGNMENT_CENTER; head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(head)
	title = _label(head, 15, PROPS.GOLD, true)
	banner_stars = stars_row(0, 20.0); head.add_child(banner_stars)
	line = _label(col, 22, TEXT)
	meter = Control.new(); meter.custom_minimum_size = Vector2(360, 26); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_meter); col.add_child(meter)

func stars_row(filled: int, size: float) -> Control:
	var row := Control.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(size * 3.0 + 8.0, size)
	row.set_meta("filled", filled)
	row.draw.connect(_draw_stars.bind(row, size))
	return row

func set_stars(row: Control, filled: int):
	if int(row.get_meta("filled", -1)) == filled: return
	row.set_meta("filled", filled); row.queue_redraw()

func _draw_stars(row: Control, size: float):
	var filled := int(row.get_meta("filled", 0))
	for i in 3:
		var c := Vector2(size * .5 + i * (size + 4.0), row.size.y * .5)
		var pts := PackedVector2Array()
		for k in 10:
			var r := size * (.5 if k % 2 == 0 else .21)
			pts.append(c + Vector2.from_angle(-PI * .5 + k * PI / 5.0) * r)
		row.draw_colored_polygon(pts, PROPS.GOLD if i < filled else Color(TEXT, .14))
		pts.append(pts[0]); row.draw_polyline(pts, Color(PROPS.GOLD, .9) if i < filled else Color(TEXT, .45), 1.5, true)

# heading "" keeps the banner's words; stars < 0 hides the star row.
func show_banner(on: bool, heading := "", text := "", stars := -1):
	banner.visible = on
	if not on: return
	if heading != "": title.text = heading
	line.text = text; line.visible = text != ""
	banner_stars.visible = stars >= 0
	if stars >= 0: set_stars(banner_stars, stars)

# The meter under the line: "together" (0..1, green when high) or "countdown" (share of the time left).
func show_meter(on: bool, mode := "together", value := 1.0, words := ""):
	meter.visible = on
	meter_mode = mode; meter_label = words
	if absf(meter_value - value) > .002 or not on:
		meter_value = clampf(value, 0.0, 1.0)
	meter.queue_redraw()

func _draw_meter():
	var w := meter.size.x; var y := 4.0
	meter.draw_rect(Rect2(0, y, w, 12), Color(0.08, 0.07, 0.06, .85))
	var c := CHIP_COLORS.ready
	if meter_mode == "together":
		c = CHIP_COLORS.phone.lerp(PROPS.GOLD, clampf(meter_value * 2.0, 0, 1)).lerp(CHIP_COLORS.ready, clampf((meter_value - .6) * 2.5, 0, 1))
		for mark in RULES.TOGETHER_STARS: meter.draw_rect(Rect2(w * float(mark), y, 2, 12), Color(TEXT, .45))
	else:
		c = SKY_BLUE if meter_value > .25 else PROPS.GOLD
	meter.draw_rect(Rect2(2, y + 2, (w - 4) * meter_value, 8), c)
	var font := meter.get_theme_font("font", "Label")
	if font and meter_label != "": meter.draw_string(font, Vector2(0, y + 26), meter_label, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(TEXT, .85))
const SKY_BLUE := Color("6cb6d9")

# --- captions & pops ------------------------------------------------------------------
func say(speaker: String, text: String, seconds := CAPTION_SECONDS):
	_queue.append([speaker, text, seconds])
	if not caption.visible: _next_caption()

func _next_caption():
	if _queue.is_empty():
		caption.visible = false; return
	var entry: Array = _queue.pop_front()
	caption.text = ("%s · %s" % [entry[0], entry[1]]) if str(entry[0]) != "" else str(entry[1])
	_caption_t = float(entry[2]); caption.visible = true

func clear_captions():
	_queue.clear(); caption.visible = false

func captions_busy() -> bool:
	return caption.visible or not _queue.is_empty()

func popup(text: String, color := PROPS.GOLD, seconds := POP_SECONDS):
	pop.text = text; pop.add_theme_color_override("font_color", color)
	_pop_t = seconds; pop.modulate.a = 1.0
	pop.pivot_offset = pop.size * .5; pop.scale = Vector2.ONE * 1.35
	pop.create_tween().tween_property(pop, "scale", Vector2.ONE, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
	if _pop_t > 0.0:
		_pop_t -= dt
		pop.modulate.a = clampf(_pop_t / .4, 0.0, 1.0)

# --- the lesson card (switch wheels / boost; the same words and glyphs as Mike's first ride) ------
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

# --- the pointing reticle (questions) --------------------------------------------------------------
func _build_reticle():
	reticle = Control.new(); reticle.set_anchors_preset(Control.PRESET_FULL_RECT); reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.visible = false; reticle.draw.connect(_draw_reticle)
	root.add_child(reticle)
	reticle_label = Label.new(); reticle_label.theme_type_variation = "HudPill"; reticle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle_label.add_theme_font_size_override("font_size", 19); reticle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle_label.set_anchors_preset(Control.PRESET_CENTER); reticle_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	reticle_label.position.y = 46
	reticle.add_child(reticle_label)

var _reticle_on := false
func show_reticle(on: bool, words := "", locked := false):
	reticle.visible = on
	_reticle_on = locked
	reticle_label.text = words; reticle_label.visible = words != ""
	reticle.queue_redraw()

func _draw_reticle():
	var c := reticle.size * .5
	var col := Color(PROPS.GOLD) if _reticle_on else Color(TEXT, .8)
	reticle.draw_arc(c, 26.0 if _reticle_on else 20.0, 0, TAU, 40, Color(INK, .6), 7.0, true)
	reticle.draw_arc(c, 26.0 if _reticle_on else 20.0, 0, TAU, 40, col, 3.0, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		reticle.draw_line(c + d * 8.0, c + d * 14.0, col, 3.0, true)

# --- the viewfinder ----------------------------------------------------------------------------
func _build_finder():
	finder = Control.new(); finder.name = "Viewfinder"; finder.set_anchors_preset(Control.PRESET_FULL_RECT)
	finder.mouse_filter = Control.MOUSE_FILTER_IGNORE; finder.visible = false; finder.draw.connect(_draw_finder)
	root.add_child(finder)
	finder_hint = Label.new(); finder_hint.theme_type_variation = "HudPill"; finder_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finder_hint.add_theme_font_size_override("font_size", 18); finder_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finder_hint.anchor_left = .5; finder_hint.anchor_right = .5; finder_hint.anchor_top = 1.0; finder_hint.anchor_bottom = 1.0
	finder_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH; finder_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	finder_hint.offset_bottom = -26
	finder.add_child(finder_hint)
	snap_button = Button.new(); snap_button.text = "SNAP"; snap_button.focus_mode = Control.FOCUS_NONE
	snap_button.custom_minimum_size = Vector2(118, 74); snap_button.add_theme_font_size_override("font_size", 24)
	snap_button.anchor_left = 1.0; snap_button.anchor_right = 1.0; snap_button.anchor_top = .5; snap_button.anchor_bottom = .5
	snap_button.offset_left = -150; snap_button.offset_right = -32; snap_button.offset_top = -37; snap_button.offset_bottom = 37
	snap_button.button_down.connect(func(): snap_tapped.emit())
	finder.add_child(snap_button)

var _finder_cursor := -1
func show_finder(on: bool, count := 0):
	finder.visible = on
	if not on:
		for c in chips: c.visible = false
		return
	while chips.size() < count:
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(104, 40)
		b.add_theme_font_size_override("font_size", 16)
		var i := chips.size()
		b.button_down.connect(func(): chip_tapped.emit(i))
		finder.add_child(b); chips.append(b)
	snap_button.visible = PROMPTS.device() == "touch"

# One chip per delegate: screen position (or INF to hide), state ("ready", "far", "phone", "blink"), cursor on it.
func set_chip(i: int, at: Vector2, state: String, cursor: bool):
	if i >= chips.size(): return
	var b: Button = chips[i]
	b.visible = at.is_finite()
	if not b.visible: return
	b.text = ("✓ " if state == "ready" else "") + CHIP_WORDS.get(state, state)
	var col: Color = CHIP_COLORS.get(state, CHIP_COLORS.blink)
	for st in ["normal", "hover", "pressed"]:
		var sb := _panel(col if st != "pressed" else col.lightened(.2), Color("ffffff") if cursor else Color(INK, .6))
		sb.set_corner_radius_all(10); sb.set_border_width_all(4 if cursor else 2)
		sb.content_margin_top = 3; sb.content_margin_bottom = 3; sb.content_margin_left = 8; sb.content_margin_right = 8
		b.add_theme_stylebox_override(st, sb)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(key, INK if state != "blink" else Color("ffffff"))
	b.size = b.get_combined_minimum_size()
	var w := root.size.x if root.size.x > 0 else 1280.0
	b.position = Vector2(clampf(at.x - b.size.x * .5, 8, w - b.size.x - 8), maxf(at.y - b.size.y - 8, 70.0))

func set_finder_hint(text: String):
	finder_hint.text = text; finder_hint.visible = text != ""

func _draw_finder():
	var s := finder.size
	var m := Vector2(s.x * .06, s.y * .1)
	var col := Color(TEXT, .9)
	var k := 46.0
	for corner in [Vector2(m.x, m.y), Vector2(s.x - m.x, m.y), Vector2(m.x, s.y - m.y), Vector2(s.x - m.x, s.y - m.y)]:
		var dx := k if corner.x < s.x * .5 else -k
		var dy := k if corner.y < s.y * .5 else -k
		finder.draw_line(corner, corner + Vector2(dx, 0), col, 4.0)
		finder.draw_line(corner, corner + Vector2(0, dy), col, 4.0)
	finder.draw_circle(Vector2(s.x - m.x - 26, m.y + 26), 8.0, Color("e0564a"))

# The off-screen pointer: a gold arrow on the screen's edge toward `dir` (screen space, y down); INF hides it.
var _off_dirs: Array = []
var _off: Control
func set_offscreen(dir: Vector2):
	set_offscreen_many([dir] if dir.is_finite() else [])

# Several pointers at once (the question's candidates that are out of view).
func set_offscreen_many(dirs: Array):
	if _off == null:
		_off = Control.new(); _off.set_anchors_preset(Control.PRESET_FULL_RECT); _off.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_off.draw.connect(_draw_off); root.add_child(_off)
	if dirs == _off_dirs: return
	_off_dirs = dirs.duplicate()
	_off.visible = not dirs.is_empty()
	_off.queue_redraw()

func _draw_off():
	for d0 in _off_dirs: _draw_one(Vector2(d0))

func _draw_one(d: Vector2):
	var s := _off.size; var c := s * .5
	d = d.normalized()
	var k := minf((s.x * .5 - 60.0) / maxf(absf(d.x), .001), (s.y * .5 - 70.0) / maxf(absf(d.y), .001))
	var tip := c + d * k
	var side := d.orthogonal()
	var pts := PackedVector2Array([tip + d * 26.0, tip - d * 14.0 + side * 22.0, tip - d * 14.0 - side * 22.0])
	_off.draw_colored_polygon(pts, Color(INK, .7))
	var inner := PackedVector2Array([tip + d * 20.0, tip - d * 9.0 + side * 16.0, tip - d * 9.0 - side * 16.0])
	_off.draw_colored_polygon(inner, PROPS.GOLD)

func flash():
	var f := ColorRect.new(); f.color = Color(1, .97, .9, .7); f.set_anchors_preset(Control.PRESET_FULL_RECT); f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(f)
	var t := f.create_tween(); t.tween_property(f, "color:a", 0.0, .4); t.tween_callback(f.queue_free)

# --- the closing star card ----------------------------------------------------------------------
func _build_card():
	card = CenterContainer.new(); card.visible = false; card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	card_panel = PanelContainer.new()
	var sb := _panel(Color(INK, .94), Color(PROPS.GOLD, .9)); sb.content_margin_left = 34; sb.content_margin_right = 34; sb.content_margin_top = 18; sb.content_margin_bottom = 20
	card_panel.add_theme_stylebox_override("panel", sb)
	card.add_child(card_panel)
	card_rows = VBoxContainer.new(); card_rows.add_theme_constant_override("separation", 8); card_panel.add_child(card_rows)
	card_button = Button.new(); card_button.focus_mode = Control.FOCUS_NONE
	card_button.add_theme_font_size_override("font_size", 20)
	card_button.pressed.connect(_continue)

# rows: [[label, stars]], overall stars, a short note, an optional photo texture.
func show_card(rows: Array, total: int, note: String, photo: Texture2D = null):
	if card_button.get_parent(): card_button.get_parent().remove_child(card_button)
	for c in card_rows.get_children(): c.queue_free()
	_label(card_rows, 15, PROPS.GOLD, true).text = "A GREENVILLE WELCOME · TOUR COMPLETE"
	var big_row := CenterContainer.new(); card_rows.add_child(big_row)
	big_row.add_child(stars_row(total, 54.0))
	if photo:
		var pic := TextureRect.new(); pic.texture = photo; pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.custom_minimum_size = Vector2(300, 150)
		card_rows.add_child(pic)
	for row in rows:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 18); card_rows.add_child(h)
		var name_label := Label.new(); name_label.text = str(row[0]); name_label.custom_minimum_size = Vector2(260, 0)
		name_label.add_theme_font_size_override("font_size", 21); name_label.add_theme_color_override("font_color", TEXT); h.add_child(name_label)
		h.add_child(stars_row(int(row[1]), 24.0))
	var foot := _label(card_rows, 17, Color(TEXT, .9)); foot.text = note
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; foot.custom_minimum_size = Vector2(400, 0)
	card_button.text = "Continue" + ("" if PROMPTS.device() == "touch" else "  ·  " + ("A" if PROMPTS.device() == "pad" else "Enter"))
	card_rows.add_child(card_button)
	card.visible = true
	clear_captions()
	banner.visible = false; lesson.visible = false; reticle.visible = false; show_finder(false)
	card_panel.modulate.a = 0.0
	card_panel.create_tween().tween_property(card_panel, "modulate:a", 1.0, .25)

func card_showing() -> bool:
	return card.visible

func _continue():
	if not card.visible: return
	card.visible = false
	continued.emit()

func _input(e: InputEvent):
	if not card.visible: return
	if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F]) \
			or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_X]):
		get_viewport().set_input_as_handled()
		_continue()

func hide_all():
	clear_captions(); show_banner(false); show_lesson(false); show_reticle(false); show_finder(false); card.visible = false
