# b80 — Greenville Cup (2.49.0)

Requested November 6, 2026, including publication. Android version code 71; native updater ABI 4 unchanged. Existing working tree, Story progress, and previous release artifacts are preserved. Source provenance and QA: `build/b80-qa/`.

Party Mode now treats Greenville as the shared playground. The default four-event Greenville Cup replaces the random eight-round playlist. Blue and Gold teams persist throughout; wins earn 3 Cup points, ties 1, losses 0. Shared final ties stay tied. An odd active roster receives a CPU to start with equal teams, up to six players. Practice repeats one chosen event; Downtown After Dark remains a separate four-minute hide-and-seek game.

The cup follows a deliberate route through the city:

1. Swamp Rabbit Sprint follows 1,057 meters of actual trail, with ordered checkpoints, drafting, braking and hops. Rider places earn transparent team race points.
2. Unity Park Soccer uses the real 64 × 40 meter lawn, a 1.05 meter radius ball and goals, with no raised deck. A noncolliding mown-grass surface follows the native ground; a temporary foliage lease clears the play area and restores exact instance data afterward. Left click, G or the action button kicks.
3. Fluor Field Longball uses the actual ballpark turf. Each player gets one predictable pitch lane, a visible bat/arm swing, unlimited swings with a short recovery, and distance zones worth 1–3 runs. Batters stay at their station. CPU timing varies by difficulty through real swing timing, rather than artificial score changes.
4. Main Street Market Relay uses real streets. Carry a basket to Produce, Flowers and back to the depot; pass to nearby teammates, drop or throw recoverably. The route temporarily closes local vehicle traffic through the existing closure system and restores prior closures afterward.

The same season persists through the cup; afternoon moves from 14:00 to 17:00. Event gear and stamina are equal. Character cosmetics remain available. Goofy dives, hops, physical baskets and recoveries remain; universal player grabs, combat items, contact knockdowns, floating arenas, surprise awards and replays are omitted from the core competition. Short results show both teams' event metrics and Cup points. Gameplay HUD and guidance are compact; shared Soccer draws one BALL marker. Touch buttons adapt to portrait and landscape, and Longball exposes only Swing and Pause.

World streaming follows all active riders and their lookahead positions. Extra streaming positions, environment, participants and cameras restore when the session ends. Finite-value validation, owner-checked actions and host authority remain in place. Story co-op, the wardrobe, smoother original music, normalized 48 kHz audio and bridge collision work from the previous release remain available.

Validation so far:

- 620 focused Cup/control/flow/network/script assertions passed before final UI polish, including full four-event sessions, 1–6 requested seats, fixed teams, late joins, departure/rejoin, score preservation, idempotent results, raw RPC guards, owned actions and stage resnapshots.
- Final flow rerun after streaming/stamina/forfeit polish passed all checks without script errors.
- Trail and Market: 60 module assertions, 8 real traffic-closure assertions and 181 actual-world clearance/support samples passed. Another 12 assertions verify earned Relay team points survive departure/rejoin, alongside 13 streaming lease/restoration assertions. Normal CPUs completed the actual trail in 72.6 seconds and a 322 meter market circuit in 29.2 seconds, with no rescues.
- Longball real wrist/ball timing proof: Easy 9/15 contacts, Normal 12/15, Hard 14/15. Humans retain unlimited attempts. Sports actions, rig contact, zones and disconnect score preservation pass for 1, 2 and 6 players.

- All 730 UI/input checks pass for 1–6 humans across desktop, portrait, landscape and 640 × 360 layouts. Cup/Practice defaults, fixed team labels, action ownership, stationary Longball, one kick/swing per tap, pause releases and distinct touch regions are exercised.
- Final authentic Soccer/Fluor geometry proof passes: every player launch, ten human walking transects without jumping/rescue, six real ball trajectories, all Longball stations and three distance zones. The lawn has only 0.279 meters of grade and no body-height obstructions.

- All 21 release smoke modules pass, including Story, geometry, streaming, UI, locale and a fresh save reload. The original obsolete five-format assertion was updated to verify the two advertised formats.
- Native Linux/Vulkan/RTX 5060 rendering passes actual 1/2/6-player shared/split views for Trail, Soccer and Market, grounded sports and all five current preview images. Phone menu resizing is also visually verified. A native MultiMesh proof verifies exact foliage restoration for original and newly streamed instances. Native test audio used the Dummy driver.

The user supplied a replacement `Liebestraume.wav` during final packaging. The runtime now uses the complete new Ben Lord recording (131.657146 seconds), 48 kHz stereo Vorbis at nominal 128 kbps and -18.0 LUFS. Constant -8.05 dB gain preserves its tempo and dynamics; no trimming, limiting or compression. The source WAV and previous demo are retained separately. SHA-256 of the new runtime OGG: `254466a721f2fb1f34c724280406bd5590eba70a14991498da9451354fe1240f`. Native and browser packages were rebuilt afterward. Final source proof now covers 316 files, including the runtime recording and manifest.

Final native exports, Android signatures, Linux smoke launch, Windows/macOS engine formats, tiny ABI-4 launchers and package dependency checks pass. The browser pack passes all 4,570 required generated-resource checks and isolated dependency loading. Direct extraction confirms the new imported Liebestraume data is identical in all four native content packages and the browser pack.

The rebuilt browser reached Soccer gameplay on Chromium / RTX 5060 with real movement/action inputs, cross-origin isolation, threads, both audio worklets and a nonzero 48 kHz audio signal. No JavaScript/GDScript or missing-resource errors were reported. Chromium remained muted. The local browser and its isolated test server closed normally.

Published **2.49.0** to https://swamprabbitsurfers.com/ and its browser edition on November 6, 2026 (America/New_York). Browser release: `play-releases/20261107T020803Z`; previous releases remain available for rollback. Native assets arrived before signed channels switched; all staged browser files passed hashes before the atomic symlink switch.

Canonical and legacy channel signatures, installer/content byte ranges, landing version, browser isolation/cache headers and relay health pass. All **29 active native/browser artifacts** match local sizes and SHA-256 hashes. Existing 2.48 clients have approximately 4.02 MB Linux/macOS patches or 10.23 MB Android patches; older compatible clients use verified full packs. Windows remains a full download.

Publication evidence: `build/b80-qa/{published,deploy-native,deploy-web-switch,web-staged-verify,live-check}.log`. Final public Chromium / RTX 5060 launch reached the Greenville Cup lobby and Swamp Rabbit Sprint through the live HTTPS site. Real movement, hop and return-to-trail input checks completed with no JavaScript/GDScript or missing-resource errors. Cross-origin isolation and threads were enabled, both audio worklets loaded, and audio ran at 48 kHz with a nonzero signal before device mute. Evidence: `build/b80-qa/browser-public/`.

The final public test browser closed normally. No temporary test server or game window remains open. Existing user work and historical releases remain intact; no commit or push was performed. Windows, macOS and Android hardware gameplay is not directly exercised; their exports and package checks are required. Native captures are not a frame-rate guarantee. Browser lighting and terrain differ from native Vulkan. No commit or push is part of this release.
