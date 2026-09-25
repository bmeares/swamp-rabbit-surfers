# Hyatt Regency Greenville exterior

`game/assets/v2/landmarks/hyatt_regency.glb` and `_lod1.glb` share one original
four-map 4096-pixel PBR atlas. Exact geometry counts and hashes live in
`assets-src/asset_manifest.json` and `landmarks/polish_catalog.json`.

Photo references: [renovation architect](https://www.mcmillanpazdansmith.com/project/hyatt-regency-greenville/)
and [Hyatt's eight-story atrium description](https://www.hyatt.com/hyatt-regency/en-US/gsprg-hyatt-regency-greenville/rooms/PRES).
Photos informed the full-height silver atrium grid, pale ribbed horizontal bands,
violet accent strips, continuous valet canopy and plaza furniture. No reference image
pixels are included in shipped textures. Geometry and maps are original procedural
work; sign lettering uses the local Noto Sans font rendered into the atlas.

Dimensions, rear elevations, window counts and furniture positions are modeled
approximations, not survey data. The plaza is 70.4 by 60.8 metres, centred at the
ground origin. Front is Godot -Z. Revision b projects the atrium to Z -20 with
actual paired diagonals and frame depth, rising to 36.2m above the wing roofs.
`entrance` is [0, 0, -21.1], `plaza` is [0, 0, -28]. `light`, `atrium_light` and four `canopy_light_*` nodes are engine
light anchors. Runtime light range and activation are integration decisions.

Revision c adds a separate glossy blue-green glass material (alpha .35,
roughness .05, metallic 0) in front of the dark opaque interior backdrop and
actual frame/truss geometry. The glass uses alpha blending and no extra maps.
It is an
exterior landmark with a solid atrium collider and no playable interior. Plaza
collision is flush and continuous; the doors are reachable from the open court.
The LOD pair keeps identical collision geometry and marker positions, while
reducing facade depth, frame detail, courtyard furniture and paving geometry.

Emission includes bright warm floor-edge bands and lobby against a mostly dark
atrium, narrow violet frame strips, approximately 30% of guestroom panes, sign
lettering and canopy fixtures. Runtime integration should scale the atlas
emission from zero by day to one at night; the evidence renderer does so.
Shrubs and stone have no emission. The shared exporter's material flattening is
overridden explicitly by this builder for the glass mesh, with final-byte hashes
rewritten atomically into the manifest. Read-back validation checks both materials.

Rebuild from repository root:

```sh
python3 assets-src/build_hyatt_textures.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_hyatt.py
python3 assets-src/check_hyatt.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_hyatt.py
```

Read-back validation and rendered delivered-GLB evidence are under
`.claude/mailbox/game-v2-polish/evidence/hyatt-*`. Night preview auxiliary canopy
lights are explicitly recorded in its camera JSON. Godot placement/performance
and the Mac render are separate integration checks owned by Fable.
