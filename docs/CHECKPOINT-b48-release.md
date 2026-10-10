# b48 release — 2.24.0

Published 2026-10-10 on the signed ABI-3 channel (`stable-abi3.json`), Android version code 42, build label **b50**
(b48 and b49 were already used as build labels for 2.23.1 and 2.23.2). Bennett's go was relayed by the orchestrator.

## Contents
- **Local split-screen co-op**: up to 4 pads on desktop, 2 on the Deck and phones, or one shared camera
  (docs/CHECKPOINT-b48-local-coop.md).
- **Online co-op by room code** through the relay at wss://bmeares.com/greenville/relay/, which is already live
  (docs/CHECKPOINT-b48-online.md).
- **Mission music**: Ben Lord's loop of Satie's Gymnopédie No. 1 plays in the Tina, Shannon and Knox missions. The finale
  credits have a Music card. `gymnopedie.ogg` is gitignored like the other mission .ogg files; the release build exports
  the working tree, and the file is in the Linux pck and the APK.
- **Controller**: row-aware D-pad focus in every menu (the Wardrobe cursor no longer gets lost), a focus halo on the
  Wardrobe swatches, and the cursor hides itself in fullscreen.
- **Home decorating editor** redesigned for the controller (home/placement.gd). The top-right banners (the key gift,
  mail, trophies) are now hidden while it is open, and queued toasts wait until it closes.
- **World**: the N Main / N Academy junction is one surface, the 0.87 m building slot at (385, -977) is closed, and the
  on-foot chevrons are clearer (0.72 scale, dark outline).
- tools/build_release.sh: a linux-only run no longer exits 1 because the APK is missing.

## Commits
4948c11 music · 42aecc0 controller UI · 5813636 home editor · 9f71314 world · 4eed60c online + relay · 063c2ae local co-op ·
642175a release bump + bake. Run `git log --oneline 2f945d1..` to see the full list.

## Validation
- Launch cache rebaked after the version bump (build/b50-bake.log).
- `SMOKE SUITE PASS: 21 modules in 255 s` on the first run (build/b50-release-smoke.log).
- check_us_locale PASS (196 files); check_b48_local_coop `LOCAL_COOP PASS (0 failed)`; check_home_editor 38/0;
  check_wardrobe_focus PASS; check_online.sh against the public relay PASS (host + 2 guests + an old build refused).
  Logs are in /mnt/data_pool/srs-scratch/b50-checks/.
- build_release.py --build b50 (Linux, Android, macOS, Windows, with the pack checks): PASS. build_small_launchers:
  PASS (APK 32,401,671 B). check_updater: PASS. check_updater --published: PASS.
- Patch from 2.23.2: 38.4 MB desktop and 44.7 MB Android. Patches are available from all 8 compatible releases.
  The four installer URLs on bmeares.com/greenville/ return 200.

## Publish command (as run)
```
python3 tools/publish_updates.py --build b50 --notes "Co-op! Split-screen with a second controller, or play online with a room code. New music: Ben Lord's Gymnopédie loop on neighborhood missions. Controller-friendly decorating, wardrobe fixes, cleaner N Main St."
```
(209 characters)

## Known leftovers
- McHan St houses still decorate through the old "Interior design" button list (lifestyle.gd). They use a separate
  system: lifestyle room state, priced furniture, free positions in an 11.6 × 9.6 m room. The cottage editor depends on
  home.gd's grid, storage and cozy rating, so moving them to it is not a cheap or safe change.
- Split screen: a co-op rider far from player 1 sees coarser Terrain3D LODs (the clipmap follows player 1 only).
- Not yet checked on the Deck: the pad order under Steam Input, the 2-way split HUD at 1280 × 800, and the split fps.
  Not tested on Windows, Android or macOS hardware.
- Windows "buildings missing" report is still open (waiting for the tester's godot.log).
- Untracked and left uncommitted: tools/deck_side_install.sh (the orchestrator's Deck side-install tool) and stray .uid
  files for b47 scripts.
- The 2.23.1 logs build/b48-bake.log and build/b48-release-smoke.log were overwritten early in this run, before the label
  was changed to b50.
