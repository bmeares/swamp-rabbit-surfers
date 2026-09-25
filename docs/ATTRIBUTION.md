# Third-party assets (all CC0 unless noted)

| Asset | Author | Source | License | Used for |
|---|---|---|---|---|
| Bark Willow 02 | Charlotte Baglioni | https://polyhaven.com/a/bark_willow_02 | CC0 (https://polyhaven.com/license) | generic fissured bark region of the shared botanical atlas |

Sources and hashes for each download live in `assets-src/textures/cc0/<name>/SOURCE.json`.
Map data: OpenStreetMap contributors (ODbL); Bike Walk Greenville prod database layers (see docs/DATA_SOURCES.md).
Audio: ambience and effects are synthesized in-repo by tools/audio/synth.py (no recordings). The music
(tools/audio/music_synth.py) is rendered offline from these sampled instruments; only the rendered OGG
fragments ship in the game. Downloads, pinned versions and sha256s: `assets-src/audio/samples/SOURCES.md`
and `SHA256SUMS.txt` (fetch with `tools/audio/fetch_samples.sh`).

| Instrument (music) | Author | Source | License | Used for |
|---|---|---|---|---|
| Spanish Classical Guitar (FreePats, 2019-06-18) | Roberto (roberto@zenvoid.org), FreePats project | https://freepats.zenvoid.org/Guitar/acoustic-guitar.html | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | fingerpicked nylon guitar, all moods except night |
| Upright Piano KW (FreePats, 2022-02-21) | Gonzalo and Roberto, FreePats project (Kawai upright of Inma Martínez de Miguel) | https://freepats.zenvoid.org/Piano/acoustic-grand-piano.html | CC0 1.0 | sparse piano melody, downtown bass and comping, night notes, music box chords |
| Ukulele (FreePats, 2026-08-11) | Mateusz Dąbrowski, FreePats project | https://freepats.zenvoid.org/GuitarFamily/ukulele.html (https://github.com/freepats/ukulele1) | CC0 1.0 | dawn accents (odd trail fragments) |
| Glockenspiel | Versilian Studios, Versilian Community Sample Library (VCSL) | https://github.com/sgossner/VCSL (Idiophones/Struck Idiophones/Glockenspiel) | CC0 1.0 (https://github.com/sgossner/VCSL/blob/master/LICENSE) | dawn accents (even trail fragments), December music box |
| Pipe Organ, Quiet manual | Simon Dalzell (Ivy Audio) for VCSL | https://github.com/sgossner/VCSL (Aerophones/Edge-blown Aerophones/Pipe Organ/Quiet) | CC0 1.0 (VCSL; Info.txt: redistribution granted by Versilian Studios, credit encouraged) | pad body, low-passed |
| Vibraphone, Bowed | Versilian Studios (VCSL) | https://github.com/sgossner/VCSL (Idiophones/Struck Idiophones/Vibraphone/Bowed) | CC0 1.0 | pad shimmer (top voice) |
| Cajon, Shaker (Small) | Versilian Studios (VCSL) | https://github.com/sgossner/VCSL (Idiophones/Struck Idiophones/Cajon, Shaker, Small) | CC0 1.0 | festival percussion layer (layer_brushes) |

Fonts (menus, `game/ui/fonts/`; each family's license ships beside it as `OFL.txt`). Downloaded from the google/fonts
repository (https://github.com/google/fonts, main at 23e54b51, 2026-09-25); files renamed from their upstream
variable-font names, contents unmodified.

| Font | Author | Source | License | Used for |
|---|---|---|---|---|
| Fraunces (variable: opsz, wght, SOFT, WONK; upstream `Fraunces[SOFT,WONK,opsz,wght].ttf`, sha256 177ff6c0...58abbb) | The Fraunces Project Authors (Undercase Type: Phaedra Charles, Flavia Zimbardi) | https://github.com/google/fonts/tree/main/ofl/fraunces (https://github.com/undercasetype/Fraunces) | SIL Open Font License 1.1 (`game/ui/fonts/fraunces/OFL.txt`) | title, headings |
| Source Sans 3 (variable: wght; upstream `SourceSans3[wght].ttf`, sha256 042fe2cc...d833b) | Adobe (Paul D. Hunt), Reserved Font Name "Source" | https://github.com/google/fonts/tree/main/ofl/sourcesans3 (https://github.com/adobe-fonts/source-sans) | SIL Open Font License 1.1 (`game/ui/fonts/sourcesans3/OFL.txt`) | buttons, body, small caps, loading tips |
