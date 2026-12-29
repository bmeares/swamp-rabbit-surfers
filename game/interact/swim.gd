# Swimming. Water volumes: the Reedy reaches (world.json river centerlines, 14 m ribbon, 2 m deep in the
# middle shoaling to the banks), the pools under the Reedy Falls (world/reedy_field.gd: the model's own water
# level over its bed and stones), lakes (world.json water polygons + Furman Lake from lakes.json, 3 m deep,
# shelving 0.5 m per m from shore). No-swim: the falls and the river above them ("never above a drop").
# Deeper than 1.2 m at or below the surface -> swim: buoyant at the surface, stroke 1.6 m/s (Shift 2.4,
# drains stamina), tread when idle, Ctrl dives briefly, climb out where the bank is under 1 m above the
# surface. Wheels wait at the bank and come back on the way out; 5 s of drips after. This file knows the water;
# what a rider does in it is in swimmer.gd, one for player 1 (`mine`) and one for every friend on the couch.
extends Node

const SWIMMER := preload("res://interact/swimmer.gd")
const RIVER_HALF := 7.0
const RIVER_DEPTH := 2.0
const RIVER_FLOW := 0.3        # m/s, gentle downstream drift
const LAKE_DEPTH := 3.0
const FIELD := preload("res://world/reedy_field.gd")
const POOL_BELOW := -10.0      # world height: the pools under the falls lie below it, everything above races toward a drop
const POOL_FLOW := 0.25        # m/s, south toward the bridge
const DROP_Z := 48.0           # upriver of here (the falls' frame) the river runs toward the brink
const SWIM_DEPTH := SWIMMER.SWIM_DEPTH
const GRID := 64.0

# The sheer face in falls_core.glb meets the deep pool without a shelf.
# The half-metre height grid interpolates its top across open water.
# This inset follows the water mesh clear of the granite, in world XZ.
const PLUNGE_EDGE := Rect2(12.5, 61.5, 11.1, 8.6)
const PLUNGE_LEVEL := -10.90  # falls_2026.py POOL
var _plunge_water := PackedVector2Array([
	Vector2(12.6, 61.6), Vector2(13.51, 61.6), Vector2(13.96, 62.43), Vector2(14.23, 66.08),
	Vector2(14.8, 67.18), Vector2(15.92, 68.49), Vector2(16.4, 68.83), Vector2(16.77, 68.92),
	Vector2(17.9, 68.91), Vector2(20.73, 68.7), Vector2(21.08, 68.57), Vector2(21.62, 68.22),
	Vector2(22.21, 67.34), Vector2(23.07, 65.19), Vector2(23.55, 66.2), Vector2(23.55, 70),
	Vector2(12.6, 70),
])

var ix: Node
var mine: RefCounted = SWIMMER.new(self, null)
var swimming: bool:            # player 1
	get: return mine.swimming
	set(on): mine.swimming = on
var last_dry: Vector3:
	get: return mine.last_dry
var splash_missing := false
var _friends := {}             # rider -> swimmer
var _segs := []                # [a, b, surf_a, surf_b]
var _seg_grid := {}            # Vector2i -> Array[int]
var _dsegs := []               # b39 fixup: the river segments under the no-swim drop zone (still_water_at only)
var _dseg_grid := {}
var _lakes := []               # [PackedVector2Array, Rect2, surface]
var _falls := Transform3D()
var _falls_inv := Transform3D()
var _has_falls := false

func tick(dt: float):
	if mine.p != ix.p:   # another game, another rider
		mine.forget()
		mine = SWIMMER.new(self, ix.p)
	mine.tick(dt)

# A friend on the couch (coop/coop.gd asks on every physics step).
func tick_friend(rider: CharacterBody3D, dt: float):
	if not ix.enabled or ix.world == null: return
	var friend: RefCounted = _friends.get(rider)
	if friend == null:
		friend = SWIMMER.new(self, rider)
		friend.prepare()
		_friends[rider] = friend
	friend.tick(dt)

# Out of the water where she is, before she is taken somewhere else or leaves the game.
func release(rider: Node3D):
	var who: RefCounted = mine if rider == mine.p else _friends.get(rider)
	if who and (who.swimming or who.clip_t > 0.0): who.leave(rider.global_position, false)

# A friend has gone home: his wheels do not stay at the bank.
func forget(rider: Node3D):
	if _friends.has(rider): _friends[rider].forget()
	_friends.erase(rider)

# Under the loading picture: what the first swim needs.
func prepare():
	if not ix.enabled or not ix._bind(): return
	if mine.p != ix.p: mine = SWIMMER.new(self, ix.p)
	mine.prepare()
	mine.prepare_body()

func _exit_tree():
	mine.forget()
	for friend: RefCounted in _friends.values(): friend.forget()

func bind():
	var w: Node3D = ix.world
	_segs.clear(); _seg_grid.clear(); _lakes.clear(); _dsegs.clear(); _dseg_grid.clear()
	_has_falls = w.falls != null or w.landmarks.has("falls_park")
	_falls = w.falls if w.falls != null else (w.landmarks.falls_park.transform if w.landmarks.has("falls_park") else Transform3D())
	_falls_inv = _falls.affine_inverse()
	_has_falls = _has_falls and FIELD.ready()
	for line in ix.main.wj.river:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if _drop(a) or _drop(b) or _in_falls(a) and _in_falls(b):  # the pools are their own volume
				if not (_in_falls(a) and _in_falls(b)):  # the reach above the falls: water to stand in, never to swim in
					_dsegs.append([a, b, w.terrain.height(a.x, a.y) + w.Y.river, w.terrain.height(b.x, b.y) + w.Y.river])
					var dr := Rect2(a, Vector2.ZERO).expand(b).grow(RIVER_HALF)
					for gx in range(floori(dr.position.x / GRID), floori(dr.end.x / GRID) + 1):
						for gz in range(floori(dr.position.y / GRID), floori(dr.end.y / GRID) + 1):
							_dseg_grid.get_or_add(Vector2i(gx, gz), []).append(_dsegs.size() - 1)
				continue
			# b40 HERO: the drawn river is flat across (world_builder.RIVER_FLAT): swim on its level, not the bed's
			var ya: float = w.river_level(a, b - a) if w.has_method("river_level") else w.terrain.height(a.x, a.y)
			var yb: float = w.river_level(b, b - a) if w.has_method("river_level") else w.terrain.height(b.x, b.y)
			_segs.append([a, b, ya + w.Y.river, yb + w.Y.river])
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(RIVER_HALF)
			for gx in range(floori(r.position.x / GRID), floori(r.end.x / GRID) + 1):
				for gz in range(floori(r.position.y / GRID), floori(r.end.y / GRID) + 1):
					_seg_grid.get_or_add(Vector2i(gx, gz), []).append(_segs.size() - 1)
	var polys := []
	for p in ix.main.wj.water:
		var pv := PackedVector2Array()
		pv.resize(p.size())
		for i in p.size():
			pv[i] = Vector2(p[i][0], p[i][1])
		polys.append(pv)
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://interact/lakes.json"))
	for l in extra.lakes:  # Furman Lake: not in world.json (OSM); drawn here with the world's water material
		var pts := PackedVector2Array()
		pts.resize(l.pts.size())
		for i in l.pts.size():
			pts[i] = Vector2(l.pts[i][0], l.pts[i][1])
		polys.append(pts)
		_lake_mesh(pts)
	for pts: PackedVector2Array in polys:
		if pts.size() < 3 or _in_falls(pts[0]):
			continue
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		_lakes.append([pts, r, w.terrain.lake_level(pts)])

func _lake_mesh(pts: PackedVector2Array):
	var lake_y: float = ix.world.terrain.lake_level(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, lake_y, pts[i].y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ix.world._water_mat()
	mi.name = "interact_lake"
	ix.world.add_child(mi)

func _local(at: Vector2) -> Vector2:  # the falls' own frame: x west, y upriver
	var l := _falls_inv * Vector3(at.x, _falls.origin.y, at.y)
	return Vector2(l.x, l.z)

func _in_falls(at: Vector2) -> bool:
	return _has_falls and FIELD.inside(_local(at))

func _drop(at: Vector2) -> bool:  # the falls and the river just above them
	var l := _local(at)
	return _has_falls and absf(l.x) < 60.0 and l.y > DROP_Z and l.y < 160.0

# The falls model's water at a spot, however deep: {level, depth} in world height, or {} where it is dry. Its river runs on
# past its own ground at both ends; there it lies on the terrain like any other reach, so its depth is taken from the shore.
func _falls_water(l: Vector2) -> Dictionary:
	var level := FIELD.water(l) if _has_falls else NAN
	if is_nan(level):
		return {}
	var bed := FIELD.top(l)
	if is_nan(bed):
		var shore := 0
		while shore < 3 and range(8).all(func(k): return not is_nan(FIELD.water(l + Vector2.from_angle(k * TAU / 8.0) * (shore + 1.0)))):
			shore += 1
		bed = level - RIVER_DEPTH * shore / 3.0
	return {"level": level + _falls.origin.y, "depth": maxf(0.0, level - bed)}

# {depth, surface, current (Vector2 m/s), kind: none|river|lake|pool|drop}
func water_at(at: Vector2) -> Dictionary:
	var none := {"depth": 0.0, "surface": -INF, "current": Vector2.ZERO, "kind": "none"}
	if _segs.is_empty() and ix and ix.world == null:  # b36: headless Interact starts disabled (never bound): bind on first query
		ix._bind()
	if _has_falls:
		var l := _local(at)
		if FIELD.inside(l):
			var pool := _falls_water(l)
			if not pool.is_empty() and pool.level > POOL_BELOW:
				none.kind = "drop"
				return none
			if PLUNGE_EDGE.has_point(at) and (pool.is_empty() or pool.depth <= SWIM_DEPTH) \
					and Geometry2D.is_point_in_polygon(at, _plunge_water):
				pool = {"level": PLUNGE_LEVEL, "depth": PLUNGE_LEVEL - (_falls.origin.y + FIELD.ground(l))}
			if pool.is_empty():
				return none
			return {"depth": pool.depth, "surface": pool.level, "current": Vector2(0, POOL_FLOW), "kind": "pool"}
		if _drop(at):
			none.kind = "drop"
			return none
	var best := RIVER_HALF
	var hit := {}
	for i in _seg_grid.get(Vector2i((at / GRID).floor()), []):
		var s: Array = _segs[i]
		var q := Geometry2D.get_closest_point_to_segment(at, s[0], s[1])
		var d := q.distance_to(at)
		if d < best:
			best = d
			var u := q.distance_to(s[0]) / maxf(s[0].distance_to(s[1]), 0.01)
			var dir: Vector2 = (s[1] - s[0]).normalized() * (1.0 if s[2] >= s[3] else -1.0)
			hit = {"depth": RIVER_DEPTH * (1.0 - pow(d / RIVER_HALF, 2.0)), "surface": lerpf(s[2], s[3], u), "current": dir * RIVER_FLOW, "kind": "river"}
	if hit:
		return hit
	for lk in _lakes:
		if lk[1].has_point(at) and Geometry2D.is_point_in_polygon(at, lk[0]):
			var edge := INF
			var pts: PackedVector2Array = lk[0]
			for i in pts.size():
				edge = minf(edge, Geometry2D.get_closest_point_to_segment(at, pts[i], pts[(i + 1) % pts.size()]).distance_to(at))
			return {"depth": minf(LAKE_DEPTH, edge * 0.5), "surface": lk[2], "current": Vector2.ZERO, "kind": "lake"}
	return none

# b39 fixup: water_at() for "is this spot in the water", not "can I swim here" (world_builder._wet_at for spawns and
# fast travel, content._dry for NPCs). water_at() reports the falls and the Reedy's reach above them as "drop" with no
# depth, so the swim logic never enters them; here they get their real water: the falls model's own (kind "cascade"), and
# further up the river centerline's like any other reach (kind "reach"). Banks, lawns and decks in the drop zone stay
# "drop" / shallow. Never use this for swimming.
func still_water_at(at: Vector2) -> Dictionary:
	var q := water_at(at)
	if q.kind != "drop":
		return q
	var l := _local(at)
	var falls_water := _falls_water(l)
	if not falls_water.is_empty():
		return {"depth": falls_water.depth, "surface": falls_water.level, "current": Vector2.ZERO, "kind": "cascade"}
	if FIELD.inside(l):
		return q
	var best := RIVER_HALF
	var hit := {}
	for i in _dseg_grid.get(Vector2i((at / GRID).floor()), []):
		var s: Array = _dsegs[i]
		var c := Geometry2D.get_closest_point_to_segment(at, s[0], s[1])
		var d := c.distance_to(at)
		if d < best:
			best = d
			var u := c.distance_to(s[0]) / maxf(s[0].distance_to(s[1]), 0.01)
			hit = {"depth": RIVER_DEPTH * (1.0 - pow(d / RIVER_HALF, 2.0)), "surface": lerpf(s[2], s[3], u), "current": Vector2.ZERO, "kind": "reach"}
	return hit if hit else q
