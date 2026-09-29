# Building kits

Storefront inventory and placement contract: `game/assets/v2/buildings/storefront_catalog.json`.

Regular modules use 8x10m shells, narrows 4x10m, corners 8x8m. Ground-centred origins, metres, Godot -Z fronts, +X second face on corners. Total floor counts include ground shops. Roof height is 3.3+(floors-1)*3.1m; roof equipment extends above. Tile shell footprints; reserve 0.17m cornice and up to1.19m awning/balcony projection. Corner markers include entrance_side, sign_side and light_side.

Closed shell collider includes roof; optional balcony-colonly provides upward floor surfaces. Decorative rails have no collider. Windows are opaque PBR exterior glazing. Storefront kit sign boards are blank until assigned a verified nearby business.

GLBs use three shared canonical storefront atlases (one/style), each with original 2K albedo, normal, ORM and emissive. Per-name compatibility maps are byte-identical; use catalog texture paths for shared engine material resources.

Rebuild textures: `python3 assets-src/build_kit_textures.py storefronts` and `python3 assets-src/build_storefront_signs.py`.
Rebuild GLBs: `OCIO="$PWD/assets-src/preview.ocio" blender -b --python-exit-code 1 --python assets-src/build_storefronts.py -- all`.
Validate and refresh catalog: `python3 assets-src/build_storefront_catalog.py`.

Blender sources are generated alongside this file. Validation measures exported GLB bytes, marker positions and closed shell bounds; engine integration remains a separate review.

## Mill kit

Measured inventory: `game/assets/v2/buildings/mill_catalog.json`. Wings use 12x12m /24x12m shells and4m sawtooth bays; walls6m, roof maximum8.04m. Snap markers are at shell ends. Reserve gutter projection0.345m and end fixture0.21m. Shell and closed roof prisms have separate collision.

Water tower actual visual bounds x±3.555m, Godot Z-3.936..3.552m and height18.74m including mast. Composite collider covers separate legs/tank/cap; ladder and catwalk are visual. Smokestack base4x4m, coping4.15x4.15m, height28m; closed solid collider below visually open flue.

Two shared mill brick/metal four-map2K atlas sets, with byte-identical per-name compatibility aliases. Use catalog canonical paths. Wings expose entrance/light/snap_left/snap_right; tower light/ladder_base; stack base. Ground-centred origins, metres, GodotYup.

Build textures with `python3 assets-src/build_kit_textures.py mills`; build geometry using Blender `--python assets-src/build_mill_kit.py -- all`; validate/catalog using `python3 assets-src/build_mill_catalog.py`.

## Selectable storefronts (revision b)

The same sixteen GLB paths now have separate `sign` and `awning` meshes. `sign` reuses the existing sign marker node/translation; both corner faces share one selectable mesh, while sign_side remains an empty. All other marker transforms, colliders and unaffected facade triangle records remain exact. Sign text changed from raised letters to textured panels; fabric keeps its geometry and normals. Three material slots: original shell PBR, unlit sign with emission mask, rough nonmetallic fabric. Standard glTF KHR_materials_unlit is used for signs.

Shared `storefront_signs_atlas.png` and `_emissive.png` are 4K; `storefront_signs_atlas.json` reserves 24 blank sign cells and lists six awning colors. Every cell is 1024×512 px; UV size (0.25, 0.125), top-left origin in glTF/Godot imported UVs. Sign defaults cell 0; awning defaults cell 24. Apply `UV_selected = UV_default + selected.uv_offset - default.uv_offset` independently to each mesh's material. No scale adjustment is needed; mesh UVs already include half-texel padding. The runtime business-sign path fills verified names separately. The awning material uses only atlas color; no emission.

`build_storefronts.py` generates the base, then runs `revise_storefronts.py` to split indices and append selectable data while retaining original vertex buffers. It saves the final imported split scene as the editable Blender source. Catalog schema2 includes selectable metadata and revised hashes; footprint/placement fields retain their original values. `check_storefront_revision.py` checks exact retained triangle records/colliders/markers against the local review baseline, plus every selectable UV cell. This audit uses untracked review evidence; normal clean rebuilds need only the source/texture generators.

## Multistory mill additions

`mill_main_3f` /`mill_main_4f` have24x16m shells,4.2m storeys and wall heights12.6m/16.8m. Low pitched roof/monitor rises2.77m above walls. `mill_tower` has6x6m body,21m walls/five storeys and pyramidal roof reaching about24.14m. Catalog records exact visual bounds and new hashes; original four mill entries remain unchanged.

Both mains have snap_left/right atX±12, plus four corner anchorsX±12/GodotZ±8. Tower corner anchorsX/Z±3 support corner alignment; choose opposite corners/orientation for adjoining bodies. Two closed colliders per module: body and roof/monitor. No interiors. Existing mill brick2Kfour-map atlas, with per-name copies; entrance/light markers are cataloged. Build only additions with `--python assets-src/build_mill_kit.py -- mill_main_3f mill_main_4f mill_tower`.

Mill tower revision c replaces the low cap with a4.8m tall pyramidal standing-seam metal roof, bracketed7.10m-wide eaves, finial and static clock. Total height26.75m. Body6x6m/21m,entrance/light/corner anchors and shell collider unchanged; roof collider follows the new cap. Catalog has revisionc and final measured bounds. `check_mill_tower_revision.py` audits exact unchanged lower-body records against local review evidence.

## Residential kit

`game/assets/v2/buildings/house_catalog.json` inventories eight houses: Craftsman8x10m,shotgun5x14m,ranch16x9m,Victorian10x12m,each with _alt palette and exactly identical binary geometry. Main-body centre/ground origins; frontGodot-Z. Reserve measured visual bounds/lot_clearance for porch,stairs,roof and bay projections. Porches extend2.2m and steps3.4m from frontbodywall. Entrances/porch atY0.45,three0.15m steps to ground stairs_entry. Each has light marker.

Closed shell/chimney/bay,closed roof volumes and upward porch/tread surfaces are three separate colliders; posts/rails decorative,no interior. Own2K original four-map PBR sets; albedo changes across palette pairs. Mainstyles sage/cream/redbrick/blue;alts ochre/periwinkle/tanbrick/rose. Victorian includes bay and steep asymmetric frontgable with gingerbread,turnedposts and spindle rails.

Rebuild: `python3 assets-src/build_house_textures.py`, Blender `--python assets-src/build_house_kit.py -- all`,then `python3 assets-src/build_house_catalog.py`. Catalog checker validates exact palette-pair geometry,closed shell/roof collision and support at1392 approach samples. Engine traversal remains a separate integration check.

## Kit LOD1 variants

All seven mill, sixteen storefront and eight house modules have `_lod1.glb` variants. Each module's catalog entry contains `lod1.path`, SHA256, triangle count and visual bounds. LOD0 files remain unchanged. Pivots, markers, collision primitives, material records and external image dependencies are exact copies; storefront sign/awning meshes and UV contracts are also exact. The runtime may retain LOD0 collision while swapping visuals.

Rebuild using `build_kit_lods.py -- mill`, `-- storefront` or `-- house` in Blender with the usual OCIO config. Most shells use silhouette-aware decimation. `kit_lod_shapes.py` explicitly rebuilds the distant water tower and smokestack to keep thin structural framing, the cap and the full shaft outline within budget. The binary preserves original buffers and appends reduced meshes, so disk size is not reduced; the intended saving is visible triangles. Saved source blends represent the delivered variants.

`python3 assets-src/check_kit_lods.py` checks every accepted-source buffer prefix, collider/marker/material record, sign/awning primitive, dependency and catalog hash. It compares rasterized silhouettes from front, three-quarter and side views. The minimum overlap is 92.3% across 31 assets; all other assets exceed that. These are distant meshes: small railings, muntins, brick relief and roof seams simplify or disappear. Set the engine switch distance by GPU visual review.

## Greenville neighborhood residential additions (group 1)

`build_neighborhood_houses.py` and `build_neighborhood_house_textures.py` author eight new types, each with a geometry-identical `_alt` palette: Queen Anne, Foursquare, Tudor cottage, Colonial, Cape Cod, split-level, hip-roof mill cottage and mill duplex. `neighborhood_houses.py` owns their dimensions/palettes/features. These are regional archetypes, not copies of individual addresses. Reference context: [City historic districts](https://www.greenvillesc.gov/historic-districts-in-greenville), [Hampton-Pinckney neighborhood history](https://www.hampton-pinckney.org/about/), and [SC Archives Woodside Mill Village nomination](https://www.nationalregister.sc.gov/greenville/S10817723036/S10817723036.pdf). All delivered geometry and texture pixels are original or derived from our existing authored atlases.

The appended `house_catalog.json` entries carry exact GLB hashes, texture paths, bounds/lot clearances, original geometry-buffer hash, entrance markers and LOD1 records. Main-body widths/depths are integer metres, origin is footprint centre at ground, Godot front is -Z. Queen Anne wraparound and Colonial side porches extend beyond main-body bounds; use measured visual clearance for lots. Mill duplex uses primary markers for its first entrance and `entrance_2`, `porch_2`, `light_2`, `stairs_entry_2` for the second. Every primary entrance/porch is at Y0.45, stair approach marker at grade. Shell and roof are closed collision volumes; porch/steps are upward walking surfaces, including side porches. These are exterior-only buildings.

`build_neighborhood_house_catalog.py` checks every approach along three lines, binary-exact palette pairs, closed collision edges and accepted prior catalog preservation. `build_kit_lods.py -- house NAME...` now accepts an optional name filter so the accepted originals are not regenerated. `check_kit_lods.py NAME...` preserves base BIN prefix, node/marker/collider/material/texture records and audits three-view silhouette overlap; it updates manifest entries. Distant shells target 2,000 triangles. Appended GLBs retain unused original binary data to prove preservation, so their on-disk size does not measure visible draw cost.

`render_neighborhood_lineup.py -- LABEL NAME...` uses the delivered GLBs/materials and a 1.75m eye height. Evidence `codex-neighborhood-houses_a.png`, `_a_alt.png`, `_b.png`, `_b_alt.png` and camera sidecars show both palettes. Image order is reversed from argument order because the camera faces Blender +Y front: a left-to-right Colonial, Tudor, Foursquare, Queen Anne; b left-to-right mill duplex, mill cottage, split-level, Cape Cod. These CPU previews establish asset form/materials; runtime lighting/canopy/polygon placement and GPU performance remain engine-owned.

## West End / Village warehouses (neighborhood group 2)

`build_neighborhood_warehouses.py` builds `warehouse_brick_2f`, `_3f`, `_4f`: 18×16m footprint, 3.8m floor pitch, arched industrial sash windows, corrugated loading shutters, low loading docks, corbelled parapets and roof vents. Closed exterior shell/dock collision, ground-centred origin and front -Z. Light/entrance anchors and the separate `sign` mesh are retained byte-for-byte in LOD1. The warehouse catalog records exact delivered hashes, bounds, maps and LOD counts.

`warehouse_ghost_signs_atlas.png/.json` contains eight unlettered faded wall-paint cells. The selectable `sign` mesh defaults to cell 0; apply the catalog UV offset delta to choose another. Imported glTF/Godot UV origin is top-left; mesh UVs include 2px edge padding. The paint uses a lit, rough, nonmetal alpha-blended material so the brick shows through. It is not emissive. `neighborhood_export.py` patches this explicit second material after standard export, refreshes the manifest/evidence and saves the final delivered GLB as its Blender source. `validate_assets.py` handles the declared selectable materials separately from the canonical four-map shell.

Art source `build_neighborhood_art.py` is original procedural/vector composition and seeded paint wear; no reference pixels. Validation `build_neighborhood_catalog.py 2 ...` checks closed collision, ground/front, material/image dependencies and UV containment for every selectable choice. Evidence street previews `codex-neighborhood-warehouses.png` (4f,3f,2f left-to-right) and `codex-neighborhood-village_art.png`; LOD audit preserves every sign primitive, UV and material record. Final runtime atlas uniforms and neighborhood placement are engine-owned.

## Neighborhood churches (group 3)

`build_neighborhood_churches.py` builds brick Gothic (12×22m), Southern white clapboard (8×16m), and Romanesque stone (14×24m) church archetypes. Ground-centred footprint, Godot -Z front, raised 0.45m landing and three supported approach steps. Every church includes `entrance`, `stairs_entry`, `light` and `bell` empties; bell is centred on the visible bell in an open belfry, suitable for spatial audio. Their exterior shell, roof/tower volumes and walking platform use separate colliders. Buttresses, window trim and decorative rails do not add collision; there is no accessible interior.

Dedicated four-map atlases come from `build_church_textures.py`: original colored leaded glass in the glass cell, emitted color only on glass/fixtures, and retained architectural materials. Gothic lancets, round-arched Romanesque panes/rose and clapboard sash proportions are modeled distinctly. Day/night street-eye lineups are `codex-neighborhood-churches.png` / `-churches_night.png`, with actual delivered materials. Their order is stone, white, brick left-to-right. `neighborhood_civic_catalog.json` holds the three exact asset/LOD hashes, bounds and markers. LOD1 targets 3,000 visual triangles while preserving the full hierarchy, markers, colliders and materials. `check_neighborhood_entries.py` tests three walking lines through every stair/landing; `check_kit_lods.py` tests three-view silhouette and exact retained contracts.

## Neighborhood civic group 4

`school_1920s` is a 28×18m, two-storey brick school archetype with limestone window lintels, tall subdivided sash, central classical entrance/pediment, cornice and parapet. It suggests Greenville's historic neighborhood schools without reproducing an individual site. `entrance`, `stairs_entry` and `light` markers; raised 0.45m landing and three steps validated by `check_neighborhood_entries.py`. Closed exterior shell plus upward entry collision, front -Z and main-footprint ground origin. Dedicated LOD1 preserves markers/colliders/materials. `build_neighborhood_civic.py` is the source, `neighborhood_civic_catalog.json` holds hashes/bounds/LOD information. Street-height evidence: codex-neighborhood-civic_school.png.

## Townhouses and mixed use (neighborhood group 6)

`build_neighborhood_rows.py` supplies three- and five-unit brick townhouse rows (18×12m and30×12m), exactly6m per unit, three floors, independent stoops/steps and entry/light anchors. `door_1` through `door_N` are independent mesh nodes using the shared four-map building material. `townhouse_door_mask.png` is a linear/non-color R mask: only door-leaf cloth-cell UVs are white; every other visual vertex samples black. Assign independent shader/material instances per door, use the mask to mix the base color with a tint ratio, and convert the catalog's default sRGB color to linear before dividing. Albedo detail is retained; emission, roughness and normals are unchanged. The PNG is referenced by GLB extras auxiliary_textures, catalog metadata and the manifest texture hash. `check_townhouse_contract.py` proves all eight door meshes are fully covered, non-door geometry is unmasked, unit spacing is6m, and816stoop/step samples are supported.

`mixed_use_3f` is an18×12m brick block with three ground-floor shops and two floors of flats above. `sign`, `sign_2`, `sign_3` independently select from the accepted storefront sign atlas, defaulting to cells0,2,14. Entry/light anchors accompany each shop. Closed exterior shell, no interior. `neighborhood_civic_catalog.json` holds these three modules and LOD records. Every separate door/sign primitive, UV, material and node is preserved exactly in LOD1; visible budgets are4,500/6,000 for three-/five-unit rows and4,000for mixed use. Street-eye previews: codex-neighborhood-modern_rows.png and -modern_rows_doors.png; the latter demonstrates five per-door colors through the actual shipped mask, without changing delivered assets. Left-to-right mixed use, five-unit row, three-unit row.

## Mid-century houses (neighborhood group 7)

`build_midcentury_houses.py` and `build_midcentury_textures.py` supply `house_brick_ranch_stone` and `house_contemporary_1970s`, each with an exact-geometry `_alt` palette. Ranch footprint20×10m includes a14m brick body shifted+3m and an open6m carport at the left; the central ground origin covers the complete planned footprint. Low hipped roof, fieldstone entry/chimney accents and broad picture windows suggest Gower/Cleveland Forest houses. The carport collider includes columns and roof but leaves the vehicle bay open. The16×12m contemporary house uses vertical timber cladding, a low shed roof, large front windows and rear clerestory; surrounding wooded lots come from the engine's neighborhood profile, not baked asset trees.

Both retain the house entrance/porch/stairs/light contract,0.45m raised floor and standard porch/step approach. `build_neighborhood_house_catalog.py NAME...` appends selected additions and preserves all prior catalog entries; the mid-century check records24unchanged prior houses, two exact binary palette pairs and696supported approach samples. LOD1 targets2,000visual triangles, also binary-identical across palettes. SourceBlends, house_catalog and manifest are synchronized. Street-eye primary/alternate previews: codex-neighborhood-midcentury.png and -midcentury_alt.png; contemporary left, ranch/carport right. Separate LOD/palette/preservation proofs are retained under group7 evidence.
