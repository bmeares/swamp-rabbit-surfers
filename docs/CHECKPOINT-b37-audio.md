# b37 AUDIO checkpoint

## Changes
- **One music source at a time** (game/audio/music.gd): a story-track arbiter on `Audio.music` (priority stack, crossfades). The
  generative score and the mission loops (game/audio/mission_music.gd) duck away while any story track or any external music
  (district `_amb` = Steve's song at the groundbreaking, cutscene `_music`, concert `backing`) is playing, and come back after.
  This fixes the Falls Park Conference start (Steve's "Greenville" + BGM together). The generative score also stops scheduling
  new fragments while story music plays.
- API: `Audio.music.play(id_or_res_path, {fade=2.5, priority=50, loop=true, db})`, `stop_story(fade)`, `stop(id, fade)`,
  `story_id()`, `story_busy()`. Priorities: parade 40, story 50, cutscene 60, ending 70. A lower-priority request waits under a
  higher one and resumes when it stops.
- New original tracks (tools/audio/b37_audio.py, synthesised, no samples or borrowed melodies), game/assets/v3/audio/music/:

| id | use | length | size | loop |
|---|---|---|---|---|
| calm_morning | generic calm BGM; STORY plays it at the Conference mission start | 93.3 s | 1.02 MB | yes |
| finale_rise | ending cinematic, replaces greenville.mp3 (piano, pads, strings, horns, timpani, ~14 dB swell, final D chord) | 107.1 s | 1.15 MB | no |
| holiday_parade | Christmas parade: brass, glockenspiel, sleigh bells, oom-pah at 124 bpm, original tune | 92.9 s | 1.23 MB | yes |

- **Christmas parade**: events.gd sets `Audio.music.parade` while `christmas_parade` is active. Within 70 m of Main St the
  holiday_parade track (priority 40) plays (leaves at 110 m); `parade_crowd_cheer` (40 s loop, Ambience bus) swells within 95 m.
- **Demolition SFX** (game/assets/v2/audio, manifest gain applied): `Audio.sfx(id, pos, db, pitch)` one-shots:
  demo_wrecking_ball (3 variants, 3.2 s), demo_debris_crash (3, 3.4 s), demo_bulldozer_push (2, 3.0 s), demo_dump_truck_dump (5.2 s);
  loops via `Audio.sfx_loop(id, parent_node3d, db)` / `Audio.sfx_stop(player, fade)`: demo_bulldozer_loop, demo_dump_truck_loop (6 s).
  Each file 35-57 KB; the cheer loop is in the same folder.
- audio.gd: EVENTS/VARIANTS/SFX_LOOPS additions, sfx/sfx_loop/sfx_stop. mix.json gained the targets.

## Needs from other agents (relayed by main)
- STORY: `Audio.music.play("calm_morning", {"priority": 50})` at the Conference mission start (and `stop_story()` at its end);
  finale: set cutscenes.json `finale.music` to `res://assets/v3/audio/music/finale_rise.ogg` (or `Audio.music.play("finale_rise", {"priority": 70, "fade": 4.0})`).
- DISTRICT: demolition calls above. Existing `play_ambience` still works (auto-ducks the score); better to move it to `Audio.music.play`.

## Verification
- `tools/check_b37_audio.gd` (headless): crossfade shows one audible story track at a time, priority wait/resume, the score ducked
  (-80 dB) under story, sfx and loops load with gains: PASS. `tools/check_audio.gd`: PASS.
- Not auditioned by ear (headless box): loudness (-20 LUFS music, true peak <= -2.7 dB) and the finale swell were measured.
- Parade proximity / cheer is untested in a running scene (no Dec first-Sunday world run); logic is in `_parade_tick`.

## Rebake / open
- No rebake. Regenerate: `python3 tools/audio/b37_audio.py --write [name]`. New .ogg files need `godot --headless --import` (done locally).
- Listen once on a device: tune db in `Music.STORY_DB` if any track sits too loud or quiet.
