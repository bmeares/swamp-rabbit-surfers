extends Control
## The title and the ride card share the same settings pages. Keep the tabs
## and Back within reach while the page scrolls, even after rotating a phone.
const PAPER = preload("res://ui/palette.gd")
const ICONS = preload("res://ui/icons.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const TOUCH = preload("res://ui/touch_controls.gd")

var pages := {}
var links := {}
var sheet := PanelContainer.new()
var scroll := SCROLL.new()
var spread := BoxContainer.new()
var rail := GridContainer.new()
var spacer := Control.new()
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
	spread.add_theme_constant_override("separation",20)
	sheet.add_child(spread)
	rail.name = "Sections"
	rail.custom_minimum_size.x = 190.
	rail.add_theme_constant_override("h_separation",9)
	rail.add_theme_constant_override("v_separation",9)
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
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.set_meta("section_icon",menus.TAB_ICONS[k])
		link.add_theme_font_size_override("font_size",20)
		link.add_theme_constant_override("h_separation",12)
		link.add_theme_stylebox_override("pressed",menus._box(PAPER.HONEY,PAPER.GOLD,2,15))
		link.add_theme_stylebox_override("hover_pressed",menus._box(PAPER.GOLD,PAPER.PAPER,2,15))
		link.add_theme_stylebox_override("focus",menus._box(Color.TRANSPARENT,PAPER.PAPER,3,15))
		links[k] = link
		rail.add_child(link)
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(spacer)
	var back: Button = menus._button("Back",_back)
	back.name = "Close"
	back.icon = ICONS.texture("arrow_left",22,PAPER.WALNUT)
	menus._trail_button(back,1.)
	back.custom_minimum_size.y = 50.
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	if not is_inside_tree() or size.x <= 0. or size.y <= 0.: return
	var safe: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var room := size - Vector2(safe[0] + safe[2], safe[1] + safe[3])
	var tall := room.y > room.x
	spread.vertical = tall
	rail.columns = 2 if tall else 1
	rail.get_child(0).visible = not tall
	rail.get_child(1).visible = not tall
	spacer.visible = not tall
	for b in rail.get_children():
		if b is Button: b.custom_minimum_size.y = 51. if tall else 50.
	var use := room - Vector2(48.,40.)
	var fit := 1.
	var body := use.min(Vector2(896.,590.))
	if tall:
		# Lay out at the same width on every page so the tabs never jump
		# when switching from e.g. Sound to Controls.
		var w := 440.
		for page in pages.values(): w = maxf(w, page.get_combined_minimum_size().x + 54.)
		fit = use.x / w
		body = Vector2(w, minf(988., use.y / fit))
	elif TOUCH.wanted():
		fit = minf(1.18, minf(use.x / 896., use.y / 540.))
		body = Vector2(896., minf(590., use.y / fit))
	else:
		# At the largest UI scale, keep the soundtrack switch in view
		# below all six sliders. Use the same sheet on every tab.
		body.y = maxf(body.y, 566.)
	body = body.max(sheet.get_combined_minimum_size())
	fit = minf(fit, minf(use.x/body.x, use.y/body.y))
	SCROLL.scale_sheet(sheet,fit)
	sheet.size = body
	sheet.position = Vector2(safe[0], safe[1]) + ((room - body * fit)*.5).round()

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
	scroll.scroll_to_top()
	if is_visible_in_tree():
		links[section].grab_focus()
		_fit.call_deferred()

func _back():
	hide()
	get_parent().get_node("Menu/Settings").grab_focus()
