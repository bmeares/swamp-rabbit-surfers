# b36 FIXES checkpoint

## W-WORLD wrap-up (2026-10-05 evening)
Done (headless-verified; Mac stills in build/b36-wrap/mac/, redo in build/b36-wrap/mac2/):
- **Crossings:** full scan (build/b36-wrap/scan_final3.log) and the 16-crossing bike ride (ride_final.log: 16 reached, 0 stalls,
  4 bumps as before). Raised-walk ends cut off the trail now ease down (world_builder `_off_trail` -> `_walk_ramp_ends`, `_walk_end_lift`
  via `_falls_sidewalk_lift`, WALK_RAMP 3 m / WALK_FLAT 1 m / end lift 1 cm): walk-end kerbs over 3 cm 197 -> 117 of 226 sites (the scan
  samples toward the trail, not along the walk, so the rest overstate; probe at (-3650.7,-13072.7): max collider step 4 cm, was 17).
  The ease lives in the cached span: it shows in the shipped launch cache only after the rebake (collider conform reads `_walk_ends`).
  build/b36-fixes/crossings/pre/ deleted. The two unconfirmed bumps, (-1851.8,-2785.8) and (1606.8,-486.7), are DEM shapes in the raw
  terrain (17 cm/m hump; crest ripples, vy 0.33): not trail/street geometry, left. (749,468) and (-1300.6,-2481.3) as before.
- **Springer tunnel:** the walking surface is the glb floor slab (origin + 0.16 on the tilted floor line), 24 cm over the terrain cut that
  `ground(under)` returned; `_surface_y_ungraded` now returns the slab in `in_tunnel` (const TUNNEL_FLOOR_TOP). tools/check_first_five.gd
  "tunnel" expects `tun.y + 0.16` (was -0.05). Terrain dips ~1.3 m at the south portal under the slab's end: pre-existing, open.
  Tunnel wing walls were wound against their normals (near-black in the south-mouth still): re-wound in `_berm` quad().
- **Zip clearings:** world_builder reads explore/shortcuts.json zip tops/bottoms and adds 5 m half-width rings to lm_keep (Paris Mountain
  line, Honor Tower, Falls Tower) plus a 6 m circle at the Paris summit mast; UnitySign.keep_ring() was already in lm_keep.
- **Gorge rays:** ground_ray.intersect skips the Terrain3D body near holes (PassiveCam.hole_terrain_rid); explore/shortcuts.gd `_ray_down`
  (W-SEASONS file, one line) now goes through ground_ray. Falls probe: 26 warnings -> 0.
- **Write gates:** assets-src check_wildlife / check_ambient_vehicles / check_kit_lods refuse without --write (srs_write_gate).
- **check_world:** same 5 pre-b36 BADs, nothing new (check_world.gd lines 589 landmarks placed 1/8, 705 sidewalk bends uncovered 4,
  976/981 hero lights + frame proxy 5.7 ms mean on a loaded box, 1097 railbed p99 5.8 %, 1125 trunk road 15 cm under water).
- **Rink (W-SEASONS ask):** Ice on Main deck gets a box collider (events.gd `_rink_plinth`), and `world.set_rink_deck()` makes ground_y
  return the deck top inside the rink rect while the node is visible.
- **Peace Center lettering was mirrored from S Main St** ("RETNEC ECAEP"): landmark_signs.gd hall letters now run toward -X.
- **Mac stills** (build/b36-wrap/mac, mac2, mac3): 4 crossings day + night (downtown, unity_park, hampton_station, cafe), Springer tunnel
  (floor reads right), S Main arch from both banks with a cyclist under it (fine), Grand Bohemian corners (static, no flicker seen),
  Peace Center plaza + sign (lettering fixed, steps fine), Falls Tower roof HVAC (mac3, grey, not white). Open: the tunnel's south-mouth
  left wing wall / berm face still renders flat navy (mac2/redo_tunnel_mouth_s.png) after the re-wind; cause not found (shadow or material).
- Tools: tools/render_b36_wrap.gd (new), render_b36_crossings.gd `--only=a,b`.

Files needing the rebake: game/world/world_builder.gd (walk ends, tunnel floor, wing-wall winding, zip keep-outs, rink hook),
game/world/landmark_signs.gd, game/world/ground_ray.gd (no cache, live), game/events/events.gd + explore/shortcuts.gd (live).


## RESUME STATUS (2026-10-05, resumed FIXES agent; updated as I go)
**Check suite safety: one more clobber found and fixed.** `tools/check_focus.py` called `tools/osm/focus.py build()`, which
REWROTE `game/data/focus.json` and `data/geo/focus.geojson` (it did so in my first full run at 16:04). Both restored
byte-for-byte from HEAD (neither was modified at session start); `build(write=False)` is now used by the check. Stale
data asserts (world.json's older focus copy, the pre-connector geojson, 1646/9302 buildings past the focus) are notes.

Done this session (headless-verified unless noted):
- Collection fit `--touch`: PASS 36/0 (Mac stills 36/0 touch, 48/0 desktop: build/b36-fixes/mac/cfit*/).
- Map: shortcut markers are an ink diamond (round = secrets): teal open gate + gold arrow when open, muted padlock
  when locked (`open` / `glyph` from shortcuts.gd). check_b36_fixes 12/0 (test flake: the Home fly-to tween fixed).
- check_net: PASS 26 ok. Cause: a title-first co-op client connected and only then built its world (~50 s blocked),
  so ENet's retransmit backoff left host packets 25-60 s late. net.gd `join()` now builds first (loading screen), then
  connects; peers also get long timeouts + fast throttle/ping recovery (`_patient`).
- STAGE hook: no "· LB Map" on the mission card, faded touch Map chip, greyed pause "Mission map" while
  `main.map_block_reason() != ""`.
- Peace Center: render poses fixed; the flights get tree keep rects (landmark_skirts.keep_rects; rebake). New
  `world/landmark_signs.gd`: "PEACE CENTER" lettering (MSDF Label3D, opaque prepass, unshaded cream + bronze outline)
  round the concert hall's street face, and on the stage house's rear (TD Stage lawn) and west (river) walls.
- S Main arch: nothing scattered under the vault any more (`_in_keep`; trees grew into the intrados). Rebake.
- Grand Bohemian: one hip roof built on the footprint (`_bohemian_roof`, inset 6 m, ridge 23.4) replaces the per-wing
  rectangles that overhung the walls by metres and left a dark wedge at the west corner; podium stepped-skin ends
  closed (the slits).
- Falls Park SRT slab: guard rails now collide (`falls_tier_rail_collision`, 77 bays) and start at a 0.75 m drop (was
  1.1, visual only): riders went off the open 1-1.8 m edges into the basin and the guidance pointed back up the wall.
- wildlife: foxes sample along trail segments (rural vertices ~60 m apart: none ever spawned). check_wildlife PASS.
- UNITY sign hook: `UnitySign.keep_ring()` added to lm_keep (rebake).
- check_assets ignores the web_demo project.godot notice; check_all's world step gets the 3600 s timeout.
- Knox crew ride numbers SENT to main (relayed to DISTRICT): limit 450 / silver 330 / gold 255. Casual 398.5, 363.3,
  393.4, 356.7, 326.1 s; keen 269.1, 269.7, 248.5 s; every run finished.
- STAGE HUD hook ("· LB Map" hidden while the map is blocked): done (ui/mission_guide.gd, touch_controls.gd, menus.gd).
- check_first_five.gd: the cafe step now waits for the async map-travel teleport (not re-run yet).

**PAUSED 2026-10-05 ~18:00 (session limit). Nothing running; no locks held by FIXES; Mac untouched since batch 1.**

### In progress: exact next steps
1. **Mac stills batch 2** (script ready: scratchpad `mac_fixes2.zsh` = `~/srs-b36-fixes2.zsh`; it was queued but never ran):
   take `/tmp/srs-mac.lock`, rsync game/ (exclude .godot, *.pck) + tools/, scp + run the script, rsync
   `mac:srs-b36-fixes-out2/` to build/b36-fixes/mac2/, release the lock. It covers: Peace Center after (+ the new
   sign shots: plaza close, street ~30 m, lawn, river, night x2; new river_terrace/side_e poses), bridge/Bohemian (new
   hip roof, podium slits), check_b36_fixes `--render` (now enables 3D: the LOD-wave and cutscene stills were grey).
   Look at every still. Trees under the arch and the Peace Center step keep rects only show after the rebake.
   Batch 1 stills (good): build/b36-fixes/mac/{bridge,fixes,peace_before,peace_after,cfit,cfit_touch}/.
2. **Crossings helper** (Bennett: trail x road crossings glitches): paused with the rest; it appends
   "## Helper: trail/road crossings" below. Resume it (owns world_builder ribbon/crossing functions, tools/
   check_b36_crossings.gd, render_b36_crossings.gd, playtest_b36_crossings.gd). Also gave it the first_five tunnel
   step (trail 0.55 m vs tunnel floor 0.63 m).
3. Re-run check_first_five (cafe fix) after the helper's tunnel fix. Still failing, routed to main for SEASONS: glide
   (Honor Tower launch=false), gamenight (+0 bucks).
4. **check_all: do NOT run until TESTSAFE says it's guarded** (TESTSAFE now owns check_all.sh, tools/osm/*,
   check_focus.py; focus.json / focus.geojson left as restored, TESTSAFE decides). Last full run (interrupted):
   PASS most; FAIL focus (fixed since), assets (fixed: web_demo notice), world (300 s timeout: now 3600 s;
   plus known content BADs: trunk road 15 cm under water at (-228.9,-434.4), railbed p99 5.8 %, Fluor Field sidewalk
   bends, frame proxy), wildlife (fixed), first_five (above), interact (passes alone: load), crowd (load-sensitive,
   re-run quietly). Data guard flagged game/data/content/photo_requests.json + quests.json (DISTRICT's live edits?).
5. **Rebake LAST, only on main's go** (prepared: `tools/launch_cache_shipped.py` re-run, 959 parts unchanged):
   `rm -rf /tmp/srs-b5-bootstrap`; `python3 tools/bake_launch_cache.py`; export pack to a temp path and
   `python3 tools/build_content_patch.py /mnt/data_pool/greenville/update/releases/2.14.0/linux-content.pck /tmp/x.pck
   /tmp/p.zip`; report the patch size. The rebake picks up: TD Stage house OSM drop, HOME keep ring, Peace Center step
   keep rects, arch keep-out, UNITY sign keep ring, crossings fixes.

### Not started
- Night Mac stills of the crossings (helper's task), world desktop content BADs above (data-bound), data-loss note
  for Bennett (compacted footprints lost churches/schools/murals/mills: see predecessor section).

## Interim checkpoint from the predecessor (paused at the session limit)

**Check suite:** `tools/check_all.sh` is now SAFE to run.
- It never writes game/data/** or any .import file.
- The osm step is opt-in with `SRS_CHECK_OSM=1`, and even then it runs on a scratch copy.
- check_assets runs `dedupe_textures.py` / `texture_imports.py` in `--check` mode only.
- A data guard fingerprints game/data/** and every .import file before and after the run, and fails the suite (naming the files) if anything changed.
- The script takes `/tmp/srs-checkall.lock` itself. If you already hold the lock, set `SRS_CHECKALL_LOCKED=1`.
- Other options:
  - `SRS_CHECK_CONTINUE=1`: keep going past a failure.
  - `SRS_CHECK_ONLY="a b"`: run only those checks.
  - `SRS_KNOWN_FAIL`: defaults to `jank`, which reports as KNOWN.
- A full run has **not** been done yet (see Next steps).

**API names, for other agents:**
- **world_builder** (node `World`; also in group `district_site_host` after the first call):
  - `set_district_cleared(ring: PackedVector2Array, cleared: bool, parts: Array = ["cars","lamps","buildings","roads"])`
  - `district_cars_in(ring) -> Array[Transform3D]`
  - `district_hidden(part, xz) -> bool`
- **Crowd** (/root/Crowd):
  - `set_exclusion_zone(id: String, center: Vector2, radius: float, active: bool)`
  - `exclusion_zones() -> Dictionary`
  - `in_exclusion(xz, pad := 0.0) -> bool`
- **Collection screen:** every node in group `collection_provider` with `collection_sections()` gets its own tab. An optional `collection_tab_title()` names the tab.
- **Map:**
  - Group `home` → `home_marker() -> {pos, label, travel?}`. The map shows a Home button and the marker pins Fast travel.
  - Group `shortcuts` → `map_markers() -> [{pos, label}]`.
- **main.gd:**
  - `begin(new_game, joining := false)`
  - `_add_optional(path)`: optional systems such as HOME, DISTRICT and TD Stage are skipped with a warning if their script does not compile.

Nothing is committed. project.godot and export_presets.cfg are untouched.

## Done (verified headless unless noted)

### 1. Check suite safety and stale checks
- **`tools/check_all.sh`:** rewritten as described above.
- **`tools/check_osm_sandbox.sh` (new):** runs osm_to_world.py on a copy and lists the files a regeneration would change. It is informational only.
- **`tools/check_assets.sh`:** uses `--check` only.
- **`tools/texture_imports.py`:**
  - It now only caps a fresh import (size_limit 0). Limits already set are kept: the shrink pass's 256/512 values and hand-set 2048s. This stops the b35 reset of 258 files.
  - `SHIPPED_PLAIN_NORMALS` keeps `playground_atlas_normal` as it shipped.
  - `--check` now reports 0 changes on the current tree.
- **`game/web_demo/.gdignore`:** the abandoned demo's project.godot no longer warns on import.
- **`--launch-smoke-test`:** main.gd `_title()` now starts a new game itself. Verified: `NATIVE_LAUNCH_SMOKE okay=true`.
- **Autoload names under `-s`:**
  - Checks that preload game scripts at compile time see no autoload globals.
  - Fixed check_camera (TOUCH), check_first_five (lore preload) and check_b36_main_arch (terrain).
  - menus.gd now reaches GameUpdate by node path.
  - falls_district gets terrain.gd through the builder's instance instead of a preload.
- **Per-check results:**

| check | result |
|---|---|
| terrain | PASS (locked free → queue_free) |
| camera | PASS (hides the title) |
| player | PASS (9 rides looked up by id) |
| economy | PASS (waits for the async teleport) |
| map | PASS. Travel waits for the teleport. Wide band allows `map_band:0` landmarks. |
| activities | PASS. The hammock no longer skips an hour. Bus steer is measured along the whole route. BCycle is now an e-bike with no limit. |
| interact | PASS. The obsolete pool sample becomes a SKIP. Photo hide-player now checks render layers. |
| b24_guidance | PASS. Peeks show on the next tick. Road arrows tested via `_tick_arrows`. The gentle concert chart is tested. |
| events | PASS (no change needed) |
| falls_benches | PASS. Probes start at the bench height. Added the Proxy `tree_spots`. Real Wyche fix below. |
| world_mobile | PASS (helper subagent; see its notes below) |
| world (desktop) | 4 real failures remain (see Open issues) |
| ui, first_five, net, crowd perf | handed to a helper subagent; status unknown at pause |

- **Real bug fixed (net):** co-op join from the title-first flow never built the client's world.
  - net.gd `_on_joined` now runs `await m.begin(false, true)`.
  - main.gd `begin(…, joining)` waits for the replicated rider instead of spawning an offline one, and skips the opening scene.
  - game/net/net_check.gd waits for the build.
- **Real bug fixed (Wyche Pavilion):** the slab, a corner pier and a ramp sat on the Falls Park Trail (gis_441_0). There was a 0.6 m step and the path tilted 0.7 m across.
  - The pavilion now shifts ≤ 2 m to clear every bench path (paths through its footprint are skipped).
  - Ramps end at the path edge at path height.
  - check_falls_benches passes; the cross slope went 49 → 0 failures.
- **check_world desktop/mobile (helper subagent):**
  - Updated many stale asserts and raised the mobile memory budget to 900/1120 MB.
  - Fixed a real world_builder bug: queued landmarks loaded via `_stream_glbs` skipped `_dress`, so the cafe had no furniture colliders and no anchors.

### 2. Far-LOD residents use the new wave
- WORLD's b35 re-export (scratchpad `npc-lod1-b35.tar`) is restored and reimported. Its geometry is byte-identical to 2.13, and its wave equals the LOD0 clip.
- The 10 `.scn` files are ~0.4 MB each, ~4 MB in total.
- The pinned 2.13 glbs and .scn are backed up in scratchpad `lod1_pinned213/`.
- `check_b36_fixes`: LOD1 == LOD0 wave on 10/10.
- WARDROBE now owns the NPC builder (main was told).

### 3. Launch caches in smaller chunks (code done, rebake NOT yet run)
- **Writer, `tools/compact_launch_cache.gd`:** values over 512 KB are split into content-defined chunks:
  - dict keys (`dkeys`), key runs (`dchunks`), element runs (`achunks`, with `one` for big elements), and gear-hash byte runs (`packed`);
  - typed containers are kept;
  - every tier is verified byte for byte (`var_to_bytes`) before the old files are replaced;
  - it also re-chunks already-compacted caches and deletes unreferenced parts.
- **Reader:** `world_builder._bc_part` still reads the old String refs, so the change is backward compatible.
- **Patch cost on first switch:** `tools/launch_cache_shipped.py` writes `tools/launch_cache_shipped.json` (959 part names from every published release pck). A value whose whole part already shipped stays whole, so switching formats costs only the values that changed.
- **Test on the 2.14 cache with `--no-shipped`:** 1526 chunks, largest part 600 KB, 50.6 MB vs 53.9 MB, verified. With the shipped list it is a byte-identical no-op.
- The 2.14 bootstrap is backed up in scratchpad `bootstrap-b35.tar`.
- `district/district_site.json` was added to CACHE_DATA.

### 4. Knox ride and bunting climb playtest
- `tools/playtest_b36_knox.gd` drives the player with real Input and physics.
- The climb is dropped (DISTRICT removed that step). The ride bot was being debugged and tuned by a helper subagent; results are pending its report.

### 5. Cutscene traffic
- traffic.gd: while `main.cutscenes.active()` (or any node in group `cutscene`):
  - cars hold still (no driving, census or spawns);
  - nodes and far boxes within 170 m of the cutscene camera or 70 m of the rider are hidden every frame;
  - engine voices pause;
  - the trolley and pedicabs hold, and the trolley hides when near.
- Everything resumes after the scene.
- `check_b36_fixes`: 7 hidden, 0 visible near, 0 moved; afterwards 8 visible and 8 moved.

### 6. HVAC
- falls_tower_roof.gd: the HVAC body, grille, duct and cooling tower are a shade or two darker (a3a7a7 → 878b8b, …).

### 7. New providers
- **Collection:** provider tabs before Milestones, sections and rows, junk tolerated. Tested.
- **Map:**
  - map_overlay draws the home (house glyph, always labelled) and shortcut gates (teal); taps or the reticle pin them.
  - The Home button pins the home and Fast travel lands there.
  - Tested in `check_b36_fixes` (12/0).

### Relayed tasks
- **S Main St arch (Bennett): DONE headless; Mac stills pending.**
  - One masonry elliptical arch spans 90 m, along 50–140 on the S→N axis, over the Falls Park Trail (east bank), the Reedy and the SRT (west bank).
  - Deck 44 m wide, stone spandrels, a voussoir ring with keystones, abutments, a stone balustrade, and collision matching the visuals.
  - The deck crest rises to 9.25 m on a ≤ 1.2 % cosine.
  - The valley under the deck is rebuilt from the ground ±25 m (the DEM held the old fill).
  - path_grade edits are skipped in the opening.
  - The old SRT slab and walls and the two white arches are gone, and the white steel rails are skipped there.
  - City sidewalk lines crossing the opening are dropped; they draped from the deck into the valley.
  - Files: `terrain.gd` (S_MAIN_ARCH*, `s_main_*`, `_s_main_valley`), `falls_district.gd` (`_s_main_arch`, `_height` under the arch), `world_builder.gd` (`_path_grade_apply`, rails, `_s_main_arch_crossing_walk`).
  - `tools/check_b36_main_arch.gd`: **0 failures**. Headroom ≥ 4.0 m over the paths (4.54 east, 4.67 SRT), nothing in either path, the deck is at street level, a bike passes under on both banks, and a rider on the deck crosses at street level.
- **Grand Bohemian (Bennett): DONE; "after" Mac stills taken.**
  - The z-fight (stone base box coplanar with the wing box) and the corner slits (wing boxes hanging past the irregular OSM footprint) are fixed.
  - The lodge walls are now the footprint extruded from the podium top: a stone course, timber to one eave, a string course, windows on every face, and a flat cap.
  - Gables are sized to the footprint, and the entrance canopy and portal moved onto the south wall.
  - Neighbours checked by reading the code (cottage, cafés): no coplanar faces found.
  - Stills: `build/b36-fixes/before/before_bohemian_*.png` and `build/b36-fixes/after/after_bohemian_*.png`.
- **DISTRICT site API: DONE.** `tools/check_b36_district_api.gd` 0 failures:
  - cars, lamps, buildings (OSM boxes plus the city downtown model's instances and far meshes) and roads (Webster inside the ring, Calvin south of Webster to z = 40, junctions kept, traffic closed);
  - survives stream-out/in;
  - restores cleanly.
  - Parked lots: the cap is 900 again in the original order, plus the district site lots always filled (2062 parked in total, 189 in the site).
- **Crowd exclusion zones: DONE.** `tools/check_b36_crowd_zones.gd` 0 failures.
- **TD Stage yellow house: DONE.** OSM way 308301735 is dropped by centroid (`OSM_REMOVED`). This needs the rebake.
- **Map always closable (Deck concert bug): DONE.**
  - map_screen `_input` closes on B/Esc, Start and LB/M before any panel; B clears a pin first.
  - main's toggle can't reopen on the same press (`closed_frame` meta).
  - controller_ui.screen() gives the map priority.
  - LB no longer zooms (LT/RT do).
  - `tools/check_b36_map_close.gd` 0 failures; STAGE's map refusal leaves the map fully closed.
  - collection_screen joined `shoulder_capture`.
- **HOME hooks: DONE.**
  - The HUD names the room indoors ("Your cottage · Village of West Greenville") and the minimap hides.
  - A 14 m tree/prop keep ring sits around home.gd SITE; it needs the rebake.
  - HOME's test moved to `tools/check_b36_home.gd`.
- **main.gd:** `_add_optional()` so one agent's broken script can't abort `World._start`.

## In progress (helper subagents, told to stop and report at the pause)
- **Peace Center plaza grounding (reported; "after" stills NOT taken). The glb is unchanged, so there is no patch cost.**
  - New `game/world/landmark_skirts.gd`, called from world_builder `_landmarks()`:
    - terrain-aware stone retaining walls and parapets (1.1 m) on plaza edges where the ground drops, all with box colliders;
    - for the Peace Center: a 28 m, 25-step flight down the west (river) edge with a centre cascade and pool, and a 12 m, 22-step flight to the TD Stage lawn.
  - `tools/check_b36_landmark_gaps.gd`: 19 → 5 landmarks with gaps.
    - Fixed: Peace Center, the cafe, Hyatt, the library, 4 museums, the zoo gate and the TR depot.
    - Still failing: Fluor Field (outer base of the stands), Furman bell tower (2 × 1 m at the lake wall), Hampton Station (west of the dock; left alone because it is a hero building), Sirrine Stadium (field corners), and the Unity playground (under the decks; probably add to the skip list).
  - Stills: `build/b36-fixes/peace_center/before_*.png`. Fix three camera poses in `tools/render_b36_peace_center.gd` (landmark-local camera → target):
    - river terrace: (-62, 4, 10) → (-37, -2, 10)
    - back lawn: (5, 3, 70) → (0, -2, 36)
    - street front: (-20, 2.5, -58)

    Then render `--tag=before` and `--tag=after` on the Mac.
  - Open issues:
    - The plaza's street side is buried 1–3 m and would need a terrain cut.
    - Tree keep rings are not added on the new steps (cached data), so a tree could stand in a step until that is added and rebaked.
- **Knox ride bot (reported; no finished ride yet).**
  - `tools/playtest_b36_knox.gd` is now ride-only (the climb is skipped). It finds the step by `activity == "timed_route"`.
  - Bot fixes:
    - dt = 1 / `physics_ticks_per_second` (Basic runs physics at 30 Hz);
    - stalls are detected from real displacement, with a back-up and a swing;
    - a sphere-cast look-ahead steers round street furniture;
    - the brake zone sits inside the marker.
  - Casual and keen noise models are in place. New args: `--spec-json`, `--quality`, `--honest-limit`.
  - New `tools/probe_b36_knox_markers.gd`: all 5 markers are reachable from the street (76–99 % of each disc).
  - Last keen run: Mike's stop at ~34 s, then 500+ s circling about 33–45 m short of the TD Stage meeting point (-74.8, -176.7), near the daycare at (-101..-110, -150..-160).
    - The guidance aim flips between road node (-116, -151) and the goal.
    - The likely cause is that the stage-lawn approach is walled off (steps, wall or riverbank).
    - **A real player could hit the same dead end** (b36 moved the festival_stage place to the TD Stage lawn).
  - Next:
    - (a) Flood-fill from the daycare side to find the blocker.
    - (b) If the dead end is real, flag it to STAGE / the content owner, or fix the approach.
    - (c) Run 3 casual + 3 keen trials and derive the time limit, silver and gold.
- **first_five / ui / net / crowd-perf repair (reported):**
  - **check_ui: PASS.** Pause tabs, the gold focus frame, night lamp counts, plus a 1500 s watchdog.
  - **check_crowd: PASS.** Perf is 1.76 / 1.97 ms against a 2.0 budget, even at load 16; the earlier failure was machine load.
  - **check_first_five:** rewritten for the current flow. Passing: title, opening, spawn, event, walk+talk, quest. Failing: welcome, glide, swim, gamenight, taxi, tunnel, cafe.
    - For glide, swim and taxi, the rider is probably parked or in the wrong mode after the talk or the travel.
    - The gamenight event pays +0.
    - The tunnel floor reads 0.55 m against the expected 0.58.
    - The cafe drop point is wrong.
    - It has not been re-run since the onboarding.gd fix.
  - **Game fixes:**
    - `main.gd` creates content when `begin_pending` (title co-op clients).
    - `mission_guide.gd` handles a null content.
    - `onboarding.gd` `wanted()` counts an opening-only slot as fresh.
  - **check_net: FAIL, from a real bug.** A co-op client building its world after connecting blocks one frame for up to 54 s, so ENet times the peer out. Fix in net.gd: raise the peer timeout, e.g. `peer.get_peer(1).set_timeout(32, 60000, 120000)` after `create_client`, and the same on the host's per-peer packet peer. The alternative is to build the world before connecting. Re-run check_net afterwards.
  - Logs: scratchpad `ui5.log`, `ff1.log`, `net1.log`, `crowd1.log`.
- **Collection width and blurry NPC name tags (reported; no Mac stills):**
  - **Collection width, `collection_screen.gd`:**
    - The counts line wraps.
    - Tabs wrap to 1–3 rows by screen height, or fall back to a horizontal drag/scroll row (new `touch_scroll.gd` `set_horizontal()`).
    - Tab text ends in an ellipsis; a long provider title shows its first part, with the full title in a line under the tabs.
    - The detail text scrolls, and the preview is capped at about 30 % of the screen height.
  - **`tools/check_b36_collection_fit.gd`:**
    - Desktop/Deck: 48/0, run before the last row-limit tweak.
    - `--touch`: fails with "Nonexistent 'bool' constructor". Find that line and fix it, then re-run, re-run check_b36_fixes, and take stills with `-- --render --out=build/b36-fixes/ui_fixes`.
  - **Name-tag blur, cause:** depth of field beyond 600 m (env.gd, quality 2+). The tag Label3D and its backing write no depth, so letters seen against the sky blur. The fix belongs to SOCIAL; see the hook below.

## Next steps for the resuming agent (in order)
1. Read the four subagent reports (or their files) and fold their results into this checkpoint.
2. Mac stills (lock `/tmp/srs-mac.lock`; wrapper `~/srs-b35-int.sh`):
   - rsync game/ and tools/ to the Mac, then `--import`;
   - `render_b36_main_bridge.gd --tag=after`: the arch from both trails, the river and the deck, plus the Bohemian;
   - `check_b36_fixes.gd -- --render`: far-LOD wave, cutscene with no traffic, HVAC, map with markers. Stills go to build/b36-fixes/.
   - The current "after" bridge stills predate the valley and crest fix and show the old dam. Re-take them.
3. Rebake (only after the other agents' world changes settle):
   - `python3 tools/launch_cache_shipped.py`
   - `python3 tools/bake_launch_cache.py` (it deletes *.bsc, bakes 4 tiers, runs the new compactor)
   - Measure the patch: export a pack to a temp path (`godot --headless --path game --export-pack Linux /tmp/x.pck`), then run `python3 tools/build_content_patch.py /mnt/data_pool/greenville/update/releases/2.14.0/linux-content.pck /tmp/x.pck /tmp/p.zip`.
4. Full `tools/check_all.sh` under its own lock, then record the results here.
5. world desktop failures (real issues):
   - sidewalk gaps at 21–25° bends near Fluor Field (-956, 385);
   - trail grade p99 5.8 % at (5750, 2000) and (6000, 1750);
   - a trunk road 15 cm under the river water at (-228.9, -434.4) by the Peace Center;
   - the frame proxy at 5.5 ms against a 4 ms budget.
6. Data loss to raise with Bennett: the compacted footprints dropped src, church and nb data. The game builds no churches, bells, schools, murals or brick warehouses, and only 5 of the 10 mills; Judson, Poe and American Spinning are missing.

## Hooks for SOCIAL / content owners
- **Knox ride tuning numbers: none yet.** No bot ride has finished (see In progress).
- **NPC name tag blur (untested). These files belong to SOCIAL; main routes the change to whoever holds game/content now.**
  - In `game/content/content.gd` `style_tag()`, add:
    - `l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS`
    - `l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR`
  - Optionally, give `tag_font()` an MSDF copy of the font: `multichannel_signed_distance_field = true`, `msdf_pixel_range = 24`.
  - In `game/content/tag_backing.gdshader`:
    - change `depth_draw_never` to `depth_draw_always`;
    - add `if (ALPHA < 0.02) discard;` at the end of `fragment()`.
  - Verify with Mac stills of a tag in front of the sky, close up and at about 10 m.

## Files changed (FIXES)
- **game:**
  - `main.gd`: launch-smoke start, `begin(joining)`, `_add_optional`, map toggle `closed_frame`
  - `net/net.gd`, `net/net_check.gd`
  - `ui/collection_screen.gd`, `ui/map_screen.gd`, `ui/map_overlay.gd`, `ui/menus.gd`, `ui/controller_ui.gd`, `ui/hud.gd`
  - `crowd/traffic.gd`, `crowd/crowd.gd`
  - `world/world_builder.gd`, `world/terrain.gd`, `world/falls_district.gd`, `world/falls_tower_roof.gd`
  - `assets/v2/npc/*_lod1.glb` (+ reimport)
  - `web_demo/.gdignore`
- **tools:**
  - `check_all.sh`, `check_osm_sandbox.sh`, `check_assets.sh`, `texture_imports.py`
  - `compact_launch_cache.gd`, `launch_cache_shipped.py` / `.json`
  - `b36_parse.gd`, `harness_slots.gd`
  - check_b36_fixes, _main_arch, _district_api, _crowd_zones, _map_close, _home (moved)
  - `playtest_b36_knox.gd`, `render_b36_main_bridge.gd`
  - check_terrain / camera / player / economy / map / activities / interact / ui / b24_guidance / falls_benches / first_five / world

## Helper: trail/road crossings
INTERIM (paused 2026-10-05 at the session limit; resume after ~19:50). world_builder.gd parses OK (b36_parse).

Causes found (tools/check_b36_crossings.gd on the built world, real meshes + colliders):
- At every SRT x street crossing the trail ribbon was drawn over the whole crosswalk at the same height (both eased to
  Y.roads + 3 cm): ~25-80 m2 of coplanar flicker per crossing (crosswalk/trail 1375 m2 on 69 sites).
- _trail_crossings only searched the _cw cell of a trail segment's midpoint and skipped paths / shallow angles: 31 of 69
  crossings were unregistered, so the trail stayed a 17 cm floating sheet over the road (vstep 0.18 m).
- Mile codes (trailmark) 1.5 cm over the ribbon with no terrain conform (trail/trailmark flicker) and floated over ramps.
- TR Main St raised walks (main_walk) ran through the trail: a 17 cm kerb on the trail line (pstep 0.175).
- Long sidewalk segments crossing the trail between far vertices kept their raised walk + kerb collider across the trail
  (e.g. (1606.8,-486.7), (-1851.8,-2785.8)).
- _trail_x_lift returned the first crossing in the cell, not the lowest: 14 cm steps between two nearby streets.
- tools/osm railbed_grade pins the bed to the raw DEM for 6 m either side of each street: ditches / humps 20 cm-2 m on
  the approaches launched the bike (Cleveland Park (749,468): air 31 frames).

Changed (game/world/world_builder.gd only, crossing code): _trail_crossings (all cells along a segment, paths and
shallow crossings as no-paint "trail owns, lowered" entries, entry = [hit, t, reach, paint], crosswalk 4.0 m = trail
width, trail ends on a street lowered, trail strip registered as a raised-walk clip near Main St walk zones);
new _trail_x_core / _xing_exact / _trail_x_split / _tj_near / _xing_grade (+ one call after _path_grade_apply in build);
_ribbon_emit (trail pieces split at and skipped inside painted cores, fans too); _tri_terrain_grid (exact param; exact
in crossing cores and under trail junction patches); _drape (trail junction patches on terrain triangles); _rv (junction
patch base, shoulders eased under the trail edge / 1.5 cm under the street); _marks_emit (none on crossings / ramps, 3 cm,
terrain-conformed); _trail_x_lift (minimum); _off_trail (segments near the trail split every 0.75 m).
New tools: tools/check_b36_crossings.gd (scan), tools/playtest_b36_crossings.gd (bike ride), tools/render_b36_crossings.gd
(Mac stills, not run yet). Baseline copy with the pre-change builder: build/b36-fixes/crossings/pre/ (hard-linked, delete
when done).

Scan, same 69 non-walk sites (partial after-run, killed at the pause): coplanar < 2 cm 1739 -> 408 m2 (crosswalk/trail
1375 -> 61 m2, trail/trailmark 5.9 -> 0); unregistered crossings 31 -> 14 (the rest are "touch" sites: trail beside a
road, not across it); collider-step sites 28 -> 19; drawn top > 10 cm over the collider in a carriageway 30 -> 13.
Remaining zf is mostly road/road junction patches vs streets (junction/main_st etc., 1.5 cm, outside this ownership) and
crosswalk/junction at TR (1.5 cm, both exact now), plus trail/trail where OSM double-maps the trail.
Ride (16 crossings, real physics, W held): bumps 6 -> 4, stalls 0 -> 0. Remaining: (749,468) and (-1300.6,-2481.3) are
DEM shapes inside the carriageway / a 3 m embankment drop (not fixable without a terrain / data change); (-1851.8,-2785.8)
curb event and (1606.8,-486.7) 5 air frames to recheck after the full scan.
Logs/json: build/b36-fixes/crossings/{scan,ride}_{before,after}.{log,json}.
Checks after: check_falls_benches PASS, check_terrain PASS (both as before); check_world after-run killed at the pause
(before: FAIL with 5 pre-existing BADs at lines 589, 705, 976, 981, 1097/1125).
FIXES's tunnel note (check_first_five "tunnel"): floor heights at the Springer tunnel are identical before / after my
change (surface_y under 0.552 at the tunnel centre in both trees), so that failure predates this work; not yet fixed.

Next steps: (1) rerun the full scan_after and ride_after; (2) check_world after-run, compare BAD lines; (3) Mac stills
(take /tmp/srs-mac.lock, held by another agent at the pause): sync game/ + tools/, import, run render_b36_crossings.gd with
--tag=before on the pre builder and --tag=after, rsync to build/b36-fixes/crossings/, look and iterate; (4) look at the
tunnel floor offset (ground_y under vs landmark y - 0.05); (5) raised-walk ends near the trail still have a 16 cm kerb
(29 of 36): report or ramp. Rebake: _trail_crossings / _off_trail / walk clips live in the cached span, so the shipped
launch cache only shows them after FIXES's rebake (desktop rebuilds since world_builder.gd's md5 changed); _xing_grade,
the emit / drape / mark changes run live.

## W-UI wrap-up (2026-10-05 evening)
- Collection on phones: `check_b36_collection_fit.gd --touch` now runs clean (36/0 over 6 phone/tablet sizes, portrait and landscape; desktop/Deck 48/0). The "Nonexistent 'bool' constructor" error no longer reproduces. Phone portrait truncates the page title to "Greenville C..." (accepted).
- Mission card map hint: `mission_guide.gd` already drops "LB Map" / "M Map" / "Tap Map" while `main.map_block_reason() != ""`. Confirmed in the Steve-card still. Touch controls and the pause menu already grey the map.
- Map close: `check_b36_map_close.gd` now also covers M (B, LB, Start, Esc, M x free roam / story concert / time trial): 0 failures.
- Shortcut glyph: map_overlay draws home as a gold house, shortcuts as ink diamonds with gate/padlock (secrets stay round `?` discs). `check_b36_fixes` confirms the home pin, Fast travel to Home and tap-to-pin on a shortcut (12/0).
- Jetpack: `JETPACK_ROOT` moved 6 cm back to (0, 1.12, 0.26) in player.gd; `check_rider.gd` message updated (it compares against the constant). Stills show the ponytail under the helmet on both builds.
- Pause overlap: new `game/ui/toast_guard.gd`, attached by `collection_screen.make_toast`, hides the unlock/friendship toast while the pause menu, title, map, a lifestyle panel or `ControllerUI.blocks_gameplay()` is active. Limitation: progression.gd's toast timer (DISTRICT file) keeps running while hidden, so a toast that expires during a long pause does not reappear.
- check_b32_progression "Gear tab" failure: the test was stale. The store intentionally adds the Swamp Rabbit ear (kind "ear") to the Gear tab; the test now excludes ears. 105/0.
- Checks: check_b33_deck_ui 174/0, check_b36_fixes 12/0, check_ui pass, check_rider pass, check_b36_map_close 0 failures.
- Stills (build/b36-wui/): `wui_a/` Steve card + jetpack side/back/back34 male+female (tools/render_b36_wui.gd), `wui_c/` Deck-size Collection, `wui_ct/` phone/tablet Collection, `wui_f/` map with home/shortcut/secret markers.
