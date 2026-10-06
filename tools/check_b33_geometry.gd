# b33 geometry check (Bennett 2026-10-04):
#  1. "On Main Street by Falls Park, remove the concrete bollards and semicircle in the middle of the roadway": nothing
#     but road stands in the S Main St carriageway by Falls Park (no prop / obstacle collider above the road surface), and
#     no street-furniture prop stands in any carriageway near Falls Park / downtown.
#  2. "Add Furman College Way": the closed-to-car lane exists in world.json end to end (SRT in Falls Park -> the Howe St
#     roundabout), is drawn as a carriageway the whole way, is walkable by the player capsule (every 0.5 m step below the
#     foot / wheel step heights, grade and cross slope sane, standing clearance) and gets no traffic.
#  3. The guidance graph (story_routes.json) has Furman College Way joined at both ends and a Falls Park connector from
#     S Main St, and the McHan St pizza route from Main St Mike's Pizza exists (also when it is forced through the park).
# Run (fresh user dir): XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b33_geometry.gd
extends SceneTree
const GROUND_RAY = preload("res://world/ground_ray.gd")
const STEP_FOOT := 0.35
const STEP_WHEEL := 0.25
var failures: Array[String] = []
var host: Node
var world: Node
var player: Node

func check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func _settle_at(xz: Vector2, frames := 40) -> void:
	var g: Vector3 = host.ground(xz)
	player.global_position = g + Vector3.UP * 0.2
	world.terrain.cam.global_position = g + Vector3.UP * 2.0
	world.stream([xz], -1)
	for i in frames:
		await physics_frame

func _ground_hit(space: PhysicsDirectSpaceState3D, xz: Vector2, top: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(xz.x, top, xz.y), Vector3(xz.x, top - 30.0, xz.y), 1)
	ray.exclude = [player.get_rid()]
	return GROUND_RAY.intersect(space, ray)

func _box_clear(space: PhysicsDirectSpaceState3D, at: Vector3, size: Vector3) -> Array:
	var box := BoxShape3D.new()
	box.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	q.transform.origin = at
	return space.intersect_shape(q, 4)

func _what(hit: Dictionary) -> String:  # collider path, and for a compound body the hit shape's node, position and size
	var col = hit.get("collider")
	if col == null:
		return "?"
	var out := str(col.get_path())
	if col is CollisionObject3D:
		var so = col.shape_owner_get_owner(col.shape_find_owner(int(hit.get("shape", 0))))
		if so is CollisionShape3D:
			out += " shape %s at %s %s" % [so.name, so.global_position, so.shape.size if so.shape is BoxShape3D else so.shape]
	return out

func _poly(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in arr:
		out.append(Vector2(float(q[0]), float(q[1])))
	return out

func _along(line: PackedVector2Array, step: float) -> Array:  # [[point, tangent], ...] every `step` m
	var out := []
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var n := maxi(1, int(ceil(a.distance_to(b) / step)))
		for k in n:
			out.append([a.lerp(b, float(k) / n), (b - a).normalized()])
	out.append([line[line.size() - 1], (line[line.size() - 1] - line[line.size() - 2]).normalized()])
	return out

func run() -> void:
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	world = host.get_node("World")
	player = host.me()
	player.set_physics_process(false)
	host.content.set_physics_process(false)
	host.content.set_process(false)
	host.content.zones_enabled = false
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	await _main_st(wj)
	await _furman(wj)
	_routes()
	print("B33_GEOMETRY ", "PASS" if failures.is_empty() else "FAIL (%d)" % failures.size())
	for f in failures:
		print("  - ", f)
	quit(0 if failures.is_empty() else 1)

# --- 1. S Main St by Falls Park -----------------------------------------------------------------------------------------
func _main_st(wj: Dictionary) -> void:
	var fd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	check(not fd.features.any(func(f): return f.id == "old_mill_garden"), "falls_district.json: the in-road old_mill_garden disc is gone")
	check(not fd.seasonal_flower_anchors.any(func(a): return Vector2(a[0], a[1]).distance_to(Vector2(-103.3, 47.7)) < 1.0),
		"falls_district.json: its flower bed anchor is gone")
	# every garden / plaza / lawn disc of the district stays off every carriageway
	for f in fd.features:
		if f.kind not in ["garden", "plaza", "lawn", "overlook"]:
			continue
		var r: float = {"garden": 9.0, "plaza": 12.0, "lawn": 24.0, "overlook": 5.2}[f.kind]
		var c := Vector2(f.xz[0], f.xz[1])
		var bad := false
		for k in 24:
			var q := c + Vector2.from_angle(TAU * k / 24.0) * r
			bad = bad or world.in_carriageway(q, -0.3)
		check(not bad, "falls feature %s (%s, r %.0f m) is off the carriageways" % [f.id, f.kind, r])
	# S Main St from the Falls Park Dr signal over the bridge: the carriageway carries road only
	var sm: Array = []
	for r in wj.roads:
		if r.name == "South Main Street":
			var line := _poly(r.pts)
			if line.size() >= 2 and Geometry2D.get_closest_point_to_segment(Vector2(-60, 0), line[0], line[line.size() - 1]).distance_to(Vector2(-60, 0)) < 400.0:
				sm.append(line)
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var blocked := []
	var samples := 0
	for c in [Vector2(-104, 59), Vector2(-75, 20), Vector2(-40, -30), Vector2(-8, -68)]:
		await _settle_at(c, 50)
		for line in sm:
			for e in _along(line, 2.0):
				var p: Vector2 = e[0]
				if p.distance_to(c) > 26.0:
					continue
				var nrm: Vector2 = e[1].orthogonal()
				for lat in [-3.0, -1.0, 1.0, 3.0]:  # the travel lanes (Main St's parking bands hold parked cars)
					var q: Vector2 = p + nrm * lat
					if not world.in_carriageway(q, -0.6):
						continue
					var hit := _ground_hit(space, q, host.ground(q).y + 6.0)
					if hit.is_empty():
						continue
					samples += 1
					var y: float = hit.position.y
					# road surface: within 0.25 m of the surface the street is drawn on
					var ry: float = world.surface_y(q)
					if y > ry + 0.25:
						blocked.append("%s raised %.2f m (%s)" % [q, y - ry, hit.collider.get_parent().name if hit.collider else "?"])
					var over := _box_clear(space, Vector3(q.x, y + 1.0, q.y), Vector3(0.6, 1.6, 0.6))
					if not over.is_empty():
						blocked.append("%s obstacle %s" % [q, _what(over[0])])
	print("S MAIN samples ", samples, " blocked ", blocked.size(), " ", blocked.slice(0, 8))
	check(samples > 200 and blocked.is_empty(), "S Main St by Falls Park: %d carriageway samples, no raised surface or obstacle (%d)" % [samples, blocked.size()])
	# no street furniture in a carriageway within 600 m of the Falls (bulb-out planters at Main St junctions are by design)
	var furniture := ["bench", "picnic_table", "trash_can", "bike_rack", "fire_hydrant", "sidewalk_planter", "trail_sign", "newspaper_box", "bollard"]
	var in_road := []
	for k in world.props:
		if not furniture.any(func(f): return String(k).contains(f)):
			continue
		for xf: Transform3D in world.props[k]:
			var p := Vector2(xf.origin.x, xf.origin.z)
			if p.length() > 600.0:
				continue
			for e in world._cws(world._gcell(p)):
				if e[3] == "zone" or (e[3] == "main_st" and k == "sidewalk_planter"):
					continue
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2] - 0.4:
					in_road.append("%s %s in %s" % [k, p, e[3]])
					break
	# picnic tables on Main St's parking bands are not bulb-outs: count them too
	for xf: Transform3D in world.props.get("picnic_table", []):
		var p := Vector2(xf.origin.x, xf.origin.z)
		if p.length() <= 600.0 and world._cws(world._gcell(p)).any(func(e): return e[3] == "main_st" and p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2] - 0.4):
			in_road.append("picnic_table %s in main_st parking band" % p)
	print("FURNITURE in carriageway ", in_road)
	check(in_road.is_empty(), "no street furniture in a carriageway within 600 m of the Falls (%d)" % in_road.size())

# --- 2. Furman College Way -----------------------------------------------------------------------------------------------
func _furman(wj: Dictionary) -> void:
	var ways: Array = wj.roads.filter(func(r): return r.name == "Furman College Way")
	check(ways.size() == 1, "world.json: one Furman College Way")
	if ways.size() != 1:
		return
	var r: Dictionary = ways[0]
	var line := _poly(r.pts)
	var length := 0.0
	for i in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	check(r["class"] == "cycleway" and length > 240.0, "Furman College Way is a %s way of %.0f m" % [r["class"], length])
	var roundabout: bool = wj.roads.any(func(o): return o["class"] == "tertiary" and o.pts.size() > 20 and Vector2(o.pts[0][0], o.pts[0][1]).distance_to(Vector2(o.pts[-1][0], o.pts[-1][1])) < 0.5 \
		and o.pts.any(func(q): return Vector2(q[0], q[1]) == line[0]))
	check(roundabout, "its west end is a vertex of the Howe St / University St roundabout")
	check(wj.trail.any(func(t): return t.any(func(q): return Vector2(q[0], q[1]) == line[line.size() - 1])), "its east end is a vertex of the SRT in Falls Park")
	var tr := load("res://crowd/traffic.gd")
	check(not tr.V.has(r["class"]), "traffic.gd sends no cars onto a %s (V has no entry)" % r["class"])
	# drawn as a carriageway end to end
	var pts := _along(line, 1.0)
	var undrawn := pts.filter(func(e): return not world._cws(world._gcell(e[0])).any(func(c): return c[3] == "roads_cycleway" \
		and e[0].distance_to(Geometry2D.get_closest_point_to_segment(e[0], c[0], c[1])) < c[2]))
	check(undrawn.is_empty(), "drawn as a 5 m lane the whole way (%d of %d samples off it)" % [undrawn.size(), pts.size()])
	var st: Dictionary = await _walk(line, [-1.6, 0.0, 1.6], "FURMAN")
	check(st.misses == 0, "ground under every Furman College Way sample (%d misses)" % st.misses)
	check(st.step < STEP_WHEEL, "every 0.5 m step below the %.2f m wheel step (worst %.3f m)" % [STEP_WHEEL, st.step])
	check(st.grade < 0.16 and st.normal > 0.85, "grade (2 m) < 16 %% and normals > 0.85 (%.3f, %.3f)" % [st.grade, st.normal])
	check(st.cross < 0.2, "cross slope over the 4 m lane < 20 %% (%.3f)" % st.cross)
	check(st.obstacles == 0, "standing / riding clearance the whole way (%d blocked)" % st.obstacles)
	_lane_trees(line)
	await _falls_link()

# Follow-up: the lane is cut / filled into its bank, so a tree kept just off it stood on the cut's lip (its crown at head
# height over the lane: the "floating canopy"). Every tree (inventory / park / aerial forest) and every placed thing within
# 3 m of the centre line is gone; no tree whose crown reaches over the lane stands > 1 m above or below it or has a low
# crown (young, crepe myrtle, dogwood: head height on thin stems); everything
# within 25 m stands on the ground (the terrain the grade made) within 0.3 m.
func _lane_trees(line: PackedVector2Array) -> void:
	var near := func(p: Vector2) -> Array:  # [distance, nearest centre-line point]
		var best := [1e9, Vector2.ZERO]
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			if p.distance_to(q) < best[0]:
				best = [p.distance_to(q), q]
		return best
	var crown := {"young": 2.4, "medium": 3.8, "mature": 5.5}
	var in_lane := []
	var overhang := []
	var off_ground := []
	var n := 0
	var srcs := {"nature": world.nature, "props": world.props, "forest": world.forest_data(Vector2(-150, 235), 170.0)}
	for sname in srcs:
		for id in srcs[sname]:
			if String(id).begins_with("_") or not srcs[sname][id] is Array:
				continue
			var age: String = String(id).get_slice("_", String(id).get_slice_count("_") - 1)
			for x in srcs[sname][id]:
				if not x is Transform3D:
					continue
				var p := Vector2(x.origin.x, x.origin.z)
				var nq: Array = near.call(p)
				if nq[0] > 25.0:
					continue
				n += 1
				var tag := "%s/%s %s (%.1f m off)" % [sname, id, p, nq[0]]
				if nq[0] <= 3.0:
					in_lane.append(tag)
				if crown.has(age) and nq[0] < 2.5 + crown[age] * x.basis.get_scale().x \
						and (age == "young" or String(id).begins_with("crepe_myrtle") or String(id).begins_with("dogwood") or absf(world.surface_y(p) - world.surface_y(nq[1])) > 1.0):
					overhang.append(tag)
				if absf(x.origin.y - world.surface_y(p)) > 0.3 and is_nan(world._falls_bench_y(p)):
					off_ground.append("%s y %.2f ground %.2f" % [tag, x.origin.y, world.surface_y(p)])
	print("FCW TREES ", n, " in lane ", in_lane, "\nFCW TREES overhang ", overhang.slice(0, 8), "\nFCW TREES off ground ", off_ground.slice(0, 8))
	check(n > 100 and in_lane.is_empty(), "nothing placed within 3 m of Furman College Way's centre line (%d of %d)" % [in_lane.size(), n])
	check(overhang.is_empty(), "no tree crown over the lane from > 1 m above / below it, and no low crown over it (%d)" % overhang.size())
	check(off_ground.is_empty(), "trees, scatter and props within 25 m stand on the graded ground (%d off by > 0.3 m)" % off_ground.size())

func _falls_link() -> void:
	# the guidance's Falls Park connector (build_story_routes.py FALLS_PARK): walkable on foot from S Main St to the SRT
	var fp := PackedVector2Array()
	var src := FileAccess.get_file_as_string("res://../tools/build_story_routes.py")
	var a := src.find("FALLS_PARK=[")
	if a >= 0:
		var b := src.find("]]", a)
		var arr = JSON.parse_string(src.substr(a + 11, b + 2 - a - 11).replace("\n", "").replace(" ", ""))
		if arr is Array:
			fp = _poly(arr)
	check(fp.size() > 10, "build_story_routes.py has the Falls Park connector (%d points)" % fp.size())
	if fp.size() > 10:
		var pk: Dictionary = await _walk(fp, [0.0], "FALLS_PARK")
		# walked both ways (S Main St -> SRT and back up): every rise and every drop between 0.5 m samples on the line
		# below the foot step (the follow-up ramp replaced the 0.4-0.55 m wall + coping lip onto the SRT slab);
		# nothing in the way
		check(pk.misses == 0 and pk.get("up", 0.0) < STEP_FOOT and pk.get("down", 0.0) < STEP_FOOT and pk.obstacles == 0,
			"Falls Park connector walkable both ways: climbs < %.2f m S Main -> SRT (worst %.3f) and SRT -> S Main (worst %.3f), no obstacles (%d)" % [STEP_FOOT, pk.get("up", 0.0), pk.get("down", 0.0), pk.obstacles])

# ground every 0.5 m along `line` at the lateral offsets, the worst step between samples, 2 m grade (centre), cross slope
# over +-2 m, normals and standing clearance (a 0.7 x 1.6 m box over the centre)
func _walk(line: PackedVector2Array, lats: Array, tag: String) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var samples := _along(line, 0.5)
	var prev := {}
	var st := {"step": 0.0, "grade": 0.0, "cross": 0.0, "normal": 1.0, "misses": 0, "obstacles": 0}
	var obstacles := []
	var steep := []
	var crosses := []
	var last_settle := Vector2.INF
	var ys := PackedFloat32Array()
	for e in samples:
		var p: Vector2 = e[0]
		if last_settle.distance_to(p) > 30.0:
			await _settle_at(p, 30)
			last_settle = p
		var nrm: Vector2 = e[1].orthogonal()
		for lat in lats:
			var q: Vector2 = p + nrm * lat
			var hit := _ground_hit(space, q, host.ground(q).y + 4.0)
			if hit.is_empty():
				st.misses += 1
				continue
			st.normal = minf(st.normal, hit.normal.y)
			if prev.has(lat):
				var dy: float = absf(hit.position.y - prev[lat])
				st.step = maxf(st.step, dy)
				st.up = maxf(st.get("up", 0.0), hit.position.y - prev[lat])  # climbing in the line's direction
				st.down = maxf(st.get("down", 0.0), prev[lat] - hit.position.y)  # climbing against it
				if dy > STEP_WHEEL:
					steep.append("%s lat %.1f step %.2f on %s" % [q, lat, dy, _what(hit)])
			prev[lat] = hit.position.y
			if lat == 0.0:
				ys.append(hit.position.y)
				var cl := _box_clear(space, hit.position + Vector3.UP * 1.05, Vector3(0.7, 1.6, 0.7))
				if not cl.is_empty() and not (cl[0].collider is Node and String(cl[0].collider.name) == "Terrain3D"):
					obstacles.append("%s %s" % [q, _what(cl[0])])  # a bank the box grazes is the grade's business, not an obstacle
		var l := _ground_hit(space, p + nrm * 2.0, host.ground(p).y + 4.0)
		var rr := _ground_hit(space, p - nrm * 2.0, host.ground(p).y + 4.0)
		if not l.is_empty() and not rr.is_empty():
			var c: float = absf(l.position.y - rr.position.y) / 4.0
			if c > 0.2:
				crosses.append("%s cross %.2f (%s | %s)" % [p, c, _what(l), _what(rr)])
			st.cross = maxf(st.cross, c)
	for i in range(4, ys.size()):
		st.grade = maxf(st.grade, absf(ys[i] - ys[i - 4]) / 2.0)
	st.obstacles = obstacles.size()
	print("%s samples %d misses %d worst step %.3f m, worst 2 m grade %.3f, worst cross slope %.3f, min normal.y %.3f, rise %.1f m" % [
		tag, samples.size(), st.misses, st.step, st.grade, st.cross, st.normal, ys[0] - ys[ys.size() - 1] if ys.size() > 1 else 0.0])
	print(tag, " steps ", steep.slice(0, 8), "\n", tag, " obstacles ", obstacles.slice(0, 8), "\n", tag, " cross ", crosses.slice(0, 6))
	return st

# --- 3. Guidance -----------------------------------------------------------------------------------------------------
func _routes() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story_routes.json"))
	var names: Array = data.names
	var g := AStar2D.new()
	for i in data.points.size():
		g.add_point(i, Vector2(data.points[i][0], data.points[i][1]))
	var label := {}
	for e in data.edges:
		g.connect_points(int(e[0]), int(e[1]))
		label[Vector2i(e[0], e[1])] = int(e[2])
		label[Vector2i(e[1], e[0])] = int(e[2])
	var fcw: int = names.find("Furman College Way")
	var park: int = names.find("Falls Park")
	check(fcw >= 0 and park >= 0, "story_routes.json names Furman College Way (%d) and the Falls Park connector (%d)" % [fcw, park])
	if fcw < 0 or park < 0:
		return
	var fcw_nodes := {}
	var park_nodes := {}
	for e in data.edges:
		if int(e[2]) == fcw:
			fcw_nodes[int(e[0])] = true; fcw_nodes[int(e[1])] = true
		if int(e[2]) == park:
			park_nodes[int(e[0])] = true; park_nodes[int(e[1])] = true
	var joins: Array = fcw_nodes.keys().filter(func(n): return Array(g.get_point_connections(n)).any(func(m): return label[Vector2i(n, m)] != fcw))
	check(joins.size() >= 2, "Furman College Way joins the network at both ends (%d junction nodes)" % joins.size())
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var a := g.get_closest_point(Vector2(places.mikes_pizza.xz[0], places.mikes_pizza.xz[1]))
	for id in ["pizza_5", "pizza_9", "pizza_4"]:
		var b := g.get_closest_point(Vector2(places[id].xz[0], places[id].xz[1]))
		var path := g.get_id_path(a, b)
		check(path.size() > 1, "route Mike's Pizza -> %s: %d nodes" % [id, path.size()])
	# forced through the park: Mike's -> the Falls Park connector -> Furman College Way's foot -> McHan St
	var east := -1
	for n in joins:
		if east < 0 or g.get_point_position(n).distance_to(Vector2(-46.6, 171.8)) < g.get_point_position(east).distance_to(Vector2(-46.6, 171.8)):
			east = n
	var b5 := g.get_closest_point(Vector2(places.pizza_5.xz[0], places.pizza_5.xz[1]))
	var park_mid: int = park_nodes.keys()[park_nodes.size() / 2]
	var legs := [g.get_id_path(a, park_mid), g.get_id_path(park_mid, east), g.get_id_path(east, b5)]
	var total := 0.0
	var streets := []
	for leg in legs:
		for i in leg.size() - 1:
			total += g.get_point_position(leg[i]).distance_to(g.get_point_position(leg[i + 1]))
			var s: String = names[label[Vector2i(leg[i], leg[i + 1])]]
			if streets.is_empty() or streets[-1] != s:
				streets.append(s)
	print("ROUTE via Falls Park %.0f m: %s" % [total, " > ".join(streets)])
	check(legs.all(func(l): return l.size() > 1) and "Furman College Way" in streets and "Falls Park" in streets,
		"a Mike's Pizza -> McHan St route through Falls Park and up Furman College Way exists (%.0f m)" % total)
