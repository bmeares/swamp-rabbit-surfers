# Held Tab / Y vehicle picker. Player owns the hold timer and the quick tap (off the ride, back on the last one).
extends CanvasLayer

const MENUS = preload("res://ui/menus.gd")
const TOUCH_SCROLL = preload("res://ui/touch_scroll.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const PICTURE := 58.0  # room for the little picture in front of the name
const ROW := 34.0      # eleven rows fit on a Deck without scrolling
const NAMES := {"longboard": "Longboard", "bmx": "BMX", "cargo_bike": "Cargo bike", "scooter": "E-scooter","walk": "On foot", "bike": "Bike", "ebike": "E-bike", "skates": "Skates", "trishaw": "Trishaw", "jetpack": "Jetpack", "plane": "Plane"}

var player: Node
var is_open := false
var selected := 0
var choices := []
var backdrop: ColorRect
var panel: PanelContainer
var ride_scroll: ScrollContainer
var rows: VBoxContainer
var buttons: Array[Button] = []
var content: VBoxContainer
var title: Label
var hint: Label
var _layout_pending := false

func _init(p: Node = null):
	player = p
	name = "VehicleSelector"
	layer = 9

func _ready():
	add_to_group("vehicle_selector")
	set_meta("on_back", _cancel_selector)
	backdrop = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.035, 0.025, 0.68)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	panel = PanelContainer.new()
	panel.theme = MENUS.make_theme()
	panel.theme.set_type_variation("RideRow", "Button")
	for state in ["normal", "hover", "hover_pressed", "pressed", "disabled", "focus"]:
		panel.theme.set_stylebox(state, "RideRow", _row_box(panel.theme.get_stylebox(state, "Button")))
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	title = Label.new()
	title.text = "CHOOSE YOUR RIDE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 22)
	content.add_child(title)
	hint = Label.new()
	hint.name = "Hint"
	hint.text = _hint_text()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 15)
	content.add_child(hint)
	ride_scroll = TOUCH_SCROLL.new()
	ride_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ride_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	ride_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 3)
	ride_scroll.add_child(rows)
	content.add_child(ride_scroll)
	panel.add_child(content)
	add_child(panel)
	get_viewport().size_changed.connect(_queue_layout)
	content.minimum_size_changed.connect(_queue_layout)
	rows.minimum_size_changed.connect(_queue_layout)
	visible = false
	_queue_layout()

func _hint_text() -> String:  # the device used last, not merely a connected pad
	var device := PROMPTS.device()
	if device == "touch" or OS.has_feature("mobile"): return "Tap a ride to select"
	return "Release %s to select  •  %s" % [PROMPTS.key("cycle_mode"), "D-pad / stick  •  B cancel" if device == "pad" else "Arrow keys  •  Esc cancel"]

func _row_box(from: StyleBoxFlat) -> StyleBoxFlat:
	var box: StyleBoxFlat = from.duplicate()
	box.content_margin_left = PICTURE
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

func _queue_layout():
	if _layout_pending: return
	_layout_pending = true
	_layout.call_deferred()

func _layout():
	_layout_pending = false
	if not is_inside_tree() or panel == null: return
	var view := get_viewport().get_visible_rect().size
	var margin := minf(24.0, minf(view.x, view.y) * 0.05)
	var available := view - Vector2.ONE * margin * 2.0
	var width := minf(460.0, available.x)
	var frame := panel.get_theme_stylebox("panel").get_minimum_size()
	var inner_width := maxf(1.0, width - frame.x)
	title.size.x = inner_width
	hint.size.x = inner_width
	var chrome := frame.y + title.get_combined_minimum_size().y + hint.get_combined_minimum_size().y + content.get_theme_constant("separation") * 2.0
	var list_height := minf(maxf(38.0, rows.get_combined_minimum_size().y), maxf(1.0, available.y - chrome))
	panel.custom_minimum_size = Vector2(width, 0.0)
	ride_scroll.custom_minimum_size.y = list_height
	panel.size = Vector2(width, chrome + list_height)
	panel.position = (view - panel.size) * 0.5
	if is_open: _highlight()

func _main_host() -> Node:
	var host: Node = player
	while host != null:
		if host.has_method("me") and host.has_method("ground"): return host
		host = host.get_parent()
	return null

func open_selector(options: Array):
	if player != null and preload("res://party/input_guard.gd").competition_active(_main_host()): return
	choices = options
	selected = 0
	for i in choices.size():
		if choices[i].current:
			selected = i
			break
	for b in buttons:
		rows.remove_child(b)
		b.queue_free()
	buttons.clear()
	for i in choices.size():
		var c: Dictionary = choices[i]
		var b := Button.new()
		b.name = "Mode_" + c.id
		b.theme_type_variation = "RideRow"
		b.text = "%s%s" % [NAMES.get(c.id, c.id), "  (locked)" if not c.available else ""]
		var icon := Control.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		icon.offset_left = 14
		icon.offset_right = 46
		icon.offset_top = -14
		icon.offset_bottom = 14
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.draw.connect(_draw_icon.bind(icon, c.id))
		b.add_child(icon)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size.y = ROW
		b.disabled = not c.available
		b.pressed.connect(_clicked.bind(i))
		b.mouse_entered.connect(_hover.bind(i))
		rows.add_child(b)
		buttons.append(b)
	is_open = true
	visible = true
	hint.text = _hint_text()
	_highlight()
	_layout()
	_queue_layout()

func hide_selector():
	is_open = false
	visible = false

func manages_pad_focus() -> bool:
	return true

func pad_input(event: InputEvent) -> bool:
	for action in ["ui_cancel", "ui_down", "ui_right", "ui_up", "ui_left", "ui_accept"]:
		if event.is_action_pressed(action):
			var host := _main_host()
			var coop: Node = host.get("coop") if host else null
			if is_instance_valid(coop): coop._release_gameplay(event)
			_unhandled_input(event)
			return true
	return false

func _cancel_selector():
	Input.action_release("gear")
	Input.action_release("jet_down")
	if player: player._mode_armed = false
	hide_selector()

func selected_id() -> String:
	return choices[selected].id if selected >= 0 and selected < choices.size() else ""

func _clicked(i: int):
	if i < 0 or i >= choices.size() or not choices[i].available:
		return
	selected = i
	if selected_id() != player.mode: player.select_vehicle(selected_id())
	player._mode_armed = false
	hide_selector()

func _hover(i: int):
	if i >= 0 and i < choices.size() and choices[i].available:
		selected = i
		_highlight()

func _highlight():
	var on := _row_box(MENUS._box(Color(MENUS.ACCENT, 0.2), Color(MENUS.GOLD, 0.9), 2, 13))  # b33: the menus' focus frame, readable on a Deck
	on.border_width_left = 4
	for i in buttons.size():
		buttons[i].modulate = Color("#FFD990") if i == selected else Color.WHITE
		if i == selected: buttons[i].add_theme_stylebox_override("normal", on)
		else: buttons[i].remove_theme_stylebox_override("normal")

	if selected >= 0 and selected < buttons.size(): ride_scroll.ensure_control_visible.call_deferred(buttons[selected])

func _draw_icon(icon: Control, id: String):
	var ink := MENUS.TEXT
	match id:
		"walk":
			icon.draw_circle(Vector2(17, 4), 3, ink)
			for line in [[Vector2(17, 8), Vector2(15, 17)], [Vector2(15, 17), Vector2(8, 26)], [Vector2(15, 17), Vector2(23, 24)], [Vector2(17, 10), Vector2(8, 15)], [Vector2(17, 10), Vector2(25, 15)]]:
				icon.draw_line(line[0], line[1], ink, 2, true)
		"bike", "ebike", "trishaw", "cargo_bike":
			for wheel in [Vector2(6, 20), Vector2(27, 20)]:
				icon.draw_arc(wheel, 5, 0, TAU, 16, ink, 1.5, true)
			icon.draw_polyline(PackedVector2Array([Vector2(6, 20), Vector2(12, 10), Vector2(19, 20), Vector2(6, 20), Vector2(23, 10), Vector2(27, 20)]), ink, 1.5, true)
			icon.draw_line(Vector2(23, 10), Vector2(22, 6), ink, 1.5, true)
			icon.draw_line(Vector2(10, 8), Vector2(16, 8), ink, 2, true)
			if id == "ebike": icon.draw_polyline(PackedVector2Array([Vector2(18, 0), Vector2(15, 5), Vector2(19, 5), Vector2(16, 10)]), MENUS.GOLD, 2, true)
			if id == "trishaw": icon.draw_rect(Rect2(1, 3, 10, 10), ink, false, 1.5)
			if id == "cargo_bike": icon.draw_rect(Rect2(20, 1, 12, 10), MENUS.GOLD, false, 2)
		"bmx":  # small wheels, a low frame, high bars
			for wheel in [Vector2(7, 21), Vector2(26, 21)]:
				icon.draw_arc(wheel, 4.5, 0, TAU, 16, ink, 1.5, true)
			icon.draw_polyline(PackedVector2Array([Vector2(7, 21), Vector2(12, 14), Vector2(18, 21), Vector2(7, 21), Vector2(22, 13), Vector2(26, 21)]), ink, 1.5, true)
			icon.draw_line(Vector2(22, 13), Vector2(20, 4), ink, 1.5, true)
			icon.draw_line(Vector2(16, 4), Vector2(24, 4), ink, 2, true)
			icon.draw_line(Vector2(10, 12), Vector2(15, 12), ink, 2, true)
		"scooter":
			icon.draw_polyline(PackedVector2Array([Vector2(5, 20), Vector2(22, 20), Vector2(26, 4)]), ink, 2, true)
			icon.draw_line(Vector2(21, 4), Vector2(30, 4), ink, 2, true)
			for x in [5, 25]: icon.draw_circle(Vector2(x, 23), 3, ink)
			icon.draw_polyline(PackedVector2Array([Vector2(13, 4), Vector2(10, 9), Vector2(14, 9), Vector2(11, 14)]), MENUS.GOLD, 2, true)
		"longboard":
			icon.draw_line(Vector2(3, 16), Vector2(30, 16), ink, 4, true)
			for x in [8, 25]: icon.draw_circle(Vector2(x, 23), 3, MENUS.GOLD)
		"skates":
			icon.draw_polyline(PackedVector2Array([Vector2(8, 3), Vector2(8, 17), Vector2(26, 17), Vector2(25, 12), Vector2(16, 10), Vector2(16, 3)]), ink, 2, true)
			for x in [8, 15, 22]: icon.draw_circle(Vector2(x, 23), 2.5, ink)
		"jetpack":
			for x in [6, 20]:
				icon.draw_rect(Rect2(x, 3, 7, 17), ink, false, 2)
				icon.draw_line(Vector2(x + 3.5, 22), Vector2(x + 3.5, 28), MENUS.GOLD, 2, true)
			icon.draw_line(Vector2(13, 9), Vector2(20, 9), ink, 2, true)
		"plane":
			icon.draw_colored_polygon(PackedVector2Array([Vector2(16, 0), Vector2(19, 12), Vector2(31, 18), Vector2(31, 21), Vector2(19, 17), Vector2(19, 23), Vector2(24, 27), Vector2(8, 27), Vector2(13, 23), Vector2(13, 17), Vector2(1, 21), Vector2(1, 18), Vector2(13, 12)]), ink)

# Letting go of the button chooses, as the list says. Read from the event itself: an open list counts as a screen, so the rider
# behind it stands still and reads no buttons, and ControllerUI lets go of "cycle_mode" at every repeat of a held key. The touch
# button sends no event; there the list stays open for a tap.
func _input(e: InputEvent):
	if is_open and player and player._mode_armed and e.is_action_released("cycle_mode"):
		_clicked(selected)
		get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent):
	if not is_open:
		return
	if preload("res://party/input_guard.gd").competition_active(_main_host()):
		hide_selector()
		return
	if e.is_action_pressed("ui_cancel"):
		_cancel_selector()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if e.is_action_pressed("ui_down") or e.is_action_pressed("ui_right"):
		step = 1
	elif e.is_action_pressed("ui_up") or e.is_action_pressed("ui_left"):
		step = -1
	if step != 0:
		for offset in range(1, choices.size() + 1):
			var i := posmod(selected + offset * step, choices.size())
			if choices[i].available:
				selected = i
				break
		_highlight()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_accept"):
		Input.action_release("jump")
		_clicked(selected)
		get_viewport().set_input_as_handled()
