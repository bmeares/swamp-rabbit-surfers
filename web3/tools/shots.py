#!/usr/bin/env python3
"""Headless Chromium screenshots / bench. usage: shots.py shots|bench [secs]"""
import sys, os, json, time, threading, http.server, socketserver, functools
from playwright.sync_api import sync_playwright
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
BUILD = os.path.join(ROOT, 'build', 'b3-web-three')
PORT = 4190
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def __init__(self, *a, **k): super().__init__(*a, directory=BUILD, **k)
socketserver.TCPServer.allow_reuse_address = True
srv = socketserver.ThreadingTCPServer(('127.0.0.1', PORT), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
ARGS = ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']
SHOTS = [  # name, query
 ('01_start_liberty_bridge', 'hour=11'),
 ('02_falls_park_walk', 'at=20,60,200&mode=walk&hour=11&pitch=15'),
 ('03_main_st', 'at=140,-495,180&hour=12'),
 ('04_srt_bike', 'at=-300,-337,250&hour=15'),
 ('05_unity_park', 'at=-1088,-736,300&hour=16'),
 ('06_jetpack_over_downtown', 'at=-150,-560,60&mode=jetpack&hour=17.5&pitch=22'),
 ('07_night_main_st', 'at=140,-495,180&hour=21'),
 ('08_cleveland_park', 'at=-40,-1150,0&hour=10'),
 ('09_touch_ui_mobile', 'at=140,-495,180&hour=14&touch=1'),
]
VW, VH, TAG, EXTRA = (int(sys.argv[3]) if len(sys.argv) > 3 else 1280), (int(sys.argv[4]) if len(sys.argv) > 4 else 720), (sys.argv[5] if len(sys.argv) > 5 else 'swiftshader'), (sys.argv[6] if len(sys.argv) > 6 else '')
def run(mode, secs):
    with sync_playwright() as p:
        b = p.chromium.launch(args=ARGS)
        ctx = b.new_context(viewport={'width': VW, 'height': VH})
        pg = ctx.new_page()
        logs = []
        pg.on('console', lambda m: logs.append(m.type + ': ' + m.text[:300]))
        pg.on('pageerror', lambda e: logs.append('PAGEERROR ' + str(e)[:400]))
        if mode == 'shots':
            os.makedirs(os.path.join(BUILD, 'shots'), exist_ok=True)
            for name, qs in SHOTS:
                if os.environ.get('ONLY') and os.environ['ONLY'] not in name: continue
                t0 = time.time()
                pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&{qs}')
                try:
                    pg.wait_for_function('window.__srs && window.__srs.ready', timeout=120000)
                except Exception as e:
                    print('timeout', name)
                pg.wait_for_timeout(4000)
                pg.screenshot(path=os.path.join(BUILD, 'shots', name + '.png'))
                print(name, 'ok', round(time.time() - t0, 1), 's', flush=True)
        else:
            t0 = time.time()
            pg.goto(f'http://127.0.0.1:{PORT}/index.html?bench=1&secs={secs}&{EXTRA}')
            pg.wait_for_function('window.__benchResult', timeout=int((secs + 200) * 1000 * 3))
            r = pg.evaluate('window.__benchResult'); r['load_ms_total'] = pg.evaluate('window.__loadMs')
            print(json.dumps(r, indent=1))
            out = os.path.join(BUILD, f'bench_{TAG}.json')
            json.dump(r, open(out, 'w'), indent=1)
            pg.screenshot(path=os.path.join(BUILD, 'shots', 'bench_end.png')) if os.path.isdir(os.path.join(BUILD, 'shots')) else None
        print('\n'.join(logs[:40]))
        b.close()
run(sys.argv[1] if len(sys.argv) > 1 else 'shots', float(sys.argv[2]) if len(sys.argv) > 2 else 20)
