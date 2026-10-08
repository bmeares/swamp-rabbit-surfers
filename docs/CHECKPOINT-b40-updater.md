# b40 UPDATER checkpoint: skipped versions, integrity, Repair game data

Owner: UPDATER. Nothing committed, nothing published. **No ABI bump and no new installer needed.** game/update/updater.gd (the ABI2 bootstrap), game/launcher/* and tools/build_small_launchers.py are **unchanged**, so the abi-2.json boundary still matches. Everything new ships in the content pack (game/update/patcher.gd), and every launcher already in the field picks it up with 2.19.

## Report: Android missing road textures after skipping updates

### The update transport is not the cause (checked with the real published artifacts)
- **Patch chain:** there is no chain. Each release publishes patches from every compatible older release (the same ABI and engine). Each patch rebuilds the complete new pack from whatever pack is installed. A base with no usable patch (literal data over 64 MiB, or the patch is over 85% of the full pack) gets the full download. For 2.18.0: patches from 2.15, 2.16 and 2.17 on all three platforms; 2.4–2.14 get the verified full download.
- **Reproduced with the real packs:** `python3 tools/check_updater.py --published` applies every 2.18.0 patch to its real base pack from /mnt/data_pool/greenville/update/releases. All 9 rebuild the exact signed 2.18.0 pack, byte for byte (SHA-256 equal). This includes android 2.15→2.18. It takes 16 s.
- **Verification at every stage:**
  - The patch output (download.part) is checked against the manifest's SHA-256 and length on a worker thread before it is renamed. On a mismatch, patcher falls back to the full download.
  - active.json is then replaced atomically.
  - **Every launch re-hashes the whole active pack before mounting it** (updater.gd `_init`, `file_matches`). A mismatch is never mounted.
  - So a partial or failed patch cannot leave a pack that loads with missing resources.
- **Pack contents:** all 2.15 and 2.18 android-content.zip `.import` targets exist: 4,642 and 4,657 targets, 0 missing. surface_atlas (road grain, not VRAM-compressed), road.gdshader and assets/v2/roads/* are all present.
- **Launcher boundary:** the class_name registry is identical in every launcher APK and content pack from 2.4 to 2.18. The project.godot hash and the bootstrap hash still match abi-2.json.

### What it can be instead (not reproducible here: no Android GPU)
1. **Most likely: stale or bad derived world caches in user://cache.**
   - The 2.18 tile cache saves road meshes as `.res` files via ResourceSaver, which reads them back from the GPU. They are reloaded on every later launch. The road look depends on vertex colour and UV2 (marking codes) in those meshes.
   - A bad readback or truncated write on the phone renders roads untextured, and it persists until the next version changes the cache key. It shows up right after updates because each update rebuilds and re-saves the whole set.
   - ROBUST's b40 world2 format (arrays written by a worker) already replaces this path and deletes the world1 sets.
   - Repair (below) now also clears these caches.
   - **Ask ROBUST/main:** have Bennett run Repair after 2.19, or clear app storage → cache, and see if the roads come back. If they do, this cause is confirmed.
2. **Silent rollback** (bootstrap behaviour, cannot change without an ABI bump):
   - If a launch after an update is killed before the title screen (Android kills a backgrounded app during the long first build), the next launch goes back to the previous pack and deletes the new one.
   - The only sign was a notice inside Settings → Game updates, so Bennett may have run old content without knowing.
   - Patcher now opens that screen at the title (see Auto-offer below).
- Requested from Bennett (via main): the version shown in Settings → Game updates on the phone, and any notice text there.

## Fixes / changes
- **game/update/patcher.gd** (content-updatable; added to GameUpdate by main.gd as before):
  - **Repair game data** button: added to the update panel under Cancel. It is a plain Button in the existing focus chain, so keyboard, pad and touch all work, and it uses the panel's touch height.
  - **Step 1, confirm:** the first press shows an explanation and changes the button to "Confirm repair · download all game data again".
  - **Step 2, download:** the second press fetches and verifies the signed stable.json, even when the game is up to date. It then runs the bootstrap's own full download:
    - download.part, then a SHA-256 + length check on the worker thread, then a rename, then an atomic active.json.
    - The installed pack stays in use until the new one is verified.
    - The progress bar is the existing one. Cancel works through the existing Cancel button.
    - Bad hash, cancel or network failure leave the install unchanged, with a clear message.
  - **Cache clearing:** on success it writes `user://updates2/repair_caches`. The next launch's patcher `_ready` (which runs before the world builds) deletes only `user://cache/tiles` and `user://cache/build`. Slots, settings and postcards are untouched.
  - **Full installs** (non-thin, same version as the bundled game) cannot re-download the bundled game. For those, Repair clears the caches and points to the installer page.
  - **Auto-offer:** if the bootstrap reported a launch failure, patcher opens Settings → Game updates once at the title (through `menus.open_updates()`). The trigger notices are "incomplete" (hash mismatch), "could not load" and "did not reach the title" (rollback). It puts focus on Repair with an explanation. No game/ui edit is needed.
  - On thin launchers (all Android), a failed launch check already lands on the launcher's full-download screen.
- **tools/publish_updates.py:** new guard. The (base, class, path) global class registry is recorded in `abi-N-classes.json` (seeded from the newest published android pack) and must stay the same under one ABI. Old launchers keep their own registry, so a new or moved `class_name` would break them. The abi-N.json boundary dict itself is unchanged, so the existing file still compares equal.
- **tools/check_updater.py:**
  - New scenarios, run with the real release binary: a 2.3.1 client offered 2.3.3 with only a 2.3.2 patch (verified full download); cumulative patches (it picks the patch from 2.3.1); a patch whose rebuilt pack fails the manifest hash (falls back to full, never activated).
  - Repair through the real panel button (confirm step, then OK). The marker is cleared on the next launch: 3 cache files deleted, a slot file kept, the caches kept until relaunch.
  - Repair against a bad-hash pack and a cancelled repair: active.json unchanged in both.
  - A corrupted active pack: boots the bundled game, `wants_repair` is true, Repair restores it.
  - The fixture has a ControllerUI stub so the panel opens.
  - New `--published` mode: the read-only real-artifact check above.
- **tools/review_update_ui.gd:** now asserts the Repair button and the confirm step, and saves stills to build/b40/updater/. It **cannot run at HEAD right now**: game/ui/hud.gd:837 has a parse error (UX's file; reported to main), which breaks menus.gd and the main.tscn load.

## Verification
- `XDG_DATA_HOME=$(mktemp -d) python3 tools/check_updater.py` → UPDATER PASS (~58 s; build/b39-release linux binary). Log: /tmp/srs-upd/check2.log (temporary).
- `python3 tools/check_updater.py --published` → PUBLISHED PASS 2.18.0.
- patcher.gd compiles cleanly (`--check-only`). The headless main load is blocked by the hud.gd error above, not by update code.
- Not run: the smoke suite (main's gate), a device test and Mac stills. The Repair button uses the panel's existing theme; no art change.

## What main must do at publish time (2.19.0)
1. Run the normal pipeline: build_release → build_small_launchers → check_updater → publish_updates. No ABI bump and no new installers.
2. publish_updates already builds patches from every compatible release. Expect patches from roughly 2.16–2.18; older bases get the verified full download. No extra patches or packs are needed.
3. The first 2.19 publish creates `abi-2-classes.json`. If it fails the class guard, someone added or moved a `class_name`: remove it (preload instead) or plan an ABI bump.
4. After 2.19, Bennett (Android): Settings → Game updates → Repair game data → Confirm, then reopen. This re-downloads about 251 MB and clears the world caches. If the roads come back, the cause was the cache (see above).
5. Run `python3 tools/check_updater.py --published` after publishing (16 s) to confirm every published patch rebuilds the new pack exactly.

## Files needing a rebake
None. No world or launch-cache inputs changed.

## Open issues
- The root cause on the device is unconfirmed: no Android GPU here, and Bennett's version and notice text are needed.
- The bootstrap rollback deletes the newer pack and only shows a notice. Making that visible earlier or keeping the pack needs an updater.gd change, which means ABI 3 plus new installers for everyone. Not done; main's call. (The same applies to the Windows in-app updater plan.)
- Repair cannot be cancelled during the final hash check (a few seconds on a worker thread). That is existing bootstrap behaviour.

## Invented mechanics
- None in gameplay. Repair is a new updater UI action (requested). The once-per-launch auto-open of the update screen after a failed launch check is new behaviour.
