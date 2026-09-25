# Checkpoint: memory (2026-09-25)

Problem: `/usr/bin/time -v godot --headless --path game -s ../tools/check_world.gd` peaked at 13.8 GB resident with the
dummy renderer; the Android build (arm64, Mobile renderer) died on the loading screen. Targets: under 3.0 GB on High,
under 1.2 GB on the mobile tier, title vista / Liberty Bridge budget / first five minutes unchanged nearby.

## Result (same command, this box, dummy renderer)

| | before | after |
|---|---|---|
| High: `check_world.gd`, whole process peak RSS | 13.8 GB (13,819,300 kB) | **2.68 GB** (2,684,020 kB) |
| High: world build alone, peak RSS / static peak | 12.5 GB / 12.0 GB | **2.29 GB** / 2.07 GB |
| High: `check_world.gd` wall time | 4 min 12 s | 1 min 05 s |
| Mobile tier: `check_world.gd -- --mobile`, whole process peak RSS | ~12.5 GB (not measured separately: Low only halved the foliage; old code + today's texture imports = 5.93 GB) | **1.11 GB** (1,105,192 kB) |
| Mobile tier: world build alone, peak RSS / static peak | (as above) | **1.06 GB** / 0.76 GB |
| Mobile tier wall time | ~4 min | 1 min 02 s |

check_world now asserts both (`MEM_BUDGET`: High static peak <= 2500 MB and VmHWM <= 3000 MB; mobile static peak
<= 950 MB and VmHWM <= 1200 MB), right after the build. The mobile run is its own suite step: `run world_mobile g -s
../tools/check_world.gd -- --mobile` (the builder's `force_quality = "Low"`, which is what a phone gets anyway:
`OS.has_feature("mobile")` or the Mobile renderer -> density 0.5 -> `TIERS.Low`). Every other world assertion is
unchanged and exact on High, including the 4M-triangle Liberty Bridge budget (3.93M).

## Where the memory went (measured before changing anything)

| contributor | before |
|---|---|
| Textures: Codex pngs imported lossless (compress/mode 0, no mipmaps), decoded to RGBA8 per load: landmark glbs 3.77 GB (a 4K map = 64 MB; ~200 MB per landmark), building kits 2.11 GB, foliage 1.65 GB, props 0.65 GB | ~8.2 GB |
| SurfaceTool accumulation while building every tile's ribbons / boxes (stages ribbons +0.83 GB, buildings +2.06 GB, freed at commit) | ~2 GB transient |
| Nodes: 153,577 (122,760 MultiMeshInstance3D averaging 3.8 instances each, 18,137 MeshInstance3D), 182,991 CollisionShape3D each with its own shape, 188,557 orphan (out-of-range collider) nodes, 664k objects | ~1 GB |
| Terrain3D: all 437 regions (height + control + color maps) + the RF heightmap copy | 0.51 GB |
| world.json (29 MB): 0.38 GB as Dictionaries in the builder, again for the whole game in main.wj, and a 0.5 GB transient in the Weather autoload at startup (it only needed the river) | 0.4-0.9 GB |
| Mesh.get_faces() in the builder's mesh pick (and in check_world): each call caches a TriangleMesh + BVH on the mesh | ~0.5 GB (check side) |
| tile mesh vertex positions 146 MB (1.55 billion "world" triangles were mostly MultiMesh instances), trimesh colliders 5.75 M verts | ~0.4 GB |

Meshes and materials were already shared per asset (1,268 distinct meshes); foliage was already MultiMesh.

## What changed

- **Texture imports** (`tools/texture_imports.py`, run by `tools/check_assets.sh` before and after `godot --import`):
  every png in `game/assets/v2/{buildings,foliage,landmarks,props,roads,vehicles,npc,rider,wildlife}` is VRAM
  compressed (S3TC/BPTC, ETC2/ASTC) with mipmaps, `*_normal` as normal maps (RGTC); flat maps (flat normals, constant
  ORM) import at 256 px and maps made of uniform 4x4 blocks (Codex's per-cell ORM atlases, 153 files) at a quarter
  size: the same texels. This is what the editor's detect_3d does on first use; the headless box never ran it.
  Sky, vista and pipeline pngs untouched. 8.2 GB -> ~1.2 GB for the whole asset set.
- **Tile streaming** (`world_builder.gd`, reusing its 256 m tiles): the build computes everything as data (placement,
  grids, transforms, colliders, box footprints, ribbon segments per tile) and registers per tile what to build
  (`_later`: ribbon / polygon / water / box emitters, the tile's MultiMesh cells, its colliders with shared shapes,
  lamp heads, leaf litter, the berm). `stream(focus)` builds the tiles whose square is within `TIERS.<tier>.stream`
  of the camera (nearest first, within 300 m at once, the rest ~8 ms a frame) and frees built ones beyond
  stream + hyst; new tiles get the current night / season state. Kit and prop meshes / materials / maps no live
  MultiMesh uses are dropped (`_mm_use`).
- **glb streaming**: landmark, KGMU, church / school / sign / marker / park-furniture glbs keep their node, anchors,
  colliders data, lights and lists; the glb instance loads within its meshes' farthest draw distance + hyst and is
  freed beyond (`_glbs`, `_stream_glbs`). v2 landmarks with a Codex `_lod1.glb` (Hyatt, Sirrine, Hampton Station,
  the Lanneau house, the Springer tunnel) use it beyond 150 m, as the trail features do (the new Hyatt and Sirrine
  glbs would otherwise have put the bridge estimate at 4.11M).
- **Terrain** (`terrain.gd`): Terrain3D regions (1024 m) stream within `TIERS.<tier>.terrain` of the camera; the rest
  of the map is a 64 m far-field mesh per region (splat-colored, 1.5 m low, drawn to 4.5 km) shown only where its
  region is out. The height sampler keeps the float16 heightmap as RH (was converted to RF). check_terrain moves the
  proxy camera to each splat probe (its assertion unchanged).
- **Data**: `tools/osm/osm_to_world.py` writes `world.json` without the footprints (4.5 MB; + `churches` centroids for
  Audio's noon bells) and `buildings.json` with one footprint per line; the builder parses it line by line into
  shared-key dicts (136 MB instead of 290 MB as one tree), drops them after the buildings stage, drops world.json and
  the placement-only grids before streaming, and shares seg_grid entries between cells. check_world reads the
  building heights before the build.
- **Mobile tier**: `TIERS.Low` stream 600 m (buildings / props end at 540 m there), terrain 1600 m, foliage density
  0.5 (as before), and every map >= 1024 px is drawn from its first mip <= 1024 px (`_mob`: cut from the imported mip
  chain, no recompression; 4K -> 1K, 2K -> 1K).
- `Mesh.get_faces()` replaced by index-length counts in the builder and check_world (no cached TriangleMesh).

## Radii (one place: `world_builder.TIERS`)

| | tiles | hysteresis | Terrain3D regions | glbs | textures |
|---|---|---|---|---|---|
| High | 1200 m (every tile range is <= 900 m) | 200 m | 4000 m (title camera far plane) | draw distance + 200 m | full |
| Low / mobile | 600 m | 150 m | 1600 m | draw distance (x0.6) + 150 m | <= 1024 px |

At the Liberty Bridge: High builds 88 tiles and 33 of 456 glbs; mobile 32 tiles and 16 glbs.

## Suite

Full `tools/check_all.sh` after the last edit: **ALL PASS** (25 steps incl. the new world_mobile), 0 script errors. check_all.sh
now gives each run its own `XDG_DATA_HOME` (or `SRS_DATA_HOME`), inherited by check_net's and first_five's second
processes; check_net.sh backs up / restores the save in that dir.

## Left

- Real phones: `_mob` reads each texture back (`get_image()`) before cutting its mip; on the Vulkan Mobile renderer
  that is a GPU readback per texture at load (slower loading, not measured on a device). On GL Compatibility it
  would return nothing and keep full size. A device run should confirm memory and load time.
- Resident vs static: glibc keeps ~300 MB of freed small blocks from the build (the gap between the two columns);
  Android's allocator returns more. The footprint JSON is still parsed at every launch (~5 s); a binary per-tile
  format would cut both.
- Streaming hitches: a teleport builds the tiles within 300 m and every glb in range in one frame; farther tiles
  follow at ~8 ms a frame. Plane flights at speed may see tiles arrive late at 900 m (High).
- The far-field terrain is not season-tinted and not textured (beyond 3-4 km, in fog).
- main.gd still keeps world.json (now 4.5 MB, ~55 MB parsed) for the map, crowd and swim.
- New Codex pngs import with project.godot `[importer_defaults]` (VRAM compressed, mipmaps, size limit 2048) until
  `tools/check_assets.sh` (or `python3 tools/texture_imports.py` + an import) gives them their class cap.
- `game/data/buildings.json` (26 MB) is a new generated file with the same status as world.json.

## Texture caps (2026-09-25, DESIGN "Art direction": 1080p target, no 4K anywhere)

VRAM compression + mipmaps made every 4K map a 22 MB .ctex in each of two formats; the pack went 1.08 -> 3.14 GB.
`tools/texture_imports.py` now sets `process/size_limit` on every 3D png (never 0):

| class | cap | files |
|---|---|---|
| `assets/v2/landmarks/*` (hero landmarks) | 2048 | 55 |
| buildings, props, vehicles, npc, rider, wildlife, roads, foliage (atlases included) | 1024 | 457 (+ 36 landmark block atlases, 3 moon maps) |
| uniform-block atlases (2K source -> quarter) | 512 | 117 |
| flat maps (constant ORM, flat normals) | 256 | 46 |
| `sky/stars.png` (4096x2048 equirect) | 2048 (-> 2048x1024) | 1 |
| `sky/moon_*` | 1024, compression left as is (env shader) | 3 |

The 36 4K landmark ORM atlases made of uniform 4x4 blocks stay at their lossless quarter size, 1024: 512 would average
neighbouring cells. Vista (1600 px, menu backdrop) and pipeline probes (2K, check only) are untouched.
project.godot `[importer_defaults]` texture adds `process/size_limit: 2048` so a new png never imports at 4K.

Both variants stay imported (`import_etc2_astc=true`): Godot packs only the platform's one. Checked: a Linux
`--export-pack` holds 711 `.s3tc.ctex` and 0 `.etc2.ctex`; the Android APK 711 `.etc2.ctex` and 0 `.s3tc.ctex`.

| | before | after |
|---|---|---|
| `.godot/imported` ctex, s3tc (711 live files) | 2,779 MB | **639 MB** (largest 5.6 MB) |
| `.godot/imported` ctex, etc2 (711) | 2,779 MB | **639 MB** |
| Linux pack (`tools/build_release.sh linux`) | 3,144 MB | **1,002 MB** |
| Android APK (`tools/build_release.sh android`) | 3,149 MB | **1,008 MB** |
| High: `check_world.gd` peak RSS (static / resident in-check) | 2,684 MB | **1,412 MB** (1,085 / 1,327 MB) PASS |
| Mobile: `check_world.gd -- --mobile` peak RSS (static / resident) | 1,105 MB | **934 MB** (626 / 935 MB) PASS |

Pack now: textures 639 MB, scenes 241 MB, audio 44 MB, data 68 MB.

`world_builder._mob` (the mobile tier's runtime 1024 cut): still needed for the 55 hero landmark maps (2K, one mip
dropped), nothing else is above 1024 now. But its loop starts at `lv := 1`, so every map >= 1024 px, the 1024-capped
ones included, is cut one mip to 512 on the mobile tier, with a `get_image()` readback each. Suggested (world_builder
owner): return `t` when both sides are `<= MOB_MAX` (and start `lv` at 0), so only the landmark 2K maps are touched;
the mobile memory above includes the extra 512 cut, so expect it a little higher after that fix (well under 1200).
