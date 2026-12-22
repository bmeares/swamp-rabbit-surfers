extends Control
# The paper tag that names what came out of the box: its name and a line about it, on a loop of ribbon.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const PAD := Vector2(34, 17)
var _title := ""
var _line := ""
var _satin := Color.WHITE
var _px := 30
var _wide := 0.0

func _init():
	mouse_filter = Control.MOUSE_FILTER_IGNORE

# room: the part of the screen it hangs in (one half when two players share it).
func show_words(title: String, line: String, satin: Color, room: Rect2):
	_title = title
	_line = line
	_satin = satin
	_px = roundi(30.0 * preload("res://ui/a11y_prefs.gd").caption_scale() * clampf(room.size.x / 1280.0, .62, 1.25))
	while true:
		_wide = maxf(ART.heading().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, _px).x, ART.body().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, _small()).x)
		if _wide <= room.size.x - 110.0 or _px <= 15: break
		_px -= 1
	size = Vector2(_wide + PAD.x * 2.0 + 26.0, _px * 1.3 + _small() * 1.4 + PAD.y * 2.0)
	var rest := Vector2(room.get_center().x - size.x * .5, room.end.y - size.y - room.size.y * .135).round()
	pivot_offset = Vector2(20, size.y * .5)
	position = rest
	modulate.a = 0.0
	rotation = -.02
	queue_redraw()
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, .22)
	if not preload("res://player/feel_prefs.gd").reduce_motion():
		position = rest + Vector2(0, 26)
		tw.tween_property(self, "position", rest, .34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "rotation", .0, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else: rotation = 0.0

func _small() -> int:
	return maxi(13, roundi(_px * .66))

func leave():
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, .18)
	tw.tween_callback(queue_free)

func _draw():
	var h := size.y
	draw_polyline(PackedVector2Array([Vector2(-30, h * .5 - 16), Vector2(-8, h * .5 - 9), Vector2(20, h * .5)]), _satin.darkened(.10), 5.0, true)
	draw_polyline(PackedVector2Array([Vector2(-26, h * .5 + 20), Vector2(-6, h * .5 + 11), Vector2(20, h * .5)]), _satin, 5.0, true)
	draw_style_box(ART.sign(P.PAPER, 16, 0, 0), Rect2(Vector2.ZERO, size))
	draw_circle(Vector2(20, h * .5), 8.0, P.OAT, true, -1, true)
	draw_circle(Vector2(20, h * .5), 4.2, _satin, true, -1, true)
	var x := PAD.x + 13.0
	draw_string(ART.heading(), Vector2(x, PAD.y + ART.heading().get_ascent(_px)), _title, HORIZONTAL_ALIGNMENT_CENTER, _wide, _px, P.INK)
	draw_string(ART.body(), Vector2(x, h - PAD.y - ART.body().get_descent(_small())), _line, HORIZONTAL_ALIGNMENT_CENTER, _wide, _small(), P.WALNUT)
