# Checkpoint: sound, peaceful and quiet (2026-09-25)

What Bennett reported from the Android build (and later the Mac build):
- "the audio is unpleasant; too much construction noise and crackling. It needs to be peaceful and nature-focused (rushing water over the waterfall). The sound of trucks is NOT pleasant."
- "a strange ringing sound in the audio; it is very annoying."
- "WAY too many bird noises and water noises; it sounds like I am in a jungle. This needs to be subtle." The reference he gave is Firewatch: mostly quiet, with single sounds that mean something.

The music is unchanged: music.gd, the fragments and their check are exactly as they were.

## What was wrong

### Crackling

1. **Clipping, with no limiter.** Every bed was normalised to -3 dBFS peak and mixed hot: falls -5 dB, stadium -8, birds -9, and the bus engine -2 dB with the default +3 dB `max_db` boost near a 3D source. Several of these summing on Master clip, and clipping crackles. **Fix:** Master now has an `AudioEffectHardLimiter` at -1 dB. Every level is also 5 to 12 dB lower (tables below), and every event's heard peak is clamped to -6 dBFS in `play_event`, whatever a caller adds.
2. **Grain crackle baked into the files.** Several sounds were built from raw impulse grains: fall leaves ("dry leaf crackle", the loudest bed in fall), mulch tyres, jetpack, rain, and the diesel clatter. New metric `measure.crackle`: the share of 1 ms windows above 3 kHz whose peak is more than 6x the RMS of the surrounding 50 ms. Before, those sounds scored 98, 46, 32, 21 and 15 per mille; smooth noise scores about 0. **Fix:** every grain now has a Hann envelope (`bursts` / `texture` in synth.py). After: 0.5, 1.0, 0.0 and 1.8, and the diesel is gone. check_audio.py fails any bed or continuous loop above 5 per mille. The freehub pawl and the board/brick joints are rhythmic by design and are allowed 80.
3. **Too many voices for the Android mixer.** On Android, Godot mixes through OpenSL ES from its own callback thread. The export template's `libgodot_android.so` is built on `audio_driver_opensl.cpp`. When mixing takes longer than the buffer, it underruns and you hear crackle. We had:
   - all 16 Greenlink buses plus the trolley each playing a diesel loop all the time, wherever they were on the map: 17 Vorbis decoders;
   - the bird bed playing five times at once (the Ambience bed plus 4 copies on wildlife.gd's 3D players);
   - uncapped beds;
   - a new `AudioStreamPlayer` node created for every footstep, bell and click;
   - streams loaded lazily in the middle of play.

   **Fix:**
   - The bus sound is now a soft roll (`bus_roll_loop`). It plays only while the bus is moving and within 80 m, and point sources stop beyond their range.
   - Beds are capped at `MAX_BEDS` = 5.
   - Events use fixed pools created once (4 2D and 6 3D players, oldest stolen).
   - Every stream loads at startup.
   - The Tunnel reverb bus now sits before SFX and Vehicle in bus order. A bus can only send to a lower index, and the old order (Tunnel at 6, SFX at 2) could drop tunnel audio.
4. **Loop seams and DC.** No problem found: all loops pass the seam test before and after, and the synth removes DC. The field loops are built with a 3 s equal-power crossfade, and their limiter gain is computed circularly so the seam stays clean.

### The ringing (which file)

New metric `measure.tonal`: the most sustained narrowband peak between 100 Hz and 12 kHz, in dB above the local 1/3-octave mean. It is the median over 8192-point frames, so a bell strike or a bird phrase does not count, but a whine or a drone of identical pure chirps does. Broadband noise reads about 3-5 dB. What it found:

| File | Sustained peak | What it was |
|---|---|---|
| **crickets_night.ogg** | **43.9 dB @ 2672 Hz** | a "snowy tree cricket" track: four near-identical 2.7 kHz sine chirps every 0.47 s for the whole loop, all night in summer and fall and half-level at dusk. A constant high whistle. |
| **bus_engine_loop.ogg** | **26.0 dB @ 1799 Hz** | a "turbo" sine at 1.8 kHz inside the diesel loop, on all 17 buses and the trolley, all day |
| spring_peepers_night.ogg | 34.7 dB @ 3006 Hz | 34 peepers at 2.7-3.15 kHz, chirping continuously (spring nights) |
| prop_engine_loop.ogg | 22.6 dB @ 158 Hz | pure blade harmonics (the plane) |
| bicycle_bell.ogg (event) | 1.3 s ring at 2.35 kHz | rung by **every NPC cyclist on every overtake** (crowd.gd), so on a busy trail there was a bell ringing somewhere most of the time |

Also fixed:
- **Noon peals piling up.** content.gd rang `church_bell_noon`, a 60 s peal, for every bell within 800 m, and audio.gd rang the 3 nearest, so several peals overlapped.

**Fixes:**
- The tree-cricket track is removed. Crickets are now three field crickets in bouts with rests and per-chirp pitch drift, over a faint night-air floor: 3.8 dB.
- Peepers: six, in bouts: 5.1 dB.
- The diesel is replaced by a noise-only roll: 3.5 dB.
- The propeller is noise-based: 4.9 dB.
- NPC cyclist bells: at most one per 6 s, 4 dB softer, and the bell itself is damped (0.9 s, low-passed).
- Noon peals: at most one per 50 s. audio.gd rings only the nearest church.
- check_audio.py fails any bed or loop above 18 dB.

It was probably the crickets, since they are the only sound left at night, or the bus whine by day. Both are gone.

### "Trucks" and "construction"

- `bus_engine_loop` was a 40 Hz diesel six with a clatter of grains and the turbo sine, at -2 dB (+3 max) out to 180 m. As heard it was **-13.7 LUFS per bus, the loudest thing in the game**, on 17 vehicles.
- `city_hum_day` and `city_hum_night` had cars passing and 60/120/180 Hz mains hum.
- `horn_1` and `horn_2` played when traffic was blocked.
- The jetpack crackled.

All are removed or replaced (next section).

## Re-mix toward nature, with restraint

**Removed** (files deleted; synth.py `RETIRED` deletes them on every render, and both checks assert they are gone):
- `horn_1`, `horn_2`: `play_event("horn")` now returns null (the call is in `MUTED`).
- `bus_engine_loop`: replaced by `bus_roll_loop`.
- `birds_dawn`, `birds_day`: replaced by single bird calls. wildlife.gd's four copies of the bird bed now get a null stream and stay silent.
- Inside the rebuilt beds: the cars and mains hum in the city beds, the tree-cricket drone, the turbo whine, and all impulse-grain crackle.

**Water.** The falls, the river and the default wind are now real recordings, all CC0 from freesound.org, all credited in docs/ATTRIBUTION.md:
- **`river_falls_near`** layers three waterfall recordings: nsmusic 321886 (Estonia), Fabrizio84 458711, and LXX.70 165108 (Fairmount Park, Philadelphia). Each take is loudness-matched and the steadiest window is picked. The mix is low-passed at 9 kHz so there are no harsh highs, peak-limited, and made into a 46 s seamless loop.
- `river_falls_far` is two of those takes low-passed at 1.1 kHz: the distant roar.
- `river_reach` is BurghRecords 446019, a gentle stream.

Water follows steep curves and plays on its own low-passed `Water` bus:
- The plunge-pool bed is heard within 70 m of `lm.reedy_river_falls`, full inside 12 m, and reaches -22 LUFS as heard right at the falls.
- The far roar is heard out to 150 m.
- The river is heard within 60 m of the `wj.river` lines.
- The low-pass is open within 30 m of the water, then closes with distance: 5.3 kHz at 60 m, 2.3 kHz at 100 m, 1.2 kHz at 150 m.
- Beyond that there is silence. The Water bus reads -80 dB (asserted: at or below -60 dB at a trail point 300 m from the water).

**Wind in the leaves** is the default quiet bed, at -34 LUFS. It layers Anya_Media 523389 (trees rustling in gusts, close up) and teadrinker 403051 (wind in a treed landscape), high-passed at 120 Hz to remove mic rumble. It is 60% quieter downtown and gives way to `wind_mountain` above 450 m.

**Birds.** They are single calls now: cardinal, blue jay (the soft "queedle" call), mockingbird, wren, robin, chickadee, titmouse and mourning dove, three variants each.
- Calls come from the nearest perched birds within 45 m (wildlife.gd `birds`, species kept 70% of the time). Without the wildlife system, a couple of unseen birds in the trees stand in.
- Dawn chorus, 05:30-07:30: each bird calls every 10-20 s, at most 3 birds.
- Day: every 15-30 s, at most 2 birds.
- First hour of dusk: every 20-40 s.
- None at night. Winter is 1.6x slower; downtown gets one bird at most; heavy rain silences them.
- Hard cap: 3 calls per 10 s anywhere, and at least 1.5 s between calls (asserted).

**Insects** are sparse and seasonal:
- cicadas: summer dusk only, three at a time, 14-30 s rests (-37 LUFS);
- crickets: summer and fall nights, a little in spring (-39);
- peepers: spring nights (-40).

**Accents:**
- The trolley rings its own warm bell as it pulls away from a stop. trolley.gd's `bicycle_bell` at pitch 0.55 is mapped to `trolley_bell` until the hand-off below is done.
- Buses make a door sigh only within 40 m.
- Pedal cadence and freehub sit just under the tyres.
- Downtown "air" is kept at -42 LUFS (day) and -45 (night): a muffled wash, not traffic.

### Loudness, before and after

"Heard" is file loudness plus mix gain at full bed weight (LUFS), or the true peak as heard for events. Mono loops count +3 dB, since they play in both speakers.

Beds (targets in tools/audio/mix.json: ambience around -30 to -34, the falls up close -22):

| Bed | Before: file LUFS / mix dB / heard LUFS | Before: ring dB @ Hz, crackle | After: source, heard LUFS (target) | After: ring dB @ Hz, crackle |
|---|---|---|---|---|
| wind_light | -16.2 / -17 / **-33.2** | 1.8 @ 1564, 0.0 | field, **-34.0** (-34) | 3.2 @ 3521, 0.2 |
| wind_mountain | -17.7 / -11 / **-28.7** | 2.0 @ 1084, 0.0 | synth, **-32.0** (-32) | 1.8 @ 885, 0.0 |
| river_falls_near | -16.0 / -5 / **-21.0** | 2.1 @ 6791, 0.0 | field, **-22.0** (-22) | 3.2 @ 8971, 0.6 |
| river_falls_far | -15.5 / -10 / **-25.5** | 2.0 @ 2180, 0.0 | field, **-33.0** (-33) | 3.8 @ 1811, 0.0 |
| river_reach | -16.4 / -13 / **-29.4** | 2.3 @ 4207, 0.0 | field, **-31.0** (-31) | 5.4 @ 9463, 3.1 |
| city_hum_day | -18.4 / -17 / **-35.4** | 1.7 @ 1020, 0.0 | synth, **-42.0** (-42) | 1.8 @ 1201, 0.0 |
| city_hum_night | -20.3 / -19 / **-39.3** | 2.1 @ 750, 0.0 | synth, **-45.0** (-45) | 2.0 @ 498, 0.0 |
| birds_dawn | -16.1 / -9 / **-25.1** | 9.7 @ 2133, 0.0 | **removed** (single bird calls instead) | - |
| birds_day | -17.6 / -11 / **-28.6** | 2.8 @ 3100, 0.0 | **removed** (single bird calls instead) | - |
| cicadas_summer_evening | -17.5 / -15 / **-32.5** | 6.4 @ 5385, 0.9 | synth, **-37.0** (-37) | 0.0 @ 375, 0.9 |
| crickets_night | -16.5 / -13 / **-29.5** | 43.9 @ 2672, 0.5 | synth, **-39.0** (-39) | 3.8 @ 1377, 0.0 |
| spring_peepers_night | -15.3 / -14 / **-29.3** | 34.7 @ 3006, 0.0 | synth, **-40.0** (-40) | 5.1 @ 3064, 0.0 |
| rain_light | -21.1 / -10 / **-31.1** | 2.0 @ 2455, 20.7 | synth, **-33.0** (-33) | 2.1 @ 7137, 1.8 |
| leaves_rustle_fall | -29.4 / -6 / **-35.4** | 2.5 @ 9803, 97.9 | synth, **-38.0** (-38) | 2.4 @ 9475, 0.5 |
| crowd_stadium | -19.9 / -8 / **-27.9** | 6.8 @ 1008, 0.2 | synth, **-34.0** (-34) | 6.8 @ 1008, 0.2 |

Rider, vehicle and point loops (at their nominal level; "before" includes the old runtime dB):

| Loop | Before: heard LUFS (runtime dB) | Before: ring, crackle | After: heard LUFS | After: ring, crackle |
|---|---|---|---|---|
| bus_engine_loop | -13.7 (+1) | 26.0 @ 1799, 14.7 | **removed** | - |
| bus_roll_loop | - (-) | - @ None, - | **-36.0** | 3.5 @ 1477, 0.2 |
| tire_asphalt | -22.0 (-8) | 5.7 @ 4553, 0.0 | **-31.0** | 4.8 @ 5971, 0.0 |
| tire_brick | -22.2 (-8) | 4.2 @ 2883, 0.0 | **-31.0** | 4.4 @ 3170, 0.0 |
| tire_mulch | -26.4 (-8) | 5.3 @ 8836, 45.5 | **-32.0** | 5.7 @ 4066, 1.0 |
| tire_boards | -21.7 (-8) | 8.2 @ 422, 8.0 | **-31.0** | 4.7 @ 146, 0.5 |
| chain_pedal_loop | -26.6 (-14) | 5.0 @ 8320, 0.0 | **-35.0** | 6.0 @ 6580, 0.0 |
| freehub_click_loop | -35.9 (-16) | 16.0 @ 5865, 65.0 | **-38.0** | 12.1 @ 3023, 43.0 |
| breath_normal_loop | -31.4 (-14) | 3.5 @ 1711, 0.0 | **-40.0** | 3.5 @ 1711, 0.0 |
| breath_hard_loop | -24.7 (-6) | 4.7 @ 2607, 0.0 | **-34.0** | 4.7 @ 2607, 0.0 |
| jetpack_thrust_loop | -22.7 (-4) | 4.1 @ 3791, 31.7 | **-30.0** | 4.8 @ 4301, 0.0 |
| prop_engine_loop | -17.8 (-7) | 22.6 @ 158, 0.5 | **-30.0** | 4.9 @ 2766, 0.0 |
| fountain_jets | -23.7 (-8) | 3.1 @ 5145, 0.8 | **-31.0** | 3.2 @ 7201, 1.8 |
| splash_pad | -23.0 (-6) | 3.4 @ 1125, 0.7 | **-32.0** | 2.9 @ 1072, 2.2 |
| playground_kids_distant | -24.5 (-4) | 12.9 @ 1113, 0.0 | **-34.0** | 12.9 @ 1113, 0.0 |
| market_crowd_distant | -19.0 (-3) | 8.8 @ 2637, 0.0 | **-34.0** | 8.8 @ 2637, 0.0 |

Events (heard peak; all now at or under -6 dBFS, clamped at runtime):

| Event | Before: heard peak dBFS | After: heard peak dBFS |
|---|---|---|
| ui_click | -15.6 | -20.0 |
| ui_confirm | -12.8 | -16.0 |
| coin_pickup | -13.0 | -16.0 |
| quest_complete | -8.5 | -12.0 |
| park_discovered | -8.5 | -12.0 |
| church_bell_noon | -3.6 | -10.0 |
| bicycle_bell | -9.6 | -16.0 |
| trolley_bell_1 | -9.5 | -14.0 |
| horn_1 | -11.5 | **removed** |
| bus_door | -8.0 | -24.0 |
| fireworks_burst_1 | -4.6 | -8.0 |
| thunder_distant_1 | -9.5 | -10.0 |
| plane_touchdown | -5.5 | -12.0 |
| step_grass_1 | -18.3 | -24.0 |
| freehub_click | -16.3 | -26.0 |
| bird_cardinal_1 | - | -18.0 |

## Buffers and voices

| | Before | After |
|---|---|---|
| Master | no limiter | AudioEffectHardLimiter, ceiling -1 dB |
| `audio/driver/output_latency` | 15 ms (default) | 30 ms; `output_latency.mobile` 50 ms |
| `audio/driver/mix_rate` | 44100 (the files are 48 kHz) | 48000 |
| Bus order | Tunnel (6) after SFX (2) and Vehicle (3), which send to it | Master, Tunnel, Ambience, Water, SFX, Vehicle, UI, Music |
| Vehicle loops | 17 diesel loops (16 buses + trolley), always playing | 1 roll loop per bus only while moving within 80 m |
| Bird players | bed + 4 wildlife copies (5 x a stereo 60 s bed) | pooled one-shot calls, at most 3 per 10 s |
| Beds | uncapped (up to 15) | at most 5 |
| Event players | one new node per event | fixed pools: 4 2D + 6 3D, created once |
| Stream loading | lazy, mid-game | all at startup |
| Concurrent voices, check_audio.gd smoke | not bounded | 9 playing at runtime (beds 2, loops 2, points 1, events 4); asserted at or under `MAX_VOICES` = 18. A 40-event burst creates no new player (asserted). |

**Caveat.** Godot's Android OpenSL ES driver uses its own fixed buffer queue. `output_latency` is honoured on desktop and iOS, and on Android it is at best advisory. On the phone, the real fixes are the lower voice count, the limiter and the smooth files, which cut the mixing work per callback. If crackle remains on the phone while the world tiles stream in, the next suspect is CPU starvation of the audio callback by the world build's worker threads. That belongs to the world/streaming owner: cap WorkerThreadPool to cores minus one on mobile.

## Field-recording pipeline (for Bennett's phone)

`python3 tools/audio/import_field.py <file> [<file> ...] --as <bed>` does the following:
- decodes anything ffmpeg reads (.m4a from the phone);
- drops 1 s at each end and any silence;
- high-passes at 40 Hz (`--lowpass` / `--highpass` to tune);
- picks the steadiest 60 s, so a passing car or a voice is skipped (`--start` overrides);
- crossfades a seamless loop (3 s, equal power);
- normalises to -18 LUFS behind a transparent -4 dBFS limiter;
- writes a 48 kHz Vorbis OGG, its manifest.json entry (`"source": "field"`, measured loudness and the `gain_db` that audio.gd applies to hit the mix target) and a credit row in docs/ATTRIBUTION.md.

Several files of one place are layered. synth.py never overwrites a field bed, and fetch_field.sh never overwrites Bennett's own. The beds that fit his four recordings:

| Recording | Bed |
|---|---|
| the falls | `river_falls_near` |
| the trail at dusk | `trail_dusk`, new: plays at dusk away from downtown, only once a recording exists |
| a trolley stop | `trolley_stop`, new: within 40 m of the stops from `Crowd.trolley.stop_points()` |
| downtown at noon | `city_hum_day` |

Usage is in README "Audio". Tested with a 90 s AAC .m4a: it imported as `trail_dusk`, produced a 60 s loop at -34 LUFS as heard, and rejected an unknown bed name.

Files:
- tools/audio/import_field.py
- tools/audio/fetch_field.sh (the CC0 downloads, sha256-verified, and the exact import commands)
- tools/audio/measure.py (tonal, crackle, seam)
- tools/audio/mix.json (targets)
- game/assets/v2/audio/manifest.json (measured levels and gains)
- assets-src/audio/field/ (downloads, gitignored; SHA256SUMS.txt)

## Verification (headless, fresh `XDG_DATA_HOME` each run)

- `python3 tools/audio/check_audio.py`, run the way check_all's `run` helper runs it: **PASS**. 90 sounds, 0 failed. Every bed and loop meets its loudness target within 1.5 LU, peaks and seams pass, the worst ringing is 12.9 dB (the playground voices) against the 18 dB limit, crackle passes, the retired files are gone, and the music section is unchanged.
- `godot --headless --path game -s ../tools/check_audio.gd`, run the same way: **PASS**. 80 ok lines, no SCRIPT ERROR. New assertions:
  - bus order;
  - Water bus and low-pass;
  - the Master limiter;
  - latency settings;
  - a manifest gain for every stream;
  - retired sounds gone;
  - the water curve and cutoff;
  - the Water bus at -80 dB 300 m from the water, and 0 dB with the falls bed at -22 LUFS at 12 m;
  - bird windows;
  - a 180 s bird simulation with 12 perched birds: dawn gives 36 calls with at most 3 per 10 s; midday gives 16 with at most 2; night gives 0;
  - the horn muted;
  - the trolley mapping;
  - the NPC bell cooldown;
  - the peak clamp;
  - the 40-event burst;
  - at runtime: the roll on a moving bus, silence at the kerb, beds at noon in fall (wind_light, leaves_rustle_fall), the Water bus at -80 dB 600 m away, 9 voices at or under 18, and no bed playing twice.
- The check_audio.gd stand-in world gained `var terrain = null`. interact/explore.gd (new, another agent's) reads `World.terrain` and threw SCRIPT ERRORs against the old stand-in.
- `check_first_five`: two failures, neither from audio.
  - First run: 17 of 19 steps ok, through hammock, night, save, total and host.
    - `spawn` fails with "loading tip seen=false". ui/menus.gd (another agent's working copy) now puts "Loading Greenville" in its own label, and `Loading/Tip` holds the fact line that check_first_five greps.
    - `join` fails because the friend's `time_delta_s` is 2.0 s against a 1.0 s limit. The machine was at load average 170-250 from other agents' jobs.
  - Second run, alone: the same `spawn` failure, then the 600 s timeout during the hammock step at load 253.
  - No audio step, SCRIPT ERROR or audio warning appeared in either run.
- Not verified: I could not listen. Everything above is measured, not heard. Bennett should listen on the phone, especially the falls.

## Hand-off edits (files other agents own)

These files are changing under other agents, so the lines are given by their content, not by line number.

1. **game/world/wildlife.gd.** Audio now plays single calls from `wildlife.birds` (perched entries) itself. `_bird_audio` asks for `birds_dawn` / `birds_day`, which no longer exist, so its 4 players stay silent. Clean-up:
   - delete the call `_bird_audio(here)`;
   - delete the whole `func _bird_audio(here: Vector3):` block and `var _bird_calls: Array[AudioStreamPlayer3D] = []`;
   - in the header, change `the 4 nearest perched birds carry Audio's bird bed;` to `Audio plays single calls from the nearest perched birds;`.
2. **game/crowd/trolley.gd** (in the bell/departure code). Replace
   `crowd._audio("bicycle_bell", _pos() + Vector3.UP * 3.0, 0.55)` with
   `crowd._audio("trolley_bell", _pos() + Vector3.UP * 3.0)`.
   audio.gd maps the old call in the meantime.
3. **game/crowd/traffic.gd** (the blocked-car branch). Delete `crowd._audio("horn", Vector3(car.xz.x, crowd.main.ground(car.xz).y + 1.0, car.xz.y))  # ponytail: no horn sound yet`. The horn is muted in audio.gd; `honks` and `honk.emit(car)` can stay.
4. **game/content/content.gd, `_physics_process`, the `_slot_hour == 12` noon bells.** audio.gd's `_bells` already rings the nearest church at noon. Replace the loop body's `if audio: audio.play_event("church_bell_noon", b)` with nothing: keep `bells_rung += 1`. Otherwise the 50 s cooldown in audio.gd drops the duplicates anyway.
5. **Nothing is needed for the falls position:** audio.gd uses `main.lm.reedy_river_falls` and `main.wj.river`, which exist. If the landmark sits at the crest rather than the plunge pool, the 12 m "full" radius may want the pool's position instead.

## Round 2 (2026-09-25, after the merged Linux build)

Bennett, from the merged Linux build:
- "too heavy on the water and bird sounds (needs to be subtler and have people sounds like bike bells and laughter and muted conversation)"
- "when biking on asphalt or grass, the sound is unpleasant"
- "I need ability to ring my bell"

### 1. Water and birds, halved again

| Sound | Before | After |
|---|---|---|
| Falls, at the plunge pool | -22 LUFS | -26 LUFS |
| Falls, how far it is heard | 150 m | silent at 100 m |
| Plunge-pool bed | full inside 12 m, heard to 70 m | full inside 10 m, heard to 50 m |
| Far roar | -33 LUFS, 35-150 m | -37 LUFS, 25-100 m |
| River | -31 LUFS, heard within 60 m | -34 LUFS, heard within 30 m |
| Water bus low-pass | opens within 30 m | opens within 20 m; 4.4 kHz at 50 m, 1.7 kHz at 100 m |
| Bird call level | -18 dBFS peak | -24 dBFS peak (6 dB softer) |
| Each bird calls every | dawn 10-20 s, day 15-30 s | dawn 20-35 s, day 25-45 s, dusk 30-50 s |
| Birds heard at once | at most 3 | at most 2 (dusk: 1) |
| Calls per 10 s, anywhere | at most 3 | at most 2, at least 3 s apart |

The wind bed is unchanged at -34 LUFS. In the check's 300 s simulation with 12 perched birds:
- dawn: 21 calls, the same bird never twice within 21 s;
- midday: 17 calls, never within 26 s;
- night: none.

### 2. People ("trail life", new)

Four new sounds, all CC0 recordings from freesound.org, credited in docs/ATTRIBUTION.md and fetched by `tools/audio/fetch_field.sh`, which also checks their sha256s:
- **`people_murmur`**: a 25 s mono loop layered from priesjensen 482990 (an outdoor cafe in Copenhagen) and Bansemer 160494 (a small crowd outdoors). It is low-passed at 1.6 kHz so no words come through.
- **`laugh_1..6`**: from moxobna 76693, 324894 and ehohnke 242244. Each is a whole laugh of 1.3-3.2 s, found on a 0.3 s envelope.
- **`chatter_1..6`**: from 482990. Each is the most speech-like 3 s of it, low-passed at 1.8 kHz, with 0.3 s fades in and 0.5 s fades out.
- **`dog_bark_1..4`**: from Wax_vibe 635877 and Heigh-hoo 54545, both recorded at a distance, low-passed at 3.5 kHz.

`import_field.py` gained `--oneshots N` (with `--smooth`, `--minlen` and `--windows`) to cut these, and `synth.py --remix` re-applies mix.json without re-rendering.

How audio.gd drives them (`_people`, `people_tick`):
- It looks at `Crowd.agents` within 30 m.
- A group is 3 or more people on foot within 6 m of one another; a pair is two within 3 m.
- The Cafe (`lm.swamp_rabbit_cafe`), the restaurant patios (`Crowd.patios`), the market tents while they are up, and the Falls Park lawn (`lm.falls_park`, 09:00-20:00) count as groups.
- Dogs are `Crowd` agents of type "dog" plus `wildlife.dogs`.

What plays:
- The murmur sits at the nearest group, weighted by its size.
- A laugh every 40-90 s near a group.
- A snippet of talk every 20-45 s near a group, or every 30-60 s near a pair.
- A dog bark every 40-90 s.

Limits:
- At most 2 people sounds per 10 s.
- Nothing from 22:00 to 07:00 or in heavy rain.
- In the 300 s check with a group and a dog: 8 laughs, 13 snippets of talk and 5 barks under the first cadence; the cadence was then halved.

The ringing of cyclists passing (`crowd.gd`'s `bicycle_bell`) is now at most one per 10 s, heard to 45 m.

**Nothing louder than -28 LUFS at 5 m.** People sounds play on a new "People" bus (-10 dB, sending into Ambience) with `unit_size` 5 and `max_db` equal to their volume. So within 5 m they stay at their mix level (-30 or -32 LUFS) and are never boosted, and beyond 5 m they fade with distance.

The playground kids loop is unchanged at -34 LUFS.

### 3. Tyres

The rider loops are rebuilt as 4 s loops, all low-passed under 4.5 kHz, with no fixed-rate impulses that turn into a buzz when the pitch rises with speed:

| Surface | New sound |
|---|---|
| asphalt | a smooth 70-600 Hz hum, a faint fine grain and an air floor |
| grass (new, `tire_grass`) | a soft 0.4-3.5 kHz swish, swelling slowly |
| gravel and mulch (`tire_gravel`, replacing `tire_mulch`, which is deleted) | a light, smooth crunch |
| boards | a hollow tick every 0.09-0.16 s, irregular |
| brick | the asphalt hum with soft irregular joint thumps |

Other changes:
- Tyre pitch runs 0.8-1.3 (was 0.7-1.4).
- A surface change crossfades over 0.3 s in equal power; pedal and freehub crossfade the same way.
- The chain is a quiet low whirr at -37 LUFS (the old version had a 60 Hz roughness).
- The freehub is 24 soft irregular ticks at pitch 0.6-1.3, and plays only when coasting (asserted).

Tyre loudness (`tire_gain` = (v/8)^0.75), asserted:
- asphalt: -35.4 LUFS at walking pace (1.4 m/s), -24.0 at 8 m/s and up;
- the others: -36.4 and -25.0.

### 4. Player bell

- **New input action `bell`:** the B key and gamepad X/Square (joypad button 2).
- **player.gd `_drive`:** on wheels (bike, ebike, trishaw, skates), the `bell` action calls `Audio.ring_bell(self)`. That rings `bicycle_bell` at pitch 1.0, with a 0.4 s cooldown, and does nothing on foot. The old B-key handler in audio.gd is gone.
- **Making way:** `ring_bell` calls the existing yield hook `Crowd.bell_heard()`, where agents within 15 m wave and step aside. It skips the call while B is physically held, because crowd.gd still answers the B key itself.
- **Gamepad clash:** button X is also `use`. Every gamepad button is already bound, so pressing X on a bike near something usable also rings. The input owner may want a different button.

### Round 2 measurements

| Sound | Source | File LUFS | File peak dBTP | Mix gain dB | Heard | Ring dB | Crackle |
|---|---|---|---|---|---|---|---|
| river_falls_near | field | -18.3 | -3.9 | -7.7 | -26.0 LUFS | 3.2 | 0.6 |
| river_falls_far | field | -18.1 | -4.1 | -18.9 | -37.0 LUFS | 3.8 | 0.0 |
| river_reach | field | -18.4 | -3.1 | -15.6 | -34.0 LUFS | 5.4 | 3.1 |
| wind_light | field | -18.3 | -3.7 | -15.7 | -34.0 LUFS | 3.2 | 0.2 |
| tire_asphalt | synth | -15.2 | -3.5 | -8.8 | -24.0 LUFS | 4.2 | 0.2 |
| tire_grass | synth | -15.3 | -4.1 | -9.7 | -25.0 LUFS | 4.0 | 0.0 |
| tire_gravel | synth | -19.4 | -3.0 | -5.6 | -25.0 LUFS | 4.3 | 0.8 |
| tire_boards | synth | -13.7 | -3.8 | -11.3 | -25.0 LUFS | 6.1 | 0.2 |
| tire_brick | synth | -13.6 | -3.6 | -11.4 | -25.0 LUFS | 4.2 | 6.8 |
| chain_pedal_loop | synth | -14.6 | -3.8 | -22.4 | -37.0 LUFS | 4.7 | 0.7 |
| freehub_click_loop | synth | -22.2 | -4.1 | -17.8 | -40.0 LUFS | 9.4 | 43.1 |
| people_murmur | field | -18.1 | -3.9 | -13.9 | -32.0 LUFS | 2.9 | 0.0 |
| laugh_1 | field | -20.2 | -8.0 | -9.8 | -30.0 LUFS | 7.8 | 0.0 |
| laugh_4 | field | -20.2 | -5.2 | -9.8 | -30.0 LUFS | 7.0 | 0.6 |
| chatter_2 | field | -20.1 | -4.7 | -11.9 | -32.0 LUFS | 5.0 | 0.0 |
| dog_bark_2 | field | -20.1 | -4.6 | -9.9 | -30.0 LUFS | 0.0 | 0.0 |
| bicycle_bell | synth | -14.2 | -3.4 | -12.6 | -16.0 dBFS peak | 88.7 | 0.0 |
| bird_cardinal_1 | synth | -7.2 | -3.6 | -20.4 | -24.0 dBFS peak | 23.0 | 0.0 |
| bird_robin_1 | synth | -9.2 | -3.6 | -20.4 | -24.0 dBFS peak | 34.9 | 0.0 |

Notes on the table:
- **Heard:** loudness at full weight for beds and loops, and within 5 m for people sounds; peak as heard for events.
- **Ringing:** the high readings on the bells and birds are their tones, which is expected. The ringing check applies to loops only.
- **Crackle:** the freehub is rhythmic by design.

### Round 2 verification

Both checks were run headless the check_all way, with a fresh `XDG_DATA_HOME`:
- **check_audio.gd:** every non-music assertion passes (90 ok). New ones: the water curve and cutoff, the river at -34, the plunge pool at -26, birds (at most 2 per 10 s, each bird no more often than every 20 s, 2 birds at most, 6 dB softer), the People bus, the people level limit, positional people with no boost, people scheduling (day / 23:00 / nobody near), tyres by surface, tyre loudness at walking pace and sprint, the NPC bell at one per 10 s, no freehub while pedalling, coasting on grass, and the player bell (pitch, cooldown, not on foot, the action exists).
- **check_audio.py:** all 109 non-music sounds pass (loudness, peaks, loop seams, ringing, crackle; the people layer present and at or under -28).
- **Remaining failures are all music, from another agent's uncommitted music rework.** `game/audio/music.gd`, `tools/audio/music_synth.py` and `music/manifest.json` are modified in the working tree: new rain, winter, dawn and night_city moods at 58-84 bpm, with fragments still rendering (`trail_G_4` missing; `IndexError` on a half-written file). check_audio.py's music rules (72-96 bpm, peak -6) and check_audio.gd's (trail stems, 20-90 s gaps) predate that rework. I left music alone; the music owner needs to update those rules when the render finishes.

### Round 2 hand-off edits

1. **game/crowd/crowd.gd, `_unhandled_input`:** make the bell follow the action and leave the ringing to Audio. Replace
   `if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_B and player and player.get("mode") in ["bike", "ebike", "skates", "trishaw"]:`
   with
   `if e.is_action_pressed("bell") and not e.is_echo() and player and player.get("mode") in ["bike", "ebike", "skates", "trishaw"]:`
   Once that lands, delete `and not Input.is_physical_key_pressed(KEY_B)` in audio.gd `ring_bell`, which is mine to change.
2. **game/crowd/crowd.gd, `bell_heard`:** only NPCs within 6 m ahead should step aside. Replace
   `if a.xz.distance_to(ppos) < 15.0:`
   with
   `var fwd := Vector2(-player.global_basis.z.x, -player.global_basis.z.z).normalized()`
   (placed before the loop) and
   `if a.xz.distance_to(ppos) < 6.0 and (a.xz - ppos).dot(fwd) > 0.0:`
3. **Mobile HUD (game/ui/hud.gd or the touch-controls owner):** touch needs a bell button, shown only while on wheels (`p.mode in ["bike", "ebike", "trishaw", "skates"]`), whose `pressed` calls `get_node("/root/Audio").ring_bell()`. An `InputEventAction` "bell" works too, since player.gd reads the action.
4. The round 1 hand-offs still apply: wildlife.gd `_bird_audio`, trolley.gd, traffic.gd, content.gd noon bells.
