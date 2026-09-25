# NPC component libraries (revision b)

Ten libraries provide male/female slim, average, athletic and sturdy bodies,
plus child and elder. The original four unsuffixed adult files are superseded.
Each library stores alternatives; show `body`, exactly one `face_*`, one
`hair_*`, and one `outfit_*` before the first frame. Sidecars list names,
defaults, palettes and measured triangle budgets. Each library stores 153,499–153,500
triangles; the largest visible combination is 39,443 triangles.

Faces are oval, round and angular. Hair options are crop, curls, ponytail, bob,
long, bald and cap; outfits are casual, cycling, hoodie, business, sundress and
uniform. One shared `npc_atlas` material applies to all components. COLOR_0 RGB
masks select clothing, skin and hair respectively. Disable automatic vertex
color multiplication and use:

```
ALBEDO *= mix(vec3(1), outfit_tint, COLOR.r)
        * mix(vec3(1), skin_tint, COLOR.g)
        * mix(vec3(1), hair_tint, COLOR.b);
```

Every library has the same 18 named bones and looping idle, walk, talk, sit and
wave clips. Scale and age proportions are baked into geometry and rig. Child
height including hair is 1.217 m. At 24 fps, adult idle/walk span 48/24 frames,
child 40/22, elder 72/32; talk/sit/wave span 48 frames. Runtime owns collision.
Sit hip height scales with proportions: 0.58 m male, 0.5452 m female, about
0.3551 m child, 0.5655 m elder. For a common 0.46 m stool, lift the root by
0.58 minus the reported hip height; short bodies may need a footrest. Exact
reimported values are in mailbox evidence `codex-npc-b-seat-heights.json`.

Sources build_npc_library.py, npc_animation.py and build_npc_library_textures.py
read accepted rider source geometry without modifying it. Validation covers
actual GLB dependencies, selected budgets, RGB masks, normalized weights,
loop seams, all component/clip deformation samples, skeletal joint continuity,
and forearm surface coverage for every outfit and side. The twelve-person
warm-light lineup and six-face camera-distance-3m preview are Blender evidence;
Godot appearance and performance remain peer review gates.

Revision c uses the shared revised rider head: a short exposed neck above a
sloping trapezius/collar, a full chin and jaw, cheekbones, brow ridges, eyelid
rims/creases, shaped lips and philtrum. Face/body clipping shares intersection
vertices to avoid shading breaks around the neck. Variant morphs fade to zero
at that boundary. Exact per-library counts come from the shipped sidecars and asset manifest.

Each library also has a `_lod1.glb` and matching sidecar, intended for the engine's
40 m crowd switch. All selectors, RGB masks, rigs and sampled animation values
match the full-resolution assets. Maximum selected triangles are 7,797–7,799;
stored alternatives total about 35.5k. Rider outfit LOD1s are 7,999 triangles
with their original outfit atlases. `build_people_lod.py` decimates the accepted
source blends without modifying them. `repair_lod_weights.py` corrects only
local edges that exceed the sampled skin-stretch target, using the same four
influences and linear skinning exported in GLTF. Structural, deformation,
coverage and exact animation compatibility reports accompany delivery.
