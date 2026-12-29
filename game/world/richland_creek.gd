extends RefCounted
## Local Richland Creek channel, water surface, cobble-to-lawn banks, and planted
## riparian pockets through Cleveland Park beside Cleveland Park Drive (road[1840])
## and Swamp Rabbit Trail (trail[33]) at (1265, 3.6), flowing from the NE wooded
## draw through the north pool under both bridges into the Reedy River confluence.
## Survey alignment: SC RFA winter orthoimagery (zoom 20), summer aerial (zoom 19),
## OSM way 1005382838 (NHD Richland Creek), and county 4 m DEM.

const Grounds = preload("res://world/unity_grounds.gd")

const STONE_MESH = preload("res://world/market/river_stone.res")
const GRASS_MESH = preload("res://world/market/switchgrass.res")
const SHRUB_MESH = preload("res://world/market/winterberry.res")
const FERN_MESH = preload("res://world/market/fern_cluster.res")

const VIEW_WATER := 360.0
const VIEW_BANKS := 320.0
const VIEW_FLORA := 185.0
const SAMPLE_STEP := 1.35

# Control stations along Richland Creek from NE wooded draw to Reedy River confluence:
# [pos_xz, water_hw, bank_hw, water_y, bed_y, bar_bias]
# Looking downstream (NE -> SW), +left points ESE/east and -left points WNW/west.
# bar_bias < 0 widens the east (+left) cobble shoulder (real SC RFA point bar at z=10..26).
const STATIONS := [
	[Vector2(1342.0, -68.0), 0.90, 3.8, -20.98, -21.55,  0.00],  # 0  NE wooded draw (vanishes into trees)
	[Vector2(1335.5, -60.0), 1.65, 4.5, -21.04, -21.65,  0.00],  # 1
	[Vector2(1327.0, -50.0), 1.95, 4.8, -21.10, -21.72,  0.10],  # 2
	[Vector2(1317.5, -39.5), 2.05, 5.0, -21.16, -21.78, -0.10],  # 3
	[Vector2(1306.5, -29.5), 2.10, 5.1, -21.21, -21.84,  0.00],  # 4
	[Vector2(1294.5, -21.5), 2.20, 5.2, -21.26, -21.92,  0.15],  # 5  approaching north pool
	[Vector2(1282.5, -16.2), 2.55, 5.5, -21.30, -21.98,  0.20],  # 6
	[Vector2(1272.5, -13.6), 3.10, 5.9, -21.33, -22.05,  0.25],  # 7  north pool beside magnolia
	[Vector2(1268.2, -10.5), 2.65, 5.3, -21.36, -22.06,  0.10],  # 8  pool neck
	[Vector2(1266.8,  -5.8), 2.20, 4.5, -21.39, -22.08,  0.00],  # 9  north bridge throat
	[Vector2(1266.3,  -1.7), 2.10, 4.3, -21.42, -22.12,  0.00],  # 10 under Cleveland Park Dr (road[1840])
	[Vector2(1265.0,   3.6), 2.10, 4.4, -21.46, -22.16,  0.00],  # 11 under SRT bridge (trail[33])
	[Vector2(1263.5,   9.5), 2.05, 4.8, -21.52, -22.20, -0.35],  # 12 south exit + east cobble bar start
	[Vector2(1261.5,  17.0), 2.05, 5.2, -21.64, -22.30, -0.75],  # 13 east gravel/cobble point bar
	[Vector2(1259.2,  25.0), 2.10, 5.2, -21.84, -22.48, -0.45],  # 14 mid park reach
	[Vector2(1256.8,  33.5), 2.20, 5.2, -22.14, -22.78, -0.10],  # 15 riffle crest
	[Vector2(1253.5,  42.0), 2.30, 5.3, -22.86, -23.46,  0.00],  # 16 cobble riffle descent
	[Vector2(1249.5,  50.0), 2.60, 5.5, -23.66, -23.91,  0.00],  # 17 wooded backwater cove (meets DEM -23.91)
	[Vector2(1245.2,  58.0), 3.05, 5.8, -23.70, -23.91,  0.00],  # 18
	[Vector2(1241.0,  66.0), 3.55, 6.1, -23.73, -23.91,  0.00],  # 19
	[Vector2(1237.5,  74.2), 4.40, 6.4, -23.74, -23.91,  0.00],  # 20 Reedy River confluence (river[16])
]

# Fixed trails & roads flanking the corridor (stopped back from bridge abutments so
# the open channel under road[1840] and trail[33] carves cleanly without a dam).
const FIXED_PATHS := [
	# trail[32] west of creek
	[Vector2(1226.3, 55.9), Vector2(1233.3, 51.9)],
	[Vector2(1233.3, 51.9), Vector2(1238.8, 46.0)],
	[Vector2(1238.8, 46.0), Vector2(1242.0, 38.5)],
	[Vector2(1242.0, 38.5), Vector2(1251.3, 4.2)],
	[Vector2(1251.3, 4.2),  Vector2(1254.3, 2.1)],
	# trail[34] NW of creek
	[Vector2(1254.3, 2.1),   Vector2(1257.3, -15.4)],
	[Vector2(1257.3, -15.4), Vector2(1260.8, -22.5)],
	[Vector2(1260.8, -22.5), Vector2(1266.3, -28.0)],
	[Vector2(1266.3, -28.0), Vector2(1291.4, -45.2)],
	[Vector2(1291.4, -45.2), Vector2(1335.0, -76.0)],
	# trail[33] east of bridge
	[Vector2(1277.0, 7.6),  Vector2(1279.9, 10.2)],
	[Vector2(1279.9, 10.2), Vector2(1280.0, 13.3)],
	[Vector2(1280.0, 13.3), Vector2(1271.0, 36.9)],
	[Vector2(1271.0, 36.9), Vector2(1265.9, 51.4)],
	[Vector2(1265.9, 51.4), Vector2(1263.6, 65.8)],
	[Vector2(1263.6, 65.8), Vector2(1263.0, 88.7)],
	# road[1839] west of Cleveland Park Dr bridge (ends back from CPD_B; abutment shield protects footing)
	[Vector2(1245.4, -3.3), Vector2(1256.5, -3.7)],
	# road[3783] + road[304] east of Cleveland Park Dr bridge (starts back from CPD_A; abutment shield protects footing)
	[Vector2(1276.5,  0.0), Vector2(1279.1, 0.2)],
	[Vector2(1279.1, 0.2),  Vector2(1288.3, 0.2)],
	[Vector2(1288.3, 0.2),  Vector2(1300.8, -1.8)],
	[Vector2(1300.8, -1.8), Vector2(1317.5, -8.3)],
	[Vector2(1317.5, -8.3), Vector2(1324.7, -14.6)],
	# road[305] SE spur
	[Vector2(1279.1, 0.2),  Vector2(1288.2, 8.1)],
]

# Tight bridge abutment shields [center, inner_r, outer_r] protecting road/trail footings
# while keeping the central 4 m raster cells under both spans (x=1264..1268, z=-4..+4) open to bed_y.
const ABUTMENTS := [
	[Vector2(1260.0, -3.6), 1.3, 2.7],  # CPD_B west road footing (protects (1260,-4), opens (1264,-4))
	[Vector2(1272.6, -0.4), 1.5, 3.0],  # CPD_A east road footing (protects (1272,0), opens (1268,0))
	[Vector2(1257.6,  2.54), 1.6, 3.2], # RICH_A west trail abutment
	[Vector2(1271.4,  5.2), 1.6, 3.2],  # RICH_B east trail abutment
]

# Bridge overhead footprint [a, b, half_width, soffit_y] for deck clearance & planting cutout.
const BRIDGES := [
	[Vector2(1261.4, -3.0), Vector2(1272.6, -0.4), 3.3, -19.55],  # Cleveland Park Drive road[1840]
	[Vector2(1257.6,  2.54), Vector2(1271.0, 5.1), 2.35, -19.37], # SRT trail[33] bridge
]

const BOUNDS := Rect2(Vector2(1224.0, -78.0), Vector2(132.0, 162.0))


static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func _catmull_f(v0: float, v1: float, v2: float, v3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * v1)
		+ (-v0 + v2) * t
		+ (2.0 * v0 - 5.0 * v1 + 4.0 * v2 - v3) * t2
		+ (-v0 + 3.0 * v1 - 3.0 * v2 + v3) * t3
	)


static func _sample_path() -> Array[Dictionary]:
	var pts: Array[Dictionary] = []
	var n := STATIONS.size()
	var dist := 0.0
	for i in n - 1:
		var s0: Array = STATIONS[maxi(0, i - 1)]
		var s1: Array = STATIONS[i]
		var s2: Array = STATIONS[i + 1]
		var s3: Array = STATIONS[mini(n - 1, i + 2)]
		var seg_len := (s1[0] as Vector2).distance_to(s2[0] as Vector2)
		var steps := maxi(2, ceili(seg_len / SAMPLE_STEP))
		var start_k := 0 if i == 0 else 1
		for k in range(start_k, steps + 1):
			var t := float(k) / float(steps)
			var p := _catmull(s0[0], s1[0], s2[0], s3[0], t)
			if not pts.is_empty():
				dist += (pts[-1].pos as Vector2).distance_to(p)
			pts.append({
				"pos": p,
				"whw": maxf(0.55, _catmull_f(s0[1], s1[1], s2[1], s3[1], t)),
				"bhw": maxf(2.6, _catmull_f(s0[2], s1[2], s2[2], s3[2], t)),
				"wy": lerpf(float(s1[3]), float(s2[3]), t),
				"by": lerpf(float(s1[4]), float(s2[4]), t),
				"bias": _catmull_f(s0[5], s1[5], s2[5], s3[5], t),
				"s": dist,
				"dir": Vector2.ZERO,
				"left": Vector2.ZERO,
			})
	var total := maxf(dist, 0.001)
	for i in pts.size():
		var prev_p: Vector2 = pts[maxi(0, i - 1)].pos
		var next_p: Vector2 = pts[mini(pts.size() - 1, i + 1)].pos
		var d := (next_p - prev_p).normalized()
		pts[i].dir = d
		pts[i].left = Vector2(-d.y, d.x)
		pts[i].u = float(pts[i].s) / total
	return pts


static func _dist_fixed_path(p: Vector2) -> float:
	var best := INF
	for seg: Array in FIXED_PATHS:
		var q := Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])
		best = minf(best, p.distance_to(q))
	return best


static func _under_bridge_soffit(p: Vector2, pad := 0.0) -> float:
	var soffit := INF
	for br: Array in BRIDGES:
		var q := Geometry2D.get_closest_point_to_segment(p, br[0], br[1])
		if p.distance_to(q) <= float(br[2]) + pad:
			soffit = minf(soffit, float(br[3]))
	return soffit


static func _closest_sample(samples: Array[Dictionary], p: Vector2) -> Dictionary:
	var best_d2 := INF
	var best_idx := 0
	var best_t := 0.0
	var best_q := Vector2.ZERO
	for i in samples.size() - 1:
		var a: Vector2 = samples[i].pos
		var b: Vector2 = samples[i + 1].pos
		var ab := b - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(l2, 1e-6), 0.0, 1.0)
		var q := a + ab * t
		var d2 := p.distance_squared_to(q)
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
			best_t = t
			best_q = q
	var s0: Dictionary = samples[best_idx]
	var s1: Dictionary = samples[best_idx + 1]
	var dir := ((s0.dir as Vector2).lerp(s1.dir as Vector2, best_t)).normalized()
	var left := Vector2(-dir.y, dir.x)
	var lat := (p - best_q).dot(left)
	return {
		"dist": sqrt(best_d2),
		"lat": lat,
		"whw": lerpf(float(s0.whw), float(s1.whw), best_t),
		"bhw": lerpf(float(s0.bhw), float(s1.bhw), best_t),
		"wy": lerpf(float(s0.wy), float(s1.wy), best_t),
		"by": lerpf(float(s0.by), float(s1.by), best_t),
		"bias": lerpf(float(s0.bias), float(s1.bias), best_t),
		"u": lerpf(float(s0.u), float(s1.u), best_t),
		"s": lerpf(float(s0.s), float(s1.s), best_t),
	}


## Carve a smooth, monotonic Richland Creek bed in the 4 m terrain raster while
## strictly protecting flanking trails, roads, bridge abutments, and Reedy River bed.
static func grade(terrain: Node) -> void:
	var img: Image = terrain.get("img")
	if img == null:
		return
	var px: float = float(terrain.get("px"))
	var origin: Vector2 = terrain.get("origin")
	var samples := _sample_path()
	var lo := Vector2i(((BOUNDS.position - origin) / px).floor())
	var hi := Vector2i(((BOUNDS.end - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(0, lo.x), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var cur := img.get_pixel(i, j).r
			var y := cur
			# Preserve west road abutment corner seating from cleveland_crossings.gd
			if absf(p.x - 1260.0) < 0.5 and absf(p.y + 4.0) < 0.5:
				y = lerpf(cur, -18.87, 0.6)
				if y != cur:
					img.set_pixel(i, j, Color(y, 0.0, 0.0))
				continue
			var hit := _closest_sample(samples, p)
			var bhw: float = float(hit.bhw)
			var outer_reach := bhw + 2.2
			if float(hit.dist) > outer_reach:
				continue
			# Never disturb pixels supporting fixed trails or roads (keeps trail cross-slopes untouched).
			var path_w := smoothstep(5.4, 8.8, _dist_fixed_path(p))
			var abut_w := 1.0
			for ab: Array in ABUTMENTS:
				abut_w = minf(abut_w, smoothstep(float(ab[1]), float(ab[2]), p.distance_to(ab[0])))
			# Feather gently at NE draw tip and stop carving before Reedy River's -23.91 m bed.
			var end_w := smoothstep(0.0, 0.045, float(hit.u)) * (1.0 - smoothstep(0.86, 0.96, float(hit.u)))
			var mask := path_w * abut_w * end_w
			if mask <= 0.001:
				continue
			var lat_abs := absf(float(hit.lat) - float(hit.bias) * 0.45)
			# Carve flat bed slightly wider than water_hw so 4 m terrain diagonals never pinch water.
			var bed_hw: float = float(hit.whw) + 1.25
			var profile_t := smoothstep(bed_hw, outer_reach, lat_abs)
			var target_y := maxf(-23.91, lerpf(float(hit.by), cur, profile_t))
			y = minf(cur, lerpf(cur, target_y, mask))
			if y != cur:
				img.set_pixel(i, j, Color(y, 0.0, 0.0))


# The world uses this both for planting and to keep the river clear of
# fallen leaves. The broad bounds test is done before visiting this polyline.
static func channel(p: Vector2, margin: float) -> bool:
	for i in STATIONS.size() - 1:
		var a: Vector2 = STATIONS[i][0]
		var b: Vector2 = STATIONS[i + 1][0]
		var w := maxf(STATIONS[i][1], STATIONS[i + 1][1]) + margin
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < w * w:
			return true
	return false


## Shared sculpted bank surface elevation at offset `dk` from creek center so
## both CreekBanks mesh vertices and planted stones/flora seat on the exact same grade.
static func _bank_height(terrain: Node, st: Dictionary, side: float, dk: float, d_wl: float, d_crest: float, crest_h: float) -> float:
	var p: Vector2 = st.pos
	var out: Vector2 = (st.left as Vector2) * side
	var wy: float = float(st.wy)
	var q := p + out * dk
	var th := Grounds._display_height(terrain, q)
	var y: float
	if dk <= d_wl:
		var t_sub := clampf((d_wl - dk) / 0.65, 0.0, 1.0)
		y = lerpf(wy + 0.05, wy - 0.36, t_sub)
	elif dk <= d_crest:
		var frac := clampf((dk - d_wl) / maxf(d_crest - d_wl, 0.25), 0.0, 1.0)
		var smooth_slope := lerpf(wy + 0.05, maxf(crest_h, wy + 0.35) + 0.11, smoothstep(0.0, 1.0, frac))
		y = maxf(th + lerpf(0.14, 0.09, frac), smooth_slope)
	else:
		var t_out := clampf((dk - d_crest) / 1.8, 0.0, 1.0)
		y = th + lerpf(0.09, -0.05, t_out)
	var sof := _under_bridge_soffit(q, 0.4)
	if is_finite(sof):
		y = minf(y, sof - 0.28)
	if float(st.u) > 0.90 and dk >= d_wl:
		var fade := smoothstep(0.90, 1.0, float(st.u))
		y = lerpf(y, minf(y, wy - 0.06), fade)
	return y


## Sample graded terrain heights once during recipe setup so build() needs no
## terrain reference and stays pure/serializable inside the bridge recipe.
static func survey(terrain: Node) -> Dictionary:
	var samples := _sample_path()
	var water_rows: Array = []
	var bank_rows: Array = []
	for idx in samples.size():
		var st: Dictionary = samples[idx]
		var p: Vector2 = st.pos
		var left: Vector2 = st.left
		var whw: float = float(st.whw)
		var bhw: float = float(st.bhw)
		var wy: float = float(st.wy)
		var bias: float = float(st.bias)
		var u_along: float = float(st.s)
		# Water ribbon extends +0.85 m into the bank slopes so it tucks cleanly beneath
		# the sculpted cobble bank collar with zero gap or shoreline notch.
		var w_ext := whw + 0.85
		var pl := p + left * w_ext
		var pr := p - left * w_ext
		if float(st.u) < 0.02:
			var t_end := float(st.u) / 0.02
			wy = lerpf(Grounds._display_height(terrain, p) - 0.12, wy, t_end)
		water_rows.append([
			Vector3(pr.x, wy, pr.y),
			Vector3(p.x, wy, p.y),
			Vector3(pl.x, wy, pl.y),
			u_along,
		])
		# 6-strip cobble-to-moss-to-lawn bank collar per side.
		# Transition reaches 100% pure Terrain3D lawn (uv=0.0/1.0) BEFORE the outer skirt
		# tucks beneath Terrain3D, completely eliminating 4 m triangle sawtooth seams.
		var row_sides := []
		for side: float in [-1.0, 1.0]:
			var out: Vector2 = left * side
			var extra_bar: float = maxf(0.0, -bias * side) * 1.15
			var d_toe := maxf(0.15, whw - 0.65)
			var d_wl := whw + 0.05
			var d_low := lerpf(d_wl, bhw + extra_bar, 0.34)
			var d_up := lerpf(d_wl, bhw + extra_bar, 0.72)
			var d_crest := bhw + extra_bar
			var d_skirt := d_crest + 1.80
			var dists := [d_toe, d_wl, d_low, d_up, d_crest, d_skirt]
			var uvs := [0.50, 0.44, 0.28, 0.06, -0.18, -0.25] if side < 0.0 else [0.50, 0.56, 0.72, 0.94, 1.18, 1.25]
			var pts_side := []
			var crest_h := Grounds._display_height(terrain, p + out * d_crest)
			for k in dists.size():
				var dk: float = float(dists[k])
				var q := p + out * dk
				var d_path := _dist_fixed_path(q)
				if d_path < 2.8:
					dk = maxf(d_wl, dk - (2.8 - d_path))
					q = p + out * dk
				var yk := _bank_height(terrain, st, side, dk, d_wl, d_crest, crest_h)
				pts_side.append([Vector3(q.x, yk, q.y), float(uvs[k]), u_along])
			row_sides.append(pts_side)
		bank_rows.append(row_sides)

	var plants := _plan_plants(terrain, samples)
	return {
		"water": water_rows,
		"banks": bank_rows,
		"stones": plants.stones,
		"grass": plants.grass,
		"shrubs": plants.shrubs,
		"ferns": plants.ferns,
	}


static func _plan_plants(terrain: Node, samples: Array[Dictionary]) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 34845417
	var stones: Array[Transform3D] = []
	var grass: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []

	for idx in range(1, samples.size() - 2):
		var st: Dictionary = samples[idx]
		var p: Vector2 = st.pos
		var left: Vector2 = st.left
		var dir: Vector2 = st.dir
		var whw: float = float(st.whw)
		var bhw: float = float(st.bhw)
		var wy: float = float(st.wy)
		var bias: float = float(st.bias)
		var u: float = float(st.u)
		var near_bridge := _under_bridge_soffit(p, 2.5) < 999.0
		var in_bar := p.y >= 8.5 and p.y <= 28.0
		var in_riffle := p.y >= 33.0 and p.y <= 51.0
		var in_pool := p.y >= -20.0 and p.y <= -8.5
		var at_ne_end := u < 0.095

		for side: float in [-1.0, 1.0]:
			var out: Vector2 = left * side
			var slope_axis := Vector3(out.y, 0.0, -out.x)
			var extra_bar: float = maxf(0.0, -bias * side) * 1.15
			var d_wl := whw + 0.05
			var d_crest := bhw + extra_bar
			var crest_h := Grounds._display_height(terrain, p + out * d_crest)
			var wave := sin(float(st.s) * 0.21 + side * 1.35)
			var cluster := cos(float(st.s) * 0.46 - side * 2.1)

			# 1) Piedmont river boulders & cobbles seated flush on the sculpted cobble bank
			var stone_chance := 0.52
			if near_bridge: stone_chance = 0.88
			elif in_riffle: stone_chance = 0.78
			elif in_bar and side > 0.0: stone_chance = 0.82
			elif in_pool: stone_chance = 0.65
			if rng.randf() < stone_chance:
				var d_st := whw + rng.randf_range(-0.08, 1.15 + extra_bar * 0.65)
				var q := p + out * d_st + dir * rng.randf_range(-0.5, 0.5)
				if _dist_fixed_path(q) > 3.8:
					var y_st := _bank_height(terrain, st, side, d_st, d_wl, d_crest, crest_h) - 0.03
					var sof := _under_bridge_soffit(q, 0.5)
					if not is_finite(sof) or y_st + 0.65 < sof:
						var sc := rng.randf_range(0.56, 1.06 if (near_bridge or in_riffle or in_bar) else 0.92)
						var h_plus := _bank_height(terrain, st, side, d_st + 0.35, d_wl, d_crest, crest_h)
						var h_minus := _bank_height(terrain, st, side, maxf(d_wl - 0.2, d_st - 0.35), d_wl, d_crest, crest_h)
						var tilt := atan2(h_plus - h_minus, 0.7)
						var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.62, 0.82), sc))
						stones.append(Transform3D(b.rotated(slope_axis, -clampf(tilt, -0.42, 0.42)), Vector3(q.x, y_st, q.y)))
						# Companion cobble nestling beside larger rock
						if (near_bridge or in_bar or in_riffle or in_pool) and rng.randf() < 0.60:
							var d2 := clampf(d_st + rng.randf_range(-0.4, 0.55), whw - 0.1, d_crest - 0.3)
							var q2 := p + out * d2 + dir * rng.randf_range(-0.75, 0.75)
							if _dist_fixed_path(q2) > 3.8:
								var y2 := _bank_height(terrain, st, side, d2, d_wl, d_crest, crest_h) - 0.04
								var sc2 := rng.randf_range(0.42, 0.72)
								stones.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc2, sc2 * 0.72, sc2)), Vector3(q2.x, y2, q2.y)))

			# Keep vegetation completely out from beneath bridge decks & railing edges
			if _under_bridge_soffit(p, 2.7) < 999.0:
				continue

			# 2) Lush switchgrass pockets seated flush on the cobble-to-lawn shoulder
			var grass_ok := (wave > -0.45 or at_ne_end or in_pool) and u < 0.94
			if grass_ok and rng.randf() < (0.90 if at_ne_end else 0.74):
				var clumps := 2 if (wave > 0.15 or at_ne_end or in_pool) else 1
				for ci in clumps:
					var d_g := lerpf(whw + 0.45, d_crest - 0.15, rng.randf_range(0.14, 0.78))
					var q := p + out * d_g + dir * rng.randf_range(-0.6, 0.6)
					if _dist_fixed_path(q) > 4.0 and _under_bridge_soffit(q, 2.3) > 999.0:
						var yg := _bank_height(terrain, st, side, d_g, d_wl, d_crest, crest_h)
						if yg > wy + 0.06:
							var sc := rng.randf_range(0.86, 1.32)
							grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(q.x, yg, q.y)))

			# 3) Cozy winterberry shrub pockets framing banks (open sightline right by trail bridge)
			var open_bridge_view := p.y > 4.0 and p.y < 11.5
			var shrub_pocket := at_ne_end or (wave > 0.05 and cluster > -0.45 and not open_bridge_view and u < 0.90)
			if shrub_pocket and rng.randf() < (0.85 if at_ne_end else 0.56):
				var d_sh := lerpf(whw + 0.85, d_crest + 0.15, rng.randf_range(0.28, 0.88))
				var q := p + out * d_sh + dir * rng.randf_range(-0.55, 0.55)
				if _dist_fixed_path(q) > 4.5 and _under_bridge_soffit(q, 3.2) > 999.0:
					var ysh := _bank_height(terrain, st, side, d_sh, d_wl, d_crest, crest_h)
					if ysh > wy + 0.10:
						var sc := rng.randf_range(0.76, 1.15) if not at_ne_end else rng.randf_range(0.95, 1.30)
						shrubs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(q.x, ysh, q.y)))

			# 4) Creekside ferns tucked beside stones and shrubs along the banks
			var shady := at_ne_end or in_pool or p.y > 14.0 or p.y < -12.0
			if shady and u < 0.93 and rng.randf() < 0.58:
				var d_f := lerpf(whw + 0.45, d_crest - 0.2, rng.randf_range(0.16, 0.68))
				var q := p + out * d_f + dir * rng.randf_range(-0.55, 0.55)
				if _dist_fixed_path(q) > 4.2 and _under_bridge_soffit(q, 2.5) > 999.0:
					var yf := _bank_height(terrain, st, side, d_f, d_wl, d_crest, crest_h)
					if yf > wy + 0.08:
						var sc := rng.randf_range(0.92, 1.42)
						ferns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(q.x, yf, q.y)))

	# Natural low shrub/grass/boulder screen at the NE wooded draw bend so upstream end disappears cleanly
	var tip_p: Vector2 = samples[0].pos
	var tip_dir: Vector2 = samples[0].dir
	var tip_left: Vector2 = samples[0].left
	for k in 8:
		var off_l := lerpf(-3.0, 3.0, float(k) / 7.0)
		var q := tip_p - tip_dir * rng.randf_range(0.0, 2.6) + tip_left * off_l
		if _dist_fixed_path(q) > 4.4:
			var yq := Grounds._display_height(terrain, q)
			var sc := rng.randf_range(0.96, 1.32)
			shrubs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(q.x, yq + 0.02, q.y)))
			var qg := q + tip_dir * rng.randf_range(0.7, 1.8)
			var yg := Grounds._display_height(terrain, qg)
			grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.92, 1.28)), Vector3(qg.x, yg + 0.02, qg.y)))

	return {"stones": stones, "grass": grass, "shrubs": shrubs, "ferns": ferns}


static func _make_multimesh(label: String, mesh: Mesh, xfs: Array) -> MultiMeshInstance3D:
	if mesh == null or xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.visibility_range_end = VIEW_FLORA
	mmi.visibility_range_end_margin = 20.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


static func build(data: Dictionary, water: Material, bank: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "RichlandCreek"
	if data.is_empty():
		return root

	# 1) Flowing water ribbon (2 quads across per station for curved cross-flow UVs)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_rows: Array = data.get("water", [])
	for i in water_rows.size() - 1:
		var r0: Array = water_rows[i]
		var r1: Array = water_rows[i + 1]
		var u0: float = float(r0[3]) * 0.14
		var u1: float = float(r1[3]) * 0.14
		for col in 2:
			var a: Vector3 = r0[col]
			var b: Vector3 = r0[col + 1]
			var c: Vector3 = r1[col]
			var d: Vector3 = r1[col + 1]
			var v0 := float(col) * 0.5
			var v1 := float(col + 1) * 0.5
			wst.set_normal(Vector3.UP)
			wst.set_uv(Vector2(u0, v0)); wst.add_vertex(a)
			wst.set_uv(Vector2(u1, v1)); wst.add_vertex(d)
			wst.set_uv(Vector2(u1, v0)); wst.add_vertex(c)
			wst.set_uv(Vector2(u0, v0)); wst.add_vertex(a)
			wst.set_uv(Vector2(u0, v1)); wst.add_vertex(b)
			wst.set_uv(Vector2(u1, v1)); wst.add_vertex(d)
	var water_mi := MeshInstance3D.new()
	water_mi.name = "CreekWater"
	water_mi.mesh = wst.commit()
	water_mi.material_override = water
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_mi.visibility_range_end = VIEW_WATER
	root.add_child(water_mi)

	# 2) Sculpted cobble-to-moss-to-lawn bank ribbons on both sides
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bank_rows: Array = data.get("banks", [])
	for i in bank_rows.size() - 1:
		var row0: Array = bank_rows[i]
		var row1: Array = bank_rows[i + 1]
		for side_i in 2:
			var s0: Array = row0[side_i]
			var s1: Array = row1[side_i]
			for k in s0.size() - 1:
				var p00: Vector3 = s0[k][0]
				var p01: Vector3 = s0[k + 1][0]
				var p10: Vector3 = s1[k][0]
				var p11: Vector3 = s1[k + 1][0]
				var u00 := Vector2(float(s0[k][2]) * 0.2, float(s0[k][1]))
				var u01 := Vector2(float(s0[k + 1][2]) * 0.2, float(s0[k + 1][1]))
				var u10 := Vector2(float(s1[k][2]) * 0.2, float(s1[k][1]))
				var u11 := Vector2(float(s1[k + 1][2]) * 0.2, float(s1[k + 1][1]))
				if side_i == 0:
					bst.set_uv(u00); bst.add_vertex(p00)
					bst.set_uv(u10); bst.add_vertex(p10)
					bst.set_uv(u11); bst.add_vertex(p11)
					bst.set_uv(u00); bst.add_vertex(p00)
					bst.set_uv(u11); bst.add_vertex(p11)
					bst.set_uv(u01); bst.add_vertex(p01)
				else:
					bst.set_uv(u00); bst.add_vertex(p00)
					bst.set_uv(u11); bst.add_vertex(p11)
					bst.set_uv(u10); bst.add_vertex(p10)
					bst.set_uv(u00); bst.add_vertex(p00)
					bst.set_uv(u01); bst.add_vertex(p01)
					bst.set_uv(u11); bst.add_vertex(p11)
	bst.generate_normals()
	var bank_mi := MeshInstance3D.new()
	bank_mi.name = "CreekBanks"
	bank_mi.mesh = bst.commit()
	bank_mi.material_override = bank
	bank_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank_mi.visibility_range_end = VIEW_BANKS
	root.add_child(bank_mi)

	# 3) Planted native riparian boulders, switchgrass, winterberry, and ferns
	for entry in [
		["BankStones", STONE_MESH, data.get("stones", [])],
		["BankSwitchgrass", GRASS_MESH, data.get("grass", [])],
		["BankWinterberry", SHRUB_MESH, data.get("shrubs", [])],
		["BankFerns", FERN_MESH, data.get("ferns", [])],
	]:
		var mmi := _make_multimesh(entry[0], entry[1], entry[2])
		if mmi != null:
			root.add_child(mmi)

	return root
