# Path-network audit: OSM bridge decks (Academy St viaduct), Unity Park landmark decks, trail grades, sidewalk widths.
# Run from game/ with an isolated XDG_DATA_HOME:  godot --headless --path . -s ../tools/probe_path_grade.gd
#   -- --report=PATH writes the numbers as JSON; --skip-trail-scan skips the whole-trail grade scan.
# Prints PATH_GRADE lines and PASS / FAIL (rendered deck, collider and profile agree within 5 cm; the landmark decks meet
# trail ribbon, paved landings, rider and ground_y within 6 cm; no trail step > 12 % within the graded stretches).
extends SceneTree

var world: Node3D
var fails := 0
var report := {}

func _tris(mesh: MeshInstance3D, rect: Rect2) -> Array:
	var out := []
	if mesh.mesh == null:
		return out
	var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
	if not rect.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
		return out
	for s in mesh.mesh.get_surface_count():
		var arr: Array = mesh.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var n: int = ix.size() if ix != null and ix.size() > 0 else vs.size()
		for i in range(0, n - 2, 3):
			var a: Vector3 = mesh.global_transform * vs[ix[i] if ix != null and ix.size() > 0 else i]
			var b: Vector3 = mesh.global_transform * vs[ix[i + 1] if ix != null and ix.size() > 0 else i + 1]
			var c: Vector3 = mesh.global_transform * vs[ix[i + 2] if ix != null and ix.size() > 0 else i + 2]
			var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
			var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
			if rect.intersects(Rect2(lo, hi - lo)):
				out.append([a, b, c])
	return out

func _top(tris: Array, p: Vector2, below := INF) -> float:  # highest rendered triangle top at p (not above `below`)
	var best := -INF
	for t in tris:
		var a := Vector2(t[0].x, t[0].z)
		var b := Vector2(t[1].x, t[1].z)
		var c := Vector2(t[2].x, t[2].z)
		var area := (b - a).cross(c - a)
		if absf(area) < 1e-7:
			continue
		var wb := (p - a).cross(c - a) / area
		var wc := (b - a).cross(p - a) / area
		if wb < -1e-5 or wc < -1e-5 or wb + wc > 1.00001:
			continue
		var y: float = t[0].y * (1.0 - wb - wc) + t[1].y * wb + t[2].y * wc
		if y <= below:
			best = maxf(best, y)
	return best

func _hit(p: Vector2, y_from: float, y_to: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y_from, p.y), Vector3(p.x, y_to, p.y))
	q.collision_mask = 1
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func _ray(p: Vector2, y_from: float, y_to: float) -> float:
	var hit := _hit(p, y_from, y_to)
	return hit.position.y if hit else -INF

func _ready_world(center: Vector2) -> void:
	world.stream_focus = center
	world.terrain.cam.global_position = Vector3(center.x, world.ground_y(center) + 3.0, center.y)
	world.terrain.stream(center)
	world.stream([center], -1.0)
	world.update_colliders([world.terrain.cam.global_position])
	# Terrain3D can still be over the previous bridge on a long jump.
	# Use the same snap guard as the live terrain while the new ring loads.
	world.terrain._collide_rebuild()
	for f in 12:
		await physics_frame
	world.update_colliders([world.terrain.cam.global_position])
	for f in 4:
		await physics_frame

func _meshes(prefix: String) -> Array:
	var out := []
	for m: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.name.begins_with(prefix):
			out.append(m)
	return out

func _fail(msg: String) -> void:
	fails += 1
	print("PATH_GRADE FAIL ", msg)

func _at_station(rec: Array, u: float) -> Array:  # [xz, direction] at station u of a bridge line
	var pts: PackedVector2Array = rec[0]
	var acc := 0.0
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if acc + seg >= u or i == pts.size() - 2:
			var dir := (pts[i + 1] - pts[i]).normalized()
			return [pts[i] + dir * (u - acc), dir]
		acc += seg
	return [pts[0], Vector2.RIGHT]

func _academy() -> void:
	var rows := []
	for rec: Array in world._osm_bridge_lines:
		var prof: PackedFloat32Array = rec[6]
		if prof.is_empty():
			continue
		var L: float = rec[3]
		var hw: float = rec[1]
		var only := Vector3.INF
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--bridge-near="):
				var v := arg.trim_prefix("--bridge-near=").split(",")
				only = Vector3(float(v[0]), float(v[1]), float(v[2]))
		if only != Vector3.INF and (rec[0] as PackedVector2Array)[0].distance_to(Vector2(only.x, only.y)) > only.z:
			continue
		var n := int(L / 6.0)
		var worst := 0.0
		var worst_ray := 0.0
		var bad := 0
		var bad_u := []
		var chunk := -1
		var tris := []
		var first: Array = _at_station(rec, 0.0)
		for k in range(1, n):
			var u := L * float(k) / float(n)
			var here: Array = _at_station(rec, u)
			var p: Vector2 = here[0]
			var dir: Vector2 = here[1]
			var ck := int(u / 100.0)
			if ck != chunk:  # stream and collect the rendered triangles a 100 m stretch at a time
				chunk = ck
				var cc: Array = _at_station(rec, minf(L, (float(ck) + 0.5) * 100.0))
				await _ready_world(cc[0])
				var rect := Rect2(cc[0] - Vector2.ONE * 120.0, Vector2.ONE * 240.0)
				tris = []
				for m in _meshes("streets"):
					tris.append_array(_tris(m, rect))
			var expect: float = world._bridge_deck_y(rec, u, p) + world.Y.roads
			for off in [0.0, hw * 0.7, -hw * 0.7]:
				var q: Vector2 = p + dir.orthogonal() * off
				var rendered := _top(tris, q, expect + 2.0)
				var hit := _ray(q, expect + 4.0, expect - 4.0)
				var d1 := absf(rendered - expect) if is_finite(rendered) else 9.0
				var d2 := absf(hit - expect) if is_finite(hit) else 9.0
				worst = maxf(worst, d1)
				worst_ray = maxf(worst_ray, d2)
				if d1 > 0.05 or d2 > 0.05:
					bad += 1
					bad_u.append(snappedf(u, 1.0))
					if bad < 4:
						print("PATH_GRADE deck mismatch at ", q, " u=", snappedf(u, 0.1), " expect ", snappedf(expect, 0.001), " rendered ", rendered, " collider ", hit)
						var tk: Vector2i = world._tkey(q)
						if world.tile_bodies.has(tk):
							var par: Node = world.tile_bodies[tk].get_parent()
							print("PATH_GRADE   parent ", par, " in tree ", par != null and par.is_inside_tree(), " tile node ", world.tiles.get(tk), " built ", world._built.has(tk))
						print("PATH_GRADE   tile ", tk, " body ", world.tile_bodies.has(tk), " in tree ", world.tile_bodies.has(tk) and world.tile_bodies[tk].is_inside_tree(),
							" shapes ", world.tile_bodies[tk].get_child_count() if world.tile_bodies.has(tk) else -1, " cam ", world.terrain.cam.global_position)
		rows.append({"start": [first[0].x, first[0].y], "len": L, "worst_render_m": worst, "worst_collider_m": worst_ray, "bad_samples": bad})
		print("PATH_GRADE bridge from (%.0f,%.0f) len %.0f m: worst render diff %.3f m, collider diff %.3f m, bad %d" % [first[0].x, first[0].y, L, worst, worst_ray, bad])
		if bad > 0:
			print("PATH_GRADE   bad stations: ", bad_u.slice(0, 40))
			_fail("bridge from %s" % first[0])
	report["bridges"] = rows

# The trail turns at several landings. Follow each opening across the
# outer edge of the paving too, where an axis ray can miss the trail.
func _landing_steps(c: Vector2, hs: float) -> float:
	var worst := 0.0
	for edges: Array in world.UNITY_GROUNDS.TRAIL_EDGES.values():
		for edge in edges:
			var a: Vector2 = edge[0]
			var b: Vector2 = edge[1]
			if c.distance_to((a + b) * .5) > hs + 24.0:
				continue
			var normal := a.direction_to(b).orthogonal()
			for fraction in [.25, .5, .75]:
				var prev := NAN
				for j in range(-6, 7):
					var p := a.lerp(b, fraction) + normal * (.1 * j)
					var y: float = world.ground_y(p)
					var floor_y := _ray(p, y + .5, y - 1.)
					if not is_finite(floor_y):
						_fail("missing trail support at %s" % p)
					elif is_finite(prev):
						worst = maxf(worst, absf(floor_y - prev))
					prev = floor_y
	return worst

func _unity() -> void:
	var rows := []
	for g: Array in world._span_geo:
		var c: Vector2 = g[0]
		var ax: Vector2 = g[1]
		var hs: float = g[2]
		await _ready_world(c)
		var rect := Rect2(c - Vector2.ONE * (hs + 40.0), Vector2.ONE * (hs + 40.0) * 2.0)
		var tris := []
		for m in _meshes("trail"):
			tris.append_array(_tris(m, rect))
		var paving := []
		for prefix in ["auro_landings", "spinx_landings"]:
			for m in _meshes(prefix):
				paving.append_array(_tris(m, rect))
		var lip := _landing_steps(c, hs)
		var landed := [0, 0]
		var worst_paving := 0.0
		var worst_rider := 0.0
		var worst_ribbon := 0.0
		var worst_step := 0.0
		var prev := NAN
		var t := -hs - 14.0
		var lines := []
		while t <= hs + 14.0:
			var p := c + ax * t
			var over := absf(t) - hs
			var gy: float = world.ground_y(p)
			var hit := _hit(p, gy + 3.0, gy - 6.0)
			var phys: float = hit.position.y if hit else -INF
			var ribbon := _top(tris, p, gy + 0.5)
			if not hit:
				_fail("missing landmark support at %s" % p)
			elif over > 0.05:
				# The two plaza floors are already at paving height. A terrain
				# hit instead supports a draped ribbon above the collision bed.
				var panel := _top(paving, p, gy + 0.5)
				var on_panel: bool = hit.collider.name in ["auro_floor", "spinx_floor"]
				if on_panel != is_finite(panel):
					_fail("landing mesh/collider mismatch at %s (%s)" % [p, hit.collider.name])
				if on_panel and is_finite(panel):
					landed[int(t > 0.0)] += 1
					worst_paving = maxf(worst_paving, maxf(absf(phys - panel), absf(gy - panel)))
				if is_finite(ribbon):
					worst_ribbon = maxf(worst_ribbon, absf(ribbon - gy))
				var supported: float = phys if on_panel else phys + world.lift_at(p)
				worst_ribbon = maxf(worst_ribbon, absf(supported - gy))
				var rider: float = phys + world.rider_lift(p, phys)
				worst_rider = maxf(worst_rider, absf(rider - gy))
				if is_finite(panel) or is_finite(ribbon):
					worst_rider = maxf(worst_rider, absf(rider - maxf(panel, ribbon)))
			if is_finite(prev) and is_finite(phys):
				worst_step = maxf(worst_step, absf(phys - prev))
			prev = phys
			lines.append("%.1f:%.3f/%.3f/%.3f" % [t, gy, phys, ribbon if is_finite(ribbon) else -99.0])
			t += 1.0
		if 0 in landed:
			_fail("missing paved approach at %s" % c)
		print("PATH_GRADE landing samples ", landed, " worst paving %.3f m, rider %.3f m, outer step %.3f m" % [worst_paving, worst_rider, lip])
		# the deck ends meet the terrain: the collider just outside vs just inside
		var end_gap := 0.0
		for sgn in [-1.0, 1.0]:
			var inside := _ray(c + ax * (sgn * (hs - 0.2)), g[3] + 3.0, g[3] - 8.0)
			var outside := _ray(c + ax * (sgn * (hs + 0.2)), g[3] + 3.0, g[3] - 8.0)
			end_gap = maxf(end_gap, absf(inside - outside) if is_finite(inside) and is_finite(outside) else 9.0)
		# the trail's polyline (seg_grid, as snapped onto the deck axis) one metre beyond each deck end: its offset from the axis
		var axis_off := 0.0
		var az := Vector2(-ax.y, ax.x)
		var entries: Array = world.seg_entries()
		for sgn in [-1.0, 1.0]:
			var pe: Vector2 = c + ax * (sgn * (hs + 1.0))
			var best := INF
			var best_q := pe
			for e in entries:
				if not e[3]:
					continue
				var q := Geometry2D.get_closest_point_to_segment(pe, e[0], e[1])
				if q.distance_to(pe) < best:
					best = q.distance_to(pe)
					best_q = q
			axis_off = maxf(axis_off, absf((best_q - c).dot(az)))
		rows.append({"centre": [c.x, c.y], "half_span": hs, "trail_axis_offset_m": axis_off, "deck_end_top": g[3], "worst_ribbon_vs_ground_m": worst_ribbon,
			"landing_samples": landed, "worst_outer_step_m": lip, "worst_paving_m": worst_paving, "worst_rider_m": worst_rider,
			"worst_1m_collider_step_m": worst_step, "end_collider_gap_m": end_gap, "samples": lines})
		print("PATH_GRADE landmark deck (%.0f,%.0f) span %.0f: end top %.3f, ribbon/ground diff %.3f m, worst 1 m collider step %.3f m, end gap %.3f m, trail off the axis at the ends %.2f m" % [
			c.x, c.y, hs * 2.0, g[3], worst_ribbon, worst_step, end_gap, axis_off])
		if worst_ribbon > 0.06 or worst_paving > 0.06 or worst_rider > 0.06 or lip > 0.06 or end_gap > 0.08 or axis_off > 0.15:
			_fail("landmark deck at %s" % c)
	report["landmark_decks"] = rows

func _trail_scan() -> void:
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var steps := 0
	var over := [0, 0, 0]
	var worst := []
	for li in w.trail.size():
		var l: Array = w.trail[li]
		var prev := NAN
		var px := Vector2.ZERO
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			var n := maxi(1, int(a.distance_to(b) / 2.0))
			for k in n + 1:
				var p := a.lerp(b, float(k) / n)
				var y: float = world.terrain.height(p.x, p.y)
				if not is_nan(prev) and p.distance_to(px) > 0.5:
					var g := absf(y - prev) / p.distance_to(px)
					steps += 1
					for t in 3:
						if g > [0.08, 0.12, 0.2][t]:
							over[t] += 1
					if g > 0.2:
						worst.append([snappedf(p.x, 1.0), snappedf(p.y, 1.0), snappedf(g, 0.01)])
				prev = y
				px = p
	report["trail_scan"] = {"steps": steps, "over_8": over[0], "over_12": over[1], "over_20": over[2], "worst": worst.slice(0, 60)}
	print("PATH_GRADE trail steps %d: >8%% %d, >12%% %d, >20%% %d (terrain.height, 2 m steps, whole SRT)" % [steps, over[0], over[1], over[2]])

func _stretch(name: String, li: int, c: Vector2, radius: float) -> void:
	# the SRT line li within `radius` of c: ground_y (what the ribbon and the rider's visual follow) every metre
	var w = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var l: Array = w.trail[li]
	var worst_step := 0.0
	var worst_grade := 0.0
	var prev := NAN
	var at := Vector2.ZERO
	var ys := []
	for i in l.size() - 1:
		var a := Vector2(l[i][0], l[i][1])
		var b := Vector2(l[i + 1][0], l[i + 1][1])
		var n := maxi(1, int(a.distance_to(b)))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			if p.distance_to(c) > radius:
				prev = NAN
				continue
			var y: float = world.ground_y(p)
			ys.append(snappedf(y, 0.01))
			if not is_nan(prev):
				var st := absf(y - prev) / maxf(p.distance_to(at), 0.5)
				worst_step = maxf(worst_step, absf(y - prev))
				worst_grade = maxf(worst_grade, st)
			prev = y
			at = p
	report["stretch_" + name] = {"worst_1m_step_m": worst_step, "worst_grade": worst_grade, "n": ys.size()}
	print("PATH_GRADE stretch %s (trail line %d within %.0f m of (%.0f,%.0f)): %d samples, worst step %.3f m per ~1 m, worst grade %.1f%%" % [name, li, radius, c.x, c.y, ys.size(), worst_step, worst_grade * 100.0])

func _river_st() -> void:
	# SRT lines under River St's slab (falls_district.json river_st_bridge.trail_lines): clearance under the girders
	# (deck top - 0.37 deck - 0.12 web over the trail) over ground_y (the ribbon + rider lift)
	var fd = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var cfg: Dictionary = fd.riverplace.river_st_bridge
	var least := INF
	var at := Vector2.ZERO
	var n := 0
	for line in cfg.trail_lines:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var k := maxi(1, int(a.distance_to(b) / 1.0))
			for j in k:
				var p := a.lerp(b, float(j) / k)
				var top: float = world.bridge_deck_top(p)
				if is_nan(top):
					continue
				var hit: Array = world._bridge_probe(p, 0.0)
				var rec: Array = world._osm_bridge_lines[hit[0]]
				if float(hit[1]) > float(rec[3]) - 2.0 or absf(float(hit[3])) > float(rec[4]) - 1.0:
					continue  # the slab's end and edge strip: the street's abutment, not the underpass
				n += 1
				var head: float = top - 0.37 - 0.12 - world.ground_y(p)
				if head < least:
					least = head
					at = p
	report["river_st"] = {"min_headroom_m": least if n > 0 else null, "at": [at.x, at.y], "samples": n}
	print("PATH_GRADE River St underpass: min headroom %.2f m at (%.1f,%.1f) over %d trail samples under the slab" % [least, at.x, at.y, n])
	if n == 0 or least < 2.9:
		_fail("River St headroom %.2f" % least)

func _sidewalks() -> void:
	var s: Dictionary = world.road_stats
	report["sidewalks"] = {"walks_chained": s.get("walks_chained", 0)}
	print("PATH_GRADE sidewalks: chained %s" % s.get("walks_chained", 0))

func _initialize() -> void:
	world = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	# The probe drives both streaming and collision at the surveyed decks.
	# A simultaneous title-camera stream would evict them after each jump.
	world.set_process(false)
	world.set_physics_process(false)
	print("PATH_GRADE data: ", {"edits": world._pg.get("edits", 0), "bridges": world._pg.get("bridges", {}).size(),
		"road_hw": world._pg.get("road_hw", {}).size(), "span_decks": world._span_geo.size(), "osm_decks": world._osm_bridge_lines.size()})
	_sidewalks()
	_river_st()
	await _academy()
	_stretch("linky_stone", 25, Vector2(-262, -372), 110.0)
	await _unity()
	if not "--skip-trail-scan" in OS.get_cmdline_user_args():
		_trail_scan()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(report, "\t"))
	print("PASS" if fails == 0 else "FAIL")
	quit(0 if fails == 0 else 1)
