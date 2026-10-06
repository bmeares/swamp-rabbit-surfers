# b38 CINE checkpoint

## Finale duration
- Natural pace (every line read to the end, nothing skipped), measured headless: **137 s** from the first shot to the end of the last credit card (12 shots 8-13 s each, 11 dips, two credit cards ~19 s). Before the fix it was 165.7 s, of which 31.5 s was black.
- Music before: finale_rise.ogg 107 s, so the last ~59 s played in silence.

## Music (tools/audio/b37_audio.py finale_rise, `--write finale_rise`)
- Now **142.7 s, 1.51 MB** (was 107 s, 1.15 MB). 40 bars (was 32) at 76 bpm; layer entries and the ~10 dB swell are scaled to the length. The final D chord (timpani + six pads) lands at **123.2 s** and rings out, fading to silence by 142 s (last 4 s have an explicit fade, no click). Measured: -20.1 LUFS, true peak -4.2 dB.
- The cinematic syncs to it: the last credit card ("Keep exploring") waits (at most 12 s) until the music clock reaches the final chord (`FINALE_CHORD_MS` in cutscenes.gd), so the chord lands as the card appears; if the cinematic runs a little slow the chord comes just before. The track is long enough that it only ends ~7 s after the cinematic's natural end.

## Black gaps (headless sampling of the fade alpha >= 0.95, tools/check_b38_finale_timing.gd)
| gap before shot | before | after |
|---|---|---|
| start (first shot) | 5.64 s | 0.36 s |
| liberty_bridge | 0.10 | 0.09 |
| main_street | **7.88** | 0.06 |
| peace_center | 0.10 | 0.04 |
| auro_bridge | **8.11** | 0.09 |
| unity_park | 0.12 | 0.05 |
| splash_pad | 0.12 | 0.07 |
| district | 0.17 | 0.08 |
| district_park | 0.10 | 0.05 |
| library | **8.11** | 0.06 |
| falls_wide | 0.16 | 0.08 |
| falls_close | 0.10 | 0.05 |
| into credits | 0.09 | none (crossfade) |
| total black | 31.5 s | 1.8 s |
Longest between shots: 8.11 s -> 0.09 s. Mac (Metal, 45 s of the finale): longest 0.21 s.
Cause: each shot waited (up to 8 s cap) under black for the world to stream round its new camera, and the streamer only follows the camera. The same wait is why the fixed 0.8 s black before the first shot plus the 3 s chain timer added up after Knox.

## Changes
- game/content/cutscenes.gd `_play_tour`: dip out 0.2 s / in 0.35 s; the next shot's area is streamed during the current shot (`_pre_stream` sets `World.stream_extra`, the hook WORLD added; absent field is tolerated); a shot holds (up to 16 s) at its end until the next area is ready instead of cutting to black; last resort wait under the dip 1.5 s. The last shot crossfades into the credits (no black); the first shot's area is pre-streamed during Knox's last scene; the redundant 0.8 s black when chained from Knox is gone. Confirm is ignored for the first 1.5 s of a shot. `tour_log` records per shot wait/hold/shown; every shot is checked as shown.
- Knox pre/post scenes and the opening: they do not change location (camera stays at the rider and tweens), so there is no streaming black; their only blacks are the 0.35 s scene-end fade and the 0.6 s fade in. Opening keeps its "wait for the world" before fading (not black, the backdrop lifts first). No change needed.
- Audio script, manifest and finale_rise.ogg(.import) regenerated.
- New tools/check_b38_finale_timing.gd (headless timing log; `-- --frames --out=` on the Mac saves a jpg every 100 ms).

## Verification
- check_b38_finale_timing (headless full finale): 12 of 12 shots shown, longest black between shots 0.09 s: PASS.
- check_b37_framing: 39 pass, 0 fail. check_b37_audio: PASS. check_b35_story: 84 passed, 0 failed (the store_string errors are the sandboxed save path).
- Mac frame sequence: build/b38-cine/ (480x270 every 100 ms, names carry shot and fade alpha); build/b38-cine/transition_main_to_peace.jpg is a contact sheet: a 0.2 s dip, the next place fully built on the way in.
- Not auditioned by ear.

## Rebake / open
- No rebake. Depends on WORLD's `stream_extra` hook in world_builder.gd.
- The first-shot black in a replay from the menu (no Knox scene before it) can still wait for tiles (up to 8 s) since nothing pre-streamed it.
