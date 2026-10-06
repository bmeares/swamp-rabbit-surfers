# Tree pop-in and cost probe (trees round, build3). Drives a camera along the bench route in real time (60 fps cap, so the
# streaming pump gets the frame budgets it gets in play), and every 0.5 s replays Godot's visibility ranges over the built
# tree MultiMeshes: for every forest tree within 300 m, the coverage of its draw tiers (LOD0 / LOD1 / near card / far card
# each contribute alpha from their range + fade margins) and the triangles / draw calls of the tiers in front of the camera.
# A hole in coverage is a tree that pops out; "unbuilt" is a tree whose tile is not built yet (streaming lag).
# Godot's begin / end margin semantics are not documented precisely, so the probe evaluates both readings (X: the fade lies
# outside the range, Y: inside it) and reports the worse.
# Run: godot --headless --path game -s ../tools/check_tree_popin.gd -- [--legacy] [--low] [--secs=60] [--start=0] [--from=x,z --to=x,z]
extends SceneTree

var R_COV := 300.0

func _alpha(d: float, vis: Array, sem: int) -> float:
	var b: float = vis[0]
	var e: float = vis[1]
	var em: float = vis[2]
	var bm: float = vis[3] if vis.size() > 3 else 0.0
	if em <= 0.0 and bm <= 0.0:
		return 1.0 if d >= b and d <= e else 0.0
	var a := 1.0
	if sem == 0:  # X: begin fade over [b - bm, b], end fade over [e, e + em]
		if bm > 0.0:
			a = minf(a, clampf((d - (b - bm)) / bm, 0.0, 1.0))
		elif d < b:
			a = 0.0
		if em > 0.0:
			a = minf(a, clampf(1.0 - (d - e) / em, 0.0, 1.0))
		elif d > e:
			a = 0.0
	else:  # Y: begin fade over [b, b + bm], end fade over [e - em, e]
		if bm > 0.0:
			a = minf(a, clampf((d - b) / bm, 0.0, 1.0))
		elif d < b:
			a = 0.0
		if em > 0.0:
			a = minf(a, clampf((e - d) / em, 0.0, 1.0))
		elif d > e:
			a = 0.0
	return a

func _initialize():
	var args := OS.get_cmdline_user_args()
	var legacy := "--legacy" in args
	var low := "--low" in args
	R_COV = 240.0 if low else 300.0
	var secs := 60.0
	var start_m := 0.0
	for a in args:
		if a.begins_with("--secs="):
			secs = float(a.get_slice("=", 1))
		if a.begins_with("--start="):
			start_m = float(a.get_slice("=", 1))
	Engine.max_fps = 60
	var route: Array = load("res://debug/bench.gd").ROUTE
	for a in args:  # --from=x,z --to=x,z: a straight run instead of the bench route (outer neighbourhoods, Paris Mountain)
		if a.begins_with("--from="):
			var f := a.get_slice("=", 1).split(",")
			var tt := ""
			for b2 in args:
				if b2.begins_with("--to="):
					tt = b2.get_slice("=", 1)
			var to := tt.split(",")
			route = [Vector2(float(f[0]), float(f[1])), Vector2(float(to[0]), float(to[1]))]
	var w: Node3D = load("res://world/world_builder.gd").new()
	w.trees_legacy = legacy
	if low:
		w.force_quality = "Low"
	root.add_child(w)
	w._bc_late_step(1e9)
	await process_frame
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	# route cumulative lengths
	var cum := [0.0]
	for i in range(1, route.size()):
		cum.append(cum[i - 1] + route[i].distance_to(route[i - 1]))
	var speed := 24.3
	var pos_at := func(m: float) -> Vector3:
		m = clampf(m, 0.0, cum[cum.size() - 1] - 0.01)
		for i in range(1, route.size()):
			if m <= cum[i]:
				var f: float = (m - cum[i - 1]) / (cum[i] - cum[i - 1])
				var q: Vector2 = route[i - 1].lerp(route[i], f)
				return Vector3(q.x, 0.0, q.y)
		return Vector3.ZERO
	var p0: Vector3 = pos_at.call(start_m)
	cam.global_position = Vector3(p0.x, w.terrain.height(p0.x, p0.z) + 1.7, p0.z)
	w.stream([Vector2(p0.x, p0.z)], -1)  # the first ring like the loading screen
	# warm-up: let the queue drain around the start (the bench waits 8 s)
	var t_warm := Time.get_ticks_msec()
	while (w.stream_pending() > 0) and Time.get_ticks_msec() - t_warm < 60000:
		await process_frame
	print("TREEPOPIN RANGES quality=",w.force_quality," density=",w.density," far=",w._vis_card2(w.tier))
	print("TREEPOPIN start legacy=%s low=%s tiles=%d warm=%.1fs" % [legacy, low, w.tiles.size(), (Time.get_ticks_msec() - t_warm) / 1000.0])
	var t0 := Time.get_ticks_usec()
	var last_sample := -1.0
	var rows := []
	var prev_vis := -1.0
	var max_drop := 0.0
	while true:
		var t: float = (Time.get_ticks_usec() - t0) / 1e6
		if t > secs:
			break
		var m := start_m + speed * t
		var p: Vector3 = pos_at.call(m)
		var q: Vector3 = pos_at.call(m + 5.0)
		cam.global_position = Vector3(p.x, w.terrain.height(p.x, p.z) + 1.7, p.z)
		var hd := Vector3(q.x - p.x, 0.0, q.z - p.z).normalized()
		if t - last_sample >= 0.5:
			last_sample = t
			var s := _sample(w, cam.global_position, hd)
			s["t"] = t
			s["x"] = p.x
			s["z"] = p.z
			rows.append(s)
			if prev_vis > 0.0:
				max_drop = maxf(max_drop, (prev_vis - s.vis_near) / prev_vis)
			prev_vis = s.vis_near
		await process_frame
	var worst_cov := 1.0
	var worst_unbuilt := 0.0
	var max_tris := 0
	var max_draws := 0
	var sum_holes := 0.0
	var max_trees := 0
	for r in rows:
		worst_cov = minf(worst_cov, r.cov_min)
		worst_unbuilt = maxf(worst_unbuilt, r.unbuilt_frac)
		max_tris = maxi(max_tris, r.tris)
		max_draws = maxi(max_draws, r.draws)
		sum_holes += r.holes_frac
		max_trees = maxi(max_trees, r.trees)
	print("TREEPOPIN rows t=%.0f..%.0f s" % [rows[0].t, rows[-1].t])
	for r in rows:
		if r.holes_frac > 0.002:
			var hd: Array = r.hole_d
			hd.sort()
			print("TREEPOPIN HOLES t=%.1f n=%d hole distances m: min %.0f median %.0f max %.0f | worst %s" % [r.t, hd.size(), hd[0], hd[hd.size() / 2], hd[-1], r.worst])
		if int(r.t * 2) % 10 == 0:
			print("TREEPOPIN t=%.1f xz=(%.0f,%.0f) trees<=300m=%d holes(cov<0.9)=%.3f unbuilt=%.3f cov_min=%.2f tris_front=%d draws_front=%d tiers[0/1/c1/c2]=%s" % [
				r.t, r.x, r.z, r.trees, r.holes_frac, r.unbuilt_frac, r.cov_min, r.tris, r.draws, r.tiers])
	print("TREEPOPIN SUMMARY legacy=%s low=%s samples=%d worst_coverage=%.2f mean_hole_frac=%.4f worst_unbuilt_frac=%.3f max_frame_to_frame_drop_of_near_trees=%.3f max_trees_within_300m=%d max_tris_front=%d max_draws_front=%d" % [
		legacy, low, rows.size(), worst_cov, sum_holes / rows.size(), worst_unbuilt, max_drop, max_trees, max_tris, max_draws])
	print("TREEPOPIN forest_trees_in_tree_spots=%s inventory=%s nudged=%s synthetic_cap_used=%s" % [w.stats.get("forest", 0), w.stats.get("inventory_trees", 0), w.stats.get("inventory_nudged", 0), w.stats.get("nature", 0)])
	quit(0)

# one sample: coverage of the forest trees around cam, and the cost of the tiers in front
func _sample(w: Node3D, cam: Vector3, heading: Vector3) -> Dictionary:
	var info := {}   # "base|cx|cz" -> [vis Array, center Vector3, tris per instance, count, is_shadow]
	var cam2 := Vector2(cam.x, cam.z)
	for k: Vector2i in w.tiles:
		if w._tile_dist(k, [cam2]) > 700.0:
			continue
		for c in w.tiles[k].get_children():
			if not (c is MultiMeshInstance3D and String(c.name).begins_with("nature_")):
				continue
			var parts := String(c.name).rsplit("_", true, 2)
			var vis := [c.visibility_range_begin, c.visibility_range_end, c.visibility_range_end_margin, c.visibility_range_begin_margin]
			var ctr: Vector3 = c.get_meta("center", Vector3.ZERO)
			if c.multimesh.custom_aabb.size != Vector3.ZERO:  # the builder gives the tree cells a fixed AABB: the range centre is the cell centre
				ctr = c.multimesh.custom_aabb.get_center()
			info["%s|%s|%s" % Array(parts)] = [vis, ctr, w._nfaces(c.multimesh.mesh) / 3, c.multimesh.instance_count,
				c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, c.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF]
	# cost: tiers in front (dot > -20 m) with any alpha under either reading
	var tris := 0
	var draws := 0
	var tiers := [0, 0, 0, 0]
	var vis_near := 0.0
	for key in info:
		var e: Array = info[key]
		var d: float = cam.distance_to(e[1])
		var a: float = maxf(_alpha(d, e[0], 0), _alpha(d, e[0], 1))
		if a <= 0.0 or (e[1] - cam).dot(heading) < -20.0:
			continue
		draws += 1
		tris += int(e[2]) * int(e[3])
		var base: String = key.get_slice("|", 0)
		var ti := 3 if base.ends_with("_far_card") else (2 if base.ends_with("_card") else (1 if (base.ends_with("_mid") or base.ends_with("_shadow")) else 0))
		tiers[ti] += 1
		if d < 120.0 and not e[4]:
			vis_near += a * float(e[3])
	# coverage of forest trees
	var trees := 0
	var holes := 0
	var unbuilt := 0
	var cov_min := 1.0
	var worst_txt := ""
	var hole_d := []
	var lo: Vector2i = w._tkey(cam2 - Vector2.ONE * R_COV)
	var hi: Vector2i = w._tkey(cam2 + Vector2.ONE * R_COV)
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			var tk := Vector2i(tx, tz)
			var built: bool = w.tiles.has(tk) and w._built.has(tk)
			var ids: Dictionary = w._forest_gen(tk)[0]
			for id: String in ids:
				var sp: String = id.substr(0, id.rfind("_"))
				var ts: Array = ids[id]
				for i in range(0, ts.size(), 3):
					var o: Vector3 = ts[i].origin
					if Vector2(o.x, o.z).distance_to(cam2) > R_COV:
						continue
					trees += 1
					if not built:
						unbuilt += 1
						continue
					var c64: Vector2i = w._tkey(Vector2(o.x, o.z), 64.0)
					var c128: Vector2i = w._tkey(Vector2(o.x, o.z), 128.0)
					var near_name: String = id if w.trees_legacy else sp + "_medium"  # the near tier is per species (medium mesh, scaled)
					var cid: String = w._tt_card[sp][0] if w._tt_card.has(sp) else sp + "_medium"
					var fam: String = cid.substr(0, cid.rfind("_"))  # cards are shared inside a family
					var keys := ["nature_f_%s|%d|%d" % [near_name, c64.x, c64.y], "nature_f_%s_mid|%d|%d" % [sp, c64.x, c64.y],
						"nature_f_%s_card|%d|%d" % [fam, c64.x if not w.trees_legacy else c128.x, c64.y if not w.trees_legacy else c128.y],
						"nature_f_%s_far_card|%d|%d" % [fam, c128.x, c128.y]]
					var worst := 1.0
					var wsem := 0
					for sem in 2:
						var miss := 1.0
						for key: String in keys:
							if info.has(key):
								var e: Array = info[key]
								miss *= 1.0 - _alpha(cam.distance_to(e[1]), e[0], sem)
						if 1.0 - miss < worst:
							worst = 1.0 - miss
							wsem = sem
					if worst < cov_min:
						var det := []
						for key: String in keys:
							if info.has(key):
								var e2: Array = info[key]
								det.append("%s d=%.0f a=%.2f vis=%s" % [key.get_slice("|", 0).trim_prefix("nature_f_"), cam.distance_to(e2[1]), _alpha(cam.distance_to(e2[1]), e2[0], wsem),e2[0]])
							else:
								det.append("(none)")
						worst_txt = "tree d=%.0f sem=%d %s" % [Vector2(o.x, o.z).distance_to(cam2), wsem, det]
					cov_min = minf(cov_min, worst)
					if worst < 0.9:
						holes += 1
						hole_d.append(Vector2(o.x, o.z).distance_to(cam2))
	return {"trees": trees, "holes_frac": float(holes) / maxf(trees, 1), "unbuilt_frac": float(unbuilt) / maxf(trees, 1), "cov_min": cov_min,
		"tris": tris, "draws": draws, "tiers": tiers, "vis_near": vis_near, "worst": worst_txt, "hole_d": hole_d}
