extends Control
## The title and the ride card share the same settings pages. The left side
## always stays in reach, even when a player scrolls a long page on a Deck.
const PAPER = preload("res://ui/palette.gd")
const ICONS = preload("res://ui/icons.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const TOUCH = preload("res://ui/touch_controls.gd")

var pages := {}
var links := {}
var sheet := PanelContainer.new()
var scroll := SCROLL.new()
var rail := VBoxContainer.new()
var picked := "World"

func _init(menus, home: Control):
	name = "SettingsPanel"
	hide()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var wash := ColorRect.new()
	wash.color = Color(PAPER.INK,.40)
	wash.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wash)
	sheet.name = "Sheet"
	sheet.add_theme_stylebox_override("panel", PAPER.cover(1.,20.,28))
	add_child(sheet)
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation",20)
	sheet.add_child(spread)
	rail.name = "Sections"
	rail.custom_minimum_size.x = 190.
	rail.add_theme_constant_override("separation",9)
	rail.set_meta("pad_tabs",true)
	spread.add_child(rail)
	var title: Label = menus._label("Settings","Heading")
	title.add_theme_font_size_override("font_size",33)
	rail.add_child(title)
	rail.add_child(menus._rule(188))
	scroll.name = "SettingsScroll"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if not TOUCH.wanted(): scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spread.add_child(scroll)
	var edge := MarginContainer.new()
	edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left","top","right","bottom"]:
		edge.add_theme_constant_override("margin_"+side,8 if side=="right" else 4)
	scroll.add_child(edge)
	var group := ButtonGroup.new()
	for k in menus.TOUCH_TABS:
		if k == "Game": continue
		var pv := VBoxContainer.new()
		pv.name = k + "Page"
		pv.add_theme_constant_override("separation",9)
		pages[k] = pv
		edge.add_child(pv)
		var link: Button = menus._button(k, _select.bind(k))
		link.name = k + "Tab"
		link.toggle_mode = true
		link.button_group = group
		link.custom_minimum_size.y = 50.
		link.set_meta("section_icon",menus.TAB_ICONS[k])
		link.add_theme_font_size_override("font_size",20)
		link.add_theme_constant_override("h_separation",12)
		link.add_theme_stylebox_override("pressed",menus._box(PAPER.HONEY,PAPER.GOLD,2,15))
		link.add_theme_stylebox_override("hover_pressed",menus._box(PAPER.GOLD,PAPER.PAPER,2,15))
		link.add_theme_stylebox_override("focus",menus._box(Color.TRANSPARENT,PAPER.PAPER,3,15))
		links[k] = link
		rail.add_child(link)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(spacer)
	var back: Button = menus._button("Back",_back)
	back.name = "Close"
	back.icon = ICONS.texture("arrow_left",22,PAPER.WALNUT)
	menus._trail_button(back,1.)
	back.custom_minimum_size.y = 50.
	rail.add_child(back)
	menus._populate_settings(pages,false)
	for page in pages.values():
		menus._touch_sized(page,48. if TOUCH.wanted() else 42.)
	visibility_changed.connect(func():
		if not is_inside_tree(): return
		home.visible = not visible
		var version := get_parent().get_node_or_null("Version")
		if version: version.visible = not visible
		if visible:
			_fit()
			_select(picked))
	resized.connect(_fit)
	set_meta("on_back",_back)
	_select(picked)

func _fit():
	var room := size - Vector2(48.,40.)
	var body := room.min(Vector2(896.,590.)).max(sheet.get_combined_minimum_size())
	sheet.size = body
	sheet.position = ((size - body)*.5).round()

func _select(section: String):
	picked = section
	for k in links:
		var on: bool = k == section
		pages[k].visible = on
		var b: Button = links[k]
		b.set_pressed_no_signal(on)
		var ink := PAPER.WALNUT if on else PAPER.HONEY
		b.icon = ICONS.texture(b.get_meta("section_icon"),25,ink,PAPER.HONEY if on else PAPER.WALNUT)
		for state in ["","pressed_","hover_","hover_pressed_","focus_"]:
			b.add_theme_color_override("font_"+state+"color",PAPER.WALNUT if on else PAPER.PAPER)
	scroll.scroll_vertical = 0
	if is_visible_in_tree():
		links[section].grab_focus()
		_fit.call_deferred()

func _back():
	hide()
	get_parent().get_node("Menu/Settings").grab_focus()
