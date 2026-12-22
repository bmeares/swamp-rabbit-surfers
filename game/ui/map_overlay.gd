# b35: what the map adds on top of the paper: the active-mission card (top left, whenever the map is open) and the
# secrets layer from EXPLORE's "secrets" group (soft "?" hint markers, and "Secrets 2/5" under a neighbourhood
# name while the pointer, the controller reticle or the last tap is on it). Display only: it never takes input, so
# mouse, touch and the Deck's map controls are unchanged. ui/map_screen.gd adds it once in setup().
# Mission data: STORY's story_state.active_mission_summary() when present, else mission_guide.mission_summary().
extends Control

const MENUS = preload("res://ui/menus.gd")
const ART = preload("res://ui/hud_art.gd")
const INK := ART.PINE
const TEXT := ART.PAPER
const ACCENT := ART.HONEY
const GOLD := ART.HONEY

var map: Control
var card: PanelContainer
var kicker: Label
var title: Label
var giver: Label
var objective: Label
var step_l: Label
var bar: ProgressBar
var bar_l: Label
var _summary := {}
var _markers: Array = []
var _progress: Dictionary = {}
var _poll := 0.0
var _point := Vector2.INF        # overlay-local: mouse hover / last tap
var _hover_name := ""
var _hover_marker := -1
var _font: Font

func _ready():
	name = "MapOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ART.bold()
	_build_card()
	map.visibility_changed.connect(_on_map_visibility)
	map.view_changed.connect(queue_redraw)
	resized.connect(_place_card)

func _build_card():
	card = PanelContainer.new()
	card.name = "MissionCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", ART.sign(TEXT, 24, 19, 15))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	var stamp := Control.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.custom_minimum_size = Vector2(22, 22)
	stamp.draw.connect(func(): ART.flower(stamp, stamp.size * 0.5, 10, GOLD))
	header.add_child(stamp)
	kicker = _label("SmallCaps", 15, ART.JADE)
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(kicker)
	v.add_child(header)
	title = _label("Heading", 23, ART.INK)
	v.add_child(title)
	giver = _label("SmallCaps", 15, ART.JADE)
	v.add_child(giver)
	var rule := ColorRect.new()
	rule.color = Color(ART.JADE, 0.28)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	objective = _label("", 17, ART.INK)
	v.add_child(objective)
	var row := VBoxContainer.new()  # the step line, then its progress bar (a long "Chapter 1 · Step 1 of 2" wraps)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	step_l = _label("SmallCaps", 15, ART.JADE)
	row.add_child(step_l)
	bar = ProgressBar.new()
	bar.show_percentage = false
	ART.progress(bar)
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(60, 7)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	v.add_child(row)
	bar_l = _label("", 16, ART.INK)
	v.add_child(bar_l)
	card.visible = false
	add_child(card)

func _label(variation: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	var font := ART.heading() if variation == "Heading" else ART.bold() if variation == "SmallCaps" else ART.body()
	ART.type(l, font, fs + preload("res://ui/ui_size.gd").boost(), col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _main() -> Node:
	map._player()
	return map.get("_main")

# The mission to show: STORY's summary first; else the guide's (which also offers the next story mission).
func summary() -> Dictionary:
	var ss := get_tree().get_first_node_in_group("story_state") if is_inside_tree() else null
	if ss and ss.has_method("active_mission_summary"):
		var d = ss.active_mission_summary()
		if d is Dictionary and not d.is_empty():
			d = d.duplicate()
			d["state"] = d.get("state", "active")
			return d
	var m := _main()
	var guide = m.lifestyle.guide if m and m.get("lifestyle") and m.lifestyle.get("guide") else null
	if guide and guide.has_method("mission_summary"):
		return guide.mission_summary()
	return {}

func refresh():
	_summary = summary()
	var has := not _summary.is_empty() and str(_summary.get("title", "")) != ""
	card.visible = has and map.visible and not map.get("_pad_search")
	if not has:
		return
	var s := _summary
	kicker.text = ("Current mission" if s.get("state", "active") == "active" else "Next story mission").to_upper()
	title.text = str(s.get("title", ""))
	var g := str(s.get("giver", ""))
	giver.text = ("From " + g).to_upper() if g != "" else ""
	giver.visible = g != ""
	objective.text = preload("res://ui/input_prompts.gd").adapt(str(s.get("objective", s.get("step_text", ""))))
	var st := str(s.get("step_text", ""))
	step_l.text = st.to_upper()
	step_l.visible = st != ""
	var pr = s.get("progress", -1.0)
	var label := str(s.get("progress_label", ""))
	if pr is String:  # STORY may hand a ready-made "2 / 5" line
		label = pr if label == "" else label
		pr = -1.0
	bar.visible = (pr is float or pr is int) and float(pr) >= 0.0
	if bar.visible: bar.value = clampf(float(pr), 0.0, 1.0)
	step_l.get_parent().visible = step_l.visible or bar.visible
	bar_l.text = label
	bar_l.visible = label != ""
	_place_card()

func _place_card():
	if card == null or map == null: return
	if size != map.size: size = map.size  # follow the map (its anchors are not always applied when it is re-parented)
	var ins: Array = preload("res://ui/hud.gd").safe_insets(get_viewport())
	var vw: float = maxf(map.size.x, 480.0)
	var w := minf(310.0, vw * 0.3)
	if vw < 760.0: w = minf(vw - 120.0, 300.0)
	card.custom_minimum_size.x = w
	card.size = Vector2(w, 0)
	card.reset_size()
	card.position = Vector2(ins[0] + 16.0, ins[1] + 16.0)

func _on_map_visibility():
	if map.visible:
		card.modulate.a = 1.0
		_poll = 0.0
		_point = Vector2.INF
		refresh()
		_poll_secrets()
	else:
		card.visible = false

func _poll_secrets():
	var sec := get_tree().get_first_node_in_group("secrets") if is_inside_tree() else null
	_markers = []
	_progress = {}
	if is_inside_tree():
		_poll_extra()
	if sec == null:
		_markers.append_array(_extra)
		queue_redraw()
		return
	if sec.has_method("map_markers"):
		var mk = sec.map_markers()
		if mk is Array: _markers = mk.filter(func(m): return m is Dictionary)
	_markers.append_array(_extra)  # shortcuts, then home: drawn last, on top
	if sec.has_method("neighborhood_progress"):
		var pg = sec.neighborhood_progress()
		if pg is Dictionary:
			for k in pg: _progress[str(k).to_lower()] = pg[k]
	queue_redraw()

# b36: SEASONS' shortcut gates (group "shortcuts": map_markers() -> [{pos, label, kind?}]) and HOME's house (group
# "home": home_marker() -> {pos, label, travel?}), both optional; each marker gets "_style" = "shortcut" / "home".
var _extra: Array = []
func _poll_extra():
	_extra = []
	for n in get_tree().get_nodes_in_group("shortcuts"):
		if not (is_instance_valid(n) and n.has_method("map_markers")): continue
		var mk = n.map_markers()
		if not (mk is Array): continue
		for m in mk:
			if m is Dictionary and m.has("pos"):
				var d: Dictionary = m.duplicate()
				d["_style"] = "shortcut"
				_extra.append(d)
	var h := home_marker()
	if not h.is_empty(): _extra.append(h)

# The player's home, or {} (no HOME node yet / no home chosen). {pos, label, travel (xz to fast-travel to), _style}
func home_marker() -> Dictionary:
	if not is_inside_tree(): return {}
	for n in get_tree().get_nodes_in_group("home"):
		if not (is_instance_valid(n) and n.has_method("home_marker")): continue
		var m = n.home_marker()
		if not (m is Dictionary) or not m.has("pos"): continue
		var d: Dictionary = m.duplicate()
		if not (d.pos is Vector3 or d.pos is Vector2): continue
		d["_style"] = "home"
		d["label"] = str(d.get("label", "Home"))
		var t = d.get("travel", d.pos)
		d["travel"] = Vector2(t.x, t.z) if t is Vector3 else (t if t is Vector2 else Vector2(d.pos.x, d.pos.z) if d.pos is Vector3 else d.pos)
		return d
	return {}

# The marker under an overlay-local point (taps / the pad reticle), or {}: map_screen turns it into a fast-travel pin.
func marker_at(pt: Vector2, radius := 16.0) -> Dictionary:
	for i in range(_markers.size() - 1, -1, -1):
		var m = _markers[i]
		if m is Dictionary and _marker_px(m).distance_to(pt) < radius:
			var p = m.get("travel", m.get("pos"))
			var xz: Vector2 = Vector2(p.x, p.z) if p is Vector3 else (p if p is Vector2 else Vector2.INF)
			return {"xz": xz, "label": str(m.get("label", "")).trim_prefix("? "), "style": str(m.get("_style", "secret"))}
	return {}

func _input(e: InputEvent):
	if not map or not map.visible: return
	if e is InputEventMouseMotion or (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed):
		_point = make_input_local(e).position

func _process(dt: float):
	if map == null or not map.visible: return
	if size != map.size: size = map.size
	_poll -= dt
	if _poll <= 0.0:
		_poll = 1.0
		refresh()
		_poll_secrets()
	card.visible = card.visible and not map.get("_pad_search")
	var name_ := ""
	var mi := -1
	var pt := _point
	var pad: bool = map.has_method("_pad_mode") and map._pad_mode()
	if pad: pt = Vector2.INF if map._first_look else map._view_px_center()
	if pt.is_finite() and not _progress.is_empty():
		var hv: Dictionary = map.get("_hover") if pad else {}
		if not hv.is_empty() and hv.members.size() == 1 and hv.item.kind == "hood":
			name_ = str(hv.item.get("name", hv.item.text))
		else:
			var lp: Vector2 = pt - map.labels.position
			for e in map.placed:
				if e.members.size() == 1 and e.item.kind == "hood" and e.r.grow(8.0).has_point(lp):
					name_ = str(e.item.get("name", e.item.text))
					break
	if pt.is_finite():
		for i in _markers.size():
			var at: Vector2 = _marker_px(_markers[i])
			if at.distance_to(pt) < 16.0: mi = i; break
	# the card steps back (fades) while you point at the map under it
	var under := pt.is_finite() and card.visible and card.get_rect().grow(6.0).has_point(pt)
	card.modulate.a = move_toward(card.modulate.a, 0.22 if under else 1.0, dt * 4.0)
	if name_ != _hover_name or mi != _hover_marker:
		_hover_name = name_
		_hover_marker = mi
		queue_redraw()

func _marker_px(m) -> Vector2:
	var p = m.get("pos", Vector3.INF) if m is Dictionary else Vector3.INF
	var xz: Vector2 = Vector2(p.x, p.z) if p is Vector3 else (p if p is Vector2 else Vector2.INF)
	return map.to_map(xz) if xz.is_finite() else Vector2(-1e6, -1e6)

func _pill(at: Vector2, text: String, col := GOLD):
	var fs := 15 + preload("res://ui/ui_size.gd").boost()
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(at.x - tw / 2.0 - 10.0, at.y, tw + 20.0, fs + 10.0)
	var sb := ART.sign(INK, 14, 0, 0)
	draw_style_box(sb, r)
	draw_string(_font, Vector2(r.position.x + 10.0, r.position.y + fs + 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _draw():
	if map == null or not map.visible: return
	# hint markers: a small cream disc with a gold "?" (calm; the label only on hover)
	var fs := 15
	for i in _markers.size():
		var at := _marker_px(_markers[i])
		if not Rect2(Vector2.ZERO, size).grow(20.0).has_point(at): continue
		var hot := i == _hover_marker
		var style := str(_markers[i].get("_style", "")) if _markers[i] is Dictionary else ""
		if style == "home" or style == "shortcut":
			_draw_extra(at, style, hot, _markers[i])
			var lb := str(_markers[i].get("label", ""))
			if (hot or style == "home") and lb != "": _pill(at + Vector2(0, 14), lb.to_upper() if style == "home" else lb, GOLD if style == "home" else TEXT)
			continue
		draw_circle(at + Vector2(0, 1.5), 9.5, Color(INK, 0.45))
		draw_circle(at, 9.0, INK, true, -1, true)
		if hot: draw_arc(at, 10.0, 0, TAU, 28, GOLD, 2.0, true)
		var q := "?"
		var qs := _font.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(_font, at + Vector2(-qs.x / 2.0, qs.y * 0.32), q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD)
		if hot:
			var lbl := str(_markers[i].get("label", "")) if _markers[i] is Dictionary else ""
			if lbl != "": _pill(at + Vector2(0, 13), lbl, TEXT)
	# neighbourhood secrets under the hovered name
	if _hover_name != "":
		var pg = _progress.get(_hover_name.to_lower())
		if pg is Array and pg.size() >= 2 and int(pg[1]) > 0:
			for e in map.placed:
				if e.members.size() == 1 and e.item.kind == "hood" and str(e.item.get("name", e.item.text)) == _hover_name:
					var r: Rect2 = e.r
					r.position += map.labels.position
					var t := ("All %d secrets found" % int(pg[1])) if int(pg[0]) >= int(pg[1]) else ("Secrets %d/%d" % [int(pg[0]), int(pg[1])])
					_pill(Vector2(r.get_center().x, r.end.y + 4.0), t.to_upper())
					break

# Home: a small gold house (roof + body + door) on an ink disc. Shortcut: an ink diamond (round markers are secrets), with
# a teal open gate and a little arrow when open (SEASONS' glyph ">"), or a muted padlock when still locked ("?").
func _draw_extra(at: Vector2, style: String, hot: bool, m: Dictionary = {}):
	if style == "home":
		draw_circle(at + Vector2(0, 1.5), 12.5, Color(INK, 0.45))
		draw_circle(at, 12.0, Color(INK, 0.9))
		draw_arc(at, 11.0, 0, TAU, 28, Color(GOLD, 1.0 if hot else 0.85), 1.6, true)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -1), at + Vector2(0, -8), at + Vector2(7, -1)]), GOLD)
		draw_rect(Rect2(at + Vector2(-5, -1.5), Vector2(10, 8)), GOLD)
		draw_rect(Rect2(at + Vector2(-1.5, 2), Vector2(3, 4.5)), Color(INK, 0.95))
		return
	var op: bool = bool(m.get("open", str(m.get("glyph", ">")) != "?"))
	var teal := Color("a5e0bc") if op else Color("a7c5ba")
	var r := 11.0
	var dia := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
	var sh := PackedVector2Array()
	for v in dia: sh.append(v + Vector2(0, 1.5))
	draw_colored_polygon(sh, Color(INK, 0.45))
	draw_colored_polygon(dia, Color(INK, 0.88))
	var ring := dia.duplicate()
	ring.append(dia[0])
	draw_polyline(ring, Color(teal, 0.95 if hot else 0.75), 1.5, true)
	if op:
		# open gate: two posts, the leaf swung open, and a small arrow through it
		draw_line(at + Vector2(-4.5, 4), at + Vector2(-4.5, -4), teal, 2.0, true)
		draw_line(at + Vector2(4.5, 4), at + Vector2(4.5, -4), teal, 2.0, true)
		draw_line(at + Vector2(-4.5, -3), at + Vector2(-1.5, -5.5), teal, 1.4, true)
		draw_line(at + Vector2(-2.5, 1), at + Vector2(2.5, 1), Color(GOLD, 0.95), 1.6, true)
		draw_colored_polygon(PackedVector2Array([at + Vector2(1.5, -1.5), at + Vector2(4.0, 1), at + Vector2(1.5, 3.5)]), Color(GOLD, 0.95))
	else:
		# locked: a padlock (shackle arc + body)
		draw_arc(at + Vector2(0, -1.5), 2.8, PI, TAU, 10, teal, 1.5, true)
		draw_line(at + Vector2(-2.8, -1.5), at + Vector2(-2.8, 0.5), teal, 1.5, true)
		draw_line(at + Vector2(2.8, -1.5), at + Vector2(2.8, 0.5), teal, 1.5, true)
		draw_rect(Rect2(at + Vector2(-4.2, 0.5), Vector2(8.4, 5.5)), teal)
		draw_rect(Rect2(at + Vector2(-0.6, 2), Vector2(1.2, 2.5)), Color(INK, 0.95))
