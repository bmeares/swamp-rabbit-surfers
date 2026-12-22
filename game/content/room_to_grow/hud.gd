extends CanvasLayer
# Room to Grow HUD: Tina's short captions, the beat banner (yard signals, the wobble
# meter, opening-day count), a big pop line, the "switch to the cargo bike" card, the
# four-kit chooser and the closing star card. Everything registers with the shared
# overlap arbiter (ui/ui_layout.gd) and works with keyboard, gamepad and touch.
signal chosen(kind: String)
signal continued
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const RULES = preload("res://content/room_to_grow/rules.gd")
const PROPS = preload("res://content/room_to_grow/props.gd")
const CAPTION_SECONDS := 4.0
const POP_SECONDS := 1.3
const STICK := .65
const INK := Color("1f2a2b")
const TEXT := Color("f4e6bd")
const SIGNAL_COLORS := {"green": Color("5fc46a"), "red": Color("e0564a"), "wait": Color("8d8a80")}
var main: Node
var root: Control
var caption: Label
var banner: PanelContainer
var title: Label
var banner_stars: Control
var line: Label
var chips: HBoxContainer
var meter: Control
var pop: Label
var lesson: PanelContainer
var lesson_title: Label
var lesson_body: Label
var chooser: VBoxContainer
var chooser_title: Label
var card: CenterContainer
var card_panel: PanelContainer
var card_rows: VBoxContainer
var card_button: Button
var wobble := 0.0
var lean := 0.0
var _queue: Array = []
var _caption_t := 0.0
var _pop_t := 0.0
var _buttons := {}
var _stick_ready := true

func _init(owner_main: Node):
	main = owner_main
	name = "RoomToGrowHud"
	layer = 6
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready():
	root = Control.new(); root.name = "Root"; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if main and main.get("MENUS"): root.theme = main.MENUS.make_theme()
	add_child(root)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(440, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 20); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	_build_banner()
	pop = Label.new(); pop.set_anchors_preset(Control.PRESET_CENTER); pop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pop.grow_vertical = Control.GROW_DIRECTION_BOTH; pop.position.y = -140; pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pop.add_theme_font_size_override("font_size", 44); pop.add_theme_color_override("font_color", PROPS.GOLD)
	pop.add_theme_color_override("font_outline_color", INK); pop.add_theme_constant_override("outline_size", 12)
	pop.mouse_filter = Control.MOUSE_FILTER_IGNORE; pop.modulate.a = 0.0
	root.add_child(pop)
	_build_lesson()
	_build_chooser()
	_build_card()

func _exit_tree():
	for c in [caption, banner, lesson, chooser]: LAYOUT.remove(c)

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

# --- banner ---------------------------------------------------------------------------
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
	chips = HBoxContainer.new(); chips.alignment = BoxContainer.ALIGNMENT_CENTER; chips.add_theme_constant_override("separation", 8)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(chips)
	meter = Control.new(); meter.custom_minimum_size = Vector2(380, 30); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_meter); col.add_child(meter)

# A row of drawn stars (the UI font has no star glyph): `filled` of three, `size` px each.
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
		if i < filled: row.draw_colored_polygon(pts, PROPS.GOLD)
		else: row.draw_colored_polygon(pts, Color(TEXT, .14))
		pts.append(pts[0]); row.draw_polyline(pts, Color(PROPS.GOLD, .9) if i < filled else Color(TEXT, .45), 1.5, true)

func show_banner(on: bool, heading := "", text := "", stars := -1):
	banner.visible = on
	if heading != "":
		title.text = heading
		line.text = text
		line.visible = text != ""
	if heading != "": banner_stars.visible = stars >= 0   # a visibility-only call keeps the stars as they are
	if stars >= 0: set_stars(banner_stars, stars)

func set_line(text: String):
	line.text = text
	line.visible = text != ""

# signals: {"sight": {state, hint}, ...} -> three coloured chips with their short names.
func set_signals(sigs: Dictionary):
	chips.visible = not sigs.is_empty()
	if chips.get_child_count() != RULES.SIGNALS.size():
		for c in chips.get_children(): c.free()
		for id in RULES.SIGNALS:
			var chip := Label.new(); chip.name = id; chip.add_theme_font_size_override("font_size", 16)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE; chip.add_theme_color_override("font_color", INK)
			chips.add_child(chip)
	for id in RULES.SIGNALS:
		var chip: Label = chips.get_node(id)
		var state: String = str(sigs.get(id, {}).get("state", "wait"))
		chip.text = ("✓ " if state == "green" else ("✗ " if state == "red" else "· ")) + RULES.SIGNAL_NAMES[id]
		var sb := _panel(SIGNAL_COLORS[state], Color(INK, .4)); sb.set_corner_radius_all(10)
		sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 3; sb.content_margin_bottom = 3
		chip.add_theme_stylebox_override("normal", sb)
		chip.add_theme_color_override("font_color", INK if state != "wait" else TEXT)

func show_meter(on: bool):
	meter.visible = on

func set_wobble(value: float, lean_value: float):
	wobble = clampf(value, 0.0, 1.0); lean = lean_value
	meter.queue_redraw()

func _draw_meter():
	var w := meter.size.x; var y := 8.0
	meter.draw_rect(Rect2(0, y, w, 14), Color(0.08, 0.07, 0.06, .85))
	var color := SIGNAL_COLORS.green.lerp(PROPS.GOLD, clampf(wobble * 1.6, 0, 1)).lerp(SIGNAL_COLORS.red, clampf((wobble - .6) * 2.5, 0, 1))
	meter.draw_rect(Rect2(2, y + 2, (w - 4) * wobble, 10), color)
	for mark in [.5, .8]: meter.draw_rect(Rect2(w * mark, y, 2, 14), Color(TEXT, .35))
	var font := meter.get_theme_font("font", "Label")
	if font: meter.draw_string(font, Vector2(0, y + 30), "STACK WOBBLE", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(TEXT, .8))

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

# --- switch-wheels card (the same words and glyph as Mike's first-ride lesson) -----------
func _build_lesson():
	lesson = PanelContainer.new(); lesson.visible = false; lesson.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lesson.add_theme_stylebox_override("panel", _panel(Color(INK, .9)))
	root.add_child(lesson); LAYOUT.add(lesson, "tc", 3)
	var col := VBoxContainer.new(); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; lesson.add_child(col)
	_label(col, 14, PROPS.GOLD, true).text = "SWITCH WHEELS"
	lesson_title = _label(col, 24, TEXT)
	lesson_body = _label(col, 18, Color(TEXT, .9))
	lesson_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; lesson_body.custom_minimum_size = Vector2(420, 0)

func show_lesson(on: bool, heading := "", body := ""):
	lesson.visible = on
	if on: lesson_title.text = heading; lesson_body.text = body

# --- the four-kit chooser (opening day) -----------------------------------------------
func _build_chooser():
	chooser = VBoxContainer.new(); chooser.visible = false; chooser.alignment = BoxContainer.ALIGNMENT_CENTER
	chooser.add_theme_constant_override("separation", 6)
	root.add_child(chooser); LAYOUT.add(chooser, "bc", 4)
	chooser_title = Label.new(); chooser_title.theme_type_variation = "HudPill"; chooser_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chooser_title.add_theme_font_size_override("font_size", 19); chooser.add_child(chooser_title)
	var grid := GridContainer.new(); grid.columns = 3; grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 6)
	chooser.add_child(grid)
	var cross := ["", "blocks", "", "ball", "", "paint", "", "books", ""]
	for kind in cross:
		if kind == "":
			var gap := Control.new(); gap.custom_minimum_size = Vector2(132, 52); gap.mouse_filter = Control.MOUSE_FILTER_IGNORE; grid.add_child(gap)
			continue
		var b := Button.new(); b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(150, 62)
		b.add_theme_font_size_override("font_size", 19)
		# A picture of the kit, the direction to press, and its name small underneath (accessibility).
		var row := HBoxContainer.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.set_anchors_preset(Control.PRESET_FULL_RECT); row.add_theme_constant_override("separation", 8); b.add_child(row)
		var art := Control.new(); art.custom_minimum_size = Vector2(46, 46); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		art.draw.connect(_draw_kit.bind(art, kind)); row.add_child(art)
		var words := VBoxContainer.new(); words.mouse_filter = Control.MOUSE_FILTER_IGNORE; words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation", -4); row.add_child(words)
		var arrow := Label.new(); arrow.name = "Arrow"; arrow.add_theme_font_size_override("font_size", 26); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.add_theme_color_override("font_color", Color.WHITE); arrow.add_theme_color_override("font_outline_color", INK); arrow.add_theme_constant_override("outline_size", 6)
		words.add_child(arrow)
		var word := Label.new(); word.name = "Word"; word.text = RULES.KIT_NAMES[kind]; word.add_theme_font_size_override("font_size", 13); word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		word.add_theme_color_override("font_color", Color(1, 1, 1, .85)); words.add_child(word)
		var color: Color = PROPS.KIT_COLORS[kind]
		for state in ["normal", "hover", "pressed"]:
			var sb := _panel(color if state != "pressed" else color.lightened(.25), Color(INK, .6)); sb.set_corner_radius_all(12)
			sb.content_margin_top = 4; sb.content_margin_bottom = 4
			b.add_theme_stylebox_override(state, sb)
		for key in ["font_color", "font_hover_color", "font_pressed_color"]: b.add_theme_color_override(key, Color.WHITE)
		b.add_theme_color_override("font_outline_color", INK); b.add_theme_constant_override("outline_size", 6)
		b.button_down.connect(_pick.bind(kind))
		grid.add_child(b)
		_buttons[kind] = b

func show_chooser(on: bool, heading := ""):
	chooser.visible = on
	chooser_title.text = heading
	if not on: return
	_stick_ready = false
	for kind in _buttons:
		var b: Button = _buttons[kind]
		var hint := _hint(RULES.KIT_KEYS[kind])
		var arrow: Label = b.find_child("Arrow", true, false)
		arrow.text = hint; arrow.visible = hint != ""

func choosing() -> bool:
	return chooser.visible

func flash(kind: String, good: bool):
	var b: Button = _buttons.get(kind)
	if b == null: return
	var tween := b.create_tween()
	if good:
		b.pivot_offset = b.size * .5
		tween.tween_property(b, "scale", Vector2.ONE * 1.15, .08); tween.tween_property(b, "scale", Vector2.ONE, .12)
	else:
		var x := b.position.x
		for offset in [10.0, -8.0, 6.0, 0.0]: tween.tween_property(b, "position:x", x + offset, .05)

# The kit as a little picture, matching the 3D kits (props.gd _icon): ball, blocks, paint pots, books.
func _draw_kit(c: Control, kind: String):
	var w := c.size.x; var h := c.size.y; var o := Vector2(w, h) * .5
	var ink := Color(INK, .9)
	match kind:
		"ball":
			c.draw_circle(o, w * .36, Color("e8724f")); c.draw_arc(o, w * .36, 0, TAU, 28, ink, 2.0, true)
			c.draw_line(o + Vector2(-w * .36, 0), o + Vector2(w * .36, 0), Color("f4e6bd"), 4.0)
		"blocks":
			var sz := w * .3
			for r in [[Vector2(-sz, 0), Color("e0564a")], [Vector2(0, 0), Color("4f8fe8")], [Vector2(-sz * .5, -sz), Color("f2c14e")]]:
				var rect := Rect2(o + r[0] + Vector2(0, sz * .1), Vector2(sz, sz))
				c.draw_rect(rect, r[1]); c.draw_rect(rect, ink, false, 2.0)
		"paint":
			for i in 3:
				var rect := Rect2(o + Vector2(-w * .4 + i * w * .28, h * .02), Vector2(w * .22, h * .3))
				c.draw_rect(rect, [Color("e0564a"), Color("f2c14e"), Color("4f8fe8")][i]); c.draw_rect(rect, ink, false, 2.0)
			c.draw_line(o + Vector2(w * .05, -h * .05), o + Vector2(w * .3, -h * .42), Color("8a6440"), 4.0)
			c.draw_circle(o + Vector2(w * .32, -h * .42), w * .07, Color("b46bd1"))
		"books":
			for i in 3:
				var rect := Rect2(o + Vector2(-w * .36 + (i % 2) * 3.0, h * .18 - i * h * .17), Vector2(w * .7, h * .15))
				c.draw_rect(rect, [Color("4fa65a"), Color("e8724f"), Color("4f8fe8")][i]); c.draw_rect(rect, ink, false, 2.0)

func _hint(dir: String) -> String:
	match PROMPTS.device():
		"touch": return ""
		"pad": return {"left": "◀", "up": "▲", "right": "▶", "down": "▼"}[dir]
	return {"left": "←", "up": "↑", "right": "→", "down": "↓"}[dir]

func _pick(kind: String):
	if chooser.visible and not _blocked(): chosen.emit(kind)

func _dir_kind(dir: String) -> String:
	for kind in RULES.KIT_KEYS:
		if RULES.KIT_KEYS[kind] == dir: return kind
	return ""

# Another screen owns the input (map, pause, a scene, a conversation): the mission says so (mission.blocked()).
func _blocked() -> bool:
	var owner := get_parent()
	return owner != null and owner.has_method("blocked") and owner.blocked()

var pad_frame := -1   # the process frame a D-pad press picked a kit (no mission card and no Actions menu on that press)

func _input(e: InputEvent):
	if not (card.visible or chooser.visible) or _blocked(): return
	if card.visible:
		if (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F]) \
				or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_X]):
			get_viewport().set_input_as_handled()
			_continue()
		return
	if not chooser.visible: return
	var dir := ""
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_LEFT, KEY_A, KEY_1: dir = "left"
			KEY_UP, KEY_W, KEY_2: dir = "up"
			KEY_RIGHT, KEY_D, KEY_3: dir = "right"
			KEY_DOWN, KEY_S, KEY_4: dir = "down"
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_LEFT: dir = "left"
			JOY_BUTTON_DPAD_UP: dir = "up"
			JOY_BUTTON_DPAD_RIGHT: dir = "right"
			JOY_BUTTON_DPAD_DOWN: dir = "down"
		if dir != "": pad_frame = Engine.get_process_frames()
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if absf(e.axis_value) < .3: _stick_ready = true
		elif _stick_ready and absf(e.axis_value) > STICK:
			_stick_ready = false
			dir = ("left" if e.axis_value < 0 else "right") if e.axis == JOY_AXIS_LEFT_X else ("up" if e.axis_value < 0 else "down")
	if dir == "": return
	get_viewport().set_input_as_handled()
	# Event-driven actions (D-pad down = call a taxi) stop at set_input_as_handled; the polled ones (the mission card, the
	# Actions menu) ask room_to_grow.owns_dpad() about the pad's press. J and B on the keyboard still work.
	_pick(_dir_kind(dir))

# --- the closing star card --------------------------------------------------------------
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
	# The hidden card owns its button even when the player skips this chapter.
	card_rows.add_child(card_button)

# rows: [[label, stars]], overall stars.
func show_card(rows: Array, total: int, note: String):
	if card_button.get_parent(): card_button.get_parent().remove_child(card_button)
	for c in card_rows.get_children(): c.queue_free()
	_label(card_rows, 15, PROPS.GOLD, true).text = "ROOM TO GROW · OPENING DAY"
	var big_row := CenterContainer.new(); card_rows.add_child(big_row)
	big_row.add_child(stars_row(total, 54.0))
	for row in rows:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 18); card_rows.add_child(h)
		var name_label := Label.new(); name_label.text = str(row[0]); name_label.custom_minimum_size = Vector2(230, 0)
		name_label.add_theme_font_size_override("font_size", 22); name_label.add_theme_color_override("font_color", TEXT); h.add_child(name_label)
		h.add_child(stars_row(int(row[1]), 26.0))
	var foot := _label(card_rows, 17, Color(TEXT, .9)); foot.text = note
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; foot.custom_minimum_size = Vector2(380, 0)
	card_button.text = "Continue" + ("" if PROMPTS.device() == "touch" else "  ·  " + ("A" if PROMPTS.device() == "pad" else "Enter"))
	card_rows.add_child(card_button)
	card.visible = true
	banner.visible = false; chooser.visible = false
	card_panel.modulate.a = 0.0
	card_panel.create_tween().tween_property(card_panel, "modulate:a", 1.0, .25)

func card_showing() -> bool:
	return card.visible

func _continue():
	if not card.visible or _blocked(): return
	card.visible = false
	continued.emit()

func hide_all():
	clear_captions(); show_banner(false); show_lesson(false); show_chooser(false); card.visible = false
