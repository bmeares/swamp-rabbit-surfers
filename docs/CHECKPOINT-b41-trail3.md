# b41 TRAIL3 checkpoint (2026-10-08)

Three leftover SRT / landmark issues from b40 TRAIL2 (Paperclip hairpins, junction cross-slopes, Hampton's water tower). These go into 2.20.1. Nothing is committed.

## 1. Paperclip: a built ramp (`game/world/paperclip.gd`, new)
- **Reference.**
  - DJI `Swamp Rabbit Trail/paperclip.MP4` (sheet `.claude/mailbox/game-v3-build/evidence/refs-video/sheets/dji/9d680166d1.jpg`): three legs and two hairpins, asphalt with a yellow centre line, planted banks between the legs, wooden fences, tall concrete retaining walls.
  - SC RFA aerial in the TM frame: `/mnt/data_pool/srs-scratch/b41/trail3/pc_aerial.jpg`. The DEM is from construction time and mixes the legs.
- **The legs.** OSM line 34 puts the legs 4.75-11 m apart; leg A (north) is the lowest and leg C (by Traxler St) the highest.
- **Profile.** One constant 5.65 % grade from Richland Way's crossing to the plateau at (1702, -634.8): 267 m long, 15.1 m of climb, at most 8 % (ADA-like).
  - The top end's height is the 7-sample running mean that `_srt_level_across` uses, so the levelled trail beyond meets the deck.
  - The deck starts 4 m past the street.
- **The structure.**
  - A 4.6 m concrete deck under the normal SRT ribbon (the ribbon drapes on it; shoulders are skipped over it).
  - Solid sides down into the ground: these read as retaining walls between the legs.
  - Wooden two-rail fences (205 posts, 3 runs) on every edge with more than 0.5 m of drop beside it.
  - One `ConcavePolygonShape3D` (both faces, 5536 faces) holds the deck top at the bed, the walls and the fence planes. The 0.2 m ribbon lift stays visual, as on the terrain, so the deck ends are flush.
- **Terrain.** Before Terrain3D loads, every raster pixel whose 4 m cells reach the deck is lowered to the bed less 0.45 m, eased to the bed at both ends. That is 163 px, at most 11.7 m (the hairpin-1 pocket). Between the legs this leaves a planted bank rising to the higher leg's wall.
- **Hooks in `world_builder.gd`** (small, additive):
  - `PAPERCLIP` const and `paperclip` var (in BC_SKIP); `paperclip.gd` added to CACHE_DATA.
  - `_paperclip_prepare()`, called before `_srt_level_across`.
  - `_surface_y_ungraded`: returns the deck's bed.
  - `_srt_level_across`: leaves the deck's samples and its cut pixels alone.
  - `_ribbon_emit`: no shoulder ribbons over the deck.
  - `lm_keep`: keep rings over the deck.
  - `paperclip.build()`: called after `_landmarks()`.
- **Probe** (`tools/probe_b41_trail3.gd`, every 4 m):
  - The collider straight down is the deck at the bed (within 0.01 m).
  - `ground_y(under)` is the bed + 0.2.
  - The terrain is under the deck, and nothing blocks a rider.
  - The only flag is the first sample, which sits on the street patch beyond the deck's end.
- **`--ride`:** the real player body ran the whole ramp with forward held, on bike, skates and on foot, with no snag. The worst body-to-bed difference was 0.08 m, and the worst one-frame jump against the bed was 0.075 m (bike, hairpin 1).
- **Boot cost:** prepare 53 ms (desktop).
- **Rollback:** delete the `_paperclip_prepare()` call (`paperclip` stays null; every hook is null-guarded).

## 2. Cross-slopes (`tools/osm/path_grade.py`, `game/data/path_grade.json` regenerated with `--write`)
- **Causes found** (offline audit on the path_grade raster; 705 of 732 in-game hits reproduced offline):
  - **4 m cells.** The flat corridor was 5 m wide, but a point on the ribbon's edge (2 m out) interpolates a cell whose far corner can be 7.66 m out, so the bank leaned into the ribbon. `TRAIL_FLAT` is now 7.7 m. It stays at 5 m within 14 m of a river centre line (`TRAIL_FLAT_RIVER`): 7.7 m there filled about 96 more water-edge pixels over the water ribbon.
  - **Junctions and parallel strands.** Each line was graded on its own, so where two lines (or two strands of one line, like Cancer Survivors Park's loop) come within 15 m, the pixel between them took the nearer bed, leaving a step. The new `couple_beds()` holds every close pair within 3 % × (distance - 4 m), then restores each line's grade limit and pins, over 60 rounds.
    - Junction line ends are unpinned for this.
    - Forced stretches (decks, trusses, Falls, tunnel, terrain.gd zones, Paperclip) take no part, nor do pairs across a river channel or across a real terrace (natural ground 1 m + 10 % of the distance apart, beyond 8 m).
    - No bed moves more than 1.5 m.
  - **The Springer tunnel connector (line 79)** was never graded (`world.connectors`). It is graded now; the tunnel frame stays forced.
  - **Road humps** (a street on a fill over the trail: East Faris Rd, Cleveland St) were left exactly as the DEM had them. They are now levelled across, with the natural profile kept along.
- **Runtime (`world_builder._srt_level_across`):** `SRT_LEVEL_FLAT` 4.5 → 7.7 and the feather 8.5 → 11 m, for the same 4 m-cell reason. It now takes 90 ms (was 60-75; desktop): 2336 px, 906 samples.
- **Audit change (`tools/check_b40_srt_bridges.gd`):** the cross-slope is now measured on the trail's own surface (`surface_y(p, true)`: the raster, or the Paperclip deck / a Falls district bench that carries it), not the raster alone. There is also a new `--dump=/abs/file.json` option that lists every slope sample.
- **path_grade cost:** 65115 edits (was 54257). Pixels changed more than 4 m: 202 (was 56). These are mostly where the 7.7 m flat benches the trail into a steep side slope (Cancer Survivors Park's west bank, 7 m at (220, 488)).

## 3. Hampton Station water tower
- **Real spot:** OSM `man_made=water_tower` way 571308723 at (-1257.4, -2280.5) in the game's TM frame. Its four feet on the SC aerial agree within 0.6 m (`/mnt/data_pool/srs-scratch/b41/trail3/tower_aerial.jpg`). TRAIL2's (-1247, -2273) had been read in the crop tool's equirectangular frame.
- **Placement.** `HAMPTON_TOWER_REAL = (-1257.6, -2280.6)`. `_hampton_tower()` moves the glb's `water_tower` node and its four `-colonly` feet so the anchor stands there, on the lowest ground under the feet. It does this for LOD0 (`_dress`) and LOD1 (`_lm_lod1`); the first still showed LOD1's tower still at the old spot, which is now fixed and confirmed by the probe.
- `_drop_nodes` now leaves the tower out only if a foot would come within 3.2 m of a trail centre line. The nearest foot is 4.4 m from one.
- A 7.5 m tree / prop keep ring stands round the tower.

## Verification
- A headless load after each change: no script errors.
  - My own `paperclip.gd:332` typing error broke everyone's boots for about 10 minutes. It is fixed; main was told.
- `check_b40_srt_bridges`, full: **PASS**. 19935 samples; overhead 0, block 0, snap 0, buried 0.

  | Cross-slope samples > 4 % | Total | graded | paperclip | terrain_gd |
  |---|---|---|---|---|
  | Before (HEAD, 09:05) | 803 | 674 | 98 | 31 |
  | Paperclip only | 732 | 674 | 27 | 31 |
  | Final | **304** | 244 | 26 | 34 |

  - The paperclip zone's remaining 26 are outside the deck (Lakehurst St / Ebaugh approaches).
  - Brief targets:

    | Line | Before | After |
    |---|---|---|
    | 2 | 35 samples, max 40 % | 2, max 6 % |
    | 78 | 56, max 41 % | 2, max 4 % |
    | 58 | 62, max 33 % | 31, max 14 % |
    | 47 / 54 (Cancer Survivors Park) | 38, max 51 % | 29, max 18 % |
    | 38 | 72, max 39 % | 38, max 35 % |

  - Logs: `build/checks/check_b40_srt_bridges-20261008-090553.log` (before) and `-104552.log` (final). Dumps: `/mnt/data_pool/srs-scratch/b41/trail3/slopes_{pc,v6}.json`.
- `check_b40_srt_stream`: PASS. `check_b38_bridges`: PASS. `check_b40_srt_buildings`: PASS.
- `run_smoke.sh --only=stream,boot` (fresh XDG): PASS. Boot 78.4 s; stream 4728 m in 30 s at 47.8 fps headless.

## Stills (Mac M1, Metal, High, 15:00; swap 231 MB of 1 GB; lock held 09:46-09:58)
- Location: `build/b41/trail3/pair_<name>.jpg` (left = before = the `srs-b40-trail2` Mac copy, i.e. 2.20.0; right = after), plus `before_*` / `after_*`. Tool: `tools/render_b41_trail3.gd`.
- `pc_top`, `pc_leg_a`, `pc_leg_b`, `pc_hairpin_e`, `pc_hairpin_w`, `pc_leg_c`, `pc_top_end`: the deck, fences, retaining walls and the banks between the legs. `pc_drone_*` are mostly crowns.
- `tower_drone`, `tower_spur`, `tower_lot`: the tower beside the spur. `after_tower_drone` still shows LOD1's old tower in the distance; that is fixed since but not reshot.
- The "after" Mac copy (`~/projects/srs-b41-trail3`) also carries TREES2's in-progress canopy work. Delete both Mac copies when b41 closes.
- **Art approval needed:** the Paperclip structure (concrete deck and walls, wooden fences) and the tower. There is no flag; rollbacks are above and below.

## Rebake needed
`game/world/world_builder.gd`, `game/world/paperclip.gd` (new, in CACHE_DATA) and `game/data/path_grade.json` are cache inputs. Main coordinates one rebake after TRAIL3 and TREES2.

## Files
- **New:**
  - `game/world/paperclip.gd`.
  - Tools: `tools/probe_b41_trail3.gd` (`--every`, `--ride`, `--tower`, `--grid=x,z;..`) and `tools/render_b41_trail3.gd`.
  - Scratch tools in `/mnt/data_pool/srs-scratch/b41/trail3/tools/`:
    - `aerial.py`: TM-frame aerial crops;
    - `run_pg.py` / `diag_pg.py`: path_grade to a scratch file;
    - `count.py`, `evalpg.py`, `classify.py`: the offline cross-slope audits.
- **Changed:**
  - `game/world/world_builder.gd`: the hooks above; `HAMPTON_TOWER_*`, `_drop_nodes`, `_hampton_tower`, `_hampton_delta`; the `_lm_lod1` call; the `SRT_LEVEL_*` constants.
  - `tools/osm/path_grade.py`, `game/data/path_grade.json`, `tools/check_b40_srt_bridges.gd`.
- **Not touched:** terrain.gd (HITCH2's slot section and `_is_on()` intact), landmarks.json (the tower is moved in code), and the tree / nature functions.
- **Rollback for path_grade:** restore `/mnt/data_pool/srs-scratch/b41/trail3/path_grade.before.json` (and `git diff` on path_grade.py).

## Open issues (the 304 remaining samples > 4 %)
- **Line 38 at East Faris Rd (1840-1845, 1646-1648), 35 %.** A creek crossing beside the road's embankment. The 5 m river flat plus the never-edited channel core leaves the fill's flank inside the ribbon's cells. A real culvert / underpass would be the fix.
- **Cancer Survivors Park, lines 47 / 54 / 53 (up to 18 %).** The river trail and the plaza loop run 5-7 m apart, 1.5 m apart in height: a real terrace with walls. It needs an authored structure, as the Paperclip got.
- **Road crossings (~67 samples).** The trail across a street takes the street's own grade (up to ~25 % at Cleveland Park / Faris Rd fills): the allowed road-ramp case.
- **Others:**
  - the trusses' approaches near creeks (5 m flat);
  - line 31 / 30 junction at Cleveland Park (1121-1131, 133-160), up to 43-52 %: river-adjacent;
  - line 29 (1071, 200), 50 %: river-adjacent;
  - terrain.gd zones (34);
  - Falls Park south (line 28 at (-51, 160), which HERO's runtime grade handles).
- **Boot cost:** the wider levelling (+15-30 ms) and the Paperclip (53 ms) add about 70-80 ms on desktop. Not measured on the Deck (DECK owns it).

## Invented mechanics
None. The Paperclip deck, fences and walls are built from the DJI reference. The Paperclip's single constant grade is an inference: the DEM predates the ramp.
