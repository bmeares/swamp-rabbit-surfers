# Pop-in probe for the benchmark (bench.gd --bench-popin; docs/PERF-b32-deck.md). Render-independent: it reads the world's
# own state (streamed tiles, MultiMesh cells, visibility ranges, the far layer, downtown tiles, landmark glbs) and decides
# per object whether some draw layer shows it, the way RenderingServer's visibility-range check does (camera distance to
# the instance's world AABB centre, begin <= d < end; hysteresis margins ignored). Each sample compares the drawn set with
# the previous one:
#   pop_in   drawn now, not drawn before, and it was already inside the previous view cone within D m
#   pop_out  drawn before, not drawn now, and it is inside the current view cone within D m
# (a tree that swaps LOD0 -> LOD1 -> card is still drawn: not a pop). Objects: trees (every cell layer), buildings (tile box
# meshes, storefront / house / mill kits, downtown model, far proxies), props, landmarks.
extends RefCounted

const D := 700.0
const BANDS := [100.0, 250.0, 450.0, 700.0]
const CLASSES := ["tree", "building", "prop", "landmark"]

var world: Node
var samples := 0
var pops := {}        # class -> band index -> {"in": n, "out": n}
var series := []      # per sample: [t, pos, drawn in view per class]
var worst := []       # the largest single-sample pop counts: [count, t, pos, class, band, kind]
var _prev := {}       # Vector3i key -> class index
var _prev_cam := Transform3D()
var _prev_ok := false
var _mm_pos := {}     # MultiMeshInstance3D id -> [class index, PackedVector2Array positions] (non-tree layers)
var _tile_idx := {}   # tile key -> {mmi name: [spec index, idx]}
var _tree_cells := {} # Vector2i 64 m cell -> PackedVector2Array tree positions (synthetic + inventory + forest)
var _forest_done := {}
var _hfov := 1.6
var cost_ms := 0.0
var draws := {}      # bucket -> [sum, max, n] of estimated opaque draws (visible surfaces in the view cone), every 4th sample
var _gis: Array = []
var _gis_t := -1
var _src := {}       # key -> what drew it (buildings / props / landmarks), for pop_src
var pop_src := {}    # "class|source" -> pop-ins

func _mark(now: Dictionary, key: Vector3i, cls: int, src: String) -> void:
	now[key] = cls
	_src[key] = src

func _init(w: Node) -> void:
	world = w
	for c in CLASSES:
		pops[c] = []
		for b in BANDS:
			pops[c].append({"in": 0, "out": 0})
	# synthetic + inventory trees: every tree-category spec, bucketed by 64 m cell (deduplicated by position)
	var seen := {}
	for spec: Array in world._specs:
		if spec[2] != "trees":
			continue
		for t: Transform3D in spec[8]:
			var key := Vector2i(roundi(t.origin.x * 2.0), roundi(t.origin.z * 2.0))
			if seen.has(key):
				continue
			seen[key] = true
			var c := Vector2i(floori(t.origin.x / 64.0), floori(t.origin.z / 64.0))
			if not _tree_cells.has(c):
				_tree_cells[c] = PackedVector2Array()
			_tree_cells[c].append(Vector2(t.origin.x, t.origin.z))

func _forest(k: Vector2i) -> void:  # a tile's lazy forest, as the world generates it (deterministic per tile)
	if _forest_done.has(k):
		return
	_forest_done[k] = true
	if not world.has_method("_forest_gen"):
		return
	var g: Array = world._forest_gen(k)
	for id in g[0]:
		for t: Transform3D in g[0][id]:
			var c := Vector2i(floori(t.origin.x / 64.0), floori(t.origin.z / 64.0))
			if not _tree_cells.has(c):
				_tree_cells[c] = PackedVector2Array()
			_tree_cells[c].append(Vector2(t.origin.x, t.origin.z))

static func _drawn(g: GeometryInstance3D, center: Vector3, cam: Vector3) -> bool:
	if not g.is_visible_in_tree():
		return false
	var d := cam.distance_to(center)
	if g.visibility_range_end > 0.0 and d >= g.visibility_range_end:
		return false
	return d >= g.visibility_range_begin

func _in_view(cam: Transform3D, p: Vector2, max_d: float) -> int:  # band index, -1 outside the cone / beyond D
	var o := Vector2(cam.origin.x, cam.origin.z)
	var d := o.distance_to(p)
	if d > max_d:
		return -1
	if d > 4.0:
		var f := Vector2(-cam.basis.z.x, -cam.basis.z.z).normalized()
		if absf(f.angle_to((p - o).normalized())) > _hfov * 0.5 + 0.05:
			return -1
	for i in BANDS.size():
		if d < BANDS[i]:
			return i
	return -1

func _mm_positions(m: MultiMeshInstance3D, tile_key: Vector2i) -> Array:
	var id := m.get_instance_id()
	if _mm_pos.has(id):
		return _mm_pos[id]
	if not _tile_idx.has(tile_key):
		var d := {}
		var e: Array = world._mms.get(tile_key, [])
		for i in range(0, e.size(), 3):
			var spec: Array = world._specs[e[i]]
			var cell: Vector2i = e[i + 1]
			d["%s_%d_%d" % [spec[0], cell.x, cell.y]] = [e[i], e[i + 2]]
		_tile_idx[tile_key] = d
	var hit = _tile_idx[tile_key].get(String(m.name))
	var res := [-1, PackedVector2Array(), Vector3.ZERO]
	if hit != null:
		var spec: Array = world._specs[hit[0]]
		var cat: String = spec[2]
		var cls := 1 if cat in ["buildings", "houses", "mills"] else (2 if cat == "props" else -1)
		var ts: Array = spec[8]
		var pts := PackedVector2Array()
		var box := AABB()
		var mesh: Mesh = m.multimesh.mesh if m.multimesh else null
		var mb: AABB = mesh.get_aabb() if mesh else AABB()
		var src: Array = world._mm_src.get(m.get_meta("src", ""), [])
		var mt: Transform3D = src[1] if src.size() > 1 else Transform3D()
		var first := true
		for i: int in hit[1]:
			var t: Transform3D = ts[i]
			pts.append(Vector2(t.origin.x, t.origin.z))
			var b: AABB = (t * mt) * mb
			box = b if first else box.merge(b)
			first = false
		res = [cls, pts, box.get_center()]
	_mm_pos[id] = res
	return res

func sample(t: float, cam: Transform3D, fov_deg: float) -> void:
	var t0 := Time.get_ticks_usec()
	var cp := cam.origin
	var vfov := deg_to_rad(fov_deg)
	_hfov = 2.0 * atan(tan(vfov * 0.5) * 1.6)  # 1280 x 800
	var now := {}  # key -> class index
	var tree_cells := {}  # Vector3i(cell x, cell y, size) of drawn tree layers
	for k: Vector2i in world.tiles:
		var tile: Node3D = world.tiles[k]
		if Vector2(k * 256 + Vector2i(128, 128)).distance_to(Vector2(cp.x, cp.z)) > D + 400.0:
			continue
		_forest(k)
		for g in tile.get_children():
			if g is MultiMeshInstance3D:
				var mm: MultiMesh = g.multimesh
				if mm == null:
					continue
				var nm := String(g.name)
				if nm.begins_with("nature_") and mm.custom_aabb.size != Vector3.ZERO:
					if _drawn(g, mm.custom_aabb.get_center(), cp):
						var parts := nm.rsplit("_", true, 2)
						var cs := roundi(mm.custom_aabb.size.x - 24.0)
						tree_cells[Vector3i(int(parts[1]), int(parts[2]), cs)] = true
					continue
				var info := _mm_positions(g, k)
				if info[0] < 0:
					continue
				var c: Vector3 = mm.custom_aabb.get_center() if mm.custom_aabb.size != Vector3.ZERO else info[2]
				if _drawn(g, c, cp):
					for p: Vector2 in info[1]:
						_mark(now, Vector3i(info[0], roundi(p.x * 2.0), roundi(p.y * 2.0)), info[0], "mm:" + String(g.name).rsplit("_", true, 2)[0])
			elif g is MeshInstance3D and String(g.name).begins_with("buildings"):
				if _drawn(g, g.global_transform * g.get_aabb().get_center(), cp):
					_tile_buildings(k, now)
	# the far layer (world_builder far proxies, if present): one node per tile, drawn while the tile is not built
	var ff = world.get("far_field")
	var far = ff.nodes if ff != null else null
	if far is Dictionary:
		for k: Vector2i in far:
			var n: Node3D = far[k]
			if not is_instance_valid(n) or not n.is_visible_in_tree():
				continue
			for g in n.get_children():
				if not g is GeometryInstance3D:
					continue
				var ctr: Vector3
				if g is MultiMeshInstance3D and g.multimesh.custom_aabb.size != Vector3.ZERO:
					ctr = g.multimesh.custom_aabb.get_center()
				elif g.custom_aabb.size != Vector3.ZERO:
					ctr = g.global_transform * g.custom_aabb.get_center()
				else:
					ctr = g.global_transform * g.get_aabb().get_center()
				if not _drawn(g, ctr, cp):
					continue
				if g.has_meta("far_trees"):
					_forest(k)
					for c64 in _cells_of_tile(k):
						tree_cells[Vector3i(c64.x, c64.y, 64)] = true
				elif g.has_meta("far_dt"):
					for b in world.dt_tiles[k].b:
						_mark(now, Vector3i(1, roundi(float(b.position[0]) * 2.0), roundi(float(b.position[2]) * 2.0)), 1, "fardt")
				elif g.has_meta("kit_far"):
					var cat := String(g.name).trim_prefix("buildings_kitfar_").rsplit("_", true, 2)[0]
					var e: Array = world._mms.get(k, [])
					for i in range(0, e.size(), 3):
						var spec: Array = world._specs[e[i]]
						if spec[2] != cat:
							continue
						for ix: int in e[i + 2]:
							var kx: Transform3D = spec[8][ix]
							_mark(now, Vector3i(1, roundi(kx.origin.x * 2.0), roundi(kx.origin.z * 2.0)), 1, "farkit")
				elif g.has_meta("far_buildings"):
					_tile_buildings(k, now)
					for p: Vector2 in g.get_meta("far_buildings"):
						_mark(now, Vector3i(1, roundi(p.x * 2.0), roundi(p.y * 2.0)), 1, "farbox")
	if ff != null:
		for sk in ff.snodes:
			var m: MeshInstance3D = ff.snodes[sk]
			if is_instance_valid(m) and m.mesh and _drawn(m, m.global_transform * m.get_aabb().get_center(), cp):
				for tk: Vector2i in m.get_meta("far_box_tiles", []):
					_tile_buildings(tk, now)
	# trees: every tree inside a drawn layer cell
	for c: Vector3i in tree_cells:
		var n64 := maxi(1, c.z / 64)
		for dx in n64:
			for dz in n64:
				var cc := Vector2i(c.x * n64 + dx, c.y * n64 + dz)
				for p: Vector2 in _tree_cells.get(cc, PackedVector2Array()):
					now[Vector3i(0, roundi(p.x * 2.0), roundi(p.y * 2.0))] = 0
	# downtown model: a tile's buildings are drawn if any mesh of its near / far node passes its range
	for k: Vector2i in world.dt_shown:
		var e: Array = world.dt_shown[k]
		var node: Node3D = e[1]
		if not is_instance_valid(node):
			continue
		var any := false
		for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
			var bx: AABB = g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb()
			if g is MeshInstance3D and g.mesh and _drawn(g, g.global_transform * bx.get_center(), cp):
				any = true
				break
		if any:
			for b in world.dt_tiles[k].b:
				_mark(now, Vector3i(1, roundi(float(b.position[0]) * 2.0), roundi(float(b.position[2]) * 2.0)), 1, "dt")
	# landmark glbs
	for e: Array in world._glbs:
		var node: Node3D = e[0]
		if not is_instance_valid(node) or e[1].is_empty():
			continue
		var any := false
		for kid in e[1]:
			if not is_instance_valid(kid):
				continue
			for g: GeometryInstance3D in ([kid] if kid is GeometryInstance3D else []) + kid.find_children("*", "GeometryInstance3D", true, false):
				if g is MeshInstance3D and g.mesh and _drawn(g, g.global_transform * g.get_aabb().get_center(), cp):
					any = true
					break
			if any:
				break
		if any:
			var p := node.global_position if node.is_inside_tree() else node.position
			_mark(now, Vector3i(3, roundi(p.x * 2.0), roundi(p.z * 2.0)), 3, "lm")
	# compare
	var in_view := [0, 0, 0, 0]
	var counts := {}  # "cls|band|in/out" -> n
	for key: Vector3i in now:
		var p := Vector2(key.y * 0.5, key.z * 0.5)
		var b := _in_view(cam, p, D)
		if b >= 0:
			in_view[now[key]] += 1
		if _prev_ok and not _prev.has(key):
			var bp := _in_view(_prev_cam, p, D)
			if bp >= 0:
				var ck := "%d|%d|in" % [now[key], bp]
				counts[ck] = counts.get(ck, 0) + 1
				var sk := "%s|%s|%s" % [CLASSES[now[key]], _src.get(key, "tree"), BANDS[bp]]
				pop_src[sk] = pop_src.get(sk, 0) + 1
	if _prev_ok:
		for key: Vector3i in _prev:
			if now.has(key):
				continue
			var p := Vector2(key.y * 0.5, key.z * 0.5)
			var b := _in_view(cam, p, D)
			if b >= 0:
				var ck := "%d|%d|out" % [_prev[key], b]
				counts[ck] = counts.get(ck, 0) + 1
	for ck: String in counts:
		var s := ck.split("|")
		pops[CLASSES[int(s[0])]][int(s[1])][s[2]] += counts[ck]
		worst.append([counts[ck], snappedf(t, 0.01), "%d,%d" % [roundi(cp.x), roundi(cp.z)], CLASSES[int(s[0])], "<%d m" % BANDS[int(s[1])], s[2]])
	if worst.size() > 200:
		worst.sort_custom(func(a, b): return a[0] > b[0])
		worst.resize(60)
	if samples % 4 == 0:
		_count_draws(cam)
	series.append([snappedf(t, 0.01), "%d,%d" % [roundi(cp.x), roundi(cp.z)], in_view])
	_prev = now
	_prev_cam = cam
	_prev_ok = true
	samples += 1
	cost_ms += (Time.get_ticks_usec() - t0) / 1000.0

static func _bucket(n: String) -> String:
	if n.begins_with("nature_far"):
		return "far_trees"
	if n.begins_with("nature_"):
		return "tile_trees_grass"
	if n.begins_with("buildings_far") or n.begins_with("buildings_kitfar"):
		return "far_buildings"
	if n.begins_with("buildings"):
		return "tile_buildings"
	if n.begins_with("props"):
		return "props"
	if n.begins_with("storefront") or n.begins_with("kitlod1_") or n.begins_with("house") or n.begins_with("mill") or n.begins_with("sf") or n.begins_with("door") or n.begins_with("warehouse") or n.begins_with("townhouse") or n.begins_with("wsign") or n.begins_with("musign"):
		return "kits"
	return "other"

# Estimated draws: every visible GeometryInstance3D of the world whose range passes and whose AABB touches the view cone,
# one per surface (no shadow / depth pre-pass passes). Bucketed by name.
func _count_draws(cam: Transform3D) -> void:
	var cp := cam.origin
	var f := Vector2(-cam.basis.z.x, -cam.basis.z.z).normalized()
	var per := {}
	for g: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree():
			continue
		var box: AABB
		var surf := 1
		if g is MultiMeshInstance3D:
			if g.multimesh == null or g.multimesh.mesh == null or g.multimesh.instance_count == 0:
				continue
			box = g.multimesh.custom_aabb if g.multimesh.custom_aabb.size != Vector3.ZERO else g.get_aabb()
			if box.size == Vector3.ZERO and g.has_meta("center"):  # headless: no instance AABB; the mean origin, a 64 m box
				box = AABB(g.get_meta("center") - Vector3(32, 0, 32), Vector3(64, 20, 64))
			surf = g.multimesh.mesh.get_surface_count()
		elif g is MeshInstance3D:
			if g.mesh == null:
				continue
			box = g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb()
			surf = g.mesh.get_surface_count()
		else:
			continue
		box = g.global_transform * box
		var c := box.get_center()
		if not _drawn(g, c, cp):
			continue
		var d := Vector2(c.x - cp.x, c.z - cp.z)
		var r := box.size.length() * 0.5
		if d.length() > r:
			var ang := absf(f.angle_to(d.normalized()))
			if ang - atan(r / d.length()) > _hfov * 0.5:
				continue
		var b := _bucket(String(g.name))
		if b == "tile_buildings":
			b += ":" + String(g.get_parent().name).get_slice("_", 0) + ":" + String(g.name).get_slice("_", 1)
		per[b] = per.get(b, 0) + surf
	var tot := 0
	for b in per:
		tot += per[b]
		var e: Array = draws.get_or_add(b, [0, 0, 0])
		e[0] += per[b]
		e[1] = maxi(e[1], per[b])
	per["total"] = tot
	var et: Array = draws.get_or_add("total", [0, 0, 0])
	et[0] += tot
	et[1] = maxi(et[1], tot)
	draws["_n"] = draws.get("_n", 0) + 1

func _cells_of_tile(k: Vector2i) -> Array:
	var out := []
	for dx in 4:
		for dz in 4:
			out.append(Vector2i(k.x * 4 + dx, k.y * 4 + dz))
	return out

func _tile_buildings(k: Vector2i, now: Dictionary) -> void:
	var b = world._bspecs.get(k)
	if b is Dictionary:
		var off: PackedInt32Array = b.off
		var pts: PackedVector2Array = b.pts
		for i in off.size() - 1:
			var c := Vector2.ZERO
			for j in range(off[i], off[i + 1]):
				c += pts[j]
			c /= maxf(1.0, off[i + 1] - off[i])
			_mark(now, Vector3i(1, roundi(c.x * 2.0), roundi(c.y * 2.0)), 1, "box")
	elif b is Array:
		for e in b:
			var c := Vector2.ZERO
			for q: Vector2 in e[0]:
				c += q
			c /= maxf(1.0, e[0].size())
			_mark(now, Vector3i(1, roundi(c.x * 2.0), roundi(c.y * 2.0)), 1, "box")

func _draws_out() -> Dictionary:
	var n: int = draws.get("_n", 0)
	var o := {}
	for b in draws:
		if b != "_n":
			o[b] = {"avg": snappedf(float(draws[b][0]) / maxf(1, n), 0.1), "max": draws[b][1]}
	return o

func result() -> Dictionary:
	var tot := {}
	for c in CLASSES:
		var o := {}
		for i in BANDS.size():
			o["<%d m" % BANDS[i]] = pops[c][i]
		tot[c] = o
	var sum_in := 0
	var sum_out := 0
	var near_sum := 0
	for c in CLASSES:
		for i in BANDS.size():
			sum_in += pops[c][i]["in"]
			sum_out += pops[c][i]["out"]
			if i <= 1:
				near_sum += pops[c][i]["in"] + pops[c][i]["out"]
	worst.sort_custom(func(a, b): return a[0] > b[0])
	return {"samples": samples, "D_m": D, "pops": tot, "pop_in_total": sum_in, "pop_out_total": sum_out, "pops_within_250m": near_sum,
		"pop_src": pop_src, "draws_est": _draws_out(), "probe_ms_avg": snappedf(cost_ms / maxf(1, samples), 0.1), "worst": worst.slice(0, 40), "series": series}
