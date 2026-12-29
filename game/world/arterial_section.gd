extends RefCounted
## One native road cross section for both the geometry and traffic workers.
## Rows are [forward lanes, backward lanes, shared left lanes, total metres].
const PATH := "res://world/arterial_paint.json"

# Degree-two survey joins from an even section to one with an extra
# central lane. Only the wider side tapers. Recheck with the OSM table.
const TAPER_ENDS := [Vector2(1611.,-2020.6), Vector2(1921.1,-2312.8),
	Vector2(3345.2,-3915.8), Vector2(5580.8,3033.2), Vector2(1995.6,-648.8),
	Vector2(4166.7,885.7)]
const TAPER_M := 18.0  # road.gdshader

static func survey() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return data if data is Dictionary else {}

static func find(sections: Dictionary, road: Dictionary, pts: PackedVector2Array) -> Array:
	if OS.has_feature("web") or road["class"] not in ["primary", "secondary"] or pts.size() < 2:
		return []
	if road.has("width_m") or road.has("bridge"): return []
	var key := "%s|%d,%d|%d,%d" % [road["class"], roundi(pts[0].x * 10), roundi(pts[0].y * 10),
		roundi(pts[-1].x * 10), roundi(pts[-1].y * 10)]
	var row = sections.get(key)
	if not row is Array or row.size() != 4: return []
	for value in row:
		if value is not float and value is not int: return []
	if not row[0] in [2.0, 3.0, 4.0] or not row[1] in [2.0, 3.0, 4.0] or not row[2] in [0.0, 1.0]: return []
	var count := int(row[0] + row[1] + row[2])
	if absi(int(row[0] - row[1])) + row[2] != count % 2: return []
	if count < 4 or count > 7 or row[3] < 0.6 + 2.8 * count or row[3] > 0.6 + 3.6 * count:
		return []
	return row

static func marking(section: Array, reverse: bool) -> int:
	var diff := int(section[0] - section[1]) * (-1 if reverse else 1)
	var count := int(section[0] + section[1] + section[2])
	# See road.gdshader. In a reversed chain the yellow pair changes sides.
	return count + (10 if diff == 0 else (20 if diff > 0 else 30))

static func traffic_lane(section: Array) -> float:
	# Use the first lane in each direction beyond the center, leaving odd
	# center lanes clear for turns. Keep the existing single traffic stream.
	var count := int(section[0] + section[1] + section[2])
	return (section[3] - 0.6) / count * (0.5 if count % 2 == 0 else 1.0)
