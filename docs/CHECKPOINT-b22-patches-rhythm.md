# 2.5.1 / b22 — patches, rhythm variety, road arrows and downtown repairs

Native content update for ABI 2. Android versionCode 15. The immutable updater, launcher, public key, engine, native libraries and initial project contract are unchanged. No save/quest IDs changed. This checkout includes substantial earlier uncommitted work; no commit was requested.

## Smaller updates

`tools/build_content_patch.py` indexes resource spans in Godot PCKs and compressed entries in Android ZIP overlays. Unchanged spans become copy operations; changed bytes and archive headers become compressed literals. The publisher independently reconstructs and hashes every generated patch before signing its descriptor. It offers patches against the two newest compatible hosted releases when smaller than 85% of the full pack. Full packs remain available.

`game/update/patcher.gd` is installed by the downloaded Main scene as a persistent child of the existing updater. It selects a signed patch matching an installed pack, downloads it using a threaded HTTPRequest, and reconstructs the complete target on a worker thread. Patch hash, base hash, recipe identity, integral/bounded operations, exact output length and final full-pack hash must pass. Existing atomic activation, signature checking, restart and failed-boot recovery remain with the immutable ABI-2 loader. Corrupt or unavailable patches fall back to the full pack. Downloads can be canceled; application/verification completes on the worker.

**2.4/2.5.0 clients need one full download of 2.5.1 to receive the patch-capable code.** Later compatible updates can use patches. Patches save network transfer, not installed storage: space for the new full pack, patch and rollback is still required. Changed native/bootstrap code still requires a new installer. No automatic reinstall is claimed.

Evidence: `build/b22-qa/patch-worker.log` exercises a real desktop pack and rejects out-of-bounds, fractional, truncated, wrong-target, wrong-base and bad-hash recipes. A 2.4→2.5 desktop probe reconstructs 439,093,752 bytes from a 1,259,216-byte patch. `updater.log` uses an isolated signed HTTP server and an actual exported native executable to test patch activation/restart and corrupt-patch full fallback, in addition to existing cancellation, signature, ABI, ZIP, rollback and nonblocking-timeout tests. No fixture changes production signing keys, manifests or player saves.

## Rhythm gameplay

Steve retains the song-derived beat map and four visible lanes. Alternating sections add chords and long sustains with visible tails. Touch button-down/up, keyboard and controller press/release must sustain through the tail. Early release does not score; completed notes score once. Twelve-note phrase goals award points/meter; a full meter enables an eight-second double-points Encore (touch button, Space, or LB). Existing song-end pass/retry and world restoration remain.

Mary now has 48 varied cues across six phrases at Parade Roll's 116 BPM: syncopation, quick hops and sustained wheelies/backwards skating. Each action has its own preview lane to avoid overlapping labels on phones. Timing has Perfect/Good grades, misses break combos, and held tricks require sustained input. Goal: 55% of cues. Bike uses wheelie/hop (Space/K or A/X); skates use twirl/backwards/hop (Space/K/L or A/X/Y). Touch buttons name each action. Passing unlocks all four world tricks; hops have a visual arc, and held parade tricks use the cue duration. The 72 spectators, cheering, Santa, snow, lights and isolated parade scene remain.

`gameplay-final.log` checks hold completion/early release/deduplication, Encore, both 48-cue charts, combos, mobile guidance and terrain anchors. `regression.log` passes store previews/purchase deduplication, conversations, concert natural-end failure/retry/pass and return to the outdoor position. Portrait/deck screenshots are in the same QA folder. These are software-rendered checks, not physical phone/Deck performance measurements.

## Mobile navigation and captions

Mobile mission guidance collapses after eight visible seconds to a 48-dp tappable dot. Tapping expands it; changing the objective expands it automatically. Modal scenes hide both forms; the compass stays hidden while either form is shown. Desktop keeps the card.

A single 12-instance mesh draws steady cyan chevrons roughly three feet above the road/path route, spaced along upcoming segments, within about 425 feet. The yellow camera-relative arrow points directly at the final waypoint without pulsing. Road-route text and map overlay remain. Routing retains the connected bidirectional walking/cycling graph and its fallback/grade/lane limitations described in b21.

Cutscene titles/subtitles/Continue now use density-scaled containers, natural wrapped heights, and a flexible gap. `captions2.log` checks nonoverlap and viewport bounds in portrait, landscape and Deck layouts. `cutscene-*.png` records the corrected layout.

## ONE City Plaza and underpass planting

The former narrow Laurens-only paving is extended across the forecourt toward Main Street and its roadway, including edge wedges seen during visual review. Plaza/road surfaces use concrete; procedural grass/groundcover is excluded from the plaza footprint. All four launch caches were regenerated and compacted; old cached geometry cannot mask the fix.

Methodical's existing mapped restaurant (`methodical_downtown`, XZ 143.5,-728) is presented as **Methodical Coffee · Downtown**, with its coffee/pastry menu, address and a physical café sign by the entrance. [Methodical's official downtown page](https://methodicalcoffee.com/pages/methodical-downtown) confirms 101 N Main St, Suite D, inside ONE City Plaza. The plaza treatment is an authored approximation on existing building massing, not a new architectural survey.

The crepe myrtle at XZ (-27.2,-20.6), beside the Main Street trail underpass, inherited a street-deck height around 8.05 instead of the lower bank around 2.09. Local planting now uses the lower support away from the carriageway, shared by near/mid/far variants and trunk colliders. The same fix grounds nearby shrubs and grass that inherited the elevated street blend. Rendered placement inspection and the lower-bank anchor assertion pass. `site-render.log` retains the before-placement evidence; `underpass-tree.png` shows the corrected area.

## Release status

Published at https://bmeares.com/greenville/update/ as signed ABI-2 **2.5.1**. `public-downloads.json` verifies all 12 installer/content/patch URLs and lengths; `publish.log` records signature and package checks. APK: **31,655,410 bytes**. Linux/macOS full content: **439,162,660 bytes**; Android content: **262,011,484 bytes**. Patches from 2.5.0: **48,422,813 bytes** for Linux/macOS and **54,511,709 bytes** for Android. All three installers are separate small launchers.

`public-launcher.json`, `public-download-ready.png`, and `public-restart-title.png` prove the actual older 2.4 native Linux launcher downloaded the public pack, restarted into 2.5.1 and cleared its trial marker. `public-patch-worker.log` verifies reconstruction of both published desktop and Android patches through the Godot worker with matching complete-pack hashes. `verification.json` records final parse/runtime checks and unchanged source hashes through export. `scenes.log` additionally passes parade rewards/unlocks, failed-rehearsal preservation, cancel/return, touch scrolling, replay and repeated-scene cleanup.

Obsolete local b20/b21 packages and isolated b21/b22 export/test directories were removed after verification (`cleanup.json`). Current b22 packages, all QA evidence and hosted historical releases remain. Physical Android, macOS and Steam Deck validation remains pending. The Steam Deck is not on the LAN; no device installation is claimed.
