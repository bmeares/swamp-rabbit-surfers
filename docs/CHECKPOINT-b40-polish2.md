# b40 POLISH2 checkpoint (2026-10-07)

Main's open items after 2.19.0 (639b115), plus three items main added mid-round: the ponytail skin poke, the impostor halving and the Steam raws. Nothing is committed.

**Rebake:** not run. It is on hold until DECKCPU is done; main will ping. When it runs: `python3 tools/bake_launch_cache.py --write`, once.

## 1. Steve's stubble (and beards)
- **Cause.** The kit shader was not the problem: `c *= skin_tint` already keeps a painted darker skin value. The stubble shell (and the `beard` shell) is an open patch. `bmesh.ops.recalc_face_normals` oriented it inward, so Godot back-face culled the whole patch.
  - Measured on the imported glb: all 56 stubble triangles and all 60 beard-hair triangles faced inward.
  - So no face detail was ever drawn. **Every `beard` face was invisible too.**
- **Fix** (`blender/characters/kit_parts.py`):
  - A new `_outward()` turns each patch face away from the head centre; it is used by `stubble()` and `beard()`.
  - Once the stubble showed, it read as a full dark beard. So the paint is now light, `#DCCDC2` (it was `#BBA294`), and it covers only the jaw, chin and upper lip, not the cheeks.
  - The shader is unchanged: no extra cost.
- **Visible change:** random NPCs with the `beard` face now really have a beard, as authored.
- Mary's freckles were already showing and are unchanged. Other faces are unchanged: `glbdiff` (position, colour and UV sets) found no other part changed.
- **Still:** `build/b40/polish2/steve_stubble_before_dark_final_mary.png`. Panels: before / first fix (too dark) / final light stubble / Mary's freckles.

## 2. Ponytail skin poke (Bennett)
- **Cause.** Every hair cap (`shell()`) was built over the *oval* head, but hair is worn over any face part.
  - `face_round` is 7% wider at the temples and `angular` has square corners, so the scalp poked through the thin caps: ponytail, bun, lowbun, crop, swept, cap, tucked, long/mane.
  - The worst gap was 1.5 cm on round faces (2.2 cm with the cap).
- **Fix:**
  - `shell()` now uses the envelope of all three head shapes (`head_shape("envelope")`).
  - It adds a facet margin (1.2% of head radius on LOD0, 5% on LOD1) so the cap's flat faces clear the scalp.
  - The riding helmet keeps its oval shell (it is thick enough), so helmets are byte-for-byte the same shape.
  - Hair and head are both 100% on the head bone, so they move as one in every clip: no animation can open a gap.
- **New check:** `blender -b --factory-startup -P blender/characters/check_hair_cover.py` (about 2 min, all 20 kit glbs).
  - It ray-tests every head-surface skin point under the hair (ears and nose excluded, since they stand out on purpose) for every face x hair pair.
  - Before: 1525 uncovered. Now: **0**.
- **Stills:**
  - `build/b40/polish2/hair_ponytail_round_before_after.png`: local Blender, flat hair/skin colours, round face. The top row shows skin through the temple hair; the bottom row is fixed.
  - Mac close-ups: `/mnt/data_pool/srs-scratch/b40/polish2/mac/hair2/sheet_<build>_<hair>.png`. They cover both builds and ponytail, bun, lowbun, long, wavy, mane and bob, in nape, back three-quarter and side views.
  - Only the idle and run rows framed correctly. The sprint, skate, pedal and jump rows came out empty: the camera missed even though the head positions logged fine. That is a still-tool bug, not a hair one.
- **Kit:**
  - Rebuilt all 10 rigs (`build_kit.py`).
  - The glbs are git-ignored (`*.glb`). The previous ones are in `/mnt/data_pool/srs-scratch/b40/polish2/characters_before/`.
  - `check_b40_char`: **619 passed, 0 failed**.

## 3. Crowns at head height over walks
- **Cause.** The three crepe myrtles at (-76.6, 65.8), (-68.0, 65.2) and (-22.5, 16) are City inventory trees (TreePlotter). Nothing stopped a low crown (crepe myrtle, dogwood, magnolia, young maple) from reaching over a walk.
- **Fix** (`world/world_builder.gd`, `_crown_over_walk` / `_crown_spot`):
  - Each tree's measured crown profile comes from `camera/crown_profiles.json` (the lowest leaf per 0.5 m ring, times the planting scale).
  - Its foot height is compared with the walk surface, so a tree on a bank above a walk counts as lower.
  - The crown must clear every walk it reaches over by **2.6 m**. Walks are the Falls district paths and carve lines, plus `world.json` sidewalks and trails (1 m half width).
  - If it doesn't, the tree is pushed straight off the walk by up to 3 m (only to a spot that is free, off roads and still clear). Failing that:
    - Scatter, lot and garden trees are dropped. The rng draws are kept, so the rest of the scatter is unchanged.
    - City inventory trees are dropped only within reach of a Falls Park walk (tier 1). Elsewhere they are kept as surveyed (`kept_inv`), because dropping them would remove 1,241 real street trees (7.6%).
  - Streamed aerial/forest tiles skip a low crown over a walk (flat test, worker-safe).
- **City-wide result:** `stats.crown_walk` = moved 991, dropped 39 (all near the Falls), kept_inv 1,241.
- **`check_b40_canopy_cam --cam --metres=300`:** head in a crown **0** (was 16); crown below head height at the lens **0** (was 28); lens in a crown 0.
  - The check now asserts both counts are 0 and prints the offending tree when a head is in a crown.
- The canopy meshes are unchanged, so no `build_crown_profiles` rerun was needed.
- `game/camera/canopy.gd` was not touched (CAMTUNE owns it).
- **Decision (main): (c), keep as surveyed for 2.19.x.**
  - Crowns never block movement. The only tree colliders are the 0.3 m trunk cylinders (`_collide(trunk ...)` for medium and mature trees). The canopy glbs have no `-col` nodes and no generated physics.
- **Next round, (a):** limbed-up variants (crown raised, trunk lengthened) of dogwood, crepe myrtle, magnolia and young red maple.
  - Build them in `assets-src/build_tree_canopy.py` and register them as nature ids for the street trees that `_crown_lift` flags.
  - They need LOD1, impostors, crown profiles, tile tables and season tints, then a rebake.
- **Background:** main asked that the kept street trees' crowns clear 2.6 m. They don't.
  - `_crown_lift` measures the vertical stretch each kept tree would need; the histogram is in `stats.crown_walk` `lift_*`.
  - Needed stretch: <=1.5x 62, <=2x 309, 2-3x 622, >3x 248. Stretching the transform is therefore out, and no taller-trunk variant exists.
  - Options sent to main:
    - (a) limbed-up mesh variants through CANOPY's generator (next round);
    - (b) swap the 1,241 to young willow oak / medium red maple;
    - (c) keep as surveyed.
  - I recommended (c) now and (a) next round.

## 4. Door triggers over the road
- **Houses** (`world_builder._porch_fix`, used by `_house` and `_nb_house`):
  - Starting from the planned shift, the kit steps back 0.5 m at a time, up to 6 m, until the stairs front and the door zone (0.75 m and 1.5 m out) are off every carriageway.
  - A step back must not put the body's back corners into a carriageway or another building's footprint.
  - `_house` tries the next style if nothing fits; `_nb_house` keeps its old placement.
  - Result: `stats.porch` = 42 pushed. The trigger count went from 6,884 to 6,875 because a few lots fell through to other kit types.
- **Downtown masses** (`content/lifestyle.gd facade_edge`, given the world): a door whose zone would reach a carriageway slides along its edge (0.5 / 0.35 / 0.65 / 0.2 / 0.8 / 0.1 / 0.9) or moves to the next best edge.
- **`check_b40_doors`:** **6 passed, 0 failed**, **0 of 6,875 zones in a carriageway** (was 50). The check now requires 0 and prints the porch stats.
- **Unverified:** whether the chosen-edge rule puts any door on a side away from the street. The facade-distance check still gives 0.00 m.

## 5. Main St loading still
- **New still:** `game/ui/loading/b40_main.png` (+ `.import` with the b9 params; main approved).
  - Mac M1, High, 1920x1080, no HUD, summer 20.95.
  - The view looks south down the middle of Main St from just south of Washington St, past Court Sq: sunset glow down the street, string lights in the trees, lamps, lit windows, people on the sidewalk.
  - Wired into `menus.gd STILLS`, `tools/check_b9_assets.py` and `tools/check_b9_art_pack.py`. The art-pack check needs an exported pack, so it was not run.
  - Caveats: parked cars sit in the bottom corners, and the business signs aren't readable at this distance. Ultra renders dusk much darker; the alternative is `build/b40/polish2/main_st_alt_ultra_h20.8.png`.
- **Tool:** `tools/render_b40_polish2.gd`, run through `tools/mac_b40_polish2.sh shots <out> --only=name@hour,... --quality=... --png`.
  - It draws into an offscreen SubViewport of any size.
  - It hides the HUD and the mission guide's road arrows and beacon.
  - It fills the evening crowd and stages 70 of the far sidewalk walkers onto sidewalks in view (still only; nothing is saved).

## 6. Impostor atlases halved
- The 42 canopy impostor textures now import with `process/size_limit=1024`, so they load at 1024x512.
- Imported size is 699 KB per texture per format; 168 MB less in `.godot/imported`, so the pack is roughly 84 MB smaller.
- The source PNGs and CANOPY's generator are unchanged, so it is reversible. The `.import` files are git-ignored (`game/assets/v2/**`), as are the PNGs.
- **Before/after:** `build/b40/polish2/far_trees_impostor_1024_before_after.jpg` (Mac High 1280x720, two far vistas). No visible difference.

## 7. Steam raws (for main's capsules)
All in `build/b40/art/steam/ingame/raw/`, Mac Ultra, no HUD:
- `falls_wide_3840x1400_h18.2.png`: sunlit; the falls, rocks and Liberty Bridge cross the middle third, trees frame the edges. Crop to 1240.
- `falls_wide_3840x1400_h19.3.png`: warmer, but the gorge is in shade.
- `falls_portrait_1600x2400_h19.6.png`: low on the river, the bridge arc over the falls.
- `falls_portrait_alt_1600x2400_h19.6.png`

## Verification
- `tools/smoke/run_smoke.sh` (fresh XDG on `/mnt/data_pool/srs-scratch`): **17 modules PASS** in 212 s. It ran after items 1-4 and 6, before the still was wired.
- After wiring the still: `--only=title_ui` PASS.
- **Main's question:** the "rider under the ground at (770, -33)" failure did not recur in my run.
- `check_b40_char` 619/0, `check_b40_doors` 6/0, `check_b40_canopy_cam` ALL PASS (0/0/0), `check_hair_cover` 0.
- **Mac:** sessions at 21:01, 21:30, 21:55 and 22:14, each under 15 min. The Mac was rebooted; swap was 0 MB throughout.
- `game/update/updater.gd` (ABI3's file) logged a parse error in some of my headless runs mid-edit. It is not mine and didn't affect the results.

## Files
- **Edited:**
  - `blender/characters/kit_parts.py`
  - `game/world/world_builder.gd`: crown helpers near `_tree_on_walk`, calls in `_tree`, the inventory loop, gardens, `_forest_gen` and `_aerial_gen`; `_porch_fix` before the nb-homes section, calls in `_house` and `_nb_house`; `stats.porch`
  - `game/content/lifestyle.gd` (`facade_edge`)
  - `game/ui/menus.gd` (the STILLS line)
  - `game/camera/tests/check_b40_canopy_cam.gd`
  - `tools/check_b40_doors.gd`
  - `tools/check_b9_assets.py`
  - `tools/check_b9_art_pack.py`
- **New:**
  - `blender/characters/check_hair_cover.py`
  - `tools/render_b40_polish2.gd`
  - `tools/render_b40_hair.gd`
  - `tools/mac_b40_polish2.sh`
  - `game/ui/loading/b40_main.png` (+ `.import`)
- **Git-ignored asset changes:**
  - the 20 character glbs (rebuilt)
  - the 42 canopy impostor `.png.import` files
- **Need the rebake:** `world_builder.gd` (trees, porches) and `lifestyle.gd` (doors).

## Invented mechanics
None. The crowd staging in the still tool exists only in the tool.
