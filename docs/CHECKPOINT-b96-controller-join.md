# b96 / 2.62.2 — controller joining before menu Back

Content update under ABI 5, Godot 4.8 beta 3; Android version code 87.

An unpaired controller's Start could reach the shared menu Back action before
co-op handled it. The Party card editor also consumed foreign controller input
before allowing a new player to join. Free Play's title/setup screens previously
only allowed joining after loading or through the explicit Add player panel.

ControllerUI and the Party seat editor now give joining/reconnecting controllers
and active slot choosers to co-op before shared navigation or private editing.
Start on the first controller claims P1 without backing out of setup. Other
controllers join Party immediately, including while the host edits a rider.
In Story/Free Play setup or pause, Start opens the existing Guest/save-slot
picker. Host Back behavior and the six-seat limit remain in place. Updated
Play on this screen instructions describe joining before loading.

Party sessions also hide and pause the Story tutorial and switch-wheels lesson
cards throughout loading, play and between rounds, without marking them skipped
or changing Story progress. Embedded competitive rounds suppress them too.
Exploration info cards remain suppressed between Party rounds.

Validation:

- `check_b96_controller_join`: 10/10, including UI-first event dispatch, paused
  setup, device zero as P2, joining during host editing, all six seats, the seat
  limit, Free Play slot confirmation and host Back.
- The same check against original game scripts in `build/b96-before` fails,
  reproducing Party and Free Play Start being treated as Back.
- `check_b84_couch_controllers`: 40/40; `check_party_seat_lifecycle`: 26/26.
- The release smoke gate includes a new real Free Play wardrobe regression:
  foreign Start opens pairing without leaving the page or starting P1's game.
- Final gate: `SMOKE SUITE PASS: 21 modules in 318 s`, including Party tutorial
  suppression, Story tutorial progress preservation and save reload. Logs:
  `build/smoke/20261112-211250/`.
- The older `check_controller_ownership` reaches its obsolete call to the removed
  Party `_input` voting API and cannot complete. The current 40-check couch
  controller suite and 26-check seat lifecycle suite pass.
- Full platform export checks pass. With the exact exported Linux content pack
  on the pinned editor and Terrain3D library, the real Party lobby/editor admits
  all six human controllers and hides tutorials (four checks, no script errors).
  The shipped native Linux executable also passes its own startup smoke.

Deployment now includes the installer checksum sidecars, which the Deck installer
fetches implicitly; the earlier release's omitted sidecar caused an HTTP 404.

Published 2026-11-13 UTC. Both public ABI-5 channels verify as signed 2.62.2;
16 download-length/checksum-sidecar checks pass, the live Linux patch from
2.62.1 verifies at 833,503 bytes, and the landing page advertises 2.62.2.
Evidence: `build/b96/{build,launchers,publish,deploy,live-verification}.log`.

Controller input is injected through Godot; physical Pop!_OS controller testing
remains with the owner. No engine or native/bootstrap changes; ABI-5 players
receive this through the ordinary game update flow.
