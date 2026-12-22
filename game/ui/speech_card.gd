extends Control
## A few words over somebody's head: the cream card of the talk pill, the same size on the screen however far away they
## stand, so that it can be read from the saddle. content/hellos.gd moves it, it only draws again for new words.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const WIDE := 340.0          # px a line may be long
const PAD := Vector2(17, 9)
const TAIL := Vector2(9, 11)
var _who := ""
var _words := ""
var _px := 20
var _body := Vector2.ZERO    # the size of the words
var _tail_x := 0.0

func _init():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0

func put(who: String, words: String):
	_who = who
	_words = words
	_px = roundi(20.0 * preload("res://ui/a11y_prefs.gd").caption_scale())
	_body = ART.body().get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, WIDE, _px)
	_body.x = maxf(_body.x, ART.bold().get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, _px - 5).x)
	size = _body + PAD * 2.0 + Vector2(0, _px if who != "" else 0)      # somebody she does not know has no name on it
	queue_redraw()

# tip: where the tail points (over the head); room: the part of the screen this card may use. at_edge: they are out of view.
func place(tip: Vector2, room: Rect2, at_edge := false):
	var at := tip - Vector2(size.x * 0.5, size.y + TAIL.y)
	at.x = clampf(at.x, room.position.x, maxf(room.position.x, room.end.x - size.x))
	at.y = clampf(at.y, room.position.y, maxf(room.position.y, room.end.y - size.y))
	position = at.round()
	var x := clampf(tip.x - at.x, 26.0, size.x - 26.0) if not at_edge else -1.0
	if absf(x - _tail_x) > 0.5:
		_tail_x = x
		queue_redraw()

func _draw():
	if _words == "": return
	draw_style_box(ART.sign(P.PAPER, 18, 0, 0), Rect2(Vector2.ZERO, size))
	if _tail_x > 0.0:
		draw_colored_polygon(PackedVector2Array([Vector2(_tail_x - TAIL.x, size.y - 1), Vector2(_tail_x + TAIL.x, size.y - 1), Vector2(_tail_x, size.y + TAIL.y)]), P.PAPER)
	var y := PAD.y + ART.bold().get_ascent(_px - 5)
	if _who != "": draw_string(ART.bold(), Vector2(PAD.x, y), _who, HORIZONTAL_ALIGNMENT_CENTER, _body.x, _px - 5, P.MOSS)
	draw_multiline_string(ART.body(), Vector2(PAD.x, PAD.y + (_px - 2 if _who != "" else 0) + ART.body().get_ascent(_px)), _words, HORIZONTAL_ALIGNMENT_CENTER, _body.x, _px, -1, P.INK)
