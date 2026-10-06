extends SceneTree
# b36 FIXES: probe the crew-ride checkpoint markers (q_knox_district timed_route). For each stop: how much of the marker
# disc (stop radius, |dy| < 4 m) is open ground, and how much of it a rider can actually REACH from the street: a flood
# fill over 0.5 m cells (sphere r 0.45 m at hip height free, ground step < 0.6 m) seeded on the guidance route 30 m out.
# Also prints the blockers met on the straight line from the route's last bend to the marker centre.
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/probe_b36_knox_markers.gd
var host: Node

func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	var q: Dictionary = host.content.data.quests["q_knox_district"]
	var sp: Dictionary = {}
	for s in q.steps:
		if s.get("activity", "") == "timed_route": sp = s
	var road = load("res://content/road_guidance.gd").new()
	while not road.ready:
		road.update(Vector2.ZERO, Vector2(1, 1), 0.016)
		await process_frame
	var prev: Vector3 = host.content.place(sp.place)
	for stop in sp.checkpoints:
		var dest: Vector3 = host.content.place(stop.place)
		var goal := Vector2(dest.x, dest.z)
		road._solve(Vector2(prev.x, prev.z), goal)
		# seed: the route point about 30 m before the marker (or the route's start)
		var seed := Vector2(prev.x, prev.z)
		var L: float = road.length()
		if L > 30.0: seed = road.sample(L - 30.0)[0]
		var last_bend: Vector2 = road.path[-1] if road.path.size() > 0 else seed
		await host.teleport(dest)
		for i in 90: await physics_frame
		var space: PhysicsDirectSpaceState3D = host.me().get_world_3d().direct_space_state
		var shape := SphereShape3D.new(); shape.radius = 0.45
		var qp := PhysicsShapeQueryParameters3D.new(); qp.shape = shape
		qp.exclude = [host.me().get_rid()]
		var cell := 0.5
		var half := 40
		var origin := goal
		var free_at := func(c: Vector2i) -> Array:  # [free, ground y]
			var at2 := origin + Vector2(c) * cell
			var g: Vector3 = host.ground(at2)
			qp.transform = Transform3D(Basis(), g + Vector3.UP * 0.9)
			return [space.intersect_shape(qp, 1).is_empty(), g.y]
		var seed_c := Vector2i(((seed - origin) / cell).round())
		seed_c = seed_c.clamp(Vector2i(-half, -half), Vector2i(half, half))
		var seen := {}
		var info := {}
		var stack: Array[Vector2i] = [seed_c]
		var first: Array = free_at.call(seed_c)
		info[seed_c] = first
		seen[seed_c] = true
		var reach_in := 0
		var nearest := INF
		var r := float(stop.radius)
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			if not info[c][0]: continue
			var o := Vector2(c) * cell
			var gy: float = info[c][1]
			if o.length() < r and absf(gy - dest.y) < 4.0:
				reach_in += 1
				nearest = minf(nearest, o.length())
			for nb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + nb
				if seen.has(n) or absi(n.x) > half or absi(n.y) > half: continue
				seen[n] = true
				info[n] = free_at.call(n)
				if info[n][0] and absf(float(info[n][1]) - gy) < 0.6: stack.append(n)
				elif info[n][0]: seen.erase(n)  # a ledge from this side; may be reachable from another
		var disc := 0
		for ix in range(-int(r / cell), int(r / cell) + 1):
			for iz in range(-int(r / cell), int(r / cell) + 1):
				if Vector2(ix, iz).length() * cell < r: disc += 1
		# blockers on the straight line from the seed to the centre
		var hits := []
		var a := Vector3(seed.x, host.ground(seed).y + 0.9, seed.y)
		var b := Vector3(goal.x, dest.y + 0.9, goal.y)
		var ex := [host.me().get_rid()]
		for k in 6:
			var rq := PhysicsRayQueryParameters3D.create(a, b)
			rq.exclude = ex
			var h := space.intersect_ray(rq)
			if h.is_empty(): break
			var hp: Vector3 = h.position
			hits.append("%s@%.1fm" % [str(h.collider.name) if h.collider else "?", Vector2(hp.x - goal.x, hp.z - goal.y).length()])
			ex.append(h.rid)
		print("KNOX_MARKER %s dest=%s seed=%s seed_free=%s reachable_in_marker=%d/%d cells nearest_reachable=%.1fm line_blockers=%s" % [stop.place, goal.snappedf(0.1), seed.snappedf(0.1), first[0], reach_in, disc, nearest, hits])
		prev = dest
	road.shutdown()
	quit(0)
