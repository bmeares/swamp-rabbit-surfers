# Hampton Station

The asset includes the long brick warehouse, companion hall, low repeated white
roof bays, loading dock, open courtyard/lawn, reclaimed furnishings, festoon
lights and weathered water tank. References: [Hampton Station](https://hamptonstation.com/),
[landlord plan](https://www.collettre.com/images/Properties/Editable_Site_Plan_6.26.25.pdf),
and [aerial reference](https://unsplash.com/photos/aerial-view-of-a-long-modern-industrial-building-complex-qj1BYDZTtR0).
The observed roof profile is shallow, without tall sawtooth skylights. Geometry,
brick/rust/roof maps and simple name typography are original; no downloaded
photograph is used as a game texture.

This is a photo-informed exterior, not a survey. The hall complex,
tenant bays, courtyard arrangement, tank dimensions and landscaping are modeled.
The current tenant roster is deliberately not painted into this exterior asset.
Revision b replaces the full ground slab with localized concrete apron, gravel
drive and courtyard paving. A rounded putting green has a darker fringe and
small hole flags. Four empty soil pits have `tree_0` through `tree_3` anchors for
runtime planting. The end-wall mural is original black-and-white lettering and
a geometric railway/water-tower emblem painted into the albedo. Brick repair
patches, dock lintel soot and painted-over panels vary the masonry.
The local origin stays at the original hall-complex pivot; front is Godot -Z. The long hall
end wall bears the name, while `entrance` [-7.6,.85,-68] marks the raised loading
dock. `ramp_entry` [-7.6,0,-80] starts a 2.8m-wide ramp rising .85m over 10m.
`courtyard`, `trail_connection`, `tower_base`, `light` and `dock_light_*` support
placement and interaction.

Both LODs retain exact ground, ramp, hall/dock, planter and tower-foot collision
and marker positions. Halls have solid exterior collision and no playable
interior. The water tower legs/ladder are visual; the foot blocks collide.
The tower is across the rail corridor at local Godot [92.64,0,88.76], using
Fable's modeled 120m northwest offset from the rear hall end and placement
heading 220.8 degrees. `water_tower` is a separately named mesh with identity
transform and baked geometry coordinates; its tower-foot colliders and
`tower_base` marker are children. Removing this node removes the complete tower.
The atlas layout JSON also records its anchor, terrain pads and tree locations.
Only dock fixtures and festoon bulbs emit. The one original 4K four-map PBR
atlas is shared between the LODs. Exact counts/hashes are in the manifest and
landmarks/polish_catalog.json.

```sh
python3 assets-src/build_hampton_textures.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_hampton.py
python3 assets-src/check_hampton.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_hampton.py
```

Current-topic evidence uses `hampton-*` filenames. Godot placement and visual
review on the Mac are separate from the asset-side validation.
