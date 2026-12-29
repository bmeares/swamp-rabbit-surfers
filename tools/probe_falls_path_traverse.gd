extends "res://../tools/check_reedy.gd"
# A rider-sized body over every authored path of Falls Park, metre by metre: is there a floor, does anything stand in the way, how
# high is each step, and is the floor where the game thinks it is (ground_y)? It builds the whole city. 90 s.
#   tools/run_check.sh --timeout=400 probe_falls_path_traverse [-- --out=PATH.json --route=ID_PREFIX]
const STEP_M := 1.0
const STAIR_M := 0.12     # on stairs, and wherever a metre rises more than 20 cm, a rider dismounts and takes every tread
const CLIMB_M := 0.35
const HALF_M := 0.9
const GAP_M := 0.05       # how far a foot may stand under the height the game gives out
var body: CharacterBody3D
var land: RID             # the terrain's collision: the body stands on the game's own copy of it without the holes, as a rider does near them
var patch: Node

func tag() -> String: return "FALLS_TRAVERSE"

func run():
	await city(Vector2(0, 90))
	patch = load("res://player/hole_collision_patch.gd").new()
	root.add_child(patch)
	body = CharacterBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 1
	var col := CollisionShape3D.new()
	col.shape = CapsuleShape3D.new()
	col.shape.radius = 0.35
	col.shape.height = HALF_M * 2.0
	body.add_child(col)
	root.add_child(body)
	q.exclude = [body.get_rid()]
	Engine.physics_ticks_per_second = 960   # sixteen times real time, each step still 1/60 s
	Engine.time_scale = 16.0
	Engine.max_physics_steps_per_frame = 128
	var only := ""; var output := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--route="): only = a.trim_prefix("--route=")
		if a.begins_with("--out="): output = a.trim_prefix("--out=")
	var records := []
	var most := {"gap": [0.0, ""], "up": [0.0, ""], "down": [0.0, ""]}
	for r: Dictionary in routes():
		if not str(r.id).begins_with(only): continue
		var rec: Dictionary = await traverse(r, most)
		records.append(rec)
		check(rec.failures.is_empty(), "%s (%s): %d of %d places%s" % [r.id, r.kind, rec.completed, rec.samples,
			"" if rec.failures.is_empty() else ", " + ", ".join(rec.failures.slice(0, 4).map(func(f): return "%s at (%.1f,%.1f) %s" % [f.reason, f.xz[0], f.xz[1], f.get("by", "")]))])
	print("%s_SUMMARY routes=%d samples=%d completed=%d highest step up %.3f m at %s, down %.3f m at %s, deepest gap %.3f m at %s" % [tag(), records.size(),
		records.reduce(func(n, r): return n + r.samples, 0), records.reduce(func(n, r): return n + r.completed, 0), most.up[0], most.up[1], most.down[0], most.down[1], most.gap[0], most.gap[1]])
	if output: FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify({"schema": 6, "routes": records, "most": most}, "\t"))
	done()

## Every walk of the plan, the stairs both ways, the bridge with what it lands on, and the ways between them that people take.
func routes() -> Array:
	var d: Node3D = w.find_child("FallsDistrict", true, false)
	var names := {}
	for e in d.plan.paths: names[e.id] = e.name
	var out := [{"id": "control_lawn_of_the_model", "kind": "control", "points": [Vector2(-40, 108), Vector2(-42.5, 110)]}]
	var line := {}
	for e in lines(d):
		if e[0] == "gis_18_0": e[1] = [e[1][0], e[1][-1]]   # the Eugenia Duke bridge goes straight from bank to bank
		line[e[0]] = e[1]
		if names.get(e[0], "Falls Park Trail") != "Falls Park Trail": continue
		var stair: bool = d.plan.tiers.stairs.any(func(s): return s.id == e[0])
		out.append({"id": e[0], "kind": "stair" if stair else "walk", "points": e[1]})
		if stair: out.append({"id": e[0] + "_down", "kind": "stair", "points": back(e[1])})
		if e[0] in ["gis_21_0", "gis_319_0"]:
			out.append({"id": e[0] + "_back", "kind": "walk", "points": back(e[1])})
	# The bridge stair is built from the street grade, outside the park plan.
	# Follow both flights, the bend and the opening in the balustrade.
	var east: Dictionary = d.tier_report.main_bridge_falls_tower_stairs
	var steps := [Vector2(east.bottom[0], east.bottom[2])]
	for seg in d.tier_segs:
		if steps[-1].distance_to(seg[0]) < .01: steps.append(seg[1])
	check(steps[-1].distance_to(Vector2(east.entrance[0], east.entrance[2])) < .01, "east stair reaches the sidewalk")
	out.append({"id": "main_east_up", "kind": "stair", "points": steps})
	out.append({"id": "main_east_down", "kind": "stair", "points": back(steps)})
	var L: GDScript = w.LIBERTY
	var deck := []
	for i in 56: deck.append(at_world_v(L.at(lerpf(L.EAST, L.WEST, i / 55.0))))
	var before: Vector2 = deck[0] + (deck[0] - deck[1]).normalized() * 5.5   # across the paving of the plaza
	out.append({"id": "liberty_from_the_plaza", "kind": "bridge", "points": [before] + deck + line.falls_west_deck_landing})
	out.append({"id": "liberty_from_the_west", "kind": "bridge", "points": back(line.falls_west_deck_landing) + back(deck) + [before]})
	out.append({"id": "west_terrace_to_the_great_lawn", "kind": "landmark", "points": [Vector2(-53.9, 82.3), Vector2(-53.4, 78.0), Vector2(-54.2, 73.0), line.falls_west_deck_landing[-1]] + line.falls_west_shelf_link.slice(-1) + [Vector2(-63.5, 78.0)] + line.gis_57_0 + [Vector2(-76.8, 101.0)]})
	out.append({"id": "camperdown_to_the_plaza_overlook", "kind": "landmark", "points": back(line.falls_east_left_fork) + [Vector2(45.6, 70.4), Vector2(43.6, 73.4), Vector2(43.4, 79.0), before]})
	return out
func back(line: Array) -> Array: line = line.duplicate(); line.reverse(); return line
func at_world_v(l: Vector3) -> Vector2: return at_world(Vector2(l.x, l.z))

func samples(points: Array, spacing: float) -> Array:
	var out := [points[0]]
	for i in range(1, points.size()):
		var n := maxi(1, ceili(points[i - 1].distance_to(points[i]) / spacing))
		for j in n: out.append(points[i - 1].lerp(points[i], float(j + 1) / n))
	return out

func bring(at: Vector2, y: float, all: bool):   # what the game has around a rider: tile, bodies, land
	var k := Vector2i(floori(at.x / w.TILE), floori(at.y / w.TILE))
	if not w._built.has(k): w._build_tile(k)
	var eye := Vector3(at.x, y + 2.0, at.y)
	w.terrain.cam.global_position = eye
	if all:
		w.terrain.stream(at)
		w.update_colliders([eye])
		w.terrain.t3d.get_collision().update(true)
	var now: RID = w.terrain.t3d.get_collision().get_rid()   # it makes itself anew when the land streams
	if now != land:
		land = now
		PhysicsServer3D.body_add_collision_exception(body.get_rid(), land)
	patch.update(w.terrain, body, land, 1.0 / 60.0)
func called(n: Node) -> String: return str(n.name) if not str(n.name).begins_with("@") else "%s in %s" % [n.get_class(), n.get_parent().name]

func traverse(r: Dictionary, most: Dictionary) -> Dictionary:
	var way := samples(r.points, STAIR_M if r.kind == "stair" else STEP_M)
	var failures := []
	var done_ := 0; var foot := NAN; var fresh := true; var i := -1
	while i < way.size() - 1:
		i += 1
		var at: Vector2 = way[i]
		var y: float = w.ground_y(at, false, true, w._falls_bench_y(at) if is_nan(foot) else foot)   # (near a height: paths run under bridges)
		if is_nan(y):
			failures.append({"i": i, "xz": [at.x, at.y], "reason": "no height"}); fresh = true; foot = NAN
			continue
		if not fresh and absf(y - foot) > 0.2 and way[i - 1].distance_to(at) > 0.2:
			var n := ceili(way[i - 1].distance_to(at) / STAIR_M)
			for j in range(n - 1, 0, -1): way.insert(i, way[i - 1].lerp(at, float(j) / n))
			i -= 1
			continue
		var where := "%s (%.1f,%.1f)" % [r.id, at.x, at.y]
		bring(at, y, i % 16 == 0)
		for k in 4 if i % 16 == 0 else 1: await physics_frame
		if fresh:   # after a failure the walk starts anew at the next place, so the rest of the path is still looked at
			body.global_position = Vector3(at.x, y + 1.2 + HALF_M, at.y)
			patch.update(w.terrain, body, land, 1.0 / 60.0)
			await physics_frame
		else:
			# along the floor first; only what stops the slide is climbed: lifted every tick it would hit what hangs over it
			var to := at - Vector2(body.global_position.x, body.global_position.z)
			body.velocity = Vector3(to.x, 0, to.y) / body.get_physics_process_delta_time()
			body.move_and_slide()
			body.velocity = Vector3.ZERO
			var block: KinematicCollision3D = null
			if left(at) > 0.07:
				body.move_and_collide(Vector3.UP * CLIMB_M)
				to = at - Vector2(body.global_position.x, body.global_position.z)
				block = body.move_and_collide(Vector3(to.x, 0, to.y))
			if left(at) > 0.07:
				failures.append({"i": i, "xz": [at.x, at.y], "reason": "blocked", "by": called(block.get_collider()) if block else "", "left_m": left(at), "normal": str(block.get_normal()) if block else ""})
				fresh = true; foot = NAN
				continue
		var hit: KinematicCollision3D = null
		for k in 12:   # half a metre at a time: one long sweep can pass a thin floor
			hit = body.move_and_collide(Vector3.DOWN * 0.5)
			if hit: break
			await physics_frame
		if hit == null or hit.get_normal().y < 0.4:
			var ray := down(at, y + 1.5, y - 6.0)
			failures.append({"i": i, "xz": [at.x, at.y], "reason": "no floor", "by": "%s, a ray finds %s" % [called(hit.get_collider()) if hit else "nothing", "%s %.2f m under ground_y" % [ray.collider.name, y - ray.position.y] if ray else "nothing"]})
			fresh = true; foot = NAN
			continue
		var now := body.global_position.y - HALF_M
		if not fresh and not is_nan(foot):
			if now - foot > most.up[0]: most.up = [now - foot, where]
			if foot - now > most.down[0]: most.down = [foot - now, where]
		if y - now > most.gap[0]: most.gap = [y - now, "%s on %s" % [where, called(hit.get_collider())]]
		if y - now > GAP_M: failures.append({"i": i, "xz": [at.x, at.y], "reason": "%.2f m under ground_y" % (y - now), "by": called(hit.get_collider())})
		foot = now; fresh = false
		done_ += 1
	return {"id": r.id, "kind": r.kind, "samples": way.size(), "completed": done_, "failures": failures}
func left(at: Vector2) -> float: return Vector2(body.global_position.x, body.global_position.z).distance_to(at)
