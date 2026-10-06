# 2.7.0 — Clearer missions, resumable activities, safe photo mode

Build b24, Android version code 17, native launcher ABI 2. Published 2026-10-03 at https://bmeares.com/greenville/update/.

## Changes

- Title → Game Slots now offers Delete on occupied slots, with a separate confirmation and cancellation focused by default. Deletion is forbidden during gameplay. Other slots are preserved, Continue follows a remaining slot, and an index tombstone prevents the last deleted slot from being resurrected through legacy-save import.
- Photo mode hides subject meshes only from its own camera by temporarily assigning a reserved render layer. It never hides the whole player node. Normal exit, cancellation, scene removal, and cancellation during asynchronous capture restore the mesh layers, gameplay camera and time. A stale capture cannot write or award mission progress after leaving photo mode.
- Phone photo controls fit portrait/landscape, use Filter/Hide/Show/Save/Done, and omit the duplicate subject checkbox. Photo missions explain when the player is close enough to save the required postcard.
- Mission guidance and Pause → Current mission / Help explain concrete completion rules. Delivery guidance distinguishes automatic pickup from handover; photo, arrival, conversation, service, concert and parade tasks each explain their expectations. Help includes the mission checklist and ordered route stops.
- Route missions report wrong ride, recovery, approach, slowdown and hold progress. Mobile guidance expands for objective/checkpoint changes, not every changing distance/progress string. Cards shrink after text reflow or rotation; the minimized control is a compact round dot.
- Shared input-aware presentation replaces legacy F prompts with Use on touch screens or X on controllers. Permanent activity signs no longer advertise keyboard keys.
- Planning games show needs met, missing supplies and capacity feedback, with a useful next-change hint. Stencil puzzles show current/target pads, match progress, undo/reset and hints. Echo games distinguish listening from input, show entered notes, and offer written scores and slower playback. Goal/progress and submission stay outside the scrolling activity body.
- Planning, stencil and echo work is stored additively in the current quest state and committed when closing the activity. Reopening resumes work. Practice and stale callbacks cannot award new story rewards.

The four geometry caches were rekeyed from 2.6.0 to 2.7.0 after verifying their source input hashes; all eight cache files preserve their payloads. Existing quest IDs, slot modes, map geometry and native updater ABI are preserved. No new building/terrain assets are part of this release.

## Validation

Evidence is under `build/b24-qa/` and `build/b24-worldqa/`.

- Core tests exercise slot deletion/cancellation/isolation/legacy migration, input labels, repeated photo exits, render-layer restoration and photo-node removal.
- Rendered phone portrait/landscape checks exercise slot and confirmation bounds, camera toolbar bounds, cancelling an in-flight capture, saving a postcard, and the restored visible player. Screenshots were visually inspected.
- Guidance tests exercise minimization, restored guidance, stable collapse during changing text, delivery phase changes, Help, modal suppression and 3D road arrows. Existing concert sustain/chord/Encore and 48-cue bike/skate parade scoring regressions pass.
- The delegated maximum-effort world activity pass passed 53 gameplay assertions for saved work, hints, cancellation, route progress and reward isolation. The final 82 rendering/input assertions cover portrait/landscape bounds, touch dragging without accidental selection, and rotation of an open activity. The final footer-only refinement is covered by those rendering checks. See `WORLD-MISSIONS-b24.md`.

Physical Android, macOS and Steam Deck play testing is not available on this host. Host rendering and exported-pack checks do not substitute for those device tests.

## Release verification

Full Linux, Android and macOS exports passed their required asset/pack checks; Linux native smoke passed. Android was signed, and the installer/archive integrity checks passed. Small launchers were built once after full exports. Android APK: 31,655,405 bytes. Full content: Linux/macOS 439,932,960 bytes; Android 262,287,189 bytes.

The publisher verified exact patch reconstruction, native ABI compatibility and signatures before updating the live channel. From 2.6.0, Linux/macOS patches are 905,803 bytes (about 0.9 MiB), and Android is 6,945,266 bytes (about 6.6 MiB). Patches from 2.5.1 are also published. New installations still download full platform content on first launch.

The public manifest signature and all 12 content/installer/patch URLs were verified. An actual installed 2.6.0 Linux launcher downloaded the public patch through its update menu and restarted to a healthy 2.7.0 title; its test Story save remained byte-for-byte identical. The newly patched Game Slots screen displays Delete. The Godot patch worker also reconstructed the exact signed Android content from the downloaded public patch.

Evidence: `public-manifest.json`, `public-downloads.json`, `native-patch-upgrade.json`, `native-patch-offered.png`, `native-patch-ready.png`, `native-restart-title.png`, `native-updated-slots.png`, and `public-android-patch.log`. All 482 frozen scripts/shaders/data/scenes remained unchanged through packaging and publication. Known Godot teardown resource/RID warnings remain; selected runtime/export checks contain no script/parse/compile errors.

Update using **Settings → Game updates → Check for updates → Download patch**, then close and reopen the game. Manage deletion through **Title → Game Slots → Delete**. Current mission instructions are available from the guidance card's **Help** or **Pause → Current mission · Help**.

Obsolete local b23 packages and b24 staging/test data were removed after successful verification. Current b24 installers/content and QA evidence remain; hosted historical releases remain available as patch bases. See `build/b24-qa/cleanup.json`.
