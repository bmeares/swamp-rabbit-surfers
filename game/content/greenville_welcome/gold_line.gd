extends Node3D
# The gold line on the ground. Every metre of it asks for the ground and for whatever lies on top (paths sit above the
# terrain, and their colliders stream in round the rider), so it is laid a few metres a frame, in pieces, and only the
# pieces near her are measured again.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const STEP_M := 1.0
const PER_FRAME := 12        # points
const PIECE := 32            # steps in one mesh, a multiple of PROPS.CHEVRON_EVERY
const REFRESH_S := 1.5
const NEAR := 80             # points before and after her that are measured again
const SAME_M := .02
var main: Node
var laid := PackedVector3Array()
var _xz := PackedVector2Array()
var _pieces: Array = []      # MeshInstance3D or null
var _stale := {}             # piece -> true
var _i := 0                  # the next point of this round
var _last := 0               # ... and the one after its last
var _first := true           # the first round goes all the way
var _y := NAN
var _rise := 0.0             # of the path over the terrain, as last measured
var _rest_t := 0.0
var _query: PhysicsRayQueryParameters3D

func lay(owner_main: Node, pts: Array, start_y: float):
	main = owner_main
	name = "GoldLine"
	_y = start_y
	var far := RULES.length(pts)
	var s := 0.0
	while true:
		_xz.append(RULES.point_at(pts, s))
		if s >= far: break
		s = minf(s + STEP_M, far)
	_last = _xz.size()
	_pieces.resize(ceili(float(_xz.size() - 1) / PIECE))
	_query = _surface_query()

func whole() -> bool:
	return not _first and _stale.is_empty()

func tick(dt: float, here: Vector2):
	if _i < _last:
		for n in PER_FRAME:
			_measure(_i)
			_i += 1
			if _i >= _last: break
		if _i >= _last:
			_first = false
			_rest_t = REFRESH_S
	else:
		_rest_t -= dt
		if _rest_t <= 0.0: _again(here)
	for piece: int in _stale:
		if _i < _last and _i <= mini((piece + 1) * PIECE, _last - 1): continue     # not measured to its end yet
		_build(piece)
		_stale.erase(piece)
		return

func _again(here: Vector2):
	var at := 0
	var best := INF
	for i in _xz.size():
		var d := _xz[i].distance_squared_to(here)
		if d < best: best = d; at = i
	_i = maxi(0, at - NEAR)
	_last = mini(_xz.size(), at + NEAR)
	_y = laid[maxi(0, _i - 1)].y
	_query = _surface_query()

func _measure(i: int):
	var xz := _xz[i]
	var g: Vector3 = main.ground(xz, false, true, _y)       # along the nearest surface to the last point, not onto a deck above it
	if g.is_finite():
		var top := _surface(xz, g.y)
		if is_finite(top):
			_rise = clampf(top - g.y, 0.0, .5)
			g.y = top
		elif _first: g.y += _rise                           # nothing loaded there yet: as high as the path was until here
		else: g.y = laid[i].y
	else: g = Vector3(xz.x, _y, xz.y)
	_y = g.y
	if i < laid.size():
		if absf(laid[i].y - g.y) < SAME_M: return
		laid[i] = g
	else: laid.append(g)
	_stale[mini(i / PIECE, _pieces.size() - 1)] = true
	if i % PIECE == 0 and i > 0: _stale[i / PIECE - 1] = true

func _build(piece: int):
	if _pieces[piece]: _pieces[piece].queue_free()
	_pieces[piece] = PROPS.route_line(laid.slice(piece * PIECE, mini((piece + 1) * PIECE + 1, laid.size())))
	add_child(_pieces[piece])

# The ground sampler already knows the terrain; this looks for what lies on it. The terrain has holes (NaN) at the falls,
# where asking the raw height map can give an invalid normal, so its own collider is left out.
func _surface_query() -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.new()
	var skip: Array[RID] = []
	for r in main.players.get_children():
		if r is CollisionObject3D: skip.append(r.get_rid())
	var terrain = main.get_node("World").terrain
	var collision = terrain.t3d.get_collision() if terrain.t3d else null
	if collision and collision.is_enabled() and collision.get_rid().is_valid(): skip.append(collision.get_rid())
	q.exclude = skip
	return q

func _surface(xz: Vector2, y: float) -> float:
	_query.from = Vector3(xz.x, y + .52, xz.y)              # a railing, a car or the side of a staircase stands higher: nothing is painted over those
	_query.to = Vector3(xz.x, y - .5, xz.y)
	var hit := get_world_3d().direct_space_state.intersect_ray(_query)
	return hit.position.y if hit and hit.normal.y > .6 else NAN
