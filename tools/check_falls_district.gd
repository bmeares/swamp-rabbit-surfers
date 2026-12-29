extends "res://../tools/check_reedy.gd"
# What Falls Park is made of: the parts of its model (assets/v3/falls_core.glb) and what the game makes of each, the plan of its
# paths (data/falls_district.json) against the bridge's numbers (world/liberty.gd), and what falls_district.gd builds from the plan.
# How the finished park stands, walks and swims is check_reedy.gd's business. 10 s.
#   tools/run_check.sh check_falls_district
const PARTS := {"falls_park_terrain": "reedy_ground", "granite_ledges": "reedy_rock", "falls_built": "reedy_rock", "water": "reedy_water", "cascade_sheets": "reedy_water"}
var D: FallsDistrict

func tag() -> String: return "FALLS_CHECK"

func run():
	await stage()
	D = w.get_node("FallsDistrict")
	parts()
	hops()
	swim_level()
	plan()
	built()
	paving()
	river_walks()
	done()

func parts():
	var glb: Node3D = w.landmarks.falls_park
	var wrong := []
	for n: String in PARTS:
		var m := glb.find_child(n, true, false) as MeshInstance3D
		var a: Array = m.mesh.surface_get_arrays(0) if m else []
		if m == null or m.mesh.get_surface_count() != 1 or a[Mesh.ARRAY_COLOR] == null or a[Mesh.ARRAY_COLOR].is_empty(): wrong.append(n + " is missing or has no colours of its own")
		elif not m.material_override is ShaderMaterial or m.material_override.shader.resource_path.get_file().get_basename() != PARTS[n]: wrong.append(n + " is not dressed")
	check(wrong.is_empty(), "the model's five parts are there, painted and dressed; %s" % ", ".join(wrong))
	var ground := glb.find_child("falls_park_terrain", true, false) as MeshInstance3D
	var body := glb.find_child("falls_park_ground", true, false) as StaticBody3D
	check(body != null and body.get_child(0).shape.get_faces() == ground.mesh.get_faces() and ground.mesh.get_faces().size() > 20000, "one stands on the very ground that is drawn: %d triangles" % (ground.mesh.get_faces().size() / 3))
	var solids := glb.find_children("solids*", "StaticBody3D", true, false)
	check(solids.size() == 1 and solids[0].get_child(0).shape.get_faces().size() > 15000, "stones and walls are solid: %d triangles" % (solids[0].get_child(0).shape.get_faces().size() / 3 if solids else 0))
	# the numbers know the drawn ground: every corner of its mesh
	var off := []; var n := 0
	var vs: PackedVector3Array = ground.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in vs:
		if not F.inside(Vector2(v.x, v.z)): continue
		n += 1
		var lo := INF; var hi := -INF   # at the foot of a wall the truth lies between two of its half-metre samples
		for o: Vector2 in [Vector2.ZERO, Vector2(.5, 0), Vector2(-.5, 0), Vector2(0, .5), Vector2(0, -.5)]:
			var y: float = F.ground(Vector2(v.x, v.z) + o)
			lo = minf(lo, y); hi = maxf(hi, y)
		if v.y < lo - 0.1:   # earth under the plaza's paving: there the numbers mean the paving
			q.from = ground.global_transform * v + Vector3.UP * 0.05; q.to = q.from + Vector3.UP * 9.0; q.collision_mask = DRAWN
			if w.get_world_3d().direct_space_state.intersect_ray(q): continue
		if v.y > hi + 0.1 or v.y < lo - 0.1: off.append([maxf(v.y - hi, lo - v.y), pt(at_world(Vector2(v.x, v.z)))])
	check(n > 3000 and off.size() <= n / 100, "FIELD.ground knows the drawn ground: %d of %d corners off by more than 10 cm; %s" % [off.size(), n, worst(off)])
	var dry := []
	for m: Node3D in glb.find_children("mist_*", "Node3D", true, false):
		var at := m.global_position
		if down(Vector2(at.x, at.z), at.y + 1.5, at.y - 2.0, WET).is_empty(): dry.append(m.name)
	check(w.mists.size() >= 3 and dry.is_empty(), "mist rises at the foot of the falls: %d places, over dry land %s" % [w.mists.size(), dry])

## The row of stepping stones across the sill of the pool, by the numbers: short hops, level stones, all above the water.
func hops():
	var row := [Vector2(11, 79.8), Vector2(13.7, 79), Vector2(16.5, 79.9), Vector2(19.3, 78.9), Vector2(22.2, 79.5), Vector2(25.2, 80.5), Vector2(28, 79.9), Vector2(30.8, 80.9), Vector2(33.6, 80)]
	var pool: float = F.water(w._falls_at(Vector2(20, 74)))
	var gap := 0.0; var step := 0.0; var low := INF
	for i in row.size():
		var top: float = F.top(w._falls_at(row[i]))
		low = minf(low, top - pool)
		if i == 0: continue
		step = maxf(step, absf(top - F.top(w._falls_at(row[i - 1]))))
		var wet := 0
		for k in 101: wet += int(F.top(w._falls_at(row[i - 1].lerp(row[i], k / 100.0))) < pool + 0.1)
		gap = maxf(gap, row[i - 1].distance_to(row[i]) * wet / 100.0)
	check(gap <= 1.8 and step <= 0.5 and low > 0.2, "the stepping stones are a hop apart: %.2f m of water between two at most, %.2f m up or down, all %.2f m out of the water" % [gap, step, low])

func swim_level():   # one swims on the water that is drawn
	rider("walk", Vector2(-27.7, 76.1))
	var swim := swimmer()
	var water := w.landmarks.falls_park.find_child("water", true, false) as MeshInstance3D
	var vs: PackedVector3Array = water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var n := 0; var off := []
	for i in range(0, vs.size(), 7):
		var at: Vector3 = water.global_transform * vs[i]
		var hit: Dictionary = swim.water_at(Vector2(at.x, at.z))
		if hit.kind != "pool" or hit.depth < swim.SWIM_DEPTH: continue
		n += 1
		if absf(hit.surface - at.y) > 0.05: off.append([absf(hit.surface - at.y), "%s drawn %.2f" % [pt(Vector2(at.x, at.z)), at.y]])
	check(n >= 60 and off.size() <= n / 50, "one swims on the water that is drawn: %d of %d places off by more than 5 cm; %s" % [off.size(), n, worst(off)])

func plan():
	var L: GDScript = w.LIBERTY
	var T: Dictionary = D.plan.tiers
	var deck: Dictionary = T.deck
	var ends := maxf(L.at(L.EAST).distance_to(Vector3(deck.east[0], deck.east[2], deck.east[1])), L.at(L.WEST).distance_to(Vector3(deck.west[0], deck.west[2], deck.west[1])))
	check(ends < 0.01 and Vector2(deck.center[0], deck.center[1]).distance_to(L.CENTER) < 0.001 and is_equal_approx(deck.radius, L.RADIUS) and is_equal_approx(deck.half_width, L.WALK), "the plan's bridge is world/liberty.gd's, its ends within %.3f m (else run tools/falls_paths_2026.py)" % ends)
	var path := {}
	for e in T.paths: path[e.id] = e
	var ids := ["falls_west_shelf_link", "falls_west_deck_landing", "falls_east_plateau_path", "falls_east_left_fork"]
	check(ids.all(func(id): return path.has(id)), "the four raised paths of the park are in the plan: %s" % ", ".join(path.keys()))
	var west: Array = path.falls_west_deck_landing.pts[0]
	check(Vector2(west[0], west[1]).distance_to(Vector2(L.at(L.WEST).x, L.at(L.WEST).z)) < 0.05 and absf(path.falls_west_deck_landing.y_start - L.deck_y(L.WEST)) < 0.01, "the west landing begins at the end of the deck, on its height (%.3f)" % path.falls_west_deck_landing.y_start)
	check([path.falls_east_plateau_path.y_start, path.falls_east_left_fork.y_start].all(func(y): return absf(y - L.deck_y(L.EAST)) < 0.01), "both ways from the plaza begin on the height of the deck's east end (%.3f)" % L.deck_y(L.EAST))
	var tall := 0.0
	for f in T.stairs[0].flights:
		if f.n > 0: tall = maxf(tall, (f.y1 - f.y0) / f.n)
	check(T.stairs.size() == 1 and T.stairs[0].id == "west_srt_to_shelf" and tall < 0.18, "one stair, from the trail up to the bridge's west end, with steps of %.1f cm" % (tall * 100))

func built():
	var missing := ["falls_tier_concrete", "falls_tier_concrete_collision", "falls_tier_concrete_brick_collision", "falls_tier_walls_collision", "falls_tier_rail_collision"].filter(func(n): return D.find_child(n, true, false) == null)
	check(missing.is_empty() and D.collision_count >= 20 and D.walk_meshes.has("walk"), "the paths, their walls and rails are built and solid: %d bodies, missing %s" % [D.collision_count, missing])
	var steep := []
	for id: String in D.tier_report:
		var r = D.tier_report[id]
		if r is Dictionary and (r.get("grade", 0.0) > 0.14 or r.get("max_riser", 0.0) > 0.18): steep.append(id)
	check(D.tier_report.has("west_srt_to_shelf") and steep.is_empty(), "no path is too steep to ride, no step too high to climb; %s" % ", ".join(steep))
	check(w.stats.get("falls_water_found", false) and w.stats.get("falls_cascade_sheets", false) and w._bench_segs.size() > 1000, "the world knows the falls' water and %d pieces of path" % w._bench_segs.size())

# Test the seams between paths too. A metre between rays can miss the whole lip of an overlapping slab.
func paving():
	var errors := []
	var risers := 0
	for route in [
		["west stair", Vector2(-26.7,72.8), Vector2(-45.4,69.47)],
		["shelf", Vector2(-45.4,69.47), Vector2(-56.,70.)],
		["apron", Vector2(-56.,70.), Vector2(-61.3,71.1)],
		["landing", Vector2(-51.8,73.95), Vector2(-54.24,69.85)],
		["flagstones", Vector2(-54.24,69.85), Vector2(-54.1,74.6)],
		["bank", Vector2(-16.9,48.34), Vector2(-15.,48.2)],
		["brick", Vector2(-15.,48.2), Vector2(-13.2,50.3)],
		["lodge", Vector2(56.8,61.9), Vector2(58.25,59.9)]]:
		var a: Vector2 = route[1]
		var b: Vector2 = route[2]
		var count := ceili(a.distance_to(b) / .04)
		var last := NAN
		for i in count + 1:
			var at := a.lerp(b, float(i) / count)
			var y: float = w.ground_y(at)
			var hit := down(at, y + .7, y - .7)
			var bank: bool = route[0] in ["bank", "brick"]
			if not hit or hit.collider.name == "falls_tier_walls_collision" or (not bank and hit.collider.name == "falls_park_ground"):
				errors.append("%s has no paving at %s" % [route[0], pt(at)])
				break
			var step := absf(hit.position.y - last)
			var stair: bool = route[0] == "west stair"
			if stair and step > .13: risers += 1
			# The trail's bed under the first step is 23 cm below its concrete.
			var on_walk := not bank and (not stair or at.x < -29.6)
			var off: bool = on_walk and hit.collider.name == "falls_tier_concrete_collision" and absf(hit.position.y - y) > .01
			# At the model boundary the bank changes from park ground to Terrain3D.
			var limit := .21 if stair else (.18 if bank else .035)
			if step > limit or off:
				errors.append("%s at %s, step %.3f, height error %.3f" % [route[0], pt(at), step, hit.position.y - y])
				break
			last = hit.position.y
	check(risers == 39 and errors.is_empty(), "%d risers across the two flights, landing errors [%s]" % [risers, ", ".join(errors)])

# The bridge has two floors here. A downward ray on its own misses the side walls.
func river_walks():
	var crossing := Vector2(16.6, -58.1)
	var low: float = w.ground_y(crossing, false, true, 2.7)
	var high: float = w.ground_y(crossing, false, true, 6.)
	var floor_hit := down(crossing, low + .2, low - .2)
	var tread := down(crossing, high + .2, high - .2)
	check(high - low > 2.5 and floor_hit.get("collider") == D.get_node("gis_walk_walks_collision")
		and tread.get("collider") == D.get_node("Main_Street_bridge_stair_treads_collision")
		and absf(tread.position.y - high) < .01, "east walk and bridge stair have distinct, solid heights")
	for path in D.bench_profiles:
		if path.id not in ["gis_21_0", "gis_319_0"]: continue
		var clear := true
		var worst_step := 0.
		var last := NAN
		for k in path.P.size() - 1:
			for j in 30:
				var at: Vector2 = path.P[k].lerp(path.P[k + 1], (j + .5) / 30.)
				var y: float = w.ground_y(at, false, true, path.h[k])
				var hit := down(at, y + 2.2, y - .2)
				if not hit or absf(hit.position.y - y) > .04:
					clear = false
					continue
				if is_finite(last): worst_step = maxf(worst_step, absf(hit.position.y - last))
				last = hit.position.y
		check(clear and worst_step < .04, "%s is clear with a maximum lip of %.3f m" % [path.id, worst_step])
