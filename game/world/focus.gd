# One runtime boundary shared by travel, world content and exploration.
extends RefCounted

static var _polygons := []
static var _loaded := false

static func _load():
	if _loaded: return
	_loaded = true
	if not FileAccess.file_exists("res://data/focus.json"): return
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/focus.json"))
	if not data is Dictionary: return
	for shape in data.get("polygons", []):
		var outer := _ring(shape.outer)
		if outer.size() < 3: continue
		var bounds := Rect2(outer[0], Vector2.ZERO)
		for point in outer: bounds = bounds.expand(point)
		var holes := []
		for hole in shape.get("holes", []): holes.append(_ring(hole))
		_polygons.append({"outer": outer, "holes": holes, "bounds": bounds.grow(0.01)})

static func _ring(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points: result.append(Vector2(point[0], point[1]))
	return result

static func contains(point: Vector2) -> bool:
	_load()
	if not point.is_finite(): return false
	if _polygons.is_empty(): return true # Old fixtures and source-only data generation.
	for shape in _polygons:
		if shape.bounds.has_point(point) and Geometry2D.is_point_in_polygon(point, shape.outer):
			if not shape.holes.any(func(hole): return Geometry2D.is_point_in_polygon(point, hole)):
				return true
	return false

# Closest point inside the polygon, including around municipal boundary holes.
static func nearest(point: Vector2, inset := 5.0) -> Vector2:
	_load()
	if contains(point): return point
	var best := Vector2.INF
	var distance := INF
	for shape in _polygons:
		var rings: Array = [shape.outer] + shape.holes
		for ring in rings:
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
