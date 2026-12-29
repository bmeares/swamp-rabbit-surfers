extends RefCounted
## County houses absent from the main survey. The offline pass fits the full
## roof and porch to each lot, faces a local road and rejects mapped obstacles.
## Check the final envelope again here against authored and procedural geometry.
const LOTS := "res://data/content/residential.json"
const PATH := "res://world/market/porch_path.res"
const BED := "res://world/market/porch_garden.res"
const MILL_DISTRICTS := {
	"WOODSIDE": true, "MILLS MILL": true, "BRANDON": true, "JUDSON": true,
	"MONAGHAN": true, "POE MILL": true, "UNION BLEACHERY": true,
	"AMERICAN SPINNING": true, "GREATER SULLIVAN": true,
	"NICHOLTOWN": true, "GREEN AVE": true, "SOUTHERNSIDE": true, "ARCADIA HILLS": true,
}
const SHRUB_KINDS := ["shrub_round", "shrub_flowering", "shrub_hedge"]
const FLOWER_KINDS := ["wildflowers_black_eyed_susan", "wildflowers_coneflower"]

static func _occupied(w, roof: PackedVector2Array) -> bool:
	var bounds: Rect2 = w._surface_bounds(roof)
	var lo: Vector2i = w._gcell(bounds.position)
	var hi: Vector2i = w._gcell(bounds.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell := Vector2i(x, z)
			for grid: Dictionary in [w.bld_grid, w._keep_grid]:
				for ring: PackedVector2Array in grid.get(cell, []):
					if bounds.intersects(w._surface_bounds(ring)) and not Geometry2D.intersect_polygons(roof, ring).is_empty():
						return true
	return false

static func _blocked(w, roof: PackedVector2Array) -> bool:
	if _occupied(w, roof): return true
	for q in roof:
		if w.in_carriageway(q, .55) or w._in_pond(q) or w._in_river_water(q, 2.) or w._on_parking(q):
			return true
	return w.trail_corridor_hit(roof, w.SRT_CLEAR)

static func _house(w, district: String, row: Array, stats: Dictionary, yards: Array) -> bool:
	# [catalog ID, body X/Z, front angle, width and depth scales, distance
	# from stairs to curb]. No scene nodes or individual mesh resources.
	var id: String = row[0]
	var md: Dictionary = w.house_catalog.get(id, {})
	if md.is_empty(): return false
	var c := Vector2(row[1], row[2])
	var front := Vector2.from_angle(row[3])
	var xf: Transform3D = w._front_xf(c, front)
	xf.basis = xf.basis.scaled_local(Vector3(row[4], 1., row[5]))
	var roof: PackedVector2Array = w._kit_home_poly(id, xf, Vector3.ZERO)
	roof.resize(roof.size() - 1) # convex_hull repeats the first corner
	if _blocked(w, roof): return false
	var markers: Dictionary = md.markers_godot_m
	var step3 := xf * Vector3(markers.stairs_entry[0], 0., markers.stairs_entry[2])
	var step := Vector2(step3.x, step3.z)
	var door3 := xf * Vector3(markers.entrance[0], 0., markers.entrance[2])
	var door := Vector2(door3.x, door3.z)
	if w.in_carriageway(door + front * 1.5, .7) or w.in_carriageway(step, .7): return false
	# Anchor the entry to the actual, graded street side. Keep the threshold
	# above ground and skip sharp cuts. The shared streamed masonry skirts
	# meet the low side without editing a single terrain sample.
	var stair_y: float = w.terrain.height(step.x, step.y)
	var door_y: float = w.terrain.height(door.x, door.y)
	var floor_y := maxf(stair_y, door_y - .22)
	if floor_y - stair_y > .25 or floor_y - door_y > .45: return false
	for q in roof:
		var rise: float = w.terrain.height(q.x, q.y) - floor_y
		if rise > 1.1 or rise < -2.2: return false
	xf.origin.y = floor_y
	var body := Vector2(md.body_footprint_m[0], md.body_footprint_m[1])
	var u: Vector2 = -front.orthogonal() * (body.x * row[4] * .5)
	var v: Vector2 = front * (body.y * row[5] * .5)
	var base := PackedVector2Array([c-u-v, c+u-v, c+u+v, c-u+v])
	stats.first.get_or_add(id, w.kits.get(id, []).size())
	w._kit(id, xf, Vector3(body.x, md.visual_bounds_godot_m[1][1], body.y), roof)
	w._index_poly(base)
	w._foot_base(c, base, floor_y)
	w.house_porch.append(xf * Vector3(markers.light[0], markers.light[1], markers.light[2]))
	w.house_counts[id] = w.house_counts.get(id, 0) + 1
	# Mix planted approaches with open yards. Do not register cafe delivery
	# stops, create new seats, change the traffic graph or consume world RNG.
	if not w.server:
		var seed := hash(Vector2i((c * 10.).round()))
		var lo: Array = md.visual_bounds_godot_m[0]
		var hi: Array = md.visual_bounds_godot_m[1]
		yards.append([district, xf, step, front, row[6], seed, floor_y,
			float(markers.stairs_entry[0]), float(lo[0]), float(hi[0]), float(lo[2])])
	return true

# Legacy home kits were set on the survey centre, which may be several
# metres above or below the front yard. Resolve the actual stairs after
# overlap fitting. Leave XZ and facing untouched for visit IDs and doors.
static func fit_steps(w, xf: Transform3D, md: Dictionary) -> Transform3D:
	var marks: Dictionary = md.markers_godot_m
	if not marks.has("stairs_entry") or not marks.has("entrance"): return xf
	var stair: Array = marks.stairs_entry
	var door: Array = marks.entrance
	var s := xf * Vector3(stair[0], stair[1], stair[2])
	var d := xf * Vector3(door[0], door[1], door[2])
	var stair_y: float = w.terrain.height(s.x, s.z)
	var door_y: float = w.terrain.height(d.x, d.z)
	var c := Vector2(xf.origin.x, xf.origin.z)
	var u: Vector2 = Vector2(xf.basis.x.x, xf.basis.x.z) * (.5 * md.body_footprint_m[0])
	var v: Vector2 = -Vector2(xf.basis.z.x, xf.basis.z.z) * (.5 * md.body_footprint_m[1])
	var base := PackedVector2Array([c-u-v, c+u-v, c+u+v, c-u+v])
	var high := xf.origin.y
	var low := high
	for q in base:
		var ground: float = w.terrain.height(q.x, q.y)
		high = maxf(ground, high)
		low = minf(ground, low)
	# Aim for the same threshold and limits as the county infill. Avoid
	# lowering an uphill wall into a bank or raising a downhill corner
	# further than its foundation can cover on a steep existing lot.
	xf.origin.y = clampf(maxf(stair_y, door_y - .22), minf(xf.origin.y, high - 1.1),
		maxf(xf.origin.y, low + 2.2))
	if not w.server and xf.origin.y > low + .02:
		w._foot_base(c, base, xf.origin.y)
	return xf

static func _walk_dist(w, p: Vector2, wide := false) -> float:
	var best := INF
	var tw_cell: float = w.TW_CELL
	var c := Vector2i(floori(p.x / tw_cell), floori(p.y / tw_cell))
	var tab: PackedFloat32Array = w._tw_tab
	var ids: PackedInt32Array = w._tw_ids
	var r := 1 if wide else 0
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var offset: int = w._tw_offset(c + Vector2i(dx, dz))
			for j in ids[offset]:
				var i := ids[offset + 1 + j]
				var o := i * 4
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(
					p, Vector2(tab[o], tab[o + 1]), Vector2(tab[o + 2], tab[o + 3])))
				if d < best: best = d
	return best

static func _roof_cell(w, cell: Vector2i, cache: Dictionary) -> Array:
	if cache.has(cell): return cache[cell]
	var out := []
	for grid: Dictionary in [w.bld_grid, w._keep_grid]:
		for ring: PackedVector2Array in grid.get(cell, []):
			out.append([ring, w._surface_bounds(ring)])
	cache[cell] = out
	return out

static func _occupied_cached(w, poly: PackedVector2Array, cache: Dictionary) -> bool:
	var bounds: Rect2 = w._surface_bounds(poly)
	var lo: Vector2i = w._gcell(bounds.position)
	var hi: Vector2i = w._gcell(bounds.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for item: Array in _roof_cell(w, Vector2i(x, z), cache):
				if bounds.intersects(item[1]) and not Geometry2D.intersect_polygons(poly, item[0]).is_empty():
					return true
	return false

static func _near_roof(w, p: Vector2, radius: float, cache: Dictionary) -> bool:
	var lo: Vector2i = w._gcell(p - Vector2.ONE * radius)
	var hi: Vector2i = w._gcell(p + Vector2.ONE * radius)
	var r2 := radius * radius
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for item: Array in _roof_cell(w, Vector2i(x, z), cache):
				var rect: Rect2 = item[1]
				if not rect.grow(radius).has_point(p): continue
				var ring: PackedVector2Array = item[0]
				if Geometry2D.is_point_in_polygon(p, ring): return true
				for i in ring.size():
					var q := Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i])
					if p.distance_squared_to(q) < r2: return true
	return false

static func _aerial_tile(w, tile: Vector2i, cache: Dictionary) -> Dictionary:
	if cache.has(tile): return cache[tile]
	var cells := {}
	var records: Vector2i = w._ta.get(tile, Vector2i.ZERO)
	var buf: PackedByteArray = w._ta_buf
	var t0: Vector2 = Vector2(tile) * float(w.TILE)
	var low: bool = w.density < 1.0
	for i in records.y:
		var o := (records.x + i) * 5
		if low and (buf[o + 4] >> 5) % w.TREE_LOW_KEEP != 0: continue
		var q: Vector2 = t0 + Vector2(buf.decode_u16(o), buf.decode_u16(o + 2)) / 256.0
		cells.get_or_add(Vector2i(floori(q.x / 16.0), floori(q.y / 16.0)), PackedVector2Array()).append(q)
	cache[tile] = cells
	return cells

static func _has_canopy(w, p: Vector2, radius: float, cache: Dictionary) -> bool:
	var r2 := radius * radius
	var ic0 := Vector2i(((p - Vector2.ONE * radius) / 8.0).floor())
	var ic1 := Vector2i(((p + Vector2.ONE * radius) / 8.0).floor())
	for x in range(ic0.x, ic1.x + 1):
		for z in range(ic0.y, ic1.y + 1):
			for q: Vector2 in w._inv_cells.get(Vector2i(x, z), PackedVector2Array()):
				if p.distance_squared_to(q) < r2: return true
	if not w._ta_ready: return false
	var sc0 := Vector2i(floori((p.x - radius) / 16.0), floori((p.y - radius) / 16.0))
	var sc1 := Vector2i(floori((p.x + radius) / 16.0), floori((p.y + radius) / 16.0))
	for sx in range(sc0.x, sc1.x + 1):
		for sz in range(sc0.y, sc1.y + 1):
			var tile := Vector2i(floori(float(sx) / 16.0), floori(float(sz) / 16.0))
			var sub: Dictionary = _aerial_tile(w, tile, cache)
			for q: Vector2 in sub.get(Vector2i(sx, sz), PackedVector2Array()):
				if p.distance_squared_to(q) < r2 and w._poly_at(q).is_empty() and not w._in_keep(q):
					return true
	return false

static func _h01(seed: int, salt: int) -> float:
	return float(absi(hash(Vector2i(seed, salt))) % 10000) / 10000.0

static func _ground_y(w, p: Vector2) -> float:
	return w.terrain.height(p.x, p.y) if w._plain_ground(p) else w.surface_y(p)

static func _plant_ok(w, p: Vector2, floor_y: float, road_m: float, walk_m: float, roof_m: float, rise_m: float, roof_cache: Dictionary) -> bool:
	if absf(w.terrain.height(p.x, p.y) - floor_y) > rise_m: return false
	if w.in_carriageway(p, road_m) or w._on_trail(p) or w._on_parking(p): return false
	if w._in_pond(p) or w._in_river_water(p, 2.0): return false
	if _walk_dist(w, p, walk_m > 1.45) < walk_m: return false
	return not _near_roof(w, p, roof_m, roof_cache)

static func _walk_reach(w, step: Vector2, front: Vector2, base_len: float) -> Array:
	# Offline walk lengths inherit building-clearance buffers (~0.85 m off curbs
	# and ~0.60 m off sidewalks). Check the base span at 1.2 m stride, then probe
	# finely past base_len to meet the actual sidewalk edge or road curb cleanly.
	var max_len := minf(base_len + 1.65, 17.5)
	var prev_y: float = w.terrain.height(step.x, step.y)
	var d := 0.0
	if _walk_dist(w, step) <= .76 or w.in_carriageway(step, .02):
		return [0., false, false]
	while d < max_len:
		var step_m := 0.25 if d >= base_len - 0.5 else 1.2
		var nxt := minf(d + step_m, max_len)
		if d < base_len - 0.5 and nxt > base_len - 0.5:
			nxt = base_len - 0.5
		var q := step + front * nxt
		if w._on_trail(q) or w._in_pond(q) or w._on_parking(q) or w._in_river_water(q, 1.0):
			break
		var sidewalk := _walk_dist(w, q) <= .76
		if sidewalk or w.in_carriageway(q, .02):
			# The final stride can be 1.2 m. Bisect along the path, including
			# on oblique approaches where a normal offset leaves a grass gap.
			var lo := d
			var hi := nxt
			for j in 7:
				var mid := (lo + hi) * .5
				var point := step + front * mid
				var inside := _walk_dist(w, point) <= .76 if sidewalk else bool(w.in_carriageway(point, .02))
				if inside: hi = mid
				else: lo = mid
			return [lo, true, sidewalk]
		var y: float = w.terrain.height(q.x, q.y)
		if absf(y - prev_y) > maxf(0.22, (nxt - d) * 0.45):
			break
		prev_y = y
		d = nxt
	return [minf(d, base_len), false, false]

static func _add_shrub(w, kind: String, p: Vector2, basis: Basis, scale_v: Vector3):
	w.nature.get_or_add(kind, []).append(Transform3D(basis.scaled(scale_v), Vector3(p.x, _ground_y(w, p), p.y)))

static func _add_tree(w, id: String, p: Vector2, yaw: float, sc: float):
	w.nature.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), w._plant_at(p)))
	w.tree_spots.append(p)
	w.tree_species.append(id)
	w._inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)

static func _try_yard_tree(w, p: Vector2, floor_y: float, seed: int, mill: bool, aerial_cache: Dictionary, roof_cache: Dictionary) -> bool:
	if absf(w.terrain.height(p.x, p.y) - floor_y) > 0.85: return false
	if w._tree_on_road(p) or w._tree_on_walk(p) or w._in_river_water(p, 2.0) or w._in_pond(p) or w._story_clear(p):
		return false
	if not w._free_spot(p, false): return false
	# Pick Greenville neighborhood species (crepe myrtle, dogwood, willow oak, red maple).
	# Prefer a shade tree only where generous roof and travel clearance exist;
	# otherwise step down to a compact ornamental so crowns never clip porches or walks.
	var roll := absi(hash(Vector2i(seed, 41))) % 100
	var candidates := []
	if mill:
		if roll < 24:
			candidates = [
				["willow_oak_medium", 5.6, 3.6, 0.90, 9.5],
				["willow_oak_young", 3.4, 2.4, 0.96, 7.2],
				["crepe_myrtle_young", 3.0, 2.1, 0.96, 6.8],
			]
		elif roll < 48:
			candidates = [
				["willow_oak_young", 3.4, 2.4, 1.00, 7.2],
				["crepe_myrtle_young", 3.0, 2.1, 0.96, 6.8],
			]
		elif roll < 64:
			candidates = [
				["red_maple_young", 4.1, 2.9, 0.92, 8.2],
				["dogwood_young", 3.1, 2.2, 0.96, 6.8],
			]
		elif roll < 86:
			candidates = [
				["crepe_myrtle_medium", 4.1, 2.8, 0.92, 8.0],
				["crepe_myrtle_young", 3.0, 2.1, 0.98, 6.8],
			]
		else:
			candidates = [
				["dogwood_young", 3.1, 2.2, 0.96, 6.8],
				["crepe_myrtle_young", 3.0, 2.1, 0.96, 6.8],
			]
	else:
		if roll < 35:
			candidates = [["willow_oak_young", 3.5, 2.5, 0.96, 10.5], ["dogwood_young", 3.1, 2.2, 0.95, 9.5]]
		elif roll < 68:
			candidates = [["crepe_myrtle_young", 3.0, 2.1, 0.98, 9.5]]
		else:
			candidates = [["dogwood_young", 3.1, 2.2, 0.96, 9.5]]
	var yaw := _h01(seed, 43) * TAU
	for spec in candidates:
		var id: String = spec[0]
		var roof_m: float = spec[1]
		var edge_m: float = spec[2]
		var sc: float = spec[3] * lerpf(0.88, 1.10, _h01(seed, 47))
		var canopy_r: float = spec[4]
		if w.in_carriageway(p, edge_m) or _walk_dist(w, p, true) < edge_m: continue
		if _has_canopy(w, p, canopy_r, aerial_cache): continue
		if _near_roof(w, p, roof_m, roof_cache): continue
		if w._crown_over_walk(p, id, sc) != Vector2.ZERO: continue
		_add_tree(w, id, p, yaw, sc)
		return true
	return false

# Fence runs are placed before the walks. A neighboring lot can close a gate.
static func _front_fences(w) -> Dictionary:
	var grid := {}
	for kind in ["garden_fence_picket", "garden_fence_chain_link", "garden_fence_brick_wall"]:
		for xf: Transform3D in w.props.get(kind, []):
			var mid := Vector2(xf.origin.x, xf.origin.z)
			var half := Vector2(xf.basis.x.x, xf.basis.x.z)
			grid.get_or_add(w._gcell(mid), []).append([mid - half, mid + half])
	return grid

static func _fence_blocks(w, grid: Dictionary, a: Vector2, b: Vector2) -> bool:
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(1.5)
	var lo: Vector2i = w._gcell(bounds.position)
	var hi: Vector2i = w._gcell(bounds.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for seg in grid.get(Vector2i(x,z), []):
				var pair := Geometry2D.get_closest_points_between_segments(a,b,seg[0],seg[1])
				if pair[0].distance_to(pair[1]) < .42: return true # .35 m capsule + .06 m half-depth
	return false

static func walks(w):
	# Phase A (runs right after _tree_walk_index, before tree scatter): build
	# connected porch walkways and index their strips in _keep_grid so no
	# scattered or streamed tree stands on a residential path.
	if w.server or not w.has_meta(&"_res_yards"): return
	var began := Time.get_ticks_msec()
	w._plain_check()
	var yards: Array = w.get_meta(&"_res_yards")
	var paths := []
	var roof_cache := {}
	var walk_info := []
	walk_info.resize(yards.size())
	# Fitted OSM houses predate the county infill. Their final stair position
	# may move during lot fitting and they have no baked setback. Build those
	# paths last, only where the full strip reaches a sidewalk or curb.
	var connected := 0
	var fences := _front_fences(w)
	for idx: int in yards.size() + w._street_steps.size():
		var fitted := idx >= yards.size()
		var entry: Array = w._street_steps[idx - yards.size()] if fitted else yards[idx]
		var step: Vector2 = entry[0] if fitted else entry[2]
		var front: Vector2 = entry[1] if fitted else entry[3]
		var length: float = 16. if fitted else entry[4]
		var right := Vector3(-front.y, 0., front.x)
		var side_v := Vector2(-front.y, front.x)
		var walk_reach := 0.0
		var walk_sw := false
		var has_walk := false
		if length > 0. and (fitted or absi(entry[5]) % 3 != 0):
			var probe := _walk_reach(w, step, front, length)
			if fitted and not probe[1]: continue
			var reach: float = probe[0]
			walk_sw = probe[2]
			if reach >= 1.2:
				var end := step + front * reach
				if fitted and _fence_blocks(w, fences, step, end): continue
				var side := side_v * .85
				var start := step + front * .05
				var strip := PackedVector2Array([start - side, start + side, end + side, end - side])
				if not fitted and reach > length and _occupied_cached(w, strip, roof_cache):
					reach = length
					end = step + front * reach
					strip = PackedVector2Array([start - side, start + side, end + side, end - side])
				if not _occupied_cached(w, strip, roof_cache):
					var n := maxi(1, roundi(reach / 1.15))
					var p0 := step
					var a := Vector3(p0.x, _ground_y(w, p0), p0.y)
					var first := paths.size()
					for j in n:
						var p1 := step.lerp(end, float(j + 1) / float(n))
						var b := Vector3(p1.x, _ground_y(w, p1), p1.y)
						if absf(a.y - b.y) > .45: break
						var mid_y: float = _ground_y(w, (p0 + p1) * .5)
						var y := maxf((a.y + b.y) * .5, mid_y) + .056
						paths.append(Transform3D(Basis(-right, Vector3.UP, b - a), Vector3((a.x + b.x) * .5, y, (a.z + b.z) * .5)))
						p0 = p1
						a = b
					if fitted and paths.size() - first < n:
						paths.resize(first)
						continue
					if paths.size() > first:
						has_walk = true
						walk_reach = step.distance_to(p0)
						strip[2] = p0 + side
						strip[3] = p0 - side
						var bounds: Rect2 = w._surface_bounds(strip)
						var lo: Vector2i = w._gcell(bounds.position)
						var hi: Vector2i = w._gcell(bounds.end)
						for x in range(lo.x, hi.x + 1):
							for z in range(lo.y, hi.y + 1):
								var cell := Vector2i(x, z)
								w._keep_grid.get_or_add(cell, []).append(strip)
								if roof_cache.has(cell):
									roof_cache[cell].append([strip, bounds])
		if fitted:
			if has_walk:
				w._reserve_fitted_walk(step, step + front * walk_reach)
				connected += 1
		else:
			walk_info[idx] = [has_walk, walk_reach, walk_sw]
	var stats: Dictionary = w.stats.get("residential", {})
	stats.fitted_walks = connected
	stats.flags = paths.size()
	stats.walks_ms = Time.get_ticks_msec() - began
	w._multimesh("residential_walk", PATH, paths, "props", [0., 108., 0., 6., 88.], load(PATH))
	w.set_meta(&"_res_yards", [yards, walk_info, roof_cache])

static func dress(w):
	# Phase B (runs after _forest(w), right before nature MultiMesh batching):
	# dress underserved yards with foundation shrubs, beds, low planted edges,
	# canopy-aware yard trees and curbside mailboxes using existing batches.
	if w.server or not w.has_meta(&"_res_yards"): return
	var began := Time.get_ticks_msec()
	var pack: Array = w.get_meta(&"_res_yards")
	w.remove_meta(&"_res_yards")
	var yards: Array = pack[0]
	var walk_info: Array = pack[1]
	var roof_cache: Dictionary = pack[2]
	var stats: Dictionary = w.stats.get("residential", {})
	var beds := []
	var shrubs := 0
	var hedges := 0
	var trees := 0
	var mailboxes := 0
	var aerial_cache := {}
	var has_shrub: bool = w._has(w.FOLIAGE % "shrub_round")
	var has_box: bool = w._has("res://assets/v2/props/mailbox_post.glb")
	var dens: float = w.density
	for idx in yards.size():
		var entry: Array = yards[idx]
		var district: String = entry[0]
		var xf: Transform3D = entry[1]
		var step: Vector2 = entry[2]
		var front: Vector2 = entry[3]
		var length: float = entry[4]
		var seed: int = entry[5]
		var floor_y: float = entry[6]
		var sx_local: float = entry[7]
		var lo_x: float = entry[8]
		var hi_x: float = entry[9]
		var lo_z: float = entry[10]
		var mill: bool = MILL_DISTRICTS.has(district)
		# Keep mill-village yards intact on High/Compatibility (density >= 0.5);
		# thin outer districts on lower density tiers to keep instance budgets lean.
		if (dens < 0.4 and (seed & 1) != 0) or (not mill and dens < 1.0 and (seed & 1) != 0):
			continue
		var wi: Array = walk_info[idx]
		var has_walk: bool = wi[0]
		var walk_reach: float = wi[1]
		var walk_sw: bool = wi[2]
		var right := Vector3(-front.y, 0., front.x)
		var side_v := Vector2(-front.y, front.x)
		var house_basis := xf.basis.orthonormalized()
		var span_x := maxf(absf(lo_x), absf(hi_x))

		# 1. Porch flower bed: beside the walk or flanking the steps on shallow/open lots.
		var bed_chance := 44 if mill else 20
		if absi(hash(Vector2i(seed, 11))) % 100 < bed_chance:
			var bsign := 1.0 if (seed & 2) == 0 else -1.0
			var garden: Vector2
			if has_walk and walk_reach >= 2.8:
				var along := minf(2.0, walk_reach * 0.45)
				garden = step + front * along + side_v * (bsign * 1.65)
			else:
				var gp3 := xf * Vector3(sx_local + bsign * 2.15, 0., lo_z - 0.55)
				garden = Vector2(gp3.x, gp3.z)
			if _plant_ok(w, garden, floor_y, 0.95, 1.45, 0.55, 0.45, roof_cache):
				var gl := garden - side_v * 0.56
				var gr := garden + side_v * 0.56
				if absf(w.terrain.height(gl.x, gl.y) - w.terrain.height(gr.x, gr.y)) <= 0.14:
					beds.append(Transform3D(Basis(-right, Vector3.UP, Vector3(front.x, 0., front.y)), Vector3(garden.x, _ground_y(w, garden), garden.y)))

		# 2. Foundation shrubs tucked along porch corners & exposed side walls (zero colliders).
		#    shrub_round is 1.74x1.67x1.1 m; shrub_hedge / shrub_flowering are ~2.5x0.95x1.6 m along local X.
		if has_shrub:
			if absi(hash(Vector2i(seed, 17))) % 100 < (78 if mill else 30):
				var mode := absi(hash(Vector2i(seed, 19))) % 3 # 0: left, 1: right, 2: both
				var sides := [-1.0, 1.0] if mode == 2 else ([-1.0] if mode == 0 else [1.0])
				for sgn in sides:
					var bx := clampf(sx_local + sgn * lerpf(2.1, 3.3, _h01(seed, 23 + int(sgn))), lo_x + 0.50, hi_x - 0.50)
					if absf(bx - sx_local) < 1.65: continue
					var kidx := absi(hash(Vector2i(seed, 31 + int(sgn)))) % (3 if mill else 2)
					var kind: String = SHRUB_KINDS[kidx]
					var sc := lerpf(0.46, 0.62, _h01(seed, 37 + int(sgn))) if kind == "shrub_round" else lerpf(0.42, 0.52, _h01(seed, 37 + int(sgn)))
					var clear_r := 0.34 if kind == "shrub_round" else 0.42
					var sp3 := xf * Vector3(bx, 0., lo_z - lerpf(0.38, 0.56, _h01(seed, 29 + int(sgn))))
					var sp := Vector2(sp3.x, sp3.z)
					if _plant_ok(w, sp, floor_y, 0.85, 1.30, clear_r, 0.60, roof_cache):
						var sb := Basis(Vector3.UP, _h01(seed, 41 + int(sgn)) * TAU) if kind == "shrub_round" else house_basis
						var sv := Vector3(sc * 1.10, sc * 0.72, sc * 0.90) if kind == "shrub_hedge" else Vector3.ONE * sc
						_add_shrub(w, kind, sp, sb, sv)
						shrubs += 1
			# Side-wall foundation accent (tucked snugly against exposed cottage walls).
			if mill and absi(hash(Vector2i(seed, 127))) % 100 < 48:
				var ssgn := 1.0 if (seed & 32) == 0 else -1.0
				var sp3 := xf * Vector3(ssgn * (span_x + lerpf(0.38, 0.52, _h01(seed, 131))), 0., lerpf(-2.6, 0.2, _h01(seed, 137)))
				var sp := Vector2(sp3.x, sp3.z)
				if _plant_ok(w, sp, floor_y, 0.90, 1.30, 0.30, 0.55, roof_cache):
					var kind := "shrub_flowering" if (seed & 64) == 0 else "shrub_round"
					var sb := house_basis.rotated(Vector3.UP, PI * 0.5) if kind == "shrub_flowering" else Basis(Vector3.UP, _h01(seed, 139) * TAU)
					var sc := lerpf(0.42, 0.52, _h01(seed, 149)) if kind == "shrub_flowering" else lerpf(0.44, 0.58, _h01(seed, 149))
					_add_shrub(w, kind, sp, sb, Vector3.ONE * sc)
					shrubs += 1

			# 3. Planted yard edge: low clipped hedge or flowering border beside mill walks.
			if mill and has_walk and walk_reach >= 3.6 and absi(hash(Vector2i(seed, 53))) % 100 < 34:
				var esgn := 1.0 if (seed & 4) == 0 else -1.0
				var edge_d := clampf(walk_reach - 1.35, 1.8, 5.0)
				var base_e := step + front * edge_d + side_v * (esgn * 2.10)
				var use_hedge := absi(hash(Vector2i(seed, 59))) % 100 < 60
				if use_hedge:
					var count := 1 + (absi(seed) % 2) # 1-2 low boxwood segments (~1.4 to 2.7 m total)
					var placed_h := 0
					for k in count:
						var hp := base_e + side_v * (esgn * float(k) * 1.35)
						if not _plant_ok(w, hp, floor_y, 1.05, 1.50, 0.62, 0.50, roof_cache): break
						var hl := hp - side_v * 0.65
						var hr := hp + side_v * 0.65
						if absf(w.terrain.height(hl.x, hl.y) - w.terrain.height(hr.x, hr.y)) > 0.20: break
						var sc := lerpf(0.44, 0.54, _h01(seed, 61 + k))
						_add_shrub(w, "shrub_hedge", hp, house_basis, Vector3(sc * 1.15, sc * 0.68, sc * 0.90))
						placed_h += 1
					if placed_h > 0:
						hedges += 1
						shrubs += placed_h
				else:
					if _plant_ok(w, base_e, floor_y, 1.00, 1.45, 0.60, 0.50, roof_cache):
						var sc := lerpf(0.44, 0.54, _h01(seed, 71))
						_add_shrub(w, "shrub_flowering", base_e, house_basis, Vector3.ONE * sc)
						shrubs += 1
						var fl_kind: String = FLOWER_KINDS[absi(seed) % FLOWER_KINDS.size()]
						for k in 2:
							var fp := base_e + side_v * (esgn * (0.85 + float(k) * 0.55)) - front * 0.25
							if _plant_ok(w, fp, floor_y, 0.90, 1.25, 0.45, 0.55, roof_cache):
								_add_shrub(w, fl_kind, fp, Basis(Vector3.UP, _h01(seed, 73 + k) * TAU), Vector3.ONE * lerpf(0.85, 1.15, _h01(seed, 79 + k)))

		# 4. Canopy-aware yard shade / ornamental tree ONLY where canopy is underserved.
		var tree_chance := 76 if mill else 18
		if absi(hash(Vector2i(seed, 83))) % 100 < tree_chance:
			var tsign := 1.0 if (seed & 8) == 0 else -1.0
			var spots := []
			var c1 := xf * Vector3(tsign * (span_x + lerpf(2.2, 3.4, _h01(seed, 89))), 0., lo_z - lerpf(0.3, 2.0, _h01(seed, 97)))
			spots.append(Vector2(c1.x, c1.z))
			var c2 := xf * Vector3(-tsign * (span_x + lerpf(2.2, 3.4, _h01(seed, 107))), 0., lo_z - lerpf(0.3, 2.0, _h01(seed, 109)))
			spots.append(Vector2(c2.x, c2.z))
			if length >= 5.2:
				var lawn_d := clampf(maxf(walk_reach, length) * 0.55, 2.6, 5.4)
				spots.append(step + front * lawn_d + side_v * (tsign * lerpf(3.0, 4.0, _h01(seed, 103))))
			for tp: Vector2 in spots:
				if _try_yard_tree(w, tp, floor_y, seed, mill, aerial_cache, roof_cache):
					trees += 1
					break

		# 5. Curbside mailbox on sidewalk-free mill streets (grounded, no collider).
		if has_box and mill and has_walk and not walk_sw and walk_reach >= 2.2 and absi(hash(Vector2i(seed, 113))) % 100 < 36:
			var msign := 1.0 if (seed & 16) == 0 else -1.0
			var mp := step + front * maxf(1.2, walk_reach - 0.85) + side_v * (msign * 1.32)
			if _walk_dist(w, mp, true) > 3.8 and _plant_ok(w, mp, floor_y, 0.72, 2.0, 0.30, 0.65, roof_cache):
				var curb_y: float = w.terrain.height(step.x + front.x * walk_reach, step.y + front.y * walk_reach)
				if absf(w.terrain.height(mp.x, mp.y) - curb_y) <= 0.25:
					var mt: Transform3D = w._on_lot_ground(Transform3D(house_basis, Vector3(mp.x, 0., mp.y)))
					w.props.get_or_add("mailbox_post", []).append(mt)
					mailboxes += 1

	stats.beds = beds.size()
	stats.shrubs = shrubs
	stats.hedges = hedges
	stats.trees = trees
	stats.mailboxes = mailboxes
	stats.dress_ms = Time.get_ticks_msec() - began
	stats.total_ms = int(stats.get("houses_ms", 0)) + int(stats.get("walks_ms", 0)) + int(stats.dress_ms)
	w._multimesh("residential_bed", BED, beds, "props", [0., 76., 0., 6., 64.], load(BED))

static func place(w):
	if w.house_catalog.is_empty(): return
	var began := Time.get_ticks_msec()
	var lots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LOTS))
	var stats := {"first":{}, "districts":{}, "homes":0}
	var yards := []
	for district in lots:
		var count := 0
		for row in lots[district]:
			if _house(w, district, row, stats, yards): count += 1
		stats.districts[district] = count
		stats.homes += count
	stats.houses_ms = Time.get_ticks_msec() - began
	stats.total_ms = stats.houses_ms
	w.stats.residential = stats
	if not w.server:
		w.set_meta(&"_res_yards", yards)
