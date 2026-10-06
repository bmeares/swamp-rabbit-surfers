# Story overhaul and geometry checkpoint — 2026-10-02

The current working tree contains the new story and store in Godot and Three.js. Existing local changes were preserved.

## Story and purchases

- Main St Mike starts repeatable pizza delivery shifts to neighborhood houses for Rabbit Bucks.
- Steve Eager performs “Greenville” with the player on a downtown Fall for Greenville stage. The supplied 234.601-second MKV was converted to a 214.601-second stereo MP3 at 128 kbps, removing the final 20 seconds. Sixty singing cues require thirty successful hits; a cue cannot score twice, and cancellation stops the recording.
- Shannon Lavrine asks the player to tour Falls Park, Liberty Bridge, and Main Street with Boston/Harvard delegates. Tina Belge’s chapter plans neighborhood daycares.
- Mary McGowan introduces Bike Walk Greenville’s advocacy and app, then invites the player to ride with its moving Christmas Parade float. The float leads along the route; the player must bring it to each checkpoint. Bikes, e-bikes, and cargo bikes qualify.
- Knox White’s finale plans public river access, delivers building materials, and opens the Falls Park Conference District by the Bohemian and Bowater buildings.

The six chapters unlock their NPCs in order and retain permanent completion separately from repeatable shifts. Rewards total 5,400 Rabbit Bucks before repeat shifts and other activities. Gold map goals and journal entries guide progress.

Rabbit General Store offers 19 vehicle/accessory choices, including the new cargo bike and electric scooter. Interior design offers 17 furniture choices. Ownership, duplicate purchase protection, equipping, paint, furniture rotation, refunds, wall clearance, and overlap checks persist with saves. New rides and event scenery use small procedural meshes and existing assets.

## Geometry

Falls ground collision now uses finite, nondegenerate triangles from the visible ground mesh. Path-height queries stop at actual path footprints and follow stair treads rather than projecting an elevated path onto adjacent banks. Elevated road triangles around South Main Street now have matching collision while retaining the trail passage below.

The final Falls report completed 2577 capsule contact samples and four physical drops with no offenders. The drop support discrepancies were approximately 0.3 mm. Granite ledges and the gazebo floor are accepted only after independent visible-triangle interpolation matches their collider. Two confirmed road contacts improved from approximately 1.19 m / 0.87 m below the drawn road to 0.013 m below / 0.056 m above.

The broader city screen covered 206,684 samples, 666 road/trail cells, and 62 park polygons. Its road-grade, building-span, and residual collider screens are diagnostics, not a whole-world clean bill: underpasses, overlays, capsule support on slopes, and height-map ray traversal need per-surface interpretation. The final focused recheck still records 111 low rays, 11 high rays, and 43 missed rays outside the cleared points. These have not all been resolved as defects or false positives.

## Performance and validation

Basic/Low foliage disturbance updates run at 10/5 Hz while movement and active interaction controls retain physics cadence. Basic/Low use stronger mesh LOD. Linux uses the existing background resource-loading path. Four launch caches were regenerated and compacted from about 93.1 MB to 57.4 MB. Benchmark startup now works with deferred world construction; Deck testing requires an awake display.

| Deck profile | Average FPS | 1% low | Frames >50 ms | Frames >100 ms |
|---|---:|---:|---:|---:|
| Basic before final performance changes | 57.9 | 16.5 | 14 | 3 |
| Basic after performance changes | 59.2 | 21.7 | 8 | 1 |
| Low after performance changes | 56.4 | 22.9 | 6 | 0 |

These are 45-second, 1,093 m city-route runs at 1280×800 with Vulkan/Mobile. Basic renders at 50% scale and 30 Hz physics. They precede the last elevated-road collision patch; the final artifact’s Deck verification is pending reconnection. Phone portrait/landscape browser UI passed; physical phone performance has not been measured. Streaming and pipeline-compilation stutters remain.

Native and browser story/store/concert checks pass all six chapters, prerequisites, saved rewards, repeated deliveries, duplicate purchases, vehicle unlocks, cue deduplication, cancellation, and parade controls. Existing browser story checks passed with zero page errors on desktop and both phone orientations. Native lifestyle, content validation, vehicle physics, shop gating, cadence checks, and export-required assets pass. The prior installed build passed 26 injected controller checks with the Deck’s controller detected. Original Deck save/settings checksums were unchanged.

## Artifacts and install status

Local Linux build: `build/story-overhaul/linux/`. Archive: `build/story-overhaul/swamp-rabbit-surfers-linux-story-overhaul.tar.gz`. Evidence: `build/b15-qa/`.

Final local PCK SHA-256: `50324cf6715d1f02f739c491fc5d292909a1105e4343820249aa918ed25555e6`.

The story/parade build was installed in `/home/deck/Games/SwampRabbitSurfers`, preserving the existing Steam shortcut. The Deck became unreachable before the last elevated-road collision patch could be copied. The final package is ready; its final install and hardware verification await the Deck reconnecting. Use `./launch.sh --deck-basic` for the measured Basic profile.

## Android package — 2026-10-02

Built the current working tree into `build/story-overhaul/android/swamp_rabbit_surfers_story.apk`: signed release 2.1.0 (version code 8), arm64-v8a, Android 7.0/API 24 minimum, target API 36. Size: 289,868,699 bytes (276.4 MiB). The staging copy uses phone texture caps, compressed meshes/music, and the unchanged trimmed concert MP3. Source export presets were preserved.

All six chapters and store checks passed in the staging copy. APK signature v2/v3, 16 KB native-library ZIP alignment, CRCs, 4,492 generated assets, 347 texture aliases, and scene dependency closure (4,021 roots / 4,346 resources) passed. Packaged story/lifestyle/bootstrap JSON matches current source byte-for-byte; the final raised-road fix, concert audio, and Android terrain library are present. Manifest was verified with SDK `aapt2`; the older `aapt` badging reader cannot interpret the Godot-generated string feature attributes. No Android hardware is connected, so no on-device framerate claim is made.

APK SHA-256: `6aa3cc1b622269ae6371752936afd01c0a4ad616da021a66737e45203d881c76`.

## Display-name correction and next-agent handoff

The user corrected Tina Belge. The NPC display name is now fixed in source and regenerated web story/life JSON; internal `tima_belge` and `q_tima_daycare` IDs remain stable for saves. Bike Walk Greenville was already correct. Content validation and 84/84 web story checks pass after the correction. Existing Linux/Android packages and the installed Deck build predate this display-text edit and need rebuilding/updating. The Deck is away from the LAN; no further connection attempts are planned until it returns.

See [the current handoff](HANDOFF-story-performance-geometry.md) for artifact boundaries, geometry residuals, performance evidence, prioritized gameplay improvements, and verification/rebuild instructions.
