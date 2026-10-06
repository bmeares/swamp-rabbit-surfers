# b9: Godot travel, landmarks and loading

September 30, 2026. Godot 2.0.3, Android version code 4. Three.js remains paused. The native b9 packages contain a missing Spinks atlas dependency and are superseded by [b10](CHECKPOINT-b10-package-dependencies.md); b8 remains the published web release. This session permits writes only to the workspace and /tmp, so publication under /var/www cannot be completed here.

## Changes

- Free Play map/landmark fast travel accepts an active minigame and ends it after validating the destination. Trial, delivery, ride, glide and journal-minigame runtime state is cleared while saved progress is retained. Scored play retains its travel restriction. A full-screen fade covers destination terrain and nearby scenery loading; the camera relocates with the player and controls return after terrain/colliders are ready.
- Main Street signal street-name labels have two separate outward-facing surfaces; the reverse face no longer mirrors the text.
- Nature wind/leaf loops use quieter, filtered CC0 forest recordings instead of the scratchy loops. The manifest and attribution identify the source. Optional audio warms through bounded threaded requests rather than loading the entire library synchronously. No on-device listening test is claimed.
- Grand Bohemian has correctly joined hip roof slopes, wings aligned to the supported walls, and continuous stone chimneys. Falls Tower keeps its transverse width and rear plane across all three tiers, with setbacks toward the falls, curtain-wall floor lines and terrace parapets. These are authored approximations, not surveyed architectural reproductions. References: [Cooper Carry lodge photographs](https://www.coopercarry.com/projects/grand-bohemian-lodge/), [Kawneer Falls Tower photographs](https://www.kawneer.com/projects/office/falls-tower/).
- Native Falls planting checks the trail/sidewalk and authored building footprints. Garden marker trees now receive the same clearance and ground-height checks instead of trusting marker elevation. The McHan gazebo has wood grain, shingle roof lines, rails and balusters, with an open front.
- Spinks bridge bank-side rails and visual bracing leave the trail junction open. A collider probe reproduced the blocked sample before the change; all 148 path samples subsequently passed.
- A precomputed seamless cloud texture replaces runtime noise generation. Lighting/sky changes publish at four updates per second on Basic/Low/High and ten on Ultra; explicit clock changes still apply immediately. Falls, Unity/Auro and McHan title/loading imagery was regenerated from native placements with a cloud panorama. Unity has additional path-safe planting. Rendering filters use building footprints and visible terrain/path raycasts; the Falls menu view limits planting to its visible river-bank lawns to avoid distant obscured roots that look suspended above buildings. The unchanged McHan ground export from b7 was reused beneath the current two-story house models.

## Size and performance

The final signed b9 APK is **286,217,955 bytes** versus b8 **362,847,680 bytes**: **76,629,725 bytes (21.1%) smaller**. Android signature verification, all three native artifact checksum checks, archive checks, critical asset inventories and current menu-texture hashes passed. Web gzip and Brotli files match all four uncompressed runtime files.

b8 Android was 362,847,680 bytes, approximately 2.4 MB smaller than b7. Interior scene entries total about 298,443 compressed bytes, so interiors do not explain a 100 MB increase. The four native startup caches previously occupied 93,240,730 bytes. b9 stores repeated dictionaries once in compressed shared chunks, leaving 57,571,293 bytes: 35,669,437 bytes saved, with deep equality verified for all four reconstructed quality presets. Web excludes these native caches. Exports also exclude old title/loading pictures and the offline-only cloud panorama.

To enter 4 McHan: approach its door, press F or mobile Use, then choose Tour this house. Other authored door entries work similarly. Interiors are simple tour rooms, built on demand; they are not complete surveyed multi-floor houses.

A fresh-user, packaged-cache Basic headless run reached title at 2.525 seconds and world-ready at 11.014 seconds. Cache replay used 379 ms on the main thread, with read/unpack off-thread. These are workstation/Dummy-renderer timings, not phone or laptop GPU frame rates; no comparative startup-speed claim follows from this single run. Some main-thread startup work remains in terrain, landmark instantiation and nearby furniture. One cold headless cache bake crashed in the engine; the subsequent imported-cache bake completed all four presets. Headless shutdown resource/RID leak warnings and terrain-query finite-vector warnings remain unresolved.

This is not the final performance ceiling. Further useful work requires device evidence: trace GPU versus CPU frame time, batch nearby decorative scene creation over frames, reduce expensive foliage overdraw/shadows, and tighten mesh/material/draw-call budgets using that trace. The largest remaining Android entries include the 18.6 MB terrain height texture, 9.2 MB terrain control regions and 7.7 MB aerial data. Cropping or reducing their resolution could reduce the footprint further but needs terrain/collision and image-quality checks. Existing distant impostors and species/age tree LODs remain; b9 does not claim a new GPU benchmark or a proven mobile FPS improvement.

## Validation and limits

Evidence is in build/b9-qa. Route probes, Free Play/scored travel behavior and distant travel fade/stream completion, sign face orientation, 950 Falls tree placement checks, native landmark/house/garden checks, audio checks, environment/settings checks and four quality-cache equality checks passed. Headless checks cannot validate shader appearance or interactive GPU behavior.

Chromium could not launch under this session's sandbox (Linux shutdown syscall denied), so the b9 browser gameplay check did not run. The user reconnected the phone, but this session cannot see /dev/bus/usb and ADB fails to open its server socket (Operation not permitted). No APK installation or device profiling occurred. Run bash tools/test_b9_phone.sh on the host to install without clearing saves and collect targeted app logs, memory, a game screenshot and restart/settings observations. Android UI gfxinfo is not a Vulkan gameplay FPS measurement. macOS has no hardware execution/notarization here. Visual review still finds irregular Falls terrain/path seams in the offline scene: the broad geometry cleanup is not complete, even though native tree clearance and the specific Spinks obstruction pass.

## Deliverables

- Android: build/b9-release/android/swamp_rabbit_surfers_b9.apk
- Linux: build/b9-release/linux/swamp_rabbit_surfers_b9-linux-x86_64.tar.gz
- macOS: build/b9-release/macos/swamp_rabbit_surfers.zip
- Godot web: build/b9-web-godot (publication pending; b8 remains at https://bmeares.com/greenville/)
- Checksums: build/b9-release/SHA256SUMS

Keep the Linux executable, PCK and Terrain3D shared library together.

## Standing build cleanup rule

After successful package inventory/signature/archive checks, run python3 tools/prune_old_builds.py (also called by tools/build_b9_release.py). Retain the newest two local release/web generations for rollback, delete older versioned build directories, and preserve source assets and QA evidence. Never prune before the next release passes checks. This implements the user's instruction to delete old builds going forward.

Local cleanup removed b7-release and b7-web-godot after b9 passed the package checks. b8 and b9 are retained.
