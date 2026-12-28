extends "res://ui/touch_scroll.gd"
## The map directory can contain hundreds of places. Keep only the visible
## rows as buttons, with a full-height scroll range and the usual touch inertia.
signal picked(index: int)
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const UNITS = preload("res://ui/units.gd")
const ROW := 62
var _page := Control.new()
var _entries: Array
var _origin := Vector2.INF
var _first := -1
var _rows := 0
var _area: Callable

func _init():
	super()
	size_flags_vertical = SIZE_EXPAND_FILL
	show_position()
	_page.mouse_filter = MOUSE_FILTER_IGNORE
	_page.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_page)
	get_v_scroll_bar().value_changed.connect(func(_value): _paint())
	_page.resized.connect(_paint)
	resized.connect(_paint)
	visibility_changed.connect(_paint)

func fill(entries: Array, origin: Vector2, area: Callable):
	_entries = entries
	_origin = origin
	_area = area
	_first = -1
	_page.custom_minimum_size.y = entries.size() * ROW
	scroll_to_top()
	_paint()

func _paint():
	if not is_visible_in_tree() or _page.size.x <= 0: return
	var first := floori(float(scroll_vertical) / ROW)
	var count := mini(_entries.size() - first, ceili(size.y / ROW) + 1)
	if first == _first and _rows == count: return
	_first = first
	_rows = count
	while _page.get_child_count() < count:
		_add_row()
	for i in _page.get_child_count():
		var b: Button = _page.get_child(i)
		b.visible = i < count
		if not b.visible: continue
		var index := first + i
		var entry: Array = _entries[index]
		var title := str(entry[0]).trim_suffix(" (neighborhood)").trim_suffix(" (park)")
		var point: Vector2 = entry[1]
		var park := str(entry[0]).ends_with(" (park)") or entry.size() > 3
		var found := entry.size() > 3 and bool(entry[3])
		var kind := "check" if found else "leaf" if park else "pushpin"
		var detail := str(_area.call(point))
		if entry.size() > 3: detail = ("Found  ·  " if found else "") + str(entry[2])
		elif str(entry[0]).ends_with(" (neighborhood)"): detail = "Neighborhood"
		elif park: detail = "Park  ·  " + detail
		var distance := UNITS.distance(_origin.distance_to(point)) if _origin.is_finite() else ""
		b.set_meta("pick", index)
		b.position.y = index * ROW
		b.accessibility_name = " ".join([title, detail, distance])
		b.icon = ART.ICONS.texture(kind, 21, P.MOSS if park else P.PERSIMMON)
		b.get_node("Place").text = title
		b.get_node("Detail").text = detail
		b.get_node("Distance").text = distance

func _add_row():
	var b := Button.new()
	b.size.y = ROW - 4
	b.anchor_right = 1
	b.offset_right = -5
	b.mouse_filter = MOUSE_FILTER_PASS
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.focus_mode = FOCUS_CLICK
	b.pressed.connect(func(): picked.emit(b.get_meta("pick")))
	for style in ["normal", "hover", "pressed", "focus"]:
		var color := P.PAPER if style == "normal" else Color.TRANSPARENT if style == "focus" else P.GOLD
		var box := ART.sign(color, 12, 10, 0)
		box.shadow_size = 0
		b.add_theme_stylebox_override(style, box)
	_page.add_child(b)
	for role in ["Place", "Detail", "Distance"]:
		var l := Label.new()
		l.name = role
		ART.type(l, ART.body() if role == "Detail" else ART.bold(), 18 if role == "Place" else 15, P.INK if role == "Place" else P.MOSS)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.anchor_right = 1
		l.offset_left = 40
		l.offset_right = -10 if role == "Place" else -78
		l.offset_top = 4 if role == "Place" else 29
		l.offset_bottom = 30 if role == "Place" else 52
		if role == "Distance":
			l.anchor_left = 1
			l.offset_left = -76
			l.offset_right = -11
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(l)
