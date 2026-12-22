extends PanelContainer
## The camera's controls share the same paper keycaps on the Deck and desktop.
## A whole binding moves to the next line together, including remapped keys.
const ART = preload("res://ui/hud_art.gd")
const MENUS = preload("res://ui/menus.gd")
const P = preload("res://ui/palette.gd")
const A11Y = preload("res://ui/a11y_prefs.gd")
var row := HFlowContainer.new()
var device := ""
var pad := false

func _init():
	name = "Keys"
	add_theme_stylebox_override("panel", MENUS._box(Color(P.INK, 0.94), Color(P.PAPER, 0.65), 1, 17, 12, 9))
	mouse_filter = MOUSE_FILTER_IGNORE
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 19)
	row.add_theme_constant_override("v_separation", 7)
	add_child(row)
	anchor_top = 1
	anchor_bottom = 1
	anchor_left = 0.5
	anchor_right = 0.5
	grow_vertical = GROW_DIRECTION_BEGIN
	grow_horizontal = GROW_DIRECTION_BOTH

func key(action: String) -> String:
	return A11Y.pad_name(action) if pad else A11Y.key_name(action)

func _hint(binding: String, title: String):
	var group := HBoxContainer.new()
	group.mouse_filter = MOUSE_FILTER_IGNORE
	group.add_theme_constant_override("separation", 6)
	var cap := Label.new()
	cap.text = binding
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cap.custom_minimum_size = Vector2(30, 28)
	ART.type(cap, ART.bold(), 16, P.INK)
	cap.add_theme_stylebox_override("normal", MENUS._box(P.GOLD, P.PAPER, 0, 8, 7, 2))
	group.add_child(cap)
	var l := Label.new()
	l.text = title
	ART.type(l, ART.bold(), 17, P.PAPER)
	group.add_child(l)
	row.add_child(group)

func rebuild(mode: String):
	device = mode
	pad = mode == "pad"
	for item in row.get_children():
		row.remove_child(item)
		item.queue_free()
	if pad:
		_hint("Left stick", "Orbit")
		_hint("LT + stick", "Distance")
	else:
		_hint(key("move_left") + " " + key("move_right"), "Orbit")
		_hint(key("move_forward") + " " + key("move_back"), "Tilt")
		_hint(key("sprint") + " + " + key("move_forward") + " " + key("move_back"), "Distance")
	_hint(key("photo_zoom_out") + " " + key("photo_zoom_in"), "Zoom")
	_hint(key("photo_grade"), "Filter")
	_hint(key("photo_frame"), "Frame")
	_hint(key("photo_grid"), "Grid")
	arrange()

func arrange():
	var vp := get_viewport_rect().size
	var span := 26.0
	for b in row.get_children(): span += b.get_combined_minimum_size().x
	span += maxi(row.get_child_count() - 1, 0) * row.get_theme_constant("h_separation")
	span = minf(vp.x - 36.0, span + 4.0)
	offset_left = -span * 0.5
	offset_right = span * 0.5
	offset_bottom = -16.0
	offset_top = -64.0
