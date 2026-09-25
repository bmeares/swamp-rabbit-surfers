# Checkpoint: music on real sampled instruments (2026-09-25)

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

## Measurements (stem sum, decoded OGG; before = oscillator score, `tools/audio/music_baseline.json`)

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
