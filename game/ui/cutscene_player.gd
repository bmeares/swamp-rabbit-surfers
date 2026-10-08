# b34 cutscenes: the presentation half (content/cutscenes.gd sequences the scenes). Animal Crossing / A Short Hike
# style: letterbox bars, a themed dialogue box (menus.gd colours and fonts) with a name plate, typewriter text and a
# soft procedural "babble" blip per syllable, a painted backdrop with a slow Ken Burns drift for the beats that play
# over the loading screen, a letter card, fades, and a hold-to-skip pill (Esc / B / Start held, or press and hold
# the pill with a mouse or finger). Confirm (A / Enter / Space / F / click / tap) finishes the line or advances.
# The typewriter and backdrop run on the wall clock, and while the world build blocks the main thread
# (menus.gd draws the loading screen from SceneTree.node_added) this layer updates from the same hook, so the
# opening keeps moving during loading.
extends CanvasLayer

const MENUS = preload("res://ui/menus.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const CPS := 42.0            # typewriter characters per second
const SKIP_HOLD_S := 0.9
const BAR := Color(0.035, 0.024, 0.016, 1.0)

signal advanced
signal skipped

var root: Control
var backdrop: TextureRect
var dim: ColorRect
var bars: Array[ColorRect] = []
var box: PanelContainer
var plate: PanelContainer
var plate_l: Label
var text_l: Label
var caret: Label
var card: Control
var card_kicker: Label
var card_text: Label
var letter: PanelContainer
var letter_text: Label
var wait_l: Label
var wait_bar: ColorRect
var wait_track: ColorRect
var skip_pill: PanelContainer
var skip_l: Label
var skip_fill: ColorRect
var fade: ColorRect
var letterbox := 0.0          # 0..1 bar height factor
var _letterbox_to := 0.0
var _typing: Label = null
var _type_t0 := 0
var _typed := 0
var _voice := 1.0
var _blips: Array[AudioStreamPlayer] = []
var _blip_i := 0
var _skip_t := 0.0
var _skip_touch := false
var _skip_done := false
var _bg_t0 := 0
var _last_tick := 0
var accept_input := true
var _cap := -1.0
var progress_src := Callable()   # 0..1 for the wait bar

func _init():
	name = "Cutscene"
	layer = 30  # over the loading screen (menus 10), the HUD and cards; under display prefs (50)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready():
	root = Control.new()
	root.name = "StoryScene"
	root.theme = MENUS.make_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	backdrop = TextureRect.new()
	backdrop.name = "Backdrop"
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.visible = false
	root.add_child(backdrop)
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.04, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	for i in 2:
		var b := ColorRect.new()
		b.color = BAR
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(b)
		bars.append(b)
	# card beats (over the backdrop): kicker in small caps, one line in Fraunces
	card = VBoxContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(card as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(card as VBoxContainer).add_theme_constant_override("separation", 14)
	root.add_child(card)
	card_kicker = _label("SmallCaps", 22, MENUS.GOLD)
	card.add_child(card_kicker)
	card_text = _label("Heading", 40, MENUS.TEXT)
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	card.add_child(card_text)
	card.visible = false
	letter = PanelContainer.new()
	letter.name = "Letter"
	var paper := MENUS._box(Color(0.96, 0.92, 0.82), Color(0.62, 0.45, 0.26), 2, 6, 40, 30)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 28
	paper.shadow_offset = Vector2(0, 8)
	letter.add_theme_stylebox_override("panel", paper)
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter_text = Label.new()
	letter_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	letter_text.add_theme_font_override("font", root.theme.get_font("font", "Heading"))
	letter_text.add_theme_font_size_override("font_size", 25)
	letter_text.add_theme_color_override("font_color", Color(0.2, 0.13, 0.07))
	letter_text.add_theme_constant_override("line_spacing", 4)
	letter.add_child(letter_text)
	letter.visible = false
	root.add_child(letter)
	# dialogue box: name plate over its top-left corner
	box = PanelContainer.new()
	box.name = "Dialogue"
	var sb := MENUS._box(Color(MENUS.INK, 0.94), Color(MENUS.ACCENT, 0.8), 2, 22, 34, 24)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 4)
	box.add_theme_stylebox_override("panel", sb)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_l = Label.new()
	text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_l.add_theme_font_size_override("font_size", 25)
	text_l.add_theme_color_override("font_color", MENUS.TEXT)
	text_l.add_theme_constant_override("line_spacing", 5)
	text_l.custom_minimum_size.y = 74
	box.add_child(text_l)
	box.visible = false
	root.add_child(box)
	caret = _label("", 22, MENUS.GOLD)
	caret.text = "▼"
	caret.visible = false
	root.add_child(caret)
	plate = PanelContainer.new()
	plate.add_theme_stylebox_override("panel", MENUS._box(MENUS.ACCENT, Color(MENUS.GOLD, 0.9), 1, 14, 18, 5))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate_l = Label.new()
	plate_l.add_theme_font_override("font", root.theme.get_font("font", "Heading"))
	plate_l.add_theme_font_size_override("font_size", 22)
	plate_l.add_theme_color_override("font_color", MENUS.INK)
	plate.add_child(plate_l)
	plate.visible = false
	root.add_child(plate)
	# waiting for the world: a line and the load bar in the bottom bar
	wait_l = _label("SmallCaps", 18, Color(MENUS.TEXT, 0.85))
	wait_l.visible = false
	root.add_child(wait_l)
	wait_track = ColorRect.new()
	wait_track.color = Color(MENUS.ACCENT, 0.2)
	wait_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wait_track.visible = false
	root.add_child(wait_track)
	wait_bar = ColorRect.new()
	wait_bar.color = Color(MENUS.ACCENT, 0.9)
	wait_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wait_track.add_child(wait_bar)
	# hold to skip
	skip_pill = PanelContainer.new()
	skip_pill.name = "Skip"
	skip_pill.add_theme_stylebox_override("panel", MENUS._box(Color(MENUS.INK, 0.7), Color(MENUS.ACCENT, 0.5), 1, 16, 16, 6))
	skip_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	skip_pill.gui_input.connect(_skip_gui)
	skip_fill = ColorRect.new()
	skip_fill.color = Color(MENUS.ACCENT, 0.45)
	skip_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(skip_fill)
	skip_l = _label("SmallCaps", 16, Color(MENUS.TEXT, 0.9))
	skip_pill.add_child(skip_l)
	root.add_child(skip_pill)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(fade)
	_make_voice()
	get_viewport().size_changed.connect(_layout)
	add_to_group("loading_tick")
	get_tree().node_added.connect(_on_node_added)
	_layout()

func _exit_tree():
	if get_tree().node_added.is_connected(_on_node_added): get_tree().node_added.disconnect(_on_node_added)

func _label(variation: String, size: int, col: Color) -> Label:
	var l := Label.new()
	if variation != "": l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# --- voice: one 70 ms vowel-ish blip, pitched per speaker and per syllable --------------------------------------
func _make_voice():
	var rate := 22050
	var n := int(rate * 0.07)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var env := minf(1.0, t / 0.006) * exp(-t * 38.0)
		var s := sin(TAU * 330.0 * t) * 0.6 + sin(TAU * 660.0 * t) * 0.25 + sin(TAU * 990.0 * t) * 0.12
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	var bus := "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.stream = wav
		p.bus = bus
		p.volume_db = -13.0
		add_child(p)
		_blips.append(p)

func _blip():
	if _blips.is_empty(): return
	var p := _blips[_blip_i % _blips.size()]
	_blip_i += 1
	p.pitch_scale = _voice * randf_range(0.88, 1.16)
	p.play()

static func voice_for(speaker: String) -> float:
	if speaker == "": return 0.0
	return 0.85 + float(abs(hash(speaker)) % 100) / 100.0 * 0.6  # 0.85 .. 1.45

# --- layout ------------------------------------------------------------------------------------------------------
func _layout():
	if root == null: return
	var vp := get_viewport().get_visible_rect().size
	var bh := vp.y * 0.11 * letterbox
	bars[0].position = Vector2.ZERO
	bars[0].size = Vector2(vp.x, bh)
	bars[1].position = Vector2(0, vp.y - bh)
	bars[1].size = Vector2(vp.x, bh)
	backdrop.size = vp * 1.12
	backdrop.pivot_offset = backdrop.size / 2
	# b40 UX (Bennett: the new-game text wrapped into a tall narrow column): every text block gets its width set
	# before the panel is sized to it. An autowrapped label measures at its *current* width, and the card used to take
	# its width from its own (shrunken) size, so it stayed narrow for good. Widths scale with the screen and stop near
	# 60-75 characters a line.
	var cap: float = preload("res://ui/a11y_prefs.gd").caption_scale() if Engine.get_process_frames() % 30 == 0 or _cap < 0.0 else _cap
	if cap != _cap:  # b40 UX: Settings -> Accessibility -> Caption size
		_cap = cap
		text_l.add_theme_font_size_override("font_size", int(25 * cap))
		plate_l.add_theme_font_size_override("font_size", int(22 * cap))
		card_text.add_theme_font_size_override("font_size", int(40 * minf(cap, 1.2)))
		letter_text.add_theme_font_size_override("font_size", int(25 * cap))
		text_l.custom_minimum_size.y = 74 * cap
	var w := minf(clampf(vp.x * 0.7 * maxf(1.0, cap * 0.92), 560.0, 960.0 * cap), vp.x - 48.0)
	text_l.custom_minimum_size.x = w - 68.0
	box.custom_minimum_size.x = w
	box.size = Vector2(w, 0)
	box.reset_size()
	box.position = Vector2((vp.x - w) / 2, vp.y - maxf(bh, 12.0) * 0.45 - box.size.y - 10)
	plate.reset_size()
	plate.position = box.position + Vector2(28, -plate.size.y * 0.62)
	caret.reset_size()
	caret.position = box.position + box.size - Vector2(40, 30)
	var cw := minf(clampf(vp.x * 0.74, 560.0, 1040.0), vp.x - 64.0)
	card_text.custom_minimum_size.x = cw
	card.size = Vector2(cw, 0)
	card.reset_size()
	card.position = Vector2((vp.x - card.size.x) / 2, vp.y * 0.42 - card.size.y / 2)
	var lw := minf(clampf(vp.x * 0.58, 520.0, 780.0), vp.x - 64.0)
	letter_text.custom_minimum_size.x = lw - 80
	letter.reset_size()
	letter.position = Vector2((vp.x - letter.size.x) / 2, maxf(16.0, vp.y * 0.45 - letter.size.y / 2))
	letter.pivot_offset = letter.size / 2
	letter.rotation = deg_to_rad(-1.2)
	wait_l.reset_size()
	wait_l.position = Vector2((vp.x - wait_l.size.x) / 2, vp.y - 58)
	wait_track.position = Vector2(vp.x / 2 - 120, vp.y - 26)
	wait_track.size = Vector2(240, 2)
	skip_pill.reset_size()
	skip_pill.position = Vector2(vp.x - skip_pill.size.x - 20, 14)

# --- beats -------------------------------------------------------------------------------------------------------
# b40 UX: over the painted backdrop (the opening plays while the world build blocks the main thread, so a tween
# only advances on loading ticks) the bars snap to full height at once instead of creeping in over the first seconds.
func set_letterbox(on: bool):
	_letterbox_to = 1.0 if on else 0.0
	if on and backdrop and backdrop.visible:
		letterbox = 1.0
		_layout()

func show_backdrop(path: String):
	if path != "" and ResourceLoader.exists(path):
		backdrop.texture = load(path)
	backdrop.visible = backdrop.texture != null
	backdrop.modulate.a = 1.0
	_bg_t0 = Time.get_ticks_msec()

func hide_backdrop(secs := 1.2):
	if not backdrop.visible: return
	var tw := create_tween()
	tw.tween_property(backdrop, "modulate:a", 0.0, secs)
	tw.tween_callback(func(): backdrop.visible = false)

func clear_text():
	box.visible = false
	plate.visible = false
	caret.visible = false
	card.visible = false
	letter.visible = false
	_typing = null

func show_card(c: Dictionary):
	clear_text()
	if c.get("letter", false):
		letter_text.text = str(c.text)
		letter.visible = true
		_start_typing(letter_text, "cameron_campbell")
	else:
		card_kicker.text = str(c.get("kicker", ""))
		card_kicker.visible = card_kicker.text != ""
		card_text.text = str(c.text)
		card.visible = true
		_start_typing(card_text, "")
	_layout()

func show_line(speaker_name: String, speaker_id: String, text: String, voice := true):
	clear_text()
	text_l.text = text
	plate_l.text = speaker_name
	plate.visible = speaker_name != ""
	box.visible = true
	_start_typing(text_l, speaker_id if voice else "")  # b35: subtitles only (the finale): no babble blips
	_layout()

# b35: a dim over the live world under the card beats (the finale credits).
func set_dim(alpha: float):
	if dim == null: return
	var tw := create_tween()
	tw.tween_property(dim, "color:a", alpha, 0.8)

func show_wait(text: String):
	wait_l.text = text
	wait_l.visible = text != ""
	wait_track.visible = text != ""
	_layout()

func _start_typing(l: Label, speaker: String):
	_typing = l
	_type_t0 = Time.get_ticks_msec()
	_typed = 0
	_voice = voice_for(speaker)
	l.visible_characters = 0

func typed() -> bool:
	return _typing == null or _typing.visible_characters < 0 or _typing.visible_characters >= _typing.get_total_character_count()

func finish_typing():
	if _typing: _typing.visible_characters = -1

func fade_to(alpha: float, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", alpha, secs)
	await tw.finished

func skip_prompt() -> String:
	match PROMPTS.device():
		"touch": return "Hold to skip"
		"pad": return "Hold B to skip"
	return "Hold Esc to skip"

# --- per frame (and per loading tick while the build blocks the main thread) --------------------------------------
func loading_tick():
	_tick(false)

func _on_node_added(_n: Node):
	_tick(false)

func _process(dt: float):
	_tick(true, dt)

func _tick(live: bool, dt := 0.0):
	var now := Time.get_ticks_msec()
	if not live and now - _last_tick < 33: return
	var step := dt if live else minf(0.1, (now - _last_tick) / 1000.0)
	_last_tick = now
	letterbox = move_toward(letterbox, _letterbox_to, step * 2.2)
	if backdrop.visible:
		var u := (now - _bg_t0) / 1000.0
		backdrop.scale = Vector2.ONE * (1.0 + minf(u, 60.0) * 0.0025)
		var vp := get_viewport().get_visible_rect().size
		backdrop.position = -vp * 0.06 + Vector2(sin(u * 0.05) * vp.x * 0.025, 0)
	if _typing and _typing.visible_characters >= 0:
		var total := _typing.get_total_character_count()
		var n := int((now - _type_t0) / 1000.0 * CPS)
		if n >= total:
			_typing.visible_characters = -1
		else:
			if live and _voice > 0.0 and n / 2 > _typed / 2 and _typing.text.substr(n, 1).strip_edges() != "":
				_blip()
			_typing.visible_characters = n
		_typed = n
	caret.visible = box.visible and typed()
	if caret.visible: caret.modulate.a = 0.55 + 0.45 * sin(now / 180.0)
	if wait_track.visible and progress_src.is_valid():
		wait_bar.size = Vector2(240.0 * clampf(float(progress_src.call()), 0.0, 1.0), 2)
	skip_l.text = skip_prompt()
	if live:
		var held := _skip_touch or Input.is_action_pressed("pause") or Input.is_action_pressed("ui_cancel")
		_skip_t = _skip_t + step if held and not _skip_done else 0.0
		if _skip_t >= SKIP_HOLD_S and not _skip_done:
			_skip_done = true
			skipped.emit()
	_layout()
	skip_pill.visible = not _skip_done
	skip_fill.visible = skip_pill.visible and _skip_t > 0.0
	skip_fill.position = skip_pill.position
	skip_fill.size = Vector2(skip_pill.size.x * clampf(_skip_t / SKIP_HOLD_S, 0, 1), skip_pill.size.y)

func _skip_gui(e: InputEvent):
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT: _skip_touch = e.pressed  # touch arrives as an emulated mouse press
	PROMPTS.note_event(e)
	skip_pill.accept_event()

func _input(e: InputEvent):
	if not visible: return
	if e.is_action("pause") or e.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()  # held to skip here; never the pause menu or Back
		return
	if not accept_input: return
	var on_pill := false
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		on_pill = skip_pill.visible and skip_pill.get_global_rect().has_point(e.position)
	if on_pill: return
	var confirm: bool = e.is_action_pressed("ui_accept") or e.is_action_pressed("use") or e.is_action_pressed("jump") \
		or e.is_action_pressed("interact") or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
		or (e is InputEventScreenTouch and e.pressed and not _touch_emulated())
	if not confirm: return
	PROMPTS.note_event(e)
	get_viewport().set_input_as_handled()
	if not typed(): finish_typing()
	else: advanced.emit()

static func _touch_emulated() -> bool:
	return bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true))
