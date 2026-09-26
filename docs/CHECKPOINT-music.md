# Checkpoint: music on real sampled instruments (2026-09-25)

## Round 2: a rotating pool (Bennett: "like Minecraft has different rotating, calm tracks with different instruments")

The pool grew from **38 fragments (36 plus 2 layers), about 0.4 h of music, 62 OGG files** to **156 fragments
plus 2 layers, 3.29 h of music, 230 OGG files, 145 MB**. It is still deterministic: rendering a fragment twice
gives identical PCM. The generator is in `tools/audio/music_synth.py`, and the picking is done by
`game/audio/music.gd`.

| Set | Keys | Fragments | bpm | Length s | Leads | LUFS | median centroid Hz |
|---|---|---|---|---|---|---|---|
| trail | Am D G | 36 | 66-84 | 46-107 | glock 6, guitar 9, pad 6, piano 9, ukulele 6 | -20.5 | 394 |
| downtown | Am D G | 36 | 72-84 | 46-107 | glock 9, guitar 9, piano 9, ukulele 9 | -20.0 | 374 |
| night | Am D G | 36 | 58-66 | 58-99 | guitar 12, pad 12, piano 12 | -28.5 | 442 |
| dawn | Am D G | 12 | 61-72 | 53-107 | glock 6, harmonics 6 | -23.0 | 580 |
| rain | Am D G | 12 | 58-68 | 56-98 | pad 6, piano 6 | -24.0 | 469 |
| night_city | Am D G | 12 | 60-70 | 58-110 | guitar 6, piano 6 | -26.0 | 404 |
| festival | D | 6 | 79-84 | 47-94 | glock 2, guitar 2, ukulele 2 | -21.0 | 415 |
| winter | Am | 6 | 58-64 | 60-99 | glock 2, pad 2, piano 2 | -24.0 | 507 |

**How a fragment is built**
- **Length**: 16, 24 or 32 bars, which comes to 40-110 s, at 58-84 bpm.
- **Progressions**: 10 progressions per mode (major and minor), 8 bars each and all ending on the tonic. They
  are arranged as AB (64 fragments), ABA (67) or ABCA (25).
- **Melody**: one of 8 motif families (rising answer, falling steps, arch, repeated note, call with a breath,
  falling leap, quick climb, leap and settle). Each 8 bars develop the motif the same way: statement,
  sequence a step up or down, an answer from a sister family, then a pickup and a held tonic. Slow sets play
  the motif at half speed.
- **Lead rotation per set**:
  - trail: guitar, piano, ukulele, glockenspiel accent, pad-only (bowed-vibes melody over the organ pad)
  - downtown: guitar, piano, ukulele, glockenspiel
  - night: pad, piano, guitar
  - dawn: glockenspiel or guitar harmonics, each with the other as a sparse accent
  - rain: piano or pad
  - night city: muted piano (darker velocity filter, short room) or soft guitar
  - festival: ukulele, guitar or glockenspiel, all over island-strum ukulele and light cajon and shaker
  - winter: piano, pad or glockenspiel, with glockenspiel "snow" notes
- **Variety across a set**: within a set and key, the fragment index steps the lead, the primary progression
  (index x 3 mod 10) and the motif family (index x 5 mod 8). So neighbouring fragments already differ in all
  three. The manifest records `lead`, `prog`, `motif`, `form` and `pattern` for each fragment.
- **Guitar harmonics are approximated.** There are no harmonic samples, so they are the real recorded high
  notes, soft, with the body thump high-passed out.

**How music.gd picks**
- **Base mood**: `mood_for` (trail, downtown or night) is unchanged.
- **Set**: `set_for(md, place, hour, weather, season, fest)` refines the base mood, checked in this order:
  1. festival, when the festival flag is on (downtown or on Main St)
  2. night_city, for night inside the downtown outline (other night places keep `night`)
  3. rain, when `Weather.state` is rain, storm or overcast
  4. dawn, for trail 05:30-08:30
  5. winter, for trail in winter
  If the manifest has no fragment for that set in the current key (`has_set`), the base mood is used.
- **Keys by season**: unchanged (spring D, summer and fall G, winter and Paris Mountain A minor, festival D).
- **Rotation (`pick`)**:
  - It never picks the fragment just played, and never one of the last 12 (`RECENT`).
  - Among the rest, it prefers a fragment whose lead and progression both differ from the previous one.
    Failing that, it takes one that shares at most one of them. It never keeps both.
  - It forgets its oldest memory only when nothing else qualifies. A pool of exactly 12 therefore cycles with
    every fragment 12 picks apart, which is about 29 minutes at an average fragment of 70 s plus a 75 s gap.
- **Silence gaps**: 30-120 s.
- **In-game levels**: `BASE_DB` for each set holds the in-game level at about -27 to -32 LUFS equivalent.
- **Festival**: the festival set brings its own cajon, so the brushes layer now plays only over the downtown
  mood.

**Loudness targets**: trail -20.5, downtown -20, festival -21, dawn -23, rain -24, winter -24,
night city -26, night -28.5 LUFS. The highest true peak in the pool is -6.6 dBTP. No fragment has a hole
over 0.2 s. DC offset is 0. Seams are clean.

**Render**: `python3 tools/audio/music_synth.py -j 28`. That renders all 158 files in 3 min on 28 processes,
rewrites the manifest and deletes stale files. `python3 tools/audio/music_synth.py -j 4 rain_G_3` renders
single fragments. Then run `(cd game && godot --headless --path . --import)`.

**Checks (both pass)**
- **`python3 tools/audio/check_audio.py`: 91 sounds and 158 music files, 0 failed.** Music changes:
  - the bpm rule is now 58-84 (it was 72-96)
  - fragments must be 40-110 s long
- **`tools/check_audio.gd`, run the check_all way with a fresh XDG_DATA_HOME: 95 ok, `audio: PASS`.** Music changes:
  - gaps must fall in 30-120 s
  - the pool assertion is read from the manifest: 8 sets, at least 12 per trail, downtown and night key, and
    every fragment 58-84 bpm and 40-110 s with lead and prog
  - the rotation assertion: 60 picks through `pick` with the 12-name memory cover all 12 trail_G fragments,
    any 12 picks in a row are all different, lead and progression are never both kept (and in that run
    neither was ever shared)
  - `set_for` gives trail, dawn, rain, night_city, night, festival and winter in the right cases, and each has
    fragments in its key
  - the old "rotate over all 4 trail_G" assertion was replaced by the rotation assertion
- **One import fix**: `trail_G_4_pad.ogg.import` had been written with `valid=false`, because an import ran
  while the file was being rendered. Deleting it and re-importing fixed it. If a load fails after a
  render, look for `valid=false` in the .import files.

**What is left**
- **Size**: 145 MB of OGG at Vorbis q3 (55-85 kbps). That is fine on desktop and heavy for mobile. Options
  are q1 or a mono pad stem on mobile exports, or a smaller mobile pool (for example 6 per trail, downtown
  and night key). This is a decision for Bennett.
- **README.md**: its music paragraph still says "36 fragments of 8 or 16 bars at 72-96 bpm". It needs one
  line: "156 fragments in 8 sets (trail, downtown, night, dawn, rain, night city, festival, winter), 40-110 s
  at 58-84 bpm". README was outside this round's files.
- **Nobody has listened yet.** In particular, the balance of the glockenspiel lead and the guitar-harmonics
  approximation need ears.

Full per-fragment table (stem sum, decoded OGG) after the round-1 section below.

---

## Round 1: sampled instruments replace the oscillators

The generative rules are unchanged: three moods by place and time, keys by season, 8/16-bar fragments that
end on the tonic, 20-90 s silences between them, ducking, silence in the hammock. What changed is the voices.
Every note is now a recording of a real instrument, rendered offline. None of the old oscillators
(Karplus-Strong pluck, saw pad, additive piano, sine tine, noise brushes) are left in `music_synth.py`.

## Sources (all CC0 1.0)

| Instrument | From | Role |
|---|---|---|
| Spanish classical (nylon) guitar, 48 notes | FreePats, https://freepats.zenvoid.org/Guitar/acoustic-guitar.html | fingerpicking (Travis, arpeggio and sparse patterns), closing tonic roll |
| Upright Piano KW (Kawai upright), 2 velocity layers | FreePats, https://freepats.zenvoid.org/Piano/acoustic-grand-piano.html | sparse sustained melody, downtown bass and comping, night notes |
| Ukulele (tenor) | FreePats, https://freepats.zenvoid.org/GuitarFamily/ukulele.html | dawn accents |
| Glockenspiel, soft/medium/loud | VCSL, https://github.com/sgossner/VCSL | dawn accents, December music box |
| Pipe organ, quiet manual + bowed vibraphone | VCSL | the pad (organ body, low-passed; bowed vibes on the top voice) |
| Cajon + small shaker | VCSL | festival percussion layer (`layer_brushes`) |

URLs, pinned versions, sha256s and license notes: `assets-src/audio/samples/SOURCES.md` and `SHA256SUMS.txt`.
Credits: docs/ATTRIBUTION.md. VCSL has no guitar, which is why FreePats is used alongside it. Both are CC0.

## What the generator does now

- `tools/audio/sampler.py` (numpy + scipy only) parses SFZ, or maps loose files by the note name in each file
  name. For each note it takes the nearest sample in the right velocity layer and pitch-shifts it with
  `scipy.signal.resample_poly` (Kaiser windowed-sinc, ratio accurate to under 0.05 cent). When a note has to
  sustain longer than its recording, the sample is looped with a crossfade. Each note gets an attack/hold/release
  envelope, velocity gain and a velocity-dependent low-pass, so soft notes are darker. The mix goes through a
  synthesized wood-room impulse (early reflections, then a three-band decaying-noise tail whose highs die
  first) and a warm high shelf (-4.5 dB at 3.8 kHz, gentle roll-off at 12 kHz). The file also has BS.1770
  loudness, 4x true-peak, spectral centroid, and `verify()`, which measures the pitch of every recording.
  `verify()` caught that VCSL names octaves one lower than where they sound (+12 applied). The guitar and
  ukulele are auto-tuned per note from the same measurement.
- `tools/audio/music_synth.py`:
  - **trail**: nylon guitar in one of three picking patterns (Travis alternating bass, p-i-m-a arpeggio,
    sparse), with voice-led treble and a top-line melody. In 3 of 4 fragments a sparse piano phrase plays in
    one half. The organ and vibes pad is its own stem. A third stem, `accents`, holds glockenspiel (even
    fragments) or ukulele rolls (odd fragments).
  - **downtown**: Travis guitar, piano bass an octave under the guitar, soft piano shells, and a piano melody
    across the whole fragment.
  - **night**: slow two-bar pad chords and a few soft sustained piano notes.
  - **Every fragment**: the last bar is a rolled tonic that releases before the file ends (0.3 s fade).
  - **Loudness**: normalized to trail -20.5, downtown -20, night -28.5 and music box -20.5 LUFS. A
    look-ahead limiter shared across all stems takes at most 3 dB off transients, and true peak stays at or
    under -6.6 dBTP before encoding. Where the peak limit binds, the fragment ends up quieter than its target
    (brushes -25, music box -22).
  - **Deterministic**: the PCM is bit-identical across runs and across job subsets. All randomness comes from
    a generator seeded by the fragment name. The pitch cache is keyed so that results never depend on
    render order. (The OGG bytes still differ between runs, because Ogg serial numbers are random.)
- `game/audio/music.gd` (minimal changes). Trail fragments are now pad + plucks + accents on one
  `AudioStreamSynchronized`. The new `dawn(h)` rule (05:30-08:30) unmutes the accents stem, and the dusk
  rebalance is unchanged. `BASE_DB` moved to keep in-game levels where they were: trail -9 → -7 and music box
  -12 → -6, because the files are quieter. Brushes went from -12 to -9 dB.
- `tools/check_audio.gd` expects 3 trail stems and checks the dawn rule.

## Render commands

    sh tools/audio/fetch_samples.sh          # downloads ~120 MB to assets-src/audio/samples, verifies sha256, unpacks
    sh tools/audio/render_all.sh             # fetch + synth.py + music_synth.py (~9 min, 38 files) + check_audio.py
    python3 tools/audio/music_synth.py trail_G_1   # one fragment
    python3 tools/audio/check_audio.py       # clipping, true peak, LUFS, DC, silent holes, seams, centroid vs baseline
    (cd game && godot --headless --path . --import && godot --headless --path . -s ../tools/check_audio.gd)

## Round-1 measurements (38 fragments, superseded by the round-2 table at the end; stem sum, decoded OGG; before = oscillator score, `tools/audio/music_baseline.json`)

Median spectral centroid went from 538 Hz to 346 Hz. The real guitar and piano put most of their energy in
the fundamental, with the harmonics decaying fast. The old saws and noise brushes spread theirs higher.
Night fragments come out a little brighter than before, because of the piano notes over the pad. The brushes
dropped from 3.8 kHz to 0.4 kHz, because a real cajon replaces filtered noise. DC offset is 0.0000 on every
fragment. No fragment has a silent hole over 0.2 s, where a hole is 40 dB under the fragment's loudness.

| Fragment | bpm / bars | Before: LUFS / dBTP / centroid | After: LUFS / dBTP / centroid | Longest hole |
|---|---|---|---|---|
| downtown_Am_1 | 92 / 8 | -18.9 / -6.6 / 677 Hz | -20.0 / -6.9 / 347 Hz | 0.00 s |
| downtown_Am_2 | 96 / 16 | -21.0 / -6.6 / 698 Hz | -20.0 / -6.9 / 350 Hz | 0.00 s |
| downtown_Am_3 | 84 / 8 | -20.2 / -6.5 / 683 Hz | -20.0 / -6.8 / 339 Hz | 0.00 s |
| downtown_Am_4 | 84 / 16 | -19.5 / -6.6 / 662 Hz | -20.0 / -6.8 / 358 Hz | 0.00 s |
| downtown_D_1 | 88 / 8 | -21.2 / -6.5 / 806 Hz | -20.0 / -6.9 / 350 Hz | 0.00 s |
| downtown_D_2 | 96 / 16 | -20.5 / -6.5 / 826 Hz | -20.0 / -6.9 / 333 Hz | 0.00 s |
| downtown_D_3 | 84 / 8 | -19.5 / -6.6 / 919 Hz | -20.0 / -6.9 / 328 Hz | 0.00 s |
| downtown_D_4 | 84 / 16 | -20.5 / -6.5 / 816 Hz | -20.0 / -7.0 / 341 Hz | 0.00 s |
| downtown_G_1 | 88 / 8 | -20.2 / -6.5 / 665 Hz | -20.0 / -6.9 / 343 Hz | 0.00 s |
| downtown_G_2 | 96 / 16 | -21.8 / -6.5 / 634 Hz | -20.0 / -7.2 / 338 Hz | 0.00 s |
| downtown_G_3 | 96 / 8 | -18.7 / -6.6 / 603 Hz | -20.0 / -6.9 / 336 Hz | 0.00 s |
| downtown_G_4 | 84 / 16 | -19.9 / -6.6 / 602 Hz | -20.0 / -7.0 / 341 Hz | 0.00 s |
| layer_brushes | 84 / 4 | -22.3 / -6.9 / 3797 Hz | -25.1 / -6.8 / 422 Hz | 0.15 s |
| layer_music_box | 72 / 8 | -14.2 / -6.7 / 1472 Hz | -22.3 / -6.7 / 409 Hz | 0.00 s |
| night_Am_1 | 72 / 8 | -28.0 / -14.9 / 435 Hz | -28.5 / -13.0 / 503 Hz | 0.20 s |
| night_Am_2 | 72 / 16 | -28.2 / -14.9 / 410 Hz | -28.5 / -13.4 / 490 Hz | 0.15 s |
| night_Am_3 | 72 / 8 | -28.2 / -14.9 / 462 Hz | -28.4 / -13.3 / 424 Hz | 0.20 s |
| night_Am_4 | 72 / 16 | -29.8 / -15.0 / 415 Hz | -28.5 / -13.7 / 516 Hz | 0.20 s |
| night_D_1 | 72 / 8 | -27.6 / -15.1 / 493 Hz | -28.5 / -14.1 / 516 Hz | 0.15 s |
| night_D_2 | 76 / 16 | -29.2 / -15.2 / 592 Hz | -28.5 / -12.4 / 433 Hz | 0.20 s |
| night_D_3 | 76 / 8 | -28.1 / -15.0 / 569 Hz | -28.4 / -15.6 / 458 Hz | 0.15 s |
| night_D_4 | 76 / 16 | -29.3 / -14.9 / 545 Hz | -28.4 / -12.0 / 484 Hz | 0.15 s |
| night_G_1 | 76 / 8 | -28.5 / -15.1 / 416 Hz | -28.4 / -15.8 / 306 Hz | 0.20 s |
| night_G_2 | 76 / 16 | -28.3 / -15.2 / 427 Hz | -28.5 / -15.2 / 458 Hz | 0.20 s |
| night_G_3 | 72 / 8 | -28.2 / -14.9 / 430 Hz | -28.5 / -16.5 / 469 Hz | 0.20 s |
| night_G_4 | 72 / 16 | -28.0 / -15.1 / 408 Hz | -28.5 / -15.9 / 345 Hz | 0.20 s |
| trail_Am_1 | 80 / 8 | -18.4 / -6.5 / 466 Hz | -20.5 / -7.0 / 341 Hz | 0.00 s |
| trail_Am_2 | 88 / 16 | -18.7 / -6.6 / 445 Hz | -20.5 / -7.0 / 337 Hz | 0.00 s |
| trail_Am_3 | 80 / 8 | -18.7 / -6.6 / 453 Hz | -20.5 / -6.9 / 368 Hz | 0.00 s |
| trail_Am_4 | 80 / 16 | -18.5 / -6.6 / 419 Hz | -20.5 / -6.9 / 320 Hz | 0.00 s |
| trail_D_1 | 88 / 8 | -17.2 / -6.5 / 543 Hz | -20.5 / -6.9 / 335 Hz | 0.00 s |
| trail_D_2 | 76 / 16 | -18.5 / -6.5 / 533 Hz | -20.5 / -6.9 / 317 Hz | 0.00 s |
| trail_D_3 | 88 / 8 | -18.5 / -6.5 / 570 Hz | -20.5 / -6.9 / 351 Hz | 0.00 s |
| trail_D_4 | 76 / 16 | -18.5 / -6.5 / 526 Hz | -20.5 / -6.9 / 325 Hz | 0.00 s |
| trail_G_1 | 84 / 8 | -17.9 / -6.6 / 418 Hz | -20.5 / -6.9 / 325 Hz | 0.00 s |
| trail_G_2 | 84 / 16 | -17.9 / -6.5 / 414 Hz | -20.5 / -6.9 / 350 Hz | 0.00 s |
| trail_G_3 | 88 / 8 | -19.2 / -6.5 / 451 Hz | -20.6 / -6.9 / 330 Hz | 0.00 s |
| trail_G_4 | 84 / 16 | -17.5 / -6.6 / 400 Hz | -20.5 / -6.9 / 318 Hz | 0.00 s |

Checks: `python3 tools/audio/check_audio.py` passes with 0 failures (70 sounds and 38 music files).
`tools/check_audio.gd` passes 59/59, which is the `audio` step of `tools/check_all.sh`.

## What is left

- **Nobody has listened yet.** The analysis checks levels, peaks, holes, tuning and structure (event logs of
  voicings and ranges), but not taste. Bennett should listen to trail_G_1, downtown_Am_1, night_D_1 and a
  dawn trail with accents. The levers are in `music_synth.py`: the rest probability per pattern, the pad gain
  in `pad_bar`, and `ROOM` wet/t60.
- **The guitar is a single velocity layer with no round-robins.** Repeated notes differ only in the velocity
  filter and gain. A multi-layer CC0 guitar would be the next step up, and the sampler already handles layers.
- **Licensed real recordings.** The design allows replacing the score with licensed tracks if Bennett supplies
  files and terms. music.gd would only need a manifest with those files.
- **Missing instruments.** VCSL has no double bass, so the downtown bass is the piano's low register.
- **DESIGN.md is out of date.** Its Sound row still says the score is "synthesized in-repo". It is now
  rendered in-repo from CC0 samples. That row was left for the owner of DESIGN.md.


## Round-2 measurements (every file in the pool)

| Fragment | Set / lead | bpm / bars | Length s | LUFS | dBTP | Hole s | Centroid Hz (oscillator -> now) |
|---|---|---|---|---|---|---|---|
| dawn_Am_1 | dawn / glock | 64 / 16 | 60.00 | -23.0 | -7.0 | 0.00 | - -> 778 |
| dawn_Am_2 | dawn / harmonics | 63 / 24 | 91.43 | -23.0 | -6.8 | 0.00 | - -> 544 |
| dawn_Am_3 | dawn / glock | 61 / 16 | 62.95 | -23.1 | -6.8 | 0.00 | - -> 681 |
| dawn_Am_4 | dawn / harmonics | 71 / 16 | 54.08 | -23.0 | -7.0 | 0.00 | - -> 580 |
| dawn_D_1 | dawn / glock | 72 / 16 | 53.33 | -23.0 | -6.8 | 0.00 | - -> 702 |
| dawn_D_2 | dawn / harmonics | 63 / 16 | 60.95 | -23.0 | -7.0 | 0.00 | - -> 529 |
| dawn_D_3 | dawn / glock | 62 / 24 | 92.90 | -23.0 | -6.8 | 0.00 | - -> 754 |
| dawn_D_4 | dawn / harmonics | 66 / 16 | 58.18 | -23.0 | -7.0 | 0.00 | - -> 523 |
| dawn_G_1 | dawn / glock | 69 / 24 | 83.48 | -23.0 | -7.0 | 0.00 | - -> 580 |
| dawn_G_2 | dawn / harmonics | 66 / 16 | 58.18 | -23.0 | -6.8 | 0.00 | - -> 511 |
| dawn_G_3 | dawn / glock | 61 / 24 | 94.43 | -23.1 | -6.8 | 0.00 | - -> 589 |
| dawn_G_4 | dawn / harmonics | 72 / 32 | 106.67 | -23.0 | -6.9 | 0.00 | - -> 479 |
| downtown_Am_1 | downtown / guitar | 79 / 24 | 72.91 | -20.1 | -6.6 | 0.00 | 677 -> 369 |
| downtown_Am_10 | downtown / piano | 81 / 24 | 71.11 | -21.4 | -6.8 | 0.00 | - -> 428 |
| downtown_Am_11 | downtown / ukulele | 79 / 32 | 97.22 | -20.1 | -6.9 | 0.00 | - -> 350 |
| downtown_Am_12 | downtown / glock | 75 / 16 | 51.20 | -20.1 | -6.9 | 0.00 | - -> 369 |
| downtown_Am_2 | downtown / piano | 83 / 32 | 92.53 | -20.1 | -6.7 | 0.00 | 698 -> 424 |
| downtown_Am_3 | downtown / ukulele | 73 / 16 | 52.60 | -20.1 | -6.7 | 0.00 | 683 -> 356 |
| downtown_Am_4 | downtown / glock | 72 / 24 | 80.00 | -20.1 | -6.9 | 0.00 | 662 -> 358 |
| downtown_Am_5 | downtown / guitar | 73 / 32 | 105.21 | -20.1 | -6.7 | 0.00 | - -> 386 |
| downtown_Am_6 | downtown / piano | 80 / 16 | 48.00 | -20.1 | -6.8 | 0.00 | - -> 435 |
| downtown_Am_7 | downtown / ukulele | 79 / 24 | 72.91 | -20.0 | -6.7 | 0.00 | - -> 380 |
| downtown_Am_8 | downtown / glock | 83 / 32 | 92.53 | -20.0 | -6.9 | 0.00 | - -> 375 |
| downtown_Am_9 | downtown / guitar | 75 / 16 | 51.20 | -20.1 | -7.0 | 0.00 | - -> 370 |
| downtown_D_1 | downtown / guitar | 77 / 24 | 74.81 | -20.6 | -6.8 | 0.05 | 806 -> 353 |
| downtown_D_10 | downtown / piano | 77 / 24 | 74.81 | -20.5 | -6.8 | 0.00 | - -> 427 |
| downtown_D_11 | downtown / ukulele | 72 / 32 | 106.67 | -20.1 | -6.7 | 0.05 | - -> 367 |
| downtown_D_12 | downtown / glock | 76 / 16 | 50.53 | -20.1 | -6.9 | 0.00 | - -> 371 |
| downtown_D_2 | downtown / piano | 84 / 32 | 91.43 | -20.7 | -6.8 | 0.00 | 826 -> 422 |
| downtown_D_3 | downtown / ukulele | 73 / 16 | 52.60 | -20.1 | -6.6 | 0.10 | 919 -> 362 |
| downtown_D_4 | downtown / glock | 72 / 24 | 80.00 | -20.1 | -6.7 | 0.00 | 816 -> 359 |
| downtown_D_5 | downtown / guitar | 78 / 32 | 98.46 | -20.0 | -6.7 | 0.00 | - -> 408 |
| downtown_D_6 | downtown / piano | 78 / 16 | 49.23 | -22.4 | -6.8 | 0.00 | - -> 433 |
| downtown_D_7 | downtown / ukulele | 79 / 24 | 72.91 | -20.0 | -6.8 | 0.00 | - -> 370 |
| downtown_D_8 | downtown / glock | 75 / 32 | 102.40 | -20.0 | -6.7 | 0.00 | - -> 392 |
| downtown_D_9 | downtown / guitar | 78 / 16 | 49.23 | -20.1 | -6.8 | 0.00 | - -> 348 |
| downtown_G_1 | downtown / guitar | 77 / 24 | 74.81 | -20.1 | -6.7 | 0.00 | 665 -> 376 |
| downtown_G_10 | downtown / piano | 73 / 24 | 78.90 | -20.1 | -6.8 | 0.00 | - -> 423 |
| downtown_G_11 | downtown / ukulele | 81 / 32 | 94.81 | -20.1 | -6.8 | 0.00 | - -> 357 |
| downtown_G_12 | downtown / glock | 72 / 16 | 53.33 | -20.1 | -6.8 | 0.00 | - -> 391 |
| downtown_G_2 | downtown / piano | 84 / 32 | 91.43 | -20.1 | -6.8 | 0.00 | 634 -> 388 |
| downtown_G_3 | downtown / ukulele | 84 / 16 | 45.71 | -20.1 | -6.9 | 0.00 | 603 -> 356 |
| downtown_G_4 | downtown / glock | 73 / 24 | 78.90 | -20.1 | -6.7 | 0.00 | 602 -> 374 |
| downtown_G_5 | downtown / guitar | 82 / 32 | 93.66 | -20.0 | -6.6 | 0.00 | - -> 373 |
| downtown_G_6 | downtown / piano | 77 / 16 | 49.87 | -20.7 | -6.7 | 0.00 | - -> 407 |
| downtown_G_7 | downtown / ukulele | 80 / 24 | 72.00 | -20.0 | -6.7 | 0.00 | - -> 362 |
| downtown_G_8 | downtown / glock | 73 / 32 | 105.21 | -20.0 | -6.9 | 0.00 | - -> 383 |
| downtown_G_9 | downtown / guitar | 79 / 16 | 48.61 | -20.1 | -6.7 | 0.00 | - -> 350 |
| festival_D_1 | festival / ukulele | 81 / 16 | 47.41 | -21.1 | -6.6 | 0.00 | - -> 525 |
| festival_D_2 | festival / guitar | 79 / 24 | 72.91 | -21.0 | -6.8 | 0.05 | - -> 404 |
| festival_D_3 | festival / glock | 84 / 32 | 91.43 | -21.0 | -6.9 | 0.00 | - -> 408 |
| festival_D_4 | festival / ukulele | 82 / 16 | 46.83 | -21.1 | -6.6 | 0.00 | - -> 559 |
| festival_D_5 | festival / guitar | 80 / 24 | 72.00 | -21.0 | -7.1 | 0.05 | - -> 375 |
| festival_D_6 | festival / glock | 82 / 32 | 93.66 | -21.0 | -7.3 | 0.00 | - -> 438 |
| layer_brushes | layer / - | 84 / 4 | 11.43 | -25.1 | -6.8 | 0.15 | 3797 -> 668 |
| layer_music_box | layer / - | 72 / 8 | 26.67 | -22.3 | -6.7 | 0.00 | 1472 -> 409 |
| night_Am_1 | night / pad | 61 / 16 | 62.95 | -28.5 | -16.1 | 0.00 | 435 -> 655 |
| night_Am_10 | night / pad | 64 / 24 | 90.00 | -28.5 | -15.3 | 0.20 | - -> 714 |
| night_Am_11 | night / piano | 62 / 16 | 61.94 | -28.5 | -11.2 | 0.00 | - -> 465 |
| night_Am_12 | night / guitar | 59 / 24 | 97.63 | -28.5 | -11.9 | 0.00 | - -> 425 |
| night_Am_2 | night / piano | 60 / 24 | 96.00 | -28.5 | -10.4 | 0.00 | 410 -> 449 |
| night_Am_3 | night / guitar | 62 / 16 | 61.94 | -28.5 | -12.7 | 0.00 | 462 -> 396 |
| night_Am_4 | night / pad | 59 / 24 | 97.63 | -28.5 | -16.5 | 0.25 | 415 -> 724 |
| night_Am_5 | night / piano | 60 / 16 | 64.00 | -28.5 | -10.4 | 0.00 | - -> 458 |
| night_Am_6 | night / guitar | 58 / 24 | 99.31 | -28.5 | -11.1 | 0.00 | - -> 389 |
| night_Am_7 | night / pad | 58 / 16 | 66.21 | -28.5 | -15.7 | 0.00 | - -> 605 |
| night_Am_8 | night / piano | 64 / 24 | 90.00 | -28.5 | -11.4 | 0.00 | - -> 489 |
| night_Am_9 | night / guitar | 60 / 16 | 64.00 | -28.5 | -10.1 | 0.00 | - -> 426 |
| night_D_1 | night / pad | 61 / 16 | 62.95 | -28.5 | -14.1 | 0.25 | 493 -> 645 |
| night_D_10 | night / pad | 64 / 24 | 90.00 | -28.5 | -13.9 | 0.00 | - -> 603 |
| night_D_11 | night / piano | 59 / 16 | 65.08 | -28.5 | -10.3 | 0.00 | - -> 423 |
| night_D_12 | night / guitar | 58 / 24 | 99.31 | -28.5 | -10.4 | 0.00 | - -> 423 |
| night_D_2 | night / piano | 63 / 24 | 91.43 | -28.5 | -9.7 | 0.00 | 592 -> 447 |
| night_D_3 | night / guitar | 64 / 16 | 60.00 | -28.5 | -11.5 | 0.00 | 569 -> 374 |
| night_D_4 | night / pad | 64 / 24 | 90.00 | -28.5 | -16.7 | 0.00 | 545 -> 716 |
| night_D_5 | night / piano | 61 / 16 | 62.95 | -28.5 | -11.7 | 0.00 | - -> 466 |
| night_D_6 | night / guitar | 65 / 24 | 88.62 | -28.5 | -10.2 | 0.00 | - -> 421 |
| night_D_7 | night / pad | 65 / 16 | 59.08 | -28.5 | -16.4 | 0.00 | - -> 599 |
| night_D_8 | night / piano | 63 / 24 | 91.43 | -28.5 | -11.5 | 0.00 | - -> 425 |
| night_D_9 | night / guitar | 65 / 16 | 59.08 | -28.5 | -10.5 | 0.00 | - -> 453 |
| night_G_1 | night / pad | 66 / 16 | 58.18 | -28.5 | -16.1 | 0.00 | 416 -> 475 |
| night_G_10 | night / pad | 58 / 24 | 99.31 | -28.5 | -15.7 | 0.00 | - -> 526 |
| night_G_11 | night / piano | 58 / 16 | 66.21 | -28.5 | -12.1 | 0.00 | - -> 387 |
| night_G_12 | night / guitar | 58 / 24 | 99.31 | -28.5 | -10.6 | 0.00 | - -> 412 |
| night_G_2 | night / piano | 64 / 24 | 90.00 | -28.5 | -12.0 | 0.00 | 427 -> 436 |
| night_G_3 | night / guitar | 60 / 16 | 64.00 | -28.5 | -11.7 | 0.00 | 430 -> 376 |
| night_G_4 | night / pad | 59 / 24 | 97.63 | -28.5 | -16.5 | 0.20 | 408 -> 472 |
| night_G_5 | night / piano | 59 / 16 | 65.08 | -28.5 | -12.6 | 0.00 | - -> 409 |
| night_G_6 | night / guitar | 66 / 24 | 87.27 | -28.5 | -10.8 | 0.00 | - -> 389 |
| night_G_7 | night / pad | 65 / 16 | 59.08 | -28.5 | -17.1 | 0.00 | - -> 349 |
| night_G_8 | night / piano | 66 / 24 | 87.27 | -28.5 | -12.6 | 0.00 | - -> 412 |
| night_G_9 | night / guitar | 64 / 16 | 60.00 | -28.5 | -12.7 | 0.00 | - -> 402 |
| night_city_Am_1 | night_city / piano | 62 / 16 | 61.94 | -26.0 | -8.4 | 0.00 | - -> 437 |
| night_city_Am_2 | night_city / guitar | 63 / 24 | 91.43 | -26.0 | -9.2 | 0.00 | - -> 384 |
| night_city_Am_3 | night_city / piano | 63 / 16 | 60.95 | -26.0 | -9.6 | 0.00 | - -> 447 |
| night_city_Am_4 | night_city / guitar | 69 / 24 | 83.48 | -26.0 | -7.8 | 0.00 | - -> 419 |
| night_city_D_1 | night_city / piano | 64 / 24 | 90.00 | -26.0 | -6.8 | 0.00 | - -> 427 |
| night_city_D_2 | night_city / guitar | 63 / 16 | 60.95 | -26.0 | -8.8 | 0.00 | - -> 425 |
| night_city_D_3 | night_city / piano | 64 / 24 | 90.00 | -26.0 | -7.9 | 0.00 | - -> 398 |
| night_city_D_4 | night_city / guitar | 62 / 16 | 61.94 | -26.0 | -9.3 | 0.00 | - -> 372 |
| night_city_G_1 | night_city / piano | 60 / 24 | 96.00 | -26.0 | -8.5 | 0.00 | - -> 410 |
| night_city_G_2 | night_city / guitar | 70 / 32 | 109.71 | -26.0 | -9.9 | 0.00 | - -> 346 |
| night_city_G_3 | night_city / piano | 64 / 24 | 90.00 | -26.0 | -9.3 | 0.00 | - -> 383 |
| night_city_G_4 | night_city / guitar | 66 / 16 | 58.18 | -26.0 | -10.5 | 0.00 | - -> 377 |
| rain_Am_1 | rain / piano | 68 / 16 | 56.47 | -24.0 | -6.9 | 0.00 | - -> 438 |
| rain_Am_2 | rain / pad | 66 / 24 | 87.27 | -24.0 | -7.8 | 0.00 | - -> 554 |
| rain_Am_3 | rain / piano | 66 / 16 | 58.18 | -24.0 | -6.7 | 0.00 | - -> 458 |
| rain_Am_4 | rain / pad | 62 / 24 | 92.90 | -24.0 | -9.3 | 0.00 | - -> 677 |
| rain_D_1 | rain / piano | 67 / 24 | 85.97 | -24.0 | -6.9 | 0.00 | - -> 453 |
| rain_D_2 | rain / pad | 58 / 16 | 66.21 | -24.0 | -9.6 | 0.00 | - -> 695 |
| rain_D_3 | rain / piano | 59 / 24 | 97.63 | -24.0 | -6.8 | 0.00 | - -> 434 |
| rain_D_4 | rain / pad | 62 / 16 | 61.94 | -24.0 | -9.6 | 0.00 | - -> 515 |
| rain_G_1 | rain / piano | 68 / 24 | 84.71 | -24.0 | -7.1 | 0.00 | - -> 433 |
| rain_G_2 | rain / pad | 65 / 16 | 59.08 | -24.0 | -8.7 | 0.00 | - -> 481 |
| rain_G_3 | rain / piano | 60 / 24 | 96.00 | -24.0 | -8.2 | 0.00 | - -> 452 |
| rain_G_4 | rain / pad | 58 / 16 | 66.21 | -24.0 | -9.5 | 0.00 | - -> 508 |
| trail_Am_1 | trail / guitar | 72 / 24 | 80.00 | -20.5 | -6.9 | 0.00 | 466 -> 373 |
| trail_Am_10 | trail / pad | 79 / 24 | 72.91 | -20.5 | -8.2 | 0.20 | - -> 647 |
| trail_Am_11 | trail / guitar | 73 / 32 | 105.21 | -21.3 | -6.8 | 0.00 | - -> 438 |
| trail_Am_12 | trail / piano | 84 / 16 | 45.71 | -20.6 | -6.7 | 0.00 | - -> 419 |
| trail_Am_2 | trail / piano | 81 / 32 | 94.81 | -20.8 | -6.8 | 0.00 | 445 -> 446 |
| trail_Am_3 | trail / ukulele | 72 / 16 | 53.33 | -20.5 | -6.7 | 0.00 | 453 -> 368 |
| trail_Am_4 | trail / glock | 70 / 24 | 82.29 | -20.5 | -6.9 | 0.00 | 419 -> 364 |
| trail_Am_5 | trail / pad | 73 / 32 | 105.21 | -20.5 | -7.0 | 0.00 | - -> 597 |
| trail_Am_6 | trail / guitar | 80 / 16 | 48.00 | -20.5 | -6.9 | 0.00 | - -> 383 |
| trail_Am_7 | trail / piano | 68 / 24 | 84.71 | -20.6 | -6.8 | 0.00 | - -> 442 |
| trail_Am_8 | trail / ukulele | 66 / 16 | 58.18 | -20.5 | -6.9 | 0.00 | - -> 369 |
| trail_Am_9 | trail / glock | 67 / 24 | 85.97 | -20.5 | -7.0 | 0.00 | - -> 425 |
| trail_D_1 | trail / guitar | 83 / 16 | 46.27 | -20.5 | -6.8 | 0.00 | 543 -> 374 |
| trail_D_10 | trail / pad | 79 / 16 | 48.61 | -20.5 | -8.2 | 0.20 | - -> 639 |
| trail_D_11 | trail / guitar | 70 / 24 | 82.29 | -20.6 | -6.7 | 0.00 | - -> 401 |
| trail_D_12 | trail / piano | 67 / 24 | 85.97 | -20.9 | -6.8 | 0.00 | - -> 410 |
| trail_D_2 | trail / piano | 69 / 24 | 83.48 | -20.5 | -6.6 | 0.00 | 533 -> 429 |
| trail_D_3 | trail / ukulele | 80 / 32 | 96.00 | -20.5 | -6.9 | 0.00 | 570 -> 342 |
| trail_D_4 | trail / glock | 69 / 24 | 83.48 | -20.5 | -6.8 | 0.00 | 526 -> 373 |
| trail_D_5 | trail / pad | 78 / 24 | 73.85 | -20.5 | -7.1 | 0.20 | - -> 582 |
| trail_D_6 | trail / guitar | 72 / 32 | 106.67 | -20.5 | -6.9 | 0.00 | - -> 370 |
| trail_D_7 | trail / piano | 78 / 16 | 49.23 | -21.0 | -6.9 | 0.00 | - -> 438 |
| trail_D_8 | trail / ukulele | 73 / 24 | 78.90 | -20.5 | -7.1 | 0.00 | - -> 366 |
| trail_D_9 | trail / glock | 82 / 32 | 93.66 | -20.5 | -6.9 | 0.00 | - -> 396 |
| trail_G_1 | trail / guitar | 78 / 16 | 49.23 | -20.5 | -7.0 | 0.00 | 418 -> 347 |
| trail_G_10 | trail / pad | 72 / 16 | 53.33 | -20.5 | -7.7 | 0.00 | - -> 498 |
| trail_G_11 | trail / guitar | 77 / 24 | 74.81 | -20.6 | -6.8 | 0.00 | - -> 352 |
| trail_G_12 | trail / piano | 80 / 32 | 96.00 | -20.5 | -6.7 | 0.00 | - -> 388 |
| trail_G_2 | trail / piano | 77 / 24 | 74.81 | -20.5 | -6.8 | 0.00 | 414 -> 377 |
| trail_G_3 | trail / ukulele | 81 / 32 | 94.81 | -20.5 | -6.9 | 0.00 | 451 -> 343 |
| trail_G_4 | trail / glock | 78 / 16 | 49.23 | -20.5 | -6.9 | 0.00 | 400 -> 380 |
| trail_G_5 | trail / pad | 82 / 24 | 70.24 | -20.5 | -8.4 | 0.00 | - -> 436 |
| trail_G_6 | trail / guitar | 67 / 24 | 85.97 | -20.5 | -6.8 | 0.00 | - -> 367 |
| trail_G_7 | trail / piano | 68 / 16 | 56.47 | -20.5 | -6.8 | 0.00 | - -> 400 |
| trail_G_8 | trail / ukulele | 75 / 24 | 76.80 | -20.5 | -7.2 | 0.00 | - -> 395 |
| trail_G_9 | trail / glock | 82 / 32 | 93.66 | -20.5 | -7.0 | 0.00 | - -> 393 |
| winter_Am_1 | winter / piano | 58 / 24 | 99.31 | -24.0 | -7.2 | 0.00 | - -> 441 |
| winter_Am_2 | winter / pad | 64 / 16 | 60.00 | -24.0 | -8.6 | 0.15 | - -> 559 |
| winter_Am_3 | winter / glock | 59 / 24 | 97.63 | -24.0 | -7.2 | 0.00 | - -> 548 |
| winter_Am_4 | winter / piano | 60 / 16 | 64.00 | -24.0 | -6.8 | 0.00 | - -> 493 |
| winter_Am_5 | winter / pad | 61 / 24 | 94.43 | -24.0 | -7.9 | 0.20 | - -> 505 |
| winter_Am_6 | winter / glock | 63 / 16 | 60.95 | -24.0 | -7.9 | 0.00 | - -> 511 |
