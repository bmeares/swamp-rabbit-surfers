extends SceneTree
# b36 helper (trail / road crossings): every place the trail ribbon (4 m asphalt, world.json "trail") meets a carriageway
# (any _cw road kind, Main St, pedestrian / cycleway paths) and every raised sidewalk run that ends at the trail, measured
# on the BUILT world (the real tile meshes and the real colliders):
#   zfight   sample points (0.2 m grid over the trail corridor, |lateral| < 2.9 m, the crossing +- 8 m along the trail)
#            where the two highest drawn faces from different ribbons are within 2 cm of each other (overlapping
#            coplanar area, m^2), split by layer pair ("crosswalk/trail", "roads_residential/crosswalk", ...)
#   buried   points where a road face is drawn above a crosswalk / trail face (layer order road < paint < trail broken)
#   gaps     points on the trail's path (|lateral| < 1.9 m) with no ribbon at all (bare terrain between trail and road)
#   float    max height of the drawn top over the collider in the carriageway (trail sheet floating over the road)
#   vstep    max vertical jump of the drawn top between 0.1 m samples along the trail (centre, +-1 m): > 3 cm = visible step
#   pstep    the same on the colliders (raycasts): > 3 cm = a bump a wheel feels
#   rstep    the same on the rider's visual height (ground_y: what player._ride_height rides at)
#   mismatch drawn trail top - drawn road top at the crossing centre (expected ~ crosswalk lift only)
# Walk ends: collider step where the sidewalk's raised walk ends toward the trail (a 16 cm kerb a bike drops off / hits).
# Run (headless):
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_crossings.gd \
#       [-- --only=N] [--json=/abs/out.json] [--max=K]
# Prints one CROSS line per site and a CROSS_SUMMARY line. Exit 0 (a report, not a gate) unless nothing was measured.
const STEP := 0.2
const LAT := 2.9
const ZF := 0.02
const TRAIL_HW := 2.0
var host: Node
var w: Node
var space: PhysicsDirectSpaceState3D

func _initialize(): call_deferred("run")

static func arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == "--" + name: return "1"
		if a.begins_with("--" + name + "="): return a.split("=", true, 1)[1]
	return fallback

static func v2(q) -> Vector2:
	return q if q is Vector2 else Vector2(float(q[0]), float(q[1]))

static func trail_lines() -> Array:
	var wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var out := []
	for l in wj.trail:
		var c := PackedVector2Array()
		for q in l:
			var p := v2(q)
			if c.is_empty() or c[-1].distance_to(p) >= 0.05: c.append(p)
		if c.size() >= 2: out.append(c)
	return out

# Sites: [{kind: "cross" | "touch" | "walk_end", at: Vector2, t: Vector2 (trail dir / walk dir), half: float (reach along t),
#   roads: [kinds], angle: float, registered: bool, skip: String}]
static func find_sites(world: Node, lines: Array) -> Array:
	var tab: PackedFloat32Array = world._cw_tab
	var ki: PackedByteArray = world._cw_ki
	var kinds: PackedStringArray = world._cw_kinds
	var grid := {}
	var n := tab.size() / 5
	for i in n:
		if kinds[ki[i]] == "zone": continue
		var a := Vector2(tab[i * 5], tab[i * 5 + 1])
		var b := Vector2(tab[i * 5 + 2], tab[i * 5 + 3])
		var r := tab[i * 5 + 4] + TRAIL_HW + 1.0
		for x in range(floori((minf(a.x, b.x) - r) / 32.0), floori((maxf(a.x, b.x) + r) / 32.0) + 1):
			for z in range(floori((minf(a.y, b.y) - r) / 32.0), floori((maxf(a.y, b.y) + r) / 32.0) + 1):
				grid.get_or_add(Vector2i(x, z), []).append(i)
	var runs := []
	for li in lines.size():
		var line: PackedVector2Array = lines[li]
		var run := {}
		var gap := 0.0
		var cum := 0.0
		for si in line.size() - 1:
			var a := line[si]
			var b := line[si + 1]
			var L := a.distance_to(b)
			var t := (b - a) / L
			var m := maxi(1, ceili(L / 0.5))
			for k in m:
				var q := a.lerp(b, float(k) / m)
				var sq := cum + L * float(k) / m
				var best := [INF, -1]
				for i: int in grid.get(Vector2i(floori(q.x / 32.0), floori(q.y / 32.0)), []):
					var sa := Vector2(tab[i * 5], tab[i * 5 + 1])
					var sb := Vector2(tab[i * 5 + 2], tab[i * 5 + 3])
					var d := q.distance_to(Geometry2D.get_closest_point_to_segment(q, sa, sb)) - tab[i * 5 + 4]
					if d < TRAIL_HW and d < best[0]: best = [d, i]
				if best[1] >= 0:
					var i: int = best[1]
					if run.is_empty():
						run = {"pts": [], "segs": {}, "best": [INF, Vector2.ZERO, Vector2.ZERO, li, 0.0]}
					run.pts.append(q)
					run.segs[i] = true
					if best[0] < run.best[0]: run.best = [best[0], q, t, li, sq]
					gap = 0.0
				elif not run.is_empty():
					gap += L / m
					if gap > 1.0:
						runs.append(run)
						run = {}
			cum += L
		if not run.is_empty(): runs.append(run)
	var sites := []
	for r in runs:
		var at: Vector2 = r.best[1]
		var t: Vector2 = r.best[2]
		var rk := {}
		var crossed := false
		var ang := 0.0
		for i: int in r.segs:
			rk[kinds[ki[i]]] = true
			var sa := Vector2(tab[i * 5], tab[i * 5 + 1])
			var sb := Vector2(tab[i * 5 + 2], tab[i * 5 + 3])
			var p0: Vector2 = r.pts[0]
			var p1: Vector2 = r.pts[-1]
			if Geometry2D.segment_intersects_segment(p0 - t * 0.5, p1 + t * 0.5, sa, sb) != null:
				crossed = true
			ang = maxf(ang, absf(t.cross((sb - sa).normalized())))
		var dup := false
		for s in sites:
			if s.at.distance_to(at) < 6.0:
				dup = true
				for k in rk: if k not in s.roads: s.roads.append(k)
				break
		if dup: continue
		var skip := ""
		if world._in_falls(at): skip = "falls"
		elif world._on_bridge(at) >= 0 or world._on_span(at): skip = "trail bridge"
		elif world.in_tunnel(at): skip = "tunnel"
		elif not is_nan(world.bridge_deck_top(at)) and world.bridge_deck_top(at) > world.surface_y(at, true) + 2.0: skip = "under a road bridge"
		var half := clampf((r.pts[0] as Vector2).distance_to(r.pts[-1]) * 0.5 + 0.5, 3.0, 40.0)
		sites.append({"kind": "cross" if crossed else "touch", "at": at, "t": t, "half": half, "roads": rk.keys(), "angle": snappedf(ang, 0.01),
			"registered": not world._trail_x.is_empty() and world._trail_x_lift(at) >= 0.0, "skip": skip, "li": r.best[3], "s": r.best[4]})
	# raised sidewalk runs ending within 6 m of the trail
	var tgrid := {}
	for li in lines.size():
		var l: PackedVector2Array = lines[li]
		for i in l.size() - 1:
			for c in [l[i], l[i + 1], (l[i] + l[i + 1]) * 0.5]:
				tgrid.get_or_add(Vector2i(floori(c.x / 32.0), floori(c.y / 32.0)), {})[Vector2i(li, i)] = true
	for P: Array in world._passes:
		if P[0] != "sidewalk": continue
		for sl: PackedVector2Array in P[1]:
			if sl.size() < 2: continue
			for e in [[sl[0], sl[1]], [sl[sl.size() - 1], sl[sl.size() - 2]]]:
				var p: Vector2 = e[0]
				var best := [6.0, Vector2.ZERO]
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						for key: Vector2i in tgrid.get(Vector2i(floori(p.x / 32.0) + dx, floori(p.y / 32.0) + dz), {}):
							var l: PackedVector2Array = lines[key.x]
							var cp := Geometry2D.get_closest_point_to_segment(p, l[key.y], l[key.y + 1])
							if cp.distance_to(p) < best[0]: best = [cp.distance_to(p), cp]
				if best[0] >= 6.0 or world._in_falls(p): continue
				var dir: Vector2 = (best[1] - p).normalized() if best[0] > 0.1 else (p - e[1]).normalized()
				sites.append({"kind": "walk_end", "at": p, "t": dir, "half": best[0], "roads": ["sidewalk"], "angle": 0.0, "registered": false, "skip": ""})
	return sites

# [point, direction] at arclength sq along a polyline (null past its ends)
static func line_at(line: PackedVector2Array, sq: float) -> Variant:
	if sq < 0.0: return null
	var acc := 0.0
	for i in line.size() - 1:
		var L := line[i].distance_to(line[i + 1])
		if sq <= acc + L and L > 1e-6:
			return [line[i].lerp(line[i + 1], (sq - acc) / L), (line[i + 1] - line[i]) / L]
		acc += L
	return null

# ---------------------------------------------------------------------------------------------------- measuring
var lines_ref := []

var faces := []   # [a, b, c (Vector3), kind, mesh id]
var fgrid := {}   # Vector2i (1 m) -> face indices

func gather(at: Vector2, reach: float):
	faces.clear()
	fgrid.clear()
	var box := Rect2(at - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)
	for k: Vector2i in w.tiles:
		var t: Node3D = w.tiles[k]
		if not Rect2(Vector2(k) * w.TILE, Vector2.ONE * w.TILE).grow(2.0).intersects(box): continue
		for c in t.get_children():
			if not c is MeshInstance3D or c.mesh == null: continue
			var nm := str(c.name)
			var kind0: String = w.kind_of(nm)
			if kind0 not in ["streets", "trail", "shoulder", "trailmark", "sidewalk", "junction", "bulbout"]: continue
			var mi: MeshInstance3D = c
			var xf := mi.global_transform
			var aabb: AABB = xf * mi.mesh.get_aabb()
			if not Rect2(Vector2(aabb.position.x, aabb.position.z), Vector2(aabb.size.x, aabb.size.z)).intersects(box): continue
			for s in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var cs = arr[Mesh.ARRAY_COLOR]
				var idx = arr[Mesh.ARRAY_INDEX]
				var cnt: int = idx.size() if idx is PackedInt32Array and not idx.is_empty() else vs.size()
				for i in range(0, cnt - 2, 3):
					var ia: int = idx[i] if idx is PackedInt32Array and not idx.is_empty() else i
					var ib: int = idx[i + 1] if idx is PackedInt32Array and not idx.is_empty() else i + 1
					var ic: int = idx[i + 2] if idx is PackedInt32Array and not idx.is_empty() else i + 2
					var a: Vector3 = xf * vs[ia]
					var b: Vector3 = xf * vs[ib]
					var cc: Vector3 = xf * vs[ic]
					var lo := Vector2(minf(a.x, minf(b.x, cc.x)), minf(a.z, minf(b.z, cc.z)))
					var hi := Vector2(maxf(a.x, maxf(b.x, cc.x)), maxf(a.z, maxf(b.z, cc.z)))
					if not Rect2(lo, hi - lo).intersects(box): continue
					var kind := kind0
					if kind0 == "streets" and cs is PackedColorArray and ia < cs.size():
						var kx := roundi(cs[ia].a * 255.0)
						kind = w.STREET_KINDS[kx] if kx >= 0 and kx < w.STREET_KINDS.size() else "streets?"
					var fi := faces.size()
					faces.append([a, b, cc, kind, c.get_instance_id()])
					for x in range(floori(lo.x), floori(hi.x) + 1):
						for z in range(floori(lo.y), floori(hi.y) + 1):
							fgrid.get_or_add(Vector2i(x, z), []).append(fi)

# [y, kind, face index] of every face strictly covering p, highest first
func layers(p: Vector2, e := 0.002) -> Array:
	var out := []
	for fi: int in fgrid.get(Vector2i(floori(p.x), floori(p.y)), []):
		var f: Array = faces[fi]
		var a := Vector2(f[0].x, f[0].z)
		var b := Vector2(f[1].x, f[1].z)
		var c := Vector2(f[2].x, f[2].z)
		var area := (b - a).cross(c - a)
		if absf(area) < 1e-7: continue
		var wb := (p - a).cross(c - a) / area
		var wc := (b - a).cross(p - a) / area
		if wb < e or wc < e or wb + wc > 1.0 - e: continue
		out.append([f[0].y * (1.0 - wb - wc) + f[1].y * wb + f[2].y * wc, f[3], fi])
	out.sort_custom(func(x, y): return x[0] > y[0])
	return out

func top(p: Vector2) -> float:
	var l := layers(p)
	return l[0][0] if not l.is_empty() else NAN

func ray(p: Vector2, y: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 4.0, p.y), Vector3(p.x, y - 4.0, p.y))
	var pl = host.me()
	if pl: q.exclude = [pl.get_rid()]
	for i in 4:
		var h := space.intersect_ray(q)
		if h.is_empty(): return NAN
		if h.normal.y > 0.6: return h.position.y
		var ex: Array[RID] = q.exclude
		ex.append(h.rid)
		q.exclude = ex
	return NAN

static func is_road(k: String) -> bool:
	return k.begins_with("roads_") or k in ["main_st", "junction"]

func measure(s: Dictionary) -> Dictionary:
	var at: Vector2 = s.at
	var t: Vector2 = s.t
	var nrm := t.orthogonal()
	var along := float(s.half) + 8.0
	gather(at, along + LAT + 2.0)
	var r := {"zf_pts": 0, "zf_pairs": {}, "buried": 0, "gaps": 0, "float": 0.0, "sunk": 0.0, "vstep": 0.0, "pstep": 0.0, "rstep": 0.0,
		"vstep_n": 0, "pstep_n": 0, "rstep_n": 0, "mismatch": NAN, "faces": faces.size(), "gap_at": []}
	if s.kind == "walk_end":
		# the collider profile from 2.5 m back along the walk to 1 m past the trail's edge
		var prev := NAN
		var d := -2.5
		while d <= float(s.half) - 1.0:
			var p := at + t * d
			var y := ray(p, w.surface_y(p) + 0.3)
			if not is_nan(y) and not is_nan(prev):
				var j := absf(y - prev)
				r.pstep = maxf(r.pstep, j)
				if j > 0.03: r.pstep_n += 1
			prev = y
			d += 0.1
		return r
	var nu := int(along * 2.0 / STEP)
	var nv := int(LAT * 2.0 / STEP)
	for iu in nu + 1:
		var u := -along + iu * STEP
		for iv in nv + 1:
			var v := -LAT + iv * STEP
			var p := at + t * u + nrm * v
			var L := layers(p)
			if L.size() >= 2:
				var a: Array = L[0]
				var b: Array = L[1]
				if a[0] - b[0] < ZF:  # two distinct drawn faces within 2 cm (same mesh too: a ribbon over its own join fan)
					r.zf_pts += 1
					var pair := "/".join(PackedStringArray([a[1], b[1]] if a[1] < b[1] else [b[1], a[1]]))
					r.zf_pairs[pair] = int(r.zf_pairs.get(pair, 0)) + 1
			# buried: a road face above the highest paint / trail face
			var hp := -INF
			var hr := -INF
			for e in L:
				if e[1] in ["crosswalk", "crosswalk_brick", "trail"]: hp = maxf(hp, e[0])
				elif is_road(e[1]): hr = maxf(hr, e[0])
			if hp > -INF and hr > hp + 0.001: r.buried += 1
			if absf(v) < 1.6 and iv % 5 == 0 and iu % 5 == 0 and not L.is_empty() and hr > -INF:
				var cy := ray(p, L[0][0])
				if not is_nan(cy):
					r.float = maxf(r.float, L[0][0] - cy)
					r.sunk = maxf(r.sunk, cy - L[0][0])
	# steps along the trail at lateral 0, +-1 m (0.1 m samples)
	var line: PackedVector2Array = lines_ref[s.li]
	# gaps on the trail's own path: |lateral| <= 1.8 m every 0.3 m, every 0.2 m along the line
	var gu := -along
	while gu <= along:
		var la: Variant = line_at(line, float(s.s) + gu)
		if la != null:
			for k in 13:
				var v := -1.8 + 0.3 * k
				var p: Vector2 = la[0] + (la[1] as Vector2).orthogonal() * v
				if layers(p, -0.01).is_empty():
					r.gaps += 1
					if r.gap_at.size() < 12: r.gap_at.append([snappedf(gu, 0.1), snappedf(v, 0.1)])
		gu += 0.2
	for v: float in [-1.0, 0.0, 1.0]:
		var pv := NAN
		var pp := NAN
		var pr := NAN
		var u := -along
		while u <= along:
			var la: Variant = line_at(line, float(s.s) + u)
			if la == null:
				pv = NAN; pp = NAN; pr = NAN
				u += 0.1
				continue
			var p: Vector2 = la[0] + (la[1] as Vector2).orthogonal() * v
			var vy := top(p)
			var py := ray(p, w.surface_y(p, true) + 0.3)
			var ry: float = w.ground_y(p, true)
			if not is_nan(vy) and not is_nan(pv):
				var j := absf(vy - pv)
				r.vstep = maxf(r.vstep, j)
				if j > 0.03: r.vstep_n += 1
			if not is_nan(py) and not is_nan(pp):
				var j2 := absf(py - pp)
				r.pstep = maxf(r.pstep, j2)
				if j2 > 0.03: r.pstep_n += 1
			if not is_nan(pr):
				var j3 := absf(ry - pr)
				r.rstep = maxf(r.rstep, j3)
				if j3 > 0.03: r.rstep_n += 1
			pv = vy
			pp = py
			pr = ry
			u += 0.1
	var Lc := layers(at)
	var tr := NAN
	var rd := NAN
	for e in Lc:
		if is_nan(tr) and e[1] in ["trail", "crosswalk", "crosswalk_brick"]: tr = e[0]
		if is_nan(rd) and is_road(e[1]): rd = e[0]
	if not is_nan(tr) and not is_nan(rd): r.mismatch = tr - rd
	return r

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus and host.menus.title_ui: host.menus.hide_title()
	host.content.zones_enabled = false
	w = host.get_node("World")
	space = root.get_world_3d().direct_space_state
	var lines := trail_lines()
	var sites := find_sites(w, lines)
	lines_ref = lines
	var only := int(arg("only", "-1"))
	var mx := int(arg("max", "100000"))
	var counts := {}
	for s in sites: counts[s.kind] = int(counts.get(s.kind, 0)) + 1
	print("CROSS_SITES ", JSON.stringify(counts), " trail_crossings(builder)=", w.road_stats.get("trail_crossings", -1))
	# spatial order: fewer tile rebuilds between neighbours
	var order := range(sites.size())
	order.sort_custom(func(a, b): return sites[a].at.x + sites[a].at.y * 0.001 < sites[b].at.x + sites[b].at.y * 0.001)
	var tot := {"sites": 0, "skipped": 0, "zf_sites": 0, "zf_m2": 0.0, "zf_pairs": {}, "buried_sites": 0, "gap_sites": 0, "gap_m2": 0.0,
		"float_sites": 0, "vstep_sites": 0, "pstep_sites": 0, "rstep_sites": 0, "walk_end_kerbs": 0, "walk_ends": 0, "max_mismatch": 0.0}
	var rows := []
	var done := 0
	var p = host.me()
	for oi in order.size():
		var si: int = order[oi]
		if only >= 0 and si != only: continue
		if done >= mx: break
		var s: Dictionary = sites[si]
		if s.skip != "":
			tot.skipped += 1
			print("CROSS %d %s SKIP %s (%.1f, %.1f)" % [si, s.kind, s.skip, s.at.x, s.at.y])
			continue
		done += 1
		var at: Vector2 = s.at
		await host.teleport(host.ground(at) + Vector3.UP * 0.2)
		p.set_physics_process(false)
		var t0 := Time.get_ticks_msec()
		while (w.ring_progress(at, 60.0, false) < 1.0 or not w._walk_q.is_empty()) and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		w.update_colliders([Vector3(at.x, 0, at.y)])
		if w.terrain.get("t3d"): w.terrain.t3d.get_collision().update(true)
		for i in 3: await physics_frame
		var m := measure(s)
		var line := "CROSS %d %s (%.1f, %.1f) roads=%s ang=%.2f reg=%s" % [si, s.kind, at.x, at.y, ",".join(PackedStringArray(s.roads)), s.angle, s.registered]
		if s.kind == "walk_end":
			tot.walk_ends += 1
			if m.pstep > 0.03: tot.walk_end_kerbs += 1
			line += " kerb=%.3f" % m.pstep
		else:
			tot.sites += 1
			var zm2: float = m.zf_pts * STEP * STEP
			tot.zf_m2 += zm2
			if m.zf_pts > 0: tot.zf_sites += 1
			for k in m.zf_pairs: tot.zf_pairs[k] = snappedf(float(tot.zf_pairs.get(k, 0.0)) + m.zf_pairs[k] * STEP * STEP, 0.01)
			if m.buried > 0: tot.buried_sites += 1
			if m.gaps > 0: tot.gap_sites += 1
			tot.gap_m2 += m.gaps * 0.2 * 0.3
			if m.float > 0.1: tot.float_sites += 1
			if m.vstep_n > 0: tot.vstep_sites += 1
			if m.pstep_n > 0: tot.pstep_sites += 1
			if m.rstep_n > 0: tot.rstep_sites += 1
			if not is_nan(m.mismatch): tot.max_mismatch = maxf(tot.max_mismatch, absf(m.mismatch))
			line += " zf=%.2fm2 %s buried=%d gaps=%.2fm2 float=%.3f sunk=%.3f vstep=%.3f(%d) pstep=%.3f(%d) rstep=%.3f(%d) mismatch=%.3f" % [
				zm2, JSON.stringify(m.zf_pairs), m.buried, m.gaps * 0.2 * 0.3, m.float, m.sunk, m.vstep, m.vstep_n, m.pstep, m.pstep_n, m.rstep, m.rstep_n, m.mismatch]
		if arg("debug", "") != "" and not m.gap_at.is_empty(): line += " gap_at(u,v)=" + JSON.stringify(m.gap_at)
		print(line)
		rows.append({"i": si, "site": {"kind": s.kind, "at": [at.x, at.y], "t": [s.t.x, s.t.y], "roads": s.roads, "angle": s.angle, "registered": s.registered}, "m": m})
	tot.zf_m2 = snappedf(tot.zf_m2, 0.01)
	tot.gap_m2 = snappedf(tot.gap_m2, 0.01)
	tot.max_mismatch = snappedf(tot.max_mismatch, 0.001)
	print("CROSS_SUMMARY ", JSON.stringify(tot))
	var jp := arg("json", "")
	if jp != "":
		var f := FileAccess.open(jp, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify({"summary": tot, "rows": rows}, "\t"))
	quit(0 if tot.sites + tot.walk_ends > 0 else 1)
