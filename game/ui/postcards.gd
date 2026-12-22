# Snapshot prints in the Scrapbook. Keep full-size images off the grid and open
# only the selected original. Old or headless saves still have the place and date.
extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const ARROW = preload("res://ui/arrow_button.gd")
const STAMPS = preload("res://ui/greenville_stamps.gd")
const COLS := 3
const THUMB := Vector2(182, 104)
var ex: Node
var grid: GridContainer
var all_cards: Array = []
var filter := "All"
var sc: ScrollContainer
var book: Control
var selection := -1
var viewer: VBoxContainer
var print_view: TextureRect
var caption: Label
var details: Label
var empty_view: BoxContainer
var home: Node
var pin: Button

func _fill():
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for m in all_cards:
		if filter == "All" or str(m.get("season", "")).capitalize() == filter or str(m.get("grade", "")) == filter:
			grid.add_child(_card(m))

func _ready():
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 560
	offset_right = -56
	offset_top = 36
	offset_bottom = -36
	var j: Dictionary = ex.journal()
	if not ex._party_playing(): home = ex.main.get_node_or_null("Home")
	all_cards = j.postcards.duplicate()
	all_cards.reverse()
	sc = preload("res://ui/touch_scroll.gd").new() if preload("res://ui/touch_controls.gd").wanted() else ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	var h := _label("Postcards", ART.heading(), 22, P.PAPER, false)
	h.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(h)
	var count := _label("%d saved" % all_cards.size(), ART.bold(), 17, P.HONEY, false)
	count.name = "Count"
	count.size_flags_vertical = SIZE_SHRINK_CENTER
	title.add_child(count)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): ex.open_page(name))
	title.add_child(close)
	v.add_child(title)
	if all_cards.is_empty():
		empty_view = _first_postcard()
		v.add_child(empty_view)
	else:
		var seasons: Array = []
		var looks: Array = []
		for m in all_cards:
			var se := str(m.get("season", "")).capitalize()
			if se != "" and se not in seasons: seasons.append(se)
			var gr := str(m.get("grade", ""))
			if gr != "" and gr not in looks: looks.append(gr)
		if seasons.size() + looks.size() > 1:
			var fl_row := HFlowContainer.new()
			fl_row.name = "Filters"
			fl_row.add_theme_constant_override("h_separation", 6)
			fl_row.add_theme_constant_override("v_separation", 6)
			var group := ButtonGroup.new()
			for f in ["All"] + seasons + looks:
				var b := Button.new()
				b.name = "Filter_" + str(f).replace(" ", "")
				b.text = f
				b.toggle_mode = true
				b.button_group = group
				b.button_pressed = f == "All"
				b.theme_type_variation = "ChipButton"
				b.pressed.connect(func(): filter = f; _fill())
				fl_row.add_child(b)
			v.add_child(fl_row)
	grid = GridContainer.new()
	grid.name = "Grid"
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	_fill()
	var shelf := _frame_shelf()
	v.add_child(shelf)
	# Never make a rider scroll through every saved photo to reach the camera.
	if not all_cards.is_empty(): v.move_child(shelf,1)
	sc.add_child(v)
	add_child(sc)
	sc.resized.connect(_fit)
	_fit()
	if not book and close.is_inside_tree(): close.grab_focus()

# An unlocked stamp doubles as a shortcut to shoot with that frame.
# In Party Mode the collection is still available to browse.
func _frame_shelf() -> Control:
	var frames: Array = ex.photo.frames()
	var can_use: bool = book and ex.has_method("camera_from_book") and not ex._party_playing()
	var shelf := VBoxContainer.new()
	shelf.name = "Frames"
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation",14)
	var count := _label("Frames  %d / %d" % [frames.size(), ex.spots.frame_count()], ART.bold(),16,P.HONEY,false)
	count.name = "Count"
	heading.add_child(count)
	var desc := _label("Choose a stamp to take a photo" if can_use else "Found on your rides", ART.body(),16,P.OAT)
	desc.size_flags_horizontal = SIZE_EXPAND_FILL
	desc.name = "Selected"
	heading.add_child(desc)
	shelf.add_child(heading)
	var stamps := HFlowContainer.new()
	stamps.name = "Stamps"
	stamps.add_theme_constant_override("h_separation",5)
	stamps.add_theme_constant_override("v_separation",4)
	for f in frames:
		var button := Stamp.new()
		button.frame = f
		button.name = f.id
		var place := ""
		if f.id == "reedy_ride": place = "With Mary McGowan"
		if f.id == "heritage_green": place = "A Day on the Green"
		for spot in ex.spots.list:
			if spot.reward.id == f.id:
				place = spot.name
				break
		var label := str(f.name) if place.is_empty() else "%s  ·  %s" % [f.name,place]
		button.accessibility_name = ("Take a photo with " if can_use else "") + label
		button.custom_minimum_size = Vector2(68,72)
		for key in ["normal","hover","focus","pressed","disabled","hover_pressed"]:
			button.add_theme_stylebox_override(key, StyleBoxEmpty.new())
		if can_use:
			button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
			button.pressed.connect(ex.camera_from_book.bind(book, str(f.id)))
		button.focus_entered.connect(_stamp_caption.bind(desc,label))
		button.mouse_entered.connect(_stamp_caption.bind(desc,label))
		stamps.add_child(button)
	shelf.add_child(stamps)
	return shelf

func _stamp_caption(desc: Label, label: String):
	desc.text = label

class Stamp extends Button:
	var frame: Dictionary

	func _draw():
		var lit := has_focus() or is_hovered()
		var sheet := Rect2(Vector2(5,5),size-Vector2(10,10))
		var face := sheet.grow(-6)
		if lit:
			draw_rect(Rect2(Vector2.ZERO,size),P.HONEY)
		var paper := P.GOLD if button_pressed else P.PAPER
		draw_rect(sheet,paper)
		for side in [0.,1.]:
			for k in 8:
				var t := (k+.5)/8.
				var cut := P.HONEY if lit else P.WALNUT
				draw_circle(sheet.position+Vector2(sheet.size.x*side,sheet.size.y*t),1.9,cut,true,-1,true)
				draw_circle(sheet.position+Vector2(sheet.size.x*t,sheet.size.y*side),1.9,cut,true,-1,true)
		draw_rect(face,Color(frame.border))
		draw_rect(face.grow(-1),Color(frame.rule),false,1.2,true)
		STAMPS.imprint(self,face.get_center(),face.size.x*.52,frame)

func _fit():
	if not is_instance_valid(grid): return
	grid.columns = clampi(int((sc.size.x - 10.0) / (THUMB.x + 36.0)), 1, 5)
	if empty_view:
		empty_view.vertical = sc.size.x < 628.0
		var photo: Control = empty_view.get_node("Print")
		photo.custom_minimum_size.y = clampf(sc.size.x * (0.53 if empty_view.vertical else 0.33), 156, 340)

func _label(copy: String, font: Font, px: int, color: Color, wrap := true) -> Label:
	var l := Label.new()
	l.text = copy
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(l, font, px, color)
	return l

func _first_postcard() -> BoxContainer:
	var row := BoxContainer.new()
	row.name = "FirstPostcard"
	row.add_theme_constant_override("separation", 24)
	var mount := PanelContainer.new()
	mount.name = "Print"
	mount.size_flags_horizontal = SIZE_EXPAND_FILL
	mount.size_flags_stretch_ratio = 1.24
	mount.add_theme_stylebox_override("panel", MENUS._box(P.PAPER, P.OAT, 1, 9, 10, 10))
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 10)
	var image := TextureRect.new()
	image.texture = load("res://ui/loading/falls_park.png")
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.size_flags_vertical = SIZE_EXPAND_FILL
	view.add_child(image)
	var place := _label("Falls Park on the Reedy", ART.heading(), 20, P.LEATHER)
	place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(place)
	mount.add_child(view)
	row.add_child(mount)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.size_flags_vertical = SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 12)
	var mark := TextureRect.new()
	mark.texture = ART.ICONS.texture("postcard", 40, P.HONEY, P.PAPER)
	mark.size_flags_horizontal = SIZE_SHRINK_BEGIN
	text.add_child(mark)
	text.add_child(_label("Your first postcard", ART.heading(), 28, P.PAPER))
	var hint := _label("Find a view you love. %s to open the camera. %s to save a postcard here." % [PROMPTS.action("photo"), PROMPTS.action("photo_save")], ART.body(), 19, P.OAT)
	hint.name = "Empty"
	text.add_child(hint)
	if book and ex.has_method("camera_from_book") and not ex._party_playing():
		var shoot := Button.new()
		shoot.name = "OpenCamera"
		shoot.text = "Open camera"
		shoot.icon = ART.ICONS.texture("play", 18, P.LEATHER)
		shoot.theme_type_variation = "ChipButton"
		shoot.size_flags_horizontal = SIZE_SHRINK_BEGIN
		shoot.custom_minimum_size.y = 48
		for state in ["normal", "focus", "hover", "pressed"]:
			var idle: bool = state == "normal"
			shoot.add_theme_stylebox_override(state, MENUS._box(P.PAPER if idle else P.HONEY,P.PAPER,2,16,18,8))
			shoot.add_theme_color_override("font_" + ("" if idle else state + "_") + "color", P.INK)
		shoot.pressed.connect(ex.camera_from_book.bind(book))
		text.add_child(shoot)
	row.add_child(text)
	return row

func _date(m: Dictionary) -> String:
	var line := PackedStringArray()
	for item in [m.get("short", m.get("date", "")), str(m.get("season", "")).capitalize(), m.get("clock", "")]:
		if str(item) != "": line.append(str(item))
	return "  ·  ".join(line)

func _card(m: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Print%d" % grid.get_child_count()
	b.set_meta("postcard", m)
	b.accessibility_name = "View %s, %s" % [m.get("place", "Greenville"), _date(m)]
	b.custom_minimum_size = Vector2(THUMB.x + 18, THUMB.y + 88)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var frame: Dictionary = ex.spots.frame(str(m.get("frame", ""))) if ex.spots.frame(str(m.get("frame", ""))) else ex.spots.default_frame
	for state in ["normal", "focus", "hover", "pressed"]:
		var idle: bool = state == "normal"
		b.add_theme_stylebox_override(state, MENUS._box(P.PAPER if idle else P.GOLD, Color(frame.rule) if idle else P.HONEY, 1 if idle else 4, 10, 0, 0))
	var col := VBoxContainer.new()
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 9
	col.offset_right = -9
	col.offset_top = 9
	col.offset_bottom = -8
	var thumb := TextureRect.new()
	thumb.mouse_filter = MOUSE_FILTER_IGNORE
	thumb.texture = _texture(m)
	thumb.name = "Thumb" if thumb.texture else "Painted"
	if not thumb.texture:
		thumb.texture = _placeholder(frame)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(thumb)
	var place := _label(str(m.get("place", "Greenville")), ART.heading(), 17, P.INK, false)
	place.name = "Place"
	place.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(place)
	var line := _label(_date(m), ART.body(), 15, P.LEATHER)
	line.max_lines_visible = 2
	line.name = "Line"
	col.add_child(line)
	b.add_child(col)
	var tack := TextureRect.new()
	tack.name = "Pin"
	tack.mouse_filter = MOUSE_FILTER_IGNORE
	tack.texture = ART.ICONS.texture("pushpin",25,Color("a52f19"),P.PAPER)
	tack.position = Vector2(3,1)
	tack.visible = bool(m.get("pinned",false))
	b.add_child(tack)
	b.pressed.connect(func(): _show_print(b.get_index()))
	return b

func _placeholder(frame: Dictionary) -> Texture2D:
	return ART.ICONS.texture("postcard", 80, Color(frame.rule), P.LEATHER)

func _show_print(idx: int):
	if not is_instance_valid(viewer):
		sc.hide()
		viewer = VBoxContainer.new()
		viewer.name = "Reader"
		viewer.add_theme_constant_override("separation", 6)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var first := Button.new()
		first.name = "Album"
		first.text = "Album"
		first.icon = ART.ICONS.texture("back", 18, P.HONEY)
		first.theme_type_variation = "ChipButton"
		first.pressed.connect(close_print)
		line.add_child(first)
		caption = _label("", ART.heading(), 20, P.PAPER, false)
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.size_flags_horizontal = SIZE_EXPAND_FILL
		caption.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(caption)
		if is_instance_valid(home) and home.has_key():
			pin = Button.new()
			pin.name = "Pin"
			pin.theme_type_variation = "ChipButton"
			pin.custom_minimum_size.y = 44.
			pin.pressed.connect(_toggle_pin)
			line.add_child(pin)
		if grid.get_child_count() > 1:
			for direction in [-1, 1]:
				var b := Button.new()
				b.name = "Next" if direction == 1 else "Previous"
				ARROW.fit(b, Vector2i(direction, 0), b.name + " postcard", 1., true)
				b.pressed.connect(_advance.bind(direction))
				line.add_child(b)
		viewer.add_child(line)
		print_view = TextureRect.new()
		print_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		print_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		print_view.size_flags_vertical = SIZE_EXPAND_FILL
		viewer.add_child(print_view)
		details = _label("", ART.body(), 16, P.GOLD)
		details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		viewer.add_child(details)
		add_child(viewer)
		first.grab_focus()
	selection = idx
	var item: Button = grid.get_child(idx)
	var m: Dictionary = item.get_meta("postcard")
	var tex := _texture(m, true)
	caption.text = str(m.get("place", "Greenville"))
	if grid.get_child_count() > 1:
		caption.text += "   %d / %d" % [idx + 1, grid.get_child_count()]
	details.text = _date(m)
	if tex:
		print_view.texture = tex
		details.text += "   ·   " + str(m.get("grade", "Natural"))
	else:
		print_view.texture = ART.ICONS.texture("postcard", 140, P.HONEY, P.PAPER)
		details.text += "   ·   Image unavailable on this device"
	_update_pin(m,tex!=null)

func _update_pin(m: Dictionary, available: bool):
	if not is_instance_valid(pin): return
	var up := bool(m.get("pinned",false))
	pin.visible = up or available
	var count: int = home.pin_count()
	var full: bool = count >= home.BOARD_SLOTS
	pin.disabled = not up and full
	pin.icon = ART.ICONS.texture("pushpin",19,P.HONEY if up else P.PAPER,P.PERSIMMON)
	pin.text = "Unpin" if up else ("Board full" if full else "Pin at home")
	pin.accessibility_name = pin.text + ", %d of %d spots pinned on your cottage board" % [count,home.BOARD_SLOTS]
	if up:
		details.text += "   ·   Pinned at home  %d / %d" % [count,home.BOARD_SLOTS]
	elif available and full:
		details.text += "   ·   Unpin a postcard to make room"

func _toggle_pin():
	if not is_instance_valid(home) or not is_instance_valid(viewer): return
	var item: Button = grid.get_child(selection)
	var m: Dictionary = item.get_meta("postcard")
	if home.pin_postcard(m,not bool(m.get("pinned",false))):
		item.get_node("Pin").visible = m.pinned
		_show_print(selection)

func _advance(direction: int):
	_show_print(posmod(selection + direction, grid.get_child_count()))

func close_print() -> bool:
	if not is_instance_valid(viewer): return false
	viewer.hide()
	viewer.queue_free()
	viewer = null
	sc.show()
	grid.get_child(selection).grab_focus()
	return true

static func _texture(m: Dictionary, full := false) -> Texture2D:
	var keys := ["file", "thumb"] if full else ["thumb", "file"]
	for k in keys:
		var path: String = str(m.get(k, ""))
		if path != "" and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null
