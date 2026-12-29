extends RefCounted
## Verdae Pedestrian Bridge (opened Nov 19, 2026), Laurel Creek Pedestrian Bridge,
## I-85 Laurel Creek underpass, and the Swamp Rabbit Trail Green Line extension
## past CU-ICAR to Millennium Boulevard.
##
## Primary sources:
##   - City of Greenville 2026 Pictometry orthophotos:
##       https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer
##   - City of Greenville GIS Trails (ParksandRecPlanning/MapServer/4, OIDs 116, 510, 507, Dec 2026)
##   - OpenStreetMap rel 167019 (ways 1583259743, 1500219153, 1583259742 [Contech], 1178385845,
##       1583259745, 1178385846, 809654096, 1583259748)
##   - Greenville Journal Nov 19, 2026 opening photography & City of Greenville bridge rendering:
##       https://greenvillejournal.com/news/swamp-rabbit-trail-pedestrian-bridge-opens-over-verdae-boulevard/
const Beams = preload("res://world/trail_decks.gd")

const WEAR := 0.012
const HW := 1.90          # 3.80 m deck width (3.40 m / 11 ft clear between rails, matching OSM width=11')
const LAUREL_HW := 1.85   # 3.70 m deck width over Laurel Creek

# Elevated Verdae Pedestrian Bridge centerline (156.27 m total:
#   [0..1] 84.13 m north elevated concrete viaduct on pier bents (OSM 1583259743)
#   [1..6] 26.78 m curved north MSE concrete retaining-wall approach (OSM 1500219153)
#   [6..7] 36.92 m Contech weathering-steel pony truss over Verdae Blvd (OSM 1583259742)
#   [7..8]  8.44 m south concrete abutment & stepped wing walls clear of south sidewalk)
const VERDAE_PTS: Array[Vector2] = [
	Vector2(6032.79, 2620.51),
	Vector2(6077.25, 2691.93),
	Vector2(6080.64, 2697.38),
	Vector2(6082.14, 2700.83),
	Vector2(6083.37, 2705.18),
	Vector2(6083.65, 2712.84),
	Vector2(6083.13, 2717.23),
	Vector2(6080.41, 2754.05),
	Vector2(6079.76, 2762.46),
]
# Riding surface elevation at each VERDAE_PTS vertex (+3.90% north approach, -0.40% truss, -3.65% south abutment).
const VERDAE_Y: Array[float] = [
	1.750, 5.031, 5.281, 5.428, 5.604, 5.903, 6.076, 5.930, 5.622,
]
const VERDAE_BOUNDS := Rect2(6018.0, 2608.0, 82.0, 170.0)
const TRUSS_A := Vector2(6083.13, 2717.23)
const TRUSS_B := Vector2(6080.41, 2754.05)
const TRUSS_CENTER := Vector2(6081.77, 2735.64)
const TRUSS_AXIS := Vector2(-0.073672, 0.997283)
const TRUSS_LEN := 36.92

# North sidewalk connector path (OSM 1583259748), joining Verdae Blvd north sidewalk 5.6 m west of the truss.
const NORTH_SPUR_PTS: Array[Vector2] = [
	Vector2(6029.94, 2616.25),
	Vector2(6026.90, 2620.20),
	Vector2(6026.51, 2624.69),
	Vector2(6028.73, 2628.91),
	Vector2(6038.78, 2640.66),
	Vector2(6045.57, 2649.29),
	Vector2(6050.79, 2657.99),
	Vector2(6071.40, 2692.00),
	Vector2(6074.90, 2698.00),
	Vector2(6077.00, 2704.00),
	Vector2(6077.50, 2712.80),
	Vector2(6076.80, 2724.40),
]

# South curved embankment and railbed from south abutment exit E0 to Laurel Creek NW abutment.
const SOUTH_PTS: Array[Vector2] = [
	Vector2(6079.76, 2762.46),
	Vector2(6080.81, 2769.21),
	Vector2(6081.54, 2773.11),
	Vector2(6082.84, 2775.57),
	Vector2(6084.40, 2778.17),
	Vector2(6088.19, 2782.19),
	Vector2(6095.89, 2787.51),
	Vector2(6151.88, 2813.93),
	Vector2(6178.55, 2826.11),
	Vector2(6190.90, 2832.26),
	Vector2(6202.68, 2841.21),
	Vector2(6223.67, 2860.42),
	Vector2(6267.34, 2897.28),
	Vector2(6376.76, 2989.18),
]

# Laurel Creek Pedestrian Bridge (OSM 1178385846, 32.77 m steel truss over Laurel Creek ravine).
const LAUREL_A := Vector2(6376.76, 2989.18)
const LAUREL_B := Vector2(6399.99, 3012.30)
const LAUREL_CENTER := Vector2(6388.375, 3000.74)
const LAUREL_AXIS := Vector2(0.708880, 0.705329)
const LAUREL_LEN := 32.77
const LAUREL_YA := -2.20
const LAUREL_YB := -3.18
const LAUREL_BOUNDS := Rect2(6362.0, 2975.0, 52.0, 52.0)

# Laurel Creek SE abutment -> I-85 underpass (CityGIS OID=507, centered >6 m clear of all piers)
# -> CU-ICAR campus -> Millennium Boulevard north sidewalk terminus.
const ICAR_PTS: Array[Vector2] = [
	Vector2(6399.99, 3012.30),
	Vector2(6407.38, 3019.11),
	Vector2(6414.86, 3026.34),
	Vector2(6423.35, 3035.75),
	Vector2(6431.83, 3046.13),
	Vector2(6439.86, 3059.37),
	Vector2(6449.53, 3073.53),
	Vector2(6461.22, 3087.41),
	Vector2(6470.95, 3103.58),
	Vector2(6479.37, 3120.39),
	Vector2(6497.61, 3164.80),
	Vector2(6506.49, 3188.30),
	Vector2(6521.01, 3234.80),
	Vector2(6534.64, 3271.76),
	Vector2(6540.70, 3289.01),
	Vector2(6546.66, 3304.77),
	Vector2(6550.40, 3314.16),
	Vector2(6552.96, 3320.39),
	Vector2(6556.91, 3329.69),
	Vector2(6563.77, 3345.08),
	Vector2(6570.97, 3360.31),
	Vector2(6586.07, 3386.76),
	Vector2(6603.87, 3412.93),
	Vector2(6626.89, 3441.79),
	Vector2(6641.07, 3457.41),
	Vector2(6657.88, 3474.17),
	Vector2(6681.61, 3495.10),
	Vector2(6706.75, 3514.32),
	Vector2(6728.68, 3528.97),
	Vector2(6765.05, 3550.41),
	Vector2(6824.52, 3584.65),
	Vector2(6894.23, 3624.01),
	Vector2(6902.63, 3630.02),
]

const I85_BOX := Rect2(6525.0, 3285.0, 50.0, 58.0)
const MILLENNIUM_END := Vector2(6902.63, 3630.02)
const OLD_STUB_END := Vector2(6096.4, 2719.9)
const NORTH_SPUR_END := Vector2(6076.80, 2724.40)
const OLD_TRAIL68_JOIN := Vector2(5961.5, 2491.7)

# Laurel Creek channel segment crossing under LAUREL_A..LAUREL_B (from 2026 Pictometry & OSM 38007335).
const LAUREL_CREEK_PTS: Array[Vector2] = [
	Vector2(6397.8, 2973.0),
	Vector2(6393.5, 2982.5),
	Vector2(6392.0, 2991.5),
	Vector2(6390.5, 2999.0),
	Vector2(6388.5, 3006.0),
	Vector2(6386.0, 3013.5),
	Vector2(6382.5, 3024.0),
]

# --- Trail & guidance rerouting ------------------------------------------------------------------------

static func _full_extension_after_join() -> Array:
	var out: Array = [[6007.69, 2576.16], [6029.94, 2616.25]]
	for p: Vector2 in VERDAE_PTS:
		out.append([p.x, p.y])
	for i in range(1, SOUTH_PTS.size()):
		out.append([SOUTH_PTS[i].x, SOUTH_PTS[i].y])
	for p: Vector2 in ICAR_PTS:
		out.append([p.x, p.y])
	return out

static func surveyed(line: PackedVector2Array) -> bool:
	if line.size() < 20: return false
	return line[-1].distance_squared_to(MILLENNIUM_END) < 1.0

static func access(line: PackedVector2Array) -> bool:
	return line.size() >= 2 and line[-1].distance_squared_to(NORTH_SPUR_END) < 0.25

# Replace the obsolete pre-bridge stub on trail[68] (after 5961.5, 2491.7) with
# the Verdae Pedestrian Bridge, Laurel Creek Bridge, I-85 underpass, and CU-ICAR
# to Millennium Boulevard extension. Append the north sidewalk spur to w.trail/w.srt.
static func reroute(w: Dictionary) -> void:
	var paths: Array = w.get("trail", [])
	if paths.size() <= 68 or not w.has("srt"): return
	var t68: Array = paths[68]
	if t68.size() < 7: return
	var tail := Vector2(float(t68[-1][0]), float(t68[-1][1]))
	if tail.distance_to(OLD_STUB_END) > 1.0: return  # already rerouted or different world
	var join_i := -1
	for i in t68.size():
		if Vector2(float(t68[i][0]), float(t68[i][1])).distance_to(OLD_TRAIL68_JOIN) < 1.0:
			join_i = i
			break
	if join_i < 0: return
	var updated: Array = t68.slice(0, join_i + 1) + _full_extension_after_join()
	paths[68] = updated
	var spur: Array = []
	for p: Vector2 in NORTH_SPUR_PTS:
		spur.append([p.x, p.y])
	w.srt.append(paths.size())
	paths.append(spur)

# Extend the guidance graph (story_routes.json) from trail[68] across the Verdae
# Bridge, Laurel Creek, I-85 underpass, and CU-ICAR to Millennium Boulevard.
static func reroute_guide(data: Dictionary) -> void:
	var pts: Array = data.get("points", [])
	var edges: Array = data.get("edges", [])
	if pts.is_empty() or edges.is_empty(): return
	var old_end := -1
	for i in pts.size():
		if absf(float(pts[i][0]) - 6096.4) < 0.5 and absf(float(pts[i][1]) - 2719.9) < 0.5:
			old_end = i
			break
	if old_end < 7: return
	var join_id := -1
	for i in range(maxi(0, old_end - 12), old_end):
		if absf(float(pts[i][0]) - 6028.0) < 1.0 and absf(float(pts[i][1]) - 2612.8) < 1.0:
			join_id = i
			break
	if join_id < 0: return
	# Find the nearest Millennium Blvd road node beside our terminus (6902.63, 3630.02).
	var mill_id := -1
	var mill_d := 25.0
	for i in pts.size():
		var d := Vector2(float(pts[i][0]), float(pts[i][1])).distance_to(MILLENNIUM_END)
		if d < mill_d:
			mill_d = d
			mill_id = i
	# Remove obsolete stub edges between join_id and old_end.
	for k in range(edges.size() - 1, -1, -1):
		var a := int(edges[k][0])
		var b := int(edges[k][1])
		if a >= join_id and a <= old_end and b >= join_id and b <= old_end:
			if maxi(a, b) > join_id:
				edges.remove_at(k)
	# Resample the new Verdae->Millennium polyline at ~20 m spacing and wire edges.
	var poly := PackedVector2Array([Vector2(float(pts[join_id][0]), float(pts[join_id][1]))])
	for raw in _full_extension_after_join().slice(2):
		poly.append(Vector2(float(raw[0]), float(raw[1])))
	var prev := join_id
	var trail_name := 0
	var names: Array = data.get("names", [])
	for ni in names.size():
		if str(names[ni]) == "Swamp Rabbit Trail":
			trail_name = ni
			break
	for i in poly.size() - 1:
		var seg_len := poly[i].distance_to(poly[i + 1])
		var steps := maxi(1, roundi(seg_len / 20.0))
		for s in range(1, steps + 1):
			var p := poly[i].lerp(poly[i + 1], float(s) / float(steps))
			var id := pts.size()
			pts.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
			edges.append([prev, id, trail_name])
			prev = id
	if mill_id >= 0:
		edges.append([prev, mill_id, trail_name])

# --- Spatial queries (shared by world_builder, traffic, crowd, guidance) -------------------------------

# Project p onto VERDAE_PTS -> [dist, interpolated_y, seg_index, seg_t, along_s]
static func _project_verdae(p: Vector2) -> Array:
	var best_d2 := INF
	var best_y := 0.0
	var best_i := 0
	var best_t := 0.0
	var best_s := 0.0
	var cum := 0.0
	for i in VERDAE_PTS.size() - 1:
		var a := VERDAE_PTS[i]
		var b := VERDAE_PTS[i + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(l2, 1e-6), 0.0, 1.0)
		var q := a + ab * t
		var d2 := p.distance_squared_to(q)
		if d2 < best_d2:
			best_d2 = d2
			best_y = lerpf(VERDAE_Y[i], VERDAE_Y[i + 1], t)
			best_i = i
			best_t = t
			best_s = cum + sqrt(l2) * t
		cum += sqrt(l2)
	return [sqrt(best_d2), best_y, best_i, best_t, best_s]

static func on_verdae(p: Vector2, lateral := 2.4) -> bool:
	if not VERDAE_BOUNDS.has_point(p): return false
	# Keep lateral cap <= 2.65 m so the nearby north sidewalk spur (4.8..5.6 m west) stays unclipped.
	var lim := minf(lateral, 2.65)
	var hit := _project_verdae(p)
	if float(hit[0]) >= lim: return false
	var seg_i: int = hit[2]
	var seg_t: float = hit[3]
	if seg_i == 0 and seg_t <= 0.0 and (p - VERDAE_PTS[0]).dot(VERDAE_PTS[1] - VERDAE_PTS[0]) < 0.0:
		return false
	if seg_i == VERDAE_PTS.size() - 2 and seg_t >= 1.0 and (p - VERDAE_PTS[-1]).dot(VERDAE_PTS[-1] - VERDAE_PTS[-2]) > 0.0:
		return false
	return true

static func verdae_top(p: Vector2) -> float:
	return float(_project_verdae(p)[1])

static func on_laurel(p: Vector2, lateral := 2.4) -> bool:
	if not LAUREL_BOUNDS.has_point(p): return false
	var d := p - LAUREL_CENTER
	return absf(d.dot(LAUREL_AXIS)) <= LAUREL_LEN * 0.5 + 0.02 and absf(d.cross(LAUREL_AXIS)) < minf(lateral, 2.65)

static func laurel_top(p: Vector2) -> float:
	var u := clampf((p - LAUREL_CENTER).dot(LAUREL_AXIS) / LAUREL_LEN + 0.5, 0.0, 1.0)
	return lerpf(LAUREL_YA, LAUREL_YB, u)

static func above_road(p: Vector2) -> bool:
	if not VERDAE_BOUNDS.has_point(p): return false
	var d := p - TRUSS_CENTER
	return absf(d.dot(TRUSS_AXIS)) < TRUSS_LEN * 0.5 + 2.0 and absf(d.cross(TRUSS_AXIS)) <= 3.5

static func under_i85(p: Vector2) -> bool:
	return I85_BOX.has_point(p)

# Smoothly ease the draped asphalt ribbon from Y.trail down to WEAR at both ends
# of the Verdae Bridge (A and E0) and both ends of the Laurel Creek Bridge.
static func end_lift(p: Vector2, lift: float) -> float:
	if VERDAE_BOUNDS.grow(14.0).has_point(p):
		var d0 := p - VERDAE_PTS[0]
		var ax0 := VERDAE_PTS[0].direction_to(VERDAE_PTS[1])
		var over0 := -d0.dot(ax0)
		if over0 >= -4.0 and over0 < 8.0 and absf(d0.cross(ax0)) < 2.8:
			return lerpf(WEAR, lift, smoothstep(0.0, 8.0, over0))
		var d1 := p - VERDAE_PTS[-1]
		var ax1 := VERDAE_PTS[-2].direction_to(VERDAE_PTS[-1])
		var over1 := d1.dot(ax1)
		if over1 >= -4.0 and over1 < 8.0 and absf(d1.cross(ax1)) < 2.8:
			return lerpf(WEAR, lift, smoothstep(0.0, 8.0, over1))
	if LAUREL_BOUNDS.grow(14.0).has_point(p):
		var d := p - LAUREL_CENTER
		var over := absf(d.dot(LAUREL_AXIS)) - LAUREL_LEN * 0.5
		if over >= -4.0 and over < 8.0 and absf(d.cross(LAUREL_AXIS)) < 2.8:
			return lerpf(WEAR, lift, smoothstep(0.0, 8.0, over))
	return -1.0

# Bridge records compatible with world_builder.trail_bridges (indices appended after existing 0..15).
static func _verdae_ring() -> PackedVector2Array:
	var n := _miter_normals(VERDAE_PTS)
	var ring := PackedVector2Array()
	for i in VERDAE_PTS.size():
		ring.append(VERDAE_PTS[i] - n[i] * (HW + 0.7))
	for i in range(VERDAE_PTS.size() - 1, -1, -1):
		ring.append(VERDAE_PTS[i] + n[i] * (HW + 0.7))
	return ring

static func verdae_record() -> Array:
	var x := Vector3(TRUSS_AXIS.x, 0.0, TRUSS_AXIS.y)
	var origin := Vector3(TRUSS_CENTER.x, (VERDAE_Y[6] + VERDAE_Y[7]) * 0.5 - 0.2, TRUSS_CENTER.y)
	return [Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), origin), 156.3,
		VERDAE_Y[6], VERDAE_Y[7], TRUSS_CENTER, TRUSS_AXIS]

static func laurel_record() -> Array:
	var x := Vector3(LAUREL_AXIS.x, 0.0, LAUREL_AXIS.y)
	var origin := Vector3(LAUREL_CENTER.x, (LAUREL_YA + LAUREL_YB) * 0.5 - 0.2, LAUREL_CENTER.y)
	return [Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), origin), LAUREL_LEN,
		LAUREL_YA, LAUREL_YB, LAUREL_CENTER, LAUREL_AXIS]

static func crown_blocked(p: Vector2, foot: float, lo: PackedFloat32Array, scale_m: float) -> bool:
	var clearance_need := -INF
	var edge := INF
	if VERDAE_BOUNDS.grow(18.0).has_point(p):
		var hit := _project_verdae(p)
		edge = maxf(0.0, float(hit[0]) - HW - 0.35)
		clearance_need = float(hit[1]) + 3.65 - foot
	elif LAUREL_BOUNDS.grow(18.0).has_point(p):
		var d := p - LAUREL_CENTER
		var dx := d.dot(LAUREL_AXIS)
		var over := maxf(0.0, absf(dx) - LAUREL_LEN * 0.5 - 4.0)
		var lat := maxf(0.0, absf(d.cross(LAUREL_AXIS)) - LAUREL_HW - 0.35)
		edge = Vector2(lat, over).length()
		clearance_need = laurel_top(p) + 3.65 - foot
	else:
		return false
	var ring := maxf(0.5 * scale_m, 0.01)
	var first := floori(edge / ring)
	if first >= lo.size(): return false
	for i in range(first, lo.size()):
		if lo[i] * scale_m < clearance_need:
			return true
	return false

static func footprints() -> Array[PackedVector2Array]:
	var tside := TRUSS_AXIS.orthogonal() * (HW + 0.7)
	var lside := LAUREL_AXIS.orthogonal() * (LAUREL_HW + 0.8)
	return [
		PackedVector2Array([TRUSS_A - tside, TRUSS_B - tside, TRUSS_B + tside, TRUSS_A + tside]),
		PackedVector2Array([LAUREL_A - lside, LAUREL_B - lside, LAUREL_B + lside, LAUREL_A + lside]),
	]

static func clearings() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for i in [0, 1, 2, 3, 4, 5, 7]:
		var a := VERDAE_PTS[i]
		var b := VERDAE_PTS[i + 1]
		var side := a.direction_to(b).orthogonal() * (HW + 0.7)
		out.append(PackedVector2Array([a - side, b - side, b + side, a + side]))
	return out

# --- Terrain grading -----------------------------------------------------------------------------------

static func _interp_profile(s: float, stations: PackedFloat32Array, heights: PackedFloat32Array) -> float:
	if s <= stations[0]: return heights[0]
	var last := stations.size() - 1
	if s >= stations[last]: return heights[last]
	for k in last:
		if s <= stations[k + 1]:
			var t := (s - stations[k]) / (stations[k + 1] - stations[k])
			return lerpf(heights[k], heights[k + 1], t)
	return heights[last]

static func _nearest_on_poly(p: Vector2, pts: Array[Vector2], cum: PackedFloat32Array) -> Vector2:
	var best_d2 := INF
	var best_s := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(l2, 1e-6), 0.0, 1.0)
		var q := a + ab * t
		var d2 := p.distance_squared_to(q)
		if d2 < best_d2:
			best_d2 = d2
			best_s = cum[k] + sqrt(l2) * t
	return Vector2(sqrt(best_d2), best_s)

static func _cum(pts: Array[Vector2]) -> PackedFloat32Array:
	var c := PackedFloat32Array([0.0])
	for k in pts.size() - 1:
		c.append(c[-1] + pts[k].distance_to(pts[k + 1]))
	return c

# Grade:
#  1. North earth approach into Verdae north viaduct A (6032.79, 2620.51)
#  2. South embankment from south abutment exit E0 (12 m clear of south sidewalk) to natural ground
#  3. Both bank pads of the Laurel Creek Pedestrian Bridge
#  4. Smooth railbed corridor from Laurel Creek SE -> I-85 underpass -> CU-ICAR -> Millennium Blvd
static func grade(terrain) -> void:
	if not terrain.img: return
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var img_w := img.get_width()
	var img_h := img.get_height()

	# 1. North earth approach to viaduct start A (6032.79, 2620.51), holding full
	#    level 4.5 m past A so the 4 m DEM cell straddling A stays flush with VERDAE_Y[0] - WEAR.
	var na_axis := VERDAE_PTS[0].direction_to(VERDAE_PTS[1])
	var na_y := VERDAE_Y[0] - WEAR
	var lo1 := Vector2i(((Vector2(5945.0, 2480.0) - origin) / px).floor())
	var hi1 := Vector2i(((Vector2(6060.0, 2650.0) - origin) / px).ceil())
	for j in range(maxi(0, lo1.y), mini(img_h, hi1.y + 1)):
		for i in range(maxi(0, lo1.x), mini(img_w, hi1.x + 1)):
			var p := origin + Vector2(i, j) * px
			var dp := p - VERDAE_PTS[0]
			var s := -dp.dot(na_axis)  # >0 moving NW away from viaduct
			var lat := absf(dp.cross(na_axis))
			if s < -9.5 or s > 95.0 or lat > 9.0: continue
			var lat_lim := 6.5 if dp.cross(na_axis) < 0.0 else 9.0
			var w_lat := 1.0 - smoothstep(3.6, lat_lim, lat)
			var w_lon := smoothstep(-9.5, -4.5, s) * (1.0 - smoothstep(62.0, 95.0, s))
			var wt := w_lat * w_lon
			if wt <= 0.0: continue
			var target := na_y - 0.008 * maxf(s - 3.0, 0.0)
			var old: float = img.get_pixel(i, j).r
			img.set_pixel(i, j, Color(lerpf(old, target, wt), 0.0, 0.0))

	# 1b. Smooth gentle grade along NORTH_SPUR_PTS (1.4% slope from 1.72 m at the fork down
	#     to 0.03 m at Verdae's north sidewalk, avoiding a steep drop off the approach fill).
	var sp_cum := _cum(NORTH_SPUR_PTS)
	var sp_len := sp_cum[-1]
	var lo_sp := Vector2i(((Vector2(6016.0, 2610.0) - origin) / px).floor())
	var hi_sp := Vector2i(((Vector2(6086.0, 2732.0) - origin) / px).ceil())
	for j in range(maxi(0, lo_sp.y), mini(img_h, hi_sp.y + 1)):
		for i in range(maxi(0, lo_sp.x), mini(img_w, hi_sp.x + 1)):
			var p := origin + Vector2(i, j) * px
			var ds := _nearest_on_poly(p, NORTH_SPUR_PTS, sp_cum)
			var d := ds.x
			var s := ds.y
			if d >= 5.5 or s < 1.5 or s > sp_len - 2.0: continue
			# Keep clear of the viaduct's east edge and Verdae Blvd's north sidewalk.
			if p.y > 2720.5: continue
			var w_lat := 1.0 - smoothstep(2.4, 5.5, d)
			var w_lon := smoothstep(1.5, 7.0, s) * (1.0 - smoothstep(sp_len - 10.0, sp_len - 2.0, s))
			var wt := w_lat * w_lon
			if wt <= 0.0: continue
			var target := lerpf(1.72, 0.03, s / sp_len)
			var old: float = img.get_pixel(i, j).r
			img.set_pixel(i, j, Color(lerpf(old, target, wt), 0.0, 0.0))

	# 2. South embankment from E0 (6079.76, 2762.46) descending smoothly at -3.65% to ground,
	#    holding level 4.5 m behind E0 (still 7.6 m south of Verdae's south sidewalk) so E0 is flush,
	#    plus Laurel Creek NW bank pad holding level 4.5 m past LAUREL_A over the ravine edge.
	var s_ax0 := VERDAE_PTS[7].direction_to(VERDAE_PTS[8])
	var south_grade: Array[Vector2] = [SOUTH_PTS[0] - s_ax0 * 5.0]
	south_grade.append_array(SOUTH_PTS)
	var s_cum := _cum(south_grade)
	var s_len := s_cum[-1] - 5.0  # 379.8 m from E0 to LAUREL_A
	# Continuous <=3.65% railbed profile from E0 (+5.61 m) to natural ground at s=208 m (-1.95 m)
	# and smoothly across the gentle creek bank into LAUREL_A (-2.212 m), with zero >4% windows.
	var s_prof_s := PackedFloat32Array([-5.0, 1.5, 208.0, 285.0, 372.0, s_len + 4.0])
	var s_prof_h := PackedFloat32Array([VERDAE_Y[-1] - WEAR, VERDAE_Y[-1] - WEAR, -1.95, -1.40, LAUREL_YA - WEAR, LAUREL_YA - WEAR])
	var sw_a := Vector2(6020.0, 2764.0)
	var sw_b := Vector2(6160.0, 2731.0)
	var lo2 := Vector2i(((Vector2(6060.0, 2748.0) - origin) / px).floor())
	var hi2 := Vector2i(((Vector2(6410.0, 3020.0) - origin) / px).ceil())
	for j in range(maxi(0, lo2.y), mini(img_h, hi2.y + 1)):
		for i in range(maxi(0, lo2.x), mini(img_w, hi2.x + 1)):
			var p := origin + Vector2(i, j) * px
			var h: float = img.get_pixel(i, j).r
			var d_sw := p.distance_to(Geometry2D.get_closest_point_to_segment(p, sw_a, sw_b))
			var sw_clear := smoothstep(4.5, 7.2, d_sw)
			var ds := _nearest_on_poly(p, south_grade, s_cum)
			var d := ds.x
			var s := ds.y - 5.0  # 0.0 at E0, negative into abutment
			if d < 12.0 and s >= -5.0 and s <= s_len - 1.0 and sw_clear > 0.0:
				var lat_hi := 12.0 if s < 215.0 else 9.5
				var w_lat := 1.0 - smoothstep(4.2, lat_hi, d)
				var w_lon := smoothstep(-5.0, -3.5, s)
				var wt := w_lat * w_lon * sw_clear
				if wt > 0.0:
					h = lerpf(h, _interp_profile(s, s_prof_s, s_prof_h), wt)
			# Laurel Creek NW abutment pad (hold full level through sla = -4.2 m to stop ravine bleed)
			var dla := p - LAUREL_A
			var sla := -dla.dot(LAUREL_AXIS)  # >0 moving NW onto the bank
			var lla := absf(dla.cross(LAUREL_AXIS))
			if sla >= -7.8 and sla <= 24.0 and lla < 9.5:
				var wla := (1.0 - smoothstep(4.2, 9.5, lla)) * smoothstep(-7.8, -4.2, sla) * (1.0 - smoothstep(10.0, 24.0, sla))
				if wla > 0.0:
					h = lerpf(h, LAUREL_YA - WEAR, wla)
			img.set_pixel(i, j, Color(h, 0.0, 0.0))

	# 3. Laurel Creek SE abutment -> I-85 underpass -> CU-ICAR -> Millennium Boulevard smooth railbed.
	var ic_cum := _cum(ICAR_PTS)
	var ic_s := PackedFloat32Array([0.0, 4.0, 60.0, 220.0, 300.0, 326.0, 372.0, 460.0, 590.0, 730.0, 826.7])
	var ic_h := PackedFloat32Array([LAUREL_YB - WEAR, LAUREL_YB - WEAR, -2.45, -1.60, -0.15, 0.0, 0.0, -0.40, -1.45, -2.85, -3.15])
	var lo3 := Vector2i(((Vector2(6388.0, 3000.0) - origin) / px).floor())
	var hi3 := Vector2i(((Vector2(6920.0, 3645.0) - origin) / px).ceil())
	for j in range(maxi(0, lo3.y), mini(img_h, hi3.y + 1)):
		for i in range(maxi(0, lo3.x), mini(img_w, hi3.x + 1)):
			var p := origin + Vector2(i, j) * px
			var ds := _nearest_on_poly(p, ICAR_PTS, ic_cum)
			var d := ds.x
			var s := ds.y
			if d >= 9.0: continue
			# Under I-85 (s in 312..382), road_spans.json already graded the railbed to 0.0 m;
			# keep a narrow 4.2..7.0 m blend there so I-85's 7.4 m bridge embankments stay untouched.
			var under_fwy := s > 305.0 and s < 388.0
			var w_lat := 1.0 - smoothstep(3.6 if under_fwy else 4.2, 6.8 if under_fwy else 9.0, d)
			var w_end := 1.0 - smoothstep(812.0, 824.0, s)  # stop before Millennium Blvd carriageway
			var wt := w_lat * w_end
			if wt <= 0.0: continue
			var target := _interp_profile(s, ic_s, ic_h)
			var old: float = img.get_pixel(i, j).r
			img.set_pixel(i, j, Color(lerpf(old, target, wt), 0.0, 0.0))

# --- 3D Bridge Geometry Builders -----------------------------------------------------------------------

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (c - a).cross(b - a)
	st.set_normal(n.normalized() if n.length_squared() > 1e-10 else Vector3.UP)
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

static func _add_box_quads(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append(a); faces.append(b); faces.append(c)
	faces.append(a); faces.append(c); faces.append(d)

static func _commit_parts(root: Node3D, parts: Array) -> void:
	for part in parts:
		var st: SurfaceTool = part[0]
		var mesh: ArrayMesh = st.commit()
		if mesh.get_surface_count() == 0: continue
		var node := MeshInstance3D.new()
		node.name = part[1]
		node.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = part[3]
		mat.metallic = part[4]
		if part.size() > 5 and part[5]:
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = mat
		root.add_child(node)

# Smooth mitered horizontal side normals along a polyline so curved deck quads have zero gaps.
static func _miter_normals(pts: Array[Vector2]) -> Array[Vector2]:
	var n := pts.size()
	var out: Array[Vector2] = []
	for i in n:
		if i == 0:
			out.append(pts[0].direction_to(pts[1]).orthogonal())
		elif i == n - 1:
			out.append(pts[n - 2].direction_to(pts[n - 1]).orthogonal())
		else:
			var n0 := pts[i - 1].direction_to(pts[i]).orthogonal()
			var n1 := pts[i].direction_to(pts[i + 1]).orthogonal()
			var avg := (n0 + n1).normalized()
			var k := maxf(avg.dot(n0), 0.72)
			out.append(avg / k)
	return out

# Build the complete Verdae Pedestrian Bridge:
#   - 84 m north elevated concrete viaduct on 2-column concrete pier bents
#   - 27 m curved north MSE concrete retaining-wall approach
#   - 37 m Contech weathering-steel pony truss over Verdae Blvd (light concrete deck + stainless rub rail)
#   - 8.4 m south concrete abutment & stepped retaining wing walls
static func build_verdae(id: String, terrain) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var orig := Vector3(TRUSS_CENTER.x, 0.0, TRUSS_CENTER.y)
	root.position = orig
	var body := StaticBody3D.new()
	body.name = "VerdaeDeck"
	root.add_child(body)

	var slab_conc := SurfaceTool.new()
	var pier_conc := SurfaceTool.new()
	var mse_wall := SurfaceTool.new()
	var curb := SurfaceTool.new()
	var asphalt := SurfaceTool.new()
	var deck_conc := SurfaceTool.new()
	var paint_y := SurfaceTool.new()
	var corten := SurfaceTool.new()
	var corten_dark := SurfaceTool.new()
	var white_post := SurfaceTool.new()
	var stainless := SurfaceTool.new()
	var cable := SurfaceTool.new()
	for st in [slab_conc, pier_conc, mse_wall, curb, asphalt, deck_conc, paint_y, corten, corten_dark, white_post, stainless, cable]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var P: Array[Vector3] = []
	for i in VERDAE_PTS.size():
		P.append(Vector3(VERDAE_PTS[i].x, VERDAE_Y[i], VERDAE_PTS[i].y) - orig)
	var N := _miter_normals(VERDAE_PTS)

	# Continuous zero-gap riding surface collider across all 156 m (subdivided into <=11 m quads).
	var deck_faces := PackedVector3Array()
	var dash_carry := 0.0
	for i in VERDAE_PTS.size() - 1:
		var a := P[i]
		var b := P[i + 1]
		var na := Vector3(N[i].x, 0.0, N[i].y)
		var nb := Vector3(N[i + 1].x, 0.0, N[i + 1].y)
		var seg_len := VERDAE_PTS[i].distance_to(VERDAE_PTS[i + 1])
		var is_truss := i == 6
		var is_viaduct := i == 0
		var is_curve := i >= 1 and i <= 5
		var is_south_ab := i == 7

		# Subdivide long straight runs into ~10 m physics quads for rock-solid capsule floor snap.
		var sub := 8 if is_viaduct else (4 if is_truss else 1)
		var deck_st := deck_conc if is_truss else asphalt
		var deck_w := HW - 0.14 if is_truss else HW - 0.16
		var slab_t := 0.44 if is_truss else 0.50
		for k in sub:
			var t0 := float(k) / float(sub)
			var t1 := float(k + 1) / float(sub)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var n0 := na.lerp(nb, t0)
			var n1 := na.lerp(nb, t1)
			var l0 := p0 - n0 * HW
			var r0 := p0 + n0 * HW
			var l1 := p1 - n1 * HW
			var r1 := p1 + n1 * HW
			# Physics riding surface (exact mitered top plane).
			_add_box_quads(deck_faces, l0, r0, r1, l1)
			# Visual riding surface (concrete on Contech truss, asphalt on viaduct/curve/abutment).
			var dl0 := p0 - n0 * deck_w
			var dr0 := p0 + n0 * deck_w
			var dl1 := p1 - n1 * deck_w
			var dr1 := p1 + n1 * deck_w
			_quad(deck_st, dl0, dr0, dr1, dl1)
			# Concrete structural deck soffit and fascia sides (also solid underside collider for clearance raycasts).
			var bl0 := l0 - Vector3.UP * slab_t
			var br0 := r0 - Vector3.UP * slab_t
			var bl1 := l1 - Vector3.UP * slab_t
			var br1 := r1 - Vector3.UP * slab_t
			_add_box_quads(deck_faces, bl1, br1, br0, bl0)
			_quad(slab_conc, bl1, br1, br0, bl0)  # underside
			_quad(slab_conc, bl0, l0, l1, bl1)    # left fascia
			_quad(slab_conc, r0, br0, br1, r1)    # right fascia

		if not is_truss:
			# Raised light-concrete edge curbs along viaduct, curve, and south abutment (pure Beams._beam).
			for side: float in [-1.0, 1.0]:
				var ca := a + na * side * (HW - 0.11) + Vector3.UP * 0.10
				var cb := b + nb * side * (HW - 0.11) + Vector3.UP * 0.10
				Beams._beam(curb, body, ca, cb, 0.24, 0.22, false)

		# Yellow dashed centerline along the full 156 m bridge (matching Nov 2026 photos).
		var dir2 := (b - a)
		var dir_h := Vector3(dir2.x, 0.0, dir2.z).normalized()
		var side_h := Vector3(dir_h.z, 0.0, -dir_h.x)
		var pos_s := dash_carry
		while pos_s < seg_len:
			var d0 := maxf(pos_s, 0.0)
			var d1 := minf(pos_s + 2.4, seg_len)
			if d1 - d0 > 0.3:
				var q0 := a.lerp(b, d0 / seg_len) + Vector3.UP * 0.010
				var q1 := a.lerp(b, d1 / seg_len) + Vector3.UP * 0.010
				_quad(paint_y, q0 - side_h * 0.055, q0 + side_h * 0.055, q1 + side_h * 0.055, q1 - side_h * 0.055)
			pos_s += 7.5
		dash_carry = pos_s - seg_len

		# Solid guardrail collider along each segment on both sides.
		for side: float in [-1.0, 1.0]:
			var ga := a + na * side * (HW - 0.12)
			var gb := b + nb * side * (HW - 0.12)
			var run := gb - ga
			var guard := CollisionShape3D.new()
			guard.shape = BoxShape3D.new()
			guard.shape.size = Vector3(0.18, 1.45, run.length() + 0.16)
			var mid := (ga + gb) * 0.5 + Vector3.UP * 0.75
			guard.transform = Transform3D(Basis.looking_at(run.normalized(), Vector3.UP), mid)
			body.add_child(guard)

		# Non-truss railing: bright white vertical posts + stainless top rail + 5 horizontal cables.
		if not is_truss:
			var post_n := maxi(2, roundi(seg_len / 2.2))
			for side: float in [-1.0, 1.0]:
				var ra := a + na * side * (HW - 0.10)
				var rb := b + nb * side * (HW - 0.10)
				Beams._beam(stainless, body, ra + Vector3.UP * 1.38, rb + Vector3.UP * 1.38, 0.07, 0.07, false)
				for cy: float in [0.42, 0.61, 0.80, 0.99, 1.18]:
					Beams._beam(cable, body, ra + Vector3.UP * cy, rb + Vector3.UP * cy, 0.022, 0.022, false)
				for pk in post_n + 1:
					if i > 1 and pk == 0: continue
					var pt := ra.lerp(rb, float(pk) / float(post_n))
					Beams._beam(white_post, body, pt + Vector3.UP * 0.18, pt + Vector3.UP * 1.38, 0.075, 0.075, false)

		# Section-specific substructure:
		if is_viaduct:
			# 5 two-column concrete pier bents under the 84 m north viaduct (every 16.83 m).
			for pi in range(1, 6):
				var t := float(pi) / 5.0
				var c := a.lerp(b, t)
				var c_world := c + orig
				var foot: float = float(terrain.height(c_world.x, c_world.z)) - 1.2
				# Pier cap beam
				Beams._beam(pier_conc, body, c - na * (HW + 0.15) - Vector3.UP * 0.82,
					c + na * (HW + 0.15) - Vector3.UP * 0.82, 0.95, 0.68, false)
				# Two concrete columns down to footing
				for col_s: float in [-1.0, 1.0]:
					var col_p := c + na * col_s * (HW - 0.62)
					var col_w := col_p + orig
					var fy: float = minf(foot, float(terrain.height(col_w.x, col_w.z)) - 1.2)
					if fy < c.y - 1.10:
						Beams._beam(pier_conc, body, Vector3(col_p.x, fy, col_p.z),
							Vector3(col_p.x, c.y - 1.08, col_p.z), 0.62, 0.62)
			# Small north entrance abutment breast wall at A.
			var aw := a + orig
			var afy: float = float(terrain.height(aw.x, aw.z)) - 1.2
			Beams._beam(mse_wall, body, Vector3(a.x, (afy + a.y - 0.45) * 0.5, a.z) - na * HW,
				Vector3(a.x, (afy + a.y - 0.45) * 0.5, a.z) + na * HW, 1.4, maxf(0.8, a.y - 0.45 - afy), false)

		elif is_curve:
			# Solid curved MSE retaining-wall structure from deck underside down below terrain.
			var aw := a + orig
			var bw := b + orig
			var f_lo: float = minf(float(terrain.height(aw.x, aw.z)), float(terrain.height(bw.x, bw.z))) - 1.5
			var top_y := (a.y + b.y) * 0.5 - 0.42
			var wall_h := maxf(0.8, top_y - f_lo)
			var run_dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
			var wa := Vector3(a.x, f_lo + wall_h * 0.5, a.z) - run_dir * 0.25
			var wb := Vector3(b.x, f_lo + wall_h * 0.5, b.z) + run_dir * 0.25
			Beams._beam(mse_wall, body, wa, wb, HW * 2.0 + 0.16, wall_h, false)
			for side: float in [-1.0, 1.0]:
				var c0 := a + na * side * (HW + 0.08) - Vector3.UP * 0.28
				var c1 := b + nb * side * (HW + 0.08) - Vector3.UP * 0.28
				Beams._beam(curb, body, c0, c1, 0.26, 0.24, false)
			# Solid north abutment pier & bridge seat directly beneath C facing Verdae Blvd.
			if i == 5:
				var cw := b + orig
				var fc: float = float(terrain.height(cw.x, cw.z)) - 1.5
				var ab_top := b.y - 0.44
				var ab_h := maxf(1.2, ab_top - fc)
				var l_mid := b - nb * (HW + 0.28)
				var r_mid := b + nb * (HW + 0.28)
				Beams._beam(mse_wall, body, Vector3(l_mid.x, fc + ab_h * 0.5, l_mid.z),
					Vector3(r_mid.x, fc + ab_h * 0.5, r_mid.z), 1.85, ab_h, false)
				Beams._beam(curb, body, Vector3(l_mid.x, ab_top + 0.06, l_mid.z),
					Vector3(r_mid.x, ab_top + 0.06, r_mid.z), 2.15, 0.26, false)

		elif is_truss:
			# Contech weathering-steel Pratt pony truss (10 panels of 3.69 m, matching Nov 2026 photos).
			var panels := 10
			# Transverse underside floorbeams at every panel point (bottom at y - 0.50 m -> >=5.3 m clearance).
			for pk in panels + 1:
				var p_m := a.lerp(b, float(pk) / float(panels))
				var s_n := na.lerp(nb, float(pk) / float(panels))
				Beams._beam(corten_dark, body, p_m - s_n * (HW + 0.14) - Vector3.UP * 0.38,
					p_m + s_n * (HW + 0.14) - Vector3.UP * 0.38, 0.22, 0.24, false)
			for side: float in [-1.0, 1.0]:
				var ta := a + na * side * (HW + 0.04)
				var tb := b + nb * side * (HW + 0.04)
				# Bottom & top Corten box chords.
				Beams._beam(corten, body, ta - Vector3.UP * 0.18, tb - Vector3.UP * 0.18, 0.22, 0.24, false)
				Beams._beam(corten, body, ta + Vector3.UP * 2.28, tb + Vector3.UP * 2.28, 0.24, 0.24, false)
				# Verticals & Pratt diagonals sloping downward toward midspan.
				for pk in panels + 1:
					var p0 := ta.lerp(tb, float(pk) / float(panels))
					Beams._beam(corten, body, p0 - Vector3.UP * 0.18, p0 + Vector3.UP * 2.28, 0.20, 0.20, false)
					if pk < panels:
						var p1 := ta.lerp(tb, float(pk + 1) / float(panels))
						if pk < panels / 2:
							Beams._beam(corten, body, p0 + Vector3.UP * 2.22, p1 - Vector3.UP * 0.12, 0.15, 0.16, false)
						else:
							Beams._beam(corten, body, p0 - Vector3.UP * 0.12, p1 + Vector3.UP * 2.22, 0.15, 0.16, false)
				# Inner stainless-steel tubular top rub rail + dark cable posts & horizontal wire infill.
				var ia := a + na * side * (HW - 0.13)
				var ib := b + nb * side * (HW - 0.13)
				Beams._beam(stainless, body, ia + Vector3.UP * 1.12, ib + Vector3.UP * 1.12, 0.06, 0.06, false)
				for cy: float in [0.18, 0.32, 0.46, 0.60, 0.74, 0.88, 1.00]:
					Beams._beam(cable, body, ia + Vector3.UP * cy, ib + Vector3.UP * cy, 0.018, 0.018, false)
				for rk in panels * 2 + 1:
					var rp := ia.lerp(ib, float(rk) / float(panels * 2))
					Beams._beam(corten_dark, body, rp, rp + Vector3.UP * 1.12, 0.045, 0.045, false)

		elif is_south_ab:
			# Solid sculpted concrete south abutment under D + stepped concrete wing walls (matching gj_open_2.jpg).
			var dw := a + orig
			var ew := b + orig
			var fd: float = float(terrain.height(dw.x, dw.z)) - 1.5
			var fe: float = float(terrain.height(ew.x, ew.z)) - 1.5
			var f_lo := minf(fd, fe)
			var ab_top := a.y - 0.42
			var ab_h := maxf(1.2, ab_top - f_lo)
			# Solid abutment body spanning from D to E0 underneath the south concrete slab.
			Beams._beam(mse_wall, body,
				Vector3(a.x, f_lo + ab_h * 0.5, a.z),
				Vector3(b.x, f_lo + ab_h * 0.5, b.z), HW * 2.0 + 0.50, ab_h, false)
			# Front coping bridge seat under D facing Verdae Blvd.
			var fl_t := a - na * (HW + 0.38) - Vector3.UP * 0.36
			var fr_t := a + na * (HW + 0.38) - Vector3.UP * 0.36
			Beams._beam(curb, body, fl_t, fr_t, 0.85, 0.28, false)
			# Side coping ledges + stepped flared wing walls down into the south bank.
			for side: float in [-1.0, 1.0]:
				var w0 := a + na * side * (HW + 0.22) - Vector3.UP * 0.28
				var w1 := b + nb * side * (HW + 0.22) - Vector3.UP * 0.28
				Beams._beam(curb, body, w0, w1, 0.30, 0.24, false)
				var wing0 := a + na * side * (HW + 0.25)
				var wing1 := b + nb * side * (HW + 4.20)
				for wk in 4:
					var q0 := wing0.lerp(wing1, float(wk) / 4.0)
					var q1 := wing0.lerp(wing1, float(wk + 1) / 4.0)
					var top_y := lerpf(a.y - 0.35, fd + 2.2, (float(wk) + 0.5) / 4.0)
					var seg_h := maxf(0.6, top_y - fd)
					Beams._beam(mse_wall, body,
						Vector3(q0.x, fd + seg_h * 0.5, q0.z),
						Vector3(q1.x, fd + seg_h * 0.5, q1.z), 0.55, seg_h, false)
					Beams._beam(curb, body,
						Vector3(q0.x, top_y + 0.09, q0.z),
						Vector3(q1.x, top_y + 0.09, q1.z), 0.68, 0.18, false)

	var deck_cs := CollisionShape3D.new()
	var deck_shape := ConcavePolygonShape3D.new()
	deck_shape.set_faces(deck_faces)
	deck_cs.shape = deck_shape
	body.add_child(deck_cs)

	_commit_parts(root, [
		[slab_conc, "DeckSlab", Color("bdb8ac"), 0.90, 0.0, false],
		[pier_conc, "PierConcrete", Color("bdb8ac"), 0.90, 0.0, false],
		[mse_wall, "MSEWall", Color("b1aa9c"), 0.92, 0.0, false],
		[curb, "Curb", Color("d2cfc7"), 0.88, 0.0, false],
		[asphalt, "Asphalt", Color("4d4f52"), 0.90, 0.0, false],
		[deck_conc, "ConcreteDeck", Color("b9b4ab"), 0.88, 0.0, false],
		[paint_y, "PaintYellow", Color("ecb82b"), 0.85, 0.0, false],
		[corten, "CortenTruss", Color("723d22"), 0.78, 0.25, false],
		[corten_dark, "CortenDark", Color("4b2918"), 0.80, 0.28, false],
		[white_post, "WhitePosts", Color("eff1f3"), 0.68, 0.12, false],
		[stainless, "StainlessRail", Color("cfd5db"), 0.32, 0.72, false],
		[cable, "CableRails", Color("8a9299"), 0.45, 0.60, false],
	])
	return root

# Build the 32.8 m Laurel Creek Pedestrian Bridge (OSM 1178385846) over the wooded creek ravine.
static func build_laurel_creek(id: String, terrain, water_mat: Material = null) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var orig := Vector3(LAUREL_CENTER.x, 0.0, LAUREL_CENTER.y)
	root.position = orig
	var body := StaticBody3D.new()
	body.name = "LaurelCreekDeck"
	root.add_child(body)

	var deck_st := SurfaceTool.new()
	var slab_conc := SurfaceTool.new()
	var abut_conc := SurfaceTool.new()
	var corten := SurfaceTool.new()
	var corten_dark := SurfaceTool.new()
	var stainless := SurfaceTool.new()
	var cable := SurfaceTool.new()
	for st in [deck_st, slab_conc, abut_conc, corten, corten_dark, stainless, cable]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pa := Vector3(LAUREL_A.x, LAUREL_YA, LAUREL_A.y) - orig
	var pb := Vector3(LAUREL_B.x, LAUREL_YB, LAUREL_B.y) - orig
	var side_n := Vector3(LAUREL_AXIS.orthogonal().x, 0.0, LAUREL_AXIS.orthogonal().y)

	# Subdivided zero-gap deck riding collider + visual light-gray plank/concrete deck.
	var deck_faces := PackedVector3Array()
	var sub := 4
	for k in sub:
		var t0 := float(k) / float(sub)
		var t1 := float(k + 1) / float(sub)
		var p0 := pa.lerp(pb, t0)
		var p1 := pa.lerp(pb, t1)
		var l0 := p0 - side_n * LAUREL_HW
		var r0 := p0 + side_n * LAUREL_HW
		var l1 := p1 - side_n * LAUREL_HW
		var r1 := p1 + side_n * LAUREL_HW
		_add_box_quads(deck_faces, l0, r0, r1, l1)
		_quad(deck_st, l0, r0, r1, l1)
		var bl0 := l0 - Vector3.UP * 0.34
		var br0 := r0 - Vector3.UP * 0.34
		var bl1 := l1 - Vector3.UP * 0.34
		var br1 := r1 - Vector3.UP * 0.34
		_add_box_quads(deck_faces, bl1, br1, br0, bl0)
		_quad(slab_conc, bl1, br1, br0, bl0)
		_quad(slab_conc, bl0, l0, l1, bl1)
		_quad(slab_conc, r0, br0, br1, r1)

	var deck_cs := CollisionShape3D.new()
	var deck_shape := ConcavePolygonShape3D.new()
	deck_shape.set_faces(deck_faces)
	deck_cs.shape = deck_shape
	body.add_child(deck_cs)

	# 9-panel weathering-steel Contech pony truss + floorbeams + stainless inner rub rail.
	var panels := 9
	for pk in panels + 1:
		var pm := pa.lerp(pb, float(pk) / float(panels))
		Beams._beam(corten_dark, body, pm - side_n * (LAUREL_HW + 0.12) - Vector3.UP * 0.30,
			pm + side_n * (LAUREL_HW + 0.12) - Vector3.UP * 0.30, 0.18, 0.22, false)
	for side: float in [-1.0, 1.0]:
		var ga := pa + side_n * side * (LAUREL_HW - 0.10)
		var gb := pb + side_n * side * (LAUREL_HW - 0.10)
		var run := gb - ga
		var guard := CollisionShape3D.new()
		guard.shape = BoxShape3D.new()
		guard.shape.size = Vector3(0.18, 1.45, run.length() + 0.12)
		guard.transform = Transform3D(Basis.looking_at(run.normalized(), Vector3.UP), (ga + gb) * 0.5 + Vector3.UP * 0.75)
		body.add_child(guard)

		var ta := pa + side_n * side * (LAUREL_HW + 0.04)
		var tb := pb + side_n * side * (LAUREL_HW + 0.04)
		Beams._beam(corten, body, ta - Vector3.UP * 0.14, tb - Vector3.UP * 0.14, 0.20, 0.20, false)
		Beams._beam(corten, body, ta + Vector3.UP * 1.95, tb + Vector3.UP * 1.95, 0.20, 0.20, false)
		for pk in panels + 1:
			var p0 := ta.lerp(tb, float(pk) / float(panels))
			Beams._beam(corten, body, p0 - Vector3.UP * 0.14, p0 + Vector3.UP * 1.95, 0.16, 0.16, false)
			if pk < panels:
				var p1 := ta.lerp(tb, float(pk + 1) / float(panels))
				if pk < panels / 2:
					Beams._beam(corten, body, p0 + Vector3.UP * 1.90, p1 - Vector3.UP * 0.10, 0.13, 0.14, false)
				else:
					Beams._beam(corten, body, p0 - Vector3.UP * 0.10, p1 + Vector3.UP * 1.90, 0.13, 0.14, false)
		var ia := pa + side_n * side * (LAUREL_HW - 0.10)
		var ib := pb + side_n * side * (LAUREL_HW - 0.10)
		Beams._beam(stainless, body, ia + Vector3.UP * 1.08, ib + Vector3.UP * 1.08, 0.055, 0.055, false)
		for cy: float in [0.22, 0.42, 0.62, 0.82]:
			Beams._beam(cable, body, ia + Vector3.UP * cy, ib + Vector3.UP * cy, 0.018, 0.018, false)

	# Concrete bank abutments tucked under the truss bearings, anchored below ravine grade.
	var axis3 := Vector3(LAUREL_AXIS.x, 0.0, LAUREL_AXIS.y)
	for end_i in 2:
		var end_p: Vector3 = (pa + axis3 * 0.65) if end_i == 0 else (pb - axis3 * 0.65)
		var ew := end_p + orig
		var fy: float = minf(float(terrain.height(ew.x, ew.z)) - 2.2, end_p.y - 4.2)
		var h_ab := maxf(1.2, end_p.y - 0.34 - fy)
		Beams._beam(abut_conc, body,
			Vector3(end_p.x, fy + h_ab * 0.5, end_p.z) - side_n * (LAUREL_HW + 0.35),
			Vector3(end_p.x, fy + h_ab * 0.5, end_p.z) + side_n * (LAUREL_HW + 0.35), 1.4, h_ab, false)

	_commit_parts(root, [
		[deck_st, "LaurelDeck", Color("b8b3a8"), 0.88, 0.0, false],
		[slab_conc, "DeckSlab", Color("b6b0a3"), 0.90, 0.0, false],
		[abut_conc, "Abutments", Color("b6b0a3"), 0.90, 0.0, false],
		[corten, "CortenTruss", Color("723d22"), 0.78, 0.25, false],
		[corten_dark, "UnderIron", Color("4b2918"), 0.80, 0.28, false],
		[stainless, "StainlessRail", Color("cfd5db"), 0.32, 0.72, false],
		[cable, "CableRails", Color("8a9299"), 0.45, 0.60, false],
	])
	# Laurel Creek water strip flowing beneath the bridge (owned by the bridge node so it never shares _water_emit's SurfaceTool).
	if water_mat != null and not OS.has_feature("web"):
		var wst := SurfaceTool.new()
		wst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wpts: Array[Vector2] = [LAUREL_CREEK_PTS[0]]
		for i in LAUREL_CREEK_PTS.size() - 1:
			var seg_n := ceili(LAUREL_CREEK_PTS[i].distance_to(LAUREL_CREEK_PTS[i + 1]) / 1.8)
			for j in seg_n:
				wpts.append(LAUREL_CREEK_PTS[i].lerp(LAUREL_CREEK_PTS[i + 1], float(j + 1) / float(seg_n)))
		var wn := _miter_normals(wpts)
		var hw_c := 2.1
		var u_s := 0.0
		for i in wpts.size() - 1:
			var a2 := wpts[i]
			var b2 := wpts[i + 1]
			var u_next := u_s + a2.distance_to(b2)
			var al := a2 - wn[i] * hw_c
			var ar := a2 + wn[i] * hw_c
			var bl := b2 - wn[i + 1] * hw_c
			var br := b2 + wn[i + 1] * hw_c
			var ya: float = float(terrain.height(a2.x, a2.y)) + 0.14
			var yb: float = float(terrain.height(b2.x, b2.y)) + 0.14
			var v0 := Vector3(al.x, ya, al.y) - orig
			var v1 := Vector3(ar.x, ya, ar.y) - orig
			var v2 := Vector3(br.x, yb, br.y) - orig
			var v3 := Vector3(bl.x, yb, bl.y) - orig
			wst.set_normal(Vector3.UP)
			wst.set_uv(Vector2(u_s * 0.1, 0.0)); wst.add_vertex(v0)
			wst.set_uv(Vector2(u_s * 0.1, 1.0)); wst.add_vertex(v1)
			wst.set_uv(Vector2(u_next * 0.1, 1.0)); wst.add_vertex(v2)
			wst.set_uv(Vector2(u_s * 0.1, 0.0)); wst.add_vertex(v0)
			wst.set_uv(Vector2(u_next * 0.1, 1.0)); wst.add_vertex(v2)
			wst.set_uv(Vector2(u_next * 0.1, 0.0)); wst.add_vertex(v3)
			u_s = u_next
		var wmesh := MeshInstance3D.new()
		wmesh.name = "LaurelCreekWater"
		wmesh.mesh = wst.commit()
		wmesh.material_override = water_mat
		root.add_child(wmesh)
	return root
