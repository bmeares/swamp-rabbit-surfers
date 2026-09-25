# Greenlink bus lighting

The revised bus adds small white headlights, red tail lamps, a warm GREENLINK destination panel and interior ceiling strips. New fixture vertices follow the existing chassis skin; light empties are children of the chassis joint. All accepted geometry, inverse binds, bone transforms and animation accessors remain unchanged. Each fixture uses a previously unused atlas cell, so white body trim, red paint and gold grab rails do not emit.

The original destination glyph geometry remains beneath the two-triangle illuminated panel. This keeps the original geometry intact and holds total visual triangles below the existing vehicle cap. Four-map paths are greenlink_bus_{albedo,normal,orm,emissive}. Regenerate the base with build_bus.py, then apply retrofit_emission.py greenlink_bus and save_delivered_sources.py. Final source greenlink_bus.blend contains the imported revised GLB. Named headlight_*, taillight_* and interior_light_* anchors follow the chassis.

Revision bus-b adds restrained warm glazing emission in the existing shared glass cell (side, rear, door and windshield). Run `revise_bus_glow.py` after the fixture retrofit. The sRGB mask value (137,90,45) decodes to linear (0.25016,0.10224,0.02624), approximately a quarter of the headlight's red-channel intensity. Other emission cells and the entire GLB remain byte-identical to revision a.
