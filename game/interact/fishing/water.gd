extends RefCounted
# Where a line can go from here. The river, the pools of Falls Park and every pond are known to interact/swim.gd; this looks
# a few metres ahead of somebody who stands still, first the way she looks, then round about her.
const CELL := 64.0
const TURNS := [0.0, .35, -.35, .75, -.75, 1.2, -1.2, 1.75, -1.75, 2.4, -2.4, PI]
const REACH := [6.0, 7.5, 4.6, 9.0, 10.5, 12.0, 3.5]     # m: over a high bank the line has to go farther out
const DEEP := .45              # m of water under the float
const UP := 8.0                # m above the water at most: every bank, and the low bridges
const LAKE_M2 := 24000.0       # smaller ones are ponds
const FURMAN := Vector2(-3594, -9132)

var swim: Node
var _ponds := {}               # cell -> which of swim._lakes reach into it
var _kinds: Array[String] = []

func known() -> bool:
	return not _kinds.is_empty()

# Once the world stands: which pond lies where, so that nobody has to ask seven hundred of them.
func learn(swim_: Node):
	swim = swim_
	_ponds.clear()
	_kinds.clear()
	for i in swim._lakes.size():
		var rect: Rect2 = swim._lakes[i][1]
		_kinds.append("furman" if rect.has_point(FURMAN) else "lake" if rect.get_area() > LAKE_M2 else "pond")
		var a := Vector2i((rect.position / CELL).floor())
		var b := Vector2i((rect.end / CELL).floor())
		for x in range(a.x, b.x + 1):
			for y in range(a.y, b.y + 1): _ponds.get_or_add(Vector2i(x, y), []).append(i)

# {depth, surface, place}: place is river, falls, lake, pond or furman; {} on dry land and where the water falls.
func at(q: Vector2) -> Dictionary:
	if swim._has_falls and (swim.FIELD.inside(swim._local(q)) or swim._drop(q)):
		var w: Dictionary = swim.still_water_at(q)
		if w.kind == "pool": return {"depth": w.depth, "surface": w.surface, "place": "falls"}
		return {"depth": w.depth, "surface": w.surface, "place": "river"} if w.kind == "reach" else {}
	var cell := Vector2i((q / CELL).floor())
	var best: float = swim.RIVER_HALF
	var found := {}
	for i in swim._seg_grid.get(cell, []):
		var s: Array = swim._segs[i]
		var c := Geometry2D.get_closest_point_to_segment(q, s[0], s[1])
		var d := c.distance_to(q)
		if d >= best: continue
		best = d
		found = {"depth": swim.RIVER_DEPTH * (1.0 - pow(d / swim.RIVER_HALF, 2.0)), "surface": lerpf(s[2], s[3], c.distance_to(s[0]) / maxf(s[0].distance_to(s[1]), .01)), "place": "river"}
	if found: return found
	for i in _ponds.get(cell, []):
		var lake: Array = swim._lakes[i]
		if not lake[1].has_point(q) or not Geometry2D.is_point_in_polygon(q, lake[0]): continue
		var edge := INF
		var shore: PackedVector2Array = lake[0]
		for k in shore.size(): edge = minf(edge, Geometry2D.get_closest_point_to_segment(q, shore[k], shore[(k + 1) % shore.size()]).distance_squared_to(q))
		return {"depth": minf(swim.LAKE_DEPTH, sqrt(edge) * .5), "surface": lake[2], "place": _kinds[i]}
	return {}

func near(q: Vector2) -> bool:
	if swim == null: return false      # the first moments of a game: nobody knows the ponds yet
	if swim._has_falls and swim._local(q).length() < 260.0: return true
	for x in [-9.0, 9.0]:
		for y in [-9.0, 9.0]:
			var cell := Vector2i(((q + Vector2(x, y)) / CELL).floor())
			if swim._seg_grid.has(cell) or _ponds.has(cell): return true
	return false

# The best place for the float: {at, place, dir}, or {} where there is none.
func spot(p: CharacterBody3D) -> Dictionary:
	var here := Vector2(p.global_position.x, p.global_position.z)
	if not near(here): return {}
	var under := at(here)
	if not under.is_empty() and under.depth > .3 and p.global_position.y < under.surface + .15: return {}      # she stands in it
	var fwd := -p.global_basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	for turn in TURNS:
		var dir := Vector3(-sin(yaw + turn), 0, -cos(yaw + turn))
		for r in REACH:
			var q: Vector2 = here + Vector2(dir.x, dir.z) * r
			var w := at(q)
			if w.is_empty() or w.depth < DEEP: continue
			var down: float = p.global_position.y - w.surface
			if down < -.25 or down > UP: continue
			var to := Vector3(q.x, w.surface, q.y)
			if _free(p, dir, to): return {"at": to, "place": w.place, "dir": dir}
	return {}

# Nothing between the tip of the rod and the float, and nothing just in front of her.
func _free(p: CharacterBody3D, dir: Vector3, to: Vector3) -> bool:
	var space := p.get_world_3d().direct_space_state
	var head := p.global_position + Vector3.UP * 1.75
	var tip := head + dir * 1.15 + Vector3.UP * .35
	for way in [[head, tip], [tip, to + Vector3.UP * .10]]:
		var ray := PhysicsRayQueryParameters3D.create(way[0], way[1])
		ray.exclude = [p.get_rid()]
		if not space.intersect_ray(ray).is_empty(): return false
	return true

# Is this still wet enough while a fish pulls to one side?
func wet(q: Vector3) -> bool:
	return float(at(Vector2(q.x, q.z)).get("depth", 0.0)) > .3
