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

# Headless (dummy renderer) MultiMesh AABBs and transforms read back empty; the builder tags each with its center.
func center(g: GeometryInstance3D) -> Vector3:
	if g is MultiMeshInstance3D:
		return g.get_meta("center")
	return g.global_transform * g.get_aabb().get_center()

var lod_cache := {}

# [[edge_length, tris], ...] for LOD0 (full) and every importer LOD of the glb's visual mesh.
func lods(path: String) -> Array:
	if lod_cache.has(path):
		return lod_cache[path]
	var src: Node3D = load(path).instantiate()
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
	for id in w.nature:
		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
		var tree := age in ["young", "medium", "mature"]
		var ts: Array = w.nature[id]
		for i in range(0, ts.size(), step):
			var o: Vector3 = ts[i].origin
			var d := cam.distance_to(o)
			var path: String = w.FOLIAGE % id
			var scale := 1.0
			var card := false
			if not tree:
				if d > t.ground + t.gmargin: continue
			elif d > t.fade + t.margin: continue
			elif d >= t.young: card = true
			elif d >= t.full and w._has(w.FOLIAGE % (id + "_lod1")):
				path = w.FOLIAGE % (id + "_lod1")
			elif age != "young" and d >= t.full:
				var yp: String = w.FOLIAGE % (id.trim_suffix(age) + "young")
				if not heights.has(id): heights[id] = w._height(path) / w._height(yp)
				path = yp
				scale = heights[id]
			if card:
				per_inst += 2 if w.foliage_mats.has("impostor:" + id) else 4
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

# Ribbon / box vertices of one kind (first 40 meshes) against terrain.height() + the kind's offset; 1 if bad.
func _on_terrain(w: Node3D, geo: Array, k: String) -> int:
	var worst := 0.0
	var n := 0
	for g in geo.filter(func(g): return g is MeshInstance3D and g.name.begins_with(k + "_") and g.name.trim_prefix(k + "_").split("_").size() == 2).slice(0, 40):
		var f: PackedVector3Array = _faces(g.mesh)
		for v in f:
			var d: float = v.y - (w.terrain.height(v.x, v.z) if k == "buildings" else w.surface_y(Vector2(v.x, v.z), k == "trail"))  # Springer embankment
			if k == "buildings":
				worst = maxf(worst, 0.0 if d > 0.5 else maxf(0.0, d + 0.3))  # base verts: d in [-0.3 - slope, 0]
			else:
				worst = maxf(worst, absf(d - w.Y[k.split("_")[0]]))
			n += 1
	print("%-17s %d verts on terrain, worst offset error %.3f m" % [k, n, worst])
	return int(n == 0 or worst > (0.31 if k == "buildings" else 0.01))

# Memory (docs/CHECKPOINT-memory.md): static peak (Godot's allocator) and resident peak (VmHWM, Linux) after the
# build, within the tier's budget. 1 if over.
const MEM_BUDGET = {"High": {"static": 2500, "rss": 3000}, "Low": {"static": 950, "rss": 1200}}  # MB
func _memory(w: Node3D, tier: String) -> int:
	var sp := int(OS.get_static_memory_peak_usage() / 1000000)
	var hwm: int = w.rss_mb("VmHWM")
	var b: Dictionary = MEM_BUDGET[tier]
	print("memory (%s tier): static peak %d MB (budget %d), resident peak %s (budget %d MB); tiles built %d, glbs loaded %d of %d; stages [static, resident] MB %s" % [
		tier, sp, b.static, "%d MB" % hwm if hwm >= 0 else "n/a", b.rss, w.stats.get("tiles_built", 0), w.stats.get("glbs_loaded", 0), w._glbs.size(), w.stats.get("mem")])
	return int(sp > b.static or hwm > b.rss)

# The mobile tier (-- --mobile): the Low / mobile build at the bridge within its memory budget, the scene around the
# title vista there (tiles, the bridge + falls glbs, the foliage budget); every other assertion runs on High.
func _mobile(w: Node3D) -> int:
	var bad := _memory(w, "Low")
	var lb: Node3D = w.landmarks.liberty_bridge
	var fp: Node3D = w.landmarks.falls_park
	var e := foliage_estimate(w, lb.global_position + Vector3.UP * 1.7, w.TIERS.Low, 8.0, 1280.0, 1)
	var geo: Array = w.find_children("*", "GeometryInstance3D", true, false)
	var kinds := {}
	for g in geo:
		if g.get_parent().name.begins_with("tile_"):
			kinds[g.name.rsplit("_", true, 2)[0]] = true
	var want := ["buildings", "roads_residential", "trail", "river", "sidewalk", "main_st"]
	print("mobile: quality %s, tiles %d, glb bridge=%s falls=%s, tile kinds present %s, foliage tris from the deck %.2fM (budget 1.5M), half-size textures %d" % [
		w.stats.quality, w.tiles.size(), lb.get_child_count() > 0 and not lb.get_child(0) is MeshInstance3D, fp.get_child_count() > 0, want.filter(func(k): return kinds.has(k)), e[1] / 1e6, w._half.size()])
	bad += int(w.density != 0.5 or w.tiles.is_empty() or lb.get_child_count() == 0 or fp.get_child_count() == 0 or want.any(func(k): return not kinds.has(k)) or e[1] > 1.5e6 or w._half.is_empty())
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

func _v(q) -> Vector2:
	return Vector2(q[0], q[1])

func _porch_test(w: Node3D) -> int:
	if w.house_porch.is_empty():
		return 0
	w.apply_night(1.0, w.house_porch[0] + Vector3.UP)
	var n: int = w.lit_porches
	w.apply_night(0.0, w.house_porch[0])
	return n

func _initialize():
	# footprint heights straight from the data (parsed and dropped before the build: the memory peak is the world's)
	var mst: Vector2 = Vector2.ZERO
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if lm.id == "main_street":
			mst = Vector2(lm.x, lm.z)
	var ch: Array = []
	var dt: Array = []
	var n_bld := 0
	var bf := FileAccess.open("res://data/buildings.json", FileAccess.READ)  # one footprint per line (tools/osm)
	while not bf.eof_reached():
		var line := bf.get_line()
		if line.is_empty():
			continue
		var b: Dictionary = JSON.parse_string(line)
		n_bld += 1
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
	root.add_child(w)  # _ready builds
	await process_frame
	var build_ms := Time.get_ticks_msec() - t
	if mobile:
		var mb := _mobile(w)
		print("PASS" if mb == 0 else "FAIL")
		quit(mb)
		return
	var bad := _memory(w, "High")
	var by_kind := {}
	var geo: Array = w.find_children("*", "GeometryInstance3D", true, false)
	for g in geo:
		var kind: String = g.name.rsplit("_", true, 2)[0] if g.get_parent().name.begins_with("tile_") else "other"
		by_kind[kind] = by_kind.get(kind, 0) + tris(g)
	for k in ["roads_residential", "roads_primary", "trail", "river", "parks", "water", "buildings"]:
		print("%-18s tris=%d" % [k, by_kind.get(k, 0)])
		bad += int(by_kind.get(k, 0) == 0)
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
	var same: bool = fp.global_transform.is_equal_approx(lb.global_transform)
	print("falls_park xf == liberty_bridge xf: %s water_found=%s" % [same, w.stats.get("falls_water_found")])
	# v2 Falls Park: Terrain3D hole over the footprint, no OSM box inside, seam at the four corners
	var fx: Transform3D = fp.global_transform
	var t3d = w.terrain.t3d
	var holes := [Vector3(0, 0, 0), Vector3(55, 0, 35), Vector3(-55, 0, -35)].map(func(v): return t3d.data.get_control_hole(fx * v) if t3d else false)
	var inside := 0
	for g in geo.filter(func(g): return g is MeshInstance3D and g.name.begins_with("buildings_")):
		for v in _faces(g.mesh):
			var l: Vector3 = fx.affine_inverse() * v
			inside += int(absf(l.x) < w.FALLS_HALF.x - 1 and absf(l.z) < w.FALLS_HALF.y - 1)
	var col: CollisionShape3D = fp.find_child("terrain", true, false).get_child(0) if fp.find_child("terrain", true, false) else null
	var seam := []
	if col:
		var f: PackedVector3Array = col.shape.get_faces()
		for c in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
			var want: Vector3 = c * Vector3(w.FALLS_HALF.x, 0, w.FALLS_HALF.y)
			var best := f[0]
			for v in f:
				if Vector2(v.x - want.x, v.z - want.z).length() < Vector2(best.x - want.x, best.z - want.z).length(): best = v
			var wv: Vector3 = fx * best
			seam.append("%s glb=(%.1f,%.1f) %+.2f m" % [["NW", "NE", "SE", "SW"][seam.size()], best.x, best.z, wv.y - w.terrain.height(wv.x, wv.z)])
	var gtrees: int = w.stats.get("garden_trees", 0)
	var rusty: Node = w.landmarks.rusty_the_rabbit.find_child("sculpture_collider", true, false)
	print("falls y=%.2f (mean of corner terrain) terrain hole center/corners=%s OSM building verts inside=%d garden trees=%d rusty capsule=%s plinth top=%.2f" % [
		fx.origin.y, holes, inside, gtrees, rusty != null, w.stats.get("rusty_plinth_top", -1.0)])
	print("falls glb bank vs terrain at its corner vertices (glb y - terrain y): %s" % [seam])
	var em := fp.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_override is BaseMaterial3D and m.material_override.emission_texture != null).size()
	var fpl: int = w.anchors.get("falls_park", {}).keys().filter(func(k): return k.begins_with("path_light")).size()
	print("falls park: path lights in the lamp pool=%d, meshes with the night emissive map=%d" % [fpl, em])
	bad += int(fpl != 20 or em == 0)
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
	# round G: KGMU pieces, Fluor Field v2, Peace Center, library, museums, v2 storefronts
	var ids := ["fluor_field", "peace_center", "hughes_main_library", "childrens_museum_upstate", "upcountry_history_museum", "greenville_county_museum_of_art", "sigal_music_museum", "swamp_rabbit_cafe"]
	w._stream_glbs([Vector2.ZERO, w.landmarks_xz.swamp_rabbit_cafe])  # glbs stream by distance: visit the cafe (3.3 km) too
	var v2ok := ids.filter(func(id): var n: Node3D = w.landmarks[id]; return n.get_child_count() > 0 and n.get_child(0).scene_file_path.contains("/v2/") and n.find_children("*", "Label3D", true, false).is_empty())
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
	var signs := geo.filter(func(g): return g.name.begins_with("sfsign_") and g is MultiMeshInstance3D and g.multimesh.use_custom_data)
	var awnings := geo.filter(func(g): return g.name.begins_with("sfawning_"))
	print("storefront signs: %d sign / %d awning MultiMeshes with per-instance cells; adjacent module pairs %d, sharing a sign cell %d; cells used %d/24" % [
		signs.size(), awnings.size(), pairs, clash, mods.map(func(m): return m[1]).reduce(func(d, c): d[c] = true; return d, {}).size()])
	bad += int(signs.is_empty() or awnings.is_empty() or clash > 0 or pairs == 0)
	bad += int(v2ok.size() != ids.size() or ffcol.size() != 3 or w.stadium_lights.size() != 4 or w.kgmu_counts.get("hangar", 0) == 0 or w.kgmu_counts.get("terminal", 0) != 1
		or w.kgmu_counts.get("windsock", 0) != 1 or w.kgmu_counts.get("edge_lights", 0) < 20 or kg.get_child_count() > 0 or w.hangar_parking.is_empty() or ents.size() != 6 or furn != 15
		or w.kit.keys().any(func(k): return not k.begins_with("storefront_")))
	# round H: heights (county feet -> m at export), houses v2, porch pool, terminal footprint, windsock, tower collider
	print("county building heights: median %.1f m, max %.1f m (n=%d); downtown median %.1f m (n=%d)" % [ch[ch.size() / 2], ch[-1], ch.size(), dt[dt.size() / 2], dt.size()])
	bad += int(ch[-1] > 120.0 or dt[dt.size() / 2] >= 15.0)
	print("houses %s; porch lights indexed %d, lit near the Unity Park houses at night %d" % [w.house_counts, w.house_porch.size(), _porch_test(w)])
	for ws in w.find_children("kgmu_windsock_*", "Node3D", false, false):  # KGMU (5 km): visit the windsock
		w._stream_glbs([Vector2.ZERO, Vector2(ws.position.x, ws.position.z)])
	print("kgmu terminal on county footprint %s m2; windsocks animated %d; mill_tower colliders from catalog %s" % [w.kgmu_counts.get("terminal_footprint_m2", "none (apron edge)"), w.windsocks.size(), w.kit_bounds.get("mill_tower", []).map(func(b): return snappedf(b[1][1], 0.01))])
	bad += int(w.house_counts.keys().filter(func(k): return k.begins_with("house_")).is_empty() or w.windsocks.is_empty() or not w.kgmu_counts.has("terminal_footprint_m2") or w.house_porch.is_empty())
	# round I: foam cell, lamps, street props, large hangars, landmark light empties, seasons, dogwood, leaf litter
	var lamps := {"main_st": w.props.get("lamp_post_main_st", []).size(), "cobra": w.props.get("lamp_post_cobra", []).size(), "v1": w.props.get("lamp_post", []).size()}
	var lod1_props := geo.filter(func(g): return g.name.begins_with("propslod1_")).size()
	var kit_lod1 := geo.filter(func(g): return g.name.begins_with("kitlod1_")).size()
	var plates := w.find_children("*", "Label3D", false, false).filter(func(l): return not l.billboard and l.text.is_valid_int()).size()
	print("falls foam cell vertices on the water mesh=%d; lamps %s (LOD1 prop multimeshes %d, cobra spot pool %d); kit LOD1 multimeshes %d" % [w.stats.get("falls_foam_verts", 0), lamps, lod1_props, w.cobra_pool.size(), kit_lod1])
	print("street props: seats %d, food trucks %s, market tents %d (span %.0f m), bcycle stations %d with %d docked bikes, trail counters %d, mile plates %d; kgmu %s; landmark lights pooled %d" % [
		w.seats.size(), w.food_trucks.map(func(f): return f[0]), w.market_tents.size(), w.stats.get("market_span_m", 0.0), w.bcycle_docks.size(),
		w.bcycle_docks.reduce(func(a, d): return a + d[1].size(), 0), w.counters.size(), plates, w.kgmu_counts, w.pooled_marks])
	var imp: ShaderMaterial = w.foliage_mats.get("impostor:willow_oak_mature")
	w.apply_season("winter")
	var winter_atlas: String = imp.get_meta("atlas", "")
	var litter_winter := w.get_tree().get_nodes_in_group("fall_only").any(func(n): return n.visible)
	var swaps: int = w.seasonal_swaps
	w.apply_season("fall")
	var litter_fall := w.get_tree().get_nodes_in_group("fall_only").all(func(n): return n.visible)
	print("seasons: winter impostor atlas %s, seasonal mesh swaps %d, catalog %d entries; dogwood %d; leaf litter %s visible fall=%s winter=%s" % [winter_atlas.get_file(), swaps, w.seasonal.size(),
		w.stats.species.get("dogwood", 0), w.leaf_cells, litter_fall, litter_winter])
	var win_files := FileAccess.file_exists("res://assets/v2/foliage/willow_oak_mature_winter_impostor.json")
	bad += int(w.stats.get("falls_foam_verts", 0) == 0 or lamps.main_st == 0 or lamps.cobra == 0 or lamps.v1 != 0 or lod1_props == 0 or kit_lod1 == 0 or plates == 0)
	bad += int(w.seats.is_empty() or w.food_trucks.size() < 3 or w.market_tents.size() != 8 or w.bcycle_docks.size() != 14 or w.counters.size() < 6 or w.kgmu_counts.get("hangar_large", 0) == 0)
	bad += int((win_files and not winter_atlas.contains("_winter")) or swaps == 0 or w.stats.species.get("dogwood", 0) == 0 or w.leaf_cells.is_empty() or not litter_fall or litter_winter)
	# rounds J+K: falls whitewater + mist, neighborhoods, pocket parks, counters, bounds
	print("falls: whitewater=%s mist emitters=%d emitting=%s" % [w.stats.get("falls_whitewater", false), w.mists.size(), w.mists.all(func(m): return m.emitting)])
	bad += int(not w.stats.get("falls_whitewater", false) or w.mists.size() != 15 or not w.mists.all(func(m): return m.emitting))
	var pkeys := {}
	for np in w.nb_polys:
		pkeys[np.key] = true
	var unresolved: Array = w.profiles.keys().filter(func(k): return k != "CLEVELAND PARK" and not pkeys.has(k))
	var want_signs: int = w.nb_polys.filter(func(np): return w.profiles.get(np.key, {}).get("entry_sign", false)).size()
	var tops: Array = w.nb_house_counts.keys()
	tops.sort_custom(func(x, y): return w.nb_house_counts[x].values().reduce(func(a, v): return a + v, 0) > w.nb_house_counts[y].values().reduce(func(a, v): return a + v, 0))
	print("neighborhoods: %d profile polygons, %d profiles unresolved %s, entry signs %d/%d, churches %d, pocket park signs %d, trail counters %d (real sites %d)" % [
		w.nb_polys.size(), unresolved.size(), unresolved, w.nb_signs, want_signs, w.churches, w.pocket_signs, w.counters.size(), w.counter_sites.size()])
	for k in tops.slice(0, 6):
		print("  %s: %s" % [k, w.nb_house_counts[k]])
	print("  stand-ins: %s" % [w.house_counts.keys().filter(func(k): return "->" in k or k.begins_with("mapped_")).map(func(k): return "%s=%d" % [k, w.house_counts[k]])])
	print("  warehouses %s; murals %d (adjacent alike %d); gallery signs %d" % [w.house_counts.keys().filter(func(k): return k.begins_with("warehouse")).map(func(k): return "%s=%d" % [k, w.house_counts[k]]),
		w.props.get("mural_panel", []).size(), _alike(w), w.props.get("gallery_sign", []).size()])
	bad += int(w.props.get("mural_panel", []).is_empty() or _alike(w) > 0 or w.props.get("gallery_sign", []).is_empty() or not w.house_counts.keys().any(func(k): return k.begins_with("warehouse")))
	var signs_real := w.find_children("nb_sign_*", "Node3D", false, false).filter(func(n): return n.has_meta("module")).size()
	print("  churches %s (bells %d), schools %d, historic markers %d, entry signs with the names atlas %d/%d; fences %d runs %s; mailboxes %d, porch swings %d, planters %d" % [
		w.church_types, w.bells.size(), w.schools, w.markers, signs_real, w.nb_signs, w.fence_runs,
		["garden_fence_picket", "garden_fence_brick_wall", "garden_fence_chain_link"].map(func(k): return "%s=%d" % [k.trim_prefix("garden_fence_"), w.props.get(k, []).size()]),
		w.props.get("mailbox_post", []).size(), w.props.get("porch_swing", []).size(), w.props.get("sidewalk_planter", []).size()])
	bad += int(w.church_types.has("placeholder") or w.bells.is_empty() or w.markers == 0 or signs_real != w.nb_signs or w.fence_runs == 0 or w.props.get("porch_swing", []).is_empty() or w.props.get("sidewalk_planter", []).is_empty())
	print("  restaurant patios %d; park furniture %s; park signs %d/85; townhouses/mixed/mid-century %s" % [w.patios, w.park_counts, w.park_signs,
		w.house_counts.keys().filter(func(k): return k.begins_with("townhouse") or k.begins_with("mixed_use") or "brick_ranch_stone" in k or "contemporary" in k).map(func(k): return "%s=%d" % [k, w.house_counts[k]])])
	bad += int(w.park_signs != 85 or w.park_counts.get("park_swing_set", 0) == 0 or w.park_counts.get("gazebo", 0) == 0 or w.park_counts.get("dog_park_fence", 0) == 0 or w.park_counts.get("little_free_library", 0) + w.park_counts.get("garden_bed", 0) == 0)
	var hm2: Dictionary = w.terrain.meta
	print("bounds: heightmap %dx%d, tiles %d, lamps %d, buildings in world.json %d" % [hm2.cols, hm2.rows, w.tiles.size(), w.props.get("lamp_post_cobra", []).size() + w.props.get("lamp_post_main_st", []).size(), n_bld])
	bad += int(unresolved.size() > 0 or w.nb_signs != want_signs or w.churches == 0 or w.pocket_signs != 24 or w.counters.size() != w.counter_sites.size() and w.counter_sites.size() > 0 or hm2.cols != 4578)
	var fg = JSON.parse_string(FileAccess.get_file_as_string("res://../data/elevation/falls_park_footprint.json")) if FileAccess.file_exists("res://../data/elevation/falls_park_footprint.json") else null
	print("data/elevation/falls_park_footprint.json: %s model_y=%s (game %.3f) corners=%s" % ["%dx%d" % [fg.nx, fg.nz] if fg else "missing", fg.model_y_m if fg else "-", fx.origin.y, fg.corners if fg else "-"])
	bad += int(fg == null or absf(fg.model_y_m - fx.origin.y) > 0.05 or fg.heights.size() != 20 or fg.heights[0].size() != 32)
	bad += int(holes.has(false) or inside > 0 or gtrees != 6 or rusty == null or col == null)
	print("nature instances=%d density=%.1f quality=%s props %s" % [w.stats.get("nature", 0), w.density, w.stats.get("quality"), w.stats.get("props")])
	print("foliage per species %s" % [w.stats.get("species")])
	var sp: Dictionary = w.stats.get("species", {})
	for k in ["willow_oak", "loblolly_pine", "southern_magnolia", "crepe_myrtle", "red_maple", "grass_cluster_1", "fern_cluster", "wildflowers_coneflower", "river_cane"]:
		bad += int(sp.get(k, 0) == 0)
	var wm := geo.filter(func(g): return g.name.begins_with("nature_") and g is MultiMeshInstance3D and g.material_override is ShaderMaterial and g.material_override.shader.resource_path.get_file() in ["foliage_wind.gdshader", "foliage_wind_disturb.gdshader"]).size()  # interact/ wind + disturbance
	print("foliage multimeshes with the wind shader: %d" % wm)
	bad += int(wm == 0)
	for k in ["trail", "trail_edge", "mulch", "riverbank", "main_st", "sidewalk"]:
		var ms := geo.filter(func(g): return g is MeshInstance3D and g.name.begins_with(k + "_") and g.name.trim_prefix(k + "_").split("_").size() == 2)
		var mat = ms[0].material_override if ms else null
		print("%-10s meshes=%d material=%s uv1_scale=%s" % [k, ms.size(), mat.albedo_texture.resource_path.get_file() if mat is ORMMaterial3D else mat, mat.uv1_scale if mat is ORMMaterial3D else "-"])
		bad += int(ms.is_empty() or not mat is ORMMaterial3D)
	var water := geo.filter(func(g): return (g.name.begins_with("water_") or g.name.begins_with("river_")) and g.get_parent().name.begins_with("tile_"))
	print("water meshes=%d all water shader=%s" % [water.size(), water.all(func(g): return g.material_override is ShaderMaterial)])
	bad += int(water.is_empty() or not water.all(func(g): return g.material_override is ShaderMaterial))
	print("houses %s" % [str(w.stats.get("houses"))])
	print("mill modules %s wings per mill %s" % [str(w.stats.get("mill_modules")), w.mill_done])
	print("bridge spans %s build stages ms %s" % [str(w.stats.get("spans")), w.stats.get("ms")])
	var ln: Node3D = w.landmarks.lanneau_norwood_funderburk_house
	var lglb: bool = ln.get_child_count() > 0 and not ln.get_child(0) is MeshInstance3D
	var fwd: Vector3 = -ln.global_transform.basis.z
	var to_road: Vector2 = w._road_dir(Vector2(ln.position.x, ln.position.z))
	print("lanneau_norwood_funderburk_house glb=%s heading_rot_y=%.3f front=%s road_dir=%s dot=%.2f" % [lglb, ln.rotation.y,
		Vector2(fwd.x, fwd.z).snappedf(0.01), to_road.snappedf(0.01), Vector2(fwd.x, fwd.z).dot(to_road)])
	var mills_v2: bool = ResourceLoader.exists("res://assets/v2/buildings/mill_main_3f.glb")
	var mains := str(w.stats.get("mill_modules", "")).contains("mill_main") and str(w.stats.get("mill_modules", "")).contains("mill_tower")
	bad += int(mills_v2 and not mains)
	bad += int(not lglb) + int(Vector2(fwd.x, fwd.z).dot(to_road) < 0.7) + int(w.mill_done.size() < 6) + int(str(w.stats.get("houses", "")).length() < 10)
	# trail group 3 (codex-0110): truss bridges at SRT water crossings (deck carries the ground, rails collide), bollard
	# gates at road crossings, trailhead kiosks, the adaptive sports pavilion with its spare trishaws, the Springer glb
	var tb: Array = w.trail_bridges
	var decks_ok := tb.size() >= 6 and tb.all(func(b): return w.landmarks.has("srt_bridge_%d" % tb.find(b)) and w.deck_y(b[4]) > -INF \
		and w.landmarks["srt_bridge_%d" % tb.find(b)].find_child("rails", false, false) != null)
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
	bad += int(w.span_decks.size() != 2 or not ud.all(func(u): return absf(u[1]) < 0.001 and absf(u[2] + 0.35) < 0.01))
	# trail gates: two half-gate MultiMeshes GATE_OPEN m out each side; posts unscaled; passage >= 1.6 m for the 1.4 m trishaw
	var gx := {}
	for h in ["l", "r"]:
		var gm: Array = geo.filter(func(g): return g is MultiMeshInstance3D and g.name.begins_with("props_trail_gate_bollards_%s_" % h))
		var xs := [INF, -INF]
		for v in (_faces(gm[0].multimesh.mesh) if gm else PackedVector3Array()):
			xs = [minf(xs[0], v.x), maxf(xs[1], v.x)]
		gx[h] = [gm.size(), xs[0] + (-1 if h == "l" else 1) * w.GATE_OPEN, xs[1] + (-1 if h == "l" else 1) * w.GATE_OPEN]
	var g_vis: float = gx.r[1] - gx.l[2]
	var g_col: float = 2.0 * (1.73 + w.GATE_OPEN - 2.3 / 2.0)
	print("trail gate halves l/r cells %d/%d, width %.2f m, visual gap between posts %.3f m, collider passage %.3f m (trishaw 1.4 m)" % [gx.l[0], gx.r[0], gx.r[2] - gx.l[1], g_vis, g_col])
	bad += int(gx.l[0] == 0 or gx.l[0] != gx.r[0] or g_vis < 1.5 or absf(g_col - 1.604) > 0.001 or absf(gx.r[2] - gx.l[1] - (5.82 + 2 * w.GATE_OPEN)) > 0.01)
	bad += int(not decks_ok) + int(gates < 20) + int(w.kiosks.size() < 8) + int(spares != 3) + int(not tunnel_ok)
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
	for g in geo.filter(func(g): return g is MeshInstance3D and (g.name.begins_with("roads_primary_") or g.name.begins_with("trail_")) and g.mesh):
		for v in _faces(g.mesh):
			var l: Vector3 = tx.affine_inverse() * Vector3(v.x, tx.origin.y, v.z)
			if absf(l.x) < 7.0 and absf(l.z) < 12.0 and g.name.begins_with("roads_primary_"):
				road_min = minf(road_min, v.y - roof_at.call(l.z))
			if absf(l.x) < 3.0 and absf(l.z) < 19.5 and g.name.begins_with("trail_"):
				trail_in += 1
	var conn := 0
	for sgs in w.seg_grid.values():
		for sg in sgs:
			conn += int(sg[3] and w.in_tunnel((sg[0] + sg[1]) / 2.0))
	var bm: Array = geo.filter(func(g): return g.name.begins_with("berm_springer"))
	print("springer embankment: %s; crest over the roof %.2f m, S Church St ribbon over the roof min %.2f m, ground in the tunnel %.3f m off the floor, trail vertices inside %d, connector segments through %d, berm meshes %d, grass clusters %d" % [
		w.stats.get("berm", "-"), over, road_min, floor_err, trail_in, conn, bm.size(), w.stats.get("berm_grass", 0)])
	bad += int(w.berm.is_empty() or over < 0.4 or road_min < 0.5 or road_min == INF or floor_err > 0.1 or trail_in != 0 or conn == 0 or bm.size() != 2 or w.stats.get("berm_grass", 0) < 20 \
		or w.berm_y(tc, true) != -INF)
	# ribbons sit on the terrain: every vertex of the roads/trail/runway meshes near the origin and KGMU is its
	# offset above terrain.height(); building walls start at or under the terrain
	for k in ["roads_residential", "roads_primary", "trail", "buildings"]:  # runway: at KGMU, the end of the check
		bad += _on_terrain(w, geo, k)
	w.update_colliders([Vector3.ZERO])
	print("collider tiles active with a rider at the bridge: %d of %d" % [w.stats.collider_tiles_on, w.tile_bodies.size()])
	var near_on: int = w.stats.collider_tiles_on
	w.update_colliders([])
	bad += int(near_on == 0 or near_on > 16 or w.stats.collider_tiles_on != 0)
	# triangles drawn from a rider at the Liberty Bridge: within each node's visibility range and 500 m
	var cam := Vector3(0, 1.7, 0)
	var vis := 0
	var in_range := 0
	var near_kind := {}
	for g in geo:
		if not g.is_visible_in_tree():
			continue
		var d: float = cam.distance_to(center(g))
		var end: float = g.visibility_range_end if g.visibility_range_end > 0 else INF
		if d <= end:
			in_range += tris(g)
			if d <= 500:
				vis += tris(g)
				var k: String = g.name.rsplit("_", true, 2)[0] if g.get_parent().name.begins_with("tile_") else "landmark/other"
				near_kind[k] = near_kind.get(k, 0) + tris(g)
	var deck: Vector3 = w.landmarks.liberty_bridge.global_position + Vector3.UP * 1.7
	var full := [0, 0]
	var fol := {}
	for id in w.nature:
		full[0] += lods(w.FOLIAGE % id)[0][1] * w.nature[id].size()
	for q in [["High", w.TIERS.High, 4.0, 1920.0, 1 if w.density == 1.0 else 1], ["Low", w.TIERS.Low, 8.0, 1280.0, 2 if w.density == 1.0 else 1]]:
		var e := foliage_estimate(w, deck, q[1], q[2], q[3], q[4])
		print("foliage tris drawn from the bridge deck, %-4s (thr %d px @ %d px wide, tiers %s): per-instance LOD %.2fM, per-MultiMesh-cell LOD %.2fM, cards %d" % [q[0], q[2], q[3], q[1], e[0] / 1e6, e[1] / 1e6, e[2]])
		bad += int(e[1] > (4e6 if q[0] == "High" else 1.5e6))
		fol[q[0]] = e[1]
	# night: lamps near the deck get pool lights at 23:00, none at noon; windows overlay only while dark
	var deck_n: Vector3 = w.landmarks.liberty_bridge.global_position + Vector3.UP * 1.7
	w.apply_night(1.0, deck_n)
	var lit_night: int = w.lit_lamps
	var win_night := geo.filter(func(g): return g.name.begins_with("buildings_") and g.material_overlay != null).size()
	var heads: bool = w.get_tree().get_nodes_in_group("night_only").all(func(n): return n.visible)
	w.apply_night(0.0, deck_n)
	var win_day := geo.filter(func(g): return (g.name.begins_with("buildings_") or g.name.begins_with("storefront_")) and g.material_overlay != null).size()
	print("night lamps: %d lamps indexed, pool %d, lit near the bridge at 23:00=%d at 12:00=%d; lamp heads on at night=%s; window overlays night=%d day=%d" % [
		w.props.get("lamp_post", []).size(), w.lamp_pool.size(), lit_night, w.lit_lamps, heads, win_night, win_day])
	bad += int(lit_night == 0 or w.lit_lamps != 0 or win_night == 0 or win_day != 0 or not heads)
	# seasons: fall tints red maple scarlet, winter thins deciduous crowns
	w.apply_season("fall")
	var rm: ShaderMaterial = w.foliage_mats.get(w.FOLIAGE % "red_maple_mature")
	var fall_mix: float = rm.get_shader_parameter("tint_mix")
	w.apply_season("winter")
	print("season tint red_maple_mature fall mix=%.2f tint=%s -> winter thin=%.2f desat=%.2f; impostor materials=%d" % [fall_mix, "fall",
		rm.get_shader_parameter("thin"), rm.get_shader_parameter("desat"), w.foliage_mats.keys().filter(func(k): return k.begins_with("impostor:")).size()])
	bad += int(fall_mix < 0.5 or rm.get_shader_parameter("thin") <= 0.0)
	w.apply_season("fall")
	var tabs := []
	for id in ["willow_oak_mature", "willow_oak_mature_lod1", "willow_oak_young", "loblolly_pine_mature", "red_maple_mature", "southern_magnolia_mature", "crepe_myrtle_mature", "grass_cluster_1"]:
		tabs.append("%s %s" % [id, lods(w.FOLIAGE % id).map(func(l): return l[1])])
	print("importer LOD tris (LOD0, LOD1..): " + "; ".join(tabs))
	var other := 0
	var other_lod := 0
	var kinds := {}
	for g in geo:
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
			var k: String = g.name.rsplit("_", true, 2)[0]
			kinds[k] = kinds.get(k, 0) + lt
	var top_o := kinds.keys()
	top_o.sort_custom(func(x, y): return kinds[x] > kinds[y])
	print("non-foliage tris in range of the deck: %.2fM at LOD0, %.2fM with importer LODs (High, 4 px); largest %s" % [other / 1e6, other_lod / 1e6, top_o.slice(0, 5).map(func(k): return "%s=%.2fM" % [k, kinds[k] / 1e6])])
	print("combined High estimate near the Liberty Bridge: foliage %.2fM + non-foliage %.2fM = %.2fM tris (budget 4.00M)" % [fol.High / 1e6, other_lod / 1e6, (fol.High + other_lod) / 1e6])
	bad += int(fol.High + other_lod > 4e6)
	print("tris drawn from Liberty Bridge (visibility ranges, no frustum culling): within 500 m=%d, all in range=%d, world total=%d" % [vis, in_range, geo.reduce(func(a, g): return a + tris(g), 0)])
	var top := near_kind.keys()
	top.sort_custom(func(a, b): return near_kind[a] > near_kind[b])
	print("  largest within 500 m: %s" % [str(top.slice(0, 6).map(func(k): return "%s=%d" % [k, near_kind[k]]))])
	bad += int(not same) + int(w.stats.get("nature", 0) == 0) + int(not w.stats.get("falls_water_found", false)) + int(mmis.is_empty())
	# the runway ribbon at KGMU: stream the tiles there (the bridge's stream out)
	var kg2: Vector2 = w.landmarks_xz.kgmu_downtown_airport
	w.stream([kg2], -1)
	bad += _on_terrain(w, w.find_children("runway_*", "MeshInstance3D", true, false), "runway")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
