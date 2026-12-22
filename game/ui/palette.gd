extends RefCounted
## Warm ink and gilt from the earlier Greenville menus. The same paper is
## used for a map, the pause buttons, HUD signs and a page of the ride book.
const INK := Color("251811")
const WALNUT := Color("3b281e")
const LEATHER := Color("563b2c")
const EDGE := Color("876442")
const PAPER := Color("fff1d6")
const OAT := Color("e9d2ac")
const HONEY := Color("f5bf66")
const GOLD := Color("ffdf9e")
const PERSIMMON := Color("dc7445")
const MOSS := Color("546439")

## In-world menus share a walnut cover and cream edge. The content margin
## includes the rim and scales with the size of touch targets.
static func cover(dp := 1.0, inset := 16.0, corner := 24) -> StyleBoxFlat:
	var panel := StyleBoxFlat.new()
	panel.bg_color = WALNUT
	panel.border_color = PAPER
	panel.set_border_width_all(maxi(2,roundi(3*dp)))
	panel.set_corner_radius_all(roundi(corner*dp))
	panel.set_content_margin_all(inset*dp)
	panel.shadow_color = Color(INK,.32)
	panel.shadow_size = roundi(14*dp)
	panel.shadow_offset = Vector2(0,5*dp)
	return panel

static func primary_button(primary: Button, dp: float):
	for mode in ["normal","hover","pressed"]:
		var paper:=cover(dp,7.,14)
		paper.bg_color=HONEY if mode=="normal" else GOLD
		paper.border_color=GOLD
		paper.shadow_size=0
		primary.add_theme_stylebox_override(mode,paper)
	for mode in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		primary.add_theme_color_override(mode,INK)
	var outline:=cover(dp,0.,15)
	outline.bg_color=Color.TRANSPARENT
	outline.set_expand_margin_all(2*dp)
	outline.shadow_size=0
	primary.add_theme_stylebox_override("focus",outline)
	primary.add_theme_font_override("font",preload("res://ui/ui_fonts.gd").bold())
	primary.add_theme_font_size_override("font_size",roundi(22*dp))


static func arrow(direction: int, label: String, dp: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(46,44)*dp
	b.accessibility_name = label
	b.icon = preload("res://ui/icons.gd").texture("arrow_left" if direction<0 else "arrow_right",roundi(24*dp))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = LEATHER
	box.border_color = EDGE
	box.set_border_width_all(1)
	box.set_corner_radius_all(roundi(13*dp))
	box.content_margin_left = 6*dp
	box.content_margin_right = 6*dp
	b.add_theme_stylebox_override("normal",box)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b
