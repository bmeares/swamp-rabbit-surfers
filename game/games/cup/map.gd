extends Control
## The lap as a small drawing with everybody on it.
const KIT := preload("res://games/kit.gd")
var race: Node
var _line := PackedVector2Array()
var _cut := []
var _box := Rect2()

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)
	_fit()
func _fit():
	var w = race.track.main
	_box = Rect2(Vector2(w.p[0].x, w.p[0].z), Vector2.ZERO)
	for p in w.p: _box = _box.expand(Vector2(p.x, p.z))
	_line.clear()
	for i in range(0, w.n, 2): _line.append(_on(w.p[i]))
	_line.append(_line[0]); _line.append(_line[1])
	_cut = race.track.ways.slice(1).map(func(c): return PackedVector2Array(Array(c.p).map(_on)))
func _on(p: Vector3) -> Vector2:
	var s := minf((size.x - 24) / _box.size.x, (size.y - 24) / _box.size.y)
	return size * .5 + (Vector2(p.x, p.z) - _box.get_center()) * s
func _process(_dt: float): queue_redraw()
func _draw():
	var k := minf(size.x, size.y) / 150.0
	draw_polyline(_line, Color(KIT.INK, .85), 12 * k, true)
	for c in _cut: draw_polyline(c, Color(KIT.INK, .6), 7 * k, true)
	draw_polyline(_line, KIT.PAPER, 6.5 * k, true)
	for c in _cut: draw_polyline(c, KIT.OAT, 3 * k, true)
	var a := _on(race.track.main.spot(0, -9))
	draw_line(a, _on(race.track.main.spot(0, 9)), KIT.RUST, 4 * k, true)
	var jump: Dictionary = race.track.launch
	if not jump.is_empty():
		var at := _on(race.track.main.spot(jump.lip, jump.x))
		var up := (_on(race.track.main.spot(jump.lip + 4, jump.x)) - at).normalized() * k
		var wing := up.orthogonal() * 5
		var arrow := PackedVector2Array([at - up * 3 - wing, at + up * 3, at - up * 3 + wing])
		draw_polyline(arrow, KIT.INK, 7 * k, true)
		draw_polyline(arrow, Color("60e5ff"), 3.5 * k, true)
	var l: Array = race.karts.values()
	l.sort_custom(func(x, y): return x.place > y.place)
	for q in l:
		var r := (6.5 if q.seat.human() else 4.6) * k
		draw_circle(_on(q.position), r + 2 * k, KIT.INK, true, -1, true)
		draw_circle(_on(q.position), r, q.seat.color(), true, -1, true)
