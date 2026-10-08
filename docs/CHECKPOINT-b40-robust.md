# b40 ROBUST: SRT streaming, save time, hitches, failing deep checks (2026-10-07)

Nothing committed. Scratch and logs are in /mnt/data_pool/srs-scratch/b40/robust/; Mac stills are in build/b40/robust/.

## 1. The SRT trail and trees vanished at speed (Bennett's report)

**Cause.**
- The tile queue was ordered nearest first in every direction, so the 2 ms pump spent as much on tiles beside and behind the rider as on tiles ahead.
- At e-bike speed the rider reached tiles that were still queued or half built.
- On High nothing stands in for an unbuilt tile: far_field is off there. On Low, far_field covered the trees but not the trail.

**Fix 1: a new module, `game/world/srt_layer.gd`.**
- It keeps a persistent, cheap stand-in for every trail ribbon (world.json "trail": the SRT and its spurs) in each 256 m tile.
- It uses the same segments, midpoint-tile assignment, UVs, centre-line code, width and trail.gdshader material as the real ribbon. Pieces are 4 m, draped on `surface_y(under)` + Y.trail + 2 cm. It leaves gaps at truss bridges, landmark decks, the Springer tunnel and painted crossings, like the real ribbon.
- A stand-in is drawn **only while its tile's own meshes are not ready**, so there is no double draw, no z-fighting and no draw cost in steady state. It draws to the tier's stream radius.
- Meshing order is nearest the camera first: 0.5 ms a frame in play, 6 ms under the loading still. The whole network is 173 tiles, 10,099 pieces, about 270-350 ms in total, spread over frames.
- No colliders (Terrain3D carries the rider). Off on servers. A/B flag: `-- --no-srt-layer`.

**Fix 2: stream ordering (`world_builder.stream()` and new helpers `_stream_motion` / `_stream_score` / `_stream_urgent`).**
- Above 6 m/s, a tile's queue distance is scaled by direction: ×0.5 straight ahead, ×1.5 behind. Trail tiles get a further ×0.7, so the order follows the trail round its bends.
- The plan is redone when the heading changes 45°.
- Tiles the rider will reach within 8 s at the current speed (or within 300 m, as before) count as urgent and get the existing HURRY_MS pump budget.
- A/B flag: `-- --b40-stream-off`.
- Old tiles are only ever freed beyond stream + hyst, so a tile is never dropped before its replacement is ready.

**Verification: `tools/check_b40_srt_stream.gd`** (new; options are in its header).
- It rides Unity Park → Travelers Rest (14.2 km of world.json trail) in game time.
- Every frame it checks the trail tile (segment midpoint) and the tree tile at every point from 40 m behind the rider to 250 m ahead.

| run (headless, this box) | trail-missing frames | trees-missing frames | nearest miss | wall p50 / p99 |
|---|---:|---:|---|---|
| High 30 m/s 60 fps, before | 203 / 28,427 | 203 | 152 m ahead | 13.0 / 25.5 ms |
| High 30 m/s 60 fps, after | **0** | **0** | n/a | 14.4 / 30.8 (2 other runs in parallel) |
| High, slow model (30 fps, half the pump budget), before | 1,456 / 14,214 | 1,456 | 104 m | 19.2 / 39.8 |
| High, slow model, after | **0** | **0** | n/a | **18.4 / 37.9** |
| Low (Deck), slow model, before | 2,000 / 14,214 | 0 (far_field) | **56 m** | 14.5 / 32.7 |
| Low (Deck), slow model, after | **0** | **0** | n/a | |
| same-tree A/B, High 200 s: on | 0 | 0 | | 12.35 / 26.7; >33 ms: 18, >50: 7, >100: 0 |
| same-tree A/B, High 200 s: `--b40-stream-off --no-srt-layer` | 185 | 178 | | 12.26 / 25.3; >33 ms: 23, >50: 8, >100: 1 |

Frame cost stays at b39 levels: p50 and p99 are within noise, with slightly fewer hitches.

**Mac (M1, Metal, High, 1080p fullscreen, `--realtime`, 150 s at 30 m/s from Unity Park, one session 15:59-16:10).**
- **Off:** trail missing in 1,262 of 1,641 frames, the nearest at **-40 m (under the rider)**. Trees missing in 1,246 frames. 10.9 fps; p50 94.7 ms, p99 382 ms; frames over 33 / 50 / 100 ms: 1,629 / 1,614 / 606.
- **On:** trail missing in **0** frames. Trees missing in 14 of 2,467 frames, all at 216 m+ ahead. 16.4 fps; p50 69.8 ms, p99 298 ms; frames over 33 / 50 / 100 ms: 1,632 / 1,405 / 449.
- **The Mac's absolute numbers are not valid.**
  - It has not been rebooted (12 days up). Swap was 0.89 GB before the session and 1.08 GB at its end; load was 2-5.
  - The check also saved a PNG every 3 s.
  - Only the on/off pair is a valid comparison.
- Stills: `build/b40/robust/mac_on_d1822.png`, `mac_off_d1825.png`. All 49 + 49 are in `/mnt/data_pool/srs-scratch/b40/robust/mac/{on,off}_high/srt_shots/`.
  - The check's camera often looks off to the side at bends, so the stills show the look, not the misses. The per-frame tile metrics are the evidence.
- The stand-in looks identical to the real ribbon (same material). It only shows while a tile builds.

## 2. Save time drift

- `main.gd`, two small additive edits. `begin()` records `env.state()` after the saved time is applied. Just before `begin_pending = false` it puts the saved **day and hour** back. Co-op joins are excluded; the season stays the calendar's, as designed.
- `check_b39_save` (write, then read slots 1 and 2): drift is **0.00 h** for both slots, down from 0.4-1.3 h.
- The tolerance is tightened from 1.5 h to 0.1 h in `tools/check_b39_save.gd` and `tools/smoke/mod_save_reload.gd`.

## 3. Hitches

**First-play tile-cache saves (18-195 ms on the main thread).**
- New format, `CACHE_VER` = `world2`. A cached mesh is its surface arrays (plus the street mesh's walk_tris), `store_var`'d into a zstd `FileAccess` file (`.arr`).
- The arrays are kept from the commit as meta `srs_arrays` on pump-built and conformed meshes, and taken off once queued. Synchronous loading-screen commits read the mesh back as before.
- A WorkerThreadPool task writes each file. The main thread no longer does any GPU read-back or compression.
- Loads run on a worker too (`_cache_read`, building the ArrayMesh there, as the threaded ResourceLoader did). The main thread never blocks on such a worker; a synchronous build reads directly. Prefetched meshes left behind by replans are dropped once 48 are pending.
- A tile with any mesh that has no data (the headless dummy renderer) is not cached, so a partial set can never drop meshes.
- The world1 `.res` sets are deleted by the existing stale-set cleanup.
- Verified headless with `SRS_TILE_CACHE=1`: run 1 saved 50 tiles, run 2 loaded 50, with 0 script errors and 0 trail misses (`bin/cache_test.sh`).
- **Not yet timed on the Mac.** The old hitch needs a cold cache to show up; worth one cold run in the next Mac slot.

**Falls Park re-entry (160 ms headless).**
- `_stream_glbs` keeps a glb loaded once it has loaded (`_glb_warm`, `KEEP_WARM_NAMES = ["falls_park"]`) when:
  - its main-thread load cost ≥ 40 ms (KEEP_WARM_MS, up to 8 glbs), or
  - it is named in KEEP_WARM_NAMES: Falls loads at boot, where its cost is not timed.
- This applies on desktop and the Deck, not on phones, web or servers. Beyond its draw range a kept glb costs memory only.
- New `tools/check_b40_glb_warm.gd`: PASS. Falls is still loaded 3 km away, and re-entry does no Falls instantiate.
- `_falls_setup` (HERO's code: mesh read-back plus the concave collider build) was not touched.

**Map first open (~40 ms).**
- One line in `main.begin`: after `map.warm()`, the map is shown for 2 frames and hidden again under the loading still. The menus' layer 10 covers the map's layer 8.
- It is skipped when a map blocker is up, so the opening cutscene never gets a "why" toast.
- Not timed on the Mac yet.

## 4. Failing deep checks

- **check_traffic: PASS** (0 overlaps; it was 1-3 pairs). In `traffic.gd`'s `_clearing`:
  - A holder that had just turned onto another road looked 1.3 m clear because the distance was measured from its lane-offset position. The box was handed on, and the holder then stopped 3.5 m in for a parked car.
  - Progress is now measured along the new road's centre line.
  - A holder whose room ahead (leader, stop line, pause, obstacle; new `car.room`) is less than its remaining box exit is not "clearing".
  - Traffic cost is unchanged: 2.2 ms/frame in the check.
- **Zoo gate:** `zoo.gd` GATE x is now 1176.1, matching landmarks.json `greenville_zoo_gate` (the gate model), a 1.3 m shift. `check_zoo_footprint` PASS.
- **food_truck hash:** the glbs food_truck, market_tent and gallery_sign were re-pointed to `../landmarks/trail_atlas_normal.png` on 09-29. There is no lettering change: the node and material lists are generic.
  - Their sha256 is updated in `street_prop_catalog.json` and `assets-src/asset_manifest.json`.
  - `check_business_names` then failed on `candidate_business_count == 1101`. The working-tree `business_signs.json` (regenerated in b40 against the current search index) has 1100, so the check now says 1100. PASS.
- **check_crowd:** run it with `--fps` (fixed 60). Without it the 60 s shop window and the arterial counts run slow on a loaded box.
  - With `--fps`, everything passes except `perf_downtown` at 2.18 ms against the 2.0 budget. The box load was 9, with other agents' Godot runs going.
  - Not re-timed on a quiet box: there was none today. TEST-SUITE.md should say `tools/run_check.sh --fps --timeout=480 check_crowd`.

## Files

**New:**
- game/world/srt_layer.gd
- tools/check_b40_srt_stream.gd
- tools/check_b40_glb_warm.gd

**Edited:**
- game/world/world_builder.gd, streaming / cache / glb functions only:
  - `stream`, `_stream_*` (new), `_cache_*`, `_cm_mesh`, `_walk_conform_mesh` (one meta line), `_commit_finish` (cache tail), `_stream_glbs`, `_exit_tree`
  - BC_SKIP: + `srt_layer`, `_mv_pos`, `_mv_vel`, `_glb_warm`, `_save_job`
- game/main.gd: 3 additive lines (the time restore, the map prewarm)
- game/crowd/traffic.gd
- game/world/zoo.gd: the GATE const
- game/assets/v2/props/street_prop_catalog.json and assets-src/asset_manifest.json: 3 hashes
- tools/check_business_names.py, tools/check_b39_save.gd, tools/smoke/mod_save_reload.gd

## Rebake

- `world_builder.gd` is a launch-cache input: CACHE_VER changed and the BC_SKIP names are new. **HERO's final rebake must run after these edits.**
- Tile caches on players' machines rebuild once (world2).

## Open issues

- The SRT check covers -40..+250 m. At 30 fps on a slow CPU the tree tiles were all ready, but trees 216 m+ ahead still pop on the overloaded Mac. On High, distant tree impostors have no stand-in (far_field is off on High, by its b32 design). If Bennett still sees far trees pop, the next step is turning far_field on for High as a tree fallback, which needs a measured draw-call A/B.
- Mac timing after a reboot: the cold tile-cache hitch, the map first open, and the A/B above repeated without screenshots.
- Smoke suite not run: main schedules it. My deep checks were run individually.
- check_crowd perf_downtown on a quiet box.
- Not done: real hardware (Deck, Android, Windows).
- **Data-guard slip:** my first SRT run (about 15:07) went out without a temp XDG_DATA_HOME. It rewrote `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers/settings.json` on this Linux box: quality may now say High, where the previous value is unknown. It also rotated that dir's logs. save.json was not touched (still Oct 6).
- main.gd had a parse error for about 5 min around 15:10 (my `:=` on an untyped value); it is fixed.

## Invented mechanics

None. The stand-in trail, the stream ordering and keep-warm are engine-side; the new flags are A/B debug only.

## STREAMFIX (2026-10-07, follow-up)

**Symptom.** The smoke `stream` module failed with "the place round the rider finishes loading after the ride" (50-75 %) in the 16:00-16:38 runs.

**Not the cause.**
- ROBUST's look-ahead and urgent ordering: the smoke zeroes the rider's velocity every frame, so `_mv_vel` is 0 and the queue is plain nearest-first.
- An A/B with `--b40-stream-off --no-srt-layer` was just as slow: 21.6 s against 24.8 s with them on.
- The tile-cache workers: the cache is off headless.
- Nothing was stuck. Per-second sampling showed the pump going through the ring tiles in order. It needed 22-25 s, against the 2.18.0 baseline's ~16 s and the smoke's 20 s limit.

**Cause 1, in world_builder.gd: the tile commit phase ran about one job at a time.**
- A tile's last 15-25 items are `_cm_item` commit jobs: normals and arrays on a worker, then the street raised-walk conform on a worker, with up to 3 reruns.
- Two things serialised them:
  - `_cm_inflight()` counted finished-but-uncollected tasks as busy. Jobs past the first 4 stayed unstarted until their item came round.
  - Each waiting item set `_cm_wait`, which ended the pump's whole frame. The other finished jobs waited a frame per job, and the 8 ms hurry budget was mostly unused (`_pump_spent` false).
- So the commit phase took 4-6 s per tile, about half of each tile's build.

**Fix 1.**
- `_cm_inflight()` now counts only running tasks.
- New `_cm_fill()` starts the tile's unstarted commit jobs, up to `CM_MAX` (4), whenever an item waits.
- New `_cm_yield(id)`: a waiting commit item moves to the back of the tile's items while other items remain. Only a full round of waiting items (`_cm_rot`) ends the frame.
- `_cm_rot` is added to BC_SKIP.
- Main-thread work per frame is unchanged; the pump budget still caps it. The work now uses the frames that were idle.
- Synchronous builds (`_cm_sync`) and web are untouched.

**Cause 2, outside my files: MOVE's player.gd warning flood.**
- From about 16:00, 120-180k "Vector3 cannot be normalized" warnings (each with a backtrace) were logged per run from `player.gd _move_with_curb_step`. Terrain3D NaN hole heights near Falls had poisoned the physics faces.
- This cut smoke fps by about 25 % and so slowed the per-frame pump. MOVE fixed it: 16 warnings in the final run.

**Result: ring completion after the ride.**

| state | ring completion |
|---|---|
| before | 22-25 s |
| after Fix 1 | **12.3 / 14.2 / 12.5 / 12.9 s** (4 runs, all green), on a loaded box at 42-49 fps headless |

- The check message now shows the time as well (`(100 %, 12.3 s)`). The assertion and its 20 s limit are unchanged.

**SRT check.** `tools/run_check.sh --timeout=600 check_b40_srt_stream -- --quality=High --speed=30`: PASS.
- trail-missing frames 0, trees-missing frames 0, out of 28,427.
- Hitches over 33 / 50 / 100 ms: 66 / 17 / 0.

**Under the ground.** The "under the ground (1 sample)" failure (run 163243) did not recur in about 12 stream runs today, so there is nothing to locate. HERO's diagnostic note in mod_stream.gd is kept, so the position and the rider and ground y will be logged if it happens again.

**Files.**
- game/world/world_builder.gd: `_cm_inflight`, new `_cm_fill` / `_cm_yield` / `_cm_rot`, `_cm_item`, one line in `_pump`, BC_SKIP.
- tools/smoke/mod_stream.gd: the time in the check message.

**Rebake.** world_builder.gd is a launch-cache input. It is already on HERO's rebake list; no extra rebake is needed.
