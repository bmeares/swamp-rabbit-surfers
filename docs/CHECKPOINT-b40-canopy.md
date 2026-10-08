# b40 CANOPY checkpoint (2026-10-07)

Goal (HANDOFF-b40 priority 2): trees that are beautiful AND cheap. The ps2 crowns' alpha-tested (discard) leaf clumps replaced by a
stylised opaque canopy: soft clustered blob crowns, vertex-colour AO, wind sway, seasonal colour, species silhouettes.

**Status:** Bennett approved the look (with polish, done below). The canopy is **on by default** (`Canopy.DEFAULT_ON = true`, main's go after the polish and the A/B). The A/B shows it is not slower beyond the noise, but the Mac's state hides any GPU saving (see Frame time).

## What changed

- **New assets** `game/assets/v2/foliage/canopy/` (gitignored like the rest of v2; generated, ~17 MB), from
  `assets-src/build_tree_canopy.py --write` (pure numpy, no Blender, ~4 min):
  - `<species>_<age>.glb` / `_lod1.glb` for the 21 ids (willow oak, red maple, loblolly pine, dogwood, southern magnolia, crepe
    myrtle, river birch x young/medium/mature). Same heights and crown radii as the ps2 set, so scatter, scales, LOD tiers and the
    launch caches are untouched.
  - Crowns = clusters of puffs (a main icosphere puff + two satellites; LOD1 = one low puff per cluster) round a core puff,
    normals blended 80 % toward the crown's ellipsoid normal (the crown shades as one soft volume).
  - Silhouettes: willow oak broad arching dome; red maple upright oval; loblolly tall bare trunk with flat-topped puffs;
    magnolia dense dark cone to the ground; crepe myrtle multi-stem vase with a mop; dogwood small rounded dome; river birch
    narrow with a pale trunk.
  - COLOR_0 = (wind weight, baked AO: puff-to-puff ray occlusion x crown depth x underside, leaf flag, per-cluster variation);
    UV / UV2.x = puff centre (winter thinning).
  - Triangles (near tier draws each species' *medium* mesh): 1.4-2.6k (magnolia ~2.9k); LOD1 150-370 (ps2: 420-600 / 170-320).
  - Impostors `<id>_impostor.png/_normal.png/.json`: rasterised by the generator in the exact ps2 frame sizes (8 x 2, 256 x 512),
    albedo = grey shade / 2.2 so `impostor.gdshader`'s season tint at tint_mix 1 gives the species colour (one palette for every tier).
  - `--preview=<png>` writes a summer + fall species lineup (build/b40/canopy/lineup_v2_*.png).
- **Shrubs** (HERO's night report: the alpha-tested Quaternius shrubs read bright saturated green at night): `shrub_round`,
  `shrub_hedge`, `shrub_flowering` (+ `_lod1`) get canopy twins too (puff domes / puff rows in the same envelopes, 640 / 60-120
  triangles, half the sway). Palette: dark boxwood / holly greens; `shrub_flowering` = azaleas (pink bloom on half the puffs in
  spring, a few white in summer, bronze in fall). Lamps still skip the foliage layer (unchanged).
- **`game/world/canopy.gd`** (new): the flag, path redirection, materials and the per-species x season palette.
  - `DEFAULT_ON` (now **true**; set false to flip back to the ps2 trees); `SRS_CANOPY=0/1` or `-- --canopy` / `-- --no-canopy` override it at launch.
  - Palette (Greenville): willow oak russet-gold in fall, red maple scarlet, crepe myrtle pink bloom on ~55 % of puffs in summer
    and orange in fall, dogwood white bloom on ~80 % in spring and wine-red in fall, river birch yellow, pines / magnolias stay green.
    Winter deciduous crowns go twiggy grey-brown, collapse ~55-65 % of their puffs to their centres (degenerate triangles, no discard)
    and shrink the rest by 30 %.
- **`game/world/canopy.gdshader`** (new): opaque, `cull_back`, no texture fetch. Wind + the Interact disturbance field (same globals and
  maths as `interact/foliage_wind_disturb.gdshader`, flatten 0), a slow per-puff breathing, per-tree width / height spread
  (`variety` 0.12), top light, AO, BACKLIGHT 0.35 + RIM 0.35 (light-tinted: warm at golden hour), snow dusting, magnolia glossier.
- **`game/world/world_builder.gd`** (additive, ~11 lines, all no-ops when the flag is off): `const Canopy`; `_mm_source` loads
  `Canopy.src(path)` and uses `Canopy.material()` for it; `_mm_prefetch` / `_mm_ready` prefetch the canopy glb; `_imp_json` returns the
  canopy impostor json; `apply_season` calls `Canopy.apply_season`; `_season_key` calls `Canopy.season_imp` (and never binds the v2
  seasonal photo impostors for a canopy id); `_season_mmi` skips redirected paths.
- **`game/world/impostor.gdshader`, `impostor_far.gdshader`**: `variety` uniform (default 0 = old look; canopy.gd sets 0.12 on canopy
  cards): per-tree width / height / tone spread, the same hash as canopy.gdshader so the LOD1 -> card hand-over doesn't jump.
  far_field.gd doesn't copy it yet (its layer starts at ~780 m; see open issues).
- **`game/interact/field.gd`** (main approved): `_swap_shaders()` skips `impostor:` keys. **Pre-existing bug, now fixed:** Interact
  swapped every impostor card material to `foliage_wind_disturb.gdshader`, so each tile's tree cards (everything past the LOD1 range,
  ~110 m on High) drew as 1 m ground-level quads of the whole atlas instead of billboards (probe: 0 MultiMeshes used impostor.gdshader
  before the fix, 1,767 after). This fix changes the *current* look as well (far trees are back) and adds their cost back.

## Verification

- `tools/check_interact.gd`: its "shader" assertion now expects the impostor keys on impostor.gdshader and every other foliage material
  on the disturbance shader (31/31 ok). Its remaining SCRIPT ERROR (`_explore` line 328, an NPC freed mid-check) is unrelated.
- `SRS_CANOPY=1 tools/smoke/run_smoke.sh --only=stream`: boot PASS; stream FAILs on "the place round the rider finishes loading"
  (75 %), and fails the same way with `SRS_CANOPY=0` (50 %), so it is not the canopy (box load / other WIP at the time).

- `tools/probe_b40_canopy.gd` (headless, Falls Park): with `--canopy` every tree MultiMesh near/LOD1 draws canopy.gdshader, the cards
  impostor.gdshader with the canopy atlases and species tints, season colours / thin values set (summer, winter); `--no-canopy` is the
  ps2 path unchanged. 0 script errors in either.
- Smoke `scripts` module PASS after every save.
- Mac stills: 0 script errors with the canopy on (one 15:01 snapshot had UX's transient wardrobe.gd parse error, unrelated).

## Stills (Mac M1, Metal, High, 1280x800, same tree, same session; only `--no-canopy` vs `--canopy` differ)

- `build/b40/canopy/pairs/pair_<pose>_<look>.jpg`: left current, right canopy v1 (first review).
- `build/b40/canopy/pairs/tri_<pose>_<look>.jpg`: current | v1 | v2 polish (falls_drone, main_dt1_e, unity_aerial, falls_liberty_deck).
  The v2 Falls shots also contain HERO's new Falls planting, which landed between the runs.
- `build/b40/canopy/before/`, `after/` (v1 + `after2_*` polish), `after_final/` (final assets, incl. **night** and the HERO-requested
  `main_pizza` / `falls_below` poses): full-size shots. `pairs/grid_falls_below.jpg`, `grid_main_pizza.jpg`: day / golden / autumn / night.
  - Night shrubs now darken with the scene (`final_falls_below_night`).
  - No translucent blue quads at `main_pizza`. They were most likely the broken impostor cards (the field.gd swap). The Forward+ (Ultra)
    alpha crossfade HERO found is also off for trees when the canopy is on (`_multimesh`: FADE_DISABLED, margins kept as hysteresis).
  - The final shrub-hedge tweak (rounder, wider puffs, after `after_final`) is not in any still.
- Poses: falls_liberty_deck, falls_lawn_west, falls_drone, main_smain_north, main_dt1_e, main_aerial, unity_lawn, unity_srt,
  unity_aerial. Looks: day (summer 15:00), golden (summer, sun at 8 deg = 19.85 h), autumn (fall 15:00).
- Tool: `tools/render_b40_canopy.gd`. Golden hour note (Bennett's item 4): the liberty-deck pose looks into the gorge, which is in
  shadow at 19.85 h; the drone pose reads golden. That's light / env, not the trees (HERO / env).

## Frame time

Mac M1, Metal, Mobile renderer, High. The Mac was **not rebooted**: swap in use 0.93-1.36 GB, load 1-8 from remindd / geod /
replayd. It ran the whole game at ~10 fps all afternoon, against ~70 fps on the same route in b39 s1. All runs in a session used the same tree
and a warmed user dir (shader caches seeded with both variants).

1. Bench city route (`--bench --quality=High --bench-res=1080p`, 120 s; the run had a 1280x720 window at scale 1.5, so ~1080p pixels).
   Runs went off, on, off, on:

   | run | fps | p50 ms | p95 ms | max primitives | swap used at start |
   |---|---:|---:|---:|---:|---|
   | off1 | 12.5 | 90.4 | 134 | 1.87 M | 0.97 GB |
   | on1 | 9.4 | 99.3 | 158 | 2.00 M | 0.97 GB |
   | off2 | 9.5 | 99.3 | 153 | 2.20 M | 1.00 GB |
   | on2 | 9.8 | 98.8 | 146 | 2.17 M | 1.18 GB |

2. Per-pose still-camera A/B (`tools/gpu_b40_canopy.gd`, 1920x1080, scale 1.0, median of 240 frames). Metal returns 0 for
   RenderingServer's measured GPU time, so only CPU-side frame time is available. Every run hit its 280 s cap after 2-3 poses:

   | pose | off1 ms | on1 ms | off2 ms | on1 ms, foliage hidden |
   |---|---:|---:|---:|---:|
   | falls_lawn | 84.4 | 85.2 | 85.8 | 82.5 |
   | falls_drone | 96.5 | 96.1 | 100.7 | 93.6 |
   | main_smain | 97.7 | 94.5 | - | 92.5 |

   Hiding every tree / grass MultiMesh saves only 1-3 ms. The Mac's frame is bound by something other than foliage in this state, so
   the canopy's fill saving can't show here. Primitives: +1-3 % with the canopy (1.50 vs 1.46 M at falls_lawn); draws are equal.

**Reading:** on and off match within the run-to-run noise (off1 -> off2 alone moved 12.5 -> 9.5 fps), so the canopy is not slower. Its
expected gain (no discard on the tile GPU, back faces culled, no texture fetch, cheaper shadows) needs the rebooted-Mac repeat.
**To do after a reboot:** in the Mac clone, run `~/srs-b40-canopy/session5.sh` with MAXS=420 (or tools/gpu_b40_canopy.gd with
--no-canopy / --canopy) and the bench pairs. Deck / Android should benefit most (tile GPUs); not measured.

## Files needing a rebake

- `game/world/world_builder.gd` is a launch-cache input (its hooks don't change cache content, but its source hash does). HERO's
  rebake covers it. Flipping `Canopy.DEFAULT_ON` or the new asset files don't need a rebake (canopy.gd isn't a cache input; paths are
  redirected at load time).

## Open issues / follow-ups

- **falls_district.gd `garden` MultiMesh** (HERO's) draws a shrub through its own material: it still has the old alpha-tested look
  (one MultiMesh at the Falls west terrace). To match, load `Canopy.src(path)` + `Canopy.material()` there, or tell CANOPY.

- **north_vista.gd** (HERO's file) still draws the old v2 photo impostors (willow_oak_mature / loblolly_pine_mature) at 16 km. To
  match: use `Canopy.imp_json(id)` when non-empty and set `season_tint` / `tint_mix` 1 from `Canopy` (ask CANOPY for a helper).
- **far_field.gd** (HERO's): copy `variety` from the family materials into `_combined` (one line) so the 780 m+ layer has the spread too.
- Trees are still on the lamp-excluded visual layer below Ultra (`FOLIAGE_LAYER`, set because lamp light on alpha-tested crowns cost
  13 ms on Main St at night). With opaque crowns, lamp-lit street trees may now be affordable: worth a measured try.
- Near crowns are low-poly by design (PS2 charm); the silhouettes of big near puffs show some facets.
- The shrubs (Quaternius) and groundcover are unchanged and still alpha-tested.
- The Mac has not been rebooted (swap ~1 GB in use, load 3-8 from remindd / geod / replayd).

## Invented mechanics

None. Seasonal looks (spring dogwood bloom, summer crepe myrtle bloom, winter bare crowns) are visuals of real Greenville trees.

## Files

- New: `game/world/canopy.gd`, `game/world/canopy.gdshader`, `assets-src/build_tree_canopy.py`, `game/assets/v2/foliage/canopy/*`
  (generated, gitignored: ship from the working tree), `tools/render_b40_canopy.gd` (stills), `tools/gpu_b40_canopy.gd` (pose A/B),
  `tools/probe_b40_canopy.gd` (headless probe).
- Edited: `game/world/world_builder.gd` (hooks + the tree no-fade line), `game/world/impostor.gdshader`, `game/world/impostor_far.gdshader`,
  `game/interact/field.gd` (impostor skip), `tools/check_interact.gd` (its shader assertion).
- Not changed: `game/world/foliage_wind.gdshader`, `game/interact/foliage_wind_disturb.gdshader`. Grass, ferns, flowers and
  river cane still use them (and the ps2 trees when the flag is off). The canopy shader carries the same disturbance code, so player /
  vehicle pushes and tree shakes still bend the canopy.
- Mac: clone `~/srs-b40-canopy/` (repo with a 2.2 GB `.godot`, seed, out/). Delete it when b40 closes.
