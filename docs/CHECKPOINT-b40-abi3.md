# b40 ABI3 checkpoint: one forced reinstall (ABI 3), launch banner, pack trims, app icon

Owner: ABI3. Nothing committed, nothing published. Bennett (2026-10-07): the game is in testing, so every player does one
full reinstall now. Everything that needed an ABI bump goes into ABI 3 at once.

## 1. Design (written before coding)

### What the ABI-2 bootstrap (updater.gd at 639b115, in every installed launcher) does with a manifest
- It fetches only `BASE + "stable.json"` (fixed path), body limit 128 KiB, no redirects.
- `verify_envelope`: the RSA signature over `payload`, then `schema == 1`, a valid `version`, `platforms` is a Dictionary.
  **Unknown payload fields are ignored** (never read), so new fields can be added to a legacy manifest safely.
- `compatible`: `abi == 2` and the exact engine string. A mismatch only sets the status line "This release needs a newer
  app…" inside Settings → Game updates. It shows nothing at the title. So an ABI-3 manifest at stable.json would leave
  every ABI-2 player stuck with no visible explanation.
- Its content-side patcher.gd (ships in the pack) reads `update.envelope` after each check. That is the hook the farewell
  release uses.

### Manifests per ABI (channel files)
- `stable.json` stays the **ABI-2 channel forever** (only ABI-2 payloads). After 2.19.1 it is only re-signed, never
  moved to a new ABI.
- ABI ≥ 3 clients fetch `stable-abi<N>.json` (`stable-abi3.json` now). `publish_updates.py` writes the channel of the
  ABI it publishes and keeps per-ABI monotonic versions, immutable `releases/<version>/` and `abi-<N>.json` boundaries.
- No patches cross an ABI (the publisher already pairs only the same abi + engine): everyone's first ABI-3 download is
  the full pack.

### New signed manifest fields (schema stays 1; old clients ignore them)
- `installer_abi` (int): the ABI of the newest installer. `installers` ({platform: url}): the newest installers
  (Windows: its zip).
- `message` (optional, inside the signed payload):
  `{id, text (≤ 400 chars, plain text), severity: info|warning|critical, url?, urls?: {platform: url}, link_label?,
  min_version?, max_version?, abis?: [int], platforms?: [str]}`. Targeting is checked against the running content
  version, the client ABI and the platform. URLs must be `https://`.
- When publishing ABI N, the publisher **re-signs every older channel** (stable.json for ABI 2, stable-abi<K>.json for
  3 ≤ K < N) with `installer_abi = N`, `installers` and a default "needs a fresh install" message. The version is unchanged,
  so old clients stay "up to date". `--set-message` re-signs one channel with a custom message without a release.

### Launch banner (ABI-3 bootstrap, game/update/updater.gd)
- The bootstrap owns it, so it works even when the content can't be used. It is shown from a **signature-only** check
  (`verified_payload`): an ABI, engine or schema mismatch still shows the message.
- Sources: the signed `message`; a built-in "new installer" banner when `installer_abi > ABI` (forward compat), or when
  the channel payload's own `abi` differs; and the local launch-failure banner (below). The last verified channel envelope
  is cached (`user://updates3/channel.json`), so the banner also shows offline at the next launch.
- Where: on the title (a child of the title Control, so ControllerUI's focus cycle reaches it with the pad / keyboard and
  touch can tap it) or on the launcher's download screen (top of the panel). Hidden during gameplay; never pauses.
- Buttons: the link ("Download" / link_label; OS.shell_open), Repair / Try again (launch-failure banner) and Dismiss.
  info / warning dismissals persist per message id; critical returns at the next launch.

### Fixes that needed the ABI bump
- **No silent rollback.** A trial marker (`starting`, now JSON `{version, sha256, tries}`) that survives to the next
  launch no longer deletes the new pack. With a previous verified pack: that one runs, the failed selection is kept in
  `failed.json` (its pack is protected from clean-up), and the banner offers **Try <version> again**, **Repair game
  data** and Dismiss. With no previous pack (the first download on a thin launcher, typically Android killing the app
  during the first world build): retry once automatically, then keep it and show the banner on the launcher screen.
- **New user dir** `user://updates3/`. On the first ABI-3 launch the ABI-2 packs in `user://updates2/` (64-hex .pck/.zip,
  active/previous.json, partials) are deleted (hundreds of MB on phones). Slots, settings and caches are untouched.
- **Class registry guard dropped for ABI ≥ 3.** Tested with the real 4.7.2 release binary: `load_resource_pack` refreshes
  the global class list, so a class added, moved or rebased in a content update resolves (fixture in check_updater).
  The publisher records `abi-3-classes.json` for information only.
- **Windows** stays a plain zip (no downloads), but `platform_id()` now knows `windows`, so it reads the channel and shows
  messages and "version X is out" banners.
- **Boot splash** `res://ui/loading/b40_unity.png`, and the thin launcher now keeps the splash image (it was blanked).
- **New app icon** (rabbit, main's pick) via `tools/apply_app_icon.py`.

### Telling ABI-2 players (2.19.1 farewell, content-only under ABI 2)
- Built from a snapshot of the exact 2.19.0 inputs (`/mnt/data_pool/srs-scratch/b40/abi3/farewell/`, ABI-2 updater,
  launcher, project.godot and tools; only the version and patcher.gd change), with the old tools, so its boundary equals
  abi-2.json.
- Its patcher.gd shows a title banner from the stable.json payload (`message`, or `installer_abi > 2` + `installers`),
  with a per-platform link (Android = the new APK), Dismiss, and keyboard / pad / touch support. It caches the envelope for
  offline launches. Its notes say to install the new app.

## 2. What changed (all uncommitted)

### ABI-3 bootstrap: game/update/updater.gd
- `ABI := 3`, `DIR := user://updates3/`, channel `stable-abi3.json` (`channel_name()`).
- `platform_id()` knows `windows`. `updatable()` is linux / macos / android only. Windows still downloads nothing, but it reads the channel and gets the banner ("2.x is out", messages).
- `clean_legacy()` deletes only the ABI-2 update files in `user://updates2/`: 64-hex packs, active/previous.json, the trial marker and partial downloads. Then it removes the folder if it's empty.
- `verified_payload()` checks the signature only. `verify_envelope()` adds the schema / version / platforms checks on top. Every signature-verified channel is cached in `updates3/channel.json`.
- Failed launch (`_failed_launch`): the trial marker is JSON `{version, sha256, tries}`.
  - With a previous pack: the previous pack runs, the new selection moves to `failed.json`, and its pack is kept.
  - With no previous pack: one automatic retry, then `failed.json` (bundled game, or the launcher screen on thin installs).
  - `clean_packs` keeps the active, previous and failed packs.
  - `retry_failed()` reselects the kept pack.
  - A newer verified download, or Restore, clears `failed.json`.
- `launch_issue` gives the content a reason code: rollback / failed / retry / incomplete / load_failed / incompatible. The content no longer has to parse the notice text.
- Banner: `message_spec`, `installer_spec` and `launch_spec` feed `banner_specs()`, and `_place_banner()` runs every 0.25 s.
  - Host: the update panel's column when it's open (under the heading). Otherwise the title Control when it's on screen. The launcher shows it only on its panel.
  - Placement: top-right at 50 % width (340–640 px), or full width along the bottom on screens narrower than 1000 px.
  - Buttons: Link (`OS.shell_open`, https only), Try `<version>` again, Repair game data (`request_repair()` opens Game updates and the patcher focuses Repair), and Dismiss.
  - info / warning dismissals persist in `dismissed.json`. A critical banner comes back at the next launch.
  - Text is a plain Label (no BBCode), capped at 400 characters.
- Unchanged from ABI 2: download, verify, atomic activation, restore, the panel, HTTP limits.

### Content: game/update/patcher.gd
- `auto_offer` comes from `launch_issue` / `failed_version`. `wants_repair()` also honours `repair_requested`.
- The title no longer auto-opens Settings → Game updates; the banner replaces that.
- The Windows check uses `update.updatable()`.

### Other changes
- **game/project.godot:** version 2.20.0, `boot_splash/image="res://ui/loading/b40_unity.png"`. `ui/loading/b9_unity_ultra.png` and its `.import` are deleted; grep found nothing else referencing them (only assets-src/render_b9_loading.py, which renders it).
- **game/export_presets.cfg:**
  - Android version/code 34, name 2.20.0.
  - All six presets add excludes: the Codex NPC bodies the kit replaces, the unused Codex rider files, the old music fragments, `ui/loading/b9_*` and the stale `tmp3_*` import (see §3).
- **tools/build_small_launchers.py:** the launcher keeps the boot splash. It copies the image and its `.import` into the launcher stage, where ABI 2 blanked it.
- **tools/publish_updates.py:**
  - Per-ABI channel files and per-channel monotonic versions.
  - `installer_abi` / `installers` / optional `message` (`--message-text/-id/-severity/-url/-urls/-link-label/-abis/-platforms/-min-version/-max-version`).
  - After an ABI-N publish, `resign_channel()` re-signs every older channel (2..N-1) with the fresh-install banner. `--legacy-message-text` overrides its text.
  - `--set-message --channel-abi K` re-signs one channel with no release; `--clear-message` removes the message.
  - The class-registry guard asserts only for ABI ≤ 2. From ABI 3 it prints the change and records `abi-3-classes.json`.
  - The index page tells 2.19 players to install over their app.
- **tools/check_updater.py:** reads ABI and channel from updater.gd, plus the new ABI-3 scenarios (§4). `--published` now also validates every channel file. It checks that `stable.json` is still a signed schema-1, abi-2 manifest the 2.19.0 bootstrap accepts, and that `stable-abi<N>.json` carries abi N.
- **tools/smoke/mod_title_ui.gd:** +4 checks on the real title (§4).
- **tools/apply_app_icon.py (new):** `python3 tools/apply_app_icon.py <candidate dir> [--dry-run]`.
  - It validates the four PNGs: sizes, alpha on the adaptive layers, presets still naming the files.
  - Then it writes game/icon.png and icon_{fg,bg,mono}_432.png.
  - **Applied: build/b40/art/icons/rabbit** (main's pick). The previous icons are backed up in /mnt/data_pool/srs-scratch/b40/abi3/icon_before/.
  - Every preset uses the project icon: macOS/Windows have no `application/icon` override, and Android uses `launcher_icons/*`. The icon reaches players only through new installers.
- **Farewell snapshot** (/mnt/data_pool/srs-scratch/b40/abi3/farewell/, exact 639b115 inputs including ignored assets):
  - version 2.19.1, Android code 33.
  - `game/update/patcher.gd` = 2.19.0 patcher + farewell banner (`farewell_tick`). It reads `message` / `installer_abi` / `installers` from the signed stable.json, caches it as `updates2/farewell_channel.json`, shows on the title or the update panel, and offers a per-platform Download plus Dismiss (critical: session only).
  - Its updater.gd, launcher, tools and boundary are untouched.

## 3. Pack trims and the 441 → 574 MB growth

**Why 2.19 grew:** I compared the published 2.18.0 and 2.19.0 linux pcks file by file. Almost all of the +133 MB is
**CANOPY's new impostor atlases**, `assets/v2/foliage/canopy/*_impostor{,_normal}.png`:
- 42 textures at 2048×1024, s3tc with mipmaps, 2.8 MB each: **+119 MB**.
- The old v2 photo impostors stay excluded. The atlases are used (impostor.gdshader samples albedo and normals), so this is real
  content, not an accident.
- The rest: music_b40 +5.9, the char kit +6.8, the b40 loading stills +4.1 MB.
- No duplicates, no uncompressed audio and no scratch files.
- **Option (art call, not done):** halving those atlases to 1024×512 frames would save about 88 MB on desktop and a similar
  share on Android.

**Exclusions added to every export preset:**
- **Codex NPC bodies the kit replaces:** `assets/v2/npc/{average*,slim*,athletic*,child*,elder*,npc_atlas_layout.json,life_catalog.json}`.
  - **Kept:** `sturdy*` and `npc_atlas_albedo.png`. The kit has no sturdy body, so `content.gd npc_glb()` still loads the Codex
    sturdy glbs for six residents, about 25 % of crowd adults and every fourth event-cast slot.
- **Unused Codex rider files:** `assets/v2/rider/{rider_cycling*,rider_furman*,rider_helmet_*,rider_wardrobe_*,*_layout.json,rider_{casual,jogger,skater}_lod1.glb}`.
  - **Kept:** `life_catalog.json` (the wardrobe data), `rider_casual_orm.png` (a sturdy texture and texture_alias target),
    `rider_casual.glb` (compact_main.gd preloads it), and `rider_jogger.glb` / `rider_skater.glb` (`crowd.gd:1382` checks they
    exist to pick jogger / skater outfits).
- **Old music fragments:** `assets/v2/audio/music/{trail_*,downtown_*,night_*,dawn_*,rain_*,winter_*}`.
  - With `SCORE_B40 = true`, only `festival_D_*` (festival on Main), `layer_music_box` (December) and `layer_brushes` still play.
    music.gd drops manifest entries whose file is missing.
  - **Flipping `SCORE_B40` back now means silence outside festivals**, so restore these excludes if the old score is ever wanted.
- **Other excludes:** `ui/loading/b9_*` and a stale `tmp3_*` import.

**Result (snapshot build, §4):**

| Pack | Before | After | Change |
|---|---|---|---|
| Linux / macOS content | 573.7 MB | 508.2 MB | −65.4 MB |
| Android content | 279.5 MB | 253.0 MB | −26.5 MB |
| APK | 31.7 MB | 32.4 MB | +0.7 MB (the splash) |

**Not done (outside my files; needs CHAR / main):**
- Removing the flag-back code paths entirely: content.gd sturdy fallback and `_dress`, the player.gd Codex branches, the crowd.gd
  `_rider` loop and `RIDER` checks, compact_main.gd.
- Building a kit `sturdy` body. Doing that would let the rest of `assets/v2/npc` and `assets/v2/rider` go (about 4 MB more after
  import). The Explore agent's file:line list is in this round's transcript; the key lines are content.gd:586-593 and crowd.gd:1382 / 1294-1297.

## 4. Verification
- **check_updater:** `XDG_DATA_HOME=<data_pool tmp> python3 tools/check_updater.py` → **UPDATER PASS (ABI 3, channel
  stable-abi3.json)**. It uses the real 4.7.2 release binary. The new scenarios:
  - **Legacy cleanup:** ABI-2 `updates2/` packs and json are deleted on first launch; other files are kept.
  - **New class_name:** an update adds a class the bundled registry never had, and marker.gd resolves it after the mount.
  - **Rollback, no previous pack:**
    1. A failed launch retries automatically (`ISSUE retry`).
    2. A second failure runs the bundled game with `ISSUE failed`. The pack is **kept** with `failed.json`, and the banner says
       "did not reach the title" with Try again.
    3. Try again reselects the pack, and the next launch is 2.3.1.
  - **Rollback with a previous pack:** the previous pack runs. The banner `launch:2.3.3:rollback` offers Repair and Try again,
    the new pack file is kept, `wants_repair()` is true, and Try again brings 2.3.3 back.
  - **Signed messages:**
    - per-platform link;
    - an info dismissal persists;
    - `abis:[2]` is not shown to ABI 3;
    - a warning with an `http://` url shows no link;
    - **an ABI+1 release shows the critical fresh-install banner**, together with the "needs a newer app" status;
    - a dismissed critical banner returns next launch, from the offline cache;
    - `installer_abi` above ours on a usable channel shows the banner;
    - a forged message is rejected and nothing is shown.
  - **Legacy client:**
    - the real 2.19.0 updater.gd (`git show 639b115`) plus the 2.19.1 farewell patcher;
    - a stable.json with `installer_abi` / `installers` / `message` still verifies, downloads and activates;
    - the farewell banner "needs a fresh install" shows with Link,Dismiss, and is cached offline.
  - All the earlier scenarios still pass: patches, repair, cancel, hash, tamper and timeout.
  - Log: /mnt/data_pool/srs-scratch/b40/abi3/logs/check1.log.
- **check_updater --published:** PASS on the live 2.19.0. It now validates the channel files too:
  `PUBLISHED_CHANNEL OK stable.json: 2.19.0 abi 2`.
  - Side note for main: 2.19.0 lists **no patches** on any platform (`patch from []`), so every 2.17 / 2.18 player downloaded the full pack.
- **Smoke:** `tools/smoke/run_smoke.sh` → **SMOKE SUITE PASS, 16 modules, 216 s** (before the title check was added). Then
  `--only=title_ui` → PASS with 33 checks, including 4 new ones:
  - the banner sits inside the title Control, on screen at 1280×800 (616,20 640×99);
  - it is clear of the menu column;
  - Link and Dismiss are in ControllerUI's focus cycle;
  - Dismiss removes it.
  - The script uses its own /tmp XDG dirs; I didn't change that.
- **Builds (snapshots; the main tree has POLISH2's in-progress world_builder.gd):**
  - **2.20.0 / ABI 3:** /mnt/data_pool/srs-scratch/b40/abi3/abi3root/ is the current tree with HEAD's world_builder.gd and
    check_b40_canopy_cam.gd. `build_release.py --build b41` and `build_small_launchers.py --build b41` both PASS: pack checks,
    check_pack_required, check_pack_load, Windows PE.
    - Icons verified in the outputs: the APK's xxxhdpi icon, foreground, background (pine) and monochrome (rabbit silhouette);
      the macOS icon.icns; the Windows exe ICON resource.
    - The launcher pck and APK carry `ui/loading/b40_unity.png`, and project.binary names it as the boot splash.
    - The built Linux thin launcher runs headless with no script errors, deletes a planted `updates2/` pack and creates `updates3/`.
  - **Pre-existing bug fixed:** build_small_launchers copied only icon.png. **Every thin APK since 2.3 shipped Godot's default
    blue adaptive background and the Godot-logo monochrome icon** (confirmed in the 2.19.0 APK). It now copies every icon the
    presets name.
  - **2.19.1 / ABI 2:** /mnt/data_pool/srs-scratch/b40/abi3/farewell/, built with its own tools as `--build b401`: PASS,
    SHA256SUMS OK.
    - A dry run of publish_updates' boundary computation gives **BOUNDARY MATCH** with the live abi-2.json, and provenance is unchanged.
    - Packs: linux / macos 573,680,576 B, android 279,544,504 B. **This build is ready to publish as-is** (step 2).
  - Both snapshot roots got `git init` plus the repo's tracked game/data and game/assets files in the index, because
    check_pack_required lists ignored files through git. Logs: /mnt/data_pool/srs-scratch/b40/abi3/logs/build_b41b.log and build_b401.log.
- Not run: device tests (no Android / Mac hardware run) and Mac stills. The banner is plain UI on the title; it has no art.
- `game/update/*.gd` pass `--check-only`, the fixture and the real title smoke.

## Files needing a rebake
None from me. The 2.20.0 release build must still wait for POLISH2's world_builder.gd and its rebake (main knows).

## Open issues
- **Real 2.20.0 build:** main builds it in the main tree after POLISH2 (step 1). The snapshot only proves the pipeline. Check
  that `game/icon*.png` (rabbit) and my export_presets / project.godot edits are still in place.
- **Players who stay on 2.19.0 or older** never see a title banner: their content can't read messages. They only see "needs a
  newer app" if they open Game updates after 2.20 ships. The 2.19.1 notes tell them to reinstall.
- The banner's Repair button, pressed while the update screen is already open, only sets `repair_requested`. Focus goes to
  Repair the next time the screen opens.
- Windows has no hardware test. It now fetches stable-abi3.json for the banner, which is harmless if offline.
- The flag-back fallbacks (char kit, SCORE_B40) are now partly unpacked, as described in §3.

## Invented mechanics
- None in gameplay. These are new updater behaviours:
  - the launch banner (Download / Try again / Repair / Dismiss);
  - one automatic retry of a first download that didn't reach the title;
  - critical banners return every launch;
  - Windows shows "version X is out".

## 5. Publish steps (main; after POLISH2's rebake and Bennett's go). ORDER MATTERS.

**Why 2.19.1 goes first:** the old (ABI-2) publish tool rewrites stable.json without banner fields. The 2.20.0 publish then
re-signs stable.json with them. If the order is reversed, run step 4's `--set-message` afterwards.

1. **2.20.0 (ABI 3), build in the main tree** once world_builder.gd and the launch caches are final:
   `python3 tools/build_release.py --build b41 && python3 tools/build_small_launchers.py --build b41`
   - Then check: `XDG_DATA_HOME=$(mktemp -d /mnt/data_pool/srs-scratch/xdg.XXXX) python3 tools/check_updater.py` → UPDATER PASS (ABI 3).
     It needs the farewell patcher at its snapshot path, or `SRS_FAREWELL_PATCHER=`.
   - `tools/smoke/run_smoke.sh` → PASS.
   - Android code 34. If anything else needs a bump, keep it above 33.
2. **2.19.1 farewell (ABI 2), from the snapshot root with its OWN tools.** Its boundary equals abi-2.json:
   ```
   cd /mnt/data_pool/srs-scratch/b40/abi3/farewell
   python3 tools/build_release.py --build b401 && python3 tools/build_small_launchers.py --build b401   # already built (see §4); skip if build/b401-release exists
   python3 tools/publish_updates.py --build b401 --notes '2.19.1: last update for this app. Install the new Swamp Rabbit Surfers 2.20 from bmeares.com/greenville/update (over this one; slots are kept).'
   ```
   - This publishes releases/2.19.1/ and stable.json (abi 2), with patches from 2.17–2.19 (2.19.0 → 2.19.1 is tiny).
   - index.html briefly lists the 2.19.1 launchers until step 3.
3. **2.20.0 publish, from the main tree** (new tool):
   ```
   cd /home/bmeares/projects/swamp-rabbit-surfers
   python3 tools/publish_updates.py --build b41 --notes '2.20: new installer (one-time fresh install), new app icon, launch messages, safer updates, smaller download.'
   ```
   - Writes releases/2.20.0/, abi-3.json, abi-3-classes.json and **stable-abi3.json**, and refreshes index.html with the 2.20.0 installers.
   - Then **re-signs stable.json** (still 2.19.1, abi 2) with `installer_abi: 3`, `installers` (android = releases/2.20.0/swamp_rabbit_surfers-2.20.0.apk, linux tar.gz, macos zip, windows zip) and the critical message `fresh-install-abi3`:
     "A new version of Swamp Rabbit Surfers needs a fresh install. Download it and install it over this one (your slots are kept), then open it."
   - Look for `RESIGNED stable.json` in the output.
4. **Optional, any time later** (re-signs only, no release), e.g. to change the legacy text or links:
   `python3 tools/publish_updates.py --set-message --channel-abi 2 --message-id fresh-install-abi3b --message-severity critical --message-text '...' --message-url https://bmeares.com/greenville/update/ --message-urls android=https://...apk,linux=...,macos=...`
   - Use `--channel-abi 3` to talk to ABI-3 players later.
   - `--clear-message` removes the message.
5. **Verify:**
   - `python3 tools/check_updater.py --published`: every 2.20.0 / 2.19.1 patch rebuilds exactly.
   - `PUBLISHED_CHANNEL OK stable.json: 2.19.1 abi 2 installer_abi 3 message fresh-install-abi3`.
   - `PUBLISHED_CHANNEL OK stable-abi3.json: 2.20.0 abi 3`.
   - `curl -sI` the APK, the tar.gz and both channel files.
6. **Player flow:**
   - ABI-2 players update in-game to 2.19.1 as usual (a small patch from 2.17–2.19). From then on the title shows the critical banner with a Download link (Android → the 2.20.0 APK), every launch.
   - They install 2.20.0 over the old app (same package and key). On first launch, `user://updates2/` packs are deleted and the full 2.20.0 pack downloads.
   - Players who never update past 2.19.0 only see "needs a newer app" in Game updates. The 2.19.1 notes also say to install the new app.
