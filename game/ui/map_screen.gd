# M: the map of Greenville, drawn at runtime from world.json and the heightmap in the art direction (a warm
# paper map: hill-shaded relief with 25 m contours, water in the sky teal, parks soft green, roads thin cream,
# the Swamp Rabbit Trail in jade) with dark type over a light paper halo.
#
# Labels by zoom band (BANDS): wide = neighbourhood names + the six TOP landmarks; mid adds parks and the other
# landmarks; close adds restaurants, trailhead kiosks and stops (BCycle, Greenlink). Placed greedily by
# priority in screen space: a point label that would overlap one already placed joins it as a cluster, drawn
# as a pill with the count (tap / click it to zoom into its members); neighbourhood names only fill the space
# left. No two visible labels overlap (tools/check_map.gd asserts <= 20%).
#
# Pan: drag (mouse or one finger). Zoom: wheel, pinch, trackpad pinch, the + / - buttons, a cluster tap.
# Tap / click a place -> a pin with "Fast travel"; double-click travels at once. The search box and the parks
# checklist centre the map on their pick. "You are here" marks the rider with its heading. main.gd owns the
# travel rules (including story restrictions) and the terrain-height teleport; open_at() is the trailhead kiosk's
# close-up. Controller (Steam Deck): see "controller" below; the map takes over focus from ui/controller_ui.gd.
# Performance: the base map (polylines, polygons, relief) is drawn once per zoom step into a
# retained canvas item that pans / scales by transform; labels re-layout only when the view moves.
extends Control

signal travel(xz: Vector2)
signal view_changed

const MENUS = preload("res://ui/menus.gd")
const HUD = preload("res://ui/hud.gd")
const FOCUS = preload("res://world/focus.gd")
const ART = preload("res://ui/hud_art.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const PALETTE = preload("res://ui/palette.gd")
const UNITS = preload("res://ui/units.gd")
const INK := ART.PINE
const TEXT := ART.PAPER
const ACCENT := ART.HONEY
const GOLD := ART.HONEY
const PAPER_LO := Color("f4eacb")
const PAPER_HI := Color("e4d8ac")
const PAPER_OUT := Color("c9c9a9")
const WATER := ART.WATER
const WATER_EDGE := Color("48978e")
const PARK := ART.PARK
const PARK_EDGE := Color("88b184")
const ROAD := Color("fffaf0")
const ROAD_CASE := Color("b7ad88")
const TRAIL := ART.JADE
const TRAIL_CASE := INK
const AIR := Color("d6cbaa")
const KIND_COL := {"top": GOLD, "landmark": TEXT, "park": PARK, "food": ART.CORAL, "kiosk": ACCENT, "stop": Color("8cc6df")}
const TOP := ["falls_park", "unity_park", "fluor_field", "swamp_rabbit_cafe", "furman_bell_tower", "paris_mountain_state_park"]
const TOP_NAME := {"falls_park": "Falls Park", "swamp_rabbit_cafe": "Swamp Rabbit Cafe", "furman_bell_tower": "Furman", "paris_mountain_state_park": "Paris Mountain"}
# Aerial (docs/CHECKPOINT-aerial.md): the graded SC RFA orthoimagery (8 m over the whole map, 2 m over the core; half
# resolution on the mobile tier) in place of the paper relief; the main roads, the jade trail and the labels stay on
# top, park / water / minor-road fills step aside. Saved as "map_aerial" in settings.json; no PNGs -> no toggle.
const AERIAL = "res://data/aerial_8m"
const AERIAL_CORE = "res://data/aerial_2m_core"
const AERIAL_CREDIT := "Imagery: SC RFA via Swamp Rabbit Analytics"
const SETTINGS := "user://settings.json"
const BANDS := [2.6, 7.0]      # zoom < 2.6 wide, < 7 mid, else close
const ZOOM_MAX := 40.0
const PAD := 2.0               # px kept clear around a label
const STREET_ZOOM := 11.0      # restaurants and Greenlink stops join the close band from here

var w: Dictionary
var world_rect: Rect2          # world XZ covered (the heightmap extent)
var pins := []                 # [name, Vector2 xz]: the search list
var search := LineEdit.new()
var list: Control
var shown := []                # pins currently in the list
var areas := []                # [name, xz] neighbourhoods
var park_list := []            # places.json parks
var park_found := Callable()   # name -> bool (content.gd save state)
var park_filter: Button
var park_items: Control
var park_count := Label.new()
var zoom := 1.0                # 1 = the whole heightmap fits the screen
var focus := Vector2.INF       # world XZ at the view centre; INF = the heightmap centre
var canvas := Control.new()    # the map area (clipped): relief, base, labels, marker
var hoods := {}                # places.json
var items := []                # label candidates: {text, xz, kind, pri, band, w, h, size}
var placed := []               # visible labels: {r: Rect2, at, item, members}
var pending := Vector2.INF     # tapped place awaiting "Fast travel"
var pending_name := ""

var relief := Node2D.new()
var aerial := Node2D.new()     # the aerial rasters, over the relief and under the base map
var aerial_on := false
var aerial_btn: Button
var _aer := []                 # [[ImageTexture, Rect2 world], ...]: 8 m first, the core on top
var _aer_credit: Label
var base := Node2D.new()
var labels := Control.new()
var marker := Control.new()
var panel := PanelContainer.new()
var legend := PanelContainer.new()
var pin_card := PanelContainer.new()
var pin_label := Label.new()
var zoom_box := BoxContainer.new()
var close_x: Button
var panel_toggle: Button
var guide_btn: Button
var _mission: Button
var _room := Rect2()
var _widgets := []
var _drawn_k := 0.0            # px per metre the base was last drawn at
var _label_center := Vector2.INF
var _label_scale := 0.0
var _base_view := Rect2()
var _search_entries := []
var _search_addresses := {}
var _search_other := []
var _search_loaded := false
var _cluster_results := false
var _lines := []               # [PackedVector2Array world, kind]
var _polys := []               # [PackedVector2Array world, kind]
var _focus_outlines := []      # shared focus polygon, shown softly on the wide paper map
var _ready_data := false
var _fonts := {}
var _drag := {}                # mouse drag state
var _touches := {}             # index -> position (pinch)
var _pinch := 0.0
var _gesture := false
var _zoom_token := 0
var _last_click := 0
var _tween: Tween
var _mobile := false
var _main: Node
var overlay: Control           # b35: ui/map_overlay.gd (mission card, secrets)

# On a phone the full objective belongs in the scrolling Guide, where it
# can wrap without covering the map. Keep the original card for the Deck.
class GuideOverlay extends "res://ui/map_overlay.gd":
	var home_offset := Vector2.ZERO

	# Both the tooltip and marker_at() use the same screen position. The
	# actual world coordinate and travel target stay with the provider.
	func _marker_px(m) -> Vector2:
		var at := super(m)
		return at + home_offset if m is Dictionary and m.get("_style") == "home" else at

	func _draw_extra(at: Vector2, style: String, hot: bool, m: Dictionary = {}):
		if style == "home" and home_offset != Vector2.ZERO:
			var origin := at - home_offset
			draw_line(origin, at, TEXT, 4, true)
			draw_line(origin, at, INK, 1.5, true)
			draw_circle(origin, 3, INK)
		super(at, style, hot, m)

	func _place_card():
		if card == null or card.get_parent() != self: return
		super()
		map._place_mission(card)

	func _process(dt: float):
		super(dt)
		if card.get_parent() != self: card.modulate.a = 1.0

func setup(world: Dictionary, rect: Rect2, lms: Dictionary, extra := [], places := {}, found := Callable()):
	w = world
	world_rect = rect
	park_found = found
	hoods = places
	for np in places.get("neighborhoods", []):
		areas.append([np.name, Vector2(np.c[0], np.c[1])])
	park_list = places.get("parks", [])
	var ex: Array = extra + areas.map(func(a): return [a[0] + " (neighborhood)", a[1]]) + places.get("plats", []).map(func(pl): return [pl.name, Vector2(pl.c[0], pl.c[1])]) \
		+ park_list.map(func(pk): return [pk.display + " (park)", Vector2(pk.c[0], pk.c[1])])
	pins = lms.keys().map(func(k): return [lms[k].name, Vector2(lms[k].x, lms[k].z)]) + ex  # extra: [name, xz] (tower top)
	pins = pins.filter(func(p): return FOCUS.contains(p[1]))
	pins.sort_custom(func(a, b): return a[0] < b[0])
	for pin in pins:
		_search_entries.append({"name": pin[0], "key": _search_key(pin[0]), "xz": pin[1], "kind": "place"})
	_lms = lms
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()
	theme = MENUS.make_theme()
	HUD._extend(theme)
	# map area: everything drawn in it is clipped
	canvas.name = "Canvas"
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(func(): canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), PAPER_OUT))
	add_child(canvas)
	relief.name = "Relief"
	relief.draw.connect(_draw_relief)
	canvas.add_child(relief)
	aerial.name = "Aerial"
	aerial.visible = false
	aerial.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	aerial.draw.connect(_draw_aerial)
	canvas.add_child(aerial)
	base.name = "Base"
	base.draw.connect(_draw_base)
	canvas.add_child(base)
	var vig := ColorRect.new()  # soft paper vignette
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig.material = MENUS._shader("shader_type canvas_item;\nvoid fragment() { vec2 d = (UV - 0.5) * vec2(1.0, 0.8); COLOR = vec4(0.08, 0.24, 0.21, smoothstep(0.3, 0.75, length(d)) * 0.22); }")
	canvas.add_child(vig)
	for c in [labels, marker]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Let event markers sit underneath the rider and destination pin.
		if c == marker: add_child(c)
		else: canvas.add_child(c)
	labels.name = "Labels"
	labels.draw.connect(_draw_labels)
	marker.name = "Marker"
	marker.draw.connect(_draw_marker)
	_build_panel()
	_build_legend()
	_build_pin()
	_build_controls()
	_build_pad()
	_widgets = [canvas, marker, panel, legend, pin_card, zoom_box, close_x, panel_toggle, guide_btn, _mission, _aer_credit, _shade, pad_ui]
	child_entered_tree.connect(_foreign)
	# b35: the mission card and EXPLORE's secrets (ui/map_overlay.gd): over the paper, under the panels
	overlay = GuideOverlay.new()
	overlay.map = self
	add_child(overlay)
	_filter()

var _lms := {}
var _weather: Label
var layer: CanvasLayer          # the map's own layer (8): over every HUD / prompt layer, under the menus (10)

func _enter_tree():
	if layer == null:
		_own_layer.call_deferred()

func _own_layer():
	var host := get_parent()
	if host == null or layer != null:
		return
	layer = CanvasLayer.new()
	layer.name = "MapLayer"
	layer.layer = 8
	(host.get_parent() if host is CanvasLayer and host.get_parent() else host).add_child(layer)
	reparent(layer, false)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_fit_viewport)
	_fit_viewport()

# One coordinate space for the paper, its text and pins, the controls and
# all the other systems drawing on top of the map. A Deck switches back to
# its regular design canvas for the pad keyboard and hints.
func _touch_layout() -> bool:
	return _mobile and not _pad_mode()

func _fit_viewport():
	var unit := SCROLL.dp(get_viewport()) if _touch_layout() else 1.0
	SCROLL.scale_sheet(self, unit)
	size = get_viewport().get_visible_rect().size / unit
	if _mobile and pin_card.is_visible_in_tree(): _refresh_pin_text.call_deferred()

func _safe_rect() -> Rect2:
	var ins := HUD.safe_insets(get_viewport())
	var origin := Vector2(ins[0], ins[1]) / scale
	return Rect2(origin, size - origin - Vector2(ins[2], ins[3]) / scale)

# --- side panel, legend, pin card, buttons (all in the menus theme) --------------------------------------

func _caption(t: String, px := 15, col := TEXT) -> Label:
	var l := Label.new()
	l.text = t
	ART.type(l, ART.body(), px, col)
	return l

func _card_box(r := 22) -> StyleBoxFlat:
	return ART.sign(INK, r, 16, 12)

var whats_on: Label
static func whats_on_text(tree: SceneTree) -> String:
	var ev: Node = tree.root.get_node_or_null("Events") if tree else null
	if ev == null: return ""
	var lines: Array = []
	for f in ["whats_on_line", "next_line"]:
		if ev.has_method(f):
			var t := str(ev.call(f))
			if t != "": lines.append(t)
	return "\n".join(lines)

func _whats_on():
	if whats_on == null: return
	whats_on.text = whats_on_text(get_tree()) if has_node("/root/Events") else ""
	whats_on.visible = whats_on.text != ""

const PLACE_ROWS = preload("res://ui/map_places.gd")
const PARK_CLASSES := ["all", "pocket", "neighborhood", "community", "regional"]
var _shade: ColorRect
var _search_row: HBoxContainer
var _clear_search: Button
var _all_places: Button
var _edit_back: Button
var _keyboard := 0.0
var _tabs: HBoxContainer
var _info: VBoxContainer
var _guide: ScrollContainer
var _weather_slot := Label.new()
var _park_class := 0
var _park_switch: HBoxContainer
var _no_matches := Label.new()

func _build_panel():
	if _mobile:
		_shade = ColorRect.new()
		_shade.name = "Shade"
		_shade.color = Color(INK, 0.28)
		_shade.visible = false
		_shade.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				_close_directory())
		add_child(_shade)
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", _card_box())
	var v := VBoxContainer.new()
	v.name = "Side"
	v.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	header.name = "Header"
	var title := _caption("Greenville")
	ART.type(title, ART.heading(), 28 if _mobile else 30, TEXT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.draw.connect(func():
		if title.size.x > title.get_minimum_size().x + 36:
			ART.flower(title, Vector2(title.size.x - 17, title.size.y * 0.5), 12, GOLD))
	header.add_child(title)
	var close := Button.new()
	close.name = "Close"
	close.theme_type_variation = "ChipButton"
	close.add_theme_font_size_override("font_size", 17)
	close.text = "Back" if _mobile else "Close"
	close.icon = ART.ICONS.texture("back", 18, GOLD)
	close.custom_minimum_size.y = 44 if _mobile else 38
	close.pressed.connect(_close_directory)
	if _mobile: header.add_child(close)
	v.add_child(header)
	if _mobile:
		_build_tabs()
		v.add_child(_tabs)
		_guide = SCROLL.new()
		_guide.name = "GuidePage"
		_guide.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_guide.show_position()
		_info = VBoxContainer.new()
		_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_info.add_theme_constant_override("separation", 10)
		_guide.add_child(_info)
		v.add_child(_guide)
		var heading := _caption("Swamp Rabbit Trail")
		ART.type(heading, ART.heading(), 23, TEXT)
		_info.add_child(heading)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override("panel", ART.sign(TEXT, 18, 14, 12))
		key.add_child(_legend_grid(true))
		_info.add_child(key)
		var tips := _caption("Drag to move the map. Pinch to zoom. Tap a name to drop a pin or a number to see nearby places.", 17)
		tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.add_child(tips)
	else:
		_info = v
	var sub := _caption("Today in Greenville" if _mobile else "Swamp Rabbit Trail map", 16, GOLD)
	if _mobile: ART.type(sub, ART.heading(), 23, TEXT)
	sub.name = "Sub"
	_info.add_child(sub)
	whats_on = _caption("", 15, GOLD)
	whats_on.name = "WhatsOn"
	whats_on.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	whats_on.visible = false
	_info.add_child(whats_on)
	_weather_slot.name = "WeatherSlot"
	ART.type(_weather_slot, ART.body(), 15, TEXT)
	_weather_slot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_info.add_child(_weather_slot)
	search.name = "AddressSearch"
	search.placeholder_text = "Search an address or place"
	search.focus_mode = Control.FOCUS_ALL
	search.clear_button_enabled = not _mobile
	search.custom_minimum_size.y = 48 if _mobile else 40
	search.text_changed.connect(func(_t): _filter())
	search.text_submitted.connect(_submit_search)
	if _mobile:
		_search_row = HBoxContainer.new()
		_search_row.name = "SearchBar"
		_edit_back = _round_button("", _close_directory, "BackToMap")
		_edit_back.icon = ART.ICONS.texture("back", 22, GOLD)
		_edit_back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_edit_back.accessibility_name = "Back"
		_edit_back.visible = false
		_search_row.add_child(_edit_back)
		search.size_flags_horizontal = SIZE_EXPAND_FILL
		_search_row.add_child(search)
		_clear_search = _round_button("×", _clear_query, "ClearSearch")
		_clear_search.accessibility_name = "Clear search"
		_clear_search.focus_mode = Control.FOCUS_NONE
		_clear_search.visible = false
		_clear_search.add_theme_stylebox_override("normal", MENUS._box(PALETTE.LEATHER, Color.TRANSPARENT, 0, 24, 0, 0))
		_search_row.add_child(_clear_search)
		v.add_child(_search_row)
	else:
		v.add_child(search)
		_all_places = Button.new()
		_all_places.name = "AllPlaces"
		_all_places.text = "Show all places"
		_all_places.icon = ART.ICONS.texture("back", 16, GOLD)
		_all_places.theme_type_variation = "ChipButton"
		_all_places.custom_minimum_size.y = 34
		_all_places.visible = false
		_all_places.pressed.connect(_leave_nearby)
		v.add_child(_all_places)
	list = _result_list("Results", _select_place)
	v.add_child(list)
	ART.type(_no_matches, ART.body(), 17, TEXT)
	_no_matches.text = "No places found. Try a shorter name or check the street number."
	_no_matches.name = "NoMatches"
	_no_matches.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_no_matches.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_no_matches.visible = false
	v.add_child(_no_matches)
	ART.type(park_count, ART.bold(), 16, GOLD)
	if _mobile:
		_park_switch = HBoxContainer.new()
		_park_switch.name = "ParkFilter"
		var prev := PALETTE.arrow(-1, "Previous park type", 1.)
		prev.name = "Previous"
		prev.pressed.connect(_cycle_parks.bind(-1))
		_park_switch.add_child(prev)
		park_filter = Button.new()
		park_filter.theme_type_variation = "ChipButton"
		park_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		park_filter.pressed.connect(_cycle_parks.bind(1))
		_park_switch.add_child(park_filter)
		var next := PALETTE.arrow(1, "Next park type", 1.)
		next.name = "Next"
		next.pressed.connect(_cycle_parks.bind(1))
		_park_switch.add_child(next)
		v.add_child(_park_switch)
		v.add_child(park_count)
	else:
		var rule := ColorRect.new()
		rule.color = Color(ACCENT, 0.3)
		rule.custom_minimum_size.y = 1
		v.add_child(rule)
		v.add_child(park_count)
		var chooser := OptionButton.new()
		for cl in PARK_CLASSES: chooser.add_item("Parks: " + cl)
		chooser.item_selected.connect(func(i): _park_class = i; refresh_parks())
		v.add_child(chooser)
		park_filter = chooser
	park_items = _result_list("ParkResults", _select_park)
	v.add_child(park_items)
	var phone := Button.new()
	phone.name = "BikeTaxi"
	phone.text = "Call a Bike Taxi"
	phone.add_theme_font_size_override("font_size", 18)
	phone.custom_minimum_size.y = 46 if _mobile else 38
	phone.pressed.connect(func():
		if has_node("/root/Crowd"):
			visible = false
			get_node("/root/Crowd").open_phone())
	v.add_child(phone)
	if not _mobile: v.add_child(close)
	panel.add_child(v)
	add_child(panel)
	_show_tab("Places")

func _build_tabs():
	_tabs = HBoxContainer.new()
	var group := ButtonGroup.new()
	_tabs.name = "Sections"
	_tabs.add_theme_constant_override("separation", 6)
	for section in ["Places", "Parks", "Guide"]:
		var b := Button.new()
		b.name = section
		b.text = section
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.theme_type_variation = "ChipButton"
		b.add_theme_font_size_override("font_size", 17)
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, MENUS._box(GOLD, GOLD, 1, 13, 10, 6))
			b.add_theme_color_override("font_"+st+"_color", INK)
		b.pressed.connect(_show_tab.bind(section))
		_tabs.add_child(b)

func _clear_query():
	search.text = ""
	_filter()
	search.grab_focus()
	search.edit()

func _leave_nearby():
	search.text = ""
	_filter()
	if list.visible: list.grab_focus()
	else: search.grab_focus()

func _show_tab(section: String):
	if _guide == null: return
	for tab in _tabs.get_children():
		tab.set_pressed_no_signal(tab.text == section)
	_guide.visible = section == "Guide"
	search.visible = section == "Places"
	_search_row.visible = search.visible
	list.visible = search.visible and not shown.is_empty()
	_no_matches.visible = search.visible and shown.is_empty()
	for c in [_park_switch, park_count, park_items]: c.visible = section == "Parks"
	if section == "Guide": _guide.scroll_to_top()
	if is_inside_tree() and close_x: _relayout()

func _open_directory(section: String):
	panel.visible = true
	_show_tab(section)
	_refresh_rows()

func _close_directory():
	if not _mobile:
		visible = false
		return
	if search.has_focus(): search.release_focus()
	panel.visible = false
	if _cluster_results: _filter()
	_relayout()

func _cycle_parks(step: int):
	_park_class = posmod(_park_class + step, PARK_CLASSES.size())
	refresh_parks()

func _result_list(n: String, choose: Callable) -> Control:
	if _mobile:
		var rows := PLACE_ROWS.new()
		rows.name = n
		rows.picked.connect(choose)
		return rows
	var native := ItemList.new()
	native.name = n
	native.size_flags_vertical = Control.SIZE_EXPAND_FILL
	native.custom_minimum_size.y = 52
	native.item_activated.connect(choose)
	native.item_clicked.connect(func(i, _p, button): if button == MOUSE_BUTTON_LEFT: choose.call(i))
	return native

func _submit_search(_text: String):
	if shown.is_empty(): return
	var selected: PackedInt32Array = list.get_selected_items() if list is ItemList else PackedInt32Array()
	var i: int = selected[0] if not selected.is_empty() else 0
	if FOCUS.contains(shown[i][1]): _request_travel(shown[i][1])

func _select_place(i: int):
	if i >= 0 and i < shown.size(): _pick(shown[i][1], shown[i][0])

func _select_park(i: int):
	if i >= 0 and i < _park_shown.size(): _pick(_park_shown[i][1], _park_shown[i][0])

func _swatch(kind: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(26, 16)
	c.draw.connect(_draw_swatch.bind(c, kind))
	return c

func _draw_swatch(c: Control, kind: String):
		var m := c.size / 2
		match kind:
			"trail":
				c.draw_line(Vector2(1, m.y), Vector2(c.size.x - 1, m.y), TRAIL_CASE, 5.0, true)
				c.draw_line(Vector2(1, m.y), Vector2(c.size.x - 1, m.y), TRAIL, 3.0, true)
			"road":
				c.draw_line(Vector2(1, m.y), Vector2(c.size.x - 1, m.y), ROAD_CASE, 3.4, true)
				c.draw_line(Vector2(1, m.y), Vector2(c.size.x - 1, m.y), ROAD, 2.0, true)
			"water", "park":
				var sb := MENUS._box(WATER if kind == "water" else PARK, WATER_EDGE if kind == "water" else PARK_EDGE, 1, 4, 0, 0)
				c.draw_style_box(sb, Rect2(Vector2(2, 2), c.size - Vector2(4, 4)))
			"you":
				_you(c, m, -PI / 4, 0.75)
			"cluster":
				c.draw_style_box(_pill_box(), Rect2(Vector2(0, 1), Vector2(26, 14)))
				var f := _font("pill")
				c.draw_string(f, Vector2(8, 12), "3", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GOLD)
			"pin":
				ART.destination(c, m, 7)
			"secret":
				c.draw_circle(m, 7.0, INK, true, -1, true)
				c.draw_arc(m, 7.0, 0.0, TAU, 24, GOLD, 1.2, true)
				var f := _font("pill")
				c.draw_string(f, Vector2(m.x - 3.0, m.y + 4.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GOLD)
			"home":
				c.draw_circle(m, 7.5, INK, true, -1, true)
				c.draw_colored_polygon(PackedVector2Array([m + Vector2(-4.5, -0.5), m + Vector2(0, -5), m + Vector2(4.5, -0.5)]), GOLD)
				c.draw_rect(Rect2(m + Vector2(-3.2, -1), Vector2(6.4, 5)), GOLD)
			"shortcut":
				var dia := PackedVector2Array([m + Vector2(0, -7), m + Vector2(7, 0), m + Vector2(0, 7), m + Vector2(-7, 0)])
				c.draw_colored_polygon(dia, INK)
				var ring := dia.duplicate()
				ring.append(dia[0])
				c.draw_polyline(ring, Color("a5e0bc"), 1.3, true)

func _build_legend():
	legend.name = "Legend"
	legend.add_theme_stylebox_override("panel", ART.sign(TEXT, 20, 16, 12))
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_child(_legend_grid())
	add_child(legend)

func _legend_grid(in_guide := false) -> GridContainer:
	var g := GridContainer.new()
	g.name = "Grid"
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 7 if in_guide else 3)
	var entries := [
		["trail", "Trail" if in_guide else "Swamp Rabbit Trail"], ["road", "Roads"],
		["water", "Water"], ["park", "Parks"],
		["you", "You are here"], ["cluster", "Places" if in_guide else "Places (tap)"],
		["secret", "Secret"], ["home", "Home"],
		["shortcut", "Shortcut"], ["pin", "Pin"],
	]
	for e in entries:
		g.add_child(_swatch(e[0]))
		var l := _caption(e[1], 16 if in_guide else 15, INK)
		if in_guide: l.size_flags_horizontal = SIZE_EXPAND_FILL
		if e[0] == "cluster": l.name = "PlacesLabel"
		g.add_child(l)
	if not _mobile:
		var controls := _caption("Stick: pan · LT/RT: zoom · A: select · B: close", 15, INK)
		controls.name = "ControllerHelp"
		g.add_child(Control.new())
		g.add_child(controls)
	return g

var _pin_box := BoxContainer.new()
var _distance := Label.new()
var _go := Button.new()
var _clear_pin: Button

func _build_pin():
	pin_card.name = "PinCard"
	pin_card.add_theme_stylebox_override("panel", ART.sign(INK, 22, 12, 10))
	pin_card.visible = false
	_pin_box.add_theme_constant_override("separation", 8)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 0)
	pin_label.name = "Destination"
	ART.type(pin_label, ART.bold(), 18, TEXT)
	pin_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pin_label.max_lines_visible = 3
	pin_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(pin_label)
	_distance.name = "Distance"
	ART.type(_distance, ART.body(), 15, PALETTE.GOLD)
	_distance.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(_distance)
	_pin_box.add_child(text)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_go.name = "Travel"
	_go.text = "Travel" if _mobile else "Fast travel"
	_go.theme_type_variation = "ChipButton"
	_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_go.custom_minimum_size = Vector2(88, 48)
	PALETTE.primary_button(_go, 1.)
	_go.add_theme_font_size_override("font_size", 18)
	_go.pressed.connect(func(): if pending != Vector2.INF: _request_travel(pending))
	actions.add_child(_go)
	_clear_pin = _round_button("×", _set_pending.bind(Vector2.INF, ""), "ClearPin")
	_clear_pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear_pin.tooltip_text = "Clear pin"
	_clear_pin.accessibility_name = "Clear pin"
	_clear_pin.add_theme_stylebox_override("normal", MENUS._box(PALETTE.LEATHER, Color.TRANSPARENT, 0, 24, 0, 0))
	actions.add_child(_clear_pin)
	_pin_box.add_child(actions)
	pin_card.add_child(_pin_box)
	pin_card.minimum_size_changed.connect(_pin_resized)
	if _mobile: pin_card.visibility_changed.connect(_refresh_pin_text, CONNECT_DEFERRED)
	add_child(pin_card)

# Hidden controls can keep a stale glyph atlas when rotating the phone.
# Refresh after the pin has drawn at its new scale, even for the same place.
func _refresh_pin_text():
	if not pin_card.is_visible_in_tree(): return
	await get_tree().process_frame
	if not pin_card.is_visible_in_tree(): return
	for control: Control in [_go, _distance]:
		control.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
		control.oversampling_with_scale = CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED
		control.queue_redraw()

func _round_button(t: String, f: Callable, n: String) -> Button:
	var b := Button.new()
	b.name = n
	b.text = t
	b.accessibility_name = {"Me": "Find me", "ZoomIn": "Zoom in", "ZoomOut": "Zoom out", "Home": "Home", "Aerial": "Aerial view"}.get(n, t)
	b.custom_minimum_size = Vector2(48, 48) if _mobile else Vector2(40, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_ALL
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb: StyleBoxFlat = theme.get_stylebox(st, "Button").duplicate()
		sb.set_corner_radius_all(24)
		sb.content_margin_left = 0
		sb.content_margin_right = 0
		sb.content_margin_top = 0
		sb.content_margin_bottom = 2
		if st == "normal":
			sb.bg_color = INK
			sb.border_color = Color(ACCENT, 0.45)
			sb.set_border_width_all(0)
			sb.shadow_color = Color(INK, 0.2)
			sb.shadow_size = 8
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(f)
	return b

func _map_button(title: String, f: Callable, n: String, icon := "") -> Button:
	var b := _round_button(title, f, n)
	if icon != "":
		b.icon = ART.ICONS.texture(icon, 20, GOLD)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_constant_override("h_separation", 5)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
	return b

func _build_controls():
	zoom_box.name = "Zoom"
	zoom_box.vertical = true
	zoom_box.add_theme_constant_override("separation", 8)
	zoom_box.add_child(_round_button("+", func(): zoom_by(1.8, _view_px_center()), "ZoomIn"))
	zoom_box.add_child(_round_button("−", func(): zoom_by(1.0 / 1.8, _view_px_center()), "ZoomOut"))
	var me := _round_button("", _center_on_me, "Me")
	me.icon = ART.ICONS.texture("unstuck", 24, GOLD)
	me.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	me.tooltip_text = "Find me"
	zoom_box.add_child(me)
	home_btn = _round_button("", go_home_pin, "Home")
	home_btn.icon = ART.ICONS.texture("cottage", 24, GOLD)
	home_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	home_btn.tooltip_text = "Home"
	home_btn.visible = false
	zoom_box.add_child(home_btn)
	aerial_btn = _round_button("\u25D0", func(): set_aerial(not aerial_on), "Aerial")
	aerial_btn.tooltip_text = "Aerial view"
	aerial_btn.visible = aerial_available()
	zoom_box.add_child(aerial_btn)
	_aer_credit = Label.new()
	_aer_credit.name = "AerialCredit"
	_aer_credit.theme_type_variation = "HudPillCaps"
	_aer_credit.text = AERIAL_CREDIT.to_upper()
	_aer_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aer_credit.add_theme_font_size_override("font_size", 13 if _mobile else 11)
	_aer_credit.add_theme_color_override("font_color", Color(TEXT, 0.85))
	_aer_credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aer_credit.visible = false
	add_child(_aer_credit)
	add_child(zoom_box)
	close_x = _map_button("Back", func(): visible = false, "CloseX", "back")
	add_child(close_x)
	panel_toggle = _map_button("Find a place", _open_directory.bind("Places"), "Search")
	PALETTE.primary_button(panel_toggle, 1)
	panel_toggle.add_theme_font_size_override("font_size", 18)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var sb: StyleBoxFlat = panel_toggle.get_theme_stylebox(st)
		sb.set_corner_radius_all(24)
		sb.content_margin_left = 32
		sb.content_margin_right = 10
	panel_toggle.draw.connect(_draw_search)
	add_child(panel_toggle)
	guide_btn = _map_button("Guide", _open_directory.bind("Guide"), "Guide", "map")
	add_child(guide_btn)
	_mission = _map_button("", _open_directory.bind("Guide"), "Mission", "mission")
	_mission.visible = false
	_mission.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_mission.clip_text = true
	_mission.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_mission)
	panel.visible = not _mobile

func _draw_search():
	var c := Vector2(21, panel_toggle.size.y / 2.0 - 2.0)
	panel_toggle.draw_arc(c, 6.0, 0, TAU, 32, INK, 2.4, true)
	panel_toggle.draw_line(c + Vector2(4, 4), c + Vector2(10, 10), INK, 2.4, true)

# Other systems add overlays to the map (event markers, co-op friends, the loop route, the weather line):
# keep them over the map but under the panels, and the weather line inside the side panel.
func _foreign(n: Node):
	if n in _widgets:
		return
	if n.name == "WeatherLine" and n is Label:
		_weather = n
		n.hide()
		n.minimum_size_changed.connect(_place_weather)
		_place_weather.call_deferred()
	elif n is CanvasItem:
		var events := get_node_or_null("/root/Events")
		if events and n == events.overlay and n.painter.get_object() != self:
			# Use the event overlay's painter hook so its captions take part
			# in the same placement pass as the map names.
			n.painter = _paint_events.bind(n.painter)
			if _ready_data: _layout_labels.call_deferred()
		(func():
			if is_instance_valid(n) and n.get_parent() == self:
				var below: Control = marker if n == overlay else canvas
				move_child(n, below.get_index() + 1)
		).call_deferred()

# --- geometry ------------------------------------------------------------------------------------------

func map_rect() -> Rect2:  # the map area (whole control; the panels float over it)
	return Rect2(Vector2.ZERO, size)

func _panel_w() -> float:
	return panel.size.x + 32.0 if panel.visible and not _mobile else 0.0

func _view_px_center() -> Vector2:
	return Vector2((size.x - _panel_w()) / 2.0, size.y / 2.0)

func _k() -> float:  # px per metre
	var avail := Vector2(maxf(size.x - _panel_w() - 40.0, 100.0), maxf(size.y - 40.0, 100.0))
	return minf(avail.x / world_rect.size.x, avail.y / world_rect.size.y) * zoom

func center() -> Vector2:
	var c := world_rect.get_center() if focus == Vector2.INF else focus
	return c.clamp(world_rect.position, world_rect.end)

func view_rect() -> Rect2:  # world XZ on screen
	return Rect2(to_world(Vector2.ZERO), size / _k())

func to_map(xz: Vector2) -> Vector2:
	return _view_px_center() + (xz - center()) * _k()

func to_world(p: Vector2) -> Vector2:
	return center() + (p - _view_px_center()) / _k()

func band() -> int:
	return 0 if zoom < BANDS[0] else (1 if zoom < BANDS[1] else 2)

# --- open / view ---------------------------------------------------------------------------------------

# Trailhead kiosk (F): the map opens on the kiosk at close zoom.
func open_at(xz: Vector2, z := 8.0):
	zoom = z
	focus = xz
	visible = true
	_view()

# Opened without a place (LB, M, the pause menu): herself in the middle, under the cursor, and her goal a hand's breadth
# away, clear of the mission card. Only a goal on the far side of the county moves her out of the middle.
func _frame_me():
	var p := _player()
	if p == null: return
	var me := Vector2(p.global_position.x, p.global_position.z)
	panel.visible = not _mobile and not _pad_mode()  # as _apply_pad_mode() decides a moment later: the framing needs its width
	_look(true)
	zoom = 8.0
	focus = me
	var goal := _goal()
	if goal == Vector2.INF: return
	var unit := _k() / zoom
	var middle := _view_px_center()
	var free := Rect2(90, 70, size.x - _panel_w() - 180, size.y - 190)
	var card: Control = overlay.card if is_instance_valid(overlay) and not overlay.summary().is_empty() else null
	var covered := Rect2(card.position, Vector2(card.size.x, maxf(card.size.y, 290.0))).grow(50.0) if card else Rect2()
	if _touch_layout() and card:
		free = free.grow_side(SIDE_TOP, -76)
		covered = Rect2()
	var z := clampf(120.0 / maxf(me.distance_to(goal) * unit, 0.01), 8.0, 40.0)
	while z >= 4.0:
		var at := middle + (goal - me) * unit * z
		if free.has_point(at) and not covered.has_point(at):
			zoom = z
			return
		z *= 0.85
	var box := Rect2(me, Vector2.ZERO).expand(goal)
	var rooms: Array[Rect2] = [free]
	if covered.has_area():  # beside the mission card, or on a tall screen under it
		rooms = [Rect2(covered.end.x, free.position.y, free.end.x - covered.end.x, free.size.y), Rect2(free.position.x, covered.end.y, free.size.x, free.end.y - covered.end.y)]
	var best := 0.0
	var at := middle
	for room in rooms:
		var k := clampf(minf(room.size.x / maxf(box.size.x, 1.0), room.size.y / maxf(box.size.y, 1.0)), unit, unit * 10.0)
		if k > best and room.size.x > 0.0 and room.size.y > 0.0:
			best = k
			at = room.get_center()
	if best <= 0.0: return
	zoom = best / unit
	focus = box.get_center() - (at - middle) / best

# Where she is going: the story's next place, the host's when she rides along, or the outing she picked in Free Play.
func _goal() -> Vector2:
	if _main == null: return Vector2.INF
	var guide = _main.lifestyle.guide if _main.get("lifestyle") else null
	var story: Node = _main.get_node_or_null("StoryCoop")
	if guide and guide.target.is_finite() and (guide.visiting() or (story and story.guest() and story.shared())):
		return Vector2(guide.target.x, guide.target.z)
	if _main.content and not _main.free_play():
		var marks: Array = _main.content.story_marks()
		if not marks.is_empty(): return marks[0].xz
	return Vector2.INF

func _center_on_me():
	var p := _player()
	if p:
		_look(true)
		_animate_to(Vector2(p.global_position.x, p.global_position.z), maxf(zoom, 4.0))

func zoom_by(f: float, about: Vector2):
	var before := to_world(about)
	zoom = clampf(zoom * f, 1.0, ZOOM_MAX)
	var after := to_world(about)
	focus = center() + (before - after)
	_view()

func _animate_to(xz: Vector2, z: float):
	if _tween:
		_tween.kill()
	var c0 := center()
	var z0 := zoom
	z = clampf(z, 1.0, ZOOM_MAX)
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(func(u: float):
		zoom = exp(lerpf(log(z0), log(z), u))
		focus = c0.lerp(xz, u)
		_gesture = u < 1.0
		_view(), 0.0, 1.0, 0.35)

func _pick(xz: Vector2, name_: String):
	_animate_to(xz, maxf(zoom, 9.0))
	_set_pending(xz, name_)
	if _mobile: _close_directory()

func _can_travel() -> bool:
	if _main == null: _player()
	return _main == null or _main._travel_allowed(_main.multiplayer.get_unique_id())

func _request_travel(at: Vector2):
	if _can_travel(): travel.emit(at)

func _sync_travel_option():
	var allowed := _can_travel()
	if _go.visible != allowed:
		_go.visible = allowed
		_pin_detail()

func _pin_detail():
	if pending == Vector2.INF: return
	var from := _rider_xz()
	var parts := PackedStringArray()
	if not _go.visible: parts.append("Finish your mission to travel")
	if from.is_finite(): parts.append(UNITS.distance(from.distance_to(pending)) + " away")
	var area := _area_near(pending)
	if _go.visible and area != "" and area != pending_name: parts.append(area)
	_distance.text = "  ·  ".join(parts)
	_distance.visible = not parts.is_empty()

func _set_pending(xz: Vector2, name_: String):
	if xz != Vector2.INF and (not world_rect.has_point(xz) or not FOCUS.contains(xz)):
		xz = Vector2.INF
	pending = xz
	pending_name = name_
	pin_label.text = name_ if name_ != "" else "This spot"
	_sync_travel_option()
	_pin_detail()
	_pin_resized()
	marker.queue_redraw()

func _pin_resized():
	_place_pin()
	if visible and _ready_data and not _gesture: _layout_labels()

# On a small desktop the rider can be just underneath the mission card
# after choosing a nearby place. Use the other top corner if it's clear.
func _place_mission(card: Control):
	if _gesture or not _room.has_area() or _mobile or _pad_mode() or not card.is_visible_in_tree(): return
	var rider := _rider_xz()
	if not rider.is_finite(): return
	var here := Rect2(to_map(rider) - Vector2(48, 18), Vector2(96, 58))
	var left := Rect2(_room.position, card.size)
	var right := Rect2(Vector2(_room.end.x - _panel_w() - card.size.x, _room.position.y), card.size)
	if left.intersects(here) and not right.intersects(here) and _room.encloses(right) and not right.intersects(zoom_box.get_rect()):
		card.position = right.position
	else:
		card.position = left.position

func _place_pin():
	if not is_inside_tree() or not _room.has_area(): return
	var touch := _touch_layout()
	var space := _room
	pin_card.visible = pending != Vector2.INF and not _pad_search and not (touch and panel.visible)
	if touch:
		zoom_box.position = space.end - zoom_box.size
		if not zoom_box.vertical and space.size.y >= 510:
			zoom_box.position.x = space.get_center().x - zoom_box.size.x * 0.5
	if not pin_card.visible: return
	_clear_pin.visible = not _pad_mode()
	space.size.x -= _panel_w()
	if touch:
		# On a short phone, the pin sits beside the controls. On a tall
		# phone, put the controls above the pin and use the full width.
		var beside := space.size.y < 510 and space.size.x > zoom_box.size.x + 320
		if beside: space.size.x -= zoom_box.size.x + 10
		_pin_box.vertical = space.size.x < 360 and _go.visible
		pin_card.size = Vector2(minf(520, space.size.x), 0)
		pin_card.position = Vector2(space.get_center().x - pin_card.size.x / 2, space.end.y - pin_card.size.y)
		if not beside: zoom_box.position.y = pin_card.position.y - zoom_box.size.y - 10
		return
	_pin_box.vertical = false
	if zoom_box.visible: space.size.x -= zoom_box.size.x + 6
	var w := ART.bold().get_string_size(pin_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	pin_card.size = Vector2(minf(space.size.x, clampf(w + 220, 340, 560)), 0)
	var at := to_map(pending)
	var s := pin_card.size
	# Try above and below the pin first. On small desktop windows the
	# mission and legend can leave just a horizontal strip between them.
	var avoid: Array[Rect2] = []
	for c in [legend, _aer_credit, hint_bar]:
		if c.is_visible_in_tree(): avoid.append(c.get_rect().grow(8))
	if is_instance_valid(overlay) and is_instance_valid(overlay.card) and overlay.card.is_visible_in_tree():
		avoid.append(overlay.card.get_rect().grow(8))
	var candidates := [at.y - s.y - 34, at.y + 24]
	for rect in avoid:
		candidates.append(rect.end.y)
		candidates.append(rect.position.y - s.y)
	var best := INF
	for y in candidates:
		var pos := Vector2(at.x - s.x / 2, y).clamp(space.position, space.end - s)
		var box := Rect2(pos, s)
		var cost := 1000.0 if box.grow(8).has_point(at) else 0.0
		for rect in avoid: cost += box.intersection(rect).get_area()
		if cost < best:
			pin_card.position = pos
			best = cost
			if cost == 0: break

# Anything that moves the view: base transform (redraw only on a zoom step), labels, overlays.
func _view():
	if not world_rect.has_area() or not visible:
		return
	_prepare()
	var k := _k()
	var r := k / _drawn_k if _drawn_k > 0.0 else 0.0
	if _drawn_k <= 0.0 or (not _gesture and absf(r - 1.0) > 0.02) or r > (4.0 if _gesture else 1.6) or r < (0.25 if _gesture else 0.62):
		_drawn_k = k
		r = 1.0
		base.queue_redraw()
		relief.queue_redraw()
		aerial.queue_redraw()
	for n in [base, relief, aerial]:
		n.scale = Vector2(r, r)
		n.position = _view_px_center() - center() * k
	if is_instance_valid(overlay) and is_instance_valid(overlay.card): _place_mission(overlay.card)
	_place_pin()
	# Keep label positions as one canvas transform during a continuous drag or
	# pinch. Repacking every zoom event forces font shaping and canvas redraws.
	var label_ratio := k / _label_scale if _label_scale > 0.0 else 0.0
	var label_shift := (_label_center - center()) * k
	if _gesture and label_ratio >= 0.25 and label_ratio <= 4.0 and label_shift.length() < 128.0:
		labels.scale = Vector2(label_ratio, label_ratio)
		labels.position = _view_px_center() * (1.0 - label_ratio) + label_shift
	else:
		labels.scale = Vector2.ONE
		labels.position = Vector2.ZERO
		_label_center = center()
		_label_scale = k
		_layout_labels()
	var draw_view := view_rect()
	var expanded := draw_view.grow(draw_view.size.length() * 0.2)
	if not _base_view.encloses(draw_view) or _base_view.get_area() > expanded.get_area() * 4.0:
		_base_view = expanded
		base.queue_redraw()
	marker.queue_redraw()
	for c in get_children():  # foreign overlays that paint with to_map()
		if c is CanvasItem and c not in _widgets:
			c.queue_redraw()
	view_changed.emit()

func _place_weather():
	if is_instance_valid(_weather):
		_weather.visible = false
		_weather_slot.text = _weather.text

func _layout_directory(room: Rect2, keyboard: float):
	var side := panel.get_node("Side")
	if _guide:
		_shade.visible = panel.visible and _touch_layout()
		_shade.size = size
		if _shade.visible and search.visible and keyboard > 0:
			room.end.y = minf(room.end.y, size.y - keyboard - 6)
		# Keep at least one result reachable in landscape while typing.
		var compact := search.visible and room.size.y < 245
		side.get_node("Header").visible = not compact
		side.get_node("BikeTaxi").visible = room.size.y >= 320
		_tabs.visible = not compact
		_edit_back.visible = compact
		side.add_theme_constant_override("separation", 4 if compact else 6 if room.size.y < 460 else 10)
	else:
		side.add_theme_constant_override("separation", 4 if size.y < 640 else 6)
		whats_on.max_lines_visible = 2 if room.size.y < 650 else 4
		whats_on.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		side.get_node("Sub").visible = room.size.y >= 580
	panel.size = Vector2(minf(room.size.x, 400 if _guide else 328), room.size.y)
	panel.position = Vector2(room.end.x - panel.size.x, room.position.y)

func _relayout():
	if not world_rect.has_area() or not is_instance_valid(_mission): return
	_layout_controls(_safe_rect(), _keyboard)

# Safe bounds and keyboard height are in local map units. The keyboard
# covers the bottom inset too, so intersect its top with the safe area.
func _layout_controls(usable: Rect2, keyboard: float):
	canvas.position = Vector2.ZERO
	canvas.size = size
	var touch := _touch_layout()
	var room := usable.grow(-12 if touch else -16)
	_aer_credit.autowrap_mode = TextServer.AUTOWRAP_OFF
	if touch and _aer_credit.visible:
		_aer_credit.reset_size()
		if _aer_credit.size.x > room.size.x:
			_aer_credit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_aer_credit.size = Vector2(room.size.x, 0)
		_aer_credit.position = Vector2(room.get_center().x - _aer_credit.size.x * 0.5, room.end.y - _aer_credit.size.y)
		room.size.y -= _aer_credit.size.y + 6
	_room = room
	_layout_directory(room, keyboard)
	close_x.visible = not panel.visible
	if touch:
		for button in [close_x, guide_btn]:
			button.text = "" if room.size.x < 344 else button.accessibility_name
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if button.text == "" else HORIZONTAL_ALIGNMENT_LEFT
	close_x.reset_size()
	close_x.position = room.position if touch else Vector2(room.end.x - close_x.size.x, room.position.y)
	panel_toggle.visible = touch and not panel.visible
	guide_btn.visible = panel_toggle.visible
	if panel_toggle.visible:
		guide_btn.reset_size()
		guide_btn.position = Vector2(room.end.x - guide_btn.size.x, room.position.y)
		var span := guide_btn.position.x - close_x.get_rect().end.x
		panel_toggle.size = Vector2(minf(span - 16, 230), 48)
		panel_toggle.position = Vector2(close_x.get_rect().end.x + (span - panel_toggle.size.x) / 2, room.position.y)
	_mission.visible = panel_toggle.visible and is_instance_valid(overlay) and is_instance_valid(overlay.card) and overlay.card.visible
	if _mission.visible:
		_mission.text = overlay.title.text
		_mission.accessibility_name = "Mission: " + _mission.text
		_mission.position = room.position + Vector2(0, 56)
		var width := ART.bold().get_string_size(_mission.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 58
		_mission.size = Vector2(minf(width, minf(room.size.x - 58, 340)), 48)
	_place_weather()
	legend.reset_size()
	legend.position = room.position if touch else Vector2(room.position.x, room.end.y - legend.size.y)
	zoom_box.visible = not _pad_mode() and not (touch and panel.visible)
	zoom_box.vertical = not touch or room.size.x < 272 or (room.size.y >= 338 and room.size.x > 370)
	zoom_box.reset_size()
	zoom_box.position = room.end - Vector2(_panel_w(), 0) - zoom_box.size
	if not touch and _aer_credit:  # bottom centre of the map area, clear of the legend and the zoom buttons
		_aer_credit.reset_size()
		var cx := maxf((size.x - _panel_w() - _aer_credit.size.x) / 2.0, legend.position.x + legend.size.x + 12.0)  # right of the legend
		_aer_credit.position = Vector2(cx, room.end.y - _aer_credit.size.y)
	if pad_ui.visible: _layout_pad()
	_view()

func _notification(what):
	if what == NOTIFICATION_RESIZED:
		_relayout()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		# This is a full-screen map. Keep the 2D map and menus rendering, but
		# suspend the 3D viewport until play resumes; otherwise every downtown
		# building still submits draw calls behind the opaque paper canvas.
		if is_inside_tree():
			get_viewport().disable_3d = visible
		if not visible:
			if _tween: _tween.kill()
			_gesture = false
			_zoom_token += 1
			if _cluster_results: _filter()
			zoom = 1.0
			focus = Vector2.INF
			_first_look = false
			_pad_legend = false
			_set_pending(Vector2.INF, "")
			_touches.clear()
			_drag = {}
		elif world_rect.has_area():
			_pad_axes.clear()
			_pad_buttons.clear()
			for device in Input.get_connected_joypads():
				for axis in 6: _pad_axes[Vector2i(device,axis)] = Input.get_joy_axis(device,axis)
				for button in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:
					_pad_buttons[Vector2i(device,button)] = Input.is_joy_button_pressed(device,button)
			_whats_on()
			refresh_parks()
			_pad_layout_dirty = true  # apply even if the input device changes before the first frame
			_pad_search = false
			if is_instance_valid(search_pad): search_pad.visible = false
			if not aerial_on and aerial_available() and _settings().get("map_aerial", false):
				set_aerial(true, false)  # the saved choice (loaded on first open, not at boot)
			if focus == Vector2.INF: _frame_me()
			(func(): if _pad_layout_dirty: _apply_pad_mode()).call_deferred()  # one layout, whichever comes first: this or _process()

func _exit_tree():
	if _base_rid.is_valid():
		RenderingServer.free_rid(_base_rid)
		_base_rid = RID()
		_base_key = []
	if visible:
		get_viewport().disable_3d = false

# --- input: drag / wheel / pinch / tap ------------------------------------------------------------------

# Called first by ui/controller_ui.gd while the map is its screen; true = consumed.
# b36 (Deck: LB opened the map mid-concert and nothing closed it): the map closes itself on B / Esc (ui_cancel), Start
# (pause) and LB / M (map) before any panel or mini-game track under it (a concert lane owns B) can take the press;
# B still clears a pin first, and the search keyboard keeps B / Esc for itself.
func _input(e: InputEvent):
	if not visible or not is_visible_in_tree() or not e.is_pressed() or e.is_echo(): return
	var closer: bool = e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause") or e.is_action_pressed("map") \
		or (e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_B, JOY_BUTTON_START, JOY_BUTTON_LEFT_SHOULDER])
	if not closer: return
	# M is a map shortcut and also a common part of an address. Keep it
	# inside the active editor, including a physical keyboard on the Deck.
	if e is InputEventKey and e.unicode >= 32 and (_pad_search or search.is_editing()):
		Input.action_release("map")
		set_meta("closed_frame", Engine.get_process_frames())
		if _pad_search: _search_key_event(e)
		else:
			if search.has_selection(): search.delete_text(search.get_selection_from_column(), search.get_selection_to_column())
			search.insert_text_at_caret(char(e.unicode))
		get_viewport().set_input_as_handled()
		return
	if _touch_layout() and panel.visible and e.is_action_pressed("ui_cancel"):
		_close_directory()
		Input.action_release("pause")
		get_viewport().set_input_as_handled()
		return
	if _pad_search and (e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)):
		_close_pad_search()
		get_viewport().set_input_as_handled()
		return
	if _pad_legend and (e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)):
		_toggle_pad_legend(false)
		get_viewport().set_input_as_handled()
		return
	if (e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)) and pending != Vector2.INF:
		_set_pending(Vector2.INF, "")
		_update_hints()
		get_viewport().set_input_as_handled()
		return
	visible = false
	set_meta("closed_frame", Engine.get_process_frames())  # main.gd's LB / M toggle must not reopen it on this press
	for action in ["map", "pause", "ui_cancel"]: Input.action_release(action)
	_player()
	var m: Node = _main
	if m and "_pause_escape_frame" in m: m._pause_escape_frame = Engine.get_process_frames()  # this Start / Esc does not also open the pause menu
	get_viewport().set_input_as_handled()

func pad_input(e: InputEvent) -> bool:
	if not visible: return false
	# Co-op releases gameplay actions while menus own input. Keep map axes
	# independently so that safeguard cannot erase a held stick's panning.
	if e is InputEventJoypadMotion:
		_pad_axes[Vector2i(e.device,e.axis)] = e.axis_value
		return not _pad_search  # search keyboard keeps normal GUI stick navigation
	if e is InputEventJoypadButton:
		_pad_buttons[Vector2i(e.device,e.button_index)] = e.pressed
	if _pad_search and e is InputEventKey and e.pressed:
		return _search_key_event(e)
	if not _pad_was and e is InputEventKey and panel.visible:
		# Arrow keys and Tab move the caret / list focus, not the reticle.
		ControllerUI.pad_active = false
	if not (e is InputEventJoypadButton) or not e.pressed: return false
	ControllerUI.pad_active = true
	# main.gd polls actions (LB is also "map", the toggle): a button the map consumes must not reach them.
	for action in ["map", "jump", "use", "interact", "cycle_mode", "photo", "read_book", "hammock", "call_taxi", "quest_log", "bell"]:
		if e.button_index not in [JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_START] and e.is_action(action): Input.action_release(action)
	if _pad_search:
		match e.button_index:
			JOY_BUTTON_B: _close_pad_search()
			JOY_BUTTON_X: _type_back()
			JOY_BUTTON_Y: _type(" ")
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER: _toggle_search_focus()
			_: return false  # A and the D-pad drive the keyboard / results through normal GUI focus
		return true
	match e.button_index:
		JOY_BUTTON_A: _pad_select()
		JOY_BUTTON_B:
			if not pad_back(): return false  # ui/controller_ui.gd closes the map
		JOY_BUTTON_X: _center_on_me()
		JOY_BUTTON_Y: _open_pad_search()
		JOY_BUTTON_BACK: _toggle_pad_legend()
		JOY_BUTTON_LEFT_SHOULDER: return false  # b36: LB is the map toggle: LB again closes it (ui/controller_ui.gd back()); zoom is LT / RT
		JOY_BUTTON_RIGHT_SHOULDER:
			if not go_home_pin(): zoom_by(1.4, _view_px_center())  # no cottage yet: RT's zoom, one step
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT: pass  # held: panned in _process
		_: return false
	return true

func _gui_input(e: InputEvent):
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_pinch = 0.0
		if _touches.size() >= 2:
			_drag = {}
			_gesture = true
		elif _touches.is_empty() and _gesture:
			_gesture = false
			_view()
		accept_event()
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var k: Array = _touches.keys()
			var a: Vector2 = _touches[k[0]]
			var b: Vector2 = _touches[k[1]]
			var d := a.distance_to(b)
			var mid := (a + b) / 2.0
			if _pinch > 0.0:
				zoom_by(d / _pinch, mid)
				focus = center() - (mid - _pinch_mid) / _k()
				_view()
			_pinch = d
			_pinch_mid = mid
		accept_event()
	elif e is InputEventMagnifyGesture:
		_defer_zoom_finish()
		zoom_by(e.factor, e.position)
		accept_event()
	elif e is InputEventPanGesture:
		focus = center() + e.delta * 12.0 / _k()
		_view()
		accept_event()
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			_defer_zoom_finish()
			zoom_by(1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, e.position)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_drag = {"at": e.position, "c": center(), "moved": false}
				if e.double_click:
					_request_travel(to_world(e.position))  # double-click / double-tap: go now
					_drag = {}
			elif not _drag.is_empty():
				if not _drag.moved and _touches.size() < 2:
					_tap(e.position)
				elif _drag.moved:
					_gesture = false
					_view()
				_drag = {}
			accept_event()
	elif e is InputEventMouseMotion and not _drag.is_empty() and _touches.size() < 2:
		if _drag.moved or e.position.distance_to(_drag.at) > 7.0:
			_drag.moved = true
			_gesture = true
			focus = _drag.c - (e.position - _drag.at) / _k()
			_view()
		accept_event()

var _pinch_mid := Vector2.ZERO

func _defer_zoom_finish():
	_gesture = true
	_zoom_token += 1
	var token := _zoom_token
	get_tree().create_timer(0.15).timeout.connect(func():
		if token == _zoom_token and visible:
			_gesture = false
			_view())

func _tap(p: Vector2):
	if _marker_pin(p): return
	var label_point := labels.get_transform().affine_inverse() * p
	var hit := {}
	var nearest := INF
	for e in placed:
		var r: Rect2 = e.r
		var margin := maxf(7, (44 - r.size.y) / 2) if _touch_layout() else 6.0
		var dot := label_point.distance_squared_to(e.at) if e.has("tip") else INF
		if dot > 81 and not r.grow(margin).has_point(label_point): continue
		var d := minf(dot, label_point.distance_squared_to(label_point.clamp(r.position, r.end)))
		if d < nearest:
			hit = e
			nearest = d
	if hit.is_empty(): _set_pending(to_world(p), "")
	elif hit.members.size() > 1: expand(hit)
	else: _set_pending(hit.item.xz, hit.item.text)

# b36: a tap / the pad reticle on an overlay marker (home, a shortcut gate, a secret hint) pins it for Fast travel.
func _marker_pin(p: Vector2) -> bool:
	if not is_instance_valid(overlay) or not overlay.has_method("marker_at"): return false
	var m: Dictionary = overlay.marker_at(p - overlay.position, 18.0)
	if m.is_empty() or not (m.xz as Vector2).is_finite(): return false
	_set_pending(m.xz, str(m.label) if str(m.label) != "" else ("Home" if m.style == "home" else ""))
	return pending != Vector2.INF

# Home button (⌂, shown only once HOME's node reports a home): centre on it and pin it for Fast travel.
func go_home_pin() -> bool:
	if not is_instance_valid(overlay) or not overlay.has_method("home_marker"): return false
	var h: Dictionary = overlay.home_marker()
	if h.is_empty(): return false
	_look(false)
	_pick(h.travel, str(h.get("label", "Home")))
	return pending != Vector2.INF

var _home_poll := 0.0
func _tick_home_button(dt: float):
	_home_poll -= dt
	if _home_poll > 0.0 or not is_instance_valid(home_btn): return
	_home_poll = 1.0
	var on: bool = is_instance_valid(overlay) and overlay.has_method("home_marker") and not overlay.home_marker().is_empty()
	var mission := _touch_layout() and not panel.visible and is_instance_valid(overlay) and bool(overlay.card.visible)
	var events := get_node_or_null("/root/Events")
	var changed: bool = events and is_instance_valid(events.overlay) and events.active != _event_ids
	if changed: _whats_on()
	if changed or home_btn.visible != on or _mission.visible != mission or (mission and _mission.text != overlay.title.text):
		home_btn.visible = on
		_relayout()

# A cluster: zoom so its members spread out (at the closest zoom: list them in the side panel).
func expand(e: Dictionary):
	var bb := Rect2(e.members[0].xz, Vector2.ZERO)
	for m in e.members:
		bb = bb.expand(m.xz)
	if zoom >= ZOOM_MAX * 0.95:
		search.text = ""
		_cluster_results = true
		shown = e.members.map(func(m): return [m.text, m.xz])
		_results()
		if _pad_mode(): _open_pad_search()
		else: _open_directory("Places")
		return
	var fit := minf(size.x * 0.35 / maxf(bb.size.x * _k() / zoom, 1e-3), size.y * 0.35 / maxf(bb.size.y * _k() / zoom, 1e-3))
	_animate_to(bb.get_center(), clampf(maxf(fit, zoom * 2.2), zoom * 1.5, ZOOM_MAX))

# --- data ----------------------------------------------------------------------------------------------

func _player() -> Node3D:
	if _main == null:
		var n := get_parent()
		while n and not n.has_method("me"):
			n = n.get_parent()
		_main = n
	return _main.me() if _main else null

static func _ring_area(ring: Array) -> float:
	var a := 0.0
	for i in ring.size():
		var p: Array = ring[i]
		var q: Array = ring[(i + 1) % ring.size()]
		a += p[0] * q[1] - q[0] * p[1]
	return absf(a) / 2.0

func _font(role: String) -> Font:
	if not _fonts.has(role):
		match role:
			"poi": _fonts[role] = ART.body()
			"top": _fonts[role] = ART.heading()
			"hood": _fonts[role] = MENUS._face(MENUS.SOURCE_SANS, {"wght": 680}, 1)
			"pill": _fonts[role] = ART.bold()
	return _fonts[role]

func _add(text: String, xz: Vector2, kind: String, pri: float, band_: int, min_zoom := 0.0):
	if not FOCUS.contains(xz): return
	var role := "top" if kind == "top" else ("hood" if kind == "hood" else "poi")
	var fs := (17 if kind == "top" else (13 if kind == "hood" else 15)) + preload("res://ui/ui_size.gd").boost()  # b33: +2 at the Deck's Large UI
	var t := text.to_upper() if kind == "hood" else text
	var f := _font(role)
	var sz := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	items.append({"text": t, "name": text, "xz": xz, "kind": kind, "pri": pri, "band": band_, "w": sz.x, "h": f.get_height(fs), "size": fs, "font": f, "z": min_zoom})

# Label candidates, once: landmarks, parks, neighbourhoods, restaurants, kiosks, BCycle and Greenlink stops.
# b39 (PERF: the first open froze 230-310 ms): main.begin calls this under the loading still.
func warm():
	_prepare()
	_load_search()
	refresh_parks()
	for il in [park_items, list]:  # shape the park list and the search results now, not in the first open's draw
		if il and il.has_method("force_update_list_size"): il.force_update_list_size()
	if world_rect.has_area() and size.x > 0.0:  # the opening view's road / park geometry, so the first open only replays it
		_relayout()  # the side panel gets its width
		_frame_me()
		_drawn_k = _k()
		var dv := view_rect()
		_base_view = dv.grow(dv.size.length() * 0.2)
		_ensure_base()
		zoom = 1.0  # as after every closing
		focus = Vector2.INF
		_first_look = false

func _prepare():
	if _ready_data:
		return
	_ready_data = true
	for id in _lms:
		var l: Dictionary = _lms[id]
		var xz := Vector2(l.x, l.z)
		if id in TOP:
			_add(TOP_NAME.get(id, l.name), xz, "top", 100.0 - TOP.find(id), 0)
		elif id.begins_with("unity_park_") or l.get("statue") or id in ["reedy_river_falls", "liberty_bridge", "main_street"]:
			_add(l.name, xz, "landmark", 70.0, int(l.get("map_band", 2)))
		else:
			_add(l.name, xz, "landmark", 80.0, int(l.get("map_band", 1)))  # landmarks.json "map_band": 0 = wide zoom
		if l.has("map_icon") and not items.is_empty():
			items[-1]["icon"] = String(l.map_icon)
	var life: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	for v in life.homes + life.venues:
		_search_other.append({"name": v.name, "key": _search_key(v.name), "kind": "landmark", "xz": [v.x, v.z]})
	var story_places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	for id in story_places:
		var v: Dictionary = story_places[id]
		if v.get("map", false): _add(v.name,Vector2(v.xz[0],v.xz[1]),"landmark",78.0,1)
	var garden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/community.json"))
	_add(garden.name, Vector2(garden.center[0], garden.center[1]), "landmark", 85.0, 1)
	var rank := {"regional": 72.0, "community": 62.0, "neighborhood": 56.0, "pocket": 52.0}
	for pk in park_list:
		if pk.name in ["Paris Mountain State Park", "Falls Park", "Unity Park"]:
			continue  # already a top landmark
		_add(pk.display, Vector2(pk.c[0], pk.c[1]), "park", rank.get(pk["class"], 50.0) + minf(pk.get("area_ha", 0.0), 200.0) / 100.0, 1)
	for np in hoods.get("neighborhoods", []):
		var a := 0.0
		for ring in np.get("rings", []):
			a += _ring_area(ring)
		_add(np.name, Vector2(np.c[0], np.c[1]), "hood", a, 0)
	var names := {}
	if FileAccess.file_exists("res://data/content/restaurants.json"):
		var rj = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json"))
		for r in (rj.get("restaurants", []) if rj is Dictionary else []):
			names[r.id] = r.name
	var rs: Dictionary = hoods.get("restaurants", {})
	for id in rs:
		_add(names.get(id, String(id).capitalize()), Vector2(rs[id][0], rs[id][1]), "food", 30.0, 2, STREET_ZOOM)
	_player()
	var world: Node = _main.get_node_or_null("World") if _main else null
	if world and world.get("kiosks") is Array:
		for k in world.kiosks:
			_add("%s trail map" % k[2], k[1], "kiosk", 46.0, 2)
	for b in hoods.get("bcycle", []):
		_add("BCycle " + b.name, Vector2(b.xz[0], b.xz[1]), "stop", 42.0, 2)
	var seen := {}
	for rt in hoods.get("routes", []):
		var pts: Array = rt.get("pts", [])
		var acc := 0.0
		var i := 0
		for st in rt.get("stops", []):
			var s: float = st[0]
			while i < pts.size() - 2 and acc + Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i + 1][0], pts[i + 1][1])) < s:
				acc += Vector2(pts[i][0], pts[i][1]).distance_to(Vector2(pts[i + 1][0], pts[i + 1][1]))
				i += 1
			if pts.size() < 2:
				break
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var at := a.lerp(b, clampf((s - acc) / maxf(a.distance_to(b), 0.01), 0.0, 1.0))
			var nm: String = String(st[1]).trim_suffix(" (IB)").trim_suffix(" (OB)").trim_suffix(" IB").trim_suffix(" OB").trim_suffix(" (Northbound)").trim_suffix(" (Southbound)")
			if seen.has(nm):
				continue
			seen[nm] = true
			_add(nm, at, "stop", 38.0, 2, STREET_ZOOM)  # Greenlink: street level only
	items.sort_custom(func(a, b): return a.pri > b.pri)
	# base geometry, once, in world metres
	for p in w.get("parks", []):
		var pts := PackedVector2Array(p.map(func(q): return Vector2(q[0], q[1])))
		if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
			_polys.append([pts, "park"])
	for p in w.get("water", []):
		var pts := PackedVector2Array(p.map(func(q): return Vector2(q[0], q[1])))
		if pts.size() >= 3 and FOCUS.contains(pts[pts.size() / 2]) and not Geometry2D.triangulate_polygon(pts).is_empty():
			_polys.append([pts, "water"])
	for p in w.get("aprons", []):
		var pts := PackedVector2Array(p.map(func(q): return Vector2(q[0], q[1])))
		if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
			_polys.append([pts, "air"])
	for r in w.get("roads", []):
		if r.pts.size() >= 2:
			var cl: String = r["class"]
			_lines.append([PackedVector2Array(r.pts.map(func(q): return Vector2(q[0], q[1]))), cl if cl in ["motorway", "trunk", "primary", "secondary", "tertiary"] else "minor"])
	for l in w.get("taxiways", []):
		if l.size() >= 2:
			_lines.append([PackedVector2Array(l.map(func(q): return Vector2(q[0], q[1]))), "taxi"])
	for l in w.get("runways", []):
		_lines.append([PackedVector2Array(l.pts.map(func(q): return Vector2(q[0], q[1]))), "runway"])
	for l in w.get("river", []):
		if l.size() >= 2 and FOCUS.contains(Vector2(l[l.size() / 2][0], l[l.size() / 2][1])):
			_lines.append([PackedVector2Array(l.map(func(q): return Vector2(q[0], q[1]))), "river"])
	for l in w.get("trail", []):
		if l.size() >= 2:
			_lines.append([PackedVector2Array(l.map(func(q): return Vector2(q[0], q[1]))), "trail"])
	if FileAccess.file_exists("res://data/focus.json"):
		var focus_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/focus.json"))
		if focus_data is Dictionary:
			for shape in focus_data.get("polygons", []):
				for ring in [shape.outer] + shape.get("holes", []):
					var outline := PackedVector2Array(ring.map(func(q): return Vector2(q[0], q[1])))
					if outline.size() >= 3:
						outline.append(outline[0])
						_focus_outlines.append(outline)
	for entry in _lines + _polys:
		var bounds := Rect2(entry[0][0], Vector2.ZERO)
		for point in entry[0]: bounds = bounds.expand(point)
		entry.append(bounds.grow(1.0))
	_make_relief()

# --- relief: the heightmap (every 10th pixel, ~40 m) as a half-float texture, hill-shaded in a shader -------

var _relief_tex: Texture2D
const RELIEF_SHADER := """shader_type canvas_item;
uniform vec2 texel;          // 1 / texture size
uniform float step_m = 40.0; // metres per texel
uniform vec4 lo : source_color;
uniform vec4 hi : source_color;
uniform vec4 outside : source_color;
uniform sampler2D focus_mask : filter_linear, repeat_disable;
void fragment() {
	float h = texture(TEXTURE, UV).r;
	float hx = (texture(TEXTURE, UV + vec2(texel.x, 0.0)).r - texture(TEXTURE, UV - vec2(texel.x, 0.0)).r) / (2.0 * step_m);
	float hy = (texture(TEXTURE, UV + vec2(0.0, texel.y)).r - texture(TEXTURE, UV - vec2(0.0, texel.y)).r) / (2.0 * step_m);
	vec3 n = normalize(vec3(-hx * 3.0, -hy * 3.0, 1.0));
	float d = dot(n, normalize(vec3(-0.55, -0.65, 0.6)));
	vec3 col = mix(lo.rgb, hi.rgb, smoothstep(-20.0, 300.0, h));
	col *= mix(0.8, 1.05, clamp(d / 0.72, 0.0, 1.0));
	float c = h / 25.0;
	float line = 1.0 - clamp(abs(fract(c - 0.5) - 0.5) / max(fwidth(c), 1e-4), 0.0, 1.0);
	float major = 1.0 - clamp(abs(fract(c / 4.0 - 0.5) - 0.5) / max(fwidth(c / 4.0), 1e-4), 0.0, 1.0);
	col = mix(col, col * vec3(0.84, 0.8, 0.74), max(line * 0.35, major * 0.55));
	float feather = texture(focus_mask, UV).r;
	COLOR = vec4(mix(outside.rgb, col, feather), 1.0);
}
"""

func _make_relief():
	var world: Node = _main.get_node_or_null("World") if _main else null
	var t = world.get("terrain") if world else null
	if t == null or t.get("img") == null:
		return
	var img: Image = t.img
	var stride := 10
	var cw := img.get_width() / stride
	var ch := img.get_height() / stride
	var data := PackedFloat32Array()
	data.resize(cw * ch)
	for j in ch:
		for i in cw:
			data[j * cw + i] = img.get_pixel(i * stride, j * stride).r
	var small := Image.create_from_data(cw, ch, false, Image.FORMAT_RF, data.to_byte_array())
	small.convert(Image.FORMAT_RH)
	_relief_tex = ImageTexture.create_from_image(small)
	var m := MENUS._shader(RELIEF_SHADER)
	m.set_shader_parameter("texel", Vector2(1.0 / cw, 1.0 / ch))
	m.set_shader_parameter("step_m", t.px * stride)
	m.set_shader_parameter("lo", PAPER_LO)
	m.set_shader_parameter("hi", PAPER_HI)
	m.set_shader_parameter("outside", PAPER_OUT)
	m.set_shader_parameter("focus_mask", load("res://data/map_focus_mask.png"))
	relief.material = m
	relief.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

static func aerial_available() -> bool:
	return FileAccess.file_exists(AERIAL + ".png") or ResourceLoader.exists(AERIAL + ".png")

static func _settings() -> Dictionary:
	var st = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return st if st is Dictionary else {}

func set_aerial(on: bool, save := true):
	if on and _aer.is_empty():
		for p in [AERIAL, AERIAL_CORE]:
			if not ((ResourceLoader.exists(p + ".png") or FileAccess.file_exists(p + ".png")) and FileAccess.file_exists(p + ".json")):
				continue
			var img = load(p + ".png")  # the Image importer (.png.import); not imported yet -> the file itself
			if img is Texture2D:
				img = img.get_image()
			if not img is Image and FileAccess.file_exists(p + ".png"):
				img = Image.load_from_file(ProjectSettings.globalize_path(p + ".png"))
			if not img is Image:
				continue
			var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p + ".json"))
			if _mobile:
				img.shrink_x2()  # 16 / 4 m: a quarter of the VRAM
			img.generate_mipmaps()
			_aer.append([ImageTexture.create_from_image(img), Rect2(Vector2(m.top_left_x_m, m.top_left_z_m), Vector2(m.cols, m.rows) * float(m.px_m))])
	aerial_on = on and not _aer.is_empty()
	aerial.visible = aerial_on
	relief.visible = not aerial_on
	_aer_credit.visible = aerial_on
	if aerial_btn:  # on: the gold ring of a pressed control
		var sb: StyleBoxFlat = aerial_btn.get_theme_stylebox("normal").duplicate()
		sb.border_color = ACCENT if aerial_on else Color(ACCENT, 0.45)
		sb.set_border_width_all(2 if aerial_on else 1)
		aerial_btn.add_theme_stylebox_override("normal", sb)
	if save:
		var st := _settings()
		st.map_aerial = aerial_on
		FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(st))
	base.queue_redraw()
	aerial.queue_redraw()
	_relayout()

func _draw_aerial():
	var k := _drawn_k
	for e in _aer:
		aerial.draw_texture_rect(e[0], Rect2(e[1].position * k, e[1].size * k), false)

func _draw_relief():
	var k := _drawn_k
	var r := Rect2(world_rect.position * k, world_rect.size * k)
	if _relief_tex:
		relief.draw_texture_rect(_relief_tex, r, false)
	else:
		relief.draw_rect(r, PAPER_LO)

# --- base map: drawn at _drawn_k px/m (points pre-scaled so line widths and anti-aliasing are in pixels) ----

func _draw_line_batch(paths: Array, k: float, color: Color, width: float, aa := false):
	if paths.is_empty():
		return
	var pairs := PackedVector2Array()
	for path: PackedVector2Array in paths:
		for i in range(path.size() - 1):
			pairs.append(path[i] * k)
			pairs.append(path[i + 1] * k)
	if not pairs.is_empty():
		_base_ops.append(["multi", pairs, color, width, aa])

# b39 (PERF: every map open spent ~35 ms here): Godot redraws a CanvasItem whenever it becomes visible, so the base
# geometry lives on our own child canvas item (RenderingServer), built once per view (zoom step, view box, band,
# aerial, data) and simply kept while the map is closed and reopened. The base node itself draws nothing.
var _base_ops: Array = []
var _base_key := []
var _base_rid := RID()
func _draw_base():
	if visible: _ensure_base()

func _ensure_base():
	var k := _drawn_k
	if k <= 0.0 or not is_inside_tree():
		return
	var rs := RenderingServer
	if not _base_rid.is_valid():
		_base_rid = rs.canvas_item_create()
		rs.canvas_item_set_parent(_base_rid, base.get_canvas_item())
	var key := [k, _base_view, band(), aerial_on, _lines.size(), _polys.size(), _focus_outlines.size()]
	if key == _base_key:
		return
	_base_key = key
	_base_ops = []
	_build_base(k)
	rs.canvas_item_clear(_base_rid)
	for op in _base_ops:
		match op[0]:
			"multi": rs.canvas_item_add_multiline(_base_rid, op[1], PackedColorArray([op[2]]), op[3], op[4])
			"poly": rs.canvas_item_add_polygon(_base_rid, op[1], PackedColorArray([op[2]]))
			"line": rs.canvas_item_add_polyline(_base_rid, op[1], PackedColorArray([op[2]]), op[3], op[4])
	_base_ops = []

func _build_base(k: float):
	var xf := Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO)
	var b := band()
	var lines := _lines.filter(func(e): return _base_view.intersects(e[2]))
	var polys := _polys.filter(func(e): return _base_view.intersects(e[2]))
	var groups := {}
	for e in lines:
		groups.get_or_add(e[1], []).append(e[0])
	var near := k > 0.4  # close zoom: everything a touch bolder
	for e in polys:
		if aerial_on:
			continue  # the photo shows parks, water and aprons itself
		var pts: PackedVector2Array = xf * e[0]
		var col: Color = {"park": PARK, "water": WATER, "air": AIR}[e[1]]
		_base_ops.append(["poly", pts, col])
		if e[1] != "air":
			var ring := pts.duplicate()
			ring.append(pts[0])
			_base_ops.append(["line", ring, PARK_EDGE if e[1] == "park" else WATER_EDGE, 1.0 if near else -1.0, near])
	var minor_a: float = [0.45, 0.8, 1.0][b]
	var widths := {"motorway": 3.4, "trunk": 3.0, "primary": 2.5, "secondary": 2.0, "tertiary": 1.4}
	# Batch independent road segments by style. Thousands of individual
	# draw_polyline submissions made continuous zoom stall on the M1.
	if not aerial_on:
		_draw_line_batch(groups.get("minor", []), k, Color(ROAD, minor_a), 1.0 if b == 2 else -1.0, b == 2)
	_draw_line_batch(groups.get("taxi", []), k, Color(ROAD, 0.6), -1.0)
	_draw_line_batch(groups.get("river", []), k, WATER_EDGE, maxf(3.4, 22.0 * k) + 1.4, true)
	_draw_line_batch(groups.get("runway", []), k, ROAD_CASE, maxf(3.0, 30.0 * k) + 1.2, true)
	for kind in widths:
		if b > 0 or kind != "tertiary":
			_draw_line_batch(groups.get(kind, []), k, Color(ROAD_CASE, 0.9), widths[kind] * (1.3 if near else 1.0) + 1.3, true)
	_draw_line_batch(groups.get("river", []), k, WATER, maxf(2.2, 22.0 * k), true)
	_draw_line_batch(groups.get("runway", []), k, Color("#E9DDC5"), maxf(1.8, 30.0 * k), true)
	for kind in widths:
		if b > 0 or kind != "tertiary":
			_draw_line_batch(groups.get(kind, []), k, ROAD, widths[kind] * (1.3 if near else 1.0), true)
	_draw_line_batch(groups.get("tertiary", []), k, Color(ROAD, 0.85), -1.0)
	var tw := 3.2 if b == 0 else (4.0 if b == 1 else 5.0)
	_draw_line_batch(groups.get("trail", []), k, Color(TRAIL_CASE, 0.75), tw + 2.6, true)
	_draw_line_batch(groups.get("trail", []), k, TRAIL, tw, true)
	if b == 0:
		_draw_line_batch(_focus_outlines, k, Color(TRAIL_CASE, 0.38), 1.9, true)

# --- labels ----------------------------------------------------------------------------------------------

# Label box for a point in one of four positions around its dot (0 right, 1 left, 2 above, 3 below); the box
# includes the dot, is at least 20 px tall and 50 px wide (room for a cluster pill inside it).
func _poi_rect(it: Dictionary, at: Vector2, pos := 0) -> Rect2:
	var h := maxf(it.h, 28.0 if _touch_layout() else 20.0)
	var wd := maxf(it.w + 20.0, 50.0)
	match pos:
		1: return Rect2(at.x + 7.0 - wd, at.y - h / 2.0, wd, h)
		2: return Rect2(at.x - wd / 2.0, at.y - h - 2.0, wd, h + 8.0)
		3: return Rect2(at.x - wd / 2.0, at.y - 6.0, wd, h + 8.0)
	return Rect2(at.x - 7.0, at.y - h / 2.0, wd, h)

# A touch cluster has a visible, bounded footprint. Reclaim the unused
# width of the old name, so tapping blank paper still picks that spot.
func _cluster(entry: Dictionary, it: Dictionary, touch: bool):
	entry.members.append(it)
	if not touch or entry.members.size() != 2: return
	var r: Rect2 = entry.r
	var at: Vector2 = entry.at
	var left := clampf(at.x - 22, r.position.x, r.end.x - 44)
	var top := clampf(at.y - 14, r.position.y, r.end.y - 28)
	entry.r = Rect2(left, top, 44, 28)

func _reserved_labels() -> Array:
	var avoid := []
	for c in [panel, legend, zoom_box, panel_toggle, guide_btn, close_x, pin_card, _mission, _aer_credit, hint_bar]:
		if c.is_visible_in_tree(): avoid.append(c.get_rect().grow(6))
	if is_instance_valid(overlay) and is_instance_valid(overlay.card) and overlay.card.get_parent() == overlay and overlay.card.is_visible_in_tree():
		avoid.append(overlay.card.get_rect().grow(6))
	if pending.is_finite():
		avoid.append(Rect2(to_map(pending) - Vector2(12, 36), Vector2(24, 42)))
	return avoid

var _home_box := Rect2()

func _layout_home(avoid: Array, vis: Rect2):
	_home_box = Rect2()
	if not is_instance_valid(overlay): return
	overlay.home_offset = Vector2.ZERO
	if not home_btn.visible: return
	var home: Dictionary = overlay.home_marker()
	if home.is_empty(): return
	var at := to_map(Vector2(home.pos.x, home.pos.z) if home.pos is Vector3 else home.pos)
	var width := ART.bold().get_string_size(home.label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 26
	_home_box = Rect2(at - Vector2(width / 2, 15), Vector2(width, 60))
	# When the rider stands on the cottage, put its badge to one side.
	# A short line still marks the exact location.
	if vis.has_point(at) and avoid.any(func(q): return q.intersects(_home_box)):
		for shift in [Vector2(-86, 0), Vector2(86, 0), Vector2(0, -70), Vector2(0, 64)]:
			var box := Rect2(_home_box.position + shift, _home_box.size)
			if not vis.encloses(box) or avoid.any(func(q): return q.intersects(box)): continue
			_home_box = box
			overlay.home_offset = shift
			break
	avoid.append(_home_box)
	overlay.queue_redraw()

var _event_ids := []
var _event_labels := []

func _layout_events(avoid: Array, vis: Rect2):
	_event_labels.clear()
	var events := get_node_or_null("/root/Events")
	if not events or not is_instance_valid(events.overlay): return
	_event_ids = events.active.duplicate()
	var font: Font = events.overlay.get_theme_default_font()
	for id in _event_ids:
		var mark: Dictionary = events.defs.get(id, {}).get("marker", {})
		if mark.is_empty(): continue
		var at := to_map(events.xz_of(mark.at, mark.get("offset")))
		if not vis.has_point(at): continue
		avoid.append(Rect2(at - Vector2(9, 11), Vector2(18, 22)))
		_event_labels.append({"at": at, "text": mark.label, "r": Rect2()})
	for note in _event_labels:
		var width := font.get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 4
		for dy in [0, -28, 28, -56, 56]:
			for dx in [10, -10 - width]:
				var r := Rect2(note.at + Vector2(dx, dy - 12), Vector2(width, 24))
				if not vis.encloses(r) or avoid.any(func(q): return q.intersects(r)): continue
				note.r = r
				avoid.append(r.grow(2))
				break
			if note.r.has_area(): break

func _paint_events(o: Control, native: Callable):
	# During live pan and zoom, the event overlay already tracks the map.
	# Repack its names only once the gesture ends.
	if _gesture or _event_ids != native.get_object().active:
		native.call(o)
		return
	var font := o.get_theme_default_font()
	for note in _event_labels:
		var at: Vector2 = note.at
		var r: Rect2 = note.r
		if r.has_area():
			var point := at.clamp(r.position, r.end)
			if point.distance_to(at) > 15: o.draw_line(at, point, Color("a3283f"), 1.3, true)
			var baseline := r.position + Vector2(2, 17)
			o.draw_string_outline(font, baseline, note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, TEXT)
			o.draw_string(font, baseline, note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("a3283f"))
		o.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(7, 0), at + Vector2(0, 9), at + Vector2(-7, 0)]), Color("e8546b"))

# At county scale several major landmarks can occupy the same few
# pixels as the rider. A short leader can move the name onto free paper.
# Keep the dot and the tap destination at the actual landmark.
func _callout(it: Dictionary, at: Vector2, vis: Rect2, reserved: Array) -> bool:
	const DIRS := [
		Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
		Vector2(-0.8, -0.6), Vector2(0.8, -0.6), Vector2(-0.8, 0.6), Vector2(0.8, 0.6),
	]
	for distance in [26, 48, 72, 96]:
		for dir in DIRS:
			var tip: Vector2 = at + dir * distance
			var pos := 1 if dir.x < 0 else 0 if dir.x > 0 else 2 if dir.y < 0 else 3
			var r := _poi_rect(it, tip, pos)
			if not vis.encloses(r) or reserved.any(func(q): return q.intersects(r)): continue
			if placed.any(func(e): return e.r.grow(PAD).intersects(r)): continue
			placed.append({"r": r, "at": at, "tip": tip, "item": it, "members": [it], "pos": pos})
			return true
	return false

func _layout_labels():
	placed.clear()
	if not visible:
		return
	var bd := band()
	var touch := _touch_layout()
	var vis := _room.grow(7) if _room.has_area() else Rect2(Vector2.ZERO, size)
	var me := _player()
	var reserved := _reserved_labels()
	if me:  # keep the "You are here" marker and its caption clear
		var at := to_map(Vector2(me.global_position.x, me.global_position.z))
		reserved.append(Rect2(at - Vector2(48, 18), Vector2(96, 58)))
	_layout_home(reserved, vis)
	_layout_events(reserved, vis)
	for it in items:  # points by priority: try four spots around the dot; clusters form where all collide
		if it.kind == "hood" or it.band > bd or zoom < it.z:
			continue
		var at := to_map(it.xz)
		if not vis.has_point(at):
			continue
		var hit := -1
		var done := false
		for j in placed.size():  # near an existing cluster: join it rather than crowd it
			if placed[j].members.size() > 1 and placed[j].r.grow(16.0).has_point(at):
				hit = j
				break
		if hit >= 0:
			_cluster(placed[hit], it, touch)
			continue
		for pos in 4:
			var r := _poi_rect(it, at, pos)
			var clash := -1
			if not vis.encloses(r): continue
			if reserved.any(func(q): return q.intersects(r)):
				continue
			for j in placed.size():
				if placed[j].r.grow(PAD).intersects(r):
					clash = j
					break
			if clash < 0:
				placed.append({"r": r, "at": at, "item": it, "members": [it], "pos": pos})
				done = true
				break
			# A headline place like Falls Park keeps its name and can be
			# pinned directly, even when a dozen smaller stops surround it.
			if hit < 0 and (not touch or placed[clash].item.kind != "top"):
				hit = clash
		if not done and bd == 0 and it.kind == "top":
			done = _callout(it, at, vis, reserved)
		if not done and hit >= 0:
			_cluster(placed[hit], it, touch)
	var neighborhoods := {}
	for it in items:  # neighbourhood names fill what is left, largest first
		if it.kind != "hood" or neighborhoods.has(it.text):
			continue
		var at := to_map(it.xz)
		if not vis.has_point(at):
			continue
		var r := Rect2(at.x - it.w / 2.0 - 4.0, at.y - it.h / 2.0, it.w + 8.0, it.h)
		if not vis.encloses(r): continue
		var free := not reserved.any(func(q): return q.intersects(r))
		for e in placed:
			if e.r.grow(4.0).intersects(r):
				free = false
				break
		if free:
			neighborhoods[it.text] = true
			placed.append({"r": r, "at": at, "item": it, "members": [it], "pos": -1})
	labels.queue_redraw()

# Counts and overlaps for checks: {band, labels, clusters, kinds: {kind: n}, worst_overlap}.
func label_stats() -> Dictionary:
	var kinds := {}
	var clusters := 0
	for e in placed:
		if e.members.size() > 1:
			clusters += 1
			kinds["cluster"] = kinds.get("cluster", 0) + 1
		else:
			kinds[e.item.kind] = kinds.get(e.item.kind, 0) + 1
	var worst := 0.0
	var on := placed.filter(func(e): return Rect2(Vector2.ZERO, size).intersects(e.r))
	for i in on.size():
		for j in range(i + 1, on.size()):
			var a: Rect2 = on[i].r
			var b: Rect2 = on[j].r
			if a.intersects(b):
				worst = maxf(worst, a.intersection(b).get_area() / minf(a.get_area(), b.get_area()))
	return {"band": band(), "labels": on.size(), "clusters": clusters, "kinds": kinds, "worst_overlap": worst}

var _pill_sb: StyleBoxFlat
func _pill_box() -> StyleBoxFlat:
	if _pill_sb == null:
		_pill_sb = ART.sign(INK, 10, 0, 0)
		_pill_sb.shadow_color = Color(0, 0, 0, 0.25)
		_pill_sb.shadow_size = 4
	return _pill_sb

func _draw_labels():
	var halo := Color(TEXT, 0.96)
	for e in placed:
		if not e.has("tip"): continue
		labels.draw_line(e.at, e.tip, halo, 4, true)
		labels.draw_line(e.at, e.tip, Color(INK, 0.7), 1.5, true)
	for e in placed:
		var it: Dictionary = e.item
		var at: Vector2 = e.at
		if e.members.size() > 1:  # cluster pill, inside the lead's label box
			var n := str(e.members.size())
			var f := _font("pill")
			if _touch_layout():
				var box: Rect2 = e.r
				labels.draw_style_box(_pill_box(), box)
				var dots := [Vector2(9, 17), Vector2(16, 17), Vector2(12.5, 11)]
				for i in 3:
					labels.draw_circle(box.position + dots[i], 3, KIND_COL.get(e.members[i % e.members.size()].kind, TEXT), true, -1, true)
				labels.draw_string(f, box.position + Vector2(19, 20), n, HORIZONTAL_ALIGNMENT_CENTER, 22, 16, GOLD)
				continue
			var tw := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var pw := maxf(tw + 26.0, 30.0)
			var r: Rect2 = e.r
			var pr := Rect2(r.position.x, r.get_center().y - 10.0, pw, 20.0)
			match e.pos:
				1: pr.position.x = r.end.x - pw
				2: pr.position = Vector2(at.x - pw / 2.0, r.end.y - 20.0)
				3: pr.position = Vector2(at.x - pw / 2.0, r.position.y)
			labels.draw_style_box(_pill_box(), pr)
			for d in 3:  # a little stack of dots: "several places"
				labels.draw_circle(pr.position + Vector2(8.0 + d * 1.5, 10.0 - d * 2.2 + 2.0), 2.4, Color(KIND_COL.get(e.members[d % e.members.size()].kind, TEXT), 1.0))
			labels.draw_string(f, Vector2(pr.position.x + 16.0, pr.position.y + 15.0), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
			continue
		var f: Font = it.font
		var fs: int = it.size
		if it.kind == "hood":
			var p := Vector2(at.x - it.w / 2.0, at.y + f.get_ascent(fs) * 0.5 - 1.0)
			labels.draw_string_outline(f, p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, halo)
			labels.draw_string(f, p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ART.INK)
			continue
		var col: Color = KIND_COL.get(it.kind, TEXT)
		var dr := 5.0 if it.kind == "top" else 3.6
		labels.draw_circle(at + Vector2(0, 1), dr + 1.6, Color(INK, 0.45))
		labels.draw_circle(at, dr + 1.2, Color(INK, 0.85))
		labels.draw_circle(at, dr, col)
		at = e.get("tip", at)
		var p := Vector2(at.x + dr + 5.0, at.y + f.get_ascent(fs) * 0.5 - 1.5)
		match e.pos:
			1: p.x = at.x - dr - 5.0 - it.w
			2: p = Vector2(at.x - it.w / 2.0, at.y - dr - 4.0 - f.get_descent(fs))
			3: p = Vector2(at.x - it.w / 2.0, at.y + dr + 3.0 + f.get_ascent(fs))
		labels.draw_string_outline(f, p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, halo)
		labels.draw_string(f, p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ART.INK)

# --- you are here + the pending pin ---------------------------------------------------------------------

func _you(ci: CanvasItem, at: Vector2, yaw: float, k := 1.0, tint := GOLD):
	ART.rider(ci, at, -yaw, k, tint)

# b51 (Bennett: "the map needs all players"): everyone riding with you, besides "You": local co-op players 2-4 in their
# colors (P2 Guest, P3 Slot 2) and online friends by name, each with its heading. A rider off the visible map gets an
# arrow on the map's edge pointing at them, with the label. party() is also read by checks.
const ONLINE_TINT := Color("#5FB3E0")
func party() -> Array:
	var out := []
	if _main == null: _player()
	if _main == null: return out
	var me := _player()
	for r in get_tree().get_nodes_in_group("coop_riders"):
		if not is_instance_valid(r) or not r.is_inside_tree(): continue
		var idx: int = int(r.get("coop_index"))
		var label := "P%d" % idx
		var co = _main.get("coop")
		if co:
			for m in co.members:
				if m.rider == r: label = "P%d %s" % [idx, "Guest" if int(m.slot) == 0 else "Slot %d" % int(m.slot)]
		out.append({"node": r, "label": label, "tint": r.get_meta("coop_color", TEXT)})
	var net := get_node_or_null("/root/Net")
	if _main.get("players"):
		for r in _main.players.get_children():
			if r == me or not (r is Node3D): continue
			var nm: String = str(net.names.get(r.name.to_int(), "Friend")) if net and net.get("names") is Dictionary else "Friend"
			out.append({"node": r, "label": nm, "tint": ONLINE_TINT})
	return out

func _draw_party(you_label: bool):
	var p := _player()
	var friends := party()
	var view := Rect2(Vector2.ZERO, marker.size if marker.size != Vector2.ZERO else size).grow(-28.0)
	var has_coop := get_tree().get_nodes_in_group("coop_riders").size() > 0
	var riders: Array = []
	if p and you_label:
		var pat := to_map(Vector2(p.global_position.x, p.global_position.z))
		var full := "YOU ARE HERE" if friends.is_empty() else ("P1 · YOU" if has_coop else "YOU")
		var tag := "P1" if has_coop else "YOU"
		riders.append({"at": pat, "full": full, "tag": tag, "tint": GOLD, "off": false, "order": 1})
	for q in friends:
		var r: Node3D = q.node
		var at := to_map(Vector2(r.global_position.x, r.global_position.z))
		var full: String = String(q.label).to_upper()
		var idx: int = int(r.get("coop_index")) if r.get("coop_index") != null else 0
		var tag := ("P%d" % idx) if idx > 0 else full
		var tint: Color = q.tint
		var off := false
		if view.has_point(at):
			_you(marker, at, r.rotation.y, 0.8, tint)
		else:  # an arrow on the edge, toward them
			var c := view.get_center()
			var d := (at - c)
			var s := INF
			if absf(d.x) > 0.001: s = minf(s, (view.size.x * 0.5) / absf(d.x))
			if absf(d.y) > 0.001: s = minf(s, (view.size.y * 0.5) / absf(d.y))
			var e := c + d * minf(s, 1.0)
			var dir := d.normalized()
			var side := Vector2(dir.y, -dir.x)
			marker.draw_circle(e, 13.0, Color(INK, 0.8))
			marker.draw_colored_polygon(PackedVector2Array([e + dir * 11.0, e - dir * 6.0 + side * 8.0, e - dir * 6.0 - side * 8.0]), tint)
			at = e
			off = true
		riders.append({"at": at, "full": full, "tag": tag, "tint": tint, "off": off, "order": idx if idx > 0 else 100})
	if p:
		_you(marker, to_map(Vector2(p.global_position.x, p.global_position.z)), p.rotation.y)
	_draw_party_labels(riders, view)

func _draw_party_labels(riders: Array, view: Rect2):
	var f := _font("pill")
	var fs := 14
	var line_h := 18.0
	var max_w := 190.0
	var sep := " · "
	var sep_w := f.get_string_size(sep, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var groups: Array = []
	for item in riders:
		var merged := false
		for g in groups:
			if g.off == item.off and (item.at as Vector2).distance_to(g.anchor as Vector2) <= 24.0:
				g.items.append(item)
				merged = true
				break
		if not merged:
			groups.append({"anchor": item.at, "off": item.off, "items": [item]})
	var occupied := _reserved_labels()
	if _home_box.has_area(): occupied.append(_home_box)
	for note in _event_labels:
		if note.r.has_area(): occupied.append(note.r)
	var used: Array[Rect2] = []
	for g in groups:
		var items: Array = g.items
		items.sort_custom(func(a, b): return int(a.order) < int(b.order) if int(a.order) != int(b.order) else String(a.tag) < String(b.tag))
		var lines: Array = []
		if items.size() == 1:
			var w := f.get_string_size(String(items[0].full), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			lines.append({"w": w, "segs": [{"text": String(items[0].full), "tint": items[0].tint, "w": w}]})
		else:
			var cur := {"w": 0.0, "segs": []}
			for it in items:
				var tw := f.get_string_size(String(it.tag), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var add_w := tw + (sep_w if not cur.segs.is_empty() else 0.0)
				if not cur.segs.is_empty() and cur.w + add_w > max_w:
					lines.append(cur)
					cur = {"w": 0.0, "segs": []}
				if not cur.segs.is_empty():
					cur.segs.append({"text": sep, "tint": TEXT, "w": sep_w})
					cur.w += sep_w
				cur.segs.append({"text": String(it.tag), "tint": it.tint, "w": tw})
				cur.w += tw
			if not cur.segs.is_empty(): lines.append(cur)
		var bw := 0.0
		for ln in lines: bw = maxf(bw, float(ln.w))
		var bh := float(lines.size()) * line_h
		var anchor: Vector2 = g.anchor
		var on_view := view.grow(28.0).has_point(anchor)
		var x := anchor.x - bw * 0.5
		var y := anchor.y + (28.0 if g.off else 32.0)
		if on_view:
			x = clampf(x, view.position.x, maxf(view.position.x, view.end.x - bw))
			if y + bh - line_h > view.end.y: y = anchor.y - 18.0 - (bh - line_h)
		var rect := Rect2(x - 3.0, y - 14.0, bw + 6.0, bh + 4.0)
		# The destination pin, home or an event can be directly under the
		# rider. Prefer the other side of the arrow in that case.
		if occupied.any(func(r: Rect2): return r.intersects(rect)):
			var above := Rect2(Vector2(rect.position.x, anchor.y - bh - 20), rect.size)
			if view.encloses(above) and not occupied.any(func(r: Rect2): return r.intersects(above)):
				rect = above
				y = rect.position.y + 14
		var tries := 0
		while tries < 8 and used.any(func(r: Rect2): return r.intersects(rect)):
			y += line_h
			if on_view and y + bh - line_h > view.end.y:
				y = anchor.y - 18.0 - (bh - line_h) - float(tries) * line_h
			rect = Rect2(x - 3.0, y - 14.0, bw + 6.0, bh + 4.0)
			tries += 1
		used.append(rect)
		for i in lines.size():
			var ln: Dictionary = lines[i]
			var px := x + (bw - float(ln.w)) * 0.5
			var py := y + float(i) * line_h
			var ox := px
			for seg in ln.segs:
				marker.draw_string_outline(f, Vector2(ox, py), seg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, INK)
				ox += float(seg.w)
			for seg in ln.segs:
				marker.draw_string(f, Vector2(px, py), seg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, seg.tint)
				px += float(seg.w)

func _draw_marker():
	_player()
	if _main and _main.content:
		for mark in _main.content.story_marks():
			var at := to_map(mark.xz)
			ART.destination(marker, at, 7)
	if pending != Vector2.INF:
		var at := to_map(pending)
		marker.draw_line(at, at + Vector2(0, -20), Color(INK, 0.8), 2.0, true)
		marker.draw_circle(at, 3.0, Color(INK, 0.8))
		ART.destination(marker, at + Vector2(0, -24), 7)
	if _player():
		_draw_party(true)

var _me_at := Vector2.INF
var _party_t := 0.0
var home_btn: Button
func _process(_dt):
	if not visible:
		return
	_sync_travel_option()
	if _guide:
		var height := 0.0
		if search.is_visible_in_tree() and search.has_focus() and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			height = maxf(0, DisplayServer.virtual_keyboard_get_height()) * size.y / maxf(1, get_window().size.y)
		if not is_equal_approx(height, _keyboard):
			_keyboard = height
			_layout_directory(_room, _keyboard)
	_tick_home_button(_dt)
	if _pad_layout_dirty or _pad_mode() != _pad_was: _apply_pad_mode()
	if _pad_mode() and not _pad_search: _pad_tick(_dt)
	var p := _player()
	_party_t -= _dt
	if _party_t <= 0.0:  # b51: friends move while player 1 stands still
		_party_t = 0.2
		if not party().is_empty(): marker.queue_redraw()
	if p:  # redraw the marker only when the rider moves (the map is usually opened standing still)
		var xz := Vector2(p.global_position.x, p.global_position.z)
		if xz.distance_to(_me_at) > 0.5:
			_me_at = xz
			_pin_detail()
			marker.queue_redraw()

# --- lists -----------------------------------------------------------------------------------------------

var _park_shown := []
func _rider_xz() -> Vector2:
	var p := _player()
	return Vector2(p.global_position.x, p.global_position.z) if p else Vector2.INF

func _refresh_rows():
	if not list is PLACE_ROWS: return
	var origin := _rider_xz()
	list.fill(shown, origin, _area_near)
	park_items.fill(_park_shown, origin, _area_near)

func _results():
	search.placeholder_text = "Nearby places" if _cluster_results else "Search an address or place"
	if _clear_search: _clear_search.visible = _cluster_results or not search.text.is_empty()
	if _all_places: _all_places.visible = _cluster_results and search.visible
	_no_matches.visible = search.visible and shown.is_empty()
	list.visible = search.visible and not shown.is_empty()
	if list is PLACE_ROWS:
		list.fill(shown, _rider_xz(), _area_near)
	else:
		list.clear()
		for p in shown: list.add_item(p[2] if p.size() > 2 else p[0])

# Parks checklist: found / total for the chosen class, found ones ticked
var _parks_sig := ""
func refresh_parks():
	var cl: String = PARK_CLASSES[_park_class]
	var sel := park_list.filter(func(pk): return cl == "all" or pk["class"] == cl)
	var sig := cl
	for pk in sel: sig += "1" if park_found.is_valid() and park_found.call(pk.name) else "0"
	if sig == _parks_sig: return
	_parks_sig = sig
	_park_shown = []
	var n := 0
	for pk in sel:
		var got: bool = park_found.is_valid() and park_found.call(pk.name)
		n += int(got)
		_park_shown.append([pk.display, Vector2(pk.c[0], pk.c[1]), str(pk["class"]).capitalize() + " park", got])
	if park_items is PLACE_ROWS:
		park_filter.text = cl.capitalize() + " parks"
		park_items.fill(_park_shown, _rider_xz(), _area_near)
	else:
		park_items.clear()
		for pk in _park_shown:
			park_items.add_item(("✓  " if pk[3] else "○  ") + pk[0])
			if pk[3]: park_items.set_item_custom_fg_color(park_items.item_count - 1, GOLD)
	park_count.text = "Parks found %d / %d" % [n, sel.size()]

func _load_search():
	if _search_loaded: return
	_search_loaded = true
	var story_places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	for id in story_places:
		var v: Dictionary = story_places[id]
		var place := str(v.name)
		if v.has("alias"): place += " " + v.alias
		_search_other.append({"name": v.name, "key": _search_key(place), "kind": "landmark", "xz": v.xz})
	var garden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/community.json"))
	_search_other.append({"name": garden.name, "key": _search_key(garden.name), "kind": "landmark", "xz": garden.center})
	var data := preload("res://packed_json.gd").read("res://data/search_index.json")
	if not data.is_empty():
		var index = JSON.parse_string(data.get_string_from_utf8())
		if index is Dictionary:
			# The converter has already clipped these entries to FOCUS and written
			# normalized keys. Keep its dictionaries instead of normalizing 25k
			# names on the first typed character.
			_search_entries = index.get("entries", [])
			var now := {}  # a landmark is where it stands in the game; the index was made before many of them moved
			for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")): now[l.name] = [l.x, l.z]
			# The search index uses the surveyed building centre. Resolve the
			# branch by its original coordinates, even for chains sharing a name.
			var counters := {}
			var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")).restaurants
			var served: Dictionary = hoods.get("restaurants", {})
			for id in original:
				if served.has(id):
					counters[Vector2(original[id][0], original[id][1])] = served[id]
			for entry in _search_entries:
				# The old highway entry points to a vertex of the closed
				# courtyard outline. Use the walkable Main Street entrance.
				if entry.kind == "street" and entry.name == "Poinsett Plaza": continue
				if entry.get("source", "") == "authored restaurants.json":
					entry.xz = counters.get(Vector2(entry.xz[0], entry.xz[1]), entry.xz)
				if entry.get("source", "") == "landmarks.json" and now.has(entry.name): entry.xz = now[entry.name]
				if entry.name == "Reedy Rides":
					var venues: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json")).venues
					for v in venues:
						if v.id == "rabbit_store": entry.xz = [v.x,v.z]; entry.source = v.source
				if entry.kind == "address":
					var number: String = entry.key.get_slice(" ", 0)
					_search_addresses.get_or_add(number, []).append(entry)
				else:
					_search_other.append(entry)

func _filter():
	_cluster_results = false
	var query := _search_key(search.text)
	if query.is_empty():
		shown = pins.duplicate()
		# Lead the directory with the same highlights that anchor the wide map.
		if list is PLACE_ROWS:
			for id in range(TOP.size() - 1, -1, -1):
				var lm: Dictionary = _lms.get(TOP[id], {})
				if lm.is_empty(): continue
				var at := shown.find_custom(func(p): return p[0] == lm.name)
				if at >= 0: shown.push_front(shown.pop_at(at))
	else:
		_load_search()
		var matches := []
		var words := Array(query.split(" ", false))
		var address_query: bool = words.any(func(word): return word.is_valid_int())
		var address_number := ""
		if address_query:
			for word in words:
				if word.is_valid_int():
					address_number = word
					break
		var candidates: Array = _search_addresses.get(address_number, []) if address_query else _search_other
		for entry in candidates:
			var key: String = entry.key
			var score := 0.0
			if query == key: score = 100.0
			elif key.begins_with(query): score = 80.0
			elif query in key: score = 60.0
			elif words.all(func(word): return word in key): score = 50.0
			elif query.length() >= 4 and key.begins_with(query.left(1)) and abs(key.length() - query.length()) < 18:
				var similar := query.similarity(key)
				if similar >= 0.45: score = similar * 40.0
			if score > 0.0:
				matches.append([score, entry])
		matches.sort_custom(func(a, b): return a[0] > b[0] if not is_equal_approx(a[0], b[0]) else a[1].name < b[1].name)
		shown = []
		var seen := {}
		for match_ in matches:
			var entry: Dictionary = match_[1]
			if seen.has(entry.key): continue
			seen[entry.key] = true
			var at := Vector2(entry.xz[0], entry.xz[1])
			shown.append([entry.name, at, entry.name + " · " + _area_near(at) if entry.get("kind", "") == "address" else entry.name])
			if shown.size() >= 40: break
	_results()

# Results name their neighbourhood: the same street number exists in Greenville and Travelers Rest.
func _area_near(xz: Vector2) -> String:
	var best := ""
	var best_d := INF
	for a in areas:
		var d: float = xz.distance_squared_to(a[1])
		if d < best_d:
			best_d = d
			best = a[0]
	return best

static var _search_rx: RegEx
static func _search_key(value: String) -> String:
	if _search_rx == null:
		_search_rx = RegEx.create_from_string("[^a-z0-9]+")
	var words := _search_rx.sub(value.to_lower(), " ", true).strip_edges().split(" ", false)
	var aliases := {"st": "street", "rd": "road", "ave": "avenue", "blvd": "boulevard", "n": "north", "s": "south", "e": "east", "w": "west"}
	for i in words.size(): words[i] = aliases.get(words[i], words[i])
	return " ".join(words)

# --- controller (Steam Deck / gamepad) -------------------------------------------------------------------
# Browse: the map moves under a fixed reticle. Left stick, D-pad or right stick pan; triggers or LB/RB zoom.
# A selects what the reticle is on (a place label, else the spot under it) and A again fast-travels; X centres
# on you; Y opens search; B clears the pin, then closes. Search uses a built-in keyboard (the Deck's system
# keyboard never opens by itself): results update as you type; X deletes, Y adds a space, LB/RB jump between
# keys and results, B returns to the map. A physical or Steam keyboard types into it too.
const PAD_KEYS := ["1234567890", "QWERTYUIOP", "ASDFGHJKL'", "ZXCVBNM.-&"]
var pad_ui := Control.new()
var reticle := Control.new()
var hint_bar := PanelContainer.new()
var hint_text := RichTextLabel.new()
var search_pad := PanelContainer.new()
var search_query := Label.new()
var pad_results := ItemList.new()
var _keys: Array[Button] = []
var _pad_search := false
var _pad_legend := false
var _pad_layout_dirty := true
var _pad_axes := {}
var _pad_buttons := {}

func _ready():
	Input.joy_connection_changed.connect(func(device, connected):
		if connected: return
		for key in _pad_axes.keys():
			if key.x == device: _pad_axes.erase(key)
		for key in _pad_buttons.keys():
			if key.x == device: _pad_buttons.erase(key))
var _pad_was := false
var _pad_moving := false
var _hover := {}
var _hover_mark := ""          # the overlay marker (home, a shortcut gate) under the reticle, by name
var _first_look := false       # the map just came to her: no name covers her until the pointer moves
var _near_was := false

func _pad_mode() -> bool:
	# Steam Deck and other handhelds have both a touchscreen and a controller.
	# Touch layout availability must not disable the currently active pad.
	return ControllerUI.pad_active

# ui/controller_ui.gd leaves focus alone while this returns true.
func manages_pad_focus() -> bool:
	return visible and _pad_mode()

func _build_pad():
	pad_ui.name = "PadUI"
	pad_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad_ui.visible = false
	add_child(pad_ui)
	reticle.name = "Reticle"
	reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle.draw.connect(_draw_reticle)
	pad_ui.add_child(reticle)
	hint_bar.name = "PadHints"
	hint_bar.add_theme_stylebox_override("panel", _card_box(26))
	hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_text.bbcode_enabled = true
	hint_text.fit_content = true
	hint_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_text.scroll_active = false
	hint_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_text.add_theme_font_override("normal_font", ART.body())
	hint_text.add_theme_font_override("bold_font", ART.bold())
	hint_text.add_theme_font_size_override("normal_font_size", 17)
	hint_text.add_theme_font_size_override("bold_font_size", 17)
	hint_text.add_theme_color_override("default_color", TEXT)
	hint_bar.add_child(hint_text)
	pad_ui.add_child(hint_bar)
	search_pad.name = "PadSearch"
	search_pad.add_theme_stylebox_override("panel", _card_box(26))
	search_pad.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.theme_type_variation = "Heading"
	title.text = "Search Greenville"
	ART.type(title, ART.heading(), 26, TEXT)
	v.add_child(title)
	search_query.name = "Query"
	search_query.add_theme_font_size_override("font_size", 24)
	search_query.add_theme_color_override("font_color", GOLD)
	search_query.clip_text = true
	search_query.custom_minimum_size = Vector2(0, 34)
	v.add_child(search_query)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var keys := VBoxContainer.new()
	keys.add_theme_constant_override("separation", 6)
	var grid := GridContainer.new()
	grid.name = "Keys"
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for row in PAD_KEYS:
		for c in row:
			grid.add_child(_key(c, _type.bind(c.to_lower())))
	keys.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for spec in [["Space  (Y)", _type.bind(" "), 3.0], ["Delete  (X)", _type_back, 2.0], ["Clear", _type_clear, 1.4]]:
		var b := _key(spec[0], spec[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = spec[2]
		row.add_child(b)
	keys.add_child(row)
	h.add_child(keys)
	pad_results.name = "PadResults"
	pad_results.custom_minimum_size = Vector2(280, 0)
	pad_results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad_results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad_results.focus_mode = Control.FOCUS_ALL
	pad_results.add_theme_font_size_override("font_size", 17)
	pad_results.item_activated.connect(_pad_result)
	h.add_child(pad_results)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	search_pad.add_child(v)
	pad_ui.add_child(search_pad)

func _key(t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(46, 46)
	b.theme_type_variation = "ChipButton"
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(f)
	if t.length() == 1: _keys.append(b)
	return b

func _apply_pad_mode():
	_pad_layout_dirty = false
	_pad_was = _pad_mode()
	pad_ui.visible = _pad_was
	var help := legend.find_child("ControllerHelp", true, false)
	if help: help.visible = false
	var pl := legend.find_child("PlacesLabel", true, false)
	if pl is Label: pl.text = "Places" if _pad_was else "Places (tap)"
	if not _pad_was: _pad_legend = false
	legend.visible = _pad_legend if _pad_was else not _mobile
	zoom_box.visible = not _pad_was
	if _pad_was:
		panel.visible = false
		var owner := get_viewport().gui_get_focus_owner()
		if owner and is_ancestor_of(owner): owner.release_focus()
	else:
		panel.visible = not _mobile
		_close_pad_search()
	if _guide and is_instance_valid(overlay.card):
		var parent: Control = overlay if _pad_was else _info
		if overlay.card.get_parent() != parent:
			overlay.card.reparent(parent, false)
			overlay.card.custom_minimum_size.x = 0
			parent.move_child(overlay.card, 0)
			overlay.refresh()
	_fit_viewport()
	_layout_pad()
	_relayout()
	_update_hints()

func _layout_pad():
	if not is_inside_tree(): return
	var ins := HUD.safe_insets(get_viewport())
	hint_bar.reset_size()
	var bottom: float = size.y - ins[3] - 14.0
	if is_instance_valid(_aer_credit) and _aer_credit.visible: bottom = _aer_credit.position.y - 8.0
	hint_bar.position = Vector2((size.x - hint_bar.size.x) / 2.0, bottom - hint_bar.size.y)
	if _pad_legend and legend.visible:
		legend.reset_size()
		legend.position = Vector2(ins[0] + 16.0, hint_bar.position.y - legend.size.y - 10.0)
	var w := minf(size.x - 48.0, 1000.0)
	var hgt := minf(size.y - ins[1] - ins[3] - hint_bar.size.y - 60.0, 470.0)
	search_pad.position = Vector2((size.x - w) / 2.0, maxf(ins[1] + 20.0, (size.y - hgt) / 2.0 - 30.0))
	search_pad.size = Vector2(w, hgt)

func _pad_tick(dt: float):
	var pan := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back"))
	pan += Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	var sticks := Vector2.ZERO
	var zoom_axis := 0.0
	for key: Vector2i in _pad_axes:
		var value: float = _pad_axes[key]
		match key.y:
			JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X: sticks.x += value
			JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_Y: sticks.y += value
			JOY_AXIS_TRIGGER_LEFT: zoom_axis -= value
			JOY_AXIS_TRIGGER_RIGHT: zoom_axis += value
	# Use raw controller axes once, rather than adding their InputMap copy.
	if sticks.length() > .15: pan = sticks
	for key: Vector2i in _pad_buttons:
		if not _pad_buttons[key]: continue
		match key.y:
			JOY_BUTTON_DPAD_RIGHT: pan.x += 1.0
			JOY_BUTTON_DPAD_LEFT: pan.x -= 1.0
			JOY_BUTTON_DPAD_DOWN: pan.y += 1.0
			JOY_BUTTON_DPAD_UP: pan.y -= 1.0
	var moving := pan.length() > 0.15 or absf(zoom_axis) > 0.12
	if moving:
		_look(false)
		_gesture = true
		if pan.length() > 0.15: focus = center() + pan.limit_length(1.0) * 560.0 * dt / _k()
		if absf(zoom_axis) > 0.12:
			zoom = clampf(zoom * exp(clampf(zoom_axis, -1.0, 1.0) * 1.8 * dt), 1.0, ZOOM_MAX)
		_view()
	elif _pad_moving:
		_gesture = false
		_view()
	_pad_moving = moving
	_update_hover()
	var near_pin := pending != Vector2.INF and to_map(pending).distance_to(_view_px_center()) < 40.0
	if near_pin != _near_was:
		_near_was = near_pin
		_update_hints()

func _look(first: bool):
	if first == _first_look: return
	_first_look = first
	_update_hints()

func _update_hover():
	var c := _view_px_center() - labels.position
	var best := {}
	var best_d := 44.0
	if not _gesture and not _first_look:
		for e in placed:
			var d: float = 0.0 if e.r.grow(6.0).has_point(c) else e.r.get_center().distance_to(c)
			if d < best_d:
				best_d = d
				best = e
	var mark := ""
	if not _gesture and not _first_look and is_instance_valid(overlay):
		var m: Dictionary = overlay.marker_at(c + labels.position - overlay.position, 18.0)
		if not m.is_empty(): mark = str(m.label) if str(m.label) != "" else "Home" if m.style == "home" else ""
	if best != _hover or mark != _hover_mark:
		_hover = best
		_hover_mark = mark
		reticle.queue_redraw()
		_update_hints()

func _draw_reticle():
	var c := _view_px_center()
	var col := GOLD if not _hover.is_empty() or _hover_mark != "" else Color(TEXT, 0.95)
	reticle.draw_arc(c, 15.0, 0.0, TAU, 40, Color(INK, 0.55), 6.0, true)
	reticle.draw_arc(c, 15.0, 0.0, TAU, 40, col, 2.5, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		reticle.draw_line(c + d * 20.0, c + d * 28.0, Color(INK, 0.55), 5.0, true)
		reticle.draw_line(c + d * 20.0, c + d * 28.0, col, 2.0, true)
	if not _hover.is_empty() and _hover_mark == "":
		var r: Rect2 = _hover.r
		r.position += labels.position
		reticle.draw_style_box(MENUS._box(Color(0, 0, 0, 0), GOLD, 2, 8, 0, 0), r.grow(4.0))

func _hint(button: String, action: String) -> String:
	return "[color=#%s][b]%s[/b][/color] %s" % [GOLD.to_html(false), button, action]

# A marker's name in the one hint line: without its kind, and never so long that the line breaks.
func _short(name_: String) -> String:
	name_ = name_.trim_prefix("Shortcut: ").trim_prefix("Shortcut (locked): ")
	return name_ if name_.length() <= 24 else name_.left(23).strip_edges() + "…"

func _update_hints():
	if not is_instance_valid(hint_text): return
	var parts: Array[String] = []
	if _pad_search:
		parts = [_hint("A", "Type / choose"), _hint("X", "Delete"), _hint("Y", "Space"), _hint("LB/RB", "Keys ↔ results"), _hint("B", "Back to map")]
	else:
		var near_pin := pending != Vector2.INF and to_map(pending).distance_to(_view_px_center()) < 40.0
		if near_pin and _can_travel(): parts.append(_hint("A", "Fast travel to " + (_short(pending_name) if pending_name != "" else "this spot")))
		elif _first_look: parts.append(_hint("Stick", "Look around"))
		elif _hover_mark != "": parts.append(_hint("A", "Select " + _short(_hover_mark)))
		elif not _hover.is_empty(): parts.append(_hint("A", ("Zoom into %d places" % _hover.members.size()) if _hover.members.size() > 1 else "Select " + str(_hover.item.text)))
		else: parts.append(_hint("A", "Select this spot"))
		parts.append(_hint("Y", "Search addresses"))
		parts.append(_hint("X", "Find me"))
		if is_instance_valid(overlay) and not overlay.home_marker().is_empty(): parts.append(_hint("RB", "Home"))
		if not _pad_legend: parts.append(_hint("View", "Legend"))      # open: B says how to close it
		parts.append(_hint("LT/RT", "Zoom"))
		parts.append(_hint("B", "Hide legend" if _pad_legend else ("Clear pin" if pending != Vector2.INF else "Close")))
	hint_text.text = "   ·   ".join(parts)
	_layout_pad.call_deferred()

func _pad_select():
	if pending != Vector2.INF and to_map(pending).distance_to(_view_px_center()) < 40.0:
		_request_travel(pending)
		return
	if _first_look:  # nothing is named yet: the first A shows what the next one picks
		_look(false)
		_update_hover()
		return
	if _marker_pin(_view_px_center()):
		_update_hints()
		return
	if not _hover.is_empty():
		if _hover.members.size() > 1:
			expand(_hover)
		else:
			_set_pending(_hover.item.xz, _hover.item.text)
			_animate_to(_hover.item.xz, zoom)
	else:
		_set_pending(center(), "")
	_update_hints()

func _toggle_pad_legend(show_it = null):
	_pad_legend = (not _pad_legend) if show_it == null else bool(show_it)
	legend.visible = _pad_legend if _pad_was else true
	_update_hints()
	_layout_pad.call_deferred()

# B in browse mode: true when it only cleared the pin or hid the legend (the map stays open).
func pad_back() -> bool:
	if _pad_search:
		_close_pad_search()
		return true
	if _pad_legend:
		_toggle_pad_legend(false)
		return true
	if pending != Vector2.INF:
		_set_pending(Vector2.INF, "")
		_update_hints()
		return true
	return false

func _open_pad_search():
	_pad_search = true
	_place_pin()
	if _pad_legend: _toggle_pad_legend(false)
	search_pad.visible = true
	reticle.visible = false
	_refresh_pad_search()
	if _cluster_results:
		pad_results.select(0)
		pad_results.grab_focus.call_deferred()
	else:
		_keys[10].grab_focus.call_deferred()  # "Q"
	_update_hints()

func _close_pad_search():
	if _pad_search and _cluster_results: _filter()
	_pad_search = false
	_place_pin()
	search_pad.visible = false
	reticle.visible = true
	var owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner and is_ancestor_of(owner): owner.release_focus()
	_update_hints()

func _toggle_search_focus():
	if pad_results.has_focus():
		_keys[10].grab_focus()
	elif pad_results.item_count > 0:
		pad_results.grab_focus()
		if pad_results.get_selected_items().is_empty(): pad_results.select(0)

func _type(c: String):
	if search.text.length() < 60: search.text += c
	_filter()
	_refresh_pad_search()

func _type_back():
	search.text = search.text.left(-1)
	_filter()
	_refresh_pad_search()

func _type_clear():
	search.text = ""
	_filter()
	_refresh_pad_search()

func _search_key_event(e: InputEventKey) -> bool:
	if e.keycode == KEY_BACKSPACE: _type_back()
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if pad_results.has_focus() and not pad_results.get_selected_items().is_empty(): _pad_result(pad_results.get_selected_items()[0])
		elif pad_results.item_count > 0: _pad_result(0)
	elif e.keycode == KEY_ESCAPE: _close_pad_search()
	elif e.unicode >= 32: _type(char(e.unicode).to_lower())
	else: return false
	return true

func _refresh_pad_search():
	search_query.text = (search.text + "_") if search.text != "" else "Type an address or place · e.g. 101 N Main"
	if _cluster_results: search_query.text = "Nearby places"
	search_query.add_theme_color_override("font_color", GOLD if search.text != "" else Color(TEXT, 0.55))
	pad_results.clear()
	for p in shown: pad_results.add_item(p[2] if p.size() > 2 else p[0])
	if pad_results.item_count == 0: pad_results.add_item("No matches yet · keep typing")

func _pad_result(i: int):
	if i < 0 or i >= shown.size(): return
	var picked: Array = shown[i]
	_close_pad_search()
	_pick(picked[1], picked[0])
	_update_hints()
