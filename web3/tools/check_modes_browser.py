#!/usr/bin/env python3
"""Browser check of the travel modes (real page, swiftshader): Tab tap cycles, Tab hold opens the picker, digits pick, plane locked without free play,
jetpack Space/W behaviour, plane spawn + takeoff run. usage: check_modes_browser.py <build dir> [shots dir]"""
import sys, os, threading, http.server, socketserver
from playwright.sync_api import sync_playwright
BUILD = sys.argv[1]; OUT = sys.argv[2] if len(sys.argv) > 2 else None
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def __init__(self, *a, **k): super().__init__(*a, directory=BUILD, **k)
socketserver.TCPServer.allow_reuse_address = True
srv = socketserver.ThreadingTCPServer(('127.0.0.1', 0), H); PORT = srv.server_address[1]
threading.Thread(target=srv.serve_forever, daemon=True).start()
_E = __import__('os').environ   # SRS_GPU=1 CHROME=/usr/bin/chromium: real-GPU run (rog); default is software GL
ARGS = ['--use-gl=angle', '--use-angle=gl-egl', '--ignore-gpu-blocklist', '--no-sandbox'] if _E.get('SRS_GPU') else ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']
LAUNCH = {'executable_path': _E['CHROME']} if _E.get('CHROME') else {}
fails = 0
def ok(name, cond, info=''):
    global fails
    if not cond: fails += 1
    print(('PASS ' if cond else 'FAIL ') + name + ('  ' + str(info) if info != '' else ''))
with sync_playwright() as p:
    b = p.chromium.launch(args=ARGS, **LAUNCH); pg = b.new_context(viewport={'width': 900, 'height': 520}).new_page()
    errs = []; pg.on('pageerror', lambda e: errs.append(str(e)[:300]))
    S = lambda: pg.evaluate("(()=>{const s=__srs.player.sim;return {m:s.mode,y:s.y,vy:s.vy,sp:s.speed,fuel:s.fuel,ground:s.onFloor,pitch:s.visPitch,thr:s.thr}})()")
    def load(q):
        pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&hour=11&nocrowd=1&at=-300,-337,0&' + q)
        pg.wait_for_function('window.__srs && window.__srs.ready', timeout=180000); pg.wait_for_timeout(1500)
    load('mode=walk')
    pg.keyboard.press('Tab'); pg.wait_for_function("__srs.player.sim.mode!=='walk'", timeout=8000); ok('Tab tap cycles walk -> bike', S()['m'] == 'bike', S()['m'])
    pg.keyboard.down('Tab'); pg.wait_for_function("document.getElementById('vp').classList.contains('on')", timeout=8000); ok('Tab hold opens the picker', pg.evaluate("document.getElementById('vp').classList.contains('on')"))
    if OUT: pg.screenshot(path=os.path.join(OUT, 'picker.png'))
    pg.keyboard.press('ArrowDown'); pg.wait_for_timeout(1000); pg.keyboard.up('Tab'); pg.wait_for_function("!document.getElementById('vp').classList.contains('on')", timeout=8000)
    ok('release selects the highlighted ride (ebike)', S()['m'] == 'ebike', S()['m'])
    ok('picker closes', not pg.evaluate("document.getElementById('vp').classList.contains('on')"))
    pg.keyboard.press('Digit7'); pg.wait_for_timeout(300); ok('plane locked without free play', S()['m'] != 'plane', S()['m'])
    pg.keyboard.press('Digit6'); pg.wait_for_timeout(500)
    pg.keyboard.down('Space'); pg.wait_for_function('__srs.player.sim.vy > 4', timeout=8000); s = S(); ok('jetpack: Space climbs', s['m'] == 'jetpack' and s['vy'] > 1 and not s['ground'], s)
    ok('jetpack: no forward lean while only climbing', abs(s['pitch']) < 0.05, s['pitch'])
    pg.keyboard.up('Space'); pg.wait_for_function('__srs.player.sim.vy < -1', timeout=8000); s = S(); ok('jetpack: releasing Space falls (gravity)', s['vy'] < -1, s['vy'])
    pg.keyboard.down('KeyW'); pg.wait_for_function('Math.abs(__srs.player.sim.vy) < 0.3 && __srs.player.sim.visPitch < -1', timeout=8000); s = S(); ok('jetpack: forward with no power holds level and leans', abs(s['vy']) < 0.5 and s['pitch'] < -1.0, s)
    pg.keyboard.up('KeyW')
    load('mode=walk&free=1')
    pg.keyboard.press('Digit7'); pg.wait_for_timeout(1500); s = S(); ok('free play: plane spawns on a clear run', s['m'] == 'plane', s)
    pg.keyboard.down('KeyW'); pg.wait_for_function('__srs.player.sim.thr > 0.3', timeout=20000); pg.keyboard.up('KeyW'); s = S(); ok('plane throttle builds airspeed', s['sp'] > 3 and s['thr'] > 0.3, s)
    if OUT: pg.screenshot(path=os.path.join(OUT, 'plane.png'))
    ok('no page errors', not errs, errs)
    b.close()
print('FAILS', fails); sys.exit(1 if fails else 0)
