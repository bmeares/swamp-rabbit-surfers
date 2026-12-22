extends PanelContainer
# The letter that lay in the present: one sheet of paper, one button.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
var letter := {}
var day := ""            # "December 25"
var satin := Color("b3262b")
var folded: Callable     # what happens when she folds it up
var _dp := 1.0
var _t := 0.0
var _scroll: ScrollContainer
var _words: VBoxContainer
var _fold := Button.new()

func _ready():
	name = "ChristmasLetter"
	if preload("res://ui/touch_controls.gd").wanted(): _dp = preload("res://ui/touch_scroll.gd").dp(get_viewport())
	var sheet := P.cover(_dp, 30.0, 10)
	sheet.bg_color = P.PAPER
	sheet.border_color = P.OAT
	sheet.set_border_width_all(1)
	sheet.content_margin_top = 44 * _dp
	sheet.content_margin_left = 46 * _dp
	sheet.content_margin_right = 46 * _dp
	add_theme_stylebox_override("panel", sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(12 * _dp))
	add_child(column)
	_scroll = preload("res://ui/touch_scroll.gd").new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_words = VBoxContainer.new()
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words.add_theme_constant_override("separation", roundi(11 * _dp))
	_scroll.add_child(_words)
	_say(day, ART.bold(), 17, P.MOSS)
	_say(str(letter.title), ART.heading(), 29, P.INK)
	for part in str(letter.text).split("\n\n"): _say(part, ART.body(), 21, P.INK)
	var by := _say(str(letter.sign), ART.heading(), 23, P.WALNUT)
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if letter.has("ps"): _say(str(letter.ps), ART.body(), 19, P.WALNUT)
	_fold.text = "Fold it up"
	P.primary_button(_fold, _dp)
	_fold.custom_minimum_size = Vector2(190, 50) * _dp
	_fold.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fold.pressed.connect(close)
	column.add_child(_fold)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_layout.call_deferred()              # the words have found their lines by then
	_fold.grab_focus.call_deferred()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, .2)

func _say(words: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = words
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(l, font, roundi(px * _dp), color)
	_words.add_child(l)
	return l

func _layout():
	var frame := get_viewport().get_visible_rect().size
	var wide := minf(frame.x - 24 * _dp, 680 * _dp)
	custom_minimum_size.x = wide
	size = Vector2(wide, minf(frame.y - 24 * _dp, _words.get_combined_minimum_size().y + (44 + 30 + 62 + 8) * _dp))
	position = ((frame - size) * .5).round()
	queue_redraw()

func _process(dt: float): _t += dt

# F closes it too, the key she has used all along.
func _input(e: InputEvent):
	if _t < .35 or not e.is_action_pressed("use"): return
	get_viewport().set_input_as_handled()
	close()

func close():
	if folded.is_valid(): folded.call()

# A candy stripe along the top edge, and a sprig of holly on it.
func _draw():
	var band := 13.0 * _dp
	draw_rect(Rect2(10 * _dp, 0, size.x - 20 * _dp, band), P.PAPER)
	var step := 26.0 * _dp
	var x := 10 * _dp
	while x < size.x - 10 * _dp:
		var a := minf(x + step * .5, size.x - 10 * _dp)
		draw_colored_polygon(PackedVector2Array([Vector2(x, band), Vector2(minf(x + band, size.x - 10 * _dp), 0), Vector2(minf(a + band, size.x - 10 * _dp), 0), Vector2(a, band)]), satin)
		x += step
	var c := Vector2(size.x * .5, band * .9)
	for side in [-1.0, 1.0]:
		var leaf := PackedVector2Array()
		for i in 15:
			var u := i / 14.0
			var edge := sin(u * PI) * (8.5 + 2.6 * absf(sin(u * PI * 3.0))) * _dp
			leaf.append(c + (Vector2(side * u * 40.0 * _dp, -u * 5.0 * _dp) + Vector2(0, edge)))
		for i in 15:
			var u := 1.0 - i / 14.0
			var edge := sin(u * PI) * (8.5 + 2.6 * absf(sin(u * PI * 3.0))) * _dp
			leaf.append(c + (Vector2(side * u * 40.0 * _dp, -u * 5.0 * _dp) - Vector2(0, edge)))
		leaf.remove_at(29); leaf.remove_at(15)
		draw_colored_polygon(leaf, Color("35663f"))
		draw_line(c, c + Vector2(side * 34.0, -4.0) * _dp, Color("7fa65f"), 1.6 * _dp, true)
	for q in [Vector2(-5, 3), Vector2(6, 4), Vector2(0, -5)]: draw_circle(c + q * _dp, 5.4 * _dp, Color("c5352f"), true, -1, true)
