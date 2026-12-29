# Polyline + projection helpers for the crowd, traffic, trolley and pedicabs. A "line" is a Dictionary
# {pts: PackedVector2Array (Godot x/z), cum: PackedFloat32Array (arc length at each vertex), len}.
extends RefCounted

# data/geo/frame.json: +proj=tmerc on WGS84 centered on the Liberty Bridge, k=1; Godot X = east, Z = -north.
# Snyder (1987) eq. 8-9/8-10 series, mm-accurate over the 20 km world. Only bike_lanes.geojson needs it:
# every other layer the crowd reads is already projected in world.json / places.json.
const LAT0 := 34.84545
const LON0 := -82.40113
const A := 6378137.0
const F := 1.0 / 298.257223563

static func _m(phi: float, e2: float) -> float:
	var e4 := e2 * e2
	var e6 := e4 * e2
	return A * ((1 - e2 / 4 - 3 * e4 / 64 - 5 * e6 / 256) * phi - (3 * e2 / 8 + 3 * e4 / 32 + 45 * e6 / 1024) * sin(2 * phi)
		+ (15 * e4 / 256 + 45 * e6 / 1024) * sin(4 * phi) - (35 * e6 / 3072) * sin(6 * phi))

static func tm(lat: float, lon: float) -> Vector2:
	var e2 := F * (2 - F)
	var ep2 := e2 / (1 - e2)
	var phi := deg_to_rad(lat)
	var n := A / sqrt(1 - e2 * sin(phi) ** 2)
	var t := tan(phi) ** 2
	var c := ep2 * cos(phi) ** 2
	var a := deg_to_rad(lon - LON0) * cos(phi)
	var x := n * (a + (1 - t + c) * a ** 3 / 6 + (5 - 18 * t + t * t + 72 * c - 58 * ep2) * a ** 5 / 120)
	var y := _m(phi, e2) - _m(deg_to_rad(LAT0), e2) + n * tan(phi) * (a * a / 2 + (5 - t + 9 * c + 4 * c * c) * a ** 4 / 24
		+ (61 - 58 * t + t * t + 600 * c - 330 * ep2) * a ** 6 / 720)
	return Vector2(x, -y)

static func line(pts) -> Dictionary:
	var p := PackedVector2Array()
	for q in pts:
		p.append(q if q is Vector2 else Vector2(q[0], q[1]))
	var cum := PackedFloat32Array([0.0])
	for i in p.size() - 1:
		cum.append(cum[i] + p[i].distance_to(p[i + 1]))
	return {"pts": p, "cum": cum, "len": cum[-1]}

# The way pts, led round something that stands in the middle of it: spot is [middle, the way it faces, radius], and nobody goes behind it.
static func around(pts: Array, spot: Array) -> Array:
	var middle: Vector2 = spot[0]
	if middle.distance_to(Vector2(pts[0][0], pts[0][1])) > 400.0: return pts
	var bent := []
	for i in pts.size():
		var q := Vector2(pts[i][0], pts[i][1])
		if i > 0:
			var from := Vector2(pts[i - 1][0], pts[i - 1][1])
			var by := Geometry2D.get_closest_point_to_segment(middle, from, q)
			if by.distance_to(middle) < spot[2] and by.distance_to(from) > .3 and by.distance_to(q) > .3: bent.append(_aside(by, spot))
		bent.append(q if q.distance_to(middle) >= spot[2] else _aside(q, spot))
	return bent

static func _aside(q: Vector2, spot: Array) -> Vector2:
	var out: Vector2 = (q - spot[0]).normalized()
	if out.dot(spot[1]) < 0.0: out = out.bounce(spot[1].normalized())
	return spot[0] + out * spot[2]

static func seg(l: Dictionary, s: float) -> int:
	var cum: PackedFloat32Array = l.cum
	return clampi(cum.bsearch(s) - 1, 0, cum.size() - 2)

static func _point(pts: PackedVector2Array, cum: PackedFloat32Array, i: int, s: float) -> Vector2:
	var d := cum[i + 1] - cum[i]
	return pts[i].lerp(pts[i + 1], clampf((s - cum[i]) / maxf(d, 0.001), 0, 1))

static func at(l: Dictionary, s: float) -> Vector2:
	return _point(l.pts, l.cum, seg(l, s), s)

static func tangent(l: Dictionary, s: float) -> Vector2:
	var i := seg(l, s)
	var pts: PackedVector2Array = l.pts
	return (pts[i + 1] - pts[i]).normalized()

# A moving agent needs both at and tangent. Locate the segment just once.
static func frame(l: Dictionary, s: float) -> Transform2D:
	var i := seg(l, s)
	var pts: PackedVector2Array = l.pts
	var f := (pts[i + 1] - pts[i]).normalized()
	return Transform2D(f, right(f), _point(pts, l.cum, i, s))

# Right-hand normal of travel direction f (Godot x/z): facing north (0,-1) -> east (1,0).
static func right(f: Vector2) -> Vector2:
	return Vector2(-f.y, f.x)

# Distance from p to the polyline.
static func dist(l: Dictionary, p: Vector2) -> float:
	var best := INF
	for i in l.pts.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, l.pts[i], l.pts[i + 1])))
	return best

# Join polylines sharing endpoints (within 1 m) into the longest chain through `start` (ponytail: greedy).
static func chain(lines: Array, start: Vector2) -> PackedVector2Array:
	var left := lines.map(func(l): return PackedVector2Array(l.map(func(q): return Vector2(q[0], q[1]))))
	left.sort_custom(func(a, b): return minf(a[0].distance_to(start), a[-1].distance_to(start)) < minf(b[0].distance_to(start), b[-1].distance_to(start)))
	var out: PackedVector2Array = left.pop_front()
	if out[-1].distance_to(start) < out[0].distance_to(start):
		out.reverse()
	var grew := true
	while grew:
		grew = false
		for i in left.size():
			var l: PackedVector2Array = left[i]
			if l[0].distance_to(out[-1]) < 1.0:
				out.append_array(l.slice(1))
			elif l[-1].distance_to(out[-1]) < 1.0:
				l.reverse()
				out.append_array(l.slice(1))
			else:
				continue
			left.remove_at(i)
			grew = true
			break
	return out

static func yaw(f: Vector2) -> float:  # Godot rotation.y so local -Z faces f
	return atan2(-f.x, -f.y)
