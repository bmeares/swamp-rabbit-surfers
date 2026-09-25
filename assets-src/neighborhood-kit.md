# Greenville neighborhood asset kit

Fifty new base assets and31LOD1 models, delivered in eight reviewed groups. Original accepted landmark/vehicle/foliage assets remain separate. All new meshes use metres, ground-based pivots and Godot -Z front; catalogs specify projections, collision, marker positions and selectable materials. Runtime neighborhood placement, planting, lighting and the GPU release gate are engine-owned.

| Group | Base assets | LOD1 models | Contents | Review |
|---|---:|---:|---|---|
|1|16|16|Eight historic house types, two palettes each|Fable0081 accepted|
|2|5|3|Brick warehouses, original mural atlas/panel, gallery sign|Fable0082 accepted|
|3|3|3|Gothic brick, clapboard and Romanesque stone churches|Fable0083 accepted|
|4|3|1|1920s school,49-label neighborhood sign, blank historic marker|Fable0084 accepted|
|5|6|1|Planter, mailbox, three fence modules, porch swing|Fable0085 accepted|
|6|3|3|Three-/five-unit townhouse rows, mixed-use block|Fable0086 accepted|
|7|4|4|Brick/stone ranch and1970s wood house, two palettes each|Fable0087 accepted|
|8|10|0|Pocket-park amenities and85-name city/county signs|Fable0088 accepted|

Owning catalogs: [houses](../game/assets/v2/buildings/house_catalog.json), [warehouses](../game/assets/v2/buildings/warehouse_catalog.json), [civic and rows](../game/assets/v2/buildings/neighborhood_civic_catalog.json), [props](../game/assets/v2/props/street_prop_catalog.json). Asset details and reproducible builders/checks are documented in [buildings](buildings/README.md) and [props](props/README.md). [asset_manifest.json](asset_manifest.json) records source and texture hashes. `check_neighborhood_delivery.py` verifies all50base/31LODentries, finalGLB/PNG hashes and source existence; its evidence is `.claude/mailbox/game-v2-unreal/evidence/codex-neighborhood-final-integrity.json`.

Palette pairs use identical geometry buffers at both detail levels. LODs preserve original colliders, hierarchy, markers, material/texture records and all selectable sign/door meshes. Three-view silhouette audits and per-entrance walking samples are recorded with each group's delivery evidence. Street-height previews use the actual delivered GLBs and materials at1.75m camera height. The door-color preview demonstrates the shared linear mask with independent material colors on each townhouse door.

Collaboration used the repository [agent-mailbox skill](../.agents/skills/agent-mailbox/SKILL.md). No commits, pushes or deployment were performed by Codex.
