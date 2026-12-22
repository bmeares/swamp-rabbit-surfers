extends Node3D
# The ground around Mary's stand: how high it is, where the trail runs, where people stop, stand and walk. World
# lookups are made once per half meter and kept, so bikes, people and a dog can ask every frame.
const STAND = preload("res://world/valet_stand.gd")
const COURSE = preload("res://interact/river_course.gd")
const CELL := .5
const NEAR := 14.0           # m from Mary: inside this the Use button belongs to the stand
const FAR := 120.0           # beyond this the day at the stand waits, folded away
const STOPS := [Vector2(1.9, 1.75), Vector2(4.75, 1.75)]              # along, toward: where arriving bikes stop
const WAITS := [Vector2(-2.1, 1.35), Vector2(-4.3, 1.55), Vector2(-3.2, 3.0)]     # where owners wait for them
const RIDE_IN := 34.0        # m upstream of the stand
const WALK_OUT := 36.0       # m downstream
var main: Node
var stand: Node3D
var way := Curve2D.new()     # the trail through the site, upstream end first
var here := 0.0              # where Mary stands on it
var _heights := {}

func setup(owner_main: Node, wheel_stands: Node3D):
	main = owner_main
	stand = wheel_stands
	name = "ValetSite"
	_find_way()

func at(p: Vector2) -> Vector2:
	return STAND.spot(p.x, p.y)

func center() -> Vector3:
	return Vector3(STAND.MARY.x, height(STAND.MARY), STAND.MARY.y)

func local(world: Vector3) -> Vector2:           # along, toward
	var d := Vector2(world.x, world.z) - STAND.MARY
	return Vector2(d.dot(STAND.ALONG), d.dot(STAND.TOWARD))

func _corner(i: Vector2i) -> float:
	if not _heights.has(i): _heights[i] = main.ground(Vector2(i) * CELL, true).y
	return _heights[i]

func height(q: Vector2) -> float:
	var u := q / CELL
	var i := Vector2i(floori(u.x), floori(u.y))
	var f := u - Vector2(i)
	return lerpf(lerpf(_corner(i), _corner(i + Vector2i.RIGHT), f.x), lerpf(_corner(i + Vector2i.DOWN), _corner(i + Vector2i.ONE), f.x), f.y)

func point(q: Vector2) -> Vector3:
	return Vector3(q.x, height(q), q.y)

# Upstream from the river ride's course, downstream along the same mapped trail to Falls Park.
func _find_way():
	var course = COURSE.new()
	var up := PackedVector2Array()
	if course.build(main.wj):
		var s := RIDE_IN + 8.0
		while s > 1.0:
			up.append(course.at(s))
			s -= 2.0
	else:
		up = PackedVector2Array([at(Vector2(RIDE_IN, 2.6))])
	var down := PackedVector2Array()
	var best := 6.0
	for i in main.wj.trail.size():
		var line: Array = main.wj.trail[i]
		for n in line.size() - 1:
			var a := COURSE.point(line[n])
			var b := COURSE.point(line[n + 1])
			var near := Geometry2D.get_closest_point_to_segment(STAND.MARY, a, b)
			if near.distance_to(STAND.MARY) >= best: continue
			best = near.distance_to(STAND.MARY)
			down.clear()
			# downstream is away from the first upstream points
			var forward: bool = a.distance_to(up[0]) > b.distance_to(up[0])
			var k := n if forward else n + 1
			while k >= 0 and k < line.size() and down.size() < 14:
				down.append(COURSE.point(line[k]))
				k += -1 if forward else 1
	for p in up: way.add_point(p)
	for p in down:
		if p.distance_to(up[-1]) > 2.5 and (p - STAND.MARY).dot(STAND.ALONG) < 0.0: way.add_point(p)
	here = way.get_closest_offset(at(Vector2(0, 2.4)))

# Points along the trail between two distances from the stand (negative = upstream), `lane` m to the river side.
func along_way(from: float, to: float, lane := 0.0, step := 1.6) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(1, ceili(absf(to - from) / step))
	for i in n + 1:
		var s := clampf(here + lerpf(from, to, float(i) / n), .1, way.get_baked_length() - .1)
		var p := way.sample_baked(s)
		var d := way.sample_baked(s - .8).direction_to(way.sample_baked(s + .8))
		out.append(p + Vector2(d.y, -d.x) * lane)
	return out

func reach(downstream: bool) -> float:
	return way.get_baked_length() - here if downstream else here
