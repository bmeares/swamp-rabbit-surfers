# Builds the tiled world headlessly and asserts every layer produced geometry; reports tile/node counts,
# collider streaming around a rider at the Liberty Bridge, and triangles within draw range of the bridge.
# Run: godot --headless --path game -s ../tools/check_world.gd
extends SceneTree

# Mesh.get_faces() caches a TriangleMesh + BVH in every mesh it is called on (hundreds of MB over the world), so the
# check counts index lengths (_nfaces) and expands the surface arrays itself (_faces): the same triangles.
func tris(g: GeometryInstance3D) -> int:
	if g is MultiMeshInstance3D:
		return _nf(g.multimesh.mesh) / 3 * g.multimesh.instance_count
	return _nf(g.mesh) / 3 if g is MeshInstance3D and g.mesh else 0

func _nf(mesh: Mesh) -> int:
	if not mesh is ArrayMesh:
		return mesh.get_faces().size()  # primitive meshes: tiny
	var n := 0
	for i in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var ix: int = mesh.surface_get_array_index_len(i)
		n += ix if ix > 0 else int(mesh.surface_get_array_len(i))
	return n

func _faces(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var a := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix = a[Mesh.ARRAY_INDEX]
		if ix is PackedInt32Array and not ix.is_empty():
			for j in ix:
				out.append(v[j])
		else:
			out.append_array(v)
	return out

# The triangles of one street kind in a tile's merged "streets" mesh (world_builder._st: the kind's index in the vertex
# colour's alpha), as a flat corner list like _faces.
func _faces_kind(mesh: Mesh, kid: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] else PackedColorArray()
		var ix = a[Mesh.ARRAY_INDEX]
		var order: PackedInt32Array = ix if ix is PackedInt32Array and not ix.is_empty() else PackedInt32Array(range(v.size()))
		for t in range(0, order.size(), 3):
			if c.size() > order[t] and roundi(c[order[t]].a * 255.0) == kid:
				out.append_array([v[order[t]], v[order[t + 1]], v[order[t + 2]]])
	return out

# Headless (dummy renderer) MultiMesh AABBs and transforms read back empty; the builder tags each with its center.
func center(g: GeometryInstance3D) -> Vector3:
	if g is MultiMeshInstance3D:  # b36: far_field / north_vista / zoo / airport / falls_district MultiMeshes carry no tag: their node origin
		return g.get_meta("center") if g.has_meta("center") else g.global_position
	return g.global_transform * g.get_aabb().get_center()

var lod_cache := {}

# [[edge_length, tris], ...] for LOD0 (full) and every importer LOD of the glb's visual mesh.
func lods(path: String) -> Array:
	if lod_cache.has(path):
		return lod_cache[path]
	# b93: a limbed tree id (Canopy, b41) has a virtual foliage path; load what the world loads for it
	var src: Node3D = load(path if ResourceLoader.exists(path) else preload("res://world/canopy.gd").src(path)).instantiate()
	var mi: MeshInstance3D = null
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if not m.name.begins_with("trunk") and (mi == null or _nf(m.mesh) > _nf(mi.mesh)):
			mi = m
	var d := RenderingServer.mesh_get_surface(mi.mesh.get_rid(), 0)
	var ib := 2 if int(d.vertex_count) <= 65535 else 4
	var out := [[0.0, int(d.index_count) / 3]]
	for l in d.get("lods", []):
		out.append([l.edge_length, l.index_data.size() / ib / 3])
	src.free()
	lod_cache[path] = out
	return out

# Godot's rule (mesh_storage mesh_surface_get_lod): walk the LODs while an LOD's edge_length projects to
# <= threshold pixels; projected px = edge * scale * width_px / (distance * 2 tan(hfov / 2)).
func lod_tris(tab: Array, dist: float, scale: float, thr_px: float, width_px: float) -> int:
	var tris: int = tab[0][1]
	var k := width_px / (maxf(dist, 0.5) * 2.0 * tan(deg_to_rad(106.0) / 2.0))  # 75 deg vertical fov at 16:9
	for i in range(1, tab.size()):
		if tab[i][0] * scale * k > thr_px:
			break
		tris = tab[i][1]
	return tris

# Foliage triangles drawn from `cam` for a quality tier: per instance (distance to each tree) and the way
# Godot actually does it for MultiMesh (one LOD per cell, from the nearest point of the cell's box).
func foliage_estimate(w: Node3D, cam: Vector3, t: Dictionary, thr_px: float, width_px: float, step: int) -> Array:
	var per_inst := 0
	var cards := 0
	var cells := {}
	var heights := {}
	var sets := [[w.nature, t]]  # + the canopy forest (world_builder FOREST_TIERS)
	if w.has_method("forest_data"):  # the lazy forest: generate the trees in draw range (impostors end at 730 m)
		sets.append([w.forest_data(Vector2(cam.x, cam.z), 800.0), t.merged(w.FOREST_TIERS.High if t.full >= 60.0 else w.FOREST_TIERS.Low, true)])
	for st in sets:
		var src: Dictionary = st[0]
		var tt: Dictionary = st[1]
		for id in src:
			var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
			var tree := age in ["young", "medium", "mature"]
			var ts: Array = src[id]
			for i in range(0, ts.size(), step):
				var o: Vector3 = ts[i].origin
				var d := cam.distance_to(o)
				var path: String = w.FOLIAGE % id
				var scale := 1.0
				var card := false
				if not tree:
					if d > tt.ground + tt.gmargin: continue
				elif d > tt.fade + tt.margin: continue
				elif d >= tt.young: card = true
				elif d >= tt.full and w._has(w.FOLIAGE % (id + "_lod1")):
					path = w.FOLIAGE % (id + "_lod1")
				elif age != "young" and d >= tt.full:
					var yp: String = w.FOLIAGE % (id.trim_suffix(age) + "young")
					if not heights.has(id): heights[id] = w._height(path) / w._height(yp)
					path = yp
					scale = heights[id]
				if card:
					per_inst += 2 if (w._imp_height(id) > 0.0 if w.has_method("_imp_height") else w.foliage_mats.has("impostor:" + id)) else 4
					cards += 1
					var ck := ["card", 1.0, Vector2i((Vector2(o.x, o.z) / w.CELLS.trees).floor())]
					var cc: Array = cells.get_or_add(ck, [INF, 0])
					cc[1] += 1
					continue
				var tab := lods(path)
				per_inst += lod_tris(tab, d, scale, thr_px, width_px)
				var key := [path, scale, Vector2i((Vector2(o.x, o.z) / w.CELLS["trees" if tree else "grass"]).floor())]
				var c: Array = cells.get_or_add(key, [INF, 0])
				c[0] = minf(c[0], Vector2(o.x - cam.x, o.z - cam.z).length())  # ~ nearest point of the cell box
				c[1] += 1
	var per_cell := 0
	var card_tris := 2 if w.foliage_mats.keys().any(func(k): return k.begins_with("impostor:")) else 4
	for key in cells:
		per_cell += (card_tris if key[0] == "card" else lod_tris(lods(key[0]), cells[key][0], key[1], thr_px, width_px)) * cells[key][1]
	return [per_inst, per_cell, cards]

# A point at the height of an authored path, within 2 cm of that path's outline (world_builder.gd _seam_y).
func _on_path_edge(w: Node3D, v: Vector3) -> bool:
	var q := Vector2(v.x, v.z)
	for idx: int in w._bench_grid.get(Vector2i((q / w.BENCH_CELL).floor()), PackedInt32Array()):
		var b: Array = w._bench_segs[idx]
		if b.size() < 7: continue
		var ab: Vector2 = b[1] - b[0]
		var y := lerpf(b[2], b[3], clampf((q - b[0]).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0))
		if absf(v.y - y) > 0.03: continue
		for i in b[6].size():
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, b[6][i], b[6][(i + 1) % b[6].size()])) < 0.03: return true
	return false

# Ribbon / box vertices of one kind (first 40 meshes) against terrain.height() + the kind's offset; 1 if bad.
func _on_terrain(w: Node3D, geo: Array, k: String) -> int:
	var worst := 0.0
	var n := 0
	for g in geo.filter(func(g): return is_instance_valid(g) and g is MeshInstance3D and w.kind_of(g.name) == k and g.get_parent().name.begins_with("tile_")).slice(0, 40):
		var f: PackedVector3Array = _faces(g.mesh)
		for v in f:
			var d: float = v.y - (w.terrain.height(v.x, v.z) if k == "buildings" else w.surface_y(Vector2(v.x, v.z), k == "trail"))  # Springer embankment
			if k == "buildings":
				worst = maxf(worst, 0.0 if d > 0.5 else maxf(0.0, d + 0.3))  # base verts: d in [-0.3 - slope, 0]
			elif k == "streets":  # b36: carriageways sit at Y.roads, pedestrian ribbons at Y.roads - PED_RIBBON_DROP,
				# join fans 4 mm lower, and trail crossings ramp up to Y.trail + 2 cm
				worst = maxf(worst, maxf(w.Y.roads - w.PED_RIBBON_DROP - 0.005 - d, d - (w.Y.trail + 0.02)))
			elif k == "trail":  # the ribbon, a trail junction patch 2 cm over it, or (b36) its ramp down to a road crossing at Y.roads
				var off := maxf(w.Y.roads - 0.005 - d, d - (w.Y.trail + 0.02))
				# The step-free park entries meet the low concrete paths.
				# Check that profile directly, including the 4 mm join fans.
				var at := Vector2(v.x, v.z)
				if d < w.Y.roads - .005 and w.SURVIVORS.near_entry(at):
					var ramp: float = w.SURVIVORS.entry_lift(at, w.Y.trail)
					off = minf(absf(d - ramp), absf(d - (ramp - .004)))
				# At the five Falls Park trail-to-walk joins, the ribbon eases smoothly over 3 m
				# onto the authored concrete paving instead of stepping off a 20 cm cliff.
				if off > 0.01 and w.falls != null and w.FALLS_APPROACH.has_point(at) and w._falls_join_distance(at) < w.FALLS_RUNOUT:
					var jy: float = w._falls_trail_join_y(at, w.surface_y(at, true) + w.Y.trail)
					off = minf(absf(v.y - jy), absf(v.y - (jy - .004)))
				# where it ends at an authored path (2.68.0) its last points lie on that path, never more than the lip away
				if off > 0.01 and off < w.SEAM_LIP + 0.1 and _on_path_edge(w, v): off = 0.0
				worst = maxf(worst, off)
			else:
				worst = maxf(worst, absf(d - w.Y[k.split("_")[0]]))
			n += 1
	print("%-17s %d verts on terrain, worst offset error %.3f m" % [k, n, worst])
	return int(n == 0 or worst > (0.31 if k == "buildings" else 0.01))

# Memory (docs/CHECKPOINT-memory.md): static peak (Godot's allocator) and resident peak (VmHWM, Linux) after the
# build, within the tier's budget. 1 if over.
const MEM_BUDGET = {"High": {"static": 2500, "rss": 3000}, "Low": {"static": 900, "rss": 1120}}  # MB (Low tightened in the perf round: 1188 -> ~950 resident)
# b36: Low raised 800/1000 -> 900/1120 for content added b2x-b35 (falls_district, zoo, north vista, far field, heroes):
# measured 2026-10-05 static peak 845 / resident 1060 MB (stages: landmarks +152 static, stream +122); b35 saw 933 / 1152
func _memory(w: Node3D, tier: String) -> int:
	var sp := int(OS.get_static_memory_peak_usage() / 1000000)
	var hwm: int = w.rss_mb("VmHWM")
	var b: Dictionary = MEM_BUDGET[tier]
	print("memory (%s tier): static peak %d MB (budget %d), resident peak %s (budget %d MB); tiles built %d, glbs loaded %d of %d; stages [static, resident] MB %s" % [
		tier, sp, b.static, "%d MB" % hwm if hwm >= 0 else "n/a", b.rss, w.stats.get("tiles_built", 0), w.stats.get("glbs_loaded", 0), w._glbs.size(), w.stats.get("mem")])
	return int(sp > b.static or hwm > b.rss)

func _open(t3d, at: Vector3) -> bool:   # is the land cut out there? Its cells are missing, or lie far down for the physics (terrain.gd SUNK_Y)
	if t3d == null: return false
	var y: float = t3d.data.get_height(at)
	return t3d.data.get_control_hole(at) or is_nan(y) or y < -60.0

func _on_deck(w: Node3D) -> Vector3:   # a rider's eyes in the middle of the Liberty Bridge
	return w.landmarks.liberty_bridge.global_transform * w.LIBERTY.at((w.LIBERTY.EAST + w.LIBERTY.WEST) / 2.0, 0.0, 1.7)

# The mobile tier (-- --mobile): the Low / mobile build at the bridge within its memory budget, the scene around the
# title vista there (tiles, the bridge + falls glbs, the foliage budget); every other assertion runs on High.
func _mobile(w: Node3D) -> int:
	var bad := _memory(w, "Low")
	var lb: Node3D = w.landmarks.liberty_bridge
	var fp: Node3D = w.landmarks.falls_park
	var e := foliage_estimate(w, _on_deck(w), w.TIERS.Low, 8.0, 1280.0, 1)
	var geo: Array = w.find_children("*", "GeometryInstance3D", true, false)
	var kinds := {}
	for g in geo.filter(func(x): return is_instance_valid(x)):
		if g.get_parent().name.begins_with("tile_"):
			kinds[w.kind_of(g.name)] = true
	var want := ["buildings", "streets", "trail", "river"]
	print("mobile: quality %s, tiles %d, glb bridge=%s falls=%s, tile kinds present %s, foliage tris from the deck %.2fM (budget 1.5M), half-size textures %d" % [
		w.stats.quality, w.tiles.size(), lb.get_child_count() > 0 and not lb.get_child(0) is MeshInstance3D, fp.get_child_count() > 0, want.filter(func(k): return kinds.has(k)), e[1] / 1e6, w._half.size()])
	bad += int(w.density != 0.5 or w.tiles.is_empty() or lb.get_child_count() == 0 or fp.get_child_count() == 0 or want.any(func(k): return not kinds.has(k)) or e[1] > 1.5e6 or w._half.is_empty())
	_trace(bad, 189)
	return bad

func _alike(w: Node3D) -> int:  # murals within 6 m of each other sharing a cell
	var ts: Array = w.props.get("mural_panel", [])
	var cs: Array = w.sel_cells.get("mural_panel", [])
	var n := 0
	for i in ts.size():
		for j in range(i + 1, mini(i + 12, ts.size())):
			if ts[i].origin.distance_to(ts[j].origin) < 6.0 and cs[i] == cs[j]:
				n += 1
	return n

# Headless frame-time proxy (perf round, docs/CHECKPOINT-perf.md; the GPU gate is tools/check_perf.sh on the Mac): a
# rider rides 8 m/s along S Main St through downtown and out along the trail for 900 frames with the Crowd autoload
# active (a stand-in main as in check_crowd.gd), the world streaming round the camera; per frame the script time of
# every node's _process + _physics_process (marker nodes at the lowest / highest priority). Want mean < 4 ms.
class ProxyMain extends Node3D:
	var wj := {}
	var lm := {}
	var econ := {1: {"bucks": 500}}
	var save := {}
	var msg := ""
	var env = null
	var content = null
	var dedicated := false
	var detail_radius_m := 150.0  # b36: crowd.gd reads main.detail_radius_m (main.gd's eased fine-detail radius)
	var terrain: Node3D
	var p: Node3D
	func me(): return p
	func ground(xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> Vector3: return Vector3(xz.x, terrain.height(xz.x, xz.y), xz.y)
	func anchor(_id: String, _n: String, fb: Vector3) -> Vector3: return fb
	@rpc("any_peer", "call_local", "reliable")
	func set_save(s: Dictionary, text: String):
		save = s
		msg = text

class ProxyMark extends Node:
	var tag := ""
	var sink: Dictionary
	func _process(_d): sink[tag] = Time.get_ticks_usec()
	func _physics_process(_d):
		sink[tag + "_p"] = Time.get_ticks_usec()
		if tag == "b":
			sink["phys"] = sink.get("phys", 0) + sink["b_p"] - sink.get("a_p", sink["b_p"])

func _frame_proxy(w: Node3D) -> int:
	var crowd: Node = root.get_node_or_null("Crowd")
	if crowd == null:
		print("frame proxy: no Crowd autoload")
		return 1
	for c in root.get_children():  # the other autoloads poll main; the stand-in lacks their members (check_crowd.gd)
		if c != crowd and c != w and c.name != "Audio" and not c is ProxyMain:
			c.process_mode = Node.PROCESS_MODE_DISABLED
	var m := ProxyMain.new()
	m.name = "Main"
	m.wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		m.lm[l.id] = Vector3(l.x, 0, l.z)
	m.terrain = w.terrain
	var pl: Node3D = load("res://player/player.gd").new()
	pl.name = "1"
	pl.parked = true
	m.p = pl
	m.add_child(pl)
	var cam := Camera3D.new()
	m.add_child(cam)
	root.add_child(m)
	cam.make_current()
	var mk := {}
	for tg in ["a", "b"]:
		var n := ProxyMark.new()
		n.tag = tg
		n.sink = mk
		n.process_priority = -1000000 if tg == "a" else 1000000
		n.process_physics_priority = -1000000 if tg == "a" else 1000000
		root.add_child(n)
	crowd.fixed = {"hour": 17.5, "day": 5, "season": "fall"}
	var route := PackedVector2Array([Vector2(371, -861), Vector2(140, -494), Vector2(-10, -60), Vector2(-600, -300), Vector2(-1100, -560)])  # Hyatt, Main St, Falls Park, the trail west to Unity Park
	var at := func(s: float) -> Vector2:
		for i in route.size() - 1:
			var L := route[i].distance_to(route[i + 1])
			if s <= L:
				return route[i].lerp(route[i + 1], s / L)
			s -= L
		return route[-1]
	var s := 0.0
	var xz: Vector2 = at.call(0.0)
	pl.global_position = m.ground(xz) + Vector3.UP * 0.2
	w.stream([xz], -1)  # arrive: the tiles round the start built, as after a fast travel
	# A fast headless loop can advance 600 frames before the boot worker
	# installs the sidewalk, trail and bike indices. Use the game's gate.
	await crowd.ensure_ready(m)
	for i in 30: await physics_frame
	if crowd.player != pl:
		push_error("The crowd has no player for the frame test")
		return 1
	crowd.census(true)
	for i in 180:  # the crowd's pool warms up (its glbs instantiate 2 a frame)
		await process_frame
	w.slow_steps.clear()
	crowd.stats.erase("sect_us")
	var ts := []
	for i in 1800:
		s += 8.0 / 60.0
		xz = at.call(s)
		var g: Vector3 = m.ground(xz)
		pl.global_position = g + Vector3.UP * 0.2
		cam.global_position = g + Vector3.UP * 1.7
		cam.look_at(m.ground(at.call(s + 20.0)) + Vector3.UP * 1.5, Vector3.UP)
		mk["phys"] = 0
		await process_frame
		ts.append((maxi(0, mk.get("b", 0) - mk.get("a", 0)) + mk.get("phys", 0)) / 1000.0)
	var srt := ts.duplicate()
	srt.sort()
	var mean: float = ts.reduce(func(x, v): return x + v, 0.0) / ts.size()
	var cl: Vector2 = crowd.logic_ms()
	w.slow_steps.sort_custom(func(a, b): return a[0] > b[0])
	print("frame proxy (headless, this box): %d frames riding 8 m/s Main St -> Falls Park -> the trail, crowd %d agents + %d cars, tiles built %d: script time mean %.2f ms, p95 %.2f ms, max %.2f ms (want mean < 4 ms); crowd logic %.2f ms avg %.2f max, glb visuals %d built %.0f ms; slowest world steps %s" % [
		ts.size(), crowd.agents.size(), crowd.traffic.cars.size(), w.stats.get("tiles_built", 0), mean, srt[int(srt.size() * 0.95)], srt[-1],
		cl.x, cl.y, crowd.stats.built, crowd.stats.inst_us / 1000.0, w.slow_steps.slice(0, 6).map(func(e): return "%s %.1f" % [e[1], e[0] / 1000.0])])
	var sc: Dictionary = crowd.stats.get("sect_us", {})
	print("frame proxy: crowd per physics frame (ms) %s" % [sc.keys().filter(func(k): return k != "frames").map(func(k): return "%s %.2f" % [k, sc[k] / 1000.0 / maxf(1, sc.get("frames", 1))])])
	return int(mean >= 4.0 or crowd.agents.is_empty())

func _v(q) -> Vector2:
	return Vector2(q[0], q[1])

func _porch_test(w: Node3D) -> int:
	if w.house_porch.is_empty():
		return 0
	w.apply_night(1.0, w.house_porch[0] + Vector3.UP)
	var n: int = w.lit_porches
	w.apply_night(0.0, w.house_porch[0])
	return n

# Ribbon joins (docs/CHECKPOINT-roads.md). In the built tiles: (1) every triangle of the street / trail / sidewalk
# meshes faces up and none is degenerate; (2) at sampled bends (> 20 deg) of each kind, points 0.85 of the half width
# out on both sides of the vertex, and 0.5 m into each segment beside it, are covered by that kind's triangles (bends of
# 8 deg or more whose segments' tiles are built; at least 60 over the kinds);
# (3) at sampled junctions (three or more street arms meet), points 1.5 m out along every arm, on its centre line
# and 0.85 half widths to either side, are covered by street or junction-patch triangles. 1 if anything is missing.
const JOIN_KINDS = ["roads_residential", "roads_tertiary", "roads_secondary", "roads_primary", "main_st", "trail", "sidewalk"]
var _tri_cache := {}  # [mesh instance id, street kind index or -1] -> [AABB, Dictionary 4 m cell -> PackedVector2Array triangle corners (xz)]

func _tri_grid(g: MeshInstance3D, kid := -1) -> Array:
	var id := [g.get_instance_id(), kid]
	if _tri_cache.has(id):
		return _tri_cache[id]
	var f := _faces(g.mesh) if kid < 0 else _faces_kind(g.mesh, kid)
	var cells := {}
	for i in range(0, f.size(), 3):
		var a := Vector2(f[i].x, f[i].z)
		var b := Vector2(f[i + 1].x, f[i + 1].z)
		var c := Vector2(f[i + 2].x, f[i + 2].z)
		var lo := (Vector2(minf(a.x, minf(b.x, c.x)), minf(a.y, minf(b.y, c.y))) / 4.0).floor()
		var hi := (Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.y, maxf(b.y, c.y))) / 4.0).floor()
		for x in range(int(lo.x), int(hi.x) + 1):
			for y in range(int(lo.y), int(hi.y) + 1):
				var t: PackedVector2Array = cells.get_or_add(Vector2i(x, y), PackedVector2Array())
				t.append_array([a, b, c])
	_tri_cache[id] = [g.get_aabb().grow(0.5), cells]
	return _tri_cache[id]

func _covered(q: Vector2, meshes: Array) -> bool:  # meshes: [MeshInstance3D, street kind index or -1]
	for gk in meshes:
		var e := _tri_grid(gk[0], gk[1])
		var bb: AABB = e[0]
		if q.x < bb.position.x or q.x > bb.end.x or q.y < bb.position.z or q.y > bb.end.z:
			continue
		var t: PackedVector2Array = e[1].get(Vector2i((q / 4.0).floor()), PackedVector2Array())
		for i in range(0, t.size(), 3):
			if Geometry2D.point_is_inside_triangle(q, t[i], t[i + 1], t[i + 2]):
				return true
	return false

func _joins(w: Node3D, geo: Array) -> int:
	var by_kind := {}  # kind -> [[MeshInstance3D, street kind index or -1]] (built tiles; street kinds share "streets" meshes)
	var ups := 0
	var down := 0
	var degen := 0
	var checked := 0
	for g in geo.filter(func(x): return is_instance_valid(x)):
		if not g is MeshInstance3D or not g.get_parent().name.begins_with("tile_"):
			continue
		var k: String = w.kind_of(g.name)
		if k in ["streets", "trail", "shoulder", "trailmark"]:
			if k == "streets":
				for sk in w.STREET_KINDS:
					by_kind.get_or_add(sk, []).append([g, w.STREET_KINDS.find(sk)])
			else:
				by_kind.get_or_add(k, []).append([g, -1])
			if checked < 120:  # winding + degenerate triangles on a sample of meshes
				checked += 1
				var f := _faces(g.mesh)
				for i in range(0, f.size(), 3):
					var cr := Vector2(f[i + 1].x - f[i].x, f[i + 1].z - f[i].z).cross(Vector2(f[i + 2].x - f[i].x, f[i + 2].z - f[i].z))
					if absf(cr) < 1e-5:
						degen += 1
					elif cr > 0.0:
						ups += 1
					else:
						down += 1
	var bends := {}
	var miss := []
	var built := func(p: Vector2) -> bool: return w._built.has(w._tkey(p))
	for P in w._passes:
		var kind: String = P[0]
		if kind not in JOIN_KINDS or not P[2] is PackedFloat32Array:
			continue
		var meshes: Array = by_kind.get(kind, [])
		if kind.begins_with("roads_") or kind == "main_st":
			meshes = meshes + by_kind.get("junction", [])  # b48: carriageways inside _jhulls are replaced by junction patches
		var n := 0
		for li in P[1].size():
			var line: PackedVector2Array = P[1][li]
			var hw: float = P[2][li] * 0.5
			for i in range(1, line.size() - 1):
				if n >= 40:
					break
				var p := line[i]
				var d0 := (p - line[i - 1]).normalized()
				var d1 := (line[i + 1] - p).normalized()
				if d0.dot(d1) > 0.99 or p.distance_to(line[i - 1]) < 1.0 or p.distance_to(line[i + 1]) < 1.0 or not built.call(p) \
						or not built.call((p + line[i - 1]) / 2) or not built.call((p + line[i + 1]) / 2) \
						or w._in_falls(p) or w._on_bridge(p, 6.0) >= 0 or w.in_tunnel(p) or (kind in w.CUT and w._cut(kind, p, hw + 1.0)):
					continue
				if kind == "trail" and w.trail_bridges.any(func(tb): return p.distance_to(tb[4]) - tb[1] / 2.0 < 5.0):
					continue  # b36/b41: a bend at a trail bridge's abutment / Unity approach deck carries the trail there
				n += 1
				var bis := (d1 - d0).normalized() if (d1 - d0).length() > 0.01 else d0.orthogonal()
				for q in [p + bis * 0.85 * hw + d1 * 0.03, p - bis * 0.85 * hw + d1 * 0.03, p - d0 * 0.5 + d0.orthogonal() * 0.85 * hw, p - d0 * 0.5 - d0.orthogonal() * 0.85 * hw,
						p + d1 * 0.5 + d1.orthogonal() * 0.85 * hw, p + d1 * 0.5 - d1.orthogonal() * 0.85 * hw]:
					if not _covered(q, meshes):
						miss.append("%s bend at (%.1f, %.1f) [vertex (%.1f, %.1f), hw %.2f, turn %.0f deg, nearest trail bridge %.0f m]" % [kind, q.x, q.y, p.x, p.y, hw, rad_to_deg(d0.angle_to(d1)),
							w.trail_bridges.map(func(tb): return p.distance_to(tb[4]) - tb[1] / 2.0).min() if w.trail_bridges else INF])
		bends[kind] = n
	# junctions: vertices shared by three or more street arms
	var inc := {}
	var street := []
	for P in w._passes:
		if (P[0].begins_with("roads_") or P[0] == "main_st") and P[2] is PackedFloat32Array:
			street.append_array(by_kind.get(P[0], []))
			for li in P[1].size():
				var line: PackedVector2Array = P[1][li]
				for i in line.size():
					inc.get_or_add(Vector2i((line[i] * 10.0).round()), []).append([line, i, P[2][li] * 0.5])
	street.append_array(by_kind.get("junction", []))
	var nj := 0
	for key in inc:
		if nj >= 60:
			break
		var hs: Array = inc[key]
		var arms := []
		for h in hs:
			for stp in [-1, 1]:
				var j: int = h[1] + stp
				if j >= 0 and j < h[0].size() and h[0][h[1]].distance_to(h[0][j]) > 2.0:
					arms.append([(h[0][j] - h[0][h[1]]).normalized(), h[2], (h[0][j] + h[0][h[1]]) / 2])
		var p: Vector2 = hs[0][0][hs[0][1]]
		if arms.size() < 3 or not built.call(p) or w._in_falls(p) or w._berm_rect.has_point(p) or arms.any(func(a): return not built.call(a[2])):
			continue
		nj += 1
		for a in arms:
			for s in [0.0, 0.85, -0.85]:
				var q: Vector2 = p + a[0] * 1.5 + a[0].orthogonal() * a[1] * s
				if not _covered(q, street):
					miss.append("junction at (%.1f, %.1f) arm %s" % [p.x, p.y, a[0].snappedf(0.01)])
	print("ribbon joins: %d triangles up, %d down, %d degenerate (%d meshes); bends sampled %s, junctions %d; uncovered %d %s" % [
		ups, down, degen, checked, bends, nj, miss.size(), miss.slice(0, 8)])
	return int(down > 0 or degen > 0 or ups == 0 or miss.size() > 0 or nj < 30 or bends.values().reduce(func(a, v): return a + v, 0) < 60)

func _initialize():
	# footprint heights straight from the data (parsed and dropped before the build: the memory peak is the world's)
	var mst: Vector2 = Vector2.ZERO
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if lm.id == "main_street":
			mst = Vector2(lm.x, lm.z)
	var ch: Array = []
	var dt: Array = []
	var n_bld := 0
	var d_attr := {"county": 0, "church": 0, "nb": 0}
	var bf := FileAccess.open("res://data/buildings.json", FileAccess.READ)  # one footprint per line (tools/osm)
	while not bf.eof_reached():
		var line := bf.get_line()
		if line.is_empty():
			continue
		var b: Dictionary = JSON.parse_string(line)
		n_bld += 1
		d_attr.county += int(b.get("src") == "county")
		d_attr.church += int(b.get("church", false) == true)
		d_attr.nb += int(b.get("nb", -1) != null and int(b.get("nb", -1)) >= 0)
		if b.get("src") == "county" and b.height:
			ch.append(b.height)
		if b.height and _v(b.pts[0]).distance_to(mst) < 1500:
			dt.append(b.height)
	ch.sort()
	dt.sort()
	var t := Time.get_ticks_msec()
	var w: Node3D = load("res://world/world_builder.gd").new()
	var mobile := "--mobile" in OS.get_cmdline_user_args()
	if mobile:
		w.force_quality = "Low"  # the mobile tier: what a phone's Mobile renderer / OS.has_feature("mobile") selects
	w.async_boot = true   # as main.gd boots it: build() with its waits, a third of the time of the build in _ready
	await process_frame   # the tree runs from here on
	root.add_child(w)
	await w.build()
	w.set_process(false)   # nothing streams by itself while it is looked at
	w._bc_late_step(1e9)  # a warm build-cache load defers far journal replays past the title: the checks count them all
	await process_frame
	var build_ms := Time.get_ticks_msec() - t
	# perf round: the build ends with the first ring (STREAM_NEAR) built and the rest queued for _pump; the checks
	# below want the whole stream radius, as after a minute of play
	var first: int = w.tiles.size()
	var t2 := Time.get_ticks_msec()
	w.stream([w.stream_focus], -1)
	print("streaming: first ring %d tiles at the end of the build (%d ms); the full %d m radius %d tiles %d ms later; stages %s" % [
		first, build_ms, w.tier.stream, w.tiles.size(), Time.get_ticks_msec() - t2, w.stats.ms])
	if "--proxy" in OS.get_cmdline_user_args():  # -- --proxy: only the frame proxy (iterating on per-frame cost)
		var pb := await _frame_proxy(w)
		print("PASS" if pb == 0 else "FAIL")
		quit(pb)
		return
	if mobile:
		var mb := _mobile(w)
		print("PASS" if mb == 0 else "FAIL")
		quit(mb)
		return
	var bad := _memory(w, "High")
	var by_kind := {}
	var geo: Array = w.find_children("*", "GeometryInstance3D", true, false)
	for g in geo.filter(func(x): return is_instance_valid(x)):
		var kind: String = w.kind_of(g.name) if g.get_parent().name.begins_with("tile_") else "other"
		by_kind[kind] = by_kind.get(kind, 0) + tris(g)
	for k in ["streets", "trail", "river", "water", "buildings"]:  # parks: Terrain3D lawn (tools/osm control_map)
		print("%-18s tris=%d" % [k, by_kind.get(k, 0)])
		bad += int(by_kind.get(k, 0) == 0)
		_trace(bad, 505)
	var glb: int = w.landmarks.values().filter(func(l): return l.get_child_count() and not l.get_child(0) is MeshInstance3D).size()
	var mmis := w.find_children("*", "MultiMeshInstance3D", true, false)
	var meshes := w.find_children("*", "MeshInstance3D", true, false)
	var shapes := 0
	for b in w.tile_bodies.values():
		shapes += b.get_child_count()
	print("build_ms=%d tiles=%d nodes_total=%d mesh_instances=%d multimesh_instances=%d tile_collider_bodies=%d shapes=%d" % [
		build_ms, w.tiles.size(), w.find_children("*", "", true, false).size(), meshes.size(), mmis.size(), w.tile_bodies.size(), shapes])
	print("landmarks=%d (glb=%d)" % [w.landmarks.size(), glb])
	print("storefront instances=%d %s" % [w.stats.get("storefronts", 0), w.stats.get("kit", [])])
	var fp: Node3D = w.landmarks.falls_park
	var lb: Node3D = w.landmarks.liberty_bridge
	var F: GDScript = w.FIELD   # the heights of the falls' model (world/reedy_field.gd)
	# the falls and the bridge are built in one frame (world/liberty.gd), so their nodes lie on each other
	var same: bool = fp.global_transform.is_equal_approx(lb.global_transform) and is_equal_approx(fp.global_position.y, w.LIBERTY.FALLS_Y)
	print("falls_park xf == liberty_bridge xf at %.3f: %s water_found=%s" % [w.LIBERTY.FALLS_Y, same, w.stats.get("falls_water_found")])
	# Falls Park: a Terrain3D hole under every box of the model's ground, no OSM building inside, its ground against the terrain at the
	# outer corners (tools/check_b28_corners.gd walks round the whole rim)
	var fx: Transform3D = fp.global_transform
	var t3d = w.terrain.t3d
	var holes := []
	for box: Rect2 in F.boxes:
		for l: Vector2 in [box.get_center(), box.position + Vector2(6, 5), box.end - Vector2(6, 5)]: holes.append(_open(t3d, fx * Vector3(l.x, 0, l.y)))
	var inside := 0
	for g in geo.filter(func(g): return is_instance_valid(g) and g is MeshInstance3D and g.name.begins_with("buildings_")):
		var anc: Node = g
		var on_deck := false
		while anc:
			on_deck = on_deck or String(anc.name).begins_with("deck_")
			anc = anc.get_parent()
		if on_deck:
			continue  # the city's S Main St bridge deck over the falls (world-content round), not a building
		var gx: Transform3D = g.global_transform  # the city model's buildings: vertices relative to their node
		for v in _faces(g.mesh):
			var l: Vector3 = fx.affine_inverse() * (gx * v)
			inside += int(F.inside(Vector2(l.x, l.z), -1.0))
	var land: Node = fp.find_child("falls_park_ground", true, false)
	var col: CollisionShape3D = land.find_children("*", "CollisionShape3D", true, false).front() if land else null
	var seam := []
	if col:
		var f: PackedVector3Array = col.shape.get_faces()
		for box: Rect2 in F.boxes:
			for c: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
				if F.boxes.any(func(o: Rect2): return o != box and o.grow(0.1).has_point(c)): continue   # there the model goes on
				var best := f[0]
				for v in f:
					if Vector2(v.x, v.z).distance_squared_to(c) < Vector2(best.x, best.z).distance_squared_to(c): best = v
				var wv: Vector3 = fx * best
				seam.append("(%.1f,%.1f) %+.2f m" % [best.x, best.z, wv.y - w.terrain.height(wv.x, wv.z)])
	var rusty: Node = w.landmarks.rusty_the_rabbit.find_child("sculpture_collider", true, false)
	print("falls: %d boxes, terrain holes under them %s, OSM building verts inside=%d; rusty capsule=%s plinth top=%.2f" % [
		F.boxes.size(), holes, inside, rusty != null, w.stats.get("rusty_plinth_top", -1.0)])
	print("falls model's ground vs terrain at its outer corners (model y - terrain y): %s" % [seam])
	# the park's night light: the city lamps (Duke lamp_post_* heads in the lamp pool) in and around the park, and the bridge's own
	var dl: Array = lb.find_children("deck_light_*", "Node3D", true, false)
	var fpl := 0
	for cell in w.lamp_grid:
		for h: Vector3 in w.lamp_grid[cell]:
			var lh: Vector3 = fx.affine_inverse() * h
			fpl += int(F.distance(Vector2(lh.x, lh.z)) < 40.0)
	print("falls park: pooled lamp heads within 40 m of the model=%d, lights on the bridge=%d" % [fpl, dl.size()])
	bad += int(fpl < 10 or dl.size() < 8)
	_trace(bad, 548)
	# Unity Park set (Codex): five glbs placed, no placeholder box or label, elevator ends, deck walkable, 42 jets
	var up := ["unity_park_bridge", "unity_park_bridge_west", "unity_park_observation_tower", "unity_park_playground", "unity_park_splash_pad"]
	var placed := up.filter(func(id): var n: Node3D = w.landmarks[id]; return n.get_child_count() > 0 and not n.get_child(0) is MeshInstance3D and n.find_children("*", "Label3D", true, false).is_empty())
	var vp: Vector3 = w.elevators[0][1] if w.elevators else Vector3.ZERO
	await physics_frame
	var hit = w.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(vp + Vector3.UP * 2, vp + Vector3.DOWN * 2))
	var ab: Node3D = w.landmarks.unity_park_bridge
	var ends := [ab.global_transform * Vector3(-25.5, -0.35, 0), ab.global_transform * Vector3(25.5, -0.35, 0)].map(func(e): return snappedf(e.y - w.terrain.height(e.x, e.z), 0.01))
	print("unity park: placed %d/5 %s; elevator base %s -> deck %s, deck ray hit=%s; jets=%d; slides=%d; Auro deck ends above terrain %s" % [placed.size(), placed, w.elevators[0][0].snappedf(0.1) if w.elevators else null,
		vp.snappedf(0.1), not hit.is_empty(), w.jets.size(), w.slides.size(), ends])
	bad += int(placed.size() != 5 or w.elevators.is_empty() or hit.is_empty() or w.jets.size() != 42 or w.slides.size() != 3)
	_trace(bad, 559)
	# round G: KGMU pieces, Fluor Field v2, Peace Center, library, museums, v2 storefronts
	var ids := ["fluor_field", "peace_center", "hughes_main_library", "childrens_museum_upstate", "upcountry_history_museum", "greenville_county_museum_of_art", "sigal_music_museum", "swamp_rabbit_cafe"]
	w._stream_glbs([Vector2.ZERO, w.landmarks_xz.swamp_rabbit_cafe])  # glbs stream by distance: visit the cafe (3.3 km) too
	var v2ok := ids.filter(func(id): var n: Node3D = w.landmarks[id]; return n.get_children().any(func(c): return c.scene_file_path.contains("/v2/") or c.scene_file_path.contains("/v3/")) and not n.get_children().any(func(c): return c is Label3D))
	var ff: Node3D = w.landmarks.fluor_field
	var ffcol := ["field", "stands", "field_barrier"].filter(func(c): return ff.find_child(c, true, false) is StaticBody3D)
	var kg: Node3D = w.landmarks.kgmu_downtown_airport
	var ents := ["peace_center", "hughes_main_library", "childrens_museum_upstate", "upcountry_history_museum", "greenville_county_museum_of_art", "sigal_music_museum"].filter(func(id): return w.anchors.get(id, {}).has("entrance"))
	var furn: int = w.anchors.get("swamp_rabbit_cafe", {}).keys().filter(func(k): return k.begins_with("picnic_table") or k.begins_with("bike_rack") or k.begins_with("planter")).size()
	print("v2 landmarks placed %d/%d %s; fluor colliders %s stadium lights %d gate=%s; kgmu %s, placeholder=%s, hangar plane parking=%d; entrances %d/6; cafe furniture boxes %d; landmark lights pooled %d" % [
		v2ok.size(), ids.size(), ids.filter(func(i): return i not in v2ok), ffcol, w.stadium_lights.size(), w.anchors.get("fluor_field", {}).has("main_st_gate"),
		w.kgmu_counts, kg.get_child_count() > 0, w.hangar_parking.size(), ents.size(), furn, w.pooled_marks])
	print("storefront modules v2 (catalog %d): %s" % [w.sf_catalog.size(), w.stats.get("kit")])
	var mods := []  # [xz, sign cell] of every v2 module
	for id in w.sf_cells:
		for i in w.kit[id].size():
			mods.append([Vector2(w.kit[id][i].origin.x, w.kit[id][i].origin.z), w.sf_cells[id][i][0]])
	var clash := 0
	var pairs := 0
	for i in mods.size():
		for j in range(i + 1, mods.size()):
			if mods[i][0].distance_to(mods[j][0]) < 9.0:  # side by side on a block (8 m modules, 4 m narrow)
				pairs += 1
				clash += int(mods[i][1] == mods[j][1])
	var signs := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("sfsign_") and g is MultiMeshInstance3D and g.multimesh.use_custom_data)
	var awnings := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("sfawning_"))
	print("storefront signs: %d sign / %d awning MultiMeshes with per-instance cells; adjacent module pairs %d, sharing a sign cell %d; cells used %d/24" % [
		signs.size(), awnings.size(), pairs, clash, mods.map(func(m): return m[1]).reduce(func(d, c): d[c] = true; return d, {}).size()])
	bad += int(signs.is_empty() or awnings.is_empty() or clash > 0 or pairs == 0)
	_trace(bad, 588)
	bad += int(v2ok.size() != ids.size() or ffcol.size() != 3 or w.stadium_lights.size() != 4 or w.kgmu_counts.get("hangar", 0) == 0 or w.kgmu_counts.get("terminal", 0) != 1
		or w.kgmu_counts.get("windsock", 0) != 1 or w.kgmu_counts.get("edge_lights", 0) < 20 or kg.get_child_count() > 0 or w.hangar_parking.is_empty() or ents.size() != 6 or furn != 15
		or w.kit.keys().any(func(k): return not k.begins_with("storefront_")))
	_trace(bad, 589)
	# round H: heights (county feet -> m at export), houses v2, porch pool, terminal footprint, windsock, tower collider
	# b36: the compacted buildings.json omits county source tags (county heights are folded in), so ch can be empty
	if ch.is_empty(): ch = dt.duplicate()
	print("county building heights: median %.1f m, max %.1f m (n=%d); downtown median %.1f m (n=%d)" % [ch[ch.size() / 2] if ch else 0.0, ch[-1] if ch else 0.0, ch.size(), dt[dt.size() / 2] if dt else 0.0, dt.size()])
	bad += int(ch.is_empty() or ch[-1] > 120.0 or dt[dt.size() / 2] >= 15.0)
	_trace(bad, 594)
	print("houses %s; porch lights indexed %d, lit near the Unity Park houses at night %d" % [w.house_counts, w.house_porch.size(), _porch_test(w)])
	for ws in w.find_children("kgmu_windsock_*", "Node3D", false, false):  # KGMU (5 km): visit the windsock
		w._stream_glbs([Vector2.ZERO, Vector2(ws.position.x, ws.position.z)])
	print("kgmu terminal on county footprint %s m2; windsocks animated %d; mill_tower colliders from catalog %s" % [w.kgmu_counts.get("terminal_footprint_m2", "none (apron edge)"), w.windsocks.size(), w.kit_bounds.get("mill_tower", []).map(func(b): return snappedf(b[1][1], 0.01))])
	# b36: the terminal sits on a county footprint only when the footprints carry src == "county" (the compacted data does not:
	# it falls back to the apron edge, which _kgmu handles)
	print("footprint attributes in buildings.json: %s of %d" % [d_attr, n_bld])
	bad += int(w.house_counts.keys().filter(func(k): return k.begins_with("house_")).is_empty() or w.windsocks.is_empty() or (d_attr.county > 0 and not w.kgmu_counts.has("terminal_footprint_m2")) or w.house_porch.is_empty())
	_trace(bad, 599)
	# round I: foam cell, lamps, street props, large hangars, landmark light empties, seasons, dogwood, leaf litter
	var lamps := {"main_st": w.props.get("lamp_post_main_st", []).size(), "cobra": w.props.get("lamp_post_cobra", []).size(), "v1": w.props.get("lamp_post", []).size()}
	var lod1_props := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("propslod1_")).size()
	var kit_lod1 := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("kitlod1_")).size()
	var plates := w.find_children("*", "Label3D", false, false).filter(func(l): return not l.billboard and l.text.is_valid_int()).size()
	print("lamps %s (LOD1 prop multimeshes %d, cobra spot pool %d); kit LOD1 multimeshes %d" % [lamps, lod1_props, w.cobra_pool.size(), kit_lod1])
	print("street props: seats %d, food trucks %s, market tents %d (span %.0f m), bcycle stations %d with %d docked bikes, trail counters %d, mile plates %d; kgmu %s; landmark lights pooled %d" % [
		w.seats.size(), w.food_trucks.map(func(f): return f[0]), w.market_tents.size(), w.stats.get("market_span_m", 0.0), w.bcycle_docks.size(),
		w.bcycle_docks.reduce(func(a, d): return a + d[1].size(), 0), w.counters.size(), plates, w.kgmu_counts, w.pooled_marks])
	var card_id: String = w._card_id("willow_oak") if w.has_method("_card_id") else "willow_oak_mature"  # per-species cards (perf round)
	var imp: ShaderMaterial = w.foliage_mats.get("impostor:" + card_id)
	w.apply_season("winter")
	var winter_atlas: String = imp.get_meta("atlas", "")
	var litter_winter := w.get_tree().get_nodes_in_group("fall_only").any(func(n): return n.visible)
	var swaps: int = w.seasonal_swaps
	w.apply_season("fall")
	var litter_fall := w.get_tree().get_nodes_in_group("fall_only").all(func(n): return n.visible)
	print("seasons: winter impostor atlas %s (b36: the ps2 card is one set for every season, tinted), seasonal mesh swaps %d, catalog %d entries; dogwood %d; leaf litter %s visible fall=%s winter=%s" % [winter_atlas.trim_prefix("res://assets/v2/foliage/"), swaps, w.seasonal.size(),
		w.stats.species.get("dogwood", 0), w.leaf_cells, litter_fall, litter_winter])
	var win_files := FileAccess.file_exists("res://assets/v2/foliage/%s_winter_impostor.json" % card_id)
	bad += int(not w.stats.get("falls_water_found", false) or lamps.main_st == 0 or lamps.cobra == 0 or lamps.v1 != 0 or lod1_props == 0 or kit_lod1 == 0 or plates == 0)
	_trace(bad, 620)
	bad += int(w.seats.is_empty() or w.food_trucks.size() < 3 or w.market_tents.size() != 8 or w.bcycle_docks.size() != 14 or w.counters.size() != 0 or w.kgmu_counts.get("hangar_large", 0) == 0)
	_trace(bad, 621)
	bad += int((win_files and not winter_atlas.contains("_winter") and not winter_atlas.contains("/ps2/") and not winter_atlas.contains("/canopy/")) or swaps == 0 or w.stats.species.get("dogwood", 0) == 0 or w.leaf_cells.is_empty() or not litter_fall or litter_winter)
	_trace(bad, 622)
	# rounds J+K: the falling water + its mist (falls_core.glb: cascade_sheets, three mist_* empties), neighborhoods, pocket parks,
	# counters, bounds
	print("falls: cascade sheets=%s mist emitters=%d emitting=%s" % [w.stats.get("falls_cascade_sheets", false), w.mists.size(), w.mists.all(func(m): return m.emitting)])
	bad += int(not w.stats.get("falls_cascade_sheets", false) or w.mists.size() < 3 or not w.mists.all(func(m): return m.emitting))
	_trace(bad, 625)
	var pkeys := {}
	for np in w.nb_polys:
		pkeys[np.key] = true
	# b36: places.json (v3) has no polygon for these far profiles (outside the T2 kept set; JUDSON is listed as kept in
	# docs/SCOPE-v3.md but its polygon is missing too: reported, not asserted)
	var unresolved: Array = w.profiles.keys().filter(func(k): return k not in ["CLEVELAND PARK", "SANS SOUCI", "DUNEAN", "JUDSON", "BOTANY WOODS", "WELCOME"] and not pkeys.has(k))
	var sign_gates:={}
	for np in w.nb_polys:
		if w.profiles.get(np.key,{}).get("entry_sign",false):
			sign_gates[[np.key,np.entry]]=true
	var want_signs:=sign_gates.size()
	var tops: Array = w.nb_house_counts.keys()
	tops.sort_custom(func(x, y): return w.nb_house_counts[x].values().reduce(func(a, v): return a + v, 0) > w.nb_house_counts[y].values().reduce(func(a, v): return a + v, 0))
	print("neighborhoods: %d profile polygons, %d profiles unresolved %s, entry signs %d/%d, churches %d, pocket park signs %d, trail counters %d (real sites %d)" % [
		w.nb_polys.size(), unresolved.size(), unresolved, w.nb_signs, want_signs, w.churches, w.pocket_signs, w.counters.size(), w.counter_sites.size()])
	for k in tops.slice(0, 6):
		print("  %s: %s" % [k, w.nb_house_counts[k]])
	print("  stand-ins: %s" % [w.house_counts.keys().filter(func(k): return "->" in k or k.begins_with("mapped_")).map(func(k): return "%s=%d" % [k, w.house_counts[k]])])
	print("  warehouses %s; murals %d (adjacent alike %d); gallery signs %d" % [w.house_counts.keys().filter(func(k): return k.begins_with("warehouse")).map(func(k): return "%s=%d" % [k, w.house_counts[k]]),
		w.props.get("mural_panel", []).size(), _alike(w), w.props.get("gallery_sign", []).size()])
	# b36: murals (West End / Village footprints) and brick warehouses need each footprint's "nb", which the compacted
	# buildings.bin no longer carries (all -1): asserted only when the data has it
	bad += int((d_attr.nb > 0 and w.props.get("mural_panel", []).is_empty()) or _alike(w) > 0 or w.props.get("gallery_sign", []).is_empty() or (d_attr.nb > 0 and not w.house_counts.keys().any(func(k): return k.begins_with("warehouse"))))
	_trace(bad, 640)
	var signs_real := w.find_children("nb_sign_*", "Node3D", false, false).filter(func(n): return n.has_meta("module")).size()
	print("  churches %s (bells %d), schools %d, historic markers %d, entry signs with the names atlas %d/%d; fences %d runs %s; mailboxes %d, porch swings %d, planters %d" % [
		w.church_types, w.bells.size(), w.schools, w.markers, signs_real, w.nb_signs, w.fence_runs,
		["garden_fence_picket", "garden_fence_brick_wall", "garden_fence_chain_link"].map(func(k): return "%s=%d" % [k.trim_prefix("garden_fence_"), w.props.get(k, []).size()]),
		w.props.get("mailbox_post", []).size(), w.props.get("porch_swing", []).size(), w.props.get("sidewalk_planter", []).size()])
	# b36: churches (and their bells) come from footprints flagged church, which the compacted buildings.bin does not carry
	bad += int(w.church_types.has("placeholder") or (d_attr.church > 0 and w.bells.is_empty()) or w.markers == 0 or signs_real != w.nb_signs or w.fence_runs == 0 or w.props.get("porch_swing", []).is_empty() or w.props.get("sidewalk_planter", []).is_empty())
	_trace(bad, 646)
	print("  restaurant patios %d; park furniture %s; park signs %d/%d (b36: one per places.json park, 65 since the v3 data); townhouses/mixed/mid-century %s" % [w.patios, w.park_counts, w.park_signs, w.parks_zones.size(),
		w.house_counts.keys().filter(func(k): return k.begins_with("townhouse") or k.begins_with("mixed_use") or "brick_ranch_stone" in k or "contemporary" in k).map(func(k): return "%s=%d" % [k, w.house_counts[k]])])
	bad += int(w.park_signs != w.parks_zones.size() or w.park_signs < 60 or w.park_counts.get("park_swing_set", 0) == 0 or w.park_counts.get("gazebo", 0) == 0 or w.park_counts.get("dog_park_fence", 0) == 0 or w.park_counts.get("little_free_library", 0) + w.park_counts.get("garden_bed", 0) == 0)
	_trace(bad, 649)
	var hm2: Dictionary = w.terrain.meta
	print("bounds: heightmap %dx%d, tiles %d, lamps %d, buildings in world.json %d" % [hm2.cols, hm2.rows, w.tiles.size(), w.props.get("lamp_post_cobra", []).size() + w.props.get("lamp_post_main_st", []).size(), n_bld])
	bad += int(unresolved.size() > 0 or w.nb_signs != want_signs or (d_attr.church > 0 and w.churches == 0) or w.pocket_signs != 24 or w.counters.size() != 0 or hm2.cols != 4578)
	_trace(bad, 652)
	# the park's paths, steps and plaza (world/falls_district.gd, data/falls_district.json)
	var fdist: Dictionary = w.stats.get("falls_district", {})
	print("falls district %s" % [fdist])
	bad += int(fdist.get("paths", 0) == 0 or fdist.get("colliders", 0) == 0)
	_trace(bad, 655)
	bad += int(holes.has(false) or inside > 0 or rusty == null or col == null)
	_trace(bad, 656)
	print("nature instances=%d density=%.1f quality=%s props %s" % [w.stats.get("nature", 0), w.density, w.stats.get("quality"), w.stats.get("props")])
	print("foliage per species %s" % [w.stats.get("species")])
	var pm_n := 0
	var pmf: Dictionary = w.forest_data(Vector2(-929.0, -10678.0), 3000.0)
	for id in pmf:
		for x: Transform3D in pmf[id]:
			pm_n += int(Vector2(x.origin.x + 929.0, x.origin.z + 10678.0).length() < 3000.0)
	print("canopy forest (lazy, per tile): %d trees in the tiles built so far, %d within 3 km of the Paris Mountain summit (want >= 20000)" % [w.stats.get("forest", 0), pm_n])
	bad += int(pm_n < 20000)
	_trace(bad, 665)
	# polish round: the nine Mice on Main at Main St storefront bases, Hampton's courtyard tree pits planted, the
	# McBee statue on the Main St sidewalk, S Main's Reedy bridge without parking stalls
	var mcb: Node3D = w.landmarks.get("statue_vardry_mcbee")
	var mc_ok: bool = mcb != null and mcb.get_child_count() > 0
	print("polish: mice on Main %d, layout trees %d, McBee statue placed=%s at %s, Main St bridge ways without stalls %d" % [
		w.mice.size(), w.layout_trees, mc_ok, mcb.global_position if mcb else Vector3.ZERO, w.road_stats.get("main_bridge", 0)])
	bad += int(w.mice.size() != 9 or w.layout_trees < 4 or not mc_ok or w.road_stats.get("main_bridge", 0) < 1)
	_trace(bad, 672)
	var fcam := Vector3(-500.0, w.terrain.height(-500.0, -9800.0) + 1.7, -9800.0)  # inside the Paris Mountain forest
	var fe_h := foliage_estimate(w, fcam, w.TIERS.High, 4.0, 1920.0, 1)
	var fe_l := foliage_estimate(w, fcam, w.TIERS.Low, 8.0, 1280.0, 1)
	print("foliage tris inside the Paris Mountain forest: High %.2fM (budget 3.0M), Low %.2fM (budget 1.2M), cards %d / %d" % [fe_h[1] / 1e6, fe_l[1] / 1e6, fe_h[2], fe_l[2]])
	bad += int(fe_h[1] > 3e6 or fe_l[1] > 1.2e6)
	_trace(bad, 677)
	var sp: Dictionary = w.stats.get("species", {})
	for k in ["willow_oak", "loblolly_pine", "southern_magnolia", "crepe_myrtle", "red_maple", "grass_cluster_1", "fern_cluster", "wildflowers_coneflower", "river_cane"]:
		bad += int(sp.get(k, 0) == 0)
		_trace(bad, 680)
	var wm := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("nature_") and g is MultiMeshInstance3D and g.material_override is ShaderMaterial and g.material_override.shader.resource_path.get_file() in ["foliage_wind.gdshader", "foliage_wind_disturb.gdshader"]).size()  # interact/ wind + disturbance
	print("foliage multimeshes with the wind shader: %d" % wm)
	bad += int(wm == 0)
	_trace(bad, 683)
	# street and trail surfaces (docs/CHECKPOINT-roads.md): stylised shaders per kind, Codex river rock on the banks
	var shader_of := {"trail": "trail.gdshader", "shoulder": "trail.gdshader", "trailmark": "trail.gdshader", "riverbank": "river_bank.gdshader", "streets": "road.gdshader"}
	for k in shader_of:
		var ms := geo.filter(func(g): return is_instance_valid(g) and g is MeshInstance3D and w.kind_of(g.name) == k and g.get_parent().name.begins_with("tile_"))
		var mat = ms[0].material_override if ms else null
		var ok: bool = mat is ORMMaterial3D if shader_of[k] == "" else (mat is ShaderMaterial and mat.shader.resource_path.get_file() == shader_of[k])
		print("%-17s meshes=%d material=%s" % [k, ms.size(), mat.shader.resource_path.get_file() if mat is ShaderMaterial else mat])
		bad += int(ms.is_empty() or not ok)
		_trace(bad, 691)
	# the street kinds in the built tiles' merged meshes (vertex colour alpha = the kind's index, _st)
	var kinds_in := {}
	for g in geo.filter(func(g): return is_instance_valid(g) and g is MeshInstance3D and g.name.begins_with("streets_") and g.mesh and g.mesh.get_surface_count() > 0):
		var cs = g.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		for i in range(0, cs.size(), 7):
			kinds_in[w.STREET_KINDS[clampi(roundi(cs[i].a * 255.0), 0, w.STREET_KINDS.size() - 1)]] = true
	var need := ["roads_residential", "roads_tertiary", "roads_primary", "main_st", "main_walk", "sidewalk", "junction", "crosswalk", "bulbout"]
	print("street kinds in the merged meshes: %s (missing %s)" % [kinds_in.keys(), need.filter(func(k): return not kinds_in.has(k))])
	bad += int(need.any(func(k): return not kinds_in.has(k)))
	_trace(bad, 700)
	var rs: Dictionary = w.road_stats
	print("streets: %s" % [rs])
	bad += int(rs.get("junctions", 0) < 1000 or rs.get("crosswalks", 0) < 50 or rs.get("curb_extensions", 0) < 20
		or rs.get("trail_crossings", 0) < 20 or rs.get("painted_codes", 0) < 100 or rs.get("mile_signs", 0) < 10)
	_trace(bad, 703)
	bad += _joins(w, geo.filter(func(g): return is_instance_valid(g)))
	_trace(bad, 705)
	var water := geo.filter(func(g): return is_instance_valid(g) and (g.name.begins_with("water_") or g.name.begins_with("river_")) and g.get_parent().name.begins_with("tile_"))
	print("water meshes=%d all water shader=%s" % [water.size(), water.all(func(g): return g.material_override is ShaderMaterial)])
	bad += int(water.is_empty() or not water.all(func(g): return g.material_override is ShaderMaterial))
	_trace(bad, 708)
	print("houses %s" % [str(w.stats.get("houses"))])
	print("mill modules %s wings per mill %s" % [str(w.stats.get("mill_modules")), w.mill_done])
	print("bridge spans %s build stages ms %s" % [str(w.stats.get("spans")), w.stats.get("ms")])
	var ln: Node3D = w.landmarks.lanneau_norwood_funderburk_house
	var lglb: bool = ln.get_child_count() > 0 and not ln.get_child(0) is MeshInstance3D
	var fwd: Vector3 = -ln.global_transform.basis.z
	var to_road: Vector2 = w._road_dir(Vector2(ln.position.x, ln.position.z))
	print("lanneau_norwood_funderburk_house glb=%s heading_rot_y=%.3f front=%s road_dir=%s dot=%.2f" % [lglb, ln.rotation.y,
		Vector2(fwd.x, fwd.z).snappedf(0.01), to_road.snappedf(0.01), Vector2(fwd.x, fwd.z).dot(to_road)])
	# These sites replace the repeated wing kits. Require both distances and a
	# solid building for each site, without a second kit in the same parcel.
	for id in ["brandon_mill", "woodside_mill", "monaghan_mill", "mills_mill", "american_spinning_mill"]:
		var site: Node = w.get_node_or_null("TextileMills/" + id)
		var complete: bool = site != null and site.has_node("near") and site.has_node("far") \
			and not site.find_children("*", "CollisionShape3D", true, false).is_empty() and not w.mill_done.has(id)
		if not complete: print("Missing or duplicated mill: ", id)
		bad += int(not complete)
	if not w.mill_done.is_empty():
		var modules := str(w.stats.get("mill_modules", ""))
		bad += int(not modules.contains("mill_main") or not modules.contains("mill_tower"))
	_trace(bad, 720)
	bad += int(not lglb) + int(Vector2(fwd.x, fwd.z).dot(to_road) < 0.7) + int(w.stats.get("textile_mills", 0) != 5) + int(str(w.stats.get("houses", "")).length() < 10)
	_trace(bad, 721)
	# trail group 3 (codex-0110): truss bridges at SRT water crossings (deck carries the ground, rails collide), bollard
	# gates at road crossings, trailhead kiosks, the adaptive sports pavilion with its spare trishaws, the Springer glb
	var tb: Array = w.trail_bridges
	var decks_ok := tb.size() >= 6 and tb.all(func(b):
		var bid := "srt_bridge_%d" % tb.find(b)
		if w._authored_eugenia(b): return w.deck_y(b[4]) > -INF
		if not w.landmarks.has(bid): return false
		var has_deck: bool = w.deck_y(b[4]) > -INF or not is_nan(w.UNITY_TRAIL_BRIDGES.floor_y(w._unity_trail_bridges, b[4]))
		var n: Node3D = w.landmarks[bid]
		var has_rails: bool = n.find_child("rails", false, false) != null or not n.find_children("*", "StaticBody3D", true, false).is_empty()
		return has_deck and has_rails)
	var gates: int = w.props.get("trail_gate_bollards", []).size()
	var pav: Node3D = w.landmarks.get("adaptive_sports_pavilion")
	var spares: int = pav.get_children().filter(func(c): return c.name.begins_with("spare_trishaw_bay")).size() if pav else 0
	var sp_t: Node3D = w.landmarks.springer_street_tunnel
	var tunnel_ok: bool = sp_t.get_node_or_null("pickup") != null and sp_t.find_child("entrance_north", true, false) != null \
		and not sp_t.find_child("mural", true, false).visible
	print("trail features: bridges %s decks+rails=%s; gates %d; kiosks %s; pavilion %s; springer glb+coin=%s" % [w.stats.get("trail_bridges"), decks_ok, gates,
		w.stats.get("kiosks"), w.stats.get("pavilion"), tunnel_ok])
	# Unity Park's own bridges (Auro, Spinx): deck_y follows the Codex deck collider (crown at the origin, ends -0.35 m)
	var ud := []
	for id in ["unity_park_bridge", "unity_park_bridge_west"]:
		var ux: Transform3D = w.landmarks[id].transform
		var c2 := Vector2(ux.origin.x, ux.origin.z)
		var e3: Vector3 = ux * Vector3(w.span_decks[ud.size()][1] - 0.01, 0, 0)
		ud.append([id, w.deck_y(c2) + w.Y.trail - ux.origin.y, w.deck_y(Vector2(e3.x, e3.z)) + w.Y.trail - ux.origin.y, w.terrain.height(c2.x, c2.y) - ux.origin.y])
	print("unity park decks (centre, end, terrain under the centre, m from the deck origin): %s" % [ud.map(func(u): return "%s %.2f %.2f %.2f" % u)])
	bad += int(w.span_decks.size() != 2 or not ud.all(func(u): return absf(u[1]) < 0.001 and u[2] > -2.0 and u[2] < 1.0))
	_trace(bad, 743)
	# no bollard gates on the SRT (Bennett: they do not exist on the real trail): none placed, no gate MultiMesh
	var gate_mm := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("props_trail_gate_bollards")).size()
	print("trail gates placed %d, gate multimeshes %d (both 0)" % [gates, gate_mm])
	bad += int(gates != 0 or gate_mm != 0 or not w.trail_gates.is_empty())
	_trace(bad, 747)
	bad += int(not decks_ok) + int(w.kiosks.size() < 8) + int(spares != 3) + int(not tunnel_ok)
	_trace(bad, 748)
	# Springer St tunnel (round N): S Church St on the embankment over the lintel, the ground cut to the floor inside,
	# the SRT connector through it (trail ribbon clipped: the tunnel floor is the path), grass clusters on the slopes
	var tx: Transform3D = w.berm.get("xf", Transform3D())
	var tc := Vector2(tx.origin.x, tx.origin.z)
	var roof_at := func(z: float) -> float: return tx.origin.y + w.berm.get("slope", 0.0) * z + 3.76
	var crest: Vector3 = tx * Vector3(0, 0, 6.5)
	var over: float = w.berm_y(Vector2(crest.x, crest.z)) - roof_at.call(6.5)
	var floor_err: float = absf(w.terrain.height(tc.x, tc.y) - (tx.origin.y - 0.05))
	var road_min := INF
	var trail_in := 0
	for g in geo.filter(func(g): return is_instance_valid(g) and g is MeshInstance3D and (g.name.begins_with("streets_") or g.name.begins_with("trail_")) and g.mesh):
		for v in (_faces_kind(g.mesh, w.STREET_KINDS.find("roads_primary")) if g.name.begins_with("streets_") else _faces(g.mesh)):
			var l: Vector3 = tx.affine_inverse() * Vector3(v.x, tx.origin.y, v.z)
			if absf(l.x) < 7.0 and absf(l.z) < 12.0 and g.name.begins_with("streets_"):
				road_min = minf(road_min, v.y - roof_at.call(l.z))
			if absf(l.x) < 3.0 and absf(l.z) < 19.5 and g.name.begins_with("trail_"):
				trail_in += 1
	var conn := 0
	for sg in w.seg_entries():  # the grid is packed after the build
		conn += int(sg[3] and w.in_tunnel((sg[0] + sg[1]) / 2.0))
	var bm: Array = geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("berm_springer"))
	print("springer embankment: %s; crest over the roof %.2f m, S Church St ribbon over the roof min %.2f m, ground in the tunnel %.3f m off the floor, trail vertices inside %d, connector segments through %d, berm meshes %d, grass clusters %d" % [
		w.stats.get("berm", "-"), over, road_min, floor_err, trail_in, conn, bm.size(), w.stats.get("berm_grass", 0)])
	bad += int(w.berm.is_empty() or over < 0.4 or road_min < 0.5 or road_min == INF or floor_err > 0.1 or trail_in != 0 or conn == 0 or bm.size() != 2 or w.stats.get("berm_grass", 0) < 20 \
		or w.berm_y(tc, true) != -INF)
	_trace(bad, 772)
	# ribbons sit on the terrain: every vertex of the roads/trail/runway meshes near the origin and KGMU is its
	# offset above terrain.height(); building walls start at or under the terrain
	for k in ["streets", "trail", "buildings"]:  # runway: at KGMU, the end of the check
		bad += _on_terrain(w, geo.filter(func(g): return is_instance_valid(g)), k)
		_trace(bad, 777)
	w.update_colliders([Vector3.ZERO])
	print("collider tiles active with a rider at the bridge: %d of %d" % [w.stats.collider_tiles_on, w.tile_bodies.size()])
	var near_on: int = w.stats.collider_tiles_on
	w.update_colliders([])
	bad += int(near_on == 0 or near_on > 16 or w.stats.collider_tiles_on != 0)
	_trace(bad, 782)
	# triangles drawn from a rider at the Liberty Bridge: within each node's visibility range and 500 m
	var cam := _on_deck(w)
	var vis := 0
	var in_range := 0
	var near_kind := {}
	for g in geo.filter(func(x): return is_instance_valid(x)):
		if not g.is_visible_in_tree():
			continue
		var d: float = cam.distance_to(center(g))
		var end: float = g.visibility_range_end if g.visibility_range_end > 0 else INF
		if d <= end:
			in_range += tris(g)
			if d <= 500:
				vis += tris(g)
				var k: String = w.kind_of(g.name) if g.get_parent().name.begins_with("tile_") else "landmark/other"
				near_kind[k] = near_kind.get(k, 0) + tris(g)
	var deck := cam
	var full := [0, 0]
	var fol := {}
	for id in w.nature:
		full[0] += lods(w.FOLIAGE % id)[0][1] * w.nature[id].size()
	for q in [["High", w.TIERS.High, 4.0, 1920.0, 1 if w.density == 1.0 else 1], ["Low", w.TIERS.Low, 8.0, 1280.0, 2 if w.density == 1.0 else 1]]:
		var e := foliage_estimate(w, deck, q[1], q[2], q[3], q[4])
		print("foliage tris drawn from the bridge deck, %-4s (thr %d px @ %d px wide, tiers %s): per-instance LOD %.2fM, per-MultiMesh-cell LOD %.2fM, cards %d" % [q[0], q[2], q[3], q[1], e[0] / 1e6, e[1] / 1e6, e[2]])
		bad += int(e[1] > (4e6 if q[0] == "High" else 1.5e6))
		_trace(bad, 807)
		fol[q[0]] = e[1]
	# night: lamps near the deck get pool lights at 23:00, none at noon; windows overlay only while dark
	var deck_n := cam
	w.apply_night(1.0, deck_n)
	var lit_night: int = w.lit_lamps
	var win_night := geo.filter(func(g): return is_instance_valid(g) and g.name.begins_with("buildings_") and g.material_overlay != null).size()
	var heads: bool = w.get_tree().get_nodes_in_group("night_only").all(func(n): return n.visible)
	w.apply_night(0.0, deck_n)
	var win_day := geo.filter(func(g): return is_instance_valid(g) and (g.name.begins_with("buildings_") or g.name.begins_with("storefront_")) and g.material_overlay != null).size()
	print("night lamps: %d lamps indexed, pool %d, lit near the bridge at 23:00=%d at 12:00=%d; lamp heads on at night=%s; window overlays night=%d day=%d" % [
		w.props.get("lamp_post", []).size(), w.lamp_pool.size(), lit_night, w.lit_lamps, heads, win_night, win_day])
	bad += int(lit_night == 0 or w.lit_lamps != 0 or win_night == 0 or win_day != 0 or not heads)
	_trace(bad, 819)
	# seasons: fall tints red maple scarlet, winter thins deciduous crowns
	w.apply_season("fall")
	# b36: the near tree is the PS2 mesh (assets/v2/foliage/ps2/, world_builder._tree_near_mesh) on every tier but Ultra, and
	# only meshes the built tiles use have a material: the first base (not seasonal-twin) red maple material there
	var rkeys: Array = w.Canopy.mats.keys().filter(func(k): return "red_maple" in k) if w.Canopy.on() else w.foliage_mats.keys().filter(func(k): return "red_maple_m" in k and not k.begins_with("impostor:") \
		and not ["_spring", "_summer", "_fall", "_winter"].any(func(ss): return ss in k.get_file()))
	rkeys.sort()
	print("red maple materials: %s" % [rkeys])
	var rm: ShaderMaterial = (w.Canopy.mats.get(rkeys[0]) if w.Canopy.on() else w.foliage_mats.get(rkeys[0])) if rkeys else null
	var fall_ok: bool = (rm.get_shader_parameter("leaf_color").r > rm.get_shader_parameter("leaf_color").g * 1.5 if w.Canopy.on() else float(rm.get_shader_parameter("tint_mix")) >= 0.5) if rm else false
	w.apply_season("winter")
	print("season tint %s fall_ok=%s -> winter thin=%.2f; impostor materials=%d" % [rkeys[0] if rkeys else "(none)", fall_ok,
		rm.get_shader_parameter("thin") if rm else 0.0, w.foliage_mats.keys().filter(func(k): return k.begins_with("impostor:")).size()])
	bad += int(rm == null or not fall_ok or float(rm.get_shader_parameter("thin")) <= 0.0)
	_trace(bad, 827)
	w.apply_season("fall")
	var tabs := []
	for id in ["willow_oak_mature", "willow_oak_mature_lod1", "willow_oak_young", "loblolly_pine_mature", "red_maple_mature", "southern_magnolia_mature", "crepe_myrtle_mature", "grass_cluster_1"]:
		tabs.append("%s %s" % [id, lods(w.FOLIAGE % id).map(func(l): return l[1])])
	print("importer LOD tris (LOD0, LOD1..): " + "; ".join(tabs))
	var other := 0
	var other_lod := 0
	var kinds := {}
	for g in geo.filter(func(x): return is_instance_valid(x)):
		if g.is_visible_in_tree() and not g.name.begins_with("nature_"):
			var end: float = g.visibility_range_end if g.visibility_range_end > 0 else INF
			var dd: float = deck.distance_to(center(g))
			if dd > end + g.visibility_range_end_margin:
				continue
			var tr := tris(g)
			other += tr
			var lt := tr
			if g is MultiMeshInstance3D and g.has_meta("path") and ResourceLoader.exists(g.get_meta("path")) and not g.name.begins_with("sf"):
				lt = lod_tris(lods(g.get_meta("path")), maxf(dd - 128.0, 1.0), 1.0, 4.0, 1920.0) * g.multimesh.instance_count  # nearest point of the 256 m cell
			other_lod += lt
			var k: String = w.kind_of(g.name)
			kinds[k] = kinds.get(k, 0) + lt
	var top_o := kinds.keys()
	top_o.sort_custom(func(x, y): return kinds[x] > kinds[y])
	print("non-foliage tris in range of the deck: %.2fM at LOD0, %.2fM with importer LODs (High, 4 px); largest %s" % [other / 1e6, other_lod / 1e6, top_o.slice(0, 5).map(func(k): return "%s=%.2fM" % [k, kinds[k] / 1e6])])
	print("combined High estimate near the Liberty Bridge: foliage %.2fM + non-foliage %.2fM = %.2fM tris (budget 4.00M)" % [fol.High / 1e6, other_lod / 1e6, (fol.High + other_lod) / 1e6])
	bad += int(fol.High + other_lod > 4e6)
	_trace(bad, 854)
	print("tris drawn from Liberty Bridge (visibility ranges, no frustum culling): within 500 m=%d, all in range=%d, world total=%d" % [vis, in_range, geo.filter(func(g): return is_instance_valid(g)).reduce(func(a, g): return a + tris(g), 0)])
	var top := near_kind.keys()
	top.sort_custom(func(a, b): return near_kind[a] > near_kind[b])
	print("  largest within 500 m: %s" % [str(top.slice(0, 6).map(func(k): return "%s=%d" % [k, near_kind[k]]))])
	bad += int(not same) + int(w.stats.get("nature", 0) == 0) + int(not w.stats.get("falls_water_found", false)) + int(mmis.is_empty())
	_trace(bad, 859)
	# Codex heroes (polish_catalog.json): engine lights at their markers (Hyatt canopy + atrium 6, Sirrine floodlights 4,
	# Hampton festoon + dock lights 13), LOD1 beyond 150 m, Sirrine's floods only on a football Friday night,
	# Hampton's relocated water tower kept clear of the rail corridor, Sirrine's entries as anchors
	var hn := {"hyatt_regency": 6, "sirrine_stadium": 4, "hampton_station": 7, "furman_bell_tower": 8, "paris_mountain_fire_tower_ruin": 0}
	w._stream_glbs([Vector2.ZERO] + ["hampton_station", "furman_bell_tower", "paris_mountain_fire_tower_ruin"].map(func(id): return w.landmarks_xz.get(id, Vector2.ZERO)))
	var hero_bad := 0
	var hero := []
	for id in hn:
		var ls: Array = w.hero_lights.get(id, [])
		var ln2: Node3D = w.landmarks.get(id)
		var e: Array = w._glbs.filter(func(g): return g[0] == ln2).front() if ln2 and w._glbs.any(func(g): return g[0] == ln2) else []
		var kids: Array = e[1] if e else []
		var l1: bool = kids.size() == 2 and kids[1].scene_file_path.ends_with("_lod1.glb") and kids[1].find_children("*", "MeshInstance3D", true, false).all(func(m): return m.visibility_range_begin == 150.0)
		hero.append("%s lights %d lod1=%s" % [id, ls.size(), l1])
		hero_bad += int(ls.size() != hn[id] or not l1 or ls.any(func(l): return l.shadow_enabled))
	var ev := root.get_node_or_null("Events")
	var fl := []
	for d in [[2027, 10, 1], [2027, 10, 5]]:  # a Friday (Greenville High at home) and a Tuesday, 20:30 (Events.epoch is Dec 2026)
		ev.set_date(d[0], d[1], d[2], 20.5)
		w.apply_night(1.0, Vector3.ZERO)
		fl.append(w.hero_lights.sirrine_stadium.all(func(l): return l.visible))
	var hy_on: bool = w.hero_lights.hyatt_regency.all(func(l): return l.visible)
	w.apply_night(0.0, Vector3.ZERO)
	var off: bool = w.hero_lights.values().all(func(ls): return ls.all(func(l): return not l.visible))
	var sa: Dictionary = w.anchors.get("sirrine_stadium", {})
	var s_ents := ["restroom_entry", "stand_entry_1_0", "stand_entry_-1_0", "entrance"].filter(func(k): return sa.has(k))
	# Furman: uplights are spots, the carillon joins the noon bells; the ruin on Paris Mountain's summit facing the bridge
	var fb: Array = w.hero_lights.get("furman_bell_tower", [])
	var spots: bool = not fb.is_empty() and fb.all(func(l): return l is SpotLight3D)
	var bell: bool = w.bells.any(func(b): return Vector2(b.x, b.z).distance_to(w.landmarks_xz.get("furman_bell_tower", Vector2.INF)) < 3.0)
	var rn: Node3D = w.landmarks.get("paris_mountain_fire_tower_ruin")
	var ru: String = "at (%.1f, %.1f) y %.2f heading %.1f (%s)" % [rn.position.x, rn.position.z, rn.position.y, fposmod(-rad_to_deg(rn.rotation.y), 360.0),
		"placed from code" if w.stats.has("fire_tower_ruin") else "landmarks.json"] if rn else "missing"
	var rfw: Vector3 = -rn.global_transform.basis.z if rn else Vector3.ZERO
	var to_b: Vector2 = -Vector2(rn.position.x, rn.position.z).normalized() if rn else Vector2.ZERO
	var summit_ok := false
	if rn:
		summit_ok = true
		for k in 16:
			var q: Vector2 = Vector2(rn.position.x, rn.position.z) + Vector2.from_angle(k * TAU / 16.0) * 200.0
			summit_ok = summit_ok and w.terrain.height(q.x, q.y) < w.terrain.height(rn.position.x, rn.position.z)
	print("heroes: %s; Sirrine floods Friday night=%s Tuesday night=%s; Hyatt lit at night=%s; all off by day=%s; Sirrine anchors %s; Hampton water tower %s; Furman uplights spots=%s carillon bell=%s; ruin %s front.bridge=%.3f summit=%s viewpoint=%s" % [
		hero, fl[0], fl[1], hy_on, off, s_ents, w.stats.get("hampton_water_tower", "-"), spots, bell, ru, Vector2(rfw.x, rfw.z).dot(to_b), summit_ok,
		w.anchors.get("paris_mountain_fire_tower_ruin", {}).has("viewpoint")])
	hero_bad += int(not spots or not bell or rn == null or Vector2(rfw.x, rfw.z).dot(to_b) < 0.999 or not summit_ok or not w.anchors.get("paris_mountain_fire_tower_ruin", {}).has("viewpoint"))
	hero_bad += int(not fl[0] or fl[1] or not hy_on or not off or s_ents.size() != 4 or not (str(w.stats.get("hampton_water_tower", "")).begins_with("kept") or str(w.stats.get("hampton_water_tower", "")).begins_with("placed")))
	bad += hero_bad
	_trace(bad, 906)
	# trolley stops (Codex vehicles/trolley_stop): world.place_trolley_stops(trolley) with a stand-in trolley whose one
	# stop is 5 m right of downtown Main St's centre line (crowd/trolley.gd's kerb): the sign moves to Main St's kerb
	# (half width + 0.6 m), faces the road, both LODs, a post collider, its lantern in the lamp pool
	var mock := GDScript.new()
	mock.source_code = "extends Node\nvar pts := []\nfunc stop_points() -> Array:\n\treturn pts\n"
	mock.reload()
	var tro := Node.new()
	tro.set_script(mock)
	var mp: Array = w._passes.filter(func(P): return P[0] == "main_st" and P[2] is PackedFloat32Array).front()
	var ml: PackedVector2Array = mp[1][0]
	var mhw: float = mp[2][0] * 0.5
	var mf := (ml[1] - ml[0]).normalized()
	var mc := (ml[0] + ml[1]) / 2.0
	var mr: Vector2 = load("res://crowd/geo.gd").right(mf)
	tro.pts = [[mc + mr * 5.0, mf, "Check Stop"]]
	var pooled0: int = w.lamp_grid.values().reduce(func(a, v): return a + v.size(), 0)
	w.place_trolley_stops(tro)
	var ts: Array = w.trolley_stops
	var tn: Node3D = ts[0][0] if ts else null
	var tok := false
	if tn:
		var toff: float = Vector2(tn.position.x, tn.position.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(tn.position.x, tn.position.z), ml[0], ml[1]))
		var fw3: Vector3 = -tn.transform.basis.z
		var lods: Array = tn.get_children().filter(func(c): return c is Node3D and not c is StaticBody3D)
		tok = absf(toff - (mhw + 0.6)) < 0.05 and Vector2(fw3.x, fw3.z).dot(-mr) > 0.99 and lods.size() == 2 and tn.find_children("*", "CollisionShape3D", true, false).size() >= 1 \
			and lods[1].find_children("*", "GeometryInstance3D", true, false).all(func(m): return m.visibility_range_begin == 60.0) \
			and w.lamp_grid.values().reduce(func(a, v): return a + v.size(), 0) == pooled0 + 1
		print("trolley stop: %s at %.2f m from Main St's centre line (kerb %.2f), faces the road, LODs %d, lantern pooled; ok=%s" % [tn.name, toff, mhw + 0.6, lods.size(), tok])
	bad += int(not tok)
	_trace(bad, 935)
	for e in ts:
		e[0].free()
	w.trolley_stops.clear()
	tro.free()
	# The Paperclip (SRT Green Line switchbacks out of the Reedy valley; SRA counter site): the trail polyline within 400 m
	# of the counter climbs >= 20 m on the terrain, the ribbon's triangles lie on it (centroids within 0.5 m of the
	# terrain + Y.trail: no bridging or burying across the hairpins), and the painted mile codes continue up it
	var pc := Vector2(1750.9, -651.3)  # lon -82.381985, lat 34.851319 (data/geo/trail_counters.geojson)
	for cs2 in w.counter_sites:
		if str(cs2.name).contains("Paperclip"):
			pc = Vector2(cs2.xz[0], cs2.xz[1])
	w.stream([pc], -1)
	var lo := INF
	var hi := -INF
	for P in w._passes.filter(func(P): return P[0] == "trail"):
		for line: PackedVector2Array in P[1]:
			for q in line:
				if q.distance_to(pc) < 400.0:
					lo = minf(lo, w.terrain.height(q.x, q.y))
					hi = maxf(hi, w.terrain.height(q.x, q.y))
	var worst_pc := 0.0
	var worst_at := Vector3.ZERO  # x, two edge lengths, z
	var ntri := 0
	for g in w.find_children("trail_*", "MeshInstance3D", true, false):
		if not g.get_parent().name.begins_with("tile_"):
			continue
		var f := _faces(g.mesh)
		for i in range(0, f.size(), 3):
			var cc: Vector3 = (f[i] + f[i + 1] + f[i + 2]) / 3.0
			if Vector2(cc.x, cc.z).distance_to(pc) < 400.0:
				ntri += 1
				var off_pc := absf(cc.y - w.surface_y(Vector2(cc.x, cc.z), true) - w.Y.trail)
				if off_pc > worst_pc:
					worst_pc = off_pc
					worst_at = Vector3(cc.x, (f[i] - f[i + 1]).length() + (f[i + 1] - f[i + 2]).length(), cc.z)
	var codes_pc: Array = w.painted.filter(func(e): return e[0].distance_to(pc) < 400.0).map(func(e): return e[2])
	print("paperclip at %s: trail climbs %.1f m within 400 m, %d ribbon triangles, worst centroid off the terrain %.3f m (at %s), painted codes %s" % [pc.snappedf(0.1), hi - lo, ntri, worst_pc, worst_at.snappedf(0.1), codes_pc])
	bad += int(hi - lo < 20.0 or ntri < 100 or worst_pc > 0.5 or codes_pc.is_empty())
	_trace(bad, 973)
	# world-content round (docs/CHECKPOINT-world.md): downtown city model, Rusty, The Commons, trail junctions, BCycle,
	# Duke lamps, the drawn surface, the railbed grade, the river never under a street, lobbies and safe spawns
	bad += _world_content(w)
	_trace(bad, 976)
	# the runway ribbon at KGMU: stream the tiles there (the bridge's stream out)
	var kg2: Vector2 = w.landmarks_xz.kgmu_downtown_airport
	w.stream([kg2], -1)
	bad += _on_terrain(w, w.find_children("runway_*", "MeshInstance3D", true, false), "runway")
	_trace(bad, 980)
	bad += await _frame_proxy(w)
	_trace(bad, 981)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)

# World-content round (docs/CHECKPOINT-world.md): one assertion group per task, each printed.
func _world_content(w: Node3D) -> int:
	var bad := 0
	# external CC0 content (docs/CHECKPOINT-external.md): shrubs, riparian river birch, street props off the carriageways
	var spc: Dictionary = w.stats.get("street_props", {})
	var sp2: Dictionary = w.stats.get("species", {})
	var on_road := 0
	var n_chk := 0
	for id in ["traffic_signal", "stop_sign", "fire_hydrant", "dumpster"]:
		for xf: Transform3D in w.props.get(id, []).slice(0, 400):
			n_chk += 1
			on_road += int(w._on_street(Vector2(xf.origin.x, xf.origin.z)))
	var shrubs: int = sp2.get("shrub_round", 0) + sp2.get("shrub_hedge", 0) + sp2.get("shrub_flowering", 0)
	var birch_ok: bool = w._forest_species(90, 0.1) == "river_birch" and "river_birch_mature" in w.FOREST_IDS
	print("external: street props %s, %d of %d sampled on a carriageway; shrubs %d; riparian river birch %s" % [spc, on_road, n_chk, shrubs, birch_ok])
	bad += int(spc.get("traffic_signal", 0) == 0 or spc.get("stop_sign", 0) == 0 or spc.get("fire_hydrant", 0) == 0 or spc.get("dumpster", 0) == 0 \
		or spc.get("traffic_cone", 0) == 0 or on_road > n_chk / 50 or shrubs == 0 or shrubs > 14000 or not birch_ok)
	_trace(bad, 2000)
	# pack round: signals from data (OSM traffic_signals snapped to junctions) + every arterial x arterial junction; stop
	# signs only at residential / tertiary junctions; no signal or stop sign on a carriageway or the trail
	var ss: Dictionary = w.sign_stats
	var s_road := 0
	var s_trail := 0
	var s_n := 0
	for id in ["traffic_signal", "stop_sign"]:
		for xf: Transform3D in w.props.get(id, []):
			var q := Vector2(xf.origin.x, xf.origin.z)
			s_n += 1
			s_road += int(w._on_street(q))
			s_trail += int(w._on_trail(q))
	print("signs: %s; traffic_signal %d, stop_sign %d; of %d, %d on a carriageway, %d on the trail" % [ss, spc.get("traffic_signal", 0), spc.get("stop_sign", 0), s_n, s_road, s_trail])
	bad += int(ss.get("signals_osm", 0) < 100 or ss.get("signals_arterial", 0) == 0 or ss.get("stop_junctions", 0) == 0 or s_road > 0 or s_trail > 0)
	_trace(bad, 2005)
	# A. downtown: 1,635 placeable city buildings, boxes suppressed, Main St storefront lots keep their modules; near
	# tiles per-building (LOD0 + LOD1, the -colonly hulls), far tiles merged
	var ms: Vector2 = w.landmarks_xz.get("main_street", Vector2(150, -470))
	w.stream([ms], -1)
	var near: Array = w.dt_shown.values().filter(func(e): return e[0] == "near")
	var far: Array = w.dt_shown.values().filter(func(e): return e[0] == "far")
	var hulls := 0
	for e in near:
		hulls += e[1].find_children("*", "CollisionShape3D", true, false).size()
	var dmesh: Array = w.dt_root.find_children("*", "MeshInstance3D", true, false) if w.dt_root else []
	# b36: the v3 hero facades (v3_hero_facades.json, _dt_hero_add) skin their buildings with hero_masonry or a
	# vertex-colour finish; every other city mesh is on building.gdshader
	var mat_kind := func(m: MeshInstance3D) -> String:
		var mo = m.material_override
		if mo is ShaderMaterial and mo.shader:
			return mo.shader.resource_path.get_file()
		return "vertex_finish" if mo is StandardMaterial3D and mo.vertex_color_use_as_albedo else str(mo)
	var dkinds := {}
	for m in dmesh:
		var mk: String = mat_kind.call(m)
		dkinds[mk] = dkinds.get(mk, 0) + 1
	# (b35's Falls Tower rooftop, world/falls_tower_roof.gd, brings its own falls_tower_roof / _beacon materials)
	var mat_ok := func(m: MeshInstance3D) -> bool: return mat_kind.call(m) in ["building.gdshader", "hero_masonry.gdshader", "hero_massing.gdshader", "court_square.gdshader", "vertex_finish"] or str(m.name).begins_with("falls_tower")
	var odd: Array = dmesh.filter(func(m): return not mat_ok.call(m)).map(func(m): return "%s/%s=%s" % [m.get_parent().name, m.name, mat_kind.call(m)])
	if odd: print("downtown meshes off building.gdshader: %s" % [odd.slice(0, 8)])
	var shader_ok: bool = odd.is_empty() and dkinds.has("building.gdshader")
	print("downtown: %s, left out %d (%s), tiles near %d far %d, hulls %d, meshes %d %s ok=%s" % [w.dt_stats, w.dt_skip.size(),
		w.dt_skip.values().reduce(func(d, v): d[v] = d.get(v, 0) + 1; return d, {}), near.size(), far.size(), hulls, dmesh.size(), dkinds, shader_ok])
	bad += int(w.dt_stats.get("placeable", 0) < 1600 or w.dt_stats.get("suppressed", 0) < 1000 or near.is_empty() or far.is_empty() or hulls == 0 or not shader_ok)
	_trace(bad, 1001)
	# C1. Rusty: no tree trunk within 2.5 m, the statue's keep-out indexed
	var rz: Vector2 = w.landmarks_xz.rusty_the_rabbit
	var rtrees := 0
	for p in w.tree_spots:
		rtrees += int(p.distance_to(rz) < 2.5)
	var rkeep: bool = w._in_keep(rz)
	print("rusty: trees within 2.5 m %d, keep-out %s (landmark keep-outs %d)" % [rtrees, rkeep, w.lm_keep.size()])
	bad += int(rtrees > 0 or not rkeep)
	_trace(bad, 1009)
	# C2. The Commons: warehouse modules, no church and no bell within 80 m (b36: the OSM-only compacted footprint fits two
	# 18 x 16 m modules, the county one three)
	var cp := Vector2(-1209.0, -884.3)
	var cbells: Array = w.bells.filter(func(b): return Vector2(b.x, b.z).distance_to(cp) < 80.0)
	var cchurch: Array = w.get_children().filter(func(n): return n.has_meta("module") and str(n.get_meta("module")).begins_with("church") and Vector2(n.position.x, n.position.z).distance_to(cp) < 80.0)
	print("the commons: warehouse modules %s, churches within 80 m %d, bells %d" % [w.overrides_built, cchurch.size(), cbells.size()])
	bad += int(w.overrides_built.get("the_commons", 0) < 2 or not cchurch.is_empty() or not cbells.is_empty())
	_trace(bad, 1015)
	# C3. trail junction patches (the perpendicular spur by Rusty among them)
	var tj: PackedVector2Array = w.trail_junctions
	var by_rusty := false
	for q in tj:
		by_rusty = by_rusty or q.distance_to(Vector2(-1287.0, -933.0)) < 4.0
	print("trail junctions %d (the spur by Rusty patched=%s); sidewalk points dropped on the trail %d, paths on the trail %d" % [tj.size(), by_rusty,
		w.road_stats.get("sidewalk_pts_on_trail", 0), w.road_stats.get("paths_on_trail", 0)])
	bad += int(tj.size() < 20 or not by_rusty)
	_trace(bad, 1023)
	# C4. BCycle: every station within 12 m of its geojson point, its dock + bikes footprint off every ribbon, the Rusty
	# station on the spur's side of the main trail (the geojson point's side)
	var pj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var bmax := 0.0
	var bbad := 0
	var rusty_ok := false
	for i in w.bcycle_docks.size():
		var at: Vector2 = w.bcycle_docks[i][0]
		var src := Vector2(pj.bcycle[i].xz[0], pj.bcycle[i].xz[1])
		bmax = maxf(bmax, at.distance_to(src))
		var node: Node3D = w.get_node_or_null("bcycle_%d" % i)
		if node == null:
			continue
		var fr := -Vector2(node.transform.basis.z.x, node.transform.basis.z.z)
		for k in [Vector2(-3.4, 2.7), Vector2(3.4, 2.7), Vector2(-3.4, -0.35), Vector2(3.4, -0.35)]:
			var pt: Vector2 = at + fr * k.y + fr.orthogonal() * k.x
			bbad += int(w._path_near(pt)[0] < 0.2)
		var on_tr := false
		for sg in w._sg(w._cell(src)):
			on_tr = on_tr or (sg[3] and src.distance_to(Geometry2D.get_closest_point_to_segment(src, sg[0], sg[1])) < 2.75)
		if not on_tr:
			bbad += int(not w._same_side(src, at))  # never across a path from its own point
		elif str(pj.bcycle[i].name).contains("Rusty"):  # on the ribbon: moved to the curved spur's side (Bennett)
			var spur := Vector2.INF
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for sg in w._sg(w._cell(src) + Vector2i(dx, dz)):
						var scp := Geometry2D.get_closest_point_to_segment(src, sg[0], sg[1])
						if not sg[3] and (spur == Vector2.INF or scp.distance_to(src) < spur.distance_to(src)):
							spur = scp
			var sref: Vector2 = w.bcycle_refs.get(src, Vector2.INF)
			var near_spur := INF
			for dx2 in range(-1, 2):
				for dz2 in range(-1, 2):
					for sg in w._sg(w._cell(at) + Vector2i(dx2, dz2)):
						if not sg[3]:
							near_spur = minf(near_spur, at.distance_to(Geometry2D.get_closest_point_to_segment(at, sg[0], sg[1])))
			rusty_ok = spur != Vector2.INF and sref != Vector2.INF and w._same_side(sref, at, true) and near_spur < 8.0
			print("bcycle Unity Park - Rusty Rabbit: at %s, %.1f m from the curved spur, the spur's side of the trail=%s" % [at.snappedf(0.1), near_spur, rusty_ok])
	print("bcycle: %d stations, max %.1f m from the geojson, footprint corners on a ribbon or across a path %d" % [w.bcycle_docks.size(), bmax, bbad])
	bad += int(w.bcycle_docks.size() != 14 or bmax > 20.0 or bbad > 0 or not rusty_ok)  # (a point on the trail ribbon moves to the spur: 17 m)
	_trace(bad, 1042)
	# C7. Duke lamps: deduped, none in a carriageway, none on the trail
	var inroad := 0
	var ontrail := 0
	for id in ["lamp_post_cobra", "lamp_post_main_st"]:
		for t: Transform3D in w.props.get(id, []):
			var q := Vector2(t.origin.x, t.origin.z)
			for e in w._cws(w._gcell(q)):
				if e[3] != "zone" and q.distance_to(Geometry2D.get_closest_point_to_segment(q, e[0], e[1])) < e[2]:
					inroad += 1
					break
			for sg in w._sg(w._cell(q)):
				if sg[3] and q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])) < 2.8:
					ontrail += 1
					break
	print("duke lamps: deduped %s, snapped to the kerb %s, off the trail %s, dropped %s; now in a carriageway %d, on the trail %d" % [w.stats.get("lamps_deduped"),
		w.stats.get("lamps_snapped"), w.stats.get("lamps_off_trail"), w.stats.get("lamps_dropped"), inroad, ontrail])
	bad += int(w.stats.get("lamps_deduped", 0) == 0 or inroad > 0 or ontrail > 0)
	_trace(bad, 1059)
	# C5. the drawn surface: ground_y on the trail / a street is the ribbon's top, not the terrain under it
	var tl: PackedVector2Array = w._passes.filter(func(P): return P[0] == "trail").front()[1][0]
	var tq: Vector2 = (tl[0] + tl[1]) / 2.0
	var lift_t: float = w.ground_y(tq) - w.surface_y(tq)
	print("surface: ground_y - terrain on the trail %.3f (Y.trail %.2f), lift_at on a street %.2f" % [lift_t, w.Y.trail, w.lift_at(ms)])
	bad += int(absf(lift_t - w.Y.trail) > 0.01 and w._on_bridge(tq) < 0)
	_trace(bad, 1065)
	# C10. SRT railbed: 20 m-window grades along the trail outside the exceptions (Willard St approach, the Paperclip),
	# water (+15 m, bridges), street crossings (+25 m, at grade) and the falls (170 m: the gorge and its paths, natural by design): p99 <= 4 %, max <= 20 %
	var rb = JSON.parse_string(FileAccess.get_file_as_string("res://data/railbed.json")) if FileAccess.file_exists("res://data/railbed.json") else null
	var gr := []
	var steep := {}  # b36 diagnostics: 250 m cell -> windows over 4 %
	var worst := [0.0, Vector2.ZERO]
	for rl0 in (rb.get("lines", []) if rb else []):  # the graded chains (tools/osm railbed_grade)
		var line := PackedVector2Array(rl0.map(func(q): return Vector2(q[0], q[1])))
		# Carry the station across vertices. Restarting every segment made
		# ten steps as short as 15 m, and discarded the tightest bends.
		var pts := PackedVector2Array()
		var next := 0.0
		for i in line.size() - 1:
			var length := line[i].distance_to(line[i + 1])
			while next < length:
				pts.append(line[i].lerp(line[i + 1], next / length))
				next += 2.0
			next -= length
		var heights := PackedFloat32Array()
		for p in pts:
			if not _grade_ok(w, p, rb):
				heights.append(NAN)
				continue
			var h: float = w.ground_y(p, true)
			bad += int(not is_finite(h))
			heights.append(h)
		for i in range(pts.size() - 10):
			if is_nan(heights[i]) or is_nan(heights[i + 10]): continue
			var a := pts[i]
			var g := absf(heights[i + 10] - heights[i]) / 20.0
			gr.append(g)
			if g > 0.04:
				var ck := Vector2i((a / 250.0).floor()) * 250
				steep[ck] = steep.get(ck, 0) + 1
			if g > worst[0]:
				worst = [g, a]
	gr.sort()
	var p99: float = gr[int(gr.size() * 0.99)] if gr else 1.0
	var p50: float = gr[gr.size() / 2] if gr else 1.0
	print("railbed: %d trail windows (20 m), grade p50 %.2f %% p99 %.2f %% max %.1f %% at %s; exceptions %s" % [gr.size(), p50 * 100, p99 * 100, worst[0] * 100, worst[1].snappedf(1),
		rb.except.map(func(e): return e.name) if rb else "railbed.json missing"])
	var sk := steep.keys()
	sk.sort_custom(func(x, y): return steep[x] > steep[y])
	print("railbed: windows over 4 %% by 250 m cell: %s" % [sk.slice(0, 10).map(func(k): return "%s=%d%s" % [k, steep[k], "" if w.FOCUS.contains(Vector2(k) + Vector2(125, 125)) else " (outside FOCUS)"])])
	bad += int(rb == null or gr.size() < 5000 or p99 > 0.04 or worst[0] > 0.2)
	_trace(bad, 1097)
	# C11. the carved river never under a street or the trail: every car path point and trail point within 25 m of the
	# river stands above the water there. Measure the ribbon and its deck, including the water beneath bridges.
	var below := []
	var nchk := 0
	var rgrid := {}  # 32 m cell -> river segments
	for rl: PackedVector2Array in w._river_lines:
		for i in rl.size() - 1:
			# A single segment can span many cells between survey points.
			var lo: Vector2i = w._cell(rl[i].min(rl[i+1]))
			var hi: Vector2i = w._cell(rl[i].max(rl[i+1]))
			for x in range(lo.x, hi.x + 1):
				for z in range(lo.y, hi.y + 1):
					rgrid.get_or_add(Vector2i(x, z), []).append([rl[i], rl[i + 1]])
	for r in w._passes.filter(func(P): return P[0].begins_with("roads_") or P[0] == "main_st" or P[0] == "trail"):
		for li in r[1].size():
			var line: PackedVector2Array = r[1][li]
			for q in line:
				var best := INF
				var wy := 0.0
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						for sg in rgrid.get(w._cell(q) + Vector2i(dx, dz), []):
							var c := Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])
							if c.distance_to(q) < best:
								best = c.distance_to(q)
								wy = -INF if w.river_piece_cut(sg[0], sg[1], c, w.RIVER_CUT_PIECE) else w.river_water_y(sg[0], sg[1], c)
				if best > 25.0 or w._in_falls(q):
					continue
				nchk += 1
				var y: float = w.ground_y(q, r[0] == "trail")
				if r[0].begins_with("roads_") and r[5][li] < -0.5:
					y = w.bridge_deck_top(q)
				if not is_finite(y) or y < wy:
					below.append("%s %s ground %.2f water %.2f terrain %.2f" % [r[0], q.snappedf(0.1), y, wy, w.terrain.height(q.x, q.y)])
	print("river: %d street / trail points within 25 m of the Reedy, below its water %d %s; river ribbon gaps under street crossings %d" % [nchk, below.size(), below.slice(0, 6), w.river_gaps])
	bad += int(nchk < 50 or below.size() > 0 or w.river_gaps == 0)
	_trace(bad, 1125)
	# B. street and trail meshes in 64 m pieces below Ultra
	var pieces := w.find_children("streets_s*", "MeshInstance3D", true, false).size()
	print("split: %d street pieces (SPLIT_M %.0f m), quality %s" % [pieces, w.SPLIT_M, w.fx_quality])
	bad += int(w.fx_quality != "Ultra" and pieces == 0)
	_trace(bad, 1129)
	# C15. lobbies behind storefront / warehouse doors; a point inside a footprint spawns outside it
	var inside := Vector2.INF
	for k in w.bld_grid:
		for poly in w.bld_grid[k]:
			if w._area(poly) > 200.0 and w._area(poly) < 2000.0:
				inside = w._centroid(poly)
				break
		if inside != Vector2.INF:
			break
	var sp: Vector2 = w.safe_spawn(inside)
	var shops: int = w.stats.get("storefronts", 0)   # every built storefront has its lobby; since 2.66.1 most of downtown are models of their own
	print("doors: %d lobbies; safe spawn from %s -> %s (in a footprint: %s)" % [w.lobbies.size(), inside.snappedf(0.1), sp.snappedf(0.1), not w._poly_at(sp).is_empty()])
	bad += int(shops == 0 or w.lobbies.size() < shops or not w._poly_at(sp).is_empty())
	_trace(bad, 1141)
	return bad

func _grade_ok(w: Node3D, p: Vector2, rb) -> bool:  # a railbed sample point outside the authored exceptions
	if rb == null or (w.falls != null and p.distance_to(Vector2(w.falls.origin.x, w.falls.origin.z)) < 170.0):
		return false  # the falls: the gorge's own ground (glb, natural round it)
	for e in rb.except:
		var c := Vector2(e.c[0], e.c[1])
		if p.distance_to(c) < e.r + 80.0 and not (e.side == "north" and p.y > c.y + 20.0):
			return false
	for rl: PackedVector2Array in w._river_lines:
		for i in rl.size() - 1:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, rl[i], rl[i + 1])) < 7.5 + 15.0:
				return false
	for e in w._cws(w._gcell(p)):
		if e[3] != "zone" and p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2] + 25.0:
			return false
	return true


var _last_bad := {}  # world-content round: which assertion group failed (a "BAD at line N" line per new failure)
func _trace(b: int, line: int):
	var k := str(get_stack()[1].function) if get_stack().size() > 1 else ""
	if b > int(_last_bad.get(k, 0)):
		print("BAD at check_world.gd:%d (%d so far in %s)" % [line, b, k])
	_last_bad[k] = b
