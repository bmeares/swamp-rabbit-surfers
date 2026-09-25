# Menu vista reference

`game/assets/v2/vista/menu_vista.json` records a curated fall / 18:30 view from Liberty Bridge toward the Reedy River cascade. Positions, camera target and yaw use the shared Liberty Bridge/Falls Park local Godot frame. Parent camera and all instances under the same world placement; keep the camera's vertical FOV and 16:9 aspect ratio. The bridge rail remains visible as foreground context.

The JSON lists every accepted asset instance, transform and dependency hash. Foliage uses baked fall variants with no additional seasonal tint. It is a static reference recipe; the engine owns water animation, wind, atmosphere, clock, UI and rendering integration. The solar elevation is an authored golden-hour composition, not a dated astronomical calculation.

Rebuild with `OCIO="$PWD/assets-src/preview.ocio" blender -b -t 12 --python-exit-code 1 --python assets-src/build_menu_vista.py`. This saves the editable `assets-src/vista/menu_vista.blend`, the recipe and a Cycles CPU reference image alongside the JSON. Verify with the same Blender command using `assets-src/check_menu_vista.py`.

The checker compares the saved Blender camera position, viewing direction and vertical projection with the JSON, checks every instance's transform and dependency hash, and confirms colliders are hidden. A Cycles reference is not a replacement for the final Godot GPU desktop and first-five-minutes review.

The saved reference also includes read-only county heightmap context beyond the Falls asset boundary, sampled from `game/data/heightmap_4m.bin` in the engine's coordinate frame. Its hash and sampling rule are recorded in the recipe. This context mesh stays only in the Blender reference: the engine already supplies the real terrain, land-use material and surrounding OSM scenery. The reference uses a simple neutral grass surface there. Camera framing, foliage placement and the accepted landmark geometry are the reproducible contract; background buildings and live water effects belong to engine integration.

The water reference uses the accepted water mesh with a static glossy material (roughness .08) and the supplemental `falls_park_foam.png` on existing foam-region polygons. This is a disclosed preview equivalent, not an exported change to the landmark's shared atlas or the game shader. The recipe identifies this substitution explicitly.
