# 2.7.2 — Visit Reedy Rides

Published 2026-10-03 at https://bmeares.com/greenville/update/. Build b26; Android version code 19; native ABI 2 unchanged.

Pause → Game → **Visit Reedy Rides** closes pause, fast-travels directly to the configured Washington Street entrance at 2 South Richardson Street, and opens the existing fullscreen store. No nearby trail sign is required. Closing the store leaves the player on foot at the entrance.

The shortcut uses the existing authority-routed travel pattern and streamed loading cover. It stops seated/photo/action states, restores any interior or story-stage world, waits for local scenery/colliders, clears movement, then opens shopping. Story mini-games retain the existing travel restriction with an explicit message; Free Play cancels the mini-game before traveling. Missions, money, ownership and vehicle unlock rules remain intact. No item is purchased by the shortcut.

`tools/check_b26_store_shortcut.gd` exercises the actual pause button/RPC, destination, streamed ground, stopping/dismounting, automatic store opening, close behavior, save-state preservation, Story restriction, Free Play cancellation and departure from an interior. Evidence is under `build/b26-qa/`. The rendered run additionally captures the phone pause menu and store arrival.

Native multiplayer routing follows the existing travel implementation; this pass uses the local host rather than two separate network peers. Physical Android/macOS/Steam Deck testing remains unavailable.

## Release verification

Both headless and rendered shortcut runs passed all 15 assertions. All Linux/Android/macOS exports, signed Android package and required asset/pack checks passed. The 482 frozen game sources remained unchanged through publication. Public signature and all 12 download URLs verified. An installed 2.7.1 Linux copy downloaded its public patch and restarted into 2.7.2 with its save byte-for-byte unchanged. The downloaded Android patch reconstructed to the signed target hash through the Godot worker. Evidence: `build/b26-qa/verification.json`, `native-patch-upgrade.json`, public logs and screenshots. Known renderer/RID teardown warnings remain; selected logs have no script/parse/compile errors.

Update in Settings → Game updates, then restart.
