extends CanvasLayer
## What lies over the picture while a game runs: the clock, one chip per guest (or the two teams), a word now and then.
const KIT := preload("res://games/kit.gd")
const CARD := preload("res://games/button.gd")
var root: Control
var stage: Node
var _clock: Label
var _clock_box: PanelContainer
var _chips := {}
var _row: Container
var _team := []
var _word: Label
var _word_t := 0.0
var _word_len := 1.0
var hints: HBoxContainer
var _race := false
var _hints_t := 0.0
var _touch := false
var k := 1.0          # size of everything: 1 at 800 px height

func _ready():
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

func fit_touch(area: Rect2):
	_touch = true
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.position = area.position
	root.scale = Vector2.ONE * preload("res://games/touch.gd").scale_for(area)
	root.size = area.size / root.scale

func wipe():
	for c in root.get_children(): c.queue_free()
	_chips.clear(); _team.clear(); hints = null; _word = null; _clock = null
	stage = null

func set_up(s: Node, info: Dictionary):
	wipe()
	stage = s
	_race = info.get("race", false)
	k = 1.0 if _touch else clampf(root.get_viewport_rect().size.y / 800.0, .7, 2.0)
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 14 * k
	if _touch:
		top.offset_left = 12
		top.offset_right = -148 # leave the top-right corner for Pause
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", int(10 * k))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	if stage.teams: _team.append(_score_box(top, 0))
	_clock_box = PanelContainer.new()
	_clock_box.add_theme_stylebox_override("panel", KIT.card(KIT.INK, int(20 * k), KIT.PAPER, int(2 * k), int(6 * k)))
	_clock_box.custom_minimum_size.x = 96 * k
	_clock = KIT.label("", int(30 * k), KIT.PAPER, true)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_box.add_child(_clock)
	top.add_child(_clock_box)
	_clock_box.visible = info.secs > 0
	if stage.teams: _team.append(_score_box(top, 1))
	elif not stage.split:
		if _touch:
			# Wrap the scores below the clock. Keep both thumbs and the Pause target clear.
			_row = HFlowContainer.new()
			_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
			_row.offset_left = top.offset_left; _row.offset_right = top.offset_right
			_row.offset_top = 72
			_row.alignment = FlowContainer.ALIGNMENT_CENTER
			_row.add_theme_constant_override("h_separation", 8)
			_row.add_theme_constant_override("v_separation", 6)
		else:
			_row = HBoxContainer.new()
			_row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			_row.offset_top = -66 * k; _row.offset_bottom = -14 * k
			_row.alignment = BoxContainer.ALIGNMENT_CENTER
			_row.add_theme_constant_override("separation", int(8 * k))
		_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_row)
		for q in stage.seats: _chips[q.id] = _chip(q)
	hints = CARD.row(info.how, k)
	hints.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hints.offset_bottom = (-10 if _touch or stage.teams or stage.split else -78) * k
	hints.offset_top = hints.offset_bottom - 40 * k
	_hints_t = INF if info.get("keep_hints", false) else 9.0
	hints.visible = not stage.split or _hints_t == INF
	root.add_child(hints)

func _score_box(parent: Node, team: int) -> Label:
	var p := PanelContainer.new()
	# Keep the clock centered even when one roster has much longer names.
	p.size_flags_horizontal = Control.SIZE_EXPAND | (Control.SIZE_SHRINK_END if team == 0 else Control.SIZE_SHRINK_BEGIN)
	var st := KIT.card(KIT.TEAM[team].lightened(.18), int(20 * k), KIT.PAPER, int(2 * k), int(4 * k))
	st.content_margin_left = 16 * k; st.content_margin_right = 16 * k
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(14 * k))
	p.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(-3 * k))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var title := KIT.label(KIT.TEAM_NAME[team], int(23 * k), KIT.INK, true)
	var members := KIT.label(_members(team), int(18 * k), KIT.INK)
	for label in [title, members]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(label)
	var l := KIT.label("0", int(38 * k), KIT.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(l)
	if team == 1: h.move_child(l, 0)
	parent.add_child(p)
	return l

func _members(team: int) -> String:
	var names := []
	var cpus := 0
	for s in stage.seats:
		if s.team != team: continue
		if s.human(): names.append(s.name)
		else: cpus += 1
	var people := " · ".join(names)
	var max_width := 128.0 if _touch else 330.0 * k
	if KIT.text_font().get_string_size(people, HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * k)).x > max_width:
		people = "1 player" if names.size() == 1 else "%d players" % names.size()
	if cpus: people += (" + " if people else "") + ("1 CPU" if cpus == 1 else "%d CPUs" % cpus)
	return people

func _chip(q) -> Label:
	var p := PanelContainer.new()
	var st := KIT.card(Color(KIT.INK, .82), int(22 * k), q.color(), int(3 * k), int(4 * k))
	st.content_margin_left = 12 * k; st.content_margin_right = 14 * k
	p.add_theme_stylebox_override("panel", st)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(8 * k))
	p.add_child(h)
	if stage.seats.size() <= 8 or q.human(): h.add_child(KIT.label(q.name.left(10), int(19 * k), q.color().lightened(.35)))
	var n := KIT.label("0", int(26 * k), KIT.PAPER, true)
	h.add_child(n)
	_row.add_child(p)
	return n

func word(text: String, c := KIT.GOLD, secs := 1.2, px := 104):
	if _word: _word.queue_free()
	_word = KIT.label(text, int(px * k), c, true, int(26 * k))
	_word.set_anchors_preset(Control.PRESET_CENTER)
	_word.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_word.grow_vertical = Control.GROW_DIRECTION_BOTH
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_word)
	_word_t = 0.0; _word_len = secs

func _process(dt: float):
	if _word:
		_word_t += dt
		_word.pivot_offset = _word.size * .5
		var q := _word_t / _word_len
		_word.scale = Vector2.ONE * (1.0 + .5 * exp(-_word_t * 14.0))
		_word.modulate.a = clampf((1.0 - q) * 5.0, 0, 1)
		if q >= 1.0:
			_word.queue_free()
			_word = null
	if stage == null: return
	if _clock and stage.clock < INF:
		var s := maxi(0, ceili(stage.clock))
		_clock.text = "%d:%02d" % [s / 60, s % 60]
		_clock.add_theme_color_override("font_color", KIT.PAPER if s > 10 or not stage.playing else (KIT.RUST if s % 2 == 0 else KIT.GOLD))
	for i in _team.size(): _show_num(_team[i], str(stage.team_score[i]))
	for id in _chips:
		var n: int = stage.score.get(id, 0)
		if _race:     # a race shows places
			n = 1 + stage.score.values().filter(func(o): return o > n).size()
			_show_num(_chips[id], "%d%s" % [n, ["th", "st", "nd", "rd"][n] if n < 4 else "th"])
		else: _show_num(_chips[id], str(n))
	if hints and hints.visible:
		if not stage.playing and (stage.ended or (stage.host and stage.host.phase in ["over", "places"])):
			hints.visible = false
		elif stage.playing and _hints_t != INF:
			_hints_t -= dt
			hints.modulate.a = clampf(_hints_t, 0, 1)
			if _hints_t <= 0: hints.visible = false

func _show_num(l: Label, t: String):
	if l.text == t: return
	l.text = t
	l.pivot_offset = l.size * .5
	var w := create_tween()
	w.tween_property(l, "scale", Vector2.ONE * 1.45, .08)
	w.tween_property(l, "scale", Vector2.ONE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
