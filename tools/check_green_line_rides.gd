extends SceneTree
# Native Green Line regression. The raster alone misses both the wall at
# the upper end of the Paperclip and the two storeys over Laurens, Haywood and Woodruff.
# Run with --headless --fixed-fps 60 --path game -s ../tools/check_green_line_rides.gd
# and -- --no-build-cache or -- --build-cache for replay.
var world: Node3D
var bike: CharacterBody3D
var failed := false

func _initialize():
	run.call_deferred()

func check(ok: bool, message: String):
	print("GREEN_LINE ", "PASS " if ok else "FAIL ", message)
	failed = failed or not ok

func stream(p: Vector2):
	world.terrain.cam.global_position = bike.global_position
	world.terrain.stream(p)
	world.update_colliders([bike.global_position])
	world.terrain.t3d.get_collision().update(true)

# Steer at the next surveyed vertex. The production bike handles throttle,
# speed, gravity, curb stepping and visual lift, with no position correction.
func ride(path: PackedVector2Array, trail: bool):
	var p := path[0]
	bike.position = Vector3(p.x, world.ground_y(p, trail) + .07, p.y)
	bike.velocity = Vector3.ZERO
	bike.speed = 0.
	bike.ground_lift = 0.
	stream(p)
	for i in 4: await physics_frame
	var next := 1
	var airborne := 0
	var max_gap := 0.
	var max_step := 0.
	Input.action_press("move_forward")
	for tick in 5400:
		p = Vector2(bike.position.x, bike.position.z)
		if tick % 60 == 0:
			stream(p)
			await physics_frame
		while next < path.size() and p.distance_to(path[next]) < .55: next += 1
		if next == path.size(): break
		var aim := p.direction_to(path[next])
		bike.rotation.y = atan2(-aim.x, -aim.y)
		var last := bike.position
		bike._drive(1. / Engine.physics_ticks_per_second)
		if tick < 30: continue # settling from the initial spawn
		var at := Vector2(bike.position.x, bike.position.z)
		var visual: float = bike.position.y + bike.visual.position.y
		airborne += int(not bike.is_on_floor())
		max_gap = maxf(max_gap, absf(visual - world.ground_y(at, trail)))
		max_step = maxf(max_step, last.distance_to(bike.position))
	Input.action_release("move_forward")
	check(next == path.size() and airborne == 0 and max_gap < .16 and max_step < .4,
			"%s to %s, reached %s, airborne %d, gap %.3f, step %.3f" % [path[0], path[-1], p, airborne, max_gap, max_step])

func check_levels(center: Vector2, direction: Vector2, first: Vector2, last: Vector2, outer: float, polyline: Array[Vector2] = []):
	bike.position = Vector3(center.x, world.ground_y(center), center.y)
	stream(center)
	for i in 4: await physics_frame
	direction = direction.normalized()
	var clearance := INF
	var offset := 0.
	var lanes := 0
	for lane: float in [-outer, -2.5, 0., 2.5, outer]:
		var found := false
		for i in range(-50, 51):
			var at := center + direction * (.2 * i) + direction.orthogonal() * lane
			var street: float = world.terrain.height(at.x, at.y) + world.Y.roads
			offset = maxf(offset, absf(world.ground_y(at, false, true, street) - street))
			var start := Vector3(at.x, street + .08, at.y)
			var query := PhysicsRayQueryParameters3D.create(start, start + Vector3.UP * 10., 1, [bike.get_rid()])
			var hit := world.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty(): continue
			found = true
			clearance = minf(clearance, hit.position.y - street)
		lanes += int(found)
	check(lanes == 5 and clearance > 5. and offset < .03, "five road offsets, clearance %.3f, road error %.3f" % [clearance, offset])
	check(not world._trail_x_core(center) and world.ground_y(center, true) > world.ground_y(center) + 5.,
			"upper trail and lower road are separate, without an at-grade crosswalk")

	# Trail walkers add the nominal trail lift themselves. Their feet and
	# a rider recovering by height must follow the same eased landings.
	var crowd_gap := 0.
	var recovery_gap := 0.
	var covered := 0
	var segs: PackedVector2Array = PackedVector2Array(polyline) if polyline.size() >= 2 else PackedVector2Array([first, last])
	var per_seg := maxi(8, roundi(320.0 / float(segs.size() - 1)))
	for si in segs.size() - 1:
		var a := segs[si]
		var b := segs[si + 1]
		var side := a.direction_to(b).orthogonal()
		for i in per_seg + 1:
			var p := a.lerp(b, float(i) / float(per_seg))
			var top: float = world.ground_y(p, true)
			crowd_gap = maxf(crowd_gap, absf(world.ground_y(p, true, false) + world.Y.trail - top))
			for lane in [-1., 1.]:
				var q := p + side * float(lane)
				if preload("res://camera/canopy.gd").in_crown(Vector3(q.x, top + 1.65, q.y), world):
					covered += 1
			recovery_gap = maxf(recovery_gap, absf(world.ground_y(p, false, true, top) - top))
	check(covered == 0 and not world.tree_spots.is_empty(), "%d rider positions inside trees" % covered)
	check(crowd_gap < .02 and recovery_gap < .02, "walking gap %.3f, recovery gap %.3f" % [crowd_gap, recovery_gap])

func check_routes(data: Dictionary):
	var guide = load("res://content/road_guidance.gd").new()
	guide.thread.wait_to_finish()
	var g: AStar2D = guide.trail_graph
	var from := g.get_closest_point(Vector2(4968.5, 1150.))
	var to := g.get_closest_point(Vector2(4978.7, 1170.1))
	var route := g.get_point_path(from, to)
	var bridge: int = world._on_bridge(Vector2(4976.926, 1153.97))
	var upper := g.get_closest_point(Vector2(4976.926, 1153.97))
	check(bridge >= 0 and route.has(g.get_point_position(upper)) and absf(guide._point_y(upper, world) - 17.25) < .05,
			"guidance between the two paths uses the upper route")
	var verdae := preload("res://world/verdae_trail.gd")
	var v_from := g.get_closest_point(Vector2(6028.0, 2612.8))
	var v_to := g.get_closest_point(verdae.MILLENNIUM_END)
	var v_route := g.get_point_path(v_from, v_to)
	var v_mid := g.get_closest_point(verdae.TRUSS_CENTER)
	check(world._on_bridge(verdae.TRUSS_CENTER) >= 0 and v_route.size() > 30
			and v_route.has(g.get_point_position(v_mid))
			and absf(guide._point_y(v_mid, world) - verdae.verdae_top(verdae.TRUSS_CENTER)) < .25
			and v_route[-1].distance_to(verdae.MILLENNIUM_END) < 12.0,
			"guidance crosses Verdae Bridge (y=%.2f) and continues to Millennium Blvd (%d pts, end %s)" % [
				guide._point_y(v_mid, world), v_route.size(), v_route[-1] if not v_route.is_empty() else Vector2.ZERO])
	var crowd = load("res://crowd/crowd.gd").new()
	var traffic = load("res://crowd/traffic.gd").new()
	traffic.crowd = crowd
	crowd.lines.trail = data.trail.map(func(line): return traffic.GEO.line(line))
	crowd.grid.trail = crowd._index(crowd.lines.trail)
	traffic.setup(traffic.build_road_graph([data.roads[3503], data.roads[932], data.roads[3052], data.roads[4191], data.roads[1643], data.roads[1645]], Vector3.ZERO, crowd._index))
	check(not traffic.bad(0) and traffic.tcross(0).is_empty(), "Haywood traffic has no trail stop")
	check(not traffic.bad(1) and traffic.tcross(1).is_empty(), "Woodruff traffic has no trail stop")
	check(not traffic.bad(2) and traffic.tcross(2).is_empty(), "Verdae WB traffic has no trail stop")
	check(not traffic.bad(3) and traffic.tcross(3).is_empty(), "Verdae EB traffic has no trail stop")
	check(traffic.tcross(4).is_empty() and traffic.tcross(5).is_empty(), "I-85 WB/EB traffic has no trail stop")
	traffic.free()
	crowd.free()

func run():
	world = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.force_quality = "High"
	world.prepared_boot = true
	world.async_boot = true
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(data)
	var trail: PackedVector2Array = world._clean(data.trail[34].slice(-45) + data.trail[35].slice(1, 2))
	var road: PackedVector2Array = world._clean(data.roads[1150].pts.slice(-7))
	var spur: PackedVector2Array = world._clean(data.trail[37] + data.trail[35].slice(1, 2))
	var haywood: PackedVector2Array = world._clean(data.trail[0].slice(-2, -1) + data.trail[63] + data.trail[65].slice(1, 2))
	var street: PackedVector2Array = world._clean(data.roads[3503].pts.slice(2, 9))
	var south: PackedVector2Array = world._clean(data.trail[64])
	var north := PackedVector2Array()
	for line: Array in data.trail:
		if line.size() > 1 and line[0] == [4968.5, 1150.]:
			north = world._clean(line)
			break
	check(not north.is_empty() and south[-1].distance_to(Vector2(4978.7, 1170.1)) < .1 and north[0].distance_to(Vector2(4968.5, 1150.)) < .1
			and north[-1] == haywood[1] and south[0] == haywood[-2], "Haywood access paths join their forks and end on opposite sidewalks")
	# Follow the last 20 m of sidewalk as well as the access paths.
	if not north.is_empty(): north.insert(0, north[0].move_toward(Vector2(4838.3, 1298.2), 20.))
	south.append(south[-1].move_toward(Vector2(4867.3, 1296.9), 20.))
	# The two Reedy spans share the same two junctions. The west span
	# runs against the order of the survey. Include the bends on each bank.
	var west: Array = data.trail[30].duplicate()
	west.reverse()
	var approach: Array = data.trail[29].slice(9, -1)
	var bank: Array = data.trail[32].slice(1, 13)
	var drive: Array = data.roads[3783].pts.slice(1) + data.roads[1840].pts.slice(1) + data.roads[1839].pts.slice(1, 6)
	var verdae := preload("res://world/verdae_trail.gd")
	var v_full: PackedVector2Array = world._clean(data.trail[68])
	var v_split := -1
	for i in v_full.size():
		if v_full[i].distance_to(verdae.LAUREL_B) < 0.5:
			v_split = i
			break
	var verdae_bridge_run: PackedVector2Array = v_full.slice(maxi(0, v_full.size() - 57), v_split + 1) if v_split > 0 else PackedVector2Array()
	var millennium_run: PackedVector2Array = v_full.slice(maxi(0, v_split - 1)) if v_split > 0 else PackedVector2Array()
	var verdae_spur := PackedVector2Array()
	for line: Array in data.trail:
		if line.size() > 1 and Vector2(float(line[-1][0]), float(line[-1][1])).distance_to(verdae.NORTH_SPUR_END) < 0.25:
			verdae_spur = world._clean(line)
			break
	check(verdae_bridge_run.size() >= 15 and millennium_run.size() >= 25 and verdae_spur.size() >= 10
			and v_full[-1].distance_to(verdae.MILLENNIUM_END) < 0.25,
			"Verdae bridge + Laurel Creek + CU-ICAR -> Millennium Blvd & north spur wired")
	var verdae_wb: PackedVector2Array = world._clean(data.roads[3052].pts.slice(7, 10))
	var verdae_eb: PackedVector2Array = world._clean(data.roads[4191].pts.slice(2, 5))
	var paths := [trail, spur, haywood, north, south,
			world._clean(data.trail[65]), world._clean(data.trail[66]), world._clean(data.trail[67]),
			verdae_bridge_run, millennium_run, verdae_spur,
		PackedVector2Array([Vector2(-2505.0, -3633.0), Vector2(-2479.3, -3610.2), Vector2(-2467.2, -3598.9), Vector2(-2440.0, -3573.5)]),
		world._clean(approach + west + bank),
		world._clean(approach + data.trail[31] + bank),
		world._clean(data.trail[32].slice(-6) + data.trail[33].slice(1, 7))]
	var roads := [road, street, world._clean(data.roads[932].pts.slice(2, 10)),
		verdae_wb, verdae_eb,
		PackedVector2Array([Vector2(-533.3, -315.9), Vector2(-524.1, -332.7), Vector2(-511.5, -358.5), Vector2(-501.8, -385.2)]),
		PackedVector2Array([Vector2(-2524.0, -3460.0), Vector2(-2519.7, -3502.5), Vector2(-2515.6, -3543.6), Vector2(-2508.4, -3591.6)]),
		PackedVector2Array([Vector2(-3595.0, -5366.6), Vector2(-3631.0, -5364.4), Vector2(-3668.0, -5362.4), Vector2(-3706.0, -5360.2)]),
		world._clean(data.roads[304].pts.slice(-4) + drive),
		world._clean(data.roads[305].pts.slice(1) + drive)]
	world.world_json = data
	root.add_child(world)
	await world.build()
	world._bc_late_step(1e9)
	world.set_process(false)
	world.set_physics_process(false)
	for path: PackedVector2Array in paths + roads:
		for p in path:
			var key: Vector2i = world._tkey(p)
			if not world._built.has(key): world._build_tile(key)
	var riders := Node3D.new()
	root.add_child(riders)
	bike = load("res://player/player.gd").new()
	bike.name = "1"
	bike.mode = "bike"
	riders.add_child(bike)
	bike.set_physics_process(false)
	bike.set_process(false)
	await check_levels(Vector2(1905.79, -696.328), Vector2(23.8, 14.4), Vector2(1812.8, -668.), Vector2(1975.9, -718.), 4.75)
	await check_levels(Vector2(4976.926, 1153.97), Vector2(17.3, -18.7), haywood[2], haywood[-2], 7.5)
	var woodruff := preload("res://world/woodruff_trail.gd")
	await check_levels(woodruff.CENTER, woodruff.ROAD_AXIS, woodruff.CENTER - woodruff.AXIS * 32.,
			woodruff.CENTER + woodruff.AXIS * 32., 7.5)
	# Verdae Pedestrian Bridge over divided Verdae Blvd (WB & EB carriageways).
	await check_levels(Vector2(6082.09, 2731.30), Vector2(-0.9788, 0.2049),
			verdae.VERDAE_PTS[0], verdae.VERDAE_PTS[-1], 4.0, verdae.VERDAE_PTS)
	await check_levels(Vector2(6081.35, 2741.36), Vector2(0.9762, -0.2169),
			verdae.VERDAE_PTS[0], verdae.VERDAE_PTS[-1], 4.0, verdae.VERDAE_PTS)
	# I-85 underpass clearance (CityGIS OID=507 alignment under I-85 WB & EB bridges).
	var i85_clear := INF
	for ip: Vector2 in [Vector2(6546.66, 3304.77), Vector2(6552.96, 3320.39)]:
		var gy: float = world.ground_y(ip, true)
		bike.position = Vector3(ip.x, gy, ip.y)
		stream(ip)
		for _f in 3: await physics_frame
		var q85 := PhysicsRayQueryParameters3D.create(Vector3(ip.x, gy + 0.2, ip.y), Vector3(ip.x, gy + 14.0, ip.y), 1, [bike.get_rid()])
		var h85 := world.get_world_3d().direct_space_state.intersect_ray(q85)
		if not h85.is_empty():
			i85_clear = minf(i85_clear, h85.position.y - gy)
	check(i85_clear > 5.5 and is_finite(i85_clear) and not world._trail_x_core(Vector2(6546.66, 3304.77))
			and not world._trail_x_core(Vector2(6552.96, 3320.39)),
			"I-85 underpass overhead clearance %.3f m, no at-grade crosswalk" % i85_clear)
	check(not world._trail_x_core(Vector2(4972.6, 1158.7)), "no second crosswalk beside the truss")
	check_routes(data)
	for on_trail in [true, false]:
		for path: PackedVector2Array in (paths if on_trail else roads):
			if path.size() < 2:
				check(false, "incomplete surveyed route")
				continue
			await ride(path, on_trail)
			path.reverse()
			await ride(path, on_trail)
	riders.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
	quit(int(failed))
