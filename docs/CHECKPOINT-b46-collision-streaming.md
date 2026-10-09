# b46 — terrain-hole collision and streaming stalls

This source update fixes the reproduced terrain collision warnings and splits measured streaming work without reducing city detail. GPT-6.1 Sol subagents implemented the collision and streaming changes; root reviewed geometry, lifecycle and resource ownership, requested refinements, and performed native Mac integration checks. Published binaries remain version 2.21.0.

## Collision correction

The b45 Mac city route produced 60 normalization warnings on Low and 111 on Ultra (30 versus 60 Hz physics). A native probe located the Low warnings on two ticks after the rider left the planted-bank collider near (-19, 46). The rider needs ordinary ground there, but the native heightmap also contains a NaN hole vertex near (-20, 52). GodotPhysics evaluates a neighbouring invalid face during the swept query even though player position and velocity remain finite.

The player now substitutes a bounded patch of the native heightmap's finite triangles when approaching a hole without authored ground support. It preserves the native diagonal, winding, transforms and genuine holes. Spatial movement, map edits, native body replacement and delayed native height updates invalidate the patch. Authored support queries exclude the patch itself. Teardown disconnects map signals and removes temporary collision geometry.

`tools/check_hole_collision_patch.gd` passes 20 checks locally and on native Mac. Coverage includes actual ray heights and normals on nonplanar native heightmaps, transformed tiles, grounded edge movement, airborne landing, open holes, support classification, cache reuse and invalidation, and teardown. Its deliberately unsafe `--baseline` fixture reproduces 1,556 normalization warnings in eight physics ticks; the corrected fixture has none. `tools/probe_city_collision.gd` provides the full-world diagnostic.

## Streaming correction

Street-height requests now run in approximately 1 ms main-thread items while preserving every coordinate, its order and synchronous behavior. Filtered downtown far tiles activate one building per frame, retaining the old representation until replacement is complete. Nearby building jobs take priority, and pending jobs retain their own scene resources. Cancellation, rapid direction changes and synchronous completion preserve geometry and collision behavior.

`tools/check_stream_work.gd` passes 34 checks locally and on native Mac. Tests compare nonempty conform geometry byte for byte, exercise reruns and cancellation, compare synchronous and asynchronous building geometry and bounds, and check resource retention and near-collider priority. Controlled height requests completed in 26 batches with a maximum item of approximately 1.17 ms. Earlier profiling measured individual height items of 23.1 ms on Mac and 36 ms on Deck, and downtown activation spans of 9.7 ms during the Mac route and 40.6 ms during warmup.

## Cache preservation

A full four-quality cache bake completed successfully, but inspection found unrelated procedural scenery changes: some existing generation consumes global randomness before the scatter seed is set. That rebuilt layout and its benchmark sample were discarded from the final comparison.

The source changes affect runtime scheduling after the cached construction span; cached generation functions and state schema are unchanged. An audited carry-forward retained all 1,112 original cache parts and eight header/sidecar payloads byte for byte under the new source signatures. All 42 manifest input hashes match the final tree; only the world-builder source digest changed. Tracked headers are content-identical renames. Evidence and the guarded carry-forward script are under `build/b46-qa/cache-preservation.*` and `build/b46-qa/preserve_runtime_cache.py`. This is specific to the reviewed runtime-only diff, not permission to reuse stale caches after geometry changes.

## Native Mac comparison

Apple M1, 8 GB, Godot 4.7.2, native Metal Mobile, Ultra, 1920×1080 actual window, render scale 1.0, 60 Hz physics and 60 FPS cap. Both runs used separate fresh user data, matching original scenery, a 45-second city route and eight-second warmup. The launch resolution argument was overridden by game settings; the recorded window size is authoritative.

| Measurement | Baseline | Final |
| --- | ---: | ---: |
| Average FPS | 55.5 | 55.6 |
| p95 frame time | 23.72 ms | 23.46 ms |
| p99 frame time | 28.27 ms | 27.43 ms |
| 1% low FPS | 31.4 | 33.8 |
| Frames ≥33 ms | 8 | 2 |
| Frames ≥50 ms | 0 | 0 |
| Normalization warnings | 111 | 0 |
| Load time | 17.279 s | 17.526 s |

Evidence: `build/b46-qa/hardware/mac/controlled-baseline.{log,json}` and `controlled-final.{log,json}`. Average FPS is essentially unchanged; one paired route does not establish a repeatable performance gain. The final route completed without script errors. Both focused native suites also completed without errors or warnings. The full-world diagnostic still encounters an existing deprecated interpolation API warning; headless shutdown can report existing RID leaks.

Steam Deck was unreachable; the user directed continued Mac testing. Real Mac save/settings SHA-256 hashes are identical before and after. All native test processes exited and the Mac hardware lock was released. No installed game or real save was replaced.

## Full integration gate

`tools/smoke/run_smoke.sh` passed all 19 modules in 267 seconds on the final preserved-cache tree, including cottage, story, streaming and save/reload. Logs: `build/smoke/20261009-094327/`. The two focused suites add 54 passing native Mac checks. `git diff --check` also passed.

## Remaining priorities

Further profiling should address polygon and ribbon generation, which still produce individual main-thread spans around 14–21 ms. Procedural generation should eventually use explicit local random generators so cache rebuilds are deterministic. Steam Deck validation remains outstanding. Neither issue was folded into this bounded update.
