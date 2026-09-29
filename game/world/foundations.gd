# A footprint-level foundation plan. The caller supplies the terrain heights at
# the footprint vertices and, when known, the nearest street segment. This is
# deliberately geometry-only: applying the pad to Terrain3D and placing the
# building/entrance must happen together in world_builder and terrain preload.
extends RefCounted
class_name FoundationPlan

const LOW_SPAN_M := 1.5
const TERRACE_SPAN_M := 6.0
const APRON_M := 1.5
const SKIRT_BELOW_LOW_M := 0.3
const SMALL_FOOTPRINT_M2 := 100.0
const MAX_TERRACE_STEP_M := 2.7  # allowance for contour interpolation mismatch

static func make(footprint: PackedVector2Array, heights: PackedFloat32Array,
		street: PackedVector2Array = PackedVector2Array(),
		interior_heights: PackedFloat32Array = PackedFloat32Array()) -> Dictionary:
	assert(footprint.size() >= 3 and footprint.size() == heights.size())
	var lo := INF
	var hi := -INF
	var values: Array[float] = []
	for y in heights:
		assert(is_finite(y))
		lo = minf(lo, y)
		hi = maxf(hi, y)
		values.append(y)
	for y in interior_heights:
		assert(is_finite(y))
		lo = minf(lo, y)
		hi = maxf(hi, y)
		values.append(y)
	values.sort()
	var edge := -1
	var nearest := INF
	if street.size() >= 2:
		for i in footprint.size():
			var midpoint := (footprint[i] + footprint[(i + 1) % footprint.size()]) * 0.5
			var d := midpoint.distance_squared_to(Geometry2D.get_closest_point_to_segment(midpoint, street[0], street[1]))
			if d < nearest:
				nearest = d
				edge = i
	var lower_mid := (values.size() - 1) / 2
	var upper_mid := values.size() / 2
	var pad: float = (heights[edge] + heights[(edge + 1) % heights.size()]) * 0.5 if edge >= 0 else \
		(values[lower_mid] + values[upper_mid]) * 0.5
	var span := hi - lo
	var bucket := "grade" if span <= LOW_SPAN_M else ("skirt" if span <= TERRACE_SPAN_M else "terrace")
	var area := 0.0
	for i in footprint.size():
		area += footprint[i].cross(footprint[(i + 1) % footprint.size()])
	area = absf(area) * 0.5
	var result := {"rule": bucket, "span_m": span, "lowest_y": lo, "highest_y": hi,
		"pad_y": pad, "entrance_y": pad, "street_edge": edge, "apron_m": APRON_M,
		"interior_extrema_verified": not interior_heights.is_empty(),
		"interior_sample_count": interior_heights.size(),
		"footprint_area_m2": area, "requires_terrain_grade": true,
		"skirt_bottom_y": lo - SKIRT_BELOW_LOW_M if bucket != "grade" else NAN,
		"terrace_pads": []}
	if bucket == "terrace":
		if area <= SMALL_FOOTPRINT_M2:
			result["rule"] = "raised_small_pad"
			result["pad_y"] = maxf(pad, hi)
			result["entrance_y"] = pad # entrance ramp/steps meet the street edge
		else:
			var count := maxi(1, ceili(span / MAX_TERRACE_STEP_M))
			var levels := []
			for i in count:
				levels.append(lo + (i + 0.5) * span / count)
			result["terrace_pads"] = levels
			result["retaining_wall_count"] = count - 1
			result["max_step_m"] = span / count
	return result

# Placement eligibility uses every integer-metre interior sample in addition to
# vertices. Call this before choosing grade/skirt/terrace; vertex-only spans can
# miss a sharp mound or cut through the middle of a wide building.
static func make_sampled(footprint: PackedVector2Array, base_height: Callable,
		street: PackedVector2Array = PackedVector2Array()) -> Dictionary:
	var vertices := PackedFloat32Array()
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for p in footprint:
		vertices.append(float(base_height.call(p.x, p.y)))
		lo = lo.min(p)
		hi = hi.max(p)
	var interior := PackedFloat32Array()
	for xi in range(ceili(lo.x), floori(hi.x) + 1):
		for zi in range(ceili(lo.y), floori(hi.y) + 1):
			var p := Vector2(xi, zi)
			if Geometry2D.is_point_in_polygon(p, footprint):
				interior.append(float(base_height.call(p.x, p.y)))
	return make(footprint, vertices, street, interior)

# A mitered apron around a sharp concave corner can self-overlap; an apron
# wider than half a short edge can spike past that edge. Reject both until the
# placement hook can build a unioned, clipped apron with protected clearances.
static func patch_geometry_issue(footprint: PackedVector2Array, apron_m: float) -> String:
	if apron_m <= 0.0:
		return ""
	if footprint.size() < 3:
		return "too_few_vertices"
	var turn := 0.0
	for i in footprint.size():
		var prev: Vector2 = footprint[(i - 1 + footprint.size()) % footprint.size()]
		var cur: Vector2 = footprint[i]
		var next: Vector2 = footprint[(i + 1) % footprint.size()]
		if cur.distance_to(next) < 2.0 * apron_m:
			return "edge_shorter_than_two_aprons"
		var cross := (cur - prev).cross(next - cur)
		if absf(cross) > 0.0001:
			if turn != 0.0 and signf(cross) != signf(turn):
				return "concave_corner"
			turn = cross
	return ""

# A bounded raised pad. Triangles are world-space so the caller can batch every
# patch in a streamed Terrain3D region into one visual mesh and one concave
# collider. The outer apron meets the unchanged heightfield; walls extend below
# it to conceal the open downhill edge. The caller chooses a pad above the
# sampled footprint high point, or records any remaining burial as an offender.
static func raised_patch(footprint: PackedVector2Array, pad_y: float,
		base_height: Callable, apron_m := APRON_M, sample_m := 1.0) -> Dictionary:
	assert(footprint.size() >= 3 and is_finite(pad_y) and apron_m >= 0.0 and sample_m > 0.0)
	assert(patch_geometry_issue(footprint, apron_m).is_empty())
	var surface := PackedVector3Array()
	var walls := PackedVector3Array()
	var area := 0.0
	for i in footprint.size():
		area += footprint[i].cross(footprint[(i + 1) % footprint.size()])
	assert(absf(area) > 0.0001)
	var top: PackedInt32Array = Geometry2D.triangulate_polygon(footprint)
	assert(not top.is_empty())
	for i in range(0, top.size(), 3):
		for j in 3:
			var p: Vector2 = footprint[top[i + j]]
			surface.append(Vector3(p.x, pad_y, p.y))
	var outward := []
	for i in footprint.size():
		var a: Vector2 = footprint[i]
		var b: Vector2 = footprint[(i + 1) % footprint.size()]
		var d := b - a
		var norm := Vector2(d.y, -d.x).normalized() * (1.0 if area > 0.0 else -1.0)
		outward.append(norm)
		var n := maxi(1, ceili(d.length() / sample_m))
		for k in n:
			var p0 := a.lerp(b, float(k) / n)
			var p1 := a.lerp(b, float(k + 1) / n)
			var q0 := Vector3(p0.x, pad_y, p0.y)
			var q1 := Vector3(p1.x, pad_y, p1.y)
			if apron_m > 0.0:
				var o0 := p0 + norm * apron_m
				var o1 := p1 + norm * apron_m
				var r0 := Vector3(o0.x, float(base_height.call(o0.x, o0.y)) + 0.01, o0.y)
				var r1 := Vector3(o1.x, float(base_height.call(o1.x, o1.y)) + 0.01, o1.y)
				surface.append_array(PackedVector3Array([q0, q1, r1, q0, r1, r0]))
			var low0 := Vector3(p0.x, float(base_height.call(p0.x, p0.y)) - SKIRT_BELOW_LOW_M, p0.y)
			var low1 := Vector3(p1.x, float(base_height.call(p1.x, p1.y)) - SKIRT_BELOW_LOW_M, p1.y)
			walls.append_array(PackedVector3Array([q0, low0, low1, q0, low1, q1]))
	for i in footprint.size():
		if apron_m == 0.0:
			break
		var p: Vector2 = footprint[i]
		var a: Vector2 = p + outward[(i - 1 + footprint.size()) % footprint.size()] * apron_m
		var b: Vector2 = p + outward[i] * apron_m
		var v := Vector3(p.x, pad_y, p.y)
		surface.append_array(PackedVector3Array([v,
			Vector3(a.x, float(base_height.call(a.x, a.y)) + 0.01, a.y),
			Vector3(b.x, float(base_height.call(b.x, b.y)) + 0.01, b.y)]))
	return {"surface": surface, "walls": walls, "triangles": surface.size() / 3 + walls.size() / 3,
		"surface_triangles": surface.size() / 3}
