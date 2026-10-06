# Build 11: controllers and Steam Deck Ultra

October 1, 2026. App version 2.0.5; Android version code 6.

## Controls and UI

Explicit A/Enter acceptance and B/Escape cancellation were added because the engine's default accept/cancel actions contained keyboard events only. A jumps; X uses objects and transit. R3 is Photo Mode; B descends with the jetpack, dives in water, or deploys the paraglider while falling. D-pad left toggles Three Parks Loop; up opens quests; down calls a taxi. Existing stick steering, camera orbit, triggers and plane controls remain available.

ControllerUI manages focus for the title, New Game choice, settings, co-op, Wardrobe, pause, Journal/Postcards, map, dialogue, menus, shop, quests, and lifestyle panels. Scroll containers follow focus. Start and B close pause without reopening it on the resumed frame. GUI aliases of gameplay buttons are consumed, and player/swim/glide input is gated while a modal screen is active. The vehicle picker stops movement while open and supports B cancellation. Wardrobe lookup uses its direct menu-layer path so the menu button with the same name cannot steal focus.

Map: right stick pans, LB/RB zoom, D-pad/left stick navigates controls, A selects, B closes. Round map controls now accept focus. Photo Mode accepts B to leave. Keyboard and touch paths retain their existing controls.

## Deck performance

Native Vulkan Forward+ on the user's Steam Deck over SSH. Same deterministic city route: 45 game seconds, approximately 1.1 km, fall/noon, 1280x800 output, 60 FPS cap, 8-second warm-up, isolated user directories. Raw reports are in build/b11-qa.

| Profile | Average FPS | Median frame ms | 1% low FPS | Frames over 100 ms |
| --- | ---: | ---: | ---: | ---: |
| b10.1 Ultra | 11.4 | 72.89 | 1.0 | 92 |
| b11 first tuning pass | 24.4 | 37.89 | 7.8 | 4 |
| b11 selected profile | 33.6 | 28.63 | 11.7 | 1 |
| b11 final launcher repeat | 32.3 | 29.64 | 12.3 | 2 |

The selected Deck Ultra profile retains detailed assets and foliage, SSAO, SSR, volumetric fog and far DOF. Auto resolution renders 3D at 75% (600p for 800p output) with FSR; UI stays at native resolution. Lighting uses sky/ambient rather than SDFGI; shadows use two cascades to 140 m and a 2048 atlas; SSAO uses half resolution, SSR 24 steps, fog 48x32, incremental sky radiance. Distant foliage cards/LOD1 do not cast shadows. Physics uses 30 Hz with interpolation and bounded catch-up. Streaming's urgent frame budget is limited to 3 ms during play. Other desktop Ultra hardware retains its full lighting profile.

Deck detection is cached and uses Valve Jupiter/Galileo DMI information, with --steam-deck as an explicit override. --deck-unoptimized disables the Deck tuning for comparisons. The Linux resource-thread loading fix from b10.1 is retained. Launch caches were rebaked and compacted for the new version/source hash.

These measurements do not establish sustained 60 FPS, other seasons/night, every area, or battery/power behavior. Shader and geometry caches differ across builds; the reports describe actual fresh-profile launches, not a GPU-only microbenchmark.

## Validation and packages

25 controller checks passed on the Deck's rendered release using injected joypad events; one virtual Xbox pad was connected. This covers title acceptance/back, Wardrobe, paused navigation, B/Start resume, map pan/zoom/close, lifestyle focus/back, Photo Mode entry/exit, shop dismissal, map-to-taxi visibility/back, and conflicting input mappings. It is automated device execution, not a manual assessment of physical button feel. Evidence: build/b11-qa/deck-controller.json and screenshots deck-controller-pause.png / deck-controller-map.png. The harness writes its result before terminating because forced native termination can truncate buffered console logs.

The packaging script tools/build_b11_release.py requires a passing Deck controller result with the same PCK SHA-256 before exporting signed Android and macOS. Linux and Deck use identical executable/PCK/Terrain3D files; the Deck archive adds launchers, icon, checksums and instructions. Normal Deck launch selects optimized Ultra once for b11, then respects saved quality choices. Safe launch uses Mobile/Low without rewriting quality or deleting saves.

Package inventory and mounted dependency checks run on Linux, Android and macOS. Android signing is checked during repacking. macOS is an exported archive without notarization or Mac hardware execution. Android phone hardware execution is outside this Deck pass. Export/editor shutdown may report existing dummy-renderer resource leaks; those are recorded separately from script errors and dependency failures.

Artifacts: build/b11-release/{linux,steamdeck,android,macos}, with SHA256SUMS at the release root. The Steam shortcut retains its existing app ID and points to the b11 normal launcher. Installed at /home/deck/Games/SwampRabbitSurfers-b11. The restarted Steam client retained the updated shortcut. All seven installed file checksums passed. The old b10.1 device folder/archive and isolated test profiles were deleted; real player saves were preserved. Normal-launch Ultra migration and safe-launch Mobile/Low were checked; the safe launcher preserved the settings file byte for byte.
