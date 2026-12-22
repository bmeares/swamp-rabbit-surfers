extends Control
# A picture that has just been taken, as a paper print held up in the middle of the screen. After a few seconds it slides
# away to her postcards; A, B or X puts it away sooner.
signal gone
const FONTS = preload("res://ui/ui_fonts.gd")
const TALL := .60            # of the screen
const WIDE := 1.36           # x its height
const MARGIN := .042
const PHOTO := .82
var _left := 0.0
var _going := false

static func hold_up(canvas: Node, img: Image, words: String, seconds := 3.2) -> Control:
	var print_: Control = load("res://content/print_card.gd").new()
	print_._left = seconds
	print_._build(canvas, img, words)
	return print_

func _build(canvas: Node, img: Image, words: String):
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(self)
	var view := get_viewport_rect().size
	var tall := view.y * TALL
	size = Vector2(tall * WIDE, tall)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("fbf4e4")
	skin.set_corner_radius_all(int(tall * .014))
	skin.shadow_color = Color(.12, .07, .03, .42)
	skin.shadow_size = int(tall * .045)
	skin.shadow_offset = Vector2(0, tall * .018)
	var paper := Panel.new()
	paper.add_theme_stylebox_override("panel", skin)
	paper.size = size
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	var photo := TextureRect.new()
	photo.texture = ImageTexture.create_from_image(img)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.position = Vector2.ONE * tall * MARGIN
	photo.size = Vector2(size.x - tall * MARGIN * 2.0, tall * PHOTO)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(photo)
	var text := Label.new()
	text.text = words
	text.add_theme_font_override("font", FONTS.bold())
	text.add_theme_font_size_override("font_size", int(tall * .05))
	text.add_theme_color_override("font_color", Color("5a3a22"))
	text.position = Vector2(tall * MARGIN * 1.3, tall * (MARGIN + PHOTO + .012))
	paper.add_child(text)
	position = Vector2((view.x - size.x) * .5, view.y * .57 - size.y * .5)
	pivot_offset = size * .5
	rotation = .10
	scale = Vector2.ONE * .82
	modulate.a = 0.0
	var come := create_tween().set_parallel(true)
	come.tween_property(self, "rotation", -.022, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	come.tween_property(self, "scale", Vector2.ONE, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	come.tween_property(self, "modulate:a", 1.0, .2)

func _process(dt: float):
	_left -= dt
	if _left <= 0.0 and not _going: _put_away()

func _input(e: InputEvent):
	if _going or modulate.a < .9: return
	var key: bool = e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_SPACE, KEY_F, KEY_ESCAPE]
	var button: bool = e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X]
	var touch: bool = e is InputEventScreenTouch and e.pressed
	if not (key or button or touch): return
	get_viewport().set_input_as_handled()
	_put_away()

func _put_away():
	_going = true
	gone.emit()
	var go := create_tween().set_parallel(true)
	go.tween_property(self, "position:y", position.y + size.y * .5, .35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	go.tween_property(self, "scale", Vector2.ONE * .6, .35).set_ease(Tween.EASE_IN)
	go.tween_property(self, "modulate:a", 0.0, .3).set_delay(.05)
	go.chain().tween_callback(queue_free)
