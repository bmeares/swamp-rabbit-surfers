extends RefCounted
# What a plain block stands on (December 2026). The blocks outside downtown rose straight out of the lawn. Along every wall that has
# room for it there is now a low stone plinth, a bed with clipped hedges and flowers, and a walk in front of it; the beds open at
# the painted doors, and one path leads from the front door to the nearest sidewalk, street or parking lot.
# It is one mesh per quarter tile ("foot"), drawn by building.gdshader (a negative height in UV2 names the part) within 260 m and
# without a shadow pass; its collider leaves the hedges out (world_builder solid_faces), so one rides through them. Emitted with
# the tile, a few metres of wall at a time.
# Two kinds of block: "plain" boxes, whose painted doors are known, and "kit" ones (mills, the City's massing), whose doors are not:
# those are paved up to the wall, with the planting on the far side of the walk.

const PLINTH := 1.0
const HEDGE := 2.0
const BED := 3.0
const STEP := 4.0
const PAVE := 5.0
const CORE := Rect2(-130, -1000, 550, 1250)   # Main Street and Falls Park: laid out by hand, nothing is added there
const MIN_AREA := 70.0      # m2: sheds and garages stand on grass
const MIN_WALL := 5.0
const PIECE := 3.2          # m
const NEAR := 1.15          # the bed's depth; the walk lies beyond it
const WALK := 1.35          # its width
const UP := 0.09            # the walk over the ground
const AT_ONCE := 2          # pieces of wall per job
const REACH := 42.0         # how far the front path may run

# Bay width, bays per unit, shop. Match building.gdshader once per building.
static func door_style(high: float, seed: float, c: Color) -> Array:
	var r := [fposmod(seed * 7.13, 1.0), fposmod(seed * 13.37, 1.0), fposmod(seed * 31.7, 1.0), fposmod(seed * 53.9, 1.0)]
	var brick := c.r - c.g > .15
	var cool := c.b > c.r + .03
	var grey := not cool and absf(c.r - c.b) < .1
	var shed := high < 4.8
	var low := high < 7.7
	var modern: bool = cool or (grey and c.g < .85 and high > 11.5 and r[0] > .45)
	var workshop: bool = low and not shed and (r[0] > .35 if grey and c.g < .85 else r[0] > .86)
	var cottage: bool = low and not workshop and (shed or r[0] < .6)
	var flats: bool = not modern and high > 10.0 and r[0] > .66
	var shop: bool = not cottage and not workshop and not modern and not flats and r[3] < .7
	var pairs: bool = r[1] > .55
	var bay := 3.1 if pairs else 2.3
	var unit := (2.0 if pairs else 3.0) if shop else 5.0
	if cottage: bay = 2.7; unit = 4.0
	elif workshop: bay = 3.6; unit = 3.0
	elif modern: bay = 3.3 if r[1] < .5 else 1.9
	elif flats: bay = 3.7; unit = 3.0
	return [bay, unit, shop]

# Metres from the first corner to each painted entrance. For survey shells
# also record where each unit starts, so the paint can step between units.
static func doors(length: float, high: float, style: Array, tag := 0, normal := Vector2.ZERO,
		cuts := PackedFloat32Array()) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var wide := maxf(floorf(length), 1.)
	var bay: float = style[0]
	var unit: float = style[1]
	var even := wide - fmod(wide, 2.0) if wide > 12.0 else wide
	# Count survey bays in decimetres. At exactly 14 x 3.7 m, floating
	# division in GDScript floors to 13 but the shader computes 14.
	var n := floorf((even * 10. - 2.) / roundf(bay * 10.)) if tag else floorf((even - .2) / bay)
	if (style[2] or (tag >> 5) == 2) and n >= unit: n = floorf(n / unit + .5) * unit
	if wide < 4.0 and high > 14.0: n = 0.0
	unit = minf(unit, maxf(n, 1.0))
	bay = (even - .1) / maxf(n, 1.0)
	var start := .8 if wide > 12.0 else .3
	# Allow for the full doorstep at the end of a row. Roll-ups need a
	# whole bay at least 4 m wide (corridor_fronts.gdshaderinc).
	if tag != 0:
		if fmod(n - 1., unit) == floorf(unit * .5) and (n - .5) * bay + start + .85 > wide: start = .1
		var use := tag >> 5
		if use == 1 and normal.dot(Vector2.from_angle((tag % 32) * TAU / 32.)) < .55:
			if n >= 2: out.append(start + bay * floorf(n * .5))
			return out
		if use == 2:
			if unit * bay < 4.: return out
			var x := start + unit * bay * .5
			while x < length:
				cuts.append(x - unit * bay * .5)
				out.append(x)
				x += unit * bay
			return out
	var col := floorf(unit * .5)
	while col < n:
		if tag != 0: cuts.append(start + (col - floorf(unit * .5)) * bay)
		out.append((col + .5) * bay + start)
		col += unit
	return out

# Same use code and 12-bit seed test as building.gdshader.
static func is_corridor(c: Color, seed: float) -> bool:
	return c.a > .12 and c.a < .88 and seed * 4096. == floorf(seed * 4096.)

# Keep the physical skirt buried. Step the paint between units if one
# sill would bury a neighbouring entrance. Wide loading bays need a
# tighter tolerance since the ground also rises across the door itself.
static func corridor_wall(terrain, st: SurfaceTool, a: Vector2, b: Vector2, lo: float, hi: float,
		seed: float, style: Array, tag: int):
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var cuts := PackedFloat32Array()
	var gaps := doors(length, hi - lo, style, tag, dir.orthogonal(), cuts)
	var loading := (tag >> 5) == 2 and not gaps.is_empty()
	var tolerance := .10 if loading else .35
	if gaps.is_empty(): gaps.append(length * .5)
	var low := INF
	var high := -INF
	var start := 0.0
	var left := a
	var ux := floorf(length) + seed
	for i in gaps.size() + 1:
		var last := i == gaps.size()
		var y := INF
		if not last:
			var p := a + dir * gaps[i]
			y = terrain.height(p.x, p.y)
			if loading:
				# A level loading dock on a hillside has an exposed concrete
				# base downhill. Sample both jambs of the 3.7 m shutter.
				var l := p - dir * 1.85
				var r := p + dir * 1.85
				var uphill := maxf(terrain.height(l.x, l.y), terrain.height(r.x, r.y))
				y = maxf(y, uphill - .20)
			if maxf(y, high) - minf(y, low) <= tolerance:
				low = minf(low, y)
				high = maxf(high, y)
				continue
		var end := length if last else cuts[i]
		var right := b if last else a + dir * end
		# A small overlap at the sill, with room for the shader's 2.72 m
		# door and 0.6 m lintel. UV2.x is negative only below the sill.
		var sill := clampf(low - .04, lo + .01, hi - 3.4)
		wall_panel(st, left, right, lo, hi, Vector2(ux, -1.0 - start), Vector2(ux, -1.0 - end),
				Vector2(lo - sill, hi - lo), Vector2(hi - sill, hi - lo))
		start = end
		left = right
		low = y
		high = y

# Same winding for near and far. Keep the hot path free of per-vertex arrays.
static func wall_panel(st: SurfaceTool, left: Vector2, right: Vector2, lo: float, hi: float,
		u: Vector2, v: Vector2, bottom: Vector2, top: Vector2):
	st.set_uv2(bottom)
	st.set_uv(u); st.add_vertex(Vector3(left.x, lo, left.y))
	st.set_uv(v); st.add_vertex(Vector3(right.x, lo, right.y))
	st.set_uv2(top); st.add_vertex(Vector3(right.x, hi, right.y))
	st.set_uv2(bottom)
	st.set_uv(u); st.add_vertex(Vector3(left.x, lo, left.y))
	st.set_uv2(top)
	st.set_uv(v); st.add_vertex(Vector3(right.x, hi, right.y))
	st.set_uv(u); st.add_vertex(Vector3(left.x, hi, left.y))

# Everything the walls of one block need, as a list of small jobs [method, args...]; run() does them one by one.
static func plan(W, pts: PackedVector2Array, h: float, col: Color, seed: float, kit: bool) -> Array:
	var jobs := []
	var graded := not kit and is_corridor(col, seed)
	if not graded: pts = tidy(pts)  # survey door positions use the exact edges, including points at dips
	if pts.size() < 3 or CORE.has_point(pts[0]): return jobs
	if W._area(pts) < MIN_AREA or h < 3.4 or W._in_falls(pts[0]): return jobs
	var cw := Geometry2D.is_polygon_clockwise(pts)
	var lo := INF
	var hi := -INF
	for q in pts:
		var y: float = W.terrain.height(q.x, q.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	lo -= .3
	var style := door_style(hi + h - lo, seed, col) if not kit else []
	var tag := col.a8 if graded else 0
	var loading := (tag >> 5) == 2
	var own := pts[0]
	for i in Geometry2D.triangulate_polygon(pts).slice(0, 3): own += pts[i]
	own = (own - pts[0]) / 3.0
	var to_road: Vector2 = W._road_dir(own)
	var best := []
	var best_score := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var L := a.distance_to(b)
		if L < MIN_WALL: continue
		var dir := (b - a) / L
		var out := dir.orthogonal() if cw else -dir.orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) * .5 + out * .1, pts): out = -out
		var gaps := PackedFloat32Array() if kit else doors(L, hi + h - lo, style, tag, out)
		var open := PackedFloat32Array()
		for g in gaps:   # a door whose sill lies under the ground is no door
			var p := a + dir * g
			if loading or (g < L - .8 and (graded or W.terrain.height(p.x, p.y) - lo < 1.25)): open.append(g)
		for piece in _pieces(L, open, 1.95 if loading else .95): jobs.append([a, dir, L, out, piece, lo, seed, kit, pts, own, loading])
		var facing := out.dot(to_road)
		if facing > .55 and L * facing > best_score and (kit or not open.is_empty()):
			best_score = L * facing
			var mid := L * .5
			for g in open:
				if absf(g - L * .5) < absf(mid - L * .5) or mid == L * .5: mid = g
			best = [a + dir * mid, out, pts, own]
	if not best.is_empty(): jobs.append(best)
	return jobs

# A ring without the tiny steps and the points in the middle of a straight wall that joining polygons leaves.
static func tidy(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var p := pts[i]
		if not out.is_empty() and p.distance_to(out[-1]) < .12: continue
		var a := pts[(i - 1 + n) % n] if out.is_empty() else out[-1]
		var b := pts[(i + 1) % n]
		var j := 2
		while b.distance_to(p) < .12 and j < n:
			b = pts[(i + j) % n]
			j += 1
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < .05: continue
		out.append(p)
	return out

# The wall cut at its doors, then every PIECE metres: [[from, to, is a door, number, first of its stretch, last of it], ...], AT_ONCE to a job.
static func _pieces(L: float, gaps: PackedFloat32Array, half_width: float) -> Array:
	var cuts := [0.0]
	for g in gaps:
		cuts.append(clampf(g - half_width, 0.0, L))
		cuts.append(clampf(g + half_width, 0.0, L))
	cuts.append(L)
	var all := []
	for s in cuts.size() - 1:
		var s0: float = cuts[s]
		var s1: float = cuts[s + 1]
		if s1 - s0 < .05: continue
		var n := maxi(1, roundi((s1 - s0) / PIECE))
		for i in n: all.append([lerpf(s0, s1, float(i) / n), lerpf(s0, s1, float(i + 1) / n), s % 2 == 1, all.size() + 1, i == 0, i == n - 1])
	var out := []
	for i in range(0, all.size(), AT_ONCE): out.append(all.slice(i, i + AT_ONCE))
	return out

static func run(W, k: Vector2i, job: Array):
	if job.size() == 3: _under(W, k, job[0], job[1], job[2])
	elif job.size() == 4: _front_path(W, k, job[0], job[1], job[2], job[3])
	else: _wall(W, k, job)

# A mill's wing is one level box: on sloping ground its foundation reaches down to the lawn, a wall at a time.
static func under(base: Array) -> Array:
	var ring: PackedVector2Array = base[0]
	var jobs := []
	for i in ring.size(): jobs.append([ring[i], ring[(i + 1) % ring.size()], base[1]])
	return jobs

static func _under(W, k: Vector2i, a: Vector2, b: Vector2, floor_y: float):
	var L := a.distance_to(b)
	var dir := (b - a) / L
	var out := -dir.orthogonal()      # the rings run with their inside on the orthogonal's side (world_builder _foot_kit)
	var n := ceili(L / 4.0)
	var st: SurfaceTool = null
	for i in n:
		var u0 := L * i / n
		var u1 := L * (i + 1) / n
		var low := minf(_y(W, a + dir * u0), minf(_y(W, a + dir * u1), _y(W, a + dir * (u0 + u1) * .5)))
		if floor_y - low < .02: continue
		if st == null:
			st = W._foot_st(k, a)
			st.set_smooth_group(-1)
		var foot := low - .3
		_strip(W, st, a, dir, out, u0, u1, [[.06, 0.0], [.06, floor_y + .1 - foot], [-.3, floor_y + .1 - foot]], PLINTH, .5, false, foot)

# Is p open ground: no street, walk, trail, parking lot, water, other building, nor this block's own next wing?
static func _open(W, p: Vector2, own_ring: PackedVector2Array, own: Vector2, margin := .35) -> bool:
	if Geometry2D.is_point_in_polygon(p, own_ring) or W._on_street(p) or W._on_parking(p) or W._tree_on_walk(p) or W._in_pond(p) or W._in_river_water(p): return false
	for e in W._cws(W._gcell(p)):   # streets, and the bands Main Street's own walks fill
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2] + (margin if e[3] != "zone" else 0.0): return false
	for poly: PackedVector2Array in W.bld_grid.get(W._gcell(p), []):
		if Geometry2D.is_point_in_polygon(p, poly) and not Geometry2D.is_point_in_polygon(own, poly): return false
	return _only_own(W, p, own) or not W.FOCUS.contains(p) or W._free_spot(p, false, own_ring)   # (beyond the focus nothing is laid out by hand)

static func _only_own(W, p: Vector2, own: Vector2) -> bool:   # inside a footprint that is this block's own lot (a mill's wings stand on one)
	for poly: PackedVector2Array in W.bld_grid.get(W._gcell(p), []):
		if Geometry2D.is_point_in_polygon(p, poly):
			if not Geometry2D.is_point_in_polygon(own, poly): return false
			var k: Vector2i = W._tkey(p)     # on its own lot: but is it in the next wing?
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for wing: PackedVector2Array in W._foot_kits.get(k + Vector2i(dx, dz), []):
						if Geometry2D.is_point_in_polygon(p, wing): return false
			return true
	return false

static func _wall(W, k: Vector2i, job: Array):
	var a: Vector2 = job[0]
	var dir: Vector2 = job[1]
	var L: float = job[2]
	var out: Vector2 = job[3]
	var lo: float = job[5]
	var seed: float = job[6]
	var kit: bool = job[7]
	var st: SurfaceTool = W._foot_st(k, a + dir * L * .5)
	st.set_smooth_group(-1)
	for piece: Array in job[4]:
		var u0: float = piece[0]
		var u1: float = piece[1]
		var door: bool = piece[2]
		var c: int = piece[3]
		var mid := (u0 + u1) * .5
		var bed := true
		var walk := true
		for u in [u0 + .1, u1 - .1]:
			bed = bed and _open(W, a + dir * u + out * .8, job[8], job[9])
			walk = walk and bed and _open(W, a + dir * u + out * (NEAR + WALK * .9), job[8], job[9])
		if not door and not kit: _plinth(W, st, a, dir, out, u0, u1, lo, seed)
		var w0 := u0 - (WALK + NEAR if u0 < .01 and walk and _open(W, a - dir * NEAR + out * NEAR, job[8], job[9]) else 0.0)
		var w1 := u1 + (WALK + NEAR if u1 > L - .01 and walk and _open(W, a + dir * (L + NEAR) + out * NEAR, job[8], job[9]) else 0.0)
		if kit:
			if not bed: continue
			_pave(W, st, a, dir, out, w0, w1, 0.0, NEAR + WALK if walk else NEAR, seed)
			if walk and c % 3 != 0 and _open(W, a + dir * mid + out * (NEAR + WALK + .7), job[8], job[9]):
				_hedge(W, st, a, dir, out, u0 + .1, u1 - .1, NEAR + WALK + .1, NEAR + WALK + .95, .7 if c % 3 == 1 else .36, HEDGE if c % 3 == 1 else BED, seed)
			continue
		if bed and door and job[10]:  # roll-up door: full-width paving, no doorstep
			_pave(W, st, a, dir, out, u0, u1, 0.0, NEAR, seed)
		elif bed and door:
			_box(W, st, a, dir, out, mid - .85, mid + .85, 0.0, .8, .2, STEP, seed)
			_pave(W, st, a, dir, out, u0, u1, .7, NEAR, seed)
		elif bed:
			var kind := c % 3
			var in0 := .12 if piece[4] else 0.0
			var in1 := .12 if piece[5] else 0.0
			if kind == 0: _hedge(W, st, a, dir, out, u0 + .06, u1 - .06, .16, 1.0, .34, BED, seed)
			else: _hedge(W, st, a, dir, out, u0 + in0, u1 - in1, .16, .98, .74 if kind == 1 else .68, HEDGE, seed)
		if walk and bed: _pave(W, st, a, dir, out, w0, w1, NEAR, NEAR + WALK, seed)

static func _y(W, p: Vector2) -> float:
	return W.terrain.height(p.x, p.y)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float, seed: float):   # a b at the foot, c d above b and a
	var v := [[a, u0], [c, u1], [b, u1], [a, u0], [d, u0], [c, u1]]   # clockwise from outside: physics only knows a face's front
	for e in v:
		st.set_uv(Vector2(seed, e[1]))
		st.add_vertex(e[0])

static func _look(st: SurfaceTool, base: float, part: float):
	st.set_uv2(Vector2(base, base - part))

# A strip along the wall whose cross-section is `ring` ([metres out, metres up], from the wall's foot outward and over the top).
static func _strip(W, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, u0: float, u1: float, ring: Array, part: float, seed: float, ends: bool, base := INF):
	var p0 := a + dir * u0
	var p1 := a + dir * u1
	var mid: float = ring[ring.size() / 2][0]
	var y0 := _y(W, p0 + out * mid) if is_inf(base) else base
	var y1 := _y(W, p1 + out * mid) if is_inf(base) else base
	_look(st, minf(y0, y1), part)
	var q0 := []
	var q1 := []
	for r in ring:
		var o0: Vector2 = p0 + out * r[0]
		var o1: Vector2 = p1 + out * r[0]
		q0.append(Vector3(o0.x, y0 + r[1], o0.y))
		q1.append(Vector3(o1.x, y1 + r[1], o1.y))
	var turn := dir.cross(out) > 0.0      # which way round the faces look outward
	for i in ring.size() - 1:
		if turn: _quad(st, q0[i], q1[i], q1[i + 1], q0[i + 1], u0, u1, seed)
		else: _quad(st, q1[i], q0[i], q0[i + 1], q1[i + 1], u1, u0, seed)
	if ends:
		for i in range(1, ring.size() - 1):
			for q in [[q0, u0, turn], [q1, u1, not turn]]:
				var t := [q[0][0], q[0][i + 1], q[0][i]] if q[2] else [q[0][0], q[0][i], q[0][i + 1]]
				for p: Vector3 in t:
					st.set_uv(Vector2(seed, q[1] + Vector2(p.x, p.z).distance_to(p0 if q[1] == u0 else p1)))
					st.add_vertex(p)

static func _plinth(W, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, u0: float, u1: float, lo: float, seed: float):
	var g0 := _y(W, a + dir * u0)
	var g1 := _y(W, a + dir * u1)
	var top := maxf(maxf(g0, g1) + .16, minf(minf(g0, g1) + .5, lo + .8))      # under the sills of the ground floor
	var foot := minf(g0, g1) - .25
	_strip(W, st, a, dir, out, u0, u1, [[.1, 0.0], [.1, top - foot - .07], [0.0, top - foot]], PLINTH, seed, true, foot)

static func _hedge(W, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, u0: float, u1: float, d0: float, d1: float, high: float, part: float, seed: float):
	if u1 - u0 < .5: return
	var w := d1 - d0
	_strip(W, st, a, dir, out, u0, u1, [[d1 - w * .06, -.2], [d1, high * .45], [d1 - w * .16, high * .9], [d1 - w * .5, high], [d0 + w * .1, high * .9], [d0, -.2]], part, seed, true)

static func _box(W, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, u0: float, u1: float, d0: float, d1: float, high: float, part: float, seed: float):
	_strip(W, st, a, dir, out, u0, u1, [[d1, -.3], [d1, high], [d0, high]], part, seed, true)

# A paved strip from d0 to d1 metres before the wall: a slab a hand high whose corners each lie on the ground.
static func _pave(W, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, u0: float, u1: float, d0: float, d1: float, seed: float):
	var n := maxi(1, ceili((u1 - u0) / 2.2))
	var turn := dir.cross(out) > 0.0
	var rows := []
	for i in n + 1:
		var u := lerpf(u0, u1, float(i) / n)
		var pi := a + dir * u + out * d0
		var po := a + dir * u + out * d1
		var hi := _y(W, pi)
		var ho := _y(W, po)
		var over := maxf(_y(W, (pi + po) * .5) - (hi + ho) * .5, 0.0)   # a ridge under the slab lifts it
		rows.append([Vector3(pi.x, hi + over + UP, pi.y), Vector3(po.x, ho + over + UP, po.y), u])
	for i in n:
		var p: Array = rows[i]
		var q: Array = rows[i + 1]
		_look(st, minf(p[1].y, q[1].y) - 1.0, PAVE)
		var faces := [[p[1], q[1], q[0], p[0], d1, d0], [p[1] - Vector3.UP * .4, q[1] - Vector3.UP * .4, q[1], p[1], d1, d1], [q[0] - Vector3.UP * .4, p[0] - Vector3.UP * .4, p[0], q[0], d0, d0]]
		for f in faces: _quad(st, f[0] if turn else f[1], f[1] if turn else f[0], f[2] if turn else f[3], f[3] if turn else f[2], p[2] if turn else q[2], q[2] if turn else p[2], seed)
	for i in 2:   # its two ends
		var e: Array = rows[-i]
		var p: Vector3 = e[1] if (i == 0) == turn else e[0]
		var q: Vector3 = e[0] if (i == 0) == turn else e[1]
		_quad(st, q - Vector3.UP * .4, p - Vector3.UP * .4, p, q, 0.0, 0.3, seed)

# From the front door straight out to the first sidewalk, street or parking lot, if nothing stands between.
static func _front_path(W, k: Vector2i, p: Vector2, out: Vector2, ring: PackedVector2Array, own: Vector2):
	var d := NEAR + WALK - .05
	var end := -1.0
	while d < REACH:
		var q := p + out * d
		if d > 3.0 and (W._on_parking(q) or W._tree_on_walk(q) or W.in_carriageway(q, .2)):
			end = d
			break
		if not _open(W, q, ring, own, 0.0): return
		d += .5
	if end < 3.6: return
	var st: SurfaceTool = W._foot_st(k, p)
	st.set_smooth_group(-1)
	_pave(W, st, p, out, out.orthogonal(), NEAR + WALK - .02, end + .15, -.9, .9, .5)
