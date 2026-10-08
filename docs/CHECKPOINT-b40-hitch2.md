# b40 HITCH2: DECKCPU's open streaming hitches (2026-10-08)

Owner: HITCH2. Nothing committed. Scratch, logs and Deck bench output are in `/mnt/data_pool/srs-scratch/b40/hitch2/`
(`bench/<label>/`, summaries from `python3 h2sum.py <labels>`; `hitch.py` and `cmp.py` are DECKCPU's).
Every change can be A/B'd with `-- --hitch2-off`.

## 1. raised_roads.install (8-17 ms on cached streets)

- **Cause.** For every street mesh in the South Main district, `install()` called `surface_get_arrays()`, which reads
  the mesh back from the GPU. It then ran a GDScript loop over every triangle on the main thread.
- **Fix (game/world/raised_roads.gd):** the new `collect(arrays, world)` is pure apart from an Image read, so it can
  run on a worker. The faces are kept on the mesh as meta `raised_faces`, and `install()` then only builds the
  ConcavePolygonShape3D.
  - **Pump commits:** the faces are computed on the worker, in `_cm_conform_work`, next to the walk scan. This only
    happens for tiles that touch DISTRICT.
  - **Synchronous commits:** the faces come from the commit's arrays (`srs_arrays`), so there is no read-back.
  - **Tile cache:** the faces are saved with the street mesh (the `raised` key in the `.arr` file) and restored by
    `_cache_read` on the cache worker. A cached street therefore builds only the shape.
- **Verified headless** on a snapshot copy, two Ultra runs with `SRS_TILE_CACHE=1`:
  - Run 2 loaded 50 tiles from the cache.
  - All 61 cached street meshes carry the `raised` key. Three of them have faces: -1_-1 (181), -1_0 (91) and
    0_-1 (24).
  - The faces are the same triangles as before (same filter, same arrays as the drawn mesh).
- **On the Deck:** `pc_raised` peaked at 0.3 ms in the `--pump-prof` Ultra city run (`h1prof_Ultra_city`). It was
  8-17 ms before.
- **Extra fix, the commit path:** a street built from data now merges its raised-walk rows over ≤ 1.5 ms pump items.
  This is DECKCPU's `_walk_merge`, which only covered the cache path before. Changed in `_cm_item`'s final branch.
  - Before, these were the 15-21 ms `cm_node` frames, i.e. the in-run `_cm_item` hitches in `h1_Ultra_city`.
  - In h2 there are no `_cm_item` hitches, and pump time is 2.69 → 2.33 ms/frame (city) and 2.68 → 1.74 (SRT).

## 2. Terrain3D region loads (20-50 ms)

- **What the game did per region:**
  - `stream()` built a Terrain3DRegion from worker-made maps, then called `add_region` / `remove_regionl`.
  - It then called `update_maps(3, true)`. I read the Terrain3D 1.0.2 source (`terrain_3d_data.cpp`): any change to
    the region set dirties the region map. That re-creates all three map texture arrays from every live region
    (`texture_2d_layered_create`) and rebuilds the dynamic collision (`region_map_changed`).
  - With ~70 live regions at Ultra's 4 km radius, that was the 40-50 ms `terrain_maps` frame, every time a row of
    regions entered or left. It caused 8 of the 11 frames ≥ 50 ms on the Ultra city route.
- **Deck micro-benchmark** (Terrain3D on the Deck GPU, `t3dbench/`):

  | operation | regions | cost |
  |---|---|---|
  | full rebuild | 69 | 19 ms |
  | full rebuild | 437 | 100 ms |
  | one region's layers (`set_edited` + `update_maps(.., false)`) | any | 0.3-0.7 ms |

- **Fix: resident region slots (game/world/terrain.gd, new section at the end).**
  - At load, every map region (525 locations) is added once as a slot with shared blank maps. The blank control is
    all holes, so it draws nothing and has no collision. The region set then never changes, and the one full rebuild
    happens under the loading screen.
  - **Streaming in:** the region's real maps are swapped into its slot, and only that slot's layers are published,
    with the region marked edited and `update_maps(.., false)`. `calc_height_range` runs first so the mesher AABBs
    stay right.
  - **Streaming out:** the blanks are swapped back.
  - The swaps are queued, nearest first, and run under 2 ms per physics tick. A region whose worker-made maps are not
    ready is skipped, so play never waits on a prep task.
  - A teleport or the first ring (a wanted region nearer than 1.1 km) runs the whole queue at once and rebuilds the
    collision.
  - Holes are cut into the swapped-in regions and published per layer. `hole()` publishes only the cut slots.
  - Aerial colour maps now get their mipmaps on the worker (`_col_job`; it was ~1 ms per region on the main thread).
    This applies to every path.
- **Where it is on:**
  - By default on the Steam Deck at tiers with a terrain radius ≥ 2 km (Ultra / High).
  - Deck Low (1.2 km, ~12 regions, 5-9 ms rebuilds) keeps the old path.
  - `-- --t3d-slots` forces it on anywhere; `-- --no-t3d-slots` or `-- --hitch2-off` turns it off.
- **Memory on the Deck, Ultra city, sampled every 15 s** (`logs/mem.log`):
  - Process RSS: 2839 MB with slots, 2807 MB without.
  - GPU VRAM + GTT in use: 2275 MB with slots, 2060 MB without.
  - So slots cost about **+30 MB RAM and +215 MB GPU memory**.
- **Verified:**
  - Headless SRT ride, 14,214 ticks with `--t3d-slots` (`chk/slots_check.gd`):
    - The rider's region was always live, and the Terrain3D height under the rider was never NaN.
    - The slot queue peaked at 7.
    - Terrain3D height vs `terrain.height()`: worst 0.67 m. I did not compare that number against the old path.
  - `check_b40_srt_stream --quality=Ultra --steam-deck --speed=30 --t3d-slots`: PASS, 0 / 0 missing.
  - On the Deck, the largest terrain span in play is 10-13 ms, down from 192-200 ms, and no frame ≥ 50 ms in play
    comes from terrain. The terrain frames still listed are under the loading screen or the bench's start teleport
    (Low: `terrain_prep_wait` 57 ms at t = 16-21 s, before the run starts).
- **Desktop High / Ultra** has the same rebuild (TIMING measured 40-80 ms on the M1). It is not switched on there
  because of the extra ~0.2-0.4 GB of GPU memory. Main's call: flip `_slots_wanted()` or ship `--t3d-slots` for
  testing.

## 3. Low tiles built from data on warm runs

- **Main cause:** `_cache_open` deleted **every other cache set** on each launch.
  - The set is keyed by tier, so switching tier threw the other tier's tiles away.
  - The Deck suite runs Ultra before Low, so every first Low run was cold.
  - DECKCPU's `dc2prof` was also a different export, with a new world_builder.gd md5, so that set was cold too.
- **Fix:** each set now writes `tier.cfg` with its tier and a data signature (CACHE_VER, version, the CACHE_DATA
  md5s). Another tier's set built from the same data and build is kept. Stale or unmarked sets are removed as before.
  The directory names are unchanged.
  - Headless check, runs Ultra → Low → Ultra → Low in one user dir: the Ultra set survives the Low runs.
    BRIDGES' edits changed the data md5 between runs 2 and 3, so both old sets were correctly dropped as stale.
- **Second bug:** a tile freed half-built left its committed meshes in `_cache_new`. Its rebuild appended a second
  copy, which would have saved duplicate manifest lines. `_free_tile_body` now erases them.
- **Remaining builds from data** are tiles a run reaches for the first time or leaves before they finish. Headless,
  run N only builds the tiles that run N-1 never finished (12-13 per 40 s run).
  - On the Deck at Low, Falls still, `_ribbon_emit` is 0.68 ms/frame, down from 1.49.

## Before / after (Deck, Desktop Mode, AC, 1280x800, warm caches; frame ms)

Before = DECKCPU's dc3 (the tree plus the canopy patch, which is now in the tree; DECKCPU's dc1/dc2 for Low).
h1 = fixes 1 (cache path), 2 and 3. h2 = h1 plus the commit-path walk split. "off" = the same build with
`--hitch2-off`. "Terrain ≥ 50" = frames ≥ 50 ms in play with a terrain span ≥ 10 ms.

| run | before | h1 | h2 | h2 `--hitch2-off` |
|---|---|---|---|---|
| Ultra city | 47.6 fps, p99 37.2, ≥50: 11, ≥100: 1; terrain ≥50: 8, max terrain 200 ms (`dc3_Ultra_city`) | 48.1 fps, p99 36.1, ≥50: 4, ≥100: 0; terrain ≥50: 0 in play, max 10.5 | 46.4 fps, p99 36.5, ≥50: 4, ≥100: 0; pump 2.33; max terrain 12 | 46.3 fps, p99 38.7, ≥50: 8; terrain ≥50: 6, max terrain 192 ms |
| Ultra SRT (north) | 46.8 fps, p99 38.0, ≥50: 13; terrain ≥50: 7, max 196 ms (`dc3_Ultra_srt`) | 46.7 fps, p99 36.6, ≥50: 12, ≥100: 1 (SRT tiles were cold: warm-up was city only) | 47.1 fps, p99 36.8, ≥50: 8, ≥100: 0; pump 1.74; max terrain 12.8 | - |
| Low city | 56.5 fps, p99 37.1, ≥50: 25, ≥100: 1 (`dc2_Low_city`) | 56.5 fps, p99 32.9, ≥50: 10, ≥100: 1 | 58.0 fps, p99 32.0, ≥50: 7, ≥100: 0; pump 0.90 (was 1.70) | - |
| Low SRT | 57.7 fps, p99 33.7, ≥50: 31 (`dc1_Low_srt`) | 57.8 fps, p99 30.9, ≥50: 7, ≥100: 1 | - | - |
| Low Falls still (`--pump-prof`) | 58.4 fps, p99 28.4, ≥50: 1; pump 2.36, `_ribbon_emit` 1.49 ms/f | 59.0 fps, p99 28.1, ≥50: 0; pump 1.22, `_ribbon_emit` 0.68 ms/f | - | - |

**Targets.**
- Ultra p99 is 36.1-36.8 ms, at or below DECKCPU's 37-38. Low p99 is 30.9-32.9 ms.
- None of the three sources causes a frame ≥ 50 ms in play on either tier.
- The other ≥ 50 ms frames in these runs are `stream_plan` / `plan_dt_stream` (15-25 ms), occasional `_mm_item`,
  `content` and `audio` spikes, and load-time frames. None of them is in this brief.
- Run-to-run noise is about ±2 fps and ±5-20 hitches (DECKCPU).

## Verification

- Headless load of main.tscn after every save: clean (default, and with `--t3d-slots --quality=Ultra`).
- `tools/smoke/run_smoke.sh --only=stream,boot`: PASS (boot 76.1 s, stream 42.8 s).
  - Fresh XDG from the script's own mktemp dirs.
  - Re-run after the last edit (the commit-path walk split): PASS again (boot 75.6 s, stream 42.8 s).
  - The two srt_stream checks below ran before that edit. The h2 Deck runs include it.
- `check_b40_srt_stream --quality=High --speed=30`: PASS, trail 0 / trees 0.
- `check_b40_srt_stream --quality=Ultra --steam-deck --speed=30 --t3d-slots`: PASS, 0 / 0.
- `check_traffic --fps`: 0 overlaps. Its SCRIPT ERROR came from BRIDGES' `ground()` arity change; main has fixed the
  stubs since.
- Deck suite: Ultra and Low with test builds h1 / h2 in `~/srs-hitch2/` and the bench's own data dir
  `~/srs-hitch2/xdg`.
  - The playtester's install and saves were not touched.
  - The Deck screen had gone to DPMS off at the start (1 fps). The warm-up run was redone after
    `kscreen-doctor --dpms on`. A user unit `srs-hitch2-inhibit` ran for the session and is now stopped.
- Mac not used.

## Files changed

- **game/world/raised_roads.gd:** rewritten, perf only. Same faces; new `collect()`, `touches()`, meta `RAISED`.
- **game/world/world_builder.gd:**
  - Changed: `_cm_conform_work`, `_cm_conform_start`, `_cm_item` (final branch), `_commit_finish` (cache entry),
    `_cache_open`, `_cache_read`, `_cache_step`, `_free_tile_body` (one line), `_mesh_node` (now uses the
    RAISED_ROADS const).
  - New: consts `RAISED_ROADS` and `TIER_FILE`, static `hitch2_off`.
- **game/world/terrain.gd:**
  - Changed: `stream()`, `hole()`, `_terrain_tick`, `_far_wanted` / `_far_mesh_step` (`has_region` → `_is_on`),
    `_col_job`, `_terrain3d` (one `_slots_init` line).
  - New: the slot section at the end of the file.
  - **terrain.gd is free now** for TRAIL2. Please keep the slot section and the `_is_on()` calls.

## Rebake

world_builder.gd, terrain.gd and raised_roads.gd are launch-cache and tile-cache inputs (CACHE_DATA), so **the final
launch-cache rebake must run after these edits**. Tile caches on players' machines rebuild once. No CACHE_VER bump was
needed: the md5s change the set.

## Open issues

- Desktop High / Ultra still pays the 40-80 ms region rebuild. Slots are an opt-in there (`--t3d-slots`); turning
  them on by default is main's call, given the memory cost (above).
- Tiles a run never finishes are rebuilt from data next time. That is by design: only whole tiles are cached.
- `stream_plan` / `plan_dt_stream` 15-25 ms frames are now the most common streaming spike left on the Deck. They
  were not in this brief.
- Deck: `~/srs-hitch2/` (h2 build plus the bench xdg, ~600 MB) is kept for re-runs; `rm -rf ~/srs-hitch2` when done.
  DECKCPU's `~/srs-deckcpu/` is also still there.

## Invented mechanics

None. Every change is engine-side, and the flags are A/B / debug only.
