extends Button
## One illustrated row for the decorating drawer and the cottage catalog.
## Paint a still from the actual mesh once, when the row scrolls into view.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
const MENUS = preload("res://ui/menus.gd")
const INSPECT = preload("res://home/inspect_camera.gd")
# Room for the thumbnail, a two-line name, four digits and a coin.
const SHOP_ROW_WIDTH := 232.
var dp := 1.0
var thumb: PanelContainer
var caption: Label
var _home: Node
var _id := ""
var _clip: ScrollContainer

static func style_scroller(scroller: ScrollContainer):
	# A visible handle gives a mouse somewhere to drag. Phones use the
	# whole list as a touch surface, leaving more space for item names.
	if preload("res://ui/touch_controls.gd").wanted(): return
	scroller.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var handle := scroller.get_v_scroll_bar()
	for part in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var tint := P.LEATHER if part == "scroll" else (Color(P.OAT, .62) if part == "grabber" else P.HONEY)
		handle.add_theme_stylebox_override(part, MENUS._box(tint, Color.TRANSPARENT, 0, 4, 3, 5))

static func reveal(scroller: ScrollContainer, row: Control):
	# Both drawers put the rows directly in one VBox. Work in its local
	# units and round away from the edge, including at phone UI scales.
	if row.position.y < scroller.scroll_vertical:
		scroller.scroll_vertical = floori(row.position.y)
	elif row.get_rect().end.y > scroller.scroll_vertical + scroller.size.y:
		scroller.scroll_vertical = ceili(row.get_rect().end.y - scroller.size.y)

func setup(home: Node, scroller: ScrollContainer, scale: float, card: Dictionary, active: bool):
	_home = home
	_clip = scroller
	dp = scale
	_id = str(card.get("id", ""))
	accessibility_name = str(card.name)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	custom_minimum_size.y = roundi(56 * dp)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	# The price and coin take two cells. Keep room for a two-line name on
	# the narrowest tablet shelf without shrinking the type or touch target.
	var priced := card.has("price")
	row.add_theme_constant_override("separation", roundi((5 if priced else 9) * dp))
	add_child(row)
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 6 * dp
	row.offset_right = (-6 if priced else -10) * dp
	thumb = PanelContainer.new()
	thumb.mouse_filter = MOUSE_FILTER_IGNORE
	thumb.size_flags_vertical = SIZE_SHRINK_CENTER
	thumb.custom_minimum_size = Vector2(52, 44) * dp
	thumb.add_theme_stylebox_override("panel", MENUS._box(P.PAPER, Color.TRANSPARENT, 0, roundi(9*dp), 0, 0))
	row.add_child(thumb)
	caption = Label.new()
	caption.text = str(card.name)
	caption.size_flags_horizontal = SIZE_EXPAND_FILL
	caption.size_flags_vertical = SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ART.type(caption, ART.bold(), roundi(17*dp), P.PAPER)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.max_lines_visible = 2
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.add_theme_constant_override("line_spacing", 0)
	row.add_child(caption)
	if card.has("colors"):
		_id = ""
		# A paired swatch is a little section of the room, wall over floor.
		set_process(false)
		var swatches: Array = card.colors
		thumb.draw.connect(func():
			var rect := Rect2(Vector2.ONE * 2 * dp, thumb.size - Vector2.ONE * 4 * dp)
			var box := MENUS._box(swatches[0], Color.TRANSPARENT, 0, roundi(7*dp), 0, 0)
			thumb.draw_style_box(box, rect)
			if swatches.size() > 1:
				box.corner_radius_top_left = 0
				box.corner_radius_top_right = 0
				box.bg_color = swatches[1]
				rect.position.y += rect.size.y * .60
				rect.size.y *= .40
				thumb.draw_style_box(box, rect))
	if card.has("price") or card.has("tag"):
		var amount := Label.new()
		amount.text = str(card.get("tag", card.get("price", "")))
		ART.type(amount, ART.bold(), roundi(16 * dp), P.GOLD)
		row.add_child(amount)
		accessibility_name += ", " + amount.text
		if card.has("price"):
			_mark(row, "bucks")
			accessibility_name += " Rabbit Bucks"
	elif card.get("applied", false):
		_mark(row, "check")
		accessibility_name += ", current colors"
	for state in ["hover", "hover_pressed", "pressed", "focus"]:
		var bg := Color.TRANSPARENT if state == "focus" else Color("754832")
		add_theme_stylebox_override(state, MENUS._box(bg, P.GOLD, maxi(2, roundi(2*dp)), roundi(12*dp), 0, 0))
	select(active)

func _mark(row: HBoxContainer, symbol: String):
	var tag := TextureRect.new()
	tag.mouse_filter = MOUSE_FILTER_IGNORE
	tag.texture = ART.ICONS.texture(symbol, roundi(20 * dp), P.HONEY, P.PAPER)
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(tag)

func select(active: bool):
	var bg := Color("765136") if active else P.LEATHER
	add_theme_stylebox_override("normal", MENUS._box(bg, P.HONEY if active else P.EDGE, 2 if active else 1, roundi(12*dp), 0, 0))
	caption.add_theme_color_override("font_color", P.GOLD if active else P.PAPER)

func _process(_dt: float):
	if _id.is_empty() or not is_visible_in_tree() or not _clip.get_global_rect().intersects(thumb.get_global_rect()): return
	set_process(false)
	if DisplayServer.get_name() == "headless": return
	var still := SubViewport.new()
	still.size = Vector2i(130, 110)
	still.own_world_3d = true
	still.transparent_bg = true
	still.render_target_update_mode = SubViewport.UPDATE_ONCE
	still.gui_disable_input = true
	add_child(still)
	var cam := Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff6ed")
	env.ambient_light_energy = .67
	cam.environment = env
	still.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -32, 0)
	still.add_child(sun)
	var preview: Dictionary = _home.preview(_id)
	preview.model.process_mode = Node.PROCESS_MODE_DISABLED
	still.add_child(preview.model)
	INSPECT.new().frame_piece(cam, preview, thumb)
	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.texture = still.get_texture()
	thumb.add_child(image)
