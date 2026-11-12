# b94 / 2.62.0 — Godot 4.8 beta 3, ABI 5, playtest fixes

Version 2.62.0, Android 85, native ABI 5. Engine and templates: Godot 4.8 beta 3, official commit `c51ff06e8`
(SHA-512 of the editor and template archives verified before installation). Published 2026-11-11 at the owner's
direction as one release, shipped without the full gate ("Skip testing; ship right away").

## What changed

- **Engine:** 4.8 beta 1 -> beta 3. Content packs cannot change the engine in an installed app, so this is ABI 5:
  `user://updates5/`, ABI 2-4 packs are cleaned on first launch, and the ABI 2, 3 and 4 channels were re-signed with the
  fresh-install banner. Every player reinstalls once; slots are kept.
- The existing Terrain3D binaries are unchanged: `gdextension_interface.h` is byte-identical between the two betas and
  the Linux library loads and passes the terrain checks. Only Linux was run.
- Beta 3 fixes the universal macOS exporter bug, so `tools/prepare_macos_template.py` is now a no-op (it only acts on beta 1).
- The launcher download screen restyle that was held back from 2.61.0 (it would have moved the ABI 4 boundary) ships now.
- **Ty Houck and Calin Owens:** one chapter, "County and City, One Trail" (chapter 2 of 7), about county and city
  building the network together. The trishaw ride stays. `q_community_ride` is retired with save migration.
- **Shannon Lavrin, A Greenville Welcome:** rebuilt as one rule: lead an adult delegation from Harvard stop to stop along
  a gold line; one Use press for the photo. No strays, quiz, pennants, viewfinder or boost clock.
- **Reedy Rides:** the post-chapter button opens the store menu in place (no trip, no second choice); the store opens on Gear.
- **Control labels:** the concert, parade, batting and action prompts follow the device last used, not a plugged-in pad.

## Evidence (what ran)

- Beta 3 in a private copy before the switch: smoke suite 21/21; Party suite stopped at 93 of 150 rows (84 PASS, 8 SKIP,
  1 TIMEOUT under load, not rerun); Linux export boots. `/mnt/data_pool/srs-scratch/beta3-probe/logs/`.
- Final tree: `check_b93_greenville_welcome` 298/0 and `check_b93_story_flow` 75/0 (beta 1), trail network 115/0, Knox
  finale 182/0 (before the Shannon rebuild), `check_content.py` clean.
- On the beta 3 build: `check_updater.py` PASS (ABI 5), `check_deck_install.py`, `check_pipeline_seed.py`,
  `check_installer_revision.py`, the build's own pack/required/signature checks (`build/b94-qa/`), web pack checks and
  a Chromium boot (`build/b94/final/`).

## Not done

- The full gate on the final tree under beta 3 (smoke, Party suite, story checks) was started and stopped at the owner's
  request. No pop-os or Steam Deck run of this build. No Windows, macOS or Android device run.
- The Steam Deck shader/pipeline seed (`assets-src/cache/steamdeck`) is still the beta 1 seed. The launcher skips it
  ("engine mismatch"), so the Deck compiles shaders on first run until it is regenerated.
- The pop-os Foam Tag crash (2.61.0, inside `RenderForwardMobile::geometry_instance_free`) was never reproduced. Beta 3
  removes the `skeleton_updated` release-template regression, but nothing shows the crash is fixed.
  `build/b93/review/party-crash-status.txt`.
- The collection still lists six story ears while seven chapters grant one (existing mismatch).
