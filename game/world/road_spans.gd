extends RefCounted
## Surveyed overpasses that lost their bridge tags in the city snapshot.
## Geometry, ground preparation and traffic all use the same directed key.
const DATA := "res://data/content/road_spans.json"

static func survey() -> Dictionary:
	if not FileAccess.file_exists(DATA): return {}
	var doc = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return doc if doc is Dictionary else {}

static func key(a, b) -> String:
	var ax: float = a.x if a is Vector2 else float(a[0])
	var az: float = a.y if a is Vector2 else float(a[1])
	var bx: float = b.x if b is Vector2 else float(b[0])
	var bz: float = b.y if b is Vector2 else float(b[1])
	return "%d,%d|%d,%d" % [roundi(ax * 10.0), roundi(az * 10.0), roundi(bx * 10.0), roundi(bz * 10.0)]

# Surveyed sidewalks sometimes run a lane or two outside the slab. Fit just
# those parallel runs to the raised walk and let the ordinary slab clip own
# the deck. Return fresh lines only near spans. The crowd also uses the
# output indices in near_lines (fitted span key, or "" for other nearby runs).
const WALK_CELL := 128.
const WALK_MARGIN := 9.  # Patewood survey centre up to 8.5 m beyond the road edge

# Some surveyed joints lie above the lower path itself. The deck steals
# part of the approach in the rendered ribbons only. West Washington
# also moves the traffic lanes. Its deck and adjoining ways opt in as
# a group so routing still connects at every joint.
static func ribbons(spans: Dictionary, routes_only := false) -> Dictionary:
	var result := {}
	for span: Dictionary in spans.values():
		if routes_only and not span.get("reroute", false): continue
		result.merge(span.get("ribbons", {}))
	return result

const WASHINGTON := "-17192,-21879|-17471,-22185"

static func fit_walks(lines: Array, roads: Array, spans: Dictionary, near_lines: Dictionary = {}) -> Array:
	if spans.is_empty(): return lines
	var grid := {}
	var fitted := ribbons(spans)
	for road in roads:
		var pts: Array = road.pts
		if pts.size() < 2: continue
		var id := key(pts[0], pts[-1])
		if not spans.has(id): continue
		# The only mapped walk here follows the SRT truss on its own deck.
		if id == WASHINGTON: continue
		var span: Dictionary = spans[id]
		pts = fitted.get(id, pts)
		var path := PackedVector2Array()
		for p in pts: path.append(Vector2(p[0], p[1]))
		var blend := minf(12., 2. * span.hw)  # taper within one approach width
		var bounds := Rect2(path[0], Vector2.ZERO).expand(path[-1]).grow(span.hw + blend + WALK_MARGIN)
		var deck := {"id": id, "path": path, "axis": path[0].direction_to(path[-1]),
			"bounds": bounds, "span": span, "blend": blend}
		for cell in _walk_cells(bounds): grid.get_or_add(cell, []).append(deck)
	var out := []
	for line in lines:
		if line.size() < 2: continue
		# Laurens has individually surveyed walk ends on the two banks. West
		# Duncan replaces one that starts just past the deck's own bounds.
		var walk_id := key(line[0], line[-1])
		if fitted.has(walk_id):
			if fitted[walk_id].size() > 1:
				near_lines[out.size()] = ""
				out.append(fitted[walk_id])
			continue
		var bounds := Rect2(Vector2(line[0][0], line[0][1]), Vector2.ZERO)
		for p in line: bounds = bounds.expand(Vector2(p[0], p[1]))
		var nearby := []
		for cell in _walk_cells(bounds):
			for deck in grid.get(cell, []):
				if bounds.intersects(deck.bounds, true) and not nearby.has(deck): nearby.append(deck)
		if nearby.is_empty():
			out.append(line)
			continue
		var run := []
		var upper := ""
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i+1][0], line[i+1][1])
			var fit := []
			for deck in nearby:
				fit = _walk_segment(a, b, deck)
				if not fit.is_empty():
					if deck.span.walk_m > 0.: upper = deck.id
					break
			if fit.is_empty():
				if run.is_empty(): run.append(line[i])
				run.append(line[i+1])
				continue
			for p in fit:
				if p == null:
					if run.size() > 1:
						near_lines[out.size()] = upper
						out.append(run)
					run = []
				elif run.is_empty() or Vector2(run[-1][0], run[-1][1]).distance_to(p) >= .05:
					run.append([p.x, p.y])
		if run.size() > 1:
			near_lines[out.size()] = upper
			out.append(run)
	return out

static func _walk_cells(bounds: Rect2) -> Array:
	var lo := Vector2i((bounds.position / WALK_CELL).floor())
	var hi := Vector2i((bounds.end / WALK_CELL).floor())
	var cells := []
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1): cells.append(Vector2i(x, z))
	return cells

# Work in deck order. The surveys include long two-point segments spanning
# both abutments, as well as reversed and disconnected pieces on the deck.
static func _walk_segment(a: Vector2, b: Vector2, deck: Dictionary) -> Array:
	var axis: Vector2 = deck.axis
	var dot := a.direction_to(b).dot(axis)
	if absf(dot) < .94: return []  # transverse or lower street
	if dot < 0.:
		var reverse := _walk_segment(b, a, deck)
		reverse.reverse()
		return reverse
	var span: Dictionary = deck.span
	var path: PackedVector2Array = deck.path
	var u := (a - path[0]).dot(axis)
	var v := (b - path[0]).dot(axis)
	var length := path[0].distance_to(path[-1])
	var lo := maxf(u, -deck.blend)
	var hi := minf(v, length + deck.blend)
	if hi <= lo: return []
	var side := signf((a.lerp(b, ((lo + hi)*.5 - u)/(v - u)) - path[0]).dot(axis.orthogonal()))
	if side == span.get("med", 0): return []
	for s in [lo, hi]:
		var d := (a.lerp(b, (s - u)/(v - u)) - path[0]).dot(axis.orthogonal()) * side
		if d < span.hw - 3. or d > span.hw + WALK_MARGIN: return []
	if span.walk_m <= 0.:
		# Faris has no raised walk. End both banks short of the river,
		# allowing for the ribbon's 75 cm round caps. Null splits the run.
		if v <= -.8 or u >= length + .8: return []
		var cut := []
		if u < -.8: cut.append_array([a, a.lerp(b, (-.8 - u)/(v - u))])
		cut.append(null)
		if v > length + .8: cut.append_array([a.lerp(b, (length + .8 - u)/(v - u)), b])
		return cut
	# Follow every bend, midway between the carriageway and 25 cm parapet.
	var offset: float = side * (span.hw + (span.walk_m - .25)*.5)
	var anchors := PackedVector2Array()
	var stations := [u, v]
	for i in path.size():
		var dir := path[maxi(0, i-1)].direction_to(path[mini(i+1, path.size()-1)])
		anchors.append(path[i] + dir.orthogonal()*offset)
		var s := (anchors[-1] - path[0]).dot(axis)
		if s > u and s < v: stations.append(s)
	if lo > u: stations.append(lo)
	if hi < v: stations.append(hi)
	stations.sort()
	var result := []
	var k := 1
	for s: float in stations:
		var p := a.lerp(b, (s - u)/(v - u))
		while k+1 < anchors.size() and s > (anchors[k] - path[0]).dot(axis): k += 1
		var delta := anchors[k] - anchors[k-1]
		var q := anchors[k-1] + delta*((p - anchors[k-1]).dot(axis)/delta.dot(axis))
		var dist := maxf((anchors[0] - p).dot(axis), (p - anchors[-1]).dot(axis))
		result.append(q.lerp(p, clampf(dist/deck.blend, 0., 1.)))
	return result

# I-385 at Exit 42. The city aerial shows two carriageways over East Stone /
# Laurens and Richland Creek. NBI SC 3877 has two spans and a 108.2 m deck.
# The street and the stream need their valley floor even beneath the highway.
const EXIT_42 := ["16440,-9593|15447,-9192", "15574,-9054|16552,-9438"]
# These streets cross only water. The bank gravel and cane stay below
# them. Measure from the fitted centre line for West Washington.
const WOODLAND := [Vector2(1441.3, 486.5), Vector2(1466.9, 476.3)]
const WASHINGTON_DECK := [Vector2(-1717.135, -2178.956), Vector2(-1747.939, -2212.742)]

static func river_street(p: Vector2) -> float:
	if p.distance_squared_to(WASHINGTON_DECK[0]) < 56. * 56.:
		return p.distance_to(Geometry2D.get_closest_point_to_segment(p, WASHINGTON_DECK[0], WASHINGTON_DECK[1]))
	if p.distance_squared_to(WOODLAND[0]) > 40. * 40.: return INF
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, WOODLAND[0], WOODLAND[1]))

# Hillside's southeast bike lane (OSM 1360330768) shares the deck.
# The buffered edge is visible in the city's 2026 aerial. Keep it inside
# the 8 m carriageway, with 1.2 m clear to the raised walk.
const HILLSIDE := "21323,-9494|20915,-9042"
const HILLSIDE_BIKE := "20935,-9033|21350,-9485"

static func bike_buffer(st: SurfaceTool, a: Vector2, b: Vector2, side: Vector2, y0: float, y1: float):
	var start := Vector3(a.x, y0 + .014, a.y)
	var end := Vector3(b.x, y1 + .014, b.y)
	var crossway := Vector3(side.x, 0., side.y)
	st.set_color(Color("f8f3da").srgb_to_linear())
	st.set_smooth_group(-1)
	for offset: float in [2.49, 2.75]:
		var edge := start + crossway * (offset - .05)
		_paint(st, edge, crossway * .10, end - start)
	# One diagonal hatch per four-metre section.
	_paint(st, start.lerp(end, .45) + crossway * 2.52, crossway * .20 + (end - start) * .10,
			(end - start).normalized() * .12)

static func _paint(st: SurfaceTool, p: Vector3, across: Vector3, along: Vector3):
	for v: Vector3 in [p, p + across, p + across + along, p, p + across + along, p + along]:
		st.add_vertex(v)
