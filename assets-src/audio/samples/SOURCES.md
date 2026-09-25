# Music samples (CC0)

Sampled instruments the music renderer (`tools/audio/music_synth.py` via `tools/audio/sampler.py`) plays.
The audio files are gitignored (source-only repo); `tools/audio/fetch_samples.sh` downloads them, checks
every file against `SHA256SUMS.txt` and unpacks the archives. Only the rendered OGG fragments ship in the game.
Licenses were read from the files themselves (`cc0.txt` / `LICENSE.txt` in each FreePats archive, `vcsl/LICENSE`)
and from the download pages, on 2026-09-25. All are CC0 1.0 Universal: redistribution in a commercial game
is allowed with no attribution required; we credit them anyway (docs/ATTRIBUTION.md).

| Folder | Instrument | Download | License | sha256 |
|---|---|---|---|---|
| guitar/ | FreePats Spanish Classical Guitar 2019-06-18, SFZ+FLAC (48 notes G1-C6, one layer, mono 44.1 kHz; recorded 2008 by roberto@zenvoid.org) | https://freepats.zenvoid.org/Guitar/SpanishClassicalGuitar/SpanishClassicalGuitar-SFZ+FLAC-20190618.7z (page: https://freepats.zenvoid.org/Guitar/acoustic-guitar.html) | CC0 1.0 (archive `cc0.txt`) | 903916921a21662d2237ade7f0e98e55de93cb7b86da219e4e10f4ad385b8f5e |
| piano/ | FreePats Upright Piano KW 2022-02-21, SFZ+FLAC (Kawai upright, stereo, 2 velocity layers, looped bass) | https://freepats.zenvoid.org/Piano/UprightPianoKW/UprightPianoKW-SFZ+FLAC-20220221.7z (page: https://freepats.zenvoid.org/Piano/acoustic-grand-piano.html) | CC0 1.0 (archive `cc0.txt`) | 3a66da3b25a2fd9499d90bcf09f1aee4431825796e249361b48af59b1201e703 |
| ukulele/ | FreePats Ukulele 2026-08-11, SFZ+FLAC (Flight Fireball tenor, C4-C6; the tap / chuck regions are not used) | https://github.com/freepats/ukulele1/releases/download/2026-08-11/Ukulele-SFZ+FLAC-20260811.7z (page: https://freepats.zenvoid.org/GuitarFamily/ukulele.html) | CC0 1.0 (archive `LICENSE.txt`) | d71b66382687175dca8aad53cad3290f6b418d48b6a2c0722af58b372f054bf4 |
| vcsl/glockenspiel/ | VCSL Glockenspiel, `glock_{soft,medium,loud}_*` (18 WAV) | https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e/Idiophones/Struck%20Idiophones/Glockenspiel | CC0 1.0 (`vcsl/LICENSE`, README: "you can do whatever you want with these sounds (even make commercial software)") | per file in SHA256SUMS.txt |
| vcsl/organ/ | VCSL Pipe Organ, Quiet manual `NT5_Man3Quiet_*` (21 WAV) + `Info.txt` (sampled by Simon Dalzell, Ivy Audio) | .../Aerophones/Edge-blown%20Aerophones/Pipe%20Organ/Quiet | CC0 1.0 (VCSL) | per file |
| vcsl/vibes_bowed/ | VCSL Vibraphone, Bowed (6 WAV) | .../Idiophones/Struck%20Idiophones/Vibraphone/Bowed | CC0 1.0 (VCSL) | per file |
| vcsl/cajon/ | VCSL Cajon (18 WAV) | .../Idiophones/Struck%20Idiophones/Cajon | CC0 1.0 (VCSL) | per file |
| vcsl/shaker/ | VCSL Shaker, Small (16 WAV) | .../Idiophones/Struck%20Idiophones/Shaker,%20Small | CC0 1.0 (VCSL) | per file |

VCSL is pinned to commit c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e (2026-01-14); raw files come from
`https://raw.githubusercontent.com/sgossner/VCSL/<commit>/<path>`.

Notes
- VCSL file names count octaves from C3 = 60; `sampler.verify` measured every recording, so the glockenspiel,
  organ and bowed vibraphone are mapped +12 semitones (to where they sound). The guitar and ukulele recordings
  are fine-tuned per note from the same measurement (FreePats guitar A2 was +18 cents, for example).
- VCSL has no guitar, ukulele or upright bass, hence FreePats for those. FreePats' steel-string guitar is
  GPL-3 with an exception (not CC0), so it is not used. Salamander Grand Piano (CC-BY 3.0) was not needed.
- `_cache/` holds decoded 48 kHz float copies (.npy, ~400 MB), `_dl/` the archives; both are disposable.
