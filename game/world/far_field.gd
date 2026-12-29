# Far field (b32, docs/PERF-b32-deck.md): cheap stand-ins for the streamed tiles between the tile stream radius and the
# horizon, so nothing appears or vanishes at the stream edge (it was 330 m on Basic, 450 m on the Deck's Low tier: whole
# blocks of buildings and trees popped in inside the view while riding). Per 256 m tile within `radius`:
#   trees      every tree's far impostor card (the same mesh, material and transform as the tile's own "_far_card" layer),
#              one MultiMesh per card family, measured from the tile box: from 0 while the tile is not built, else from
#              world.far_card_end() (the built tile's own far cards reach FAR_TREE_LAP past that: identical cards overlap,
#              no gap). Saves the built tiles' 128 m card cells beyond 520 m (draw calls).
#   buildings  the tile's footprint boxes, made by world_builder._box exactly as the tile's own "buildings" mesh (same
#              material, windows at night): shown while the tile is not built (identical geometry: an invisible swap)
#   kits       storefront / house / mill modules as boxes of their visual bounds, one mesh per category, measured from the
#              same cell box as the modules' MultiMeshes (world_builder._cell_box): while the tile is built they begin where
#              the modules' last tier ends (no gap, no overlap); while it is not, from 0
# The tile data are read on a worker (forest generation, boxes, instance buffers); the main thread only makes one tile's
# nodes per frame. Not on servers, phones or the web (unmeasured there), nor where the stream radius already reaches it.
extends Node3D

const HYST := 200.0
const MAX_JOBS := 2
const KIT_COL := {"houses": Color("#CDB79A"), "mills": Color("#9C5440"), "buildings": Color("#A8664F")}
const PART_PREFIXES := ["sf", "door", "wsign", "musign"]
const DT_COL := Color("#B9B0A3")

var w: Node3D
var radius := 900.0
var nodes := {}    # Vector2i tile -> Node3D
var snodes := {}   # Vector2i 512 m super-cell -> MeshInstance3D of its four tiles' footprint boxes (always drawn: identical to the
                   # tiles' own box meshes where those are built, so the double draw is invisible; 1 draw per 4 tiles)
const SUPER := 512.0
var done := {}     # Vector2i tile -> true while the tile itself is fully built
var _jobs := {}    # Vector2i -> [task id, out Array]
var _want := []
var _plan_t := 0.0
var _dims := {}    # glb path -> AABB of the module (local), for the kit boxes
var _cat_dims := {}  # catalog module name -> AABB
var stats := {"made": 0, "freed": 0, "trees": 0, "boxes": 0, "kits": 0, "families": 0, "array": false}
# One draw for all of a tile's far cards: every impostor card family is a layer of two texture arrays (impostor_far.gdshader).
var _fam_mats: Array = []      # layer -> the family's own impostor ShaderMaterial (its uniforms are copied each second)
var _layer_of_mat := {}        # material instance id -> layer
var _layer_of_fam := {}        # forest card family -> layer
var _combined: ShaderMaterial = null  # null: texture formats differ, per-family MultiMeshes as before
var _tex_ids := []
var _sync_t := 0.0

func _init(world: Node3D, r: float) -> void:
	w = world
	radius = r
	name = "far_field"
	for k: Vector2i in w._built:
		if w._cur.is_empty() or w._cur.k != k:
			done[k] = true
	_load_catalogs()
	_families()

func _families() -> void:
	w._tree_tables()
	var mats := []
	for spec: Array in w._specs:
		if String(spec[0]).ends_with("_far_card") and spec[5] is ShaderMaterial and not mats.has(spec[5]):
			mats.append(spec[5])
	for fam in w._tt_famcard:
		var imp: Array = w._impostor_once(w._tt_famcard[fam][0])
		if imp and imp[1] is ShaderMaterial:
			if not mats.has(imp[1]):
				mats.append(imp[1])
			_layer_of_fam[fam] = mats.find(imp[1])
	if mats.size() > 16:
		_layer_of_fam.clear()
		return
	_fam_mats = mats
	for i in mats.size():
		_layer_of_mat[mats[i].get_instance_id()] = i
	stats.families = mats.size()
	_sync_arrays()

static func _array_of(texs: Array) -> Texture2DArray:
	var imgs: Array[Image] = []
	for t in texs:
		var im: Image = t.get_image() if t is Texture2D else null
		if im == null:
			return null
		if not imgs.is_empty() and (im.get_size() != imgs[0].get_size() or im.get_format() != imgs[0].get_format() or im.has_mipmaps() != imgs[0].has_mipmaps()):
			return null
		imgs.append(im)
	var arr := Texture2DArray.new()
	return arr if arr.create_from_images(imgs) == OK else null

# The families' atlases into the arrays (again when a season swaps an atlas), and their uniforms every call.
func _sync_arrays() -> void:
	if _fam_mats.is_empty():
		return
	var al := []
	var nm := []
	var ids := []
	for m: ShaderMaterial in _fam_mats:
		al.append(m.get_shader_parameter("albedo_tex"))
		nm.append(m.get_shader_parameter("normal_tex"))
		ids.append([al[-1].get_instance_id() if al[-1] else 0, nm[-1].get_instance_id() if nm[-1] else 0])
	if ids != _tex_ids:
		_tex_ids = ids
		var a := _array_of(al)
		var n := _array_of(nm)
		if a == null or n == null:
			if _combined == null:
				_layer_of_mat.clear()  # per-family MultiMeshes (tiles made from now on)
				_layer_of_fam.clear()
				stats.array = false
				return
		else:
			if _combined == null:
				_combined = ShaderMaterial.new()
				_combined.shader = load("res://world/impostor_far.gdshader")
			_combined.set_shader_parameter("albedo_arr", a)
			_combined.set_shader_parameter("normal_arr", n)
			stats.array = true
	if _combined == null:
		return
	var frames := []
	var tints := []
	var desats := []
	for m: ShaderMaterial in _fam_mats:
		frames.append(Vector4(float(m.get_shader_parameter("frame_w")), float(m.get_shader_parameter("frame_h")), float(m.get_shader_parameter("center_h")), float(m.get_shader_parameter("alpha_cut"))))
		var tint = m.get_shader_parameter("season_tint")
		var c: Color = tint if tint is Color else Color.WHITE
		var mix = m.get_shader_parameter("tint_mix")
		tints.append(Vector4(c.r, c.g, c.b, float(mix) if mix != null else 0.0))
		var de = m.get_shader_parameter("desat")
		desats.append(float(de) if de != null else 0.0)
	while frames.size() < 16:
		frames.append(Vector4(1, 1, 0, 0.5))
		tints.append(Vector4(1, 1, 1, 0))
		desats.append(0.0)
	_combined.set_shader_parameter("frames", frames)
	_combined.set_shader_parameter("tints", tints)
	_combined.set_shader_parameter("desats", desats)
	var vv = _fam_mats[0].get_shader_parameter("variety") if not _fam_mats.is_empty() else null  # b40: CANOPY's per-tree spread
	_combined.set_shader_parameter("variety", float(vv) if vv != null else 0.0)

func set_built(k: Vector2i, on: bool) -> void:
	if on:
		done[k] = true
	else:
		done.erase(k)
	var n: Node3D = nodes.get(k)
	if n:
		_apply_state(k, n)

func _apply_state(k: Vector2i, n: Node3D) -> void:
	var built := done.has(k)
	for g in n.get_children():
		if g.has_meta("far_dt"):
			continue  # static: begins where the downtown far tile ends
		if g.has_meta("kit_end"):
			g.visibility_range_begin = float(g.get_meta("kit_end")) if built else 0.0
		elif g.has_meta("tree_begin"):
			g.visibility_range_begin = float(g.get_meta("tree_begin")) if built else 0.0
		else:
			g.visible = not built

func step(focus: Array, dt: float) -> void:
	_sync_t -= dt
	if _sync_t <= 0.0:
		_sync_t = 1.0
		_sync_arrays()  # season tints / seasonal atlases follow the families' own materials
	_plan_t -= dt
	if _plan_t <= 0.0:
		_plan_t = 0.5
		_plan(focus)
	for k: Vector2i in _jobs.keys():
		var j: Array = _jobs[k]
		if WorkerThreadPool.is_task_completed(j[0]):
			WorkerThreadPool.wait_for_task_completion(j[0])
			_jobs.erase(k)
			if j.size() > 2:  # a super-cell's boxes
				var sc := Vector2i(k.x - 1000000, k.y)
				if _s_dist(sc, focus) < radius + HYST:
					_make_boxes(sc, j[1])
			elif _in_range(k, focus, radius + HYST):
				_make(k, j[1])
			return  # one tile's nodes a frame
	while _jobs.size() < MAX_JOBS and not _want.is_empty():
		var e: Array = _want.pop_front()
		var k: Vector2i = e[1]
		var out := []
		if e[2]:
			var sk := Vector2i(k.x + 1000000, k.y)  # super-cell jobs share _jobs under an offset key
			if snodes.has(k) or _jobs.has(sk):
				continue
			_jobs[sk] = [WorkerThreadPool.add_task(_boxes_job.bind(k, out), false, "far boxes"), out, true]
			continue
		if nodes.has(k) or _jobs.has(k):
			continue
		var kits := _kit_specs(k)
		_jobs[k] = [WorkerThreadPool.add_task(_job.bind(k, kits, out), false, "far tile"), out]

func _in_range(k: Vector2i, focus: Array, r: float) -> bool:
	return w._tile_dist(k, focus) < r

func _s_dist(s: Vector2i, focus: Array) -> float:
	var sk := Vector2i(s.x - 1000000, s.y) if s.x > 500000 else s
	var rect := Rect2(Vector2(sk) * SUPER, Vector2.ONE * SUPER)
	var d := INF
	for p: Vector2 in focus:
		d = minf(d, p.distance_to(p.clamp(rect.position, rect.end)))
	return d

func _plan(focus: Array) -> void:
	for k: Vector2i in nodes.keys():
		if not _in_range(k, focus, radius + HYST):
			nodes[k].queue_free()
			nodes.erase(k)
			stats.freed += 1
	for s: Vector2i in snodes.keys():
		if _s_dist(s, focus) > radius + HYST:
			snodes[s].queue_free()
			snodes.erase(s)
	_want.clear()
	var seen := {}
	for p: Vector2 in focus:
		var lo: Vector2i = w._tkey(p - Vector2.ONE * radius)
		var hi: Vector2i = w._tkey(p + Vector2.ONE * radius)
		for tx in range(lo.x, hi.x + 1):
			for tz in range(lo.y, hi.y + 1):
				var k := Vector2i(tx, tz)
				if seen.has(k) or nodes.has(k) or _jobs.has(k) or not w._later.has(k):
					continue
				seen[k] = true
				var d: float = w._tile_dist(k, focus)
				if d < radius:
					_want.append([d, k, false])
		var slo := Vector2i((p - Vector2.ONE * radius) / SUPER) - Vector2i.ONE
		var shi := Vector2i((p + Vector2.ONE * radius) / SUPER) + Vector2i.ONE
		for sx in range(slo.x, shi.x + 1):
			for sz in range(slo.y, shi.y + 1):
				var s := Vector2i(sx, sz)
				if seen.has(-s - Vector2i(7777777, 0)) or snodes.has(s) or _jobs.has(Vector2i(s.x + 1000000, s.y)):
					continue
				seen[-s - Vector2i(7777777, 0)] = true
				var ds := _s_dist(s, focus)
				if ds < radius:
					_want.append([ds, s, true])
	_want.sort_custom(func(a, b): return a[0] < b[0])
	if not _want.is_empty():
		w._tree_tables()  # the forest's species tables (main thread, once)

# --- kit dimensions (main thread) ----------------------------------------------------------------------------------

func _load_catalogs() -> void:
	for f in ["house_catalog.json", "mill_catalog.json", "warehouse_catalog.json", "storefront_catalog.json", "neighborhood_civic_catalog.json"]:
		var path: String = "res://assets/v2/buildings/" + f
		if not FileAccess.file_exists(path):
			continue
		var j = JSON.parse_string(FileAccess.get_file_as_string(path))
		var mods = j.get("modules", []) if j is Dictionary else j
		if mods is Dictionary:
			mods = mods.values()
		if not mods is Array:
			continue
		for m in mods:
			if not m is Dictionary or not m.has("name"):
				continue
			var vb = m.get("visual_bounds_godot_m", m.get("visual_bounds_m"))
			if vb is Array and vb.size() == 2:
				var a := Vector3(vb[0][0], vb[0][1], vb[0][2])
				var b := Vector3(vb[1][0], vb[1][1], vb[1][2])
				_cat_dims[String(m.name)] = AABB(a, b - a)

func _dims_of(path: String, cat: String) -> AABB:
	if _dims.has(path):
		return _dims[path]
	var box := AABB()
	var key: String = w._mm_key(path, "", null)
	if w._mm_src.has(key):  # the module's mesh is loaded already (a near tile used it)
		var e: Array = w._mm_src[key]
		box = e[1] * e[0].get_aabb()
	else:
		var base := path.get_file().get_basename().trim_suffix("_lod1")
		box = _cat_dims.get(base, AABB())
		if box.size == Vector3.ZERO:
			box = {"houses": AABB(Vector3(-4.5, 0, -6), Vector3(9, 7, 12)), "mills": AABB(Vector3(-12, 0, -8), Vector3(24, 12, 16))}.get(cat, AABB(Vector3(-4, 0, -5), Vector3(8, 10, 10)))
	_dims[path] = box
	return box

# The tile's kit modules for the boxes: [category, AABB, transforms, instance indices] per spec (one tier per module).
func _kit_specs(k: Vector2i) -> Array:
	var out := []
	var tile: Dictionary = w._mms.get(k, {})
	var cells: PackedInt32Array = tile.get("cells", PackedInt32Array())
	for i in range(0, cells.size(), w.MM_STRIDE):
		var spec: Array = w._specs[cells[i]]
		var cat: String = spec[2]
		if not cat in ["buildings", "houses", "mills"]:
			continue
		var n: String = spec[0]
		if not n.begins_with("kitlod1_"):
			if w._hands_over(n) or PART_PREFIXES.any(func(p): return n.begins_with(p)):
				continue  # the LOD1 sibling stands for it / a sign, awning or door
		out.append([cat, _dims_of(spec[1], cat), spec[8], tile.indices.slice(cells[i + 3], cells[i + 4])])
	return out

# --- worker ----------------------------------------------------------------------------------------------------------

func _job(k: Vector2i, kits: Array, out: Array) -> void:
	var groups := {}  # family key -> [card mesh or null, material or null, card id, PackedFloat32Array, count]
	var arr_ok := _combined != null
	var comb := [null, null, "", PackedFloat32Array(), 0]  # every family with an array layer: 12 floats + custom (layer)
	var tile: Dictionary = w._mms.get(k, {})
	var cells: PackedInt32Array = tile.get("cells", PackedInt32Array())
	for i in range(0, cells.size(), w.MM_STRIDE):
		var spec: Array = w._specs[cells[i]]
		var n: String = spec[0]
		if not n.ends_with("_far_card"):
			continue
		var ts: Array = spec[8]
		var layer: int = _layer_of_mat.get(spec[5].get_instance_id(), -1) if arr_ok and spec[5] else -1
		if layer >= 0:
			for j in range(cells[i + 3], cells[i + 4]):
				_put_c(comb, ts[tile.indices[j]], layer)
			continue
		var g: Array = groups.get_or_add(n, [spec[4], spec[5], "", PackedFloat32Array(), 0])
		for j in range(cells[i + 3], cells[i + 4]):
			_put(g, ts[tile.indices[j]])
	var forest_ok: bool = (w._ta.has(k) or w.ArterialCanopy.has_tile(k)) if w._ta_ready else not w._canopy.is_empty()
	if forest_ok:
		var ids: Dictionary = w._forest_gen(k)[0]
		for id: String in ids:
			var sp := id.substr(0, id.rfind("_"))
			var card: Array = w._tt_card.get(sp, [])
			if card.is_empty():
				continue
			var fam := String(card[0]).substr(0, String(card[0]).rfind("_"))
			var kc := 1.0
			if float(w._tt_imp.get(id, -1.0)) > 0.0:
				kc = float(w._tt_imp[id]) / float(card[1])
			var cid: String = w._tt_famcard[fam][0] if w._tt_famcard.has(fam) else String(card[0])
			var layer: int = _layer_of_fam.get(fam, -1) if arr_ok else -1
			if layer >= 0:
				for x: Transform3D in ids[id]:
					_put_c(comb, x if is_equal_approx(kc, 1.0) else x.scaled_local(Vector3.ONE * kc), layer)
				continue
			var g: Array = groups.get_or_add("f:" + fam, [null, null, cid, PackedFloat32Array(), 0])
			for x: Transform3D in ids[id]:
				_put(g, x if is_equal_approx(kc, 1.0) else x.scaled_local(Vector3.ONE * kc))
	if comb[4] > 0:
		groups["all"] = comb
	out.append(groups)
	# the downtown model's buildings of this tile as boxes (their merged far tile hands over to them at _dt_far_range())
	var dts := []
	var dtt = w.dt_tiles.get(k)
	if dtt is Dictionary:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n_dt := 0
		for bd in dtt.b:
			if w.dt_skip.has(bd.slug):
				continue
			var look: Array = w.dt_looks.get(bd.slug, [DT_COL, fposmod(float(bd.position[0]) * 0.113, 1.0)])
			st.set_color(look[0])
			for ring in bd.footprint:
				var pts: PackedVector2Array
				if ring is PackedVector2Array:
					pts = ring
				else:
					pts = PackedVector2Array()
					for q in ring:
						pts.append(Vector2(q[0], q[1]))
				if pts.size() >= 3:
					w._box(st, pts, float(bd.get("height_m", 10.0)), look[1])
					n_dt += 1
		if n_dt > 0:
			st.generate_normals()
			dts = st.commit_to_arrays()
	out.append(dts)
	# kit modules as boxes, one mesh per category
	var kit_arrays := {}
	for kt: Array in kits:
		var cat: String = kt[0]
		var box: AABB = kt[1]
		var ts: Array = kt[2]
		var st: SurfaceTool = kit_arrays.get(cat)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_color(KIT_COL.get(cat, Color("#B0A090")))
			kit_arrays[cat] = st
		var h := box.size.y * (0.8 if cat == "houses" else 1.0)  # a pitched roof's mass, not its ridge
		for ix: int in kt[3]:
			var t: Transform3D = ts[ix]
			var pts := PackedVector2Array()
			for c in [Vector3(box.position.x, 0, box.position.z), Vector3(box.end.x, 0, box.position.z), Vector3(box.end.x, 0, box.end.z), Vector3(box.position.x, 0, box.end.z)]:
				var q: Vector3 = t * c
				pts.append(Vector2(q.x, q.z))
			w._box(st, pts, h, fposmod(t.origin.x * 0.137 + t.origin.z * 0.071, 1.0))
	var kit_out := {}
	for cat in kit_arrays:
		kit_arrays[cat].generate_normals()
		kit_out[cat] = kit_arrays[cat].commit_to_arrays()
	out.append(kit_out)

static func _put_c(g: Array, t: Transform3D, layer: int) -> void:
	var b := t.basis
	var buf: PackedFloat32Array = g[3]
	buf.append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z, float(layer), 0.0, 0.0, 0.0])
	g[3] = buf
	g[4] += 1

static func _put(g: Array, t: Transform3D) -> void:
	var b := t.basis
	var buf: PackedFloat32Array = g[3]
	buf.append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z])
	g[3] = buf
	g[4] += 1

# --- main thread: the tile's nodes ------------------------------------------------------------------------------------

func _make(k: Vector2i, out: Array) -> void:
	var t0 := Time.get_ticks_usec()
	var n := Node3D.new()
	n.name = "far_%d_%d" % [k.x, k.y]
	var groups: Dictionary = out[0]
	var tile_c: Vector2 = (Vector2(k) + Vector2.ONE * 0.5) * float(w.TILE)
	var my: float = w.terrain.height(tile_c.x, tile_c.y) if w.terrain else 0.0
	var tree_box := AABB(Vector3(k.x * w.TILE - 12.0, my - 100.0, k.y * w.TILE - 12.0), Vector3(w.TILE + 24.0, 240.0, w.TILE + 24.0))
	for key: String in groups:
		var g: Array = groups[key]
		if g[4] == 0:
			continue
		var mesh: Mesh = g[0]
		var mat: Material = g[1]
		if key == "all":
			mesh = _unit_quad()
			mat = _combined
		elif mesh == null:
			var imp: Array = w._impostor_once(g[2])
			mesh = imp[0] if imp else w._card(g[2])
			mat = imp[1] if imp else null
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "nature_far_%s_%d_%d" % [key.replace(":", "_"), k.x, k.y]
		mmi.multimesh = MultiMesh.new()
		mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		mmi.multimesh.use_custom_data = key == "all"
		mmi.multimesh.mesh = mesh
		mmi.multimesh.instance_count = g[4]
		mmi.multimesh.buffer = g[3]
		mmi.set_meta(&"instances", g[3])  # world_builder.instances_of()
		mmi.multimesh.custom_aabb = tree_box
		if mat:
			mmi.material_override = mat
		mmi.visibility_range_end = radius + 90.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.layers = w._tree_layers("nature_")
		mmi.set_meta("card", true)
		mmi.set_meta("far_trees", true)
		# a built tile draws its own cards to far_card_end + FAR_TREE_LAP (cell centres); this layer takes them from there
		mmi.set_meta("tree_begin", minf(w.far_card_end(w.tier), w.far_card_end(w._tree_tier_of("nature_f_"))))
		n.add_child(mmi)
		stats.trees += g[4]
	var dts: Array = out[1]
	if not dts.is_empty() and dts[Mesh.ARRAY_VERTEX] is PackedVector3Array and not dts[Mesh.ARRAY_VERTEX].is_empty():
		var m := MeshInstance3D.new()
		m.name = "buildings_dtfar_%d_%d" % [k.x, k.y]
		m.mesh = w._cm_mesh(dts)
		m.material_override = w._bld_mat()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = w._cell_box(k, float(w.TILE))  # the downtown far tile's meshes are measured from the same box
		m.visibility_range_begin = w._dt_far_range()
		m.set_meta("far_dt", true)
		n.add_child(m)
	var kit_out: Dictionary = out[2]
	var lo: float = (0.5 if OS.has_feature("mobile") else 0.6) if w.density < 1.0 else 1.0
	for cat: String in kit_out:
		var arr: Array = kit_out[cat]
		if arr.is_empty() or not arr[Mesh.ARRAY_VERTEX] is PackedVector3Array or arr[Mesh.ARRAY_VERTEX].is_empty():
			continue
		var m := MeshInstance3D.new()
		m.name = "buildings_kitfar_%s_%d_%d" % [cat, k.x, k.y]
		m.mesh = w._cm_mesh(arr)
		m.custom_aabb = w._cell_box(k, float(w.CELLS[cat]))
		m.material_override = w._bld_mat()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.set_meta("kit_end", w.RANGE[cat] * lo + float(w.CELLS[cat]) * 0.7072)  # = the modules' last tier end (_mm_make)
		m.set_meta("kit_far", true)
		n.add_child(m)
		stats.kits += 1
	if w.night_on and w._win_mat:
		for g in n.get_children():
			if g is GeometryInstance3D and w._win_ok(g):
				g.material_overlay = w._win_mat
	_apply_state(k, n)
	add_child(n)
	nodes[k] = n
	stats.made += 1
	PerfTelemetry.add(&"far_make", Time.get_ticks_usec() - t0)

# --- super-cell footprint boxes ----------------------------------------------------------------------------------------

func _boxes_job(s: Vector2i, out: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var tiles := []
	for dx in 2:
		for dz in 2:
			var k := Vector2i(s.x * 2 + dx, s.y * 2 + dz)
			var b = w._bspecs.get(k)
			if not b is Dictionary or b.off.size() < 2:
				continue
			tiles.append(k)
			var off: PackedInt32Array = b.off
			for i in off.size() - 1:
				st.set_color(b.col[i])
				w._box(st, b.pts.slice(off[i], off[i + 1]), b.h[i], b.seed[i], b.col[i])
				n += 1
	if n == 0:
		out.append([])
		out.append(tiles)
		return
	st.generate_normals()
	out.append(st.commit_to_arrays())
	out.append(tiles)

func _make_boxes(s: Vector2i, out: Array) -> void:
	var m := MeshInstance3D.new()
	m.name = "buildings_far_s%d_%d" % [s.x, s.y]
	var arr: Array = out[0]
	if not arr.is_empty():
		m.mesh = w._cm_mesh(arr)
		m.material_override = w._bld_mat()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = radius + SUPER
	m.set_meta("far_box_tiles", out[1])
	if w.night_on and w._win_mat and m.mesh and w._win_ok(m):
		m.material_overlay = w._win_mat
	add_child(m)
	snodes[s] = m
	stats.boxes += 1

var _quad: QuadMesh
func _unit_quad() -> QuadMesh:  # the impostor card: x, y in [-0.5, 0.5] (the shader sizes it per family)
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.custom_aabb = AABB(Vector3(-20, 0, -20), Vector3(40, 45, 40))
	return _quad

func wait_all() -> void:  # the world leaves the tree: no worker may still read it
	for k in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[k][0])
	_jobs.clear()
