extends RefCounted
# b38 (Bennett: "There is NOT a cross road on the Main St bridge; I saw a car driving off of the bridge following that fake
# road"). The S Main St arch deck is a grade (terrain.s_main_bridge_grade): everything inside its footprint (|across| <
# S_MAIN_ARCH_HW, along S_MAIN_ARCH) is draped at DECK height. OSM's Japanese Dogwood Lane (a Falls Park lane) and a few
# sidewalk stubs run PERPENDICULAR under the arch at park level, so inside the footprint they were drawn as a cross road on the
# deck and cars on them rode the deck, then dropped off its side. Real streets and walks that cross the arch pass UNDER it.
#
# clean(w) removes, from world.json's roads and sidewalks, every segment that lies inside the deck footprint and is not
# running along the street (more than ANGLE_MAX off the axis). The first remaining piece stays in place, later pieces are
# appended (indices of the other roads do not move). Idempotent. main.gd calls it right after parsing world.json (the world
# builder's ribbons, the traffic graph and the pedicabs all read that one parse); world_builder calls it for its own parse.
# tools/check_b38_bridges.gd verifies it (and the OSM bridge decks) on the raw data.

const PAD := 3.0           # m beyond the deck's half width: the cut ends clear of the deck edge
const ANGLE_MAX := 0.8     # |cos| of the angle to the street axis below which a segment is "across" it

static func _terrain() -> GDScript:
	return load("res://world/terrain.gd")

static func _inside(T: GDScript, a: Vector2, b: Vector2) -> bool:  # any of 21 samples along the segment
	var c: Vector2 = T.S_MAIN_SOUTH + (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized() * 95.0
	var len := a.distance_to(b)
	if a.distance_to(c) > 90.0 + len and b.distance_to(c) > 90.0 + len:
		return false  # far from the arch (cheap reject: most of the 4000 roads)
	for k in 21:
		var ax: Vector2 = T.s_main_axis(a.lerp(b, k / 20.0))
		if ax.x > T.S_MAIN_ARCH.x and ax.x < T.S_MAIN_ARCH.y and absf(ax.y) < T.S_MAIN_ARCH_HW + PAD:
			return true
	return false

static func _across(T: GDScript, a: Vector2, b: Vector2) -> bool:
	var axis: Vector2 = (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized()
	var d := b - a
	if d.length() < 0.01: return false
	return absf(d.normalized().dot(axis)) < ANGLE_MAX

# Split `pts` into the pieces outside the deck's cross segments.
static func _pieces(T: GDScript, pts: Array) -> Array:
	var out := []
	var cur := []
	var cut := 0
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		if _inside(T, a, b) and _across(T, a, b):
			cut += 1
			if cur.size() >= 2: out.append(cur)
			cur = []
		else:
			if cur.is_empty(): cur.append(pts[i])
			cur.append(pts[i + 1])
	if cur.size() >= 2: out.append(cur)
	return [out, cut]

# The county's and the city's survey both hold most sidewalks. Where the two copies of one lie so far apart that grass shows
# between them, one goes (tools/osm/walk_twins.py wrote the list, by index into world.json as it stands on the disk).
static func _drop_twins(w: Dictionary) -> int:
	const LIST := "res://data/walk_twins.json"
	var walks: Array = w.get("sidewalks", [])
	var twins = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	if not twins is Dictionary or int(twins.n) != walks.size(): return 0
	var a: Array = walks[0][0]
	var b: Array = walks[-1][-1]
	if str(twins.sig) != "%d,%d|%d,%d" % [roundi(a[0] * 10.0), roundi(a[1] * 10.0), roundi(b[0] * 10.0), roundi(b[1] * 10.0)]: return 0
	for i in range(twins.drop.size() - 1, -1, -1): walks.remove_at(int(twins.drop[i]))
	return twins.drop.size()

static func clean(w: Dictionary) -> Dictionary:
	var stats := {"roads_cut": 0, "walks_cut": 0, "segments": 0}
	var T := _terrain()
	if T == null or w.is_empty(): return stats
	stats.twins = _drop_twins(w)
	preload("res://world/trail_landings.gd").align(w)
	preload("res://world/laurens_trail.gd").reroute(w)
	preload("res://world/verdae_trail.gd").reroute(w)
	preload("res://world/unity_trail_bridges.gd").reroute(w)  # Willard Street's 2026 bridge carries the trail
	preload("res://world/reedy_road_bridges.gd").split_roads(w)
	var roads: Array = w.get("roads", [])
	for i in roads.size():  # (appends below only add after the original range)
		var r: Dictionary = roads[i]
		if r.get("name", "") == "Hammett Street" and not OS.has_feature("web"):
			preload("res://world/spinning_yard.gd").trim_hammett(r.pts)
		if r.get("bridge", "") == "yes" or r.get("name", "") == "South Main Street": continue
		var res := _pieces(T, r.pts)
		if int(res[1]) == 0: continue
		stats.roads_cut += 1
		stats.segments += int(res[1])
		var pcs: Array = res[0]
		if pcs.is_empty():
			r["deck_cut"] = true  # all across the deck: removed below
			continue
		r.pts = pcs[0]
		for k in range(1, pcs.size()):
			var nr: Dictionary = r.duplicate(true)
			nr.pts = pcs[k]
			roads.append(nr)
	for i in range(roads.size() - 1, -1, -1):
		if roads[i].get("deck_cut", false): roads.remove_at(i)
	var sw: Array = w.get("sidewalks", [])
	var n0 := sw.size()
	for i in n0:
		var res := _pieces(T, sw[i])
		if int(res[1]) == 0: continue
		stats.walks_cut += 1
		stats.segments += int(res[1])
		var pcs: Array = res[0]
		if pcs.is_empty():
			sw[i] = []
			continue
		sw[i] = pcs[0]
		for k in range(1, pcs.size()): sw.append(pcs[k])
	for i in range(sw.size() - 1, -1, -1):
		if sw[i].is_empty(): sw.remove_at(i)
	return stats
