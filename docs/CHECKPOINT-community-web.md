# Community activities and browser updates

## Play and build

- Three.js: `cd web3 && npm run build`. Serve `build/b4-web-three` with an HTTP server. `npm run build:code` bundles code without regenerating source data or models.
- Godot: play at https://bmeares.com/greenville/. Build with `bash game/web/export_web.sh --simplify` or reuse imported assets with `--skip-stage`. The current export has threads and audio enabled and requires HTTPS / localhost with COOP/COEP. Publish with `bash tools/deploy_godot_web.sh`. PWA service workers remain disabled; nginx supplies the headers. The prior silent HTTP export is archived at `build/b4-web-godot-http`.
- Garden: use the Map search or the Three.js pause menu's garden action. Four beds sit between 5 and 9 McHan Street. Walk up and press F / touch Use to plant, water, and harvest after 45 seconds of gameplay. Harvest pays 35 Rabbit Bucks. Ten litter pieces pay 10 each and 50 for completing the cleanup. Both engines save progress and include garden / cleanup journal activities. Garden harvests and permanent litter pickups count even before selecting their journal activity.

## UI and graphics

Three.js now streams optimized Godot landmark GLBs, including the Liberty Bridge, museums, Peace Center, Fluor Field Sirrine Stadium, the zoo gate, Springer Street tunnel and other key downtown facades. Procedural structures inside their footprints are suppressed. Ambient wind, waterfall sounds, bird calls, bell and pickup sounds use Godot audio assets. Authored bicycle and e-bike models load in the background while the existing wardrobe remains usable. Standard gamepads support movement, looking, interaction, rides, menus and map.

Mobile keeps currency, Map, Menu and thumb movement controls. Use, Bell and Hammock are contextual. Photo mode and journal details remain accessible in the pause menu. Technical geometry / scenery counters are removed; F3 only toggles the small frame rate indicator. Fullscreen is offered on the title and pause screens, including mobile; browser support still determines availability.

This advances parity; it does not establish complete equivalence. Three.js still uses procedural city scenery outside the selected authored landmarks and its existing collision approximation. It does not implement Godot's ENet multiplayer. The Godot web tier omits the northern extension, airport and music to reduce its payload.

## Why launch was slow

World construction blocked the first title screen. Bounds calculation instantiated landmark scenes, the initial terrain ring built synchronously, shader warmup allowed 75 seconds, and the build cache could not serialize deferred SurfaceTools for bridge rails. That cache failure forced scenery construction on subsequent launches.

The title now appears before world construction, the builder yields between setup phases, landmark bounds are baked, nearby terrain streams, shader warmup has a 1.5 second budget, and SurfaceTools serialize into the versioned cache. Rider physics waits for local collisions before play. Streaming retains the rider position even before its camera follows; the main 3D rendering pass is disabled behind loading art. On Web, shared scene requests and mesh jobs could remain pending indefinitely. Shared scenes, mesh commits, forest batches and instance buffers now complete in the budgeted main thread tile loop; desktop workers remain enabled. Large compressed HTTP responses now support ETag revalidation and 304 responses.

## Verification and measurements

- Native community checks: proximity and walk restriction, planting / watering / harvest, persisted state, litter rewards and cleanup bonus, geometry.
- Three.js community checks plus 84 story checks passed.
- Browser F-key check: full garden cycle, rewards, litter, map search, reload persistence, authored Liberty Bridge and no page errors.
- Mobile browser: real touch planting, hidden clutter, fullscreen enter / exit, authored bicycle loading, controller movement and no page errors. Screenshots: `build/community-check`.
- Godot web: exported successfully and rendered the live title and entered Story play in Chromium WebGL2 with no script or page errors. The local collision phase completed in 15.8 seconds under software rendering; the matching native check completed in 5.5 seconds. Software rendering was slow; this is a compatibility check, not a hardware frame rate benchmark.
- Headless native profiling: menu ~2.5 seconds, cold world ~23 seconds; cache repair reduced warm world setup to ~11.5 seconds. These measure CPU setup, not complete GPU readiness.
- Local Three.js test: initial nearby tiles ready ~1.75 seconds on emulated mobile; cached reload ~0.62 seconds. Runs used reduced test density and local hosting; network / phone performance will differ.
- Godot web compressed transfer: 85.2 MB Brotli, 94.3 MB gzip, 162.3 MB raw. A cold download remains substantial. Compressed download ETag / 304 behavior verified.

Checks: `godot --headless --path game --script res://../tools/check_community.gd`, `node web3/tools/check_community.mjs`, `node web3/tools/check_story.mjs`, `python3 tools/check_web_community.py`, `python3 tools/check_web_mobile.py`. Early launch regression: `XDG_DATA_HOME=/tmp/srs-launch-check godot --headless --path game --script res://../tools/check_launch_transition.gd -- --cam`.

## Earlier b4 naming and plain HTTP LAN hosting

The implementation extends the existing b4 source; b3 was a stale artifact folder name. Both current web build targets now use b4 paths. The Godot export disables thread support and PWA service workers. The custom shell filters only the generic secure-context notice for a single-thread export with no extensions, retaining WebGL2 / Fetch checks and all threaded-build checks. Godot 4.7 initializes an audio-position worklet even for sample playback, so insecure HTTP sessions use the Dummy audio driver; HTTPS / localhost retain normal sound. An explicit 48 kHz web mix rate avoids a zero-rate allocation failure in Dummy. Optional browser APIs still follow secure-context restrictions. Web terrain computes and applies queued chunks with a per-frame budget instead of waiting on workers.

The server command above listens on all network interfaces; visit the server's actual LAN IP, not `0.0.0.0`. On the current machine the LAN URL is `http://192.168.0.222:8060/`. Build options refresh even with `--skip-stage`, preventing an old imported stage from silently retaining a threaded export.

Verified in a fresh Chromium profile on the LAN IP: `isSecureContext=false`, `crossOriginIsolated=false`, thread support disabled, title rendered and Story play reached without script / page errors. The collision phase took 22.9 seconds under software rendering; this is compatibility evidence, not a hardware benchmark. Repeat with `python3 tools/check_godot_http.py http://<server-LAN-IP>:8060`. Three.js b4 mobile / fullscreen / controller smoke check passed again.

## HTTPS deployment with threads and audio

The current Web preset enables threads. `https://bmeares.com/greenville/` uses the existing valid domain certificate and a static nginx route. `/greenville` redirects to the trailing slash so relative engine / worker URLs resolve under the route. The HTTPS server in `/etc/nginx/conf.d/bmeares.conf` includes `/etc/nginx/greenville.locations.conf`, sourced from `game/web/nginx-greenville.conf`. COOP, COEP and CORP headers apply to HTML, scripts, audio worklets, WASM and game data. Existing domain routes retain their configuration.

The deployment tool verifies gzip copies against the current raw export before copying only `index.*` runtime files into a versioned release under `/var/www/greenville/releases/`. It switches `/var/www/greenville/current` atomically, then reloads nginx. Gzip static compression, ETag revalidation and `application/wasm` are active. Source / staged assets are outside the served directory. nginx configuration backup: `/etc/nginx/conf.d/bmeares.conf.before-greenville-20260930`.

Local development for the threaded export uses `python3 build/b4-web-godot/serve.py 8060` and `http://127.0.0.1:8060/`. For the archived silent HTTP version use `python3 build/b4-web-godot-http/serve.py 8060 --bind 0.0.0.0` instead. HTTPS retains normal audio; browser audio playback starts after user interaction. Web mesh / terrain tasks retain budgeted main-thread fallbacks because earlier browser worker jobs stalled; the engine itself runs the threaded template.

Deployment checks: `sudo nginx -t`, domain TLS verification, trailing-slash redirect, gzip engine response, MIME type and isolation headers. Browser check: `python3 tools/check_godot_https.py`.

Fresh-profile Chromium verification on the public domain passed: secure context, cross-origin isolation and threaded template all true; Story gameplay reached without page / script errors. The real audio context ran at 48 kHz, loaded both position and streaming worklets, and produced a nonzero captured output peak (~0.052). Screenshots: `build/community-check/godot-https-title.png` and `godot-https-play.png`. HTTP redirects to HTTPS, `/greenville` redirects to `/greenville/`, and staged project paths return 404. The existing homepage backend returned 502 before and after this deployment; its upstream configuration was preserved.
