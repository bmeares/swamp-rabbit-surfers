Swamp Rabbit Surfers — Godot browser edition
============================================
Play: https://swamprabbitsurfers.com/play/
Downloads: https://swamprabbitsurfers.com/

Build: bash game/web/export_web.sh
Publish: python3 tools/deploy_hsna.py --web-build build/current-web-godot

The default export keeps the full native world, gameplay, music and online room relay.
Textures are resized for WebGL. Terrain uses the shared heightmap with a streamed mesh
and collision fallback because the threaded browser engine cannot load native Terrain3D.
Native Vulkan effects and direct UDP/LAN multiplayer are unavailable in web browsers.
Online play uses secure WebSockets; persistent saves live in this browser's site storage.
Use a desktop browser with WebGL 2 and S3TC texture support. HTTPS and COOP/COEP headers
are required for threaded loading and audio. Click a game button to enable audio.

The download is large; native downloads remain preferable on memory-constrained devices.
Reload the page for browser updates; downloadable content patches are for native apps.

Local preview: python3 game/web/serve.py 8060 --dir build/current-web-godot
Debug options: ?perf=1 and ?args=--quality=Low,--hour=18
