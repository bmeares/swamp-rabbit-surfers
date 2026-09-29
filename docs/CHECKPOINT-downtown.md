# Checkpoint: downtown (City of Greenville SketchUp models) (2026-09-26)

Bennett: "The 3D models need to be in the game." Source: `~/Downloads/downtown/3d/` (City of Greenville, Downtown
Design District: "Base Model.skp" 19 MB and "Comprehensive Model.skp" 77 MB, SketchUp 2025 / 25.0.660). Result:
**1,695 structures** out of the city's BUILDINGS group, placed 1:1, restyled to the art direction through
`world/building.gdshader`, as `game/assets/v2/downtown/<slug>.glb` + `<slug>_lod1.glb` + 110 per-tile merged LOD1s,
catalogued in `game/assets/v2/downtown/downtown_catalog.json`. **1,635 are placeable** (kind "building" and not under a
hero landmark glb). Nothing in `game/` code was touched: the world_builder lines are below, for the world_builder owner.

## What the models are (read this before expecting facades)

The comprehensive model is the city's **massing** model, not photo-textured buildings: its BUILDINGS group is 140,022
visible triangles of loose faces (the city's own modelling rules, "Sketchup Modeling Instructions.pdf", require every
submission to be exploded until nothing is nested), **one white material (M00_Soft_Cloud), no textures, no signage
geometry**. The 77 MB is mostly trees (TREES group 2.2M tris + 2,682 "Manually placed trees" 0.66M tris) and 144 map-tile
textures on a 123k-tri TOPOGRAPHY SURFACE. The base model has the same BUILDINGS group (145,426 tris, identical) plus the
map grid; it adds nothing for buildings. Tags: ExistingBuildings (72,670 tris) and Layer0 (67,352: the district's newer /
proposed massing). So "restyle the photo textures" had nothing to restyle: every colour, trim and window comes from
building.gdshader (below). No texture atlases were needed ("textures": [] in the catalog).

## Step 1, conversion: what worked

- (a) Mac + `pip install bpy` + RedHaloStudio/Sketchup_Importer: **blocked**. Every importer release (0.22 .. 0.27.0,
  2026-01) ships only Windows binaries (`sketchup.cp3xx-win_amd64.pyd` + `SketchUpAPI.dll`); there is no macOS SDK in
  them, and Trimble's macOS SDK download needs a Trimble ID login. bpy itself would install (5.2 wheels, cp313 arm64).
- (b) SketchUp C SDK directly: **worked, on Linux, under Wine**. The 0.27.0 release's `SketchUpAPI.dll` is SDK 2025
  (API 14.1), which reads 25.0 files. `assets-src/downtown/skpdump/skpdump.c` is a small C program against the C API
  (hand-written declarations in `su.h`, signatures from the importer's .pxd files; no SDK headers needed), built with
  mingw-w64 and run under Wine, both inside a Fedora 44 container (`assets-src/downtown/docker/Dockerfile`, image
  `srs-skp`; no host packages installed). It dumps the georeference (SUModelGetLocation, shadow info, the GeoReference
  attribute dictionary), tags, materials (+ textures via SUTextureWriteToFile), the group / component tree to depth 4 and
  every face through SUMeshHelper as world-space triangles (transforms composed, inches -> metres, material and tag
  inheritance, hidden flags). 77 MB model: 21 s. The Mac was not needed (only for the render check, under the lock).

```sh
cd assets-src/downtown
skpdump/fetch_sdk.sh                                    # DLLs from the importer release + build skpdump.exe (docker)
skpdump/run.sh info "Downtown Design District - Comprehensive Model.skp" > work/comp_info.json
skpdump/run.sh dump "Downtown Design District - Comprehensive Model.skp" comp   # -> work/comp/{info,materials,nodes}.json, geom.bin, tex/
python3 build_downtown.py                               # -> game/assets/v2/downtown (~80 s); deletes and rewrites its .glb files
blender -b -P preview_blender.py -- renders/x.png -300 -1100 500 100 persp      # optional Cycles preview
```

## Step 2, georeference (assets-src/downtown/geo.py)

GeoReference dictionary: Latitude 34.848536715509, Longitude -82.406601905823, ModelTranslationX/Y = -14,622,230.71 /
-151,856,245.93 in = -(UTM 17N easting 371,404.660 m / northing 3,857,148.647 m) of that point (pyproj puts the lat/lon at
371,404.660 / 3,857,148.647: agrees to 0.03 mm), GeoReferenceNorthAngle 0.804 deg = the UTM grid convergence there,
NorthAngle 0. So model X/Y are **UTM zone 17N grid axes** (0.8 deg off true north), origin at that point, and model Z is
already elevation in metres (NAVD88; ModelTranslationZ is SketchUp's view centring, not applied). Transform: model
(x, y, z) m -> EPSG:32617 (x + 371404.660, y + 3857148.647) -> the game TM (data/geo/frame.json) -> game (e, z - 275.5, -n).

Verification against data/geo/buildings.geojson (county footprints, projected with the same frame):

| building | catalog slug | IoU | centroid error |
|---|---|---|---|
| Greenlink bus station | greenlink_bus_station | 0.971 | 0.72 m |
| North Laurens St deck | north_laurens_st_deck | 0.986 | 0.37 m |
| Building Maintenance | building_maintenance | 0.909 | 0.79 m |
| River Lodge | river_lodge | 0.745 | 0.84 m |
| (N Main, 3,664 m2, 31.7 m) | dt_p0323_m0346 | 0.984 | 0.12 m |
| (14,111 m2 block, 30.5 m) | dt_p0875_m0804 | 0.989 | 0.32 m |
| all 1,282 with IoU > 0.6 | | | median 0.62 m, p90 1.66 m |

Elevation: model base minus county base_elev_ft: median -0.01 m (p5 -6.28: the model extrudes some walls below grade on
slopes). Landmarks (game/data/landmarks.json): the Hyatt Regency point (371.3, -860.9) is 6.3 m from the model's Hyatt
block centroid (371.4, -854.6; 8,760 m2, 32.9 m) and inside it; the Peace Center point (-53.0, -229.6) is 8.6 m from the
Peace Center / Huguenot Mill block centroid (-59.0, -235.8; 5,822 m2, 43.7 m) and inside it. The landmark points are glb
origins, not footprint centroids, so these distances are placement offsets, not errors; both blocks are flagged
`under_landmark` and are not placed (the hero glbs win).

## Step 3, per-building export (build_downtown.py)

- Split: mesh islands of the BUILDINGS group (faces sharing vertices, 1 cm): 2,648; merged when footprints overlap by more
  than half the smaller one (roof pieces, rooftop boxes); vertical-only fragments join the footprint they stand in.
  Dropped: 67 flat (< 2 m: plazas / slabs), 21 tiny (< 4 m2), 6 orphan fragments. Result 1,695 entries.
- Winding: the massing has reversed faces (8,790 of 140,022 tris); made consistent across manifold edges, each shell then
  signed-volume outward (reference point on its lowest plane, so open-bottom boxes come out right).
- Kind: "bridge" (22: road decks over the Reedy and the rail cut, a street running along it, no county footprint; the
  Liberty Bridge pylons), "elevated" (11: skywalk / deck without ground contact), "building" (1,662). Only "building" is
  placed; 27 more sit under hero landmark glbs (fluor_field 14, sirrine_stadium 6, peace_center 2, hyatt_regency,
  hughes_main_library, greenville_county_museum_of_art, childrens_museum_upstate, upcountry_history_museum,
  sigal_music_museum, unity_park_playground, unity_park_observation_tower): 1,635 placeable.
- glb: origin at the footprint centroid on the surveyed base (lowest point), +Y up, one mesh, one material, flat normals;
  a 3 m skirt below the base (game terrain lower than the city's); LOD0 also carries `<slug>_hull-colonly` (the LOD1
  prisms: a trimesh StaticBody3D on import). LOD1: stacked prisms of up to 3 roof-height tiers (footprints simplified
  0.75 m). Tile LOD1s `tiles/tile_<kx>_<kz>_lod1.glb`: every placeable LOD1 in that 256 m tile merged, glb node at the tile
  centre (y 0) so an identity instance puts it in place.
- Restyle: per vertex COLOR = a wall colour from the art-direction palette (world_builder WALLS + brick / limestone /
  blue-grey glass for > 18 m), as raw sRGB numbers exactly like the box buildings (Godot 4.7.2's glTF importer passes
  COLOR_0 through unconverted: checked); UV = (floor(facet length) + seed, metres along the facet), per planar wall facet;
  UV2 = (grade_y, facet top y) in world metres, grade_y = the game terrain's low point under the footprint (clamped to the
  base .. base + H/2) so window rows, the plinth and the shopfront band start at the visible ground. That is exactly what
  building.gdshader and windows.gdshader (UV.x seed) read: no shader change needed. **The glb's own StandardMaterial3D is
  plain white** (the importer does not turn on vertex colour albedo): world_builder must set `material_override =
  _bld_mat()` (the code below does).
- Budgets: LOD0 182,345 tris total (placeable 171k; budget 1.5M), LOD1 64,484 (placeable 61.5k; budget 300k). Per
  building LOD0 median 60, p90 187, p99 974, max 2,379 tris; LOD1 median 22, max 662. The "< 25% of LOD0" LOD1 target is
  met by 234 buildings only (median ratio 0.33 above 100 tris): most are boxes of 10 to 60 tris a prism cannot beat, and
  their LOD1 equals LOD0 when it would not save 10%. Per-building numbers: `tris_lod0`, `tris_lod1`, `lod1_ratio` in the
  catalog. Files: 3,390 glbs + 110 tile glbs, 65 MB; first Godot import of the folder ~3 min on this box.
- Suppression now: 1,589 of the 5,371 game footprints (game/data/buildings.json) in the model's bounds are covered > 50%.
- Renders: `assets-src/downtown/renders/lod0_street_main_n.png` (Main St at street level, M1, Forward+, real shader),
  `lod0_aerial_se.png`, `stream_street.png` / `stream_aerial.png` (the streaming code below, run in a harness on the M1).

Catalog entry (`buildings[]`): slug, path, lod1, position [x, base y, z] (glb origin), tile [kx, kz], footprint (world XZ
rings, largest first), footprint_area_m2, height_m, base_elev_m, grade_y, terrain_under_footprint_y [min, max], tris_lod0,
tris_lod1, lod1_ratio, colour, seed, kind, under_landmark (landmark id or null), elevated_underside_share, county_match
{iou, centroid_err_m, name, base_elev_m, height_m} or null, landmarks (landmark points inside), source {model, group,
islands, tags}, textures []. Top level: summary, tiles [{tile, path, buildings, tris}], lod1_beyond_m 150, tile_m 256.

## Step 4, hand-off: world_builder.gd (owner: the world_builder agent)

Tested: the block below ran verbatim in a harness project on the downtown catalog + game/data/buildings.json (stubs for
the members it uses): `_dt_load` 43 ms on the M1, `_dt_covers` over 7,773 footprints 39 ms (1,547 covered), `_dt_stream`
from Main St (150, -470): 10 near tiles + 54 far tiles, 394 MeshInstance3Ds, no errors on Metal (the dummy renderer
prints RID noise for threaded glb loads; harmless).

1. Paste this block (e.g. after `_lm_lod1`):

```gdscript
# --- downtown: the City of Greenville Downtown Design District model (docs/CHECKPOINT-downtown.md) -------------------
# 1,635 surveyed buildings (assets/v2/downtown, catalog positions 1:1 in the game frame). A downtown footprint
# suppresses every kit / box footprint it covers by more than half. Streaming per 256 m tile, own root (not the
# tile nodes): tiles within DT_TILE_NEAR of a focus show per-building nodes (LOD0 to DT_NEAR, LOD1 beyond), farther
# ones (to RANGE.buildings) the tile's merged LOD1 (one draw call); per-building glbs are threaded-loaded one ring early.
const DT_CAT := "res://assets/v2/downtown/downtown_catalog.json"
const DT_NEAR := 150.0          # LOD0 inside, LOD1 beyond (per building)
const DT_TILE_NEAR := 300.0     # tile rect distance under which a tile shows per-building nodes (= COLLIDE_RANGE: hulls)
const DT_PREFETCH := 200.0      # threaded loads start this much farther out
const DT_CELL := 64.0
var dt_tiles := {}   # Vector2i -> {"far": tile LOD1 path, "b": [catalog entries]}
var dt_polys := []   # [PackedVector2Array, Rect2] of every placed ring
var dt_grid := {}    # Vector2i (DT_CELL) -> PackedInt32Array into dt_polys
var dt_shown := {}   # Vector2i -> ["near" | "far", Node3D]
var dt_root: Node3D

func _dt_load():
	dt_tiles.clear(); dt_polys.clear(); dt_grid.clear()
	if not FileAccess.file_exists(DT_CAT):
		return
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_CAT))
	var far := {}
	for t in cat.tiles:
		far[Vector2i(t.tile[0], t.tile[1])] = t.path
	for b in cat.buildings:
		if b.kind != "building" or b.under_landmark != null:  # bridges / decks: the road net has its own; hero glbs win
			continue
		var c := Vector2(b.position[0], b.position[2])
		if _under_landmark(c) or _in_falls(c):
			continue
		var k := Vector2i(b.tile[0], b.tile[1])
		dt_tiles.get_or_add(k, {"far": far.get(k, ""), "b": []}).b.append(b)
		for ring in b.footprint:
			var pv := PackedVector2Array()
			for q in ring:
				pv.append(Vector2(q[0], q[1]))
			var r := Rect2(pv[0], Vector2.ZERO)
			for q in pv:
				r = r.expand(q)
			var i := dt_polys.size()
			dt_polys.append([pv, r])
			for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
				for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
					dt_grid.get_or_add(Vector2i(x, z), PackedInt32Array()).append(i)

# true when more than half of footprint fp lies under downtown model footprints (the kit / box is then not built)
func _dt_covers(fp: PackedVector2Array) -> bool:
	if dt_polys.is_empty():
		return false
	var r := Rect2(fp[0], Vector2.ZERO)
	for q in fp:
		r = r.expand(q)
	var seen := {}
	var ov := 0.0
	for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
		for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
			for i in dt_grid.get(Vector2i(x, z), PackedInt32Array()):
				if seen.has(i) or not dt_polys[i][1].intersects(r):
					continue
				seen[i] = true
				for part: PackedVector2Array in Geometry2D.intersect_polygons(fp, dt_polys[i][0]):
					ov += _area(part) * (-1.0 if Geometry2D.is_polygon_clockwise(part) != Geometry2D.is_polygon_clockwise(fp) else 1.0)
	return ov > 0.5 * _area(fp)

func _dt_stream(focus: Array, sync := false):  # sync: checks / budget < 0, everything in range at once
	if dt_tiles.is_empty() or server:
		return
	if dt_root == null:
		dt_root = Node3D.new()
		dt_root.name = "downtown"
		add_child(dt_root)
	var switched := false
	for k: Vector2i in dt_tiles:
		var d := _tile_dist(k, focus)
		var cur: Array = dt_shown.get(k, ["", null])
		var want := ""
		if d < DT_TILE_NEAR or (cur[0] == "near" and d < DT_TILE_NEAR + 50.0):
			want = "near"
		elif d < RANGE.buildings + tier.hyst:
			want = "far"
		if d < DT_TILE_NEAR + DT_PREFETCH and not sync:
			for b in dt_tiles[k].b:
				for p: String in [b.path, b.lod1]:
					if not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
						ResourceLoader.load_threaded_request(p)
		if want == cur[0]:
			continue
		if want == "near" and not sync and (switched or not _dt_ready(k)):
			if cur[0] == "":  # keep the far mesh until the tile's glbs are loaded
				want = "far"
			else:
				continue
		if cur[1]:
			cur[1].queue_free()
		dt_shown.erase(k)
		if want == "":
			continue
		dt_shown[k] = [want, _dt_near(k) if want == "near" else _dt_far(k)]
		switched = switched or want == "near"  # at most one tile's per-building nodes a call (instantiate cost)

func _dt_ready(k: Vector2i) -> bool:
	for b in dt_tiles[k].b:
		for p: String in [b.path, b.lod1]:
			if not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_LOADED:
				return false
	return true

func _dt_scene(p: String) -> PackedScene:
	return ResourceLoader.load_threaded_get(p) if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED else load(p)

func _dt_meshes(n: Node, name: String, begin: float, end: float):
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.name = "buildings_dt_" + name  # _win_ok: the night windows overlay (windows.gdshader, UV.x seed)
		m.material_override = _bld_mat()
		m.visibility_range_begin = begin
		m.visibility_range_end = end
		if night_on:
			m.material_overlay = _win_mat

func _dt_near(k: Vector2i) -> Node3D:
	var n := Node3D.new()
	n.name = "near_%d_%d" % [k.x, k.y]
	for b in dt_tiles[k].b:
		var at := Vector3(b.position[0], b.position[1], b.position[2])
		var i0: Node3D = _dt_scene(b.path).instantiate()
		var i1: Node3D = _dt_scene(b.lod1).instantiate()
		i0.position = at
		i1.position = at
		n.add_child(i0)
		n.add_child(i1)
		_dt_meshes(i0, b.slug, 0.0, DT_NEAR)
		_dt_meshes(i1, b.slug + "_lod1", DT_NEAR, RANGE.buildings)
	dt_root.add_child(n)
	_mob_node(n)
	return n

func _dt_far(k: Vector2i) -> Node3D:
	var n := Node3D.new()
	n.name = "far_%d_%d" % [k.x, k.y]
	var p: String = dt_tiles[k].far
	if p != "" and ResourceLoader.exists(p):
		var i: Node3D = load(p).instantiate()  # glb node at the tile centre, vertices relative: identity here
		n.add_child(i)
		_dt_meshes(i, "tile_%d_%d" % [k.x, k.y], 0.0, RANGE.buildings)
	dt_root.add_child(n)
	return n
```

2. `build()`, the reset line (206 today, `sts.clear(); tiles.clear(); ...`): add `dt_shown.clear()` and
   `if dt_root: dt_root.free(); dt_root = null`.
3. `build()`, right after `_fb_open()` (line 266 today): `_dt_load()` (needs lm_rects and falls, both set above it).
4. `build()`, the footprint filter loop (the `for bi in _fb_n():` loop, lines 301-315 today), after `if _under_landmark(c): continue`:
   ```gdscript
		if _dt_covers(fp):  # the city's downtown model stands here (docs/CHECKPOINT-downtown.md)
			continue
   ```
   and after the loop (before `lap.call("b_filter_index")`): `for e in dt_polys: _index_poly(e[0])` (scatter, lamps and
   props keep out of the downtown buildings as they do of the boxes).
5. `stream()`, after `_stream_glbs(focus, -1, -1.0, budget_ms < 0)`: `_dt_stream(focus, budget_ms < 0)`.
6. Night windows need nothing more: the mesh instances are named `buildings_dt_*` (`_win_ok`), apply_night's
   find_children reaches dt_root (a child of world_builder), new ones get `_win_mat` when `night_on`.
7. Low / mobile tier: consider `DT_TILE_NEAR` 200 and `RANGE.buildings * 0.6` for the far tiles there (the far LOD1s are
   one draw call per tile; the near tiles are ~40 small meshes each).
8. check_world: the Liberty Bridge triangle budget (4M) gains at most the downtown LOD1 in view (~61.5k) plus ~10 near
   tiles of LOD0 (< 20k) and loses the suppressed boxes; the per-building colliders are the LOD0 hulls within 300 m.

Placement is 1:1: node y = catalog `position[1]` (the surveyed base). Where the game terrain is lower (up to 3 m, 527
buildings > 0.3 m) the skirt fills the gap; where it is higher the base is buried (grade_y keeps the windows above it).
A building that should snap instead can use `terrain.height` at its footprint low point minus 0.3, like `_box`.

## check_assets.gd snippet (owner: the checks agent)

In `_initialize()`, before `quit(1 if fails else 0)`. Tested in a project holding only the downtown folder: `OK
v2/downtown: 1695 buildings (LOD0 182345 tris, LOD1 64484 tris), 110 tile LOD1s`, 2.5 s after import.

```gdscript
	# downtown (docs/CHECKPOINT-downtown.md): every catalog building loads with LOD0 (one mesh, COLOR + UV2, the
	# -colonly hull) and LOD1, triangle counts as catalogued, the tile LOD1s load, totals within the budgets
	var dcp := "res://assets/v2/downtown/downtown_catalog.json"
	var dc = JSON.parse_string(FileAccess.get_file_as_string(dcp)) if FileAccess.file_exists(dcp) else null
	if not dc is Dictionary or dc.get("buildings", []).is_empty():
		print("FAIL v2/downtown/downtown_catalog.json: not loadable"); fails += 1
	else:
		var dbad := 0
		var t0 := 0
		var t1 := 0
		for b in dc.buildings:
			var errs: Array[String] = []
			for lod in [0, 1]:
				var p: String = b.path if lod == 0 else b.lod1
				var ps: PackedScene = load(p) if ResourceLoader.exists(p) else null
				if ps == null:
					errs.append(p.get_file() + " not loadable"); continue
				var r := ps.instantiate()
				var ms := r.find_children("*", "MeshInstance3D", true, false)
				var tris := 0
				for m: MeshInstance3D in ms:
					var arr := m.mesh.surface_get_arrays(0)
					tris += arr[Mesh.ARRAY_INDEX].size() / 3
					if arr[Mesh.ARRAY_COLOR] == null or arr[Mesh.ARRAY_TEX_UV2] == null: errs.append(p.get_file() + " no COLOR/UV2")
				if ms.size() != 1: errs.append("%s %d meshes" % [p.get_file(), ms.size()])
				if tris != int(b.tris_lod0 if lod == 0 else b.tris_lod1): errs.append("%s tris %d != catalog" % [p.get_file(), tris])
				if lod == 0 and r.find_children("*", "CollisionShape3D", true, false).is_empty(): errs.append("no -colonly hull")
				if lod == 0: t0 += tris
				else: t1 += tris
				r.free()
			if not errs.is_empty():
				print("FAIL v2/downtown/%s: %s" % [b.slug, ", ".join(errs)]); dbad += 1
		for t in dc.tiles:
			if not ResourceLoader.exists(t.path) or load(t.path) == null:
				print("FAIL %s: not loadable" % t.path); dbad += 1
		var ok := dbad == 0 and t0 < 1500000 and t1 < 300000
		print("%s v2/downtown: %d buildings (LOD0 %d tris, LOD1 %d tris), %d tile LOD1s" % ["OK  " if ok else "FAIL", dc.buildings.size(), t0, t1, dc.tiles.size()])
		fails += int(not ok)
```

## Not done / open

- Facade detail beyond the shader: the source has none (massing). If Bennett wants signage, it would be new art on top
  (the catalog's county names give 11 named buildings; businesses.geojson could name storefront bands).
- The TREES (2,791 groups) and "Manually placed trees" (2,682) in the model are the city's streetscape trees with real
  positions; not exported (the TreePlotter inventory is the terrain agent's source).
- Terms: the PDFs are modelling instructions only (no licence text). The files are the city's public design-review base
  models; see docs/DATA_SOURCES.md. The SketchUp API DLLs come from the importer's release (not committed: .gitignore).

## greenville-2014.skp (Bennett, added 2026-09-28): analysed, nothing merged

`~/Downloads/downtown/3d/greenville-2014.skp` (1.9 MB): SketchUp 2021 (21.0.0), Google Earth geolocation
(34.852663065, -82.397609593; UTM 17N 372233.199 / 3857594.777, equals -ModelTranslation to 4 mm), inches -> metres as the city
files. Dumped with the same skpdump path (`mkdir -p work/g14/tex; skpdump/run.sh dump greenville-2014.skp g14`; the output
dir must exist). Nominal transform (model axes = UTM grid axes, geo.py) fits the city frame: a free 2D similarity fit over 35
islands gave rotation 0.09 deg and shift 2.4 m, so no correction is applied; per-instance placement is loose (Google Earth
hand placement, up to ~15 to 60 m for individual instances) and per-island IoU with the 2025 massing is 0.5 to 0.9 for boxes.
Contents: 11 Google Earth terrain / snapshot groups (dropped), 4 "2D Man" figures (dropped), root-level massing boxes of ~25
downtown buildings (12-tri boxes, 130 to 500 in a few), and instances: Liberty-Building (22 tris), greenville-TEX (Landmark,
Insignia, a garage, stepped tower: textures Landmark.jpg, Insignia*.jpg), carolina first (307 tris, Caro-*.jpg), Camperdown
(1,406 tris, 69 m). 4,487 visible tris in all.
Result: every building except Camperdown has a 2025 counterpart in our catalog (Landmark = dt_p0283_m1028, Insignia =
dt_p0467_m0934, Carolina First = the tower at ~(39,-436), Liberty = dt_p0132_m0339) with equal or better height/footprint, and
the 2014 ones are pure massing with photo textures, so none replaces ours. The 2014 "Landmark" (stepped tower with a pyramid
cap, pink/cyan stripes) does not match Bennett's photo (straight fin shaft), so it was not used. Camperdown at about
(-316,-349) (west bank, beside the rail cut) has no building in buildings.geojson, the 2025 model or the aerial (lawn / road
edge): a 2014 proposal never built. `analyze_2014.py` prints the per-island table.
