# Test suite

Since b39 (2026-10-06), the **release gate is `tools/smoke/run_smoke.sh` and nothing else**, plus the export-side checks that `tools/build_release.py` already runs (`check_pack_required.py`, `check_pack_load.py`, `check_b9_assets.py`, `check_b9_art_pack.py`, and the Linux `--quit-after` smoke). Every other check is an optional deep check for one area. None of them is required for a release.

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
| feel | 10 s | 0 s | twelve player seat colors and split panes, calm caps on lean / FOV kick / squash, footsteps, defaults, falls roar reach | new (b40) |
| title_ui | 75 s | 2 s | title screen, slot rows (picture/placeholder, mode + difficulty, mission + step, day/season/time, bucks + ears, free play time, empty slot). New Game → Story → difficulty (Easy focused, descriptions) → Wardrobe → Start writes the slot with look + level; B goes back at each step; Free play skips the difficulty. Panels fit 1280x800 and a phone in portrait | check_b39_ui title flow |
| boot | 200 s | 60 s | `main.tscn` boots offline: world_ready, rider, content, HUD, lifestyle, world missions, clock | (every check's boot) |
| save_write | 30 s | 1 s | `menus.start_new_game` writes slots 1 (Medium) and 2 (Hard) with the wardrobe look; the game reads the level; `main.save_time` writes bucks, position and clock; writes the expectations for the reload | check_b39_save write |
| district | 45 s | 1 s | District node up and not built on a fresh save; the `district_site_host` group call hides the downtown-model buildings in the ring, absorbs Webster/Calvin (junctions kept), and traffic treats them as closed; restore brings everything back | check_b36_district_api |
| rhythm | 60 s | 5 s | per tier: concert panel with 2/3/4 lanes, buttons, colors, distinct shapes and goal ratio; a scripted run lands every note, passes and restores the world; pass/fail at the goal boundary. | check_b39_rhythm |
| ui_layout | 45 s | 7 s | tip + mission card + toast + Greenville note + journal toast + unlock toast + tutorial all up at once: no two visible transient panels overlap, at least 3 up, at most one notice, at 1280x800, 1920x1080, phone portrait 720x1560 + touch, and phone landscape 1560x720 + touch. The pause Difficulty row shows and changes the level | check_b39_ui game |
| ux | 30 s | 1 s | objective line timing and placement, J / D-pad up mission card, passive info card, pause Game tab size, Scrapbook tabs | new (b40) |
| let_go | 45 s | 1 s | `parked` release handoff across photo mode and travel when a holder lets go vs keeps holding | new (dec26) |
| camtune | 30 s | 1 s | calm stick/camera caps, sensitivity setting, canopy camera clearance, tutorial trigger on new story slots | new (b40) |
| difficulty | 60 s | 1 s | an old save is Easy with 2.17 values; set_level; Hard values. At every tier every story destination resolves, and the tiered ones are dry, free of buildings, level, in the map and connected to the route graph; Medium/Hard pizza stops are farther. Hard pays 1.5x; a mid-mission switch keeps the place and pays the starting tier; SRT World Mission stops per tier | check_b39_difficulty 1-5 |
| playtest | 90 s | 4 s | end-to-end story, cutscene, weather and activity regression checks | new |
| cottage | 90 s | 3 s | cottage lifecycle, decorating card, shop routing and stored purchases | new (dec26) |
| story | 60 s | 4 s | every reachable quest's places resolve; next_mission walks the six chapters in order and each grants its ear; story complete opens gigs; journal story rows. Gating after Mike's first shift. All eight stand in town after the story. All 12 World Missions and 20 reachable gigs start and complete (final talk with the real giver) and pay their tier at Easy, Medium and Hard. Cameron's greeting has at most 3 Accepts plus Just chat. Briefings name only real people | check_b35_story chain, check_b39_cast 3 |
| zoo | 30 s | 2 s | lazy: not built away from Cleveland Park, built at the gate with the verified roster, unloaded on leaving | check_zoo |
| stream | 75 s | 46 s | 30 s of real streaming: the rider is carried round a 4.7 km loop (Falls Park → Main St → Court Square → downtown → out west and north to McHan St → east to Cleveland Park → back) with physics, traffic, crowd and clock running. Frames keep coming, the rider never ends up under the ground, the place round the rider finishes loading, no script errors | new |
| geometry | 60 s | 33 s | b47: the Main St downtown core (48 m either side of the centerline, `tools/geometry_audit.gd`). Building volumes (OSM boxes, storefront modules, City model buildings, house / mill kits) do not overlap or stand one inside another, share a facade facing the same way, or leave a 0.72-1.3 m wedge slot; the hero facade skins over their City massing have no culled / inverted wall showing the massing, no coplanar face and no massing proud of the skin; on three Main St tiles no pair of ground layers lies within 1.2 cm beyond the road-ribbon baseline (`GROUND_CAP`). `SMOKE_BREAK=geometry` puts a box inside a City building | new (deep: `tools/audit_geometry.gd`) |
| save_reload (2nd process) | 280 s | 118 s | in a fresh process, Continue on slot 1 and then slot 2 through `main.select_slot` (scene reload + `main.begin`, as a player would) restores each slot's file, bucks, owned, position (< 3 m), difficulty and appearance. The day must match; the hour may drift by what the real load time is worth at the saved hour (≥ 1.5 h allowed) | check_b39_save read |

Measured on this box (40 cores), 2026-10-06: 191, 192, 193, 191, 193 s (five clean runs). The main phase takes ~134 s; the reload phase takes ~120 s, of which ~58 s per slot is the world build.

## Optional deep checks: tools/run_check.sh

```sh
tools/run_check.sh check_b39_cast                 # temp XDG_DATA_HOME, timeout 180 s, log in build/checks/
tools/run_check.sh --timeout=300 check_b39_cast  # raise the timeout only for a check known to be slow
tools/run_check.sh --timeout=300 --fps check_b36_district_api   # adds --fixed-fps 60 (takes ~225 s)
tools/run_check.sh --guard check_focus.py         # under tools/with_data_guard.sh
```

Run the deep checks for the area you changed:

| area | checks |
|---|---|
| story, missions, cast | check_b39_cast, check_b93_knox_finale, check_b39_difficulty, check_b32_progression, check_b33_missions, check_b37_story, check_handwork |
| rhythm (concert) | check_b39_rhythm, check_b36_stage, check_b38_finale_timing |
| clothes | check_skirt (legs stay under skirts in every clip and ride, near and far; ~30 s), check_guest_wardrobe, check_sunday |
| UI | check_touch_tutorial, check_clipboard_pose, check_b40_tutorial (`-- --touch` exercises the real Android Jump button), check_b39_ui, check_b35_ui, check_b33_deck_ui, check_b36_collection_fit, check_b36_map_close, check_b31_map_pad |
| saves | check_save_recovery, check_online_sync, check_b39_save (multi-process: share `SRS_DATA_HOME`), check_b16_slot_reload |
| starting the game | check_draw_thread (when a Steam Deck restarts once and when the drawing thread is switched off), check_b84_terrain_startup, check_startup_loading, check_pipeline_seed, check_city_tile_seed, check_input_guard |
| world, geometry | audit_geometry.gd (b47: ranked overlaps / skins / ground z-fights / colliders with coordinates; `cd game && godot --headless --path . -s res://../tools/audit_geometry.gd -- [--city] [--build-cache]`, ~3 min, report in build/b47/geometry/audit.json), check_b39_world, check_b38_bridges, check_b36_crossings, check_b36_landmark_gaps, check_world (slow: `--timeout=900`), check_spawn_dry (`--timeout=900`, ~460 s), game/district/tests/check_npc_dry.gd (`--timeout=300`), check_terrain |
| district | game/district/tests/check_b36_district.gd (`--timeout=300`), check_b36_district_api (`--timeout=300 --fps`) |
| perf | check_nearby_scenery (tile canopy order and two-sided gateway), check_startup_loading, check_perf.sh, check_low_cadence, check_foliage_low, check_tree_popin (timings belong on the Mac; see docs/CHECKPOINT-b39-perf.md) |
| data, generators | check_content.py (data/ sources vs the shipped game/data/content copies, plus schema), check_b32_lore.py, check_focus.py, check_osm_sandbox.sh, dry_run_build.sh (never a real build; docs/TESTING.md) |

### The party

The old Party Mode was removed in December 2026, and its about 380 checks, renders and bakes with it (they are in git before
that). `tools/check_party_door.gd` walks through the door that is left: title, party, title, several times, then a
story and a party again (`-- --rounds=3 --no-story`, `-- --party` for the launch argument). The games of the new party
live in `game/games/`:

- `tools/party/play_check.sh [games]` plays every game and race with 2, 8 and 12 guests, one wandering person and computers, from
  the card to the places (about 3 min, 27 runs, `JOBS=` at once): everybody moves, somebody scores, nobody falls out, it ends.
- `tools/party/net_check.sh [game] [--from-title]` plays one game online on this computer: a relay, a host and a guest, from the
  room code to the places and back (about 40 s). With `--from-title` the guest types the code into "Join a friend".

A file whose first lines carry `# SRS-CHECK: peer`, `fixture` or `input` is not run by itself: a peer is started by its
.py runner, a fixture is extended by other checks, an input check verifies the output of a bake it is given.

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
| archive/check_b35_story.gd | b35 | chapter order, Knox final, ears grants, gig gating, finale | ARCHIVED (b110: Knox’s old six steps; see mod_story, check_b93_knox_finale) | updated for b39 cast; release gate b35-b39 (84/0 in b39) | ~120s (HITCH t) |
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
| check_b9_art_pack.py | b9 | all six current loading textures match the platform's staging imports | RELEASE-EXPORT | called by tools/build_release.py for Linux and Android | ~1s (est) |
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
| check_toy_audio.gd | core | Free Play toy shots, falls and pickup cues, rolling sounds | KEEP-DEEP (dec26) | tests `game/toys/freeplay_toys.gd`, fall cues and wheel/foot surface loops (old Party cases removed) | ~6s |
| check_b85_trail_bridge_motion.gd | b85 | a real rider crossing the Unity trail bridges along the Unity Park North -> Falls Park centerline | KEEP-DEEP (b93) | b93: the centerline and sampler are inlined; they came from party/greenville_routes.gd (Trail Sprint, deleted) | ? |
| check_startup_loading.gd | core | startup focus, loading card, slot boot | KEEP-DEEP (dec26) | Story/Free Play startup focus, slot selection, loading ring timeout and route warmup (old Party launch cases removed) | ? |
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
| check_ground_crowd_audio.gd | core | bike ground loops on contact/takeoff, retired crowd beds stay silent | KEEP-DEEP (b93) | b93: breathing loops retired in 5c08ba0; asserts they are not recreated | ~7s |
| check_toys.gd | b52 | toy blaster / stand draw and triangle budgets | KEEP-DEEP (b93) | b93: proper PASS/FAIL + exit code (bare assert hung); foam budget 5 draws / 1200 tris after the 2.54.1 rebuild, others keep 3 / 400 | ~6s |
| check_b84_couch_view_lifecycle.gd | b84 | co-op shared/split view lifecycle, root 3D restore | KEEP-DEEP (b93) | b93: host stand-in gained travel_pending (2.57.0) | ~30s |
| check_party_door.gd | dec26 | title -> Party Mode -> title round-trips, `--party` flag, story-then-party | KEEP-DEEP | walks `game/ui/party_door.gd` into `game/games/show.tscn` and back; saves untouched | ~30s |
| check_input_guard.gd | dec26 | blocks city actions while transitioning into Party Mode | KEEP-DEEP | tests `game/ui/input_guard.gd` against bare host | <5s |
| check_city_tile_seed.gd | dec26 | prepared city tile seed metadata and lookup (`game/world/city_tile_seed.gd`) | KEEP-DEEP | renamed from the old party-tile seed check | <5s |
| check_city_tile_generator.py | dec26 | verifies a completed packed city tile bake (`--report`, `--provenance`) | KEEP-DEEP | `# SRS-CHECK: input`; run right after `bake_city_tiles.gd` | <5s |
| party/play_check.sh | dec26 | all 6 Party games + 3 Greenville Cup tracks with 2, 8 and 12 guests | KEEP-DEEP | 27 headless runs (`party/play_check.gd`) | ~3m |
| check_online_sync.gd | 2.72 | online guest wallet, in-flight purchases/rewards, wardrobe look sync, Reedy Rides/FoodCounter cross-holds, indoor-host outdoor garden/magnet sync, host loss cleanup | KEEP-DEEP | merges check_guest_sync, check_guest_rewards, and check_counter_sync using guest_sync_fixture.gd | ~10s |
| check_save_recovery.gd | 2.72 | save-slot safety, unreadable/damaged index recovery, legacy migration, join cancel/disconnect/rejoin recovery, serialized prepare_connection_world(), co-op SUNK_Y ground patch | KEEP-DEEP | merges check_slot_safety and check_online_recovery using guest_sync_fixture.gd | ~15s |
| party/net_check.sh | dec26 | local relay + host + guest online Party round-trip (`--from-title` optional) | WEB/NET | drives `party/net_check.gd` against `server/relay/relay.py` | ~40s |
