# Night sky and phased moon

All texture content is original procedural artwork, with no photo or catalog dependencies. Rebuild with `python3 assets-src/build_sky_textures.py`, then `python3 assets-src/build_stars_b.py` for the final sky-b panorama, then `OCIO="$PWD/assets-src/preview.ocio" blender -b --python-exit-code 1 --python assets-src/build_moon.py`. Verify with `python3 assets-src/check_sky.py`.

`game/assets/v2/sky/sky_catalog.json` records texture orientation, phase lighting, scale and hashes. `stars.png` is a 4096×2048 sRGB equirectangular artistic sky: top +Y/zenith, centre -Z/north, three-quarter width +X/east. Its longitude seam is exact and pole rows constant. Decode sRGB and begin at emission multiplier 1; this is an 8-bit visual map, not calibrated HDR. The existing engine equirectangular mapping matches the recorded formula.

`moon.glb` is a 128-triangle, radius-one disk centred at the origin, facing Godot -Z, with +Y up and no collision. Its PBR material is an import fallback. For celestial rendering, sample albedo in sRGB, normal in linear space, normalize `normal*2-1`, then multiply linear albedo by `max(dot(normal,sun),0)`. The normal map represents a hemisphere and crater relief; do not add another sphere normal to it. Tangent +X is image-right, +Y image-up, +Z toward the viewer. UVs have been checked against the actual exported mesh.

To match the engine phase clock use `a=phase*2*pi`, `sun=(sin(a),0,-cos(a))`: phase 0 new, .25 right-lit quarter, .5 full, .75 left-lit quarter. Earthshine is optional and belongs to the runtime material. The albedo contains no terminator or directional shading. Keep disk transparent outside the albedo alpha mask. For a half-degree apparent diameter, set disk radius to `distance*tan(.25 degrees)` and billboard toward the camera. Do not use scene-distance attenuation on the celestial material.

`check_sky.py` samples the delivered normal/albedo maps through that phase equation and writes a labeled phase proof plus numeric lit-area checks to mailbox evidence. The lunar surface is an artistic interpretation, not a scientific map.
