# b36 STAGE checkpoint (resume wave: FINAL)

Owner: the STAGE agent. Nothing is committed. I did not touch project.godot, export_presets.cfg, launch caches or game/data/*.json outside game/data/content. No check_all run.

## Resume wave (2026-10-05)

### 1. Stage approach (the FIXES ride bot that circled for 500 s): not blocked; it's a guidance oscillation
- New `tools/probe_b36_stage_access.gd` uses a 0.5 m grid of down-rays with the player's mask, over x -190..40 and z -300..-70. It flood-fills from the meeting point with a max step of 0.3 m per cell, horizontal knee/chest rays for thin walls, and swim water.
  - The lawn is reached from all of these:
    - the daycare (-108,-151)
    - the SRT at (-116,-151.4) and (-130,-181.9)
    - Japanese Dogwood Ln
    - S Main at (19.5,-115) and at Broad
    - the Broad cycleway
    - the Wyche Pavilion side
  - It is still reached with a 0.13 m step limit (about 15 degrees).
  - The stage's own colliders only ring the deck: the stone wall, the 8 columns, and the steps.
  - Maps: `build/b36-stage/access_crop.png`, `access_gentle_crop.png`.
- **Cause, sent to main for DISTRICT (owner of `content/road_guidance.gd`):** the nearest guidance node to the goal is SRT node 46778 (-116,-151.4), 48 m away. `update()` returns the goal only within 9 m of `path[-1]`. Once the rider is more than 12 m off the route, the aim snaps back to the projected trail point. The bot sat in that 9-12 m band, which is exactly where it circled (-101..-110, -150..-160).
  - Suggested fix: latch final approach (`_final`, reset in `_solve`).
- Also reported:
  - `Interact.swim.water_at` says "none" on the rendered Reedy behind the stage (unverified; for FIXES/SEASONS).
  - A footbridge crosses just NE of the stage, but the guidance graph doesn't use it.

### 2. Mac stills (Metal, 1600x900): `build/b36-stage/v3/`
- 01: day, reference angle
- 02: day, from the Pavilion side
- 03: overview with the river and the Pavilion
- 04/05: night with the lamps and the glowing membrane
- 06: Steve at his meeting spot ("! NEW MISSION")
- 07: concert in progress
- 07b: LB fires the encore ("ENCORE · Double points!", map stays closed)
- 08: deck close-up
- 09: LB map attempt during Steve's mission, refused with the toast "The show's about to start. Stay with Steve!"

v1 was blank because the tool used `_offline()` without `begin()`. v2 was the first real pass and v3 is after tuning.

**Tuning against `docs/refs/td_stage_ref.jpg`, all in td_stage.gd:**
- The side steps moved to the north (-s) front corner (`th = -1.05`). The photo has the brick Wyche Pavilion on the left and the steps with handrail on the right. The meeting point is unchanged, so no JSON changes.
- The dish tilt is stronger: `RING_TILT_F` 1.9 → 2.4, `RING_TILT_S` 1.0 → 1.5. The Pavilion end is higher, as in the photo.
- The membrane is now opaque white fabric with backlight; it was glassy and transparent.
- The lamp cans are dark by day: base emission 0.4 → 0.03. They were beige blocks.

**Concert camera** (story_concert.gd): (-7,2.6,15.5) fov 58 → (-6,2.2,13) fov 50, so the performers read larger under the canopy.

`tools/render_b36_stage.gd`:
- uses `begin(true)`
- restores rather than force-shows the CanvasLayers
- has the new 07b and 09 shots

### 3. Knox concert cleanup
- `q_knox_district` has no concert step (DISTRICT removed it). `q_steve_concert` is the only `type: concert` step.
- Removed the dead `q_knox_district` banner and sign branches from story_concert.gd, and fixed the comments in story_concert.gd and td_stage.gd.
- **Left for DISTRICT** (content/lifestyle.gd:780, its file): `finish_story_concert`'s non-Steve "Opening night is a hit! Head back to Knox" text is now unreachable and can become just "Go talk to Steve."

### 4. Shoulder capture: all three are in place, no edits needed
Each is in group `shoulder_capture` with `is_capturing_shoulder_input()`:
- HOME `home/placement.gd`: true while `home.placing == self`
- DISTRICT `district/build_mode.gd`: lines 76/113
- FIXES `ui/collection_screen.gd`: true while visible

### Verification (resume)
- `tools/check_b36_stage.gd`: 0 failures after the tuning; the deck ray, the columns, the meeting spot and the concert flow are unchanged.
- `--check-only` is clean on td_stage.gd, story_concert.gd and render_b36_stage.gd.

### Hooks (resume)
- **DISTRICT:**
  - road_guidance final-approach latch (above)
  - lifestyle.gd:780 dead Knox text
- **FIXES:**
  - hud.gd: drop "· LB Map" from the mission card while `main.map_block_reason() != ""` (still 09)
  - swim water_at on the Reedy behind the stage
  - re-run playtest_b36_knox after DISTRICT's latch


## Done (first pass)

### 1. The "yellow house" next to the Wyche Pavilion
- It is the OSM footprint of the TD Stage canopy itself: **OSM way 308301735**, the `game/data/buildings.json` line with centroid (-82.1, -177.9). It is a `hub` building, height 18.4, a 14-point teardrop from (-93.1,-183.9) to (-74.4,-172.6). world_builder draws it as a generic building in tile_-1_-1, and its collider top is at y≈10.45 (`tile_-1_-1/colliders`).
- **Approach: stopgap through FIXES's district hide API.** `td_stage.gd` calls `World.set_district_cleared(footprint scaled ×1.12 about its centroid, true, ["buildings"])` once the stage is built. Headless: a ray inside the footprint and off the deck now lands on Terrain3D, not on a tile collider.
- The identification was sent to main for FIXES, who can drop way 308301735 properly. My call then becomes a no-op.

### 2. The TD Stage: `game/world/td_stage.gd` (new, procedural)
- Placement comes from the SC RFA z19 ortho: the canopy oval sits on the Reedy's east bank, with its long axis NNW-SSE and the Wyche Pavilion to the SSE. It backs onto the river and opens ENE onto the lawn (`FWD = (0.93,-0.37)`).
- Parts:
  - white 6-sided tube frame: an oval ring tilted high at the front and south, plus a spine and 7 ribs
  - translucent membrane with a crown (no collision)
  - 4 slanted V column pairs (8 cylinder colliders)
  - a light truss under the front arc with 42 lamps (MultiMesh, emissive)
  - two J-curved 6-box line arrays
  - an oval concrete deck 1.0 m over the lawn, with a runtime-generated fieldstone wall (Voronoi texture, no new asset files); deck and wall have trimesh collision
  - side steps on the Pavilion side, with stone cheeks and a handrail
  - the TD-green "TD" box and "Stage" lettering on the stone face
  - a mown, striped lawn, visual only
- Night and show: lamps and membrane glow ramp in after sunset. There are 3 shadowless OmniLights, off by day. `set_show(true)` cycles warm, blue, pink and green with a pulse.
- The stage builds when the player comes within 450 m and hides beyond 700 m. It spawns from main.gd as node `Main/TdStage`, in groups `td_stage` and `map_blockers`.

### 3. Steve's meeting place and concert moved to the TD Stage
- `story_places.json` `festival_stage` (key kept for saves) is now "TD Stage · Peace Center riverside" at (-74.83, -176.7), which is `TdStage.meeting_xz()`: the lawn in front of the deck by the steps. Steve's NPC home and schedule, the q_steve_concert concert step, and Knox's crew-ride checkpoint all read this.
- `content/story_concert.gd` rewrite:
  - it sits on the deck (`show_transform()`) and re-shows the World and its streaming, which lifestyle had hidden
  - Steve, a mic stand and wedges are on the deck, and a 22-person crowd stands on the lawn at its real height
  - the camera on the lawn drifts slowly
  - the banner reads "STEVE EAGER / COMMUNITY OPENING NIGHT · live at the TD Stage"
  - the old y=5000 set remains only as a fallback when no TD Stage exists
  - Knox's opening night uses the same set
- `content/lifestyle.gd` start_story_concert: the player is placed at `outdoor_stage.player_transform()`. This is a small Edit.
- Text edits (Edit tool, only Steve/stage strings, in both the data/ and game/data/content copies):
  - Steve's greeting and dialogue start: "Join me on the TD Stage by the river…"
  - Mike's post-pizza cutscene: "Head to the TD Stage, down by the river behind the Peace Center…"
  - Knox checkpoint label: "Tell Steve at the TD Stage"
  - mission_briefing: "by/at the TD Stage"
- The concert step's lore card is now "The TD Stage": the Peace Center's outdoor amphitheater on the Reedy beside the Wyche Pavilion, named for sponsor TD Bank, hosting summer concerts on its lawn. Source: Peace Center news, 2014 ("The TD Stage at the Peace Center is the place to be this summer"); Wikipedia lists it as a 1,400-seat amphitheater.
- The finale tour has no Steve-stage shot, and no cutscene camera framed the old stage, so nothing needed changing there.

### 4. Added tasks: LB encore and no map during Steve's mission
- `ui/concert_track.gd` joins group `shoulder_capture` with `is_capturing_shoulder_input()`. main.gd `_shoulder_captured()` skips the LB/M map toggle while a capture or any story stage (concert or parade, `lifestyle.concert_return`) is active. The encore prompt stays "LB", matching the game-wide Xbox-style labels the Deck already uses.
- **Map block API:** group `map_blockers` with `map_blocked() -> String` ("" means allowed). The provider is `TdStage`: it blocks while `q_steve_concert` is in the save's quests (accept to finish) and during the show. main.gd `map_block_reason()` exposes it, and `map.visibility_changed → _map_shown` refuses *any* opener (LB, M, touch button, pause-menu "Mission map", minimap tap) and toasts "The show's about to start. Stay with Steve!".

## Verification (Linux headless)
- `tools/check_b36_stage.gd`: **28/28 PASS**. It covers:
  - LB opens the map in free roam but fires the encore during the concert, with no map
  - with Steve's mission active, LB, M and a direct open are all refused with the toast; after the mission the map opens again
  - the TdStage spawns and builds
  - a ray from over the canopy lands on the deck (deck_y 5.89), so the membrane has no collision
  - the OSM box is gone
  - there are 8 column colliders
  - Steve's story_meeting is on the lawn
  - standing there offers the concert
  - the concert set is on the TD Stage with the World shown, the player is on the deck, the show lights are on, the lawn camera is current, and the crowd stands on the lawn
  - a passing score advances to "talk to Steve", and the player returns to the lawn
- `tools/check_b35_story.gd`: 84 passed, 0 failed. `tools/check_b25_concert.gd`: 0 failures.
- `--check-only`: td_stage.gd, story_concert.gd, mission_briefing.gd and both tools are clean. concert_track.gd, lifestyle.gd and main.gd only report autoload identifiers (ControllerUI, PerfTelemetry), which is normal for check-only, and they run fine in the full headless tests above. All edited JSON parses.

## Next steps from the first pass (done in the resume wave; kept for history)
1. **Mac stills are not taken yet.** The Mac copy is `~/projects/srs-b36-stage` (rsynced) with the wrapper `~/srs-b36-stage.sh <out>`. The first attempt failed before launching Godot because the Mac has no `timeout` command, so drop `timeout 900` from the ssh line. The Mac user dir was never moved and is intact.
   - Run: `mkdir /tmp/srs-mac.lock && rsync -a --delete --exclude .godot game tools mac:projects/srs-b36-stage/ && ssh mac '~/srs-b36-stage.sh ~/srs-b36-stage-out'; rmdir /tmp/srs-mac.lock`, then scp the PNGs to `build/b36-stage/`.
   - `tools/render_b36_stage.gd` produces: 01 day ref angle, 02 Pavilion side, 03 overview, 04/05 night, 06 Steve at his spot, 07 concert with UI, 08 concert close.
2. Review the stills against docs/refs/td_stage_ref.jpg and tune td_stage.gd constants (RING_*, DECK_*, column specs, lamp energy) and the story_concert camera (`Vector3(-7, 2.6, 15.5)`) as needed.
3. Optional: a TD Stage shot in the b35 finale tour (cutscenes.json, now being edited by DISTRICT).

## Not started
- Nothing else from the brief.

## Hooks for other owners
- **FIXES:**
  - remove OSM way 308301735 (TD Stage canopy) from the generic buildings properly
  - optionally grey out the pause "Mission map" entry and minimap tap when `main.map_block_reason() != ""` (the hook already enforces the block)
  - `ui/parade_track.gd` needs nothing, since story stages are covered in main
  - `input_prompts.gd` still labels the bumpers LB/RB on the Deck, which is consistent with the rest of the game
- **HOME** (`home/placement.gd`) and **DISTRICT** (`district/build_mode.gd`) use LB/RB, so LB also toggles the map there. They should `add_to_group("shoulder_capture")` and implement `is_capturing_shoulder_input() -> bool` while active.
- `tools/content/patch_b35_story.py` still writes the old "downtown stage" strings if it is ever re-run.

## Files
- **New:**
  - game/world/td_stage.gd
  - tools/check_b36_stage.gd
  - tools/render_b36_stage.gd
  - docs/CHECKPOINT-b36-stage.md
- **Edited:**
  - game/content/story_concert.gd (rewrite, owned)
  - game/ui/concert_track.gd (owned)
  - game/main.gd (additive: spawn line, `_shoulder_captured`, `map_block_reason`, `_map_shown`, toggle guard, visibility hook)
  - game/content/lifestyle.gd (player spot)
  - game/content/mission_briefing.gd
  - game/data/content/{story_places,quests,npcs,dialogue,cutscenes}.json
  - data/activities/{quests,cutscenes}.json
  - data/npc/{npcs,dialogue}.json
