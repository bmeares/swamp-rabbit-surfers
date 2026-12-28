# ScrollContainer for phones (pause / settings menus): scrolls by dragging anywhere in it (including from a button or a
# label, not just the thin scrollbar), with inertia, and a drag never presses the button it started on. Reads real touch
# events (ScreenTouch / ScreenDrag) in _input before the GUI sees them; a mouse drag (desktop --touch testing) does the same.
# By default the scrollbar is hidden. Lists can show a slim position indicator.
extends ScrollContainer

const DEADZONE := 14.0
const FRICTION := 4.2        # inertia decay per second (velocity *= exp(-FRICTION * dt))
const MIN_V := 20.0          # px/s under which the glide stops

var _idx := -2               # touch index (-1 mouse), -2 none
var _down := Vector2.ZERO
var _last := Vector2.ZERO
var _dragging := false
var _v := 0.0                # px/s, positive = content moving up (scroll_vertical increasing)
var _masks := {}
# b36: true makes this a horizontal strip (the Collection's tab row on short screens): drags and inertia move
# scroll_horizontal instead. Call set_horizontal(true) after new().
var horizontal := false

func set_horizontal(on: bool) -> void:
	horizontal = on
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if on else ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if on else ScrollContainer.SCROLL_MODE_SHOW_NEVER

func _init():
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER  # drag, not a tiny bar
	scroll_deadzone = 0
	process_mode = Node.PROCESS_MODE_ALWAYS

# Change the scale of a whole sheet while keeping text sharp on each
# rotation. Godot can otherwise reuse the glyphs from the previous size.
static func scale_sheet(sheet: Control, unit: float):
	if is_equal_approx(sheet.get_meta("type_scale",0.),unit): return
	sheet.set_meta("type_scale",unit)
	sheet.scale = Vector2.ONE * unit
	sheet.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
	sheet.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED

# A full row can fit exactly at the edge, giving no clue that there are
# more choices. Leave a small honey-colored thumb alongside long lists.
func show_position(unit := 1.):
	var bar := get_v_scroll_bar()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var width := maxi(3,roundi(4*unit))
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(1.,.92,.73,.12)
	rail.content_margin_left = width
	rail.set_corner_radius_all(width)
	var thumb := rail.duplicate() as StyleBoxFlat
	thumb.bg_color = Color(.98,.77,.4,.88)
	thumb.content_margin_top = 14*unit
	thumb.content_margin_bottom = 14*unit
	for style in ["grabber","grabber_pressed","grabber_highlight"]:
		bar.add_theme_stylebox_override(style,thumb)
	for style in ["scroll","scroll_focus"]: bar.add_theme_stylebox_override(style,rail)
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO

func _inside(p: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(p)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		_press(e.index, e.position) if e.pressed else _release(e.index)
	elif e is InputEventScreenDrag:
		_move(e.index, e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not Input.is_emulating_mouse_from_touch():
		_press(-1, e.position) if e.pressed else _release(-1)
	elif e is InputEventMouseMotion and _idx == -1:
		_move(-1, e.position)

func _press(i: int, p: Vector2) -> void:
	if _idx == -2 and _inside(p):
		_idx = i
		_down = p
		_last = p
		_dragging = false
		_v = 0.0

func _move(i: int, p: Vector2) -> void:
	if i != _idx:
		return
	if not _dragging and p.distance_to(_down) > DEADZONE:
		_dragging = true
		_cancel_presses()
	if _dragging:
		var dt := maxf(get_process_delta_time(), 0.001)
		# Input arrives in viewport coordinates. The scroll bars measure
		# local units, including when a menu scales up for portrait play.
		var delta := get_global_transform_with_canvas().affine_inverse().basis_xform(_last - p)
		var dy := delta.x if horizontal else delta.y
		if horizontal: scroll_horizontal += int(round(dy))
		else: scroll_vertical += int(round(dy))
		_v = lerpf(_v, dy / dt, 0.5)
		get_viewport().set_input_as_handled()
	_last = p

func _release(i: int) -> void:
	if i != _idx:
		return
	_idx = -2
	if _dragging:
		get_viewport().set_input_as_handled()
		get_tree().create_timer(0.15, true, false, true).timeout.connect(_restore_presses)
	else:
		_v = 0.0

func _cancel_presses() -> void:
	for b in find_children("*", "BaseButton", true, false):
		if not _masks.has(b):
			_masks[b] = b.button_mask
			b.button_mask = 0

func _restore_presses() -> void:
	for b in _masks:
		if is_instance_valid(b):
			b.button_mask = _masks[b]
	_masks.clear()

func _process(dt: float) -> void:
	if _idx == -2 and absf(_v) > MIN_V:
		if horizontal: scroll_horizontal += int(round(_v * dt))
		else: scroll_vertical += int(round(_v * dt))
		_v *= exp(-FRICTION * dt)
		var bar: ScrollBar = get_h_scroll_bar() if horizontal else get_v_scroll_bar()
		var at := scroll_horizontal if horizontal else scroll_vertical
		if at <= 0 or at >= bar.max_value - bar.page:
			_v = 0.0
	elif _idx == -2:
		_v = 0.0

func scroll_to_top() -> void:
	_v = 0.0
	scroll_vertical = 0

# Design px per density-independent pixel for this viewport. Phones report their real dpi; a desktop `--touch` window
# (render stills, testing) treats its short side as a 2.6 in phone screen so the layout is judged at phone scale.
static func dp(vp: Viewport) -> float:
	var win := Vector2(vp.get_window().size) if vp.get_window() else vp.get_visible_rect().size
	var vis := vp.get_visible_rect().size
	var per_px: float = vis.x / maxf(win.x, 1.0)  # design px per window px
	var dpi := float(DisplayServer.screen_get_dpi())
	if not OS.has_feature("mobile") or dpi <= 0.0:
		dpi = minf(win.x, win.y) / 2.6  # desktop --touch: the window's short side stands for a 2.6 in phone screen, at any size
	return maxf(1.0, dpi / 160.0 * per_px)
