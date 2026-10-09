# b46 release — 2.22.0

Published 2026-10-09 at https://bmeares.com/greenville/update/ on the existing signed ABI-3 channel. Android version code is 38. This release includes both source follow-ups since 2.21.0: `ebb8174` (travel cleanup, cottage reader/controller layout and sprint recovery) and `0d88acb` (terrain-hole support and downtown streaming). Details and hardware evidence are in the b45 and b46 implementation checkpoints.

## Release validation

- Final versioned tree: `SMOKE SUITE PASS: 19 modules in 263 s`; logs `build/smoke/20261009-100621/` and `build/b46-release-smoke.log`.
- `tools/build_release.py --build b46` passed Linux, macOS, Windows and Android export, required-file inventory, Windows/Android pack loading, Android signing, archive checks and exported Linux boot. Startup-cache input signatures match source; existing scenery was preserved.
- `tools/build_small_launchers.py --build b46` passed. Linux, macOS and Android ship small installers; Windows retains its full-download distribution. The signed Android installer is 32,401,653 bytes.
- `tools/check_updater.py` passed signature/hash rejection, signed downloads, cancellation, rollback, repair, class registration, skipped-version patch/fallback, ZIP overlay and legacy compatibility checks in isolated user data.
- Publication checked package checksums, source provenance and the unchanged native/bootstrap boundary, then verified the manifest signature and atomically selected `stable-abi3.json`. The ABI-2 channel retains 2.19.1 and its fresh-install notice.
- `tools/check_updater.py --published` verified signed channels and exact reconstructed content hashes for every patch from 2.20.0, 2.20.1, 2.20.2 and 2.21.0 on Linux, macOS and Android.
- Public channel bytes match the verified local signed envelope. The public page shows 2.22.0 and all four installer URLs return HTTP 200.

From 2.21.0, patches are 1,340,643 bytes on Linux/macOS and 7,507,978 bytes on Android. Full content remains the fallback. Package provenance and checksums are under `build/b46-release/`; build, installer, updater, publication and public endpoint evidence is under `build/b46-qa/`.

## Hardware scope

The b45 changes passed 98 focused checks on both Steam Deck and Mac. The final b46 runtime passed 54 focused native Mac checks and its controlled city route removed all 111 reproduced collision warnings. The Deck was unreachable for b46; the user directed continued Mac work. The newly packaged Windows and Android releases were not tested on physical devices. No new hardware-performance claim is made for these packages.
