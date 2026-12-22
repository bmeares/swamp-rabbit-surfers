extends HBoxContainer
## One view of the Liberty Bridge, photographed with the seasonal game materials.
const PAPER = preload("res://ui/palette.gd")
const PREFS = preload("res://ui/display_prefs.gd")
const ICONS = preload("res://ui/icons.gd")
# Winter begins in December, with the lights on Main Street and the parade still ahead.
const MONTH := {"spring":4,"summer":7,"fall":10,"winter":12}
const PREF := "new_free_play_season"

static func starting_season() -> String:
	var k := str(PREFS.read().get(PREF,""))
	return k if MONTH.has(k) else _season_today()

static func _season_today() -> String:
	return load("res://events/events.gd").season_for(Time.get_date_dict_from_system().month)

# The first day of a new Free Play ("day" counts from the first of the month): today when the season is today's, else
# the first of the season's own month.
static func first_day(k: String) -> Dictionary:
	var now := Time.get_date_dict_from_system()
	if k == _season_today(): return {"year": now.year, "month": now.month, "day": now.day - 1}
	return {"year": now.year, "month": MONTH[k], "day": 0}

func _init(main: Node, playing: bool):
	name = "SeasonPicker"
	add_theme_constant_override("separation",8)
	var selected: String = main.env.season if playing else starting_season()
	var group := ButtonGroup.new()
	for k in MONTH:
		var b := Button.new()
		b.name = k.capitalize()
		b.accessibility_name = k.capitalize()
		b.custom_minimum_size = Vector2(86,133)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_group = group
		var picture := TextureRect.new()
		picture.texture = load("res://ui/seasons/"+k+".png")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.offset_left = 5
		picture.offset_top = 5
		picture.offset_right = -5
		picture.offset_bottom = -33
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(picture)
		var caption := Label.new()
		caption.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_top = -33
		caption.set_meta("nowrap",true)
		caption.text = k.capitalize()
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_font_override("font",preload("res://ui/ui_fonts.gd").bold())
		caption.add_theme_font_size_override("font_size",18)
		caption.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(caption)
		var tick := TextureRect.new()
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.texture = ICONS.texture("check",18,PAPER.WALNUT)
		var mark := PanelContainer.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.add_theme_stylebox_override("panel",_style(PAPER.HONEY,PAPER.PAPER,2,14,4))
		mark.add_child(tick)
		mark.position = Vector2(9,9)
		b.add_child(mark)
		for state in ["pressed","hover_pressed"]: b.add_theme_stylebox_override(state,_style(PAPER.HONEY,PAPER.HONEY,2,10))
		b.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,PAPER.PAPER,3,10))
		var reflect := func(on: bool):
			caption.add_theme_color_override("font_color",PAPER.INK if on else PAPER.PAPER)
			mark.visible = on
		b.toggled.connect(reflect)
		b.set_pressed_no_signal(k == selected)
		reflect.call(k == selected)
		b.pressed.connect(func():
			if playing: main.set_season(k)
			else: PREFS.write(PREF,k))
		add_child(b)

static func _style(color: Color, trim: Color, width: int, radius: int, inset := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = trim
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(inset)
	return s
