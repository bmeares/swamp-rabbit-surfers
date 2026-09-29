# Chunked test build — 2026-09-28

**Superseded on 2026-09-28:** This compact corridor was a performance experiment. The playable entry scene and Linux/Android export presets now target the detailed Greenville world (`main.tscn`) again. The figures below describe the earlier compact test artifacts, not the restored builds.

The current Godot entry is `compact_main.tscn`. Persistent ground and lighting support flight across a connected Falls Park, Swamp Rabbit Trail, downtown, Riverside Park and neighborhood corridor. Thirty 128 m detail cells are authored as baked scenes under `game/world/compact_chunks/`. The title loads their small resource set one scene per frame; play keeps a two-cell visible detail radius, prepares collision within three cells and activates at most two scenes per frame. `tools/author_compact_corridor.gd` updates the authored corridor offline.

The title and pause screens use the prior Greenville typography, palette and static image. Walk, bike, ebike and jetpack are immediately available. Space alone lifts the jetpack; W+Space adds forward thrust and blends the rider toward chest-down flight. Bikes and ebikes step over low curbs. A four-checkpoint time trial retains a local best. Master volume, Low/High quality and touch look sensitivity persist. Linux hides touch controls unless launched with `--touch`; Android shows them.

| Artifact | Build | Size |
| --- | --- | ---: |
| `build/linux/swamp_rabbit_surfers_linux.zip` | Linux release executable and required `.pck` | 33,274,514 bytes |
| `build/android/swamp_rabbit_surfers_chunked_test.apk` | Android arm64 debug-signed test APK | 34,622,905 bytes |

Godot 4.7.2 editor scan and `git diff --check` passed. The packaged Linux archive was extracted to a temporary directory; its `-- --compact-smoke` Play path passed. The chunk traversal check passed bike curb crossing, ebike road-seam passage and reversal, and jetpack-height preload/reversal (`COMPACT_CHUNKS_PASS`). A separate curb check passed a 0.15 m rise for bike and ebike while blocking a 0.9 m wall. A jetpack input check found zero forward push and pitch from Space alone, then forward push and a chest-down pitch from W+Space. Android export, signing and APK verification completed.

No Android device was connected. Rendering quality, visible wheel contact, frame-time percentiles, cold/warm startup, RAM/VRAM and sustained mobile play remain unmeasured on this revision. The corridor uses clean primitive scenery and baked placements; it still needs curated landmark art and a larger reference-based Greenville map before the full `NEXT_BUILD.md` art and coverage goals are met.
