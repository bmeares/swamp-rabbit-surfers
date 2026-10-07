# b39 PERF: streaming lag and frame time (2026-10-06)

Bennett: "Do a performance pass (you can use the mac) to reduce lag when streaming assets and get the frame time down."

Every change is behind one runtime switch, `-- --b39-off` (`PerfTelemetry.b39_off`). Off and on runs therefore use the same tree and the same caches, which matters with five agents' work in progress in the checkout. Nothing visual was cut: density, draw distances and LODs are unchanged.

## Machines and method

- **Mac**: Mac Mini M1, Metal, Mobile renderer, fullscreen 1920x1080, `--quality=High`. Runs used my own APFS clone of the repo (`~/srs-b39-perf/repo`) and a seeded user dir (shader cache plus tile caches from a warm-up run). The script is `~/srs-b39-perf/bench.sh` (copy in `/mnt/data_pool/srs-scratch/b39/perf/bin/mac_bench.sh`).
- **Headless**: this box, `godot --headless --max-fps 60 -- --bench ...`. It measures main-thread script time only (no GPU, synchronous loads). Driver: `/mnt/data_pool/srs-scratch/b39/perf/bin/hbench.sh`.
- **Routes** (`game/debug/bench.gd`):
  - `--bench` (city): Liberty Bridge, Main St, River St, the SRT to Unity Park and on to Hampton Station. 120 s at 24.3 m/s (e-bike sprint).
  - `--bench=sweep` (new): a fast jetpack loop 30 m up at 45 m/s, about 9 km. It covers Falls, Main St, Heritage Green, Hampton Station, Unity, Fluor Field, Sirrine, the zoo and the Hyatt. This is the streaming stress case.
- **Bench additions** (all in `bench.gd` / `perf_telemetry.gd`):
  - p95, a count of hitches over 33 ms, and `hitch_causes`: every frame over 33 ms grouped by its largest span.
  - The telemetry hitch threshold is a variable; the bench lowers it to 33.3 ms.
  - `--bench-hide=nature`: a diagnostic that hides every tree and grass MultiMesh.
- **Caution on the Mac numbers**: during the later sessions (s3, s4) macOS Spotlight was indexing. Load was 4-7 before Godot started, and every span ran ~25% slower than in s1, including systems nobody touched. Absolute numbers are only comparable inside one session; the off/on pairs are the valid comparison. I added `.metadata_never_index` to my dirs, and main did the same for the other `srs-*` dirs.

## Before / after

Mac, High, city route. Each pair ran in the same session on the same tree, `--b39-off` first:

| run | fps avg | p50 ms | p95 ms | p99 ms | 1 % low | > 33 ms | > 50 ms | > 100 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| s3 off (final tree, busy Mac) | 47.3 | 14.4 | 61.5 | 137.7 | 6.2 | 618 | 376 | 118 |
| **s3 on** | **58.3** | **13.5** | **38.5** | **82.8** | **9.3** | **477** | **238** | **42** |
| s1 off (early fixes only, quiet Mac) | 69.7 | 13.1 | 24.6 | 50.6 | 13.3 | 192 | 90 | 8 |
| s1 on | 72.5 | 12.9 | 22.7 | 47.8 | 14.4 | 162 | 81 | 3 |

Mac, High, fast jetpack sweep:

| run | fps avg | p50 | p95 | p99 | 1 % low | > 33 | > 50 | > 100 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| s1 off | 74.2 | 12.1 | 23.1 | 60.7 | 11.6 | 303 | 186 | 18 |
| s1 on (early fixes) | 77.6 | 12.0 | 21.2 | 50.3 | 12.5 | 256 | 161 | 15 |
| s2 on (+ terrain rebuild batching, far meshes on workers) | 74.5 | 12.3 | 23.3 | **37.0** | **15.9** | **198** | **88** | **9** |

Mac, Steam Deck code paths (`--steam-deck --quality=Basic`, city), s2: off 106.8 fps, p99 20.2 ms, 35 / 2 / 0 hitches; on 107.0 fps, p99 20.0 ms, 32 / 3 / 0. No regression; the Deck path was already light on the M1.

Headless (this box, script time, 60 fps cap), off vs on:

| run | p99 ms | 1 % low | > 33 ms | > 50 ms |
|---|---:|---:|---:|---:|
| Deck Basic city, off | 29.8 | 26.9 | 42 | 9 |
| Deck Basic city, on | 26.5 | 31.9 | 19 | 0 |
| Low city (the Android tier), off | 31.6 | 27.1 | 53 | 1 |
| Low city, on | 29.9 | 29.8 | 20 | 1 |
| High city, off (final tree) | 47.7 | 16.2 | 383 | 50 |
| High city, on (final tree) | 35.3 | 24.5 | 95 | 3 |
| High sweep, before any fix (60 s) | 33.7 | 24.0 | 37 | 6 |
| High sweep, on (60 s) | 31.1 | 27.8 | 19 | 0 |

The cold first launch (s1, empty user dir, off) had 353 / 157 / 9 hitches. That includes the one-time tile-cache saves and pipeline compiles.

GPU share (Mac, High, city route, first 85 s, same seed). Both batches ran with Spotlight load. s5 also had cold tile caches after the second bake, so the absolute values are inflated; only the ratios inside a batch mean anything:

| run | fps | p50 ms | p95 ms | > 33 / > 50 / > 100 ms |
|---|---:|---:|---:|---|
| s4 1080p | 19.7 | 38.3 | 126 | 1152 / 814 / 288 |
| s4 480p | 40.5 | 16.5 | 71 | 722 / 363 / 73 |
| s5 1080p | 13.9 | 66.5 | 136 | 1242 / 1014 / 541 |
| s5 480p | 40.8 | 14.5 | 77 | 734 / 441 / 107 |
| s5 1080p, `--bench-hide=nature` | 27.5 | 23.6 | 109 | 1013 / 626 / 180 |

At 1080p High the M1 is fill-bound, and the foliage MultiMeshes (discard leaf cards plus impostors) are roughly half the frame. A warm, quiet repeat is still needed before WORLD changes anything.

Final session s6 (18:40, Spotlight off, load 1.1 at the start, a warm-up run first, then three full city runs):

| run | fps | p50 | p95 | p99 | > 33 / > 50 / > 100 |
|---|---:|---:|---:|---:|---|
| Auto, `--b39-off` | 17.0 | 34.5 | 149 | 209 | 1096 / 865 / 547 |
| Auto, on (adaptive scale) | 23.8 | 23.5 | 119 | 135 | 1437 / 1089 / 474 |
| Auto, on, `--bench-hide=nature` | 22.1 | 26.3 | 125 | 153 | 1498 / 1156 / 489 |

**s6 is not a valid absolute measurement**:
- The same route ran at 70 fps at 15:50 (s1) with similar draws (1,000-1,300) and node counts.
- Headless script time on the current tree is unchanged: 54.7 vs 55.2 fps, the same spans.
- Hiding the foliage no longer helps.
- After the session the Mac showed 708 MB of swap in use. On an 8 GB machine that runs the game (1.3 GB heap plus ~0.9 GB of unified-memory VRAM) next to other agents' leftovers, paging stalls with no span are the likely cause.

What s6 does show, inside the same session:
- b39 on gives +40 % fps, a 32 % lower p50, and 14 % fewer > 100 ms frames.
- More frames over 33 ms is the side effect of more frames rendered overall.
- The adaptive scale stepped 1.00 -> 0.80 and backed off when a step didn't help (`no gain, back up`), as designed.

Recommendation: reboot the Mac (clears the swap and softwareupdated/heard) before the next timing round, then repeat s6.

**Regression check (19:00-19:15; main asked for it; one session, High, explicit 1080p, so the scale was a fixed 1.0).**
- **A** is 97107f7's source over the current assets: `git archive`, own import, own warm-up. **B** is the current tree, warm.
- The runs went A, B, then A again:

| run | fps | p50 ms | p99 ms | > 50 / > 100 ms |
|---|---:|---:|---:|---|
| A1 (97107f7) | 10.1 | 111.3 | 247 | 968 / 787 |
| B (current) | 16.0 | 56.1 | 148 | 1384 / 714 |
| A2 (97107f7) | 28.8 | 14.1 | 163 | 704 / 499 |

The identical old build moved 10 -> 29 fps (p50 111 -> 14 ms) between two runs 10 minutes apart, and B sits inside that bracket. **There is no code regression; the Mac is unstable right now**, so no bisect was needed. Its run-to-run variance (~3x fps, ~8x p50) swamps any code effect. Absolute Mac numbers after ~17:00 should not be used; the off/on pairs keep their direction but have wide error bars. Before the next timing round: reboot the Mac, then repeat s6 and A/B.

## Hitch causes found, and fixes

Ranked by hitch time on the Mac baseline.

1. **Terrain region set changes** (`terrain.gd`, launch-cache input). Each time a Terrain3D region loaded or unloaded, `update_maps(3, true)` recreated all three map arrays: 40-85 ms on the M1, 335 ms once on a cold start. Right after it, the cuts re-ran on every hole and recreated the control array again. Every arriving aerial colour map recreated the whole colour array. And the main thread built every region's control blob (file read, WebP decode, deflate; the vista tint loop on edge regions): the `terrain_prefetch` 16-39 ms hitches. Fixes:
   - The control blob is made on the worker that makes the colour map.
   - A region past the hysteresis is dropped together with the next load (one rebuild for both), or alone once it is a further REGION_HYST out.
   - Holes are cut into the new regions before the single rebuild, and only holes that touch them (cached per hole).
   - A region whose aerial colour map is already prefetched gets it before the rebuild, with no later update.
   - Late colour maps update only their own layer: `set_edited` plus `update_maps(2, false)`. I verified the per-layer path against Terrain3D 1.0.2's debug log first, because `all_regions=true` recreates the array.
   - Far meshes (a `height()` per vertex: 10 ms frames while flying) are built on workers as arrays (`_far_mesh_arrays`). The main thread makes only the ArrayMesh.
2. **Freed tile walk tables** (`world_builder._free_step`, launch-cache input). Releasing a freed tile's raised-walk face/edge dictionaries took 20-76 ms in one pop. The last reference now goes to a worker that clears them. A collision body with several shapes is freed shape by shape (a tile's walk collider was 32 ms in one free).
3. **Crowd census** (`crowd/crowd.gd`). Patio and shopper spawns re-filtered every patio or door against every agent on each of 8 tries: 7-17 ms hitches. The candidates are now made once per census, with a lookup of taken tables and browser homes. Neighbourhood and park rings were rebuilt with a lambda `map` on every `hood()` / `_park_spot()` call; they are now cached as PackedVector2Arrays (`ring_of`, also used by `traffic.bad`).
4. **Crowd glb builds**. A slow frame runs 2-3 physics steps of 2 builds each: 20-33 ms `crowd_inst`. Now it's one build per step, and none once the rendered frame has spent 3 ms on them.
5. **Physics spiral**. On High a slow frame ran up to 8 physics steps, and each step runs every sim (traffic, crowd, content, interact, player). `main.gd` now caps High at 4 steps; Low/Deck stays at 3. main approved this.
6. **Hourly NPC respawn** (`content.gd spawn_npcs`, transferred to me; not a cache input). Every in-game hour all 37 residents were freed and rebuilt: a 220 ms freeze. Now:
   - Bodies (+ LOD1) are reused, keyed on a look signature (model, outfit, colours, face, hair, scale, badge), so a changed look rebuilds.
   - `_dry` / `_dry_spot` answers are cached per 2 m cell (cleared when the world's district state changes).
   - The hourly call builds the new set over physics frames (2 ms a frame) while the old residents stay, then swaps in one frame.
   - Synchronous callers (story chapter ends, ~15 checks) are unchanged.
   - Result: 220 ms becomes 16 frames under 28 ms (headless); the synchronous path is 50 ms.
7. **Zoo build** (`world/zoo.gd`, transferred to me). The whole zoo was built in one frame when you came within 480 m: 266-280 ms, the worst single hitch of the sweep. It is now spread over frames, awaiting after each path row, habitat and animal. `build()` (sync) keeps working for tools. Verified with check_zoo (ZOO PASS, 12/12).
8. **Glb streaming scan** (`world_builder._stream_glbs`). Every frame it measured every tracked glb's distance (~0.4 ms on the M1) and rebuilt `stats.glbs_loaded` with a `filter`. The scan now runs when the focus has moved 2 m, when something in range is still waiting, or every 15 frames. The count is redone only when it changes.
9. **Steady sim cost**:
   - Crowd people 40 m+ away step every other tick with both ticks' time (4-20 cm steps at that range): about -18% `crowd_agents`.
   - Cars at 30-60 m run at 30 Hz, with their obstacle scan kept at 10 Hz.
   - The obstacle/lane rebuild runs at 20 Hz at 60 ticks.
   - Result: `tr_drive` 1.0-1.13 -> 0.73 ms/frame headless.

10. **Adaptive 3D resolution** (`world/env.gd` `_adapt_scale` / `_adapt_set`, approved by main as the cheap global fix).
    - Scope: desktop High and Low with Render resolution "Auto" (the menu now reads "Auto (adaptive)", one string in `ui/menus.gd`).
    - Once a second it takes the median frame time. Over target (18 ms; 25 ms on the Deck) for 2 s: 3D scale -0.05, down to a floor of 0.70 (High) or 0.55 (Low). 5 s under 72 % of target: +0.05, back to the tier's own scale.
    - After each change it waits 2 s. A step down that doesn't cut the median by 5 % (script-bound) is undone, and step-downs are blocked for 20 s, so it never pumps or blurs for nothing.
    - The UI stays native, bilinear on Mobile (FSR1 is Forward+ only). Ultra, explicit resolutions, phones, the map and pause leave it alone.
    - Each change writes a `RENDER_SCALE` line to perf.log; the bench records `render_scale_end`.

Tried and dropped: 30 Hz physics with interpolation on High (as on Low/Deck). 441 vs 477 hitches, but a worse p50, and it changes the feel. Not worth it.

## What still costs the most

- **River St / Academy (around -200,-360) and Unity windows**. They hold ~57% of the remaining >33 ms hitch time on the city route. In the River St window fps drops to 7-20 for ~12 s. Script spans add up to only ~500-650 ms a second there (traffic ~100, crowd ~90, content_phys ~70, pump ~50, interact + player ~80). The remaining ~40% has no span.
  - The render-scale A/B (busy Mac) halves the frame time at 480p (p50 38 -> 16.5 ms), so the M1 is largely fill-bound at 1080p High.
  - The view draws ~6,800 discard-shaded tree cards (263 leaf-card draws, 3,039 instances; impostors 3,801 instances). On Apple's tile GPUs, and the Deck's, a discard shader turns off hidden-surface removal, so this is the prime suspect.
  - It is not new content: WORLD's b39 planting adds no draws at these poses (probe with 97107f7's world files).
  - The Mobile renderer (High/Low/Basic/Deck/phones) has no opaque depth prepass, and no render_mode adds one. Forward+ (Ultra) already prepasses discard materials. The no-visible-change options left are:
    - a closer leaf-card LOD0 -> impostor hand-over at follow-cam height;
    - fewer, larger LOD1 cards.
    Both need before/after stills for Bennett.
  - A High render-scale default of ~0.75-0.85 on Mac-class GPUs would be a settings call (env.gd / project, not mine).
- **Streaming pump**: ~3 ms a frame while riding. It is budgeted work, but single items still overrun: `_ribbon_emit` / `_polys_emit` up to 20-40 ms on first builds.
- **First-play tile cache saves**: `ResourceSaver.save` on the main thread, 18-195 ms each (`cache save buildings`). They happen on the first ride through each tile and after every game update. Moving them to a worker needs a cache format change (it also touches the baked launch caches).
- **Glb landmarks with custom loaders** (`falls_park` and others through `_glb_track`) instantiate on the main thread when they re-enter range: 100+ ms. Only `_lm_load` landmarks use the worker path.
- **Other owners** (requests routed through main):
  - map first open 228-310 ms (`map_screen._prepare`, routed to UI) and 50-70 ms per open
  - interact `ix_swim` / `ix_field` ~0.5 ms a frame, with 37-95 ms one-off spikes
  - player vehicle switch 23-32 ms (`_build_visual`; skipped by main)
  - `content_phys` ~0.6-0.9 ms a frame

## Recommendation for Bennett: foliage fill (art change, not done this round)

In s5, hiding every tree and grass MultiMesh at 1080p High cut the frame from p50 66 ms to 24 ms (480p: 14.5 ms). At River St / Academy the camera draws ~6,800 discard-shaded tree cards (263 leaf-card draws, 3,039 instances, plus 3,801 impostor instances). On the Mobile renderer, which High, Low, Basic, the Deck and phones use, a discard shader turns off hidden-surface removal on tile GPUs (M1, the Deck), and Godot's Mobile renderer has no opaque depth prepass to fall back on. Options, each needing before/after stills:
- (b) Hand leaf cards over to impostors closer to the camera at follow-cam height.
- (c) Fewer, larger cards per tree at LOD1.

Neither was done, because both visibly change the canopy.

## Rendering settings (project.godot, not changed)

None recommended from these measurements. 30 Hz physics on High was measured and rejected. `rendering/driver/threads/thread_model = separate` stays untested; the "safe" model keeps render submission on the main thread, and with the CPU/GPU split above it might help on the Deck.

## Files changed

- `game/world/terrain.gd` (cache input): stream, `_aerial_prefetch`, `_aerial_poll`, `_terrain_tick` (+ spans), `_far_mesh` split into `_far_mesh_arrays` / `_far_mesh_node`, `_far_mesh_step` / `_far_jobs_step`, `_exit_tree`, plus the new `_region_drop`, `_aerial_ready_map`, `_hole_locs`.
- `game/world/world_builder.gd` (cache input): `_free_step` plus `_free_data_offload`, `_free_children`, `_stream_glbs`, `_exit_tree`, BC_SKIP (+5 runtime vars).
- `game/crowd/crowd.gd`, `game/crowd/traffic.gd`.
- `game/content/content.gd`: spawn_npcs and helpers.
- `game/world/zoo.gd`.
- `game/main.gd`: one line in `_apply_physics_tier`.
- `game/world/env.gd`: the adaptive render scale (not a cache input).
- `game/ui/menus.gd`: the "Auto (adaptive)" label.
- `game/debug/bench.gd`, `game/debug/perf_telemetry.gd`.
- `tools/check_zoo.gd`: loads zoo.gd at runtime (a compile-time preload failed on the PerfTelemetry autoload).

**Rebake**: `world_builder.gd` and `terrain.gd` are launch-cache inputs. They have been frozen since 17:28, and WORLD's bakes (including the second one) ran after that. My later edits (env.gd, menus.gd, crowd/*, content.gd, zoo.gd, bench) are not cache inputs.

## Verification

- Headless benches (city, sweep, Deck Basic, Low; off and on) run clean, with no new script errors.
- check_zoo PASS. check_b35_story, check_b36_social and district/tests/check_npc_dry ("0 wet of 141") pass. check_b27_missions is stale since b30 (main).
- Terrain3D per-layer update semantics checked with a headless debug-log probe.

## Evidence

`/mnt/data_pool/srs-scratch/b39/perf/`:
- `mac/s1_* ... s6_*.json|.perf.log`: Mac benches (`sess_s*.log`: the session logs).
- `h*.json|.log`: headless benches.
- `t3dtest/`: probes (Terrain3D update_maps, NPC spawn timing, UI hitches, pose materials, anim cost).
- `patches/`: the zoo / content diffs as sent.

The Mac keeps `~/srs-b39-perf/` (repo clone, seeds `seedH`, `seedH3`, `seedH6`, outputs). Delete it when done.

## New mechanics

None. `--bench=sweep`, `--bench-hide=nature` and `--b39-off` are debug flags only.
