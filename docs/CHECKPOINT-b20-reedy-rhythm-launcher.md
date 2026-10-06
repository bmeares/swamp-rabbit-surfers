# 2.4.0 / b20 — Reedy Rides, rhythm gameplay and downloadable game data

## Store and location

The vehicle shop is now **Reedy Rides**, with a fullscreen catalogue, Rides / Clothing / Accessories tabs, paged products and one live rotating 3D preview. All 19 existing products retain their save IDs, ownership and prices. Owned accessories can be equipped; duplicate vehicle purchases do not spend money twice. The entrance opens the catalogue directly.

The business [officially lists 2 South Richardson Street, inside The Summit, using its Washington Street entrance](https://reedyrides.com/). Its website explicitly announces the move from the earlier location. The existing OSM search data still points to 50 South Richardson; the native map applies the current venue location instead. The game doorway is placed on the Washington-facing side of the Summit footprint, at world XZ `(15, -652)`. This is a mapped gameplay entrance, not a newly surveyed GPS point. The old `rabbit_store` ID remains stable for saves. `reedy-location.log` verifies terrain contact, clear 1.8 m standing space, correct entry selection and catalogue opening.

## Concert and conversations

Steve's performance has four rhythm lanes with three seconds of upcoming notes, timing grades, combo/score, touch targets and keyboard/controller inputs. `tools/audio/build_concert_chart.py` uses the existing recording's onset envelope and dynamic-programming beat tracking (89.1 BPM), with strong half-beat accents: **382 notes**, versus the prior 60 arbitrary evenly spaced cues. A performance passes at 55% hits. The original Steve recording is unchanged. Failure offers a retry; success returns the player outside to finish with Steve. The camera frames the stage above the compact track, replacing the tall dialog box.

NPC dialogue uses an opaque dark panel, larger density-scaled text and buttons, camera easing between conversation shots, and a parked player. The prior camera and movement state return on exit. Gameplay HUD/touch controls hide during modal conversations and shop visits.

Three original looping mission arrangements are generated with `tools/audio/build_mission_music.py`: Pizza Pedal (126 BPM), Neighborhood Helpers (104 BPM), Parade Roll (116 BPM). They use the project's credited CC0 guitar, piano and ukulele samples plus synthesized percussion. Mission music uses the Music bus and ducks under dialogue; the ambient score yields to mission/concert music.

## Native launcher boundary

All three platforms separate the native installer from platform game data. A small bootstrap project retains the engine, native Terrain3D libraries, input/settings contract, update trust root and loader. Autoload and global-class registry shims permit a cold launch without game assets. On later launches, the first autoload mounts verified game data before the other autoload scripts resolve. The downloadable pack supplies the actual game scripts/assets.

This is native ABI **2**, requiring one installer upgrade from 2.3.x. Saves and slots retain their user-data directory; downloaded packs use `updates2/` to keep the ABI-1 cache separate. First launch offers a signed data download and retry/cancel/progress UI. Reopen after the first download. Verified installed data boots offline. No data download is started automatically in the background.

Checks use threaded HTTPRequest with an 8-second manifest timeout, automatically at title and every 30 minutes during play. Hashing downloads also runs on a worker thread. Failure of the host does not block gameplay. The loader retains a previous verified download for failed-start recovery and manual restoration. A first installation without any valid content needs the server once. The engine/native/bootstrap boundary still requires an installer when changed; ordinary gameplay/assets can update independently.

References: [Godot early resource-pack mounting](https://docs.godotengine.org/en/stable/tutorials/export/exporting_pcks.html), [threaded HTTPRequest and timeouts](https://docs.godotengine.org/en/stable/classes/class_httprequest.html).

## Build and evidence

`tools/build_release.py --build b20` first exports and validates complete platform content. `tools/build_small_launchers.py --build b20` retains that content under `build/b20-release/content/`, then replaces the installers with cold-start launchers and regenerates checksums. `tools/publish_updates.py` verifies both source manifests and the ABI boundary, publishes immutable content/installers, then selects the signed stable manifest last.

Evidence is in `build/b20-qa/`. `render3.log` and screenshots show actual 3D store/conversation/concert views at landscape and portrait sizes using software OpenGL. `updater.log` passes signed-download, signature/hash/ABI rejection, cancellation, preload replacement, restart and rollback regressions. Device runtime validation on Steam Deck, Android and macOS remains unavailable; macOS is ad-hoc signed, not notarized.

Native launchers are built: **Android 30.18 MiB**, **Linux 29.32 MiB compressed**, **macOS 61.43 MiB**. The Linux bootstrap PCK is 1,982,124 bytes. Platform content remains a separate full pack; this is not a delta-update format. `installer-sizes.json` records exact bytes. Android v2/v3 signatures verify.

`gameplay-complete.log` passes all 19 product previews, category selection, fullscreen sizing, duplicate-charge protection, conversation lock/restore, 382-note chart, duplicate-hit prevention, natural song-end failure/retry and success/mission advance with outdoor restoration. `updater-final.log` also verifies a deliberately delayed server times out while the game continues processing frames (26 frames in the shortened test timeout).

`cold-launch.png` shows the asset-free native first-start screen before publication. `mounted-title.png` and `mounted-gameplay-basic.png` show the same native launcher mounting signed prepublication content, reaching version 2.4.0 and starting Story mode. The first diagnostic run's OpenGL driver reported its existing 4096-uniform instance limit; the native Basic run also records that renderer limit. This software driver evidence is not a clean hardware-renderer/performance acceptance. No GDScript parse/runtime failures were observed in those runs. Source visual passes use a controlled Basic test scene.

**Published at https://bmeares.com/greenville/update/**. Stable is signed ABI 2 / version 2.4.0; all three installers and three platform content packs return HTTP 200 with matching content lengths. `public-downloads.json` records those checks.

`public-launcher.json`, `public-download-ui.png` and `public-restart-title.png` verify the complete real native flow: cold launcher without assets → download from public HTTPS → SHA-256 verification of **438,004,744 bytes** → close using the UI → restart to the 2.4.0 title with the healthy-start marker cleared. No source/editor version substitution was used for this final check.

Obsolete local b19 packages and isolated b20 build/test directories were deleted after verification, reclaiming **7,652,364,288 allocated bytes**. Current b20 launchers, content, QA evidence and hosted historical releases remain available; see `cleanup.json`. The offline chart generator requires librosa; runtime gameplay has no Python dependency.
