Swamp Rabbit Surfers b4 — threaded Godot web build
================================================
Play: https://bmeares.com/greenville/
Godot 4.7.2, Compatibility / WebGL2, threads enabled, no GDExtension.
HTTPS and COOP/COEP headers enable SharedArrayBuffer and audio worklets.
Click New Game / Story to permit browser audio playback.

Build and deploy from the repository root
  bash game/web/export_web.sh --simplify
  Reuse imported assets: bash game/web/export_web.sh --skip-stage
  Publish a complete export: bash tools/deploy_godot_web.sh

nginx
  /etc/nginx/conf.d/bmeares.conf includes /etc/nginx/greenville.locations.conf
  for its HTTPS server; the snippet source is game/web/nginx-greenville.conf.
  Static releases: /var/www/greenville/releases/<release>/
  Active release: /var/www/greenville/current (atomic symlink)
  /greenville redirects to /greenville/ so engine URLs resolve correctly.
  Precompressed gzip downloads, ETags, revalidation and COOP/COEP are enabled.
  Only exported index.* files are deployed; _stage stays outside the web root.

Local development
  python3 build/b4-web-godot/serve.py 8060
  Open http://127.0.0.1:8060/ (localhost is a secure-context exception).
  Threaded builds cannot run over ordinary HTTP LAN IP origins.
  The prior single-thread HTTP export is archived in build/b4-web-godot-http;
  it runs silently because Godot 4.7 audio worklets require secure contexts.

Game tier
  Falls Park, Downtown, RiverPlace, West End, Unity Park, SRT to Unity Park,
  Cleveland Park and zoo; textures capped at 512/256; no music or northern extension.
  ENet co-op is unavailable in browsers. S3TC texture support is required.

Options
  ?perf=1 (console telemetry), ?args=--hour=18,--quality=Low
