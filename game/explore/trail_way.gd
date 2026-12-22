extends RefCounted
# The trail from where somebody is, the way they are going: a line some hundred metres long, measured from there. It takes the
# same turns as the bike does by itself (player/trail_steering.gd), so whatever runs along it stays in front of her.
var points := PackedVector2Array()
var along := PackedFloat32Array()
var length := 0.0
var _at := 1        # the stretch she was on last

# false: no trail within `reach` metres, or she is riding across it.
func lay(main: Node, here: Vector2, dir: Vector2, metres: float, reach := 4.5) -> bool:
	points.clear()
	along.clear()
	length = 0.0
	_at = 1
	var world: Node = main.get_node_or_null("World")
	var p: Node = main.me()
	if world == null or p == null or not world.has_method("trail_index"): return false
	var steer: RefCounted = p._trail_steering
	if steer._map_id != world.get_instance_id(): steer.bind(world, main.wj)
	var best := INF
	var from := Vector2.ZERO
	var end := Vector2.ZERO
	var way := Vector2.ZERO
	for line: Array in steer._grid.get(world._cell(here), []):
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var q := Geometry2D.get_closest_point_to_segment(here, a, b)
		var gap := q.distance_to(here)
		var ahead := a.direction_to(b).dot(dir)
		if gap > reach or absf(ahead) < .35 or gap + 2.0 * (1.0 - absf(ahead)) >= best: continue
		best = gap + 2.0 * (1.0 - absf(ahead))
		from = q
		end = b if ahead > 0.0 else a
		way = a.direction_to(b) * signf(ahead)
	if is_inf(best): return false
	points.append(from)
	along.append(0.0)
	while length < metres and points.size() < 600:
		if points[-1].distance_to(end) > .05:
			length += points[-1].distance_to(end)
			points.append(end)
			along.append(length)
		var next: Vector2 = steer._next(world, end, way)
		if next == end: break
		way = end.direction_to(next)
		end = next
	return points.size() > 1

func _spot(d: float) -> Vector2:
	d = clampf(d, 0.0, length)
	var i := clampi(along.bsearch(d), 1, along.size() - 1)
	return points[i - 1].lerp(points[i], (d - along[i - 1]) / maxf(.001, along[i] - along[i - 1]))

# The place d metres on, and the direction there. The corners of the line are rounded off.
func at(d: float) -> Vector2: return _spot(d) * .5 + (_spot(d - 1.6) + _spot(d + 1.6)) * .25
func heading(d: float) -> Vector2:
	var way := _spot(d + 1.8) - _spot(d - 1.8)
	return way.normalized() if way.length_squared() > .01 else Vector2.RIGHT

# How far along somebody is, looked up near the place where they were last; `away` is how far they are from the line.
var away := 0.0
func where(q: Vector2, everywhere := false) -> float:
	var best := INF
	var found := 0.0
	var low := 1 if everywhere else maxi(1, _at - 4)
	var high := points.size() - 1 if everywhere else mini(points.size() - 1, _at + 8)
	for i in range(low, high + 1):
		var c := Geometry2D.get_closest_point_to_segment(q, points[i - 1], points[i])
		var gap := c.distance_squared_to(q)
		if gap >= best: continue
		best = gap
		found = along[i - 1] + points[i - 1].distance_to(c)
		_at = i
	away = sqrt(best)
	return found
