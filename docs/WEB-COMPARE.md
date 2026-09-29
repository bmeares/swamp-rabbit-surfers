# Web versions compared: Three.js rewrite vs Godot web export

Written 2026-09-29 overnight. Section 1 is the from-scratch Three.js rewrite (`web3/`, built to `build/b3-web-three/`).
The Godot-web agent may append its own section below ("2. Godot web export") with numbers for the same route.

## 1. Three.js rewrite (web3/)

### Serve and run
```
cd build/b3-web-three && python3 -m http.server 8080      # any static server; no special headers needed
# open http://localhost:8080/            play
# open http://localhost:8080/?bench=1    120 s bench on the Godot route; JSON shown on screen (click to download) and in window.__benchResult
```
Extra URL params: `?at=x,z,yawDeg` (spawn), `mode=walk|bike|skates|jetpack`, `hour=H`, `pitch=deg`, `pr=1` (pixel ratio cap, default 1.5),
`shadows=0`, `aa=0`, `radius=760` (tile stream radius m), `nocrowd`, `touch=1` (force touch UI). Controls: WASD move (A/D steer on bike/skates),
drag mouse or Q/E look, Space jump / jetpack climb, Ctrl (or C) descend, Shift sprint, Tab (or 1-4) walk/bike/skates/jetpack, N advance the clock, F3 stats.
Needs a browser with WebGL2 + module workers + DecompressionStream (any 2023+ Chrome/Edge/Firefox/Safari 16.4+).

Rebuild: `cd web3 && npm install && python3 tools/convert.py && npx vite build` (convert.py reads `game/data/*`, writes `web3/public/data/`;
the Vite output is `build/b3-web-three/`). Screenshots and bench: `python3 web3/tools/shots.py shots|bench 120 W H tag [query]` (headless Chromium via playwright, SwiftShader).
Nothing is published anywhere; the folder is static files only.

### Size and load
| item | size |
|---|---|
| JS (three + game) | 582 KB (150 KB gzip) + tile worker 102 KB |
| terrain heightfield (3.6 x 3.3 km, 4 m grid, u16, gzip) | 1.03 MB |
| aerial texture (2 m/px SC RFA orthophoto, JPEG q78, 1832x1668) | 0.89 MB |
| surface atlas (game's `surface_atlas.png`, 512x512) | 0.35 MB |
| 182 tiles x 256 m (roads/trail/sidewalks/bridges, 5,586 buildings, 42k aerial trees + city inventory trees, water, parking lots, lamps; gzip) | 0.84 MB |
| **whole build** | **3.8 MB** (budget 40 MB) |
| before first frame (code + heightfield + atlas + aerial + ~36 tiles) | about 3.3 MB |

Load time (local static server, headless Chromium/SwiftShader, 3 workers): about 1.0 s from script start to the loading screen lifting
(heightfield decode, texture upload, 9 near tiles built off-thread). Network transfer time is not included: at 3.3 MB it is under 1 s on 30 Mbit/s.

### Performance (same route as game/debug/bench.gd, 120 s + 8 s warm-up, ebike speed 24.3 m/s, noon, shadows on)
**No GPU was available** (this box has only a Matrox BMC adapter), so the browser ran SwiftShader (CPU rasteriser). The fps values are therefore
worthless as absolute numbers and only useful for relative changes; the machine was also shared with other agents' Godot runs. The numbers that transfer
to real hardware are the main-thread JS cost, draw calls and triangle counts. A real-GPU 60 fps claim is NOT verified; someone should run `?bench=1`
on a laptop (rog/mac are off-limits for me) and paste the JSON here.

| metric | 1280x720 | 640x360 |
|---|---|---|
| route flown | 2918 m | 2921 m |
| frames / fps avg | 326 / 2.7 | 460 / 3.8 |
| fps 1% low (mean of worst 1% of frames) | 1.2 | 1.7 |
| frame ms p50 / p99 / max | 367 / 750 / 850 | 250 / 517 / 650 |
| hitches >= 50 ms | 312 (every frame; SwiftShader) | 453 |
| **main-thread JS per frame (update, excl. GL submit) avg / p99 / max** | **1.95 / 9.1 / 13.7 ms** | 1.70 / 7.5 / 12.1 ms |
| JS + renderer.render submit avg / p99 / max | 4.1 / 12.2 / 15.6 ms | 3.9 / 11.3 / 21.6 ms |
| **draw calls avg / max** (shadow pass included) | **94 / 105** | 94 / 105 |
| **triangles avg / max** | **213k / 243k** | 214k / 247k |
| tiles built on the route / worker build time avg / max | 103 / 27 ms / 93 ms | 103 / 27 ms / 86 ms |
| geometries / textures live | 232 / 5 | 234 / 5 |

Raw JSON: `build/b3-web-three/bench_swiftshader_1280x720.json`, `bench_swiftshader_640x360.json` (fields: fps_avg, fps_1pct_low, frame_ms, js_update_ms, cpu_ms, hitches, draw_calls, triangles).
Reading: frame time is entirely rasteriser-bound in this environment (resolution barely matters, triangles do, as expected for a CPU vertex pipeline).
The JS side is cheap (about 2 ms average, streaming tiles integrated within a 2.5 ms/frame budget, all geometry built in Web Workers and transferred).
Whether 60 fps holds on a mid laptop GPU depends on a workload of about 100 draws and 210k triangles per frame plus a 1024 px shadow map, which is light
for any GPU from the last decade, but that is an estimate, not a measurement.

### What is implemented (vs the Godot game)
Implemented, from real game data (converted by `web3/tools/convert.py`):
- Terrain from `heightmap_4m.bin` (4 m grid near the player, 8 m mid ring, 16 m far field) textured with the game's graded 2 m SC aerial (so Reedy River, the falls, fields and woods have real colour).
- Roads (all classes, widths by class), sidewalks, pedestrian ways, the Swamp Rabbit Trail, road bridges (deck + slab) and a curved Liberty Bridge deck; surface atlas cells (asphalt, concrete, pavers) via a shader that tiles inside the atlas cell with textureGrad.
- 5,586 extruded buildings (roof/wall by OSM type, atlas wall textures, gable roofs on houses, procedural window grid with night-lit windows in the shader), footprint collision.
- Trees: aerial crown-detection points plus TreePlotter inventory as `InstancedMesh` (two species shapes, near and far LOD per tile, per-instance colour); about 42k in scope.
- Instanced pedestrians (up to 420) walking sidewalks/trail and cars (120) on road centre lines, chained across tile edges; lamp posts (instanced) with night glow.
- Sky dome with day/night cycle (24 min/day), sun/moon light, stars, fog colour follows the horizon; one shadowing directional light (70 m box around the player); animated water material for mapped water polygons.
- Rider on the SRT at Falls Park (Liberty Bridge) with walk / bike / skates / jetpack (altitude hold: Space climb, release hover, Ctrl descend), Tab switching, curb step-up, jump/hop, spring-arm follow camera with terrain/building clipping, touch controls (virtual stick + buttons), F3 fps overlay, `?bench=1` harness.
- Streaming: 256 m tiles, fetched, gunzipped, parsed and meshed in workers, transferred as ArrayBuffers, integrated nearest-first within a per-frame budget, unloaded past radius + 260 m.

### Honest gaps
- Scope is the inner-city box x -2304..1280, z -2304..1024 m (Falls Park, Downtown, West End, RiverPlace, Unity Park, SRT to Unity Park, Cleveland Park side); not the whole city, no Paris Mountain/Travelers Rest/zoo.
- No Godot art: no hero glb models (Liberty Bridge is a plain curved slab, Falls is only the aerial photo, no falls sheet, no statues/signs/business facades), no PS2 tree glbs, no rider/NPC/vehicle models (boxes only), no `v3_hero_facades`, no photo facade atlas beyond the 16-cell surface atlas.
- No audio, no seasons/weather, no event calendar, trolley, pedicabs, wildlife, multiplayer, save game, menus/title vista, minimap (optional item skipped), landmark labels.
- Traffic is simple: cars follow centre lines at random speeds with no IDM, no signals, no parking, no buses; pedestrians do not avoid each other; agents reverse at dead ends.
- Terrain is the raw 4 m contour raster (no path-grade edits or building foundations from the game), so roads can sit slightly off terrain on slopes (draped with a 0.1-0.2 m lift + polygon offset); bridge decks are straight ramps between endpoint heights; deep dips (>2.5 m) under a road/trail are auto-bridged by a heuristic.
- Cross-tile items (big water polygons, buildings straddling a tile edge) belong to the tile that holds their first point/centroid.
- Camera can collapse to 1.6 m in narrow streets next to a building (seen at the Main St landmark spot).
- Shadows only near the player and only buildings/rider/vehicles cast; trees do not.
- Performance numbers above are SwiftShader only; no real GPU or mobile device was measured.

## 2. Godot web export
(to be appended by the Godot-web agent)
