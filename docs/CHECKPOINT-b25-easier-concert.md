# 2.7.1 — Steve's concert controls and easier rhythm

Published 2026-10-03 at https://bmeares.com/greenville/update/. Build b25; Android version code 18; native ABI 2 unchanged.

- Lanes and buttons use A / Green, B / Red, X / Blue, Y / Yellow in that order. Notes and hit rings match. Phone buttons show color names; keyboard retains D/F/J/K. Controller labels refresh when a pad is used.
- Both modal input handlers let concert face-button events reach the track. B is a note, not Back, during this concert. Start, Escape or the on-screen Exit leave and restore the world. Other screens retain B for Back.
- The original song and its timing are unchanged. The chart selects 156 of the 382 authored notes with at least 1.2 seconds between notes, no simultaneous chords, and occasional short holds. All selected notes keep their exact authored timestamps.
- Notes approach over five seconds instead of three. Hit tolerance is ±340ms (previously ±190ms), with a 140ms perfect window and 220ms hold-release grace. Holds end before the next note; early sustained presses cannot double-score.
- Success requires 40% rather than 55%; mission Help and retry instructions match. Phrase bonus requires eight notes. Parade difficulty is unchanged.

## Validation

`build/b25-qa/concert.log` records actual-host tests for all four face buttons through the viewport input system, B cancellation isolation, +300ms hit tolerance, hold release and duplicate-score protection, Start exit/world restoration, and both sides of the exact 40% pass threshold. Chart checks verify density, spacing, holds and synchronization.

`render-pad.log`, `render-touch.log` and matching screenshots check controller/phone labels and viewport bounds in landscape and portrait. These UI renders use a plain background to isolate the overlay, not a full stage render. Physical Steam Deck/Android/macOS testing is not available on this host.

Geometry cache inputs were checked and caches rekeyed from 2.7.0 to 2.7.1 without payload changes. The game source snapshot is `build/b25-qa/source-sha256.json`.

## Release verification

All 36 concert gameplay assertions and 16 controller/touch layout checks passed. Linux/Android/macOS exports and asset/pack checks passed, Android was signed, and small launchers were generated. All 482 frozen game sources remained unchanged through export/publication. Android installer: 31,655,411 bytes. Full content: Linux/macOS 439,933,888 bytes; Android 262,288,155 bytes.

The signed public manifest and all 12 download URLs were verified. From 2.7.0, Linux/macOS patches are 579,493 bytes (0.6 MiB displayed), Android 6,615,265 bytes (6.3 MiB). The actual 2.7.0 native Linux launcher downloaded the public patch, reconstructed the exact signed hash and restarted successfully as 2.7.1, preserving the test save byte-for-byte. The Android public patch also reconstructed through the Godot worker and matched its signed hash. Evidence: `native-patch-upgrade.json`, public verification logs and native update screenshots in `build/b25-qa`.

Update through **Settings → Game updates**, download the patch, then close and reopen the game. Host tests cover event routing and layouts; physical device play testing remains pending. Known Godot resource/RID teardown warnings remain; selected runtime/export logs contain no script/parse/compile errors.

Obsolete local b24 release packages and b25 staging/test data were removed after verification. Current b25 packages, QA evidence and hosted patch bases are retained; see `cleanup.json`.
