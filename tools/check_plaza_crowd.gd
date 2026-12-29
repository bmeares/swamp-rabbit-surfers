extends SceneTree
## tools/run_check.sh --timeout=420 check_plaza_crowd
## Exercise the loaded city, including its filtered sidewalks, café markers,
## actual player collision mask and interactive seats. Use an isolated profile.
const ONE = preload("res://world/one_city_plaza.gd")
const PLAZA = preload("res://crowd/plaza_crowd.gd")
const GEO = preload("res://crowd/geo.gd")
var city
var game
var crowd
var space: PhysicsDirectSpaceState3D
var query := PhysicsShapeQueryParameters3D.new()
var seats: Array[Vector2] = []
var failures := 0
var samples := 0
var closest := INF

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if ok: return
	if failures < 10: print("PLAZA FAIL ", label)
	failures += 1

func run():
	load("res://world/env.gd").save_quality("Basic")
	game = load("res://main.tscn").instantiate()
	game.SAVE = "user://plaza-check.json"
	root.add_child(game)
	current_scene = game
	for i in 4: await process_frame
	game.save.free_play = true
	game.save.new_slot = true
	game.save.time = {"hour": 12., "season": "spring", "day": 5}
	await game.begin(false)
	var rider = game.me()
	rider.select_vehicle("walk")
	await game.teleport(game.ground(PLAZA.CENTER), true)
	for i in 18: await process_frame
	city = game.get_node("World")
	crowd = root.get_node("Crowd")
	space = rider.get_world_3d().direct_space_state
	query.exclude = [rider.get_rid()]
	query.collision_mask = rider.collision_mask
	query.shape = CapsuleShape3D.new()
	query.shape.height = 1.8
	for seat in game.content._meeting_places.seats:
		if seat[2] == ONE.TITLE: seats.append(Vector2(seat[0].x, seat[0].z))
	check(seats.size() == 32, "all interactive seats present")
	for patio in crowd.patios:
		check(not PLAZA.furnished(patio[0]), "extra café furniture in the plaza")
	crowd.fixed = {"hour": 12., "day": 5, "season": "spring"}
	crowd.quality = "High"
	crowd.MOBILE_SCALE = 1.
	crowd.clear()
	crowd.census(true)
	var locals := guests()
	var diners := locals.filter(func(a): return a.type == "diner")
	var walkers := locals.filter(func(a): return a.type == "walker")
	check(diners.size() == 2 and walkers.size() == 4, "peak daytime mix")
	check(PLAZA.visitors(crowd, PLAZA.CENTER, 0) == 0, "empty sidewalk budget")
	check(PLAZA.visitors(crowd, PLAZA.CENTER + Vector2(260., 0.), 60) == 0, "distant rider")
	crowd.enabled = false
	check(PLAZA.visitors(crowd, PLAZA.CENTER, 60) == 0, "disabled crowd")
	crowd.enabled = true
	if walkers.is_empty():
		quit(1)
		return
	var sw: int = crowd.agents.filter(func(a): return a.cat == "sidewalk").size()
	check(sw + locals.size() <= crowd.targets(crowd.player_xz()).sidewalk, "sidewalk budget")
	for a in crowd.agents.duplicate():
		if a.cat != "plaza": crowd.despawn(a)
	for a in locals:
		crowd._step(a, .05, .05, [64., 1, PLAZA.CENTER], false)
		check(a.node != null, "near avatar")
		if a.type == "diner":
			check(a.node != null and a.node.get_meta("aps")[0].current_animation == "sit", "seated clip")
			var u: float = (a.xz - ONE.ORIGIN).dot(ONE.EAST)
			var v: float = (a.xz - ONE.ORIGIN).dot(ONE.SOUTH)
			check(absf(v - ONE.runnel(u) + .82) < .03, "guest missed the stone cap")
			for seat in seats: check(a.xz.distance_to(seat) > 1.3, "guest occupying a seat")
		check(crowd.push_out(a.xz + Vector2(.1, 0.), .35, a.gy) == Vector2.ZERO, "pushing player")
	# The follower reaches the end before it catches the leader.
	if walkers.size() >= 2:
		var pair := walkers.slice(0, 2)
		pair[0].s = crowd.lines.sidewalk[pair[0].li].len - 2.1
		pair[1].s = .9
		pair[0].v0 = 1.45
		pair[1].v0 = 1.2
		for a in pair: a.dir = 1
		var gap := INF
		for i in 360:
			for a in pair: crowd._move_line(a, pair, .05, PLAZA.CENTER)
			gap = minf(gap, pair[0].xz.distance_to(pair[1].xz))
		check(gap > 1., "walkers overlapped on the circuit")
	crowd.fixed.hour = 3.
	crowd.census(false)
	check(guests().is_empty(), "plaza visitors remained overnight")
	crowd.fixed.hour = 12.
	crowd.set_exclusion_zone("plaza_check", PLAZA.CENTER, 55., true)
	crowd.census(true)
	check(guests().is_empty(), "visitor entered an exclusion zone")
	crowd.set_exclusion_zone("plaza_check", PLAZA.CENTER, 55., false)
	if not diners.is_empty():
		crowd.set_exclusion_zone("fountain", diners[0].xz, 1.5, true)
		crowd.census(true)
		check(guests().size() == 4 and guests().all(func(a): return a.type == "walker"), "crowded loop")
		crowd.set_exclusion_zone("fountain", diners[0].xz, 1.5, false)
		crowd.census(true)
		check(guests().filter(func(a): return a.type == "diner").size() == 2, "fountain did not refill")
	var main_walks := 0
	for i in crowd.lines.sidewalk.size():
		var line: Dictionary = crowd.lines.sidewalk[i]
		if line.len < 15.: continue
		if i == walkers[0].li:
			for direction in [-1,1]: sweep(i, direction, "walker", walkers[0].lane)
		elif GEO.dist(line, ONE.point(65.76,15.)) < 4.:
			main_walks += 1
			for direction in [-1,1]:
				for lane in [crowd.LANE.sidewalk, -crowd.LANE.sidewalk]:
					for type in ["ped","dog"]: sweep(i, direction, type, lane)
	check(main_walks >= 2, "missing Main Street surveys")
	print("PLAZA samples=", samples, " seat clearance=", snappedf(closest,.001), " failures=", failures)
	quit(int(failures > 0))

func guests() -> Array:
	return crowd.agents.filter(func(a): return a.cat == "plaza")

func sweep(i: int, direction: int, type: String, lane: float):
	var line: Dictionary = crowd.lines.sidewalk[i]
	var local := type == "walker"
	var a: Dictionary = crowd._agent(type, "plaza" if local else "sidewalk", line.pts[0])
	a.kind = "sidewalk"
	a.li = i
	a.dir = direction
	a.v0 = 1.
	a.v = 1.
	a.lane = lane
	a.s = 0. if direction == 1 else line.len
	a.cxs = PackedFloat32Array()
	a.yaw = GEO.yaw(GEO.tangent(line, a.s) * direction)
	for j in floori(line.len/.06):
		crowd._move_line(a, [], .06, PLAZA.CENTER)
		var v: float = (a.xz - ONE.ORIGIN).dot(ONE.SOUTH)
		if not local and (v < 1. or v > 30.): continue
		probe(a.xz, .35)
		if type == "dog":
			var heel: Vector3 = Basis(Vector3.UP, a.yaw) * crowd.HEEL
			probe(a.xz + Vector2(heel.x, heel.z), .235)
	crowd.despawn(a)

func probe(at: Vector2, radius: float):
	samples += 1
	query.shape.radius = radius
	query.transform = Transform3D(Basis.IDENTITY, game.ground(at) + Vector3.UP * .98)
	for hit in space.intersect_shape(query,1):
		check(false, "collision at %s with %s" % [at, hit.collider])
	check(city._poly_at(at).is_empty(), "building at " + str(at))
	check(at.distance_to(ONE.ORIGIN) > 1.8, "story meeting spot")
	for seat in seats: closest = minf(closest, at.distance_to(seat))
	check(closest > .62, "seat at " + str(at))
