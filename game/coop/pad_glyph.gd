# b51: one player's seat as a small controller glyph in the player's color: filled when someone has it, an outline
# that gently pulses with "Press A" under it when it is free (the drop-in toast and Pause > Friends).
extends Control

const INK := Color(0.07, 0.045, 0.03)
var tint := Color.WHITE
var joined := false
var label := ""
var _t := 0.0

func _init(c: Color = Color.WHITE, taken := false, text := ""):
	tint = c
	joined = taken
	label = text
	custom_minimum_size = Vector2(64, 58)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(dt: float):
	if joined: return
	_t += dt
	queue_redraw()

func _pad_shape(at: Vector2, w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	# a rounded body with two grips: an ellipse-ish outline sampled around the centre
	for i in 40:
		var a := TAU * i / 40.0
		var c := cos(a)
		var s := sin(a)
		var grip := maxf(0.0, s) * (0.35 if absf(c) > 0.45 else 0.0)  # the lower corners hang down as grips
		pts.append(at + Vector2(c * w * 0.5, s * h * 0.5 + grip * h))
	return pts

func _draw():
	var at := Vector2(size.x * 0.5, 17.0)
	var body := _pad_shape(at, 46.0, 22.0)
	var a := 1.0 if joined else 0.55 + 0.45 * sin(_t * 4.0)
	if joined:
		draw_colored_polygon(body, tint)
		draw_circle(at + Vector2(-10, -1), 3.2, Color(INK, 0.8))
		draw_circle(at + Vector2(10, -1), 3.2, Color(INK, 0.8))
	else:
		var loop := body.duplicate()
		loop.append(body[0])
		draw_polyline(loop, Color(tint, a), 2.0, true)
	var f := get_theme_default_font()
	var t := label
	var fs := 14
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2((size.x - w) * 0.5, 50.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(tint, 1.0 if joined else a))
