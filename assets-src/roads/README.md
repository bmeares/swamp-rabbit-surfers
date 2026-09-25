# Road and ground materials

Six original, seeded 2048-square PBR sets with separate albedo, OpenGL normal,
and ORM maps. Source is authored directly in image space; no downloaded imagery
or unresolved procedural shader is involved. Rebuild with
`python3 assets-src/build_road_textures.py` and Blender `build_roads.py`.

The GLBs are four-meter material swatches with continuous flat colliders, except
`trail_edge_line`, a four-meter by ten-centimeter alpha paint strip with no
collider. Use the maps on the terrain/trail mesh; do not instance swatches to
construct the whole route. U follows trail length, V crosses its width.
For the implementer's UV convention U=meters, set material U scale to 0.25;
V remains unchanged for the four-meter-wide trail. This yields a two-meter
center dash and two-meter gap. The dash is about eleven centimeters wide.
Edge lines are separate decals at V=0.03 and V=0.97, slightly above the asphalt.
Enable alpha scissor 0.5 and disable culling for the paint strip.

Other surfaces repeat over four by four meters: running-bond brick pavers,
one-meter-jointed concrete, mixed rounded river rock, and bark-chip mulch.
Normals encode millimeter-scale relief; rock/mulch swatches remain flat geometry
and need terrain geometry where their silhouette matters. Repeat wrapping is
required. The source noise and wrapped stone/chip shapes are periodic.
