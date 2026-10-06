# Gameplay and save slots — version 2.2.0

This update builds on the existing uncommitted story overhaul. No changes were committed and no Steam Deck installation was attempted. The older handoff remains useful historical evidence; the new packages are in `build/b16-release/`.

## Native gameplay

- Six independent game slots. Each is permanently Story or Free Play. New Game selects an empty slot; Game Slots resumes existing games. The original `user://save.json` is preserved and copied into slot 1 during migration. Occupied slots cannot be overwritten by the creation path. Settings remain shared; wallet, ownership, story and home progress remain in each slot. Switching slots reloads the world. The slot-switch regression exercises live autoloads across that transition.
- New Story games begin beside Mike. The opening shift provides a loaner bike immediately and carries all three pizzas in one batch, removing repeated pickup trips. Slots save the player’s outdoor position; saving inside a home retains its exterior return point.
- Current mission on the pause menu and an on-screen mission card during outdoor Story gameplay: task, chapter step, camera-relative direction, distance and map binding. Delivery instructions distinguish pickup from carrying the item. The existing gold map targets remain available through a Mission map button.
- One tabbed pause layout for desktop, Deck and touch: Game, World, Display, Sound and Controls. Desktop uses normal UI density and two columns of Game actions. The Game page fits at 1280×800 without scrolling in the native layout test. Quit to title requires confirmation, with Keep playing focused first. Explicit focus neighbors keep navigation inside the current modal.
- Actions replace the dedicated reading control. Keyboard B/H, D-pad right/L3, the touch Actions icon and the pause menu open categories. Reading has a book prop and skeletal animation, with no pages or prose. The book prose was removed from the shared catalog.
- 21 activities: reading, hammock, coffee, lying on grass, napping, laptop, knitting, gardening, jumping rope, fishing, cooking, singing, ice skating, photography, yoga, dancing, petting a dog or home cat, greeting a baby in a stroller, stretching and waving. Activities use existing poses plus generated skeletal clips and small procedural props. They are not a new motion-capture animation set. Context checks restrict lawns/gardening to parks, fishing to nearby water, cooking/cats to appropriate homes, dogs/strollers to nearby crowd members, and skating to a visible Ice on Main rink. Photography opens the existing photo camera; skating uses the existing skating controls. Movement/Use cancels poses and cleans up props.
- Hammocks neither skip an hour nor enter accelerated watch time. Other bench watching retains its existing behavior.
- Sprint exhaustion requires recovery to half stamina before another boost, including swimming. Free Play retains unlimited sprint.
- BCycle lends e-bikes without an expiry; rental entitlement persists in the slot and survives reward/vehicle refreshes. Returning at a station removes the rental entitlement while preserving owned rides.
- Controller toast instructions translate F to X, including Honor Tower. Existing HUD interaction keycaps still choose the input-specific icon.
- First chapter completions grant, in order: bike, skates, e-bike, cargo bike, scooter and trishaw. Existing currency rewards and finale outfit remain. A completion panel celebrates the reward and offers equipping it or opening the vehicle store. First completions also store friendship progress and mark the NPC as a Friend in dialogue. Repeat pizza shifts still pay without duplicating first-completion friendship rewards.

## Performance and geometry boundaries

Landmark display names are cached instead of repeatedly reading/parsing the full landmark JSON for mission descriptions. Benchmark JSON now retains per-second GPU/render CPU timing, node/object counts, subsystem spans and position alongside draw/primitive maxima. All four launch caches were rebuilt for version 2.2.0 and verified through reconstruction: 93,195,245 bytes before compaction, 57,491,443 after.

The Falls audit completed 2,577 samples and four physical drops with zero offenders (`build/b16-qa/falls.json`). This does not certify the whole map. The city contact checker now accepts explicit source/report paths and a cluster limit, validates that its retest input is complete, and records collider/classification fields. A nine-cluster physical probe against the previous residual report is in `build/b16-qa/city-contacts.json`; those large vertical differences still need per-surface interpretation. No broad invisible platforms were added to conceal them. The initial probe output predates the added collider/classification fields.

No new real-device FPS result is claimed. Deck is still away from the LAN; no Android phone or Mac was available. The richer timing capture is ready for the next matching Basic/Low hardware route. Cold cache-building timings are not steady gameplay FPS. Godot's headless teardown reports resource/RID leak warnings in several diagnostic runs; script errors and assertion failures were checked separately.

## Validation

Evidence lives in `build/b16-qa/`:

- `gameplay-final.log`: slot migration/isolation, occupied-slot protection, modal focus, immutable modes, pause tabs and Deck layout fit, quit confirmation, action cancellation, animation-only reading, contextual restrictions, hammock time, stamina recovery, persistent/returnable BCycle rental; zero failures.
- `slot-reload-final.log`: actual scene reload into another slot, Free Play mode, isolated wallet and functioning autoloads; pass with no script errors. This caught and fixed a transient player lookup during scene removal.
- `story-persist.log`: all six chapters, prerequisites, deliveries, saved money and carried pizza batches, each new vehicle and friendship award, repeated pizza shifts, store ownership, parade requirements and concert scoring/cancellation; pass.
- `lifestyle.log`: home ownership, indoor movement, furniture/refunds, cafe, animation-only reading and saved ownership; pass.
- Content validation, 84/84 browser story checks, 69/69 browser shop checks, Node-based web lifestyle checks and production web compilation pass. Shared web fixes cover removing book prose, animation-only reading, basic Actions entry, immutable mode UI, six save slots, sprint recovery, open-ended rentals, hammock timing and chapter vehicle rewards. The full 21-activity selector and native mission/pause presentation are native features; the browser is not claimed to have full parity.

## Packages

The release builder is `tools/build_b16_release.py`. Android is made from a fresh staging copy, with phone texture/mesh compression and the preserved 214.601-second concert track. Version is 2.2.0, Android version code 9. Linux includes the existing Deck launch scripts and preserves the installed shortcut's naming conventions. macOS is an ad-hoc signed application archive, not notarized or verified on a Mac.

The package builder validates the bootstrap manifest, Android signatures, asset inventory, dependency closure, required assets, Linux launch, archive CRCs and SHA-256 checksums. Final packaging completed successfully. Android signatures v2/v3, 16 KB ZIP alignment, source JSON equality, 4,021 scene roots / 4,346 dependency resources, Linux required-asset checks and launch smoke test, and macOS universal architecture/CRC checks passed. The Android manifest identifies 2.2.0 (9), arm64, target API 36; aapt2 also emits an optional themed-icon resource warning from the export template.

Final artifacts (full hashes in `build/b16-release/SHA256SUMS`):

- `build/b16-release/swamp_rabbit_surfers-2.2.0-linux.tar.gz` — 339.1 MiB.
- `build/b16-release/android/swamp_rabbit_surfers-2.2.0.apk` — 276.6 MiB.
- `build/b16-release/macos/swamp_rabbit_surfers-2.2.0-macos.zip` — 371.3 MiB.

Removed the superseded b14, b15 and story-overhaul release directories (5.78 GiB allocated), plus three disposable Android staging copies (12.59 GiB on `/tmp` tmpfs). Source files, personal saves/settings and historical QA reports were retained. Cleanup inventory: `build/b16-qa/cleanup.json`.

Browser integration limitation: the broader `check_web_lifestyle.py` run timed out while entering Old Europe after travel, before reaching the reading assertions (`web-lifestyle-browser.log`). It is not counted as a passing full browser playthrough. The focused real-browser reading/slot regression passed: animation without prose, Escape restoring movement, and isolated Story/Free Play wallets (`browser-focused.log`).
