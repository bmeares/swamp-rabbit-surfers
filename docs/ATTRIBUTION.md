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

## Field recordings (ambience beds)

| Recording | Author | Source | License | Used as |
|---|---|---|---|---|
| fs321886.mp3, fs458711.mp3, fs165108.mp3 | nsmusic; Fabrizio84; LXX.70 (freesound.org) | https://freesound.org/people/nsmusic/sounds/321886/ https://freesound.org/people/Fabrizio84/sounds/458711/ https://freesound.org/people/LXX.70/sounds/165108/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_falls_near` (tools/audio/import_field.py, 2026-09-25) |
| fs458711.mp3, fs165108.mp3 | Fabrizio84; LXX.70 (freesound.org) | https://freesound.org/people/Fabrizio84/sounds/458711/ https://freesound.org/people/LXX.70/sounds/165108/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_falls_far` (tools/audio/import_field.py, 2026-09-25) |
| fs446019.mp3 | BurghRecords (freesound.org) | https://freesound.org/people/BurghRecords/sounds/446019/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_reach` (tools/audio/import_field.py, 2026-09-25) |
| fs523389.mp3, fs403051.mp3 | Anya_Media; teadrinker (freesound.org) | https://freesound.org/people/Anya_Media/sounds/523389/ https://freesound.org/people/teadrinker/sounds/403051/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `wind_light` (tools/audio/import_field.py, 2026-09-25) |
| fs482990.mp3, fs160494.mp3 | priesjensen; Bansemer (freesound.org) | https://freesound.org/people/priesjensen/sounds/482990/ https://freesound.org/people/Bansemer/sounds/160494/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `people_murmur` (tools/audio/import_field.py, 2026-09-25) |
| fs76693.mp3, fs324894.mp3, fs242244.mp3 | moxobna; deleted_user_2104797; ehohnke (freesound.org) | https://freesound.org/people/moxobna/sounds/76693/ https://freesound.org/s/324894/ https://freesound.org/people/ehohnke/sounds/242244/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `laugh_1..6` (tools/audio/import_field.py, 2026-09-25) |
| fs482990.mp3 | priesjensen (freesound.org) | https://freesound.org/people/priesjensen/sounds/482990/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `chatter_1..6` (tools/audio/import_field.py, 2026-09-25) |
| fs635877.mp3, fs54545.mp3 | Wax_vibe; Heigh-hoo (freesound.org) | https://freesound.org/people/Wax_vibe/sounds/635877/ https://freesound.org/people/Heigh-hoo/sounds/54545/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `dog_bark_1..4` (tools/audio/import_field.py, 2026-09-25) |

Since 2026-09-25 the water beds (`river_falls_near`, `river_falls_far`, `river_reach`) and the default wind bed
(`wind_light`) are these CC0 field recordings, not synthesis (the sentence under "Audio" above predates them).
Downloads (freesound.org HQ previews), sha256s and the exact import commands: `tools/audio/fetch_field.sh` and
`assets-src/audio/field/SHA256SUMS.txt`. Every other ambience bed and effect is still synthesized by
tools/audio/synth.py. Bennett's own recordings added with `tools/audio/import_field.py` get a row here automatically.
The people layer (`people_murmur`, `laugh_1..6`, `chatter_1..6`, `dog_bark_1..4`) is cut from the CC0 recordings in
the rows above by the same tool (`--oneshots`), low-passed so no speech is intelligible.

Aerial imagery (terrain colour, map "Aerial" view): **Imagery: SC RFA via Swamp Rabbit Analytics** (South Carolina RFA
orthoimagery through https://api.swamprabbitanalytics.com/tiles/sc; USGS imagery as a floor where SC has no tile).
The game must show this line wherever the aerial is visible (the map's Aerial view, and the credits because the terrain
is tinted by it). Interim layer until the City of Greenville's imagery arrives. `tools/bwg/export_aerial.py`,
docs/CHECKPOINT-aerial.md.
