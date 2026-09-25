# Foliage set A

Five species, three age variants each: willow oak, southern magnolia, loblolly
pine, pink-flowering crepe myrtle, red maple. Three grass densities, black-eyed
susan and coneflower patches, fern cluster, kudzu drape and river cane complete
the set. Filenames use `_young`, `_medium`, `_mature`; grass densities `_1..3`.

`build_botanical_atlas.py` creates original seeded leaf silhouettes, veins,
needle sprays, flowers and smooth bark with Pillow/Numpy. The fissured bark cell
comes from the verified CC0 source recorded in
`../textures/cc0/bark_willow_02/SOURCE.json`. Fable records project attribution.
`bake_atlas.py` bakes the map shader channels through Cycles CPU to three final
4096-square PNGs, preserving albedo alpha. `atlas-source/layout.json` identifies
cells; generated source maps remain here for repeatable baking. Species shapes
are informed by NC State Extension pages linked in the manifest, without copying
reference photographs into the atlas.

`build_foliage.py` builds real tapered branch tubes and bowed six-vertex tree cards (nine vertices for soft cover)
with deterministic species/age seeds. Trees have one visual mesh and a separate
`trunk-col`. Soft cover has none. Every visual vertex carries wind weight in
COLOR_0.R. Disable Godot material `vertex_color_use_as_albedo`, or it would tint
the mesh with its wind weights. The shared material uses alpha scissor .5 and
cull-disabled rendering. Trunks occupy opaque atlas cells.

```sh
python3 assets-src/build_botanical_atlas.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/bake_atlas.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_foliage.py -- willow_oak southern_magnolia loblolly_pine crepe_myrtle red_maple groundcover
python3 assets-src/validate_assets.py game/assets/v2/foliage/*.glb
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_preview.py -- willow_oak_young willow_oak_medium willow_oak_mature
```

Review Godot-generated LODs at actual play distances before tuning scatter
budgets; structural validation cannot establish mobile performance. The three
age variants vary real dimensions and canopy architecture. The mature nominal
heights are 20 m oak with a 15 m crown, 13 m magnolia, 28 m pine, 6.2 m myrtle and 16 m maple.
Tree meshes are scaled to their nominal height. Pine crowns occupy the upper third; myrtles have four spreading basal stems. All dimensions and
forms are authored interpretations rather than site-specific tree surveys.

## Explicit tree LOD1 and impostors

`build_tree_lod.py` keeps the seeded branch architecture, reduces tube sides and
segments, and selects larger flat leaf sprays evenly through the crown. Every
`<species>_<age>_lod1.glb` has 3,900 visual triangles, the existing atlas, wind
colors, pivot and trunk collider. Keep the accepted LOD0 for close views;
avoid Godot-generated foliage LODs that collapse the leaf-card envelope.

`render_tree_impostors.py` renders the actual accepted LOD0 from eight azimuths
at zero and thirty degrees elevation. Cycles captures neutral unlit base color
and alpha, plus tree-local Godot XYZ normals encoded as RGB = normal*.5+.5.
`pack_tree_impostors.py` assembles 2048 x 1024 RGBA atlases: eight columns,
two rows, each frame 256 x 512. No directional sun/shadow is baked into color.

Each `_impostor.json` gives meter dimensions, center height, root pixel,
angle convention, texture hashes and UV sampling. Zero azimuth sees the Godot
-Z front; camera position is (sin azimuth, elevation, -cos azimuth). Load normals
as linear/non-color, rotate them by the instance transform and normalize after
sampling. Use alpha scissor 0.5 and clamp filtering within each frame.

`check_tree_silhouettes.py` compares actual Cycles alpha projections of LOD0
and LOD1 at eight angles. It gates projected coverage area error at 15% and
also records raw pixel IoU and symmetric difference for honest shape review.
The delivery's worst coverage error is 7.41%; minimum raw pixel IoU is 82.28%
(mature pine, where individual needles differ). LOD0 and atlas remain unchanged.

## Seasonal foliage and dogwood

`seasonal_catalog.json` records every exact GLB hash, source mesh, season, LOD, measured bounds and shared atlas. There are 144 seasonal tree meshes (six species, three ages, four seasons, two detail levels) and 32 seasonal groundcover meshes. Dogwood also has six unseasoned base meshes. Its authored mature height is 7.5 m, with lower spreading branches and original four-bract white spring cards; botanical reference: https://plants.ces.ncsu.edu/plants/cornus-florida/.

Names are `<species>_<age>_<season>.glb`, `<species>_<age>_<season>_lod1.glb`, and `<species>_<age>_<season>_impostor.{png,json}` with matching `_impostor_normal.png`. Seasons are spring, summer, fall and winter. Groundcover uses `<base>_<season>.glb`. All selected seasonal meshes/materials should use a neutral tint: color is already authored. Bind their matching seasonal atlas rather than retaining the unseasoned shader texture.

Deciduous winter meshes contain only the original opaque bark triangles, with original positions, wind weights and trunk collision. Other seasons preserve the base geometry BIN exactly. Pine and magnolia keep their leaves all year. Shared atlas cells retain their original UV layout; per-species autumn colors and spring myrtle flowers are authored in the maps. Dogwood has a separate seasonal atlas because its white bracts differ from pink myrtle blooms.

All 72 seasonal tree impostors follow the same sixteen-view/2048×1024 capture contract above. Actual winter bare branches are captured. Evergreen summer/fall/winter color and normals reuse accepted views byte for byte; oak and maple summer do likewise. Normal maps are shared whenever geometry and alpha silhouette are identical. Each sidecar records the actual capture source and hashes. Pair the seasonal sidecar dimensions with its maps, because bare winter trees have a different envelope.

Generators: build_seasonal_textures.py, build_dogwood.py, build_seasonal_foliage.py, build_seasonal_impostors.py and pack_seasonal_impostors.py. Preservation and frame audits: check_seasonal_foliage.py, check_seasonal_impostors.py. save_delivered_sources.py stores final reimported seasonal .blend files.

Winter revision b adds eight crossed alpha-cut twig cards to each deciduous winter tree and LOD1. These contain fine leafless brown-grey branches, with restrained wind weights, and add sixteen triangles per asset. The original bark geometry and collider bytes remain exact. The cell is the previously unused winter `twig` cell; evergreens do not sample it. Run build_winter_twigs.py after the base seasonal build, then render_winter_impostors.py and repack the seasonal views. check_winter_twigs.py audits the appended layer separately from check_seasonal_foliage.py's original bark/collision checks.
