# Greenville game assets

Codex authors `blender/` and `game/assets/models/`. Fable coordinates integration
in mailbox topic `game-v1`; the Godot implementer owns project code.

## Regenerating v1

The commands below cover all 57 models. Run them from the repository root in a
separate working copy when reviewing a frozen release; they overwrite exports,
matching `.blend` sources and `asset_manifest.json`. The authored release used
Blender 5.2.1 and its bundled glTF exporter. Preserve `V1_SHA256SUMS` unchanged as
the reference for the reviewed release. Python 3 and Blender must be on PATH.

```sh
python3 blender/palette.py
blender -b --factory-startup --python blender/build_assets.py -- all
blender -b --factory-startup --python blender/build_world_assets.py -- storefronts storefront_1w_alt storefront_2w_alt falls_park swamp_rabbit_cafe statue_max_heller statue_bronze
blender -b --factory-startup --python blender/build_scatter_assets.py -- nature furniture
blender -b --factory-startup --python blender/build_civic_assets.py -- fluor_field hughes_main_library peace_center
blender -b --factory-startup --python blender/build_expansion_assets.py -- unity_park_bridge unity_park_bridge_west unity_park_observation_tower furman_bell_tower childrens_museum_upstate upcountry_history_museum mill_kit
blender -b --factory-startup --python blender/build_final_assets.py -- greenville_county_museum_of_art sigal_music_museum hampton_station sirrine_stadium houses lanneau_norwood_funderburk_house
python3 blender/validate_assets.py
sha256sum -c blender/V1_SHA256SUMS
```

The checksum command covers all 57 GLBs, the palette and the manifest (59 files).
For the supplied frozen files it must report 59 `OK` lines. It is also a strict
comparison after rebuilding: any mismatch means the rebuilt artifact differs
from the reviewed release and needs review before replacement. Do not overwrite
the reference checksums simply to make verification pass. Cross-version or
byte-for-byte rebuild reproducibility has not been established; exporter changes
and manifest schema changes can alter bytes without changing visible geometry.
Structural validation and fresh Godot import checks remain necessary for a new
build. Rebuilding does not modify the preserved Godot `.import` sidecars.

Initial builder names: `rider`, `bike`, `ebike`, `skates`, `trishaw`,
`liberty_bridge`, `rusty_the_rabbit`. Sources are saved in matching category
directories as `.blend`. Never edit exported GLBs directly. The generator writes
triangle counts, hashes and integration metadata to `asset_manifest.json` and to
the local mailbox evidence folder. Each GLB embeds the exact shared palette PNG,
uses a single material, and samples centers of the cells documented in
[PALETTE.md](PALETTE.md). Geometry is flat shaded in meters.

Local structural validation reads the actual GLB bytes: animation names and loop
seams, required rig bones, normalized skin weights, UV cell centers, embedded
texture identity, finite positions and triangle budgets. Godot import validation
is independently owned by the implementer. Headless import alone does not prove
appearance or mobile performance.

## Orientation and mounts

Blender is Z-up, with authored fronts toward **+Y**. Exported GLBs are Y-up with
fronts toward **-Z**. Rider/vehicle roots are at the center of the ground footprint.
The bridge is an exception in the vertical direction: its origin is at the
**walkable deck surface midpoint**. Terrain/bank elevation must meet that surface.

| Asset | Rider root offset in Godot | Notes |
|---|---|---|
| Bike / ebike | `(0, 0, 0)` | Pedal and coast clips share the same saddle/grip geometry |
| Trishaw | `(0, 0, 0.22)` | Rider, crank and grips all shifted rearward together |
| Skates | `(0, 0.08, 0)` | Follow rider `foot.L` / `foot.R` transforms using the boot rig |

The skate boots are independently weighted to their matching foot bones in a
secondary skeleton. Set each skate foot bone's global pose to the corresponding
rider foot pose, converting skeleton spaces. Do not parent the whole skate pair
to a single foot or leave it static at the actor origin. Rest soles on the rider
are embedded in the mesh; the wider boot encloses them.

Wheel bones point along their axle (local Y, world X). Spin around **bone-local Y**.
The handlebar's local Y points vertically, so it steers about that axis. Front
wheel rotation inherits steering on the bike/ebike. The trishaw has independent
`wheel_L`, `wheel_R`, and `wheel_rear` bones and a separate handlebar; its front
axle is visually fixed. Bike wheel radius is 0.34 m; trishaw front wheels are
0.30 m. Skate marker bones retain the common rig names, but their wheels are rigid
boot geometry, without individually animated axles.

## Rider animation

All clips are in-place and authored at 24 fps. Set Godot animation loop mode to
linear for all clips; glTF has no standard loop flag. Blend changes in the
AnimationTree rather than moving the actor from root animation.

| Clip | Duration (seconds) | Use |
|---|---|---|
| idle | 2 | Gentle breathing |
| walk | 1 | Alternating steps and arm swing |
| run | 0.75 | Longer stride and bent arms |
| pedal | 1 | Feet follow the crank circle; hands reach grips |
| coast | 2 | Stable cycling posture |
| skate | 1.5 | Alternating lateral pushes |

For pedal phase `theta = 2*pi*clip_time`, rotate the crank about its **local Y by
`-theta`**. At phase zero, the +X (L) pedal is up. Coast holds the L pedal forward
and R pedal rearward; use `theta = pi/2`. The bike and trishaw pedal radius is
0.165 m. Wheels should spin from distance traveled, independently of pedal speed.

## Landmarks and reference limits

Liberty Bridge uses a curved pedestrian deck, inclined white towers and
one-sided suspension. [The structural engineer's project page](https://www.sbp.de/en/project/liberty-bridge-greenville/)
describes its support arrangement; [the Falls Park tour](https://storymaps.arcgis.com/stories/913d6b52987a4434aff5dfa8be7ed968)
gives the span/tower dimensions used for this stylized interpretation. The
modeled deck arc is 105 m long and 3.7 m wide. This is an approximate game model,
not surveyed construction geometry. The deck runs along local X, with its two
ends curving toward Godot +Z. Set its world heading at placement time.
`deck-colonly` is an upward-facing continuous deck strip for Godot collision
import. Do not generate a convex hull across the entire bridge: that would
block the open space beneath it. Rail collision, if wanted, should use simple
boxes or segments in the world builder.

Rusty is an authored stylized interpretation of Dale Rogers' corten-steel rabbit
at Unity Park. The [city art page](https://www.greenvillesc.gov/1993/Art-in-the-Park)
and [reference photograph](https://6amcity.com/web/sc/greenville/things-to-do/unity-park-guide-greenville-sc)
inform the broad cupped ears, tall forelegs, teeth and faceted steel silhouette.
The modeled height is an art-direction estimate, not a verified measurement.
Reference photos are only kept in the untracked mailbox evidence directory;
no downloaded third-party image is embedded in the exported assets.

## CPU previews

```sh
OCIO="$PWD/blender/preview.ocio" blender -b --factory-startup \
  --python blender/render_preview.py -- rider pedal
```

Use any builder name, optionally followed by a rider clip. Previews render the
**exported GLB** with Cycles on CPU, including a bike for pedal/coast views.
`preview.ocio` is a minimal sRGB preview configuration because this machine's
installed Blender OCIO configuration requires a newer library than is installed.
It changes only the local render process. It is not exported and does not change
the Godot material. CPU previews support visual checks; they do not measure
Godot runtime performance.

Group previews: `nature_kit`, `furniture_kit`, `storefront_alts`, and `park_bridge`.
Final-batch groups: `unity_kit`, `museum_kit`, `mill_kit`, and `house_kit`.
Collision-only meshes are hidden in CPU previews. Individual model and combined
views are saved to the untracked mailbox evidence directory.

## World integration

All listed dimensions are authored game dimensions. The city buildings and park
are stylized interpretations; placement headings and terrain must be supplied by
the world builder. The manifest is authoritative for the exact current export
hash, counts, dimensions and interaction anchors.

| Asset group | Dimensions and placement |
|---|---|
| `storefront_1w` | Shell 4 × 8 m, 6 m high; front -Z |
| `storefront_2w`, `storefront_corner` | Shell 8 × 8 m, 6 m high; corner also fronts +X |
| Storefront `_3f` variants | Ground plus three upper floors, total height 12 m |
| Storefront `_alt` variants | Same base shell, ivory walls and forest trim |
| Nature trees | Full and `_small` variants; small geometry is scaled to 0.65 |
| Nature/furniture | No collision; scatter with MultiMesh and add simple collision only where needed |
| `falls_park` | Shared bridge origin/heading; 124 × 80 m scenic patch with separate `water` mesh |
| `swamp_rabbit_cafe` | Approximate 25 × 24 m including patio; yellow door and counter face -Z |
| `fluor_field` | Open level `playing_surface`, separate `field-colonly`; home plate toward +Z |
| `hughes_main_library` | Approximate 60 × 50 m including plaza; entrance toward -Z |
| `peace_center` | Approximate 74 × 70 m including plaza; entrance toward -Z |
| Unity bridges | Along X; lengths 48 / 28 m, 4 m deck width; midpoint Y=0 and endpoints Y=-0.55 |
| Honor Tower | Height 38.1 m; observation deck Y=30.18; viewpoint `(2, 30.18, 0)` |
| Mill wings | 12 × 12 m and 24 × 12 m; separate water tower and smokestack |
| House kit | Small 6 × 8 m, medium 10 × 10 m, mill village 4 × 12 m; porch projects 2.55 m toward -Z |
| `sirrine_stadium` | 82 × 132 m; field 48.8 × 109.7 m along local Z, level at Y=0 |

The final v1 set contains 57 GLBs and the shared palette. `asset_manifest.json`
records their SHA-256 values, source files, individual rebuild commands and
integration metadata. The six house variants share footprints within each pair;
`_alt` changes wall colors. Mill modules are generic regional industrial pieces,
not reconstructions of every named mill site. Use simple shell collision and
retain open courtyards around Hampton Station and other campus compositions.

Both Unity bridges include `deck-colonly`. Honor Tower includes only the top
`observation_deck-colonly`; its spiral stair ribbon is decorative. Add an elevator
interaction to enable the viewpoint, and separate rail collision if allowing
walking there. Sirrine includes `field-colonly`; avoid a stadium-wide convex hull.
The late museums and Lanneau house are approximate exterior silhouettes, without
interiors. Their exact authored footprints and primary reference links are in
the manifest. All model fronts face -Z unless a span axis is explicitly listed.

Storefronts are complete building shells, intended for tiling/selection against
OSM footprints. Use the shell dimensions for placement and collision. Decorative
cornices project about 0.11 m; awnings project about 1 m. The `_3f` suffix means
three **upper** floors, not three total floors. The generator function accepts
an upper-floor count if more baked variants are needed.

Falls Park's upper river is at Godot Y=-0.44 m and lower pool at Y=-8.44 m. The
rapids are on the bridge's concave side (+Z); flow is toward -Z. Its bank surface
is shaped around the shared deck elevation. Remove overlapping flat procedural
terrain and river surfaces for this patch, swap a water shader on the `water`
node, and use concave terrain collision on `falls_park_terrain`. Never hull the
whole park as one convex collision shape. The lawn bowl is decorative terrain;
trees are supplied separately by the scatter kit.

Fluor Field's outfield collider is completely flat at Y=0 and faces upward.
`playing_surface` contains the visual grass, diamond and markings; the stadium
structure contains stands, tall left-field wall and lights. Avoid generating a
convex hull over the ballpark, which would fill the playable open field. The
mini-game spawn anchor is `(0, 0, -25)` in model space. The playing surface has no
seats or posts obstructing the fair outfield. The [official ballpark page](https://www.milb.com/greenville/ballpark)
informs the tall left-field wall and deep center field; the stand layout remains
an authored simplification.

The [café's own exterior images](https://www.swamprabbitcafe.com/ourstory) informed
its brick facade, roof bicycle and trail-facing veranda. The yellow door's
ground interaction anchor is `(1, 0, -2.2)` and the counter anchor is
`(-3.2, 1, -3.6)` in Godot model space. Give the building shell collision rather
than filling the patio with a hull. [Hughes Main Library](https://www.greenvillelibrary.org/locations/main)
uses a curved entrance, colonnade and upper glass band. The [Peace Center](https://www.peacecenter.org/about)
uses the curved brick concert hall and glass-fronted lobby as its main silhouette.

`statue_max_heller` and `statue_bronze` are deliberately simple bronze proxies,
under the prop budget; they are not portrait-level likenesses. Trail markers and
lamp posts are authored interpretations of local street furniture, not measured
products. The trail-sign rabbit is original simple geometry and uses the palette.

Godot-generated `.import` files and extracted `*_palette.png` companions are
accepted alongside these assets. Preserve those files during regeneration.
Changing the source palette requires regenerating all GLBs because each embeds
its own exact copy. The build scripts use Blender and POSIX file locking in the
shared manifest; exported GLBs are platform independent.
