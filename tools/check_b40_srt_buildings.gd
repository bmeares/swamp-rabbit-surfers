extends SceneTree
# b40 HERO: no building on the trail. Builds the world (headless), then tests every footprint the builder indexed
# (bld_grid: OSM boxes, kits, mills, downtown models, landmark rects / keep rings) against the trail corridor
# (centreline + 2 m half width + --clear m, default 2). Prints what world_builder removed (srt_bld_removed) and every
# remaining overlap with its centroid; landmark rects / keep rings are listed apart (they are the trail's own decks and
# pads). Exit 1 if a non-landmark overlap remains.
# tools/run_check.sh --timeout=400 check_b40_srt_buildings [-- --clear=2]
var host: Node
func _initialize(): call_deferred("run")
func run():
	var clear := 2.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clear="): clear = float(a.trim_prefix("--clear="))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var t := Time.get_ticks_msec() + 300000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	if not host.world_ready:
		printerr("B40S FAIL: timed out before the footprint index was ready")
		quit(1)
		return
	print("B40S removed by the builder: %d" % w.srt_bld_removed.size())
	for i in w.srt_bld_removed.size(): print("B40S   removed at (%.1f, %.1f) %s" % [w.srt_bld_removed[i].x, w.srt_bld_removed[i].y, w.srt_bld_info[i] if i < w.srt_bld_info.size() else ""])
	var dt_set := {}
	for e in w.dt_polys: dt_set[str(e[0][0]) + str(e[0].size())] = w.dt_list[e[2]].slug
	for e in w.dt_authored_footprints: dt_set[str(e[0]) + str(e.size())] = "dt_authored"
	var lm_pts := []
	for id in w.landmarks_xz: lm_pts.append(w.landmarks_xz[id])
	var seen := {}
	var bad := 0
	var lm_hits := 0
	for k in w.bld_grid:
		for poly: PackedVector2Array in w.bld_grid[k]:
			var key := str(poly[0]) + str(poly.size())
			if seen.has(key): continue
			seen[key] = true
			if not w.trail_corridor_hit(poly, 2.0 + clear): continue
			var c := Vector2.ZERO
			for q in poly: c += q
			c /= poly.size()
			var near_lm := lm_pts.any(func(l): return Geometry2D.is_point_in_polygon(l, poly) or l.distance_to(c) < 3.0)
			var r := Rect2(poly[0], Vector2.ZERO)
			for q in poly: r = r.expand(q)
			var on_bridge: bool = w.trail_bridges.any(func(tb): return (tb[4] as Vector2).distance_to(c) < 3.0)
			if on_bridge:
				lm_hits += 1
				print("B40S   trail bridge deck at (%.1f, %.1f)" % [c.x, c.y])
				continue
			if near_lm or w._in_keep(c):
				lm_hits += 1
				print("B40S   landmark/keep at (%.1f, %.1f) size %.0fx%.0f" % [c.x, c.y, r.size.x, r.size.y])
			elif dt_set.get(key, "") == "dt_authored":  # a reserved lot (the obsolete downtown mass is filtered out, nothing drawn)
				lm_hits += 1
				print("B40S   reserved downtown lot (no mass drawn) at (%.1f, %.1f)" % [c.x, c.y])
			elif w.SRT_KEEP.any(func(q): return (q as Vector2).distance_to(c) < 4.0) or (str(dt_set.get(key, "")).begins_with("dt_") and not w.trail_corridor_hit(poly, 0.3)):
				lm_hits += 1
				print("B40S   kept beside the trail (aerial-checked / downtown model, centreline clear) at (%.1f, %.1f) %s" % [c.x, c.y, dt_set.get(key, "SRT_KEEP")])
			else:
				bad += 1
				print("B40S   OVERLAP at (%.1f, %.1f) size %.0fx%.0f verts %d src=%s" % [c.x, c.y, r.size.x, r.size.y, poly.size(), dt_set.get(key, "other")])
	print("B40S %s: %d footprints tested, %d on the trail corridor, %d landmark/keep (listed)" % ["PASS" if bad == 0 else "FAIL", seen.size(), bad, lm_hits])
	quit(0 if bad == 0 else 1)
