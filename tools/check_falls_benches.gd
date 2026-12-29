extends "res://../tools/check_reedy.gd"
# Falls district build-3 checks on the REAL 4 m DEM: flat path benches, RiverPlace terrace/steps/concrete promenade, open Wyche
# arcade, Grand Bohemian podium, River St bridge substructure. On the stage of check_reedy.gd: the real builder, so the walks of
# Falls Park lie in the park's own frame and on the ground they have in the game. 10 s.
#   tools/run_check.sh check_falls_benches

func tag() -> String: return "FALLS_BENCHES"

func ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL ", msg)

func _ray_h(from: Vector3, to: Vector3) -> Dictionary:   # past the land itself: only what the district built counts here
	q.from = from; q.to = to; q.collision_mask = 1
	return w.get_world_3d().direct_space_state.intersect_ray(q)

func _ray_y(from_xz: Vector2, top := 60.0, bottom := -60.0) -> float:
	var at := from_xz + Vector2(.0013, .0017)   # a ray exactly down the seam between two slabs finds neither
	var hit := _ray_h(Vector3(at.x, top, at.y), Vector3(at.x, bottom, at.y))
	return NAN if hit.is_empty() else float(hit.position.y)

func _ray_name(from_xz: Vector2) -> String:
	var hit := _ray_h(Vector3(from_xz.x, 60.0, from_xz.y), Vector3(from_xz.x, -60.0, from_xz.y))
	return "-" if hit.is_empty() else str((hit.collider as Node).name)

func run():
	await stage([])   # the district alone, without the two models
	var d: Node3D = w.get_node("FallsDistrict")
	var tr: Node3D = w.terrain
	print("colliders=", d.collision_count)
	check_walk_coverage(d.bench_segs)
	await check_survivors_walk(d)
	# ---- benches: flat across, graded along, no steps > 0.12 except real stairs (<= 0.17 risers)
	var worst_grade := 0.0
	var worst_step := 0.0
	var stair_steps := 0
	var probes := 0
	var cross_fail := 0
	for pf in d.bench_profiles:
		var P: PackedVector2Array = pf.P
		var N: PackedVector2Array = pf.N
		var h: PackedFloat32Array = pf.h
		var hw: float = pf.hw
		var ds: float = pf.ds
		# cross slope where the local bench is a ramp, not a flight of stairs; skip the two end samples (quad edge)
		for k in range(1, P.size() - 1):
			var flat := true
			for j in range(maxi(0, k - 2), mini(P.size() - 1, k + 3)):
				flat = flat and absf(h[j + 1] - h[j]) / ds <= 0.06
			if not flat:
				continue
			# b36: probes start 2.2 m over the bench's own height, so an overhead deck / the open Wyche arcade's roof is
			# not mistaken for the walking surface
			var top_k: float = h[k] + 2.2
			var yc := _ray_y(P[k], top_k)
			var yl := _ray_y(P[k] - N[k] * (hw - 0.2), top_k)
			var yr := _ray_y(P[k] + N[k] * (hw - 0.2), top_k)
			probes += 1
			if is_nan(yc) or is_nan(yl) or is_nan(yr):
				ok(false, "%s sample %d has no collision (%s)" % [pf.id, k, P[k]])
				continue
			if absf(yl - yr) > 0.06 or absf(yc - yl) > 0.06:
				cross_fail += 1
				print("CROSS_SLOPE ", pf.id, " at ", P[k], " ", snappedf(yl, 0.01), " ", snappedf(yc, 0.01), " ", snappedf(yr, 0.01))
		# steps along the centre line every 10 cm (skipping the ends)
		var prev := NAN
		var total: float = pf.len
		var s := 0.6
		var acc := 0.0
		var seg := 0
		while s < total - 0.6:
			while seg < P.size() - 2 and acc + P[seg].distance_to(P[seg + 1]) < s:
				acc += P[seg].distance_to(P[seg + 1])
				seg += 1
			var l := P[seg].distance_to(P[seg + 1])
			var pos := P[seg].lerp(P[seg + 1], clampf((s - acc) / maxf(l, 1e-6), 0.0, 1.0))
			var yc2 := _ray_y(pos, lerpf(h[seg], h[mini(seg + 1, h.size() - 1)], clampf((s - acc) / maxf(l, 1e-6), 0.0, 1.0)) + 2.2)
			if not is_nan(yc2) and not is_nan(prev):
				var step := absf(yc2 - prev)
				if step > 0.12:
					stair_steps += 1
					worst_step = maxf(worst_step, step)
					ok(step <= 0.26, "%s step %.3f at %s [%s] y=%.2f" % [pf.id, step, pos, _ray_name(pos), yc2])
			prev = yc2
			s += 0.1
	for row in d.bench_report:
		worst_grade = maxf(worst_grade, float(row[3]))
	ok(float(cross_fail) <= 0.01 * float(probes), "cross slope > 6 cm on %d of %d flat probes (overlap/bend spots)" % [cross_fail, probes])
	print("BENCH_PROFILES cross_slope_fail=", cross_fail, " n=", d.bench_profiles.size(), " probes=", probes, " max_grade_nonstair=", snappedf(worst_grade, 0.001),
		" stair_steps=", stair_steps, " worst_riser=", snappedf(worst_step, 0.001))
	ok(worst_grade <= 0.061, "grade too steep on a non-stair stretch")
	for row in d.bench_report:
		print("BENCH ", row)
	# ---- RiverPlace steps: walk the flight centre-line, terrace level at the top
	var rr: Dictionary = d.riverplace_report
	ok(not rr.is_empty(), "RiverPlace report missing")
	if not rr.is_empty():
		var top: Vector2 = rr.flight_top
		var bot: Vector2 = rr.flight_bottom
		var dirv := (bot - top).normalized()
		var prev := _ray_y(top - dirv * 3.0)
		ok(absf(prev - float(rr.level_y)) < 0.08, "terrace not at level: %.3f vs %.3f" % [prev, rr.level_y])
		var worst := 0.0
		var length := top.distance_to(bot)
		var s := -3.0
		while s <= length - 0.05:
			var y := _ray_y(top + dirv * s)
			ok(not is_nan(y), "flight has a hole at s=%.2f" % s)
			if not is_nan(y) and not is_nan(prev):
				worst = maxf(worst, absf(y - prev))
				if absf(y - prev) > float(rr.riser_m) + 0.02:
					print("FLIGHT_STEP s=", snappedf(s, 0.01), " y=", snappedf(y, 0.03), " prev=", snappedf(prev, 0.03), " hit=", _ray_name(top + dirv * s))
			prev = y
			s += 0.1
		print("RIVERPLACE steps=", rr.steps, " riser=", snappedf(float(rr.riser_m), 0.001), " worst_probe_step=", snappedf(worst, 0.001))
		ok(worst <= float(rr.riser_m) + 0.02, "flight has a step taller than its riser")
		ok(d.find_child("RiverPlace_cascade_sheet", true, false) != null, "cascade sheet missing")
		var sheet := d.find_child("RiverPlace_cascade_sheet", true, false) as MeshInstance3D
		ok(sheet.get_child_count() == 0, "water sheet must have no collision")
	# ---- Wyche pavilion: walkable floor, open arches, piers block
	var pr: Dictionary = d.pavilion_report
	ok(not pr.is_empty(), "pavilion report missing")
	if not pr.is_empty():
		var c: Vector2 = pr.center
		var ax: Vector2 = pr.axis
		var perp := Vector2(-ax.y, ax.x)
		var fy: float = pr.floor_y
		ok(absf(_ray_y(c) - fy) < 0.02, "pavilion floor not walkable at centre")
		var bay: float = float(pr.length) / 6.0
		# through the middle of an arch bay at 1.2 m above the floor, across the whole width: must be clear
		var xa := -float(pr.length) * 0.5 + bay * 1.5
		var p0 := c + ax * xa - perp * (float(pr.width) * 0.5 + 3.0)
		var p1 := c + ax * xa + perp * (float(pr.width) * 0.5 + 3.0)
		var clear := _ray_h(Vector3(p0.x, fy + 1.2, p0.y), Vector3(p1.x, fy + 1.2, p1.y))
		ok(clear.is_empty(), "pavilion arch bay is blocked at walking height: " + str(clear.get("position", "")))
		# through a pier column: blocked
		var xp := -float(pr.length) * 0.5 + bay * 2.0
		var q0 := c + ax * xp - perp * (float(pr.width) * 0.5 + 3.0)
		var q1 := c + ax * xp + perp * (float(pr.width) * 0.5 + 3.0)
		var blocked := _ray_h(Vector3(q0.x, fy + 1.2, q0.y), Vector3(q1.x, fy + 1.2, q1.y))
		ok(not blocked.is_empty(), "pavilion piers have no collider")
		# along the axis between the two pier rows: clear from end to end (open ends)
		var e0 := c - ax * (float(pr.length) * 0.5 + 3.0)
		var e1 := c + ax * (float(pr.length) * 0.5 + 3.0)
		var along := _ray_h(Vector3(e0.x, fy + 1.2, e0.y), Vector3(e1.x, fy + 1.2, e1.y))
		ok(along.is_empty(), "pavilion ends are not open (nave blocked)")
		print("WYCHE floor_y=", snappedf(fy, 0.01), " arch_clear=", clear.is_empty(), " pier_blocked=", not blocked.is_empty(), " nave_clear=", along.is_empty())
	# ---- Grand Bohemian podium: solid all round, floor walkable, nobody under it
	var footprint: Array = []
	for f in d.plan.features:
		if f.id == "grand_bohemian_lodge":
			footprint = f.footprint_xz
	var gaps := 0
	var tested := 0
	for i in footprint.size() - 1:
		var a := Vector2(float(footprint[i][0]), float(footprint[i][1]))
		var b := Vector2(float(footprint[i + 1][0]), float(footprint[i + 1][1]))
		var m := (a + b) * 0.5
		var inward := Vector2(-(b - a).y, (b - a).x).normalized()
		var centre := Vector2(100.0, 121.0)
		if inward.dot(centre - m) < 0.0:
			inward = -inward
		var gy: float = tr.height(m.x, m.y)
		var y := gy + 0.4
		var hit := _ray_h(Vector3(m.x - inward.x * 3.0, y, m.y - inward.y * 3.0), Vector3(m.x + inward.x * 3.0, y, m.y + inward.y * 3.0))
		tested += 1
		if hit.is_empty() and 4.5 - gy > 0.6:
			gaps += 1
			print("PODIUM gap at ", m, " ground=", gy)
	ok(gaps == 0, "Grand Bohemian podium has %d open edges" % gaps)
	var pod_y := _ray_y(Vector2(100.0, 121.0))
	ok(absf(pod_y - 4.5) < 0.05 or pod_y > 4.4, "podium floor missing at lodge centre (y=%s)" % pod_y)
	print("PODIUM edges_tested=", tested, " gaps=", gaps, " floor_y=", pod_y)
	print("RIVER_ST ", d.river_st_report)
	for dbg in [Vector2(234.18, 418.48), Vector2(234.48, 429.8), Vector2(-92.88, 108.76)]:
		for pf2 in d.bench_profiles:
			var best := 999.0
			var bk := -1
			for k in (pf2.P as PackedVector2Array).size():
				var dd: float = (pf2.P as PackedVector2Array)[k].distance_to(dbg)
				if dd < best:
					best = dd
					bk = k
			if best < 4.5:
				print("DBG ", dbg, " ", pf2.id, " dist=", snappedf(best, 0.01), " k=", bk, "/", (pf2.P as PackedVector2Array).size(), " h=", snappedf((pf2.h as PackedFloat32Array)[bk], 0.01), " env=", snappedf((pf2.env as PackedFloat32Array)[bk], 0.01), " hw=", pf2.hw)
	print("FALLS_BENCH_CHECK ", "PASS" if fails == 0 else "FAIL(%d)" % fails)
	quit(0 if fails == 0 else 1)

# The outer edges of a turn project beyond either segment on the centerline.
# Sample inside the actual polygons and on the grass outside the end caps.
func check_walk_coverage(segments: Array):
	var city = load("res://world/world_builder.gd").new()
	city.falls_bench_register(segments)
	var count := 0
	var missing := 0
	for seg in segments:
		if seg.size() <= 6: continue
		for side in [.01,.21,.5,.79,.99]:
			var a: Vector2 = seg[6][0].lerp(seg[6][1],side)
			var b: Vector2 = seg[6][-1].lerp(seg[6][2],side)  # both ends coincide on a triangular landing
			for pos in [.005,.15,.5,.85,.995]:
				count += 1
				var q := a.lerp(b,pos)
				if is_nan(city._falls_bench_y(q)):
					missing += 1
					if missing <= 5: print("MISSED WALK ",q)
	print("WALK COVERAGE ",count," missing=",missing)
	ok(count>60000 and missing==0,"height available inside every survey slab")
	city.falls_bench_register([[Vector2.ZERO,Vector2(4.,0.),2.,2.,1.,false]])
	ok(is_nan(city._falls_bench_y(Vector2(-.06,0.))),"explicitly rectangular start cap")
	ok(is_nan(city._falls_bench_y(Vector2(4.06,0.))),"explicitly rectangular end cap")
	ok(is_nan(city._falls_bench_y(Vector2(2.,1.03))),"no projection onto grass")
	city.free()

# The city splits one concrete walk at a short side landing. A check of
# each centre line that skips its ends can pass with the landing missing.
# Query the actual paving independently of the player collider and height
# lookup. Include both passing lanes and the outsides of the hairpins.
func check_survivors_walk(d: Node3D):
	as_drawn(d.walk_meshes.walk, DRAWN)
	as_drawn(d.walk_meshes.stone, DRAWN)
	var web = w.terrain._web
	if web:
		var fork := Vector2(233., 417.8)
		web.stream_now(fork)
		as_drawn(web._chunks[Vector2i((fork / web.CH_M).floor())].mi, GROUND)
	elif not w.terrain.use_terrain3d:
		# The simple fallback draws 32 m triangles above 4 m collision.
		for body in w.terrain.get_children():
			if not body is StaticBody3D: continue
			for mesh in body.get_children():
				if not mesh is MeshInstance3D: continue
				var box: AABB = mesh.global_transform * mesh.get_aabb()
				if Rect2(box.position.x,box.position.z,box.size.x,box.size.z).intersects(Rect2(223.,399.,20.,39.)):
					as_drawn(mesh, GROUND)
	for i in 2: await physics_frame
	var level := _ray_y(Vector2(233., 417.8), -10., -15.)
	ok(absf(level + 11.84) < .25, "Survivors Park fork elevation")
	# The two 50 cm drops in the b107 log and the end of city.Trails 408.
	for at in [Vector2(234.1833,418.4833), Vector2(234.4893,418.8787), Vector2(237.44,421.45)]:
		var paving := down(at, -9., -16., DRAWN)
		ok(not paving.is_empty() and absf(paving.position.y-level) < .01
			and absf(_ray_y(at,-9.,-16.)-level) < .01 and absf(w.ground_y(at,true)-level) < .01,
			"Survivors Park landing missing or stepped at " + str(at))
	# The spur stops short of the return bend. Its fill must not lift
	# the western edge of the separate paved circle downhill.
	var verge := Vector2(236.55,422.79)
	ok(is_nan(w._falls_bench_y(verge)) and down(verge,-10.,-12.,DRAWN).is_empty(),
		"Survivors Park landing runs into the return bend")
	var circle := Vector2(241.1,416.6)
	ok(absf(w.terrain.height(circle.x,circle.y)+17.35)<.15, "Survivors Park paved circle grade")
	if web:
		var base := down(circle,-9.,-25.,GROUND)
		ok(not base.is_empty() and absf(base.position.y+17.35)<.15, "Survivors Park streamed circle grade")
	var samples := 0
	var bad := []
	var worst := 0.
	var rise := 0.
	var cover := -INF
	var walks := ["gis_408_0","gis_409_0","survivors_landing"]
	for row in d.bench_report:
		if row[0] in walks:
			ok(row[5] == 0 and row[3] <= .06, "Survivors Park concrete walk has steps or a steep grade on " + row[0])
	for path in d.bench_profiles:
		if path.id not in walks: continue
		walks.erase(path.id)
		for side: float in [-.98,-.5,0.,.5,.98]:
			var previous := NAN
			for k in path.P.size()-1:
				var a: Vector2 = path.P[k] + path.N[k] * path.hw * side
				var b: Vector2 = path.P[k+1] + path.N[k+1] * path.hw * side
				var steps := ceili(a.distance_to(b)/.1)
				for j in steps:
					var at := a.lerp(b,(j+.5)/steps)
					samples += 1
					var paving := down(at,-9.,-18.,DRAWN)
					var floor_hit := down(at,-9.,-18.)
					if paving.is_empty() or floor_hit.is_empty():
						bad.append(at)
						continue
					var y: float = paving.position.y
					var delta := maxf(absf(y-floor_hit.position.y),absf(y-w.ground_y(at,true)))
					var dirt: float = w.terrain.height(at.x,at.y)
					if not w.terrain.use_terrain3d:
						var visible := down(at,-9.,-25.,GROUND)
						if visible.is_empty(): bad.append(at)
						else: dirt = maxf(dirt,visible.position.y)
					var dy := 0. if is_nan(previous) else absf(y-previous)
					if not is_finite(delta) or delta > .003 or dy > .018 or dirt > y-.003: bad.append(at)
					worst = maxf(worst,delta)
					rise = maxf(rise,dy)
					cover = maxf(cover,dirt-y)
					previous = y
	print("SURVIVORS WALK samples=",samples," floor error=",worst," step=",rise," terrain above=",cover)
	ok(walks.is_empty(), "Missing Survivors Park paths " + str(walks))
	ok(samples>3200 and bad.is_empty(),"Survivors Park pavement, collision and grade at "+str(bad.slice(0,4)))
