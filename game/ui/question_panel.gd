extends PanelContainer
# Shared civic/shop questions: viewport-bounded, wrapped and finger-scrollable.
var life: Node
var column: VBoxContainer
var heading: Label
var scroll: ScrollContainer
var close: Button
var rule: ColorRect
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
	heading.theme_type_variation = "Heading"  # b93: the Fraunces heading every other panel uses (was body text)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(heading)
	rule = ColorRect.new()  # the menus' thin gold rule under the heading
	rule.color = Color(0.88, 0.68, 0.42, 0.45)
	rule.custom_minimum_size = Vector2(220, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(rule)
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
	# b93: a caller that adds its own "Close" row (Actions, vendors) no longer gets two Close buttons
	column.child_entered_tree.connect(func(n): if n is Button and n.text == "Close": close.visible = false)
	get_viewport().size_changed.connect(layout)
	layout()
	modulate.a = 0.0  # b93: ease in like the other panels instead of popping
	create_tween().tween_property(self, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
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
	var bounds := _bounds(view, touch, dp)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = bounds
	position = (view-bounds)*.5
	heading.add_theme_font_size_override("font_size",int(28*dp))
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
	var bounds := _bounds(view, touch, dp)
	if size != bounds: size = bounds
	position = (view-bounds)*.5

# b93: as tall as the content needs (up to the old fixed 640 dp / the screen), so a short reward or Actions list no
# longer sits on a tall empty panel with Close stranded at the bottom.
func _bounds(view: Vector2, touch: bool, dp: float) -> Vector2:
	var w: float = minf(view.x-24*dp,(760 if touch else 660)*dp)
	var cap: float = minf(view.y-32*dp,640*dp)
	var outer: Control = scroll.get_parent() as Control
	var sep: float = outer.get_theme_constant("separation") if outer else 12.0
	var want: float = 32*dp + column.get_combined_minimum_size().y + sep
	for i in (outer.get_child_count() if outer else 0):  # by index: no per-frame Array
		var c := outer.get_child(i) as Control
		if c and c != scroll and c.visible: want += c.get_combined_minimum_size().y + sep
	return Vector2(w, clampf(want, minf(220*dp, cap), cap))
