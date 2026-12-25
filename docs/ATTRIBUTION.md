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
| Noto Sans Symbols 2 and Noto Sans Symbols (b93: subset to the arrows, technical, box, geometric, misc-symbol and dingbat blocks, vertical metrics set to 0.95 / 0.25 em so a fallback never makes a line taller than Source Sans / Fraunces as `NotoSansSymbols2-UI.ttf` / `NotoSansSymbols-UI.ttf`; upstream sha256 d0e98e9a... / c4a0a80f...) | The Noto Project Authors | https://github.com/notofonts/symbols | SIL Open Font License 1.1 (`game/ui/fonts/notosymbols/OFL.txt`) | glyph fallback for every UI font (★ ☆ ◎ ⏱ ⌕ ↺ ...) |
| Noto Sans Mono (b93: wght 400 instance, subset to the box-drawing and other symbol code points the Noto Symbols subsets lack, as `NotoSansMono-UI.ttf`; same 0.95 / 0.25 em metrics) | The Noto Project Authors | https://github.com/notofonts/latin-greek-cyrillic | SIL Open Font License 1.1 (`game/ui/fonts/notosymbols/OFL.txt`) | glyph fallback (the on-screen keyboard caret │) |
| Inter Medium (b93: subset to 13 arrow / symbol code points no other bundled font has, e.g. ↺, as `Inter-UI.ttf`; same metrics) | Rasmus Andersson (The Inter Project Authors) | https://github.com/rsms/inter | SIL Open Font License 1.1 (`game/ui/fonts/notosymbols/OFL-Inter.txt`) | glyph fallback (↺) |

## Field recordings (ambience beds)

| Recording | Author | Source | License | Used as |
|---|---|---|---|---|
| fs321886.mp3, fs458711.mp3, fs165108.mp3 | nsmusic; Fabrizio84; LXX.70 (freesound.org) | https://freesound.org/people/nsmusic/sounds/321886/ https://freesound.org/people/Fabrizio84/sounds/458711/ https://freesound.org/people/LXX.70/sounds/165108/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_falls_near` (tools/audio/import_field.py, 2026-09-25) |
| fs458711.mp3, fs165108.mp3 | Fabrizio84; LXX.70 (freesound.org) | https://freesound.org/people/Fabrizio84/sounds/458711/ https://freesound.org/people/LXX.70/sounds/165108/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_falls_far` (tools/audio/import_field.py, 2026-09-25) |
| fs446019.mp3 | BurghRecords (freesound.org) | https://freesound.org/people/BurghRecords/sounds/446019/ | CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/) | `river_reach` (tools/audio/import_field.py, 2026-09-25) |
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

## External CC0 model packs (evaluation round, 2026-09-26; docs/CHECKPOINT-external.md)

Converted to our contract by `tools/external/convert.py` into `game/assets/v2/external/<category>/` (catalogs:
`external_catalog.json`). Downloads are local only (`assets-src/external/`, gitignored); per-file sha256 of every source
file used, the licence evidence file and its sha256 are in `assets-src/external/SOURCES.json` (tracked). They are
evaluation copies: every export preset leaves out `res://assets/v2/external/`, so none of them is in a download.

The animals in the game are our own models: dogs, birds, deer, fox and the zoo's animals, with the riders' helmets, packs
and baskets, are built by the Blender scripts in `assets-src/wildlife/` (`dogs.py`, `birds.py`, `forest.py`, `zoo.py`,
`gear.py`; since 2.67.0).

| Pack | Author | Source | License (evidence) | Converted |
|---|---|---|---|---|
| Ultimate Stylized Nature Pack | Quaternius | https://quaternius.com/packs/ultimatestylizednature.html | CC0 1.0 (pack `License.txt`) | 17 foliage (`usn_*`) |
| Ultimate Nature Pack | Quaternius | https://quaternius.com/packs/ultimatenature.html | CC0 1.0 (pack `License.txt`) | 6 foliage (`un_*`) |
| Ultimate Animated Animals | Quaternius | https://quaternius.com/packs/ultimateanimatedanimals.html | CC0 1.0 (pack `License.txt`) | deer, stag, fox, husky, shiba (`uaa_*`) |
| Dog, Raccoon, Bunny, Bird | Quaternius (via Poly Pizza) | https://poly.pizza/m/2kUk0QqpCg, /m/xMmx6VQP3r, /m/irZjWFARyl, /m/gYYC0gYMnw | CC0 1.0 (model pages, "Licence":"CC0 1.0") | `pp_*` |
| Cars | Quaternius | https://quaternius.com/packs/cars.html | CC0 1.0 (pack `License.txt`) | `q_sedan`, `q_compact`, `q_suv`, `q_taxi` |
| Public Transport | Quaternius | https://quaternius.com/packs/publictransport.html | CC0 1.0 (pack page; no licence file in the Drive folder) | `q_bus`, `q_schoolbus`, `qt_*` |
| Modular Streets | Quaternius | https://quaternius.com/packs/modularstreets.html | CC0 1.0 (pack `License.txt`) | `q_stop_sign`, `q_streetlight`, `q_traffic_light` |
| Nature Kit | Kenney | https://kenney.nl/assets/nature-kit | CC0 1.0 (`License.txt`) | `kn_*` |
| Car Kit | Kenney | https://kenney.nl/assets/car-kit | CC0 1.0 (`License.txt`) | `k_sedan`, `k_suv`, `k_van`, `k_pickup`, `k_delivery` |
| City Kit (Roads) | Kenney | https://kenney.nl/assets/city-kit-roads | CC0 1.0 (`License.txt`) | `k_cone`, `k_stop_sign`, `k_traffic_light`, `k_streetlight`, `k_dumpster` |
| City Kit (Suburban) 2.0 | Kenney | https://kenney.nl/assets/city-kit-suburban | CC0 1.0 (`License.txt`) | `ks_planter` |
| KayKit City Builder Bits 1.0 | Kay Lousberg (KayKit) | https://github.com/KayKit-Game-Assets/KayKit-City-Builder-Bits-1.0 | CC0 1.0 (`LICENSE.txt`) | `kk_*` |
| fs523389.mp3 | Anya_Media (freesound.org) | https://freesound.org/people/Anya_Media/sounds/523389/ | CC0 1.0 | `wind_light` (tools/audio/import_field.py, 2026-09-30) |
| fs523389.mp3 | Anya_Media (freesound.org) | https://freesound.org/people/Anya_Media/sounds/523389/ | CC0 1.0 | `wind_mountain` (tools/audio/import_field.py, 2026-09-30) |
| fs523389.mp3 | Anya_Media (freesound.org) | https://freesound.org/people/Anya_Media/sounds/523389/ | CC0 1.0 | `leaves_rustle_fall` (tools/audio/import_field.py, 2026-09-30) |

Poly Haven models were inventoried and not converted (photoscanned, 0.3M to 7.8M triangles per tree, photo PBR that
the art direction rules out). Poly Pizza "Poly by Google" animals are CC-BY 3.0, not CC0, and were excluded.


### Mission score (2.4.0)

Pizza Pedal, Neighborhood Helpers, and Parade Roll are original arrangements generated by `tools/audio/build_mission_music.py`, using the CC0 FreePats guitar, upright piano and ukulele samples credited above. Drum/shaker sounds are synthesized. Steve Eager’s Greenville recording keeps its original tempo and dynamics; b78 uses a constant gain to the shared -18 LUFS target and the common Vorbis profile; `tools/audio/build_concert_chart.py` analyses its onset envelope to create gameplay note timing, not new audio.

Gymnopedie: music by Ben Lord, used by the neighborhood missions and Party Mode at its original tempo. The full 230.4-second `Gymnopede_Loop.mp3` supplied on 2026-10-18 replaces the earlier demo loop. b78 converts it from the supplied source to 48 kHz stereo Vorbis, nominal 128 kbps, with a constant gain to -18 LUFS while retaining its tempo and dynamics. Source and encoded SHA-256 hashes are in the mission audio manifest. Neighborhood Helpers is kept on disk but no longer selected. The in-game Music credit reads “Music by Ben Lord. ‘Greenville’ by Steve Eager.”

Party playground themes (b58, 2026-10-12): Hideaway Hop (Manhunt, A minor, 94 BPM), Crown Scramble (Crown Chase, D major, 118 BPM), and Across the Playground (British Bulldog, G major, 108 BPM) are original arrangements generated by `tools/audio/build_party_playground.py`. They use the CC0 guitar, upright piano, ukulele, glockenspiel, and cajon samples credited above. The short search, crown-transfer, and wave cues use the same CC0 glockenspiel samples. These arrangements remain credited assets; b59 selects the chiptune playlist described below. Theme and cue loudness, duration, and decoded peaks are recorded in the audio manifests.

Party chiptunes (b59 / b61): `trail_dash.ogg`, `pixel_picnic.ogg`, and `rabbit_rally.ogg` began as b59 original chiptunes (`tools/audio/build_party_chiptunes.py`) and were replaced in b61 by original chiptune arrangements of public-domain classical melodies (Beethoven's *Ode to Joy*, Mutopia-2009/08/05-528; Mozart's *Eine kleine Nachtmusik*, Mutopia-2018/08/04-2230; Grieg's *In the Hall of the Mountain King*, Mutopia-2013/12/07-1888), with synthesized percussion and no external samples or recordings. Full score credits and hashes are in `game/assets/v2/audio/party/manifest.json`. In 2.68.0, Party Mode (`game/games/catalog.gd`) plays `trail_dash.ogg` (Swamp Rabbit Run), `rabbit_rally.ogg` (Duck Derby), `manhunt.ogg`, `bulldog.ogg`, `race.ogg`, and the four b88 tracks below, with Ben Lord's `gymnopedie.ogg` in the lobby.

Liebestraume: music by Ben Lord. The full `Liebestraume.wav` recording supplied on November 6, 2026 replaces the earlier `LiebestraumeDemo.mp3` in b80. Its complete 131.657143 seconds (5,806,080 stereo PCM16 frames at 44.1 kHz) are retained at the original tempo. The runtime file uses 48 kHz stereo Vorbis, nominal 128 kbps, and a constant -8.05 dB gain to the shared -18 LUFS target; no trimming, time stretch, limiting or dynamics compression is applied. The preserved source is `assets-src/audio/Liebestraume.wav`; source and encoded SHA-256 hashes, measured loudness, true peak and processing are in the mission audio manifest and `docs/audio-b78-profile.json`. The earlier source and release recording remain preserved separately. In b93 the looping recording `Liebestraume_Looped.wav` (supplied November 10, 2026) replaces it: all 526.628571 seconds (23,224,320 stereo PCM16 frames at 44.1 kHz) at the original tempo, with a constant -8.00 dB gain to the same -18 LUFS target and no trimming, time stretch, limiting or dynamics compression. Its source is `assets-src/audio/Liebestraume_Looped.wav`; the earlier source stays beside it and the 2.60.0 encode is kept at `build/b93/audio/liebestraume-2.60.0.ogg`. Since 2.68.0 (after the old `game/party/` mode was removed), it loops under the Story chapters One Trail, Many Lines, Connections for Everyone, Room to Grow and The Next Falls Park Chapter; `Gymnopedie` plays in the new Party lobby (`game/games/snd.gd`).


### Party score and audio encoding (b78, 2026-11-06)

The b88 score replaces the four b78 synthesized compositions at their existing runtime paths. Greenway Morning (112 BPM), Main Street After Dark (102 BPM), Unity in the Air (116 BPM), and West End Weekend (120 BPM) are original arrangements of a shared Greenville theme, generated by `tools/audio/build_party_b88.py`. They use the credited CC0 FreePats guitar and upright piano multisamples above, with original synthesized soft percussion. No third-party compositions are used. The arrangements keep space between melody statements, use warm filtering and a short room ambience, and match the supplied recordings at -18 LUFS. Composition source, encoded SHA-256, tempo, loudness, peaks and loop-boundary measurements are in `game/assets/v2/audio/party/manifest.json`. New drafting, corner exit, landing and spring cues, and the shorter, softer foam-blaster sound, are also original synthesis from that generator. Ben Lord's supplied recordings remain unchanged in b88.

The b93 Party cues (comic bonk/pow/bop hits, cartoon explosion, turret fire and overheat, knockdown, foam zap, power-up, drift scrub and boost, final lap, fort down and overtime stings) are original deterministic synthesis from `tools/audio/build_party_b93.py`: modal woodblock tones, additive brass, filtered noise. They use no samples, recordings or third-party compositions.

`tools/audio/standardize_b78.py` sets all shipped OGG assets to Vorbis / 48 kHz, with nominal 64 kbps mono or 128 kbps stereo. Existing mono/stereo imaging and purposeful ambience/SFX loudness are preserved. Ben Lord's and Steve Eager's supplied recordings use a single constant gain to -18 LUFS, with no tempo change or dynamics compression. The full encoded-file audit is `docs/audio-b78-profile.json`; its check mode verifies encoding profiles and file hashes. Original sources/backups remain separate from game exports.

For future third-party music choices, [CC0](https://creativecommons.org/publicdomain/zero/1.0/) permits reuse without attribution; [Incompetech's free Creative Commons option](https://incompetech.com/music/royalty-free/licenses/) requires the generated music credit. No music from either collection was downloaded or added for b78.

### December 2026 additions (2.67.3 and 2.68.0)

- **Everyday music (2.67.3):** Five pieces in `game/assets/v2/audio/music_b40/` (*The Long Way to TR*, *Blue Heron Bend*, *Mittens on the Radiator*, *Where the Water Slows*, *Open at Nine*) generated in-repo by `tools/audio/music_astra.py` from the credited CC0 FreePats and VCSL samples above (`game/assets/v2/audio/music_b40/manifest.json`).
- **Sounds (2.68.0):** `game/content/stops/bell.ogg` (Furman Lake stop bell), pure NumPy synthesis from `tools/audio/build_stop_bells.py` (no recordings). The Greenville Cup kart hum in `game/games/cup/race.gd` is synthesized at runtime in GDScript.
- **Models and illustrations (2.68.0):** All new and rebuilt models and pictures are original project assets generated in-repo (no third-party models, textures, or photos):
  - Party Mode models (`game/games/art/*.glb`, 25 files): `assets-src/party/build.py`.
  - Room to Grow play yard models and wish icons (`game/content/room_to_grow/art/*.{glb,png}`): `assets-src/room_to_grow/build.py`.
  - World Mission stop drawings (`game/content/stops/art/*.png`, 11 files): `tools/build_stop_drawings.py`.
  - Story errand props (`game/content/gigs/*.glb`, 3 files): `assets-src/gigs/build.py`.
  - Rebuilt town props, ambient vehicles, landmarks, Unity Park, Travelers Rest shops, downtown planters, foliage crowns, and lifted downtown blocks (`game/assets/v2/{props,vehicles,landmarks,foliage/canopy,downtown}/`, `game/assets/v3/{unity,north,town}/`): `assets-src/december24/`, `assets-src/build_tree_canopy.py`, and `assets-src/downtown/raise_sunk.py` (downtown massing base remains the City of Greenville Downtown Design District model, credited in `docs/DATA_SOURCES.md`).
  - Loading screens (`game/ui/loading/{party,derby}.png`) and website screenshots (`tools/landing/shots/party-{karts,ducks,ball}{,-720}.jpg`): captured in-game in Godot.
- **Fonts:** Unchanged in 2.68.0 (the five bundled OFL 1.1 families above and the two website subsets in `tools/landing/fonts/`).
