# b40 CHAR checkpoint: the stylised character kit

Bennett approved the new characters on 2026-10-07. The kit is **ON** (`game/content/char_kit.gd` `ON_DEFAULT := true`).
- To flip back to the b39 Codex bodies: `SRS_CHAR_KIT=0` or `--no-char-kit`, or set `ON_DEFAULT := false`.
- `SRS_CHAR_KIT=1` / `--char-kit` force it on.

## What changed

### The kit (new assets, built in Blender 5.2, headless)
- **Pipeline:** `blender -b --factory-startup -P blender/characters/build_kit.py [-- --only average_female]` (~45 s for all rigs).
  - `kit_geo.py`: low-poly bmesh helpers (tubes, ellipsoids, slabs, ray-cast face features).
  - `kit_parts.py`: rig measurement, heads/faces, hair, outfits, props, riding helmet.
  - `kit_anims.py`: a small FK/IK poser plus the personality clips.
  - `preview.py`: a Cycles preview on this box, no GPU needed.
- **Built on the Codex rigs:** every glb reuses the Codex skeleton (same 18 bones, same rest pose) and keeps all its clips: NPC idle/walk/talk/sit/wave, and the 16 rider clips. Nothing that plays clips had to change.
- **Output:** `game/assets/characters/{npc,rider}/<name>.glb` + `_lod1.glb` + a `<name>.json` sidecar (variants, triangle counts, palettes, head centre/radius). About 17 MB in total.
  - npc: average/slim/athletic × female/male, child, elder
  - rider: rider_wardrobe_male/female
- **Part names** keep the Codex contract (`body`, `face_*`, `hair_*`, `outfit_*`, plus `hair_tucked` and `hair_under_*` on riders). New parts are `prop_guitar|book|clipboard|bike` and `helmet_riding`.
- **Look:** PS1/PS2 charm with smooth-shaded low poly.
  - Big heads (r ≈ 0.15 m) with oval/round/angular shapes.
  - Faces: black oval eyes with a glint, thick hair-coloured brows (they read at 9 m), lash flicks on women, a nose, a smile, round blush, ears.
  - Glasses, freckles and beard are face variants.
  - Mitten hands with a thumb; shoes with soles (sneaker, leather, cleat, runner, skate, sandal, boot).
- **10 hairstyles:** crop, swept (side part), long, bob, a true high bun, high ponytail with a swept fringe, curls, afro, bald (fringe ring), ball cap. Riders also get tucked plus under_bob/long/ponytail for helmets and hats.
  - Hair caps are closed back to the scalp, so they read as volumes. Long and bob hair are thick double-sided sheets.
- **21 outfits** (outfit colour on the outfit channel):
  - shared: business, casual, cycling, furman, hoodie, sundress
  - NPC: barista, biketaxi, blazer, blazer_skirt, cardigan, gardener, runner, trolley, uniform
  - player: flannel, jogger, rainshell, skater, volunteer, wintercoat
- **Vertex data:**
  - COLOR_0 = authored albedo
  - UV.x × 8 = tint channel (1 outfit, 2 skin, 3 hair, 4 accent)
  - UV.y = baked shade
  - `game/assets/characters/kit.gdshader`: one shared material; per-person colours are **instance uniforms**: outfit (tint or replace), skin, hair plus hair_lift (light hair keeps light brows: b39 Steve's glasses issue), accent (tie, helmet, hair tie).
- **Triangles** (each body; check_b40_char measures 32 bodies):
  - the eight real people: 1.6–2.1k at LOD0 (b39: 11.4–14.4k), 450–700 at LOD1 (b39: 3.6–4.3k)
  - generic crowd bodies: ≈1.5–1.9k at LOD0

### Integration (code)
- **`game/content/char_kit.gd`** (new):
  - `dress()`: picks parts with the same seeded rules as b39, so LOD0 and LOD1 match.
  - **Merges the chosen skinned parts into ONE mesh** (cached per part set, max 320). An NPC is 1 draw call per LOD instead of 4.
  - Sets the instance uniforms. Plays the personality clip as "idle" through a per-player AnimationLibrary; the shared imported library is untouched.
  - Turns off LOD1 shadows. Moves the BWG badge onto the kit chest.
  - Keeps the PackedScenes loaded: a released glb cost ~6 ms to re-read.
  - Uses a curated clothing palette for generic residents. The old hue-from-hash made whole crowds lime.
- **`content.gd`** (scoped):
  - `npc_glb()` returns the kit glb when ON.
  - `npc_body()` merges likeness.json over the row and dresses with `KIT.dress` (LOD0 + LOD1).
  - Every caller is covered: residents, cutscene stand-ins, story concert/parade, events, zoo, airport, ride passenger.
- **`game/assets/characters/likeness.json`:** the eight people's hair, face, outfit, colours, props and idle clip. Data-only, so it's easy to correct.
- **`player.gd`** (visual functions only):
  - `wardrobe_rider` uses the kit rider glb.
  - `apply_look` calls `KIT.apply_rider_look`. Parts stay separate there so the Wardrobe can switch them live.
  - The helmet is the kit's `helmet_riding` (accent = the chosen helmet colour), shown for helmet outfits and while riding. The legacy Codex helmet glb isn't used with the kit.
- **`gear_visuals.gd`:** head gear (hats, helmet add-ons) gets a fit transform from the Codex head onto the bigger kit head (`kit_head_fit` meta on the skeleton).
- **`crowd.gd` `_rider`:** crowd riders are seeded kit riders, merged to one mesh per LOD, with helmets in cycling/skater.
- **Unchanged:** the far crowd LOD (crowd_lod.gd PS2 meshes) and `npc_tint.gdshader`. The shader still serves the Codex fallback.

### Personality idles (kit_anims.py, keyed on every bone)
| person | idle clip | what |
|---|---|---|
| Steve Eager | idle_guitar | guitar slung on a strap; left hand turns a peg at the headstock, right hand plucks; head tilted to listen |
| Mary McGowan | idle_bike | her green bike stands at her right; she presses the saddle and looks down the front wheel |
| Knox White | idle_wave | stands, then a warm wave beside his head every 4 s |
| Shanna Raines | idle_book | a red book hugged to her chest; glances down at it |
| Cameron Campbell | idle_clipboard | clipboard tilted up in her left arm, pen ticking in her right |
| Shannon Lavrin | idle_tour | a tour guide's open-handed gesture toward the view |
| Tina Belge | idle_listen | hands clasped, nodding |
| Main St Mike | idle_pizza | hands on hips, looking down Main |

Props held in a pose (book, clipboard, pen) are authored where they sit in that pose and mapped back to rest space through the carrying bone (`kit_anims.HOLD`). Props therefore follow the hand in every clip.

## The eight (likeness.json)
- **Knox White:** silver-white side-parted hair, navy suit, white shirt, green striped tie.
  - Ref: https://commons.wikimedia.org/wiki/File:Knox_White.jpg (2009). Bennett OK'd the green tie.
- **Shannon Lavrin:** voluminous shoulder-length blonde hair (ref: WSPA 2023 swearing-in photo, https://digital-release.wspa.com/news/local-news/shannon-lavrin-named-city-manager-in-greenville/) in the pink suit (Bennett's choice).
- **No confident web reference found** (stylised guesses, which Bennett approved to ship):
  - Mike: short dark hair, beard, red pizza apron
  - Steve: long white hair, slate tee, guitar
  - Mary: high ponytail, green BWG jersey, bike
  - Tina: brown bob, teal suit
  - Shanna: dark bob, plum cardigan and charcoal skirt, book
  - Cameron: high brown bun, cornflower blazer, charcoal trousers, clipboard
- Reference photos stay in `/mnt/data_pool/srs-scratch/b40/char/refs/` (not committed). Immich has no named people, and CLIP search can't identify them.

## Verification
- **`tools/check_b40_char.gd`** (headless, ~20 s): **619 passed, 0 failed**. It checks:
  - the eight use the kit, none has glasses, each has their idle and prop
  - the kit has fewer mesh instances and triangles than b39
  - every player wardrobe outfit/build/hair combination, walking and riding: parts shown, helmet when covered, hat mounted only without a helmet
  - crowd riders merged with 2 LODs
- **Headless numbers** (32 bodies: the eight + 24 crowd looks):
  - **LOD0: 128 → 33 mesh instances, 405k → 60k tris**
  - **LOD1: 128 → 33 mesh instances, 127k → 17k tris**
  - body build 15.5 → 4.4 ms (first build of a look), **1.0 ms** for a cached look (both LODs)
- **Smoke with the kit on** (`tools/smoke/run_smoke.sh`, 15:15, build/smoke/20261007-151509):
  - 14/16 PASS, including boot, story (all eight in town, missions with the real givers), stream (4.7 km with crowd and traffic, 87 fps headless), rhythm and zoo.
  - The 2 FAILs are parse errors in `home/home.gd:777` and `home/room.gd:398-403`, another agent's in-progress files. No errors in kit files.
  - Re-run once home/ compiles.
- **Crowd cost, Mac M1, Metal**: 96 animated residents in a plaza, 1280x800, vsync off; `tools/render_b40_char.gd`, swap 958 MB used (Mac not rebooted).

  | | draw calls | primitives | frame |
  |---|---|---|---|
  | b39 Codex | 1429 | 4.48 M | 8.34 ms |
  | b40 kit | **361** | **0.66 M** | 8.33 ms |

  - Draw calls are down 4×, primitives 6.8×.
  - Frame time is equal on the M1 at this load: the scene is CPU/animation bound there. The saving matters most on Deck/Android GPUs and in shadow passes.

## Stills
- **Final record (approved look):** `build/b40/char/final/`
  - lineup_test_{face,stage,far,row_9m,row_45m}.png (unlabelled A–H)
  - contact_{face,stage,far}.png, row_9m.png, row_45m.png
  - before_after_{face,stage,far}.png (b39 vs b40)
  - player_wardrobe.png, player_faces.png
  - crowd_sample.png
  - crowd_perf.png / crowd_perf_b39.png
- `build/b40/char/`:
  - first lineup (before the fixes): `lineup_test_{face,stage,far,row_9m,row_45m}.png` (unlabelled, A–H), `contact_*.png`, `row_9m.png`, `row_45m.png`, `before_after_{face,stage,far}.png`, `player_wardrobe.png`, `player_faces.png`
- The lineup answer key is outside the build dir: `/mnt/data_pool/srs-scratch/b40/char/lineup_key.txt`.
- **Tools:**
  - `tools/render_b40_char.gd` (Mac stills plus the crowd perf scene)
  - `tools/mac_b40_char.sh` (sync, import, render kit + old)
  - `tools/b40_char_sheets.py` (labelled sheets, lineup, before/after)

## Files needing a rebake
- None. The kit is built at runtime from the glbs; launch caches hold no NPC bodies.

## Invented mechanics
- None. Props and idles are cosmetic. Mary's bike is decoration, not rideable.

## Open issues
- Bennett's own descriptions of Mike, Steve, Mary, Tina, Shanna and Cameron may refine likeness.json later. It's data only: edit, then rebuild nothing.
- **Pack size (RELEASE):** the Codex `assets/v2/npc` (59 MB) and `assets/v2/rider` (23 MB) glbs are now only the flag-back fallback, plus `rider_<outfit>.glb` for non-wardrobe outfits. They could be excluded from the Android preset once the kit has shipped once.
- Knox (elder rig, stooped): the white shirt V under his lapels barely shows. The tie reads; this is cosmetic.
- Story NPCs never walk. If a cutscene walks Mary, her bike walks with her (it is parented to her root).

## CHAR2 (2026-10-07): likeness from Bennett's reference photos
Bennett's photos of five people are in `~/Downloads/gvl-references/`. They were not copied into the repo. Only hair, skin, build and signature clothing colours were taken from them; there is no face likeness. All changes are in `game/assets/characters/likeness.json` (with `_why` and `_sources` per person), plus new kit parts.
- **Steve Eager:**
  - Hair: long straight ash-blonde/grey (`#CBBC98`), was white.
  - Skin: fair-tanned.
  - Outfit: new `henley`, a long-sleeve blue henley with a white tee showing at the neck, faded jeans, a brown belt, black leather wrist cuffs and brown boots.
  - Face (main's fix: he read as a woman): the new `stubble` face, with a square (angular) jaw, low heavy straight brows, no lashes or blush, and a light stubble shadow (skin channel, works with any hair colour).
  - Build: broader, `body_scale` 0.97/1.06/0.97 instead of 0.82/1.13/0.86.
  - Hair: the new `mane` style. It is the long cut swept back off a bare forehead with no fringe, because the `long` fringe hid his brows and still read female in the 17:51 Mac stills. The local Cycles check is `/mnt/data_pool/srs-scratch/b40/char2/steve_preview.png`.
  - Kept: guitar and `idle_guitar`. Still no glasses (the photo has none either).
- **Shannon Lavrin:**
  - **Keeps the pink suit** (unchanged).
  - Hair: new `wavy` style, a voluminous wavy shoulder-length cut with a side-swept fringe, golden blonde `#DDBB76`.
  - Skin: fair-rosy.
- **Tina Belge:**
  - Body: `slim` rig.
  - Hair: `long`, straight dark brown (`#4A2C1E`) with a centre part. It was a bob.
  - Outfit: new `vest_top`, a grey sleeveless button vest top with a skin V-neck and dark trousers. It was a teal suit.
  - Kept: `idle_listen`.
- **Mary McGowan:**
  - Hair: new `lowbun`, an auburn (`#8E4F2C`) low messy bun with wisps. It was a high ponytail.
  - Face: `freckles`.
  - Outfit: forest-green `casual` tee (the BWG chest badge stands in for the bike "GVL" graphic) with jeans. It was the cycling jersey with shorts.
  - **Helmet:** new prop `prop_helmet` (the rider kit's helmet, accent `#7A8088` grey). It is worn because she wears one in the photo.
  - Kept: bike and `idle_bike`.
- **Cameron Campbell:**
  - **Hair: the bun is dropped.** The photo shows long wavy brown hair worn down, so she now has `wavy` hair in `#6E4A2C`.
  - Outfit: new `pantsuit`, bright kelly-green jacket and trousers over a black blouse. It was a cornflower blazer with charcoal trousers.
  - Face: `round`.
  - **The clipboard and `idle_clipboard` are kept.** The photo shows an award, not a clipboard; main/Bennett can drop it if wanted.
- **At 45 m:**
  - Tina (grey top, dark legs), Shanna (plum, unchanged) and Cameron (all bright green) separate by colour.
  - Mary (green tee, blue jeans, grey helmet, bike) and Cameron are both green, but Cameron is green head to toe and Mary has the bike.
- **Kit additions** (`blender/characters/kit_parts.py`, `build_kit.py`; rebuilt all 10 rigs, ~70 s):
  - Hair: `wavy` (772 / 204 tris), `lowbun` (398 / 98).
  - Outfits, on every NPC rig: `henley`, `vest_top`, `pantsuit` (~705 / 214–238 tris).
  - Prop: `helmet` on the prop rigs (298 / 66).
  - Kit size: 17 → 19 MB.
  - Other parts are unchanged in shape. The previous glbs and blender scripts are backed up at `/mnt/data_pool/srs-scratch/b40/char2/{characters_before,blender_before}`.
- **Triangles** (LOD0 / LOD1):
  - Steve: 2125 / 624
  - Shannon: 2129 / 578
  - Tina: 1967 / 540
  - Mary: 2462 / 726 (bike + helmet)
  - Cameron: 2233 / 590
- **Verification:** `tools/check_b40_char.gd` **619 passed, 0 failed**. Kit totals for 32 bodies: LOD0 33 mi / 60.9k tris, LOD1 17.1k.
- **Stills** (Mac, one session 16:10–16:13; swap 1121 MB used):
  - `build/b40/char/final/` re-rendered: contact_*, row_9m/45m, lineup_test_*, before_after_* (b39 vs b40 CHAR2), player_*, crowd_sample. crowd_perf* is unchanged.
  - The ref-vs-character sheet is NOT in the repo: `/mnt/data_pool/srs-scratch/b40/char2/ref_vs_char.png`. Its columns are: photo | CHAR face/9 m | CHAR2 face/9 m/45 m.
  - Raw stills: `/mnt/data_pool/srs-scratch/b40/char2/mac/kit/`.
  - The previous final sheets are backed up in `/mnt/data_pool/srs-scratch/b40/char2/bak_final/`.
- **Rebake:** none. **Invented mechanics:** none. Mary's helmet is cosmetic.
- **Helmet (main's fix):** `riding_helmet` is now a smooth, rounded commuter shell (more segments) with five shallow dark slots flush on top and a darker rim band along the lower edge.
  - The spiky vent boxes and the black brim slab are gone.
  - Shared by Mary's `prop_helmet`, the player's `helmet_riding` and crowd riders: 374 / 66 tris.
- **Cameron (main):** keeps the clipboard and her hair down.
- **Re-verified** after these fixes (including `mane`): check_b40_char **619 passed, 0 failed**. Kit totals: LOD0 61.2k tris, LOD1 17.2k. Steve: 2149 / 636 tris.
- **Open:**
  - Final Mac session 18:08–18:11 (swap 1047 MB used): `build/b40/char/final/` and `/mnt/data_pool/srs-scratch/b40/char2/ref_vs_char.png` show the final state (mane Steve, new helmet).
  - Steve's stubble shadow does NOT show in Godot. The kit shader replaces skin-channel colour with the skin tint, so the authored darker value is lost (it only shows in the Cycles preview). The bare forehead, heavy straight brows, square jaw and no lashes/blush carry the masculine read. A visible stubble would need a non-skin channel or a shader tweak; it's cosmetic, so it's left for later if wanted. Re-render: `MODES=kit tools/mac_b40_char.sh /mnt/data_pool/srs-scratch/b40/char2/mac`, then `python3 -I /mnt/data_pool/srs-scratch/b40/char2/ref_sheet.py ~/Downloads/gvl-references /mnt/data_pool/srs-scratch/b40/char/mac3/kit /mnt/data_pool/srs-scratch/b40/char2/mac/kit /mnt/data_pool/srs-scratch/b40/char2/ref_vs_char.png`, and the sheets as in the steps above.
  - Cameron's highlights are a single hair tint (no streaks).
