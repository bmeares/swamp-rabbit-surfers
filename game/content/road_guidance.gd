extends RefCounted
# Survey connections only; no planar intersection shortcuts under bridges.
# b33 (Bennett: "the blue direction arrows keep glitching and moving"): the route is kept while the player is on it
# (hysteresis) instead of being re-solved from the nearest graph node every second the player had moved 8 m (each
# re-solve could start the path at a different node, flip it to a parallel street, and moved every arrow); it is
# re-solved only when the goal moves, or the player has been well off it for a while. The player's place on the route
# is tracked as an arc length (`progress`) searched in a window round the last segment, so it never jumps to a later
# leg of the route that passes nearby. `sample(s)` gives a point and a smoothed heading at any arc length, which
# ui/mission_guide.gd uses to pin its arrows to the route itself.
const OFF_ROUTE_M := 22.0      # farther than this from the route ...
const OFF_ROUTE_S := 1.5       # ... for this long: re-solve
const RESOLVE_COOLDOWN_S := 2.0
var graph := AStar2D.new()
# b39: the same graph with every point off the Swamp Rabbit Trail costing TRAIL_PENALTY times as much, for mission
# steps marked "guide": "trail" (content.gd prefers_trail): the route rides the SRT, not the parallel streets.
var trail_graph := AStar2D.new()
const TRAIL_PENALTY := 3.0
const TRAIL_NAMES := ["Swamp Rabbit Trail", "Falls Park"]
const UNDER_NAMES := ["Swamp Rabbit Trail", "Falls Park", "Japanese Dogwood Lane"]
const HEIGHT_MATCH_M := 3.5
const GRID_M := 32.0
const TD_STAGE_LAWN := Vector2(-74.8, -176.7)
var on_trail := false             # the current route was solved on trail_graph
var next_turn_m := INF            # b39: metres to the next street change along the route (INF: none / no route)
var streets := {}
var names: Array = []
var points := PackedVector2Array()
var _trail_ids := {}
var _trail_pts := {}
var _under_ids := {}
var _under_pts := {}
var _grid := {}
var _path_y := PackedFloat32Array()
var _origin_y := NAN
var _goal_y := NAN
var thread: Thread
var path := PackedVector2Array()
var path_ids := PackedInt64Array()
var cum := PackedFloat32Array()   # arc length at each path vertex
var version := 0                  # bumped whenever `path` is replaced
var reroutes := 0
var progress := 0.0               # the player's arc length along `path`
var off_route := 0.0              # metres from the route
var destination := Vector2.INF
var origin := Vector2.INF
var elapsed := 0.0
var _off_t := 0.0
var ready := false
var remaining := 0.0
var current_index := 0
var instruction := ""
# b36: the final approach is latched. A goal far from its nearest graph node (the TD Stage lawn is 48 m from SRT node
# 46778) used to flip the aim between the goal (within 9 m of the route end) and the route (more than 12 m off it):
# the arrows swung back and forth and the Knox ride bot circled. Once latched, the aim stays on the goal and the
# off-route re-solve is skipped; it unlatches only if the rider ends up well away (> FINAL_LOST_M from the goal and
# farther than when it latched), so a wrong-way rider is still routed again.
const FINAL_LOST_M := 60.0
var _final := false
var _final_d := 0.0
# The next stop is often just across a lawn while the streets lead round the whole block. When the road makes no sense,
# content/lawn_way.gd looks for the short way over open ground, and then arrows, map and distance all follow that. It is
# only chosen when a route is solved, and once chosen it stays for this stop as long as she is anywhere near, so the
# arrows never swing between the lawn and the street.
const LAWN_WAY = preload("res://content/lawn_way.gd")
const OVERPASSES = preload("res://world/laurens_trail.gd")
const VERDAE = preload("res://world/verdae_trail.gd")
const LAWN_M := 260.0          # no farther than this
const LAWN_DETOUR := 1.8       # the road is this many times longer than the straight line ...
const LAWN_DETOUR_M := 40.0    # ... plus this much
const LAWN_MS := 1.5           # of looking per frame
const WALL_AHEAD_M := 40.0     # solid things only exist near her, so the way ahead is looked at again while she walks
const WALL_SIDES := [-3.0, -1.5, 0.0, 1.5, 3.0]  # m: a tree or a parked car is walked around, a wall this wide is not
var lawn := false              # the current route is the short way
var _way: RefCounted           # still looking for it
var _walls := 0                # how often a wall has turned up on the way to this stop
var _wall_t := 0.0
func _init():
	thread = Thread.new()
	thread.start(_build)
func _build():
	var data: Dictionary = JSON.parse_string(preload("res://packed_json.gd").read("res://data/story_routes.json").get_string_from_utf8())
	preload("res://world/unity_trail_bridges.gd").reroute_guide(data)  # over Willard Street's 2026 bridge
	OVERPASSES.reroute_guide(data)
	VERDAE.reroute_guide(data)
	graph.reserve_space(data.points.size()+96)
	for i in data.points.size():
		var p := Vector2(data.points[i][0],data.points[i][1])
		points.append(p)
		graph.add_point(i,p)
	var count:=points.size()
	preload("res://content/bakery.gd").walks(data,graph)
	preload("res://content/green_walks.gd").walks(data,graph)
	_td_stage_walk(data,graph)
	names=data.names
	for i in range(count,data.points.size()):
		var p:=Vector2(data.points[i][0],data.points[i][1])
		points.append(p)
		graph.add_point(i,p)
	for i in points.size():
		var p := points[i]
		_grid.get_or_add(Vector2i(floori(p.x / GRID_M), floori(p.y / GRID_M)), []).append(i)
	for i in names.size():
		if str(names[i]) in TRAIL_NAMES: _trail_ids[i] = true
		if str(names[i]) in UNDER_NAMES: _under_ids[i] = true
	for e in data.edges:
		graph.connect_points(int(e[0]),int(e[1]))
		streets[Vector2i(e[0],e[1])] = int(e[2])
		streets[Vector2i(e[1],e[0])] = int(e[2])
		if _trail_ids.has(int(e[2])): _trail_pts[int(e[0])] = true; _trail_pts[int(e[1])] = true
		if _under_ids.has(int(e[2])): _under_pts[int(e[0])] = true; _under_pts[int(e[1])] = true
	trail_graph.reserve_space(points.size())
	for i in points.size(): trail_graph.add_point(i, points[i], 1.0 if _trail_pts.has(i) else TRAIL_PENALTY)
	for e in data.edges: trail_graph.connect_points(int(e[0]),int(e[1]))

# East-bank TD Stage walk (Japanese Dogwood Lane -> falls_district.json gis_441_0 -> TD Stage east lawn).
# Deduplicates cleanly once story_routes.json includes it from build_story_routes.py.
func _td_stage_walk(data: Dictionary, streets_graph: AStar2D):
	var near := streets_graph.get_closest_point(TD_STAGE_LAWN)
	if near >= 0 and streets_graph.get_point_position(near).distance_to(TD_STAGE_LAWN) < 5.0: return
	var raw := FileAccess.get_file_as_string("res://data/falls_district.json")
	if raw == "": return
	var fd = JSON.parse_string(raw)
	if not (fd is Dictionary): return
	var p441: Array = []
	for entry in fd.get("paths", []):
		if entry is Dictionary and str(entry.get("id", "")) == "gis_441_0":
			p441 = entry.get("pts", [])
			break
	if p441.is_empty(): return
	var jdl_id: int = data.names.find("Japanese Dogwood Lane")
	if jdl_id < 0: return
	var jdl_pts := {}
	for e in data.edges:
		if int(e[2]) == jdl_id:
			jdl_pts[int(e[0])] = true
			jdl_pts[int(e[1])] = true
	var best_d := INF
	var best_j := -1
	var best_i := -1
	for j: int in jdl_pts:
		var jp := points[j]
		for i in p441.size():
			var d := jp.distance_to(Vector2(float(p441[i][0]), float(p441[i][1])))
			if d < best_d:
				best_d = d; best_j = j; best_i = i
	if best_j < 0 or best_d > 6.0: return
	var label: int = data.names.find("Falls Park")
	if label < 0:
		label = data.names.size()
		data.names.append("Falls Park")
	var tail: Array = p441.slice(best_i)
	var last_pt := Vector2(float(tail[-1][0]), float(tail[-1][1]))
	var mid := last_pt.lerp(TD_STAGE_LAWN, 0.5)
	tail.append([snappedf(mid.x, 0.1), snappedf(mid.y, 0.1)])
	tail.append([TD_STAGE_LAWN.x, TD_STAGE_LAWN.y])
	var prev := best_j
	for pt in tail:
		var pid: int = data.points.size()
		data.points.append([snappedf(float(pt[0]), 0.1), snappedf(float(pt[1]), 0.1)])
		data.edges.append([prev, pid, label])
		prev = pid

func _world() -> Node:
	var main := _main()
	return main.get_node_or_null("World") if main else null

func _point_y(id: int, w: Node) -> float:
	return w.ground_y(points[id], _under_pts.has(id))

func _closest_point(p: Vector2, p_y := NAN) -> int:
	var best := graph.get_closest_point(p)
	if best < 0 or not is_finite(p_y): return best
	var w := _world()
	if w == null or not w.has_method("ground_y"): return best
	var by := _point_y(best, w)
	if is_finite(by) and absf(by - p_y) <= HEIGHT_MATCH_M: return best
	var best_score := p.distance_to(points[best]) + (absf(by - p_y) * 12.0 if is_finite(by) else 0.0)
	var cx := floori(p.x / GRID_M)
	var cz := floori(p.y / GRID_M)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			for id: int in _grid.get(Vector2i(cx + dx, cz + dz), []):
				var d := p.distance_to(points[id])
				if d >= best_score: continue
				var y := _point_y(id, w)
				var dy := absf(y - p_y) if is_finite(y) else 0.0
				var score := d + (0.0 if dy <= HEIGHT_MATCH_M else dy * 12.0)
				if score < best_score:
					best_score = score
					best = id
	return best

func _solve(at: Vector2, goal: Vector2, at_y := NAN, goal_y := NAN):
	elapsed = RESOLVE_COOLDOWN_S
	var near_before := destination.distance_to(goal)
	var kept := lawn and near_before < 20.0  # a neighbor who strolls on: the same kind of way as before
	if near_before > 3.0: _walls = 0
	lawn = false
	_way = null
	origin = at
	destination = goal
	_origin_y = at_y
	_goal_y = goal_y
	current_index = 0
	_off_t = 0.0
	_wall_t = 1.0
	_final = false
	path.clear()
	path_ids.clear()
	cum.clear()
	_path_y.clear()
	var a := _closest_point(at, at_y)
	var b := _closest_point(goal, goal_y)
	on_trail = _wants_trail(goal)
	if a>=0 and b>=0 and at.distance_to(points[a])<180 and goal.distance_to(points[b])<400:
		path_ids = (trail_graph if on_trail else graph).get_id_path(a,b)
		for id in path_ids: path.append(points[id])
	_seek_lawn(at, goal, 0.7 if kept else 1.0)
	_measure()
	reroutes += 1
	progress = 0.0
	_project(at, true, at_y)

# Is the stop near enough to walk over, while the streets go a long way round (or do not go there at all)?
func _seek_lawn(at: Vector2, goal: Vector2, ease: float):
	var straight := at.distance_to(goal)
	if straight < 15.0 or straight > LAWN_M or _walls > 3: return
	if on_trail: ease *= 2.0  # a ride that is about the trail leaves it only for real nonsense
	var by_road := INF
	if path.size() > 1:
		by_road = at.distance_to(path[0]) + path[-1].distance_to(goal)
		for i in path.size() - 1: by_road += path[i].distance_to(path[i + 1])
	if by_road <= (straight * LAWN_DETOUR + LAWN_DETOUR_M) * ease: return
	# The lawn search sees flat, walkable asphalt under a trail bridge.
	# Keep the bridge route between opposite sides of Haywood or Laurens.
	for id in path_ids:
		if _under_pts.has(id) and (OVERPASSES.above_road(points[id]) or VERDAE.above_road(points[id])): return
	var main := _main()
	var w: Node = main.get_node_or_null("World") if main else null
	if w == null or not w.has_method("ground_y"): return
	var ix := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Interact")
	_way = LAWN_WAY.new(w, ix.get("swim") if ix else null, main.me() as CollisionObject3D, at, goal, minf(by_road * 0.7, straight * 2.5 + 80.0))

# A little per frame. While it looks, the beacon alone shows the direction (show_arrows): no road arrows that turn round.
func look_for_lawn(ms := LAWN_MS):
	if _way == null: return
	_way.work(ms)
	if not _way.finished: return
	if _way.path.size() > 1:
		lawn = true
		path = _way.path
		path_ids.clear()
		cum.clear()
		current_index = 0
		_measure()
		_project(origin, true, _origin_y)
	_way = null

func looking() -> bool:
	return _way != null

# A wall that turns up once she is near: look for another way from here, a few times, then it is the streets.
func _look_ahead(at: Vector2, goal: Vector2, dt: float, at_y := NAN, goal_y := NAN):
	_wall_t -= dt
	if _wall_t > 0.0 or off_route > 6.0: return
	_wall_t = 1.0
	var left := minf(WALL_AHEAD_M, length() - progress - 6.0)
	for i in int(left / 4.0):
		if not _wall_between(_at(progress + i * 4.0), _at(progress + i * 4.0 + 4.0)): continue
		_walls += 1
		_solve(at, goal, at_y, goal_y)
		return

func _wall_between(a: Vector2, b: Vector2) -> bool:
	var main := _main()
	var p := main.me() as CollisionObject3D if main and main.has_method("me") else null
	if p == null or not p.is_inside_tree(): return false
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var side := (b - a).normalized().orthogonal()
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = p.collision_mask
	ray.exclude = [p.get_rid()]
	for off: float in WALL_SIDES:
		ray.from = main.ground(a + side * off) + Vector3.UP * 0.9
		ray.to = main.ground(b + side * off) + Vector3.UP * 0.9
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or not hit.collider is StaticBody3D or hit.normal.y > 0.6: return false
	return true

func _main() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Main") if tree else null

func _wants_trail(goal: Vector2) -> bool:
	var main := _main()
	return main != null and main.get("content") != null and main.content.has_method("prefers_trail") and main.content.prefers_trail(goal)

# Closest point of the route to `at`, searched near the last known segment unless `full` (or that search is far off).
func _project(at: Vector2, full := false, at_y := NAN) -> Vector2:
	if path.size() < 2:
		off_route = INF
		return at
	var use_y := is_finite(at_y) and not lawn
	if use_y and _path_y.size() != path.size(): _fill_path_y()
	use_y = use_y and _path_y.size() == path.size()
	var lo := 0 if full else maxi(0, current_index - 4)
	var hi := path.size() - 1 if full else mini(path.size() - 1, current_index + 40)
	var best := INF
	var index := current_index
	var projected := path[0]
	var any_best := INF
	var any_index := current_index
	var any_projected := path[0]
	var any_dy := 0.0
	for pass_i in 2:
		for i in range(lo, hi):
			var q := Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1])
			# Stay on the current leg: penalize backward jumps and large forward skips (e.g. a bridge deck
			# over a later underpass leg on the same route).
			var penalty := 0.0
			if i < current_index:
				penalty = 4.0 * float(current_index - i)
			elif not full and not lawn and i > current_index:
				var ahead_m := maxf(0.0, cum[i] - maxf(progress, cum[current_index]))
				if ahead_m > 40.0:
					var extra := ahead_m - 40.0
					penalty += extra * extra * 0.15
				var jump := i - current_index
				if jump > 6:
					penalty += 1.5 * float(jump - 6)
			var d := at.distance_squared_to(q) + penalty
			if use_y:
				var seg_len := path[i].distance_to(path[i + 1])
				var t := clampf(path[i].distance_to(q) / seg_len, 0.0, 1.0) if seg_len > 1e-4 else 0.0
				var seg_y := lerpf(_path_y[i], _path_y[i + 1], t)
				var dy := absf(seg_y - at_y) if is_finite(seg_y) else 0.0
				if dy > HEIGHT_MATCH_M:
					var ad := d + dy * dy * 4.0
					if ad < any_best:
						any_best = ad; any_index = i; any_projected = q; any_dy = dy
					continue
			if d < best: best = d; index = i; projected = q
		if sqrt(best) < OFF_ROUTE_M or (lo == 0 and hi == path.size() - 1): break
		lo = 0; hi = path.size() - 1  # lost the thread: search the whole route
	if best < INF:
		current_index = index
		off_route = at.distance_to(projected)
	else:
		current_index = any_index
		projected = any_projected
		off_route = maxf(at.distance_to(projected), any_dy * 4.0)
	progress = cum[current_index] + path[current_index].distance_to(projected)
	return projected

func _fill_path_y():
	_path_y.clear()
	if path.is_empty(): return
	var w := _world()
	if w == null or not w.has_method("ground_y"): return
	_path_y.resize(path.size())
	if path_ids.size() == path.size():
		for i in path.size(): _path_y[i] = _point_y(path_ids[i], w)
	else:
		for i in path.size(): _path_y[i] = w.ground_y(path[i], on_trail)

func _measure():
	var s := 0.0
	for i in path.size():
		if i > 0: s += path[i-1].distance_to(path[i])
		cum.append(s)
	_fill_path_y()
	version += 1

# The line a riding companion actually follows may go underneath the
# nearest road. Use its geometry for both map scales and the distance.
func follow_trail(at: Vector2, route: PackedVector2Array) -> Vector2:
	if route.size()<2: return at
	if not ready:
		if thread.is_alive(): return route[-1]
		thread.wait_to_finish()
		ready = true
	if path.is_empty() or not path_ids.is_empty() or destination!=route[-1]:
		destination = route[-1]
		origin = route[0]
		path = route.duplicate()
		path_ids.clear()
		cum.clear()
		current_index = 0
		on_trail = true
		lawn = false
		_final = false
		next_turn_m = INF
		_measure()
	var closest := _project(at)
	remaining = off_route + cum[-1] - progress
	instruction = "Back to the trail" if off_route>10. else "Ride with Mary"
	return closest if off_route>10. else _at(progress+10.)

func update(at: Vector2, goal: Vector2, dt: float, at_y := NAN, goal_y := NAN) -> Vector2:
	if not ready:
		if thread.is_alive(): return goal
		thread.wait_to_finish()
		ready = true
	elapsed -= dt
	var goal_moved := destination.distance_to(goal) > 3.0 or (is_finite(goal_y) and is_finite(_goal_y) and absf(goal_y - _goal_y) > HEIGHT_MATCH_M)
	if goal_moved or (path.size()>=2 and path_ids.is_empty() and not lawn):
		_solve(at, goal, at_y, goal_y)
	elif path.size() < 2:
		if elapsed<=0 and origin.distance_to(at)>8: _solve(at, goal, at_y, goal_y)  # no route yet: retry as the player moves
	else:
		_project(at, false, at_y)
		if _final:
			var gd := at.distance_to(goal)
			if gd > FINAL_LOST_M and gd > _final_d + 5.0: _final = false  # rode away: route again
		_off_t = _off_t + dt if off_route > OFF_ROUTE_M and not _final else 0.0
		if _off_t > OFF_ROUTE_S and elapsed <= 0 and not _final:
			# re-solve only if it would change something: the road node nearest the player is not on this route (in a
			# park 40 m from any street the route still starts at that street: re-solving would just churn)
			var a := _closest_point(at, at_y)
			var w := _world()
			var check_y := at_y if a >= 0 and is_finite(at_y) and w != null and w.has_method("ground_y") and absf(_point_y(a, w) - at_y) <= HEIGHT_MATCH_M else NAN
			if lawn or (a >= 0 and _dist_to_path(points[a], check_y) > 6.0): _solve(at, goal, at_y, goal_y)
			else: elapsed = RESOLVE_COOLDOWN_S; _off_t = 0.0
		if lawn: _look_ahead(at, goal, dt, at_y, goal_y)
	look_for_lawn()
	remaining = at.distance_to(goal)
	instruction = "Head to the beacon"
	var same_level := not (is_finite(at_y) and is_finite(goal_y) and absf(at_y - goal_y) > HEIGHT_MATCH_M)
	if path.size()<2 or (same_level and at.distance_to(goal)<15) or looking(): return goal
	if lawn:
		remaining = off_route + length() - progress
		instruction = "Straight across"
		return _at(progress + 12.0)
	var index := current_index
	var projected := sample(progress)[0] as Vector2
	# latch at the route's end, or on its last leg once the rider is already nearer the goal than the route's end is
	# (cutting across toward a beacon that sits off the graph must not be pulled back to the trail).
	# Compare height with the route end (_path_y[-1]) so goals above/below the trail end (e.g. Furman bell tower,
	# falls overlooks) still latch, while a rider on a bridge deck above an underpass route end does not.
	var end_y: float = _path_y[-1] if _path_y.size() == path.size() and not _path_y.is_empty() else NAN
	var at_end_level := not (is_finite(at_y) and is_finite(end_y) and absf(at_y - end_y) > HEIGHT_MATCH_M)
	if _final or (at_end_level and index >= path.size()-2 and (at.distance_to(path[-1])<9 or at.distance_to(goal) < path[-1].distance_to(goal))):
		if not _final: _final_d = at.distance_to(goal)
		_final = true
		instruction = "Final approach · follow the beacon"
		return goal
	remaining = at.distance_to(projected)+projected.distance_to(path[index+1])+path[-1].distance_to(goal)
	remaining += cum[-1] - cum[index+1]
	var street: String = names[streets.get(Vector2i(path_ids[index],path_ids[index+1]),0)]
	instruction = "Follow " + street
	# Show the next street change and its left/right turn, measured along the route.
	var turn_distance := projected.distance_to(path[index+1])
	next_turn_m = INF
	for i in range(index+1,path.size()-1):
		var next: String = names[streets.get(Vector2i(path_ids[i],path_ids[i+1]),0)]
		if next!=street:
			var cross := (path[i]-path[i-1]).cross(path[i+1]-path[i])
			var verb := "Right" if cross>0.15 else "Left" if cross<-.15 else "Continue"
			instruction = "%s in %s · %s" % [verb,preload("res://ui/units.gd").distance(turn_distance),next]
			next_turn_m = turn_distance
			break
		turn_distance += path[i].distance_to(path[i+1])
	# Aim at the next road bend, never the far destination through a building.
	if at.distance_to(projected)>12: return projected
	return path[index+1] if projected.distance_to(path[index+1])>7 else path[mini(index+2,path.size()-1)]

# b39 difficulty: lighter guidance on Hard. The ground arrows show near the start of a route, within 120 m of a turn,
# whenever the rider is off the route, and for the final approach; on a long straight they rest (the beacon, the map
# route and the turn instruction always stay). Easy and Medium always show them.
func show_arrows(level: int) -> bool:
	if looking(): return false
	if level < 2 or not ready or path.size() < 2: return true
	return progress < 60.0 or off_route > 12.0 or next_turn_m < 120.0 or _final or remaining < 120.0

func is_trail_at(s: float) -> bool:
	if path.size() < 2: return false
	if path_ids.size() != path.size(): return on_trail
	var i := _seg(clampf(s, 0.0, length()))
	return _under_ids.has(streets.get(Vector2i(path_ids[i], path_ids[i + 1]), -1))

func _dist_to_path(q: Vector2, q_y := NAN) -> float:
	var use_y := is_finite(q_y) and _path_y.size() == path.size()
	var best := INF
	for i in path.size() - 1:
		var p := Geometry2D.get_closest_point_to_segment(q, path[i], path[i + 1])
		if use_y:
			var seg_len := path[i].distance_to(path[i + 1])
			var t := clampf(path[i].distance_to(p) / seg_len, 0.0, 1.0) if seg_len > 1e-4 else 0.0
			var seg_y := lerpf(_path_y[i], _path_y[i + 1], t)
			if is_finite(seg_y) and absf(seg_y - q_y) > HEIGHT_MATCH_M: continue
		best = minf(best, q.distance_squared_to(p))
	return sqrt(best) if best < INF else INF

func length() -> float:
	return cum[-1] if cum.size() > 0 else 0.0

# [point, unit heading] at arc length s; the heading is the chord over +-smooth metres, so it turns gradually round a
# bend instead of snapping at the vertex.
func sample(s: float, smooth := 0.0) -> Array:
	if path.size() < 2:
		return [path[0] if path.size() == 1 else Vector2.ZERO, Vector2.UP]
	var p := _at(s)
	var a := _at(s - maxf(smooth, 0.5))
	var b := _at(s + maxf(smooth, 0.5))
	var d := b - a
	if d.length_squared() < 1e-6:
		var i := _seg(s)
		d = path[i + 1] - path[i]
	return [p, d.normalized() if d.length_squared() > 1e-9 else Vector2.UP]

func _seg(s: float) -> int:  # the segment holding arc length s (binary search on cum)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s: lo = mid
		else: hi = mid
	return clampi(lo, 0, path.size() - 2)

func _at(s: float) -> Vector2:
	s = clampf(s, 0.0, length())
	var i := _seg(s)
	var L := cum[i + 1] - cum[i]
	return path[i] if L < 1e-5 else path[i].lerp(path[i + 1], (s - cum[i]) / L)

func shutdown():
	if thread and thread.is_started(): thread.wait_to_finish()
