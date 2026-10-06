# 2.6.0 — World Missions, swimming, and retrievable info cards

Published 2026-10-03 at https://bmeares.com/greenville/update/. Build b23, Android version code 16, native launcher ABI 2.

## Scope

The user requested repaired swimming, information cards that can be minimized/hidden/dismissed/retrieved, more Greenville missions using the wider map, and an explicitly delegated maximum-effort character/gameplay design pass. The `world_expansion` subagent owns new mission data and the World Missions activity module; the root agent owns runtime integration, water animation, information UI, validation and release.

The six new fictional neighbors and locally researched projects are documented in `WORLD-MISSIONS-b23.md`. Existing story IDs and slot format are retained. World Missions are chosen from the pause menu, with acceptance at the neighbor's physical location. Collectible souvenirs, friendship and Rabbit Bucks persist with the slot.

## Root implementation

- `player/water_motion.gd` bakes surface-aligned crawl, upright sculling/tread and a diving stroke for the actual imported skeleton proportions. Both LODs use the same library. The crawl has alternating arm recovery and flutter kicks; sprint speeds the stroke. Articulated upper back/head preserve bone lengths. Swim exit clears sprinting and activity pose.
- `ui/info_cards.gd` archives discoveries per slot, offers Read/Minimize/Dismiss, auto-minimizes after eight seconds, and provides a Pause → Info Cards reader with an automatic-card hide preference. Existing read landmark lore remains accessible. Mission suppression applies to both floating panel and retrieval dot. The redundant place-name banner now uses the shared archive.
- Mission guidance offers Minimize/Hide; Pause → Info Cards can restore it. Mobile auto-minimization remains. Photo objectives use Camera/RB/P labels for their input context.
- `story_routes.json` expands to the mapped northern trail, with 48,782 vertices and 50,053 edges. A specific 0.86m join at Unity's at-grade trail entrance connects the separately surveyed trail and street networks. No generic planar crossing joins are introduced. Furman's bell is beyond the surveyed trail, so the last approach uses its beacon. Graph construction remains threaded.
- No terrain/geometry inputs changed. The four verified geometry caches were rekeyed from 2.5.1 to 2.6.0 after checking their input hashes; cache payloads are unchanged. Native ABI 2 updater/launcher boundary is unchanged.

## Validation to date

Evidence under `build/b23-qa/`:

- `swim.log`: three new clips on all six imported rigs (casual, wardrobe male/female, both LODs), finite/continuous loop positions, head surface/submersion, body orientation and preserved bone lengths pass.
- `swimming-poses.png`, `swim-render.log`: rendered crawl/tread/dive poses across five phases, visually inspected.
- `locomotion.log`: existing 3,870-pose locomotion and real-player gait/wall-idle regression passes; maximum stance drift 5.55mm, matching LODs.
- `routes.log`: Unity-to-Furman route has 598 vertices and approximately 6.13 miles including final approach; tested route update took about 2ms on this host (not device performance evidence).

- `cards.log`: discovery, minimize/restore, dismissal, suppression, archived reading, logical viewport bounds, mission hiding and per-slot persistence pass.
- `cards-render.log` plus phone/landscape/Deck-layout PNGs: six information/mission panel bounds checks pass. Visual review caught and fixed retained oversized panel height, and caught/fixed the compass needing a redraw when guidance visibility changes. World board, planning, stencil and echo activities were rendered and reviewed in portrait.
- `gameplay.log`, `scenes.log`: existing b22 rhythm/gameplay and parade scene/reward/restoration regressions pass.
- `content.log`: 59 NPCs, 38 quests, all existing content consistency rules pass.

- `world-missions.log`: 118 assertions pass, including six NPC spawns and all 29 streamed, dry destinations with matching physical support and standing-capsule clearance. Activities, stale callbacks, route teleport/reload recovery, ordered stops, one-time rewards, friendship and practice safeguards pass.
- `world-content.log`, `world-rules.log`: 36 objectives, 19 checkpoints, five planners, two solvable stencil puzzles and one three-round echo challenge validate.

Physical Android, macOS and Steam Deck validation is not available on this host.


## Release and patch verification

All three full exports passed their required asset/pack checks. Linux native smoke passed; Android was signed and checked; Linux/macOS archives passed integrity checks. Small launchers were built once after the full exports. The final Android installer is 31,655,393 bytes. The macOS export regenerated a missing framework Info.plist; physical macOS launch remains untested. Known Godot renderer/resource teardown warnings remain in test logs, with no script/parse/compile errors in the selected checks.

The publisher verified every patch reconstruction and signed the manifest before updating the live channel. Full data are 439,905,584 bytes for Linux/macOS and 262,259,566 bytes for Android. From 2.5.1, patches are only 1,509,844 bytes for Linux/macOS and 7,505,130 bytes for Android. Resource-copy patches reuse unchanged content even where cache filenames changed. A client predating patch support may still need a full download to receive that support.

Additional evidence in `build/b23-qa/`:

- `public-manifest.json`, `public-downloads.json`: public signature verified with the embedded public key; all 12 content/installer/patch URLs returned HTTP 200 with expected lengths.
- `native-patch-upgrade.json`: actual installed 2.5.1 launcher/data downloaded the public 1.4 MiB Linux patch through its update menu, reconstructed the exact signed full-data hash, and restarted to a healthy 2.6.0 title. The saved Story slot remained byte-for-byte unchanged. Screenshots: `native-patch-offered.png`, `native-patch-ready.png`, `native-restart-title.png`.
- `public-android-patch.log`: the Godot reconstruction worker applied the downloaded public 2.5.1→2.6.0 Android patch and verified its target hash.
- `verification.json`, `source-sha256.json`: selected QA checks passed; all 480 frozen game scripts/shaders/data/scenes remained unchanged through packaging and publication.
- `cleanup.json`: obsolete local b22 release, b23 staging, export and test data were removed after verification. Current `build/b23-release`, QA evidence, and hosted historical releases/patch bases remain.

Use **Settings → Game updates**, download the update, then close and reopen the game. New neighborhood stories become available after Mike's first completed pizza shift via **Pause → World Missions**. Information remains accessible via **Pause → Info Cards**, including restoration of hidden mission guidance.
