Swamp Rabbit Surfers — Godot browser edition
============================================

Play at https://swamprabbitsurfers.com/play/ in a desktop browser with WebGL 2
and S3TC texture support. The first visit loads the full game. Keep the tab open
until the menu appears. Use the arrow keys and Enter or click a menu button.
Choose Play, then Story Mode, Free Play or Party Mode. In the party lobby,
Enter joins the keyboard or marks you ready. Move with W, A, S and D.

Saves live in this browser's site storage. Reload the page for updates. Native
downloads at https://swamprabbitsurfers.com/ suit devices with limited browser
memory. The web edition uses smaller textures and streams ground and collisions
from the same heightmap as the native game. Native Terrain3D, Vulkan effects and
direct UDP/LAN multiplayer are unavailable. Online rooms use secure WebSockets.

Building and checking the browser edition
------------------------------------------
Use the repository's Godot version with its matching threaded web_release.zip,
Python Pillow and brotli. Set GODOT to the engine path and SRS_WEB_TEMPLATE to
the zip path if the Web template isn't installed. SRS_WEB_OUT overrides the
default output directory. From the repository root, run

    bash game/web/export_web.sh

This copies the full project into an independent Web stage, applies the Web
variants there, imports that stage and writes the release plus gzip and Brotli
copies. Use --skip-stage only with an already imported, current game snapshot.
It refreshes the HTML loader, browser runtime scripts and Web preset.

Serve the export using HTTPS with COOP/COEP headers, or use the local server

    python3 game/web/serve.py 8060 --dir build/current-web-godot

For a local smoke test, install Python Playwright and its Chromium browser, then run

    python3 game/web/test_web.py --dir build/current-web-godot --smoke all --out build/web-qa

This starts its own loopback server and uses fresh browser storage for each mode.
The test sends real key presses and mouse clicks, checks player movement and a
Big Ball kick, and writes screenshots, console logs and result.json for each mode.
Use --smoke free, story or party to repeat one path. On busy machines, add
--screenshots final --secs 1200 to keep only the last frame of each successful
test and allow more time per step. Use --screenshots none for just the logs and
measurements on success. SwiftShader exercises compatibility. Use --gpu on a
machine with hardware acceleration for performance testing.

Debug options include ?perf=1 and ?args=--quality=Low,--hour=18.
