extends Control
## A small drawn carrot, for numbers.
const KIT := preload("res://games/kit.gd")
static func make(px: float) -> Control:
	var c: Control = load("res://games/carrot.gd").new()
	c.custom_minimum_size = Vector2(px, px)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
func _draw():
	var s := size.y
	for a in [-.5, 0.0, .5]: draw_line(Vector2(.66, .34) * s, Vector2(.66, .34) * s + Vector2.UP.rotated(.7 + a) * s * .34, KIT.MOSS, s * .11, true)
	var p := PackedVector2Array()
	var d := Vector2(-.707, .707)
	for i in 9: p.append(Vector2(.62, .38) * s + Vector2.from_angle(-PI * .75 + PI * i / 8.0) * s * .2)
	p.append(Vector2(.62, .38) * s + d * s * .66)
	draw_colored_polygon(p, Color("ef7f2d"))
	for i in 2: draw_line(Vector2(.5, .4) * s + d * s * (.12 + .16 * i), Vector2(.56, .46) * s + d * s * (.12 + .16 * i), Color("c95f1b"), s * .05, true)
