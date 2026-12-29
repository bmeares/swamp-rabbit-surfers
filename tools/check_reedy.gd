extends SceneTree
# Falls Park three ways at once: as it is drawn (assets/v3/falls_core.glb), as it is solid, and as the numbers say it is
# (world/reedy_field.gd, data/falls_district.json, interact/swim.gd). It builds the park alone, without the city, and then
# measures it with rays and lets the real rider walk and swim there with pressed keys. About 40 s.
#   tools/run_check.sh check_reedy [-- --seed=N]
# park(), rider(), go() are the stage of the other Falls Park checks too (check_liberty.gd and others).
const DRAWN := 1 << 19    # layers of our own: the drawn meshes as bodies, to hold the solid park against them
const WET := 1 << 20      # the drawn water
const GROUND := 1 << 21   # the ground alone, without the stones and walls on it
const FEET := 0.12        # m: what a foot may sink into or float over a stone
var w: Node3D
var p: CharacterBody3D
var oy := 0.0             # the falls' frame over the sea of the world
var F: GDScript           # world/reedy_field.gd
var checks := 0
var fails := 0
var q := PhysicsRayQueryParameters3D.new()
var jumps := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String) -> bool:
	checks += 1
	fails += int(not ok)
	print(tag(), " PASS " if ok else " FAIL ", label)
	return ok
func tag() -> String: return "REEDY"

func run():
	await stage()
	numbers()
	paths()
	await water()
	await walks()
	done()

func done():
	print("%s_RESULT checks=%d failures=%d ms=%d" % [tag(), checks, fails, Time.get_ticks_msec()])
	quit(int(fails > 0))

# ---------------------------------------------------------------- the stage
## The world builder with the land, the falls, the bridge and the district's paths, and nothing of the city: 5 s, not 100.
## `models`: which of the two landmarks have their model already.
static func park(tree: SceneTree, models := ["falls_park", "liberty_bridge"]) -> Node3D:
	for child in tree.root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED   # the autoloads would look for a game
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.async_boot = true   # we do its build() ourselves
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	world.tier = world.TIERS.Ultra; world.density = 1.0; world.fx_quality = "Ultra"
	world.terrain = load("res://world/terrain.gd").new()
	world.terrain.radius = 2000.0   # the land as in the finer looks of the game: what is cut out of it for the park lies far down
	world.terrain.focus0 = Vector2(0, 80)
	world.prepare_ground_raster(false)
	tree.root.add_child(world)
	world.add_child(world.terrain)
	world.set_process(false); world.set_physics_process(false)
	var lms: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	for lm in lms: world.landmarks_xz[lm.id] = Vector2(lm.x, lm.z)
	for line in world.world_json.river: world._river_lines.append(PackedVector2Array(line.map(func(a): return Vector2(a[0], a[1]))))
	for id in ["falls_park", "liberty_bridge"]:   # as _landmarks() and _lm_load() do it
		var lm: Dictionary = lms.filter(func(l): return l.id == id)[0]
		lm.model = world._model(lm)
		var node := Node3D.new()
		node.name = id
		node.transform = world._lm_xf(lm)
		node.set_meta("lm", lm)
		if id == "falls_park":
			world.falls = node.transform
			world._falls_inv = world.falls.affine_inverse()
			world.FIELD.ready()
			world.terrain.holes(world.FIELD.boxes.map(func(b: Rect2): return [world.falls * Transform3D(Basis(), Vector3(b.get_center().x, 0, b.get_center().y)), b.size / 2.0]))
		else:
			node.add_child(world.LIBERTY.guards())
		world.add_child(node)
		world.landmarks[id] = node
		if id in models: world._lm_load(lm, node)
	var district: Node3D = load("res://world/falls_district.gd").new()
	district.name = "FallsDistrict"
	district.configure(world, world.falls, "Ultra")
	world.add_child(district)
	for i in 3: await tree.physics_frame
	return world

## A drawn mesh as a solid body on a layer of its own.
static func as_drawn(m: MeshInstance3D, layer: int):
	var body := StaticBody3D.new()
	body.name = m.name
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	shape.shape.set_faces(m.mesh.get_faces())
	shape.shape.backface_collision = true
	body.add_child(shape)
	m.add_child(body)

func stage(models := ["falls_park", "liberty_bridge"]):
	w = await park(self, models)
	F = w.FIELD
	oy = w.falls.origin.y
	if "falls_park" not in models: return
	var glb: Node3D = w.landmarks.falls_park
	for n in ["falls_park_terrain", "granite_ledges", "falls_built"]: as_drawn(glb.find_child(n, true, false), DRAWN)
	for n in ["water", "cascade_sheets"]: as_drawn(glb.find_child(n, true, false), WET)
	glb.find_child("falls_park_ground", true, false).collision_layer |= GROUND
	for i in 3: await physics_frame

## The whole city instead, for the checks that need its streets: built round `focus`, simply (Basic) unless asked otherwise. 50 s.
func city(focus: Vector2, quality := "Basic"):
	w = load("res://world/world_builder.gd").new()
	w.name = "World"
	w.async_boot = true
	w.force_quality = quality
	w.stream_focus = focus
	root.add_child(w)
	await w.build()
	w.set_process(false)
	F = w.FIELD; oy = w.falls.origin.y
	w.update_colliders([Vector3(focus.x, w.ground_y(focus), focus.y)])
	q.exclude = [w.terrain.t3d.get_collision().get_rid()]   # the simple looks leave out the cells under the park: a ray through them only warns
	for i in 8: await physics_frame

func down(at: Vector2, from: float, to: float, mask := 1) -> Dictionary:   # what a plumb line meets first
	q.from = Vector3(at.x, from, at.y); q.to = Vector3(at.x, to, at.y); q.collision_mask = mask
	return w.get_world_3d().direct_space_state.intersect_ray(q)
func at_world(l: Vector2) -> Vector2:   # the falls' frame -> world
	var v: Vector3 = w.falls * Vector3(l.x, 0, l.y)
	return Vector2(v.x, v.z)
func here() -> Vector2: return Vector2(p.global_position.x, p.global_position.z)
static func pt(v: Vector2) -> String: return "(%.1f,%.1f)" % [v.x, v.y]
static func worst(list: Array, n := 6) -> String:   # entries [amount, text]
	list.sort_custom(func(a, b): return a[0] > b[0])
	return ", ".join(list.slice(0, n).map(func(e): return "%.2f m at %s" % [e[0], e[1]]))

# ---------------------------------------------------------------- drawn = solid = numbers
func numbers():
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="): rng.seed = int(a.trim_prefix("--seed="))
	var top := []; var stand := []; var bank := []; var walk := []; var shore := []
	var n := {"top": 0, "stand": 0, "bank": 0, "walk": 0, "shore": 0}
	for i in 1500:
		var b: Rect2 = F.boxes[i % F.boxes.size()]
		var l := Vector2(rng.randf_range(b.position.x, b.end.x), rng.randf_range(b.position.y, b.end.y))
		if not F.inside(l, -0.5): continue
		var at := at_world(l)
		var lo := INF; var hi := -INF   # the field has a sample every half metre: on an edge the truth lies between its neighbours
		for o: Vector2 in [Vector2.ZERO, Vector2(.4, 0), Vector2(-.4, 0), Vector2(0, .4), Vector2(0, -.4), Vector2(.3, .3), Vector2(-.3, .3), Vector2(.3, -.3), Vector2(-.3, -.3)]:
			var t: float = F.top(l + o) + oy
			lo = minf(lo, t); hi = maxf(hi, t)
		var drawn := down(at, hi + 1.6, lo - 6.0, DRAWN)
		var solid := down(at, hi + 1.6, lo - 6.0)
		if drawn.is_empty() or solid.is_empty():
			top.append([99.0, pt(at) + " (nothing there)"])
			continue
		n.top += 1
		var off := maxf(drawn.position.y - hi, lo - drawn.position.y)
		if off > 0.1: top.append([off, pt(at)])
		var owner := str(solid.collider.name)
		if owner in ["falls_park_ground", "solids"] and drawn.normal.y > 0.8:   # where one can stand
			n.stand += 1
			var gap: float = absf(solid.position.y - drawn.position.y)
			if gap > FEET: stand.append([gap, "%s drawn %.2f" % [pt(at), drawn.position.y]])
		if owner == "falls_park_ground":
			n.bank += 1
			var g: float = absf(F.ground(l) + oy - solid.position.y)
			if g > 0.1 + absf(hi - lo): bank.append([g, pt(at)])
			if hi - lo < 0.3 and is_nan(w._falls_bench_y(at)):   # what everybody else in the game takes for the ground there
				n.walk += 1
				var y: float = absf(w.ground_y(at) - solid.position.y)
				if y > 0.1: walk.append([y, pt(at)])
		var wet := down(at, hi + 6.0, lo - 1.0, WET)
		if wet and str(wet.collider.name) == "water" and wet.normal.y > 0.97:   # still water: the falls themselves have no level
			n.shore += 1
			var near := INF
			for o: Vector2 in [Vector2.ZERO, Vector2(.5, 0), Vector2(-.5, 0), Vector2(0, .5), Vector2(0, -.5)]:
				var level: float = F.water(l + o) + oy
				if not is_nan(level): near = minf(near, absf(level - wet.position.y))
			if near > 0.12: shore.append([minf(near, 99.0), pt(at) + (" (the numbers say dry)" if near == INF else "")])
	# one place in fifty may be off: cracks between stones and rails are narrower than the half metre between two samples
	check(n.top > 700 and top.size() <= n.top / 50, "FIELD.top is the drawn park: %d of %d places off by more than 10 cm; %s" % [top.size(), n.top, worst(top)])
	check(n.stand > 300 and stand.size() <= n.stand / 50, "feet stand on what is drawn: %d of %d level places are solid more than %d cm off; %s" % [stand.size(), n.stand, FEET * 100, worst(stand)])
	check(n.bank > 200 and bank.size() <= n.bank / 100, "FIELD.ground is the solid ground: %d of %d places off; %s" % [bank.size(), n.bank, worst(bank)])
	check(n.walk > 150 and walk.size() <= n.walk / 100, "ground_y is the solid ground: %d of %d places off by more than 10 cm; %s" % [walk.size(), n.walk, worst(walk)])
	check(n.shore > 150 and shore.size() <= n.shore / 50, "FIELD.water is the drawn water: %d of %d places off; %s" % [shore.size(), n.shore, worst(shore)])

# ---------------------------------------------------------------- the paths
func lines(d: Node3D = w.get_node("FallsDistrict")) -> Array:   # [name, points, half width] of every walk in the plan, in the world
	var out := []
	var laid := {}   # some are laid a little beside the plan's line
	for e in d.bench_profiles: laid[e.id] = Array(e.P)
	for e in d.plan.paths: out.append([e.id, laid.get(e.id, e.pts.map(func(a): return Vector2(a[0], a[1]))), float(e.width_m) / 2.0])
	for e in d.plan.tiers.paths: out.append([e.id, e.pts.map(func(a): return d._lw(a[0], a[1])), float(e.width_m) / 2.0])
	out.append(["main_trail", d.plan.tiers.srt.core_pts.map(func(a): return d._lw(a[0], a[1])), float(d.plan.tiers.srt.hw)])
	for e in d.plan.tiers.stairs:
		var foot: Vector2 = d._lw(e.flights[0].a[0], e.flights[0].a[1])
		if e.flights[0].has("front"): foot = foot.lerp(d._lw(e.flights[0].b[0], e.flights[0].b[1]), 0.55)   # the lowest step ends aslant, along the trail: from here on it is as wide as the stairs
		out.append([e.id, [foot] + e.flights.map(func(f): return d._lw(f.b[0], f.b[1])), float(e.width) / 2.0])
	return out

func paths():
	var lawn := []; var buried := []; var open := []; var wet := []; var hung := {}; var ditches := []
	var n := 0
	for e in lines():
		for end: Array in [[e[1][0], e[1][1]], [e[1][-1], e[1][-2]]]:   # past the end of a path it goes down and up again: the next one begins too far away
			var out: Vector2 = (end[0] - end[1]).normalized()
			if not F.inside(w._falls_at(end[0]), -1.2): continue
			var last := down(end[0] - out * 0.1, w.ground_y(end[0]) + 1.2, w.ground_y(end[0]) - 1.0)
			for s: float in [-0.7, 0.0, 0.7] if last else []:
				var low: float = last.position.y
				for i in range(1, 21):
					var next := down(end[0] + out * i * 0.05 + out.orthogonal() * s * e[2], low + 0.8, low - 3.0)
					if next.is_empty(): continue
					var depth: float = minf(last.position.y, next.position.y) - low
					if depth > 0.15:
						ditches.append([depth, "%s, %.2f m wide" % ["%s %s" % [e[0], pt(end[0])], i * 0.05]])
						break
					low = minf(low, next.position.y)
		for i in e[1].size() - 1:
			var a: Vector2 = e[1][i]
			var b: Vector2 = e[1][i + 1]
			var side: Vector2 = (b - a).normalized().orthogonal()
			for k in maxi(1, roundi(a.distance_to(b))):
				var c: Vector2 = a.lerp(b, float(k) / maxi(1, roundi(a.distance_to(b))))
				if not F.inside(w._falls_at(c), -0.3): continue
				var line_y: float = w.ground_y(c)
				var mid := down(c + Vector2(0.0013, 0.0017), line_y + 1.2, line_y - 1.0)   # beside the joints of the slabs: a ray that hits one exactly goes through
				if mid.is_empty() or str(mid.collider.name) == "falls_park_ground":
					lawn.append([1.0, "%s %s" % [e[0], pt(c)]])
					continue
				n += 1
				for s: float in [-0.85, 0.0, 0.85]:
					var at: Vector2 = c + side * s * e[2]
					if not F.inside(w._falls_at(at)): continue
					var y: float = mid.position.y
					var over := down(at, y + 0.9, y - 0.4, DRAWN)   # drawn earth or stone over the paving
					if over and over.position.y > y + 0.04 and str(over.collider.name) != "falls_built": buried.append([over.position.y - y, "%s %s" % [e[0], pt(at)]])
					var level: float = F.water(w._falls_at(at)) + oy
					if not is_nan(level) and level > y - 0.05: wet.append([level - y, "%s %s" % [e[0], pt(at)]])
					if s == 0.0: continue
					var under := down(at + side * signf(s) * (0.15 * e[2] + 0.25), y - 0.02, y - 9.0, DRAWN)   # the ground just beside the edge
					if under.is_empty() or y - under.position.y < 0.15: continue
					hung[e[0]] = maxf(hung.get(e[0], 0.0), y - under.position.y)
					# a bank wall has to close the side: look from outside, half way down, toward the middle of the path
					var h: float = (y - 0.08 + under.position.y + 0.02) / 2.0 if y - under.position.y < 0.5 else under.position.y + 0.25
					q.from = Vector3(at.x + side.x * signf(s) * 1.2, h, at.y + side.y * signf(s) * 1.2)
					q.to = Vector3(c.x, h, c.y)
					q.collision_mask = 1 | DRAWN
					if w.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): open.append([y - under.position.y, "%s %s" % [e[0], pt(at)]])
	print("REEDY paths: %d places looked at; higher than 15 cm over the bank beside them, on walls: %s" % [n, hung])
	check(n > 150 and lawn.is_empty(), "every path of the plan is laid in the park: %d places have only lawn; %s" % [lawn.size(), ", ".join(lawn.map(func(a): return a[1]).slice(0, 5))])
	check(ditches.is_empty(), "no ditch where one path meets the next: %d; %s" % [ditches.size(), worst(ditches)])
	check(buried.is_empty(), "no path is buried: %d places; %s" % [buried.size(), worst(buried)])
	check(open.is_empty(), "no path floats: %d places are open underneath; %s" % [open.size(), worst(open)])
	check(wet.is_empty(), "no path lies in the water: %d places; %s" % [wet.size(), worst(wet)])

# ---------------------------------------------------------------- the water
class Shore extends Node:   # what interact/swim.gd asks of main
	var wj := {}

func swimmer() -> Node:   # the game's own swimming, bound to our park; water() and walks() tick it as Interact does
	var ix: Node = root.get_node("Interact")
	if ix.world == w: return ix.swim
	var main := Shore.new()
	main.name = "Shore"
	main.wj = w.world_json
	root.add_child(main)
	ix.main = main; ix.world = w; ix.p = p
	ix.swim.bind()
	return ix.swim

func water():
	rider("walk", Vector2(-27.7, 76.1))
	var swim := swimmer()
	var depth := func(at: Vector2) -> float: return swim.water_at(at).depth
	var deep := []
	for at in [Vector2(20, 74), Vector2(14, 68), Vector2(26, 72), Vector2(32, 72), Vector2(24, 76), Vector2(8, 92), Vector2(5, 100), Vector2(4, 110), Vector2(3, 120.5), Vector2(2.1, 130)]:
		if depth.call(at) <= swim.SWIM_DEPTH: deep.append("%s %.2f m" % [pt(at), depth.call(at)])
	check(deep.is_empty(), "the pool and the river below can be swum; too shallow: %s" % ", ".join(deep))
	# Half-metre samples straddle the steep granite. Check both sides against the model.
	for at in [Vector2(14.475, 67.075), Vector2(18.35, 69.075), Vector2(13.89, 62.894)]:
		var drawn := down(at, 3.0, -16.0, WET)
		var bed := down(at, 3.0, -16.0)
		var pool: Dictionary = swim.water_at(at)
		check(drawn and drawn.collider.name == "water" and bed and drawn.position.y - bed.position.y > swim.SWIM_DEPTH \
			and pool.kind == "pool" and pool.depth > swim.SWIM_DEPTH and absf(pool.surface - drawn.position.y) < 0.12,
			"deep water against the granite at %s" % pt(at))
	for at in [Vector2(20.15, 45.15), Vector2(16.6, 60.2)]:
		check(down(at, 3.0, -16.0, WET).is_empty() and swim.water_at(at).kind == "none",
			"dry ledge on the mapped river line at %s" % pt(at))
	# from the pool one can swim about: how much of it is deep, in one piece
	var open := {}
	var todo := [Vector2i(40, 148)]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if open.has(c) or depth.call(Vector2(c) * 0.5) <= swim.SWIM_DEPTH or Vector2(c).length() > 400.0: continue
		open[c] = true
		todo.append_array([c + Vector2i.LEFT, c + Vector2i.RIGHT, c + Vector2i.UP, c + Vector2i.DOWN])
	check(open.size() * 0.25 > 250.0, "%d square metres of the pool under the falls are deep enough" % (open.size() * 0.25))
	var falls := []; var tables := []; var sunk := []; var seen := {"falls": 0, "tables": 0, "river": 0}
	for x in range(-16, 45):
		for z in range(-76, 176):
			if z > 86 and posmod(x + z, 2): continue   # every half metre only where one wades: a gap in the bed is a metre wide and lies across the river
			var at := Vector2(x, z * 0.5)
			var l: Vector2 = w._falls_at(at)
			if not F.inside(l): continue
			var wet := down(at, 3.0, -16.0, WET)
			if wet.is_empty(): continue
			var bed := down(at, wet.position.y + 0.5, wet.position.y - 14.0)
			if str(wet.collider.name) == "cascade_sheets":
				seen.falls += 1
				if depth.call(at) > swim.SWIM_DEPTH and swim.water_at(at).surface > swim.POOL_BELOW - 0.5: falls.append([depth.call(at), pt(at)])   # (under the falling water one swims in the pool)
			elif at.x < 9.0 and at.y > 60.0 and at.y < 84.0:
				seen.tables += 1
				if depth.call(at) > swim.SWIM_DEPTH: tables.append([depth.call(at), pt(at)])
			elif at.y < 43.0 and wet.normal.y > 0.97:   # above the falls one only wades: no hole may open under the water
				seen.river += 1
				var d: float = wet.position.y - (bed.position.y if bed else -16.0)
				if d > swim.SWIM_DEPTH + 0.3: sunk.append([d, pt(at)])
	check(seen.falls > 200 and falls.is_empty(), "nobody swims in the falls (%d places); %s" % [seen.falls, worst(falls)])
	check(seen.tables > 100 and tables.is_empty(), "nobody swims on the shallow tables (%d places); %s" % [seen.tables, worst(tables)])
	check(seen.river > 800 and sunk.is_empty(), "above the falls one can wade everywhere: %d of %d places have no bed within reach; %s" % [sunk.size(), seen.river, worst(sunk)])
	# the model's river over the game's own at both ends: the segments of world.json the game draws there
	for e in [["upriver", Vector2(-49.3, -84.5), Vector2(-7.9, -27.7)], ["downriver", Vector2(2.4, 139.8), Vector2(5.5, 144.2)], ["downriver", Vector2(5.5, 144.2), Vector2(11.7, 145.7)]]:
		var line_known := false
		for line: PackedVector2Array in w._river_lines:
			for i in line.size() - 1: line_known = line_known or line[i].distance_to(e[1]) < 0.2 and line[i + 1].distance_to(e[2]) < 0.2
		var step := 0.0; var met := 0; var where := Vector2.ZERO
		for k in 41:
			var c: Vector2 = e[1].lerp(e[2], k / 40.0)
			for s: float in [-4.0, -2.0, 0.0, 2.0, 4.0]:
				var at: Vector2 = c + (e[2] - e[1]).normalized().orthogonal() * s
				var level: float = F.water(w._falls_at(at)) + oy
				if is_nan(level): continue
				met += 1
				if absf(level - w.river_water_y(e[1], e[2], at)) > step: step = absf(level - w.river_water_y(e[1], e[2], at)); where = at
		check(line_known and met > 5 and step <= 0.12, "the river runs on %s: the model's water and the game's part by %.2f m at most, at %s (%d places)" % [e[0], step, pt(where), met])
	await physics_frame

# ---------------------------------------------------------------- on foot and in the water, with pressed keys
## The real player (player/player.gd), standing at `at`.
func rider(mode: String, at: Vector2, y := NAN):
	if p == null:
		var stand := Node.new(); stand.name = "Players"   # it looks for the world two floors up
		root.add_child(stand)
		p = load("res://player/player.gd").new()
		p.name = "1"
		stand.add_child(p)
		p._terrain = w.terrain   # it asks /root/Main for this, which is not here
		q.exclude = q.exclude + [p.get_rid()]
		Engine.physics_ticks_per_second = 960   # sixteen times real time, each step still 1/60 s
		Engine.time_scale = 16.0
		Engine.max_physics_steps_per_frame = 128
	let_go()
	p.mode = mode
	p.parked = false
	p.global_position = Vector3(at.x, (w.ground_y(at) if is_nan(y) else y) + 0.35, at.y)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
func let_go():
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint", "jump"]: Input.action_release(a)
func press(a: String, v: float):
	if v > 0.02: Input.action_press(a, minf(v, 1.0))
	else: Input.action_release(a)
func head_for(aim: Vector2, go := 1.0):   # turn the way there and walk
	var d := aim - here()
	if p._points() and not root.get_node("Interact").swim.swimming:   # on foot one goes where the stick points in the picture (Settings > Comfort)
		var a: float = atan2(-d.x, -d.y) - p._view_heading()
		press("move_left", sin(a) * go); press("move_right", -sin(a) * go); press("move_forward", cos(a) * go); press("move_back", -cos(a) * go)
		return
	var e := wrapf(atan2(-d.x, -d.y) - p.rotation.y, -PI, PI)
	press("move_back", 0.0)
	press("move_left", e * 2.5); press("move_right", -e * 2.5)
	press("move_forward", go * (1.0 if absf(e) < 0.6 else 0.15))

var web: AStar2D   # half-metre lattice of the places a foot can stand on, by the numbers; steep places are dear, so the way is a player's
var web_y := {}
var fits := {}
const WEB := Rect2i(-136, 50, 260, 236)   # half metres of the world
const HOP := 1.4                          # m: up a stone or a low wall; the rider jumps 1.9
func weave():
	web = AStar2D.new()
	var bridge: GDScript = w.LIBERTY
	for j in WEB.size.y:
		for i in WEB.size.x:
			var at := Vector2(WEB.position + Vector2i(i, j)) * 0.5
			var l: Vector2 = w._falls_at(at)
			var y: float = w._falls_bench_y(at)
			var g: float = F.top(l) + oy if F.inside(l) else w.terrain.height(at.x, at.y)
			if is_nan(y): y = g
			var level: float = F.water(l) + oy
			if is_nan(y) or not is_nan(level) and level - y > 0.9: continue
			var on: Vector2 = bridge.where(Vector3(l.x, 0, l.y))   # nobody walks through the ends of the bridge
			if on.x > bridge.EAST and on.x < bridge.WEST and absf(on.y) < 2.6 and bridge.deck_y(on.x) + oy - y < 2.6: continue
			var id := j * WEB.size.x + i
			web.add_point(id, at)
			web_y[id] = y
			for back in [1, WEB.size.x, WEB.size.x + 1, WEB.size.x - 1]:
				var from: int = id - back
				if not web_y.has(from) or absf(y - web_y[from]) > HOP or web.get_point_position(from).distance_to(at) > 0.8: continue
				web.connect_points(from, id)
				var dear: float = 1.0 + 8.0 * maxf(0.0, absf(y - web_y[from]) / web.get_point_position(from).distance_to(at) - 0.55)   # steeper than stairs
				for k in [from, id]: web.set_point_weight_scale(k, maxf(web.get_point_weight_scale(k), dear))

## The way there by the numbers on which a body fits everywhere, as points of the lattice: rails and thin walls only show when one
## stands before them.
func way_to(goal: Vector2) -> PackedInt64Array:
	if web == null: weave()
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = CapsuleShape3D.new()
	body.shape.radius = 0.3
	body.shape.height = 1.3
	body.collision_mask = 1
	body.exclude = q.exclude
	for tries in 300:
		var ids := web.get_id_path(web.get_closest_point(here()), web.get_closest_point(goal))
		var closed := false
		for i in range(1, ids.size() - 1):
			if fits.has(ids[i]): continue
			var at := web.get_point_position(ids[i])
			body.transform.origin = Vector3(at.x, web_y[ids[i]] + 0.45 + 0.65, at.y)
			fits[ids[i]] = w.get_world_3d().direct_space_state.intersect_shape(body, 1).is_empty()
			if not fits[ids[i]]:
				web.set_point_disabled(ids[i])
				closed = true
		if not closed: return ids
	return PackedInt64Array()

## Walks to `goal` as a player would: the way by the numbers, a hop up a stone or where something is in the way, another way when
## that does not help; who falls into deep water swims, as in the game.
func go(goal: Vector2, near := 1.0, patience := 9000) -> bool:
	var ticks := 0
	var swim := swimmer()
	for plan in 16:
		var way := way_to(goal)
		if way.is_empty(): break
		var k := 0; var still := 0; var last := here(); var hops := 0
		while ticks < patience:
			await physics_frame
			swim.tick(1.0 / 60.0)
			ticks += 1
			while k < way.size() - 1 and here().distance_to(web.get_point_position(way[k])) < 0.8: k += 1
			var aim := web.get_point_position(way[k])
			if here().distance_to(goal) < near and not swim.swimming:
				let_go()
				return true
			head_for(aim)
			press("jump", 0.0)
			if p.is_on_floor() and ticks % 20 == 0 and web_y[way[k]] > p.global_position.y + 0.38 and here().distance_to(aim) < 1.3:
				jumps += 1
				press("jump", 1.0)
			if ticks % 40: continue
			still = still + 1 if here().distance_to(last) < 0.35 else 0
			last = here()
			if still == 1:
				hops += 1; jumps += 1
				press("jump", 1.0)
			if still >= 3 or hops > 12: break
		if ticks >= patience: break
		web.set_point_disabled(web.get_closest_point(here().move_toward(web.get_point_position(way[k]), 0.6)))   # closed after all
	let_go()
	return false

func walks():
	var foot := func() -> float: return p.global_position.y
	for e in [["the trail to the west terrace", Vector2(-27.7, 76.1), Vector2(-53.9, 82.3), 4.30], ["the trail to the brick overlook above the falls", Vector2(-27.7, 76.1), Vector2(-22.6, 63.2), -1.59],
			["the bridge's east end to the overlook of the plaza", Vector2(48.2, 85.4), Vector2(43.6, 73.4), 0.69]]:
		rider("walk", e[1])
		jumps = 0
		var there := await go(e[2])
		for i in 20: await physics_frame
		check(there and absf(foot.call() - e[3]) < 0.5, "from %s on foot: %s at %s height %.2f, %d hops" % [e[0], "there" if there else "stuck", pt(here()), foot.call(), jumps])
	# the stepping stones across the sill of the pool, one after the other, and back over them to the west side
	rider("walk", Vector2(-27.7, 76.1))
	jumps = 0
	var row := [Vector2(11, 79.8), Vector2(13.7, 79), Vector2(16.5, 79.9), Vector2(19.3, 78.9), Vector2(22.2, 79.5), Vector2(25.2, 80.5), Vector2(28, 79.9), Vector2(30.8, 80.9), Vector2(33.6, 80)]
	var dry := 0; var stuck := ""
	for s: Vector2 in row:
		if not await go(s, 0.45): stuck = "stuck at %s on the way to %s" % [pt(here()), pt(s)]; break
		for i in 12: await physics_frame
		dry += int(foot.call() > F.water(w._falls_at(Vector2(20, 74))) + oy)
	check(stuck == "" and dry >= row.size() - 2, "over the stepping stones: %d of %d with dry feet, %d hops %s" % [dry, row.size(), jumps, stuck])
	jumps = 0
	check(stuck == "" and await go(Vector2(3, 80)), "and back over them to the flat rocks in the west: at %s height %.2f, %d hops" % [pt(here()), foot.call(), jumps])
	# out of the pool again, and by the lawn along the river to where the rail of the trail ends: one side is enough
	var swim := swimmer()
	var out := []
	for e in [["west", Vector2(-4, 74)], ["east", Vector2(46, 72)], ["over the sill", Vector2(21, 90)]]:
		rider("walk", Vector2(21, 73), F.water(w._falls_at(Vector2(21, 73))) + oy)
		var swam := false
		for i in 1500:
			await physics_frame
			swim.tick(1.0 / 60.0)
			swam = swam or swim.swimming
			if swam and not swim.swimming and swim.mine.clip_t <= 0.0: break
			head_for(e[1])
		let_go()
		var dry_at := here()
		var home: bool = swam and not swim.swimming and await go(Vector2(-63.7, 126.0), 2.0)
		out.append("%s: %s" % [e[0], ("out at %s%s" % [pt(dry_at), " and back on the trail" if home else ", no way up from there, stuck at %s height %.2f" % [pt(here()), foot.call()]]) if swam and not swim.swimming else "still in the water at %s" % pt(here())])
		if swim.swimming: swim.release(p)
		if home: out[-1] += " +"
	check(out.any(func(s): return s.ends_with("+")), "out of the pool again: " + "; ".join(out))
