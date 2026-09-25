# Checkpoint: terrain, canopy, land cover (2026-09-25)

Bennett: "Why is Paris Mountain depicted as a desert?? It is heavily forested." Cause: no canopy data anywhere, the
splat was an elevation rule (forest floor above 350 m), and the builder's pine grid ran after `TREE_CAP` (45,000) was
already spent by parks, streets and yards, so ~100 trees stood near Paris Mountain and ~40 near Furman. Fixed in the
data and the terrain; the tree scatter itself lives in `world_builder.gd` (not mine this window), so it ships as an
exact, tested hand-off (below).

## Data sources and requests

| what | source / request | license | output |
|---|---|---|---|
| Tree canopy | USFS NLCD Tree Canopy Cover 2021 v2021-4, 30 m. `curl "https://www.mrlc.gov/geoserver/mrlc_download/wcs?service=WCS&version=2.0.1&request=GetCoverage&coverageId=mrlc_download__nlcd_tcc_conus_2021_v2021-4&subset=X(x0,x1)&subset=Y(y0,y1)&format=image/geotiff"` with the EPSG:5070 box of the game frame's road extent snapped to the 30 m grid (exact URLs in `data/geo/nlcd_2021.json`) | public domain | `data/geo/nlcd_tcc_2021.tif` 939x1065 |
| Land cover | NLCD 2021 Land Cover, same request with `coverageId=mrlc_download__NLCD_2021_Land_Cover_L48` | public domain | `data/geo/nlcd_landcover_2021.tif` |
| Woods / lawns (edges) | Overpass: natural=wood/scrub/heath/grassland/bare_rock/scree/wetland, landuse=forest/meadow/grass/farmland/orchard/cemetery/recreation_ground/village_green, leisure=golf_course/pitch, ways + multipolygon relations, bbox 34.745,-82.54,35.004,-82.269 (`landcover_query()`) | ODbL | `tools/osm/cache/landcover_overpass.json` (3,287 elements) |

`python3 tools/bwg/export_canopy.py` (5 s) fetches the rasters; `python3 tools/osm/osm_to_world.py` (2.5 min) does the
rest. GeoServer drops the GeoTIFF tiepoint tags, so the grid is recorded in `nlcd_2021.json` (checked: canopy 0 on
the Reedy, Furman Lake and Lake Placid; Paris Mountain the darkest mass, `build/renders_terrain/debug/canopy.png`).
docs/DATA_SOURCES.md has the rows. docs/ATTRIBUTION.md (not mine) could add "NLCD 2021 / USFS TCC 2021, MRLC, public domain".

## What changed

- **`tools/osm/osm_to_world.py`** (new section "Land cover, canopy, carving" + "Painted terrain textures"):
  - `landcover_polys()` (Overpass land cover, validated JSON cache, relations assembled), `nlcd_sample()` (TM -> Albers
    on a 64 px lattice, bilinear TCC / nearest class), `fused_canopy()` (TCC, >= 62 % inside OSM woods, >= 35 % in
    scrub, 0 on water).
  - `canopy_raster()` -> **`game/data/canopy_8m.bin/.json`** (zlib uint8 [3562][3063][2] = canopy %, NLCD class, 90 =
    riparian within 40 m of the Reedy / county streams; 8 m, the whole road extent x -12.5..12 km, z -17.5..11 km) and
    `world.json["canopy"]` (file, grid, bytes). Mean 39.9 %, >= 40 % on 46.8 % of the grid, Paris Mountain 77 %.
  - `control_map(world, hm, lc)`: land cover instead of elevation. Six ids (`TEX`): 0 lawn (parks, OSM lawns,
    golf, cemeteries, NLCD developed classes), 1 forest floor (canopy >= ~40 %, >= ~65 % in town / parks), 2 dirt (NLCD
    barren, bare steep banks), 3 meadow (open undeveloped land, NLCD grass / pasture / crops / shrub, OSM meadow /
    farmland), 4 rock (slope > ~34 deg, OSM bare rock), 5 gravel (river banks 4..13 m from the Reedy line, 6 m along
    county streams, 5 m around lakes). Soft, noise-broken weights blurred 6 m; base = strongest, overlay = second,
    blend = its share (Terrain3D blend bits). No dirt band along the trail any more (roads checkpoint note). Pixels:
    lawn 14.5 M, forest 8.7 M, meadow 2.1 M, dirt 23 k, gravel 22 k, rock 365.
  - `river_carve()`: the Reedy (OSM line, chained, flow downhill) gets a channel: water level = running minimum of
    the natural ground minus 2.2 m (never more than 6 m under it), pinned to falls_park.glb's water at the footprint
    edges (pool -8.44 m, crest -0.44 m in the model frame, read from the glb's `water` mesh), flat water across a 7 m
    half-width buffer + the mapped water areas, banks rising 0.6 m/m. Untouched: the falls footprint (+8 m; model_y
    stays 4.547, corners identical), 31 road crossings (+6 m, feathered 25 m). 53,930 px carved, max 7.9 m (gorge below
    the falls).
  - `landmark_pads()`: every `<id>_layout.json` pad (rect, `polygon_ref`, circle; optional `y`, `blend_m`) flattened to
    the terrain height at the landmark origin (where world_builder puts the model's Y 0), feathered: sirrine_stadium
    field (moved up to 11.2 m: the stadium bowl), hampton_station (2 pads, 2.5 m), furman_bell_tower peninsula + shore
    lawn (0.7 m), paris_mountain_fire_tower_ruin summit circle (0.5 m, 6 m blend), travelers_rest_depot platform
    (1.2 m), greenville_zoo_gate plaza (1.1 m). hyatt_regency's layout has no pad key (nothing to flatten).
  - `clip_parks()`: `world.json` parks minus the Falls Park footprint and a 10 m river buffer, split into simple
    rings (the flat park polygon over the gorge was the "lawn over the plunge pool" in title_vista). 67 -> 75 rings.
  - `terrain_textures()` -> **`game/data/terrain_tex.bin/.json`** (4.6 MB): six 512 px painted layers with full mip
    chains (albedo + height, normal + roughness): flat colour fields with soft banded variation and brush dabs (lawn
    tufts, meadow straw strokes, forest leaf litter + moss + twigs, dirt pebbles, granite facets, river stones). The
    forest floor's small mips (level 2 up, fully from level 5) are a painted canopy seen from above, so beyond the
    trees' range the forest reads as treetops. Verified on the M1: Terrain3D keeps the custom mips (a magenta debug
    chain showed on the far slopes: `build/renders_terrain/debug/paris_magenta.png`). Preview: `debug/terrain_tex.png`.
  - Roads checkpoint / HANDOFF.md hand-offs applied to `game/data/landmarks.json`: the fire tower ruin (lat/lon inverted
    from the builder's (704.3, -11115.0) so the TM puts it exactly there), Furman bell tower heading 255.9 (no longer
    auto), `greenville_zoo_gate` (34.8446, -82.3872, approx, heading faces the road) and `travelers_rest_depot` (40 m
    north of Trailblazer Park, approx), both with their v2 glb as `model`; circle pads in the pipeline.
- **`game/world/terrain.gd`**: six Terrain3D texture assets from `terrain_tex.bin` (uv 0.05..0.12 per layer, normal
  depth 0.35, detiling), macro variation on, blend sharpness 0.55; `tint(i, season, snow)` / `apply_season(season,
  snow)` (per-layer season multipliers; fall warms the litter and far crowns, winter dries lawn and meadow); the far
  field colours forests as canopy (`FAR_COL`); Low / mobile loads the layers from mip 1 (256 px).
  **Proxy camera fix** (Bennett's "camera glued to the feet" on Android / Linux): the Camera3D that Terrain3D streams
  collision around now lives in its own never-rendered SubViewport (`Terrain3DProxyView`, UPDATE_DISABLED, sharing
  the World3D), `current = false`, never made current, cleared if it ever is. Before, it was the only other camera
  in the main viewport, so it became current when the title / player camera left. Verified headless: after the
  title camera is freed the main viewport has no camera (not the proxy); check_terrain's Terrain3D ray still hits. `_noise_tex()` keeps
  its signature (world_builder's berm) and returns the painted lawn. Region streaming radii unchanged.
- **`tools/check_terrain.gd`**: 6 textures with mips; splat lawn on Main St, forest floor on Paris Mountain, gravel
  on a Reedy bank; the Reedy 100..400 m from the falls sits >= 1.2 m below its banks (median 4.3 m); canopy raster:
  Paris Mountain >= 60 % (77), Furman trail corridor >= 30 % (39).
- **`tools/bwg/export_canopy.py`** (new), **`tools/bwg/handoff_world_builder.py`** (new: the hand-off as asserted text
  edits, used for every measurement below).
- Not touched: foliage_wind / impostor shaders, the foliage catalogs (not needed).

## Stills (M1 Mac Mini, Forward+, 1280x720, muted runner) in `build/renders_terrain/`

Before: `build/renders_verify/paris_mountain_golden.png`, `build/renders_verify/trail_furman_summer.png`,
`build/renders_light/after_forward_plus/title_vista.png`, `.../falls_park_lawn.png` (desert mountain, bare trail,
lawn over the plunge pool, pastel park polygons with tan blotches).
After: `*.png` = my files + the world_builder hand-off (Mac scratch clone `~/projects/srs-terrain-scratch`, never the
shared checkout); `shared/*.png` = the shared checkout with my files only; `debug/` = control map, canopy, texture
sheet, magenta far-mip test.

- title_vista: the plunge pool and cascade show; no lawn over the gorge (clip_parks + carve).
- falls_park_lawn: painted lawn with soft patches, no pastel polygons or tan blotches; the Reedy in its channel with
  gravel banks below the lawn. (The lawn still reads a touch bright in full sun; tune `SEASON_MUL` / the lawn field
  in `terrain_textures()` if the playtest agrees.)
- paris_mountain_golden (the ruin's summit viewpoint, fall 18:20): forest of red maple / oak / pine over leaf
  litter, the far slopes painted canopy in the haze. Without the hand-off (`shared/`) the summit is still sparse:
  the terrain alone cannot make trees.
- trail_furman_summer: the SRT near Furman runs between tree rows and canopy trees on both sides.

## Check results (this box, each run with its own XDG_DATA_HOME, after the last edit)

| | shared checkout (my files) | with the hand-off (scratch copy of the current files) |
|---|---|---|
| osm (`python3 tools/osm/osm_to_world.py`) | exit 0 (2 min 10 s) | - |
| check_terrain | PASS (6 textures, splat [0, 1, 5], channel median 4.3 m, canopy PM 77 % / Furman 39 %) | - |
| check_world High | PASS: static 1263 MB, RSS 1538 MB, bridge 3.82M tris | PASS: static 1638 MB, RSS 1851 MB, bridge 3.87M tris, 789k forest trees, inside the forest 0.63M foliage tris; paperclip OK |
| check_world --mobile | PASS: static 835 MB, RSS 1169 MB | PASS: static 896 MB, RSS 1188 MB (budget 1200) |
| `godot --headless --path game --quit` | 0 SCRIPT ERROR | 0 |

## Hand-off edits

### Proposed tiers (Bennett's 60 fps budget: full trees near, impostors far, terrain mips beyond)

| forest (`FOREST_TIERS`) | LOD0 to | LOD1 to | impostor to (+fade) | grid step | trees / 256 m tile | trees total |
|---|---|---|---|---|---|---|
| High | 40 m | 95 m | 650 m (+80) | 13 m | <= 400 | 789k |
| Low / Mobile | 30 m | 70 m | 380 m (+50) | 39 m (13 x 3.0) | <= 80 | ~90k |

Existing `TIERS` for the other trees are unchanged (High 80 / 190 / 450, Low 50 / 130 / 250). Beyond the impostor
range the Terrain3D forest floor's painted canopy mips carry the forest (no geometry). Terrain3D region radii unchanged.

### game/world/world_builder.gd (owner this window) and tools/check_world.gd

Apply with `python3 tools/bwg/handoff_world_builder.py game/world/world_builder.gd tools/check_world.gd` (every edit
asserts its anchor exists once; the check_world tile-kind edit is a regex). What it does:

1. **Canopy forest** `_forest(w)` after `_leaf_litter(w)`: jittered 13 m grid over the heightmap (x 3.0 on Low /
   mobile), a tree where `rand < smoothstep(25, 80, canopy %)` (x 0.6 in NLCD developed classes), `_free_spot`, at most
   400 trees per 256 m tile (80 on Low), `FOREST_CAP` 1,000,000 (not reached: 789k). Species by class: 42 evergreen 80 %
   loblolly; 43 mixed 50 % loblolly + willow oak / red maple / dogwood; 90 riparian red maple + willow oak (no sycamore
   / river birch asset); developed willow oak / red maple / magnolia; 41 deciduous oak / maple / dogwood + 20 % pine.
   Stored in `forest` (not `nature`): own tiers **FOREST_TIERS High full 40 / LOD1 to 95 / impostor to 650 (+80 fade);
   Low 30 / 70 / 380 (+50)**, so full trees stay in the near ring and impostor cards carry the rest; the terrain's
   canopy mips carry beyond. Trunk colliders for medium / mature (shared shape), tree_spots for hammocks.
2. The old pine-above-350 m grid loop is removed (regex, so the owner's `loading_tick()` inside it doesn't break the
   anchor; `_forest` calls `loading_tick()` per column when the builder has it). `TREE_CAP` 45,000 -> 100,000 so the trail rows are placed at all;
   trail rows skip 1.2 km around the Liberty Bridge (downtown streets / parks already line it; keeps 4M).
3. `_impostor_once(id)`: impostor material built once per id (the forest and nature MultiMeshes share it, so
   apply_season tints both).
4. Park polygons no longer drawn (`_polys("parks", ...)` removed): Terrain3D paints park lawns; `parks` still drives
   the park tree scatter.
5. `_terrain_snow`: `terrain.apply_season(season, snow)` (all six layers) and the berm lawn `terrain.tint(0, ...)`.
6. check_world: "parks" leaves the tile-kind tris list; `foliage_estimate` also counts `w.forest` with FOREST_TIERS;
   new line "canopy forest: N trees, M within 3 km of the Paris Mountain summit (want >= 20000)" and "foliage tris
   inside the Paris Mountain forest: High (budget 3.0M), Low (budget 1.2M)".

Resulting diffs against the current files (for review; the script is the source of truth):

```diff
--- wb_a.gd	2026-09-25 19:31:56.098806408 -0400
+++ wb_b.gd	2026-09-25 19:31:56.135659049 -0400
@@ -21,7 +21,19 @@
 const FLOWERS = ["wildflowers_black_eyed_susan", "wildflowers_coneflower"]
 const BANK = ["river_cane", "fern_cluster"]
 const PINE_M = 350.0                 # absolute elevation above which trees are loblolly pine
-const TREE_CAP = 45000
+const TREE_CAP = 100000  # was 45000: parks + streets + yards spent it before the trail rows (~40 trees near Furman)
+# Canopy forest (docs/CHECKPOINT-terrain.md): res://data/canopy_8m.bin (tools/osm canopy_raster: NLCD 2021 tree canopy
+# cover + land cover, OSM woods) on a jittered FOREST_STEP grid (x 3.0 on Low / mobile: its 1.2 GB budget): a tree where
+# rand < smoothstep(25, 80, canopy %) (x 0.6 in developed classes, whose yards and streets already get trees),
+# species by land cover. Own draw tiers: LOD0 / LOD1 close, impostors far; the terrain's painted canopy mips carry
+# the forest beyond (terrain.gd, tools/osm terrain_textures).
+const FOREST_CAP = 1000000
+const FOREST_STEP = 13.0
+const FOREST_TILE_CAP = {"High": 400, "Low": 80}  # trees per 256 m tile (a full-canopy tile at 13 m holds ~390)
+const FOREST_TIERS = {"High": {"full": 40.0, "young": 95.0, "fade": 650.0, "margin": 80.0},
+	"Low": {"full": 30.0, "young": 70.0, "fade": 380.0, "margin": 50.0}}
+var forest := {}  # <species>_<age> -> Array[Transform3D]: canopy forest trees (FOREST_TIERS)
+var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)
 const GROUND_CAP = 80000
 const PROPS = "res://assets/models/props/%s.glb"
 const CELL = 32.0                   # spatial hash cell, m
@@ -173,7 +185,7 @@
 	for c in get_children():
 		c.free()
 	lamp_grid.clear(); lamp_pool.clear(); cobra_grid.clear(); cobra_pool.clear(); seats.clear(); food_trucks.clear(); market_tents.clear(); bcycle_docks.clear(); counters.clear(); leaf_cells.clear(); porch_grid.clear(); porch_pool.clear(); house_porch.clear(); house_counts.clear(); _house_spots.clear(); _emissive.clear(); night_on = false; slides.clear(); elevators.clear(); trail_bridges.clear(); span_decks.clear(); berm = {}; _berm_rect = Rect2(); _berm_grass.clear(); trail_gates.clear(); kiosks.clear(); jets.clear(); path_lights = 0; windsocks.clear(); anchors.clear()
-	nature.clear(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); bld_grid.clear(); stats.clear()
+	nature.clear(); forest.clear(); _imps.clear(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); bld_grid.clear(); stats.clear()
 	sts.clear(); tiles.clear(); tile_bodies.clear(); lm_rects.clear(); mills.clear(); mill_done.clear(); kits.clear()
 	hero_lights.clear(); _hero_n.clear(); _dropped.clear(); trolley_stops.clear()
 	_later.clear(); _built.clear(); _passes.clear(); _specs.clear(); _mms.clear(); _mm_src.clear(); _mm_use.clear(); _bspecs.clear(); _bcol.clear(); _cols.clear(); _em_rules.clear(); _em_mats.clear(); _seasoned.clear()
@@ -257,7 +269,7 @@
 	_trail_marks(w)
 	_ribbons("river", w.river, 14.0, Y.river, COL.river, true)
 	var parks: Array = w.parks.filter(func(p): return not _in_falls(_centroid(p)))
-	_polys("parks", parks, Y.parks, COL.park)
+	# parks: Terrain3D paints their lawn (tools/osm control_map); `parks` still drives the park tree scatter
 	for p in w.water.filter(func(p): return not _in_falls(_centroid(p))):
 		_water_plane(PackedVector2Array(p.map(_v2)))
 	lap.call("ribbons+polys")
@@ -1422,7 +1434,7 @@
 					_tree(Vector2(p.x, p.z), "dogwood" if rng.randf() < 0.4 and _has(FOLIAGE % "dogwood_mature") else "southern_magnolia")
 	_along(w.trail, 12.0 / d, func(p, n):
 		for side in [-1, 1]:
-			if rng.randf() >= 0.3:
+			if rng.randf() >= 0.3 and p.length() > 1200.0:
 				_tree(p + n * 5.0 * side, "willow_oak" if rng.randf() < 0.5 else "red_maple"))
 	_along(w.trail, 4.0 / d, func(p, n):
 		for side in [-1, 1]:
@@ -1432,21 +1444,10 @@
 	_along(w.river, 6.0 / d, func(p, n):
 		for side in [-1, 1]:
 			_ground(BANK[rng.randi() % 2], p + n * rng.randf_range(8.0, 10.0) * side))
-	var hm: Dictionary = terrain.meta
-	var g := 32.0 / sqrt(d)
-	var x := float(hm.top_left_x_m)
-	while x < hm.top_left_x_m + hm.cols * hm.px_m:
-		loading_tick()
-		var z := float(hm.top_left_z_m)
-		while z < hm.top_left_z_m + hm.rows * hm.px_m:
-			var p := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * g
-			if terrain.height(p.x, p.y) + hm.ground_m > PINE_M and rng.randf() < 0.7:
-				_tree(p, "loblolly_pine")
-			z += g
-		x += g
 	_neighborhood_dressing(w)
 	_pocket_parks()
 	_leaf_litter(w)
+	_forest(w)
 	for e in _berm_grass:
 		nature.get_or_add(e[0], []).append(e[1])
 	_berm_grass.clear()
@@ -1474,11 +1475,81 @@
 				_multimesh("nature_" + id + "_mid", FOLIAGE % young, nature[id].map(func(x): return x.scaled_local(Vector3.ONE * k)), "trees", [t.full, t.young, 0.0])
 			else:
 				_multimesh("nature_" + id + "_mid", FOLIAGE % id, nature[id], "trees", [t.full, t.young, 0.0])
-			var imp := _impostor(id)
+			var imp := _impostor_once(id)
 			_multimesh("nature_" + id + "_card", FOLIAGE % id, nature[id], "trees", [t.young, t.fade, t.margin], imp[0] if imp else _card(id), imp[1] if imp else null)
+	var ft: Dictionary = FOREST_TIERS.Low if density < 1.0 else FOREST_TIERS.High
+	for id in forest:
+		var lod1: String = FOLIAGE % (id + "_lod1")
+		_multimesh("nature_f_" + id, FOLIAGE % id, forest[id], "trees", [0.0, ft.full, 0.0])
+		_multimesh("nature_f_" + id + "_mid", lod1 if _has(lod1) else FOLIAGE % id, forest[id], "trees", [ft.full, ft.young, 0.0])
+		var fimp := _impostor_once(id)
+		_multimesh("nature_f_" + id + "_card", FOLIAGE % id, forest[id], "trees", [ft.young, ft.fade, ft.margin], fimp[0] if fimp else _card(id), fimp[1] if fimp else null)
 	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile
 		_mob_mat(m)
 
+func _impostor_once(id: String) -> Array:
+	if not _imps.has(id):
+		_imps[id] = _impostor(id)
+	return _imps[id]
+
+func _forest_species(cls: int, r: float) -> String:
+	match cls:
+		42:  # evergreen: loblolly / shortleaf pine stands
+			return "loblolly_pine" if r < 0.8 else ("willow_oak" if r < 0.9 else "red_maple")
+		43:  # mixed: Paris Mountain's pine-hardwood slopes
+			return "loblolly_pine" if r < 0.5 else ("willow_oak" if r < 0.75 else ("red_maple" if r < 0.93 else "dogwood"))
+		90:  # riparian (the Reedy and county streams): ponytail: no sycamore / river birch asset yet
+			return "red_maple" if r < 0.5 else ("willow_oak" if r < 0.9 else "loblolly_pine")
+		21, 22, 23, 24:  # town canopy: willow oak and red maple streets, magnolias
+			return "willow_oak" if r < 0.5 else ("red_maple" if r < 0.75 else ("southern_magnolia" if r < 0.87 else ("loblolly_pine" if r < 0.95 else "dogwood")))
+		_:  # 41 deciduous hardwoods, shrub, the rest
+			return "loblolly_pine" if r < 0.2 else ("willow_oak" if r < 0.55 else ("red_maple" if r < 0.88 else "dogwood"))
+
+func _forest(w: Dictionary):
+	var c: Dictionary = w.get("canopy", {})
+	if c.is_empty() or not FileAccess.file_exists(c.file):
+		return
+	var im := Image.create_from_data(int(c.cols), int(c.rows), false, Image.FORMAT_RG8,
+		FileAccess.get_file_as_bytes(c.file).decompress(int(c.bytes), FileAccess.COMPRESSION_DEFLATE))
+	var hm: Dictionary = terrain.meta
+	var o := Vector2(c.top_left_x_m, c.top_left_z_m)
+	var top := Vector2i(int(c.cols) - 1, int(c.rows) - 1)
+	var g := FOREST_STEP * (1.0 if density >= 1.0 else 3.0)
+	var trunk := CylinderShape3D.new()
+	trunk.radius = 0.3
+	trunk.height = 4.0
+	var n := 0
+	var per_tile := {}
+	var tcap: int = FOREST_TILE_CAP.High if density >= 1.0 else FOREST_TILE_CAP.Low
+	var x := float(hm.top_left_x_m)
+	while x < hm.top_left_x_m + hm.cols * hm.px_m and n < FOREST_CAP:
+		if has_method("loading_tick"):
+			call("loading_tick")  # the loading screen's progress / frame pump
+		var z := float(hm.top_left_z_m)
+		while z < hm.top_left_z_m + hm.rows * hm.px_m:
+			var p := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * g
+			var v := im.get_pixelv(Vector2i(((p - o) / c.px_m).floor()).clamp(Vector2i.ZERO, top))
+			var cov := v.r * 255.0
+			var cls := roundi(v.g * 255.0)
+			var tk := _tkey(p)
+			if cov >= 25.0 and rng.randf() < smoothstep(25.0, 80.0, cov) * (0.6 if cls >= 21 and cls <= 24 else 1.0) and per_tile.get(tk, 0) < tcap and _free_spot(p):
+				per_tile[tk] = per_tile.get(tk, 0) + 1
+				var sp := _forest_species(cls, rng.randf())
+				var age := _age()
+				forest.get_or_add(sp + "_" + age, []).append(_yaw(p, rng.randf_range(0.85, 1.2)))
+				tree_spots.append(p)
+				tree_species.append(sp + "_" + age)
+				if age != "young":
+					_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
+				n += 1
+			z += g
+		x += g
+	stats.forest = n
+	var per := {}
+	for id in forest:
+		per[id] = forest[id].size()
+	stats.forest_ids = per
+
 # Codex impostor: a unit quad (the shader billboards and sizes it from the JSON framing) + its material.
 func _impostor(id: String) -> Array:
 	var js := "res://assets/v2/foliage/%s_impostor.json" % id
@@ -4079,11 +4150,9 @@
 var _season_grass := Color("#6E8A3A")
 func _terrain_snow(snow: float):
 	if terrain and terrain.t3d and terrain.t3d.assets:
-		for i in terrain.MATS.size():
-			var base: Color = _season_grass if i == 0 else terrain.MATS[i][0]
-			terrain.t3d.assets.get_texture(i).albedo_color = base.lerp(Color(0.86, 0.88, 0.92), snow * 0.8) / terrain.MATS[i][0]
-	if _berm_mat:  # the embankment's grass follows the terrain's
-		_berm_mat.albedo_color = _season_grass.lerp(Color(0.86, 0.88, 0.92), snow * 0.8) / terrain.MATS[0][0]
+		terrain.apply_season(season if season != "" else "fall", snow)
+	if _berm_mat:  # the embankment's grass follows the terrain's lawn
+		_berm_mat.albedo_color = terrain.tint(0, season if season != "" else "fall", snow)
 
 func _wet(dt: float):
 	_wet_t -= dt
@@ -4225,7 +4294,7 @@
 	grass.uv1_scale = Vector3.ONE * 0.1
 	grass.roughness = 0.95
 	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
-	grass.albedo_color = _season_grass / terrain.MATS[0][0]
+	grass.albedo_color = terrain.tint(0, season if season != "" else "fall")
 	_berm_mat = grass
 	var st := SurfaceTool.new()
 	st.begin(Mesh.PRIMITIVE_TRIANGLES)
```

```diff
--- cw_a.gd	2026-09-25 19:31:56.103407853 -0400
+++ cw_b.gd	2026-09-25 19:31:56.132764935 -0400
@@ -95,40 +95,46 @@
 	var cards := 0
 	var cells := {}
 	var heights := {}
-	for id in w.nature:
-		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
-		var tree := age in ["young", "medium", "mature"]
-		var ts: Array = w.nature[id]
-		for i in range(0, ts.size(), step):
-			var o: Vector3 = ts[i].origin
-			var d := cam.distance_to(o)
-			var path: String = w.FOLIAGE % id
-			var scale := 1.0
-			var card := false
-			if not tree:
-				if d > t.ground + t.gmargin: continue
-			elif d > t.fade + t.margin: continue
-			elif d >= t.young: card = true
-			elif d >= t.full and w._has(w.FOLIAGE % (id + "_lod1")):
-				path = w.FOLIAGE % (id + "_lod1")
-			elif age != "young" and d >= t.full:
-				var yp: String = w.FOLIAGE % (id.trim_suffix(age) + "young")
-				if not heights.has(id): heights[id] = w._height(path) / w._height(yp)
-				path = yp
-				scale = heights[id]
-			if card:
-				per_inst += 2 if w.foliage_mats.has("impostor:" + id) else 4
-				cards += 1
-				var ck := ["card", 1.0, Vector2i((Vector2(o.x, o.z) / w.CELLS.trees).floor())]
-				var cc: Array = cells.get_or_add(ck, [INF, 0])
-				cc[1] += 1
-				continue
-			var tab := lods(path)
-			per_inst += lod_tris(tab, d, scale, thr_px, width_px)
-			var key := [path, scale, Vector2i((Vector2(o.x, o.z) / w.CELLS["trees" if tree else "grass"]).floor())]
-			var c: Array = cells.get_or_add(key, [INF, 0])
-			c[0] = minf(c[0], Vector2(o.x - cam.x, o.z - cam.z).length())  # ~ nearest point of the cell box
-			c[1] += 1
+	var sets := [[w.nature, t]]  # + the canopy forest (world_builder FOREST_TIERS)
+	if "forest" in w:
+		sets.append([w.forest, t.merged(w.FOREST_TIERS.High if t.full >= 80.0 else w.FOREST_TIERS.Low, true)])
+	for st in sets:
+		var src: Dictionary = st[0]
+		var tt: Dictionary = st[1]
+		for id in src:
+			var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
+			var tree := age in ["young", "medium", "mature"]
+			var ts: Array = src[id]
+			for i in range(0, ts.size(), step):
+				var o: Vector3 = ts[i].origin
+				var d := cam.distance_to(o)
+				var path: String = w.FOLIAGE % id
+				var scale := 1.0
+				var card := false
+				if not tree:
+					if d > tt.ground + tt.gmargin: continue
+				elif d > tt.fade + tt.margin: continue
+				elif d >= tt.young: card = true
+				elif d >= tt.full and w._has(w.FOLIAGE % (id + "_lod1")):
+					path = w.FOLIAGE % (id + "_lod1")
+				elif age != "young" and d >= tt.full:
+					var yp: String = w.FOLIAGE % (id.trim_suffix(age) + "young")
+					if not heights.has(id): heights[id] = w._height(path) / w._height(yp)
+					path = yp
+					scale = heights[id]
+				if card:
+					per_inst += 2 if w.foliage_mats.has("impostor:" + id) else 4
+					cards += 1
+					var ck := ["card", 1.0, Vector2i((Vector2(o.x, o.z) / w.CELLS.trees).floor())]
+					var cc: Array = cells.get_or_add(ck, [INF, 0])
+					cc[1] += 1
+					continue
+				var tab := lods(path)
+				per_inst += lod_tris(tab, d, scale, thr_px, width_px)
+				var key := [path, scale, Vector2i((Vector2(o.x, o.z) / w.CELLS["trees" if tree else "grass"]).floor())]
+				var c: Array = cells.get_or_add(key, [INF, 0])
+				c[0] = minf(c[0], Vector2(o.x - cam.x, o.z - cam.z).length())  # ~ nearest point of the cell box
+				c[1] += 1
 	var per_cell := 0
 	var card_tris := 2 if w.foliage_mats.keys().any(func(k): return k.begins_with("impostor:")) else 4
 	for key in cells:
@@ -376,7 +382,7 @@
 	for g in geo:
 		var kind: String = g.name.rsplit("_", true, 2)[0] if g.get_parent().name.begins_with("tile_") else "other"
 		by_kind[kind] = by_kind.get(kind, 0) + tris(g)
-	for k in ["streets", "trail", "river", "parks", "water", "buildings"]:
+	for k in ["streets", "trail", "river", "water", "buildings"]:  # parks: Terrain3D lawn (tools/osm control_map)
 		print("%-18s tris=%d" % [k, by_kind.get(k, 0)])
 		bad += int(by_kind.get(k, 0) == 0)
 	var glb: int = w.landmarks.values().filter(func(l): return l.get_child_count() and not l.get_child(0) is MeshInstance3D).size()
@@ -531,6 +537,17 @@
 	bad += int(holes.has(false) or inside > 0 or gtrees != 6 or rusty == null or col == null)
 	print("nature instances=%d density=%.1f quality=%s props %s" % [w.stats.get("nature", 0), w.density, w.stats.get("quality"), w.stats.get("props")])
 	print("foliage per species %s" % [w.stats.get("species")])
+	var pm_n := 0
+	for id in w.forest:
+		for x: Transform3D in w.forest[id]:
+			pm_n += int(Vector2(x.origin.x + 929.0, x.origin.z + 10678.0).length() < 3000.0)
+	print("canopy forest: %d trees (%s), %d within 3 km of the Paris Mountain summit (want >= 20000)" % [w.stats.get("forest", 0), w.stats.get("forest_ids", {}), pm_n])
+	bad += int(pm_n < 20000)
+	var fcam := Vector3(-500.0, w.terrain.height(-500.0, -9800.0) + 1.7, -9800.0)  # inside the Paris Mountain forest
+	var fe_h := foliage_estimate(w, fcam, w.TIERS.High, 4.0, 1920.0, 1)
+	var fe_l := foliage_estimate(w, fcam, w.TIERS.Low, 8.0, 1280.0, 1)
+	print("foliage tris inside the Paris Mountain forest: High %.2fM (budget 3.0M), Low %.2fM (budget 1.2M), cards %d / %d" % [fe_h[1] / 1e6, fe_l[1] / 1e6, fe_h[2], fe_l[2]])
+	bad += int(fe_h[1] > 3e6 or fe_l[1] > 1.2e6)
 	var sp: Dictionary = w.stats.get("species", {})
 	for k in ["willow_oak", "loblolly_pine", "southern_magnolia", "crepe_myrtle", "red_maple", "grass_cluster_1", "fern_cluster", "wildflowers_coneflower", "river_cane"]:
 		bad += int(sp.get(k, 0) == 0)
```

### tools/render_stills.gd (owner: renders)

`densest_trail()` counts `w.nature` only; count the canopy forest too so the Furman pose finds the tree-lined stretch.
Replace its first loop with:
```gdscript
	for src: Dictionary in [w.nature, w.forest if "forest" in w else {}]:
		for id in src:
			if id.get_slice("_", id.get_slice_count("_") - 1) not in ["young", "medium", "mature"]:
				continue  # trees only (ground cover ids have no age suffix)
			for tr: Transform3D in src[id]:
				var k := Vector2i((Vector2(tr.origin.x, tr.origin.z) / 10.0).floor())
				cell[k] = cell.get(k, 0) + 1
```

## Left

- Performance: the forest adds ~11-17 s of build time on High (scatter stage ~5 s -> 17 s here; 2.4 M grid cells in
  GDScript) and ~370 MB static; a per-tile lazy forest emitter (generate a tile's trees when it streams in, seeded by
  the tile key) would remove both and is the next step if load time matters on phones.
- Mobile RSS is 1188 / 1200 MB with the hand-off: little headroom for other agents' growth.
- No sycamore / river birch / tulip poplar / chestnut oak assets: riparian and mountain mixes use red maple, willow oak,
  loblolly and dogwood (Codex queue when Astra reopens).
- NLCD is 2021 and 30 m; OSM woods only sharpen edges where mapped. Subdivisions cleared since 2021 still read as forest.
- Rock is rare (365 px): the 4 m contour heightmap has few slopes over 34 deg; the Falls gorge rock is the glb's.
- The river channel keeps road crossings level (bridge fills) and ramps into them over 25 m; the water ribbon rises
  a little onto each fill. Trail bridges span the carved channel (their ends land on the natural banks).
- The far-field mesh (beyond the 4 km Terrain3D radius) is still not season-tinted.
