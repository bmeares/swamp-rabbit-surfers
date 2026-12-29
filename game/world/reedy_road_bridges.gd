extends RefCounted
## Reedy River road bridges missing bridge tags in the OSM city snapshot, plus
## the adjacent Swamp Rabbit Trail creek footbridge at West Blue Ridge Drive.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophotos:
##   westfield_river_2026.jpg, w_blue_ridge_river_2026.jpg, sulphur_springs_river_2026.jpg
## - OSM ways 12434853 (Westfield St), 58666665 (West Blue Ridge Dr),
##   763061241 (Sulphur Springs Rd), and 58666697 (SRT Green Line creek bridge)
##
## Splits the three river spans in deck_clean.gd (preserving all existing road
## indices by keeping the first piece in place and appending the rest), opens
## the dammed Reedy River channels cleanly in terrain.gd, and installs matching
## bridge decks, parapets, raised walks, approach collision aprons, and the
## West Blue Ridge SRT tributary footbridge railings.

const NO_PROFILE := {}

# 1. Westfield Street over the Reedy River (immediately north of SRT / The Commons)
const WESTFIELD_A := Vector2(-524.1, -332.7)
const WESTFIELD_B := Vector2(-511.5, -358.5)
const WESTFIELD_YA := 5.18
const WESTFIELD_YB := 5.38

# 2. West Blue Ridge Drive (US 25 Bus) over the Reedy River
const WBR_A := Vector2(-2519.7, -3502.5)
const WBR_B := Vector2(-2515.6, -3543.6)
const WBR_Y := [11.15, 10.65, 10.25]

# 3. Sulphur Springs Road over the Reedy River (west of the SRT crossing)
const SULPHUR_A := Vector2(-3631.0, -5364.4)
const SULPHUR_B := Vector2(-3668.0, -5362.4)
const SULPHUR_YA := 12.55
const SULPHUR_YB := 12.40

# 4. Swamp Rabbit Trail Green Line creek footbridge (OSM way 58666697)
# Immediately SE of the West Blue Ridge Drive crosswalk on trail[70]
const WBR_SRT_A := Vector2(-2479.3, -3610.2)
const WBR_SRT_B := Vector2(-2467.2, -3598.9)
const WBR_CREEK := [
	Vector2(-2458.0, -3628.0), Vector2(-2467.5, -3614.0),
	Vector2(-2473.2, -3604.5), Vector2(-2481.5, -3591.0),
	Vector2(-2492.0, -3573.0),
]

const APRON := 1.4
const STEEL := Color("8b5a42")
const CAP := Color("a46b4c")
const BASE := Color("5f4338")
const STONE := Color("b8ab9a")


static func butt_ends() -> Array[Vector2]:
	return [WESTFIELD_A, WESTFIELD_B, WBR_A, WBR_B, SULPHUR_A, SULPHUR_B]


static func near_street(p: Vector2) -> bool:
	return p.distance_squared_to(Vector2(-517.8, -345.6)) < 26.0 * 26.0 \
		or p.distance_squared_to(Vector2(-2517.6, -3523.0)) < 32.0 * 32.0 \
		or p.distance_squared_to(Vector2(-3649.5, -5363.4)) < 30.0 * 30.0


static func river_street(p: Vector2) -> float:
	if not near_street(p):
		return INF
	var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, WESTFIELD_A, WESTFIELD_B))
	d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, WBR_A, WBR_B)))
	d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, SULPHUR_A, SULPHUR_B)))
	return d


static func _pt_near(raw: Array, p: Vector2, eps := 0.25) -> bool:
	return Vector2(float(raw[0]), float(raw[1])).distance_squared_to(p) <= eps * eps


## Idempotent road-span splitter invoked from deck_clean.clean(w).
## Keeps the first piece at its original road index and appends the bridge span
## and trailing approach at the end of w.roads so no earlier road index shifts.
static func split_roads(w: Dictionary) -> void:
	var roads: Array = w.get("roads", [])
	var n0 := roads.size()
	for i in n0:
		var r: Dictionary = roads[i]
		var nm: String = str(r.get("name", ""))
		var pts: Array = r.get("pts", [])
		if pts.size() < 3:
			continue
		if nm == "Westfield Street":
			var ia := -1
			var ib := -1
			for k in pts.size():
				if _pt_near(pts[k], WESTFIELD_A): ia = k
				elif _pt_near(pts[k], WESTFIELD_B): ib = k
			if ia > 0 and ib == ia + 1 and ib < pts.size() - 1:
				var pre := pts.slice(0, ia + 1)
				var span := [[WESTFIELD_A.x, WESTFIELD_A.y], [WESTFIELD_B.x, WESTFIELD_B.y]]
				var post := pts.slice(ib)
				r.pts = pre
				var r_span: Dictionary = r.duplicate(true)
				r_span.pts = span
				var r_post: Dictionary = r.duplicate(true)
				r_post.pts = post
				roads.append(r_span)
				roads.append(r_post)
		elif nm == "West Blue Ridge Drive":
			var ia := -1
			var ib := -1
			for k in pts.size():
				if _pt_near(pts[k], WBR_A): ia = k
				elif _pt_near(pts[k], WBR_B): ib = k
			if ia > 0 and ib == ia + 1:
				var pre := pts.slice(0, ia + 1)
				var span := [[WBR_A.x, WBR_A.y], [WBR_B.x, WBR_B.y]]
				r.pts = pre
				var r_span: Dictionary = r.duplicate(true)
				r_span.pts = span
				roads.append(r_span)
				if ib < pts.size() - 1:
					var r_post: Dictionary = r.duplicate(true)
					r_post.pts = pts.slice(ib)
					roads.append(r_post)
		elif nm == "Sulphur Springs Road":
			# Original pts[9]=[-3585.5,-5367.3], pts[10]=[-3637.1,-5364.0],
			# pts[11]=[-3651.6,-5363.4], pts[12]=[-3656.8,-5363.1], pts[13]=[-3849.2,-5351.4].
			var i10 := -1
			var i12 := -1
			for k in pts.size():
				if _pt_near(pts[k], Vector2(-3637.1, -5364.0)): i10 = k
				elif _pt_near(pts[k], Vector2(-3656.8, -5363.1)): i12 = k
			if i10 >= 1 and i12 == i10 + 2 and i12 < pts.size() - 1:
				var pre := pts.slice(0, i10)
				pre.append([SULPHUR_A.x, SULPHUR_A.y])
				var span := [[SULPHUR_A.x, SULPHUR_A.y], [SULPHUR_B.x, SULPHUR_B.y]]
				var post := [[SULPHUR_B.x, SULPHUR_B.y]]
				post.append_array(pts.slice(i12 + 1))
				r.pts = pre
				var r_span: Dictionary = r.duplicate(true)
				r_span.pts = span
				var r_post: Dictionary = r.duplicate(true)
				r_post.pts = post
				roads.append(r_span)
				roads.append(r_post)
	_trim_sidewalks(w)


## Clips draped county sidewalk ribbons where they cross the open river span
## of our three bridges so no concrete stubs dip down the carved riverbanks.
## Pedestrians cross cleanly on each bridge's own raised concrete sidewalks.
static func _trim_sidewalks(w: Dictionary) -> void:
	var sw: Array = w.get("sidewalks", [])
	if sw.is_empty():
		return
	var spans := [
		[WESTFIELD_A, WESTFIELD_B, 10.5],
		[WBR_A, WBR_B, 12.5],
		[SULPHUR_A, SULPHUR_B, 11.0],
	]
	var n0 := sw.size()
	for i in n0:
		var line: Array = sw[i]
		if line.size() < 2:
			continue
		var any_cut := false
		var pieces := [line]
		for sp: Array in spans:
			var a: Vector2 = sp[0]
			var b: Vector2 = sp[1]
			var lat_lim: float = sp[2]
			var length := a.distance_to(b)
			var axis := (b - a) / maxf(length, 0.001)
			var mid := (a + b) * 0.5
			var next_pieces := []
			for pc: Array in pieces:
				# Fast bbox/radius reject
				var near := false
				for raw in pc:
					if Vector2(float(raw[0]), float(raw[1])).distance_squared_to(mid) < (length + 28.0) * (length + 28.0):
						near = true
						break
				if not near:
					next_pieces.append(pc)
					continue
				var cur := []
				for k in pc.size() - 1:
					var p0 := Vector2(float(pc[k][0]), float(pc[k][1]))
					var p1 := Vector2(float(pc[k + 1][0]), float(pc[k + 1][1]))
					var pm := (p0 + p1) * 0.5
					var u0 := (p0 - a).dot(axis)
					var u1 := (p1 - a).dot(axis)
					var um := (pm - a).dot(axis)
					var lm := absf((pm - a).cross(axis))
					var in_span := lm < lat_lim and ((um > 0.5 and um < length - 0.5) or (minf(u0, u1) < length - 1.0 and maxf(u0, u1) > 1.0 and lm < lat_lim))
					if in_span:
						any_cut = true
						# Keep the portion outside [0..length] on each dry bank
						if u0 < 0.0 and u1 > 0.0:
							var t := (0.0 - u0) / maxf(u1 - u0, 1e-4)
							var cut := p0.lerp(p1, t)
							if cur.is_empty(): cur.append(pc[k])
							cur.append([cut.x, cut.y])
							if cur.size() >= 2: next_pieces.append(cur)
							cur = []
						elif u0 > length and u1 < length:
							var t := (length - u0) / (u1 - u0)
							var cut := p0.lerp(p1, t)
							if cur.is_empty(): cur.append(pc[k])
							cur.append([cut.x, cut.y])
							if cur.size() >= 2: next_pieces.append(cur)
							cur = []
						else:
							if cur.size() >= 2: next_pieces.append(cur)
							cur = []
						if u1 < 0.0 and u0 > 0.0:
							var t2 := (0.0 - u0) / (u1 - u0)
							var cut2 := p0.lerp(p1, t2)
							cur = [[cut2.x, cut2.y], pc[k + 1]]
						elif u1 > length and u0 < length:
							var t2 := (length - u0) / (u1 - u0)
							var cut2 := p0.lerp(p1, t2)
							cur = [[cut2.x, cut2.y], pc[k + 1]]
					else:
						if cur.is_empty(): cur.append(pc[k])
						cur.append(pc[k + 1])
				if cur.size() >= 2:
					next_pieces.append(cur)
			pieces = next_pieces
		if any_cut:
			if pieces.is_empty():
				sw[i] = []
			else:
				sw[i] = pieces[0]
				for m in range(1, pieces.size()):
					sw.append(pieces[m])
	for i in range(sw.size() - 1, -1, -1):
		if sw[i].is_empty():
			sw.remove_at(i)


static func _match_pair(pts: PackedVector2Array, a: Vector2, b: Vector2) -> int:
	if pts.size() != 2:
		return 0
	if pts[0].distance_squared_to(a) < 0.09 and pts[1].distance_squared_to(b) < 0.09:
		return 1
	if pts[0].distance_squared_to(b) < 0.09 and pts[1].distance_squared_to(a) < 0.09:
		return -1
	return 0


static func _bank_bents(a: Vector2, b: Vector2, hw: float, y_vals: Array, stations: Array, foot_y: float) -> Array:
	var length := a.distance_to(b)
	var axis := (b - a) / maxf(length, 0.001)
	var side := Vector2(axis.y, -axis.x)
	var out := []
	for s_val in stations:
		var s := float(s_val)
		var t := clampf(s / maxf(length, 0.001), 0.0, 1.0)
		var p := a + axis * s
		var top: float = lerpf(float(y_vals[0]), float(y_vals[-1]), t)
		var cols := []
		for mult: float in [-0.65, 0.65]:
			var q := p + side * (hw * mult)
			cols.append([q.x, q.y, foot_y])
		out.append({"cols": cols, "dir": [axis.x, axis.y], "top": top})
	return out


## Returns the bridge profile dict for world_builder._road_net(), or empty.
static func road_profile(street: String, pts: PackedVector2Array) -> Dictionary:
	if pts.size() != 2:
		return NO_PROFILE
	if street == "Westfield Street":
		var dir := _match_pair(pts, WESTFIELD_A, WESTFIELD_B)
		if dir != 0:
			var ys := [WESTFIELD_YA, WESTFIELD_YB] if dir > 0 else [WESTFIELD_YB, WESTFIELD_YA]
			return {
				"hw": 3.2,
				"walk_m": 2.4,
				"thick": 0.65,
				"y": ys,
				"way": 165885989, # concrete TEE girders + aged concrete parapets
				"piers": [],
			}
	elif street == "West Blue Ridge Drive":
		var dir := _match_pair(pts, WBR_A, WBR_B)
		if dir != 0:
			var ys: Array = WBR_Y.duplicate()
			if dir < 0: ys.reverse()
			return {
				"hw": 4.5,
				"walk_m": 1.6,
				"thick": 0.85,
				"y": ys,
				"way": 359172255, # concrete TEE girders + modern parapets
				"piers": _bank_bents(pts[0], pts[1], 4.5, ys, [9.5, 31.8], 5.6),
			}
	elif street == "Sulphur Springs Road":
		var dir := _match_pair(pts, SULPHUR_A, SULPHUR_B)
		if dir != 0:
			var ys := [SULPHUR_YA, SULPHUR_YB] if dir > 0 else [SULPHUR_YB, SULPHUR_YA]
			return {
				"hw": 4.5,
				"walk_m": 1.8,
				"thick": 0.80,
				"y": ys,
				"way": 359172255,
				"piers": _bank_bents(pts[0], pts[1], 4.5, ys, [8.5, 28.5], 6.8),
			}
	return NO_PROFILE


static func support_approaches(world, pts: PackedVector2Array, profile: Dictionary) -> void:
	var heading := pts[0].direction_to(pts[-1])
	var basis := Basis.looking_at(Vector3(heading.x, 0.0, heading.y), Vector3.UP)
	var half_w := float(profile.hw) + float(profile.get("walk_m", 0.0))
	for i in 2:
		var end_pt: Vector2 = pts[0] if i == 0 else pts[-1]
		var center := end_pt + heading * APRON * (-0.5 if i == 0 else 0.5)
		var slab := BoxShape3D.new()
		slab.size = Vector3(half_w * 2.0, 0.24, APRON + 0.08)
		var y_end: float = float(profile.y[0]) if i == 0 else float(profile.y[-1])
		var top: float = y_end + float(world.Y.roads) - 0.015
		world._collide(slab, Transform3D(basis, Vector3(center.x, top - 0.12, center.y)))


## Opens the three Reedy River earth dams cleanly underneath the new road spans
## while grading each bridge's dry approaches smoothly into the abutment ends.
static func grade(terrain: Node) -> void:
	var img: Image = terrain.get("img")
	if img == null:
		return
	var px: float = float(terrain.get("px"))
	var origin: Vector2 = terrain.get("origin")

	# 1. Westfield Street over Reedy River (river flows east-west along z ≈ -345.5)
	_grade_crossing(
		img, px, origin,
		WESTFIELD_A, WESTFIELD_B, WESTFIELD_YA, WESTFIELD_YB,
		5.8, # bridge half-width including walks
		Vector2(-551.4, -345.0), Vector2(-490.0, -343.6), # open river centerline
		1.50, 6.2, 10.5, # bed_y, flat channel half-width, bank crest
		12.0, 14.0, # approach blend distances (keeps SRT at -533,-316 untouched!)
		Vector2(-533.3, -315.9), 5.5 # protect SRT crosswalk
	)

	# 2. West Blue Ridge Drive over Reedy River (river flows NW->SE across road)
	_grade_crossing(
		img, px, origin,
		WBR_A, WBR_B, float(WBR_Y[0]), float(WBR_Y[-1]),
		6.3,
		Vector2(-2548.0, -3554.0), Vector2(-2492.0, -3496.0),
		6.38, 8.0, 13.5,
		22.0, 28.0,
		Vector2(-2502.5, -3630.0), 8.0 # protect SRT crosswalk well to the north
	)

	# 3. Sulphur Springs Road over Reedy River (river flows S->N across road)
	_grade_crossing(
		img, px, origin,
		SULPHUR_A, SULPHUR_B, SULPHUR_YA, SULPHUR_YB,
		6.5,
		Vector2(-3652.0, -5402.0), Vector2(-3638.0, -5326.0),
		7.59, 7.5, 13.0,
		26.0, 32.0,
		Vector2(-3584.0, -5367.4), 8.0 # protect SRT crosswalk to the east
	)


static func _grade_crossing(
	img: Image, px: float, origin: Vector2,
	a: Vector2, b: Vector2, ya: float, yb: float,
	deck_hw: float,
	rv_a: Vector2, rv_b: Vector2,
	bed_y: float, bed_hw: float, crest_hw: float,
	app_a: float, app_b: float,
	keep_pt: Vector2, keep_r: float
) -> void:
	var length := a.distance_to(b)
	var axis := (b - a) / maxf(length, 0.001)
	var rv_len := rv_a.distance_to(rv_b)
	var rv_dir := (rv_b - rv_a) / maxf(rv_len, 0.001)

	var bounds := Rect2(a, Vector2.ZERO).expand(b).expand(rv_a).expand(rv_b).grow(maxf(app_a, app_b) + 14.0)
	var lo := Vector2i(((bounds.position - origin) / px).floor())
	var hi := Vector2i(((bounds.end - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(0, lo.x), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var old := img.get_pixel(i, j).r
			var y := old
			var u := (p - a).dot(axis)
			var lateral := absf((p - a).cross(axis))
			var keep_w := smoothstep(keep_r, keep_r + 4.5, p.distance_to(keep_pt))

			# Smooth road approaches onto both dry bridge abutments (u <= 0 and u >= length)
			if lateral < deck_hw + 9.0:
				var w_lat := 1.0 - smoothstep(deck_hw + 1.5, deck_hw + 8.5, lateral)
				if u <= 2.5 and u >= -app_a:
					# Smoothly ramp from bridge abutment A outward into natural road height
					var out_d := maxf(0.0, -u)
					var w_app := smoothstep(-3.0, 0.5, out_d) * (1.0 - smoothstep(app_a * 0.45, app_a, out_d))
					# Also lock abutment collar (|u| <= 3.0) to exact abutment height ya
					var w_col := (1.0 - smoothstep(1.5, 4.0, absf(u)))
					var w_tot := maxf(w_app, w_col) * w_lat * keep_w
					y = lerpf(y, ya, w_tot)
				elif u >= length - 2.5 and u <= length + app_b:
					var out_d := maxf(0.0, u - length)
					var w_app := smoothstep(-3.0, 0.5, out_d) * (1.0 - smoothstep(app_b * 0.45, app_b, out_d))
					var w_col := (1.0 - smoothstep(1.5, 4.0, absf(u - length)))
					var w_tot := maxf(w_app, w_col) * w_lat * keep_w
					y = lerpf(y, yb, w_tot)

			# Carve open Reedy River channel between the two bridge abutments
			var rv_u := (p - rv_a).dot(rv_dir)
			var rv_lat := absf((p - rv_a).cross(rv_dir))
			if rv_u > -8.0 and rv_u < rv_len + 8.0 and rv_lat < crest_hw:
				var along_w := smoothstep(-8.0, 6.0, rv_u) * (1.0 - smoothstep(rv_len - 6.0, rv_len + 8.0, rv_u))
				# Preserve abutment support triangles right under the bridge ends
				var abutment_clear := 1.0
				if lateral < deck_hw + 2.5:
					var end_dist := minf(absf(u), absf(u - length))
					if u < 4.5 or u > length - 4.5:
						abutment_clear = smoothstep(3.2, 7.5, end_dist) if (u > 0.0 and u < length) else 0.0
				var cut_y := lerpf(bed_y, y, smoothstep(bed_hw, crest_hw, rv_lat))
				var blend := along_w * abutment_clear * keep_w
				if blend > 0.0 and cut_y < y:
					y = lerpf(y, cut_y, blend)

			if absf(y - old) > 0.0005:
				img.set_pixel(i, j, Color(y, 0.0, 0.0))


## Adds the West Blue Ridge SRT Green Line tributary footbridge railings & stream
## (OSM way 58666697, visible immediately SE of the W Blue Ridge crosswalk).
static func build_srt_creek(w) -> void:
	if OS.has_feature("web"):
		return
	# Narrow stream ribbon crossing beneath trail[70]
	var pts := PackedVector2Array([WBR_CREEK[0]])
	for i in WBR_CREEK.size() - 1:
		var count := ceili(WBR_CREEK[i].distance_to(WBR_CREEK[i + 1]) / 2.0)
		for j in count:
			pts.append(WBR_CREEK[i].lerp(WBR_CREEK[i + 1], float(j + 1) / float(count)))
	w._ribbons("water", [pts], 3.0, w.Y.water, w.COL.water)

	var a := WBR_SRT_A
	var b := WBR_SRT_B
	var length := a.distance_to(b)
	var axis := (b - a) / length
	var side := axis.orthogonal()
	var center := (a + b) * 0.5
	var p := Vector3(a.x, w.surface_y(a, true) + w.Y.trail, a.y)
	var q := Vector3(b.x, w.surface_y(b, true) + w.Y.trail, b.y)
	var key: Vector2i = w._tkey(center)
	if not w._bridge_rail_meshes.has(key):
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		w._bridge_rail_meshes[key] = mesh
	var st: SurfaceTool = w._bridge_rail_meshes[key]
	# Stone deck slab tucked cleanly below the asphalt trail
	_box(w, st, p.lerp(q, 0.5) - Vector3.UP * 0.17, q - p, Vector3(5.3, 0.28, length), STONE)
	var rail_off := 2.52 # 4.8+ m clear width between rails for cyclists & walkers
	for sign_x: float in [-1.0, 1.0]:
		var out := Vector3(side.x, 0.0, side.y) * sign_x
		var start := p + out * rail_off
		var finish := q + out * rail_off
		var mid := start.lerp(finish, 0.5)
		var run := finish - start
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.18, 1.5, length + 0.08)
		w._collide(shape, Transform3D(Basis.looking_at(run), mid + Vector3.UP * 0.45))
		_box(w, st, mid + Vector3.UP * 1.18, run, Vector3(0.15, 0.10, length + 0.12), CAP)
		_box(w, st, mid - Vector3.UP * 0.10 + out * 0.06, run, Vector3(0.24, 0.32, length), BASE)
		for bar in 5:
			_box(w, st, mid + Vector3.UP * (0.22 + float(bar) * 0.19), run, Vector3(0.06, 0.05, length), STEEL)
		for i in 9:
			var post := start.lerp(finish, float(i) / 8.0)
			_box(w, st, post + Vector3.UP * 0.60, run, Vector3(0.11, 1.18, 0.11), STEEL)
			_box(w, st, post + Vector3.UP * 0.06, run, Vector3(0.19, 0.07, 0.21), CAP)


static func _box(w, st: SurfaceTool, at: Vector3, dir: Vector3, size: Vector3, color: Color) -> void:
	st.set_color(color.srgb_to_linear())
	w._bridge_box_add(st, at, dir, size)
