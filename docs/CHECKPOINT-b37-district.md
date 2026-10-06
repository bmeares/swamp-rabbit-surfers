# b37 DISTRICT checkpoint: Build the District can no longer block, simpler demolition, better massing

Owner: DISTRICT (game/district/*, assets-src/district/*). Nothing committed. project.godot, export_presets.cfg and the launch caches untouched. No rebake needed.

## 1. Progression blocker: every building always has a home

Bennett: "I cannot find a place for Office 1 to fit ... Because I cannot fit the buildings, the game cannot progress."

- **Guarantee** (`district.gd`, "b37 placement rules"): a placement is only confirmed if every building still to place can still be placed.
  - `placement_problem_in(placed, id, u, v, rot)` is the pure rule (on the site, off park land, no overlap).
  - `plan_layout(placed, ids)` proves it. Cheap proof first: each remaining building on its own pad with nothing in the way (the pads are disjoint, inside the site and off the park land, checked in the test). Otherwise a bounded search: own pad, the other buildings' pads (footprint centred on that pad, four turns), then a 6 m grid. About 1 ms when easy, up to about 180 ms when it has to search (cached per layout).
  - The mode's `place()` refuses a blocking placement with "That would leave no room for the Office 1. Move it, or press G to snap to a pad that fits." The hover line shows a soft note when a spot covers another building's pad.
- **Snap targets**: "Snap to pad" (G / X / Snap) goes to the building's own pad first, then each press to the next free pad that fits (any pad). A snapped spot is held exactly (no 2 m grid drift). The magnet to the own pad is unchanged. Future pads show dimly, the stage's pads in gold.
- **Rearranging** (build stages): click / A / tap a placed building (when the ghost cannot be placed there) picks it up; also P, R3 or the Pick up button. It comes back as the ghost where it stood. Move, turn (R / Y / Rotate), place again. Buildings from earlier stages can be picked up too (`_owed()` re-opens them in the current stage). **Undo**: U, Ctrl+Z, Back (pad), Undo button (30 steps; also undoes placements). **Reset this stage**: Delete / Backspace, LT, button; asks twice. In the clear, garage and park stages it undoes that stage's work. **Auto-place remaining**: appears after 75 s in a build stage or 3 blocked tries (N, RT, button; asks twice). Uses the solver (never fails: if there is no layout everything goes back onto its pads), gives an honest fit medal. The stage no longer ends 4.4 s after the last placement: 5 s, cancelled by any pick-up or undo.
- **Old saves** (`repair_placements()`, run on first world refresh and on `start_build`): placements off the site or overlapping are picked up; if the rest can no longer fit, the blockers go back onto their own pads (a silver, "repaired" fit; stars recomputed); last resort all on their pads; an earlier build stage that is owed a building re-opens. Scoring is unchanged (gold 92% / silver 75% / bronze 40%, nothing fails).
- UI (`build_ui.gd`): the bar wraps (HFlowContainer) and has Pick up, Undo, Reset this stage, Auto-place remaining; hints for keyboard, pad and touch updated.

## 2. Site prep: wrecking ball, bulldozers, dump trucks

- 53 jobs became **24 big ones** (headless count 24): light-pole **stands** (about 70 m cells, 19 poles in a few stands), the 2 pay kiosks and the 3 old low buildings (wrecking ball), and the 29 asphalt patches grouped into **zones** (bulldozer pushes the zone into a pile). The drainage order is kept between zones (strictly ordered by ground height, so the lowest zone left is always free; a waiting zone says why).
- One tap or one held sweep per job; saved at once; the stage ends when every machine has finished (`_anim_jobs`). No bins, no sorting, **no towing**.
- Machines (`district_kit.gd`: `wrecker`, `bulldozer`, `dump_truck`, `rubble`, 1.6x toy scale): the crawler crane drives in, pulls back and swings the ball (two hits on a building), poles topple away from the ball, kiosks fly, buildings collapse leaving rubble; the bulldozer tears each patch up and pushes broken asphalt into a growing pile; a dump truck drives in through the site edge, loads the debris and leaves. Dust puffs everywhere. No tower cranes over the demolition.
- **Audio** through AUDIO's API, called defensively (`Audio.sfx`, `sfx_loop`, `sfx_stop`): demo_wrecking_ball, demo_bulldozer_push, demo_debris_crash, demo_dump_truck_dump and loops demo_bulldozer_loop / demo_dump_truck_loop (also the crane engine). Falls back to existing events (thunder_distant / step_gravel) if the API is absent.
- Camera: default yaw now from the Camperdown (park) side, and it tips more top-down when zoomed in, so tall buildings do not block the work.

## 3. Massing (district.json)

| building | before | now |
|---|---|---|
| Conference center (Grand Ballroom) | glass bands to 16 m, core 22 | bands to 18.2 m, core 21, bigger terraces (grow 3.0 / 3.4 / 2.6), lighter glass, warm timber slab tops and cedar soffits (thicker slabs), about 4 storeys |
| Junior Ballroom | 16 m | 17 m, 3.4 storeys |
| Hotel Annex | 44 m | 33 m (10 storeys) |
| Office 1 | 52 m | 40 m (10 storeys) |
| Office 2 | 36 m | 32 m (8 storeys) |
| Multifamily | 24 m | 19.2 m (6 storeys) |

The test checks conference 3 to 4.5 storeys, offices 8 to 12, homes 5 to 7.

## 4. Verification

- `game/district/tests/check_b36_district.gd`: **130 passed, 0 failed** (Linux headless, about 6 min). New: zones and pole stands, machines build, 24 jobs, a wrecking-ball tap takes a whole stand, massing storeys, the guarantee (pads disjoint), **14 random placement orders** (each placement only taken if everything left still fits; 64 refused as blocking, 78 took the solver's spot, 0 stuck; 7 s), the mode's own `place()` and snap in 6 random orders (285 refused tries, 0 stuck), repair of overlapping and of a boxed-in save (Junior Ballroom across Office 1's pad), pick up / undo / click-to-pick-up / two-press reset / auto-place. A random search found no truly boxed-in layout for Office 1 (the solver is generous); the deterministic boxed-in save covers repair.
- The Steve check was changed: the crew scene now uses AUDIO's music arbiter (STORY's change), so it checks the arbiter stack or `_amb`.
- `tools/check_b35_story.gd`: **84 passed, 0 failed**. `parse_probe.tscn`: all scripts compile.

## 5. Stills (Mac, `build/b37-district/`, 1600x900 High; script `game/district/tests/render_b37.gd`)

b37_00 clear start, b37_01 / 01b wrecking ball, b37_02 / 02b bulldozer and pile, b37_03 dump truck, b37_04 busy site, b37_05 pick up to rearrange, b37_06 auto-place offered, b37_10 built by day, b37_11 conference center from the park, b37_12 open park, 13b park expansion (re-aimed high over Camperdown), 14 and 14b sky bridge (from the south-east and from Falls St side), b37_15 built night, b37_16 conference center night, 20_knox_meeting_wide (re-aimed: 55 m up along the lawn corridor from the west; the other three sides look onto roofs), 20_knox_area_ordinary.

## 6. Open issues and requests

- **STORY / main**: the Knox "Break ground" step text still says "sort the light poles and pay kiosks into the salvage bins" (game/data/content/quests.json line about 2022, data/activities/quests.json, and Knox's cutscene line "The poles and kiosks get sorted for reuse"). Suggested replacement is already in `assets-src/district/patch_knox_b36.py` (idempotent, both copies): "Bring in the wrecking ball for the old kiosks, light-pole stands and low buildings, and the bulldozers to push the asphalt into piles from the low end, so rain keeps draining toward the Reedy (a zone goes once the zone below it is done); dump trucks haul it all away." Not run by me (not my files).
- **WORLD**: big autumn street trees round the lot hide the machines in the isometric view (see b37_01, b37_03). Hiding or thinning World trees inside the lot ring while the mode is open would make the demolition read clearly.
- The conference center is still pale: the renders' strong cedar sweeps are only partly there (timber slab tops and soffits). More could be done with a curved timber roof mesh.
- Kid stand-ins planting trees and the MSDF tag font: still not done.
- Mac note: the Mac disk is nearly full (7 GB free); my stills use `~/projects/srs-b36-district` (rsynced) and `~/srs-b37-district.sh`.
