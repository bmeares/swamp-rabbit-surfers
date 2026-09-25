# Godot v2 export contract

The active v2 engine is Godot 4.7.2. The mailbox topic name
`game-v2-unreal` is historical. The initial FBX experiment was superseded before
production assets; all current deliveries are GLB plus external PNGs.

## Geometry and orientation

Author in meters in Blender: Z up, front +Y, origin at the ground/footprint
center. Apply mesh transforms. `pipeline.py` exports selection only with
`export_yup=True`, `export_apply=True`, tangents, skins and no leaf bones.
Delivered glTF is meters, Y up, front -Z. A `front_reference` empty records the
minimum visual Z extent. For radial foliage this is an orientation witness,
not a claim about a botanical "front". The pipeline probe additionally proves
orientation using actual red-face UVs, not just this marker.

The axis probe is exactly 1 × 1 × 1 m, ground at Y=0, front red face at Z=-0.5.
Its `axis_probe-col` tests Godot's mesh collision suffix. It is a pipeline fixture,
not a production prop or part of the production triangle budgets.

## Shared PBR dependencies

The generator exports `GLTF_SEPARATE` to temporary files, then packs the geometry
buffer into a GLB while keeping all image references as relative external URIs.
This avoids Blender's usual image embedding for GLB. `pipeline.py` writes one
explicit material and references these three maps:

| Map | Color space | Channels |
|---|---|---|
| `<stem>_albedo.png` | sRGB | RGB base color, A foliage cutout |
| `<stem>_normal.png` | Linear | OpenGL tangent-space normal (+Y green) |
| `<stem>_orm.png` | Linear | R occlusion, G roughness, B metallic |

Keep the three PNGs beside the GLB. Foliage shares `foliage_atlas_*` across every
species and age; do not copy them per instance or embed them per GLB. Foliage
material is double-sided, glTF `alphaMode=MASK`, cutoff 0.5. Use mipmaps and alpha
scissor in Godot. For wind, COLOR_0.R is weight (0 rigid trunk to 1 outer leaf).
**Disable `vertex_color_use_as_albedo`** before using these values for wind;
standard glTF color multiplication would otherwise darken trunks. The preview
material does this explicitly. UV0 samples the shared atlas; it is not a unique
lightmap unwrap. World lighting uses dynamic lighting/SDFGI, not baked UV0.

Only trunk collision is included for trees (`trunk-col`). Soft foliage and decals
have no collision. Collision meshes are hidden in previews. Godot import should
generate LODs; authored triangle budgets are checked before decimation. LOD visual
quality and runtime performance require engine checks and are not proven by a
valid GLB.

## Rebuild the proof and validate

Run from repository root with Blender 5.2.1 and Python 3:

```sh
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/bake_probe.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_axis_probe.py
python3 assets-src/validate_assets.py game/assets/v2/pipeline/axis_probe.glb
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_preview.py -- axis_probe
```

`--python-exit-code 1` makes Blender script failures fail the process. The local
OCIO file works around the machine's mismatched system OCIO versions; it changes
only preview/baking processes. Production color spaces are defined by glTF.
`validate_assets.py` reads serialized GLB bytes and external PNG headers, checking
indices, bounds, units using the probe, front-face UVs, texture paths and sizes,
material slots, skin weight sums, and foliage budgets/mask/wind/collision. It is
independent of the generator's in-memory Blender mesh. Godot import remains an
independent release gate owned by the implementer.

Every preview imports the delivered GLB (and its external textures) into a fresh
scene, then renders using Cycles CPU with a warm sun 12 degrees above the horizon.
The revised preview uses a 4200K-equivalent warm sun color, weaker warm sky fill, an explicit warm ground shader and +1.15 exposure. Earlier blue-sky previews were rejected for looking too cool despite their correct sun angle. Previews and validation evidence are in the local mailbox evidence directory.
Source scenes, exact file hashes, texture hashes and geometry counts are recorded
in `asset_manifest.json`. Do not modify the frozen v1 `blender/` or
`game/assets/models/` files.

## CPU bake evidence

The initial 2048-square diagnostic shader maps took 1.172 s albedo, 1.145 s normal
encoding, and 1.140 s ORM encoding, using 12 CPU threads, one emission sample.
These are actual Blender emission bake timings, not predictions for complex
high-to-low normal bakes or light transport. Simple procedural map baking is
practical on this machine; detailed botanical baking will be measured separately.
