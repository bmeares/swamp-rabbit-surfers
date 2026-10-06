extends SceneTree
# b38: no traffic edge leaves a bridge deck sideways, no cross road on the S Main St arch deck.
#  1. S Main arch: after deck_clean.clean(world.json) no road or sidewalk segment inside the deck footprint runs across the street.
#  2. every OSM bridge deck: no other drivable road has a graph node (shared vertex) on the deck's interior; its two ends
#     join roads whose direction at the joint is reported (an end-on joint is along the deck; a side joint is listed).
#  3. the same rules without the clean (raw data) are printed, to show what the clean removed.
# Run: godot --headless --path game -s ../tools/check_b38_bridges.gd
var DC
var T
const V := ["motorway", "residential", "unclassified", "living_street", "tertiary", "secondary", "primary", "trunk"]
var bad := 0

func vk(p) -> Vector2i:
	return Vector2i(roundi(p[0] * 10.0), roundi(p[1] * 10.0))

func arch_cross(w: Dictionary) -> Array:
	var out := []
	var axis: Vector2 = (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized()
	for kind in ["roads", "sidewalks"]:
		for r in w[kind]:
			var pts: Array = r.pts if r is Dictionary else r
			if r is Dictionary and r.get("name", "") == "South Main Street": continue
			if r is Dictionary and not r["class"] in V + ["pedestrian", "footway", "cycleway", "path", "service"]: continue
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				var hit := false
				for t in range(0, 21):
					var ax: Vector2 = T.s_main_axis(a.lerp(b, t / 20.0))
					if ax.x > T.S_MAIN_ARCH.x and ax.x < T.S_MAIN_ARCH.y and absf(ax.y) < T.S_MAIN_ARCH_HW:
						hit = true
						break
				if hit and (b - a).length() > 0.01 and absf((b - a).normalized().dot(axis)) < 0.8:
					out.append("%s %s (%.0f,%.0f)->(%.0f,%.0f)" % [kind, (r.get("name", "") if r is Dictionary else ""), a.x, a.y, b.x, b.y])
	return out

func _initialize():
	await process_frame
	DC = load("res://world/deck_clean.gd")
	T = load("res://world/terrain.gd")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var before := arch_cross(raw)
	print("RAW  cross segments on the S Main arch deck: %d" % before.size())
	for s in before.slice(0, 12): print("   ", s)
	var st: Dictionary = DC.clean(raw)
	print("CLEAN ", st)
	var after := arch_cross(raw)
	for s in after.slice(0, 12): print("   STILL ", s)
	ok("arch deck clean", after.is_empty() and before.size() > 0, "%d cross segments before, %d after" % [before.size(), after.size()])
	var st2: Dictionary = DC.clean(raw)
	ok("idempotent", st2.segments == 0, str(st2))
	# the graph: shared vertices on a deck's interior
	var adj := {}
	for i in raw.roads.size():
		var r: Dictionary = raw.roads[i]
		if not r["class"] in V: continue
		for j in r.pts.size():
			adj.get_or_add(vk(r.pts[j]), []).append([i, j])
	var decks := 0
	for i in raw.roads.size():
		var r: Dictionary = raw.roads[i]
		if str(r.get("bridge", "")) not in ["yes", "viaduct", "movable", "covered"] or not r["class"] in V: continue
		decks += 1
		var n: int = r.pts.size()
		var interior_joins := 0
		for j in range(1, n - 1):
			for e in adj[vk(r.pts[j])]:
				if e[0] != i: interior_joins += 1
		# a node on the deck whose road is not part of the deck's own bridge chain
		var side_ends := []
		for j in [0, n - 1]:
			for e in adj[vk(r.pts[j])]:
				if e[0] == i: continue
				var o: Dictionary = raw.roads[e[0]]
				var dA := Vector2(r.pts[1][0] - r.pts[0][0], r.pts[1][1] - r.pts[0][1]) if j == 0 else Vector2(r.pts[n - 2][0] - r.pts[n - 1][0], r.pts[n - 2][1] - r.pts[n - 1][1])
				var k: int = e[1]
				var q: Array = o.pts[k + 1] if k + 1 < o.pts.size() else o.pts[k - 1]
				var dB := Vector2(q[0] - o.pts[k][0], q[1] - o.pts[k][1])
				if k > 0 and k + 1 < o.pts.size(): q = o.pts[k - 1]; dB = Vector2(q[0] - o.pts[k][0], q[1] - o.pts[k][1])
				var c := absf(dA.normalized().dot(dB.normalized()))
				if c < 0.5: side_ends.append("%s joins at %.0f deg" % [o.get("name", "?"), rad_to_deg(acos(clampf(c, 0.0, 1.0)))])
		print("DECK %s %s (%d pts): interior joins %d, side joints at its ends %s" % [r.get("name", "?"), r["class"], n, interior_joins, str(side_ends)])
		ok("deck %d" % i, interior_joins == 0, "no road joins mid-deck")
	print("decks checked: ", decks)
	print("CHECK ", "FAIL" if bad > 0 else "PASS")
	quit(1 if bad > 0 else 0)

func ok(name: String, pass_: bool, info: String):
	print("%-18s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)
