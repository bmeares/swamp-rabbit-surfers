# b79 — Party Night (2.48.0)

Requested November 6, 2026, including publication. Android version code 70; native updater ABI 4 unchanged. Existing working tree and previous release artifacts are preserved. Initial state: `build/b79-qa/preexisting.patch`.

Party Night is an eight-round session, with a six-round Quick Party and Team Mayhem. Team Mayhem mixes humans-versus-CPU Soccer with individually scored physical rounds. Practice repeats a selected game. Standard rounds last 45 seconds; Shopping Cart Downhill 60, Sky Treasure 90, Manhunt and Rabbit Rally up to 240. Two-second starts and short results keep everyone playing.

Six signature games share physical interactions:

- Crown Scramble scores cumulative crown possession. Dense obstacles, spring routes, player grabs and throws create ways to recover it; a last-second pickup cannot erase an earlier lead.
- Hot Potato repeats short ticking heats. Players carry, catch, steal and physically throw the potato before its blast.
- Delivery Disaster scores fragile parcels delivered to each player's bay. Parcels can be stolen or thrown; collision damage can break them.
- Shopping Cart Downhill supplies a distinct shopping-cart model over real rolling physics, ordered gates, turbo, ramps, loose hazards and a risky shortcut.
- Bounce Brawl uses seven or nine connected trampolines, physical loose toys, airborne foam tags and solo moving targets.
- Bumper Mayhem has real deck holes, posts, ramps, a rotating sweeper and four items: boost, shield, ram and shockwave. Eliminated players can launch limited, cooldown-bound mischief toys.

Bat Chaos at Fluor Field gives unlimited swings with a short recovery, actual animated wrists/arms and an attached bat. Contact with the posed shaft launches physical balls through scoring targets. Players can move, jump, grab balls and use extra spring pads. Soccer's physical ball has radius 1.05 m, up from 0.45 m; three-dimensional goals reject overbar shots. PC left click or G kicks; smaller guidance markers show only the short target name. Quiet/duplicate legacy games and Cornhole are removed from selection; the eleven current choices retain longer Sky Treasure, Rabbit Rally and Downtown Manhunt adventures.

All host-simulated toys share grab/carry/throw, player carry/escape/immunity, collision impulses, fragile damage, frozen client proxies and owner-validated requests. Peer movement ownership remains intact. Dive keeps ballistic momentum, floppy spring limbs and recovery. F grabs/throws, B or controller Y dives on foot, Space jumps, and left click/G performs the round action. Touch offers distinct primary action, grab/throw and dive controls where appropriate.

Locations rotate through Unity Park Pavilion, Downtown Rooftops, Reedy River Terrace, Moonbase Mischief, the pirate ship Rabbit's Revenge, Coconut Chaos Island and Grand Rabbit Opera. Moon gravity affects players and toys. Fantasy scenery temporarily suspends Greenville rendering/streaming and restores it on exit. The theater uses an open roof for shared views. Fluor Field and the authored downtown hiding routes keep their appropriate locations. Seasons and daylight rotate; Manhunt also uses midnight/dawn. Exploration environment and cameras restore when leaving.

New procedural materials provide woven fabric, rubber, wood grain, metal and patterned sports balls. Models add padded obstacles, bolts, trampoline coils/legs, taped fragile parcels, slatted crates, cones, plush toys, a fuse-faced potato, shopping carts and textured bats. Shared materials and batched mesh details limit resource and draw growth. Cosmetic wardrobe and normalized 48 kHz audio from2.47 remain available.

Successful interactions earn bounded, non-scoring fun awards and short visual highlights. Replay copies never move live physics bodies; reduced-motion users skip replays. Stored clips and event history are capped.

Story co-op now mirrors the host's shared objective. Supported physical go-to, riding, delivery and route objectives accept group contributions; conversations and authored story activities remain host-led. Guest personal quest/completion data is preserved. Shared assist records/rewards are idempotent; the Friends screen offers safe regrouping, and joining/reconnecting recovers the current host step. Six local players or online rooms remain separate session types.

Verification evidence (final publication results appended after release):

- Eight-round real-physics session: 21,173 frames, five CPUs, all stages in order, final podium and cleanup. Recorded119 bat contacts, repeated potato heats, deliveries, cart completion, aerial tags and bumper pickups.
- Sports: unlimited 48-swing sequences for 1/2/6 players; actual Mouse1 kick path, 3D goals and recovery;14 male/female outfit rigs at both LODs with attached bat and animated hands. Native RTX5060 captures confirm fourteen bat grips and visible swing phases.
- Toybox: real floor bounce, fragile impacts, player ballistic throws, carry limits/escape/immunity, authority, phase/pause, finite values and bounded props. Real ENet tests verify guest actions, spoof rejection, peer-owned throws, mischief and cleanup.
- Venues: 49 game/location combinations with six supported launch seats, fall recovery without extra progress, low gravity and camera-environment handoff/restoration. Separate native Terrain3D lease test verifies visibility, collision/internal callbacks and exact restoration.
- Story: real ENet host/client objective contributions, preserved personal progress, safe regrouping, disconnect/reconnect and one-time assist rewards. Logs: `build/story-coop-qa/`.
- Native full-world Linux/Vulkan review covers ten rebuilt games and fantasy venues; the longer Rally also passes the CPU course audit. `build/b79-review/` contains screenshots and rig evidence. Browser review runs muted at the user's request.

Windows, macOS and Android gameplay and physical-controller hardware are not directly exercised in this session. Package exports and resource checks cover those platforms. Native captures are not a frame-rate guarantee. Browser lighting/terrain differ from native Vulkan.

Final validation before publication:

- Twenty smoke modules passed, including a fresh save reload. The only initial gate failure was one Story co-op distance label; after conversion through the shared feet/miles formatter, the locale gate passed for 264 files.
- Final integrated ENet transport passes without script errors or warnings: live Moon held-potato snapshots, malformed/stale/ownership rejection, real remote throws/kicks/posed bat hits, character appearance changes, clock/gate/pose resnapshots and immediate cleanup/world restoration. This exposed and fixed a stale batting rig after replicated visual replacement.
- Independent UI/input proof passes for 1–6 humans across desktop/phone/landscape layouts, real eight-/six-round starts, every current preview, touch Dive/Mischief, and narrowed P1/prefixed P2 controller Y. Soccer is foot-only for consistent shared controls.
- Native shared/split camera proof passes two and six local humans on Moon/Pirate/Opera, visibility/roof checks, real player grab/throw, bounded visual replay and exact view/environment restoration. Fresh native lobby captures wait for actual nonempty portraits and pass desktop/phone layouts.
- The browser reaches Party Night and the Moon Hot Potato round with real input, cross-origin isolation, threads, both audio worklets, 48 kHz audio and nonzero signal before device mute. No JavaScript/GDScript or missing-resource errors. The test Chromium window and local web server were closed.
- All four native exports, package resources, Windows/macOS engine formats, Android signature and tiny launchers pass. The final browser pack passes required resource checks for 4,570 files and isolated dependency loading.307 source files match the frozen export snapshot.

Evidence: `build/b79-qa/`, `build/b79-review/`, and the focused `build/checks/` logs. Publication verification is recorded below after the live deployment completes.

Published **2.48.0** to https://swamprabbitsurfers.com/ and its browser edition on November 6, 2026 (America/New_York). Browser release: `play-releases/20261107T005034Z`; the previous browser directory remains available for rollback. Native uploads completed before updating the signed channels; staged browser files were hash-verified before the atomic symlink switch.

Canonical and legacy signatures, installer/content byte ranges, landing version, browser isolation/cache headers and relay health pass. All 26 active native/browser artifacts match local sizes and SHA-256 hashes. Existing 2.47 clients have 3.05 MB Linux/macOS patches or 9.24 MB Android patches; older compatible releases use verified full packs. Windows remains a full download. Logs: `build/b79-qa/{published,deploy-native,deploy-web-switch,web-staged-verify,live-check}.log`.

No commit or push was performed. Existing user work and historical releases remain intact.

Final public Chromium / RTX 5060 launch reached Party gameplay through the live HTTPS lobby. Cross-origin isolation and threads were enabled, both audio worklets loaded, audio ran at 48 kHz, and no JavaScript/GDScript or missing-resource errors were reported. The browser stayed muted. Public screenshots/console evidence: `build/b79-qa/browser-public/`.

The final public test browser closed normally after movement, jump and dive input checks. No temporary web server or test game window remains open.
