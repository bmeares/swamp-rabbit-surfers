extends RefCounted
## A shaped, high-contrast selector with an invisible rectangular hit target.
## The button stays in the ordinary focus order and has a spoken action.
const Icons = preload("res://ui/icons.gd")
const Palette = preload("res://ui/palette.gd")

static func fit(button: Button, direction: Vector2i, action: String, dp := 1., compact := false):
	var key: String = {Vector2i.LEFT:"left",Vector2i.RIGHT:"right",Vector2i.UP:"up",Vector2i.DOWN:"down"}[direction]
	button.text = ""
	button.accessibility_name = action
	button.tooltip_text = action
	button.icon = Icons.texture("arrow_"+key,roundi((27 if compact else 36)*dp),Color.WHITE)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = button.custom_minimum_size.max(Vector2(44 if compact else 54,46)*dp)
	button.add_theme_constant_override("h_separation",0)
	button.add_theme_constant_override("icon_max_width",roundi(36*dp))
	for state in ["normal","disabled","pressed","focus","hover","hover_pressed"]:
		var idle: bool = state=="normal" or state=="disabled"
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(roundi(14*dp))
		sb.bg_color = Color.TRANSPARENT if idle else (Palette.HONEY if state=="pressed" else Palette.LEATHER)
		sb.border_color = Palette.PAPER if state=="focus" else Palette.HONEY
		sb.set_border_width_all(0 if idle else maxi(1,roundi(2*dp)))
		sb.set_content_margin_all(0)
		button.add_theme_stylebox_override(state,sb)
		var tint := Palette.HONEY if idle else (Palette.INK if state=="pressed" else Palette.PAPER)
		button.add_theme_color_override("icon_"+state+"_color", Color(tint,.44) if state=="disabled" else tint)
