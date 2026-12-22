extends CanvasLayer
# What stands on the screen while somebody fishes: a few words at the bottom, the button over the float when it goes under,
# and the card for what she holds up. session.gd says what to show, this draws it into the view of whoever is fishing. The
# HUD fades away while she stands still; these stay.
const ART = preload("res://ui/hud_art.gd")
const HUD = preload("res://ui/hud.gd")
const P = preload("res://ui/palette.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const BUBBLE := 104.0
const CARD_W := 384.0

var _rows := {}              # session -> {frame, bubble, pill, words, mark, card, ...}
var _t := 0.0
var _turn := Control.new()   # stands in the queue of the notices (ui/ui_layout.gd), so that the others wait for her fish

func _init():
	name = "FishingSigns"
	layer = 4
	_turn.size = Vector2.ONE * 2.0
	_turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_turn)
	LAYOUT.add(_turn, "free", -9, {"group": "notice"})

func _notification(what: int):
	if what == NOTIFICATION_PAUSED: visible = false      # behind the pause menu nothing else stands (fishing.gd shows it again)

static func key(guest: bool) -> String:
	if guest: return "A"
	return PROMPTS.key("jump" if PROMPTS.device() == "pad" else "use")

func drop(s: RefCounted):
	if not _rows.has(s): return
	_rows[s].frame.queue_free()
	_rows.erase(s)

func _row(s: RefCounted) -> Dictionary:
	if _rows.has(s): return _rows[s]
	var frame := Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	var r := {"frame": frame, "said": "", "carded": 0, "up": 0.0}
	r.bubble = Control.new()
	r.bubble.size = Vector2.ONE * BUBBLE * 1.6
	r.bubble.pivot_offset = r.bubble.size * .5
	r.bubble.draw.connect(_draw_bubble.bind(r.bubble, s))
	r.bubble.gui_input.connect(_touched.bind(s, r.bubble))
	r.bubble.visible = false
	frame.add_child(r.bubble)
	r.pill = _pill(s)
	frame.add_child(r.pill)
	r.card = _card(s, r)
	frame.add_child(r.card)
	_rows[s] = r
	return r

func _touched(e: InputEvent, s: RefCounted, on: Control):
	if e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		on.accept_event()
		if e.pressed: s.press()
		s.held = e.pressed

func _pill(s: RefCounted) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.visible = false
	pill.gui_input.connect(_touched.bind(s, pill))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(line)
	var mark := Control.new()
	mark.name = "Mark"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(_draw_mark.bind(mark, s))
	line.add_child(mark)
	var words := Label.new()
	words.name = "Words"
	ART.type(words, ART.body(), 20, ART.INK)
	line.add_child(words)
	return pill

func _draw_mark(mark: Control, s: RefCounted):
	HUD.key_glyph(mark, mark.size * .5, "pad" if s.guest else PROMPTS.device(), key(s.guest))

func _card(s: RefCounted, r: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.visible = false
	card.custom_minimum_size.x = CARD_W
	card.add_theme_stylebox_override("panel", ART.sign(P.PAPER, 26, 26, 20))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(rows)
	r.fresh = Label.new()
	ART.type(r.fresh, ART.bold(), 19, P.PAPER)
	r.fresh.text = "New!"
	r.fresh.add_theme_stylebox_override("normal", ART.sign(P.PERSIMMON, 13, 13, 2))
	r.fresh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rows.add_child(r.fresh)
	for spec in [["title", ART.heading(), 33, P.INK], ["under", ART.body(), 18, P.MOSS], ["size", ART.bold(), 21, P.PERSIMMON.darkened(.18)], ["line", ART.body(), 20, P.INK], ["letter", ART.body(), 19, P.INK]]:
		var l := Label.new()
		ART.type(l, spec[1], spec[2], spec[3])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = CARD_W - 52.0
		rows.add_child(l)
		r[spec[0]] = l
	var sheet := ART.sign(Color("fffaf0"), 10, 16, 12)
	sheet.shadow_size = 3
	r.letter.add_theme_stylebox_override("normal", sheet)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(gap)
	r.go = _pill(s)
	r.go.add_theme_stylebox_override("panel", ART.sign(P.OAT, 21, 13, 6))
	r.go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r.go.visible = true
	rows.add_child(r.go)
	return card

# The button in a drop of paper over the float; a ring round it fills while she pulls.
func _draw_bubble(b: Control, s: RefCounted):
	var c := b.size * .5
	var beat := .5 + .5 * sin(_t * 9.0)
	if s.pulling < 0.0: b.draw_arc(c, BUBBLE * (.50 + .10 * beat), 0, TAU, 48, Color(P.PAPER, .75 * (1.0 - beat)), 5.0, true)
	b.draw_circle(c + Vector2(0, 4), BUBBLE * .42, Color(P.INK, .22), true, -1, true)
	b.draw_circle(c, BUBBLE * .42, P.PAPER, true, -1, true)
	b.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, BUBBLE * .39), c + Vector2(13, BUBBLE * .39), c + Vector2(0, BUBBLE * .56)]), P.PAPER)
	if s.pulling >= 0.0:
		b.draw_arc(c, BUBBLE * .355, 0, TAU, 48, P.OAT, 7.0, true)
		if s.pulling > .01: b.draw_arc(c, BUBBLE * .355, -PI * .5, -PI * .5 + TAU * s.pulling, 48, P.PERSIMMON, 7.0, true)
	var words := key(s.guest)
	if PROMPTS.device() == "touch" and not s.guest: words = "Pull"
	var px := 40 if words.length() <= 2 else 24
	b.draw_circle(c, BUBBLE * .29, ART.JADE, true, -1, true)
	b.draw_string(ART.bold(), c + Vector2(-BUBBLE * .3, px * .35), words, HORIZONTAL_ALIGNMENT_CENTER, BUBBLE * .6, px, P.PAPER)

# views: [{rider, cam, rect}], one for every picture on this screen (fishing.gd).
func draw(sessions: Array, views: Array, dt: float):
	_t += dt
	for s in sessions:
		var r := _row(s)
		var view := {}
		for v in views: if v.rider == s.p or view.is_empty(): view = v
		r.frame.visible = not view.is_empty() and is_instance_valid(view.cam)
		if not r.frame.visible: continue
		var rect: Rect2 = view.rect
		_put_bubble(r, s, view.cam, rect)
		_put_pill(r, s, rect)
		_put_card(r, s, rect, dt)

func _put_bubble(r: Dictionary, s: RefCounted, cam: Camera3D, rect: Rect2):
	var on: bool = s.bubble.is_finite() and not cam.is_position_behind(s.bubble)
	r.bubble.visible = on
	if not on: return
	var full: Vector2 = cam.get_viewport().get_visible_rect().size
	var at := rect.position + cam.unproject_position(s.bubble) * (rect.size / full) - Vector2(0, BUBBLE * .56)
	at = at.clamp(rect.position + Vector2.ONE * BUBBLE * .6, rect.end - Vector2(BUBBLE * .6, BUBBLE * .9))
	r.bubble.position = at - r.bubble.size * .5
	var small := .8 if rect.size.x < 900.0 else 1.0
	r.bubble.scale = Vector2.ONE * small * (1.0 + (.07 * sin(_t * 9.0) if s.pulling < 0.0 else 0.0))
	r.bubble.queue_redraw()

func _fill(pill: PanelContainer, s: RefCounted, words: String, button: bool):
	var mark: Control = pill.get_child(0).get_child(0)
	mark.visible = button
	if button: mark.custom_minimum_size = Vector2(maxf(30, ART.bold().get_string_size(key(s.guest), HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 16), 30)
	mark.queue_redraw()
	pill.get_child(0).get_child(1).text = words
	pill.mouse_filter = Control.MOUSE_FILTER_STOP if button else Control.MOUSE_FILTER_IGNORE
	pill.size = Vector2.ZERO

func _put_pill(r: Dictionary, s: RefCounted, rect: Rect2):
	var said: String = s.words + ("|" + PROMPTS.device() if s.words_key else "")
	r.pill.visible = s.words != "" and s.card.is_empty()
	if said != r.said:
		r.said = said
		var paper := ART.sign(Color(P.PAPER, .96), 23, 18, 8)
		paper.content_margin_left = 9 if s.words_key else 18
		r.pill.add_theme_stylebox_override("panel", paper)
		_fill(r.pill, s, s.words, s.words_key)
	if r.pill.visible:
		var size: Vector2 = r.pill.get_combined_minimum_size()
		var ins: Array = HUD.safe_insets(get_viewport())
		r.pill.position = Vector2(rect.get_center().x - size.x * .5, rect.end.y - ins[3] - 62.0 - size.y).round()

func _put_card(r: Dictionary, s: RefCounted, rect: Rect2, dt: float):
	var c: Dictionary = s.card
	if not c.is_empty() and r.carded != c.get("n", 0):
		r.carded = c.n
		r.fresh.visible = c.get("new", false)
		r.title.text = c.name
		for part in ["under", "size", "line", "letter"]:
			r[part].text = str(c.get(part, ""))
			r[part].visible = r[part].text != ""
		_fill(r.go, s, c.go, true)
		r.card.size = Vector2.ZERO
	r.up = move_toward(r.up, 0.0 if c.is_empty() else 1.0, dt * (5.0 if c.is_empty() else 3.4))
	r.card.visible = r.up > .01
	if not r.card.visible: return
	var size: Vector2 = r.card.get_combined_minimum_size()
	r.card.size = size
	var u := smoothstep(0.0, 1.0, r.up)
	r.card.modulate.a = u
	if s.narrow:             # under her
		var small := minf(1.0, minf((rect.size.x - 24.0) / size.x, rect.size.y * .5 / size.y))
		r.card.scale = Vector2.ONE * small
		r.card.position = Vector2(rect.get_center().x - size.x * small * .5, rect.end.y - size.y * small - 30.0 - HUD.safe_insets(get_viewport())[3] + (1.0 - u) * 60.0).round()
		return
	var small := minf(1.0, minf(rect.size.x * .46 / size.x, (rect.size.y - 24.0) / size.y))
	r.card.scale = Vector2.ONE * small
	r.card.position = Vector2(rect.end.x - 46.0 - size.x * small + (1.0 - u) * 60.0, rect.get_center().y - size.y * small * .5 - rect.size.y * .02).round()
