extends CanvasLayer
# Room to Grow HUD, as little as it takes: what a child wishes for, in a bubble at their head; the four toys to choose from;
# the six kits while the stack is in trouble; Tina's captions from afar; and the stars at the end. The goal is the guide's line
# (ui/mission_guide.gd) and Use is the ride HUD's button. Works with keyboard, gamepad and touch.
signal chosen(kind: String)
signal continued
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const RULES = preload("res://content/room_to_grow/rules.gd")
const PROPS = preload("res://content/room_to_grow/props.gd")
const ART = preload("res://ui/hud_art.gd")
const CAPTION_SECONDS := 4.0
const POP_SECONDS := 1.3
const STICK := .65
const WISH := Vector2(124, 116)    # the bubble without its tail
const TAIL := 26.0
const EDGE := 18.0
const TOP := 74.0                  # the goal line and a finished word have this much of the picture
const TILE := 74.0
var main: Node
var root: Control
var veil: ColorRect
var caption: Label
var pop: Label
var wish: Control
var wish_of: Node3D                # whose wish it is
var wish_kind := ""
var wish_tip := Vector2.ZERO       # on the screen: where the tail points
var load_row: Control
var chooser: GridContainer
var stage: Control                 # holds the floor while the picture belongs to the children: every notice waits
var card: PanelContainer
var card_title: Label
var card_stars: Control
var card_button: Button
var _queue: Array = []
var _caption_t := 0.0
var _pop_t := 0.0
var _buttons := {}
var _stick_ready := true
var _aboard := 0
var _wobble := 0.0
var _wish_grow := 0.0
var _wish_shake := 0.0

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
	veil = ColorRect.new(); veil.color = ART.PINE; veil.modulate.a = 0.0; veil.visible = false; veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(veil)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(440, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 20); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	pop = Label.new(); pop.set_anchors_preset(Control.PRESET_CENTER); pop.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pop.grow_vertical = Control.GROW_DIRECTION_BOTH; pop.position.y = -190; pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ART.type(pop, ART.heading(), 40, ART.PAPER)
	pop.add_theme_color_override("font_outline_color", ART.PINE); pop.add_theme_constant_override("outline_size", 12)
	pop.modulate.a = 0.0
	root.add_child(pop)
	stage = Control.new(); stage.name = "Stage"; stage.size = Vector2.ONE; stage.position = Vector2(-60, -60); stage.visible = false
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stage); LAYOUT.add(stage, "free", -1, {"voice": "warning"})
	_build_load()
	_build_chooser()
	_build_card()
	wish = Control.new(); wish.name = "Wish"; wish.size = WISH + Vector2(0, TAIL); wish.visible = false; wish.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wish.draw.connect(_draw_wish); root.add_child(wish)

func _exit_tree():
	for c in [caption, stage, load_row, chooser, card]: LAYOUT.remove(c)

# --- the picture belongs to the children ------------------------------------------------------
func hold_stage(on: bool):
	stage.visible = on

# Dark for a blink while people and lens take their places: `then` runs behind it.
var _veil_tween: Tween
func blink(then: Callable):
	if _veil_tween: _veil_tween.kill()
	veil.visible = true
	_veil_tween = veil.create_tween()
	_veil_tween.tween_property(veil, "modulate:a", 1.0, .22)
	_veil_tween.tween_callback(then)
	_veil_tween.tween_interval(.12)
	_veil_tween.tween_property(veil, "modulate:a", 0.0, .4)
	_veil_tween.tween_callback(veil.hide)

# --- stars ---------------------------------------------------------------------------------------
# A row of drawn stars (the UI font has no star glyph): `filled` of three, `size` px each.
func stars_row(filled: int, size: float) -> Control:
	var row := Control.new(); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(size * 3.0 + 12.0, size)
	row.set_meta("filled", filled)
	row.draw.connect(_draw_stars.bind(row, size))
	return row

func set_stars(row: Control, filled: int):
	row.set_meta("filled", filled); row.queue_redraw()

func _draw_stars(row: Control, size: float):
	for i in 3:
		var c := Vector2(size * .5 + i * (size + 6.0), row.size.y * .5)
		var pts := PackedVector2Array()
		for k in 10: pts.append(c + Vector2.from_angle(-PI * .5 + k * PI / 5.0) * size * (.5 if k % 2 == 0 else .25))
		var on: bool = i < int(row.get_meta("filled", 0))
		row.draw_colored_polygon(pts, ART.HONEY if on else Color(ART.PINE, .12))
		pts.append(pts[0])
		if on: row.draw_polyline(pts, ART.HONEY, 3.0, true)

# --- the kits on the deck: only while one is about to fall, or missing ---------------------------
func _build_load():
	load_row = Control.new(); load_row.name = "Load"; load_row.custom_minimum_size = Vector2(RULES.KITS * 24.0 + 22.0, 34); load_row.visible = false
	load_row.mouse_filter = Control.MOUSE_FILTER_IGNORE; load_row.modulate.a = 0.0
	load_row.draw.connect(_draw_load)
	root.add_child(load_row); LAYOUT.add(load_row, "tc", 6, {"voice": "", "status": false})

func show_load(aboard: int, wobble: float, dt: float):
	var want := 1.0 if aboard < RULES.KITS or wobble > .45 else 0.0
	load_row.modulate.a = move_toward(load_row.modulate.a, want, dt / .4)
	load_row.visible = load_row.modulate.a > .02
	if _aboard == aboard and absf(_wobble - wobble) < .02: return
	_aboard = aboard; _wobble = wobble
	load_row.queue_redraw()

func hide_load():
	load_row.visible = false; load_row.modulate.a = 0.0

func _draw_load():
	load_row.draw_style_box(ART.sign(ART.PAPER, 17, 0, 0), Rect2(Vector2.ZERO, load_row.size))
	for i in RULES.KITS:
		var at := Vector2(23.0 + i * 24.0, 17.0)
		var box := Rect2(at - Vector2(8, 7), Vector2(16, 14))
		if i >= _aboard:
			load_row.draw_rect(box.grow(-1.0), Color(ART.PINE, .25), false, 2.0)
			continue
		var last: bool = i == _aboard - 1 and _wobble > .45      # the one on top
		load_row.draw_set_transform(at, sin(_wobble * 40.0) * .3 * _wobble if last else 0.0)
		load_row.draw_rect(Rect2(-8, -7, 16, 14), ART.CORAL if last else ART.HONEY)
		load_row.draw_set_transform(Vector2.ZERO)

# --- captions & the word at the end of a part ----------------------------------------------------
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

func popup(text: String, seconds := POP_SECONDS):
	pop.text = text
	_pop_t = seconds; pop.modulate.a = 1.0
	pop.pivot_offset = pop.size * .5; pop.scale = Vector2.ONE * 1.25
	pop.create_tween().tween_property(pop, "scale", Vector2.ONE, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
	if _pop_t > 0.0:
		_pop_t -= dt
		pop.modulate.a = clampf(_pop_t / .4, 0.0, 1.0)
	if chooser.visible: _place_chooser()
	_follow_wish(dt)

# --- a wish ----------------------------------------------------------------------------------------
# The toy a child wants, over that child's head for as long as they want it.
func show_wish(child: Node3D, kind: String):
	wish_of = child; wish_kind = kind
	_wish_grow = 0.0; _wish_shake = 0.0
	_follow_wish(0.0)
	wish.queue_redraw()

func hide_wish():
	wish_of = null; wish.visible = false

func shake_wish():
	_wish_shake = 1.0

func _follow_wish(dt: float):
	var lens := get_viewport().get_camera_3d()
	if not is_instance_valid(wish_of) or lens == null or _blocked():
		wish.visible = false
		return
	_wish_grow = minf(1.0, _wish_grow + dt / .25)
	_wish_shake = maxf(0.0, _wish_shake - dt / .45)
	var head: Vector3 = wish_of.get_global_transform_interpolated().origin + Vector3.UP * 1.36
	wish.visible = not lens.is_position_behind(head)
	if not wish.visible: return
	var was := wish_tip - wish.position
	wish_tip = lens.unproject_position(head)
	var rect := wish_rect(wish_tip, _free(), [Rect2(chooser.global_position, chooser.size)] if chooser.visible else [])
	wish.position = rect.position + Vector2(sin(_wish_shake * 22.0) * 9.0 * _wish_shake, 0)
	wish.pivot_offset = wish_tip - wish.position
	wish.scale = Vector2.ONE * (1.0 if _wish_grow >= 1.0 else ease(_wish_grow, .3) * (1.0 + .14 * sin(_wish_grow * PI)))
	if not was.is_equal_approx(wish_tip - wish.position): wish.queue_redraw()

func _free() -> Rect2:
	var s := root.get_viewport_rect().size
	return Rect2(EDGE, TOP, s.x - EDGE * 2.0, s.y - TOP - EDGE)

# Where the bubble lies for a head at `tip`: over it, whole inside `room` and beside everything in `taken`.
static func wish_rect(tip: Vector2, room: Rect2, taken: Array) -> Rect2:
	var full := WISH + Vector2(0, TAIL)
	var r := Rect2(tip - Vector2(full.x * .5, full.y), full)
	r.position = r.position.clamp(room.position, room.end - full)
	for t: Rect2 in taken:
		if not r.grow(8.0).intersects(t): continue
		var best := r; var least := INF
		for at: Vector2 in [Vector2(r.position.x, t.position.y - full.y - 10.0), Vector2(t.end.x + 10.0, r.position.y), Vector2(t.position.x - full.x - 10.0, r.position.y)]:
			if room.encloses(Rect2(at, full)) and at.distance_to(r.position) < least: best = Rect2(at, full); least = at.distance_to(r.position)
		r = best
	return r

func _draw_wish():
	var mid := Vector2(WISH.x * .5, WISH.y * .5)
	var tip := (wish_tip - wish.position).clamp(Vector2(-60, 0), Vector2(WISH.x + 60, WISH.y + 90))
	var toward := (tip - mid).normalized() if tip.distance_to(mid) > 1.0 else Vector2.DOWN
	var across := toward.orthogonal() * 17.0
	var foot := mid + Vector2(toward.x * WISH.x * .32, toward.y * WISH.y * .32)
	var body := ART.sign(ART.PAPER, 34, 0, 0)
	wish.draw_style_box(body, Rect2(Vector2.ZERO, WISH))
	if not Rect2(Vector2.ZERO, WISH).has_point(tip): wish.draw_colored_polygon(PackedVector2Array([foot + across, tip, foot - across]), ART.PAPER)
	if wish_kind != "": wish.draw_texture_rect(PROPS.WISH[wish_kind], Rect2(mid - Vector2.ONE * 47.0, Vector2.ONE * 94.0), false)

# --- the four toys (opening day) -------------------------------------------------------------------
# A cross like the D-pad, each picture where its button is. On a touch screen a row to tap.
var chooser_right := false      # which lower corner is free

func _build_chooser():
	chooser = GridContainer.new(); chooser.name = "Chooser"; chooser.visible = false; chooser.columns = 3; chooser.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chooser.add_theme_constant_override("h_separation", 3); chooser.add_theme_constant_override("v_separation", 3)
	root.add_child(chooser)
	for kind in ["", "blocks", "", "ball", "", "paint", "", "books", ""]:
		if kind == "":
			var gap := Control.new(); gap.custom_minimum_size = Vector2.ONE * TILE; gap.mouse_filter = Control.MOUSE_FILTER_IGNORE; chooser.add_child(gap)
			continue
		var b := Button.new(); b.name = kind; b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2.ONE * TILE; b.tooltip_text = ""
		for state in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(state, ART.sign(ART.PAPER if state != "pressed" else ART.HONEY, 18, 4, 4))
		b.draw.connect(_draw_tile.bind(b, kind))
		b.button_down.connect(_pick.bind(kind))
		chooser.add_child(b)
		_buttons[kind] = b

func _draw_tile(b: Button, kind: String):
	b.draw_texture_rect(PROPS.WISH[kind], Rect2(Vector2.ONE * 9.0, Vector2.ONE * (TILE - 18.0)), false)
	if PROMPTS.device() == "touch": return
	var way: Vector2 = {"left": Vector2.LEFT, "up": Vector2.UP, "right": Vector2.RIGHT, "down": Vector2.DOWN}[RULES.KIT_KEYS[kind]]
	var at := Vector2.ONE * TILE * .5 + way * (TILE * .5 - 7.0)
	b.draw_colored_polygon(PackedVector2Array([at + way * 5.0, at - way * 3.0 + way.orthogonal() * 6.0, at - way * 3.0 - way.orthogonal() * 6.0]), ART.PINE)

func show_chooser(on: bool, right := false):
	chooser.visible = on
	chooser_right = right
	if not on: return
	_stick_ready = false
	var row: bool = PROMPTS.device() == "touch"
	chooser.columns = 4 if row else 3
	for c in chooser.get_children(): if not c is Button: c.visible = not row
	_place_chooser()

func _place_chooser():
	chooser.size = chooser.get_combined_minimum_size()
	var s := root.get_viewport_rect().size
	if chooser.columns == 4: chooser.position = Vector2((s.x - chooser.size.x) * .5, s.y - chooser.size.y - EDGE)
	else: chooser.position = Vector2(s.x - chooser.size.x - EDGE if chooser_right else EDGE, s.y - chooser.size.y - EDGE)

func choosing() -> bool:
	return chooser.visible

func flash(kind: String, good: bool):
	var b: Button = _buttons.get(kind)
	if b == null: return
	b.pivot_offset = b.size * .5
	var tween := b.create_tween()
	if good:
		tween.tween_property(b, "scale", Vector2.ONE * 1.18, .08); tween.tween_property(b, "scale", Vector2.ONE, .14)
	else:
		for turn in [.14, -.12, .08, 0.0]: tween.tween_property(b, "rotation", turn, .06)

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

# --- the stars at the end ----------------------------------------------------------------------------
func _build_card():
	card = PanelContainer.new(); card.name = "Stars"; card.visible = false
	card.add_theme_stylebox_override("panel", ART.sign(ART.PAPER, 26, 30, 16))
	root.add_child(card); LAYOUT.add(card, "tc", 0, {"voice": ""})
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 10); card.add_child(col)
	card_title = Label.new(); card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; col.add_child(card_title)
	ART.type(card_title, ART.heading(), 26, ART.INK)
	var mid := CenterContainer.new(); mid.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(mid)
	card_stars = stars_row(0, 46.0); mid.add_child(card_stars)
	card_button = Button.new(); card_button.focus_mode = Control.FOCUS_NONE
	card_button.add_theme_font_size_override("font_size", 19)
	card_button.pressed.connect(_continue)
	col.add_child(card_button)

func show_card(heading: String, total: int):
	card_title.text = heading
	set_stars(card_stars, total)
	card_button.text = "Continue" + ("" if PROMPTS.device() == "touch" else "  ·  " + ("A" if PROMPTS.device() == "pad" else "Enter"))
	card.visible = true
	show_chooser(false); hide_wish()
	card.reset_size()
	card.modulate.a = 0.1
	card.create_tween().tween_property(card, "modulate:a", 1.0, .25)

func card_showing() -> bool:
	return card.visible

func _continue():
	if not card.visible or _blocked(): return
	card.visible = false
	continued.emit()

func hide_all():
	if _veil_tween: _veil_tween.kill(); _veil_tween = null
	if is_instance_valid(veil): veil.visible = false; veil.modulate.a = 0.0
	show_chooser(false); hide_wish(); hide_load(); hold_stage(false); card.visible = false
