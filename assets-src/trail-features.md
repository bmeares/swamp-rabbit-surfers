# Trail features

Six original base assets and four LOD1s in `game/assets/v2/landmarks/` and `props/`. Units are metres, Y up, front -Z; source Blender files use Z up. Category catalogs and `asset_manifest.json` contain current hashes, bounds, markers, maps and LOD paths.

| Asset | Placement and interaction |
|---|---|
| springer_street_tunnel | 40m along Z, 6m clear width, floor Y.16, 3.19m clearance. Flat portal, green rail, central yellow bollard; 10 light markers. Closed floor, wall, roof, wing and bollard collision. |
| srt_truss_bridge_30m / 60m | Span along X; 4.2m deck width, deck surface Y.20. Start/end markers at deck ends. Upward two-triangle `deck-colonly`; rails are visual and engine traversal constraints remain necessary. |
| trailhead_kiosk | Timber map board with `read_point`. Original schematic orientation diagram, explicitly not to scale. `map_board` can receive a replacement texture. |
| trail_gate_bollards | Green reflective bollards and side gates, 1.156m central clearance, `clear_passage` marker. |
| adaptive_sports_pavilion | Open timber cycling shelter with three trishaw-bay markers, wide entry and two light markers. Slab and column collision. |

Springer appearance is grounded in the **actual top photograph** on page47 of the [city Haynie-Sirrine neighborhood plan](https://haynie-sirrine.community/content/files/2025/04/2024-Haynie-Sirrine-Neighborhood-Plan.pdf). The lower images are inspiration examples and were not treated as the existing tunnel. Fable0095 confirmed the flat portal correction. Interior dimensions, fixtures and material wear are game interpretations, not surveyed measurements.

The separate `mural` mesh references the existing original 12-cell `neighborhood_murals_atlas.png` copied byte-for-byte from props. It defaults to `alphaMode=BLEND` with baseColorFactor alpha0. To enable the community-art variant, duplicate its material and set alpha1; UVs already lay out the original mural cells. This is optional game artwork, not a claim that those murals exist at Springer. Concrete remains behind the overlay.

The pavilion is a modeled open shelter, **not a verified replica** of the Roger C. Peace exterior. The confirmed adaptive cycling program is at [157WelbornStSuiteB101, TheCommons](https://service.greenvillemed.sc.edu/need/detail/?need_id=1158741). Bridges are original SRT-inspired modules with requested spans, not replicas of named surveyed crossings. No reference photographs are shipped.

Only the lamp cell of the original shared `trail_atlas` emits. Yellow bollards use a separate non-emitting cell. Interior preview area lights are placed at supplied fixture markers; runtime lights belong to the engine.

Reproduce with `build_trail_textures.py`, then Blender `build_trail_features.py -- NAMES...`; register with `register_life_assets.py CATEGORY/NAME...`, then `build_kit_lods.py -- trail NAMES...` for the four assets over3k. `check_kit_lods.py NAMES...` preserves original binary prefixes, nodes, colliders, markers, materials and selectable mural geometry. `check_trail_features.py` audits all10GLBs, exact spans/deck planes, marker counts, default mural opacity and emission isolation. `render_trail_features.py -- portal|interior|mural|bridge30|bridge60|pavilion|props` renders actual GLBs at1.75m eye height.

The bridge LODs deliberately retain more triangles to preserve thin railings: budgets11k/28k, versus18.9k/36.2k base. Other LOD budgets are3.5k tunnel and3k pavilion. Validation and three-view silhouette evidence are in the local mailbox trail delivery files.
