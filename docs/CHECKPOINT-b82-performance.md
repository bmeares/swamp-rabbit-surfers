# b82 — Party Mode performance (2.51.0)

Verified November 7, 2026. Version **2.51.0**, build **b82**; native updater **ABI 4** is unchanged. Production source was frozen before the completed exports. The signed native update and browser build are published at https://swamprabbitsurfers.com/. Evidence is under `build/b82-qa/`.

Party Mode loads faster and spends less CPU time on unchanged HUD state, sports poses, audio history and shared-camera calculations. Greenville geometry, graphics quality choices, competitive rules and existing saves are preserved. `world_builder.gd` and `terrain.gd` were not changed for this performance release.

## Steam Deck comparison

The controlled comparison used the same **Steam Deck LCD (Jupiter), on AC**, at **Ultra, Native 1280 × 800, Forward+**, with **six participants: one human and five CPUs**. Both builds ran through the same external SceneTree probe and the same official **Godot 4.8 beta 1** editor/runtime binary. The graphics settings and authored geometry were held constant. The measured candidate used the final b82 optimization code before the release version was advanced from 2.50.0 to 2.51.0.

Baseline and candidate each received fresh, isolated game userdata and Mesa cache directories. Global OS and Steam caches were not flushed. “Cold” here means those isolated per-run caches, not a globally cold machine. The steady cases below cover approximately 20 seconds each after the first gameplay sample; these are controlled samples, not a guarantee for every match or device.

| Measurement | b81 baseline | b82 candidate |
| --- | ---: | ---: |
| Initial Party load | 147,172 ms | 84,620 ms |
| Soccer steady FPS | 30.85 | 34.73 |
| Soccer steady p95 frame time | 37.81 ms | 34.21 ms |
| Launch Off steady FPS | 29.37 | 42.06 |
| Launch Off steady p95 frame time | 54.14 ms | 33.30 ms |
| Launch Off steady frames exceeding 50 ms | 69 | 3 |

Initial loading fell by **62,552 ms (42.5%)**. A seeded repeat of the b82 candidate loaded in **31,714 ms**. There is no corresponding warm b81 run, so the seeded repeat is not a warm-cache before/after comparison.

Cold shader compilation still accounts for substantial loading and first-play stalls. These results do **not** establish a 60 FPS target or promise. They also do not establish Android, Windows, macOS or browser performance.

The raw probe reports and stdout are retained in [`deck-baseline`](../build/b82-qa/deck-baseline/), [`deck-candidate`](../build/b82-qa/deck-candidate/) and [`deck-candidate-warm`](../build/b82-qa/deck-candidate-warm/). They include first-play samples, steady samples, frame-time percentiles, frame counts and subsystem timing, so the steady improvements can be distinguished from initial shader work.

## Changes behind the results

- **Correct launch-cache lookup.** The shipped four quality-specific global cache headers were named for **2.47.0**, while b81 requested **2.50.0** names. Their 51 unique geometry dependency hashes still matched, but the version mismatch prevented the shipped global cache from being found. The four `.bin`/`.lm` pairs were renamed to the exact active-version signatures; all **1,122 shared `.bsc` payloads** and all eight header payloads remained byte-identical. Release exports now run a guarded refresh tool. It preserves all 52 ordered signature entries, including the repeated dependency, and rejects stale source hashes, incorrect prior versions, incomplete pairs or altered recorded headers. A real geometry change still requires a real bake. Evidence: [`cache/README.md`](../build/b82-qa/cache/README.md).
- **Prepare the actual first Party scene.** The selected season and first-round hour now reach the isolated Party save before world construction and warmup. Covered Party streaming receives the existing 24 ms loading allowance from the start of the responsive build. Party skips map warm/layout work and the Story-only TD Stage warmup construction. Story keeps its existing map and stage preparation. Stage completion logs record elapsed and total wall time. The round is created after loading returns, so its countdown and scoring clock do not run under the loading cover. Evidence: [`party-loading.log`](../build/b82-qa/party-loading.log).
- **Reuse unchanged HUD work.** Themes, layout and hints retain their existing resources when visible state has not changed. Invalidation still follows clocks, goals, pause, device changes, actual input bindings, viewport size, density and launch timing. Touch and split-screen behavior remain covered. Evidence: [`party-hud/README.md`](../build/b82-qa/party-hud/README.md).
- **Sample sports poses once per changed state.** Bat and kick helpers avoid replaying, seeking and forcing skeletons repeatedly for the same animation sample. Clip reuse includes the complete rig signature. The displayed bat, toe contact, physical swing timing and animation curves are retained; normal animator behavior is restored afterward. Evidence: [`poses/README.md`](../build/b82-qa/poses/README.md).
- **Keep only observed audio history.** Audio cue comparison retains the counters and participant fields it actually observes instead of copying immutable routes and the whole Party snapshot every frame. Pause, late snapshots, joins, departures and once-only sounds retain their prior behavior. Evidence: [`party-audio/README.md`](../build/b82-qa/party-audio/README.md).
- **Share camera calculations within a call.** The arena camera reads local participants, team phases and bag targets once, reuses perspective calculations and deduplicates identical occlusion endpoints. Weighted fit points and framing policy are preserved, and live geometry/phase changes remain observable. Evidence: [`camera/README.md`](../build/b82-qa/camera/README.md).

The subsystem microbenchmarks in those evidence folders are local CPU measurements. They explain the implementation work; the hardware results in the table above are the Steam Deck measurements.

## Verification and limits

Focused startup, cache-refresh, HUD/input, audio, sports-pose and arena-camera checks pass, together with the existing Soccer, Launch Off and Party flow regressions. Startup checks exercise the real `launch_party()`/`begin()` ordering with city construction mocked: the selected atmosphere remains fixed under the loading cover, the event stays absent during preparation, a fresh countdown begins afterward, and prior Story/economy state restores exactly. Cache checks verify every source hash, rejection paths, unchanged payload bytes, four remaining header pairs, idempotence and rollback after an injected rename failure. The renamed caches also reconstruct through the real Godot reader.

The complete final smoke suite passes **21 modules**, including boot, save write/reload, Story, streaming and geometry. Its retained result is [`smoke-final.log`](../build/b82-qa/smoke-final.log). Release exports and package checks completed; their logs are in the same QA directory. The native Deck comparison verifies Linux behavior on the measured hardware, while package validation on other platforms should not be read as equivalent hardware testing.

The original cache audit emitted two Unicode parsing diagnostics in its ordinary autoload environment. Their exact text is preserved in the cache evidence. They did not reproduce when parsing all shared parts individually, reconstructing each header directly, or running the same full reconstruction check with unrelated autoload processing disabled. No semantic payload failure was observed, and no geometry payload was regenerated to hide the diagnostics.

The [b81 checkpoint](CHECKPOINT-b81-party.md) remains the record of the Greenville Cup gameplay makeover. This release addresses performance while retaining that competition and its verified gameplay behavior.

## Published release checks

The final 2.51.0 native installers/content and the browser export are live. Verification passed all six signed canonical/legacy update channels, content and installer HTTP range requests, landing-page version and notes, browser isolation/cache headers, relay health and 35 live artifact hashes. The browser release is `play-releases/20261107T055910Z`. Recording checks preserve the uploaded Liebestraume and all ten sports cues in all five content exports.

The final native content ran through Steam with the Deck’s installed release binary using isolated userdata at the unchanged Ultra/Native settings. Soccer loaded in 19,924ms with seeded warm caches, and visible movement and CPU play worked. This functional run used fewer participants and is separate from the controlled six-player comparison. The existing small launcher also mounted the final signed content and reached the 2.51.0 title; the installed selection uses the immutable bootstrap’s signed legacy-origin channel. The Deck’s real selection is now 2.51.0, with 2.50.0 kept for rollback. Personal JSON files and the original launcher match their pre-test hashes.

The native attachment teardown diagnostics were also present before this release; a read-only investigation is retained in [`poses/retail-engine-diagnostic.md`](../build/b82-qa/poses/retail-engine-diagnostic.md). No new GDScript errors were observed during final retail validation.

The final installed small-launcher test also started the actual Greenville Cup through its signed mounted content: `STARTUP complete outcome=ready total_ms=22945 party=true first_event=trail_sprint`. Live trail movement worked. This warm functional check is retained in `build/b82-qa/deck-installed/`. The live HTTPS browser build completed Party startup and movement with no page or script errors; both audio worklets ran at 48 kHz with a nonzero signal. Test sessions were closed, and final device guards reconfirm the installed 2.51.0 selection, rollback 2.50.0, unchanged personal JSON and the restored original launcher.
