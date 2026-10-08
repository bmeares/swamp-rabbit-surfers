# b40 DECKCPU: Steam Deck Ultra CPU cost (2026-10-07)

Owner: DECKCPU. Nothing committed. Scratch, builds, logs and bench output: `/mnt/data_pool/srs-scratch/b40/deckcpu/`
(bench dirs under `bench/`, compare with `python3 cmp.py <labels>` and `python3 hitch.py <perf.log>` there).

## 1. What was found (profiled on the Deck, Ultra, city route)

**The streaming cost was physics interpolation, not mesh building.**
- New gated pump instrumentation (`-- --pump-prof`: per-item `pi_<method>`, plus `pm_src/pm_buf/pm_em/pm_add`,
  `pc_add/pc_walk/pc_raised`, `pa_/pn_<kind>`) showed `pm_add` = **4.3 of 5.6 ms/frame of `pump`**: the bare
  `add_child()` of each MultiMesh cell cost 1.5-8 ms on the Deck (tree cells ~3 ms, even with 1 instance).
- On the 30 Hz tiers (Low, Basic, and **everything on the Deck**, Ultra included) main.gd turns
  `SceneTree.physics_interpolation` on. Every node that enters the tree then joins the interpolation bookkeeping,
  and that is what each add paid. High / Ultra on desktop (60 Hz, interpolation off) never paid it, which is also why
  TIMING sees Low streaming at 5.1-5.6 ms/frame on the M1 against 1.3-1.7 on High.
- Tiles never move, so they now opt out (`physics_interpolation_mode = OFF`, inherited by all children).
  A/B on the Deck, same build: `pm_add` 4.31 -> 0.01 ms/frame, pump 5.6 -> 2.8, fps 31.8 -> 44.7.

**The top remaining hitch was the follow camera, not the player's physics.**
- `player_phys` spikes of ~43 ms (Deck) every 1-2 s while riding were split in a scratch copy of player.gd:
  they were all `_follow_cam` -> `Canopy.planted()` (game/camera/canopy.gd).
- It re-indexes **every planted transform in `world.nature`** whenever `world.tree_spots.size()` changes, and the
  lazy forest grows `tree_spots` every time a tile streams in.
- An incremental index (only transforms added since the last look) removed them: headless deck-mode bench,
  follow_cam frames > 20 ms 41 -> 1, HITCH lines 114 -> 61. This is in CANOPY's file, so it is **not applied**.
  The patch is `/mnt/data_pool/srs-scratch/b40/deckcpu/canopy_incremental.diff` (see section 5; request for main).

## 2. Changes (all A/B-able with `-- --deckcpu-off`)

game/world/world_builder.gd (streaming functions only):
- `_tile()`: new tile nodes get `physics_interpolation_mode = OFF` (static; children inherit).
- `stream()`: `srt_layer` node OFF before add_child; `_far_step()`: `far_field` node OFF before add_child.
- `_stream_glbs()`: a glb holder is set OFF right before its instantiate (static landmarks / KGMU / signs).
- `_cache_attach()` + new `_walk_merge()` + `_sidewalk_collect()` (an early return under the new `_walk_split` flag):
  a cached street mesh's raised-walk rows are merged into the tile's face/edge tables over pump items of
  <= 1.5 ms (`WALK_MERGE_MS`) instead of one 10-25 ms item; the collider flush is scheduled once after the last row.
  The commit path (first play, no cache) is unchanged.
- `_step()`, `_mm_build()`, `_mm_make()`, `_mesh_node()`: timing hooks, all behind the static `pump_prof` (`--pump-prof`).
- BC_SKIP: + `_walk_split`, `_walk_split_rows`.
game/crowd/traffic.gd (perf only):
- `_drive()` tail + new `_unnode()`, consts `NODE_R` (160, the existing node radius) / `NODE_FREE_R` (200): a car
  beyond 200 m returns its model node to the pool and is drawn by the existing far-car MultiMesh (`_far_mm`), like
  every car spawned out there. Before, a node stayed with its car until the car left the 330 m ring, so a ride through
  town left dozens of two-glb car models moving at 20 Hz behind the rider.
- `_visual()`: past MID_R (60 m) the road height is re-sampled every 3 m instead of every 1 m.
game/debug/perf_telemetry.gd: `deckcpu_off` flag (`-- --deckcpu-off`).

Not changed (considered):
- Deck Ultra stream radius 1200 -> 1100. A headless audit (`check_vis.gd` in scratch) shows no tile content draws
  past 1081 m (kitlod1 cells; only kerb faces and overpasses have no range), so ~15 % of tiles are invisible. Not done:
  the tier dict may feed the launch-cache signature, and with the fix above streaming is no longer the bottleneck.
- Pump budget on the Deck: left at 2 ms (3 ms hurry). Items are now small, so the budget holds.

## 3. Deck results (Desktop Mode, AC, 1280x800, warm caches; frame ms)

2.19.0 = DECK's `base219_*` runs (installed 2.19.0). "tree, off" = this tree with `--deckcpu-off` (same build).
dc2 = all changes in section 2. dc3 = dc2 + the canopy patch (scratch export only, not in the tree).

| run | 2.19.0 | this tree, `--deckcpu-off` | DECKCPU (dc2; dc1 where noted) | DECKCPU + canopy patch (dc3) |
|---|---|---|---|---|
| Ultra city | 32.5 fps, p50 28.8, p99 76.4, >=50: 117, >=100: 9; pump 5.0, traffic 1.74 (`base219_Ultra_city`) | 31.8 fps, p50 30.0, p99 67.6, >=50: 127, >=100: 6; pump 5.6, traffic 1.87 (`prof3off_Ultra_city`) | 46.2 fps, p50 21.9, p99 54.8, >=50: 66, >=100: 2; pump 2.8, traffic 0.85 (`dc2_Ultra_city`) | 47.6 fps, p50 21.8, p99 37.2, >=50: 11, >=100: 1; pump 2.7, traffic 0.81 (`dc3_Ultra_city`) |
| Ultra SRT (north) | 34.2 fps, p50 29.5, p99 56.6, >=50: 139, >=100: 0; pump 5.4, traffic 1.23 (`base219_Ultra_srt`) | 32.0 fps, p50 30.8, p99 57.5, >=50: 158, >=100: 1; pump 6.1, traffic 1.32 (`dc2off_Ultra_srt`) | 45.5 fps, p50 22.1, p99 51.2, >=50: 122, >=100: 0; pump 2.6, traffic 0.58 (`dc2_Ultra_srt`) | 46.8 fps, p50 22.0, p99 38.0, >=50: 13, >=100: 0; pump 2.6, traffic 0.59 (`dc3_Ultra_srt`) |
| Ultra city + FFG | 32.5 fps, p50 29.5, p99 72.4, >=50: 117, >=100: 1; pump 5.4, traffic 1.73 (`base219_Ultra_city_ffg`) | - | 43.0 fps, p50 22.8, p99 63.1, >=50: 111, >=100: 1; pump 2.5, traffic 0.94 (`dc1_Ultra_city_ffg`) | 46.3 fps, p50 22.3, p99 39.5, >=50: 7, >=100: 0; pump 2.8, traffic 0.80 (`dc3_Ultra_city_ffg`) |
| Ultra Falls still | 31.6 fps, p50 31.4, p99 43.2, >=50: 4, >=100: 0; pump 7.2, traffic 1.57 (`base219_Ultra_falls_still`) | - | 44.2 fps, p50 23.4, p99 34.2, >=50: 2, >=100: 0; pump 3.1, traffic 0.86 (`dc1_Ultra_falls_still`) | - |
| Low city | 55.0 fps, p50 18.1, p99 35.8, >=50: 28, >=100: 0; pump 3.9, traffic 0.62 (`base219_Low_city`) | - | 56.5 fps, p50 17.6, p99 37.1, >=50: 25, >=100: 1; pump 1.7, traffic 0.56 (`dc2_Low_city`) | - |
| Low SRT | 54.9 fps, p50 18.5, p99 35.6, >=50: 56, >=100: 1; pump 2.8, traffic 0.48 (`base219_Low_srt`) | - | 57.7 fps, p50 17.2, p99 33.7, >=50: 31, >=100: 0; pump 1.5, traffic 0.41 (`dc1_Low_srt`) | - |
| Low Falls still | 55.6 fps, p50 17.9, p99 31.1, >=50: 5, >=100: 1; pump 3.9, traffic 0.59 (`base219_Low_falls_still`) | - | 58.4 fps, p50 17.4, p99 28.4, >=50: 1, >=100: 0; pump 2.4, traffic 0.54 (`dc2prof_Low_falls_still`) | - |
| Low city + FFG | 51.9 fps, p50 19.5, p99 44.6, >=50: 44, >=100: 1; pump 2.6, traffic 0.72 (`base219_Low_city_ffg`) | - | 56.9 fps, p50 17.5, p99 37.9, >=50: 29, >=100: 0; pump 1.1, traffic 0.59 (`dc1_Low_city_ffg`) | - |

- dc1 = dc2 without the glb-holder line (Ultra FFG/Falls still, Low SRT/FFG from the dc1 suite). dc1 Low city/SRT/FFG ran with a cold Low tile cache (first Low runs of that build); dc2 Low city is warm.
- **Target (Ultra city/SRT p99 <= 45 ms, >= 50 ms hitches halved, fps up)**: met only with the canopy patch (dc3: p99 37-40 ms, >= 50 ms hitches 117 -> 11 and 139 -> 13, 32-34 -> 46-48 fps). Without it (dc2), fps rises the same but p99 stays 51-55 ms and SRT hitches stay ~120: the follow-cam spike sets the tail.
- Run-to-run noise on the Deck is about +-2 fps and +-20 hitches (pre vs prof runs of identical code).

Per subsystem, Ultra city (ms/frame): see the table's columns; pump 5.0 (2.19.0) / 5.6 (off) -> 2.8; traffic
1.74 / 1.87 -> 0.85 (fewer car nodes, plus fewer physics ticks per frame at the higher fps); content_phys, interact_phys
and player_phys drop ~35 % for the same reason (30 Hz ticks over more frames).

Low (Deck): pump 3.9 -> 1.7 ms/frame (city), 2.8 -> 1.5 (SRT); fps 55.0 -> 56.5, hitches unchanged within noise.
Low is not CPU-bound on the pump any more.

## 4. Verification

- Headless load of main.tscn after every save: clean.
- `tools/smoke/run_smoke.sh --only=stream,boot`: PASS (boot 75.8 s, stream 43.0 s, ring complete).
- `check_b40_srt_stream --quality=High --speed=30`: PASS, trail-missing 0, trees-missing 0.
  Also `--quality=Ultra --steam-deck --speed=30` (interpolation on, as on the Deck): PASS, 0 / 0.
- `check_traffic --fps`: PASS, 0 overlap samples; traffic span 2.16 ms/frame (2.2 before).
- Tile-cache path headless (`SRS_TILE_CACHE=1`, Ultra deck mode, 2 runs): run 1 saved 50, run 2 loaded 50,
  0 trail misses, 0 script errors (exercises `_cache_attach` / `_walk_merge`).
- Deck suite with the dc1 build (= dc2 minus the glb holder line): `bench/dc1_*` (Ultra + Low, 8 runs).

## 5. For main

- **Request to CANOPY (game/camera/canopy.gd, `planted()`)**: apply `canopy_incremental.diff` (index only the
  `nature` transforms added since the last call; reset on a new world or a shrunk array). It removes the
  ~43 ms follow-cam spike every 1-2 s while riding on every platform (both Deck tiers; desktop too). Caveat: an
  array replaced in place by one of the same or larger size would not be re-indexed (none does today).
- TIMING item (2), Low streaming on the M1: same cause as the Deck (physics interpolation on the 30 Hz tiers).
  Fixed by section 2; please have TIMING re-measure Low on the Mac.
- Low on the Deck, standing at the Falls: the pump stays busy (~2.4 ms/frame for 45 s+, a tile every 2-4 s) and the
  per-item profile is `_ribbon_emit` (built from data) even on a warm run, so some Low tiles are never served from the
  tile cache. Worth a look (cache save conditions on the Mobile renderer); not chased here.
- crowd_inst hitches (~20 ms frames in clusters) remain: RIDERCACHE's area.
- Remaining pump hitches: `raised_roads.install()` 8-17 ms on cached street meshes (game/world/raised_roads.gd,
  not mine) and occasional `_cm_item` / `_mm_item` 40-65 ms.
- Terrain region loads (`terrain_maps` 20-50 ms) every few hundred metres: terrain.gd owner.
- Functions touched in world_builder.gd: `_tile`, `stream` (srt_layer line), `_far_step` (far_field line),
  `_stream_glbs` (one line), `_cache_attach`, new `_walk_merge`, `_sidewalk_collect` (early return), `_step`,
  `_mm_build`, `_mm_make`, `_mesh_node` (gated timers), BC_SKIP, new static `pump_prof`.

## Rebake
world_builder.gd changed: it is a launch-cache and tile-cache input, so the final launch-cache rebake must run after
these edits (tile caches on players' machines rebuild once).

## Deck state
- `~/srs-deckcpu/` on the Deck: `xdg/` (isolated bench user dir) and the dc1/dc2/dc3 test builds (~1.5 GB).
  The playtester's install and saves were not touched. `rm -rf ~/srs-deckcpu` when done.
- The Deck's screen went to DPMS off during my first run (1 fps, presents blocked). I started a user unit
  `srs-deckcpu-inhibit` (kde-inhibit, 3 h) - stopped at the end. `~/srs-deckcpu/` keeps xdg/, dc2/ (the tree) and dc3/ (tree + canopy patch), 1.1 GB.

## Invented mechanics
None.
