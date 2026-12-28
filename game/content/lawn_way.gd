extends RefCounted
# A way over open ground. The next stop is often just across a lawn while the streets lead round the whole block (37 m of
# grass or 794 m of road at Unity Park), so the guide's arrows used to send her a mile round for it.
# This looks for the short way on a 3 m grid: around houses, creeks, ledges, fences and walls, never through them.
# Only the squares the search really touches are looked at, and only a little per frame (work()).
const CELL := 3.0
const RISE := 1.1              # m from one square to the next: more is a bank or a ledge
const WET := 0.15              # m of water: a puddle is fine, a creek is not
const KEEP_COST := 2.0         # inside a landmark's own ground (a playground, a pavilion): better around it
const SLOPE_COST := 3.0        # m of way for a metre up or down: rather along a hill than over it
const EAGER := 1.35            # pulls the search toward the goal: a good way soon, not the best one late
const MAX_LOOKS := 9000
const AROUND := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const TD_STAGE = preload("res://world/td_stage.gd")

var world: Node
var swim: Object
var rider: CollisionObject3D
var from := Vector2.ZERO
var to := Vector2.ZERO
var limit := 0.0               # m: a longer way than this is no better than the road
var finished := false
var path := PackedVector2Array()  # empty: there is no short way

var _y := {}                   # half square -> ground height, NAN where nobody can walk
var _dear := {}                # half square -> true inside a landmark's ground
var _best := {}                # square -> metres from the start
var _via := {}                 # square -> the square before it
var _rings := {}               # metres (start + way + rest) -> squares waiting
var _ring := 0
var _near := CELL * 0.8        # the goal counts as reached from here
var _cells: Array[Vector2i] = []
var _at := 0                   # smoothing: the square the line starts from
var _ray := PhysicsRayQueryParameters3D.new()

func _init(w: Node, water: Object, who: CollisionObject3D, a: Vector2, b: Vector2, longest: float):
	world = w; swim = water; rider = who; from = a; to = b; limit = longest
	if rider:
		_ray.collision_mask = rider.collision_mask
		var skip: Array[RID] = [rider.get_rid()]
		# The ground is judged by its height (_look). It must stay out of this ray: where it is cut open it has none.
		var ground = world.get("terrain")
		var body = ground.t3d.get_collision() if ground and ground.get("t3d") else null
		if body and body.is_enabled() and body.get_rid().is_valid(): skip.append(body.get_rid())
		_ray.exclude = skip
	_y[Vector2i.ZERO] = world.ground_y(from)  # she stands there, whatever the ground says
	if is_nan(_look(_half(to))): _near = 7.0   # a stop at a wall, on a porch: up to its edge
	_best[Vector2i.ZERO] = 0.0
	_ring = int(from.distance_to(to) * EAGER)
	_rings[_ring] = [Vector2i.ZERO]

func work(ms: float):
	var stop := Time.get_ticks_usec() + int(ms * 1000.0)
	while not finished and Time.get_ticks_usec() < stop:
		if _cells.is_empty(): _search()
		else: _straighten()

func _search():
	if _rings.is_empty() or _y.size() > MAX_LOOKS:
		finished = true
		return
	while not _rings.has(_ring): _ring += 1
	var ring: Array = _rings[_ring]
	var c: Vector2i = ring.pop_back()
	if ring.is_empty(): _rings.erase(_ring)
	var here := _point(c)
	if here.distance_to(to) <= _near or here.distance_to(to) < CELL * 1.6 and is_finite(_line(here, to)):
		while c != Vector2i.ZERO:
			_cells.push_front(c)
			c = _via[c]
		_cells.push_front(c)
		path.append(from)
		return
	for d: Vector2i in AROUND:
		var n := c + d
		var cost: float = _best[c] + _step(c, n)
		var rest := _point(n).distance_to(to)
		if cost + rest > limit or cost >= float(_best.get(n, INF)): continue
		_best[n] = cost
		_via[n] = c
		_rings.get_or_add(maxi(_ring, int(cost + rest * EAGER)), []).append(n)

# From square to square like a taut string: the farthest one the straight line reaches without costing more.
func _straighten():
	var last := _cells.size() - 1
	var a := path[path.size() - 1]
	if is_finite(_line(a, to)) and _line(a, to) <= float(_best[_cells[last]]) - float(_best[_cells[_at]]) + CELL * 2.0:
		path.append(to)
		finished = true
		return
	var lo := mini(_at + 1, last)
	var hi := last
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if _line(a, _point(_cells[mid])) <= float(_best[_cells[mid]]) - float(_best[_cells[_at]]) + 0.5: lo = mid
		else: hi = mid - 1
	_at = lo
	path.append(_point(_cells[lo]))
	if _at == last:
		path.append(to)
		finished = true

func _point(c: Vector2i) -> Vector2:
	return from + Vector2(c) * CELL

func _half(q: Vector2) -> Vector2i:
	return Vector2i(((q - from) / (CELL * 0.5)).round())

static func _in_td_stage(q: Vector2) -> bool:
	var f := TD_STAGE.FWD.normalized()
	var s := Vector2(-f.y, f.x)
	var d := q - (TD_STAGE.CENTER - f * TD_STAGE.DECK_BACK)
	var a := d.dot(f) / (TD_STAGE.DECK_A + 1.0)
	var b := d.dot(s) / (TD_STAGE.DECK_B + 1.0)
	return a * a + b * b <= 1.0

# The height of the ground there, NAN where nobody can walk. Looked at once.
func _look(h: Vector2i) -> float:
	var known: Variant = _y.get(h)
	if known != null: return known
	var q := from + Vector2(h) * CELL * 0.5
	var y: float = NAN if _in_td_stage(q) else world.ground_y(q)
	if is_finite(y):
		for poly: PackedVector2Array in world.bld_grid.get(world._gcell(q), []):
			if not Geometry2D.is_point_in_polygon(q, poly): continue
			if not world.lm_keep.has(poly) and (world.dt_authored_footprints.has(poly) or not world._under_landmark(q)): y = NAN  # a house
			elif not world.in_carriageway(q): _dear[h] = true
	if swim and is_finite(y):
		var water: Dictionary = swim.still_water_at(q)
		if water.kind == "drop" or (water.kind != "none" and water.depth > WET and y < water.surface + 0.4): y = NAN
	_y[h] = y if is_finite(y) else NAN
	return _y[h]

# What it costs to go from one square to its neighbour, INF when something is in the way.
func _step(a: Vector2i, b: Vector2i) -> float:
	var ya := _look(a * 2)
	var ym := _look(a + b)
	var yb := _look(b * 2)
	if is_nan(ym) or is_nan(yb) or absf(ym - ya) > RISE * 0.7 or absf(yb - ym) > RISE * 0.7 or absf(yb - ya) > RISE: return INF
	var p := _point(a)
	var q := _point(b)
	if _solid(p, ya, q, yb): return INF
	return p.distance_to(q) * (KEEP_COST if _dear.has(b * 2) else 1.0) + absf(yb - ya) * SLOPE_COST

# The same for any straight line.
func _line(a: Vector2, b: Vector2) -> float:
	var n := maxi(1, ceili(a.distance_to(b) / (CELL * 0.5)))
	var cost := 0.0
	var y := _look(_half(a))
	if is_nan(y): y = world.ground_y(a)
	var from_y := y
	var from_q := a
	for i in range(1, n + 1):
		var q := a.lerp(b, float(i) / float(n))
		var h := _half(q)
		var next := _look(h)
		if is_nan(next):
			if q.distance_to(to) <= _near: continue
			return INF
		if absf(next - y) > RISE * 0.7: return INF
		cost += a.distance_to(b) / float(n) * (KEEP_COST if _dear.has(h) else 1.0) + absf(next - y) * SLOPE_COST
		y = next
		if i % 2 == 0 or i == n:
			if _solid(from_q, from_y, q, y): return INF
			from_q = q; from_y = y
	return cost

# A fence, a wall, a trunk between the two: only near her, the world holds no solid things farther away.
func _solid(a: Vector2, ya: float, b: Vector2, yb: float) -> bool:
	if rider == null: return false
	_ray.from = Vector3(a.x, ya + 0.9, a.y)
	_ray.to = Vector3(b.x, yb + 0.9, b.y)
	var hit := rider.get_world_3d().direct_space_state.intersect_ray(_ray)
	return not hit.is_empty() and hit.collider is StaticBody3D and hit.normal.y < 0.6
