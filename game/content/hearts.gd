# b36 SOCIAL: five friendship hearts drawn as vector shapes (the theme fonts have no outline heart), used by the
# conversation header (ui/conversation.gd) and the journal's Friends section (ui/journal.gd).
# level 0..5 full hearts; frac 0..1 fills the next heart from the bottom; pulse briefly scales the newest heart.
extends Control

const MENUS = preload("res://ui/menus.gd")
const FULL := Color("e07a5f")
const EMPTY := Color(0.96, 0.9, 0.8, 0.22)

var level := 0
var frac := 0.0
var heart := 18.0
var gap := 5.0
var _pulse := 0.0

func _init(size_px := 18.0):
	heart = size_px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(heart * 5 + gap * 4, heart)

func set_value(lvl: int, f: float, pulse := false):
	level = clampi(lvl, 0, 5)
	frac = clampf(f, 0.0, 1.0) if level < 5 else 0.0
	if pulse: _pulse = 1.0
	queue_redraw()

func _process(dt: float):
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - dt * 1.6)
		queue_redraw()

static func outline(c: Vector2, s: float) -> PackedVector2Array:
	# a classic heart curve, s = full width
	var pts := PackedVector2Array()
	for i in 40:
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		pts.append(c + Vector2(x, -y) * (s / 34.0))
	return pts

func _draw():
	for i in 5:
		var c := Vector2(heart * 0.5 + i * (heart + gap), heart * 0.52)
		var s := heart
		if i == level - 1 and _pulse > 0.0: s *= 1.0 + 0.35 * sin(_pulse * PI)
		var pts := outline(c, s)
		draw_colored_polygon(outline(c + Vector2(0, 1.2), s), Color(0, 0, 0, 0.35))
		if i < level:
			draw_colored_polygon(pts, FULL)
		else:
			draw_colored_polygon(pts, EMPTY)
			if i == level and frac > 0.0:  # the next heart fills from the bottom
				var cut := c.y + s * 0.5 - s * frac
				var box := PackedVector2Array([Vector2(c.x - s, cut), Vector2(c.x + s, cut), Vector2(c.x + s, c.y + s), Vector2(c.x - s, c.y + s)])
				for part in Geometry2D.intersect_polygons(pts, box):
					if part.size() >= 3: draw_colored_polygon(part, Color(FULL, 0.75))
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, Color(MENUS.GOLD, 0.85 if i < level else 0.4), 1.2, true)
