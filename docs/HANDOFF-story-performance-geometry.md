# Handoff: story, performance, gameplay, and geometry

Latest release: [2.11.0 Deck performance, progression, lore, 14 Perry Ave](CHECKPOINT-b32-release.md), published 2026-10-04, after [2.10.1 Steam Deck map](CHECKPOINT-b31-deck-map.md).

Earlier: [2.10.0 in-world games (hop, trick jam, build) and evening-only food trucks](CHECKPOINT-b30-world-games.md), published 2026-10-03.

Previous: [2.9.0 neighborhood missions, batting, terrain and UI polish](CHECKPOINT-b28-city-worth-showing-up-for.md), published 2026-10-03. See its public patch verification and the [b28 geometry coverage](B28-POLISH-GEOMETRY.md).

Previous: [2.8.0 Greenville adventures, branching conversations and themed gear](CHECKPOINT-b27-greenville-adventures.md), following [2.7.2 Visit Reedy Rides shortcut](CHECKPOINT-b26-store-shortcut.md), following [2.7.1 easier concert with A/B/X/Y color labels](CHECKPOINT-b25-easier-concert.md), following [2.7.0 mission clarity, resumable activities, save deletion and camera repair](CHECKPOINT-b24-mission-clarity.md), following [2.6.0 World Missions, swimming and retrievable info cards](CHECKPOINT-b23-world-missions.md), following [2.5.1 patches, rhythm variety, mobile guidance and downtown repairs](CHECKPOINT-b22-patches-rhythm.md), following [2.5.0 parade and story polish](CHECKPOINT-b21-parade-wayfinding.md) and [2.4.0 Reedy Rides and small launchers](CHECKPOINT-b20-reedy-rhythm-launcher.md). The [2.3.1 story-polish checkpoint](CHECKPOINT-b19-story-polish.md) includes the independent Astra adversarial review. The [2.3.0 updater checkpoint](CHECKPOINT-b18-updates.md) documents the data-pool/nginx publisher and native compatibility boundary.

Follow-up: [the DJI/photo geometry review](REVIEW-downtown-geometry-20261002.md) identifies and fixes the misplaced Eugenia bridge, duplicate survey/LOD geometry, Wyche placement, and overlapping path/water surfaces. Read its validation and package boundaries before relying on the older geometry summaries below.

Updated 2026-10-02. See [the 2.2.0 gameplay/slots checkpoint](CHECKPOINT-b16-gameplay.md) for the subsequent implementation and replacement packages. Read alongside [the implementation checkpoint](CHECKPOINT-story-overhaul.md). This document records current work and proposed next steps; proposed improvements are not implemented or automatically authorized deployments.

## Start here

Repository: `/home/bmeares/projects/swamp-rabbit-surfers`. Godot 4.7.2 native project lives in `game/`; Three.js/Vite project lives in `web3/`. There is substantial pre-existing, uncommitted work. Inspect `git status` and preserve it. Do not reset, clean, broadly stage, or attribute the whole working tree to this story update. No commit was requested in this session.

Older `HANDOFF.md` and mailbox documents describe earlier coordination and acceptance work. They are useful historical context, but their build numbers and hardware availability are not current evidence. The b19 follow-up includes the explicitly requested Astra adversarial review; see its checkpoint for scope.

The user says the Steam Deck is now away from the LAN. Do not keep retrying `192.168.0.77`; wait for the user to say it is reachable. Do not copy credentials into documentation.

## Name correction and build boundaries

The user corrected **Tina Belge**, not Tima, and **Bike Walk Greenville**, not Wall.

Bike Walk Greenville was already correct in NPC dialogue, generated content, and the parade banner. Tina's display name was corrected in `data/npc/npcs.json`, `game/data/content/npcs.json`, and regenerated `web3/public/story/story.json` / `web3/public/life/life.json`. Content validation and 84/84 web story checks passed; evidence is `build/b15-qa/names-content.log` and `names-web-story.log`.

Keep internal IDs **`tima_belge`** and **`q_tima_daycare`** stable. They are save keys, quest dependencies, and dialogue links. Their spelling is internal; renaming them would require explicit native and browser save migrations. Display text should say Tina.

**Existing Linux archives, Android APK, and installed Deck build predate this display-name correction.** Source and generated web data are corrected; packaged builds need rebuilding. Do not claim that downloading the existing APK now includes the correction.

| Artifact | Current boundary |
|---|---|
| `build/story-overhaul/linux/` and Linux archive | All story/parade changes and last elevated-road fix; old Tina display spelling |
| `build/story-overhaul/android/swamp_rabbit_surfers_story.apk` | Same features/final road fix; signed 2.1.0 (8), arm64, Android 7.0+; old Tina display spelling |
| Deck `/home/deck/Games/SwampRabbitSurfers` | Story/parade installed; last elevated-road patch and name correction not installed |
| `build/b6-web-three/` | Previous built web distribution; rebuild/copy corrected generated JSON before publishing |

The existing Steam library shortcut was preserved, pointing to the same install folder. The library listing itself was not edited. Keep the existing shortcut when updating files.

Hashes identifying the artifacts before the name correction:

- Local Linux PCK: `50324cf6715d1f02f739c491fc5d292909a1105e4343820249aa918ed25555e6`.
- Android APK: `6aa3cc1b622269ae6371752936afd01c0a4ad616da021a66737e45203d881c76`.
- Installed Deck story/parade PCK: `3472f7925f1d163b77851f0db61c68b7dbc3d28ef386bb0f5b1eebe5e0c80759`.
- Earlier Deck performance/controller evidence belongs to PCK `c6ac1d7bbf84509207c900ff87bf89f840c6cbe7a7aa186db572aeb7158cb88a`; do not relabel it as verification of the final artifact.

## Implemented gameplay

Six sequential chapters: Main St Mike's repeatable pizza deliveries; Steve Eager's Fall for Greenville concert; Shannon Lavrine's Boston/Harvard visitor tour; Tina Belge's daycare planning; Mary McGowan's Bike Walk Greenville advocacy/app dialogue and moving Christmas Parade float; Knox White's conference-district finale by the Bohemian/Bowater buildings.

Permanent `story_completed` is separate from repeatable `done`, keeping later NPCs unlocked during another pizza shift. Rewards total 5,400 Rabbit Bucks. Native map/journal goals guide progress. Story NPCs have static, all-day anchors and prerequisite gates. Three delivery houses, two daycare sites, tour stops, stage, parade checkpoints, and conference anchors are in `game/data/content/story_places.json`.

Store: 19 vehicle/accessory choices, including cargo bike and scooter. Home design: 17 furniture choices, rotation, refunds, room boundary/overlap checks, and persisted ownership. Purchases cannot charge twice for an owned vehicle. Native indoor vehicle purchases preserve walking indoors and update the allowed modes restored on exit.

Concert asset: `game/assets/v3/audio/greenville.mp3` and `web3/public/audio/greenville.mp3`. User source was `~/Downloads/greenville.mkv`, 234.601 seconds; the final 20 seconds were removed, leaving 214.601 seconds, 128 kbps stereo, roughly 3.4 MB. Preserve the trim. The concert has 60 cues spaced 3.5 seconds apart, requires 30 hits, deduplicates hits, and stops audio on cancellation. Attribution provenance is in `docs/ATTRIBUTION.md`.

Mary's float moves along Main Street at 5 m/s and leads the player's projected route position by 8 m. Bike, e-bike, and cargo bike qualify; checkpoints require proximity to the float. It is hidden after the quest. These systems use small procedural meshes and existing assets.

Main implementation files: `game/content/{content,lifestyle}.gd`, `game/player/player.gd`, `game/data/lifestyle.json`, source `data/{npc,activities}/`, mirrored `game/data/content/`, and `web3/src/{story,lifestyle,modes,shops}/`. Regenerate both web story and life data after NPC changes.

## Priority 1: performance and physical phone validation

Existing fixes: stronger Basic/Low mesh LOD, foliage disturbance at 10/5 Hz, background resource loading enabled on Linux, and deferred-start benchmark fixes. Active movement/input retains physics cadence. Four launch caches were regenerated/compacted from about 93.1 MB to 57.4 MB.

Deck evidence at 1280×800, Vulkan/Mobile, 45-second 1,093 m city route:

| Profile | Average FPS | 1% low | Frames >50 ms | >100 ms |
|---|---:|---:|---:|---:|
| Basic before performance changes | 57.9 | 16.5 | 14 | 3 |
| Basic after | 59.2 | 21.7 | 8 | 1 |
| Low after | 56.4 | 22.9 | 6 | 0 |

Basic uses 50% render scale and 30 Hz physics. The maximum frame was still 127.89 ms. Draw-call/primitive maxima were Basic 815 / 1,269,424 versus Low 868 / 1,555,814. Low being slower and drawing more is a lead to investigate, not proof of one cause. Logs: `deck-basic-final.json`, `deck-low-final.json`, and baseline `deck-basic.json` under `build/b15-qa/`.

Next work:

1. Capture matching CPU/GPU timings and scene counts on Basic/Low along the same route, with identical weather, camera, cold/warm cache, and no other game process. Identify tile streaming, shader compilation, detailed trees, transparent materials, shadows, crowd/traffic, and hero meshes contributing to long frames.
2. Reduce measured draw/triangle contributors through instancing, shared materials, sensible distance culling, and simpler phone meshes. Preserve nearby landmarks and avoid visible pop-in. Prefer fixing spikes to merely lowering resolution further.
3. Measure cold launch and Continue separately with `tools/profile_v3_launch.gd`. Prebuilt cache changes require `tools/bake_launch_cache.py` after builder/terrain/data changes; validate the bootstrap manifest matches current inputs before export.
4. Install the APK on an actual Android phone when available. Measure Main Street, Falls Park, Unity Park, concert, float, and furnished house for sustained FPS, frame spikes, memory, and touch responsiveness. Browser phone-sized UI tests are not physical Android performance evidence.
5. Trim the asset inventory based on actual runtime references. APK is 276.4 MiB and the Linux archive about 340 MB; the game is still sizable. Preserve required assets and concert audio. Avoid aggressively removing assets just to reduce the archive number.

Deck display **DPMS must be on** during measurement; an off display previously produced misleading ~1 FPS and driver waits. Wake it with the active session's `kscreen-doctor --dpms on`; discover current display/XAUTHORITY values rather than hardcoding an expired one. Use transient idle inhibition during tests, leaving user power preferences intact. Launch tests through user `systemd-run` so SSH exit does not terminate the graphical session.

## Priority 2: finish geometry interpretation and fixes

Implemented: Falls ground collision uses finite, nondegenerate visible mesh triangles with backface collision. Path support stops at actual quad footprints and follows stair treads. Granite rock/gazebo contacts are accepted only after independent visible-triangle support checks. `game/world/raised_roads.gd` adds collision to elevated carriageway triangles around South Main Street while preserving the trail passage beneath.

Final Falls report `jank-falls-final-roads.json`: complete, 2,577 capsule contact samples, four physical drops, zero offenders. Two confirmed road contacts improved from ~1.19 / 0.87 m below the drawn asphalt to 0.013 m below / 0.056 m above. Evidence: `city-contacts-initial.json`, `city-contacts-after.json`, `city-contacts-final.log`.

**Whole-map geometry is not certified clean.** The city screen visited 206,684 samples, 666 road/trail cells, and 62 park polygons. Final focused recheck `jank-retest-roads.json` has 815 cleared, 25 cleared below overlays, **111 low rays, 11 high rays, and 43 missed rays**. These remaining records are diagnostics requiring classification; do not count all as real holes or dismiss all as false positives. Road grades/building spans also need actual visual interpretation.

For each residual cluster, stream the exact terrain region and GLB/tile, settle dynamic collision, identify which rendered surface the player should stand on, then perform capsule drops and walking/riding traversals. Overpasses have multiple valid heights. A vertical ray miss alone is insufficient: Terrain3D edge traversal previously produced false positives. Slopes, rock shelves, gazebo floors, riverbanks, and underpasses require correct support targets.

Prioritize mission routes and high-traffic areas: pizza house entrances, stage, Falls tour stops, Main Street parade, daycare sites, and the Bohemian/Bowater finale. Record coordinates, visible support, collider owner, before/after gaps, and screenshots for each genuine defect. Do not replace precise contacts with broad invisible platforms.

Tools: `tools/check_jank.gd`, `tools/retest_jank.gd`, `tools/check_city_contacts.gd`. The last has hardcoded QA input/output paths and selects spatially separated severe contacts; parameterize it before treating it as a reusable whole-city test. The original city report has `complete=false` because of an earlier scope-completion bug despite completed road/park sweeps; `--allow-scoped-source` checks those coverage fields and stable fingerprints. Do not broaden that exception to arbitrary incomplete reports. Audit exit success and report completeness do not imply zero offenders.

## Priority 3: improve mission play and progression

These are proposed design improvements, not claims about current features:

- Pizza: varied destinations/shifts, a clear carry/delivery indicator, optional time/condition bonuses, and route choice. Keep a relaxed, repeatable way to earn money.
- Tour: delegates visibly accompany the player, react at landmarks, and recover if separated. Add optional local-history interactions and better arrival feedback.
- Daycares/conference finale: turn choice panels and deliveries into visible staged construction, staffing/community tasks, and usable completed destinations. Ensure the finale feels like a culmination rather than another short menu.
- Concert: judge cues against actual audio playback position and quantify latency/drift on phones and Deck; add readable timing feedback, controller/touch practice, and a fair retry path. Preserve cancellation and cue deduplication.
- Parade: verify hills/turns, float/player separation, resuming after saving, and traffic interactions. Consider route-ground conformance and clearer checkpoint feedback.
- Shopping/home: compare reward income to prices, make vehicle previews and owned/equipped states clear, improve furniture placement controls on touch/gamepad, and exercise save/load while indoors.
- Save compatibility: cover old saves, mid-delivery/concert/parade reloads, repeatable quests after finale, and transactions with insufficient funds. Consider explicit schema migrations before changing IDs or stored structures.

## Validation and rebuild recipes

Run from repository root. Use a fresh `XDG_DATA_HOME` for native diagnostic tests; never let QA overwrite a user's save. Browser story tests use a fresh Playwright context.

```bash
python3 tools/check_content.py
python3 web3/tools/story_data.py
python3 web3/tools/life_data.py
node web3/tools/check_story.mjs
XDG_DATA_HOME="$(mktemp -d /tmp/srs-story-qa.XXXXXX)" godot --headless --path game --script res://../tools/check_story_overhaul.gd
XDG_DATA_HOME="$(mktemp -d /tmp/srs-falls-qa.XXXXXX)" godot --headless --path game --script res://../tools/check_jank.gd -- --falls-only --report="$PWD/build/b15-qa/jank-falls-next.json"
```

Also run relevant existing lifestyle/cadence/vehicle/shop checks when changing those systems. Rebuild web code with `npm --prefix web3 run build:code`; preview port 4183 before `python3 tools/check_story_overhaul_browser.py`. Desktop/portrait/landscape browser evidence is in `build/b15-qa/web-story-browser2.log`; native/browser overhaul evidence is `story-parade-shipping.log` / `web-parade-shipping.log`. Read results, not only exit codes: some assertion failures leave diagnostic runs alive.

For Android, use a **fresh** staging copy of current `game/` with `assets-src/shrink/android_variant.py`, import, export Android, then `assets-src/shrink/repack_apk.py` for compression/signing. Do not rely blindly on `refresh_b7_android_stage.py`: its selective copy can miss new story JSON/audio. Existing stage `/tmp/srs-story-android-stage` predates the name correction. The previous build overrides only the staged Android version to 2.1.0 (8), leaving source presets unchanged. Use a newer version code for the next update. Signing credentials must remain in child-process environment, never logs/docs/source. JAVA_HOME here is `/usr/lib/jvm/java-25-openjdk`.

Package checks: `check_b9_assets.py`, `check_pack_required.py`, `check_pack_load.py --android`, `apksigner verify`, and `zipalign -c -P 16 4`. Use SDK 36 `aapt2 dump badging` for manifest inspection; legacy `aapt` rejects Godot's string-valued optional Vulkan attributes. Android dependency checks do not execute GPU assets on a phone. Evidence is `build/b15-qa/android/`; previous package passed 4,492 generated assets, 347 aliases, 4,021 scene roots / 4,346 dependency resources, signature v2/v3, ZIP alignment, and CRC checks.

When Deck access returns, back up/checksum the real save/settings, install the exact final build into the existing folder, verify SHA256SUMS, then benchmark and run controller checks against that same PCK hash. Controller tests must use isolated userdata; the prior 26 passes use injected input with the physical Deck controller detected, not a complete human playthrough. Keep the user's settings intact. Regenerate archive/checksums only after export completes, and document exactly which hash was tested and installed.

Next concrete deliverable: corrected-name packages, a classified city geometry report with verified defects fixed, reduced frame spikes measured on real hardware, and at least one full story playthrough using touch or the Deck controller.
