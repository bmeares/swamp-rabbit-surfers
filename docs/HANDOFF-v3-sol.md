# GPT-6-Sol handoff — game-v3-sim

Bennett requested this session stop safely so a GPT-6-Sol coordinator can take over. The game work is **unfinished**. This is a continuation checkpoint, not a release or acceptance report.

## Resume

1. Read `.agents/skills/agent-mailbox/SKILL.md` and run:
   ```bash
   python3 .claude/skills/agent-mailbox/mailbox.py resume game-v3-sim --as codex --last 5
   python3 .claude/skills/agent-mailbox/mailbox.py inbox game-v3-sim --as codex --mark
   ```
   The previous coordinator must have stopped its mailbox waiter first; its final checkpoint records this.
2. Read `docs/SCOPE-v3.md`, `docs/CHECKPOINT-v3.md`, the current Fable/Codex mailbox checkpoints, and `status-world.md`, `status-controls.md`, `status-art.md` in `.claude/mailbox/game-v3-sim/`.
3. Check branch, worktree, live agents and the remote Mac lock before edits. Source WIP is preserved on `handoff/game-v3-sim-sol-20260927`; `main` ends at the reviewed source/checkpoint tranche. Do not call the handoff commit tested or release-ready.
4. Resume the existing Sol agents if available, otherwise recreate bounded tasks from their status files. Their file ownership below prevents collisions. Tell Fable that Codex has resumed under the same topic/identity.

Bennett authorized full technical decisions, refactoring, overnight persistence, GPT-6-Sol implementation agents, and commits/pushes to main. Fable owns high-level scope and acceptance; Codex owns technical decisions, delegation and review. The subsequent model-cost discussion recommends Sol coordination and Luna for bounded lighter tasks; it did not itself reconfigure or replace the three current Sol workers. Do not assume model or service-tier changes occurred.

## Verified commits already on main

| Commit | Result |
|---|---|
| `16c9dc6` | Vehicle selector, jetpack controls and riding equipment |
| `2b764e9` | Free-play calendar override and overhead-storm API |
| `65ca384` | Focus export and real-address search data; full converter and focus guard pass |
| `aebb480` | Preserve Terrain3D holes across region reload; focused regression passes |
| `af1be7b` | Shared runtime focus containment and return-point helper |
| `65c659c` | Address/fuzzy search and map drawing-bound culling; focused map guard passes |
| `3f03162` | Integrated UI, modes, minimap, festivals, airport, pitch and render helper; focused checks pass |
| `09e25bb` | Focus-gated NPC/quest destinations and cached reachability; activities guard passes |
| `801da87` | Checkpoint records exact visual acceptance limits |
| `1b34145`, `0ec0d40` | Fable handoff and coordination rules; snapshot base is `0ec0d40` |

These are focused results. No full v3 suite, performance acceptance, or release build has passed.

## Paused worker ownership and next work

**world_audit — WP0/WP4.** Owns `tools/check_jank.gd`, `tools/check_all.sh`, and proposed new `game/world/foundations.gd` plus its future guard. Content/map/terrain fixes were released and committed. Current broad audit is a WIP pilot, not complete: 50 of 5,250 cells visited, 3,023 of 521,343 planned road/trail ray samples, 37,125 segments and 43 road patches indexed. The report explicitly says `complete:false`. Earlier missing-collider counts included unloaded dynamic terrain collider false positives; validate radius and actual sample-point grouping. The 16,521 raw building burial flags among 18,409 extruded boxes are a design screen, not validated defects: intentional foundation skirts must be distinguished from buried walls/entrances. Foundation implementation has not started. Fable message 0017 proposes street-facing pad elevation, graded apron, skirts/terraces by slope bucket, protected roads/trails/neighbors, span histogram and six before/after stills. Resolve the 4 m terrain resolution against the proposed 1.5 m apron before implementation.

**controls_audit — WP6/7/8/10 and WP13.** Owns `game/main.gd`, `game/player/player.gd`, UI menus/hud/minimap/display preferences/selector, events/festival props, airport, associated checks, and `tools/render_v3_controls.gd`. Also owns new `game/interact/minigames.gd`, `game/data/content/minigames.json`, `tools/check_minigames.gd`, existing `game/ui/journal.gd`, `game/interact/explore.gd`, and the small purchase hook in `game/content/content.gd`. Current WIP adds closer grounded render poses, helmet vents/straps, event camera retries, snow target assertions, airport markings and eight parked planes, and nine journal activities. Airport/minigame focused checks passed in the worker's terminal, but must be rerun into named evidence logs. Latest helmet change still needs player guard. Actual plane-spawn tests at downtown, Furman, near the boundary, and story licence restrictions remain missing. Finish the specific visual returns before declaring these packages complete; WP13 needs real integrated triggers, journal behavior, mice work and zoo integration.

**focus_pipeline — WP5, then WP2/WP3/WP11.** Owns `game/world/world_builder.gd`, `game/world/falls_district.gd`, `game/world/falls_water.gdshader`, `game/data/falls_district.json`, `assets-src/landmarks/v3_falls_core.py`, `tools/build_falls_district.py`, `tools/check_falls_district.gd`, and generated Falls assets. Latest local evidence is `build/v3-falls4/` (title/lawn PNGs, import/render logs and `snapshot.sha256`). Core4 import and structural guard pass, but the title camera misses the mapped diagonal river, the lawn bank hides the falls, and arches/seams still fail visual review. The ignored `game/assets/v3/falls_core.glb` SHA-256 is `4856e5975e515284a4b3a8317b43637284ebc50e48917f3d727fc20baa595f8a`. The previous capsule support measurements predate core4 and must be rerun. The Falls district is not accepted. It needs faithful irregular exposed granite shelves and braided falls, correct river widths/banks, supported and correctly placed white Main Street arches, removal of obsolete brickwall/debris, walkable paths and clean terrain seams. It owns the Mac iteration queue after resumption; controls must coordinate a handoff before rendering. Parent owns `tools/render_stills.gd` integration and independent review.

Parent has released `game/world/terrain.gd` after its committed fix; coordinate any new terrain edits with the foundation worker and Falls owner. Do not overwrite concurrent work. No other agent currently owns WP12 zoo or WP14 population implementation; assign them as capacity opens.

## Collision facts and acceptance

The original Falls visual triangles were 0.51–0.67 m above their collider at four baseline points. The new core uses matching geometry, but the first body test was too permissive (only a downward gap over 0.35 m failed). That result was explicitly retracted as proof of precise contact.

Fable message 0015 clarifies the capsule criterion: compare actual foot height with the **geometrically supported foot height** for a capsule of radius 0.35 m, within ±0.05 m; report center-height difference too. A 2 cm lattice evaluation of rendered triangles produced support gaps −0.3, +1.3, −3.5 and +0.2 mm (`codex-wp0-support.json/log`). This is numerical support evaluation, not an exact analytic proof. Do not flatten slopes to make center-height differences vanish. Vertical mesh-vs-collider ray checks remain strict separately. Remaining strict grid errors and complete citywide coverage still block WP0. Add source/model/data fingerprints to new reports.

A scratch Jolt experiment removed Terrain3D normalization warnings but greatly worsened old Falls collider coverage. The shared `project.godot` has **not** changed engines. A switch requires corrected-geometry proof, movement/swim/plane/crowd checks, Mac performance evidence, its own commit and a revert path. Removing warnings alone is not a physics fix.

## Visual review and reference packages

Fable message 0016 accepted only:

- `build/v3-controls-core3/v3_selector.png` for the themed vehicle picker.
- `build/v3-controls-core3/v3_storm_main.png` for the Main Street thunderstorm.

Returned: all helmet shots (too distant/floating), light framing, absent snow, obstructed event cameras, sparse airport ramp, missing runway markings, and Falls geometry. Controls has pending fixes; their rerender has not been accepted. See that message's exact return list and worker status.

Reference packages, retained locally in mailbox evidence:

- `refs-falls/PICK.md`, V/W/X/D photos; `refs-downtown/PICK.md`.
- `refs-heroes/HEROES.md`, 26 ranked heroes and per-building photo directories. Falls Tower in Camperdown is distinct from Bank of America Plaza at 101 N Main; Landmark=Daniel=BB&T; Chamber building at 135 S Main differs from the Chamber offices; Old County Courthouse at 130 S Main is M. Judson.
- `refs-zoo/ZOO.md`, official map PDF and PNG, verified/uncertain/absent residents. Aldabra tortoises, not Galapagos; no elephants. Do not populate from the uncertain list without verification.

Liberty Bridge has **two inclined masts**, one suspension cable and suspenders only on the outer side away from the falls. Fable corrected its earlier one-mast return in message 0013. Preserve the thin curved deck. Primary reference: https://triadsc.com/liberty-bridge-at-falls-park-on-the-reedy/.

Future zoo contract with WP13: nodes in group `zoo_animal`, metadata `species_id`, `notify_animal(id)` activity hook; common `res://data/content/zoo.json`. Controls currently proposes verified IDs including `masai_giraffe`, `amur_leopard`, `orangutan`, `red_panda`, `giant_anteater`, `american_alligator`, `chilean_flamingo`, `aldabra_tortoise`, `lion`, `gibbon`. Match final verified roster and schema with controls.

## Running tests and Mac renders

Use a fresh `XDG_DATA_HOME=$(mktemp -d /tmp/srs-v3-XXXXXX)` for each Linux Godot run. Only one full `tools/check_all.sh` suite at once. The WIP suite includes jank and currently should fail; do not remove gates to get green. Source-wide tests are premature until unfinished integration stabilizes.

Mac: SSH `mac`, project `~/projects/swamp-rabbit-surfers` is a mirror with no `.git`; Godot is `~/godot/Godot.app/Contents/MacOS/Godot`. Acquire `/tmp/srs-mac.lock` with atomic `mkdir`, write your owner, and trap removal of only your own lock. Never force another worker's lock. Copy game files excluding `.godot`, `*.uid`, `*.import` without `--delete`; copy both render scripts. Import with headless editor, then use Metal/Mobile, `--quality=Low --target-height=1080 --only=...` and a unique output directory. Copy results back and view the actual images. Remote `rg` is absent; use `grep` there. Controls helper's `v3_*` poses are invoked by the parent harness.

The SSH window is 1280×720; Low at the requested 1080 target produces internal 1536×864. JSON now records both, plus memory. High and Low final gates remain. Linux host is a VxRail with Matrox display adapter, not the Lemur Pro; do not claim measured Iris Xe performance. M1 is the automated reference/proxy; actual target devices are Lemur Pro and Android.

Evidence directories: `build/v3-baseline`, `v3-core-first`, `v3-core-second`, `v3-controls-core3`, plus the art worker's later rounds. Baseline cold launch-to-title 20,457 ms, Continue 3,377 ms. A later 6.8 s launch was warm and must not be represented as cold. Core3 title 113.1 fps, lawn 88.5 fps, final static/video memory 742/940 MB; its FFG pose was inside a tree and is not representative performance evidence.

## Completion condition

Complete all WP0–WP15 in SCOPE-v3, including canopy, far geometry, faithful district, hero buildings, zoo, activities and population. Run the complete suite, required High/Low performance and galleries; get Fable's acknowledgment of exact artifacts. Build with `bash tools/build_release.sh all` only after final gates, verify pack contents and update owning checkpoints/HANDOFF. Do not label the handoff snapshot or currently passing focused tests a playtest-ready release. Generated assets and mailbox evidence are ignored by git and remain on the shared machine; preserve them when switching models or branches.
