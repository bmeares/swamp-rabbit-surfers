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
git-ignored). Budgets: max visible LOD0 ~20.0k (was 39.4k), LOD1 ~5.9k (was 7.8k); riders 14.5k-20.1k, LOD1 4.0k-5.2k.
Crowd: 31 residents on screen 494k tris LOD0 (15.9k each, was ~36k each).

## Follow-ups (not mine to edit)
- data/content/npcs.json has no outfit_style/face/hair fields, so residents pick a random outfit variant. Pinning
  e.g. `"outfit_style": "biketaxi"` for the six Bike Taxi drivers (and trolley / barista / gardener / furman for
  their residents) would make the role outfits land on the right people.

## Reproduce
`assets-src/npc/build_all.sh` (Blender 5.2.1, CPU, ~1 min on 40 cores), then `python3 assets-src/npc/write_catalogs.py`.
Renders: `blender -b -P assets-src/npc/render_lineup.py -- spec.json` (Cycles, emulates npc_tint.gdshader including
back-face culling). Final lineups: `assets-src/npc/renders/final_*.png`.
