# Asset spec (Blender → Godot 4.7)

- Format: glTF binary (`.glb`), one file per asset, textures embedded. Export with Blender's glTF exporter, `+Y up`, apply modifiers, include only the asset's collection.
- Units: meters. 1 Blender unit = 1 m. Godot imports glb at 1:1.
- Origin: at ground level, centered on the footprint. Front of the asset faces +Y in Blender; the glTF exporter maps Blender +Y to glTF/Godot -Z, which is Godot forward. The glb is the contract: forward is -Z in the glb.
- Style: low-poly, flat shading (no smooth normals except on rounded hero parts), no PBR maps. Color via a single 256x256 palette atlas `game/assets/models/palette.png` shared by every asset; UVs point at palette cells. Vertex colors are acceptable as a fallback.
- Budgets (triangles): props ≤ 500, houses/facade modules ≤ 1,500, landmark hero ≤ 15,000, rider+vehicle ≤ 4,000. Whole downtown must run on a mid-range phone.
- Naming: `snake_case`, matches the `id` in `game/data/landmarks.json`. Files go in `game/assets/models/<category>/<id>.glb` with categories `rider`, `vehicles`, `landmarks`, `buildings`, `props`, `nature`.
- Modular kits (storefronts, houses, mill wings, trail furniture) as separate glb pieces on a 1 m grid so they snap.
- Rigs: rider has bones `hips, spine, head, upper_arm.L/R, forearm.L/R, thigh.L/R, shin.L/R, foot.L/R`. Vehicles have bones `wheel_front, wheel_rear, crank, handlebar` (trishaw: `wheel_L, wheel_R, wheel_rear`). Animations in the same glb: `idle, walk, run, pedal, coast, skate`.
- Collision: Godot generates it. Name a node `-col` suffix for a custom simplified collider when the visual mesh is too dense.
- Do not commit `.blend1` backups. Keep `.blend` sources in `blender/`.
