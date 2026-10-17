# b62 — Recording console, tester fixes and Godot 4.8 beta

Version 2.34.0, Android 54, native ABI 4. Engine and templates are pinned to
Godot 4.8 beta 1, official commit `4d10419ca`, released October 15, 2026.
Official binary/template SHA-512 checksums were verified before installation.
Reviewed the [beta changelog](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-1/)
and the texture streaming implementation at that commit. World impostors,
clouds and surface grain use the new streamed importer (182 images), a 512 MB
desktop / 256 MB mobile budget, and mip levels 0–4. UI images stay resident.
Compatibility rendering retains the engine's full-texture fallback. Near detail
can reach mip zero; four is the coarse initial/distant level.

The beta rejects Terrain3D 1.0.2 bindings that shadow inherited method names.
The [reproducible patch and build instructions](../tools/native/README.md) rename
those bindings and preserve the serialized asset name property. Native libraries
are rebuilt for Linux x86-64, Windows x86-64, Android arm64 and universal macOS.
The new native installer uses updates4, removes incompatible updates2/updates3
packs and retains player slots. Earlier channels receive a signed fresh-install
notice; content packs cannot upgrade an engine in an old executable.

The [initial tester-fix checkpoint](CHECKPOINT-recording-fixes.md) describes the
gameplay and geometry changes in detail: silent sprint/recovery breathing,
grounded Boston delegates, the nearby pizza destination at every difficulty,
Hard's existing 450-second mission clock, Main/Broad overlap repairs, smoother
road joins, stable window normals and antialiased yellow road markings. Startup
uses the worker load gate and serial root-script preloads, compact launch caches,
and bounded optional scenery waits. Linux uses desktop UI defaults unless actual
Deck hardware/environment or an explicit Deck diagnostic flag is detected.

Ctrl+Shift+F10 opens the hidden single-player console; Escape closes it.
`missions`, `mission 1`, `mission 3 2`, `bucks 5000`, `bucks set 1200` and
`goto story:mikes_pizza` support recording. State edits persist, and the first edit
backs up the original slot. Story jumps establish prerequisites, clear later
chapters and reset timers/activity state. Console validation covers rejected
invalid commands and persistence, not just UI appearance.

Desktop archives include Steam artwork, shortcut metadata, installation guidance
and the portable Linux shortcut helper. The user runs that helper with Steam
closed; release packaging itself never edits Steam's profile.

Godot 4.8 validation: **SMOKE SUITE PASS: 21 modules in 271 s**
(`build/smoke/20261017-161741/`). The console passes 18 checks and the focused
playtest fixture passes 17; download metadata and Deck/desktop launch defaults
also pass. Four compact launch caches are rekeyed to 2.34.0 after verifying all
42 geometry source hashes.

An isolated Apple M1 Metal run reaches title at 14.7 seconds and playable Low
world at 91.9 seconds while the universal native build is compiling. It captures
title, gameplay, console and downtown rendering, and restores the player's
profile on exit. This is evidence of successful startup, not an uncontended
performance comparison. The beta emits render-thread `free_rid` diagnostics and
retained-resource shutdown diagnostics without script errors; the captured world
and console render successfully. Evidence: `build/b62-native/`.

Mary's Christmas Parade is replaced by Bike Valet. She stands at (-40.0,-25.4)
on the trail shoulder below the S Main Street bridge; the explicit underpass
surface prevents NPC placement on the road deck. The old quest ID remains for
save compatibility: unfinished legacy activities restart at valet, an old final
conversation proceeds to the new final conversation, and completed chapters stay
complete. Dialogue, cutscenes, guidance and subsequent crew-route references now
describe the valet.

The valet uses a lit 3D diorama with authored bike models, dressed animated people,
numbered/color-coded rack bays, patron tickets, queues and festival scenery.
Players carry one bike through drop-off, matching rack, retrieval and matching
pickup. Patience deadlines, scoring chains and quicker handoffs reward queue
management. Fall for Greenville and Artisphere shifts share the same rules.
Easy/Medium/Hard provide 3/4/6 racks, 4/6/8 customers, goals of 3/5/7 returns and
45/32/22-second patience. Hard arrivals are 4.5 seconds apart. Clocks start only
after visual setup and explicit Start. Keyboard, held stick/D-pad, held touch
arrows, and legal pathfinding for clicked stations are supported. Leaving restores
the rider and world; deferred completion cannot survive a cancelled panel.

At the user's request, an independent subagent reviewed gameplay and models.
Its initial review rejected the flat prototype visuals and identified rack reuse,
touch control and short-viewport issues. These were addressed. Legal movement
tests with no teleports return all 4/6/8 bikes in 40.34/47.30/44.60 simulated
seconds. Actual M1 Metal captures at 1280×800 and 1920×1080 show the integrated
panel with all stations, labels and controls visible, with no script or rendering
errors in that isolated fixture. Cold model/pipeline setup pauses once for 5.8
seconds; the shift timer has not started then. Human difficulty tuning remains
subjective. Review, fixtures, screenshots and logs: `build/b62-valet-review/`.

Steve now has 3/4/4 inputs on Easy/Medium/Hard. Hard increases density using
authored musical onsets at least approximately half a beat apart, and shortens
approach time from five to 3.2 seconds; it never accelerates the music. Chart checks
verify lane balance, onset alignment, spacing and releasable holds. Shop guidance
and Mike's reward conversation explain that buying permanent Gear upgrades is key
to getting around faster through longer sprints and quicker recovery. Active
missions suppress trail fast-travel prompts, the travel menu, map travel buttons,
controller hints and double-click travel. The server checks eligibility too.

Final release gate: **SMOKE SUITE PASS: 21 modules in 205 s**
(`build/smoke/20261017-163750/`). This includes 30 concert/valet runtime assertions,
save migration, Mary's below-deck standing height and suppression of active-mission
travel options. The focused valet suite passes 25 state/control/path checks.
All 8,039 recorded production source/asset hashes match the tested tree.

A final isolated Low Metal run with existing import/shader caches reaches title
at 2,685 ms and playable world at 15,894 ms, then enters Mary's real underpass
location and the Artisphere valet. Player userdata starts empty and is restored
afterward. These cache conditions differ from the first cold run; no direct
speedup ratio is claimed. Evidence: `build/b62-native-final/`.

Full exports and package/dependency checks pass for all four published platforms.
The initial Android export identified missing Build-Tools 36.1.0; installing that
engine requirement resolves it. The release-binary updater suite passes signed
downloads, cancellation, mounting, cumulative patches/fallback, repair, rollback,
failed-boot recovery, legacy installer banners and nonblocking timeout on ABI 4.
Cleanup checks cover both updates2 and updates3 while preserving unrelated files.

An actual exported-app check caught a Godot 4.8 beta1 universal Mac exporter bug:
it selects the opposite debug/release engine slices. The reproducible template
workaround and official source link are in the native build README. Final Mac
archive checks compare both engine Mach-O UUIDs to the official release payloads,
require the release Terrain3D framework, and reject unsealed app-root files.
Workaround metadata lives in the template ZIP comment. An exported universal
release app reaches playable Low world from an empty profile in 64,336 ms,
including cold shader setup, with no extension-load or script failures. This is
separate from the faster editor/import-cache timing above.

Small launchers assemble and Android signing passes. Mac is refreshed from the
same launcher staging tree after the signing-layout correction, with the Steam
assets restored. Linux's archive is refreshed for its current validation README.
Source provenance and archive checksums are refreshed afterward. Steam artwork and
metadata are verified inside all three desktop archives. Publication uses these
final artifacts, not the initial Mac QA archive.

The exact final small Mac installer passes `codesign --verify --deep --strict`
and reaches gameplay with its signature-verified content selection in 74,080 ms.
The installed Linux launcher mounts its signed content and reaches gameplay in
19,497 ms headless. Both tests start with isolated userdata and execute the real
release binaries; no command-line resource-path overrides are used (the Mac
template disables those). Mac restores the player's original profile afterward.
Logs: `build/b62-native-export/` and `/tmp/srs-b62-linux-installed-content.log`.

Published 2.34.0 at https://bmeares.com/greenville/ on signed `stable-abi4.json`.
Production commits `5c08ba0` and `4c425ef` are pushed to main. Public HTTPS
verification checks the ABI-4 signature, byte counts and SHA-256 for all three
content packs and four installers, the landing page's version/notes/downloads,
and both earlier channels' signed fresh-installer notices. All pass
(`build/b62-public-verify.log`, `build/b62-updater-published.log`). This is the
first ABI-4 release, so there are no same-engine patch bases yet; downloads use
verified full content. ABI-2/3 boundary files remain byte-identical and their
channel content versions remain 2.19.1/2.33.0. Mac profile restoration is verified
and the hardware lock is released. All 8,039 production hashes still match after
publication (`build/b62-published-fingerprints.log`).

## Steam artwork packaging correction, October 17

The initial Steam bundler still selected the old AI covers in `assets-src/steam/`.
It now uses only `assets-src/steam/ingame/`, verifies each image against the tracked
provenance manifest, includes a transparent text logo, and retires the old
`cover.png` when restaging an existing download. The Deck installer and download
bundler now share the canonical artwork path and the original helper's
portrait/wide/hero/logo mapping.

The finished b40 compositions were no longer present locally and the test Deck
was unreachable at its recorded address. The original Mac Ultra captures were
available: `steam_hero2_h182.png` from `polish2/mac/final2/` and
`steam_portrait.png` from `polish2/mac/steam1/`. The wide source matches the scene
in the Deck's `steam_art_desktop2.png`. These are recomposed with native Fraunces
title text; the icon is a gameplay crop, so no AI imagery is included in the
Steam folder. The exact b40 composite PNGs are not claimed to be recovered.
`assets-src/steam/build_ingame.py` reproduces the compositions, and
`assets-src/steam/ingame/manifest.json` records capture and output checksums.
PNG sources and outputs follow the source-only repository policy and are backed
up at `/mnt/data_pool/srs-archive/steam-ingame/`.

The three public 2.34.0 desktop archive containers and their SHA256SUMS are
corrected in place, alongside the local staged downloads and portable Steam ZIP.
This is an artwork packaging correction, with no game content or native ABI
change. Before/after archive audits confirm identical non-Steam game files,
executable permissions and ZIP entry compression modes. All signed channel and
boundary manifests, published content packs and the Android installer remain
byte-identical. Every shipped artwork image matches its provenance hash inside
all three desktop archives. The packaging check also covers repeatable Mac and
nested Windows ZIP replacement, removal of the retired AI cover and launch
defaults. Evidence and original installer backups: `build/b62-steam-art/`.
The refreshed public HTTPS verification passes all installer/content hashes,
ABI-4 signature, earlier channel notices and landing-page links
(`build/b62-steam-art/public-verify.log`). Published SHA256SUMS and the Mac
release-engine/sealed-layout check pass as well.
