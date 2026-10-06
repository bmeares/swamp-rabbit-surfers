# b33: Main St at Falls Park, Furman College Way, Deck hitches (2026-10-04)

Geometry and performance pass for Bennett's requests:

1. "On Main Street by Falls Park, remove the concrete bollards and semicircle that is in the middle of the roadway."
2. "The path to McHan St can also go through Falls Park, so you need to add Furman College Way."
3. Other gameplay, geometry and performance improvements, Steam Deck first.

## 1. What was in S Main St, and how it was removed

**The bollards and semicircle.** The cause was `falls_district.json`'s `old_mill_garden` feature at (-103.3, 47.7). `falls_district.gd _garden()` draws it as a 9 x 6.3 m stone disc with 20 concrete edge blocks around its rim. It also had a seasonal flower bed. Its centre was only 6.5 m from the S Main St centreline, so about half of the ellipse, with its blocks, shrubs and pink blooms, lay across the carriageway by the Falls Park Dr signal.

The fix:
- The feature and its flower anchor are removed from `game/data/falls_district.json`.
- `tools/build_falls_district.py` has the same change, so a regeneration keeps it out.
- The road surface, kerb and collider there were always the street's own, so the street is now continuous.

**Same problem elsewhere.** `rock_quarry_garden` (Cleveland Park) overlapped Sherwood St in the same way. It now sits 10 m further into the park, at (740, 370), set with `XZ_OVERRIDE` in the builder.

**Other objects found in the S Main lanes by the new check:**
- **Six sidewalk planters on the Main St bridge.** The every-25 m planter rule used the tertiary width (planters at 6.2 m), but the bridge is drawn 17 m wide. They are now skipped on the bridge (`_main_bridge()`) and checked against the real carriageway everywhere (`in_carriageway()`).
- **Two restaurant patio picnic tables** in S Main's parking band at (-96, 37) and (-62, 18). They were placed from OSM sidewalk points, which lie inside the widened Main St bands. Patio tables now need to be 1.2 m clear of any carriageway.
- **An SRT trail-sign post** in the bridge lane at (-40, -33). Trail signs now step back along the trail until they are off the carriageway.
- **Falls Park bench-trail retaining walls** (GIS walk `gis_20_0`, which passes under the bridge's east abutment) rose through the deck into both lanes at (-5, -71). `_bench_emit` now keeps a wall below the street surface wherever it lies in a carriageway.

**Elsewhere.** A 2014-model brick strip, `dt_m0055_p0153`, stood 3 m proud across the SRT's north edge in Falls Park, exactly where Furman College Way meets the trail. It is now dropped from the downtown set and reserves no footprint.

## 2. Furman College Way

**Source.** OSM has five "Furman College Way" ways.
- 41373264 (east of the Falls) and 337669899 (its turning loop) are already the SRT's own line through the park, so they are not duplicated.
- The missing piece is the hill: way 12409467 runs from the SRT at the south edge of Falls Park up to the top of the bank, and way 1072519367 continues to the Howe St / University St / University Ridge roundabout.

**Data.** `tools/osm/osm_to_world.py furman_college_way()` adds the lane to `world.json` (also `--furman-only` to patch without a full rebuild):
- 261 m long and 5 m wide (`"width_m"`).
- Class `cycleway`, so it is drawn as asphalt with no lines and `traffic.gd`'s `V` table gives it no cars. Crowd cyclists and pedicabs use it.
- Its east end shares the SRT vertex (-46.6, 171.8), and its west end shares the roundabout vertex (-261.1, 300.7).
- `world_builder.gd` reads `width_m` for the ribbon width.

**Grading.** The lane rises 18.8 m. The DEM under it was a 4 m-pixel saw with 2 m steps of 20-40 %, a 40-75 % side slope, and a 4 m drop into the SRT's cutting at its foot. `tools/osm/path_grade.py` now runs a second, "late" road pass for ways with a numeric `"grade"` (0.08 here), after the trail grading, so that the lane's foot meets the trail's cut bed. This pass:
- iterates the slope-limited profile to convergence (400 rounds instead of 8);
- levels the lane across (absolute heights, not a delta), with the flat band widened to width/2 + 2 m;
- allows cuts of up to 5 m.

`path_grade.json` changed in 261 pixels, all inside the lane's bounding box. Every other edit, bridge, road half-width and sidewalk entry is byte-identical; a rerun on the old inputs reproduced the old file exactly.

**Trees.** Aerial forest trees on the lane were cleared at runtime (`_late_segs` / `_on_late_way()` in `_aerial_gen`); two trunk colliders had stood in it. The offline tree points did not know the lane.

**Search.** The map/search entry was already present (from county streets), and the `world.json` road now gives the map its label.

**Guidance.** `story_routes.json` is rebuilt by `tools/build_story_routes.py` and includes the lane automatically. Two additions:
- **"Falls Park" connector.** The SRT runs under S Main St at the bridge, so there was no walkable link from Main St into the park in the graph. The connector runs from the S Main / Falls Park Dr signal down the west-bank walk to the SRT north of the Liberty Bridge. It was found by a 1 m grid search over the built game's colliders (steps < 0.3 m, a clear 0.5 x 1.4 m box) and simplified to 0.3 m.
- **Route lengths.** Main St Mike's Pizza → McHan St is 1,510 m by Augusta / University (still the shortest). Through Falls Park, the SRT, Furman College Way and Howe St it is 1,530 m. Both routes exist in the graph; guidance takes the park route whenever the player is in or near the park.

## 3. Performance (Steam Deck paths)

**Headless route bench:** this workstation, `godot --headless --max-fps 60 -- --bench --steam-deck --quality=Basic`, city route, 120 s. "Before" is the tree with the geometry changes but without the terrain changes.

| | 1 % low | 0.1 % low | frames ≥ 50 ms | max frame ms | `terrain` hitches ≥ 50 ms |
|---|---:|---:|---:|---:|---:|
| before | 31.5 | 20.4 | 3 | 54.4 | 3 (at -536,-314 / -1190,-783 / 140,-494) |
| after | 31.8 | 23.4 | **1** | **52.5** | **0** |

**Cause.** The "terrain" hitches were 29-43 ms frames each time a Terrain3D region (1 km) streamed in, about every kilometre of riding. New sub-spans (`terrain_region`, `terrain_maps`, `terrain_cuts`, `terrain_found`, `terrain_prep_*`) showed that 18-25 ms of each was building the region's maps on the main thread: the raster blit, RH → RF conversion, and the control map's WebP decode, deflate and inflate.

**Fix** (`game/world/terrain.gd`):
- `_region_maps*` now make the maps on a high-priority `WorkerThreadPool` task once the region is within 640 m of the stream radius. The main thread only builds the `Terrain3DRegion` from them.
- It makes them itself if the task is not done, and waits for the task if it is still running.
- The job reads only `img` (written only at load) and the control file; `_north_ctl`'s cache is under a mutex.
- Prefetched maps for regions passed by are dropped. `_exit_tree` waits for the tasks.
- **Measured:** `terrain_region` fell from 18-25 ms to about 0 per load; `terrain_prep_wait` and `terrain_prep_sync` are 0.

**Foundation regions** (`_foundation_stream`): when several 1 km foundation regions came into range on one tick, they all built in that frame (SurfaceTool normals plus the concave-shape BVH). Now one region is built per tick; the rest follow on later ticks via `_found_pending`, 512 m ahead of need. Install still builds all of them.

**Errors fixed.** `game/world/pipeline_warmup.gd` raised "Nonexistent function 'surface_get_format' in base 'SphereMesh' / 'CylinderMesh'" errors on every Mac launch. Primitive meshes are now handled without that call.

**Still open:** a single `crowd_agents` spike of about 30 ms at the route start, (3, -30) by the Falls. A `crowd_classify` sub-span is added so the next run can name it. It occurs once per run.

## Verification

**`tools/check_b33_geometry.gd`** (new; main scene, fresh user dir): **B33_GEOMETRY PASS**, 31 / 31.
- S Main St by Falls Park: 440 travel-lane samples from the Falls Park Dr signal over the bridge; no raised surface or obstacle (the parking bands hold parked cars by design).
- No street furniture in any carriageway within 600 m of the Falls; every Falls garden, plaza and lawn disc is off the carriageways.
- Furman College Way:
  - present end to end, a cycleway joined to the roundabout and the SRT vertices, with no traffic;
  - drawn the whole way;
  - walked every 0.5 m at the centre and ±1.6 m: worst step 0.142 m (wheel step 0.25), worst 2 m grade 14 %, worst cross slope 15.5 %, normals ≥ 0.895;
  - no obstacles.
- The Falls Park connector, walked from S Main St down to the SRT: climbs < 0.35 m (worst 0.19 m), with one 0.4 m drop over the SRT slab's own edge coping at its north end, which is allowed and documented in the check.
- Story routes: Mike's Pizza → 4 / 5 / 9 McHan St exist; a route forced through Falls Park and up Furman College Way exists (1,530 m).

**Other checks:**
- `check_statues_offroad.gd`: PASS.
- `check_traffic.gd`: FAIL, "longest stand-still 116 s", a car on a living street at (322, -385), well away from any change here. The tree also carries earlier WIP in `traffic.gd` that doubled the car budgets. Not investigated.

**Mac stills.** Mac Mini, M1, Metal, High, noon; `build/`-less, in `~/srs-b33/{before,after}/shots` on the Mac and the scratchpad here.
- Before: the garden disc and its blocks in S Main's lane (`02_mainst_far_n`).
- After: a clean street there (`02`, `04_mainst_garden_spot`); the bridge lanes clear; the trail sign on the sidewalk (`03`).
- Furman College Way (`05`-`09`): a smooth asphalt lane up the wooded bank, with crowd cyclists riding it.

## Launch caches

Inputs changed: `world_builder.gd`, `terrain.gd`, `falls_district.gd`, `falls_district.json`, `world.json`, `path_grade.json`.

**Rebaked:** `python3 tools/bake_launch_cache.py` was run after the last edit (`/tmp/srs-b5-bootstrap` was wiped first). Results:
- Basic 17.88, Low 20.15, High 25.56 and Ultra 25.57 MiB; compacted 93.3 → 57.6 MB, 4 verified.
- `game/data/bootstrap/manifest.json`: all 27 md5s match the current sources (the same check as `tools/build_release.py`).
- `check_b33_geometry.gd` was rerun on the baked caches: PASS.

Any later edit to a cache input by another agent needs another bake.

## Hooks outside my ownership

None. Every edit is in `game/world/`, `game/crowd/`, `game/data/*.json` (not `content/`), `tools/osm/`, `tools/build_falls_district.py`, `tools/build_story_routes.py` and the new check.

## Follow-ups (2026-10-04, later)

### 1. Floating tree canopies beside Furman College Way

**What it was.** The trees were not mis-snapped. A data probe compared every tree, scatter item and prop within 25 m of the lane with the graded ground (`surface_y`, the Terrain3D data and the collider), on both a fresh build and the baked caches. All of them sit on the graded terrain (within 0.3 m). The "floating" canopies were two kinds of tree that the regrade left badly placed:
- **Trees on the cut's lip or at the fill's foot.** The lane is cut up to 5 m into the bank. City inventory trees that stood in the old lane were nudged to its verge, 4.5 m off the centreline, which is now the cut's lip. A mature willow oak's crown (5-6 m across) then hangs at head height over the asphalt. This was the brown canopy in `08`.
- **Low crowns.** A young crepe myrtle from the aerial forest stood 4.3 m off the centreline. Its 2.4 m wide brown crown on thin stems reached over the lane edge at about 1 m (`07`).

**Fix** (`game/world/world_builder.gd`, `_on_late_way(p, crown, low)`). This applies to every late way (world.json `width_m`), at runtime, so the offline aerial points (`tools/build_tree_points.py`) need no rebuild.
- **Cleared:** anything within hw + 1.2 m of the centreline (3.7 m here). Also any tree whose crown (`LATE_CROWN` young / medium / mature 2.4 / 3.8 / 5.5 m, times its scale) reaches over the lane while its ground is more than 1 m above or below the lane beside it. Also any low crown (young, crepe myrtle, dogwood) that reaches over the lane at all.
- **Applied in:** the aerial forest (`_aerial_gen`), the canopy-raster fallback (`_forest_gen`), the inventory trees (`_inventory_trees`), park and street scatter trees (`_tree`) and everything through `_tree_on_road`.
- Mature trees on the lane's own level keep their crowns over it (the canopy tunnel in `fcw_top_look_roundabout`).

### 2. The lip where the Falls Park link meets the SRT

**What it was.** The link (`build_story_routes.py FALLS_PARK`) comes down the west bank onto the SRT's north bench slab at about (-13, 45.9). There the slab's retaining wall and its 1.55 m coping stood 0.37-0.55 m over the slab, so walking back up meant a 0.4 m climb.

**Fix** (`game/world/falls_district.gd`).
- `BANK_RAMPS` holds [(-13, 45.9), 2 m]. In `_tier_strip`, the wall and coping quads within 2 m of that point are replaced by a collidable concrete ramp. The ramp runs from the slab edge up to the bank 2.5 m out (terrain + 3 cm), about 15 %. `FALLS_TIERS` reports `bank_ramp: 5`.
- The SRT slab itself is unchanged.

**Check tightened** (`tools/check_b33_geometry.gd`).
- The link is walked along its line, and every rise in either direction must be below 0.35 m. The old 0.5 m drop allowance and the `falls_tier_walls` lip exemption are removed, so the old geometry fails, with a 0.40 m climb from the SRT.
- **Now:** worst climb 0.191 m going S Main → SRT and 0.224 m going SRT → S Main. Both are also under the 0.25 m wheel step, so a bike can make it too.
- **New lane-tree checks:**
  - nothing placed within 3 m of the lane centreline;
  - no crown over the lane from more than 1 m above or below it, and no low crown over it at all;
  - every tree, scatter item and prop within 25 m on the graded ground (within 0.3 m).

### Verification

- **`check_b33_geometry.gd`:** PASS on a fresh build (385 placed items within 25 m of the lane). Also PASS on the rebaked caches (`-- --build-cache`, "BUILD CACHE loaded").
- **`check_statues_offroad.gd`:** PASS.
- **Rebake.** `tools/bake_launch_cache.py` was rerun after the last edit, with `/tmp/srs-b5-bootstrap` wiped first.
  - Basic 17.76, Low 20.16, High 25.56 and Ultra 25.57 MiB; compacted 93.2 → 57.4 MB, 4 verified.
  - All 27 manifest md5s match the sources.
  - A later edit to a cache input (for example the parallel load-deadlock work in `world_builder.gd` or `terrain.gd`) needs another bake.
- **Mac stills** (M1, Metal, High). The tree was rsynced to the Mac, and stills were taken with `~/srs-b33/srs-b33-shots.sh followup ~/srs-b33/shots_fu.json`, with `SRS_MAX_LOAD=99` because Spotlight was indexing after the sync.
  - `link_end_srt_look_bank`: the concrete ramp between the coping walls up to the bank.
  - `link_end_bank_look_srt`: the bench path down onto the SRT.
  - Final run, `~/srs-b33/followup2/shots` on the Mac, taken after the low-crown rule:
    - `fcw_upper_look_down` (old `07`): the young crepe myrtle hanging over the lane edge is gone, and the verge is clear.
    - `fcw_top_look_roundabout` and `fcw_mid_look_up`: no crown at head height from the banks. The red crown at the frame's edge is a mature tree on the lane's own level, seen from inside by the third-person camera.
    - The link stills are unchanged.
