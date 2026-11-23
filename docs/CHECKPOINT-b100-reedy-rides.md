# 2.62.6 / b100

Pause → **Reedy Rides · Shop** opens the in-game store on Gear at the rider's current location. The chapter reward button opens the same store. Pending shop reminders in existing saves and Steve's power-up objective point to the pause shortcut. Opening the store clears a pending visit and lets the story guide resume its next objective.

## Validation

- `check_b93_story_flow` passed all 76 checks, including the story chain, Steve's purchase objective and opening the store in place. See `build/checks/check_b93_story_flow-20261123-130730.log`.
- `SMOKE SUITE PASS: 21 modules in 321 s`. The UX module checked that showing the shop reminder clears the route and that the shortcut opens Gear without moving the rider. See `build/smoke/20261123-131155/`.
- Linux, macOS, Windows and Android passed the release export checks. The small launchers and the ABI 5 updater passed their checks. All six prior ABI 5 versions have verified patches for Linux, macOS and Android. See `build/b100/` and `build/b100-qa/`.

Published on 2026-11-23. The public download site and signed channel report 2.62.6. The release server verified every artifact, and the public Linux patch from 2.62.5 matched its signed SHA-256. The legacy updater proxies to the public release server over verified HTTPS. Its signed channel and downloads passed via the local HTTPS virtual host with the SRA profile active. See `build/b100/live-verification-retry.log`.
