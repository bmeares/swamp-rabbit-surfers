# b77 — calmer controls, water, and a quicker party (2.46.0)

Bennett requested these changes and publication on November 5, 2026. Android version code is 68; native updater ABI remains 4.

## Controls, photos, water and Free Play

Settings now has a saved **Left stick / joystick turn sensitivity** slider, percentage readout and reset. Its default is 60%, applied after the analog response curve. Default keyboard turning stays direct. Camera look defaults to 50%, and touch look to 35%; explicit saved preferences remain respected. Swimming reads the bound rider’s controller actions.

Photo mode starts from the gameplay lens and has a **Wide angle · Gameplay view** button. Its minimum focal length matches the gameplay camera's 65-degree vertical field of view. The button follows the caption/objective and Hide player control, including longer mission instructions.

Lake water already used the water shader, but the uncarved terrain could protrude above its flat plane and show grass. Terrain now retains each lake's original shoreline level and lowers its interior raster before either native or browser terrain is built. Water meshes and swimming use that same retained level. Furman Lake's bonus Rabbit Bucks pickup was moved to dry ground beside the path after its former spot became properly submerged. The catalog includes polygons outside the playable heightmap; terrain assertions cover lake interiors within the playable raster.

Swimming strokes take two seconds instead of 1.25, and treading takes three instead of two. Bank assistance searches up to 3.2 meters, fans around the direction of travel, and accepts held Jump. Landing clearance uses the sampled position directly. The maximum ledge height remains bounded.

New Free Play and Party sessions skip the opening sequence. New Story slots retain it.

## Party and co-op

- **Park party:** a recommended five-stage, 90-seconds-per-stage mix: ring race, Crown Chase, Balloon Pop, Soccer, Jetpack race, then a final podium. Three easy CPUs are initially available; all-games and custom formats remain selectable.
- **Team picnic:** three CTF/Soccer stages with every human on Blue against CPUs on Gold. Team members have distinct spawn slots. A native moving-play test caught and fixed overlapping same-team spawns that could push riders far above the arena.
- Extra controllers join Party immediately with Start and can customize from their crew card. The lobby identifies controller assignments. Disconnecting a guest preserves their seat; Start on a replacement controller restores the same rider and appearance and exclusively rebinds their input actions.
- Ring and jetpack races allow up to twelve seconds for remaining riders after the first finish, ending earlier when everyone finishes.
- Online guests resolve the host's Party/co-op session metadata before starting play or sending their save. This fixes a guest connecting to a Party room without its waiting lobby. The authoritative world snapshot supplies the session kind in addition to transport authentication.

## Music

Ben Lord's supplied `LiebestraumeDemo.mp3` plays in CTF, Soccer and Crown Chase. The recording keeps its tempo and dynamics, with a constant -10.9 dB gain and Vorbis encoding. Measured encoded loudness is -20.5 LUFS, true peak -10.2 dBFS. Source and encoded hashes are in the mission music manifest. Gymnopedie plays in the lobby and Cornhole; other stages retain the credited lively classical chiptune arrangements. Credits are updated in ATTRIBUTION.md.

## Validation

- Full final smoke suite: **21 modules PASS in 113 seconds**, on `pop-os` using isolated user data and an identical source checkout. Logs: `build/b77-qa/smoke-final/`; 230 source/recording hashes match the release tree (`source-verified.log`).
- Focused checks: `check_b77_release`, `check_b77_controls`, `check_party`, `check_party_audio`, `check_party_team_games`, `check_party_playlist`, `check_b23_swim` PASS.
- Real two-process relay test: invitation failure/retry, Party waiting lobby, roster, authoritative round start, host departure, and unchanged game saves PASS (`online-check-final.log`).
- RTX 5060 / Vulkan Mobile runtime: fresh Free Play without a bypass flag, recommended/remembered lobby format, two local humans with two CPUs, all participants staying near the arena ground, wide photo lens, and nonoverlapping photo controls PASS. Captures: `build/b77-review/`; log: `native-render-final.log`. Controller events are synthetic; physical controller pairing was not tested.
- All four native launch-cache tiers and 28 prepared city scenes rebuilt. Browser pack required-assets check: 4,572 generated files; dependency check: 4,076 scene roots, 4,404 resources, 225 instantiated roots PASS.
- Browser runtime PASS on Chromium / NVIDIA RTX 5060 via ANGLE Vulkan: gameplay, cross-origin isolation, threads, both audio worklets and running 48 kHz audio with nonzero output (peak 0.0715). Logs and screenshots: `build/b77-qa/browser-gpu/`. Firefox lacked WebGL2; the local software-rendering run stalled during startup and timed out, so it is not a passing configuration. No browser frame-rate or mobile-performance claim is made.

The initial local smoke run identified the submerged Furman pickup (fixed), plus streaming/reload deadlines missed while the build host had load above 70. The final identical-tree suite passed on the quieter GPU host. The old optional `check_b48_local_coop` assumes A-to-join and is stale; current Start/reconnect behavior is covered by the new focused check and native runtime evidence.

macOS, Windows, Android and physical-controller hardware behavior remain untested in this session; native GPU runtime testing used Linux.


## Published release

- All four native platform exports, package contents/dependencies, Android signature/assets, macOS engine checks and Linux binary smoke passed. Small launchers passed; the supplied recording is retained as a source-control-visible asset.
- Core updater tests passed on ABI 4. Signed version **2.46.0** published with 42 cumulative patches covering all 14 prior compatible releases across Linux, macOS and Android. Every patch was reconstructed and verified against the signed target hash before deployment (`published-check.log`).
- Deployed to [swamprabbitsurfers.com](https://swamprabbitsurfers.com/) on November 5, 2026 Eastern time. Browser release switched atomically to `play-releases/20261106T044158Z`; the preceding browser release and historical native artifacts remain available for rollback.
- Public verification passed: canonical and legacy signed 2.46.0 channels, all four installer URLs and byte ranges, landing-page version/notes, browser isolation/revalidation headers, relay health, and full server-side SHA-256 comparisons for 58 release/browser artifacts (`live-check.log`).
- The actual public [HTTPS browser game](https://swamprabbitsurfers.com/play/) reached gameplay on Chromium / RTX 5060 with cross-origin isolation and threads enabled. Both worklets loaded, audio ran at 48 kHz with nonzero peak 0.06785, and no script or missing-resource failures occurred (`browser-public-check.log`, `browser-public/`). This is a functionality result, not a frame-rate guarantee.

Evidence lives under `build/b77-qa/` and `build/b77-review/`. Existing uncommitted hosting-migration changes were preserved; their initial diff is `build/b77-qa/preexisting.patch`. No commit or push was requested or performed.
