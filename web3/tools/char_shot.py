#!/usr/bin/env python3
# char_shot.py <stage_dir> <out.png> <query>   e.g. char_shot.py /tmp/stage out.png "sheet=outfits&angle=q"   (local headless, swiftshader)
import sys, threading, http.server, socketserver, functools, os
from playwright.sync_api import sync_playwright
d, out, qs = sys.argv[1:4]
H = functools.partial(http.server.SimpleHTTPRequestHandler, directory=d)
class Q(H.func):
    def log_message(self, *a): pass
H = functools.partial(Q, directory=d)
srv = socketserver.TCPServer(('127.0.0.1', 0), H); port = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
with sync_playwright() as p:
    b = p.chromium.launch(args=['--use-angle=swiftshader', '--use-gl=angle', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    pg = b.new_page(viewport={'width': 1800, 'height': 1200})
    logs = []
    pg.on('console', lambda m: logs.append(m.text) if m.type in ('error', 'warning') else None)
    pg.on('pageerror', lambda e: logs.append('PAGEERR ' + str(e) + ' ' + str(getattr(e,'stack',''))))
    pg.goto(f'http://127.0.0.1:{port}/index.html?{qs}')
    try: pg.wait_for_function('window.__ready', timeout=60000)
    except Exception as e: print('timeout', e)
    pg.wait_for_timeout(500)
    pg.locator('#c').screenshot(path=out)
    for l in logs[:10]: print(l[:300])
    b.close()
