# 2.12.0 (b33): missions that end, calm nights, Furman College Way, Deck UI, no load freeze

Published 2026-10-04 at https://bmeares.com/greenville/update/. Patches from all 13 compatible releases (2.4.0 to 2.11.0) on every platform: Linux and macOS 55 to 58 MB, Android 61 to 64 MB, all under the client 64 MiB limit; full pack 440.5 MB desktop, 262.8 MB Android. build_small_launchers (APK 31,655,404 bytes) and check_updater passed.

Android version code 25, ABI 2 (project.godot unchanged apart from the version). Requested by Bennett on 2026-10-04 after playing 2.11.0.

Details are in the per-pass checkpoints:
- [CHECKPOINT-b33-missions.md](CHECKPOINT-b33-missions.md)
  - Mike's pizza job is now one delivery to 5 McHan St, then back to Mike.
  - No quest restarts once finished. The root cause was the `repeatable` flag plus replay offers.
  - New "Mission accomplished" card (`game/ui/mission_complete.gd`), a player `celebrate()` hop and spin, and a sound cue.
  - A "mission is over" opening line for every giver, a Missions section in the journal, and NPC tags/prompts that show mission state.
- [CHECKPOINT-b33-visual.md](CHECKPOINT-b33-visual.md) and [CHECKPOINT-b33-qa.md](CHECKPOINT-b33-qa.md)
  - Night windows decide one stable lit state per window cell (`night_windows.gdshaderinc`). Before, it was per-pixel or per-LOD-instance noise.
  - Buildings light their own windows, which removes one overlay pass.
  - Exposure is tuned so storefronts read as warm glass rather than white slabs.
  - Guide arrows: the route holds unless you leave it (22 m for 1.5 s); chevrons sit at fixed 10 m spacing and fade in and out, offset into the travel lane.
- [CHECKPOINT-b33-geometry.md](CHECKPOINT-b33-geometry.md)
  - The `old_mill_garden` disc and blocks are removed from the S Main lanes, along with bridge planters, picnic tables, a sign post and wall caps found in the lanes.
  - Furman College Way: 261 m, car-free, graded, from the SRT to the Howe St roundabout, plus a Falls Park link with a ramp.
  - Both are in the story-route graph.
  - Terrain map prep moved off the main thread.
  - Launch caches rebaked.
- [CHECKPOINT-b33-deck-ui.md](CHECKPOINT-b33-deck-ui.md)
  - Text and menu size setting (Large by default on a Deck).
  - Pad-reachable save-and-return.
  - Menu input no longer leaks into gameplay.
  - LB/RB tabs, right-stick scrolling, and a gold focus frame.
  - 23 screens checked at 1280x800.
- [CHECKPOINT-b33-deadlock.md](CHECKPOINT-b33-deadlock.md)
  - 2.11.0 can hang forever while loading on 8-thread machines, because the worker pool starves inside threaded loads.
  - `game/world/load_gate.gd` caps background loads in flight to 3.
  - Mac Mini: 20/20 Forward+ and 8/8 Mobile boots loaded.
  - The fix is GDScript only, so no installer is needed.
- Updater: `tools/publish_updates.py` now builds patches from every compatible older release, not just the newest two. Players who skipped versions get a patch instead of the full download, and the publish log prints COVERAGE per platform.

## Verification before export

| Check | Result |
| --- | --- |
| check_content · check_world_missions · check_b27_activity_data · check_b32_lore (py) | pass |
| check_b33_missions | 90 / 0 |
| check_b33_deck_ui | 174 / 0 |
| check_b33_guide | OK |
| check_b33_geometry | PASS |
| check_b30_games · b31_map_pad · b32_progression · b32_lore · b27_story_guidance | 62/0 · 23/0 · 105/0 · 49/0 · 22/0 |
| check_statues_offroad | PASS |
| boot 600 frames | no script errors |

A late fix: `world_missions.gd` now null-guards `arena` before it exists. Without the guard, check_b27_story_guidance logged script errors.

Known open items:
- **Small UI leftovers:**
  - The Actions screen has two Close buttons.
  - "Unity Park" appears twice in Info Cards.
  - World Missions rows repeat a "More stories to finish ·" prefix.
  - Map labels crowd at the widest zoom.
  - Game updates has no themed panel.
- **Furman College Way details:** the coping walls end square at the link ramp.
- **Older checks:**
  - check_traffic fails with one car stuck on a living street.
  - check_story_overhaul, check_first_five and check_b27_missions are stale.
- **Hardware:** no physical Steam Deck test.
