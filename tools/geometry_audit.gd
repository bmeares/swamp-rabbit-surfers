extends RefCounted
# b47 GEOMETRY audit library (Bennett: "clipping on brick texture on side of Main St ... a building on Main St is missing
# a face/wall and has another building inside it"). Shared by the smoke module (tools/smoke/mod_geometry.gd, downtown
# core, fast) and the deep tool (tools/audit_geometry.gd, city-wide, optional). Read-only: it only reads the World's
# build state and loads glbs.
#
# Classes of glitch it finds (each finding: kind, severity, world xz, ids, detail):
#   overlap / inside   two building volumes (OSM boxes, Main St storefront modules, City model buildings, house/mill
#                      kits, landmark glb rects, authored footprints) whose footprints intersect (one inside another)
#   zfight_wall        two volumes with a coincident facade facing the same way (z-fighting walls)
#   slot               a 0.72-1.3 m gap between two buildings (a rider fits in but cannot turn: wedge risk)
#   slit               a 0.06-0.72 m gap (too narrow to enter; cosmetic dark line)
#   city_overlap       two City model masses overlapping (the survey's own stacking: info only)
#   skin_gap           a sight line passes a culled (inverted, one-sided) hero skin face and meets the City massing
#                      behind it (missing wall: "another building inside it")
#   skin_poke          the City massing stands proud of its hero skin (< 2 m): the massing shows through the facade
#   skin_zfight        a hero skin triangle coplanar with its massing (facade vs facade z-fight)
#   skin_inverted      hero skin wall triangles whose front face points into the building (culled from outside)
#   ground_zfight      two different ground layers (walks, streets, plazas...) within 1.2 cm of each other
#   ground_under       a ground layer drawn under the terrain (terrain pokes through it)
#   no_collider        a building volume a horizontal ray at 1.2 m crosses without hitting any collider
const MAIN := ["North Main Street", "South Main Street"]
const CORE_R := 850.0      # Main St core round the main_street landmark (world_builder MAIN_CORE)
const CORE_BUF := 48.0     # metres either side of the Main St centreline
const SLOT_MIN := 0.06
const SLOT_MAX := 1.3
const RIDER_W := 0.72      # the rider capsule's diameter (main.gd recover_stuck: radius 0.36)
const GROUND_KINDS := ["streets", "main_st", "main_walk", "sidewalk", "plaza", "junction", "crosswalk", "crosswalk_brick",
	"bulbout", "court_brick", "parking", "trail", "shoulder", "parks"]

var w
var main_segs := []        # [Vector2 a, Vector2 b]
var vols := []             # {id, src, poly, rect, y0, y1, area}
var findings := []
var stats := {}

func setup(world) -> void:
	w = world
	main_segs.clear()
	var c: Vector2 = w.landmarks_xz.get("main_street", Vector2(139.6, -494.8))
	var wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for r in wj.roads:
		if r.get("name", "") not in MAIN: continue
		for i in r.pts.size() - 1:
			var a := Vector2(r.pts[i][0], r.pts[i][1])
			var b := Vector2(r.pts[i + 1][0], r.pts[i + 1][1])
			if (a + b).distance_to(c * 2.0) < CORE_R * 2.0:
				main_segs.append([a, b])

func main_dist(p: Vector2) -> float:
	var d := INF
	for s in main_segs:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])))
	return d

func in_core(p: Vector2) -> bool:
	return main_dist(p) < CORE_BUF

func core_rect() -> Rect2:
	var r := Rect2(main_segs[0][0], Vector2.ZERO)
	for s in main_segs: r = r.expand(s[0]).expand(s[1])
	return r.grow(CORE_BUF)

static func area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size(): a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5

static func centroid(p: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in p: c += q
	return c / maxf(p.size(), 1)

func _add(id: String, src: String, poly: PackedVector2Array, y0: float, y1: float, keep: Callable) -> void:
	if poly.size() < 3: return
	var a := area(poly)
	if a < 1.0: return
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly: r = r.expand(q)
	if not keep.call(r, poly): return
	vols.append({"id": id, "src": src, "poly": poly, "rect": r, "y0": y0, "y1": y1, "area": a})

func _rect_poly(xf: Transform3D, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]:
		var g: Vector3 = xf * q
		out.append(Vector2(g.x, g.z))
	return out

# Every building volume whose bounds pass keep(rect, poly).
func collect(keep: Callable) -> void:
	vols.clear()
	var T: float = w.TILE
	for k: Vector2i in w._bspecs:
		var b = w._bspecs[k]
		var entries := []
		if b is Dictionary:
			var off: PackedInt32Array = b.off
			for i in off.size() - 1: entries.append([b.pts.slice(off[i], off[i + 1]), b.h[i]])
		else:
			for e in b: entries.append([e[0], e[1]])
		for i in entries.size():
			var pts: PackedVector2Array = entries[i][0]
			var lo := INF
			var hi := -INF
			for q in pts:
				var y: float = w.terrain.height(q.x, q.y)
				lo = minf(lo, y); hi = maxf(hi, y)
			var c := centroid(pts)
			_add("box@%.1f,%.1f" % [c.x, c.y], "osm_box", pts, lo - 0.3, hi + float(entries[i][1]), keep)
	for id in w.kit:
		var md: Dictionary = w.sf_catalog.get(id, {})
		var fw: float = md.get("footprint_m", [8, 10])[0]
		var fd: float = md.get("footprint_m", [8, 10])[1]
		var h: float = md.get("roof_height_m", 8.0)
		for t: Transform3D in w.kit[id]:
			_add("sf:%s@%.1f,%.1f" % [id, t.origin.x, t.origin.z], "storefront", _rect_poly(t, -fw / 2, fw / 2, -fd / 2, fd / 2), t.origin.y, t.origin.y + h, keep)
	for id in w.kits:
		if id in ["rectangular_gazebo", "mill_smokestack", "mill_water_tower"]: continue
		for t: Transform3D in w.kits[id]:
			_add("kit:%s@%.1f,%.1f" % [id, t.origin.x, t.origin.z], "kit", w._kit_home_poly(id, t, Vector3(8, 6, 8)), t.origin.y, t.origin.y + 7.0, keep)
	for b in w.dt_list:
		if w.dt_skip.has(b.slug): continue
		var ri := 0
		for ring in b.footprint:
			var pv := PackedVector2Array()
			for q in ring: pv.append(Vector2(q[0], q[1]))
			if pv.size() >= 3 and pv[0].distance_to(pv[pv.size() - 1]) < 0.01: pv.remove_at(pv.size() - 1)
			_add(b.slug + ("" if ri == 0 else "#%d" % ri) + "@t%d,%d" % [b.tile[0], b.tile[1]], "city", pv, float(b.terrain_under_footprint_y[0]) if b.has("terrain_under_footprint_y") else float(b.position[1]), float(b.position[1]) + float(b.height_m), keep)
			ri += 1
	var li := 0
	for e in w.lm_rects:
		var r: Rect2 = e[1]
		_add("landmark#%d" % li, "landmark", _rect_poly(e[0], r.position.x, r.end.x, r.position.y, r.end.y), -INF, INF, keep)
		li += 1
	li = 0
	for fp in w.dt_authored_footprints:
		_add("authored#%d" % li, "authored", fp, -INF, INF, keep)
		li += 1
	stats.volumes = vols.size()

func _finding(kind: String, sev: float, at: Vector2, ids: Array, detail: String, y := NAN) -> void:
	var core := in_core(at)
	findings.append({"kind": kind, "sev": snappedf(sev * (3.0 if core else 1.0), 0.01), "core": core, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1)],
		"y": snappedf(y, 0.1) if is_finite(y) else null, "ids": ids, "detail": detail})

static func _seg_dist(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null: return 0.0
	return minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, c, d)), b.distance_to(Geometry2D.get_closest_point_to_segment(b, c, d))),
		minf(c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)), d.distance_to(Geometry2D.get_closest_point_to_segment(d, a, b))))

# Interior side of edge i of poly: the unit normal pointing into the polygon.
static func _inward(poly: PackedVector2Array, a: Vector2, b: Vector2, at := Vector2.INF) -> Vector2:
	var n := (b - a).normalized().orthogonal()
	var m := (a + b) * 0.5 if at == Vector2.INF else at
	return n if Geometry2D.is_point_in_polygon(m + n * 0.05, poly) else -n

# Pairwise: overlaps / one inside another, coincident same-side facades, wedge slots.
func pairs() -> void:
	var grid := {}
	for i in vols.size():
		var r: Rect2 = vols[i].rect.grow(SLOT_MAX)
		for x in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
			for z in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
				grid.get_or_add(Vector2i(x, z), []).append(i)
	var seen := {}
	var n_pairs := 0
	for cell in grid:
		var l: Array = grid[cell]
		for ii in l.size():
			for jj in range(ii + 1, l.size()):
				var i: int = l[ii]
				var j: int = l[jj]
				var key := Vector2i(mini(i, j), maxi(i, j))
				if seen.has(key): continue
				seen[key] = true
				var A: Dictionary = vols[i]
				var B: Dictionary = vols[j]
				if not A.rect.grow(SLOT_MAX).intersects(B.rect): continue
				if A.src in ["landmark", "authored"] and B.src in ["landmark", "authored"]: continue
				if minf(A.y1, B.y1) - maxf(A.y0, B.y0) < 0.3: continue
				n_pairs += 1
				_pair(A, B)
	stats.pairs = n_pairs

func _pair(A: Dictionary, B: Dictionary) -> void:
	var signed := 0.0
	var at := Vector2.ZERO
	var biggest := 0.0
	for part: PackedVector2Array in Geometry2D.intersect_polygons(A.poly, B.poly):
		var sa := 0.0
		for k in part.size(): sa += part[k].cross(part[(k + 1) % part.size()])
		signed += sa * 0.5
		if absf(sa) > biggest:
			biggest = absf(sa)
			at = centroid(part)
	var ov := absf(signed)  # outer rings and holes have opposite windings
	var ids := [A.id, B.id]
	var landmarkish: bool = A.src in ["landmark", "authored"] or B.src in ["landmark", "authored"]
	if ov > 0.5:
		var small := minf(A.area, B.area)
		var kind := "inside" if ov > 0.6 * small else "overlap"
		if landmarkish: kind = "landmark_" + kind
		elif A.src == "city" and B.src == "city": kind = "city_overlap"
		_finding(kind, ov * (0.3 if landmarkish else 1.0), at, ids, "%.1f m2 shared (%.0f%% of the smaller, %s %.0f m2 / %s %.0f m2)" % [ov, 100.0 * ov / small, A.src, A.area, B.src, B.area],
			maxf(A.y0, B.y0))
	if landmarkish: return
	# coincident facades and slots, edge by edge
	var gap := INF
	var gap_at := Vector2.ZERO
	var co_len := 0.0
	var co_at := Vector2.ZERO
	var pa: PackedVector2Array = A.poly
	var pb: PackedVector2Array = B.poly
	for i in pa.size():
		var a0 := pa[i]
		var a1 := pa[(i + 1) % pa.size()]
		var la := a0.distance_to(a1)
		if la < 0.2: continue
		var da := (a1 - a0) / la
		for j in pb.size():
			var b0 := pb[j]
			var b1 := pb[(j + 1) % pb.size()]
			var lb := b0.distance_to(b1)
			if lb < 0.2: continue
			var db := (b1 - b0) / lb
			var d := _seg_dist(a0, a1, b0, b1)
			if ov <= 0.5 and d < gap:
				gap = d
				gap_at = (Geometry2D.get_closest_points_between_segments(a0, a1, b0, b1)[0] + Geometry2D.get_closest_points_between_segments(a0, a1, b0, b1)[1]) * 0.5
			if absf(da.cross(db)) > 0.035: continue  # not parallel (2 deg)
			var off := absf((b0 - a0).cross(da))
			if off > 0.03: continue
			var t0 := (b0 - a0).dot(da)
			var t1 := (b1 - a0).dot(da)
			var lap := minf(la, maxf(t0, t1)) - maxf(0.0, minf(t0, t1))
			if lap < 0.4: continue
			var mid := a0 + da * (maxf(0.0, minf(t0, t1)) + lap * 0.5)
			if _inward(pa, a0, a1, mid).dot(_inward(pb, b0, b1, mid)) <= 0.0: continue  # party wall (back to back): hidden
			co_len += lap
			co_at = mid
	if co_len > 0.0:
		_finding("zfight_wall", co_len * 2.0, co_at, [A.id, B.id], "%.1f m of coincident facade facing the same way (%s / %s)" % [co_len, A.src, B.src], maxf(A.y0, B.y0))
	if ov <= 0.5 and gap > SLOT_MIN and gap < SLOT_MAX:
		if gap >= RIDER_W:
			_finding("slot", (SLOT_MAX - gap) * 4.0, gap_at, [A.id, B.id], "%.2f m gap between %s and %s: a rider fits in but cannot turn (wedge risk)" % [gap, A.src, B.src], maxf(A.y0, B.y0))
		else:
			_finding("slit", (RIDER_W - gap), gap_at, [A.id, B.id], "%.2f m slit between %s and %s (too narrow to enter; a dark line)" % [gap, A.src, B.src], maxf(A.y0, B.y0))

# --- meshes ------------------------------------------------------------------------------------------------------------
# World-space triangles [a, b, c, n_front] of every MeshInstance3D under node (n_front: the face's front normal, Godot's
# clockwise-front convention, cross-checked against the vertex normals: see _front_sign).
static func tris_of(node: Node, xf_root: Transform3D) -> Array:
	var out := []
	var mis: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D: mis.push_front(node)
	for mi: MeshInstance3D in mis:
		if mi.mesh == null: continue
		var xf := xf_root
		var chain := []
		var up: Node = mi
		var skin := false
		while up != node and up is Node3D:
			chain.push_front((up as Node3D).transform)
			skin = skin or str(up.name).begins_with("hero_facade_")
			up = up.get_parent()
		for t in chain: xf = xf * t
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(s)
			var double: bool = (mat is BaseMaterial3D and (mat as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED) or \
				(mat is ShaderMaterial and (mat as ShaderMaterial).shader != null and "cull_disabled" in (mat as ShaderMaterial).shader.code)
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns = arr[Mesh.ARRAY_NORMAL]
			var idx = arr[Mesh.ARRAY_INDEX]
			var n_tri: int = (idx.size() if idx != null and idx.size() > 0 else vs.size()) / 3
			for t in n_tri:
				var i0: int = idx[t * 3] if idx != null and idx.size() > 0 else t * 3
				var i1: int = idx[t * 3 + 1] if idx != null and idx.size() > 0 else t * 3 + 1
				var i2: int = idx[t * 3 + 2] if idx != null and idx.size() > 0 else t * 3 + 2
				var a: Vector3 = xf * vs[i0]
				var b: Vector3 = xf * vs[i1]
				var c: Vector3 = xf * vs[i2]
				var g := (b - a).cross(c - a)
				if g.length_squared() < 1e-8: continue
				g = g.normalized()
				var vn := Vector3.ZERO
				if ns != null and ns.size() > i2:
					vn = (xf.basis * (ns[i0] + ns[i1] + ns[i2])).normalized()
				out.append([a, b, c, g, vn, double, skin])
	return out

# Godot draws the clockwise-wound side as the front; with cross = (b-a)x(c-a) the front normal is -cross. Measured per
# mesh set against the authored vertex normals (majority) so the audit never depends on the convention guess.
static func front_sign(tris: Array) -> float:
	var agree := 0
	var disagree := 0
	for t in tris:
		if t[4] == Vector3.ZERO: continue
		var d: float = t[3].dot(t[4])
		if d > 0.3: agree += 1
		elif d < -0.3: disagree += 1
	return 1.0 if agree >= disagree else -1.0

# First triangle a ray hits: [distance, index] (both sides), [INF, -1] if none.
static func ray_first(tris: Array, from: Vector3, dir: Vector3, max_d: float) -> Array:
	var best := INF
	var bi := -1
	for i in tris.size():
		var t: Array = tris[i]
		var hit = Geometry3D.ray_intersects_triangle(from, dir, t[0], t[1], t[2])
		if hit == null: continue
		var d: float = (hit - from).dot(dir)
		if d > 0.0 and d < best and d < max_d:
			best = d
			bi = i
	return [best, bi]

# Hero facade skins over their City massing: sight lines from outside must meet the skin's front face before the
# massing, the skin's walls must face out, and no skin triangle may lie on a massing triangle.
func hero_skins(only_core := false) -> void:
	var n := 0
	for b in w.dt_list:
		if not w.dt_hero_skins.has(b.slug) or w.dt_skip.has(b.slug): continue
		var at := Vector3(b.position[0], b.position[1], b.position[2])
		var c2 := Vector2(at.x, at.z)
		if only_core and not in_core(c2): continue
		var mass_scene: PackedScene = load(b.path)
		if mass_scene == null: continue
		var host: Node3D = mass_scene.instantiate()  # the near instance as _dt_add makes it: inset massing + near and persistent skins
		w._dt_hero_add(b, host)
		w._dt_hero_add(b, host, true)
		var all := tris_of(host, Transform3D(Basis(), at))
		host.free()
		var stris := all.filter(func(t): return t[6])
		var mtris := all.filter(func(t): return not t[6])
		if stris.is_empty(): continue
		var fp := PackedVector2Array()
		for q in b.footprint[0]: fp.append(Vector2(q[0], q[1]))
		n += 1
		_skin_check("+".join(w.dt_hero_skins[b.slug].map(func(h): return str(h.id))), b, fp, stris, mtris)
	stats.hero_skins = n

func _skin_check(hid: String, b: Dictionary, fp: PackedVector2Array, stris: Array, mtris: Array) -> void:
	var sgn := front_sign(stris)
	var lo := INF
	var hi := -INF
	var skin_rect := Rect2()
	var first := true
	for t in stris:
		for v: Vector3 in [t[0], t[1], t[2]]:
			lo = minf(lo, v.y); hi = maxf(hi, v.y)
			if first: skin_rect = Rect2(Vector2(v.x, v.z), Vector2.ZERO); first = false
			else: skin_rect = skin_rect.expand(Vector2(v.x, v.z))
	# 1. sight lines: from 6 m outside each footprint edge, inward, every 1.5 m along and 2 m up to the skin's height.
	var gaps := 0
	var pokes := 0
	var poke_hist := {}
	var poke_at := Vector2.ZERO
	var poke_y := 0.0
	var inverted := 0
	var probes := 0
	var gap_at := Vector2.ZERO
	var gap_y := 0.0
	var both := stris + mtris
	var ns := stris.size()
	var boxes := []
	for t in both:
		boxes.append(Rect2(Vector2(t[0].x, t[0].z), Vector2.ZERO).expand(Vector2(t[1].x, t[1].z)).expand(Vector2(t[2].x, t[2].z)).grow(0.01))
	for i in fp.size():
		var a := fp[i]
		var e := fp[(i + 1) % fp.size()]
		var L := a.distance_to(e)
		if L < 1.0: continue
		var inn := _inward(fp, a, e)
		var sweep := Rect2(a - inn * 6.0, Vector2.ZERO).expand(e - inn * 6.0).expand(a + inn * 8.0).expand(e + inn * 8.0)
		var near_k := []
		for k in both.size():
			if boxes[k].intersects(sweep): near_k.append(k)
		var s := 0.75
		while s < L - 0.5:
			var p := a + (e - a) / L * s
			var y := lo + 1.5
			while y < hi - 1.0:
				var from := Vector3(p.x - inn.x * 6.0, y, p.y - inn.y * 6.0)
				var dir := Vector3(inn.x, 0, inn.y)
				probes += 1
				# nearest skin front face, skin back face (culled: a sight line passes through it) and massing face
				var sf := INF
				var sb := INF
				var sm := INF
				for k in near_k:
					var t: Array = both[k]
					if y < minf(t[0].y, minf(t[1].y, t[2].y)) or y > maxf(t[0].y, maxf(t[1].y, t[2].y)): continue
					var hit = Geometry3D.ray_intersects_triangle(from, dir, t[0], t[1], t[2])
					if hit == null: continue
					var d: float = (hit - from).dot(dir)
					if d <= 0.0 or d > 14.0: continue
					if k >= ns: sm = minf(sm, d)
					elif (t[3] * sgn).dot(dir) > 0.0 and not t[5]: sb = minf(sb, d)
					else: sf = minf(sf, d)
				if sm < sf and sb < sm:  # through a culled (inverted / one-sided) skin face onto the massing
					gaps += 1
					gap_at = p; gap_y = y
				elif sm < sf and sf - sm < 2.0:  # the massing stands just proud of the skin
					pokes += 1
					var hb := int(clampf((sf - sm) * 10.0, 0, 19))
					poke_hist[hb] = poke_hist.get(hb, 0) + 1
					poke_at = p; poke_y = y
				y += maxf(2.0, (hi - lo) / 12.0)
			s += 1.5
	if gaps > 0:
		_finding("skin_gap", float(gaps), gap_at, [hid, b.slug], "%d of %d sight lines pass a culled (inverted) %s skin face onto the City massing" % [gaps, probes, hid], gap_y)
	if pokes > 0.02 * probes:  # a few grazing a cornice or a sill are not a building showing through
		_finding("skin_poke", float(pokes), poke_at, [hid, b.slug], "%d of %d sight lines meet the City massing standing proud (< 2 m) of the %s skin" % [pokes, probes, hid], poke_y)
	# 2. inward-facing skin walls (vertical front normals pointing into the footprint).
	var inv_area := 0.0
	var inv_at := Vector2.ZERO
	for t in stris:
		var fn: Vector3 = t[3] * sgn
		if absf(fn.y) > 0.3 or t[5]: continue  # a double-sided face shows either way
		var cc: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		var out_p := Vector2(cc.x + fn.x * 0.4, cc.z + fn.z * 0.4)
		var in_p := Vector2(cc.x - fn.x * 0.4, cc.z - fn.z * 0.4)
		if Geometry2D.is_point_in_polygon(out_p, fp) and not Geometry2D.is_point_in_polygon(in_p, fp):
			var ar: float = (t[1] - t[0]).cross(t[2] - t[0]).length() * 0.5
			inv_area += ar
			inv_at = Vector2(cc.x, cc.z)
	if inv_area > 2.0:
		inverted += 1
		_finding("skin_inverted", inv_area * 0.2, inv_at, [hid, b.slug], "%.0f m2 of %s skin wall faces into the building (culled from the street)" % [inv_area, hid])
	# 3. coplanar skin / massing triangles facing the same way (z-fight).
	var bins := {}
	for k in mtris.size():
		var t: Array = mtris[k]
		var cc: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		bins.get_or_add(Vector2i(floori(cc.x / 4.0), floori(cc.z / 4.0)), []).append(k)
	var zf := 0.0
	var zf_ex := []
	var zf_at := Vector2.ZERO
	var zf_y := 0.0
	for t in stris:
		var fn: Vector3 = t[3] * sgn
		var cc: Vector3 = (t[0] + t[1] + t[2]) / 3.0
		var key := Vector2i(floori(cc.x / 4.0), floori(cc.z / 4.0))
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for k in bins.get(key + Vector2i(dx, dz), []):
					var m: Array = mtris[k]
					if absf(absf(m[3].dot(fn)) - 1.0) > 0.002 or m[4].dot(fn) < 0.0: continue  # facing the same way as the massing's outer (vertex normal) side; a skin's inner face on the massing is hidden
					if absf((cc - m[0]).dot(m[3])) > 0.03: continue
					var lap := _tri_overlap(t, m)
					if lap > 0.05:
						zf += lap
						zf_at = Vector2(cc.x, cc.z); zf_y = cc.y
						if zf_ex.size() < 4: zf_ex.append("skin %s n %s / massing %s n %s %.2f m2" % [cc.snapped(Vector3.ONE * 0.01), fn.snapped(Vector3.ONE * 0.01), ((m[0] + m[1] + m[2]) / 3.0).snapped(Vector3.ONE * 0.01), m[3].snapped(Vector3.ONE * 0.01), lap])
	if zf > 2.0:
		_finding("skin_zfight", zf, zf_at, [hid, b.slug], "%.1f m2 of the %s skin lies on its massing (z-fight)" % [zf, hid], zf_y)
	var roof := 0.0
	for t in stris:
		if absf(t[3].y) > 0.7: roof += (t[1] - t[0]).cross(t[2] - t[0]).length() * 0.5
	stats["skin_" + hid] = {"roof_m2": snappedf(roof, 1.0), "footprint_m2": snappedf(area(fp), 1.0), "probes": probes, "gaps": gaps, "pokes": pokes, "poke_depth_dm": poke_hist, "inward_m2": snappedf(inv_area, 0.1), "coplanar_m2": snappedf(zf, 0.1), "coplanar_examples": zf_ex, "skin_h": snappedf(hi - lo, 0.1)}

# Area (m2) two coplanar triangles share, measured in their plane.
static func _tri_overlap(t: Array, m: Array) -> float:
	var n: Vector3 = m[3]
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := n.cross(u)
	var p1 := PackedVector2Array()
	var p2 := PackedVector2Array()
	for q: Vector3 in [t[0], t[1], t[2]]: p1.append(Vector2(q.dot(u), q.dot(v)))
	for q: Vector3 in [m[0], m[1], m[2]]: p2.append(Vector2(q.dot(u), q.dot(v)))
	var s := 0.0
	for part in Geometry2D.intersect_polygons(p1, p2): s += area(part)
	return s

# Ground layers of the built tiles: at sample points on a 1 m grid (offset off the grid lines, so shared triangle edges
# are not double counted) every upward triangle covering the point is listed with its layer: the street kind (the
# "streets" mesh carries it in the vertex colour alpha, world_builder STREET_KINDS) or the node's name. Two layers
# within 1.2 cm z-fight; so do two triangles of one kind (overlapping duplicate ribbons, different UVs: the brick
# pattern flickers). A layer under the terrain is clipped by it.
func ground(keys: Array, keep_pt: Callable) -> void:
	var cells := {}   # Vector2i (1 m) -> [[y, layer, node id], ...]
	var n_tris := 0
	var kinds: Array = w.STREET_KINDS
	for k: Vector2i in keys:
		var tile: Node3D = w.tiles.get(k)
		if tile == null: continue
		for node in tile.get_children():
			if not node is MeshInstance3D or node.mesh == null or not node.visible: continue
			var nm := str(node.name)
			var kind: String = w.kind_of(nm)
			if kind == "buildings" or kind == "water": continue
			var xf: Transform3D = (node as Node3D).transform
			for si in node.mesh.get_surface_count():
				var arr: Array = node.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var cs = arr[Mesh.ARRAY_COLOR]
				var idx = arr[Mesh.ARRAY_INDEX]
				var indexed: bool = idx != null and idx.size() > 0
				var nt: int = (idx.size() if indexed else vs.size()) / 3
				for t in nt:
					var i0: int = idx[t * 3] if indexed else t * 3
					var i1: int = idx[t * 3 + 1] if indexed else t * 3 + 1
					var i2: int = idx[t * 3 + 2] if indexed else t * 3 + 2
					var a: Vector3 = xf * vs[i0]
					var b: Vector3 = xf * vs[i1]
					var c: Vector3 = xf * vs[i2]
					var g := (b - a).cross(c - a)
					if g.length_squared() < 1e-6 or absf(g.normalized().y) < 0.7: continue
					var layer := nm
					if kind == "streets" and cs != null and cs.size() > i0:
						var ki := int(round(cs[i0].a * 255.0))
						layer = kinds[ki] if ki >= 0 and ki < kinds.size() else "streets?%d" % ki
					n_tris += 1
					var tri := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
					var x := floorf(minf(a.x, minf(b.x, c.x))) + 0.37
					var x1 := maxf(a.x, maxf(b.x, c.x))
					if x1 - x > 64.0: continue
					while x <= x1:
						var z := floorf(minf(a.z, minf(b.z, c.z))) + 0.61
						var z1 := maxf(a.z, maxf(b.z, c.z))
						while z <= z1:
							var p := Vector2(x, z)
							if Geometry2D.is_point_in_polygon(p, tri) and keep_pt.call(p):
								cells.get_or_add(Vector2i(floori(x), floori(z)), []).append([_plane_y(a, b, c, p), layer, node.get_instance_id(), si, tri])
							z += 1.0
						x += 1.0
	stats.ground_tris = n_tris
	stats.ground_cells = cells.size()
	var pairs_z := {}   # "layerA|layerB" -> [count, at, y]
	var under := {}     # layer -> [count, at, depth]
	for cell: Vector2i in cells:
		var l: Array = cells[cell]
		var ty: float = w.terrain.height(float(cell.x) + 0.37, float(cell.y) + 0.61)
		for i in l.size():
			if l[i][0] < ty - 0.005:
				var u: Array = under.get_or_add(l[i][1], [0, Vector2(cell), 0.0])
				u[0] += 1
				if ty - l[i][0] > u[2]: u[1] = Vector2(cell); u[2] = ty - l[i][0]
			for j in range(i + 1, l.size()):
				if absf(l[i][0] - l[j][0]) >= 0.012: continue
				var ka: String = l[i][1]
				var kb: String = l[j][1]
				if ka == kb and not _ground_triangles_overlap(l[i][4],l[j][4]): continue
				var key := (ka + "|" + kb) if ka < kb else (kb + "|" + ka)
				var e: Array = pairs_z.get_or_add(key, [0, Vector2(cell), l[i][0], {}])
				e[0] += 1
				var bucket := Vector2i(floori(cell.x / 16.0), floori(cell.y / 16.0))
				e[3][bucket] = e[3].get(bucket, 0) + 1
	for key in pairs_z:
		var e: Array = pairs_z[key]
		var ab: PackedStringArray = key.split("|")
		var spots: Array = e[3].keys()
		spots.sort_custom(func(a, b): return e[3][a] > e[3][b])
		var where := ", ".join(spots.slice(0, 6).map(func(b): return "(%d, %d) %d m2" % [b.x * 16 + 8, b.y * 16 + 8, e[3][b]]))
		var top: Vector2 = Vector2(spots[0]) * 16.0 + Vector2(8, 8) if not spots.is_empty() else e[1]
		_finding("ground_zfight" if ab[0] != ab[1] else "ground_duplicate", float(e[0]), top, Array(ab),
			"%d m2 where %s lie within 1.2 cm; worst 16 m cells: %s" % [e[0], (ab[0] + " and " + ab[1]) if ab[0] != ab[1] else ("two " + ab[0] + " layers"), where], e[2])
	for name in under:
		var u: Array = under[name]
		if u[0] >= 2:
			_finding("ground_under", float(u[0]) * 0.5, u[1], [name], "%d m2 of %s under the terrain (max %.2f m)" % [u[0], name, u[2]])

# Point-in-polygon includes boundary tolerance. Adjacent draped triangles can
# both contain a sample on their shared edge without duplicating any surface.
static func _ground_triangles_overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for intersection: PackedVector2Array in Geometry2D.intersect_polygons(a,b):
		if area(intersection) > 0.00000001: return true
	return false

static func _plane_y(a: Vector3, b: Vector3, c: Vector3, p: Vector2) -> float:
	var n := (b - a).cross(c - a)
	if absf(n.y) < 1e-6: return a.y
	return a.y - (n.x * (p.x - a.x) + n.z * (p.y - a.z)) / n.y

# Colliders: a horizontal ray at 1.2 m above a volume's base, from 3 m outside its longest edge to its middle, must hit
# a collider (the physics space must hold the colliders round the volumes: callers stream them first).
func colliders(space: PhysicsDirectSpaceState3D, keep: Callable) -> void:
	var n := 0
	var miss := 0
	for v in vols:
		if v.src in ["landmark", "authored"] or not keep.call(v): continue
		var poly: PackedVector2Array = v.poly
		var best := -1
		var bl := 0.0
		for i in poly.size():
			var L := poly[i].distance_to(poly[(i + 1) % poly.size()])
			if L > bl: bl = L; best = i
		if best < 0 or bl < 2.0: continue
		var a := poly[best]
		var b := poly[(best + 1) % poly.size()]
		var inn := _inward(poly, a, b)
		var m := (a + b) * 0.5
		var target := m + inn * 1.5
		if not Geometry2D.is_point_in_polygon(target, poly): continue
		var y: float = maxf(float(v.y0), w.terrain.height(m.x, m.y)) + 1.2
		var from := Vector3(m.x - inn.x * 3.0, y, m.y - inn.y * 3.0)
		if v.src == "city":  # its collider is the near tile's -colonly hull: only probed where that tile is shown near
			var tk: PackedStringArray = str(v.id).get_slice("@t", 1).split(",")
			if str(w.dt_shown.get(Vector2i(int(tk[0]), int(tk[1])), [""])[0]) != "near":
				stats.collider_unprobed = stats.get("collider_unprobed", 0) + 1
				continue
		var q := PhysicsRayQueryParameters3D.create(from, Vector3(target.x, y, target.y))
		q.hit_back_faces = true
		n += 1
		if space.intersect_ray(q).is_empty():
			miss += 1
			_finding("no_collider", 4.0, m, [v.id], "%s: no collider between 3 m outside its %.0f m wall and 1.5 m inside" % [v.src, bl], y)
	stats.collider_probes = n
	stats.collider_misses = miss

func ranked() -> Array:
	var out := findings.duplicate()
	out.sort_custom(func(a, b): return a.sev > b.sev)
	return out

func counts() -> Dictionary:
	var c := {}
	for f in findings:
		var k: String = f.kind + (" (core)" if f.core else "")
		c[k] = c.get(k, 0) + 1
	return c
