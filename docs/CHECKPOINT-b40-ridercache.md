# b40 RIDERCACHE checkpoint: the 2.19 crowd hitch regression (2026-10-07)

Nothing is committed. Fixes item 4 of docs/CHECKPOINT-b40-timing.md: 2.19 crowd riders built with the kit caused 20-36 ms `crowd_inst` frames.

## Root cause (measured, not just "the wardrobe is big")
- Rebuilding the whole wardrobe per rider was not the main cost. Instantiating the 35-part scene takes only 0.12-0.2 ms.
- The real cost was in `char_kit.merge()`, which read each part with `ArrayMesh.surface_get_arrays()`. On a GPU renderer, that call is a **synchronous GPU readback** (RD `buffer_get_data`, a full stall).
  - Mac M1, idle window: 12 surfaces took 13-17 ms. Headless (the dummy renderer keeps the arrays on the CPU), they take 0.45 ms. That is why headless numbers never showed the problem.
  - Every *new* look (body × outfit × face × hair) paid this. Crowd riders have ~244 possible looks, and the merge cache (320 entries, shared with residents) kept missing.
  - On the Mac, a new rider look cost 17 ms on average (worst 84 ms). A new walker look cost 15 ms on average (worst 23 ms). Repeated looks cost ~0.6 ms.
  - Crowd walkers, event cast, festival townsfolk, parade marchers and cutscene stand-ins all go through `content.npc_body` → `KIT.dress` → the same merge, so they had the same hitch.

## Fix (all in `game/content/char_kit.gd`, plus one prewarm call in `crowd.gd`)
1. **CPU-side part arrays.** Each kit glb has a sidecar, `<glb>.arrays.bin`: the surface arrays of every part, var_to_bytes, zstd, 4.9 MB for all 20 glbs.
   - The sidecars are written by the new `tools/bake_kit_arrays.gd -- --write` (headless; run it without `--write` to report stale files).
   - The merge reads only from the sidecar, so there are no GPU readbacks.
   - Freshness check: the vertex and index counts per surface must match the glb (`surface_get_array_len` is CPU-side). A stale or missing entry falls back to the old readback and is counted (`KIT.stats().readbacks` / `stale_parts`, with a warning).
   - `*.bin` is already in every preset's include_filter, so the sidecars ship. Nothing in export_presets.cfg changed.
2. **Templates.** Each glb is instantiated once into a bare `PackedScene` (root, skeleton, AnimationPlayer). The parts' mesh, skin, transform and skeleton are kept as data.
   - A body is the bare scene instantiated plus only the parts it wears: one merged `kit_body` MeshInstance, plus copies of any unskinned props.
   - The 35-43 parts are no longer instantiated and freed per spawn.
   - No nodes are held in static vars.
3. **Crowd rider look cache, merged off the main thread.**
   - Each look's LOD0 and LOD1 meshes are kept in `_rmesh`, up to `RIDER_LOOKS = 160` of the 244 shapes, never evicted.
   - A rider is then two bare instances plus its per-person colours. Skin, hair, outfit tint and helmet colour are kit.gdshader instance uniforms, still seeded per rider exactly as before.
   - If a rider's seeded look isn't merged yet, the merge runs on a `WorkerThreadPool` task (at most 2 in flight). Meanwhile the rider wears a random ready look of the same outfit, in its own colours, so nothing pops in. The look is finished on the main thread later (`poll_riders()`: mesh creation only).
   - Only an outfit with no ready look at all merges on the main thread. `prewarm_riders()` covers that at load:
     - It is called from `crowd.gd _load()` under the loading screen.
     - It loads the 4 rider templates and merges 3 looks for each of casual / cycling / furman / jogger / skater.
     - It takes 63 ms headless and 239 ms on the M1 (that includes loading the glbs, which used to happen on the first rider in play).
   - Pending tasks are waited on at the root's `tree_exiting` (`KIT.finish()`). Without that wait, an un-waited task crashes the engine at shutdown.
4. **Residents and the eight** (`dress`) still merge synchronously, so every seeded look is exact. With no readback, that takes ~1 ms on the M1.

**Visual result:**
- Parity script (`/mnt/data_pool/srs-scratch/b40/ridercache/parity.gd`): the old char_kit vs the new one on every npcs.json row, 60 crowd looks and 210 seeded riders (both LODs), comparing part names, vertex counts, AABBs, all 7 instance uniforms, visibility ranges, shadows, transforms, skeleton paths, scale, the idle clip and badges.
- Result: **632 identical, 2 differing only in child order.** Mary's `prop_bike` node is now added after `kit_body` instead of before it.
- Crowd variety: the same 244 possible shapes, all colours per person, and up to 160 shapes live. The CHAR doc's steady-frame/draw-call gain is unchanged: one merged mesh per LOD.

## Numbers
**Headless spawn cost per body** (`tools/bench_b40_ridercache.gd`, this box):

| | before | after |
|---|---|---|
| rider, new look | 1.59 ms (worst 2.6) | 0.66 ms (worst 1.95) |
| rider, repeat look | 0.73 | 0.47 |
| walker, new look | 3.2 (worst 13.8) | 1.6 (worst 2.3) |
| walker, repeat look | 1.0 | 0.54 |

**Mac M1, Metal, same bench script, real renderer** (`probeA2` = 2.19 vs `probeB`):

| | 2.19 | fix |
|---|---|---|
| rider, new look | **17.0 ms mean, 83.7 worst** | **0.40 mean, 1.40 worst** |
| rider, repeat look | 0.62 | 0.18 |
| walker, new look | **14.8 mean, 22.8 worst** | **1.01 mean, 2.90 worst** |
| walker, repeat look | 0.55 | 0.23 |

**Mac timing bench**
- Method: `--bench --quality=High --bench-res=1080p --fullscreen`, editor binary, vsync off (override.cfg in the clone), warm seed `~/srs-b40-timing/seed`.
- A = the 2.19 clone (639b115). B = the same clone plus only my char_kit.gd and crowd.gd, with sidecars baked for its glbs. Runs alternated A/B/A/B.
- Swap was 263 MB, unchanged throughout and idle. Uptime 3 h 27-3 h 34 (load is in the table).

| run | fps | avg ms | p50 | p95 | p99 | >33 / >50 / >100 | crowd_inst ms/frame | crowd_inst hitches | load |
|---|---:|---:|---:|---:|---:|---|---:|---:|---|
| A1 2.19 | 94.9 | 10.54 | 11.09 | 16.05 | 32.7 | 106 / 11 / 1 | 0.171 | 69 | 3.33 |
| **B1 fix** | 95.8 | 10.44 | 11.19 | 15.80 | **23.0** | **38** / 7 / 0 | **0.027** | **0** | 4.50 |
| A2 2.19 | 94.4 | 10.59 | 11.13 | 16.12 | 32.8 | 102 / 7 / 2 | 0.162 | 63 | 4.09 |
| **B2 fix** | 96.9 | 10.32 | 11.07 | 15.71 | **21.6** | **36** / 4 / 1 | **0.021** | **0** | 2.43 |

- Frames over 33 ms drop to about a third: from 102-106 to 36-38.
- p99 goes from 32.7 to 21.6-23.0 ms. All crowd_inst hitches are gone.
- crowd_inst averages 0.02 ms/frame, which is below 2.18's 0.04 (TIMING's release-build measurement).
- These are editor-binary runs. The fair 2.18-level comparison is TIMING's editor `--no-char-kit` runs on the same seed: 46-48 frames over 33 ms and p99 24-26. **The fix is better than that, and keeps the kit's p50.**
- The remaining hitches are mostly `span:player_phys` (~30 per run, ~21 ms each, in both A and B; not mine, worth a look for FEEL/main), plus 3-5 pipeline compiles. B1 had one `script(crowd_agents)` 80 ms frame; it did not recur in B2.
- Raw data: `/mnt/data_pool/srs-scratch/b40/ridercache/mac/{A1,B1,A2,B2,probeA,probeA2,probeB}`. The Mac clones are in `~/srs-b40-rc/` (repoA, repoB, run.sh, batch1.sh). Delete that folder when b40 closes.

## Verification
- `check_b40_char`: **661 passed, 0 failed**: the original 619, plus 40 cached/substituted crowd riders each merged with 2 LODs, `readbacks == 0` and `stale_parts == 0`. It also gives 661/0 on the Mac 2.19 clone.
- `check_crowd` (`run_check.sh --fps`): PASS.
- `tools/smoke/run_smoke.sh --only=boot,stream,story`: **PASS**, 3 modules in 123 s, no kit/crowd errors (build/smoke/20261007-233644).
- Headless main.tscn load after the last save: no script errors.
- `bake_kit_arrays.gd` without `--write` reports `changed=0` for the current glbs.

## Files
- Edited:
  - `game/content/char_kit.gd`: dress/build/merge rewritten; templates, sidecars, rider look cache, worker merge, `stats()`, `finish()`, `prewarm_riders()`
  - `game/crowd/crowd.gd`: `RIDER_OUTFITS` and the `KIT.prewarm_riders` call at the end of `_load()`; `_rider()` is unchanged
  - `tools/check_b40_char.gd`: additive asserts
- New:
  - `tools/bake_kit_arrays.gd`
  - `tools/bench_b40_ridercache.gd`
  - the 20 `game/assets/characters/{npc,rider}/*.arrays.bin` (generated)

## For main / RELEASE
- **.gitignore:** the `*.arrays.bin` sidecars are generated binaries (4.9 MB), like the git-ignored glbs next to them. Please add `game/assets/characters/**/*.arrays.bin` to .gitignore (not my file), or tell me to.
- **Kit rebuilds:** after `blender/characters/build_kit.py` and a Godot import, run `godot --headless --path game -s res://../tools/bake_kit_arrays.gd -- --write`.
  - check_b40_char fails if a sidecar is stale. The game still works with a stale sidecar, but it hitches like 2.19.
  - CHAR/POLISH2-style agents should know about this step.
- **Launch-cache rebake:** none needed (launch caches hold no bodies). The release build box needs the sidecars present in game/assets/characters, as it needs the glbs.
- Pack size: +~4.9 MB (all presets).

## Open issues
- RAM: a loaded glb's sidecar stays in memory (~1 MB raw per glb, ~20 MB if all 20 kit glbs are in use). That is fine on desktop/Deck. On Android it could be trimmed by dropping the arrays once a glb's looks are saturated. Not done.
- Residents/the eight still merge on the main thread (~1 ms on the M1, maybe 2-3 ms on the Deck, once per new look). That is under the crowd's 3 ms build guard. Async would need substitutes, and real people must keep their exact looks, so it was left synchronous.
- Not measured on the Deck (DECKCPU had it). Expected: the 40-70 ms crowd hitches go away; a new look costs ~1-3 ms.

## Invented mechanics
None. A rider whose look isn't merged yet wears another ready crowd look of the same outfit (its own colours). That is cosmetic and applies only to anonymous crowd riders.
