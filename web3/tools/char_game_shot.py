#!/usr/bin/env python3
# char_game_shot.py <build dir> <out.png> "<query>" [wait_s]  -- real page, swiftshader (layout check; the rog GPU runs use tools/char_cdp.mjs)
import sys, threading, http.server, socketserver, functools
from playwright.sync_api import sync_playwright
d, out, qs = sys.argv[1:4]; wait = float(sys.argv[4]) if len(sys.argv) > 4 else 8
class Q(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = socketserver.ThreadingTCPServer(('127.0.0.1', 0), functools.partial(Q, directory=d)); port = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
with sync_playwright() as p:
    b = p.chromium.launch(args=['--use-angle=swiftshader', '--use-gl=angle', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    pg = b.new_page(viewport={'width': 1400, 'height': 800}); errs = []
    pg.on('pageerror', lambda e: errs.append(str(e)[:300]))
    pg.goto(f'http://127.0.0.1:{port}/index.html?shot=1&{qs}')
    pg.wait_for_function('window.__srs && window.__srs.ready', timeout=240000); pg.wait_for_timeout(int(wait * 1000))
    pg.screenshot(path=out); print('errors', errs[:5]); b.close()
