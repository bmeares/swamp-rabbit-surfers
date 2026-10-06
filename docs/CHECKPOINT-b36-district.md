# b36 DISTRICT checkpoint (PAUSED 2026-10-05 ~17:50 for the session limit; resume wave): the Falls Park Conference District, Knox's final chapter, and content

Owner: the DISTRICT agent (resume wave: also all of game/content/*, game/data/content/*.json, data/activities/*,
data/npc/*, data/events/events.json except the concert files). Nothing is committed. project.godot, export_presets.cfg
and the launch caches were not touched. No check_all run, no osm step, no game/data/*.json regenerated.

## What Bennett asked for

Knox White's final chapter becomes the build of the real Falls Park Conference District: the six-acre surface lot
behind the Grand Bohemian, bounded by Falls, Vivian and Calvin streets and E Camperdown Way. The lot goes, the cars go
underground, and the land goes to a conference center, a hotel, offices, homes and an expansion of Falls Park.
Quotes, verbatim, said by those characters:
- Knox White: "This redevelopment will emphasize thoughtful design that complements downtown's beloved riverfront
  environment, enhancing the pedestrian experience along the Reedy River and integrating seamlessly into the
  surrounding conference district." (ribbon-cutting post scene, the finale's district shot, the legacy tour, the
  build mode's summary card)
- Shannon Lavrine: "Activating this underutilized land near Falls Park, while strengthening downtown connectivity
  supports long-term economic vitality." (the site plan review scene)

## Sources and the layout

- **Official site plan** (Bennett, PPM-map.jpg, "Falls Park Conference Center, PR301 Site Plan", City of Greenville /
  The Furman Co. / McMillan Pazdan Smith). It has priority over everything else. Its frame is the game's site frame,
  with Falls St vertical on the left: plan pixel -> site metres is `u = (x - 110) * 0.2425, v = (y - 290) * 0.2425` on a
  2x crop. That is checked against Vivian St (v = -48) and E Camperdown Way (v ~ 147), which land exactly.
  - Footprints: Multifamily (1) across the north edge with two courtyards; Junior Ballroom (2) on Falls St; Grand
    Ballroom (3) at the centre; the curved glass pre-function podium around them with the Tenant (6) and the curved
    stair at its south tip; the angled Hotel Annex (4); the Sky Bridge (5) south-west over Falls St; Office 1 (8);
    Office 2 (9); Parking Garage Access (10, 1,250 spaces); the Open Park (7) along Camperdown.
  - **The plan has no separate hotel tower.** The luxury hotel is the Hotel Annex, joined by the sky bridge to the
    existing building across Falls St. In the game that building is the OSM footprint at world (116, 44): the
    **Bowater Building**, next to the Bowater Parking Garage. It is not the Grand Bohemian. Auro Hotels is
    redeveloping the Bowater Building into the luxury hotel (WSPA). The bridge lands on its north-east face.
  - The plan absorbs Webster St between Falls and Calvin, and Calvin's stub south of Webster. FIXES's "roads" part
    hides both once the conference stage begins.
  - The game's block is about 20 m narrower than the plan at the east end. Office 1 and Office 2 are a little
    narrower, and Office 2 stops at Calvin St. Everything else is at plan scale.
- **Concept drawings 1-3** (FPCC renders): curved glass bands, cedar-tone soffits, cantilevered terraces with glass
  rails, limestone piers, a glass sky bridge, brick-paver plazas, black lamp posts, a curved monumental stair,
  boulders and cafe tables on the park side. All of these are in the kit, cheaply.
- **Drone photo** (FPCD 3): the lot full of cars, with landscaped islands, light poles and kiosks. The before-state
  islands, kiosks and density follow it.
- Web: the City of Greenville project page (the programme); WSPA 7News (the block by Falls, Calvin and Vivian, six
  acres, about 250 homes by Hines, United Community in the office, Auro's hotel); FOX Carolina 2026-09-23 (Falls St
  and E Camperdown Way, the skybridge, 1,200+ spaces, public green space). All are listed in `game/district/district.json`
  "sources".
- **Heights are not on the plan.** They are guesses, all in district.json: podium 16 m, Grand Ballroom 22 m, Hotel
  Annex 44 m, Office 1 52 m, Office 2 36 m, Multifamily 24 m.

## Files (all new unless noted)

- `assets-src/district/fit_site.py` writes `game/district/district_site.json`. Its inputs are the block's street centre
  lines from world.json, inset 6 m. The parcel comes out at **5.92 acres** (the block, centre line to centre line, is
  6.88). It also lists the five surface lots inside (15,924 m2), the three old low OSM buildings, the 19 lot lamps
  and Webster's line.
- `game/district/district.json`: the massing and the mode, all data-driven and hand-editable.
  - Buildings: parts in absolute site-frame coordinates, a pad and a stage each.
  - Garage: bays, links and the ramp.
  - Park: lawns, plaza, pavilion, boulders, trees, paths with steep decoys, max grade and the overlook.
  - The before state: kiosks, sign, exits and islands.
  - Stages, the meter and medals, the quotes and the shots.
- `game/district/district.gd` is the node "District" (groups "district", "collection_provider"). It holds the site,
  the save (`save.district`), the world state, the API, the sign prompt and Use, the legacy handling and
  collection_sections.
- `game/district/district_view.gd` draws the three presentations (before / site / built), with colliders.
- `game/district/district_kit.gd` holds the meshes: parts-driven buildings, poles, kiosks, the Future home sign, the
  "Lot closed for construction" barricade sign, the salvage bins, cranes, the excavator, hoarding, dust, trees
  (seasonal leaf tint), benches, lamps, the overlook, the ramp and the sky bridge. (No cars or tow truck any more.)
- `game/district/district_facade.gdshader`: the window grid plus night windows (the shared night_windows.gdshaderinc,
  stable per cell, staggered dusk switch-on). `district_glow.gdshader`: lamp heads, soffit downlights, the crown and
  the cafe, lit by the global `night`.
- `game/district/build_mode.gd` and `build_ui.gd`: Build the District.
- `game/district/tests/check_b36_district.gd` (headless checks, plus `--render` stills), `render_b36_extra.gd` (Mac
  stills: Knox's meeting with zone counts, name tags against the sky, Ice on Main), `check_npc_dry.gd` (no resident
  spawns in water at 7/10/18/19 h) and `parse_probe.tscn` (a compile probe with autoloads: the district scripts and
  content.gd, road_guidance.gd, actions.gd, world_missions.gd, lifestyle.gd).
- `assets-src/district/patch_knox_b36.py`: idempotent, text-level Knox content edits, applied to both copies.
- **Shared, small edits:**
  - `game/main.gd`: three additive lines (add the District node; Use and prompt at the sign).
  - SOCIAL files, after docs/CHECKPOINT-b36-social.md: `content/content.gd`, `content/world_missions.gd`,
    `content/mission_briefing.gd` and `ui/journal.gd`; game/data/content quests, cutscenes, npcs, dialogue and
    story_places (with their data/ sources).
  - `tools/check_b35_story.gd`, updated to the new Knox and gating (the coordinator asked for this).

## The world

- **Before** (save has no district progress): the real lot as it is today. The World's own parked cars, lamps and
  buildings stay. District adds the two pay kiosks, the landscaped islands (kept clear of every parked car) and the
  sign at Falls St and E Camperdown Way, on the sidewalk just outside the parcel: "Future home of the / Falls Park
  Conference District" (the back reads "City of Greenville").
- **Site** (Knox's Break ground step is current, the mode was opened once, or any job is done): **the lot is
  already closed and empty** (Bennett: "I do not want the player to be towing cars"). FIXES's API hides the World's
  cars (`set_district_cleared(ring, true, ["cars"])`), lamps and buildings in the ring. District draws what is left of
  the lot (the light poles, kiosks, old buildings, landscaped islands and asphalt patches with stall stripes), the
  green-and-cream hoarding round the two blocks, a **"Lot closed for construction / Please park in the nearby city
  garages"** barricade sign beside the Future home sign, two salvage bins during the clear-out, then torn-up dirt
  with soil mounds, tyre tracks, stacked formwork and a site office, the garage bays and ramp, everything built so
  far and two tower cranes, with colliders. Webster and Calvin close once the conference stage begins. The groundbreaking
  scene therefore plays in front of the closed, empty lot.
- **Built** (`save.district.built`, permanent): the six buildings, the sky bridge to the Bowater Building, the garage
  ramp ("P 1,250 spaces"), the brick plaza, three lawns (deeper green with mowing stripes, shrub borders and flower
  beds), the 18 planted trees plus shade trees through the lawns on a jittered 15 m grid (all merged), the paths, park lamps and
  benches, the pavilion, boulders, cafe tables, the Reedy River overlook and a "Falls Park Conference District" plaque
  where the sign stood. Trimesh colliders cover the buildings (walls, terraces, stair); there are box colliders for
  the bridge, overlook and pavilion. Lit windows, soffits, the cafe, the Annex crown and the lamps show at night.

FIXES API used: `World.set_district_cleared(ring, cleared, [part])` for "cars", "lamps", "buildings" and "roads", per
part; `district_cars_in(ring)` (only to keep the islands clear of the World's parked cars); `district_hidden(part, xz)`
(the checks use it).

## Build the District (the mode)

- **Camera and controls:** an isometric camera with pan, turn and zoom, a ground cursor and bobbing job markers. The
  panel follows HOME's placement conventions: it is `lifestyle.panel`, and `manages_pad_focus`. While it is open the
  mode is in groups "shoulder_capture" and "map_blockers" (STAGE's request).
  - Keyboard and mouse: the mouse aims; click works (hold and sweep); WASD or the arrows pan; Q and E turn; the wheel
    or Z and X zoom; R rotates; Tab and Shift+Tab step through jobs and buildings; G shows the pad; H shows the brief;
    Esc leaves.
  - Pad and Deck: the left stick aims; A works (hold and sweep); the right stick turns and zooms; Y rotates; X shows
    the pad (or the next job); LB and RB step through jobs; Start shows the brief; B leaves.
  - Touch: tap a job; drag to pan; pinch to zoom; tap a spot, then tap it again, to place. The bar has ◀ ▶, Rotate,
    Snap to pad, Work / Place, Brief and Leave (saved).
- **Stages in the plan order:** clear -> garage -> conference (Grand and Junior Ballroom) -> Hotel Annex and sky
  bridge -> offices -> multifamily -> Open Park -> the reveal (camera sweep, fireworks, a summary card with Knox's
  quote).
- **The meter, "Land put to work":** surface parking spaces (about 500, falling as the asphalt comes up), cars
  underground (up to 1,250), people a day (a game estimate, lower for buildings off the plan), park added (1.1 of
  1.1 acres) and planner's stars.
- **Every action is saved at once.** Leaving at any point resumes there. Nothing can fail, and the clock only grades
  a medal.

### Difficulty (Knox stays the hardest mission, fairly)

| stage | the challenge | fairness |
|---|---|---|
| Clear | **Drainage order and salvage sorting** (no towing). The lot is already closed and empty. The 29 asphalt patches come up from the low end: each drains to its lowest lower neighbour (8-way, same side of Webster St, from the terrain), and that one comes up first. 4 low ends are free at the start. The 19 light poles go to the **City lamp yard** bin, the 2 pay kiosks to **Recycling**; Rotate (R / Y / the Bin button) picks the bin, and a wrong bin only says "That one goes to the city lamp yard, to be used again. R switches bins." The 3 old low buildings come down. 53 jobs. **A gentle clock**: gold under 2:30, silver under 4:00. | Heights are strictly ordered (ties by id), so the lowest patch left is always free: no deadlock. A waiting patch says "Work uphill: the patch below this one comes up first…". Wrong bins and early patches cost nothing. Hold and sweep; Tab or RB jumps to the next free job; markers wear their bin's colour. |
| Garage | **Connect to the street.** A bay can be dug only once it reaches the ramp on Calvin St or a bay already dug (links in district.json). | The blocked bays say "Dig from the ramp on Calvin St". |
| Buildings | **Fit and orientation against the site plan.** Each building arrives turned 90 degrees. Its medal comes from the footprint overlap with the planners' pad (intersection / union): gold 92%, silver 75%, bronze 40%, giving 3 / 2 / 1 stars. A magnet settles it exactly when it's within 1.6 m and turned right. A worse fit serves up to 35% fewer people. | Anywhere clear on the site still works. "Snap to pad" shows the pad, and if the pad is taken it jumps to the nearest clear spot (find_spot relaxes park land if it must, so there is always somewhere). |
| Park | **Paths that connect the Reedy to Falls St, with a grade check.** Two paths leave the park, one to Falls St and one down to the Reedy River overlook. At two steps a steep "shortcut" is offered (straight down the bank to the water; up the Bowater bank). It is refused with its real terrain grade, measured from the ground every 2 m against 1:12 (8.3%, the ADA ramp limit). The overlook waits for the Reedy path. | Refusals cost nothing, and the planned leg is always gentle. A dashed red or green line shows the leg. |
| Medal | **District medal.** Gold needs 16+ of 18 stars, the clear-out at silver pace or better, and 4,600+ people a day. Silver needs 11+ stars. Otherwise bronze. Rabbit Bucks pay once per medal level: 200 / 350 / 600. | Replay any time from the plaque ("rebuild for fun") to improve it. |

- The ride (step 0) is the b35 timed crew ride, unchanged in timing. Its brief now says that shortcuts and midair hops
  shave seconds off for Silver and Gold, so earlier skills matter. FIXES is playtesting the ride only.

## Knox's chapter (q_knox_district, six steps)

| # | step | crew | what |
|---|---|---|---|
| 0 | Round up the crew | all | the b35 timed ride, notes updated (groundbreaking; Tina's kids) |
| 1 | Break ground on the Conference District | **Steve** plays a quiet background song (greenville.mp3 at -16 dB, ambience only; nobody performs) while Knox explains the job | clear + garage |
| 2 | Raise the conference center and Hotel Annex | **Shannon** delivers her quote at the site plan review | conference + hotel |
| 3 | Raise the offices and homes | **Mike** feeds the workers | offices + homes |
| 4 | Grow the Open Park | **Tina**'s daycare kids plant the first trees | park |
| 5 | Talk to Knox | **Mary** leads the ribbon-cutting parade; Knox's quote; the last ear | card -> post scene -> finale |

- **How a step runs:** each district step is a `service` step with `activity: "district"`. world_missions.gd
  `district_use` plays the step's scene once, then calls `District.start_build({from_stage, until_stage, on_stage})`.
  The step advances when its last stage is done. A save already past those stages (or built) advances at once.
- **Removed:** the delivery, the Riverfront Commons build, the bunting climb, and the opening-night concert (Bennett:
  Steve performs only in his own chapter). The last opening-night line (lifestyle.gd finish_story_concert, unreachable)
  is gone too, and the free-play trick jam is renamed "Conference District trick jam" (was Riverfront Commons). Steve's lines no longer promise a song. The quest description and Knox's
  pitch (npcs.json and dialogue.json) are rewritten.
- **Break ground text** (both quests.json copies, both cutscenes.json copies, `patch_knox_b36.py`): the step brief is
  "The lot is already closed and empty: drivers use the nearby garages now. Tear up the asphalt from the low end, so
  rain keeps draining toward the Reedy…, sort the light poles and pay kiosks into the salvage bins for reuse…", and
  Knox says "The lot's closed now, and the drivers use the garages nearby. So first the asphalt comes up, from the low
  end, so the rain keeps draining toward the Reedy. The poles and kiosks get sorted for reuse, and the old low
  buildings come down." No tow text remains anywhere.
- **The scenes:** pre "The final chapter" (June removed; her clipboard line goes to Shannon as "the very last line on
  the city's list"). "district:groundbreaking", "district:plan_review", "district:workers_lunch" and
  "district:tree_planting". Post "The ribbon-cutting" (June removed). In the finale, two new shots, "district" and
  "district_park", come after the splash pad, the second with Knox's quote.
- **Old saves** (content._repair_quests, v36):
  - b35 step 0 stays at 0.
  - Steps 1-3 go to 1, the groundbreaking.
  - Step 4 (opening night) and step 5 go to 5, talk to Knox. The district is then built on the planners' pads
    (`save.district_autobuild`), so the finale shows it.
  - A 2.14 save that already finished Knox, with no district key: the district is built, and Knox's gentle tour
    "district:one_more" ("Knox has one more thing to show you…", three shots including his quote) plays once in free
    roam. A replayable build waits at the plaque.

## Gating change (Bennett, via the coordinator)

- Community missions (gigs and World Missions) open after the first story mission (q_mike_pizza). They can be
  started whenever no story chapter is active (`content.gigs_open()`, `story_mission_active()`, `gig_locked()`,
  `gig_lock_reason()`).
- While a chapter runs, the giver's line says "Come back when you're free…". Before Mike's shift it says "Do a pizza
  shift for Main St Mike first…". The locked reason, the World Missions board ("Between chapters" / "After Mike's
  first shift") and the journal's gig section wording all match.
- The story stays first: next_mission() and the mission card still walk the chain. next_gig() still only fills the
  card after the story. Old saves keep every started or finished gig.

## Resume wave changes (2026-10-05)

1. **No towing** (Bennett). Everything tow-related is gone: `district.gd` cars/jobs/_gen_stalls/tow_blocker/_nearest_exit
   and `cars_parked`; `build_mode.gd` _do_tow/_nearest_out and the "tow" kind; `district_view.gd` replica cars;
   `district_kit.gd` tow_truck/car (and its traffic.gd preload); `district.json` exits/car_fill. The new clear stage is
   described in the difficulty table. `district.json` before: `closed_sign`, `closed_note`, `drainage`, `salvage.bins`.
2. **Knox's meeting keeps clear.** `district.gd meeting_tick` calls `/root/Crowd.set_exclusion_zone` for
   "knox_meeting" (55 m round Knox: the walk-up within 90 m while his pre scene or last talk is due, the pre and post
   scenes, the victory card) and "district_scene" (45 m round the sign during the crew scenes), and lifts them after.
   Residents inside are hidden (the crew stays). Mac counts (`render_b36_extra.gd`, High): walkers/cyclists 0, cars 0,
   residents 0 in the zone at the walk-up, through four pre-scene lines and a wide shot.
3. **Content hooks** (B36-PENDING-HOOKS.md):
   - Name-tag blur: `content.gd style_tag` sets `alpha_cut = ALPHA_CUT_OPAQUE_PREPASS` and linear filtering;
     `tag_backing.gdshader` is `depth_draw_always` with `if (ALPHA < 0.02) discard;`. (MSDF not done: optional.)
   - Ice on Main: moved from the Peace Center plaza (peace_center +45 m) to the Village Green beside City Hall at
     Main@Broad, 206 S Main St (Post and Courier; GVL Today): offset [157.8, -26.1] = world (104.9, -256.3), the NE
     corner of Main & Broad, 10 m clear of every street centre line (the SEASONS point (64.9, -236.3) is the middle
     of the intersection). Both events.json copies.
   - Cleveland Park footbridge: Nan Whitaker's `friends.json` shortcut id `bridge_cleveland_park` matches
     `explore/shortcuts.json`; friends.gd opens it through the "shortcuts" group (and syncs old saves).
   - No Knox concert step: steps are 0 timed ride, 1-4 district, 5 talk. The TD Stage mention left is the crew-ride
     checkpoint "Tell Steve at the TD Stage". STAGE's lifestyle.gd:780 line removed.
   - "Use your home kitchen" (`actions.gd`): accepts HOME's cottage (`kind == "b36_home"`) as well as "home".
   - Steve's npcs.json (home and schedule `story:festival_stage`, the TD Stage lawn per STAGE) survived WARDROBE's
     rewrite; `data/npc/npcs.json` and `game/data/content/npcs.json` are byte-identical.
   - Rosa in the river: residents whose schedule spot is wet (Rosa at `falls_park`, 17-20 h) now snap to dry ground
     at spawn (`content.gd _dry_spot`: World.safe_spawn, then rings to 40 m with _dry's 0.2 m wading limit).
     `check_npc_dry.gd`: 0 wet of 143 residents at 7, 10, 18 and 19 h. (SOCIAL's still also teleported the rider
     onto Rosa, which is why both stood in the water.)
4. **Road guidance** (`content/road_guidance.gd`, STAGE's report via main): the final approach latches. Off-graph goals
   (the TD Stage lawn is 48 m from SRT node 46778) no longer flip the aim between the goal and the route. Latches at
   the route end or on the last leg once nearer the goal than the route end; skips the off-route re-solve while
   latched; unlatches past 60 m and farther than at latch. Probe: every story place from 4 starts converges with no
   unlatch; check_b33_guide OK, check_b23_routes exit 0. Main was told (for FIXES's playtest_b36_knox).
5. **Gating checks:** `tools/check_b27_story_guidance.gd` now checks the b36 rule (open after q_mike_pizza whenever no
   chapter is active; locked during a chapter and before Mike's shift, with the right reasons). `tools/check_b30_games.gd`:
   the Knox commons-build round is replaced by "Knox's steps 1-4 are Build the District stages", and the activity
   count is three hops, two jams, one build.
6. **Polish from the Mac stills:** the closed sign text (one line each, deeper orange); the summary card (its wrapped
   labels had no width, so the card grew past the screen and showed blank); site dirt draped finer and higher (grass
   poked through) plus site dressing; the park planting and lawn colour; fixed still cameras for the overlook and sky
   bridge, plus a Falls Park expansion still; build-mode salvage tweens bound to their nodes (leaving mid-animation
   logged "queue_free on null"); `district_kit.cap` writes no UVs into the detail meshes (576 "ARRAY_FORMAT_TEX_UV"
   errors per run, now 0).

7. **Knox's crew ride (step 0) timings** from FIXES's bot (casual median 363 s, keen 269 s; the old 300/215/165 failed
   every casual run): `time_limit` 450, `silver_seconds` 330, `gold_seconds` 255 in both quests.json copies. The
   brief now says "Seven and a half minutes is plenty; Silver (5:30) and Gold (4:15) are just for fun." No other text
   quotes the times (the briefing, panel and HUD read them from the data). check_b35_story 84 / 0 after the change.
8. **UNITY sign photo request** (coordinator): `pr_unity_sign` for Ivy Rivera (six, collects facts; West Greenville
   by Unity Park): "Can you take a picture of the big UNITY letters in Unity Park? On a sunny morning, when they're
   all bright!…", time "morning", 40 m, 70 Bucks. Both photo_requests.json copies (identical). `photo_requests.gd
   target_pos` gained a `group` target: the node's `photo_spot().look` (world/unity_sign.gd), else the fixed xz
   (-822.9, -562.2) + 1.3 m. check_b36_social 76 / 0.

## Verification (Linux headless, each run with its own XDG_DATA_HOME; Mac M1 Metal for stills)

- `game/district/tests/check_b36_district.gd`: **102 passed, 0 failed** (Linux and Mac). New checks: no cars or tow
  jobs; drainage order (4 low ends of 29 patches; every link strictly downhill); salvage bins; the lot closed and
  empty in the mode with the closed sign and bins; an uphill patch waits and says why; a wrong bin says where the pole
  goes and nothing is lost; Rotate switches bins; the closed lot and sign before the groundbreaking once Knox's Break
  ground step is current.
- `tools/check_b27_story_guidance.gd`: 26 assertions, 0 failures.
- `tools/check_b30_games.gd`: 57 assertions, 0 failures.
- `tools/check_b35_story.gd`: exit 0. `tools/check_b33_missions.gd`: exit 0. `tools/check_b32_lore.gd`: exit 0.
- `tools/check_b32_progression.gd`: 104 / 1. The failure is "Gear tab lists classic perks and new upgrades"
  (ride_store.gd item count, not a DISTRICT file; probably HOME's furniture/decor change to the store).
- `game/district/tests/check_npc_dry.gd`: 0 wet of 143.
- `godot --check-only` / `parse_probe.tscn`: every touched script compiles with the autoloads.

### Mac stills (`build/b36-district/`)
Pass 3 (current code; the district run finished, 102 / 0 on the Mac): 01 before lot, 02 Future home sign, 03-04 clear
(salvage bin shown in the card and the Bin button), 04b the "Lot closed for construction" sign (readable), 04c the
closed empty lot, 05-06 dig (site dressing, no grass through the dirt), 07 three buildings rising, 08-09 park, 10 the
summary card (now laid out, with Knox's quote), 11 built by day (lawns green with mowing stripes, borders, beds),
12 Open Park, 13 overlook, 13b Falls Park expansion, 14 sky bridge, 15-16 night, 17 Shannon's quote verbatim, 18 Knox's
quote verbatim, 19 the legacy tour. Pass 2 (`render_b36_extra.gd`): 20_knox_meeting_00-03 (the crew only, no walkers),
21/22 name tags crisp against the sky close and at about 10 m, 23/24 Ice on Main at Main & Broad. Pass 3's extra run
was stopped by the pause, so its files in build/b36-district are pass 2's.

## Hooks / notes for other agents

- **FIXES:**
  - Knox ride timing: your bot numbers are applied (see change 7).
  - `check_b32_progression` "Gear tab lists classic perks and new upgrades" fails (ride_store count).
  - Engine warnings in every run: "Vector3 cannot be normalized, the elements must be finite" from
    `world/ground_ray.gd:21/27` (`intersect_ray` itself, with finite from/to), reached from content `_walk_y` and
    `explore/shortcuts.gd _ray_down` (SEASONS). Looks like a non-finite collider (heightmap?) under some rays.
  - In Basic quality the World places no parked cars, so the lot looks empty before the mission in headless checks only.
- **SEASONS:** the Ice on Main rink is at world (104.9, -256.3); the `seasonal.json` tree fact's "Ice on Main opens
  nearby" still holds. `shortcuts.gd _ray_down` shows the same normalize warning (above).
- **STAGE:** nothing in Knox's chapter stages at the TD Stage; the opening-night line in lifestyle.gd is removed.
- **HOME:** "Use your home kitchen" now works in the cottage (`kind "b36_home"`).
- **main:** game/main.gd unchanged this wave (the three District lines from before stay).

## Open issues
- Kid stand-ins planting trees during the park stage: only the scene lines exist.
- The buildings read as clean white massing; the FPCC drawings' curved glass bands and cedar soffits are in the kit
  but the towers could use more glass and warmer tones.
- Name tags: the MSDF font copy (optional in the hook) is not done.

## Status at the pause (2026-10-05 ~17:50 EDT)

**Done:** everything in "Resume wave changes" 1-8 above:
- the no-tow clear stage;
- the meeting exclusion zones;
- the name-tag fix;
- the Ice on Main rink move;
- the footbridge id check;
- no Knox concert step (and the lifestyle.gd:780 dead line removed);
- the cottage kitchen;
- Steve's npcs.json;
- the river NPC (Rosa);
- the road-guidance latch (main told);
- the b27/b30 check updates;
- Knox ride times 450/330/255;
- the UNITY photo request.

The Mac lock and check-all lock are released. The Mac app_userdata is restored; the latest `.srs-profile-*` backup holds only run_user_data. No Godot processes of mine are running locally or on the Mac.

**In progress (exact next steps):**
1. Rerun the Mac stills: `scratchpad/district/mac_run2.sh` (it waits for `/tmp/srs-mac.lock`). Check these stills:
   - 20_knox_area_ordinary and 20_knox_meeting_wide, which now use a camera 75 m up. The 60 m-off camera was inside a roof.
   - 13b and 14, which have new cameras. Pass 3 ran them but I didn't review them.
   - The B36X zone counts. They read 0 even when the meeting was not due, so the counter may not see agents there. Print `crowd.agents.size()` to confirm.
2. The lawn shade trees from `_lawn_planting` don't show in 11_built_day. Check why: the grid, the 4.5 m edge test or the avoid radii. Loosen them until each lawn gets 4-8 trees, then re-take 11/12.
3. The Ice on Main rink mesh tilts on the sloping lawn (23/24). events.gd is SEASONS's, so tell them, or move the rink to flatter ground nearby.
4. Final pass: re-read this checkpoint, then send main the short summary.

**Not started:**
- Kid stand-ins planting trees in the park stage.
- Warmer, glassier tower facades closer to the FPCC drawings.
- The MSDF tag font.

## Wrap-up (2026-10-05 evening, W-DISTRICT)

- **Shade trees fixed.** `_lawn_planting` (district_view.gd) used a 15 m grid with 4.5 m edge and 8 m / 5 m avoid radii, which left only 4 trees on the three lawns (`view.lawn_trees` is now exposed). Loosened to an 11 m jittered grid, 3.2 m edge, 6.5 m tree and 3.8 m path clearance: 15 trees. New check "the lawns carry shade trees (>= 8)". 11_built_day and 12_open_park now show them.
- **Crowd exclusion zones are live.** New checks in check_b36_district.gd (106 passed, 0 failed, Linux and Mac): while Knox's meeting is due the Crowd holds `knox_meeting`; a walker created inside the zone (`crowd._agent("ped", "sidewalk", ...)`) is dead within 1.5 s and one 140 m away stays. The earlier "0 in zone" counts were true: the sweep removes agents every physics tick, so the counter never sees one. Mac counts: before the meeting `zones []`, at the walk-up and through the pre scene `["knox_meeting"]`, 44 walkers still alive 55-175 m out, 0 inside.
- **Stills.** Wide Knox cameras (render_b36_extra.gd) are now 150 m up straight above Knox's own node height (the old ones sat over a roof); 12_open_park camera lifted above a world tree; 13b and 14 re-aimed (13b from the east over Calvin St, 14 from Falls St looking north at the bridge).
- **Checks, Linux headless:** check_b36_district 106 / 0, check_b35_story exit 0, check_b27_story_guidance exit 0, check_b30_games exit 0.
- Not done (unchanged): Ice on Main rink tilt (SEASONS' events.gd), kid stand-ins, glassier facades, MSDF tag font.
- **Stopped for release:** my last Mac stills session (new cameras for 12, 13b, 14, Knox wide) never got the Mac lock (other agents' runs held it) and was killed unrun; I hold no lock. Follow-up: re-run `scratchpad/district/mac_run2.sh` and re-check 13b and 14 (the 18:23 versions show roofs, not the bridge or expansion) and 20_knox_meeting_wide. The camera edits are in check_b36_district.gd and render_b36_extra.gd only.
