extends PanelContainer
# b36 HOME: the Cottage Catalog, a stand by the cottage door (docs/CHECKPOINT-b36-home.md). lifestyle.panel while open
# ControllerUI handles focus, B / Esc closes, and LB / RB switches tabs. The store uses the same inventory and checkout as Reedy Rides.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const MENUS = preload("res://ui/menus.gd")
const CARD = preload("res://home/decor_card.gd")
const EDITOR = preload("res://home/placement.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
var home: Node
var back_to_decorating := false
var shop_bar: HBoxContainer
var shop_label: Label
var shop_category := 0
var shop_cats: Array = []
var report: VBoxContainer
var _bought := ""
var _paid := 0
var _last_tab := ""
var sender: TextureRect
var byline: Label
var gift_row: BoxContainer
var enclosed: PanelContainer             # what came with the letter, under the list, so that the whole letter has its page
var stationery: PanelContainer
var tab := "Storage"
var sel := ""
# Local measurements stay in the original theme units. The effective dp
# also includes any change in display scale since the catalog opened.
var _unit := 1.0
var dp: float:
	get: return _unit * scale.x
var tabs_row: HBoxContainer
var list: VBoxContainer
var scroll: ScrollContainer
var detail_scroll: ScrollContainer
var body: BoxContainer
var outer: VBoxContainer
var left: VBoxContainer
var preview_box: SubViewportContainer
var title_l: Label
var _detail_id := ""
var _layout_pending := false
var _layout_style := ""
var detail: VBoxContainer
var name_l: Label
var desc_l: Label
var price_l: Label
var place_b: Button
var try_b: Button
var decorate_b: Button
var close: Button
var right: VBoxContainer
var actions: VBoxContainer
var purchase_row: HBoxContainer
var room_actions: HBoxContainer
var room_status: Label
var _room_note := ""
var top: HBoxContainer
var rule: ColorRect
var bucks_l: Label
var hint_l: Label
var viewport: SubViewport
var cam: Camera3D
var model: Node3D
var preview_controls: RefCounted
var _preview := {}

func _fit_preview():
	if preview_controls and is_instance_valid(_preview.get("model")) and _preview.model==model:
		preview_controls.frame_piece(cam,_preview,preview_box)

const TABS := ["Storage", "Mail", "Room", "Rating", "Shop"]   # b40: Mail (letters from the cast)

static func _scale(view: Viewport) -> float:
	return SCROLL.dp(view) if preload("res://ui/touch_controls.gd").wanted() else 1.0

# Populate the icon cache over the existing dark frames of the first visit.
# Building a hidden panel would open the newest letter and grant its gift.
static func warm_icons(view: Viewport):
	var scale := _scale(view)
	var tree := view.get_tree()
	ART.ICONS.texture("cottage",roundi(32*scale),P.HONEY,P.PAPER)
	await tree.process_frame
	ART.ICONS.texture("back",roundi(18*scale),P.HONEY)
	await tree.process_frame
	ART.ICONS.texture("postcard",roundi(24*scale),P.HONEY,P.PAPER)

func _ready():
	name = "CottageCatalog"
	_unit = _scale(get_viewport())
	theme = home.main.menus.touch_theme(_unit)
	add_theme_stylebox_override("panel", P.cover(_unit,17.,22))
	outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10 * _unit)
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var t := Label.new()
	title_l = t
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.text = "Cottage Catalog"
	t.theme_type_variation = "Heading"
	t.add_theme_font_size_override("font_size", int(26 * _unit))
	var crest := TextureRect.new()
	crest.texture = ART.ICONS.texture("cottage",roundi(32*_unit),P.HONEY,P.PAPER)
	crest.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(crest)
	head.add_theme_constant_override("separation",roundi(11*_unit))
	ART.type(t,ART.heading(),roundi(26*_unit),P.PAPER)
	head.add_child(t)
	bucks_l = Label.new()
	bucks_l.size_flags_horizontal = Control.SIZE_SHRINK_END
	bucks_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ART.type(bucks_l,ART.bold(),roundi(17*_unit),P.HONEY)
	head.add_child(bucks_l)
	decorate_b = Button.new()
	decorate_b.text = "Decorate"
	decorate_b.custom_minimum_size.y = 44 * _unit
	P.primary_button(decorate_b, _unit)
	decorate_b.add_theme_font_size_override("font_size", roundi(17*_unit))
	decorate_b.visible = home.inside and not back_to_decorating
	decorate_b.pressed.connect(func(): home.begin_placement())
	head.add_child(decorate_b)
	close = Button.new()
	close.name = "Close"
	close.text = "Decorate" if back_to_decorating else "Back"
	close.theme_type_variation = "ChipButton"
	close.icon = ART.ICONS.texture("back",roundi(18*_unit),P.HONEY)
	close.accessibility_name = "Return to decorating" if back_to_decorating else "Close cottage catalog"
	close.custom_minimum_size = Vector2(96 * _unit, 44 * _unit)
	close.pressed.connect(_back)
	if back_to_decorating: set_meta("on_back", _back)
	head.add_child(close)
	tabs_row = HBoxContainer.new()
	tabs_row.set_meta("pad_tabs", true)
	var tab_scroll = SCROLL.new()
	tab_scroll.set_horizontal(true)
	tab_scroll.follow_focus = true
	tabs_row.add_theme_constant_override("separation",roundi(7*_unit))
	outer.add_child(tab_scroll)
	tab_scroll.add_child(tabs_row)
	tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := ButtonGroup.new()
	for k in TABS:
		var b := Button.new()
		b.text = {"Storage":"Stored", "Room":"Colors"}.get(k, k)
		b.set_meta("catalog_tab", k)
		b.toggle_mode = true
		b.button_group = g
		b.theme_type_variation = "ChipButton"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44 * _unit
		b.pressed.connect(func(): tab = k; sel = ""; refresh())
		tabs_row.add_child(b)
	body = BoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14 * _unit)
	outer.add_child(body)
	left = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = .86
	body.add_child(left)
	room_actions = HBoxContainer.new()
	room_actions.add_theme_constant_override("separation", roundi(7 * _unit))
	left.add_child(room_actions)
	if home.inside and home.has_method("begin_placement"):
		var colors := Button.new()
		colors.text = "Try colors in your room"
		colors.custom_minimum_size.y = 44 * _unit
		colors.size_flags_horizontal = SIZE_EXPAND_FILL
		colors.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		P.primary_button(colors, _unit)
		colors.add_theme_font_size_override("font_size", roundi(17*_unit))
		colors.pressed.connect(func():
			if not back_to_decorating or home.decor_shelf not in [EDITOR.PAIRS, EDITOR.WALLS, EDITOR.FLOORS]:
				home.decor_shelf = EDITOR.PAIRS
				home.decor_card = ""
			home.begin_placement())
		room_actions.add_child(colors)
		for forward in [false, true]:
			var action := Button.new()
			action.text = "Redo" if forward else "Undo"
			action.theme_type_variation = "ChipButton"
			action.custom_minimum_size.y = 44 * _unit
			action.pressed.connect(_history.bind(forward))
			room_actions.add_child(action)
	room_status = Label.new()
	room_status.name = "RoomStatus"
	room_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(room_status, ART.bold(), roundi(15 * _unit), P.GOLD)
	room_status.visible = false
	left.add_child(room_status)
	shop_bar = HBoxContainer.new()
	shop_bar.name = "Shelf"
	shop_bar.add_theme_constant_override("separation",roundi(6*_unit))
	left.add_child(shop_bar)
	shop_label = Label.new()
	shop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(shop_label,ART.heading(),roundi(21*_unit),P.GOLD)
	for step in [-1,1]:
		var arrow := P.arrow(step,"Previous collection" if step<0 else "Next collection",_unit)
		arrow.pressed.connect(func(): _step_shelf(step))
		shop_bar.add_child(arrow)
		if step < 0: shop_bar.add_child(shop_label)
	scroll = SCROLL.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	if preload("res://ui/touch_controls.gd").wanted(): scroll.show_position(_unit)
	else: CARD.style_scroller(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6 * _unit)
	scroll.add_child(list)
	list.resized.connect(_queue_reveal)
	scroll.resized.connect(_queue_reveal)
	enclosed = PanelContainer.new()
	enclosed.name = "Enclosed"
	enclosed.add_theme_stylebox_override("panel",MENUS._box(P.PAPER,P.OAT,2,15,roundi(10*_unit),roundi(10*_unit)))
	left.add_child(enclosed)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 8 * _unit)
	detail_scroll = SCROLL.new()
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	if preload("res://ui/touch_controls.gd").wanted(): detail_scroll.show_position(_unit)
	else: CARD.style_scroller(detail_scroll)
	right = VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", roundi(6*_unit))
	body.add_child(right)
	right.add_child(detail_scroll)
	stationery = PanelContainer.new()
	stationery.name = "LetterPaper"
	stationery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stationery.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stationery.add_theme_stylebox_override("panel",MENUS._box(P.PAPER,P.OAT,2,15,roundi(19*_unit),roundi(16*_unit)))
	detail_scroll.add_child(stationery)
	stationery.add_child(detail)
	report = VBoxContainer.new()
	report.name = "CozyPoints"
	report.add_theme_constant_override("separation",roundi(9*_unit))
	report.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stationery.add_child(report)
	top = HBoxContainer.new()
	top.add_theme_constant_override("separation",roundi(12*_unit))
	detail.add_child(top)
	sender = TextureRect.new()
	sender.name = "Sender"
	sender.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sender.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sender.custom_minimum_size = Vector2(55,55)*_unit
	sender.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sender)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_theme_constant_override("separation",0)
	top.add_child(heading)
	byline = Label.new()
	ART.type(byline,ART.bold(),roundi(16*_unit),P.EDGE)
	byline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(byline)
	rule = ColorRect.new()
	rule.color = P.OAT
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	rule.custom_minimum_size.y = 2
	detail.add_child(rule)
	gift_row = BoxContainer.new()
	gift_row.add_theme_constant_override("separation",roundi(12*_unit))
	var pv := SubViewportContainer.new()
	preview_box = pv
	pv.resized.connect(_fit_preview)
	pv.mouse_filter = Control.MOUSE_FILTER_STOP
	pv.gui_input.connect(func(event):
		if preview_controls and preview_controls.input(event, pv.size.y): pv.accept_event())
	pv.stretch = true
	pv.custom_minimum_size = Vector2(300, 200) * _unit
	gift_row.add_child(pv)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	pv.add_child(viewport)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = P.PAPER
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("fff4e0")
	we.environment.ambient_light_energy = 0.56
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.light_color = Color("fff2df")
	sun.light_energy = 1.28
	viewport.add_child(sun)
	cam = Camera3D.new()
	viewport.add_child(cam)
	name_l = Label.new()
	ART.type(name_l,ART.heading(),roundi(24*_unit),P.WALNUT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(name_l)
	desc_l = Label.new()
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(desc_l,ART.body(),roundi(18*_unit),P.LEATHER)
	desc_l.add_theme_constant_override("line_spacing",roundi(2*_unit))
	desc_l.add_theme_constant_override("paragraph_spacing",roundi(7*_unit))
	detail.add_child(desc_l)
	detail.add_child(gift_row)
	actions = VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation",roundi(7*_unit))
	gift_row.add_child(actions)
	price_l = Label.new()
	price_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(price_l,ART.bold(),roundi(16*_unit),P.MOSS)
	actions.add_child(price_l)
	place_b = Button.new()
	place_b.custom_minimum_size.y = 48 * _unit
	place_b.pressed.connect(_place)
	P.primary_button(place_b,_unit)
	place_b.add_theme_font_size_override("font_size",roundi(18*_unit))
	place_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	purchase_row = HBoxContainer.new()
	purchase_row.add_theme_constant_override("separation", roundi(7*_unit))
	actions.add_child(purchase_row)
	try_b = Button.new()
	try_b.text = "Try in room"
	try_b.custom_minimum_size.y = 48 * _unit
	try_b.size_flags_horizontal = SIZE_EXPAND_FILL
	try_b.size_flags_stretch_ratio = .72
	try_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	try_b.pressed.connect(_try_or_return)
	purchase_row.add_child(try_b)
	place_b.size_flags_horizontal = SIZE_EXPAND_FILL
	purchase_row.add_child(place_b)
	hint_l = Label.new()
	hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_l.add_theme_font_size_override("font_size", int(14 * _unit))
	ART.type(hint_l,ART.body(),roundi(15*_unit),P.OAT)
	outer.add_child(hint_l)
	get_viewport().size_changed.connect(_layout)
	minimum_size_changed.connect(_queue_layout)
	desc_l.minimum_size_changed.connect(_queue_layout)
	_layout()
	refresh()
	ControllerUI.focus_screen(self)
	var first := page_focus()
	if first: first.grab_focus.call_deferred()

func page_focus() -> Control:
	var first: Control
	for b in list.get_children():
		if not b is Button or b.disabled: continue
		if not first: first = b
		if b.get_meta("catalog_row", "") == sel: return b
	return first

func _back():
	if home.main.lifestyle.panel != self: return
	if back_to_decorating and home.inside: home.begin_placement()
	else: home.main.lifestyle.close_panel()

# Containers may briefly grow while wrapped text is measured at its old width.
# Reapply viewport bounds once that content/minimum-size cascade has settled.
func _queue_layout():
	if _layout_pending: return
	_layout_pending = true
	_apply_queued_layout.call_deferred()

func _apply_queued_layout():
	_layout_pending = false
	if is_inside_tree(): _layout()

func _layout():
	# Keep existing focus, letters, orders and previews alive on rotation.
	# Layout runs in the units in which the controls were created.
	var factor := _scale(get_viewport()) / _unit
	SCROLL.scale_sheet(self, factor)
	var safe := preload("res://ui/hud.gd").safe_insets(get_viewport())
	var start := Vector2(safe[0], safe[1])
	var view := (get_viewport().get_visible_rect().size - start - Vector2(safe[2], safe[3])) / factor
	var stock := tab in ["Storage", "Shop"]
	var narrow := view.x < (820 if tab == "Mail" else 530) * _unit
	var short := stock and not narrow and view.y < 510*_unit
	var tight := stock and narrow and view.y < 520 * _unit
	body.vertical = narrow
	outer.add_theme_constant_override("separation", roundi((6 if tight else 10) * _unit))
	body.add_theme_constant_override("separation", roundi((7 if tight else 14) * _unit))
	left.custom_minimum_size.x = CARD.SHOP_ROW_WIDTH * _unit if short else 0.
	left.size_flags_stretch_ratio = .4 if narrow else (.56 if tab == "Mail" else .80)
	right.size_flags_stretch_ratio = .6 if narrow else 1.
	right.visible = detail.visible or report.visible
	scroll.custom_minimum_size.y = (58 if tight else 96) * _unit if narrow else 0.
	detail_scroll.custom_minimum_size.y = 74 * _unit if tight and detail.visible else 0.
	gift_row.vertical = (tab != "Mail" and not short and not tight) or (not tight and view.x < 530*_unit)
	var place: Container = enclosed if tab == "Mail" and not narrow else detail
	if gift_row.get_parent() != place: gift_row.reparent(place, false)
	# Checkout stays in reach while the description scrolls. A letter's
	# gift belongs with its envelope, where the reader can see both.
	var dock: Container = right if stock else gift_row
	if actions.get_parent() != dock: actions.reparent(dock, false)
	var copy: Container = gift_row if short or tight else detail
	if desc_l.get_parent() != copy:
		desc_l.reparent(copy, false)
		if copy == detail: detail.move_child(desc_l, 2)
	desc_l.size_flags_horizontal = SIZE_EXPAND_FILL
	desc_l.size_flags_vertical = SIZE_SHRINK_BEGIN if short or tight else SIZE_FILL
	detail.add_theme_constant_override("separation", roundi((4 if short or tight else 8) * _unit))
	actions.visible = detail.visible and (stock or tab == "Mail")
	try_b.visible = tab == "Shop" and (home.inside or _bought == sel)
	purchase_row.visible = try_b.visible or place_b.visible
	rule.visible = not short and not tight
	hint_l.visible = not short and not tight
	var was_bucks := bucks_l.visible
	bucks_l.visible = view.x > (490 if decorate_b.visible else 410) * _unit
	_balance(view.x < 680 * _unit)
	if was_bucks != bucks_l.visible and tab == "Shop" and home.items.has(sel): _checkout(home.items[sel])
	if tab == "Shop": byline.visible = view.y > 660*_unit
	title_l.text = "Catalog" if view.x < 460*_unit else "Cottage Catalog"
	var style := "short" if short or tight else ("stock" if stock else "letter")
	if _layout_style != style:
		_layout_style = style
		price_l.add_theme_color_override("font_color", P.GOLD if stock else P.MOSS)
		stationery.add_theme_stylebox_override("panel", MENUS._box(P.PAPER, P.OAT, 2, 15, roundi((10 if short or tight else 19)*_unit), roundi((7 if short or tight else 16)*_unit)))
	enclosed.visible = place == enclosed and preview_box.visible and detail.visible
	var height := clampf(view.y/_unit - 478., 116., 206.)
	var preview_size := Vector2(100,96) if tab=="Mail" else Vector2(0,126 if narrow else height)
	if tight: preview_size = Vector2(78, 66)
	elif short: preview_size = Vector2(96 if view.x < 660 * _unit else 112, 82)
	preview_box.custom_minimum_size = preview_size*_unit
	preview_box.size_flags_horizontal = SIZE_EXPAND_FILL if gift_row.vertical else SIZE_FILL
	preview_box.size_flags_vertical = SIZE_SHRINK_CENTER
	title_l.add_theme_font_size_override("font_size", int((21 if narrow else 26) * _unit))
	name_l.add_theme_font_size_override("font_size", roundi((19 if short or tight else 24) * _unit))
	desc_l.add_theme_font_size_override("font_size", roundi((15 if short or tight else 18) * _unit))
	var bounds := Vector2(minf(view.x - 24 * _unit, 1020 * _unit), minf(view.y - (16 if short or tight else 32) * _unit, (900 if narrow else 640) * _unit))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = bounds
	position = start + (view - bounds) * (factor * .5)

func _piece_row(item: Dictionary, tag: Dictionary):
	var id := str(item.id)
	var b := CARD.new()
	b.setup(home, scroll, _unit, {"name": item.name, "id": id}.merged(tag), id == sel)
	b.set_meta("catalog_row", id)
	b.pressed.connect(_select.bind(id))
	b.focus_entered.connect(func():
		if sel != id and tab in ["Shop", "Storage"]: _select(id, false))
	list.add_child(b)

func _row(text: String, f: Callable, pressed := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 46 * _unit
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", ART.bold())
	b.add_theme_font_size_override("font_size",roundi(17*_unit))
	b.add_theme_color_override("font_color",P.GOLD if pressed else P.PAPER)
	b.add_theme_stylebox_override("normal",MENUS._box(P.LEATHER,P.HONEY if pressed else P.EDGE,2 if pressed else 1,12,roundi(14*_unit),roundi(8*_unit)))
	b.pressed.connect(f)
	list.add_child(b)
	return b

func _clear(n: Node):
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

func refresh():
	if not is_instance_valid(home): return
	var owner := get_viewport().gui_get_focus_owner()
	var focus_id := str(owner.get_meta("catalog_row", "")) if owner and list.is_ancestor_of(owner) else ""
	var list_position := scroll.scroll_vertical
	# The catalog lists walls and floors separately. On a visit from a
	# color pair, show its wall. Keep focus on an Undo/Redo button in use.
	if back_to_decorating and tab == "Room":
		var room: Dictionary = home.state()
		sel = "floor:" + str(room.floor) if home.decor_shelf == EDITOR.FLOORS else "wall:" + str(room.wall)
		if not focus_id.is_empty(): focus_id = sel
	if _last_tab!=tab:
		var device := preload("res://ui/input_prompts.gd").device()
		var verb := "collection" if tab=="Shop" else "scroll"
		var exit_label := "return to decorating" if back_to_decorating else "close"
		match device:
			"pad": hint_l.text = "LB / RB tabs · LT / RT %s · A choose · B %s" % [verb, exit_label]
			"touch":
				hint_l.text = {
					"Shop": "Tap an item to see it up close",
					"Storage": "Tap a stored piece to place it",
					"Mail": "Tap a letter to read it",
					"Room": "Tap a wall paint or floor to apply it",
					"Rating": "Cozy pieces, lamps, and matching colors raise your rating",
				}.get(tab, "Tap a tab to browse")
			_: hint_l.text = "Q / E tabs · Z / X %s · Enter choose · Esc %s" % [verb, exit_label]
		list_position = 0
		_bought = ""
		_room_note = ""
		focus_id = sel   # empty on a new tab, the remembered piece when she comes back to its shelf
		detail_scroll.scroll_vertical = 0
		_last_tab = tab
	shop_bar.visible = tab=="Shop"
	room_actions.visible = tab == "Room" and room_actions.get_child_count() > 0
	if room_actions.visible:
		room_actions.get_child(1).disabled = home.decor_history.past.is_empty()
		room_actions.get_child(2).disabled = home.decor_history.future.is_empty()
	room_status.text = _room_note
	room_status.visible = room_actions.visible and not _room_note.is_empty()
	report.visible = tab=="Rating"
	for b in tabs_row.get_children(): b.set_pressed_no_signal(b.get_meta("catalog_tab") == tab)
	_balance()
	_clear(list)
	detail.visible = tab in ["Shop", "Storage", "Mail"]
	for b in tabs_row.get_children():
		if b.text.begins_with("Mail"): b.text = "Mail" + (" (%d)" % home.unread_n() if home.unread_n() > 0 else "")
	match tab:
		"Shop":
			_shelf()
		"Storage":
			var s: Array = home.storage()
			if s.is_empty():
				var l := Label.new()
				l.text = "Everything you own is on display. Visit the shop to find something new."
				ART.type(l,ART.body(),roundi(18*_unit),P.OAT)
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				list.add_child(l)
				detail.visible = false
				if home.has_method("store_items"):
					_row("Browse the shop", func():
						tab = "Shop"
						sel = ""
						refresh())
			for e in s:
				_piece_row(e, {"tag": "×%d" % int(e.n)})
			if sel == "" and not s.is_empty(): _select(str(s[0].id), false)
			elif sel != "": _detail()
		"Mail":
			var ls: Array = home.delivered()
			if ls.is_empty():
				_text("No letters yet. Friends write when there's news, so keep helping around town.")
				detail.visible = false
			for l in ls:
				var id := str(l.id)
				var unread: bool = not bool(home.mail()[id].get("read", false))
				_envelope(l,unread)
			if sel == "" and not ls.is_empty(): _select(str(ls[0].id), false)
			elif sel != "": _detail()
		"Room":
			var h: Dictionary = home.state()
			_heading("Walls")
			for w in home.data.walls:
				var id := str(w.id)
				var b := _row(("● " if id == str(h.wall) else "○ ") + str(w.name), _finish.bind(id, ""), id == str(h.wall))
				b.set_meta("catalog_row", "wall:" + id)
				b.add_theme_color_override("icon_normal_color", Color(w.color))
				_swatch(b, Color(w.color))
			_heading("Floor")
			for f in home.data.floors:
				var id := str(f.id)
				var b := _row(("● " if id == str(h.floor) else "○ ") + str(f.name), _finish.bind("", id), id == str(h.floor))
				b.set_meta("catalog_row", "floor:" + id)
				_swatch(b, Color(f.color))
		"Rating":
			_rating()
	detail_scroll.visible = detail.visible or report.visible
	home.catalog_tab = tab
	_queue_layout()
	_restore_list.call_deferred(focus_id, list_position)

func _finish(wall: String, floor_id: String):
	_room_note = ""
	home.set_colors(wall, floor_id)
	if back_to_decorating:
		home.decor_shelf = EDITOR.WALLS if wall != "" else EDITOR.FLOORS
		home.decor_card = "wall:" + wall if wall != "" else "floor:" + floor_id
	refresh()

func _history(forward: bool):
	var receipt: String = home.decor_history.step(home, forward)
	if receipt.is_empty(): return
	_room_note = receipt
	if back_to_decorating and home.decor_shelf in [EDITOR.PAIRS, EDITOR.WALLS, EDITOR.FLOORS]:
		var finish := EDITOR.applied_finish(home.decor_shelf, home.state())
		home.decor_shelf = finish.shelf
		home.decor_card = finish.key
	refresh()

func _bucks() -> int:
	return int(home.available_bucks()) if home.has_method("available_bucks") else int(home.st().get("bucks", 0))

func _balance(compact := false):
	var free: bool = home.main.has_method("free_play") and home.main.free_play()
	var suffix := "bucks" if compact else "Rabbit Bucks"
	bucks_l.text = "Free Play" if free else "%d %s" % [_bucks(), suffix]

func _step_shelf(direction: int):
	if shop_cats.is_empty(): return
	shop_category = posmod(shop_category+direction,shop_cats.size())
	sel = ""
	_bought = ""
	scroll.scroll_vertical = 0
	refresh()
	if list.get_child_count()>0: list.get_child(0).grab_focus()

func _shelf():
	var stock: Array = home.store_items()
	shop_cats.clear()
	for item in stock:
		if not item.cat in shop_cats: shop_cats.append(item.cat)
	if shop_cats.is_empty():
		_text("Nothing for sale today.")
		detail.visible = false
		return
	shop_category = posmod(shop_category,shop_cats.size())
	var category: String = shop_cats[shop_category]
	shop_label.text = category
	var first := ""
	var found := false
	for item in stock:
		if item.cat!=category: continue
		var id := str(item.id)
		if first=="": first = id
		found = found or sel==id
		_piece_row(item, {} if home.main.free_play() else {"price": int(item.price)})
	_select(sel if found else first,false)

func _purchase():
	if _bought==sel:
		# A second press opens the newly acquired piece, never a second sale.
		if home.inside:
			home.main.lifestyle.close_panel()
			home.begin_placement(sel)
		else:
			tab = "Storage"
			refresh()
		return
	var failure: String = home.buy(sel)
	if not failure.is_empty():
		price_l.text = failure
		return
	_bought = sel
	_paid = 0 if home.main.free_play() else int(home.items[sel].price)
	_balance()
	_checkout(home.items[sel])

func _try_or_return():
	if _bought != sel:
		home.begin_placement(sel, true)
		return
	# Only the most recent order on this page can be returned, while
	# it is still in storage. Never offer to sell a gift or a placed piece.
	if home.stored_n(sel) == 0: return
	home.adjust_order(sel, _paid, false)
	home.commit("Order undone.")
	_bought = ""
	_balance()
	_checkout(home.items[sel])
	price_l.text = "Order undone" + ("  ·  +%d bucks" % _paid if _paid > 0 else "")
	if not try_b.visible: place_b.grab_focus()

func _checkout(it: Dictionary):
	var free: bool = home.main.free_play()
	var price := int(it.price)
	var owned := int(home.owned_n(sel))
	var stored := int(home.stored_n(sel))
	price_l.text = "%d cozy points  ·  %d owned" % [int(it.get("cozy",0)),owned]
	if stored > 0: price_l.text += " (%d stored)" % stored
	if not bucks_l.visible and not free: price_l.text += "  ·  Have %d bucks" % _bucks()
	byline.text = "Reedy Rides  ·  "+str(it.cat)
	try_b.text = "Undo order" if _bought == sel else "Try in room"
	try_b.visible = home.inside or _bought == sel
	place_b.show()
	place_b.disabled = false
	if _bought==sel:
		price_l.text = "Delivered to storage  ·  %d owned" % owned
		if not bucks_l.visible and not free: price_l.text += "  ·  %d bucks left" % _bucks()
		place_b.text = "Place it now" if home.inside else "See in storage"
	elif free:
		place_b.text = "Add to storage"
	elif price>_bucks():
		place_b.disabled = true
		place_b.text = "Need %d more Rabbit Bucks" % (price-_bucks())
	else:
		place_b.text = "Buy for %d bucks" % price

func _rating():
	_clear(report)
	var r: Dictionary = home.rating()
	var state: Dictionary = home.state()
	_heading(str(r.tier_name))
	var points := Label.new()
	ART.type(points,ART.bold(),roundi(19*_unit),P.PAPER)
	points.text = "%d cozy points" % int(r.score)
	list.add_child(points)
	var bar := ProgressBar.new()
	bar.max_value = maxf(1.,float(r.next.get("score",r.score)))
	bar.value = r.score
	bar.show_percentage = false
	bar.custom_minimum_size.y = 13*_unit
	bar.add_theme_stylebox_override("background",MENUS._box(P.LEATHER,P.EDGE,1,8))
	bar.add_theme_stylebox_override("fill",MENUS._box(P.HONEY,P.GOLD,1,8))
	list.add_child(bar)
	if not r.next.is_empty():
		_text("%d more to reach %s" % [int(r.next.score)-int(r.score),r.next.name])
	else:
		_text("You’ve earned every cottage reward.")
	for tr in home.data.rating.tiers:
		var got: bool = str(tr.name) in state.tiers
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",roundi(9*_unit))
		var emblem := TextureRect.new()
		emblem.texture = preload("res://ui/icons.gd").texture("check" if got else "leaf",roundi(24*_unit),P.GOLD if got else P.OAT)
		emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(emblem)
		var name_tag := Label.new()
		ART.type(name_tag,ART.bold(),roundi(17*_unit),P.PAPER if got else P.OAT)
		name_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_tag.text = "%s  ·  %d" % [tr.name,int(tr.score)]
		row.add_child(name_tag)
		var reward := Label.new()
		ART.type(reward,ART.bold(),roundi(16*_unit),P.HONEY)
		reward.text = "Earned" if got else "+%d bucks" % int(tr.bucks)
		row.add_child(reward)
		list.add_child(row)
	_report_line("Your room",true)
	for key in ["pieces","variety","greenville","lights","colours"]:
		var row := HBoxContainer.new()
		var text := Label.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ART.type(text,ART.body(),roundi(18*_unit),P.LEATHER)
		text.text = {"pieces":"Furniture & decor","lights":"Lighting","greenville":"Local keepsakes","colours":"Color pairing"}.get(key,key.capitalize())
		row.add_child(text)
		var score := Label.new()
		ART.type(score,ART.bold(),roundi(18*_unit),P.MOSS)
		score.text = "+%d" % int(r.parts[key])
		row.add_child(score)
		report.add_child(row)
	if not r.tips.is_empty():
		_report_line("Try this",true)
		_report_line(r.tips[0],false)
	elif r.next.is_empty():
		_report_line("Welcome home, Greenville Gem.",true)

func _report_line(copy: String, heading: bool):
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(line,ART.heading() if heading else ART.body(),roundi((21 if heading else 18)*_unit),P.WALNUT)
	line.text = copy
	report.add_child(line)

func _tracks_selection() -> bool:
	return tab in ["Storage", "Shop"] or (back_to_decorating and tab == "Room")

func _queue_reveal():
	# A preview and a long item name can change the available list height
	# after the first focus event, especially on a short phone screen.
	if not is_inside_tree() or not _tracks_selection(): return
	if not get_tree().process_frame.is_connected(_reveal_focus):
		get_tree().process_frame.connect(_reveal_focus, CONNECT_ONE_SHOT)

func _reveal_focus():
	if not is_inside_tree() or not _tracks_selection(): return
	var row := get_viewport().gui_get_focus_owner()
	if tab == "Room" and (not row or row.get_parent() != list): row = page_focus()
	if row and row.get_parent() == list:
		CARD.reveal(scroll, row)
		var idx := row.get_index()
		if tab == "Room" and idx > 0 and list.get_child(idx - 1) is Label:
			var heading: Control = list.get_child(idx - 1)
			if heading.position.y < scroll.scroll_vertical and row.get_rect().end.y - heading.position.y <= scroll.size.y:
				scroll.scroll_vertical = floori(heading.position.y)

func _restore_list(focus_id: String, position_y: int):
	if not is_inside_tree(): return
	for row in list.get_children():
		if focus_id != "" and str(row.get_meta("catalog_row", "")) == focus_id:
			var followed := scroll.follow_focus
			scroll.follow_focus = false
			row.grab_focus()
			scroll.follow_focus = followed
			scroll.scroll_vertical = position_y
			if _tracks_selection():
				_queue_reveal()
				return
			return
	scroll.scroll_vertical = position_y

func _heading(t: String):
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(l,ART.heading(),roundi(22*_unit),P.GOLD)
	list.add_child(l)

func _text(t: String):
	var l := Label.new()
	ART.type(l,ART.body(),roundi(18*_unit),P.OAT)
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(l)

func _swatch(b: Button, c: Color):
	var r := ColorRect.new()
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(34, 22) * _unit
	r.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	r.position = Vector2(-44 * _unit, -11 * _unit)
	b.add_child(r)
	r.anchor_left = 1.0
	r.anchor_right = 1.0
	r.anchor_top = 0.5
	r.anchor_bottom = 0.5
	r.offset_left = -46 * _unit
	r.offset_right = -12 * _unit
	r.offset_top = -11 * _unit
	r.offset_bottom = 11 * _unit

func _portrait(info: Dictionary) -> Texture2D:
	var path := "res://sunday/portraits/%s.png" % str(info.get("from",""))
	if ResourceLoader.exists(path): return load(path)
	return ART.ICONS.texture("postcard",roundi(40*_unit),P.EDGE,P.HONEY)

func _envelope(info: Dictionary, unread: bool):
	var id := str(info.id)
	var b := _row("",_select.bind(id))
	b.set_meta("catalog_row",id)
	b.custom_minimum_size.y = roundi(63*_unit)
	b.accessibility_name = "%s, %s" % [info.from_name,info.title]
	b.tooltip_text = b.accessibility_name
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10*_unit
	row.offset_right = -10*_unit
	row.add_theme_constant_override("separation",roundi(10*_unit))
	var face := TextureRect.new()
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.texture = _portrait(info)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size.x = 46*_unit
	row.add_child(face)
	var copy := VBoxContainer.new()
	copy.mouse_filter = MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.add_theme_constant_override("separation",0)
	row.add_child(copy)
	for first in [true,false]:
		var l := Label.new()
		l.name = "Author" if first else "Subject"
		l.text = str(info.from_name if first else info.title)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ART.type(l, ART.bold() if first else ART.body(), roundi((18 if first else 16)*_unit), P.PAPER)
		copy.add_child(l)
	var mark := TextureRect.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.name = "Unread"
	mark.texture = ART.ICONS.texture("postcard",roundi(24*_unit),P.HONEY,P.PAPER)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.visible = unread
	row.add_child(mark)
	# Keep the cream ink legible under keyboard, controller and mouse focus.
	for state in ["focus","hover","pressed","hover_pressed"]:
		b.add_theme_stylebox_override(state,MENUS._box(Color.TRANSPARENT if state=="focus" else P.LEATHER,P.PAPER,2,12,0,0))

func _sync_rows():
	for b in list.get_children():
		var id := str(b.get_meta("catalog_row",""))
		if id.is_empty(): continue
		var here := id==sel
		if b is CARD:
			b.select(here)
			continue
		b.add_theme_stylebox_override("normal",MENUS._box(Color("754931") if here else P.LEATHER,P.HONEY if here else P.EDGE,2 if here else 1,12,roundi(14*_unit),roundi(8*_unit)))
		var mark = b.find_child("Unread",true,false)
		if mark and here: mark.hide()

func _select(id: String, focus_place := true):
	if _detail_id != tab + ":" + id:
		detail_scroll.scroll_vertical = 0
		_detail_id = tab + ":" + id
	if id!=sel: _bought = ""
	sel = id
	if tab == "Shop":
		home.catalog_shelf = shop_category
		home.catalog_piece = id
	_detail()
	_sync_rows()
	detail_scroll.visible = detail.visible
	_queue_layout()
	if focus_place and tab in ["Storage","Shop"]:
		if tab == "Shop" and try_b.visible and _bought != sel: try_b.grab_focus()
		elif place_b.visible and not place_b.disabled: place_b.grab_focus()

func _letter_detail():
	var l: Dictionary = home.letter(sel)
	detail.visible = true
	home.read_letter(sel)
	sender.visible = true
	sender.texture = _portrait(l)
	byline.visible = true
	byline.text = "From %s" % l.from_name
	name_l.text = str(l.title)
	desc_l.text = home.letter_text(l).replace("\n\n", "\n")
	var gift: Dictionary = home.letter_gift(l)
	var piece := str(gift.get("id", ""))   # empty for seeds and for what went into her bag
	preview_box.visible = not gift.is_empty()
	price_l.text = "%s\n%s" % [gift.name, gift.where] if not gift.is_empty() else ""
	place_b.visible = home.inside and piece != "" and home.stored_n(piece) > 0
	place_b.text = "Place gift"
	place_b.disabled = false
	if is_instance_valid(model): model.queue_free()
	model = null
	if not gift.is_empty():
		var pv: Dictionary = gift.preview
		model = pv.model
		viewport.add_child(model)
		preview_controls = preload("res://home/inspect_camera.gd").new()
		_preview = pv
		_fit_preview()
	for b in tabs_row.get_children():
		if b.text.begins_with("Mail"): b.text = "Mail" + (" (%d)" % home.unread_n() if home.unread_n() > 0 else "")

func _detail():
	if tab == "Mail" and sel != "":
		_letter_detail()
		return
	if sel == "" or not home.items.has(sel):
		detail.visible = false
		return
	detail.visible = true
	preview_box.visible = true
	sender.visible = false
	byline.visible = false
	var it: Dictionary = home.items[sel]
	name_l.text = str(it.name)
	desc_l.text = str(it.desc)
	var stored: int = home.stored_n(sel)
	price_l.text = "×%d in storage" % stored
	place_b.visible = home.inside
	place_b.text = "Place it now"
	place_b.disabled = stored <= 0
	if tab=="Shop": _checkout(it)
	if is_instance_valid(model): model.queue_free()
	var pv: Dictionary = home.preview(sel)
	model = pv.model
	viewport.add_child(model)
	preview_controls = preload("res://home/inspect_camera.gd").new()
	_preview = pv
	_fit_preview()

func _place():
	if tab=="Shop":
		_purchase()
		return
	if tab == "Mail":
		var g := str(home.letter(sel).get("gift", ""))
		home.main.lifestyle.close_panel()
		home.begin_placement(g)
		return
	var id := sel
	home.main.lifestyle.close_panel()
	home.begin_placement(id)

# Shoulder buttons choose tabs; triggers page the focused list.
var _trig := [false, false]
func preferred_scroller() -> ScrollContainer:
	return detail_scroll if detail_scroll.is_visible_in_tree() and (tab=="Rating" or (tab in ["Storage", "Mail","Shop"] and sel != "")) else scroll

func _cat_step(step: int):
	if tab=="Shop":
		_step_shelf(step)
		return
	var active := preferred_scroller()
	active.scroll_vertical += step * maxi(80, int(active.size.y * 0.7))

func _tab_step(step: int):
	tab = TABS[(TABS.find(tab) + step + TABS.size()) % TABS.size()]
	sel = ""
	refresh()
	var first := page_focus()
	if first: first.grab_focus()

func _input(e: InputEvent):
	if not is_visible_in_tree() or home.main.lifestyle.panel != self: return
	# A visit from the editor carries its private history. The stand and
	# mailbox are still shared by all controllers.
	if back_to_decorating and EDITOR.guest_input(home.main, e):
		get_viewport().set_input_as_handled()
		return
	if back_to_decorating:
		var action := EDITOR.command(e)
		if action in ["b", "start"]:
			if e.is_pressed() and not e.is_echo():
				home.main._pause_escape_frame = Engine.get_process_frames()
				Input.action_release("pause")
				_back()
			get_viewport().set_input_as_handled()
			return
		if room_actions.visible and action in ["undo", "redo"]:
			if e.is_pressed() and not e.is_echo(): _history(action == "redo")
			get_viewport().set_input_as_handled()
			return
	if e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_trigger(0 if e.axis == JOY_AXIS_TRIGGER_LEFT else 1, e.axis_value)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_Q: _tab_step(-1)
			KEY_E: _tab_step(1)
			KEY_Z: _cat_step(-1)
			KEY_X: _cat_step(1)
			_: return
		get_viewport().set_input_as_handled()

func _trigger(i: int, amount: float):
	if amount > 0.6 and not _trig[i]:
		_trig[i] = true
		_cat_step(-1 if i == 0 else 1)
	elif amount < 0.3: _trig[i] = false

func turn_preview(amount: float):
	if preview_controls and preview_box.is_visible_in_tree():
		preview_controls.orbit(Vector2(amount / .007, 0))
