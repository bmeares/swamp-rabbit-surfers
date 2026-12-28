extends Control
## What one person sees over their picture: place, lap, item. Drawn by hand, no boxes.
const KIT := preload("res://games/kit.gd")
var race: Node
var kart: Node3D
var k := 1.0
var mirror := false             # the place on the right: pictures at the right edge
var low := false                # the item at the bottom: pictures in the lower row, the map is above
var touch := false              # one driver: place below the lap, item beside Pause
var _place := 0
var _pop := 0.0
var _item := ""
var _item_pop := 0.0
var _t := 0.0
var _lap := 0
var _lap_pop := 0.0

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _process(dt: float):
	if kart == null: return
	_t += dt
	_pop = maxf(0, _pop - dt * 4); _item_pop = maxf(0, _item_pop - dt * 4); _lap_pop = maxf(0, _lap_pop - dt * 1.4)
	if kart.place != _place: _place = kart.place; _pop = 1.0
	if kart.item != _item: _item = kart.item; _item_pop = 1.0
	if race.lap_of(kart) != _lap: _lap = race.lap_of(kart); _lap_pop = 1.0
	queue_redraw()

static func nth(n: int) -> String: return ["st", "nd", "rd"][n - 1] if n < 4 else "th"
func say(t: String, at: Vector2, px: float, col: Color, big := true, line := .22):
	var f := KIT.display(800) if big else KIT.text_font(800)
	draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), int(px * line), KIT.INK)
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), col)
static func wide(t: String, px: float, big := true) -> float: return (KIT.display(800) if big else KIT.text_font(800)).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x

func _item_center() -> Vector2:
	if touch: return Vector2(size.x - 204 * k, 72 * k)
	return Vector2(59 * k if mirror else size.x - 59 * k, size.y - 59 * k if low else 59 * k)

func _draw():
	if kart == null: return
	var m := 20.0 * k
	if kart.done_at < 0:
		var px := (92.0 + 26.0 * _pop) * k
		var col: Color = [KIT.GOLD, Color("dfe6ea"), Color("eeb184")][_place - 1] if _place <= 3 else KIT.PAPER
		var y := 174 * k if touch else size.y - m
		var wd := wide(str(_place), px)
		var x := m if not mirror else size.x - m - wd - 3 * k - wide(nth(_place), px * .42)
		say(str(_place), Vector2(x, y), px, col)
		say(nth(_place), Vector2(x + wd + 3 * k, y - px * .36), px * .42, col)
		var lp := (34.0 + 12 * _lap_pop) * k
		var lt := "%d/%d" % [mini(_lap, race.LAPS), race.LAPS]
		x = m if not mirror else size.x - m - 40 * k - wide(lt, lp)
		_flag(Vector2(x, m + 4 * k), 26 * k)
		say(lt, Vector2(x + 40 * k, m + 30 * k), lp, KIT.PAPER if _lap < race.LAPS else KIT.GOLD)
	elif race.host == null or race.host.phase != "places":
		var t := "%d%s" % [_place, nth(_place)]
		var px := 104.0 * k
		say(t, Vector2(size.x * .5 - wide(t, px) * .5, size.y * .24), px, KIT.GOLD)
	if kart.item != "" or kart.item_wait > 0:
		var r := (39.0 + 9.0 * _item_pop) * k
		var c := _item_center()
		draw_circle(c + Vector2(0, 3 * k), r + 4 * k, Color(KIT.INK, .35), true, -1, true)
		draw_circle(c, r + 4 * k, KIT.INK, true, -1, true)
		draw_circle(c, r, KIT.PAPER, true, -1, true)
		var id: String = kart.item if kart.item_wait <= 0 else race.ITEMS[int(_t * 14) % race.ITEMS.size()]
		icon(id, c, r * .72)
	if kart.wrong > .8 and fmod(_t, .8) < .56: _back_arrow(Vector2(size.x * .5, size.y * .3), 46 * k)

func _flag(at: Vector2, s: float):
	draw_line(at, at + Vector2(0, s * 1.15), KIT.INK, 5 * k, true)
	draw_rect(Rect2(at + Vector2(-1, -1) * k, Vector2(s * 1.25, s * .85) + Vector2(4, 3) * k), KIT.INK)
	for y in 3: for x in 4: draw_rect(Rect2(at + Vector2(x * s * .31 + k, y * s * .28 + k), Vector2(s * .31, s * .28)), KIT.PAPER if (x + y) % 2 else KIT.INK)

func _back_arrow(c: Vector2, r: float):      # turn around, please
	for q in [[KIT.INK, 24.0], [KIT.HONEY, 13.0]]:
		draw_arc(c, r, -PI * .95, PI * .35, 26, q[0], q[1] * k, true)
		var e := c + Vector2(cos(-PI * .95), sin(-PI * .95)) * r
		var g: float = (r * .52) if q[0] == KIT.HONEY else r * .72
		draw_colored_polygon(PackedVector2Array([e + Vector2(-g, -g * .1), e + Vector2(g, -g * .1), e + Vector2(0, g * 1.15)]), q[0])

## The five things, as small pictures.
func icon(id: String, c: Vector2, r: float):
	var ink := KIT.INK
	match id:
		"peach":
			draw_circle(c + Vector2(0, r * .12), r * .82, Color("e8734a"), true, -1, true)
			draw_circle(c + Vector2(-r * .16, r * .02), r * .64, Color("f7a766"), true, -1, true)
			draw_arc(c + Vector2(r * .62, r * .1), r * .72, PI * .72, PI * 1.3, 14, Color("c9502f"), r * .09, true)
			_leaf(c + Vector2(r * .05, -r * .62), r * .62, -.5, KIT.MOSS)
		"soap":
			for q in [[-.42, .28, .36], [.4, .34, .42], [.0, .1, .5], [-.25, -.42, .22], [.34, -.38, .3], [.05, -.72, .14]]:
				draw_circle(c + Vector2(q[0], q[1]) * r, q[2] * r, Color("7cc4de"), true, -1, true)
				draw_circle(c + Vector2(q[0] - q[2] * .1, q[1] - q[2] * .1) * r, q[2] * r * .78, Color("cdeef7"), true, -1, true)
				draw_circle(c + Vector2(q[0] - q[2] * .35, q[1] - q[2] * .4) * r, q[2] * r * .2, Color.WHITE, true, -1, true)
		"carrot":
			var d := Vector2(-.62, .72).normalized()
			var s := Vector2(-d.y, d.x)
			var top := c - d * r * .42
			draw_colored_polygon(PackedVector2Array([top + s * r * .4, top - d * r * .14, top - s * r * .4, c + d * r * .95]), Color("ef7f2f"))
			draw_circle(top, r * .4, Color("ef7f2f"), true, -1, true)
			for q in [.0, .34, .62]: draw_line(top + d * r * q + s * r * (.3 - q * .3), top + d * r * q + s * r * (.02 - q * .1), Color("c95e1c"), r * .08, true)
			for q in [-.55, 0.0, .55]: _leaf(top - d * r * .25, r * .62, d.angle() + PI + PI / 2 + q - PI / 2, KIT.MOSS)
		"umbrella":
			draw_line(c + Vector2(0, -r * .2), c + Vector2(0, r * .72), Color("7a4a2e"), r * .13, true)
			draw_arc(c + Vector2(-r * .17, r * .72), r * .17, 0, PI, 10, Color("7a4a2e"), r * .13, true)
			for i in 4:
				var a := PI + PI * i / 4
				var pts := PackedVector2Array([c + Vector2(0, r * .02)])
				for q in 6: pts.append(c + Vector2(cos(a + PI / 4 * q / 5) * r * .95, r * .02 + sin(a + PI / 4 * q / 5) * r * .92))
				draw_colored_polygon(pts, Color("e58aa8") if i % 2 else Color("f4c7d3"))
		"ducks":
			for q in [[.38, -.3, .62], [-.4, -.12, .62], [.1, .34, .82]]:
				var o: Vector2 = c + Vector2(q[0], q[1]) * r
				var z: float = q[2] * r
				draw_circle(o + Vector2(-z * .1, z * .16), z * .52, Color("d99a1f"), true, -1, true)
				draw_circle(o + Vector2(-z * .1, z * .1), z * .46, Color("fbd04f"), true, -1, true)
				draw_circle(o + Vector2(z * .3, -z * .36), z * .34, Color("fbd04f"), true, -1, true)
				draw_colored_polygon(PackedVector2Array([o + Vector2(z * .56, -z * .46), o + Vector2(z * .94, -z * .3), o + Vector2(z * .56, -z * .2)]), Color("ee7a2e"))
				draw_circle(o + Vector2(z * .38, -z * .44), z * .07, ink, true, -1, true)

func _leaf(at: Vector2, l: float, a: float, col: Color):
	var d := Vector2(cos(a), sin(a))
	var s := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([at, at + d * l * .35 + s * l * .2, at + d * l * .75 + s * l * .14, at + d * l, at + d * l * .75 - s * l * .14, at + d * l * .35 - s * l * .2]), col)
