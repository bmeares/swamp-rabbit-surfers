extends PanelContainer
## Decorate without leaving the room. Browse the drawer, aim at a piece
## already in the room, or carry one. Back always takes one step out.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const MENUS = preload("res://ui/menus.gd")
const CARD = preload("res://home/decor_card.gd")
const ROOM = preload("res://home/room.gd")
const SOUNDS = preload("res://home/sounds.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
enum { BROWSE, ARRANGE, HOLD }
const WALLS := "Wall paint"
const FLOORS := "Flooring"
const PAIRS := "Color pairs"
const PLACED := "In the room"
const EMPTY := "Storage"
const SHOP := "Shop/"
const SECTIONS := ["Stored", "Room", "Shop", "Colors"]
const PALETTES := [
	["Azalea garden", "blush", "honey"],
	["Trailside cottage", "sage", "heartpine"],
	["Blue Ridge mist", "millblue", "grey"],
	["Sunny kitchen", "butter", "walnut"],
	["Paris Mountain", "pine", "whitewash"],
	["West End loft", "clay", "redbrick"],
]
const DIRS := {"ui_up": Vector2i(0, -1), "ui_down": Vector2i(0, 1), "ui_left": Vector2i(-1, 0), "ui_right": Vector2i(1, 0)}
# These are the menu buttons printed on the toolbar. Gameplay actions
# (including Wheels and Use) may be rebound to completely different buttons.
const PAD := {
	JOY_BUTTON_A: "a", JOY_BUTTON_B: "b", JOY_BUTTON_X: "x", JOY_BUTTON_Y: "y",
	JOY_BUTTON_LEFT_SHOULDER: "lb", JOY_BUTTON_RIGHT_SHOULDER: "rb",
	JOY_BUTTON_START: "start", JOY_BUTTON_BACK: "undo", JOY_BUTTON_LEFT_STICK: "redo",
}
const DPAD := {
	JOY_BUTTON_DPAD_UP: "ui_up", JOY_BUTTON_DPAD_DOWN: "ui_down",
	JOY_BUTTON_DPAD_LEFT: "ui_left", JOY_BUTTON_DPAD_RIGHT: "ui_right",
}
const ACTIONS := {"ui_accept": "a", "ui_cancel": "b", "yaw_left": "lb", "yaw_right": "rb", "cycle_mode": "y", "use": "x", "pause": "start"}
const KB := {"a": "Enter", "b": "Esc", "x": "Del", "find": "G", "y": "Tab", "rotate": "R", "start": "K", "lb_rb": "Q / E", "section": "C", "undo": "U", "redo": "I"}
var home: Node
var mode := BROWSE
var from_room := false
var _previous_shelf := ""
var _previous_card := ""
var cat := ""
var cats: Array = []
var cards: Array = []
var sel := 0
var dp := 1.0
var side: PanelContainer
var sections: HBoxContainer
var list: VBoxContainer
var scroll: ScrollContainer
var cat_l: Label
var cat_prev: Button
var cat_next: Button
var wallet: Label
var rating_l: Label
var preview_box: SubViewportContainer
var viewport: SubViewport
var cam: Camera3D
var model: Node3D
var sample: PanelContainer
var name_l: Label
var desc_l: Label
var foot: PanelContainer
var status_l: Label
var bar: HFlowContainer
var hint: Label
var camera_bar: HBoxContainer
var undo_b: Button
var redo_b: Button
var guide: Control
var legend: Array = []
var _flash := 0.0
var _flash_text := ""
var _held_dir := ""
var _solo_pad := 0
var _rep := 0.0
var _legend_sig := ""
var _preview_key := ""
var preview_controls: RefCounted
var _preview := {}
var _paint_preview := false
var _hover_room := false
var _aim_locked := false
var _pressing_ui := false
var _toolbar_device := ""
var _last_balance := -1
var _last_count := -1
var _guide_pose := Transform3D.IDENTITY
var _fits_here := true
var _focus_key := ""
var _last_touch := {}
var _small := false
var _narrow := false
var _compact_footer := false
var _layout_waiting := false
var _reveal_pending := false
var _title: HBoxContainer
var _rating: HBoxContainer
var _bar_coin: TextureRect
var _bar_wallet: Label
var _changing := false

func manages_pad_focus() -> bool: return true
func is_capturing_shoulder_input() -> bool: return is_instance_valid(home) and home.placing == self

func _label(parent: Control, font: Font, px: int, color: Color, copy := "") -> Label:
	var line := Label.new()
	line.text = copy
	ART.type(line, font, roundi(px * dp), color)
	parent.add_child(line)
	return line

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.theme_type_variation = "ChipButton"
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(42, 44) * dp
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _ready():
	name = "HomePlacement"
	add_to_group("shoulder_capture")
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	get_viewport().size_changed.connect(_schedule_layout)
	cat = home.decor_shelf
	_focus_key = home.decor_card
	if not home.held.is_empty():
		cat = (SHOP if home.trying else "") + str(home.items[str(home.held.id)].cat)
		mode = HOLD
		_focus_key = ("shop:" if home.trying else "item:") + str(home.held.id)
	_layout()

# Fonts, icons and minimum sizes are in viewport units. Recreate just the
# controls when that scale changes, keeping the active trial and shelf.
func _build_controls(unit: float):
	if guide:
		preview_controls = null
		model = null
		remove_child(guide)
		guide.queue_free()
		undo_b = null
		redo_b = null
		_toolbar_device = ""
		_legend_sig = ""
	dp = unit
	theme = home.main.menus.touch_theme(dp)
	guide = Control.new()
	guide.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(guide)
	guide.draw.connect(_draw_guide)
	side = PanelContainer.new()
	side.name = "Drawer"
	side.add_theme_stylebox_override("panel", P.cover(dp, 12, 20))
	guide.add_child(side)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(7*dp))
	side.add_child(col)
	_title = HBoxContainer.new()
	_title.add_theme_constant_override("separation", roundi(7*dp))
	col.add_child(_title)
	var flower := Control.new()
	flower.custom_minimum_size = Vector2(26, 26) * dp
	flower.mouse_filter = MOUSE_FILTER_IGNORE
	flower.draw.connect(func(): ART.flower(flower, flower.size * .5, 12 * dp))
	_title.add_child(flower)
	_label(_title, ART.heading(), 24, P.PAPER, "Decorate").size_flags_horizontal = SIZE_EXPAND_FILL
	var coin := TextureRect.new()
	coin.texture = ART.ICONS.texture("bucks", roundi(22*dp), P.HONEY)
	coin.size_flags_vertical = SIZE_SHRINK_CENTER
	coin.visible = not home.main.free_play()
	_title.add_child(coin)
	wallet = _label(_title, ART.bold(), 17, P.GOLD)
	sections = HBoxContainer.new()
	sections.add_theme_constant_override("separation", roundi(4*dp))
	col.add_child(sections)
	for section in SECTIONS:
		var b := _button(sections, section, _go_section.bind(section))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", roundi(16*dp))
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, MENUS._box(P.LEATHER if state=="normal" else P.EDGE, P.EDGE, 1, roundi(10*dp), roundi(5*dp), 0))
	var cat_row := HBoxContainer.new()
	cat_row.name = "Category"
	cat_row.add_theme_constant_override("separation", roundi(4*dp))
	col.add_child(cat_row)
	cat_prev = _category_arrow(-1)
	cat_row.add_child(cat_prev)
	cat_l = _label(cat_row, ART.heading(), 18, P.GOLD)
	cat_l.size_flags_horizontal = SIZE_EXPAND_FILL
	cat_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cat_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cat_next = _category_arrow(1)
	cat_row.add_child(cat_next)
	scroll = SCROLL.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.follow_focus = true
	if TOUCH.wanted(): scroll.show_position(dp)
	else: CARD.style_scroller(scroll)
	col.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", roundi(5*dp))
	scroll.add_child(list)
	# Follow selections made in the very frame a shelf opens, once the
	# scroller knows the height of its new rows.
	list.resized.connect(_reveal_selection)
	scroll.resized.connect(_reveal_selection)
	_make_sample(col)
	_make_toolbar()
	foot.minimum_size_changed.connect(_schedule_layout)
	_rebuild()
	_refresh()

func _make_sample(col: VBoxContainer):
	sample = PanelContainer.new()
	sample.add_theme_stylebox_override("panel", MENUS._box(P.PAPER, P.OAT, 1, roundi(13*dp), roundi(8*dp), roundi(7*dp)))
	col.add_child(sample)
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", roundi(9*dp))
	sample.add_child(wrap)
	preview_box = SubViewportContainer.new()
	preview_box.stretch = true
	preview_box.resized.connect(_fit_preview)
	preview_box.mouse_filter = MOUSE_FILTER_STOP
	preview_box.gui_input.connect(func(event):
		if preview_controls and preview_controls.input(event, preview_box.size.y): preview_box.accept_event())
	preview_box.custom_minimum_size = Vector2(112, 102) * dp
	wrap.add_child(preview_box)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.msaa_3d = Viewport.MSAA_2X
	preview_box.add_child(viewport)
	cam = Camera3D.new()
	cam.environment = Environment.new()
	cam.environment.background_mode = Environment.BG_COLOR
	cam.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color = Color("fff4e0")
	cam.environment.ambient_light_energy = .66
	viewport.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	viewport.add_child(sun)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	wrap.add_child(copy)
	name_l = _label(copy, ART.bold(), 17, P.WALNUT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.max_lines_visible = 2
	desc_l = _label(copy, ART.body(), 16, P.LEATHER)
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.max_lines_visible = 2

func _fit_preview():
	if preview_controls and is_instance_valid(model): preview_controls.frame_piece(cam, _preview, preview_box)

func _make_toolbar():
	camera_bar = HBoxContainer.new()
	camera_bar.name = "CameraControls"
	camera_bar.add_theme_constant_override("separation", roundi(5*dp))
	guide.add_child(camera_bar)
	_history_buttons()
	_rating = HBoxContainer.new()
	_rating.size_flags_horizontal = SIZE_EXPAND_FILL
	_rating.alignment = BoxContainer.ALIGNMENT_CENTER
	_rating.add_theme_constant_override("separation", roundi(6 * dp))
	camera_bar.add_child(_rating)
	var star := TextureRect.new()
	star.texture = ART.ICONS.texture("collection", roundi(20*dp), P.HONEY)
	star.size_flags_vertical = SIZE_SHRINK_CENTER
	_rating.add_child(star)
	rating_l = _label(_rating, ART.bold(), 16, P.PAPER)
	_bar_coin = TextureRect.new()
	_bar_coin.texture = ART.ICONS.texture("bucks", roundi(20 * dp), P.HONEY)
	_bar_coin.size_flags_vertical = SIZE_SHRINK_CENTER
	_bar_coin.visible = false
	_rating.add_child(_bar_coin)
	_bar_wallet = _label(_rating, ART.bold(), 16, P.GOLD)
	_bar_wallet.visible = false
	for entry in [["−", "Zoom out", .18], ["+", "Zoom in", -.18], ["Reset view", "Reset view", 0.]]:
		var amount: float = entry[2]
		var b := _button(camera_bar, entry[0], func():
			if amount == 0.: home.reset_view()
			else: home.zoom_view(amount))
		b.accessibility_name = entry[1]
		if amount != 0.: b.add_theme_font_size_override("font_size", roundi(23*dp))
	foot = PanelContainer.new()
	foot.name = "Legend"
	foot.add_theme_stylebox_override("panel", P.cover(dp, 10, 18))
	guide.add_child(foot)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(5*dp))
	foot.add_child(col)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", roundi(12*dp))
	col.add_child(status)
	status_l = _label(status, ART.bold(), 18, P.GOLD)
	status_l.size_flags_horizontal = SIZE_EXPAND_FILL
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_l.max_lines_visible = 2
	status_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint = _label(status, ART.body(), 15, P.OAT)
	bar = HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", roundi(7*dp))
	bar.add_theme_constant_override("v_separation", roundi(4*dp))
	col.add_child(bar)

func _history_buttons():
	if PROMPTS.device() == _toolbar_device: return
	_toolbar_device = PROMPTS.device()
	for button in [undo_b, redo_b]:
		if is_instance_valid(button):
			camera_bar.remove_child(button)
			button.queue_free()
	undo_b = _glyph_button("undo", "Undo", _press.bind("undo"))
	redo_b = _glyph_button("redo", "Redo", _press.bind("redo"))
	camera_bar.add_child(undo_b)
	camera_bar.move_child(undo_b, 0)
	camera_bar.add_child(redo_b)
	camera_bar.move_child(redo_b, 1)

func _schedule_layout():
	if not _layout_waiting:
		_layout_waiting = true
		_layout.call_deferred()

func _layout():
	_layout_waiting = false
	if not is_inside_tree() or home.placing != self: return
	var view := get_viewport().get_visible_rect().size
	var unit := SCROLL.dp(get_viewport()) if TOUCH.wanted() else 1.
	if not guide or not is_equal_approx(unit, dp): _build_controls(unit)
	set_anchors_preset(PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = view
	var safe := preload("res://ui/hud.gd").safe_insets(get_viewport())
	var available := view - Vector2(safe[0] + safe[2], safe[1] + safe[3])
	# Stack the drawer only on tall screens. On a short tablet, stacking it
	# below the room leaves barely enough room for the tabs and shelf arrows.
	_small = available.y < 540 * dp
	_narrow = not _small and (available.x < 720 * dp or available.y > available.x)
	# A square screen needs the side drawer and the shorter phone footer.
	var compact := _narrow or available.x < 530 * dp
	if compact != _compact_footer:
		_compact_footer = compact
		_refresh()
	var m := (8. if _small or _narrow else 12.) * dp
	var start := Vector2(safe[0], safe[1]) + Vector2.ONE * m
	var end := view - Vector2(safe[2], safe[3]) - Vector2.ONE * m
	var width := end.x - start.x
	hint.visible = not _narrow and not _small
	# Reserve both lines on a phone in portrait. A wrapped instruction
	# shouldn't move the room while a finger is choosing where to place.
	status_l.custom_minimum_size.y = 50.*dp if _narrow else 0.
	foot.size = Vector2(width, 0)
	foot.position = Vector2(start.x, end.y - foot.size.y)
	var height := foot.position.y - start.y - m
	var sw := width if _narrow else clampf(width * .31, 279.*dp, 375.*dp)
	if _small: sw = clampf(width - m - 274.*dp, (CARD.SHOP_ROW_WIDTH + 24.) * dp, sw)
	var left := start.x if _narrow else start.x + sw + m
	var right := end.x
	# On nearly square screens give the camera buttons their own top row.
	var full_bar := right - left < 274.*dp
	var bar_left := start.x if full_bar else left
	var bar_width := right - bar_left
	var rating_min := 370. if PROMPTS.device() == "touch" else 490.
	camera_bar.get_child(-1).text = "Reset" if bar_width < 510 * dp else "Reset view"
	camera_bar.size = Vector2(bar_width, 0)
	camera_bar.position = Vector2(bar_left, start.y)
	var top := camera_bar.get_rect().end.y + m
	var sh := minf(height * .51, 420.*dp) if _narrow else height
	if full_bar and not _narrow: sh -= top - start.y
	_title.visible = sh > 260.*dp
	var show_bar_wallet := not _title.visible and bar_width > 320. * dp
	var show_rating := not show_bar_wallet and bar_width > rating_min * dp
	_rating.get_child(0).visible = show_rating
	rating_l.visible = show_rating
	if show_rating:
		var score := int(home.rating().score)
		rating_l.text = ("%d cozy" if bar_width < (rating_min + 70.) * dp else "%d cozy points") % score
	_bar_coin.visible = show_bar_wallet and not home.main.free_play()
	_bar_wallet.visible = show_bar_wallet
	if show_bar_wallet: _bar_wallet.text = wallet.text
	sample.visible = sh >= 454.*dp
	preview_box.custom_minimum_size = Vector2(120, clampf(sh / dp * .19, 94., 132.)) * dp
	side.size = Vector2(sw, sh)
	side.position = start + Vector2(0, height - sh)
	var bottom := (side.position.y if _narrow else foot.position.y) - m
	if is_instance_valid(home.place_cam) and right > left and bottom > top:
		var area := Rect2(left, top, right - left, bottom - top)
		var bounds := AABB(Vector3(-4.66,-.28,-3.66), Vector3(9.32,3.46,7.32))
		var offset: Vector2 = home.view_controls.frame_room(bounds, area, view, 43.)
		home.frame_overview(43., offset.x, offset.y)
		if home._glide < 1.: home._glide_on(0.)
	guide.queue_redraw()

func _exit_tree():
	if is_instance_valid(home) and home.is_inside_tree() and home.placing == self: home.end_placement()

# A shoulder walks the shelves in order. The four sections are shortcuts
# for a long collection, and remain in the same place as stock changes.
func _section(shelf: String) -> String:
	if shelf == PLACED: return "Room"
	if shelf.begins_with(SHOP): return "Shop"
	if shelf in [WALLS, FLOORS, PAIRS]: return "Colors"
	return "Stored"

func _cats() -> Array:
	var have := {}
	for item in home.storage(): have[str(item.cat)] = true
	if not home.held.is_empty() and home.held_from.is_empty() and not home.trying:
		have[str(home.items[home.held.id].cat)] = true
	var out := []
	for c in home.data.categories:
		if have.has(c): out.append(c)
	for c in have:
		if c not in out: out.append(c)
	if out.is_empty(): out.append(EMPTY)
	out.append(PLACED)
	for it in home.store_items():
		var shelf := SHOP + str(it.cat)
		if shelf not in out: out.append(shelf)
	return out + [PAIRS, WALLS, FLOORS]

func _cards_for(shelf: String) -> Array:
	var out := []
	var state: Dictionary = home.state()
	match shelf:
		PLACED:
			for r in state.placed:
				if home.items.has(r.id):
					out.append({"key": "room:%d" % int(r.uid), "kind": "room", "id": r.id, "uid": int(r.uid), "name": home.items[r.id].name})
		EMPTY: pass
		PAIRS:
			for pair in PALETTES:
				var wall: Dictionary = home._pal("walls", pair[1])
				var floor: Dictionary = home._pal("floors", pair[2])
				out.append({"key": "pair:" + pair[1], "kind": "paint", "name": pair[0],
					"wall": pair[1], "floor": pair[2], "colors": [Color(wall.color), Color(floor.color)],
					"applied": state.wall == pair[1] and state.floor == pair[2]})
		WALLS, FLOORS:
			var walls := shelf == WALLS
			for e in (home.data.walls if walls else home.data.floors):
				out.append({"key": ("wall:" if walls else "floor:") + e.id, "kind": "paint",
					"name": e.name, "wall": e.id if walls else "", "floor": "" if walls else e.id,
					"colors": [Color(e.color)], "applied": (state.wall if walls else state.floor) == e.id})
		_:
			var shop := shelf.begins_with(SHOP)
			for it in (home.store_items() if shop else home.data.items):
				if it.cat != shelf.trim_prefix(SHOP): continue
				var n := int(home.stored_n(it.id))
				if not home.trying and home.held_from.is_empty() and it.id == home.held.get("id"): n += 1
				if n <= 0 and not shop: continue
				var kind := "shop" if shop else "item"
				var cd := {"key": kind + ":" + it.id, "kind": kind, "id": it.id, "name": it.name}
				if n > 0: cd.tag = "×%d" % n
				elif not home.main.free_play(): cd.price = int(it.price)
				out.append(cd)
	if out.is_empty():
		out.append({"key": "visit", "kind": "visit", "id": "porch_rocker", "name": "Browse the shop"})
	return out

func _card() -> Dictionary:
	return cards[sel] if sel >= 0 and sel < cards.size() else {}

func _rebuild(key := ""):
	_changing = true
	if key.is_empty(): key = _focus_key if _focus_key != "" else str(_card().get("key", ""))
	_focus_key = ""
	cats = _cats()
	if cat not in cats:
		cat = SHOP + "Furniture" if EMPTY in cats else str(cats.front())
		sel = 0
	cards = _cards_for(cat)
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	sel = clampi(sel, 0, cards.size() - 1)
	for i in cards.size():
		if cards[i].key == key: sel = i
	for i in cards.size():
		var b := CARD.new()
		b.name = "Row%d" % i
		b.setup(home, scroll, dp, cards[i], i == sel)
		b.set_meta("card", cards[i].key)
		b.focus_entered.connect(_row_focus.bind(i))
		b.pressed.connect(_row_pressed.bind(i))
		list.add_child(b)
	for b in sections.get_children():
		var active: bool = b.text == _section(cat)
		b.add_theme_stylebox_override("normal", MENUS._box(P.HONEY if active else P.LEATHER, P.GOLD if active else P.EDGE, 1, roundi(10*dp), roundi(5*dp), 0))
		b.add_theme_color_override("font_color", P.INK if active else P.PAPER)
		b.accessibility_name = b.text + (", selected" if active else "")
	cat_l.text = cat.trim_prefix(SHOP)
	if cards.size() > 1: cat_l.text += " ·\u00a0%d" % cards.size()
	_preview_key = ""
	_changing = false
	_focus_sel()
	_show_detail()
	_schedule_layout()

func _row_focus(i: int):
	if not _changing and mode == BROWSE and i != sel and i < cards.size():
		_mark_selection(i)
		_show_detail()
		_refresh()

func _mark_selection(i: int):
	if i == sel: return
	list.get_child(sel).select(false)
	sel = i
	list.get_child(sel).select(true)

func _row_pressed(i: int):
	if home.placing != self or i >= cards.size(): return
	_flash = 0.
	_aim_locked = false
	var pressed: Dictionary = cards[i]
	var repeat: bool = _last_touch.get("swatch") == pressed.key
	_return_piece()
	_mark_selection(i)
	_focus_sel()
	_show_detail()
	# Touch can try a color on the full room without committing on the
	# first tap. The gold button or a second tap applies the preview.
	if pressed.kind != "paint" or repeat:
		_activate()
		_last_touch.clear()
	else: _last_touch = {"swatch": pressed.key}
	_refresh()

func _focus_sel():
	if list.get_child_count() == 0: return
	var b: Control = list.get_child(sel)
	if b.is_visible_in_tree(): b.grab_focus()
	_reveal_selection()

func _reveal_selection():
	if _reveal_pending or not is_inside_tree(): return
	_reveal_pending = true
	get_tree().process_frame.connect(_scroll_to_sel, CONNECT_ONE_SHOT)

func _scroll_to_sel():
	_reveal_pending = false
	if not is_inside_tree() or list.get_child_count() == 0: return
	CARD.reveal(scroll, list.get_child(sel))

func _restore_paint():
	if _paint_preview:
		home._apply_colors()
		_paint_preview = false

func _show_detail():
	var cd := _card()
	var key := str(cd.get("key", ""))
	if key == "": return
	if cd.kind == "paint" and mode == BROWSE:
		home._apply_colors(cd.wall, cd.floor)
		_paint_preview = true
	else: _restore_paint()
	if key == _preview_key: return
	_preview_key = key
	if is_instance_valid(model): model.queue_free()
	model = null
	preview_controls = null
	preview_box.visible = cd.kind != "paint"
	name_l.text = str(cd.name)
	match cd.kind:
		"paint":
			var h: Dictionary = home.state()
			var wall: Dictionary = home._pal("walls", cd.wall if cd.wall != "" else h.wall)
			var floor: Dictionary = home._pal("floors", cd.floor if cd.floor != "" else h.floor)
			desc_l.text = "%s walls  ·  %s" % [wall.name, floor.name]
		"visit":
			name_l.text = "Nothing stored" if cat == EMPTY else "Ready for furniture"
			desc_l.text = "Visit the shop to try a piece."
		_:
			var it: Dictionary = home.items[cd.id]
			if cd.kind == "room" and mode == BROWSE:
				var r: Dictionary = home.rec_by_uid(cd.uid)
				if not r.is_empty(): home.point_at(r)
			var spot := {"small":"Floor or table", "wall":"Wall", "rug":"Under furniture", "floor":"Floor"}
			desc_l.text = "%s\n%d cozy points" % [spot[it.place], int(it.get("cozy", 0))]
	if preview_box.visible:
		_preview = home.preview(str(cd.id))
		model = _preview.model
		viewport.add_child(model)
		preview_controls = preload("res://home/inspect_camera.gd").new()
		_fit_preview()

func _change_shelf(shelf: String):
	_return_piece()
	cat = shelf
	sel = 0
	cards = []
	scroll.scroll_vertical = 0
	scroll._v = 0.
	_rebuild()
	_refresh()

func _go_section(section: String):
	_flash = 0.
	for shelf in cats:
		if _section(shelf) == section:
			_change_shelf(shelf)
			return

func _cat_step(step: int):
	_change_shelf(cats[posmod(cats.find(cat) + step, cats.size())])

func _move_sel(step: int):
	_mark_selection(clampi(sel + step, 0, cards.size() - 1))
	_focus_sel()
	_show_detail()

func _activate():
	var cd := _card()
	match cd.kind:
		"item", "shop":
			var ready: bool = home.try_piece(cd.id) if cd.kind == "shop" else home.hold_new(cd.id)
			if ready:
				mode = HOLD
				from_room = false
		"room":
			var r: Dictionary = home.rec_by_uid(cd.uid)
			if not r.is_empty():
				home.point_at(r)
				_pick_up(false)
		"paint":
			home.set_colors(cd.wall, cd.floor)
			_say(str(cd.name) + " applied")
			SOUNDS.play(self, "quilt", -11.)
			_rebuild()
		"visit": _go_section("Shop")

func _pick_up(direct: bool):
	if home.primary():
		mode = HOLD
		from_room = direct
		_restore_paint()
	elif home.last_reason != "": _say(home.last_reason)

func _return_piece():
	if not home.held.is_empty(): home.cancel()
	_aim_locked = false
	mode = BROWSE
	_previous_shelf = ""
	_previous_card = ""
	_hover_room = false
	_last_touch.clear()
	_restore_paint()

func _swap_piece(step: int):
	if cards.size() < 2 or _card().kind not in ["item", "shop"]: return
	_return_piece()
	_mark_selection(posmod(sel + step, cards.size()))
	_focus_sel()
	_show_detail()
	_activate()

func _next_in_room(step: int):
	var pieces: Array = home.state().placed.filter(func(r): return home.items.has(r.id))
	if pieces.is_empty(): return
	var at := pieces.find(home.hovered())
	if at == -1 and step < 0: at = 0
	home.point_at(pieces[posmod(at + step, pieces.size())])

func _enter_room():
	if mode == BROWSE:
		_previous_shelf = cat
		_previous_card = _card().key
	_restore_paint()
	mode = ARRANGE
	if home.hovered().is_empty(): _next_in_room(1)
	_follow_piece()

# A click on the bed should show the bed in the drawer even if the player
# was browsing lamps. Keep the old selection so Back returns to those lamps.
func _follow_piece():
	var piece: Dictionary = home.hovered()
	if piece.is_empty(): return
	var key := "room:%d" % int(piece.uid)
	if cat != PLACED:
		cat = PLACED
		_rebuild(key)
	elif _card().key != key:
		var i := cards.find_custom(func(cd): return cd.key == key)
		if i < 0: return
		_mark_selection(i)
		_focus_sel()
		_show_detail()

func _back_to_drawer():
	mode = BROWSE
	if _previous_shelf != "":
		cat = _previous_shelf
		_rebuild(_previous_card)
		_previous_shelf = ""
		_previous_card = ""
	else:
		_preview_key = ""
		_show_detail()

func _say(copy: String):
	_flash_text = copy
	_flash = 2.2

# The selected paint is also a live preview. After undo or redo, both the
# drawer and a return from the catalog must select the actual room finish.
static func applied_finish(shelf: String, room: Dictionary) -> Dictionary:
	if shelf == PAIRS:
		for pair in PALETTES:
			if pair[1] == room.wall and pair[2] == room.floor:
				return {"shelf": PAIRS, "key": "pair:" + str(room.wall)}
	if shelf == FLOORS: return {"shelf": FLOORS, "key": "floor:" + str(room.floor)}
	return {"shelf": WALLS, "key": "wall:" + str(room.wall)}

func _history(forward: bool):
	if mode == HOLD: return
	var source: Array = home.decor_history.future if forward else home.decor_history.past
	if source.is_empty(): return
	_restore_paint()
	var result: String = home.decor_history.step(home, forward)
	if result == "": return
	_say(result)
	var pick := ""
	if cat in [PAIRS, WALLS, FLOORS]:
		var finish := applied_finish(cat, home.state())
		cat = finish.shelf
		pick = finish.key
	_rebuild(pick)
	SOUNDS.play(self, "switch", -12., .92 if not forward else 1.08)

func _place():
	var piece: Dictionary = home.items[home.held.id]
	var price: int = home.sample_price()
	var moving: bool = not home.held_from.is_empty()
	if not home.primary():
		_say(home.last_reason)
		return
	var action := "Moved" if moving else "Placed"
	_say("%s %s" % [action, piece.name] + ("  ·  −%d bucks" % price if price > 0 else ""))
	SOUNDS.play(self, "cushion" if piece.place == "floor" else "switch", -10.)
	mode = ARRANGE if from_room else BROWSE
	_aim_locked = false
	_rebuild()

func _store():
	var r: Dictionary = home.held if mode == HOLD else home.hovered()
	if r.is_empty():
		_say("Choose a piece to put away.")
		return
	var it: Dictionary = home.items[r.id]
	if not home.store():
		_say(home.last_reason)
		return
	_say(str(it.name) + " put away")
	mode = ARRANGE if mode == ARRANGE or from_room else BROWSE
	if mode == ARRANGE:
		_previous_shelf = str(it.cat)
		_previous_card = "item:" + str(it.id)
		_rebuild()
	else:
		cat = str(it.cat)
		_rebuild("item:" + str(it.id))

func _press(b: String):
	if not is_instance_valid(home) or home.placing != self: return
	_flash = 0.
	_last_touch.clear()
	if b in ["b", "lb", "rb", "left", "right", "down", "up"]: _aim_locked = false
	_hover_room = false
	match b:
		"start": _catalog(); return
		"undo", "redo": _history(b == "redo")
		"turn-": home.turn_view(-1)
		"turn+": home.turn_view(1)
		"turn": home.cycle_view()
		_:
			match mode:
				BROWSE:
					match b:
						"a": _activate()
						"b": _done(); return
						"y", "move", "right": _enter_room()
						"up": _move_sel(-1)
						"down": _move_sel(1)
						"lb", "rb": _cat_step(-1 if b == "lb" else 1)
						"x", "section": _go_section(SECTIONS[posmod(SECTIONS.find(_section(cat)) + 1, SECTIONS.size())])
				ARRANGE:
					match b:
						"a": _pick_up(true)
						"y", "rotate":
							if int(home.hovered().get("wall", -1)) >= 0:
								_pick_up(true)
								if mode == HOLD: home.next_wall()
							else: home.rotate_held(1)
							if home.last_reason != "": _say(home.last_reason)
						"x", "store": _store()
						"b": _back_to_drawer()
						"lb", "rb": _next_in_room(-1 if b == "lb" else 1)
						"up", "down", "left", "right": home.move_cursor(DIRS["ui_" + b])
				HOLD:
					match b:
						"a": _place()
						"y", "rotate":
							if home.items[home.held.id].place == "wall": home.next_wall()
							else: home.rotate_held(1)
						"x", "store", "find":
							if not home.held_from.is_empty():
								if b != "find": _store()
							elif b != "store":
								if not home.find_space(true): _say("Try turning it or make more space.")
								else: _aim_locked = true
						"b":
							home.cancel()
							mode = ARRANGE if from_room else BROWSE
							if mode == BROWSE:
								_preview_key = ""
								_show_detail()
						"lb", "rb": if not from_room: _swap_piece(-1 if b == "lb" else 1)
						"up", "down", "left", "right": home.move_cursor(DIRS["ui_" + b])
	_refresh()

func _catalog():
	home.decor_shelf = cat
	home.decor_card = str(_card().key)
	# Keep the current piece in view when opening its full description.
	# Mail still has priority at the stand and mailbox.
	var tab := {"Stored":"Storage", "Room":"Rating", "Shop":"Shop", "Colors":"Room"}[_section(cat)] as String
	if tab == "Shop":
		home.catalog_piece = str(_card().id)
		home.catalog_shelf = cats.filter(func(c): return c.begins_with(SHOP)).find(cat)
	home.end_placement(true)
	home.open_catalog(tab, true)

func _done():
	var life = home.main.lifestyle
	home.end_placement()
	if life: life.close_panel()

# Keep the primary action first and Back last. Touch uses the drawer's
# tabs and arrows directly, so the footer needs no duplicate navigation.
func _legend_rows() -> Array:
	var touch := PROMPTS.device() == "touch"
	var rows := []
	match mode:
		BROWSE:
			var cd := _card()
			var kind: String = cd.kind
			var primary := {"shop": "Take out" if cd.has("tag") else "Try in room", "item": "Take out", "room": "Pick up",
				"paint": "Apply", "visit": "Shop"}
			rows.append(["a", primary[kind], "a"])
			if not touch:
				var shelf_label := "Wall & floor" if _section(cat) == "Colors" else ("Shelf" if cat == PLACED else "Category")
				rows.append(["lb_rb", shelf_label, "rb"])
				rows.append(["section", "Next tab", "section"])
			rows.append(["y", "Move things", "y"])
			rows.append(["start", "Catalog", "start"])
			rows.append(["b", "Done", "b"])
		ARRANGE:
			rows.append(["a", "Pick up", "a"])
			rows.append(["rotate", "Next wall" if int(home.hovered().get("wall", -1)) >= 0 else "Turn", "rotate"])
			rows.append(["x", "Put away", "x"])
			rows.append(["lb_rb", "Next" if touch and _compact_footer else "Next piece", "rb"])
			rows.append(["b", "Browse", "b"])
		HOLD:
			var price: int = home.sample_price()
			rows.append(["a", "Buy & place · %d" % price if price > 0 else "Place", "a"])
			rows.append(["rotate", "Next wall" if home.items[home.held.id].place == "wall" else "Turn", "rotate"])
			if not home.held_from.is_empty(): rows.append(["x", "Put away", "x"])
			else:
				rows.append(["find", "Find spot" if _compact_footer else "Find space", "x"])
				if cards.size() > 1 and not (touch and _compact_footer): rows.append(["lb_rb", "Swap", "rb"])
			rows.append(["b", "Cancel", "b"])
	return rows

func legend_text() -> String:
	var dev := PROMPTS.device()
	return " · ".join(_legend_rows().map(func(r): return (("" if dev == "touch" else (Glyph.pad_text(r[0]) if dev == "pad" else KB.get(r[0], ""))) + " " + r[1]).strip_edges()))

func _build_legend():
	var rows := _legend_rows()
	var dev := PROMPTS.device()
	var sig := dev + str(rows)
	if sig == _legend_sig: return
	_legend_sig = sig
	for c in bar.get_children():
		bar.remove_child(c)
		c.queue_free()
	legend.clear()
	for r in rows:
		var b := _glyph_button(r[0], r[1], _press.bind(r[2]))
		if r[2] == "a":
			P.primary_button(b, dp)
			b.add_theme_font_size_override("font_size", roundi(17 * dp))
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.add_child(b)
		legend.append([r[0], r[1], b])
	_schedule_layout()

func _category_arrow(direction: int) -> Button:
	var b := P.arrow(direction, "Previous shelf" if direction < 0 else "Next shelf", dp)
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(func():
		_flash = 0.
		_cat_step(direction))
	return b

func _glyph_button(glyph: String, caption: String, action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.text = caption
	b.theme_type_variation = "ChipButton"
	b.custom_minimum_size.y = roundi(46 * dp)
	b.add_theme_font_size_override("font_size", roundi(17 * dp))
	b.pressed.connect(action)
	b.set_meta("glyph", glyph)
	if PROMPTS.device() != "touch":
		var g := Glyph.new()
		g.kind = glyph
		g.dp = dp
		g.mouse_filter = MOUSE_FILTER_IGNORE
		g.custom_minimum_size = g.want_size()
		var blank := Image.create(int(g.custom_minimum_size.x), int(g.custom_minimum_size.y), false, Image.FORMAT_RGBA8)
		b.icon = ImageTexture.create_from_image(blank)
		b.add_theme_constant_override("h_separation", int(7 * dp))
		b.add_child(g)
		b.resized.connect(func():
			var pad := b.get_theme_stylebox("normal").get_margin(SIDE_LEFT)
			g.position = Vector2(pad, (b.size.y - g.custom_minimum_size.y) * .5)
			g.size = g.custom_minimum_size)
	return b

class Glyph extends Control:
	var kind := ""
	var dp := 1.0
	static var _font: Font
	const FACE := {"a": Color(0.34, 0.62, 0.3), "b": Color(0.78, 0.3, 0.26), "x": Color(0.27, 0.47, 0.8), "y": Color(0.86, 0.7, 0.24)}
	static func pad_text(k: String) -> String:
		return {"section": "X", "find": "X", "a": "A", "b": "B", "x": "X", "y": "Y", "rotate": "Y", "lb": "LB", "rb": "RB", "lb_rb": "LB RB", "start": "Start", "undo": "View", "redo": "L3"}.get(k, k)
	func _dev() -> String: return PROMPTS.device()
	func want_size() -> Vector2:
		match _dev():
			"touch": return Vector2(1, 1)
			"pad":
				if kind in ["a", "b", "x", "y", "rotate", "section", "find"]: return Vector2(30, 30) * dp
				if kind == "lb_rb": return Vector2(86, 28) * dp
				return Vector2(56 if kind in ["start", "undo"] else 42, 28) * dp
			_:
				var t: String = KB.get(kind, "")
				return Vector2(maxf(30.0, 18.0 + t.length() * 9.0), 30) * dp
	func _ready():
		draw.connect(_paint)
	static func font() -> Font:
		if _font == null: _font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 720})
		return _font
	func _text(t: String, c: Vector2, fs: int, col: Color):
		var sz := font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font(), c + Vector2(-sz.x * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	func _pill(r: Rect2, t: String):
		var sb: StyleBoxFlat = MENUS._box(Color(0.22, 0.2, 0.19), Color(1, 1, 1, 0.32), 1, int(r.size.y * 0.5))
		draw_style_box(sb, r)
		_text(t, r.get_center(), int(15 * dp), Color(1, 1, 1))
	func _paint():
		var dev := _dev()
		if dev == "touch": return
		var c := size * 0.5
		if dev != "pad":
			var t: String = KB.get(kind, "")
			var r := Rect2(Vector2.ZERO, size)
			var cap := StyleBoxFlat.new()
			cap.bg_color = Color(MENUS.TEXT, 0.95)
			cap.set_corner_radius_all(int(6 * dp))
			cap.border_width_bottom = int(3 * dp)
			cap.border_color = Color(0.72, 0.62, 0.48)
			cap.anti_aliasing = true
			draw_style_box(cap, r)
			_text(t, c - Vector2(0, 1 * dp), int(15 * dp), MENUS.INK)
			return
		match kind:
			"a", "b", "x", "y", "rotate", "section", "find":
				var k := "y" if kind == "rotate" else ("x" if kind in ["section", "find"] else kind)
				var rad := size.y * 0.5 - 1
				draw_circle(c + Vector2(0, 1.5) * dp, rad, Color(0, 0, 0, 0.45))
				draw_circle(c, rad, FACE[k])
				draw_arc(c, rad - 0.5, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.2 * dp, true)
				_text(k.to_upper(), c, int(16 * dp), Color(1, 1, 1) if k != "y" else Color(0.15, 0.1, 0.05))
			"lb_rb":
				var w := (size.x - 4 * dp) * 0.5
				_pill(Rect2(Vector2.ZERO, Vector2(w, size.y)), "LB")
				_pill(Rect2(Vector2(w + 4 * dp, 0), Vector2(w, size.y)), "RB")
			_:
				_pill(Rect2(Vector2.ZERO, size), pad_text(kind))


func _refresh():
	if not is_instance_valid(home) or home.placing != self: return
	if mode == ARRANGE: _follow_piece()
	var dev := PROMPTS.device()
	var room: Dictionary = home.rating()
	_history_buttons()
	_last_balance = home.available_bucks()
	_last_count = home.state().placed.size()
	wallet.text = "Free Play" if home.main.free_play() else str(_last_balance)
	if is_instance_valid(_bar_wallet): _bar_wallet.text = wallet.text
	var bar_width := camera_bar.size.x
	var rating_min := 370. if dev == "touch" else 490.
	rating_l.text = ("%d cozy" if bar_width > 0. and bar_width < (rating_min + 70.) * dp else "%d cozy points") % int(room.score)
	undo_b.disabled = mode == HOLD or home.decor_history.past.is_empty()
	redo_b.disabled = mode == HOLD or home.decor_history.future.is_empty()
	var line := ""
	var blocked := false
	var info: Dictionary = home.status(false)
	_fits_here = info.ok
	match mode:
		BROWSE:
			match _card().kind:
				"room": line = "Pick a piece to move or put away."
				"item": line = "Choose a piece, then find a spot for it."
				"shop":
					line = "Try a piece anywhere in the room."
					if _card().has("price"): line = "Try it for free. Buy it only if you like it."
					elif _card().has("tag"):
						var spare := int(home.stored_n(str(_card().id)))
						line = "You have one in storage. Place it for free." if spare == 1 else "You have %d in storage. Place one for free." % spare
				"paint":
					if _card().applied: line = "On now  ·  " + str(_card().name)
					else: line = "Preview  ·  %s  ·  Apply to keep it" % str(_card().name)
				"visit":
					if cat == EMPTY: line = "Nothing stored yet. Try something from the Shop." if _last_count == 0 else "Everything you own is in the room."
					else: line = "Choose something for your room."
			if _hover_room and info.hover != "": line = "Click to move  ·  " + str(info.hover)
		ARRANGE:
			line = "%s  ·  Pick up, turn, or put away" % info.hover if info.hover != "" else "Choose a piece or use Next piece."
		HOLD:
			var location := "Pick a spot"
			var c: Dictionary = home.candidate()
			var on_surface := int(c.wall) >= 0 or int(c.on) != -1
			if int(c.wall) >= 0: location = ["Back wall", "Left wall", "Right wall"][int(c.wall)]
			elif int(c.on) == home.MANTEL: location = "On the mantel"
			elif int(c.on) >= 0:
				var surf: Dictionary = home.rec_by_uid(c.on)
				location = "On the " + str(home.items[surf.id].name).to_lower() if not surf.is_empty() and home.items.has(surf.id) else "On a table"
			elif dev == "touch": location = "Spot aimed  ·  Tap again or Place" if _last_touch == home.cursor else "Tap a spot, then Place"
			elif dev == "kb": location = "Click a spot to place"
			else: location = "Ready to place"
			var price: int = home.sample_price()
			if price > 0:
				if not on_surface:
					location = "Choose a spot, then Buy & place"
					if _aim_locked: location = "Spot selected  ·  Buy & place to keep it"
					elif dev == "kb": location = "Click a spot, then Buy & place"
				else:
					if _aim_locked: location += "  ·  Pinned, Buy & place"
					elif dev == "kb": location += "  ·  Click to pin, then Buy & place"
					elif dev == "touch": location += "  ·  Tap to pin, then Buy & place"
				var shortfall := price - _last_balance
				if shortfall > 0:
					location = "Preview only  ·  Need %d more bucks" % shortfall
					blocked = true
			elif dev == "touch" and on_surface and _last_touch == home.cursor:
				location += "  ·  Tap again or Place"
			if not info.ok:
				location = str(info.reason)
				blocked = true
			line = "%s  ·  %s" % [info.held, location]
	if _flash > 0. and not blocked: line = _flash_text
	status_l.text = line
	status_l.add_theme_color_override("font_color", Color("ffac91") if blocked else P.GOLD)
	hint.text = {
		"pad": "D-pad to browse  ·  R stick to look  ·  Triggers to zoom" if mode == BROWSE else "D-pad to move  ·  R stick to look  ·  Hold R3 to pan",
		"touch": "Drag to look  ·  Pinch to zoom",
		"kb": "Drag to look  ·  Scroll to zoom  ·  Shift-drag to pan"
	}[dev]
	_build_legend()
	bar.get_child(0).disabled = blocked
	guide.queue_redraw()

# The projected footprint stays legible on a rug, under furniture, and at
# every zoom level. A cross and a front arrow keep color optional.
func _draw_guide():
	if not is_instance_valid(home) or home.placing != self or not is_instance_valid(home.place_cam): return
	if mode == BROWSE and not _hover_room and _card().kind != "room": return
	var carrying := mode == HOLD
	var rec: Dictionary = home.candidate() if carrying else home.hovered()
	var ok := not carrying or _fits_here
	var tint := Color("77ecc1") if carrying else P.GOLD
	if not ok: tint = Color("ff8669")
	var size := Vector2.ONE * ROOM.CELL
	var xf: Transform3D
	var wall := false
	if not rec.is_empty():
		var it: Dictionary = home.items[rec.id]
		xf = home.rec_xf(rec)
		wall = int(rec.wall) >= 0
		size = Vector2(float(it.w), float(it.d)) * ROOM.CELL
		if wall: size.y = maxf(.38, it.h)
	elif mode == ARRANGE:
		xf = home._hl.transform
		wall = int(home.cursor.wall) >= 0
	else: return
	var outline := PackedVector2Array()
	for v in [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]:
		var p: Vector2 = v * size * .5
		var offset := Vector3(p.x, p.y, .05) if wall else Vector3(p.x, .04, p.y)
		var at := home.room.to_global(xf * offset) as Vector3
		if home.place_cam.is_position_behind(at): return
		outline.append(home.place_cam.unproject_position(at))
	outline.append(outline[0])
	var ink := Color(P.INK, .85)
	guide.draw_polyline(outline, ink, 4.5*dp, true)
	guide.draw_polyline(outline, tint, 2.4*dp, true)
	if not ok:
		var at := (outline[0] + outline[2]) * .5
		guide.draw_circle(at, 11*dp, P.WALNUT, true, -1, true)
		for sign in [-1., 1.]:
			var d := Vector2(sign, 1) * 5 * dp
			guide.draw_line(at - d, at + d, tint, 3*dp, true)
	elif carrying and not wall:
		var to := (outline[2] + outline[3]) * .5
		var ahead := (to - (outline[0] + outline[1]) * .5).normalized() * dp
		var side_step := ahead.orthogonal() * 7.
		var tip := PackedVector2Array([to + side_step, to + ahead*10., to - side_step])
		guide.draw_colored_polygon(tip, tint)
		guide.draw_polyline(tip, ink, dp, true)

func _step_dir(direction: String):
	_held_dir = direction
	_rep = .36
	_press(direction.trim_prefix("ui_"))

# UI actions aggregate every controller, even if a guest event was handled.
# Read the host's physical controls for repeat, orbit, zoom and pan.
func _poll_pad(dt: float):
	var host := int(Engine.get_meta("coop_host_device", -1))
	if host < 0:
		if not Engine.get_meta("coop_pads", []).is_empty():
			_held_dir = ""
			return
		host = _solo_pad
	var held := ""
	for button in DPAD:
		if Input.is_joy_button_pressed(host, button): held = DPAD[button]
	var stick := Vector2(Input.get_joy_axis(host, JOY_AXIS_LEFT_X), Input.get_joy_axis(host, JOY_AXIS_LEFT_Y))
	if held == "" and stick.length() > 0.5:
		held = ("ui_right" if stick.x > 0.0 else "ui_left") if absf(stick.x) > absf(stick.y) else ("ui_down" if stick.y > 0.0 else "ui_up")
	var pan := Input.is_joy_button_pressed(host, JOY_BUTTON_RIGHT_STICK)
	if pan: held = ""
	if held == "":
		_held_dir = ""
	elif held != _held_dir:
		_step_dir(held)
	else:
		_rep -= dt
		if _rep <= 0.0:
			_rep = 0.13
			_press(held.trim_prefix("ui_"))
	var look := Vector2(Input.get_joy_axis(host, JOY_AXIS_RIGHT_X), Input.get_joy_axis(host, JOY_AXIS_RIGHT_Y))
	if look.length() > 0.15: home.orbit_view(look * dt * 150.0)
	var zoom := Input.get_joy_axis(host, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(host, JOY_AXIS_TRIGGER_RIGHT)
	if absf(zoom) > 0.12: home.zoom_view(zoom * dt)
	if pan and stick.length() > .15: home.pan_view(stick * dt * 300.)

func _process(dt: float):
	if not is_instance_valid(home) or home.placing != self: return
	var expired := _flash > 0. and _flash <= dt
	_flash = maxf(0.0, _flash - dt)
	_poll_pad(dt)
	# focus never gets lost: a drawer row always holds it while this is the screen
	var cui := get_node_or_null("/root/ControllerUI")
	if cui == null or cui.screen() == self:
		var owner := get_viewport().gui_get_focus_owner()
		if owner == null or not owner.is_visible_in_tree() or not list.is_ancestor_of(owner) or owner.is_queued_for_deletion(): _focus_sel()
	# Mouse and pad actions refresh directly. Only time, device changes
	# and new gifts can affect the drawer while the player is idle.
	if _pressing_ui and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _pressing_ui = false
	if not _pressing_ui and (expired or _toolbar_device != PROMPTS.device() or _last_balance != home.available_bucks() or _last_count != home.state().placed.size()):
		_refresh()
	elif _guide_pose != home.place_cam.transform:
		_guide_pose = home.place_cam.transform
		guide.queue_redraw()

# --- input --------------------------------------------------------------------------------------------------------------
func _over_ui(p: Vector2) -> bool:
	return side.get_global_rect().has_point(p) or foot.get_global_rect().has_point(p) or camera_bar.get_global_rect().has_point(p)

func _handled():
	get_viewport().set_input_as_handled()

static func command(e: InputEvent) -> String:
	if e is InputEventJoypadButton:
		return PAD.get(e.button_index, DPAD.get(e.button_index, ""))
	if e is InputEventAction:
		# Explicit actions from a virtual control are already resolved.
		return str(e.action) if e.action in DIRS else ACTIONS.get(e.action, "")
	if not e is InputEventKey: return ""
	var key: Key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	if e.ctrl_pressed or e.meta_pressed:
		if key == KEY_Z: return "redo" if e.shift_pressed else "undo"
		if key == KEY_Y: return "redo"
		return ""
	match key:
		KEY_U: return "undo"
		KEY_I: return "redo"
		KEY_C: return "section"
		KEY_W, KEY_UP: return "up"
		KEY_S, KEY_DOWN: return "down"
		KEY_A, KEY_LEFT: return "left"
		KEY_D, KEY_RIGHT: return "right"
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F: return "a"
		KEY_ESCAPE, KEY_BACKSPACE: return "b"
		KEY_DELETE: return "store"
		KEY_G: return "find"
		KEY_TAB: return "move"
		KEY_R: return "rotate"
		KEY_Q: return "lb"
		KEY_E: return "rb"
		KEY_K: return "start"
		KEY_Z: return "turn-"
		KEY_X: return "turn+"
		KEY_HOME: return "reset"
	return ""

# A replacement Start belongs to co-op. Consume even a rejected event here
# so guest Back cannot reach the shared lifestyle panel during a session.
static func guest_input(main: Node, e: InputEvent) -> bool:
	if not (e is InputEventJoypadButton or e is InputEventJoypadMotion) or e.device < 0: return false
	var host := int(Engine.get_meta("coop_host_device", -1))
	if e.device == host or (host < 0 and Engine.get_meta("coop_pads", []).is_empty()): return false
	var coop = main.get("coop")
	if coop: coop.handle_join_input(e)
	return true

func _input(e: InputEvent):
	if not is_instance_valid(home) or home.placing != self: return
	if guest_input(home.main, e):
		_handled()
		return
	if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and e.device >= 0: _solo_pad = e.device
	PROMPTS.note_event(e)
	# Click/tap places; dragging orbits. Middle/Shift-drag pans; wheel/pinch zooms.
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		# Switching from a pad to the mouse changes the button glyphs.
		# Keep the pressed button alive until its release is delivered.
		if e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
			_pressing_ui = e.pressed and _over_ui(e.position)
		if _over_ui(e.position) and home.view_controls._drag == 0 and home.view_controls._touches.is_empty():
			if _hover_room:
				_hover_room = false
				if not _pressing_ui: _refresh()
			return
		if home.view_controls.input(e, get_viewport().get_visible_rect().size.y):
			if home.view_controls.tapped:
				if home.view_controls.tap_button == MOUSE_BUTTON_LEFT:
					_room_tap(e.position, e is InputEventScreenTouch)
				elif home.view_controls.tap_button == MOUSE_BUTTON_RIGHT:
					if mode == HOLD or (mode == ARRANGE and home.cursor_from_screen(e.position)): _press("rotate")
			if e is InputEventScreenDrag or e is InputEventMouseButton: _schedule_layout()
			_refresh()
			_handled()
			return
		if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
			# In Move things, crossing another piece or bare floor on the
			# way to Put away must not change the deliberate selection.
			if mode == ARRANGE or (mode == HOLD and _aim_locked): return
			_hover_room = home.cursor_from_screen(e.position)
			if _hover_room and mode != BROWSE: _flash = 0.
			_refresh()
		return
	var b := command(e)
	if b == "":
		if e is InputEventJoypadButton or e is InputEventJoypadMotion: _handled()
		return
	if e.is_pressed() and (not e.is_echo() or ("ui_" + b) in DIRS):
		if b == "reset": home.reset_view()
		elif b in DIRS: _step_dir(b)
		else: _press(b)
	if b in ["b", "start"]: _swallow_pause()
	for action in ["jump", "use", "interact", "cycle_mode", "photo", "map", "pause", "read_book", "bell", "gear", "jet_down", "dive", "hammock", "quest_log", "toggle_view"]:
		if e.is_action(action): Input.action_release(action)
	_handled()

func _room_tap(pos: Vector2, touch: bool):
	if not home.cursor_from_screen(pos): return
	if mode == HOLD:
		# Only the button or a deliberate A / Enter can spend Rabbit Bucks.
		# A tap first aims the preview, even if it was already on that tile.
		if home.sample_price() > 0:
			# Crossing the scene to press Buy must leave the clicked spot in place.
			_aim_locked = true
			_flash = 0.
			return
		if touch and _last_touch != home.cursor:
			_last_touch = home.cursor.duplicate()
			return
		_press("a")
	elif not home.hovered().is_empty():
		_enter_room()
		_press("a")
	elif mode == ARRANGE: _say("Choose a piece or use Next piece.")

func _swallow_pause():
	if is_instance_valid(home) and home.main: home.main._pause_escape_frame = Engine.get_process_frames()
	Input.action_release("pause")
