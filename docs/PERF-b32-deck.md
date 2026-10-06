# b32: Steam Deck performance and pop-in pass (2026-10-03)

Goal (Bennett): load assets better so the Deck can show more on screen at a high framerate, and stop trees and buildings vanishing and reappearing in view.

**No Steam Deck or rog numbers exist for this pass.** rog was offline (Tailscale "last seen 3d ago"), and then Bennett ruled it out. Every number below says which machine it came from:

- **Mac** is the Mac Mini (M1, Metal, Mobile renderer). The game ran fullscreen at 1920x1080 with `--steam-deck` (Deck code paths, quality Basic or Low, so Basic draws at 50 % scale). These are relative before/after numbers, not Deck fps.
- **Headless** is this workstation, `godot --headless --max-fps 60 -- --bench --steam-deck`. It measures main-thread CPU and streaming at a Deck-like 60 fps cadence, plus the render-independent pop-in probe. It shows no GPU work and no draw calls (draw counts there are estimates from the probe).

## Tools added

- **`game/debug/popin_probe.gd`**, run as `-- --bench --bench-popin`. Every 0.25 s of game time on the bench route it decides, per object, whether some draw layer shows it. Objects are every tree (synthetic, inventory and lazy forest), every building (tile boxes, kit modules, downtown model, far proxies), props and landmark glbs. It applies the RenderingServer rule: camera distance to the instance's world AABB centre (custom AABB if set), begin <= d < end. It then counts **pop-in** (drawn now, not drawn before, and already inside the previous view cone within 700 m) and **pop-out** (drawn before, gone now, inside the current cone), in 100 / 250 / 450 / 700 m bands. After the route it does an 8 s **360-degree camera sweep** in place. It also records the source layer of each pop (`pop_src`) and an estimate of opaque draws in view by bucket (`draws_est`). Output is `user://logs/popin_<stamp>.json`. It costs about 10-30 ms of main thread per sample, so take fps numbers from runs without it.
- **`--b32-off`** (user arg) switches every change below off at runtime. A/B runs therefore use the same tree, which matters because other agents' work-in-progress is in the checkout. At the time, `content/progression.gd` had a parse error that spammed `main.gd:1657` errors every frame in all runs.
- **`--no-far-field`** turns off only the far field.
- **PerfTelemetry spans**: `far_field`, `far_make`, and `ix_field`, `ix_swim`, `ix_glide`, `ix_loop`, `ix_touch` inside `interact_phys`. The Deck's 32-35 ms `interact_phys` hitches (b15 `deck-basic-final.json`) did not say which part caused them. They did not reproduce on the Mac or headless, so the next Deck run will name the part.

## Causes found (with evidence)

1. **The tile stream edge was the main pop-in.** On the Deck, Basic builds tiles out to 330 m (Low uses the Mobile tier at 450 m) and frees them at +150 / +120 m. Nothing was drawn beyond that except terrain and the vista ring outside the city. Every tree, house and box building of a tile appeared at once when the tile finished building, 330-590 m ahead, where haze is only about 10 %. Probe evidence, Basic headless with `--b32-off`: 4,045 pop-ins over the 2.9 km route. Of these, 3,263 were trees (3,061 of them at 250-700 m) and 444 were buildings (355 at 450-700 m). The 360-degree sweep alone gave 141 in and 44 out. Low: 4,938 pop-ins (4,154 trees).
2. **MultiMesh cell AABB centres.** Godot measures the visibility range to the MultiMesh AABB centre. Non-tree cells (houses, mills and storefronts in 256 m cells, props in 128 m cells) used the instances' own AABB. A house LOD1 range of 180 m on Low/Basic (300 x 0.6) therefore hid a whole 256 m cell once its centre passed 180 m, which can leave a house only ~50 m away invisible. LOD0 and LOD1 of a cell were measured from slightly different centres. Probe: buildings within 250 m were 34 pop-ins (Basic, off), 0 after.
3. **Detail bubble.** Riding shrank main's fine-detail radius from 150 to 80 m. Tiles left the bubble in view, so props without LOD1, signs and awnings vanished. They then popped in again at about 130 m, and LOD1-paired props (lamp posts) lost their LOD0, leaving a hole at the cell centre.
4. **Downtown far tiles** loaded with a synchronous `load()` on the main thread. Deck b15: `plan_dt_stream` 37 ms. Mac baseline: the worst hitch was 290 ms at t=43 s with `stream_plan` 122 ms (`plan_dt_stream` 45 ms, `plan_detail_mm` 78 ms). The downtown blocks also stopped at 540 m (Basic/Low) with nothing beyond.
5. **Landmark glb instantiation** happened on the main thread: Deck b15 `glb hyatt_regency` 34 ms; headless `glb unity_park_bridge` 46 ms and `unity_park_playground` 29 ms. On Basic/Low the heroes also stopped at 675 m (`LM_LOW` 0.45, a phone memory setting).
6. **Single long pump items**: `_polys_emit` 24-55 ms headless (one big park or water polygon per item), and `_ribbon_emit` up to 51 ms (Mac). The second is **not fixed**: a single street segment piece is still one item.
7. **A latent data race**: `terrain.height()` runs on worker threads (forest tiles, and now far tiles) while `_foundation_stream` mutates the foundation cell table on the main thread. It caused a `double free or corruption` crash in a test run.

## Changes

`game/world/world_builder.gd` (launch-cache input; caches rebaked, see below):

- **`_mm_make`**: every non-tree, non-groundcover MultiMesh cell gets the cell's own box as `custom_aabb` (`_cell_box`, from the raw terrain raster so it is identical whenever it is made). The last tier of a cell (`_hands_over()` false: no `kitlod1_` / `propslod1_` sibling) ends half a cell diagonal later, so no instance leaves before its own distance passes the category range. LOD hand-overs stay at the nominal distance from the shared centre.
- **`_detail_mm_near`**: the world keeps a 150 m floor on the detail bubble when main shrinks it for riding. Flight (radius 0) is unchanged. **`_detail_mm_spec`**: a prop LOD0 with an always-built LOD1 is no longer detail-only.
- **Far field hooks**: `far_radius()` (900 m on Basic, 1200 m on Deck Low / desktop Low; off on High and Ultra, phones, web and servers); `_far_step` in `_process`; `set_built` from `_finish_tile` / `_free_tile_body`. `_vis_card2` makes a built tile's far cards reach `far_card_end + FAR_TREE_LAP` (520 + 100 m), where the far layer takes over. `_lm_low()`: landmarks use 0.8 instead of 0.45 on the far-field tiers (heroes to 1.2 km).
- **Downtown**: far tiles load on a worker (`_dt_far_ready`, `_dt_held`). `_dt_scene` waits for an in-flight request instead of racing it with `load()` (this race crashed a test run). With the far field on, the merged far meshes are measured from the tile box, so they hand over exactly to their box stand-ins.
- **Landmarks**: `_pre_inst_ready` / `_inst` / `_inst_job` instantiate a landmark's PackedScene and its LOD1 on a WorkerThreadPool task once the threaded load has finished. Only the add-to-tree and dressing stay on the main thread. Headless and sync paths are unchanged.
- **`_polys_emit`** yields between triangles of one polygon (`_poly_tris` keeps the triangulation).
- New runtime fields are added to `BC_SKIP`.
- Data fix for the coordinator: `game/data/landmarks.json` display name "Spinx Bridge" is now "Spinks Bridge" (id unchanged), plus one comment in world_builder.

`game/world/far_field.gd` (new) holds the far layer between the stream radius and `far_radius()`. Data is read on workers; the main thread makes at most one tile's nodes a frame (`far_make` about 0.004 ms per frame on average):

- **Trees**: every far impostor card of a tile (synthetic, inventory and lazy forest, the same transforms as the tile's own `_far_card` layer) goes into **one MultiMesh per tile**. All card families are layers of two `Texture2DArray`s drawn by **`game/world/impostor_far.gdshader`** (new). Framing, season tint and seasonal atlases are copied from each family's own impostor material every second. If formats differ, it falls back to one MultiMesh per family. The layer draws from 0 while the tile is unbuilt and from `far_card_end` while it is built. Where it overlaps the tile's own cards it draws identical cards, so nothing doubles visibly and there is no gap.
- **Footprint boxes**: one mesh per 512 m super-cell, always on. It uses `world_builder._box` and `_bld_mat`, so it is identical to the tiles' own box meshes and windows at night, and the double draw is invisible.
- **Kit modules** (houses, mills, storefronts) are boxes of their catalog or mesh bounds, one mesh per category per tile. Each is measured from the same cell box as the modules, and begins exactly where the modules' last tier ends (0 while the tile is unbuilt).
- **Downtown model buildings** are boxes per tile, from the same tile box. They begin at `_dt_far_range()`.

Other files:

- **`game/world/terrain.gd`** (launch-cache input): the foundation cell table is published under `_foundation_mx`, and its triangle arrays are never mutated after publication, so `height()` is safe on workers.
- **`game/debug/bench.gd`**: `--bench-popin` with the sweep.
- **`game/debug/popin_probe.gd`** (new).
- **`game/interact/interact.gd`**: the sub-spans.

Tried and reverted: hard (non-overlapping) tree LOD thresholds on the Mobile renderer, meant to remove the LOD0/LOD1/card double draw that the margins cause without fade. It left a near-tree hole that was visible in the Paris Mountain still. The probe missed it because it judges layer cells, not individual species.

## Numbers

Mac M1, same route (city, 2.9 km at 24.3 m/s, noon, fall, 120 s). "Before" is the original code (tree synced at 20:00, before any edit); "after" is final. One run each, and the load gate was relaxed to load1 <= 1.3 with CPU idle >= 85 % (the diagnostic rule in HANDOFF; the Mac idles at load ~1.1):

| Mac, quality | fps avg | 1 % low | 0.1 % low | frames >= 50 ms | >= 100 ms | max frame ms | p99 ms | draws avg / max | primitives avg / max | Continue load |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Basic before | 112.5 | 36.8 | 11.8 | 7 | 4 | 290.4 | 15.1 | 386 / 783 | 0.49M / 1.09M | 23.1 s |
| Basic after | 112.3 | **48.7** | **24.6** | **2** | **0** | **90.4** | 14.6 | 474 / 984 | 0.64M / 1.29M | 19.4 s |
| Low before | 102.9 | 42.6 | 23.8 | 2 | 0 | 94.3 | 17.9 | 460 / 884 | 0.70M / 1.64M | 24.8 s |
| Low after | 98.0 | 41.3 | 23.3 | 4 | 0 | 90.9 | 18.6 | 599 / 1202 | 0.93M / 1.81M | 24.6 s |

Headless (this box, 60 fps cap, Deck paths, sync loading, `--b32-off` against on in the same tree):

| headless | fps avg | 1 % low | >= 50 ms | max ms | pump ms/frame | glb ms/frame | far_field ms/frame |
|---|---:|---:|---:|---:|---:|---:|---:|
| Basic off | 59.9 | 29.4 | 4 | 53.8 | 3.57 | 0.043 | - |
| Basic on | 59.9 | 30.7 | 4 | 57.9 | 3.54 | 0.011 | 0.038 |
| Low off | 59.9 | 30.1 | 2 | 53.5 | 3.50 | 0.034 | - |
| Low on | 59.9 | 30.4 | 4 | 58.1 | 3.37 | 0.010 | 0.039 |

Pop-in, headless probe, same route (pops are in+out inside the view cone):

| probe | pop-in | pop-out | within 250 m | trees | buildings | props | landmarks | 360-degree sweep in / out |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Basic before (`--b32-off`) | 4,045 | 14 | 480 | 3,263 | 457 | 324 | 15 | 141 / 44 |
| Basic after | 388 | 2 | 209 | **0** | 4 | 374 | 12 | **0 / 0** |
| Low before (`--b32-off`) | 4,938 | 1 | 516 | 4,154 | 437 | 333 | 15 | 112 / 67 |
| Low after | 351 | 0 | 190 | **0** | **0** | 339 | 12 | **0 / 0** |

Estimated opaque draws in view (probe, Low, average): before 229; after 353. After, by bucket: far trees 26 (162 before the texture-array merge), far boxes, kits and downtown 40, tile trees 96, kits 18, props 21.

Reading this:

- Trees and buildings no longer pop on the route or in the sweep.
- On Basic the hitches are clearly better: the 290 ms and 100+ ms frames and five of the seven 50 ms frames are gone. The 1 % and 0.1 % lows are up 32 % and 108 %, and Continue is 3.7 s faster.
- On Low the average is 4 % lower and the lows are flat: that is the price of drawing the city out to 1.2 km.
- The extra cost is about +20-30 % draw calls and +30 % primitives. The near detail is the same; the far field is extra scenery that didn't exist before (trees to 900 / 1200 m, every building to the horizon, heroes to 1.2 km). On the Deck that is mainly render-thread CPU (draw calls), since its GPU had about 3 ms per frame in b15.
- **Measure on the Deck before shipping Low there.**

## Evidence

- `build/b32-deck/mac/bench_{base,after3}_{basic,Basic,low,Low}.json`: Mac route benches.
- `build/b32-deck/headless/`: headless benches and probe JSONs. `popin_fin_pop_off` / `popin_fin2_pop_on` are Basic; `popin_popL_off` / `popin_fin2_popL_on` are Low. `popin_drw_*` carry the draw estimates.
- `build/b32-deck/shots/{off,on}/*.png` and `contact_0.jpg` / `contact_1.jpg`: Mac `--bench-shots` stills, before (`--b32-off`) and after side by side. The far horizon fills in on `07_auro_bridge`, `08_residential_trees`, `10_ella_mae_logan_playground` and `11_paris_mountain`. Near detail is unchanged.

## Launch caches

`python3 tools/bake_launch_cache.py` was run after the last edit to `world_builder.gd`, `terrain.gd` and `landmarks.json`. Results: Basic 17.8, Low 20.1, High 25.6 and Ultra 25.6 MiB; compacted 93.2 to 57.5 MB. `game/data/bootstrap/manifest.json` was rewritten, and all 27 md5s match the current sources (the same check as `tools/build_release.py`). Any later edit to a cache input by another agent needs another bake. `build_release.py` was not run.

## Risks

- **Draw calls** go up (above). On the Deck's `safe` thread model they cost main-thread time. Fallbacks:
  - `--no-far-field` keeps the bubble, prop and landmark-loading fixes and drops the far layer;
  - a smaller `far_radius()`;
  - leaving kits out of the far field.
- **Worker-thread work**: landmark instantiation, far tiles (`_forest_gen`, `_box`, `terrain.height`) and downtown loads. Headless (dummy renderer) is not thread-safe for RID creation, so `SRS_BENCH_THREADS`-style threaded headless runs crashed and that hook was removed. The real renderers' mesh and material owners are thread-safe and Godot supports off-tree instantiation, but it was only exercised on Metal (Mac).
- **Far proxies are boxes** (warm stone for downtown, brick and beige for kits, the tiles' own wall colours for boxes). Houses, storefronts and mills step from LOD1 to a box at 361 / 541 / 721 m (Basic/Low). That is a LOD step in haze, not a disappearance.
- Season changes rebuild the far texture arrays once (`Texture2DArray.create_from_images`, about a few ms).
- **Mac copy changed**: `~/projects/swamp-rabbit-surfers` on the Mac now has this pass's files. `~/srs-b32/`, `~/srs-b32-bench.sh` and `~/srs-b32-retry.sh` were left there. The Mac needed a seeded `shader_cache` copied into the isolated user dir: with a fully empty user dir the windowed game deadlocked at t ≈ 22 s, the same symptom HANDOFF records for rog.

## Not done / recommended

- **Measure on the Deck**: `-- --bench --quality=Basic` and `Low`, `--b32-off` vs on, with `--bench-popin` as a separate run, and check the `ix_*` spans for the 32-35 ms `interact_phys` hitches.
- **Props remain the only popping class** (about 350 per route). Mostly lamp posts at their range end (270 m + pad on Low/Basic) and LOD0/LOD1 lamp hand-overs. A longer `far` for lamp posts or a card stand-in would fix most of them.
- **`_ribbon_emit`** single pieces of up to 51 ms (Mac) need slicing inside a segment piece.
- **Tile mesh cache saves** (`cache save streets`, 35 ms on the Deck, first exploration only) still run `ResourceSaver.save` on the main thread. Saving arrays on a worker needs a cache-format change.
- **`content.gd`** (owned by another agent) had an 83 ms `content` spike on the Deck (b15). Not touched.
- **Project settings** (unchanged, as required): none are essential. `rendering/driver/threads/thread_model` = separate would move draw-call cost off the main thread and would matter more now; it is untested here.
- **The Mobile-renderer tree crossfade windows** still draw two tiers in their overlap (pre-existing). A correct non-overlapping version needs per-species checks; the attempt here was reverted.
