# People: stylised NPC libraries, legacy bodies and riders (revision stylised-2026-09-25)

`build_npc_stylised.py` generates every person procedurally from the rest bones of Codex's delivered glbs
(`codex_original/`, kept because *.glb is git-ignored) and re-exports under the same names with the original
armature and actions. `build_all.sh` runs everything in parallel; `write_catalogs.py` refreshes sidecars,
life catalogs, atlas layouts and `assets-src/asset_manifest.json`. `render_lineup.py` renders lineups that emulate
`game/content/npc_tint.gdshader` (masks, tints, back-face culling). Design rules and results: docs/CHECKPOINT-npc.md.

NPC libraries (`<body>_<sex>`, child, elder, each with `_lod1`): `body` plus exactly one `face_*`, `hair_*` and
`outfit_*` shown; one `npc_atlas` material; COLOR_0 R outfit tint, G skin tint, B hair tint:

```
ALBEDO *= mix(vec3(1), outfit_tint, COLOR.r) * mix(vec3(1), skin_tint, COLOR.g) * mix(vec3(1), hair_tint, COLOR.b);
```

Legacy slim/average/athletic/sturdy: one `body` mesh, skin and hair authored in the atlas, R mask on the main
garment. Riders: one mesh `rider_<outfit>`, authored colours, own palette png per outfit. All share the same
18-bone rigs and the exact clip sets/lengths Codex delivered. Palette atlas 1024 px, ORM flat, no normal maps.
`palette_keys.json` pins the shared NPC palette order (rerun with `--repalette` after adding colours).
