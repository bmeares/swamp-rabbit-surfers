# 2.3.0 / b18 — in-game updates and guidance polish

## Player flow

Install 2.3.0 once from **https://bmeares.com/greenville/update/**. It introduces the update loader; earlier builds cannot update themselves retroactively. Android installs over the existing app with the same package/signing identity. On Linux/Steam Deck, extract the complete release into the existing game folder to preserve the Steam shortcut. Saves remain in the existing user-data folder.

The title screen checks the stable channel in the background and flags available content beside Settings. Open **Settings → Game updates**, or **Pause → Game updates**, to read notes, download, monitor progress or cancel. Downloads do not interrupt play if the screen is closed. Close and reopen the app to apply a verified download. No application reinstall is needed for compatible gameplay, script and asset changes.

The update screen also offers **Restore bundled game**, applied on the next launch. A launch that fails to reach the title screen leaves a trial marker; the next launch restores the bundled game automatically. This does not detect every possible gameplay crash after reaching the title screen. A Linux diagnostic launch may additionally use `-- --safe-updates`. Slots, screenshots and world caches are outside the update cleanup directory.

## Implementation and release boundary

- `game/update/updater.gd` is the **first autoload**. Its `_init()` verifies and mounts a resource pack before the other autoloads/main scene preload game code. Signed manifests carry version, platform artifact, exact engine version and native ABI.
- HTTPS, an embedded RSA public key, signed manifest payloads, exact download lengths and SHA-256 hashes protect activation. Invalid signatures, incompatible releases, missing/corrupt packs and canceled downloads keep the installed game usable. Activation selects a content-addressed pack using an atomic metadata rename. Hash verification of a download runs on a worker thread.
- Linux/macOS receive their own exported PCK. Android receives the APK's `assets/` tree as a resource ZIP, preserving its mobile import variants. No executable is downloaded into Android's application directory. Android Internet permission is now enabled; the prior APK had no Internet permission.
- The first autoload, initial ProjectSettings, engine and native libraries cannot be replaced by an ordinary content update. Those changes require a new ABI and installer. The publisher records the ABI boundary and refuses later publication with changed bootstrap/native inputs under the same ABI. It also checks bootstrap/project/export-setting provenance against current source and validates package checksums.
- Full content packs are downloaded, not binary deltas. Expect roughly a few hundred MB and additional free storage. Superseded update packs are cleaned at a subsequent launch. Recovery returns to the bundled release, not an arbitrary previous downloaded version.
- The signing private key is outside the repository and HTTP root, in the publishing account's private configuration directory with mode 0600. Only its public key is packaged. Back up the private key securely; replacing the trust root requires an installer upgrade.

This uses Godot's documented [early resource-pack mounting](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html) and [Crypto signature verification](https://docs.godotengine.org/en/stable/classes/class_crypto.html).

## Hosting and subsequent releases

Content is stored in `/mnt/data_pool/greenville/update/`, served by `/etc/nginx/greenville.update.conf`, included from the existing Greenville HTTPS locations file. Only GET/HEAD are allowed; directory listings are disabled. `stable.json` requires revalidation. Release directories are immutable; the manifest is replaced last after complete artifacts are in place. Other Greenville locations retain their existing configuration.

For future compatible releases:

1. Increment `application/config/version` and Android version metadata. Implement and validate changes. If geometry inputs change, rebuild launch caches; otherwise `tools/rekey_launch_cache.py OLD NEW` verifies identical geometry inputs before carrying the caches forward.
2. Run `python tools/build_release.py --build bNN`. Keep the signing environment local; do not copy credentials into source or HTTP directories.
3. Run the relevant gameplay/update tests. `python tools/check_updater.py` exercises a temporary exported fixture using a release executable and a temporary signing key/server. Its loopback HTTP fixture does not change the production HTTPS URL or trust root.
4. Run `python tools/publish_updates.py --build bNN --notes 'Player-facing release notes'`. This verifies release hashes, checks source provenance and ABI compatibility, copies installers and platform content into the data pool, signs the manifest and atomically selects it.
5. Check the public HTTPS manifest and downloads before removing superseded local build staging. `tools/install_update_nginx.sh` installs the route once; it is not needed for each release.

A failed publication before manifest replacement leaves clients on the previous release. Do not reuse an existing release version. The current updater checks for newer content automatically but downloads only when the player chooses to do so.

## Quality pass

- Added a gold destination indicator that stays within the viewport when the current mission is off screen, with distance and direction. It indicates a destination, not a pathfinding route through obstacles.
- Mission guidance now hides behind gameplay menus; nearby destinations use “Nearby”, and mobile guidance says “Tap Map”.
- Fixed completed repeatable story chapters reappearing as available mission destinations when their repeat-state `done` entry had been cleared. The map now consults permanent story completion, matching the mission text.
- Interior “F for” prompts now switch to “X for” on controllers; the quest-log heading uses D-pad up. Corrected the obsolete touch-controls “Hammock button” description.
- Update controls use touch density and preserve modal controller focus; Deck and portrait layouts were rendered and checked.

## Validation and artifacts

Evidence is in `build/b18-qa/`. **2.3.0 / Android code 11 is built and published** at https://bmeares.com/greenville/update/. The release is stored in `/mnt/data_pool/greenville/update/releases/2.3.0/`; `stable.json` is the signed channel selection. Local installers and checksums are retained in `build/b18-release/`.

- All package checksums passed. APK/macOS archives passed integrity checks; Linux launched from its exported executable. Android resource closure and required-resource checks passed, with v2/v3 signature verification and the same signing certificate as 2.2.1. Android Internet permission is present. The macOS executable contains x86_64 and arm64 slices.
- `public-downloads.json`: all three installers and all three content packs returned HTTP 200; content lengths matched the signed manifest. `public-updater.log`: the game verified the public HTTPS manifest, correctly reported 2.3.0 as current, then downloaded **435,456,524 bytes** in isolated test userdata, verified its hash and selected it atomically. That probe changed only its own test version state, not the public manifest.
- Download sizes: Linux/macOS content approximately **415 MiB**; Android content **247 MiB**. Installers: Linux **339 MiB**, Android **277 MiB**, macOS **371 MiB**.
- Update screenshots use a simulated 2.3.1 offer to inspect the available-update state; the published stable release is 2.3.0.
- After successful publication/checks, superseded local b17 installers, Android staging and the isolated download probe were removed, reclaiming **6,493,184,000 allocated bytes (6.05 GiB)**. QA evidence, current b18 packages, the current web build and hosted release were preserved. See `cleanup.json`.

- `updater-extended.log`: signed download, cancellation, changed preloaded code on next boot, repeated successful boot, simulated failed-boot recovery, modified-signature rejection, corrupted installed pack, manual restore, incompatible ABI rejection, download hash mismatch rejection, and ZIP overlay mounting passed using an isolated **release binary**. No production saves or manifests were touched.
- `guidance-final.log`: next-giver selection, permanent chapter completion, waypoint visibility/bounds, modal hiding and update focus passed. The first headless guidance probe lacked a camera; the final probe explicitly enables the test camera.
- `gameplay.log`: existing gameplay/slots/controller/pause regression passed, including the Deck Game tab fitting without scrolling.
- `story.log`: all six chapters, gates, delivery state, rewards, friendships, repeat shifts, store ownership and parade mode passed.
- `update-ui-touch.log`: Deck/portrait bounds and modal focus containment passed; screenshots retained. These use software OpenGL, not hardware performance measurements.
- `cache-rekey.log`: all eight cache files carried to 2.3.0 with unchanged bytes and matching geometry inputs. The prior district geometry checks remain scoped as documented in the b17 review; this release does not claim a new architectural remodel.

Steam Deck, Android-device and macOS runtime validation remain unavailable locally. macOS is ad-hoc signed, not notarized. Existing Terrain3D/headless teardown warnings remain separate from these functional assertions.
