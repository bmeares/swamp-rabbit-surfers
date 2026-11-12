# Postcards page (pause menu -> POSTCARDS): the saved postcards, newest first, as a scrolling three-column grid of
# thumbnails (TextureRect from the capture's _thumb.png, else the full PNG) with the place in Fraunces and the date,
# season and time in small caps. A postcard whose capture was a no-op (headless) or whose file is gone draws as a
# painted card in its frame's colours with a sky in its grade. The frames unlocked so far are listed under the title.
extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
const COLS := 3
const THUMB := Vector2(192, 108)
const SKIES := {"Natural": [Color("#9CC3D9"), Color("#E9D8B4")], "Warm film": [Color("#E6B77A"), Color("#F3E1BE")], "Dusk": [Color("#5E4F86"), Color("#F0A77E")],
	"Mono": [Color("#8C8C8C"), Color("#D8D8D2")], "Faded": [Color("#B9CBD3"), Color("#EDE6D6")]}
var ex: Node
var grid: GridContainer
var all_cards: Array = []
var filter := "All"

func _fill():
	for c in grid.get_children(): c.queue_free()
	for m in all_cards:
		if filter == "All" or str(m.get("season", "")).capitalize() == filter or str(m.get("grade", "")) == filter:
			grid.add_child(_card(m))

func _ready():
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 72 + 460 + 28
	offset_right = -56
	offset_top = 36
	offset_bottom = -36
	var j: Dictionary = ex.journal()
	var cards: Array = j.postcards.duplicate()
	cards.reverse()
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	var h := Label.new()
	h.text = "Postcards"
	h.theme_type_variation = "Heading"
	title.add_child(h)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(gap)
	var count := Label.new()
	count.name = "Count"
	count.theme_type_variation = "SmallCaps"
	count.add_theme_font_size_override("font_size", 18)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count.text = "%d SAVED" % cards.size()
	title.add_child(count)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): ex.open_page(name))
	title.add_child(close)
	v.add_child(title)
	var r := TextureRect.new()
	r.texture = MENUS._gradient(Vector2(1, 0), [[0.0, Color(MENUS.ACCENT, 0.85)], [0.6, Color(MENUS.ACCENT, 0.4)], [1.0, Color(MENUS.ACCENT, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(320, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(r)
	var frames: Array = ex.photo.frames().map(func(f): return f.name)
	var fl := Label.new()
	fl.name = "Frames"
	fl.text = ("Frames %d / %d  ·  %s" % [frames.size(), ex.spots.list.size() + 1, ", ".join(frames)]).to_upper()
	fl.theme_type_variation = "SmallCaps"
	fl.add_theme_font_size_override("font_size", 15)
	fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(fl)
	if cards.is_empty():
		var e := Label.new()
		e.name = "Empty"
		if OS.has_feature("mobile"):
			e.text = "No postcards yet. Open the postcard camera, frame a view, and tap Save."
		elif preload("res://ui/input_prompts.gd").pad():
			e.text = "No postcards yet. Press RB to frame a view, then RT to save it."
		else:
			e.text = "No postcards yet. Press P anywhere to step out of the moment, frame it, and press Enter to keep it."
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.72))
		v.add_child(e)
	# b40 UX: the album filters by season and by look (only the ones you have used); the grid fits the page width
	all_cards = cards
	var seasons: Array = []
	var looks: Array = []
	for m in cards:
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
	resized.connect(func(): if grid: grid.columns = clampi(int((size.x - 40.0) / (THUMB.x + 12.0)), 1, 6))
	sc.add_child(v)
	add_child(sc)
	if close.is_inside_tree(): close.grab_focus()

func _card(m: Dictionary) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 2)
	c.custom_minimum_size.x = THUMB.x
	var f: Dictionary = ex.spots.frame(str(m.get("frame", ""))) if ex.spots.frame(str(m.get("frame", ""))) else ex.spots.default_frame
	var mat := PanelContainer.new()  # the frame colour as a thin mount around the picture
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(f.border)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	mat.add_theme_stylebox_override("panel", sb)
	var tex := _texture(m)
	if tex:
		var tr := TextureRect.new()
		tr.name = "Thumb"
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = THUMB
		mat.add_child(tr)
	else:  # painted: a sky in the grade over a ground band, the frame's rule as a keyline
		var sky: Array = SKIES.get(str(m.get("grade", "Natural")), SKIES.Natural)
		var tr := TextureRect.new()
		tr.name = "Painted"
		tr.texture = MENUS._gradient(Vector2(0, 1), [[0.0, sky[0]], [0.62, sky[1]], [0.63, Color("#5E7043")], [1.0, Color("#3F4A2E")]])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.custom_minimum_size = THUMB
		var k := ReferenceRect.new()
		k.border_color = Color(f.rule, 0.8)
		k.editor_only = false
		k.set_anchors_preset(Control.PRESET_FULL_RECT)
		k.offset_left = 5
		k.offset_top = 5
		k.offset_right = -5
		k.offset_bottom = -5
		tr.add_child(k)
		mat.add_child(tr)
	c.add_child(mat)
	var place := Label.new()
	place.name = "Place"
	place.text = str(m.get("place", "Greenville"))
	place.theme_type_variation = "Heading"
	place.add_theme_font_size_override("font_size", 16)
	place.add_theme_constant_override("shadow_outline_size", 0)
	place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place.custom_minimum_size.x = THUMB.x
	c.add_child(place)
	var line := Label.new()
	line.name = "Line"
	line.text = ("%s  ·  %s  ·  %s" % [m.get("short", ""), str(m.get("season", "")).capitalize(), m.get("clock", "")]).to_upper()
	line.theme_type_variation = "SmallCaps"
	line.add_theme_font_size_override("font_size", 13)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = THUMB.x
	c.add_child(line)
	return c

static func _texture(m: Dictionary) -> Texture2D:
	for k in ["thumb", "file"]:
		var path: String = str(m.get(k, ""))
		if path != "" and FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img and not img.is_empty():
				return ImageTexture.create_from_image(img)
	return null
