# b41 TREES2 checkpoint (2026-10-08): limbed-up street trees

Goal: the City street trees that POLISH2 had to keep as surveyed with their crowns hanging below 2.6 m over a walk keep their real species and
position, but get a "limbed-up" variant: the lower limbs removed, a longer clear trunk, the crown raised, as a city arborist prunes trees over
a sidewalk. Nothing is committed. **Needs the launch-cache rebake** (main coordinates it after TRAIL3).

## Result

- `stats.crown_walk`: **kept_inv 0** (was 1,242), **limbed 1,242**; moved 995 (was 993: 2 limbed trees took a push of up to 3 m), dropped 40
  (unchanged: the Falls Park bank-walk drops come before the limbed step and are untouched, so the tier-1 Falls planting is unchanged).
  - Limbed per base id: dogwood young 160 / medium 417, crepe myrtle young 49 / medium 368, red maple young 139 / medium 36, southern
    magnolia young 10 / medium 33 / mature 9, willow oak young 21.
- Park, yard, scatter and forest trees keep their natural shape: only `_inventory_trees` uses the variants, only for a tree whose crown can't
  otherwise clear 2.6 m (POLISH2's `_crown_spot` fails and it is not by a Falls walk).
- `check_b40_canopy_cam --cam --metres=300`: **ALL PASS**: head in a crown 0, crown below head height at the lens 0. A new assertion there
  requires kept_inv 0 (when the canopy and the variants are on). "Lens inside a crown 119" is CAMTUNE's info-only count (the shader clears
  those leaves); none of those trees are limbed ones (Falls-walk trees are dropped before the limbed step).
- Remaining low crowns: `tools/probe_b41_trees2.gd` still finds 21 non-limbed trees whose profile hangs below 2.6 m over a walk. The same 21
  were there before (1,263 low = 1,242 kept + 21). They are not kept inventory trees: they are moved / scatter trees whose test runs on the
  final terrain, after placement. Not touched.

## The variants (assets-src/build_tree_canopy.py, `--write limbed`, ~30 s; a full run also builds them)

- Ids `<species>_limbed_<age>` for the ten base ids. Each = the base canopy tree (same seed, same puffs, same silhouette and vertex data:
  wind weights, AO, bloom variation, winter-collapse centres), then one vertical map shared by LOD0 and LOD1 (no pop between them):
  - the lowest leaf goes to a per-id target (m at planting scale 1): the 99th-100th percentile of what the kept trees need (`probe_b41_trees2`:
    max over the walks a crown reaches of (2.6 - (foot - walk surface)) / scale), x 1.065 for canopy.gdshader's +-6 % height variety, + 5 cm;
  - a tree tall enough has its crown shortened (top kept, at most 30 %); a short one grows by the lift, and young crowns also grow x 1.2 (a
    nursery standard rather than a lollipop); the clear trunk thickens with its stretch (x 1-1.8).

  | id | height m (base) | crown base m | crown radius m | tris / LOD1 |
  |---|---|---|---|---|
  | dogwood_limbed_young | 7.18 (3.0) | 4.56 | 2.64 | 1580 / 144 |
  | dogwood_limbed_medium | 7.76 (5.2) | 3.80 | 3.6 | 1820 / 164 |
  | crepe_myrtle_limbed_young | 6.03 (2.4) | 4.05 | 2.64 | 1148 / 172 |
  | crepe_myrtle_limbed_medium | 6.70 (4.2) | 3.72 | 3.8 | 1424 / 172 |
  | red_maple_limbed_young | 9.71 (6.1) | 4.47 | 4.2 | 1820 / 164 |
  | red_maple_limbed_medium | 10.9 (10.9) | 5.30 | 6.2 | 2300 / 204 |
  | southern_magnolia_limbed_young | 9.63 (4.9) | 4.15 | 3.36 | 2178 / 292 |
  | southern_magnolia_limbed_medium | 11.56 (8.8) | 3.54 | 4.6 | 2818 / 372 |
  | southern_magnolia_limbed_mature | 13.0 (13.0) | 3.55 | 7.0 | 3458 / 452 |
  | willow_oak_limbed_young | 10.48 (7.6) | 4.83 | 2.88 | 1808 / 164 |

  At the young planting scales (0.7-0.9) the young variants render 4.2-9.4 m tall. That is taller than the surveyed "young" size: a 3 m
  dogwood can't hold a crown above 2.6 m. This is the one visible size change, and it is deliberate.
- Far cards: one impostor per card family, as world_builder already shares cards: `red_maple_limbed_medium` (also drawn for the limbed dogwoods and crepe
  myrtles, as CARD_FAMILY does for the base ones), `southern_magnolia_limbed_medium`, `willow_oak_limbed_young`. Same 8 x 2 frames,
  rendered by the generator. Their `.png.import` files copy the base set's params (**size_limit 1024**, so they import at 1024 x 512 like
  POLISH2's halved atlases and share the far field's texture arrays). Card scale per id = height ratio (`Canopy.limbed_height`).
- Seasons: the variants use the base species' palette and bark (canopy.gd `_base`), checked headless: spring dogwood bloom 0.8 white, summer crepe
  myrtle bloom 0.55 pink, fall colours, winter thinning; the family card tints follow (spring #91b456, fall #cf4722 ...). Wind sway, the
  Interact disturbance and CAMTUNE's clearance are unchanged (same shader; the new materials are in `Canopy.mats`).
- Crown profiles: `tools/build_crown_profiles.gd --write` re-run. The 21 base entries are byte-identical; 10 limbed entries added. Note: the
  crepe myrtle variants' ring 0 reads 3.15 / 3.37 m: the vase stems inside r < 1 m (bark counts in that tool). Every kept tree still clears.

## Code

- `game/world/canopy.gd`: `LIMB`, `LIMBED_ON` (flip-back flag, **true**; `SRS_LIMBED=0` at launch overrides it), `is_limbed`, `limbed_id`,
  `limbed_height`, `meta`; `_id` / `_row` / `material` map a limbed species to its base palette and bark; `src()` resolves a limbed id's
  virtual ps2 path (`ps2/<id>.glb`) to the canopy glb, or to the base ps2 tree with the canopy off; `imp_json` gives the base ps2 sprite with
  the canopy off. Variants are only planted with the canopy on (verified: `SRS_CANOPY=0` boots clean, kept_inv 1,242, no limbed specs).
- `game/world/world_builder.gd` (tree / nature-id functions only): `_tree_near_mesh`, `_lod1_path` (virtual paths), `_near_ref` (limbed:
  one near MultiMesh per id: the ages differ in shape), `_lod1_by_species` (limbed: one LOD1 per id), `_imp_height` and `_height_c` (heights
  from canopy_meta), `CARD_FAMILY` (+2 entries), `_inventory_trees` (the limbed step before "kept as surveyed", stats `limbed`, `limbed_<id>`).
- `assets-src/build_tree_canopy.py`: `LIMBED`, `LIMB_GROW`, `LIMB_SQUASH`, `LIMB_CARD_FAMILY`, `limb_up`, `build_limbed_meshes`,
  `build_limbed`; `build_tree(..., trunk_k=1.0)` (default output unchanged). The 21 base entries in canopy_meta.json are unchanged.
- `game/camera/crown_profiles.json` (regenerated), `game/camera/tests/check_b40_canopy_cam.gd` (one assertion).
- New tools: `tools/probe_b41_trees2.gd` (crown_walk stats, needed crown bases, limbed MultiMesh / material / season check, still spots),
  `tools/render_b41_trees2.gd` + `tools/mac_b41_trees2.sh` (stills; a copy of POLISH2's with a season per shot).

## Cost

- **Pack:** +0.8 MB of meshes and +4.1 MB of textures per platform (s3tc on desktop, etc2/astc on Android), so **~4.9 MB per
  platform pack**. Source files: 3.0 MB (git-ignored assets).
- **Draws:** in a cell that holds limbed trees, one near and one LOD1 MultiMesh per limbed id present, plus up to 3 card families (card + far card).
  Specs: +10 near, +10 mid, +6 card. The near crowns are 1.1-3.5k triangles (the base mediums: 1.4-2.9k). These are sparse street trees.
  **Not timed on the Mac**: the stills used the window (2 x 4.7 min); a bench A/B (`SRS_LIMBED=0/1`, docs/CHECKPOINT-b40-timing.md
  method) is the open item if main wants a number.

## Stills (Mac M1, Metal, High, 1600 x 1000; left before = `SRS_LIMBED=0`, right after; traffic differs between runs)

`build/b41/trees2/pair_<shot>.jpg` (half size). Full PNGs: `/mnt/data_pool/srs-scratch/b41/trees2/mac/{before,after}/`.
- `crepe_row` (summer 15:00), `crepe_side`, `crepe_row_spring`: a City crepe myrtle row at (-343,262)..(-312,285), west of downtown. Before, a
  pink mop fills the lens over the sidewalk; after, multi-stem vases with the bloom overhead.
- `dog_row` (spring 11:00), `dog_side`, `dog_row_summer`: a dogwood row at (-297,135)..(-281,131). White spring bloom kept, on clear trunks.
  `dog_row` has a pole in front of the lens (bad framing); `dog_side` shows it best.
- Main St's own crepe myrtles are scatter trees (not City inventory), so none of them are limbed. The rows above are the densest limbed
  crepe myrtle / dogwood rows within 1.5 km of downtown.
- Mac session 09:32-09:43, lock released. Swap 231 MB in use (idle), load 1.2-1.3.

**Art change: Bennett should approve.** To flip back: `Canopy.LIMBED_ON = false`, then rebake.

## Rebake

Needed (not run): `world_builder.gd` changed and the planted nature changed (new ids). `crown_profiles.json` and `canopy.gd` aren't cache
inputs, but the world they feed is.

## Open issues

- Mac timing A/B not run (see Cost).
- The 21 pre-existing low non-inventory crowns (see Result).
- The 40 Falls-walk inventory drops could now be limbed instead of dropped (they would come back into Falls Park). Not done: tier-1
  planting, out of scope.
- The limbed young trees are taller than the surveyed young size (see the table).

## Invented mechanics

None. Limbing up street trees over sidewalks is real City practice. The variants are visual only.
