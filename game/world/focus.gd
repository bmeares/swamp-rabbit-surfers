# One runtime boundary shared by travel, world content and exploration.
extends RefCounted

static var _polygons := []
static var _loaded := false
static var _rings := []
const CELL_M := 64.0

static func _load():
	if _loaded: return
	_loaded = true
	if not FileAccess.file_exists("res://data/focus.json"): return
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/focus.json"))
	if not data is Dictionary: return
	for shape in data.get("polygons", []):
		var outer := _ring(shape.outer)
		if outer.size() < 3: continue
		var outer_id := _index_ring(outer)
		var holes := []
		for hole in shape.get("holes", []):
			var ring := _ring(hole)
			if ring.size() >= 3:
				holes.append(_index_ring(ring))
		_polygons.append({"outer": outer_id, "holes": holes,
			"bounds": _rings[outer_id].bounds})

static func _ring(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points: result.append(Vector2(point[0], point[1]))
	return result

static func _index_ring(points: PackedVector2Array) -> int:
	var lo := points[0]
	var hi := points[0]
	var rows := {}
	for i in points.size():
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		lo = lo.min(a)
		hi = hi.max(a)
		for row in range(floori(minf(a.y, b.y) / CELL_M),
				floori(maxf(a.y, b.y) / CELL_M) + 1):
			rows.get_or_add(row, []).append(i)
	var id := _rings.size()
	_rings.append({"points": points, "bounds": Rect2(lo, hi - lo), "rows": rows})
	return id

static func contains(point: Vector2) -> bool:
	_load()
	return _contains(point, true)

static func _exact_contains(point: Vector2) -> bool:
	_load()
	return _contains(point, false)

static func _contains(point: Vector2, indexed: bool) -> bool:
	if not point.is_finite(): return false
	if _polygons.is_empty(): return true # Old fixtures and source-only data generation.
	for shape in _polygons:
		if not _in_bounds(point, shape.bounds):
			continue
		var outer_state: int = _ring_state(point, shape.outer, indexed)
		if outer_state == 0:
			continue
		if outer_state == 2:
			return true
		var in_hole := false
		for hole_id in shape.holes:
			var hole_state: int = _ring_state(point, hole_id, indexed)
			if hole_state == 2:
				return true # A polygon includes the edge of each hole.
			if hole_state == 1:
				in_hole = true
				break
		if not in_hole:
			return true
	return false

static func _in_bounds(point: Vector2, bounds: Rect2) -> bool:
	return point.x >= bounds.position.x - 0.0001 and point.x <= bounds.end.x + 0.0001 \
		and point.y >= bounds.position.y - 0.0001 and point.y <= bounds.end.y + 0.0001

# 0 outside, 1 inside, 2 on an edge. A horizontal ray only needs edges that
# cross its 64 m Y row; this preserves the source polygon's holes and boundaries.
static func _ring_state(point: Vector2, ring_id: int, indexed: bool) -> int:
	var ring: Dictionary = _rings[ring_id]
	if not _in_bounds(point, ring.bounds):
		return 0
	var points: PackedVector2Array = ring.points
	var edges: Array = ring.rows.get(floori(point.y / CELL_M), []) if indexed else range(points.size())
	var inside := false
	for i in edges:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % points.size()]
		var delta := b - a
		if delta.length_squared() < 1e-10:
			continue # exported rings repeat their first vertex at the end
		var rel := point - a
		if absf(rel.cross(delta)) <= 0.0001 * maxf(delta.length(), 1.0) \
				and rel.dot(delta) >= -0.0001 and rel.dot(delta) <= delta.length_squared() + 0.0001:
			return 2
		if (a.y > point.y) != (b.y > point.y):
			var cross_x: float = a.x + (point.y - a.y) * delta.x / delta.y
			if point.x < cross_x:
				inside = not inside
	return 1 if inside else 0

# Closest point inside the polygon, including around municipal boundary holes.
static func nearest(point: Vector2, inset := 5.0) -> Vector2:
	_load()
	if contains(point): return point
	var best := Vector2.INF
	var distance := INF
	for shape in _polygons:
		var ring_ids: Array = [shape.outer] + shape.holes
		for ring_id in ring_ids:
			var ring: PackedVector2Array = _rings[ring_id].points
			for i in ring.size():
				var a: Vector2 = ring[i]
				var b: Vector2 = ring[(i + 1) % ring.size()]
				var q := Geometry2D.get_closest_point_to_segment(point, a, b)
				if q.distance_squared_to(point) >= distance: continue
				var normal := (b - a).orthogonal().normalized()
				for side in [1.0, -1.0]:
					var candidate: Vector2 = q + normal * inset * side
					if contains(candidate):
						best = candidate
						distance = q.distance_squared_to(point)
	return best if best.is_finite() else Vector2.ZERO
