# Landmark integration

Sources are authored game interpretations with primary/public photographs used
as references, never as shipped textures. `build_landmark_textures.py NAME`
rebuilds the original 4K atlases for liberty_bridge, falls_park, rusty_the_rabbit,
and unity_atlas. Model generators are named for their corresponding landmarks.
Use the common OCIO environment and Blender `--python-exit-code 1` in EXPORT.md.
Exact geometry and texture hashes, dimensions and reference URLs are in the
asset manifest. Godot creates LODs; inspect them in game before setting budgets.

Liberty Bridge, Falls Park and the Unity bridges have special elevation origins.
Liberty uses deck midpoint Y=0, with mast feet below that plane; do not shift it
by its lowest vertex. Falls shares that origin and heading, with water from
Y=-0.44 to -8.44. Its 124 by 80 meter patch replaces overlapping world terrain
and river. `water` accepts the runtime water shader. Its reduced terrain collider
does not include every decorative outcrop. The garden empties mark scatter beds.
Revision 2c uses uneven sheet edges, two main drops among three smaller drops,
foam ribbons and pooling at every base. Waterline rock UVs select the darker,
less rough atlas region. Runtime water is owned by the world renderer.

Auro (`unity_park_bridge`) spans 51 meters and Spinks Family
(`unity_park_bridge_west`) spans 34 meters, along X. Both have deck midpoint
Y=0, endpoints Y=-0.35, and four-meter width. These use built suspension/truss
forms rather than the early concept arches. All bridges have continuous
`deck-colonly` surfaces; rail collision can use simple segments in the world.

Honor Tower is `unity_park_observation_tower`, 38.1 meters overall with the
observation floor at Y=30.18 and `viewpoint` at (2,30.18,0). Its staircase is
visual; use an elevator interaction to reach the collidable observation deck.
The plaza is also collidable. The twisting louver shell is an approximation.

`unity_park_playground` is a 36 by 28 meter turf-mound interpretation. Its reduced
mound grid and three slide chutes are continuous upward-facing colliders. Each
slide has top/bottom markers; clubhouse and equipment details are decorative.
Revision 2b includes the timber tower cluster, twin tube/open slides, rope net
and tunnel, belt/bucket/accessible swings, spinners, music/sensory wall, benches,
shade sails, bark mulch and blue surface zones, fences, stepping logs and stones.
The model is not a playground construction design.

`unity_park_splash_pad` has a 22 meter diameter paved area and 42 markers named
`jet_00` through `jet_41`. Replace or hide `water_jets` when enabling runtime
particles; its thin static tubes are preview fallback geometry. Water has no
collision; the paved pad has one continuous flat collider.

Rusty uses the requested 3.7 meter game height, beveled steel plates and weld
beads. The base is collidable; optional simple sculpture collision belongs in
the world. Artist attribution and reference URLs are recorded in the manifest.

Falls revision 2d uses smooth eroded outcrops with shallow horizontal joints,
sharper bank-facing contours, grain normals and moss/damp-rock variation.
Octahedral rock UVs avoid a visible top-pole singularity. The outer 12 m of
bank terrain blends into the supplied local-frame elevation grid; the extra
2 m on each long edge is extrapolated and constrained by the four supplied
corner heights. The river mouths retain the accepted gorge profile; full DEM
conformity starts 10 m outside channel width. Garden meshes, path ribbons,
bowl risers and collision follow the fitted surface. Twenty warm path bollards
use falls_park_emissive.png; path_light_* empties can locate engine lights.
The emissive surface alone is not a claim of scene-wide night illumination.

Swamp Rabbit Cafe is an approximate 25 × 24 m grocery/patio interpretation.
Its exterior shell collider covers the grocery; the separate patio collider
leaves the outdoor approach open. `entrance`, `counter` and `patio` empties mark
interaction points. Furniture is decorative. The front has individually
beveled running-bond bricks, with tiled brick PBR on the side/rear walls;
covered timber porch, string lights, fans, six picnic tables, seven bike racks,
planters and roof bicycle. Original four-map architecture atlas includes warm
lamp and window emission. No reference photograph is shipped as a texture.

Fluor Field keeps a continuous flat `field-colonly` playing surface at ground
Y=0. Its home plate is Godot (0,0,43), center field (0,0,-85), and `field_spawn`
marks the open outfield. The stadium must not receive a whole-model convex
collider: seats, wall panels, roof and concourse are decorative structures.
The authored bowl has 1,380 individual seats, concrete terraces and aisles,
covered steel-framed stands, a 9.14 m left-field wall, scoreboard, foul poles,
and four floodlight masts. `stadium_light_0` through `_3` locate optional pooled
night lights. The emission atlas isolates lamps and scoreboard type from chalk
lines and bases. The footprint and field distances follow the v1 game layout;
the grandstand is an approximation rather than a surveyed seating plan.

KGMU uses separate `kgmu_terminal` and modular `kgmu_hangar` assets. Terminal
front/apron is Godot -Z, centered ground footprint 38 × 26 m, with `entrance`
and `apron` markers and a `light` marker on the red tower beacon. Exterior shell
collision has three volumes plus a continuous apron. The white terminal,
blue entrance columns and control cab use the airport's public exterior photo
as reference; dimensions are authored approximations, with no interior.

Hangar footprint is 25 × 24 m, clear entry 20 m wide by 5.7 m tall, floor at
Godot Y=.15. Side/back walls and the sloped roof have collision; the doorway
and central bay stay open. `plane_parking`, `entrance`, `light`, and interior
light markers support placement. Actual-GLB bounds confirm the delivered
11 m span trainer can taxi into the bay without intersecting those colliders.

Airport props are `airport_windsock`, `runway_edge_light`, and
`taxiway_edge_light`. Each has a `light` empty and its own 2K emissive map.
Windsock cloth extends Godot -Z; rotate around Y for wind direction. The cloth
has static curvature, no animation. Its pole is collidable; small edge lights
have no collision. Runtime pooled lights belong to the world renderer.

## Fluor Field revision b

Three separate colliders: flat field, walking concourse/side ramps, and perimeter barriers. Gate is at left field: Godot (-79,0,-23); concourse marker (0,5,85). Original playing_surface arrays unchanged. Exact delivery SHA256 `f112f63b31603fee133957f334cb3bdb934dd49386d1e23bc52e2aedf58af0ae`. Concourse geometric checks and final overview/mound/street images recorded in codex-fluor-b evidence. Approximate architecture; independent Godot review pending.

## Peace Center

Exterior concert hall/lobby and street plaza, 74x70m footprint. Four collision meshes: flat plaza and separate lobby/stage-house/upper-hall solids. Entrance marker Godot (-9.5,0,-19); light and entry_light/plaza_light markers. Opaque PBR glazing; no accessible interior. River terrace/TD Stage excluded from this module. Hash `3d181b36c74a1cc2d4b06f3a0b65c4515497fa300748e68a1ebc7a6e287abb14`; validation and three reimported previews recorded in codex-peace evidence.

## Hughes Main Library

60x50m approximate exterior module with full-height columned glass rotunda and curved brick/clerestory crown. Four collision meshes: plaza, main wing, lower rotunda glass, upper rotunda shell. Entrance Godot (0,0,-16.4); book_return (7.2,0,-19.6); porch/path light markers. Opaque PBR glazing, no accessible interior. Hash `7fba4dcf09368a5098dd4b3e7e06cfb0aa44ccda063981e5c8ebf3afd6805ee1`. Validation and overview/street/night evidence recorded in codex-library files.

## Heritage Green museums

Four authored exteriors with original 4K four-map PBR sets. Each has a light marker and named fixture anchors. Entrance markers may be elevated: Children's (0,1.5,-14.3), Upcountry (-2,0,-16), GCMA (4.2,2,-15.2), Sigal (0,.45,-7), all Godot metres. Four colliders each; entrance tread/terrace/ramp surfaces exported separately where elevated. Decorative railings/furniture visual. No interiors. Exact hashes and twelve overview/street/night previews recorded in codex-museum-delivery.md and validation/access evidence.

## Large hangar

`kgmu_hangar_large` is a separate 40 × 36 m body with a 41 × 38 m apron, 8 m eaves and 10.8 m ridge. Its open entrance is approximately 32 m wide; jamb tubes reduce exact clear width to 31.89 m. Clear height below the header is 7.495 m above its floor at Y=0.15. It retains the original five collider roles, plus entrance (0,0.15,-18.5), plane_parking (0,0.15,0), light and six interior_light markers. Lamps sit below the roof slope. Its own four 4K map files copy the accepted original hangar maps. Original small hangar output is unchanged. Actual trainer bounds clear the approach and bay; authored dimensions are not a survey.

## Emissive retrofit

`retrofit_emission.py` appends discrete fixture geometry and named light anchors to Liberty Bridge, both Unity bridges, Honor Tower, playground and splash pad. Each now references its own four-map set. Only atlas cells unused by the original mesh were changed; original visible material regions retain their prior pixels. Rail lighting points downward, the tower crown uses three isolated warm bands, and park fixtures use small path bollards. Collision stays exactly as accepted; decorative lights are non-colliding. The GLB's original binary prefix, mesh/accessor records and node transforms remain unchanged.

Run the retrofit after regenerating an original asset, then synchronize its final `.blend` using save_delivered_sources.py. Local mailbox baseline GLBs preserve the exact accepted source for repeatable append-only revision; final `.blend` sources also contain the fixtures. Engine pooled illumination uses deck_light_*, crown_light_* and path_light_* markers. The emission-only Cycles previews demonstrate fixture visibility, not a complete nighttime illumination budget.

Falls Park revision 2e lowers only submerged, grid-aligned riverbed vertices under the cascade to eliminate coarse terrain interpolation through the finer water mesh. Run `fix_falls_bed.py` after generating 2d, and sync the delivered source with `save_delivered_sources.py`. Banks, perimeter, colliders, rocks, water geometry and all existing maps/materials remain exact. `build_falls_foam.py` adds `falls_park_foam.png` and its JSON contract; the engine water material must sample this supplemental translucent mask only on the existing foam atlas cell. See the sidecar for the UV remap. No shared atlas changes are required.

## Falls Park hero revision 3

This revision replaces rounded outcrop triangles with broad fractured granite ledges and tilted slabs, retaining every other original terrain triangle, the 2e submerged-bed correction, all original node transforms, water primitives and the collider. It appends `granite_ledges`, `whitewater` and fifteen `mist_N` markers (three per drop). The first material remains the accepted atlas; only its water cell changes to a restrained brown-green. Two new PBR materials supply original granite and whitewater maps.

Rebuild in this order on a fresh baseline: original landmark textures and `build_falls_park.py` (2d), `fix_falls_bed.py` (2e), `build_falls3_textures.py`, then Blender `build_falls3.py`. The patch scripts keep immutable pre-patch binaries in mailbox evidence for preservation audits and repeatable iteration. `check_falls3.py` checks exact retained bytes, indices, UVs, nodes, collider/water records, map-cell isolation, dedicated alpha material and mist coverage. Synchronize the delivered source blend with `save_delivered_sources.py` after the final patch.

`falls_park_whitewater.json` gives the shader contract. The existing `water` node remains the dark smooth reaches. `whitewater` uses its own masked RGBA/normal/ORM maps, double sided with cutoff .12. The left half of its atlas is falling sheets/current lines, with GLTF V increasing downstream; animate the source sample with `UV.y -= speed * TIME`. The right half contains irregular plunge-pool foam. Keep U in the appropriate half when wrapping. The texture is original artwork, not sampled from a photograph. Mist markers carry `drop_index` extras for the engine emitter placement.

Visual reference: [Reedy River Falls photograph](https://www.campingkiddos.com/blog/south-carolina-waterfalls-road-trip) and [Falls Park photo account](https://waterfallshiker.com/2014/12/29/reedy-river-falls-falls-park/). Public photos are used only as untracked visual references; no photographic pixels enter the shipped assets. The authored eight-metre stepped profile remains an approximation rather than surveyed rock geometry.

Revision 3b changes ledge forms to non-repeating fractured outlines with varied thin layers and smoothly eroded upstream lips; nominal layers span approximately .25–1.05 m, with tilted slabs partly below the waterline. The three minor transitions (indices 0, 2, 4) use two-thirds of their previous sheet span. The two main drops (indices 1, 3) retain every vertex attribute and index exactly. `check_falls3b.py` compares the accepted 3 snapshot and texture hashes, verifies this restriction, and prevents granite triangles from crossing atlas cells. All maps, materials, mist markers, the original bank/water/collider data and both review cameras stay fixed.
