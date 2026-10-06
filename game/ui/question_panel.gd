extends PanelContainer
# Shared civic/shop questions: viewport-bounded, wrapped and finger-scrollable.
var life: Node
var column: VBoxContainer
var heading: Label
var scroll: ScrollContainer
var close: Button
var title := ""
var detail := ""
var _top_t := 0.4  # b33: a pad focuses the first button, which follow_focus would scroll past long text
func _ready():
	name = "QuestionPanel"
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation",12)
	add_child(outer)
	heading = Label.new()
	heading.text = title
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(heading)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	outer.add_child(scroll)
	column = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",10)
	scroll.add_child(column)
	if not detail.is_empty():
		var label := Label.new()
		label.text = detail
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_constant_override("line_spacing",4)
		column.add_child(label)
	close = Button.new()
	close.text = "Close"
	close.pressed.connect(life.close_panel)
	outer.add_child(close)
	get_viewport().size_changed.connect(layout)
	layout()
func layout():
	var view := get_viewport().get_visible_rect().size
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = life.main.menus.touch_theme(dp)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10251efa")
	style.border_color = Color("e4bc75")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(16*dp)
	add_theme_stylebox_override("panel",style)
	var bounds := Vector2(minf(view.x-24*dp,(760 if touch else 660)*dp),minf(view.y-32*dp,640*dp))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = bounds
	position = (view-bounds)*.5
	heading.add_theme_font_size_override("font_size",int(24*dp))
	close.custom_minimum_size.y = 44*dp
	for b in column.get_children():
		if b is Button: b.custom_minimum_size.y=52*dp

func _process(_dt):
	if _top_t > 0.0:
		_top_t -= _dt
		var text: Control = column.get_child(0) if column.get_child_count() and column.get_child(0) is Label else null
		if text and text.size.y > scroll.size.y * 0.5: scroll.scroll_vertical = 0  # read from the top; the right stick scrolls
	# Word wrapping can temporarily increase a PanelContainer's minimum height
	# while its new width settles. Reapply bounds so that height cannot stick.
	var view := get_viewport().get_visible_rect().size
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var bounds := Vector2(minf(view.x-24*dp,(760 if touch else 660)*dp),minf(view.y-32*dp,640*dp))
	if size != bounds: size = bounds
	position = (view-bounds)*.5
