extends RefCounted
# b93 root-cause audit (read-only): every bridge / raised deck in the built world, sampled over its walkable width, for
# terrain standing above the deck's surface (the terrain collider then pokes through the deck: a rider is blocked, as
# at the Eugenia Duke bridge's west end). Used by tools/check_b93_world_polish.gd and the b93 probes.
#   decks(world)        -> [[name, a, b, ya, yb, half width]] straight decks (xz ends, surface heights at the ends)
#   audit(world)        -> {"decks": n, "samples": n, "over": [[name, samples over, worst m, [x, z]]], "over_samples": n}
const TOLERANCE := 0.03
const STEP := 0.5

static func decks(w: Node) -> Array:
	var out := []
	for child in w.get_children():
		if child.get("eugenia_report") is Dictionary and not child.eugenia_report.is_empty():
			var r: Dictionary = child.eugenia_report
			out.append(["eugenia_duke", Vector2(r.a[0], r.a[2]), Vector2(r.b[0], r.b[2]), float(r.a[1]), float(r.b[1]), float(r.width_m) * 0.5])
	for i in w.trail_bridges.size():
		var e: Array = w.trail_bridges[i]
		if w._authored_eugenia(e) or not w.landmarks.has("srt_bridge_%d" % i):
			continue
		var c: Vector2 = e[4]
		var t: Vector2 = e[5]
		out.append(["srt_bridge_%d" % i, c - t * float(e[1]) * 0.5, c + t * float(e[1]) * 0.5, float(e[2]), float(e[3]), 2.0])
	for i in w._unity_trail_bridges.size():
		var rec: Dictionary = w._unity_trail_bridges[i]
		out.append(["unity_trail_bridge_%d" % i, rec.a, rec.b, float(rec.ya), float(rec.yb), 2.3])
	for i in w._span_geo.size():
		var g: Array = w._span_geo[i]
		out.append(["span_deck_%d" % i, g[0] - g[1] * float(g[2]), g[0] + g[1] * float(g[2]), float(g[3]), float(g[4]), 2.0])
	return out

static func audit(w: Node) -> Dictionary:
	var over := []
	var samples := 0
	var over_samples := 0
	var list := decks(w)
	var count := list.size()
	for d: Array in list:
		var a: Vector2 = d[1]
		var b: Vector2 = d[2]
		var L := a.distance_to(b)
		var n := (b - a).normalized().orthogonal()
		var hw: float = d[5] - 0.1
		var bad := 0
		var worst := 0.0
		var at := Vector2.ZERO
		for k in int(L / STEP) + 1:
			var t := clampf(k * STEP / maxf(L, 0.01), 0.0, 1.0)
			var chord := lerpf(d[3], d[4], t)
			for s in int(2.0 * hw / STEP) + 1:
				var p := a.lerp(b, t) + n * (-hw + minf(s * STEP, 2.0 * hw))
				samples += 1
				var y := chord
				if str(d[0]).begins_with("span_deck"):  # a landmark deck is crowned: its real top
					var top: float = w._span_deck_top(p)
					if not is_nan(top):
						y = top
				var excess: float = w.terrain.height(p.x, p.y) - y
				if excess > TOLERANCE:
					bad += 1
					if excess > worst:
						worst = excess
						at = p
		if bad > 0:
			over.append([d[0], bad, snappedf(worst, 0.01), [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]])
			over_samples += bad
	# road bridges with a baked deck profile (OSM bridge ways, the S Main arch among them)
	for bi in w._osm_bridge_lines.size():
		var rec: Array = w._osm_bridge_lines[bi]
		if rec[6].is_empty():
			continue
		count += 1
		var pts: PackedVector2Array = rec[0]
		var cumulative: PackedFloat32Array = rec[2]
		var hw: float = float(rec[1]) - 0.1
		var bad := 0
		var worst := 0.0
		var at := Vector2.ZERO
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			var n := (pts[i + 1] - pts[i]).normalized().orthogonal()
			for k in int(seg / 1.0) + 1:
				var c := pts[i].lerp(pts[i + 1], clampf(k / maxf(seg, 0.01), 0.0, 1.0))
				var y: float = w._bridge_deck_y(rec, cumulative[i] + minf(float(k), seg), c)
				for s in int(2.0 * hw) + 1:
					var p := c + n * (-hw + minf(float(s), 2.0 * hw))
					samples += 1
					var excess: float = w.terrain.height(p.x, p.y) - y
					if excess > TOLERANCE:
						bad += 1
						if excess > worst:
							worst = excess
							at = p
		if bad > 0:
			over.append(["road_bridge_%d" % bi, bad, snappedf(worst, 0.01), [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]])
			over_samples += bad
	# the downtown model's own bridge decks (the Liberty Bridge and the city's street decks: world.dt_decks grids, 1 m)
	for di in w.dt_decks.size():
		var d: Array = w.dt_decks[di]
		var r: Rect2 = d[1]
		var nn: Vector2i = d[3]
		count += 1
		var bad := 0
		var worst := 0.0
		var at := Vector2.ZERO
		for gz in nn.y:
			for gx in nn.x:
				var y: float = d[2][gz * nn.x + gx]
				if is_inf(y) or is_nan(y):
					continue
				var p := r.position + Vector2(gx, gz)
				samples += 1
				var excess: float = w.terrain.height(p.x, p.y) - y
				if excess > TOLERANCE:
					bad += 1
					if excess > worst:
						worst = excess
						at = p
		if bad > 0:
			over.append(["city_deck_%s" % str(d[0].get("slug", di)), bad, snappedf(worst, 0.01), [snappedf(at.x, 0.1), snappedf(at.y, 0.1)]])
			over_samples += bad
	return {"decks": count, "samples": samples, "over": over, "over_samples": over_samples}
