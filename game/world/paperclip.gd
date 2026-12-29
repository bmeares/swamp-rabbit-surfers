extends RefCounted
# b41 TRAIL3: the Paperclip, the Swamp Rabbit Trail's switchback ramp between Richland Way and the plateau toward Ebaugh
# Ave / Laurens Rd (built 2021): three legs and two hairpins climbing ~15 m, asphalt with a yellow centre line, planted
# banks between the legs, wooden fences and concrete retaining walls (DJI "Swamp Rabbit Trail/paperclip.MP4", SC RFA aerial).
# The legs lie 4.75-11 m apart at heights up to 7 m apart, which the 4 m terrain raster cannot hold (b40 TRAIL2 measured
# 95 % / 50 % across at the hairpins), so the ramp is a built structure:
#   * one constant grade along the trail from Richland Way's crossing to the plateau (5.7 %, <= MAX_GRADE), the deck's
#     bed `bed(p)` read by world_builder.surface_y (ribbon, riders, walkers, crowd) within HW of the centre line;
#   * before Terrain3D loads, every raster pixel whose 4 m cells reach the deck is lowered to the deck's bed less CLEAR
#     (eased to the bed over the deck's last END_FADE m at both ends): the ground never pokes through. Between legs that
#     leaves a planted bank rising toward the higher leg's retaining wall, as on the real ramp;
#   * the deck (concrete, under the asphalt ribbon) is a solid block: its sides go down into the ground (retaining walls),
#     a wooden fence stands on every edge with a drop of more than RAIL_DROP beside it; one ConcavePolygonShape3D (both
#     faces) carries the deck top at the bed (the ribbon's lift is visual, as on the terrain), the walls and the fences.
# World data only (world.json's SRT line through the east hairpin, Richland Way); nothing here if they move.
const HAIRPIN := Vector2(1672.3, -628.9)  # the east hairpin: finds the SRT line
const START_ROAD := "Richland Way"
const TOP := Vector2(1702.0, -634.8)      # the ramp's top: the trail reaches the plateau
const HW := 2.3            # deck half width: the 4 m ribbon + a 0.3 m concrete kerb (the legs are 4.75 m apart at the closest)
const STEP := 0.5
const CLEAR := 0.45        # m of ground under the deck
const START_GAP := 4.0     # m from Richland Way's crossing to the deck's foot (the street's crossing patch is terrain)
const END_FADE := 6.0
const STRICT := HW + 5.7   # every raster pixel this close to the centre line has a 4 m cell reaching the deck
const TOP_LIFT := 0.17     # drawn deck top over the bed (the trail ribbon is 0.2 over it)
const RAIL_H := 1.05
const RAIL_DROP := 0.5
const RAIL_IN := 2.18      # the fence line, m from the centre line (just outside the 4 m ribbon)
const POST_EVERY := 2.4
const MAX_GRADE := 0.08

var ok := false
var line := -1
var pts := PackedVector2Array()   # centre line samples (STEP, and every vertex of the line)
var ss := PackedFloat32Array()    # their stations along the line
var ys := PackedFloat32Array()    # the bed at each
var offs := PackedVector2Array()  # mitred left offset per sample (unit for a straight run)
var grid := {}                    # Vector2i (4 m cell) -> PackedInt32Array of segment indices (pts[i] .. pts[i + 1])
var rect := Rect2()
var s_road := 0.0
var y_road := 0.0
var grade := 0.0
var stats := {}

static func _v(q) -> Vector2:
	return Vector2(float(q[0]), float(q[1]))

# The bed under p (NAN off the deck).
func bed(p: Vector2) -> float:
	if not ok or not rect.has_point(p):
		return NAN
	# Do not let a penultimate segment's clamped endpoint extend
	# the deck query beyond its square upper end.
	if (p - pts[-1]).dot(pts[-1] - pts[-2]) > 0.:
		return NAN
	var cell: PackedInt32Array = grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), PackedInt32Array())
	var best := HW * HW
	var y := NAN
	var last := pts.size() - 2
	for i in cell:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var raw := (p - a).dot(ab) / maxf(ab.length_squared(), 1e-9)
		if (i == 0 and raw < 0.0) or (i == last and raw > 1.0):
			continue  # beyond the deck's ends: the terrain trail
		var t := clampf(raw, 0.0, 1.0)
		var d := p.distance_squared_to(a + ab * t)
		if d <= best:
			best = d
			y = lerpf(ys[i], ys[i + 1], t)
	return y

# Within r of the deck's centre line (shoulder ribbons, props)?
func near(p: Vector2, r: float) -> bool:
	if not ok or not rect.grow(r).has_point(p):
		return false
	for dx in range(-1 - int(r / 4.0), 2 + int(r / 4.0)):
		for dz in range(-1 - int(r / 4.0), 2 + int(r / 4.0)):
			for i in grid.get(Vector2i(floori(p.x / 4.0) + dx, floori(p.y / 4.0) + dz), PackedInt32Array()):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])) < r:
					return true
	return false

func _y_at(s: float) -> float:
	return y_road + grade * (s - s_road)

# Profile + the raster cut. Before Terrain3D loads terrain.img (world_builder.build, beside _srt_level_across).
func prepare(w: Dictionary, terrain, road_w: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	ok = false
	if terrain == null or terrain.img == null or w.is_empty():
		return
	var bd := 3.0
	for k in w.get("srt", []):
		var L: Array = w.trail[int(k)]
		for i in L.size() - 1:
			var d := HAIRPIN.distance_to(Geometry2D.get_closest_point_to_segment(HAIRPIN, _v(L[i]), _v(L[i + 1])))
			if d < bd:
				bd = d
				line = int(k)
	if line < 0:
		stats.error = "no SRT line through the hairpin"
		return
	var P := PackedVector2Array()
	var S := PackedFloat32Array()
	var acc := 0.0
	for q in w.trail[line]:
		var v := _v(q)
		if not P.is_empty():
			if v.distance_to(P[P.size() - 1]) < 0.01:
				continue
			acc += v.distance_to(P[P.size() - 1])
		P.append(v)
		S.append(acc)
	s_road = -1.0
	for r in w.get("roads", []):
		if str(r.get("name", "")) != START_ROAD:
			continue
		var rp: Array = r.pts
		for j in rp.size() - 1:
			for i in P.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(P[i], P[i + 1], _v(rp[j]), _v(rp[j + 1]))
				if hit != null and (hit as Vector2).distance_to(HAIRPIN) < 200.0:
					s_road = S[i] + P[i].distance_to(hit)
					y_road = terrain._base_height(hit.x, hit.y)
	if s_road < 0.0:
		stats.error = "no %s crossing" % START_ROAD
		return
	var s_top := 0.0
	var dt := INF
	for i in P.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(TOP, P[i], P[i + 1])
		if c.distance_to(TOP) < dt:
			dt = c.distance_to(TOP)
			s_top = S[i] + P[i].distance_to(c)
	var y_top := 0.0
	for k in range(-3, 4):  # (world_builder._srt_level_across's running mean: the levelled trail beyond meets the deck)
		var q := _at(P, S, s_top + k * 2.0)
		y_top += terrain._base_height(q.x, q.y) / 7.0
	grade = (y_top - y_road) / maxf(s_top - s_road, 1.0)
	stats.grade = snappedf(grade, 0.0001)
	if dt > 3.0 or s_top - s_road < 200.0 or s_top - s_road > 400.0 or grade < 0.02 or grade > MAX_GRADE:
		stats.error = "profile out of range (%.0f m, %.1f %%)" % [s_top - s_road, grade * 100.0]
		return
	# samples: every STEP and every vertex between the deck's ends
	var s_a := s_road + START_GAP
	var st: Array = [s_a, s_top]
	var k0 := ceili(s_a / STEP)
	while k0 * STEP < s_top:
		st.append(k0 * STEP)
		k0 += 1
	for s in S:
		if s > s_a and s < s_top:
			st.append(s)
	st.sort()
	pts.clear(); ss.clear(); ys.clear(); offs.clear()
	for s: float in st:
		if not ss.is_empty() and s - ss[ss.size() - 1] < 0.05:
			continue
		ss.append(s)
		pts.append(_at(P, S, s))
		ys.append(_y_at(s))
	for i in pts.size():
		var a := pts[maxi(i - 1, 0)]
		var b := pts[mini(i + 1, pts.size() - 1)]
		var d0 := (pts[i] - a).normalized() if i > 0 else (b - pts[i]).normalized()
		var d1 := (b - pts[i]).normalized() if i < pts.size() - 1 else d0
		var n0 := d0.orthogonal()
		var n1 := d1.orthogonal()
		var m := (n0 + n1).normalized()
		offs.append(m / clampf(m.dot(n1), 0.5, 1.0))
	rect = Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		rect = rect.expand(q)
	rect = rect.grow(HW + 0.2)
	grid.clear()
	for i in pts.size() - 1:
		var r := Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1]).grow(HW + 0.1)
		for x in range(floori(r.position.x / 4.0), floori(r.end.x / 4.0) + 1):
			for z in range(floori(r.position.y / 4.0), floori(r.end.y / 4.0) + 1):
				var arr: PackedInt32Array = grid.get(Vector2i(x, z), PackedInt32Array())
				arr.append(i)
				grid[Vector2i(x, z)] = arr
	ok = true
	_cut(w, terrain, road_w)
	stats.length = snappedf(ss[ss.size() - 1] - ss[0], 0.1)
	stats.climb = snappedf(ys[ys.size() - 1] - ys[0], 0.01)
	stats.prep_ms = (Time.get_ticks_usec() - t0) / 1000

func _at(P: PackedVector2Array, S: PackedFloat32Array, s: float) -> Vector2:
	s = clampf(s, 0.0, S[S.size() - 1])
	var i := S.bsearch(s) - 1
	i = clampi(i, 0, P.size() - 2)
	return P[i].lerp(P[i + 1], clampf((s - S[i]) / maxf(S[i + 1] - S[i], 1e-6), 0.0, 1.0))

func _end_w(k: int) -> float:
	return smoothstep(0.0, END_FADE, minf(ss[k] - ss[0], ss[ss.size() - 1] - ss[k]))

# Every pixel within STRICT of a sample: no higher than the lowest such sample's bed less CLEAR (lowered only; the street's
# carriageway is left alone).
func _cut(w: Dictionary, terrain, road_w: Dictionary) -> void:
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var sgrid := {}  # 8 m cell -> sample indices
	for k in pts.size():
		sgrid.get_or_add(Vector2i(floori(pts[k].x / 8.0), floori(pts[k].y / 8.0)), []).append(k)
	var roads := []
	for r in w.get("roads", []):
		var rp: Array = r.pts
		var hw: float = float(road_w.get(str(r.get("class", "")), 6.0)) * 0.5 + 0.5
		for j in rp.size() - 1:
			var a := _v(rp[j])
			var b := _v(rp[j + 1])
			if Rect2(a, Vector2.ZERO).expand(b).grow(hw).intersects(rect.grow(STRICT)):
				roads.append([a, b, hw])
	var lo := Vector2i(((rect.position - Vector2.ONE * STRICT - origin) / px).floor())
	var hi := Vector2i(((rect.end + Vector2.ONE * STRICT - origin) / px).ceil())
	var n := 0
	var max_dy := 0.0
	for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
			var q := origin + Vector2(i, j) * px
			var tgt := INF
			var c := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					for k in sgrid.get(c + Vector2i(dx, dz), []):
						if q.distance_to(pts[k]) <= STRICT:
							tgt = minf(tgt, ys[k] - CLEAR * _end_w(k))
			if is_inf(tgt):
				continue
			var on_road := false
			for e in roads:
				if q.distance_to(Geometry2D.get_closest_point_to_segment(q, e[0], e[1])) < e[2]:
					on_road = true
					break
			if on_road:
				continue
			var old := img.get_pixel(i, j).r
			if tgt < old - 0.01:
				img.set_pixel(i, j, Color(tgt, 0.0, 0.0))
				n += 1
				max_dy = maxf(max_dy, old - tgt)
	stats.cut_px = n
	stats.max_cut = snappedf(max_dy, 0.01)

# At the top, _cut's lowest sample inside STRICT can be 8 m back down
# the ramp. That left an 84 cm drop just past the final collider. Tie the
# local terrain triangles into the last deck plane after trail levelling,
# without lifting the nearby carriageway or changing the hairpin grade.
func land_upper_end(terrain) -> void:
	var axis := pts[-2].direction_to(pts[-1])
	var center := Vector2i((pts[-1] - terrain.origin) / terrain.px)
	for j in range(center.y - 3, center.y + 4):
		for i in range(center.x - 3, center.x + 4):
			var q: Vector2 = terrain.origin + Vector2(i, j) * terrain.px - pts[-1]
			var s := q.dot(axis)
			if s < -7. or s > 8. or absf(q.cross(axis)) > 6.5: continue
			var target := ys[-1] + grade * minf(s, 2.) * (1. - smoothstep(2., 7., s))
			var old: float = terrain.img.get_pixel(i, j).r
			terrain.img.set_pixel(i, j, Color(lerpf(old, target, smoothstep(-7., -4., s)), 0., 0.))

# Tree / ground cover / prop keep-out rings over the deck (world_builder lm_keep), one per ~10 m.
func keep_rings() -> Array:
	var out := []
	if not ok:
		return out
	var i := 0
	while i < pts.size() - 1:
		var j := mini(i + 20, pts.size() - 1)
		var ring := PackedVector2Array()
		for k in range(i, j + 1):
			ring.append(pts[k] + offs[k] * (HW + 0.3))
		for k in range(j, i - 1, -1):
			ring.append(pts[k] - offs[k] * (HW + 0.3))
		out.append(ring)
		i = j
	return out

# The ground beside the deck at q: another stretch of the deck there (more than 3 m of trail away from station s), else
# the (cut) terrain.
func _beside(q: Vector2, s: float, terrain) -> float:
	var cell: PackedInt32Array = grid.get(Vector2i(floori(q.x / 4.0), floori(q.y / 4.0)), PackedInt32Array())
	var best := HW * HW
	var y := NAN
	for i in cell:
		if absf(ss[i] - s) < 3.0:
			continue
		var a := pts[i]
		var ab := pts[i + 1] - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := q.distance_squared_to(a + ab * t)
		if d <= best:
			best = d
			y = lerpf(ys[i], ys[i + 1], t)
	return y if not is_nan(y) else terrain.height(q.x, q.y)

# The deck, its walls and fences (world_builder, after the landmarks). Returns the node.
func build(host: Node3D, terrain) -> Node3D:
	var node := Node3D.new()
	node.name = "paperclip"
	host.add_child(node)
	if not ok:
		return node
	var faces := PackedVector3Array()  # the collider
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var L := PackedVector2Array()
	var R := PackedVector2Array()
	var foot_l := PackedFloat32Array()
	var foot_r := PackedFloat32Array()
	for k in n:
		L.append(pts[k] + offs[k] * HW)
		R.append(pts[k] - offs[k] * HW)
		foot_l.append(minf(terrain.height(L[k].x, L[k].y), ys[k]) - 0.35)
		foot_r.append(minf(terrain.height(R[k].x, R[k].y), ys[k]) - 0.35)
	for k in n - 1:
		var y0 := ys[k]
		var y1 := ys[k + 1]
		var u0 := ss[k]
		var u1 := ss[k + 1]
		# top: drawn TOP_LIFT over the bed (under the ribbon), collider at the bed
		_quad(deck, _3(L[k], y0 + TOP_LIFT), _3(L[k + 1], y1 + TOP_LIFT), _3(R[k + 1], y1 + TOP_LIFT), _3(R[k], y0 + TOP_LIFT),
			Vector2(u0 * 0.25, 0.0), Vector2(u1 * 0.25, 0.0), Vector2(u1 * 0.25, HW * 0.5), Vector2(u0 * 0.25, HW * 0.5))
		_face(faces, _3(L[k], y0), _3(L[k + 1], y1), _3(R[k + 1], y1), _3(R[k], y0))
		# sides: retaining walls down into the ground
		for side in [[L, foot_l], [R, foot_r]]:
			var E: PackedVector2Array = side[0]
			var F: PackedFloat32Array = side[1]
			var a := _3(E[k], y0 + TOP_LIFT)
			var b := _3(E[k + 1], y1 + TOP_LIFT)
			var fa := _3(E[k], F[k])
			var fb := _3(E[k + 1], F[k + 1])
			_quad(deck, a, b, fb, fa, Vector2(u0 * 0.25, 0.0), Vector2(u1 * 0.25, 0.0),
				Vector2(u1 * 0.25, (y1 + TOP_LIFT - F[k + 1]) / 1.5), Vector2(u0 * 0.25, (y0 + TOP_LIFT - F[k]) / 1.5))
			_face(faces, _3(E[k], y0), _3(E[k + 1], y1), fb, fa)
	# ends: close the block
	for k in [0, n - 1]:
		var y := ys[k]
		_quad(deck, _3(L[k], y + TOP_LIFT), _3(R[k], y + TOP_LIFT), _3(R[k], foot_r[k]), _3(L[k], foot_l[k]),
			Vector2.ZERO, Vector2(HW * 0.5, 0), Vector2(HW * 0.5, 0.3), Vector2(0, 0.3))
	# fences: where the ground beside an edge lies RAIL_DROP or more below the bed
	var runs := 0
	var posts := 0
	for sgn in [1.0, -1.0]:
		var run := []  # [xz, y] fence points
		for k in n:
			var q: Vector2 = pts[k] + offs[k] * sgn * (HW + 0.7)
			var drop := ys[k] - _beside(q, ss[k], terrain)
			var on := drop > RAIL_DROP and _end_w(k) > 0.05
			if on:
				run.append([pts[k] + offs[k] * sgn * RAIL_IN, ys[k], ss[k]])
			if (not on or k == n - 1) and run.size() >= 2:
				posts += _fence(wood, faces, run)
				runs += 1
			if not on:
				run = []
	stats.fence_runs = runs
	stats.posts = posts
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = TexAlias.tex("res://assets/v2/roads/concrete_sidewalk_albedo.png")
	concrete.albedo_color = Color(0.86, 0.85, 0.82)
	concrete.roughness = 0.93
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(0.43, 0.31, 0.2)
	timber.roughness = 0.9
	timber.cull_mode = BaseMaterial3D.CULL_DISABLED
	for e in [[deck, concrete, "paperclip_deck"], [wood, timber, "paperclip_fence"]]:
		var st: SurfaceTool = e[0]
		st.generate_normals()
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = e[2]
		mi.mesh = mesh
		mi.material_override = e[1]
		mi.visibility_range_end = 1500.0
		node.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "paperclip_collision"
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	node.add_child(body)
	stats.faces = faces.size() / 3
	return node

# A fence run: posts every POST_EVERY m (0.12 m square, RAIL_H tall), two rails; the collider is the fence plane.
func _fence(st: SurfaceTool, faces: PackedVector3Array, run: Array) -> int:
	var posts := 0
	var acc := POST_EVERY
	for i in run.size():
		var p: Vector2 = run[i][0]
		var y: float = run[i][1]
		if i > 0:
			acc += p.distance_to(run[i - 1][0])
			var a: Vector2 = run[i - 1][0]
			var ya: float = run[i - 1][1]
			for h in [0.45, 0.9]:  # rails
				_bar(st, _3(a, ya + TOP_LIFT + h), _3(p, y + TOP_LIFT + h), 0.05, 0.09)
			_face(faces, _3(a, ya), _3(p, y), _3(p, y + TOP_LIFT + RAIL_H), _3(a, ya + TOP_LIFT + RAIL_H))
		if acc >= POST_EVERY or i == run.size() - 1:
			acc = 0.0
			_bar(st, _3(p, y - 0.1), _3(p, y + TOP_LIFT + RAIL_H), 0.06, 0.06, true)
			posts += 1
	return posts

# A box between a and b, half sizes hw (across) and hh (up; across in plan for a vertical post).
func _bar(st: SurfaceTool, a: Vector3, b: Vector3, hw: float, hh: float, vertical := false) -> void:
	var ax := (b - a)
	if ax.length() < 0.01:
		return
	var d := ax.normalized()
	var s1: Vector3
	var s2: Vector3
	if vertical:
		s1 = Vector3(hw, 0, 0)
		s2 = Vector3(0, 0, hh)
	else:
		s1 = Vector3(-d.z, 0, d.x).normalized() * hw
		s2 = d.cross(s1).normalized() * hh
	var c := [a - s1 - s2, a + s1 - s2, a + s1 + s2, a - s1 + s2]
	var e := [b - s1 - s2, b + s1 - s2, b + s1 + s2, b - s1 + s2]
	for i in 4:
		var j := (i + 1) % 4
		_quad(st, c[i], c[j], e[j], e[i], Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_quad(st, e[0], e[1], e[2], e[3], Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))

static func _3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	for e in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_uv(e[1])
		st.add_vertex(e[0])

func _face(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, b, c, a, c, d])
