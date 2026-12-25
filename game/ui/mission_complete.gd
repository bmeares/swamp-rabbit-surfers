# b33 "Mission accomplished": the victory moment every quest gets when its last step is done (game/content/content.gd
# calls celebrate() from advance()). Bennett: "make it clear the mission is accomplished (victory animation)".
#   - a slow gold starburst and a confetti burst behind a card in the menus' theme (ui/menus.gd: Fraunces heading,
#     Source Sans small caps, cream on warm near-black, gold rules; never grey squares)
#   - "MISSION ACCOMPLISHED", the quest title, reward chips (Rabbit Bucks with the HUD's coin, unlocks, lore cards),
#     the giver's thanks and a "Next:" pointer to the following story mission
#   - the rider celebrates (player.gd celebrate(): hop + spin + waving arms, ends early if they walk off); Audio plays quest_complete
#     when save.done grows, this adds a coin chime for the bucks
#   - b40 STORYTEXT (player: "I couldn't read it"): it stays up for its reading time (hold_for(): 4 s plus 0.2 s per
#     word on the card, 5-14 s), then fades by itself. Confirm (pad A / Enter / Space / Use / click / tap) skips it
#     after SKIP_AFTER, so a jump or Use still held from the last move of the mission cannot flick it away unread.
#     It never holds input: confirm presses are swallowed only while the card is up, so a dialogue button under it
#     is not pressed by accident. Several completions queue. Pause freezes it with the game.
#   - finished callbacks run after the card leaves (the story director's chapter scene follows it).
# Sized for the 1280x720 design canvas (canvas_items stretch), large enough to read on a Steam Deck (1280x800).
extends CanvasLayer

const MENUS = preload("res://ui/menus.gd")
const HUD = preload("res://ui/hud.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const SHOW_S := 2.8      # b33 floor, kept for old checks; the real hold is hold_for(card_text()) (b40)
const READ_BASE_S := 4.0     # b40: every card gets at least this long ...
const READ_PER_WORD_S := 0.2 # ... plus this per word on it (about 300 words a minute, a relaxed read)
const READ_MIN_S := 5.0
const READ_MAX_S := 14.0
const SKIP_AFTER := 1.0  # b40: was 0.4; mashing jump / Use at the end of a mission skipped the card unread
const FADE_S := 0.35
const CONFETTI := [Color("efc77d"), Color("e07a5f"), Color("81b29a"), Color("f2cc8f"), Color("7fb7d9"), Color("fff4dc")]

var main: Node
var queue: Array = []
var current := {}        # the entry on screen ({} when idle)
var t := 0.0
var hold := SHOW_S       # b40: this card's reading time (hold_for)
var shown := 0           # checks: completions celebrated this session
var last := {}           # checks: the most recent entry shown
var root: Control
var burst: Control
var card: PanelContainer
var kicker: Label
var title_l: Label
var chips: HFlowContainer
var photo: TextureRect     # b36: a delivered photo request shows the photo itself
var thanks: Label
var next_l: Label
var prompt_row: HBoxContainer
var glyph: Control
var prompt_l: Label
var confetti: CPUParticles2D
var center: CenterContainer
var _leaving := false
var _tween: Tween

func _init(m: Node = null):
	main = m
	name = "MissionComplete"
	layer = 9  # over the HUD, dialogue and lore notes; under pause (10)

func _ready():
	root = Control.new()
	root.name = "Root"
	root.theme = MENUS.make_theme()
	HUD._extend(root.theme)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	add_child(root)
	burst = Control.new()
	burst.name = "Burst"
	burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst.draw.connect(_draw_burst)
	root.add_child(burst)
	# b33 QA: the confetti sits BEHIND the card (it used to rain over the giver's thanks line); it bursts out past the
	# card's sides and top instead.
	confetti = CPUParticles2D.new()
	root.add_child(confetti)
	center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -190  # above centre: the rider stays visible below it, and (b33 QA) it clears the dialogue box at 16:10
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	card = PanelContainer.new()
	card.name = "Card"
	card.offset_transform_enabled = true
	# b33 QA: near-opaque. At 0.88 the dialogue box under the card (it overlaps at 16:10) showed through its text.
	var box := MENUS._box(Color(MENUS.INK, 0.97), Color(MENUS.ACCENT, 0.75), 2, 18, 40, 24)
	box.shadow_color = Color(0, 0, 0, 0.45)
	box.shadow_size = 24
	box.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", box)
	card.custom_minimum_size = Vector2(700, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(card)
	preload("res://ui/ui_layout.gd").add(card, "free", -1, {"voice": "warning"})  # b39: first claim on the screen; other panels make way
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	kicker = _label("SmallCaps", 30, MENUS.GOLD)
	kicker.name = "Kicker"
	kicker.text = "★  Mission accomplished  ★"
	v.add_child(kicker)
	v.add_child(_rule())
	title_l = _label("Heading", 42, MENUS.TEXT)
	title_l.name = "QuestTitle"
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title_l)
	var photo_frame := PanelContainer.new()
	photo_frame.name = "PhotoFrame"
	photo_frame.add_theme_stylebox_override("panel", MENUS._box(Color("f4ead8"), Color(MENUS.ACCENT, 0.6), 1, 4, 8, 8))
	photo_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	photo_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_frame.rotation_degrees = -1.5
	photo = TextureRect.new()
	photo.name = "Photo"
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.custom_minimum_size = Vector2(300, 169)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_frame.add_child(photo)
	photo_frame.visible = false
	v.add_child(photo_frame)
	chips = HFlowContainer.new()
	chips.name = "Rewards"
	chips.alignment = FlowContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("h_separation", 10)
	chips.add_theme_constant_override("v_separation", 8)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(chips)
	thanks = _label("", 24, MENUS.TEXT)  # b40: 20 px at 0.92 was hard to read on a Deck / phone
	thanks.name = "Thanks"
	thanks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thanks.custom_minimum_size.x = 620
	v.add_child(thanks)
	next_l = _label("SmallCaps", 22, MENUS.GOLD)
	next_l.name = "Next"
	next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(next_l)
	prompt_row = HBoxContainer.new()
	prompt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prompt_row.add_theme_constant_override("separation", 10)
	prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph = Control.new()
	glyph.custom_minimum_size = Vector2(34, 34)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(_draw_glyph)
	prompt_row.add_child(glyph)
	prompt_l = _label("", 20, Color(MENUS.TEXT, 0.9))
	prompt_l.text = "Continue"
	prompt_row.add_child(prompt_l)
	v.add_child(prompt_row)
	confetti.name = "Confetti"
	confetti.emitting = false
	confetti.one_shot = true
	confetti.amount = 140
	confetti.lifetime = 2.6
	confetti.explosiveness = 0.92
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(320, 8)
	confetti.direction = Vector2(0, -1)
	confetti.spread = 70.0
	confetti.initial_velocity_min = 260.0
	confetti.initial_velocity_max = 520.0
	confetti.gravity = Vector2(0, 520)
	confetti.damping_min = 40.0
	confetti.damping_max = 90.0
	confetti.angular_velocity_min = -540.0
	confetti.angular_velocity_max = 540.0
	confetti.angle_min = 0.0
	confetti.angle_max = 360.0
	confetti.scale_amount_min = 5.0
	confetti.scale_amount_max = 9.0
	var ramp := Gradient.new()
	var offs := PackedFloat32Array()
	for i in CONFETTI.size(): offs.append(float(i) / (CONFETTI.size() - 1))
	ramp.offsets = offs
	ramp.colors = PackedColorArray(CONFETTI)
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	confetti.color_initial_ramp = ramp
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	confetti.color_ramp = fade

func _label(variation: String, size: int, col: Color) -> Label:
	var l := Label.new()
	if variation != "": l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _rule() -> TextureRect:
	var r := TextureRect.new()
	r.texture = MENUS._gradient(Vector2(1, 0), [[0.0, Color(MENUS.ACCENT, 0.0)], [0.5, Color(MENUS.ACCENT, 0.9)], [1.0, Color(MENUS.ACCENT, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(420, 2)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

# entry: {id, title, bucks, rewards: [String], lore: [String], line, next}. finished runs after the card leaves.
func celebrate(entry: Dictionary, finished := Callable()):
	var e := entry.duplicate()
	e.finished = finished
	queue.append(e)
	if current.is_empty() and not _leaving: _next()

func active() -> bool:
	return not current.is_empty()

func _next():
	if queue.is_empty() or root == null: return
	current = queue.pop_front()
	last = current
	shown += 1
	t = 0.0
	_leaving = false
	title_l.text = str(current.get("title", "Mission"))
	kicker.text = str(current.get("kicker", "")) if str(current.get("kicker", "")) != "" else "★  Mission accomplished  ★"  # b35: final chapter / gig
	for c in chips.get_children(): c.queue_free()
	card.custom_minimum_size.x = 700
	thanks.custom_minimum_size.x = 620
	if int(current.get("bucks", 0)) > 0:  # b39: Medium / Hard name the level that paid
		var lvl := str(current.get("difficulty", ""))
		chips.add_child(_chip(("+%d Rabbit Bucks · %s" % [int(current.bucks), lvl]) if lvl != "" and lvl != "Easy" else "+%d Rabbit Bucks" % int(current.bucks), true))
	for r in current.get("rewards", []): chips.add_child(_chip("★ " + str(r)))
	var lore: Array = current.get("lore", [])  # b33 QA: one chip, so three cards don't take two rows on a Deck
	if lore.size() == 1: chips.add_child(_chip("Lore card · " + str(lore[0])))
	elif lore.size() > 1: chips.add_child(_chip("%d lore cards · %s + %d more" % [lore.size(), str(lore[0]), lore.size() - 1]))
	chips.visible = chips.get_child_count() > 0
	var tex: Texture2D = null
	var img_path := str(current.get("image", ""))
	if img_path != "" and FileAccess.file_exists(img_path):
		var img := Image.load_from_file(img_path)
		if img and not img.is_empty(): tex = ImageTexture.create_from_image(img)
	photo.texture = tex
	photo.get_parent().visible = tex != null
	if tex: photo.custom_minimum_size = Vector2(300, 300.0 * tex.get_height() / maxf(1.0, tex.get_width()))
	thanks.text = str(current.get("line", ""))
	thanks.visible = thanks.text != ""
	next_l.text = ("Next  ·  " + str(current.next)) if str(current.get("next", "")) != "" else ""
	next_l.visible = next_l.text != ""
	hold = hold_for(card_text())
	prompt_row.modulate.a = 0.35  # b40: "Continue" brightens once a press would take
	glyph.queue_redraw()
	root.visible = true
	root.modulate.a = 0.0
	card.offset_transform_pivot = card.size / 2
	card.offset_transform_scale = Vector2(0.7, 0.7)
	if _tween: _tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(root, "modulate:a", 1.0, 0.22)
	_tween.tween_property(card, "offset_transform_scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var vp := root.get_viewport_rect().size if root.is_inside_tree() else Vector2(1280, 720)
	confetti.position = Vector2(vp.x / 2, vp.y * 0.5)
	confetti.restart()
	confetti.emitting = true
	_audio_cheer()
	_rider_cheer(true)

func _chip(text: String, coin := false) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := PanelContainer.new()
	var sb := MENUS._box(Color(0.24, 0.16, 0.09, 0.9), Color(MENUS.ACCENT, 0.55), 1, 14, 14, 6)
	pill.add_theme_stylebox_override("panel", sb)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if coin:
		var c := Control.new()
		c.custom_minimum_size = Vector2(24, 24)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.draw.connect(func(): HUD.coin_glyph(c, c.size / 2, 10.0))
		row.add_child(c)
	var l := _label("", 20, MENUS.GOLD if coin else MENUS.TEXT)
	l.text = text
	row.add_child(l)
	pill.add_child(row)
	return pill

func _audio_cheer():
	var audio := get_node_or_null("/root/Audio")
	if audio == null or not audio.has_method("play_event"): return
	# Content plays quest_complete at the final objective; follow it with the bucks chime.
	if int(current.get("bucks", 0)) > 0:
		get_tree().create_timer(0.45).timeout.connect(func(): if is_instance_valid(audio): audio.play_event("coin_pickup", null, -3.0, 1.12))

func _rider_cheer(on: bool):
	var p: Node = main.me() if main and main.has_method("me") else null
	if p == null: return
	# Never `parked`: conversations, benches and the director restore their own parked state, and a card that
	# parked the rider could hand one of them a stale value. The rider just stops; moving ends the cheer early.
	if on:
		if p.has_method("celebrate"): p.celebrate(SHOW_S - 0.3)  # the cheer stays short; the card holds for its reading time
		if p.is_on_floor(): p.velocity = Vector3.ZERO

func _process(dt: float):
	if current.is_empty() or _leaving: return
	if _covered():  # b40: a panel or scene on a higher layer hides the card; its reading time waits for it
		root.visible = false
		return
	root.visible = true
	t += dt
	card.offset_transform_pivot = card.size / 2
	_fit()
	if t >= SKIP_AFTER and prompt_row.modulate.a < 1.0: prompt_row.modulate.a = 1.0
	burst.queue_redraw()
	if t >= hold: dismiss()

# b40: a lifestyle panel / chapter scene (layer 22) or a cutscene (30) is over this layer (9): the card would sit
# unseen under it and run out its time, so it hides and waits instead (and leaves their confirm presses alone).
func _covered() -> bool:
	if main == null: return false
	var life = main.get("lifestyle")
	if life:
		if is_instance_valid(life.get("panel")) and life.panel.is_visible_in_tree(): return true
		var dir = life.get("director")
		if dir and is_instance_valid(dir.panel): return true
	var cs = main.get("cutscenes")
	return cs != null and is_instance_valid(cs) and cs.has_method("active") and cs.active()

# b40: the reading time of a card's text: READ_BASE_S + READ_PER_WORD_S a word, clamped to READ_MIN_S..READ_MAX_S.
static func hold_for(text: String) -> float:
	var words := text.split(" ", false).size()
	return clampf(READ_BASE_S + READ_PER_WORD_S * words, READ_MIN_S, READ_MAX_S)

# Everything a player reads on the card now on screen (title, chips, thanks, next).
func card_text() -> String:
	var parts: Array[String] = [title_l.text]
	for chip in chips.get_children():
		if chip.is_queued_for_deletion(): continue
		for l in chip.find_children("*", "Label", true, false): parts.append(l.text)
	if thanks.visible: parts.append(thanks.text)
	if next_l.visible: parts.append(next_l.text)
	return " ".join(parts).replace("\n", " ")

# b40: the card sits above centre so the rider shows below it; a tall card (a photo, a long thank-you, the Large /
# Larger text size on a Deck) gives that lift back so its top never leaves the screen.
func _fit():
	var vp := root.get_viewport_rect().size if root.is_inside_tree() else Vector2(1280, 720)
	if card.size.y > vp.y - 24.0 and card.custom_minimum_size.x < 900.0:  # many rewards in large type: a wider card, fewer rows
		card.custom_minimum_size.x = minf(1040.0, vp.x - 60.0)
		thanks.custom_minimum_size.x = card.custom_minimum_size.x - 80.0
		card.reset_size.call_deferred()
	center.offset_bottom = -clampf(vp.y - card.size.y - 32.0, 0.0, 190.0)

func _input(e: InputEvent):
	if current.is_empty() or _leaving or not root.visible: return
	var confirm: bool = e.is_action_pressed("ui_accept") or e.is_action_pressed("use") or e.is_action_pressed("jump") \
		or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed)
	if not confirm: return
	PROMPTS.note_event(e)
	get_viewport().set_input_as_handled()  # never press the dialogue button underneath
	if t >= SKIP_AFTER: dismiss()

func cancel():
	if _tween: _tween.kill()
	_rider_cheer(false)
	queue.clear()
	current.clear()
	_leaving = false
	root.hide()

func dismiss():
	if current.is_empty() or _leaving: return
	_leaving = true
	var done: Callable = current.get("finished", Callable())
	_rider_cheer(false)
	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.tween_property(root, "modulate:a", 0.0, FADE_S)
	_tween.tween_callback(func():
		root.visible = false
		current = {}
		_leaving = false
		if done.is_valid(): done.call()
		_next())

# A slow gold starburst behind the card: 16 soft rays turning, brightest as the card lands.
func _draw_burst():
	if current.is_empty(): return
	var s := burst.size
	var c := Vector2(s.x / 2, s.y / 2 - 45)
	var a := clampf(t / 0.4, 0.0, 1.0)
	var rays := a * clampf((hold - t) / 0.8, 0.25, 1.0)
	# b33 QA: 0.35 left the dialogue too loud. b40: the dim holds at full strength for the whole read (it used to fade
	# to a quarter with the rays), so the card never sits on bright snow or sky with nothing behind it.
	burst.draw_rect(Rect2(Vector2.ZERO, s), Color(MENUS.INK, 0.55 * a))
	a = rays
	var r := maxf(s.x, s.y) * 0.75
	for i in 16:
		var ang := TAU * i / 16.0 + t * 0.25
		var w := 0.07
		var pts := PackedVector2Array([c, c + Vector2.from_angle(ang - w) * r, c + Vector2.from_angle(ang + w) * r])
		var cols := PackedColorArray([Color(MENUS.GOLD, 0.28 * a), Color(MENUS.GOLD, 0.0), Color(MENUS.GOLD, 0.0)])
		burst.draw_polygon(pts, cols)

# The confirm binding for the device last used: pad A (green), an Enter key cap, or a fingertip.
func _draw_glyph():
	var c := glyph.size / 2
	var font: Font = root.theme.default_font if root and root.theme else preload("res://ui/ui_fonts.gd").bold()
	match PROMPTS.device():
		"touch":
			glyph.draw_circle(c, 15.0, Color(MENUS.TEXT, 0.95))
			TOUCH.icon(glyph, "tap", c + Vector2(0, -1), 8.0, Color(MENUS.INK, 0.95))
		"pad":
			glyph.draw_circle(c + Vector2(0, 1.5), 15.0, Color(MENUS.INK, 0.6))
			glyph.draw_circle(c, 15.0, Color(0.36, 0.62, 0.38))
			glyph.draw_arc(c, 14.2, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.2, true)
			var sz := font.get_string_size("A", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			glyph.draw_string(font, c + Vector2(-sz.x / 2, sz.y * 0.32), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1))
		_:
			var label := "Enter"
			var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
			var w := maxf(30.0, sz.x + 14.0)
			glyph.custom_minimum_size.x = w
			var kb := StyleBoxFlat.new()
			kb.bg_color = Color(MENUS.TEXT, 0.96)
			kb.set_corner_radius_all(6)
			kb.border_width_bottom = 3
			kb.border_color = Color(0.72, 0.62, 0.48)
			kb.anti_aliasing = true
			glyph.draw_style_box(kb, Rect2(Vector2(c.x - w / 2, c.y - 15), Vector2(w, 30)))
			glyph.draw_string(font, Vector2(c.x - sz.x / 2, c.y + sz.y * 0.3), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MENUS.INK)
