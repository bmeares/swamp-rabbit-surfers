# Run against the streamed world so a missing cooked bridge fails this test.
extends SceneTree

class TestMain extends Node3D:
	func ground(p: Vector2, under := false, lift := true) -> Vector3:
		return Vector3(p.x, get_node("World").ground_y(p, under, lift), p.y)

class TestCrowd extends Node:
	var main: TestMain

var failed := 0
var samples := [0,0,0]
var worst_grade := 0.
var headroom := INF
var world
var traffic
var air := PhysicsShapeQueryParameters3D.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, issue: String) -> void:
	if ok: return
	if failed <= 8: print("FAIL ", issue)
	failed += 1

func run() -> void:
	var main := TestMain.new()
	root.add_child(main)
	world = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.async_boot = true
	world.prepared_boot = true
	main.add_child(world)
	await world.build()
	world._bc_late_step(1e9)
	world.set_physics_process(false)
	world.set_process(false)
	world.tier = world.tier.duplicate()
	world.tier.stream = 165.
	var crowd := TestCrowd.new()
	crowd.main = main
	main.add_child(crowd)
	traffic = load("res://crowd/traffic.gd").new()
	traffic.crowd = crowd
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = .35
	air.shape = capsule
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var spans: Dictionary = world.ROAD_SPANS.survey().spans
	var lower := {}
	for span: Dictionary in spans.values():
		for k: String in span.under: lower[k] = true
	var selected := []
	var indices := {}
	var lines := {}
	var sites := {}
	for r: Dictionary in data.roads:
		if r.pts.size() < 2: continue
		var k: String = world._pg_key(r.pts[0], r.pts[-1])
		var highway: bool = k in world.I85_SPANS
		var parkins: bool = r.get("name", "") == "Parkins Mill Road"
		if not (spans.has(k) or lower.has(k) or highway or parkins): continue
		if traffic.V.has(r["class"]):
			indices[k] = selected.size()
			selected.append(r)
		var line: PackedVector2Array = world._clean(r.pts)
		lines[k] = line
		if parkins: lower[k] = true
		if not highway and not spans.has(k): continue
		var centre := (line[0] + line[-1]) * .5
		var at := centre
		for q: Vector2 in sites:
			if centre.distance_to(q) < 32.:
				at = q
				break
		sites.get_or_add(at, []).append(k)
	var graph: Dictionary = traffic.build_road_graph(selected, Vector3.ZERO, func(_lines): return {})
	traffic.roads = graph.roads
	var crossed := 0
	for origin: Vector2 in sites:
		world.terrain.cam.global_position = world._at(origin, 2.)
		world.terrain.stream(origin)
		world.stream([origin], -1)
		world.update_colliders([world._at(origin)])
		for frame in 4: await physics_frame
		var under := {}
		var decks := {}
		var start := failed
		for k: String in sites[origin]:
			var spec: Dictionary = spans.get(k, {})
			var index: int = world._pg_bridge_idx.get(k, -1)
			check(index >= 0, "Missing profiled deck " + k)
			if index < 0: continue
			decks[index] = k
			var rec: Array = world._osm_bridge_lines[index]
			# Extended ends can reach beyond the old survey line. Test every
			# metre of the rendered deck and keep the original routing key.
			if spans.has(k):
				check(rec[12] == k, "Deck lost its survey key " + k)
			sweep(rec[0], float(rec[1]), indices.get(k, -1), {}, false)
			crossed += 1
			if k in world.I85_SPANS:
				for low: String in lower:
					if indices.has(low) and selected[indices[low]].get("name", "") == "Parkins Mill Road":
						under[low] = true
			for low: String in spec.get("under", []): under[low] = true
		for k: String in under:
			if not indices.has(k): continue
			var r: Dictionary = selected[indices[k]]
			var hw: float = world.ROAD_W[r["class"]] * .5
			hw = minf(hw, float(world._pg.road_hw.get(k, hw)))
			sweep(lines[k], hw, indices[k], decks, r.get("name","") == "Parkins Mill Road")
		print("CROSSING ", origin, " spans=", sites[origin], " failures=", failed - start)
	check(crossed == spans.size()+world.I85_SPANS.size(), "Missing source spans")
	check(samples[0] > 1900 and samples[1] > 100 and samples[2] > 100, "Too few deck and street probes")
	check(is_finite(headroom) and headroom >= 5.59 and headroom < 5.9, "Exit 42 clearance differs from survey")
	check_transit(main)
	print("CITY_CROSSINGS probes=%s spans=%d max_grade=%.2f%% min_385_clearance=%.2fm failures=%d" % [samples,crossed,worst_grade*100.,headroom,failed])
	traffic.free()
	quit(int(failed > 0))

func check_transit(main: TestMain) -> void:
	# Actual 509 positions on Townes under Academy and 508 positions on
	# North Church over East Stone and Park, including both short-span crests.
	var content = load("res://content/content.gd").new()
	content.main = main
	for trip in [[Vector2(307.6,-1329.4), Vector2(9.2,-25.5), false],
			[Vector2(311.,-1338.9), Vector2(9.2,-25.5), false],
			[Vector2(1416.7,-1514.8), Vector2(-14.6,22.2), true],
			[Vector2(1057.11,-1198.44), Vector2(-167.3,139.8), true]]:
		var p: Vector2 = trip[0]
		var deck: float = world.bridge_road_y(p)
		var ground: float = world.ground_y(p)
		var got: float = content._bus_road_y(p, trip[1])
		check(is_finite(deck) and deck - ground > 3. and absf(got - (deck if trip[2] else ground)) < .05,
				"Greenlink level at %s, bus %.2f deck %.2f street %.2f" % [p,got,deck,ground])
	content.free()

func sweep(line: PackedVector2Array, hw: float, ri: int, decks: Dictionary, parkins: bool) -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var road := (2 if parkins else 1) if not decks.is_empty() else 0
	for i in line.size()-1:
		var a := line[i]
		var b := line[i+1]
		var side := a.direction_to(b).orthogonal()
		var n := maxi(1, ceili(a.distance_to(b)*2.))
		var step := a.distance_to(b) / n
		if step < .01: continue
		for offset: float in [-.7, 0., .7]:
			var prior := NAN
			for j in n+1:
				var p: Vector2 = a.lerp(b, float(j)/n) + side * offset * hw
				var probe: Array = world._bridge_probe(p)
				if road and (probe.is_empty() or not decks.has(probe[0])):
					prior = NAN
					continue
				if probe.is_empty():
					check(false, "Missing deck at %s" % p)
					continue
				var y: float = (world.ground_y(p,false,false) + world.Y.roads) if road else world.bridge_deck_top(p)
				if ri >= 0:
					var car: float = traffic._gy({"xz":p,"ri":ri},0.)
					check(absf(car-y)<.06, "Traffic at %s has height %.2f, road %.2f" % [p,car,y])
				var q := Vector3(p.x, y, p.y)
				if road == 1:
					var ceiling := space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*2.,q+Vector3.UP*18.))
					check(not ceiling.is_empty(), "No physical deck above %s" % q)
					if not ceiling.is_empty():
						var clear: float = ceiling.position.y - y
						check(clear >= 4.5, "Only %.2f m clear above %s" % [clear, q])
						if decks[probe[0]] in world.ROAD_SPANS.EXIT_42:
							headroom = minf(headroom, clear)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP,q-Vector3.UP))
				check(not hit.is_empty() and absf(hit.position.y-y)<.085, "Road support at %s" % q)
				air.transform = Transform3D(Basis.IDENTITY,q+Vector3.UP*.975)
				check(space.intersect_shape(air,1).is_empty(),"Rider obstruction at %s" % q)
				if is_finite(prior):
					var grade := absf(y-prior)/step
					worst_grade = maxf(worst_grade,grade)
					check(grade <= .12,"Grade %.2f at %s" % [grade,p])
				prior = y
				samples[road] += 1
