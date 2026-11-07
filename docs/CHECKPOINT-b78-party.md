# b78 — Party playground overhaul (2.47.0)

Requested November 6, 2026, including publication. Android version code 69; native updater ABI 4 stays unchanged. Existing b77 and hosting work was preserved; the initial working-tree diff is `build/b78-qa/preexisting.patch`.

Party now favors short physics rounds with a separate longer race:

- **Downtown Manhunt:** four minutes across 345 × 315 m of real downtown blocks. Twelve seconds to hide; connected sidewalks and streets supply safe starts and bot navigation. Buildings and authored hiding screens break sightlines. Searchers only receive targets for visible hiders, with bounded memory instead of seeing through buildings.
- **Crown Chase:** a 96 × 60 m playground, central dais and approach ramps, separate outer juking lanes, and four spring pads. Crown placement follows the animated head transform, including jumps, rotation and the visible dive/bonk rig.
- **Soccer/CTF:**92 × 56 m Unity Park fields, wider home zones, terrain-following boundary markings and floodlights. Sharks & Minnows uses the larger 96 × 60 m area and longer crossings. Bumper bikes doubles its deck diameter to 40 m.
- **Bounce Brawl:** replaces the trampoline climbing race. Five collision trampolines automatically launch descending players; the center gives a higher bounce. Airborne foam tags score; falls return players to the action. Twelve tags wins.
- **Sky Treasure:** replaces precision jetpack racing. Giant hoops count in any order, gold hoops score 3, completing the set grants a bonus and respawns treasure. Automatic hovering, unlimited session fuel and a nearby objective marker support casual flight. Route chevrons connect hoops; the first hoop is ahead of the launch.
- **Home Run Derby:** simultaneous batting at Fluor Field. Twelve pitches each, green contact windows, three hit strengths, ball flight, and a distance tiebreaker. Online visuals predict between snapshots and bounded timing compensation handles ordinary input delay.
- **Rabbit Rally:** a 24-gate, three-lap physical skyway above Unity Park. Four minutes maximum; item baskets, boost strips, shields, confetti, collision bumps and checkpoint recovery. It uses original game mechanics/art rather than Nintendo assets.
- Cornhole is removed from Party selection and playlists. The recommended five-stage Park party now features Crown Chase, Bounce Brawl, Home Run Derby, Soccer and Sky Treasure. Team picnic remains available.

Diving now has a ballistic launch and inertial slide, ground friction and wall rebound, with a cloned rig using damped spring limbs and a belly flop. It is a recoverable, collision-driven character dive, not a fully articulated rigid-body ragdoll simulation. Liberty Bridge has closed curved deck volumes so upward jetpack flight cannot pass through its one-sided imported surface.

The Dressing room has Dress up / Face & hair tabs, costume cards, a larger live preview, independent hats and pinned actions. Six costumes: duck, robot, wizard, superhero, pirate and space cadet. Seven new hats and Party versions of existing hats remain visible on wheels. Cosmetic choices use the existing sanitized appearance replication, and temporary Party looks restore on exit.

Rounds cycle summer daylight, autumn gold, winter noon and spring dusk. The world clock is frozen per round; its original state is restored on exit and used when saving exploration progress. Team and playground floodlights keep dusk rounds readable.

Four new original compositions replace the classical chiptune selections: Boardwalk Bounce, Alleycat Shuffle, Cloud Candy and Ballpark Soda. Rounded pipe/electric-piano synths, warm bass, soft percussion and restrained high frequencies replace harsh pulse leads. Ben Lord recordings remain at original tempo/dynamics and now match at about −18 LUFS. All 408 runtime audio assets use 48 kHz Vorbis, nominal 64 kbps mono or 128 kbps stereo, including Android. Purposeful ambience/SFX levels are preserved. Compressed audio grows from about 78 MB to 166 MB. `docs/audio-b78-profile.json` records every file hash/profile; originals stay in `assets-src/audio/`. Third-party music licensing references and all credits are in ATTRIBUTION.md.

Validation:

- Release smoke: **21 modules PASS in 117 seconds**, including fresh save reload. Updated checks validate the new closet, recommended CPU defaults and normalized audio rather than retired assumptions. Final lobby playlist labels/preview received additional focused checks after the smoke run.
- Focused Party, playlist, team games, playground, motion, staging, downtown, bridge/dive physics and wardrobe checks PASS. Wardrobe covers 142 assertions on both builds/LODs and desktop/touch sizes. Downtown live-world checks confirm six clear supported starts, eight supported hiding routes and real building occlusion.
- Real CPU physics audit: normal bike CPU completes 72 Rally gates in 60.3 seconds; Bounce CPU rebounds ten times in 30 seconds and scores a projectile tag; Sky CPU collects thirteen hoops in 30 seconds.
- Real three-peer ENet Party test PASS. Separate two-peer batting transport test confirms bounded delayed scoring, duplicate rejection, stale-round/NaN rejection and replicated scores. Relay lobby retry/start/departure test PASS, including unchanged game saves.
- Native RTX 5060 / Vulkan Mobile captures and moving-rider checks PASS for all rebuilt stages, including atmosphere restoration and auto bouncing. Costume previews were visually reviewed on desktop and touch layouts. Evidence: `build/b78-review/`.
- Audio profile/hash contract covers 408 files; new loop loudness, peaks, joins and high-frequency energy PASS. Runtime audio check has 111 passing assertions. Existing updater ABI 4 unit tests PASS.
- Four native exports pass package/resource/signature/engine checks. Full world browser required-assets and isolated dependency checks PASS. Browser Party gameplay on Chromium / RTX 5060 reaches Crown Chase with cross-origin isolation, threads, both worklets and running 48 kHz audio with nonzero signal and no script/missing-resource errors. Remaining browser checks run muted at Bennett's request; analysis reads the signal before device mute.

Windows, Android and macOS gameplay and physical controllers were not tested on their hardware in this session. Native GPU gameplay testing used Linux; these captures do not establish a frame-rate guarantee. Browser WebGL terrain/lighting differ from native Vulkan.

This is a full content update under the existing ABI 4: re-encoding all audio exceeds the updater's 64 MB literal patch budget. Installed clients download a verified full content pack; they do not need a fresh installer and retain their save slots. Original history and the preceding browser release remain available for rollback.

Published **2.47.0** to [swamprabbitsurfers.com](https://swamprabbitsurfers.com/) on November 6, 2026. The browser symlink now points to `play-releases/20261106T180206Z`; the preceding release is retained.

Canonical and legacy signed channels verify, all four installers and three content downloads support byte ranges without redirecting installed clients, the landing page shows 2.47.0, browser isolation/revalidation headers pass, and relay health passes. All 23 active release/browser artifacts checked on the server match final local byte lengths and SHA-256 hashes. Logs: `build/b78-qa/{published-final,deploy-final,live-check}.log`. The final lobby preview/description was corrected before publishing, and the public browser lobby visually confirms the new recommended playlist.

No commit or push was requested or performed. Existing working-tree changes and historical release artifacts were preserved.


Final public Chromium / RTX 5060 run reached Party gameplay from the live HTTPS lobby. Cross-origin isolation and threads were enabled, both audio worklets loaded, and audio ran at 48 kHz with nonzero analyser peak 0.364 despite device output being muted. No JavaScript/GDScript or missing-resource errors occurred. The corrected public lobby and gameplay screenshots/log are in `build/b78-qa/browser-public/`. The test browser and temporary local web server were closed afterward.
