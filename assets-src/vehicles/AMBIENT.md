# Ambient road vehicles

Four original civilian bodies—sedan, small SUV, pickup and delivery van—use the existing bus rig convention. Each base is14,000visible triangles, with a skinnedLOD1 near3,820triangles. The pickup has an open bed; van has opaque cargo sides and rear split doors. These are modeled generic vehicles, not manufacturer replicas. No police vehicle is included.

`game/assets/v2/vehicles/ambient_vehicle_catalog.json` records final GLB hashes, per-map hashes, dimensions, wheel radius and paint choices. Existing hero vehicles and the accepted Greenlink bus are unchanged.

Wheels use localY = worldX. Rotate by `-distance / wheel_radius` for travel along Godot-Z. `steer_front_L/R` use localY up and parent their front wheel joints. Left is negativeX; right is positiveX. Runtime owns vehicle/controller collision. Headlight/taillight markers, driver seat and exhaust markers are included. Lamps use a dedicated emissive atlas, strength2; white/amber/red cells emit while paint, tires, glass and metal remain dark.

The shared `ambient_vehicle_paint_mask.png` is linear, with only the paint UV tile white. Two declared sRGB palettes are slate blue[65,96,137] and warm red[145,58,43]. Apply `albedo *= mix(vec3(1), srgb_to_linear(selected) / srgb_to_linear([190,196,202]), mask.r)`. The street-height preview implements this mask formula on the delivered GLBs. Either palette works on every body at both detail levels.

Reproduce textures with `build_ambient_vehicle_textures.py`; build meshes with Blender `build_ambient_vehicles.py -- sedan small_suv pickup delivery_van`. `check_ambient_vehicles.py` reimports both levels, verifies actual contact-patch movement under wheel rotation, front steering axis/parents, UV tile isolation, emissive binding, budgets and hashes. Evidence: `codex-ambient-vehicle-validation.json`; day previews `codex-ambient-vehicles-a.png` and `-b.png`, plus `-night.png`. Cameras are1.75m above grade.

# Greenlink shelter

`props/bus_stop_shelter` is4.3×1.84m with a shallow arched roof, open front, transparent wind screens, three seat markers, wheelchair-space marker, boarding marker and downlight marker. Base4974triangles; LOD1800. Closed structural/bench/screen colliders are retained exactly inLOD; signs, information board and transparent screens also remain exact. Three-angle silhouetteIoU minimum0.98963.

The Greenlink text sign and transit information board are original drawings; the information board points to the city's site and invents no route data. Reference: [City rider information](https://www.greenvillesc.gov/rider-information). Reproduce with `build_shelter_textures.py` then Blender `build_bus_stop_shelter.py`; LOD uses `build_kit_lods.py -- prop bus_stop_shelter`. Catalog entry is appended to `props/street_prop_catalog.json`. Street-height evidence is `codex-neighborhood-bus_shelter.png`.
