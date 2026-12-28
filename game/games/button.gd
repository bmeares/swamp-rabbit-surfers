extends Control
## A controller button (or the key for it), drawn: colored like on the pad, no pictures to load.
const KIT := preload("res://games/kit.gd")
const FACE := {"a": Color("5aa545"), "b": Color("d2503c"), "x": Color("3f7fd0"), "y": Color("e0a52c")}
const DRIVING := {"rt": "Go", "lt": "Stop", "rb": "Hop", "x": "Item"}
const KEY := {"a": "Space", "b": "Shift", "x": "E", "y": "Q", "stick": "WASD", "rt": "W", "lt": "S", "rb": "C", "lb": "Z", "start": "Tab", "lr": "A D", "ud": "W S"}
static var keys := false      # player 1 sits at the keyboard
var what := "a"

static func make(w: String, px: float) -> Control:
	var b: Control = load("res://games/button.gd").new()
	b.what = w
	var wide: bool = (keys and KEY.get(w, w).length() > 1) or w in ["rt", "lt", "rb", "lb", "start"] or w in DRIVING.values()
	b.custom_minimum_size = Vector2(px * (1.7 if wide else 1.0), px)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

static func row(list: Array, k := 1.0, dark := true) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", int(18 * k))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for e in list:
		var i := HBoxContainer.new()
		i.add_theme_constant_override("separation", int(7 * k))
		i.add_child(make(e[0], 32 * k))
		i.add_child(KIT.label(e[1], int(21 * k), KIT.PAPER if dark else KIT.INK, false, int(8 * k) if dark else 0))
		h.add_child(i)
	return h

func _draw():
	var c := size * .5
	var r := size.y * .5
	var f := KIT.text_font(800)
	if keys or what in ["rt", "lt", "rb", "lb", "start"] or what in DRIVING.values():
		var t: String = KEY.get(what, what) if keys else {"start": "Start"}.get(what, what.to_upper())
		if what in DRIVING.values(): t = what
		draw_style_box(KIT.card(KIT.PAPER, int(r * .5), KIT.INK, 2, 0), Rect2(Vector2.ZERO, size))
		var px := int(size.y * (.5 if t.length() < 5 else .4))
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
		draw_string(f, c + Vector2(-w.x * .5, px * .36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, KIT.INK)
		return
	if what in ["stick", "lr", "ud"]:
		draw_circle(c, r, KIT.INK)
		draw_circle(c, r * .88, Color("56463c"))
		draw_circle(c, r * .5, KIT.PAPER)
		for a in ([0, 1, 2, 3] if what == "stick" else [0, 2] if what == "lr" else [1, 3]):
			var d := Vector2.RIGHT.rotated(a * PI / 2)
			draw_colored_polygon([c + d * r * .84, c + d * r * .6 + d.orthogonal() * r * .17, c + d * r * .6 - d.orthogonal() * r * .17], KIT.PAPER)
		return
	draw_circle(c, r, KIT.INK)
	draw_circle(c, r * .88, FACE.get(what, KIT.PLUM))
	var px := int(size.y * .62)
	var t := what.to_upper()
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	draw_string(f, c + Vector2(-w.x * .5, px * .35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, KIT.PAPER)
