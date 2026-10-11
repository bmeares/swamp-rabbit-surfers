# b52 — Greenville surfaces and six-player Party Mode (2.25.0)

Requested scope: surface and intersection repair, building/nature reference audit, UI improvement, and Party Mode for up to six players. Source implementation uses Sol 6.1 workers for surfaces, buildings/nature, and competition. Release owner integrates and validates on the M1 Mac Mini. Android version code 44; existing ABI 3 is retained (no new global classes or autoloads).

## Changes

- County parking geometry now supplies asphalt, preserves landscape islands, repairs invalid rings and resolves parcel overlaps. Roads/junctions subtract their shared areas instead of stacking coplanar surfaces. Grass/trees use the pavement exclusion mask. See the surface checkpoint for exact counts and limitations.
- The Landmark Building, ONE Insignia and Main Street office retain their authored facade details at distance. The asset dependency audit covers 3,513 GLBs; user Immich street photos and Nextcloud-derived DJI sheets informed the material review. See [building/nature evidence](CHECKPOINT-b52-buildings-nature.md).
- Tree-local bark/crown detail is filtered and distance faded; groundcover roots are shaded. Nonflowering trees cannot accidentally receive a blossom-colored cluster. High quality now honors its 80 m shadow budget instead of overriding it to 140 m, concentrating shadow resolution near the player.
- Party Mode adds mapped ring races, rooftop bumper bikes and family-friendly foam/paint/pickleball games. Up to six local or online participants rotate through a circuit automatically: first race finisher, last bumper rider, or ten shootout tags ends the round, followed by four seconds of results and a three-second start countdown. The fallback round timer is 60 seconds; returning race stages change course. Presets trade maximum speed against handling, acceleration and hop count; progression bonuses are suspended. Host-owned rounds include capped catch-up items, spawn protection, scoring and rematches. Match position does not overwrite exploration position in autosaves; normal interactions are suspended during matches.
- Title and pause Friends menus expose Party Mode. Menu placeholders/disabled text have stronger contrast. Controller title navigation includes the new entry at desktop, Deck and phone sizes.

## Validation and release status

The unchanged full smoke gate passes on the final game source: **SMOKE SUITE PASS: 21 modules in 265 s** (`build/smoke/20261011-114921/`). All four quality launch caches were rebuilt and compacted/verified (93,463,849 → 52,124,505 bytes). Linux, macOS, Android and Windows exports and pack checks pass; small launcher packaging passes. The ABI 3 updater suite passes signed downloads, rollback/recovery, skipped-version patches, signature/hash rejection and legacy channel compatibility. Implementation and caches were committed and pushed to `main` as `fc12e1c`. Version **2.25.0** is published at https://bmeares.com/greenville/ on the signed `stable-abi3.json` channel. Detailed evidence lives in the three area checkpoints; raw captures and logs are under `build/b52-audit/`.

- Actual-world integration passes 25 checks on Linux and native M1: 29 ordered race rings, rooftop support at y=76.375, 12 reachable equipment stations, and six weapon pickups. Three-process network checks cover host, client and late spectator behavior.
- Party UI passes 56 focused checks (32 preceding native results checks), including six-player scoreboard/control separation in both orientations, keyboard/controller layouts and touch fire on foot. Results hide gameplay touch controls while retaining Pause. Active local split views use three compact P1 lines and a separate own-status pill for each other player; the final native six-view screenshots confirm clear framing. US locale checks pass 204 files. Title navigation includes the new Friends entry.
- Building dependencies/materials were audited across 3,513 GLBs. Streamed host/skin overlap is fixed by retaining original source-node paths: regression removes 112/62 host triangles at the two LODs and reports no remaining overlap findings. LoadGate owner-first and pump-first lifetime checks pass.
- Parking data has 920 valid lots, 539 islands and zero parcel overlap. Nine surface fixtures and 42 terrain-fitting cases preserve coverage, winding, UVs and the 1.8 cm fit bound. Convex subtraction skips disjoint shapes instead of fragmenting them; the measured slowest real parking emission fell from 477 to 33 ms. The combined cold-world build improved from 153.1 to 104.9 seconds.
- The final focused streaming run (`build/smoke/20261011-112440/`) passes: cold boot 105.9 seconds, 4.728 km stress route at 41.4 headless fps with no below-ground samples, and nearby loading complete in 18.0 seconds against the unchanged 20-second deadline. Worker dispatch respects the four-task cap; single continuations release consumed payloads; missing fan heights resume exact geometry instead of repeating triangulation. Thirteen real/randomized/lift-variant fixtures confirm byte-equal output. The full 21-module gate subsequently passed in 264 seconds (`build/smoke/20261011-113612/`). The final rerun after mission-guide isolation and compact six-view HUD changes also passes (21 modules in 265 seconds); nearby loading settles in 15.0 seconds against the unchanged 20-second deadline. Gameplay fixtures pass 36 checks and network fixtures pass 28, covering automatic transitions, six active participants, a seventh spectator and vacancy promotion.

## Native visual and performance evidence

M1 Mac Mini, Metal/mobile, 1920×1080 High, uncapped. Original player data was isolated and restored for every run. The hardware lock was released afterward.

| Fixed view | Baseline fps / p95 ms | Latest fps / p95 ms |
| --- | --- | --- |
| Unity | 45.4 / 26.14 | 45.7 / 23.98 |
| Main Street | 39.0 / 30.37 | 38.5 / 30.12 |
| Main crossing | 47.8 / 24.71 | 48.5 / 24.89 |

Latest captures: `optimized-final/` and `mac-optimized-final.log`. Short fixed-view samples vary with background streaming and content, which remain active after the capped settling period. These results support approximately comparable rendering performance, not sustained 60 fps or a controlled steady-state speedup. Busy 1080p High remains a performance limitation. The measured construction improvements are separate CPU evidence.

Native parking views preserve asphalt and planted islands. The nature gallery confirms green nonflowering oak and blossoming crepe myrtle. Main Street captures show the corrected pavement and authored facades. Valid reviewed views have no invalid worker task IDs or Metal uniform errors during rendering. Abrupt benchmark shutdown still reports renderer resources in use. An earlier rejected camera inside a building produced Metal uniform errors; that diagnostic is not claimed fixed or classified as a regression.

The reference review used user Immich street photos and available Nextcloud-derived DJI sheets. It audits the mapped building catalog and selected views; it does not establish a surveyed bespoke reconstruction of every Greenville building. Full physical limb ragdolls are not part of this release: toy hits use the game's comic knockdown/get-up behavior.

## Six-player native check

The focused six-local fixture exercises production joining/spawning, independent P5/P6 bindings, camera ownership, six HUD seats, 5/6-view bounds, carry, leaving/rejoining and online rejection. Extra controllers are synthetic; six physical controllers were not available for this test.

Native Basic 1920×1080, six split views at the existing 0.7 render scale: stationary bumper 60.0 fps/p95 19.02 ms and race 60.0 fps/p95 19.13 ms, both near rings ready. This is a capped short stationary sample, not six-human sustained play. Ten-second live idle probes check all six riders through support and transitions: 1,824 bumper plus 1,830 race finite-state checks, with no nonfinite collision warnings. Evidence: `party-six-verified/` and `mac-party-six-verified.log`. An earlier benchmark only disabled player physics, which co-op re-enabled; it was rejected. The corrected harness freezes the owning main/co-op callbacks during stationary measurement and explicitly re-enables all physics during the live probes.

Final native compact-HUD capture (`party-six-final/`, `mac-party-six-final.log`): bumper 60.0 fps/p95 19.05 ms, race 60.0 fps/p95 19.24 ms; both near rings ready, six views, no script errors or nonfinite collision warnings. Mission guidance is hidden during Party Mode. Mac user data restored and hardware lock released.

## Publication verification

`build/b52-publish.log` records signed publication and 30 direct patches: ten compatible prior releases (2.20.0 through 2.24.1) on each of Linux, macOS and Android. `build/b52-published-check.log` ends in **PUBLISHED PASS 2.25.0** after reconstructing and hashing every patch against the signed full pack, and verifying both current and legacy channels. The ABI 2 channel retains its compatible 2.19.1 payload and points its fresh-install banner to the new installers. Windows remains a full download.

`build/b52-public-http.log` independently fetched and verified the public manifest signature/version, content lengths for all three content packs, successful HTTP responses for all four platform installers, and the public landing page showing 2.25.0. Upgrade patches from 2.24.1 are 41,331,487 bytes on Linux/macOS and 47,603,137 bytes on Android.
