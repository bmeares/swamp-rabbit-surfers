# Recording tools and tester fixes — 2026-10-17

Historical validation of the initial changes on 4.7.2, before the requested beta upgrade.
See [b62](CHECKPOINT-b62.md) for the final Godot 4.8 release and publication evidence.

## Gameplay and recording

Sprint and stamina recovery no longer play breathing loops. Footsteps, tires, pedals and other movement audio remain.
Boston delegates query actual footing instead of retaining a stale reference height when the terrain drops. A downward query also preserves elevated bridge footing; rider bodies are excluded, and nonfinite footing defers movement. The regression fixture checks ordinary ground and a deck 17 m above it.

Mike's pizza delivery resolves to 5 McHan Street at every difficulty. Retired medium/hard destinations no longer replace it, including in saves with old `place_tiers`. Existing mission clocks supply the challenge: Easy has no deadline, Medium allows ten minutes and Hard seven and a half minutes, with the existing menu/cutscene pauses and retry behavior.

The hidden console opens with Ctrl+Shift+F10 in a loaded single-player game. Escape closes it. It pauses gameplay while typing and restores focus and mouse state afterward. It is available in release builds, has no remote RPC or code-evaluation interface, and is absent from normal menus.

- `missions`: list quest IDs, chapter numbers and step counts.
- `mission 1`: replay Mike; `mission 3 2`: Shannon, step two. Steps start at one. Earlier chapters become complete, their vehicles are supplied, and later active/completed chapters are reset. Existing inventory is retained. Mission timers, cargo and activity state reset, and the rider travels to the giver.
- `bucks 5000`: add money; `bucks -100`: subtract; `bucks set 1200`: set the balance.
- `goto story:mikes_pizza`: travel to a named place.
- `help`, `clear`; Up/Down recall command history.

Edits persist to the selected slot. Before its first state edit, the console copies the original save to `<slot>.console-backup`; a failed copy prevents that edit. Use a separate recording slot.

## Geometry, rendering and startup

The Main/Broad Street mesh audit beside Mike found approximately 14 m² of curb-extension/sidewalk overlap and 3 m² of duplicate curb extensions. Curb extensions now own their surface, sidewalks are trimmed around them, and later extensions are trimmed against earlier ones. Convex subtraction preserves actual holes. The same audit now reports zero overlap for those cases. Round road joins emit only their exposed outside arc and end caps extend outward, replacing full overlapping discs with smoother ten-degree sectors.

Window shaders use stable mesh normals to choose their face instead of differentiating interpolated positions. Road paint uses analytic pixel coverage, measuring derivatives before periodic folding. Surface atlas sampling is anisotropic and distant grain fades to its own mean before neighboring atlas cells contaminate coarse mips. Broader sidewalk overlap remains in the audit's pre-existing baseline; this is not a claim that every city mesh is overlap-free.

Title preloads previously bypassed `LoadGate`, whose purpose is to reserve workers for shader compilation and avoid the documented M1 renderer deadlock. They now use the gate, and root scripts compile in sequence because they share preload dependencies. Startup waits for the immediate 48 m tile ring, then gives optional scenery up to 1.5 seconds instead of ten. Travel waits for a 24 m landing ring and bounds the optional scenery wait; collision work receives a temporary 16 ms pump budget that is restored after travel or cancellation.

All four launch caches were rebuilt and compacted. The compactor verified four cache headers and their referenced chunks, reducing approximately 129.5 MB to 52.3 MB. All 42 manifest source hashes match. A fresh-profile High headless launch after compaction reached the title at 5,741 ms and gameplay at 25,169 ms, loading the shipped cache with no pre-existing user cache. The uncached diagnostic run took about 101 seconds; these are different cache conditions, not an apples-to-apples speedup measurement.

## Engine, UI and downloads

The installed engine and templates already use Godot 4.7.2 (`ed1daf0bf`). `.godot-version` and release checks pin this version. Reviewed the [4.7.2 maintenance changelog](https://godotengine.org/article/maintenance-release-godot-4-7-2/) and [4.7 features](https://godotengine.org/releases/4.7/). Victory cards now use 4.7's independent Control transforms so container layout cannot overwrite the animation. Distance-based texture streaming arrived in [4.8 development builds](https://godotengine.org/article/dev-snapshot-godot-4-8-dev-5/) and was not enabled through unsupported 4.7 settings.

The Linux launcher and UI share actual Steam Deck detection: Valve Jupiter/Galileo hardware, Steam's environment flag, or explicit diagnostic flags. A 1280×800 desktop display no longer implies a Deck. Standard desktop UI is the default; explicit saved UI-size preferences remain respected.

Desktop release packaging includes `Steam/` artwork, icon, portable metadata and instructions, plus a Linux/Deck shortcut installer. That installer is run by the user with Steam closed; no Steam files were edited during this task. macOS ZIP additions sit outside the `.app`. Windows ZIP assembly includes nested artwork files. The small-launcher packaging step also adds these assets after its macOS export replaces the original archive.

A standalone asset ZIP is at `build/recording-fixes-download/SwampRabbitSurfers-Steam-assets.zip`. Platform installers and live downloads were not rebuilt or published.

## Validation

- Focused smoke suite: scripts, content, boot, difficulty, story, geometry, and locale pass (137 seconds).
- Recording console: 18 checks pass, including persisted balances, original backup, rejected invalid commands, story prerequisites/vehicles, replay, and timer reset. Tested jumps completed in 7.9 and 12.8 seconds; repeating the same location took 0.5 seconds.
- Playtest regressions: 17 checks pass, including ground/deck footing, silent sprinting, old pizza tiers, and exposed road arcs.
- Audio, startup loading, load-gate task ownership, engine version, manifest hashes, and packaging/launcher checks pass.
- Download checks exercise repeated macOS ZIP packaging without duplicate entries or changes to the native app payload, and distinguish desktop versus Deck launch arguments without touching Steam.

Logs are in `build/checks/`, `build/smoke/20261017-151009/`, and task-specific `/tmp/srs-*.log` files. Headless exit resource-leak diagnostics persist from the existing engine/world shutdown path. No Mac hardware or GPU visual validation was available; Metal startup and moving-camera appearance still need hardware confirmation.
