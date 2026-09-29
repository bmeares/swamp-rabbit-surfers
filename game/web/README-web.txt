Swamp Rabbit Surfers, web build (Godot 4.7.2, Compatibility / WebGL2, threads)
==============================================================================

What is here
  index.html            page (loads the engine, shows a download progress text)
  index.js              engine loader
  index.wasm            engine (Godot web template, threads, no GDExtension)
  index.pck             the game: inner-city tier only (Falls Park, Downtown, RiverPlace, West End, Unity Park,
                        SRT to Unity Park, Cleveland Park + zoo), textures capped 512/256, no music
  index.*.js/png        audio worklets, icons, PWA service worker
  index.*.br / .gz      pre-compressed copies (only serve.py and servers configured for it use them)
  serve.py              local static server with the required headers
  _headers              the same headers for Netlify / Cloudflare Pages

Run it here
  python3 serve.py 8060          then open http://127.0.0.1:8060/  (Chrome, Edge or Firefox on a desktop or laptop)
  Extra options in the URL:  ?perf=1  (per-second perf telemetry to the console log),  ?args=--hour=18,--quality=Low

Host it anywhere static
  The game needs SharedArrayBuffer (worker threads), so the page must be "cross-origin isolated":
    Cross-Origin-Opener-Policy:   same-origin
    Cross-Origin-Embedder-Policy: require-corp
  sent with index.html AND the .js / .wasm / .pck files, and it must be served over HTTPS (localhost is fine).
  1. Netlify / Cloudflare Pages: drop this folder in; _headers is picked up as is. They also compress on the fly.
     Cloudflare Pages refuses files over 25 MB (the pck is far bigger): use Netlify, or R2 + a Worker, or your own box.
  2. nginx:   add_header Cross-Origin-Opener-Policy same-origin always;
              add_header Cross-Origin-Embedder-Policy require-corp always;
              types { application/wasm wasm; }   gzip_static on;  (or brotli_static on; with the module)
  3. Apache:  Header set Cross-Origin-Opener-Policy "same-origin"
              Header set Cross-Origin-Embedder-Policy "require-corp"
              AddType application/wasm .wasm
  4. GitHub Pages / any host that cannot set headers: the export includes a service worker that adds the two headers
     from the second page load on (the page reloads itself once). It needs HTTPS. GitHub rejects files over 100 MB, and the
     pck is over that.
  5. Compression: send brotli or gzip (Content-Encoding) for .wasm and .pck. Raw ~190 MB, brotli ~100 MB.
     Precompressed files are here: nginx gzip_static / brotli_static, or Netlify / Cloudflare do it themselves.
  6. Cache: index.pck changes only on a new build; a long Cache-Control on it saves repeat visitors the download.

Not supported in the browser build
  Co-op multiplayer (ENet is not available on the web), music, the far north (Paris Mountain, Travelers Rest, airport),
  phones (S3TC textures only; a laptop or desktop GPU is assumed).
