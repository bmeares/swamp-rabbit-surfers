# b45 — travel recovery and cottage controls

Prioritized follow-up to the published 2.21.0 / b44 work. GPT-6.1 Sol subagents implemented travel/sprint and catalogue changes; the root reviewed and refined their work and ran final integration and hardware validation. This is a source update, with no version bump or new binary publication.

## Priorities implemented

1. **Reliable fast travel from activities.** Generic teleport now releases bus and taxi rides, co-op passenger state, seats/hammocks, photo mode, reading, concerts and cottage state before recording the parked state. This prevents the old activity from snapping the player back or retaining movement/camera ownership. Taxi travel still settles its fare, but a valid destination does not require a safe roadside dismount at the departure point. Story state and existing travel eligibility remain intact.
2. **Readable cottage menus with predictable controller focus.** Mail and storage scroll the selected detail with triggers, right stick or keyboard paging. Trigger events support controllers beyond device zero. Room colour changes preserve row focus and list position. Narrow layouts stack the list and reader and scroll the tabs. New letters open at the top; enclosed gifts no longer force focus down to Place. Coalesced layout updates shrink the panel after wrapped text temporarily increases its minimum size.
3. **Predictable sprint recovery.** Exhaustion updates and clears the sprint toggle latch, so recovered stamina does not unexpectedly restart sprinting. A new press starts sprinting normally after recovery.

## Verification

- `tools/check_cottage_controls.gd`: 51 passing checks on both the physical Steam Deck and M1 Mac, covering activity cleanup, taxi fare, sprint recovery, cottage camera/hops, and skate preview attachments.
- `tools/check_catalog_accessibility.gd`: 47 passing checks on each device, with actual menu theme, ControllerUI and touch-scroll handlers. Local native, touch and project-scale runs also pass. The fixture checks viewport resize without calling the panel layout manually, long gift letters, transient minimum-size growth, focus retention, and dismissal.
- Initial full smoke caught a real catalogue failure: long mail left the panel at 980×1528 in a 1280×800 viewport. After the deferred refit fix, the real-scene cottage module passed all 30 checks at 980×640, with a 468-pixel reader and 1580-pixel scrollable content. Evidence: `build/smoke/20261008-234546/main.log`.
- Final full smoke: `SMOKE SUITE PASS: 19 modules in 264 s`, exit 0, including save reload and world streaming. Logs: `build/smoke/20261008-234759/`. The headless full-world shutdown reports RID cleanup leaks; this is not a warning-free engine run.
- Final hardware logs and reviewed screenshots: `build/b45-qa/hardware/{deck,mac}/`. Both devices passed all 98 focused assertions with zero engine warnings/errors. Mac portrait capture is physically 720×1080 (window manager clamp), although its filename records the requested 720×1280. Deck landscape capture is 1280×800.
- Native Deck tests ran under Game Mode through X11/Vulkan; Mac used Metal. Automated mapped input and handler tests do not substitute for a human controller-feel playtest. The fixtures use mapped W/Shift key events for held input: idle Deck stick events can overwrite raw synthetic action strengths, which caused initial fixture failures without a production movement bug.
- Test projects and user-data directories were isolated. Before/after hashes confirm the real save/settings JSON files on both devices are unchanged. Final runtime/test source hashes match the reviewed checkout. No Godot processes remain and our hardware locks were released.

## Hardware performance and next priorities

One 45-second city traversal per device, eight-second warmup, 60 FPS cap. Recorded window sizes were 1280×800 on Deck and 1920×1080 on Mac (the game applied its display setting after the requested 1280×800 launch size). These are observations at different quality/renderer settings, not a cross-device performance comparison or an A/B claim.

| Device / settings | Load | Average FPS | p95 / p99 frame time | Frames ≥33 / ≥50 / ≥100 ms |
| --- | --- | --- | --- | --- |
| LCD Steam Deck, Ultra, Vulkan Forward+, 0.75 render scale | 29.31 s | 43.5 | 31.22 / 39.30 ms | 53 / 5 / 0 |
| M1 Mac, 8 GB, Low, Metal Mobile | 18.27 s | 59.9 | 21.74 / 24.61 ms | 2 / 1 / 0 |

1. **Collision geometry/normal investigation.** Both city runs logged 60 non-finite Vector3 normalization warnings from the engine during `move_and_slide()`. A separate Mac run against published b44 runtime source reproduced the same 60 warnings. The focused feature tests are clean, but the world run is not warning-free; the geometry cause remains unresolved. Baseline evidence: `build/b45-qa/hardware/mac/b44-baseline-bench.log`.
2. **Deck streaming frame-time spikes and startup.** Instrumented Deck hitches implicate stream planning and main-thread pump work, including collision/height work. Profile the expensive individual steps and split them across frames before adding more city detail. Preserve the measured route/settings for subsequent comparisons.
3. **Human controller pass.** Verify stick feel and interaction flow in Game Mode after automated correctness coverage; the remote tests establish layout and state transitions, not subjective comfort.

No world data, assets or launch-cache inputs changed, so this batch needs no asset regeneration or cache rebake. Binary exports and publication remain at 2.21.0.
