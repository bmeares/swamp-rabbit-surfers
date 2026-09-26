# Checkpoint: stylised people (2026-09-25)

Bennett, after playing: "the NPCs are very creepy; redesign them." Every person asset was rebuilt in the
art-direction style (Firewatch / Sable / A Short Hike) on Codex's existing rigs and clips. Game code is unchanged.

## What was creepy (before: `assets-src/npc/renders/before_*.png`)
- Semi-realistic heads at ~1:8, small against long bodies; sculpted brow ridges, noses, lips, jaw and philtrum.
- Tiny white-sclera eyes with pinpoint irises: a fixed, unblinking stare; flat unsmiling mouths.
- Long thin necks, boxy shoulders, stiff mannequin proportions; five-finger realistic hands.
- Photo-ish skin shading from normal maps; ragged hem gaps showing skin strips; white bulbous shoes on black plates.
- Legacy bodies (slim/average/athletic/sturdy.glb) rendered white heads (content.gd leaves skin tint white for them).

## Redesign rules
- Proportions: head about 1:6.5 of height for adults (1:5 child), round/oval head, short neck, rounded torso
  (superellipse sections), soft shoulders that swallow the arm domes, chunky legs, mitten hands, big rounded shoes.
- Face: two dark vertical-oval eyes with a small white highlight, small brows (hair colour, darker), a simple smile,
  blush dots. No nose, teeth or eye whites. Variants: face_oval, face_round, face_angular, face_glasses,
  face_beard (adult male) / face_freckles (adult female, child); adult women get small lash flicks.
- Colour: one flat palette atlas (16x16 swatches, 1024 px); each swatch has a base half and a soft shade half used
  only by loops facing down (under chin, under hair). No normal maps; ORM flat (AO 1, roughness 0.86, metallic 0).
- Clothes: clean colour blocks with crisp trim bands (collars, cuffs, hems, stripes, belts, straps). Tucked shirts sit
  inside the waistband with a belt; untucked shirts sit outside the pants. Garments share the body's analytic
  bone-chain weights (same function of position), so cloth follows skin and nothing pokes through.
- Tint contract kept: COLOR_0 R outfit tint (main garment only; business shirt uses R 0.32 for a pastel),
  G skin tint, B hair tint. Role outfits are authored (R 0) so their identity survives the random tint.
- Diversity: sidecar skin palette 7 tones (#F7D9C4 .. #4C2B1A), hair palette 6 (last grey = senior pick);
  body types differ clearly (width 0.84 / 1.0 / 1.08 / 1.3, sturdy has a belly).

## Cast (per library: 12 outfits x 9 hair x 4-5 faces)
Outfits: casual, cycling, hoodie, business, sundress, uniform (sage polo, khakis), furman (purple hoodie, white band,
backpack), barista (Swamp Rabbit Cafe cream tee, green apron), gardener (Falls Park: green tee, canvas overalls,
gloves, boots), trolley (white shirt, trolley-red vest, navy tie and trousers), biketaxi (Greenville Bike Taxi lime
jersey, black panels, gloves), runner (tank, short shorts). Hair: crop, curls, ponytail, bob, long, bald (low
fringe), cap (outfit-tinted), bun, afro.
Riders (single authored mesh, same player face/hair): casual (teal tee, denim), cycling (Swamp Rabbit green kit,
helmet), furman (purple hoodie, backpack), jogger (tank, shorts, cap), skater (jersey, pads, helmet).
Legacy bodies: one fixed person each (slim red bob, average curls, athletic cyclist, sturdy Furman with glasses).

## Contract kept (verified)
Same file names; same 18 bones, rests and inverse binds (import/export round trip measured exact up to quaternion
sign); same clip names and lengths (NPC 5, legacy 9, rider 16); rider_rig / npc_rig, front_reference kept.
Rig and clips are read from `assets-src/npc/codex_original/` (Codex's delivered glbs, backed up because *.glb is
git-ignored). Budgets: max visible LOD0 ~20.0k (was 39.4k), LOD1 ~5.9k (was 7.8k); riders 14.5k-20.1k, LOD1 4.0k-5.2k; wardrobe builds 20.2k / 5.9k.
Crowd: 31 residents on screen 494k tris LOD0 (15.9k each, was ~36k each).

## Follow-ups (not mine to edit)
- data/content/npcs.json has no outfit_style/face/hair fields, so residents pick a random outfit variant. Pinning
  e.g. `"outfit_style": "biketaxi"` for the six Bike Taxi drivers (and trolley / barista / gardener / furman for
  their residents) would make the role outfits land on the right people.

## Reproduce
`assets-src/npc/build_all.sh` (Blender 5.2.1, CPU, ~1-2 min on 40 cores; includes the wardrobe builds), then `python3 assets-src/npc/write_catalogs.py`.
Renders: `blender -b -P assets-src/npc/render_lineup.py -- spec.json` (Cycles, emulates npc_tint.gdshader including
back-face culling). Final lineups: `assets-src/npc/renders/final_*.png`.

## Skater feet fix (2026-09-26)
Bennett: "the skating animation for an NPC has his feet detaching from the skates." Cause: crowd.gd builds a crowd
skater as `rider_skater.glb` lifted 0.08 m over `vehicles/skates.glb`, whose `foot.L/R` bones stay at rest (only
player.gd copies the rider's feet onto the boots each frame). Codex's `skate` clip strides the feet 11-23 cm away
from the rest boots, so the feet left the skates. The skates themselves are fine (a separate glb, boots weighted to
their own foot bones). Fix, in `build_npc_stylised.py::plant_feet_on_skates` for rider_skater (+LOD1) only: the
`skate` and `idle` clips are re-baked on the same rig, keeping clip names and lengths. The upper body keeps Codex's
motion, the hips drop 8.6 cm into a skating crouch, the legs are solved with two-bone IK to the boot foot positions,
the feet take the boots' rest orientation, and there are no root offsets. Godot probe in the crowd setup:
foot-to-boot 0.000-0.001 m through the whole clip (was 0.11-0.23 m). The player path still passes (check_rider:
skate foot.L to rider foot.L 0.000 m). Render: `assets-src/npc/renders/skate_fix_strip_three_quarter.png`
(frames 1/10/19/28); before: `skate_before_strip_three_quarter.png`.

## Wardrobe contract (player look: build, outfit, hair, face, skin tone, hair colour)
Machine-readable copy: `game/assets/v2/rider/life_catalog.json` key `"wardrobe"` (display names, node names, colours).
Existing `rider_<outfit>.glb` files are untouched in contract and still drive the current player.gd / crowd.gd.

**Files (one per build, plus LOD1):** `res://assets/v2/rider/rider_wardrobe_male.glb`,
`rider_wardrobe_female.glb`, `*_lod1.glb`. Each has the same `rider_rig` (18 bones), rests and 16 clips as
`rider_casual.glb`, so every player.gd rule (offsets, jetpack on `spine`, skates copying `foot.L/R`, jump plays once,
the rest loop) applies unchanged. The two builds share one skeleton; the female build differs in the mesh (waist,
hips, chest, shoulders, limb thickness, lash flicks).

**Nodes (MeshInstance3D names, find with `find_children(name, "MeshInstance3D", true, false)`):**
- `body` is always visible.
- Exactly one `outfit_*` is visible, and all others are hidden.
- Exactly one `hair_*` is visible. If the outfit is a helmet outfit (`cycling`, `skater`), show `hair_tucked`
  instead of the chosen hair; the helmet is part of that outfit mesh. Restore the chosen hair when the outfit changes.
- Exactly one `face_*` is visible. male: `face_oval` (Classic), `face_round` (Round), `face_glasses` (Glasses), `face_beard` (Beard); female: `face_oval` (Classic), `face_round` (Round), `face_glasses` (Glasses), `face_freckles` (Freckles).

| Outfit node | Display name |
|---|---|
| `outfit_casual` | Everyday tee and jeans |
| `outfit_cycling` | Swamp Rabbit cycling kit | helmet (show `hair_tucked`)
| `outfit_furman` | Furman hoodie |
| `outfit_jogger` | Trail runner |
| `outfit_skater` | Skate jersey and pads | helmet (show `hair_tucked`)
| `outfit_sundress` | Sundress |
| `outfit_hoodie` | Green hoodie |
| `outfit_business` | Downtown suit |
| `outfit_flannel` | Flannel and jeans |
| `outfit_rainshell` | Rain shell |
| `outfit_volunteer` | Trail volunteer vest |
| `outfit_wintercoat` | Winter coat and scarf |

| Hair node | Display name |
|---|---|
| `hair_crop` | Short crop |
| `hair_curls` | Curls |
| `hair_ponytail` | Ponytail |
| `hair_bob` | Bob |
| `hair_long` | Long |
| `hair_bald` | Bald |
| `hair_cap` | Ball cap |
| `hair_bun` | Top bun |
| `hair_afro` | Afro |

**Colours (no new meshes):** apply `res://content/npc_tint.gdshader` to every MeshInstance3D the way content.gd
`_dress` does for NPCs. Set `albedo_tex` = imported material `albedo_texture` and `orm_tex` = `roughness_texture`,
leave `normal_tex` unset, and set `outfit_tint = Color.WHITE`, `skin_tint = skin_tones[i]` and
`hair_tint = hair_colours[j]`. Masks: COLOR_0.G is skin, COLOR_0.B is hair and brows, and COLOR_0.R is 0 because
wardrobe clothes are authored. Without the shader, skin and hair render white, so always apply it. Changing a tone
means setting a shader parameter on the existing materials.

| Skin index | Display | sRGB |
|---|---|---|
| 0 | Porcelain | `#F7D9C4` |
| 1 | Fair | `#EDC3A2` |
| 2 | Light tan | `#D9A377` |
| 3 | Tan | `#BC7F55` |
| 4 | Brown | `#94603D` |
| 5 | Deep brown | `#6E4128` |
| 6 | Dark brown | `#4C2B1A` |

| Hair colour index | Display | sRGB |
|---|---|---|
| 0 | Black | `#1F1712` |
| 1 | Dark brown | `#3F2A1D` |
| 2 | Brown | `#6E4527` |
| 3 | Auburn | `#9C4E2B` |
| 4 | Blond | `#D9B66E` |
| 5 | Grey | `#BAB6B0` |

**LOD:** instantiate `_lod1` beside LOD0 with the same selections; visibility 0-40 m / 40 m+ as player.gd does.
**Defaults:** male build, `outfit_casual`, `hair_crop`, `face_oval`, skin 3 (Tan), hair colour 1 (Dark brown).
**Budgets:** max visible 20.2k triangles LOD0 (rider budget 38.6k), 5.9k LOD1 (8.0k).

**Clipping verification:** `assets-src/npc/check_clipping.py` skins every outfit x hair combination through walk,
pedal and skate (6 frames each). Results for both builds: hair clears collars, hoods and helmets except about 25
vertices of `hair_long` touching the hood lip on hooded outfits in the deepest pedal lean (under 3 cm, behind the
neck). The remaining skin/layer hits (at most 2.6 cm) sit inside knee and hip creases, where two layers of the same
limb fold together, and are not visible in the renders. Renders:
`assets-src/npc/renders/wardrobe_clipcheck_{walk,pedal,skate}_{three_quarter,back}.png`,
`wardrobe_pedal_close_three_quarter.png`. Fixes for the hair/shirt clipping Bennett saw, now in all NPCs and riders
too: hair below the skull base follows the neck; long hair is a shoulder-length lock that stops above collars and
backpacks; bob, afro and bald hems sit higher at the nape; the ponytail sits higher and further back; the hood is
lower and flatter; pant legs dome over the hip ball; skin and every garment share ONE row grid along each limb and
the torso, so layers deform identically; V/scoop necklines no longer fold at the shoulders.

Lineups: `wardrobe_lineup_{light,tan,dark}_{front,three_quarter}.png` (both builds, 4 outfits, 3 skin tones),
`wardrobe_outfits_{male,female}_{front,back}.png` (all 12 outfits), `wardrobe_hair_{close,back}.png` (9 styles).
Sources: `build_npc_stylised.py` (WARDROBE_* tables, `wardrobe_outfit`, `build_wardrobe`), `write_catalogs.py`
(`wardrobe_contract`), `check_clipping.py`; `.blend` files in `assets-src/rider/rider_wardrobe_*.blend`.
