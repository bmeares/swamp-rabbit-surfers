# Test suite

Since b39 (2026-10-06), the **release gate is `tools/smoke/run_smoke.sh` and nothing else**, plus the export-side checks that `tools/build_release.py` already runs (`check_pack_required.py`, `check_pack_load.py`, `check_b9_assets.py`, and the Linux `--quit-after` smoke). Every other check is an optional deep check for one area. None of them is required for a release.

## The release gate: tools/smoke/run_smoke.sh

```sh
tools/smoke/run_smoke.sh                       # the gate: ~3 min 12 s, hard cap 6 min, exit 0 = PASS
tools/smoke/run_smoke.sh --only=story,rhythm   # a subset (the world boot is added when a module needs it)
tools/smoke/run_smoke.sh --no-reload           # skip the second process
SMOKE_BREAK=cast tools/smoke/run_smoke.sh      # fault injection, in memory: proves the gate fails (see the script header)
```

How it runs:
- **One boot.** `main.tscn` boots once, headless and offline, at Basic quality, with a temp `XDG_DATA_HOME`.
- **One second process.** The save reload starts as soon as the first process has written the slot files, and builds its own world in parallel. It uses a second temp user dir with copies of those slot files.
- **Output.** Each module prints one `SMOKE PASS|FAIL <module> <seconds> <detail>` line. Failing assertions follow as `SMOKE.check FAIL ...` lines, then a `SMOKE SUITE PASS|FAIL` summary.
- **Logs** go to `build/smoke/<stamp>/{main,reload}.log` and `summary.txt`.
- **Time limits.** Each module has a hard time budget, enforced by the runner in `tools/smoke/smoke.gd`. A script error stops a module after 3 s. The whole suite is capped by `timeout` (`SMOKE_CAP_S`, default 360 s).
- **Script errors** are counted in-process by a `Logger`, per module. Any `SCRIPT ERROR` in either log also fails the suite.
- **Read-only** (docs/TESTING.md). Godot writes only the two temp user dirs, and the runner writes only `build/smoke/`. A run under `tools/with_data_guard.sh` (bwrap read-only mounts plus the hash compare) passes; see docs/CHECKPOINT-suite.md.

| module | budget | typical | covers | ported from |
|---|---|---|---|---|
| scripts | 60 s | 4 s | every game script under `game/` (except addons and web_demo) loads and compiles; main, compact_main and launcher scenes load | new |
| content | 30 s | 1 s | all 303 JSON files parse (JSON-lines too). Quest ids unique; `requires` and `story:` places exist. Story NPCs have dialogue trees. Givers, talk_to, photo requests and cutscene actors/speakers are all among the eight real people (docs/CHECKPOINT-b39-cast.md). Retired NPCs are gone, and no ambient conversation gives a quest. Chain order, requires chain, Knox as the six-stage final chapter. No invented names in mission text, no "Tima". No string states the hop maximum (`/up to 15\|15 hops\|15 jumps\|15 in a row/` across the content JSON plus the ui/explore/content scripts) | check_b39_cast 1-2, check_b35_story data, check_b39_ui rumor/ears |
| charts | 10 s | 0 s | concert charts for 2/3/4 lanes: Easy matches 2.17 exactly; lanes balanced, on authored beats, readable gaps, holds release, no long runs, density | check_b39_rhythm charts |
| title_ui | 75 s | 2 s | title screen, slot rows (picture/placeholder, mode + difficulty, mission + step, day/season/time, bucks + ears, free play time, empty slot). New Game → Story → difficulty (Easy focused, descriptions) → Wardrobe → Start writes the slot with look + level; B goes back at each step; Free play skips the difficulty. Panels fit 1280x800 and a phone in portrait | check_b39_ui title flow |
| boot | 200 s | 60 s | `main.tscn` boots offline: world_ready, rider, content, HUD, lifestyle, world missions, clock | (every check's boot) |
| save_write | 30 s | 1 s | `menus.start_new_game` writes slots 1 (Medium) and 2 (Hard) with the wardrobe look; the game reads the level; `main.save_time` writes bucks, position and clock; writes the expectations for the reload | check_b39_save write |
| district | 45 s | 1 s | District node up and not built on a fresh save; the `district_site_host` group call hides the downtown-model buildings in the ring, absorbs Webster/Calvin (junctions kept), and traffic treats them as closed; restore brings everything back | check_b36_district_api |
| rhythm | 60 s | 5 s | per tier: concert panel with 2/3/4 lanes, buttons, colours, distinct shapes and goal ratio; a scripted run lands every note, passes and restores the world; pass/fail at the goal boundary. | check_b39_rhythm |
| ui_layout | 45 s | 7 s | tip + mission card + toast + Greenville note + journal toast + unlock toast + tutorial all up at once: no two visible transient panels overlap, at least 3 up, at most one notice, at 1280x800, 1920x1080, phone portrait 720x1560 + touch, and phone landscape 1560x720 + touch. The pause Difficulty row shows and changes the level | check_b39_ui game |
| difficulty | 60 s | 1 s | an old save is Easy with 2.17 values; set_level; Hard values. At every tier every story destination resolves, and the tiered ones are dry, free of buildings, level, in the map and connected to the route graph; Medium/Hard pizza stops are farther. Hard pays 1.5x; a mid-mission switch keeps the place and pays the starting tier; SRT World Mission stops per tier | check_b39_difficulty 1-5 |
| story | 60 s | 4 s | every reachable quest's places resolve; next_mission walks the six chapters in order and each grants its ear; story complete opens gigs; journal story rows. Gating after Mike's first shift. All eight stand in town after the story. All 12 World Missions and 20 reachable gigs start and complete (final talk with the real giver) and pay their tier at Easy, Medium and Hard. Cameron's greeting has at most 3 Accepts plus Just chat. Briefings name only real people | check_b35_story chain, check_b39_cast 3 |
| zoo | 30 s | 2 s | lazy: not built away from Cleveland Park, built at the gate with the verified roster, unloaded on leaving | check_zoo |
| stream | 60 s | 46 s | 30 s of real streaming: the rider is carried round a 4.7 km loop (Falls Park → Main St → Court Square → downtown → out west and north to McHan St → east to Cleveland Park → back) with physics, traffic, crowd and clock running. Frames keep coming, the rider never ends up under the ground, the place round the rider finishes loading, no script errors | new |
| geometry | 60 s | 33 s | b47: the Main St downtown core (48 m either side of the centreline, `tools/geometry_audit.gd`). Building volumes (OSM boxes, storefront modules, City model buildings, house / mill kits) do not overlap or stand one inside another, share a facade facing the same way, or leave a 0.72-1.3 m wedge slot; the hero facade skins over their City massing have no culled / inverted wall showing the massing, no coplanar face and no massing proud of the skin; on three Main St tiles no pair of ground layers lies within 1.2 cm beyond the road-ribbon baseline (`GROUND_CAP`). `SMOKE_BREAK=geometry` puts a box inside a City building | new (deep: `tools/audit_geometry.gd`) |
| save_reload (2nd process) | 280 s | 118 s | in a fresh process, Continue on slot 1 and then slot 2 through `main.select_slot` (scene reload + `main.begin`, as a player would) restores each slot's file, bucks, owned, position (< 3 m), difficulty and appearance. The day must match; the hour may drift by what the real load time is worth at the saved hour (≥ 1.5 h allowed) | check_b39_save read |

Measured on this box (40 cores), 2026-10-06: 191, 192, 193, 191, 193 s (five clean runs). The main phase takes ~134 s; the reload phase takes ~120 s, of which ~58 s per slot is the world build.

## Optional deep checks: tools/run_check.sh

```sh
tools/run_check.sh check_b39_cast                 # temp XDG_DATA_HOME, timeout 180 s, log in build/checks/
tools/run_check.sh --timeout=300 check_b35_story  # raise the timeout only for a check known to be slow
tools/run_check.sh --timeout=300 --fps check_b36_district_api   # adds --fixed-fps 60 (takes ~225 s)
tools/run_check.sh --guard check_focus.py         # under tools/with_data_guard.sh
```

Run the deep checks for the area you changed:

| area | checks |
|---|---|
| story, missions, cast | check_b35_story, check_b39_cast, check_b39_difficulty, check_b32_progression, check_b33_missions, check_b37_story, check_handwork |
| rhythm (concert) | check_b39_rhythm, check_b36_stage, check_b38_finale_timing |
| clothes | check_skirt (legs stay under skirts in every clip and ride, near and far; ~30 s), check_b78_wardrobe, check_sunday |
| UI | check_touch_tutorial, check_clipboard_pose, check_b40_tutorial (`-- --touch` exercises the real Android Jump button), check_b39_ui, check_b35_ui, check_b33_deck_ui, check_b36_collection_fit, check_b36_map_close, check_b31_map_pad |
| saves | check_b39_save (multi-process: share `SRS_DATA_HOME`), check_b16_slot_reload |
| starting the game | check_draw_thread (when a Steam Deck restarts once and when the drawing thread is switched off), check_b84_terrain_startup, check_startup_loading, check_pipeline_seed |
| world, geometry | audit_geometry.gd (b47: ranked overlaps / skins / ground z-fights / colliders with coordinates; `cd game && godot --headless --path . -s res://../tools/audit_geometry.gd -- [--city] [--build-cache]`, ~3 min, report in build/b47/geometry/audit.json), check_b39_world, check_b38_bridges, check_b36_crossings, check_b36_landmark_gaps, check_world (slow: `--timeout=900`), check_spawn_dry (`--timeout=900`, ~460 s), game/district/tests/check_npc_dry.gd (`--timeout=300`), check_terrain |
| district | game/district/tests/check_b36_district.gd (`--timeout=300`), check_b36_district_api (`--timeout=300 --fps`) |
| perf | check_nearby_scenery (tile canopy order and two-sided gateway), check_startup_loading, check_perf.sh, check_low_cadence, check_foliage_low, check_tree_popin (timings belong on the Mac; see docs/CHECKPOINT-b39-perf.md) |
| data, generators | check_content.py (data/ sources vs the shipped game/data/content copies, plus schema), check_b32_lore.py, check_focus.py, check_osm_sandbox.sh, dry_run_build.sh (never a real build; docs/TESTING.md) |

### The Party check list (b93)

`python3 tools/run_party_checks.py [-j 4] [--out=build/...tsv] [--only=a,b]` runs every check in `tools/party_checks.txt`
(one per line, optional `run_check.sh` options after the name) through `run_check.sh` and writes a truth table
(check, status, exit code, PASS / FAIL / SCRIPT ERROR lines, seconds, log). It is not the release gate. A file whose
first 15 lines carry a marker is reported as SKIP with the marker's reason instead of being run:

- `# SRS-CHECK: peer - run by tools/<runner>.py` — one side of a two-process ENet check; the runner is listed instead.
- `# SRS-CHECK: fixture - ...` — a base other checks extend (it exits 2 when run directly).
- `# SRS-CHECK: input - ...` — verifies the output of a bake or run it is handed (needs arguments).

Add the marker right after the `extends` line (or the shebang). Last full run: `build/b93/party-night/truth-after-cleanup.tsv`.

`tools/check_all.sh` is archived. It was the old 30-step suite (~20 min, with a 3600 s world step), it hadn't been run since b35, and several of its steps fail on retired content. `with_data_guard.sh` and `data_guard.py` stay, for running any check guarded.

## Inventory

Every `tools/check_*` and `tools/render_*` as of 2026-10-06 (232). The status and evidence come from a read-only sweep: retired ids, missing methods or files, and compile errors. Runtime comes from build logs (`HITCH t=` is roughly seconds since start; otherwise log mtimes or checkpoint notes; "?" means unknown).

Status:
- **KEEP-DEEP**: valid, optional.
- **RELEASE-EXPORT**: run by build_release.py.
- **RENDER**: stills, not assertions.
- **WEB/NET**: browser or network targets.
- **ARCHIVED**: moved to `tools/archive/` (still in git; `git mv` back if revived), with the original status in brackets.

Recurring causes in the archive:
- **The b39 cast change.** Givers were reduced to the eight real people, and June, Nell, Kit, Coach Lena and the rest were removed.
- **The b39 rhythm rewrite.** Parade calls changed to `trick(index)`.
- **The compile-time preload trap.** A check that preloads `ground_ray.gd`, `main.gd`, `content.gd` or `player.gd` fails with "Identifier not found: ControllerUI", because since b36 the chain reaches `passive_cam.gd`, which uses the autoload. Load game scripts at runtime (`load()` in `run()`) instead.
- **One-off public-patch reconstructions** from `/tmp` fixtures that no longer exist.

Data drift found along the way (not check bugs, left for the owners):
- `data/activities/quests.json` and `data/npc/npcs.json` were not re-synced after b39. Fixed in the b39 fixup (docs/CHECKPOINT-fixup.md): data/ matches the shipped copies again and `check_content.py` is back in tools/ and checks the sync. `check_world_missions.py` stays archived (it asserts 10 World Missions and Coach Lena).
- **Preload scan (b39 fixup, 2026-10-07).** Every `tools/*.gd` (250) was started for 25 s under the data guard. Only `repro_college_heightmap.gd` still hit the ControllerUI trap; it now `load()`s ground_ray.gd in `_initialize` and runs. (`b27_content_probe.gd` shows the error too when started on its own, but it is a helper that check_b27_story_guidance `load()`s at runtime, where it compiles fine.) `probe_west_mcdowell_pixels.gd` had an unrelated type-inference parse error, also fixed. Sample of 10 through run_check.sh: check_b19_locomotion, check_b27_story_guidance, check_b28_batting, check_community, check_festival_closure, check_traffic_spacing and repro_college_heightmap PASS. Three start but fail for real reasons: **check_traffic** (`overlap FAIL 39 overlapping footprint samples (3 pairs) after 20 s warm-up`), **check_crowd** (perf budgets: 3.06 ms/frame crowd logic, 4.61 ms downtown, measured with 10 Godot processes running at once, so not a clean timing; it also needs more than 300 s), **check_b35_integration** (still running at 300 s; it took ~317 s in b35).
- `check_zoo_footprint.py`: the zoo gate is at x=1177.4 in `zoo.gd` and 1176.1 in the landmark data.
- `check_business_names.py`: hash mismatch on `food_truck`.
- `check_b32_lore.py`: the same source/game data mismatch.

| check | round | covers | status | reason / superseded by | runtime |
|---|---|---|---|---|---|
| check_activities.gd | core | q_first_wheels via June dialogue, meal, hammock, bus, BCycle, wardrobe | ARCHIVED (stale) | No dialogue gives q_first_wheels now (Cameron's); still talks to june_okafor/bev_tolliver. check_all step | ~240s (HITCH t, b36) |
| check_airport.gd | core | KGMU airliner states, taxi route, runway lights on a flat stub | KEEP-DEEP | Every airport.gd member it uses exists; no NPC/quest dependency; nothing later covers it | ? (no world build, seconds) |
| check_all.sh | core | Old full headless suite under data guard, ~30 steps, net/osm opt-in | ARCHIVED (stale) | Old suite, not run b36-b39: content.py fails (62 problems post-b39); ui, focus_cache, first_five also fail; KNOWN=jank | ~20m (HANDOFF doc); world step 3600s timeout |
| check_assets.gd | core | glb bones, clips and nodes for v1/v2 kits (via check_assets.sh) | KEEP-DEEP | Paths and V1 sha256 still check out; .sh runs --check only since b36. check_all step | ? (with godot --import, minutes) |
| check_assets.sh | core | V1 asset hashes, texture --check tools, clean godot --import, check_assets.gd | KEEP-DEEP | check_all assets step; V1_SHA256SUMS match now; dedupe/texture tools run --check only | ? (full --import; minutes) |
| check_audio.gd | core | bus layout, streams, ambience mix, water, birds, music pool/rotation | KEEP-DEEP | music.gd static API it tests still exists; last full PASS predates b37 music rework. check_all step | ? (~1-2m est.) |
| check_b16_browser.py | b16 | Playwright web3 build: animation-only reading, independent save slots | WEB/NET | Chromium vs build/b6-web-three (Three.js web3; target exists, parity on hold) | ? |
| check_b16_gameplay.gd | b16 | slot migration, mode modal, sprint stamina, pause tabs, actions, BCycle rental | ARCHIVED (stale) | expects ConfirmationDialog from confirm_title (now in-tree panel; [0] errors); ITEMS[0] is Wheelie, not Read a book | ? |
| check_b16_slot_reload.gd | b16 | in-process slot switch reloads fresh world, wallet isolation, position | KEEP-DEEP | no retired refs found; overlaps check_b39_save (fresh-process reload) | ? |
| check_b18_guidance.gd | b18 | next-chapter guidance after Mike, waypoint, HUD yields to menus | ARCHIVED (superseded) | check_b35_ui: asserts guide.card visible after one tick, but b35 peek card fades in from hidden | ? |
| check_b19_concert.gd | b19 | Steve concert enter/cancel/pass/fail, location restore, guidance | ARCHIVED (stale) | asserts audience==18 (now 22) and World hidden; superseded by check_b36_stage + check_b39_rhythm | ? |
| check_b19_locomotion.gd | b19 | rider rig gait foot slip, bone lengths, LOD, player gait | KEEP-DEEP | locomotion.gd preload has no autoload chain; rider glbs present | ? |
| check_b19_story_sites.gd | b19 | story site contact/interaction ground checks | ARCHIVED (stale) | compile error: preload ground_ray.gd -> passive_cam.gd -> ControllerUI (as chk-b28_neighborhood.log) | ? (fails at compile) |
| check_b20_gameplay.gd | b20 | Reedy store, conversation camera, concert note scoring/end | ARCHIVED (stale) | asserts concert notes.size()>300 (gentle chart now 156), strike(note.lane); store/talk covered by b26/b32 | ? |
| check_b20_reedy.gd | b20 | Reedy Rides Washington entrance support, clearance, entry opens store | ARCHIVED (superseded) | check_b26_store_shortcut checks entrance arrival, ground support and store open; only capsule clearance extra | ? |
| check_b21_houses.gd | b21 | prints house kit doors near Alta Vista daycare | KEEP-DEEP | authoring probe only (prints, no assertions); world kits/house_catalog still exist | ? |
| check_b21_parade.gd | b21 | parade question panel, cue scoring, trick unlock, restore | ARCHIVED (stale) | uses parade ui.cues/strike(kind), removed in b39 rewrite; superseded by check_b39_rhythm | ? |
| check_b21_polish.gd | b21 | units, helmet colours, cast hair/skin, lore suppression, routes, director skip, daycare | KEEP-DEEP | passed b32 sweep (0 failures); cast ids and daycare_mchan still valid | ~65s (HITCH t) |
| check_b22_captions.gd | b22 | cutscene caption/footer layout across phone/landscape/Deck sizes | KEEP-DEEP | director caption/subtitle/skip/lower/upper/finish all exist; no retired refs found | ? |
| check_b22_patch.gd | b22 | patcher.reconstruct on generated valid/invalid PCK patch cases | KEEP-DEEP | driven by check_b22_patch.py (writes /tmp cases); patcher.reconstruct still exists | ? |
| check_b22_patch.py | b22 | builds real 2.4->2.5 PCK binary patch plus rejected recipes, runs .gd | KEEP-DEEP | inputs exist in /mnt/data_pool releases 2.4.0/2.5.0; only binary-patch test (check_updater does ZIP overlay) | ? |
| check_b22_scenes.gd | b22 | parade cues with holds, trick unlock, restore, orphan leak | ARCHIVED (stale) | uses parade ui.cues/strike(kind)/release_trick (removed b39); superseded by check_b39_rhythm | ? |
| check_b22_site_probe.gd | b22 | prints tree instances near underpass (-38,-27) with surface heights | KEEP-DEEP | diagnostic probe only, no assertions; world_builder APIs still exist | ? |
| check_b23_cards.gd | b23 | info card auto-minimize dot, archive, mission guide minimize | ARCHIVED (stale) | uses cards.dot, guide.dot, guide.minimized (removed b35; info_cards has no dot) | ? |
| check_b23_public_patch.gd | b23 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b23-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b23_routes.gd | b23 | road_guidance long route path size and update time | KEEP-DEEP | road_guidance thread/points/path/remaining/update all exist | <10s (est) |
| check_b23_swim.gd | b23 | swim/tread/dive clips on rigs, player water anim selection | KEEP-DEEP | rider glbs and water_motion.gd present; player.gd loaded at runtime | ? |
| check_b24_core.gd | b24 | slot delete confirm, touch prompt adaptation, photo mode hide-subject | ARCHIVED (stale) | expects focus "Keep this slot"; delete confirm now focuses Back footer (menus.gd:555); slots in check_b39_ui | ? |
| check_b24_guidance.gd | b24 | mission peek card, road arrows, concert sustains, parade cues, world spots | ARCHIVED (stale) | calls removed mission_guide._update_road_arrows, ui.MIN_NOTE_GAP, parade cues/release_trick; hung in b35 pre-check (143) | ~52s then error/hang (HITCH t) |
| check_b24_presentation.gd | b24 | slot/photo UI fit screenshots, mission guide still | ARCHIVED (stale) | sets guide.minimized/collapse_after (removed b35); superseded by check_b35_ui/check_b39_ui | ? |
| check_b24_public_patch.gd | b24 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b24-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b24_world_missions.gd | b24 | world mission plan/stencil/echo/route activities, save/reload, practice | KEPT (stale; base class) | Its own run() is stale (expects 6 World Missions, now 12), but check_b28_batting.gd extends it, so it stays in tools/. Do not run it alone. | ? |
| check_b25_concert.gd | b25 | gentle chart spacing, 2 lanes, pad aliases, holds, 40% goal | ARCHIVED (superseded) | check_b39_rhythm covers 2/3/4-lane tiers and Easy chart; 2-lane asserts only hold on Easy | ? |
| check_b25_public_patch.gd | b25 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b25-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b26_public_patch.gd | b26 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b26-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b26_store_shortcut.gd | b26 | pause Visit Reedy Rides travel, arrival, restrictions, interior exit | KEEP-DEEP | passed b32 sweep (0 failures); no retired refs found | ~59s (HITCH t) |
| check_b27_activity_data.py | b27 | authored spatial puzzles, non-quiz migration, story gating (data) | ARCHIVED (stale) | fails now: asserts world missions have 6 steps (3 exceptions); new q_world_springer_cleanup; layouts retired b30. b35 gate | <1s (run) |
| check_b27_gear_photo.gd | b27 | gear upgrades and photo lens/tripod flow | KEEP-DEEP | passed b32 sweep (0 failures); no retired refs found | ~58s (HITCH t) |
| check_b27_layout_rules.gd | b27 | tabletop layout puzzle validity against saved solutions | ARCHIVED (stale) | no "layout" steps since b30; q_knox_district bonus key missing from build/b27-worldqa/layout-solutions.json | <10s (est) |
| check_b27_missions.gd | b27 | world mission givers, activities, routes (b24 actual-host helpers) | ARCHIVED (stale) | header RETIRED 2026-10-06: uses removed givers (mira_sutton, devon_pratt, kit_morales...); superseded by check_b39_cast | ~65s then hangs (124, b39 release) |
| check_b27_public_patch.gd | b27 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b27-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b27_story_guidance.gd | b27 | stub-host chapter order, gig gating, finale, completion text | KEEP-DEEP | order Mike-Steve-Shannon-Mary-Tina-Knox matches b39; cleanville gating satisfied; exit 0 in b36 | <10s (est) |
| check_b27_wildlife_photo.gd | b27 | reedy_field_notes bird/rabbit photo capture advances steps | KEEP-DEEP | quest steps and story places (cleveland_meadow/shade) still match | ? |
| check_b28_batting.gd | b28 | batting round intro/cancel/resume/pass/fail/replay persistence | KEEP-DEEP | mission_batting API intact; fixture injects batting spec into a story quest | ? |
| check_b28_corners.gd | b28 | Falls Park: no gap where the falls model and the city's ground meet, walked over by a capsule | KEEP-DEEP | rewritten for the December 2026 park (the old perimeter bank is gone); PASS 12-22 | ~40s |
| check_b28_fluor_surface.py | b28 | Fluor Field turf triangles in clipped tiles, no depth fighting | KEEP-DEEP | PASS tonight (read-only data check) | <1s (run) |
| check_b28_geometry.gd | b28 | probes jank-retest points: visible surfaces vs collision, holes | KEEP-DEEP | diagnostic probe, no assertions; writes build/b28-qa/visible-contacts.json | ? |
| check_b28_hole.gd | b28 | probes park_1 terrain hole neighbours and contact | KEEP-DEEP | diagnostic probe, no assertions; writes build/b28-qa/visible-contacts.json | ? |
| check_b28_neighborhood.gd | b28 | Cleanville / Reedy Relay neighbourhood missions, stops, render | ARCHIVED (stale) | Identifier not found: ControllerUI compile error (preload ground_ray->passive_cam); 124 in b39 release, base too | ~92s then hangs (124) |
| check_b28_polish.gd | b28 | dialogue layout/scroll, blocked bike coast, event card blocking, book action | KEEP-DEEP | no retired refs (ITEMS[4] is Read a book; q_cleanville is a dummy key) | <15s (est) |
| check_b28_public_patch.gd | b28 | one-off Android patch reconstruct from /tmp fixture | ARCHIVED (superseded) | needs /tmp/srs-b28-patch-case.json (gone); same reconstruct as check_b22_patch | <10s (est) |
| check_b30_games.gd | b30 | in-world mission games: hop, tricks, build for world missions | ARCHIVED (stale) | header RETIRED 2026-10-06: invented givers removed; superseded by check_b39_cast | ~100s (HITCH t) |
| check_b31_map_pad.gd | b31 | Steam Deck map reticle, keyboard search, A/B layers | KEEP-DEEP | passed b32 sweep (23 assertions, 0 failures); no retired refs found | ~87s (HITCH t) |
| check_b32_lore.gd | b32 | first-steps walkthrough, lore notes, side-quest guidance, journal, lore cards | KEEP-DEEP | passed b32 sweep (49/0); only uses kept quest/npc ids | ~79s (HITCH t) |
| check_b32_lore.py | b32 | every quest teaches sourced history; lore cards cite URLs | KEEP-DEEP | PASS again after the b39 fixup re-synced data/ (163/167 steps sourced). b35 gate | <1s (run) |
| check_b32_progression.gd | b32 | gear, upgrades, snack buffs, unlock rules, collection screen | KEEP-DEEP | b39 release run 105/0 (first run exit 1, then 0) | ~85s (HITCH t) |
| check_b33_deck_ui.gd | b33 | Steam Deck 1280x800 pad focus, B-close, text size, clipping | KEEP-DEEP | rerun in b39 UI regression 174/0; info.minimized is InfoCards, still exists | ~80s (HITCH t) |
| check_b33_geometry.gd | b33 | Main St bollards gone, Furman College Way walkable, guidance graph | ARCHIVED (stale) | const preload ground_ray.gd -> passive_cam.gd (ControllerUI): compile error under -s | ? (fails at compile) |
| check_b33_guide.gd | b33 | guide arrows calm: no jumps/pops/re-solve flip-flop on stub ground | KEEP-DEEP | mission_guide members it uses exist (_build_road_arrows, _tick_arrows, road_arrows) | ~10s (est, no world) |
| check_b33_missions.gd | b33 | missions end once, victory card, no restart, journal log | KEEP-DEEP | june_okafor only as ambient coffee gift; 91/0 in b39 (pre-cast); b35 gate | ~96s (HITCH t) |
| check_b33_shaders.gd | b33 | night-window, hero glass, guide arrow shaders compile and draw | KEEP-DEEP | GPU-only (Mac Metal) smoke render; shader paths exist; always exits 0 | ? (short, Mac) |
| check_b34_cutscenes.gd | b34 | new game opening over loading screen, world beats, story cutscenes | ARCHIVED (stale) | header RETIRED 2026-10-06: opening actor june_bell removed (now cameron_campbell); superseded by check_b39_cast. b35 gate | ~102s (HITCH t) |
| check_b34_flicker.gd | b34 | night bike ride: arrow/lamp remaps, light budget, camera judder | KEEP-DEEP | world_builder/guide/player fields exist; no recorded run (unverified) | ? |
| check_b34_lamp_pool.gd | b34 | lamp pool keeps lights, fades, respects budget cap | KEEP-DEEP | lamp_pool/_retarget/_keep_served/_fade_pools exist in world_builder | ~10s (est, no scene) |
| check_b35_explore.gd | b35 | ears hops, Ear Keeper, secrets, golden rabbit, race, glide | KEEP-DEEP | b39 release 57/0 (124 at default timeout, passed with longer); b35 gate | ~800s (HITCH t); 124 at default timeout |
| check_b35_integration.gd | b35 | wave clip, ears purchase, overlook, Falls Tower roof, race rabbit | KEEP-DEEP | b35 gate 30/0; members exist; starts (b39 fixup) but still running at 300 s: use `--timeout=600` | ~317s (HITCH t) |
| check_b35_story.gd | b35 | chapter order, Knox final, ears grants, gig gating, finale | KEEP-DEEP | updated for b39 cast; release gate b35-b39 (84/0 in b39) | ~120s (HITCH t) |
| check_b35_ui.gd | b35 | contextual HUD, mission peek card, map card, info cards, stamina arc | KEEP-DEEP | b35 gate; one known failing assertion (secrets markers from group), same on old code | ~64-76s (HITCH t) |
| check_b36_collection_fit.gd | b36 | Collection panel/tabs fit every screen size, LB/RB cycles tabs | KEEP-DEEP | --touch 36/0, desktop/Deck 48/0 (b37-ui); open_collection, cycle_tab exist | ~62s (HITCH t, Mac) |
| check_b36_crossings.gd | b36 | trail/road crossings z-fight, steps, kerbs on built world | KEEP-DEEP | report tool, not a gate: exit 0 unless nothing measured; used by render_b36_crossings | ? |
| check_b36_crowd_zones.gd | b36 | Crowd exclusion zones clear NPCs/traffic, restore after | KEEP-DEEP | 0 failures (b36-fixes); Crowd.set_exclusion_zone exists | ~127s (HITCH t) |
| check_b36_district_api.gd | b36 | world_builder district clear/restore cars, lamps, buildings, roads | KEEP-DEEP | PASS 13/13 again (b39 fixup): the b37 keep ring had emptied the site's lot, a regression fixed in world_builder (188 cars in the ring). Smoke module district ports the API parts. | ~225s (run) |
| check_b36_fixes.gd | b36 | far wave LOD, cutscene traffic hide, collection tabs, home pin | KEEP-DEEP | 12/0 (b36-fixes, wardrobe docs); home_marker, collection providers exist | ~108s (HITCH t) |
| check_b36_home.gd | b36 | home lot, key, purchases, placement, save/load, rating, trophies | KEEP-DEEP | 83/0 Linux (b36-home); header run line points at old res://home/tests path | ? |
| check_b36_landmark_gaps.gd | b36 | landmark slabs floating over terrain with rider-sized gaps | KEEP-DEEP | exits 1 on 5 known pre-existing gaps (b39-world: no new gaps) | ? |
| check_b36_main_arch.gd | b36 | S Main arch headroom, bank paths clear, deck at street level | KEEP-DEEP | 0 failures; terrain S_MAIN_ARCH* and falls_district _s_main_arch still exist | ~89s (HITCH t) |
| check_b36_map_close.gd | b36 | map closes with B/LB/Start/Esc/M in every state | KEEP-DEEP | 0 failures (b39-ui doc); map_block_reason, close_pause exist | ~61s (HITCH t) |
| check_b36_seasons.gd | b36 | seasonal events, decor, stamps, shortcuts, zip line, BCycle | KEEP-DEEP | b36: seasons 83/0, shortcuts 121/0, indoors 20/0; no retired ids | ~15m (559s + 301s + 65s modes) |
| check_b36_social.gd | b36 | friendship hearts, gifts, photo requests, album, providers, save | KEEP-DEEP | updated for b39 cast (Liberty photo to Knox); 76/0; ambient NPCs only | ~69s (HITCH t) |
| check_b36_stage.gd | b36 | TD Stage concert: LB encore, map lock, deck/columns, passing score | KEEP-DEEP | matches b39 concert_track (boost on LB, Easy goal .40, audience 22); 28/28 | ~85s (HITCH t) |
| check_b37_audio.gd | b37 | one audible music source, crossfades, priorities, demolition sfx | KEEP-DEEP | b37 release gate PASS (build/b37/chk-audio.log) | ~5s (HITCH t) |
| check_b37_framing.gd | b37 | cutscene camera framing for every world line plus finale tour | KEEP-DEEP | b37 gate 39/0 (and b38); iterates cutscenes generically | ~370-460s (HITCH t) |
| check_b37_story.gd | b37 | jetpack waits for final chapter; accept/finish skip dialogue tree | KEEP-DEEP | june_okafor only ambient chat; q_jetpack_licence needs q_knox_district; 12/0 in b37 | ? |
| check_b38_bridges.gd | b38 | no traffic edge leaves bridge decks sideways; arch deck clean | KEEP-DEEP | b38 release gate PASS; b39-world PASS after bakes | ~3s (HITCH t) |
| check_b38_finale_timing.gd | b38 | finale shot timing and black gaps; Mac --frames jpg sequence | KEEP-DEEP | b38 release gate PASS headless (12/12 shots); --frames needs Mac Metal | ~183s (HITCH t) |
| check_b39_cast.gd | b39 | only eight real givers; no invented names; missions at all tiers | KEEP-DEEP | b39 release gate 40/0 | ~68s (HITCH t) |
| check_b39_difficulty.gd | b39 | Easy/Medium/Hard places, rewards, mid-mission change, SRT ride | KEEP-DEEP | b39 release gate 53/0 | ~65s (HITCH t) |
| check_b39_rhythm.gd | b39 | concert lanes per difficulty tier | KEEP-DEEP | b39 release gate exit 0 (114/0) | ~71s (HITCH t) |
| check_b39_save.gd | b39 | title new game -> save -> fresh-process reload restores state | KEEP-DEEP | b39 release; read2 FAIL slot 2 day/hour drift (tolerance too tight) | ~4m (write ~120s + 2 reads ~61s) |
| check_b39_ui.gd | b39 | rumor gone, slot rows, new-game flow, wardrobe, tips, HUD stacking | KEEP-DEEP | b39 release gate exit 0 (92/0) | ~138s (HITCH t) |
| check_b39_world.gd | b39 | Unity Park open lawns, SRT Falls-Unity walkable every 1 m | KEEP-DEEP | UNITY PASS (b39-world); SRT part lists unrailed edges, none blocked | ? |
| check_b6_routes.gd | b6 | player-capsule clearance through road bridges over the trail | ARCHIVED (superseded) | byte-identical to check_b7_routes apart from b6-qa output path and label | ? |
| check_b7_assets.py | b7 | critical imported assets and native bootstrap inventory in a pack | ARCHIVED (superseded) | check_b9_assets.py is the same plus b9 stills/cloud deck, and is the one build_release uses | ~1s (est) |
| check_b7_guardrails.gd | b7 | Liberty/span bridge edge rails block a capsule, both ends of the Liberty Bridge are open | KEEP-DEEP | uses liberty.gd guards(); PASS 12-22 | 8s |
| check_b7_native.gd | b7 | quality save, McHan house, Falls Tower colours, Unity bridges, Falls stairs | ARCHIVED (superseded) | check_b8_native is the same script plus garden, tent and lifestyle asserts | ? |
| check_b7_routes.gd | b7 | capsule clearance on bridge/trail crossings and S Main underpass | KEEP-DEEP | world_builder APIs and path_grade.json main_st_srt exist; writes build/b7-qa/routes.json | ? |
| check_b7_ui.gd | b7 | early New Game collision gate, map pin rejection, photo hide-player | KEEP-DEEP | title_ui, begin_pending, _set_pending, pin_card, _set_hide_player all present | ~1.5m (est) |
| check_b8_main_st.gd | b8 | bike drives N/S Main St lanes without snagging | KEEP-DEEP | _move_with_curb_step, ground_y and stream exist; writes build/b8-qa | ? |
| check_b8_native.gd | b8 | McHan, garden beds, market tents, Unity guards, Falls stairs, lifestyle | KEEP-DEEP | all members exist (FallsDistrict._lw/plan, _span_deck_top, mchan_4) | ? |
| check_b9_art_pack.py | b9 | b9 loading-still imports in a pack match staging bytes | KEEP-DEEP | manual pack check, not called by build_release.py; inputs (ui/loading/b9_*) exist | ~1s (est) |
| check_b9_assets.py | b9 | critical imported assets and exact native bootstrap inventory in a pack | RELEASE-EXPORT | called by tools/build_release.py (android-assets.log); passed b39 release | ~1s (mtimes) |
| check_b9_browser.py | b9 | deployed threaded Godot web export, cross-origin isolation, audio | WEB/NET | playwright vs https://srs-b9.test default; Godot web export not shipped in b3x releases | ? |
| check_b9_routes.gd | b9 | trail clearance within 34 m of Unity west bridge | KEEP-DEEP | landmarks.unity_park_bridge_west and ground_y still valid; narrow scope | ? |
| check_b9_signs.gd | b9 | Main St signal labels face outward, single-sided, "Main Street" | KEEP-DEEP | _main_signal_emit still adds front and rear Label3D from the spec text | ? (seconds) |
| check_b9_travel.gd | b9 | scored vs free-play travel rules, cancel, async teleport reveal | KEEP-DEEP | _travel_allowed, _travel_open_xz, ring_progress, _travel_cover exist | ~1.5-2.5m (est) |
| check_bike_taxi_exit.gd | core | leaving a Bike Taxi lands on collider-backed ground | ARCHIVED (stale) | const preload ground_ray.gd -> passive_cam.gd (ControllerUI): compile error under -s | ? (fails at compile) |
| check_bus.gd | core | Greenlink board radius, moving-bus refusal, footprint push-out | KEEP-DEEP | bus_at, bus_dist, bus_footprints, BUS_BOARD_R, _bus_box_out exist; passed 09-29 | ~2s (mtimes) |
| check_business_names.py | core | shipped business lettering vs real-world source records | KEEP-DEEP | currently FAILS: sha256 mismatch on food_truck asset (manifest drift, not retired API) | <1s (run) |
| check_camera.gd | core | third-person cam distance/pitch, touch stick, spring arm, no proxy cam | KEEP-DEEP | fixed in b36 (TOUCH loaded at runtime), PASS 2026-10-05. check_all step | ~95s (HITCH t) |
| check_city_contacts.gd | core | re-walks retest_jank contacts on the built city (report tool) | KEEP-DEEP | needs --source retest.json and --report; companion to check_jank | ~94s (HITCH t) |
| check_community.gd | core | community garden crops, litter, requests on a stub host | KEEP-DEEP | community.gd and community_rules.gd members exist; preload chain autoload-free | ? (seconds) |
| check_compact_chunks.gd | core | compact_main.tscn chunk streaming and preload ring | ARCHIVED (stale) | tests retired compact_main proving scene (main_scene=main.tscn; nothing references it since 09-28) | ? |
| check_content.py | core | data/npc, activities, neighborhoods, spots schema validation, plus data/ vs game/data/content sync | KEEP-DEEP | restored from the archive in the b39 fixup: b39 cast rules (no dialogue give_quest rule, orphaned quest-branch nodes are NOTEs, 55 NPCs / 44 quests, hair bun/afro) and a sync block. ALL OK | <1s (run) |
| check_crowd.gd | core | ambient mix, bells, sidewalks, cars, Bike Taxi fare, trolley, crowd perf | KEEP-DEEP | june_okafor/priya used only for outfit_style; perf PASS in b36, perf FAIL in the fixup's loaded run (see the scan note). Needs `--timeout=420` | ~5m (mtimes 09-29) |
| check_crowd_route.gd | core | sidewalk turn and furniture avoidance on Low/High | ARCHIVED (stale) | preload crowd.gd -> content.gd -> ground_ray -> passive_cam (ControllerUI) + PerfTelemetry: compile error | ? (fails at compile) |
| check_detail_bubble.gd | core | #143 collider/visual split on one downtown model | KEEP-DEEP | _dt_add, _dt_detail, dt_tiles, set_detail_bubble exist | ? (seconds) |
| check_detail_city.gd | core | #143 full-world detail bubble transition keeps colliders | KEEP-DEEP | _detail_mm_live, dt_detail_shown and stream exist | ? (full world build) |
| check_detail_modes.gd | core | detail radius contracts only for transit/fast wheels | ARCHIVED (stale) | const preload main.gd -> ControllerUI: compile error under -s | ? (fails at compile) |
| check_detail_multimesh.gd | core | #143 deferred visual multimesh tile, no city build | KEEP-DEEP | _detail_mm_update, _mms_emit, _multimesh exist | ? (seconds) |
| check_downtown_geometry.gd | core | downtown footprints, Eugenia bridge, walk quads, surface heights | KEEP-DEEP (b93) | passes since the b93 deck pads (terrain.gd DECK_PADS: no ground above a deck; was the Terrain3D collider over the Eugenia Duke bridge's west end); run_check.sh gives it 900 s by itself (150 s idle, slower under load). Companions: check_b93_deck_crossings (the real Player over 11 decks, --timeout=1700), the deck audit in check_b93_world_polish | ~150s |
| check_economy.gd | core | time trial, buying bikes, tunnel stash, statue photos, delivery, fast travel | KEEP-DEEP | PASS 2026-10-05; b39 changes don't touch these paths. check_all step | ~206s (HITCH t) |
| check_env.gd | core | sun curve, day length, stars/moon, fog, quality tiers | KEEP-DEEP | PASS in b36 check_all run. check_all step | ~62s (HITCH t) |
| check_events.gd | core | festival calendar, fireworks, Ice on Main, rule spot checks | KEEP-DEEP | PASS 2026-10-05. check_all step | ~5s (HITCH t) |
| check_falls_benches.gd | core | Falls benches, RiverPlace terraces, Wyche arcade, River St bridge on real DEM | KEEP-DEEP | PASS in b36 (49 -> 0 failures). check_all step | ~3s (HITCH t) |
| check_falls_district.gd | core | Falls Park plan: four raised paths, one stair, bridge landings on the deck's height, slabs, walls and rails built and solid | KEEP-DEEP | rewritten for the December 2026 park; PASS 12-22 | 15s |
| check_reedy.gd | core | The falls as drawn and as solid agree with falls_field.bin: ground, stones, water levels, every path laid, dry, not buried, not floating, no ditch where two meet; where one can swim, wade and get out again | KEEP-DEEP | new, December 2026. Run after every change to falls_2026.py, falls_paths_2026.py or falls_planting_2026.py; PASS 12-22. Other scripts extend it as a stage (stage(), city(), rider(), go()) | 30s |
| check_fishing.gd | core | Fishing: every animal and find of fish.json has its words, its model, its picture and a time and place in which it can bite; no real person says a line; a save without `fishing` gets one; Frank's five fences stand dry beside water; a whole visit by button presses (borrow, cast, bite, pull, card, let go, leave, back on the bike); silent while carrying a delivery | KEEP-DEEP | new, December 2026. Run after changes to interact/fishing, fish.json, reedy_field or the banks; PASS 12-22 | 155s |
| check_liberty.gd | core | Liberty Bridge: deck meets the paths at both ends, rails hold a body on both sides whether or not the model is loaded, crossed both ways by input, far model has the same shape | KEEP-DEEP | new, December 2026; PASS 12-22 | 20s |
| check_falls_y_closed_rect.gd | core | Falls height sampler over whole closed footprint (report) | KEEP-DEEP | needs --out; world.falls and falls_y exist | ? |
| check_fast_travel_spawns.gd | core | named fast-travel hubs land on open collider ground | ARCHIVED (stale) | preload ground_ray.gd -> passive_cam (ControllerUI): compile error; check_spawn_dry covers hubs | ? (fails at compile) |
| check_festival_closure.gd | core | festival closes Main St to cars, trolley, buses, parked cars, then reopens | KEEP-DEEP | preloads only crowd/geo.gd; content/world loaded at runtime; PASS 09-29 | ~2m (mtimes) |
| check_first_five.gd | core | scripted first five minutes from title to Cafe | ARCHIVED (stale) | harness presses Story but b39 shows difficulty picker then Wardrobe, begin() never runs; 7 FAILs b36. check_all | ~60m (HITCH t=3575); one stuck run 22 h |
| check_flyball.gd | core | Fly Ball catch +60, miss +0, game-night bonus | KEEP-DEEP | fly minigame unchanged in b39. check_all step | ? (~1.5-3m est) |
| check_focus.py | core | v3 focus/export guard, no Godot | KEEP-DEEP | check_all step; PASS tonight; write=False since b36 | ~7s (run) |
| check_focus_boundary.gd | core | live boundary turnback and themed HUD guard | ARCHIVED (stale) | const preload main.gd (and player.gd) -> ControllerUI: compile error under -s | ? (fails at compile) |
| check_focus_cache.gd | core | focus.gd index vs Shapely fixture parity | KEEP-DEEP | valid, but check_all step FAILS on stale data/geo/focus.geojson (source_mismatch=58) | ~1s (HITCH t) |
| check_focus_park42_ridge.gd | core | WP0 ridge repair beside SRT bridge west of Unity | KEEP-DEEP | PASS in b36 check_all run. check_all step | ? (seconds) |
| check_focus_terrain_extent.gd | core | Terrain3D support at Travelers Rest focus edge | KEEP-DEEP | PASS in b36 check_all run. check_all step | ? (seconds) |
| check_focus_terrain_triangle.gd | core | saddle/Main St contacts match the rendered terrain triangle | KEEP-DEEP | PASS in b36 check_all run. check_all step | ? (seconds) |
| check_foliage_lod_cells.gd | core | near tree LODs batch in 64 m cells, far cards 128 m | KEEP-DEEP | _mm_build, _mms_emit, _specs exist; willow_oak_mature.glb present | ? (seconds) |
| check_foliage_low.gd | core | Low tier picks authored _low trees; ps2 trees near mesh | KEEP-DEEP | _tree_near_mesh, trees_legacy, ps2/tree_meta.json exist | ? (seconds) |
| check_foundation_patch.gd | core | one 12 m pad terrain patch, one batched region body | KEEP-DEEP | PASS in b36 check_all run. check_all step | ? (seconds) |
| check_foundations.gd | core | foundations.gd planner rules (grade, street edge, pad) | KEEP-DEEP | PASS in b36 check_all run; pure planner. check_all step | ? (seconds) |
| check_godot_http.py | core | single-thread Godot web export on a LAN HTTP origin | WEB/NET | needs serve.py and a LAN origin; Godot web export not shipped in b3x releases | ? |
| check_godot_https.py | core | deployed threaded Godot web export, isolation, audio | WEB/NET | default https://bmeares.com/greenville; web build abandoned, not in releases | ? |
| check_interact.gd | core | swim, glide, Three Parks Loop, nuts, photo mode, bench time, spotting | KEEP-DEEP | PASS 2026-10-05; interact/ untouched in b39. check_all step | ~152s (HITCH t) |
| check_jank.gd | core | collision audit of reachable places, ranked report | KEEP-DEEP | deliberate KNOWN fail in check_all (SRS_KNOWN_FAIL=jank) | ~150-210s (HITCH t) |
| check_launch_transition.gd | core | early New Game waits for world and local collision | ARCHIVED (superseded) | check_b7_ui runs the same begin/collision gate | ~1.5m (est) |
| check_lena_visual.gd | core | lena_sorensen wardrobe variants from the NPC kit | ARCHIVED (stale) | looks only, but const preload content.gd -> ground_ray -> passive_cam (ControllerUI): compile error | ? (fails at compile) |
| check_lifestyle.gd | core | house purchase, furniture refund, cafe buff, reading, saved ownership | KEEP-DEEP | lifestyle.gd API and prices unchanged | ? (seconds) |
| check_low_cadence.gd | core | traffic/crowd far-update strides at 30/60 Hz | KEEP-DEEP | scan_stride, far_due, FAR_HZ, far_update_stride exist | ? (seconds) |
| check_low_physics.gd | core | Low 30 Hz tier switch, audio probe cadence, ground ray | ARCHIVED (stale) | high_restore expects max_physics_steps 8; b39 main.gd sets 4 unless PerfTelemetry.b39_off | ? |
| check_main_signals.gd | core | Main St cantilever signal placement, parked-car fill/overlap | KEEP-DEEP | APIs exist; last logged run (09-29) FAILED PARKED | ~80s (mtimes) |
| check_main_st_signals.gd | core | signal mesh tris, colliders, labels N/S MAIN ST, range cap | ARCHIVED (stale) | asserts labels.size()==2; _main_signal_emit now adds front+rear labels (4) | ? (seconds) |
| check_map.gd | core | pin, fast travel, search, zoom-band labels, clusters, pinch, kiosk | KEEP-DEEP | PASS 2026-10-05; map_screen members intact after b39. check_all step | ~91s (HITCH t) |
| check_minigames.gd | core | journal activity gating, purchases, catches, persistence | ARCHIVED (stale) | asserts activities.size()==9; minigames.json now has 11 | ? (seconds) |
| check_minigames_live.gd | core | journal, mice, purchases, Fly Ball, zoo checklist in real game | ARCHIVED (stale) | const preload main.gd -> ControllerUI: compile error under -s | ? (fails at compile) |
| check_movement.gd | core | sprint ratio/stamina, jump heights, jetpack climb, plane takeoff/landing/crash | KEEP-DEEP | check_all step; player.gd vars it uses all exist | ? (<1m est) |
| check_multiplayer.sh | core | dedicated server plus headless client see 2 peers and replicated player | WEB/NET | game/net exists; main.gd still has --server/--join; called first by check_net.sh | ? (1-2m est) |
| check_neighborhood_homes.gd | core | house kits per neighbourhood polygon; craftsman bungalows | KEEP-DEEP | world_builder APIs exist; mostly diagnostic, always exits 0 | ? (~2m est) |
| check_net.sh | core | listen host + 2 clients: join code, time sync, phrases, festival, weather | WEB/NET | game/net/net.gd + net_check.gd exist; b36 FAIL fixed, b36-fixes PASS 26 ok. check_all step | ? (3-6m est) |
| check_night_emissive_budget.gd | core | night emissive material writes skipped unless level changes | ARCHIVED (stale) | likely compile error (PerfTelemetry in preload chain via world_builder.gd, unverified); b39 fixed check_zoo for same | ~5s (est) |
| check_north_vista.gd | core | north vista trunk colliders, collider vs height, no edge seam | KEEP-DEEP | NorthVista builders still exist; terrain loaded at runtime | ? (~15s est) |
| check_osm_sandbox.sh | b36 | osm_to_world.py dry run on scratch copy, reports diffs only | KEEP-DEEP | opt-in check_all osm step (SRS_CHECK_OSM=1); never writes repo data | ? (minutes) |
| check_pack_load.py | core | scene dependency paths, instantiate assets in mounted export | RELEASE-EXPORT | build_release.py pack-load step (windows/android pack-load logs, b39) | ~2-3s (mtimes) |
| check_pack_required.py | core | ignored/generated data and assets present in export | RELEASE-EXPORT | build_release.py required-files step (linux/windows/android-required logs, b39) | ~1s (mtimes) |
| check_path_grade.py | core | path_grade.json vs world.json and heightmap, no Godot | KEEP-DEEP | PASS tonight | ~4s (run) |
| check_perf.sh | core | Mac GPU frame-time gate via render_stills.gd | KEEP-DEEP | manual Mac-only gate (not in check_all); render_stills.gd exists | ? (~10m est) |
| check_photo_b6.gd | b6 | photo mode hide-player toggle restores rider on exit | KEEP-DEEP | photo_mode enter/exit/_set_hide_player exist; overlaps check_b7_ui photo part | ? (1-2m est) |
| check_plane_spawn.gd | core | free-play plane clear-run spawn, pilot licence gate | ARCHIVED (stale) | const preload main.gd -> ControllerUI (main.gd:1717): compile error | ? (fails at compile) |
| check_player.gd | core | each ground mode moves, vehicle picker, jetpack rules, Shift descent | KEEP-DEEP | check_all step; player/vehicle_selector APIs present | ? (<1m est) |
| check_presets.gd | core | export presets, include filter, Terrain3D libs, mobile renderer settings | KEEP-DEEP | check_all step; five native presets present, Web skipped by design | ~5s (est) |
| check_rabbit_network.gd | b27 | ENet peer for check_rabbit_network.py: tokens, perk purchase, reload | KEEP-DEEP | main/rabbit_tokens/lifestyle APIs exist; b27 final run PASS | ~65s (HITCH t host) |
| check_rabbit_network.py | b27 | real ENet host/client purchase/pickup/restart regression | WEB/NET | drives check_rabbit_network.gd on local UDP; game/net exists; PASS 32 asserts b27 | ~65s (HITCH t host.log) |
| check_rabbit_tokens.gd | b27 | authored rabbit token placement and streamed-collision footing | ARCHIVED (stale) | preload ground_ray.gd -> passive_cam (ControllerUI) since b36: compile error | ~97s (pre-b36 log) |
| check_render_resolution.gd | core | render scale, settings persistence, native 2D viewport, mobile Auto | ARCHIVED (stale) | expects 720p scale 1.0 but MOBILE_RENDER_H=600; env.gd preload has PerfTelemetry | ~5s (est) |
| check_rider.gd | core | rider clips per outfit, wardrobe, vehicle offsets, NPC bodies | KEEP-DEEP | check_all step; wardrobe still 12 outfits / 9 hair; APIs present | ? (~30s est) |
| check_spawn_dry.gd | core | New Game/bench/hubs/map pins spawn on dry supported ground | KEEP-DEEP | safe_spawn, _travel_open_xz, hubs, swim.water_at exist; PASS 2026-10-07 | ~460 s (run) |
| check_statues_offroad.gd | core | every statue landmark plinth clears the carriageway | KEEP-DEEP | world_builder _sg/_cell exist; PASS in b33 release table | ? (~2m est) |
| check_story_overhaul.gd | b16 | story arc order, quest step progression, parade bike requirement | ARCHIVED (stale) | arc has q_tima_daycare before q_mary_parade; calls lifestyle.parade_tick (no such func); hangs | hangs (was ~60s pre-b39) |
| check_story_overhaul_browser.py | b16 | story/store/concert UI in web3 browser preview | WEB/NET | web3 vite preview on :4183 (build/b6-web-three); web3 parity on hold | ? |
| check_stream_replan.gd | core | stream planner replans only on 128 m cell change or forced sync | ARCHIVED (stale) | likely compile error (PerfTelemetry in preload chain via world_builder.gd, unverified) | ~5s (est) |
| check_terrain.gd | core | heightmap absolute heights vs bwg, Terrain3D vs sampler vs physics | KEEP-DEEP | check_all step; used in b36 crossings before/after | ~15s (HITCH t) |
| check_terrain_data.gd | core | lossless WebP heightmap/control data match deflated originals | KEEP-DEEP | all four inputs exist (heightmap_4m*.bin, control_4m_regions*.bin); quick data check | ~5s (est) |
| check_traffic.gd | core | 120 s downtown traffic: no overlaps, no stand-stills, speed, cost | KEEP-DEEP | updated b38 (deck_clean); traffic/crowd APIs present; FAILS 2026-10-07: 39 overlapping footprint samples (3 pairs) | ~124 s (run) |
| check_traffic_spacing.gd | core | traffic IDM braking term and spawn gap unit test | KEEP-DEEP | idm_int, _spawn, SPAWN_GAP, IDM_A exist; loaded at runtime | ~5s (est) |
| check_tree_popin.gd | core | tree LOD coverage holes and cost along bench route | KEEP-DEEP | diagnostic probe; trees_legacy, _vis_card2, tier exist | ? (~3m est) |
| check_tyre_mix.gd | core | AsphaltTyre bus/low-pass, trim, surface hysteresis, pitch drift | KEEP-DEEP | Audio autoload fields and AsphaltTyre bus present | ~5s (est) |
| check_ui.gd | core | title items, slots/mode choice, pause tabs, seasons, lamps, quit to title | ARCHIVED (stale) | asserts title "Wardrobe" item, removed in b39 (menus.gd:347); check_all ui step fails; see check_b39_ui | ? (3-4m est) |
| check_unstuck.gd | core | pause-menu recovery escapes blocker; idle rider never auto-recovers | ARCHIVED (stale) | const preload ground_ray.gd -> passive_cam (ControllerUI) since b36: compile error | ? (fails at compile) |
| check_update_service.gd | b18 | live HTTPS update check and full verified download | KEEP-DEEP | GameUpdate API intact; needs network and published version matching local | ? (~1m est) |
| check_updater.py | b18 | isolated release-binary signed downloads, mounting, boot recovery | RELEASE-EXPORT | run after build_small_launchers in every b35-b39 release; PASS b39 | ~40s (mtimes) |
| check_v3_hero_facades.gd | core | each authored downtown facade attaches to its city massing | KEEP-DEEP | v3_hero_facades.json, _dt_load, dt_hero_skins present | ~10s (est) |
| check_vista_ring_contact.gd | core | vista ring trunk collider blocks traversal at west edge | KEEP-DEEP | north_vista _ring_near/_ring_active/vista_ring_trunks exist | ? (~20s est) |
| check_weather.gd | core | forced weather states, river fog, rain crowd, storm, client snapshot | KEEP-DEEP | check_all step; weather/events/net members exist | ? (~20s est) |
| check_web_community.py | core | web3 F-key gardening, persistence, map directions, streaming | ARCHIVED (web/net) | serves build/b4-web-three, which no longer exists; web3 on hold | ? |
| check_web_lifestyle.py | core | web3 interiors, purchases, movement, saves, bridge joins | WEB/NET | serves build/b6-web-three (exists, 09-28); web3 on hold; timed out in b16 | ? |
| check_web_mobile.py | core | web3 mobile touch gardening, HUD, fullscreen | WEB/NET | serves build/b6-web-three or a given origin; web3 on hold | ? |
| check_wildlife.gd | core | Unity Park birds/ducks/squirrels by time, heron flush, dogs | KEEP-DEEP | check_all step; wildlife.gd members exist | ~60s (HITCH t) |
| check_world.gd | core | every world layer builds, collider streaming, triangle budgets, placement | KEEP-DEEP | check_all world step; b36-wrap run had 6 BAD asserts | ~155s (HITCH t) |
| check_handwork.gd | dec26 | World Mission errands done by hand: places, models, spots, words and old saves | KEEP-DEEP | pure rules test; no world needed | ~12s |
| check_world_missions.gd | b23 | native world-mission UI, givers, stencil/echo/route flows | ARCHIVED (stale) | preload ground_ray.gd (ControllerUI compile error); assumes unity_welcome opens after Mike (now needs q_tima_daycare) | ~87s (pre-b36 log) |
| check_world_missions.py | b23 | world missions source/native and schema cross-file checks | ARCHIVED (stale) | fails: data/activities/quests.json != game copy; asserts q_world_fluor_batting giver == coach_lena (removed b39) | <1s (run) |
| check_zoo.gd | core | Cleveland Park zoo activation, habitats, visitors, animals, far unload | KEEP-DEEP | b39 switched ZOO preload to runtime load() (PerfTelemetry fix); zoo.gd members present | ? (~2m est) |
| check_zoo_footprint.py | core | authored zoo inside Greenville published parcel | KEEP-DEEP | currently FAILS: zoo.gd GATE x=1177.4 vs landmark greenville_zoo_gate 1176.1 (real drift) | <1s (run) |
| check_b78_downtown.gd | b78 | offline hidden-search Downtown | ARCHIVED (stale, b93) | offline Downtown is the couch pursuit since b88/b91; see check_b88_pursuit, check_b91_finder, check_b93_downtown | - |
| check_b81_party_flow.gd | b81 | three-event Cup flow | ARCHIVED (stale, b93) | Cup has four events since b88/b89; awards and duplicate-finish asserts moved to check_b93_round_flow | - |
| check_b81_soccer.gd | b81 | press-to-kick soccer | ARCHIVED (stale, b93) | shot is charge-and-release since b88 (check_b88_soccer); harness/rigs/rebounds moved to soccer_check_base.gd | - |
| check_b87_bounce_feedback.gd | b87 | Bounce Bump blaster aim and labels | ARCHIVED (stale, b93) | Bounce is a no-fire contact game since b88; see check_b88_bounce_bump, check_b91_bounce, check_b93_bounce_stomp | - |
| check_party_bots.gd | core | CPU seats in legacy race/bumper/jetpack/ctf | ARCHIVED (stale, b93) | those kinds are unreachable since the six-kind circuit (2.56); CPU play covered by check_b81_soccer_cpu, check_b88_pursuit_cpu, per-game b93 CPU checks | - |
| check_party_playlist.gd | core | legacy thirteen-game playlists | ARCHIVED (stale, b93) | asserts race/bumper stages and 16-stage playlists; Party Games playlist covered by check_b93_round_flow, check_greenville_cup | - |
| check_party_team_games.gd | core | CTF-first team games | ARCHIVED (stale, b93) | CTF unreachable since 2.56; soccer covered by check_b88_soccer, check_b93_soccer_plays | - |
| check_b93_party_night.gd (+ party_night_probe.gd) | b93 | whole Party path on real frames: five-event night (bots, 2 seats Shared, 4 seats Split), three-course Cup series, Practice of all seven kinds, switching formats, Return to Story; no state leaks between events | KEEP-DEEP (b93) | `tools/run_check.sh --fps --timeout=2700 check_b93_party_night [-- --only=night_bots,night_shared2,night_split4,cup,practice,switching]`; 479 checks, about 20 min | - |
| check_b93_party_night_net.py (+ .gd peer) | b93 | host + guest over ENet: five-event night then a three-race Cup, guest ledger / awards / cards match the host, Return restores the guest rider | KEEP-DEEP (b93) | real time, about 3 min; 238 checks | - |
| check_b93_touch_kinds.gd | b93 | touch layout from each kind's descriptor: every HUD hint has a button, each captioned button (fire / mode / use) says the same word as the HUD hint of the action it actually sends (pressed and observed; Duck Derby's toss / race hints from the real module), Duck Derby keeps stick + Jump, turret seat keeps Use, Fort Fight on foot has Dodge, Cup Item button | KEEP-DEEP (b93) | replaces check_touch_party_context; b93 cleanup added the caption == HUD label assertions | ~5s |
| profile_b93_party_tick.gd | b93 | per-kind hub tick cost with six riders, node/body census, asserts at most two riders-dictionary builds per tick | KEEP-DEEP (b93) | `tools/run_check.sh --fps --timeout=900 profile_b93_party_tick -- --label=x` | - |
| check_b93_cup_rules.gd, check_b93_cup_lifecycle.gd, check_b93_cup_net.py (+ .gd peer) | b93 | Cup review Scope A: sample credit / re-acquire / auto-recover (A1), pickups need tracking (A3), per-rider pace bound (A4), platform carry + clamp counter (A2), mid-race pause (A5), three-race series on the same CPUs (A6), abort to Story (A7), 250 ms stall over ENet | KEEP-DEEP (b93) | lifecycle is slow (about 200 s) | - |
| check_b54_party_integration.gd | b54 | bumper / ring race integration on the stub fixture | ARCHIVED (stale, b93) | starts the unreachable bumper kind and asserts ring-race pickups; see check_b93_round_flow, check_party (seven-kind self-test) | - |
| check_b54_party_pills.gd | b54 | phone pills for the ring-race / weapon-rack HUD | ARCHIVED (stale, b93) | unreachable ring race; removed weapon racks; see check_b90_shared_pills, check_b93_touch_kinds | - |
| check_b58_playground.gd | b58 | Crown Chase / Bulldog / old playground Manhunt rules | ARCHIVED (stale, b93) | drives the removed crown_chase and bulldog branches of playground_games.gd (deleted in b93); see check_b93_downtown, check_b88_pursuit, check_b91_finder | - |
| check_b58_playground_world.gd | b58 | playground games in the real world | ARCHIVED (stale, b93) | same: crown_chase / bulldog arenas no longer exist; see check_b93_downtown, check_b88_pursuit_cpu | - |
| check_b59_party_world.gd | b59 | ring race / jetpack race in the real world | ARCHIVED (stale, b93) | starts the unreachable race and jetpack_race kinds; see check_b87_racing_city, check_b87_racing_flow | - |
| check_b59_playground.gd | b59 | Bulldog heats and waves | ARCHIVED (stale, b93) | starts the unreachable bulldog kind (code deleted in b93); see check_b93_downtown | - |
| check_b59_racing.gd | b59 | ring race items and rockets | ARCHIVED (stale, b93) | starts the unreachable race / jetpack_race kinds; hub rings, stations and rockets are gone; see check_b87_racing_items, check_cup_items | - |
| check_b59_vehicle_rules.gd | b59 | per-kind vehicle rules, ride docks, ram contacts | ARCHIVED (stale, b93) | iterates race, bumper, ctf, crown_chase, bulldog, jetpack kinds and the removed hub stations; see check_cup_vehicle_picker (Cup rides), check_b88_ragdoll (knockdowns) | - |
| check_b60_flag_carry.gd | b60 | CTF flag carry | ARCHIVED (stale, b93) | starts the unreachable ctf kind; see check_b88_soccer (the remaining team sport) | - |
| check_b61_fairground.gd | b61 | Cornhole / Balloon Pop rules | ARCHIVED (stale, b93) | tests fairground_games.gd, deleted in b93 (unreachable since 2.56; passed until the deletion); no live equivalent (the game is gone) | - |
| check_b61_fairground_bots.gd | b61 | Cornhole / Balloon Pop CPUs | ARCHIVED (stale, b93) | same: fairground_games.gd deleted; no live equivalent (the game is gone) | - |
| check_b61_fairground_net.gd | b61 | Cornhole / Balloon Pop over ENet | ARCHIVED (stale, b93) | same: fairground_games.gd deleted; see check_b93_party_net.py | - |
| check_b61_rings.gd | b61 | ring race gates | ARCHIVED (stale, b93) | extends check_b59_party_world; ring race and jetpack race are unreachable; see check_b87_racing_progress | - |
| check_b61_team_world.gd | b61 | CTF in the real world | ARCHIVED (stale, b93) | starts the unreachable ctf kind; see check_b88_soccer_surface, check_b81_soccer_cpu | - |
| check_b77_release.gd | b77 | 2.50 release circuit (CTF-first Team Picnic) | ARCHIVED (stale, b93) | starts ctf with the removed team_picnic playlist semantics; see check_b93_round_flow, check_greenville_cup | - |
| check_b78_cpu_audit.gd | b78 | CPU audit of Rabbit Rally / jetpack race | ARCHIVED (stale, b93) | drives rabbit_rally.gd and jetpack_games.gd, deleted in b93; see per-game CPU checks (check_b81_soccer_cpu, check_b88_pursuit_cpu, check_b88_shootout_cpu, check_fort_fight_cpu) | - |
| check_b78_party.gd | b78 | 2.51 thirteen-game circuit | ARCHIVED (stale, b93) | drives race, crown_chase, cornhole, jetpack_race, rabbit_rally; see check_b93_round_flow | - |
| check_b79_bumper.gd | b79 | Bumper arena rules | ARCHIVED (stale, b93) | starts the unreachable bumper kind (bumper_games.gd deleted in b93); see check_b88_bounce_bump (the contact game that replaced it) | - |
| check_b79_bumper_cpu.gd | b79 | Bumper CPUs | ARCHIVED (stale, b93) | same; see check_b88_bounce_bump | - |
| check_b79_flight.gd | b79 | jetpack race flight envelope | ARCHIVED (stale, b93) | starts the unreachable jetpack_race kind (jetpack_games.gd deleted in b93); see check_cup_jetpack_motion (Cup jetpack item) | - |
| check_b79_flight_cpu.gd | b79 | jetpack race CPUs | ARCHIVED (stale, b93) | same; see check_cup_jetpack_motion | - |
| check_b79_flight_world.gd | b79 | jetpack race in the real world | ARCHIVED (stale, b93) | same; see check_cup_jetpack_motion | - |
| check_b79_party_ui.gd | b79 | lobby / HUD copy for the thirteen-game circuit | ARCHIVED (stale, b93) | iterates bumper, cart_race, crown_chase, delivery_disaster, hot_potato, jetpack_race, rabbit_rally; see check_b91_lobby, check_b88_lobby, check_b93_touch_kinds | - |
| check_b79_regressions.gd | b79 | jetpack hoops beyond the old rescue circle | ARCHIVED (stale, b93) | starts the unreachable jetpack_race kind; see check_cup_jetpack_motion | - |
| check_b79_regressions_net.gd | b79 | bumper / jetpack regressions over ENet (peer of the .py) | ARCHIVED (stale, b93) | starts bumper and jetpack_race; see check_b93_party_net.py | - |
| check_b79_regressions_net.py | b79 | runner of check_b79_regressions_net.gd | ARCHIVED (stale, b93) | archived with its peer; see check_b93_party_net.py | - |
| check_b79_springs.gd | b79 | Delivery Disaster spring pads | ARCHIVED (stale, b93) | starts delivery_disaster; spring_pad.gd and mayhem_games.gd deleted in b93; see check_b91_bounce (trampolines) | - |
| check_b79_venues.gd | b79 | rotating fantasy venues (Moon ...) | ARCHIVED (stale, b93) | venues.gd has had no fantasy LOCATIONS / ROTATING venues since 2.56 (constants removed in b93); starts hot_potato; see check_b89_party_ambient, check_b83_party_preparation | - |
| check_b80_party_night.gd | b80 | a whole legacy Party night | ARCHIVED (stale, b93) | starts crown_chase, bumper, hot_potato; see check_b93_party_night | - |
| check_b81_party_net.py | b81 | runner of the three-event Cup ENet run | ARCHIVED (stale, b93) | archived with check_b81_party_net_legacy.gd; see check_b93_party_net.py, check_b93_party_night_net.py | - |
| check_b81_party_net_legacy.gd | b81 | three-event Cup over ENet opening on trail_sprint | ARCHIVED (stale, b93) | split out of check_b81_party_net.gd (now fixture only for the *_net peers); see check_b93_party_net.py, check_b93_party_night_net.py | - |
| check_b81_party_ui_legacy.gd | b81 | b81 lobby / HUD / touch audit (three-event Cup on trail_sprint, Market Relay touch) | ARCHIVED (stale, b93) | split out of check_b81_party_ui.gd (now fixture only for ~60 checks); see check_b91_lobby, check_b88_lobby, check_b93_touch_kinds | - |
| check_b81_trail_cpu.gd | b81 | Trail Sprint CPUs | ARCHIVED (stale, b93) | trail_sprint is unreachable (greenville_events.gd deleted in b93); trail racing is the Cup's Unity course; see check_b87_racing_cpu, check_b85_racing_bots | - |
| check_b81_trail_cpu_world.gd | b81 | Trail Sprint / Market Relay CPUs in the real world | ARCHIVED (stale, b93) | same; see check_b87_racing_cpu | - |
| check_b81_trail_final_world.gd | b81 | Trail Sprint final real-world run | ARCHIVED (stale, b93) | same; see check_b87_racing_city | - |
| check_b81_trail_rules.gd | b81 | Trail Sprint off-trail rules | ARCHIVED (stale, b93) | same; see check_b88_racing_recovery | - |
| check_b81_trail_world.gd | b81 | Trail Sprint route in the real world | ARCHIVED (stale, b93) | same; see check_b87_racing_city, check_b91_cup_geometry | - |
| check_b82_party_audio.gd | b82 | differential audit of the legacy cue observer | ARCHIVED (stale, b93) | asserts ring / item / weapon / pickup, Crown Chase, Bulldog and Trail Sprint cues (removed from party/audio.gd in b93); loads greenville_routes.gd; see check_party_audio, check_b93_party_audio | - |
| check_b82_arena_camera.gd | b82 | Launch Off flight / watch camera audit | ARCHIVED (stale, b93) | Launch Off was replaced by Fort Fight in b91; the b93 hub refactor removed the dead flight path (launch_flight / launch_watch_only) from arena_camera.gd; see check_b57_party_camera, check_fort_shared_aim, check_b93_party_night | - |
| check_b82_party_audio_live.gd | b82 | live benchmark through check_b82_party_audio.gd | ARCHIVED (stale, b93) | depends on the archived script and its Trail Sprint payload; see check_party_audio, check_b93_party_audio | - |
| check_b85_trail_bridges_legacy.gd | b85 | Trail Sprint sweep across the trail bridges | ARCHIVED (stale, b93) | split out of check_b85_trail_bridges.gd (now fixture only): builds greenville_events.gd and samples greenville_routes.gd, both deleted in b93; see check_b87_racing_motion, check_b85_racing_world, check_b87_racing_city | - |
| check_greenville_cup_net.gd | core | three-event Cup over ENet (peer) | ARCHIVED (stale, b93) | starts trail_sprint; see check_b93_party_net.py, check_b93_party_night_net.py | - |
| check_greenville_cup_net.py | core | runner of check_greenville_cup_net.gd | ARCHIVED (stale, b93) | archived with its peer; see check_b93_party_net.py | - |
| check_greenville_events.gd | core | Trail Sprint / Market Relay rules | ARCHIVED (stale, b93) | tests greenville_events.gd, deleted in b93; see check_b87_racing_flow | - |
| check_greenville_events_cpu.gd | core | Trail Sprint / Market Relay CPUs | ARCHIVED (stale, b93) | same; see check_b87_racing_cpu | - |
| check_greenville_events_cpu_world.gd | core | same in the real world | ARCHIVED (stale, b93) | same; see check_b87_racing_cpu | - |
| check_greenville_flow.gd | core | three-event Cup flow opening on trail_sprint | ARCHIVED (stale, b93) | unreachable kind; see check_b93_round_flow, check_greenville_cup | - |
| check_greenville_market_closure.gd | core | Market Relay street closure lease | ARCHIVED (stale, b93) | tests greenville_street_lease.gd, deleted in b93; see check_b87_racing_stream_focus (Cup street lease) | - |
| check_greenville_relay_departure.gd | core | Market Relay departure | ARCHIVED (stale, b93) | starts market_relay; no live equivalent (the game is gone) | - |
| check_greenville_routes_world.gd | core | Trail Sprint / Market Relay routes in the real world | ARCHIVED (stale, b93) | tests greenville_events.gd / greenville_routes.gd, deleted in b93; see check_b91_cup_geometry | - |
| check_greenville_ui.gd | core | b80 lobby / touch audit for trail_sprint and market_relay | ARCHIVED (stale, b93) | unreachable kinds and the three-event Cup lobby; see check_b91_lobby, check_b88_lobby, check_b93_touch_kinds | - |
| check_party_bots_net.gd | core | CPU seats over ENet in ctf / crown_chase / bulldog / jetpack | ARCHIVED (stale, b93) | iterates unreachable kinds (had no runner left); see check_b93_party_net.py, check_fort_roles_net.py | - |
| check_party_hud_layout.gd | core | legacy HUD layout (14-round circuit, next ring race, CTF status) | ARCHIVED (stale, b93) | unreachable kinds; see check_b93_cup_hud, check_b91_fort_hud, check_b88_soccer_ui | - |
| check_party_items.gd | core | ring race item stations | ARCHIVED (stale, b93) | starts the unreachable race kind; hub item stations are gone; see check_cup_items, check_b87_racing_items | - |
| check_party_legacy_circuit.gd | core | the pre-2.56 thirteen-game rotation (bumper, ring race, jetpack, six-stage Quick Party) | ARCHIVED (stale, b93) | split out of check_party.gd, which keeps the fixture plus a seven-kind self-test; see check_party, check_b93_round_flow, check_greenville_cup | - |
| check_party_mayhem.gd | core | Hot Potato / Delivery Disaster / Cart Race | ARCHIVED (stale, b93) | tests mayhem_games.gd, deleted in b93; no live equivalent (the game is gone) | - |
| check_party_mayhem_cpu.gd | core | same, CPUs | ARCHIVED (stale, b93) | same; no live equivalent (the game is gone) | - |
| check_party_net.gd | core | bumper / ring race / rack shootout over a fake peer | ARCHIVED (stale, b93) | asserts bumper, race and the removed weapon-rack shootout; see check_b93_party_net.py | - |
| check_party_round_transport.gd | core | round handoff through Moon venues (peer) | ARCHIVED (stale, b93) | starts hot_potato and cart_race in fantasy venues that no longer exist; see check_b93_party_net.py, check_party_lobby_online.py | - |
| check_party_round_transport.py | core | runner of check_party_round_transport.gd | ARCHIVED (stale, b93) | archived with its peer; see check_b93_party_net.py | - |
| check_party_staging.gd | core | staging for the thirteen-game lobby (FAIRGROUND rows, six-stage Quick Party) | ARCHIVED (stale, b93) | unreachable kinds; see check_b91_lobby, check_b88_lobby, check_b89_quick_party | - |
| check_party_touch_pickups.gd | core | touch pickups at weapon racks / jetpack battle | ARCHIVED (stale, b93) | hub stations and jetpack_battle are gone; see check_b93_touch_kinds | - |
| check_party_world.gd | core | bumper / ring race / rack shootout in the real world | ARCHIVED (stale, b93) | starts bumper and race; asserts hub rings and stations; see check_b88_party_boot, per-game world checks | - |
| check_touch_party_context.gd | core | touch context for race, bumper, ctf, jetpack and rack shootout | ARCHIVED (stale, b93) | unreachable kinds; removed weapon racks / ride docks; see check_b93_touch_kinds | - |
| render_b88_ragdoll.gd | b88 | ragdoll stills incl. the Crown Chase crown attachment | ARCHIVED (stale, b93) | needs crown_follower.gd and playground head_transform, deleted in b93; see check_b88_ragdoll, check_b88_ragdoll_30, check_b88_ragdoll_contacts | - |
| render_party_pickups.gd | core | ring-race / weapon-rack pickup stations | ARCHIVED (stale, b93) | extends check_party_world.gd (archived); see render_cup_items_finish | - |
| check_party.gd | core | shared Party fixture (World / Rider / HumanParty) + seven-kind circuit self-test | KEEP-DEEP (b93) | b93: its thirteen-game assertions moved to archive/check_party_legacy_circuit.gd; now asserts the seven registered kinds, rejects all fifteen retired kinds, config normalisation | ~7s |
| check_b81_party_ui.gd | b81 | FIXTURE ONLY for ~60 Party checks (stubs, HUD / touch helpers) | FIXTURE (b93) | b93: its own b81 lobby audit moved to archive/check_b81_party_ui_legacy.gd; running it prints a notice and exits 2 | - |
| check_b81_party_net.gd | b81 | FIXTURE ONLY for the *_net.gd peers | FIXTURE (b93) | b93: its own three-event Cup run moved to archive/check_b81_party_net_legacy.gd; exits 2 when run directly | - |
| check_b85_trail_bridges.gd | b85 | FIXTURE ONLY for check_b85_racing_world, check_b87_racing_motion, check_b87_racing_city | FIXTURE (b93) | b93: its Trail Sprint sweep moved to archive/check_b85_trail_bridges_legacy.gd; exits 2 when run directly | - |
| check_party_audio.gd | core | Party cue observer (ticks, GO, countdown, finish / Cup, Manhunt seek) and the event pool | KEEP-DEEP (b93) | b93: ring-race checkpoint, Crown Chase and Bulldog cue cases removed with those kinds | ~6s |
| check_party_no_slots.gd | core | standalone Party never touches saves or slots | KEEP-DEEP (b93) | b93: launches soccer; test save carries a complete district block (District.state() filled a missing one on a later frame: timing flake) | ~4m |
| check_greenville_controls.gd / check_greenville_controls_net.py | core | calm events (soccer, Fort Fight, Downtown) deny toybox grabs / ghosts, offline and by raw RPC | KEEP-DEEP (b93) | b93: iterates the three reachable calm kinds; the Market Relay basket exception went with that kind | ~8s |
| check_b81_sports_audio.gd | b81 | soccer / batting / Fort Fight semantic cues; base of check_b87_racing_audio, check_b88_audio | KEEP-DEEP (b93) | b93: bag launch/land cases follow Fort Fight's fort_seq (2.59.0); Trail Sprint cases removed | ~8s |
| check_b82_party_hud_perf.gd, check_b82_party_hotpaths.gd | b82 | Party HUD / hot-path audits | KEEP-DEEP (b93) | b93: trail_sprint dropped from their kind loops (Cup launch expects soccer); loading checks have their own rows | ? |
| check_b85_trail_bridge_motion.gd | b85 | a real rider crossing the Unity trail bridges along the Unity Park North -> Falls Park centreline | KEEP-DEEP (b93) | b93: the centreline and sampler are inlined; they came from party/greenville_routes.gd (Trail Sprint, deleted) | ? |
| check_startup_loading.gd | core | startup focus, loading card, slot boot | KEEP-DEEP (b93) | b93: its Party launch cases use six reachable kinds (were ring race, bumper, CTF, jetpack) | ? |
| render_b21_polish.gd | b21 | helmet store, daycare panel, parade portrait/deck, five story NPCs | ARCHIVED (stale) | calls life.panel.strike("twirl") on parade_track, rewritten in b39 (only trick(index)/step(dt)) | ~38s (HITCH t) |
| render_b22_polish.gd | b22 | concert holds, parade variety, One City Plaza, underpass tree | ARCHIVED (superseded) | still runs; concert/parade shots replaced by render_b39_rhythm; site shots one-off | ~2m (HITCH t) |
| render_b23_cards.gd | b23 | info card, mission card, world board, plan/stencil/echo panels | RENDER | members it uses exist; plan/stencil/echo quests exist | ~28s (HITCH t) |
| render_b23_swim.gd | b23 | studio grid of swim/tread/dive poses on rider_casual | RENDER | water_motion.install and swim/tread/dive clips present | ~1s (HITCH t) |
| render_b24_world_missions.gd | b24 | activity panels, checklist, world board, rotation fit | RENDER | _open_activity/_hint_stencil/open_board etc. exist; plan/stencil/echo steps remain | ~37s (HITCH t) |
| render_b25_concert.gd | b25 | concert_track lane buttons fit at Deck and portrait (stub host) | ARCHIVED (superseded) | stub host gives 2 lanes only; render_b39_rhythm (2/3/4 lanes) and render_b37_ui cover it | ~1s (HITCH t) |
| render_b27_activities.gd | b27 | activity layouts plus Nell Calder field-assignment dialogue | ARCHIVED (stale) | header RETIRED; open_talk("nell_calder"), removed from npcs.json in b39; replaced by check_b39_cast | ~27s (HITCH t) |
| render_b28_conversation.gd | b28 | conversation panel layout at phone portrait/landscape and Deck | RENDER | conversation/hud/menus theme APIs exist; sample text still says "Nell Calder" (cosmetic) | ~1s (HITCH t) |
| render_b28_fluor_surface.gd | b28 | Fluor Field playing surface normal/no-LOD/flat variants | RENDER | fluor_field.glb still has playing_surface node; standalone studio | ~2s (HITCH t) |
| render_b30_site.gd | b30 | in-world arena site stills for QUEST STEP [bonus] args | RENDER | world_missions._place, arena.start, district_practice exist | ~1-2m per run (image mtimes) |
| render_b33_visual.gd | b33 | night window flicker, dusk, downtown windows, guide arrows | RENDER | _update_road_arrows gone but call guarded by has_method("_tick_arrows"), which exists | ? |
| render_b35_finale.gd | b35 | finale camera candidates via cutscenes.tour_pose from --shots JSON | RENDER | _ensure_cutscenes, tour_pose, teleport, Weather.force exist; needs --shots file | ? |
| render_b36_crossings.gd | b36 | trail x road crossings day/night, approach, grazing, oblique views | RENDER | check_b36_crossings helpers and surface_y/stream_focus exist | ~333s (HITCH t, Mac) |
| render_b36_main_bridge.gd | b36 | S Main bridge banks, river, deck, Grand Bohemian corners | ARCHIVED (superseded) | still valid, but render_b36_wrap repeats bank shots; render_b37_world/render_b38_world redo the deck | ~248s (HITCH t) |
| render_b36_peace_center.gd | b36 | Peace Center plaza edges, steps, corners, signs, day/night | ARCHIVED (superseded) | still valid; re-shot in render_b36_wrap, render_b37_world, render_b38_world | ~193s (HITCH t) |
| render_b36_stage.gd | b36 | TD Stage day/night/overview, Steve meeting, concert, map refusal | RENDER | TdStage members, spawn_npcs, story_meeting, concert energy exist | ? |
| render_b36_wrap.gd | b36 | Springer tunnel, S Main arch, Bohemian, Peace sign, Falls Tower HVAC | RENDER | landmarks springer_street_tunnel/peace_center/falls_tower_roof exist; tunnel/HVAC shots unique | ~185-285s (HITCH t, Mac) |
| render_b36_wui.gd | b36 | jetpack ponytail male/female, Steve mission card with map blocked | RENDER | player appearance/rider_anim, hud, map_blockers group exist | ~2-3m (image mtimes) |
| render_b37_ui.gd | b37 | Reedy Rides store at Deck/phone/tablet, pause Game tab, concert | RENDER | ride_store, GamePage/TouchScroll/*Tab, concert_track fields exist | ? |
| render_b37_world.gd | b37 | Peace signs, S Main deck, Court Sq, Eugenia Duke, tunnel, Unity sign | RENDER | terrain S_MAIN_*, unity_sign consts, landmarks exist | ~395s (HITCH t) |
| render_b38_world.gd | b38 | Peace Center monument and facade, S Main deck, no cross road | RENDER | same harness as b37_world, all present; latest Peace Center/deck pass | ? (~395s like b37) |
| render_b39_cast.gd | b39 | eight real-cast faces at 1.1 m, 9 m, 45 m (LOD) | RENDER | all 8 ids in npcs.json; npc_body loaded at runtime | <1m (est) |
| render_b39_rhythm.gd | b39 | Steve concert at 2/3/4 lanes | RENDER | uses the concert API (lanes) | ? |
| render_b39_world.gd | b39 | tier-1 areas, SRT and mission destinations jank pass at 1280x800 | RENDER | common harness APIs only, all present | ~13m (48 shots, image mtimes) |
| render_focus_flip_map.py | core | old vs fixed focus-predicate raster from raster_focus_flip.gd | RENDER | needs raster prefix .bin/.json; producer exists; one-off diagnostic | ? (seconds) |
| render_lineups.gd | core | our assets next to CC0 external foliage/wildlife/vehicles | RENDER | sampled glbs exist; env.set_hour, wildlife.rabbit_visual exist | ~1m (image mtimes) |
| render_pause_touch.gd | core | touch pause menu, every tab, to PNGs | RENDER | open_pause/*Tab match b36 tabs; warning: overwrites user://save.json | ? |
| render_plane_fit.gd | core | airplane/pilot fit at fixed pitch/roll poses with Player visual | ARCHIVED (stale) | compile-time preload player/player.gd (ControllerUI, Audio): compile error under -s | n/a (fails at compile) |
| render_stills.gd | core | main game stills: vista, Falls, SRT, Main St, landmarks, seasons | RENDER | main/world/env/menus members exist; geo.gd preload autoload-free; drives check_perf.sh | ~2m for 27-shot subset; full ? |
| render_v3_controls.gd | core | extra v3 poses (airport, zoo, events, plane) inside render_stills | RENDER | lena_sorensen only placed for an airport looks shot, behind if-guard | n/a (runs in render_stills) |
| check_b93_cup_lobby.gd | b93 | Cup lobby: course strip, ready pips, points table, keyboard / pad, guest view; no scroll, overlap, off-screen or small text and >= 16 px headroom at 1280x800 and 1920x1080 with 1-6 seats | KEEP-DEEP (b93) | measures after the lobby's 0.25 s roster tick and 8 still frames (it used to measure mid-refit and flaked); racing_lobby re-measures the non-card height on every refit | ~15s |
| check_fort_fight_matches.gd | b93 | full 90 s all-CPU Fort Fight matches (1v1, 2v2, 24 seeded 3v3): body budget, every role scores, mean 3v3 role shares in the design band with their standard error, fort-downs per match | KEEP-DEEP (b93) | `--fps --timeout=1800`; shares judged on the mean of 24 seeded matches (per-match sd ~0.06-0.07, standard error ~0.013), byte-identical across runs with the same --seed | ~15-20m |
| check_b93_duck_derby_net.py (+ .gd peer) | b93 | Duck Derby toss, owner-driven race, packet gaps, cheat reset, finish order and victory split over ENet | KEEP-DEEP (b93) | the peer stops the Audio pool and waits 0.25 s before quitting (the still-playing finish fanfare leaked its Ogg playback: "2 resources still in use at exit") | ~20s |
| check_b93_duck_derby.gd | b93 | Duck Derby course, motion, toss, race, victory split, scoring, finale, results card | KEEP-DEEP (b93) | b93 cleanup: a 5-5 looking result decided by the hidden +0.5 shows "tiebreak: winning duck" | ~15s |
| check_b83_party_tile_seed.gd | b83 | shipped Party tile seed: provenance, publication, rejections, reader | KEEP-DEEP (b93) | b93: a rejected shipped payload now fails fast and names the stale input (it used to hit a SCRIPT ERROR and hang to the timeout while the tiles were being rebaked) | ~15s |
| check_b83_party_tile_generator.py | b83 | verifies a finished packed tile bake (--report, --provenance) | INPUT (b93) | `SRS-CHECK: input`: needs a bake report; not runnable from a check list | - |
| check_b88_audio.gd | b88 | audio pool priority, Bounce/Cup/Foam Tag cue precedence | KEEP-DEEP (b93) | b93: Bounce collision outranks a simultaneous gold landing (2.59.0 _cue_priority, as check_b91_bounce) | ~7s |
| check_b80_soccer_cpu.gd | b80 | 2- and 6-player CPU soccer kicks, goals, round end | KEEP-DEEP (b93) | b93: clock capped to 40 s through party.cap_clock (match is 90-120 s since 2.54.1), frame bound covers golden goal | ~95s |
| check_b80_cup_sports.gd | b80 | Soccer ball/teams/pitch collision, real mouse press+release kick, pause, recovery | KEEP-DEEP (b93) | b93: hold-and-release kick, pitch boards/net expected; Longball half removed (Fort Fight: check_fort_fight, check_fort_fight_cpu, check_b88_physical_bat) | ~7s |
| check_b82_sports_pose.gd | b82 | six-rig sports pose timings and bat/foot attachments | KEEP-DEEP (b93) | b93: creates build/b82-qa/poses before writing its report (was a timeout) | ~12s |
| check_ground_crowd_audio.gd | core | bike ground loops on contact/takeoff, retired crowd beds stay silent | KEEP-DEEP (b93) | b93: breathing loops retired in 5c08ba0; asserts they are not recreated | ~7s |
| check_party_toys.gd | b52 | toy blaster / stand draw and triangle budgets | KEEP-DEEP (b93) | b93: proper PASS/FAIL + exit code (bare assert hung); foam budget 5 draws / 1200 tris after the 2.54.1 rebuild, others keep 3 / 400 | ~6s |
| check_party_motion.gd | core | vehicle lock, dive hop and expiry, knock rig ownership, remote dive, first-person strafe | KEEP-DEEP (b93) | b93: dive length from player.DIVE_DURATION (1.65 s since 2.56.0); bonk asserted as the physical ragdoll (bounded tumble: check_b88_ragdoll) | ~5s |
| check_b88_ragdoll_bounce.gd | b88 | six live ragdolls through 45 s of Bounce at 30 Hz | KEEP-DEEP (b93), FAILING | real bug: a pad relaunch during a long ragdoll fall separates a forearm joint (0.268 m > 0.18) and the guard snaps the rig (physical_ragdoll.gd:353-366 / :622-625); not fixed | ~52s |
| check_b84_couch_ui.gd | b84 | pad title→Friends→Party setup, controller keyboard, wardrobe, results | ARCHIVED (stale, b93) | earlier near-copy of check_b85_couch_ui (same 2.54.1 commit); modal pad editor replaced by private in-card seat editors in 2.59.0; see check_b85_couch_ui, check_b91_lobby | - |
| check_b85_party_flow.gd | b85 | racing format/ride dropdowns, Bounce Blasters foam darts, round atmosphere | ARCHIVED (stale, b93) | format cards + vehicle carousel (2.59.0), foam darts / _projectile_tick removed with Bounce Bump; see check_b91_lobby, check_b85_couch_ui, check_b93_cup_lifecycle, check_b93_cup_kart, check_b88_bounce_bump, check_b93_party_night | - |
| check_b85_couch_ui.gd | b85 | real pad events: title→Friends→standalone setup, A/B private seat editor, full editor + controller keyboard, wardrobe, Practice card / Soccer / duration, Start, results, Story bytes untouched | KEEP-DEEP (b93) | b93: updated to the 2.59.0 lobby (in-card seat editor, format cards, carousels, current results button text) | ~1m |
| check_b82_party_hud_cache.gd | b82 | cached Party HUD stays live (clock, score, notices, rebinds, split geometry, Fort Fight gauge) | KEEP-DEEP (b93) | b93: score line = hub event_metrics; Soccer row 2 is Dive (bell); Longball meter block replaced by Fort Fight turret mount/heat | ~1m |
| check_b82_party_loading.gd | b82 | Party loading order, covered warmup, Story context restore | KEEP-DEEP (b93) | b93: loading stand-in Clock gained refresh_session_profile (2.56.0); first-round look from round_atmosphere (no season choice); Story Continue stubs _start_exploration on the flat stand-in world | ~1-2m |
| check_b83_party_loading.gd | b83 | Party loading through the shared b82 stand-in | KEEP-DEEP (b93) | b93: fixed by the stand-in Clock's refresh_session_profile | ~1m |
| check_b83_party_content.gd | b83 | deferred Story entities stay absent in Party and build once on Story begin | KEEP-DEEP (b93) | b93: stand-in Main.ground(), every node's processing off, _start_exploration stubbed | ~30s |
| check_b84_couch_view_lifecycle.gd | b84 | co-op shared/split view lifecycle, root 3D restore | KEEP-DEEP (b93) | b93: host stand-in gained travel_pending (2.57.0) | ~30s |
| check_party_feedback.gd | core | participant labels, victory celebration, fanfare variants | KEEP-DEEP (b93) | b93: runtime load() (ControllerUI preload trap); rider stand-in has coop_index | ~20s |
| check_party_camera_geometry.gd | core | shared arena camera fit, split render suspend/restore | KEEP-DEEP (b93) | b93: co-op member stand-ins carry index (coop._exit_tree, 2.59.0) | ~15s |
| check_b87_bounce_yard.gd | b87 | Bounce Bump pads: count, compact extent, connected hop network, membrane collision, CPU itineraries/physics, Shared camera containment, no balloons/props | KEEP-DEEP (b93) | updated: 2.57.0 extent, balloons/darts removed, Shared view never falls back to split | ~20s |
| check_b87_bounce_net.py | b87 | Bounce blaster aim/AIR TAG over ENet (+ .gd peer) | ARCHIVED (stale, b93) | Bounce has no blaster since b88; see check_b88_competition_net.py --suite=bounce, check_b91_bounce_net.py | - |
| check_b88_bounce_aim.gd | b88 | Foam Tag local aim assist (split/shared), team badges, Chase warmup copy | KEEP-DEEP (b93) | updated: removed _retry_at, b93 Downtown After Dark warmup copy | ~7s |
| check_b88_party_ground.gd | b88 | Party ground worker: tile-cache hash parity, one-use handoff, identical graded terrain | KEEP-DEEP (b93) | updated: cache input count read from CACHE_DATA (71 since 2.60.0), not hardcoded 70 | ~14s |
| check_b88_competition_net.py | b88 | real ENet racing, soccer, bounce, shootout, physical-bat peers (+ owned-shaft history review) | KEEP-DEEP (b93) | default --suite=all; physical-bat fixture sways the tee ball so the history comparison is deterministic; its .gd peers carry SRS-CHECK: peer | ~95s |
| check_b89_network_conditions.py | b89 | seeded UDP delay/jitter/loss proxy for the batting and racing peers | KEEP-DEEP (b93) | racing wait cap 480 → 900 s (3-4 lap races); delayed profile PASS; edge250 batting not claimed reliable (CHECKPOINT-b89-party); peers carry SRS-CHECK: peer | ~10m |
| check_b89_racing_conditions.gd | b89 | real-time 30 Hz Cup net suite under delay/jitter/loss | PEER (b93) | run by tools/check_b89_network_conditions.py --suite=racing | - |
| check_b85_racing_world.gd | b85 | race route sampled against the city's own collision | ARCHIVED (stale, b93) | since b91 the Cup runs on its own raised road (race_track.gd), which the fixture never builds; every raised sample reports no floor; see check_b90_cup_geometry, check_b91_cup_geometry, check_b93_cup_lines, check_b87_racing_city | - |
| check_b85_greenville_racing.gd | b85 | Cup route bounds, road closures + festival hold, cart model, countdown, crate rows, Bubble use, Trail Popper vs wall / Bubble / clean hit on all courses, vehicle speed band, series ties, pause, teardown | KEEP-DEEP (b93) | b93: gate-crossing / lap / grace / recovery assertions removed (see check_b87_racing_progress, check_b93_cup_rules); items, speeds (b91 +25%) and falls lap length updated | ~7s |
| check_b87_racing_visual_idle.gd | b87 | Cup venue spark pool and rider effects when idle | KEEP-DEEP (b93) | b93: shield bubble shows only for an activated Bubble (since 2.56.0); passive protection asserted invisible | ~5s |
| check_b88_racing_skills.gd | b88 | slipstream / landing / carve rewards, roller lanes | KEEP-DEEP (b93) | b93: roller bound follows the b91 1.35/1.6 m rollers; raised road present exactly where a roller survives the b93 placement rules | ~4s |
| check_b89_racing_depth.gd | b89 | progress along each rooftop landmark line, Popper warning, Bubble intercept, hop dodge, rescue grace | KEEP-DEEP (b93) | b93: b89 inside cuts replaced by rooftop runs (geometry in check_b93_cup_lines) | ~8s |
| check_b85_party_net.py | b85 | two-peer ENet Cup series: profiles, item RPC guards, ledger, late rebuild, tie, rematch | KEEP-DEEP (b93) | b93: Tailwind → Bubble; Bounce Blasters half removed (see check_b88_competition_net.py --suite=bounce, check_b91_bounce_net.py) | ~12s |
| check_b88_physical_bat_net.gd, check_b89_physical_bat_net.gd, check_b88_shootout_net.gd, check_b88_soccer_net.gd, check_b88_bounce_net.gd | b88-b89 | ENet peers | PEER (b93) | SRS-CHECK: peer; run by check_b88_competition_net.py / check_b89_network_conditions.py | - |
| check_b88_party_boot.gd | b88 | cold Party staging, ground worker handoff, deferred Story systems, Party pause copy, return to Story | KEEP-DEEP (b93) | b93: pause controls asserted against the soccer descriptor (hint words + help), which ui/menus.gd now reads | ~100s |
| check_b93_party_net.py (+ .gd peer) | b93 | two-peer ENet: soccer guest tackle, Bounce STOMP and other b93 guest actions | KEEP-DEEP (b93) | b93 cleanup: the ball is re-pinned at the carrier before the host resolves the guest's tackle (it could roll off under load and fail the run) | ~10s |
