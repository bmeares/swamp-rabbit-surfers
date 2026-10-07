extends SceneTree
# b39 CAST probe: Hard-tier pizza doorsteps (house kits 2.5-3.1 km by route from Mike's) and Hard daycare park lawns.
var host: Node
func _initialize(): call_deferred("run")
func route(road, a: Vector2, b: Vector2) -> float:
	var ia: int = road.graph.get_closest_point(a)
	var ib: int = road.graph.get_closest_point(b)
	var ids: PackedInt64Array = road.graph.get_id_path(ia, ib)
	if ids.is_empty(): return INF
	var L := 0.0
	for i in range(1, ids.size()): L += road.points[ids[i - 1]].distance_to(road.points[ids[i]])
	return L
func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var w = host.get_node("World")
	var c = host.content
	var road = preload("res://content/road_guidance.gd").new()
	road.thread.wait_to_finish()
	var day := Vector2(-108, -151)
	for pc: Vector2 in []:
		var houses := 0
		for id in w.kits:
			if not str(id).begins_with("house") and not str(id).begins_with("townhouse"): continue
			for xf: Transform3D in w.kits[id]:
				if Vector2(xf.origin.x, xf.origin.z).distance_to(pc) < 300.0: houses += 1
		var ok := []
		for r in range(0, 72, 6):
			for k in 12:
				var yc := pc + Vector2.from_angle(k * TAU / 12.0) * float(r)
				var bad := 0
				var lo := INF
				var hi := -INF
				for i in range(-4, 5):
					for j in range(-4, 5):
						var q := yc + Vector2(i, j) * 1.6
						if not w._poly_at(q).is_empty() or w._wet_at(q) or w.in_carriageway(q, 0.3) or w.terrain.normal(q.x, q.y).y < 0.93: bad += 1
						var y: float = w.ground_y(q)
						lo = minf(lo, y); hi = maxf(hi, y)
				if bad > 0 or hi - lo >= 1.8: continue
				var place := yc + Vector2(30, 13)
				if not w._poly_at(place).is_empty() or w._wet_at(place) or w.terrain.normal(place.x, place.y).y < 0.9: continue
				var b2: int = road.graph.get_closest_point(place)
				var gd := place.distance_to(road.points[b2])
				if gd > 50.0: continue
				ok.append([place, gd, route(road, day, place)])
				if r == 0: break
		print("SPOT %s houses<300m=%d place_ok=%d %s" % [pc, houses, ok.size(), ok.slice(0, 3)])
	var F = preload("res://world/focus.gd")
	for yc: Vector2 in [Vector2(-2864.3, 386.1), Vector2(-2860.0, 390.0), Vector2(-2855.0, 395.0)]:
		var place := yc + Vector2(30, 13)
		var bad := 0
		var lo := INF
		var hi := -INF
		for i in range(-4, 5):
			for j in range(-4, 5):
				var q := yc + Vector2(i, j) * 1.6
				if not w._poly_at(q).is_empty() or w._wet_at(q) or w.in_carriageway(q, 0.3) or w.terrain.normal(q.x, q.y).y < 0.93: bad += 1
				var y: float = w.ground_y(q)
				lo = minf(lo, y); hi = maxf(hi, y)
		var margin_ok := true
		for k in 32:
			for r in [6.4 + 10.0, 9.1 + 10.0]:
				if not F.contains(yc + Vector2.from_angle(k * TAU / 32.0) * r): margin_ok = false
		var inside := 0.0
		for r in range(0, 80):
			var all_in := true
			for k in 32:
				if not F.contains(yc + Vector2.from_angle(k * TAU / 32.0) * float(r)): all_in = false
			if not all_in: inside = float(r); break
		var pb: int = road.graph.get_closest_point(place)
		print("YARD %s bad=%d rise=%.2f margin10=%s inside_r=%.0f place=%s place_poly=%s wet=%s n=%.2f graph=%.1f in=%s route=%.0f" % [yc, bad, hi - lo, margin_ok, inside, place, not w._poly_at(place).is_empty(), w._wet_at(place), w.terrain.normal(place.x, place.y).y, place.distance_to(road.points[pb]), F.contains(place), route(road, Vector2(-108, -151), place)])
	quit()
