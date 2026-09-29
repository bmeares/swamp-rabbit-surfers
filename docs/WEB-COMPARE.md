# Web versions compared: Three.js rewrite vs Godot web export

Updated 2026-09-29 08:35 EDT. Both builds were measured on `rog` (GTX 970M, Wayland, Chromium 153 and Firefox 156, real GPU), served from
localhost. Nothing is published anywhere. Raw results: `build/web-compare/*.json`, `godot_web_bench_console.log`; screenshots in `build/web-compare/`.

## Verdict (honest)
- **Performance: the Three.js build wins by a wide margin.** Same route, same machine: about 100 fps (vsync-capped) / 246 fps uncapped with 1% lows of 85 / 123 fps,
  against Godot-web at 47.9 fps avg with a 7.1 fps 1% low and 40 hitches >= 50 ms. Load: 0.9 s vs 25 s. Download: 7.2 MB gzipped (11 MB raw) vs about 100 MB brotli.
- **Looks: not yet at parity, but it is now a credible contender.** After this round it uses the game's own rider/bike with skinned animation, PS2 trees (+ impostors),
  the Terrain3D lawn/forest/dirt/rock textures by land-cover class, animated pedestrians, glb traffic, street furniture, the real Falls Park core (with the game's cascade/pool
  shaders ported) and the Liberty Bridge glb. It is still visibly below the Godot game in the areas listed under "Gaps". A fairer statement: the web-native path costs
  roughly 1/15 of the download and 1/2 to 1/5 of the frame time, and gets to "same art assets, simpler shading and simpler world logic". It does not yet look as good.
- Caveat on the fps numbers: rog's panel is 100 Hz, so the default Three.js runs sit at the vsync cap (10 ms frames). The uncapped run shows the real headroom (246 fps).
  Godot-web is below the cap, so its number is its true speed. Resolutions differ slightly (browser window 1568x715 for Three.js; Godot web canvas is the same window; native Godot below is 2560x1080 with 0.7 render scale on Low).

## Numbers (same route: game/debug/bench.gd city route, 120 s after an 8 s warm-up, ebike 24.3 m/s, noon, shadows on)
| metric | Three.js, Chromium 153 (vsync 100 Hz) | Three.js, Chromium uncapped | Three.js, Firefox 156 | Godot web (Compat, Low, threads), Chromium 153 | native Godot Linux, Vulkan, Low (build/b3-playtest/rog2) | native High |
|---|---|---|---|---|---|---|
| fps avg | 99.8 | 246.0 | 99.1 | 47.9 | 75.6 | 48.4 |
| fps 1% low | 85.3 | 123.3 | 52.6 | 7.1 (0.1% low 1.1) | 22.6 | 16.2 |
| frame ms p99 | 10.1 | 6.8 | 12.0 | n/a in console (about 140+ ms worst) | 33.6 | 43.9 |
| worst frame ms | 130 | 40 | 80 | n/a | 120 | 143 |
| hitches >= 50 ms (>= 100 ms) | 1 | 0 | 2 | 40 (9) | 14 (3) | 38 (3) |
| draw calls avg / max | 129 / 150 | 128 / 150 | 120 / 144 | not exposed on web | max 1035 | max 1780 |
| triangles avg / max | 757k / 1.04M | 778k / 1.11M | 742k / 1.07M | not exposed on web | max 1.39M | max 2.03M |
| main-thread JS per frame avg / p99 | 0.5 / 1.9 ms | 0.44 / 1.0 ms | 0.55 / 2.0 ms | - | - | - |
| load to first playable frame (localhost) | 0.86 s | 0.81 s | 1.44 s | 25.3 s | - | - |
| download | 7.2 MB gzip (11.2 MB raw) | same | same | 100 MB brotli (pck 92.6 + wasm 7.9), 190 MB raw | 683 MB zip | - |

Godot-web bench line (from `?args=--bench,--quality=Low`, console): `BENCH done fps_avg=47.9 fps_1pct_low=7.1 fps_01pct_low=1.1 hitches50=40 hitches100=9 frames=5974`.
Firefox is slower in tile building on the worker threads (avg 90 ms vs 26 ms per 256 m tile) but streams without visible stalls (2 hitches).
The Three.js runs were taken on the build before a last near-tree tint tweak (`content.js`, colour only, no geometry/perf change); screenshots are from the final build.

## Side-by-side spots (Three.js final build on rog vs the native Godot game shots)
| spot | Three.js | Godot (native, build/b3-playtest/shots/best) |
|---|---|---|
| falls lower pool | three_falls_lower_pool.png | godot_native_falls_lower_pool.png |
| Liberty Bridge | three_liberty_bridge.png | godot_native_liberty_bridge.png |
| S Main underpass | three_s_main_underpass.png | godot_native_s_main_underpass.png |
| residential trees | three_residential_trees.png (at 900,900 in-scope edge) | godot_native_residential_trees.png |
Also `three_main_st.png`, `godot_web_menu_vista.png` (Godot web running the menu vista) and `godot_web_after_bench.png`. All in `build/web-compare/`.
The Godot-web build renders the same scene as the native game at lower quality (Compatibility renderer, Low, textures capped 512/256); a matching-spot capture of the
web Godot gameplay was not scripted (only the menu vista and post-bench frames), so use the native shots as the visual reference for Godot.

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

### Build and asset pipeline (this round)
- `web3/tools/assets.mjs`: gltf-transform + meshopt (EXT_meshopt_compression) + WebP textures + meshopt simplify (sloppy fallback for UV-island-limited landmark meshes). Output `web3/public/models/` = 6.9 MB.
  Contents: rider (casual/cycling/skater, skinned, walk/run/idle/pedal/coast/skate/fly), ebike/bike/skates/jetpack/pedicab, 6 NPC bodies (4.5k tri near, 1.1k tri far), 4 cars, bus, trolley, 7 PS2 tree species
  (lod0 + lod1 + 8x2 impostor sheet), 28 props, 19 landmarks (Liberty Bridge 27k tris, falls_core 30k, Peace Center 30k, Unity Park set, stadiums, museums), 7 v3 hero facades. KTX2 was skipped (no `toktx` here); Draco not needed.
- `web3/tools/convert.py` adds `landcover.png` (RGBA class weights from `control_4m.bin`) and the Terrain3D lawn/forest/dirt/rock albedo textures (`g_*.webp`), plus landmark/hero placement.
- Runtime: `instfield.js` (distance-tiered instancing: glb -> low glb -> impostor card, rebuilt every 14 m), `crowd.js` (instanced pedestrians with the walk cycle baked into a vertex-animation texture, 10 real
  `AnimationMixer` characters within 15 m, instanced traffic), `landmarks.js` (lazy load by distance, falls water/cascade shader ports), `player.js` (rider + vehicle glbs, wheel bones), ground shader in `materials.js`.
  Heavy work stays in 3 workers (tile meshing); main-thread JS is 0.5 ms/frame average. One shadow light (2048 map, +-56 m around the player; near trees, riders, cars, buildings cast).
- Bench harness: `web3/tools/cdp_bench.mjs` (Chromium DevTools protocol client, no playwright needed on rog); the page also POSTs `window.__benchResult` to `?post=URL` (used for Firefox).

## Gaps (still open, honest)
- Falls Park: the game's `falls_core.glb` terrain "wings" float above the raw contour terrain (the game edits its terrain around the falls; web3 only clips the ground inside a box), the river ribbon shows at the wrong level,
  and the Liberty Bridge glb deck height (0.4 m) does not match the walkable deck the rider uses (3-6 m), so the rider rides above the deck. The bridge, cables and falls do render and animate.
- Rider starts on raw terrain at some of the shot spots (river valley at 0,150 is -14 m); no spawn snapping to the trail.
- Buildings are still extruded OSM footprints with a window shader, not the game's 1,695 SketchUp downtown glbs or v3 facade kit (only 7 hero facades placed); no business signs, no photo facades.
- Near-tree LOD (glb) is flat olive and sits a little darker than the impostors; no seasons, wind, weather, audio, menus, multiplayer, wildlife.
- Traffic has no IDM/signals/parking; pedestrians share one palette texture per body (tint only, no wardrobe); camera can collapse in very narrow streets.
- The map ends at the box edge (x 1280 / z 1024): spots at the far edge show the void.
- Firefox and Chromium were measured; Safari/mobile were not.

## First-pass notes (superseded by the tables above)
The first pass (procedural boxes, SwiftShader only) measured 213k tris / 94 draws / 1.95 ms JS with meaningless fps; `bench_swiftshader_*.json` in the build folder are from that pass.
