#!/usr/bin/env python3
"""Browser check of city life (real page, swiftshader): people / dogs / wildlife come up without page errors, the census fills the categories by place and hour,
the bell (key B) makes a pedestrian ahead step aside, night is quieter than evening, named NPCs greet within 6 m, and a screenshot of a lineup of body shapes.
usage: check_life_browser.py <build dir> [shots dir]"""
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
    b = p.chromium.launch(args=ARGS, **LAUNCH); pg = b.new_context(viewport={'width': 1100, 'height': 620}).new_page()
    errs = []; pg.on('pageerror', lambda e: errs.append(str(e)[:300]))
    def load(q, minAgents=20):
        pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&notitle=1&' + q)
        pg.wait_for_function('window.__srs && window.__srs.ready && window.__lifeReady', timeout=180000)
        pg.evaluate('__srs.crowd.fillT = 9'); pg.wait_for_function('__srs.crowd.agents.length > %d && !__srs.crowd.fill' % minAgents, timeout=120000); pg.wait_for_timeout(1500)
    ST = "(()=>{const c=__srs.crowd,cats={};for(const a of c.agents)cats[a.cat]=(cats[a.cat]||0)+1;return {n:c.agents.length,cats,dogs:c.stats.dogs,tables:c.stats.tables,doors:c.stats.doors,npcs:c.stats.npcs,wild:c.wild.stats.visible}})()"
    load('at=140,-470,0&mode=walk&hour=18')
    s = pg.evaluate(ST); ok('Main St 18:00: a busy street', s['n'] > 80 and s['cats'].get('sidewalk', 0) > 30 and s['cats'].get('patio', 0) > 0, s)
    ok('storefront doors and patio tables exist', s['doors'] > 100 and s['tables'] > 5, (s['doors'], s['tables']))
    ok('no page errors', not errs, errs[:2])
    # bell: a pedestrian standing 5 m ahead of the rider steps aside and slows
    r = pg.evaluate("""(()=>{const c=__srs.crowd,P=__srs.player,h=P.heading,dx=Math.sin(h),dz=-Math.cos(h);
      for(const a of c.agents)c.kill(a); c.agents=[]; c.census=1e9;
      const a=c.agent('walker','sidewalk',P.pos.x+dx*5,P.pos.z+dz*5); a.mode='free'; a.wait=1e9; a.gx=a.x; a.gz=a.z; a.gInit=0;
      const before={aside:a.aside,x:a.x,z:a.z}; window.__bellAg=a; return before;})()""")
    pg.evaluate("__srs.player.bell()"); pg.wait_for_timeout(200)
    r2 = pg.evaluate("({aside:__bellAg.aside,bells:__srs.crowd.stats.bells,react:__srs.crowd.stats.bellReactions,dx:Math.hypot(__bellAg.x-(%f),__bellAg.z-(%f))})" % (r['x'], r['z']))
    ok('bell rings the crowd', r2['bells'] >= 1, r2)
    ok('pedestrian ahead steps aside (or waves)', r2['aside'] > 1 and r2['dx'] > 0.5, r2)
    # NPC greeting: put the rider beside Rosa Alvarado (07:00 at Liberty Bridge)
    load('at=0,100,0&mode=walk&hour=7'); pg.wait_for_function('__srs.crowd.npcs.size > 0', timeout=120000)
    n = pg.evaluate("[...__srs.crowd.npcs.values()].map(a=>({id:a.npc.id,x:a.x,z:a.z,name:a.npc.name}))")
    ok('named residents stand at their scheduled places', len(n) >= 1, [x['id'] for x in n])
    if n:
        pg.evaluate("window.__toasts=[];addEventListener('srs:toast',e=>__toasts.push(e.detail.text));(()=>{const a=[...__srs.crowd.npcs.values()][0];const P=__srs.player;P.sim.x=a.x+2;P.sim.z=a.z;P.syncPos();})()")
        pg.wait_for_timeout(1800)
        t = pg.evaluate('__toasts')
        ok('resident greets within 6 m (toast)', any(': ' in x for x in t), t)
    # night is quieter
    load('at=140,-470,0&mode=walk&hour=3', 0); night = pg.evaluate(ST)
    ok('03:00 is nearly empty', night['n'] < s['n'] * 0.3, (night['n'], s['n']))
    ok('no page errors overall', not errs, errs[:3])
    if OUT:
        os.makedirs(OUT, exist_ok=True)
        load('at=140,-470,0&mode=walk&hour=17.5&pitch=8'); pg.screenshot(path=os.path.join(OUT, 'life_main_st.png'))
        load('at=-60,120,300&mode=walk&hour=11&pitch=8'); pg.screenshot(path=os.path.join(OUT, 'life_falls_park.png'))
    b.close()
print('FAILED' if fails else 'ALL PASSED', fails)
sys.exit(1 if fails else 0)
