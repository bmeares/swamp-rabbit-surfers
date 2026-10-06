# Steam Deck mission guidance · 2.9.1 (b29)

Published 2026-10-03 at https://bmeares.com/greenville/update/.

The mission card's Help, Minimize and Hide controls now accept pointer input,
and the pause menu exposes controller actions for mission help and minimizing /
expanding (or restoring) guidance. On Steam Deck, press **Start**, navigate with
the D-pad or stick, and press **A** on **Current mission · Help** or **Minimize /
expand mission guidance**. The controls do not require touch input.

World route arrows now update their multimesh culling bounds along with their
transforms. Their height is set just above the road surface; this avoids the
previous stale-bounds pop and reduces surface overlap on uneven routes.

## Release checks

- Godot project booted with zero script errors; Linux, macOS and Android exports
  passed. Compact Linux and macOS launchers and the signed 31.7 MB Android
  launcher were built. The Android game-data download is 250 MB.
- `tools/check_b23_cards.gd` passed, including manual minimization and retrieval.
  `tools/check_b24_guidance.gd` confirmed Help and route-arrow population, but
  reported four unrelated expectations: its desktop run did not enable touch
  mode for the mobile auto-collapse assertion, and its delivery copy / objective
  fixtures and song beat-count expectation are stale. No Steam Deck hardware was
  available for physical validation.
- The published 2.9.0-to-2.9.1 patch is 583,461 bytes for Linux/macOS and
  6,619,381 bytes for Android. Patch generation reconstructed each target before
  publishing. `tools/check_updater.py` passed its signed download, cancellation,
  next-boot activation, failed-boot recovery, corrupt-pack rejection, ABI gate,
  patch reconstruction and nonblocking-timeout checks. The public manifest
  signature and all three patch download hashes were checked after deployment.
