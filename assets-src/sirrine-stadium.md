# Sirrine Stadium exterior and field

The `sirrine_stadium.glb` and `_lod1.glb` pair use the same original four-map
4K atlas, pivot, collision and marker positions. Counts and hashes are recorded
in `asset_manifest.json` and `game/assets/v2/landmarks/polish_catalog.json`.

References: [Greenville High facilities](https://greenville.k12.sc.us/gvilleh/facilities),
[NPSL's stadium announcement and aerial](https://www.npsl.com/10019/), and the
[South Carolina location photo of the gateway](https://sc.reel-scout.com/up_images/8/132838.jpg).
The front has three pale stucco round arches, flanking ticket buildings, two
curved open bleacher banks, a west press box and corner floodlights. Stonework
belongs to retaining surfaces. Reference imagery is not used in game textures.

The placement envelope is a modeled 120 by 180 metres, origin at field centre,
with the main approach along Godot -Z. Entrance marker is [0,0,-84]. The field
is 48.768 by 109.728 metres; goal lines are 91.44 metres apart. Numeric field
markings are original curve geometry. Site dimensions and seating layout are
approximations. Unlike the actual sloping site, the game entrance and field are
both at ground grade. Revision b removes the full-footprint visual slab. Only
the field and narrow concourse/gateway paving are supplied; surrounding terrain
and grass remain visible. Flatten the field pad from [-26,0,-57] to [26,0,57]
in local Godot coordinates; this is also recorded in the layout JSON and catalog.

All three arches admit a pedestrian at grade. The field collision is continuous,
and the stands use continuous sloping collision below the visible terraces.
Three access cuts per side remove the upper tiers and add real concourse-to-tier
ramps beneath stone portals. `stand_entry_*` markers locate their outer mouths.
Bench planks are visual; the narrow painted aisles contain no seats. Random
grey/brown fieldstone uses world-scale atlas tiling on plinths, end walls and
gateway retaining returns, with concrete caps and exposed grey support framing.
Bright metallic aluminium benches remain distinct from grey concrete risers.
The small brick service building has a `restroom_entry` marker. Fine alpha-cut
chain-link uses the otherwise unused hair atlas cell; every other cell is opaque.
Light poles and perimeter decorative rails are visual; ticket/service buildings,
press box, gateway/access piers, arch soffits and field fence have collision.
A six-metre fence gap keeps the front entrance route open. LOD preserves those
colliders exactly. `seat_home` and `seat_away` are section reference markers,
not guaranteed NPC hip positions on a bench.

Four `light_*` anchors mark the floodlight heads. Only the fixture lenses emit;
painted yellow goalposts, turf and stone are non-emissive. Actual engine lights
are a separate integration choice. The scoreboard is blank apart from the school
name, with a `scoreboard` marker for runtime scores.

Rebuild:

```sh
python3 assets-src/build_sirrine_textures.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_sirrine.py
python3 assets-src/check_sirrine.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_sirrine.py
```

Validation and warm 12-degree-sun CPU renders are in the current mailbox's
`evidence/sirrine-*` files. Native game rendering and placement remain Fable's
independent review gate.
