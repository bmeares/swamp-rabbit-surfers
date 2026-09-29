#!/usr/bin/env python3
"""Browser check of the phase 3c UI (real page, swiftshader): full map (search, typing never hits hotkeys, fast travel to a safe spot, edge notice), photo mode
(free camera, filters, postcard PNG + journal thumbnail), wardrobe (look applied to the rider + saved), the Sunrise preset, toast above the hint. Screenshots of the
map with search, photo mode and the wardrobe on desktop and on a phone (portrait + landscape). usage: check_ui3c.py <build dir> [shots dir]"""
import sys, os, json, threading, http.server, socketserver
from playwright.sync_api import sync_playwright
BUILD = sys.argv[1]; OUT = sys.argv[2] if len(sys.argv) > 2 else None
if OUT: os.makedirs(OUT, exist_ok=True)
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
    print(('PASS ' if cond else 'FAIL ') + name + ('  ' + str(info) if info != '' else ''), flush=True)
def shot(pg, name):
    if OUT: pg.screenshot(path=os.path.join(OUT, name + '.png'))
POS = "(()=>{const p=__srs.player.pos;return [p.x,p.z]})()"
with sync_playwright() as p:
    b = p.chromium.launch(args=ARGS, **LAUNCH)
    def boot(w, h, touch=False, q='', at='0,92,0'):
        ctx = b.new_context(viewport={'width': w, 'height': h}, has_touch=touch, is_mobile=touch, device_scale_factor=2 if touch else 1, accept_downloads=True)
        pg = ctx.new_page(); pg.set_default_timeout(150000); errs = []; pg.on('pageerror', lambda e: errs.append(str(e)[:300]))
        pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&hour=11&nocrowd=1&notraffic=1&at={at}&mode=walk&pr=0.7' + ('&touch=1' if touch else '') + q)
        pg.wait_for_function('window.__srs && window.__srs.ready', timeout=240000); pg.wait_for_timeout(2000)
        return ctx, pg, errs
    # ------------------------------------------------------------------ desktop
    ctx, pg, errs = boot(1440, 810)
    pg.keyboard.press('KeyM'); pg.wait_for_timeout(1500)
    ok('M opens the map', pg.evaluate('__ui.mapOpen'))
    ok('map canvas painted', pg.evaluate("(()=>{const c=document.querySelector('.mp-c');const g=c.getContext('2d');const d=g.getImageData(c.width/2,c.height/2,1,1).data;return d[3]>0})()"))
    before = pg.evaluate(POS)
    pg.click('.mp-q'); pg.keyboard.type('mwasd '); pg.wait_for_timeout(300)
    ok('typing "mwasd" in search: map stays open, rider does not move', pg.evaluate('__ui.mapOpen') and pg.evaluate(POS) == before and pg.input_value('.mp-q') == 'mwasd ')
    pg.fill('.mp-q', 'falls park'); pg.wait_for_selector('.mp-row'); rows = pg.eval_on_selector_all('.mp-row .nm', 'e=>e.map(x=>x.textContent)')
    ok('search "falls park" finds it', any('Falls Park' in r for r in rows), rows[:4])
    pg.fill('.mp-q', '100 main'); pg.wait_for_timeout(600); rows = pg.eval_on_selector_all('.mp-row .nm', 'e=>e.map(x=>x.textContent)')
    ok('address search "100 main"', len(rows) > 0 and any(r.lower().startswith('100 ') for r in rows), rows[:4])
    pg.fill('.mp-q', 'main st'); pg.wait_for_timeout(700); shot(pg, 'desktop_map_search')
    pg.fill('.mp-q', 'peace center'); pg.wait_for_timeout(600); pg.keyboard.press('Enter'); pg.wait_for_timeout(900)
    ok('Enter picks the first result and shows the pin card', pg.evaluate("!document.querySelector('.mp-pin').classList.contains('hidden')"), pg.inner_text('.mp-pn'))
    shot(pg, 'desktop_map_pin')
    pg.click('.mp-go'); pg.wait_for_function("!__ui.mapOpen", timeout=8000); pg.wait_for_function('__srs.ready', timeout=120000); pg.wait_for_timeout(1800)
    pos = pg.evaluate(POS); pc = pg.evaluate("(()=>{const l=__srs.world.hf?0:0;const m=__ui.ctx.meta.landmarks.find(o=>o.id==='peace_center');return [m.x,m.z]})()")
    d = ((pos[0] - pc[0]) ** 2 + (pos[1] - pc[1]) ** 2) ** .5
    ok('fast travel lands near the Peace Center', d < 130, round(d))
    ok('landing is outside every building and off the water', pg.evaluate("(()=>{const p=__srs.player.pos;const o=[0,0];__srs.world.collide(p.x,p.z,0.4,p.y+1,o);return Math.hypot(o[0]-p.x,o[1]-p.z)<0.6})()"))
    # edge notice
    pg.evaluate("__srs.player.place(__ui.ctx.meta.bbox[2]-1,-300,Math.PI/2)"); pg.wait_for_timeout(3500)
    ok('boundary notice at the map edge', pg.evaluate("parseFloat(getComputedStyle(document.getElementById('boundary')).opacity)>0.5"))
    shot(pg, 'desktop_boundary')
    pg.evaluate("(()=>{const x=__ui.ctx.meta.bbox[2]+10;__srs.player.pos.x=x;__srs.player.sim.x=x})()"); pg.wait_for_timeout(500)
    ok('rider is turned back inside the map', pg.evaluate("__srs.player.pos.x<__ui.ctx.meta.bbox[2]"), pg.evaluate("__srs.player.pos.x"))
    pg.evaluate("__ui.ctx.teleport(0,92)"); pg.wait_for_function('__srs.ready', timeout=120000); pg.wait_for_timeout(1200)
    # toast above the hint
    pg.evaluate("window.dispatchEvent(new CustomEvent('srs:hint',{detail:{text:'a hint',secs:9}}));window.dispatchEvent(new CustomEvent('srs:toast',{detail:{text:'A toast'}}))"); pg.wait_for_timeout(500)
    ok('hint steps aside while a toast shows', pg.evaluate("parseFloat(getComputedStyle(document.getElementById('hint')).opacity)<0.1"))
    tb = pg.evaluate("(()=>{const r=document.getElementById('toast').getBoundingClientRect();return [r.bottom,r.top]})()"); ok('toast is clear of the bottom edge strip', tb[0] < 810 - 50, tb)
    # photo mode
    pg.evaluate("__srs.player.setMode('walk')")
    pg.keyboard.press('KeyP'); pg.wait_for_timeout(800)
    ok('P opens photo mode', pg.evaluate('__ui.overlay&&__srs.interact.photo.active&&document.body.classList.contains("photo")'))
    ok('HUD is hidden in photo mode', pg.evaluate("getComputedStyle(document.getElementById('hudroot')).display==='none'"))
    y0 = pg.evaluate('__srs.camera.position.toArray()'); pg.keyboard.down('KeyD'); pg.wait_for_timeout(700); pg.keyboard.up('KeyD'); y1 = pg.evaluate('__srs.camera.position.toArray()')
    ok('D orbits the rider', abs(y0[0] - y1[0]) + abs(y0[2] - y1[2]) > 0.3, [y0, y1])
    pg.keyboard.press('KeyV'); pg.wait_for_timeout(300); ok('V cycles the filter', pg.evaluate('__srs.interact.photo.grade')==1 and pg.evaluate("document.getElementById('c').style.filter").startswith('saturate'))
    pg.keyboard.press('KeyH'); pg.keyboard.press('KeyB'); pg.wait_for_timeout(300)
    pg.keyboard.press('KeyF'); pg.wait_for_timeout(300); f0 = pg.evaluate('__srs.camera.position.toArray()'); pg.keyboard.down('KeyW'); pg.wait_for_timeout(600); pg.keyboard.up('KeyW'); f1 = pg.evaluate('__srs.camera.position.toArray()')
    ok('free camera flies', abs(f0[0] - f1[0]) + abs(f0[1] - f1[1]) + abs(f0[2] - f1[2]) > 0.5)
    pg.keyboard.press('KeyF'); pg.wait_for_timeout(200); shot(pg, 'desktop_photo')
    with pg.expect_download(timeout=20000) as dl: pg.keyboard.press('Enter')
    path = dl.value.path(); sz = os.path.getsize(path) if path else 0
    ok('Enter downloads a postcard PNG', dl.value.suggested_filename.endswith('.png') and sz > 20000, (dl.value.suggested_filename, sz))
    if OUT: dl.value.save_as(os.path.join(OUT, 'postcard_desktop.png'))
    pg.wait_for_timeout(500); n = pg.evaluate("__save.mod('postcards').list.length"); ok('postcard thumbnail + metadata stored for the journal', n == 1 and pg.evaluate("__save.mod('postcards').list[0].thumb.startsWith('data:image')"), n)
    pg.keyboard.press('KeyP'); pg.wait_for_timeout(500); ok('P leaves photo mode', pg.evaluate('!__ui.overlay&&!document.body.classList.contains("photo")&&document.getElementById("c").style.filter===""'))
    # pause > sunrise
    pg.evaluate("__srs.env.setSeason('fall')"); pg.keyboard.press('Escape'); pg.wait_for_timeout(700)
    pg.evaluate("[...document.querySelectorAll('#pause .tabs .btn')].find(b=>b.textContent==='World').click()"); pg.wait_for_timeout(200)
    pg.evaluate("[...document.querySelectorAll('#pause .seg .btn')].find(b=>b.textContent==='Sunrise').click()"); pg.wait_for_timeout(300)
    hr = pg.evaluate('__ui.ctx.getHour()'); ok('Sunrise preset is at the real fall sunrise (>= 7.4 h)', 7.4 <= hr <= 8.6, hr)
    pg.evaluate("[...document.querySelectorAll('#pause .tabs .btn')].find(b=>b.textContent==='Game').click()"); pg.wait_for_timeout(200)
    pg.evaluate("[...document.querySelectorAll('#pause .btn')].find(b=>b.textContent==='Wardrobe').click()"); pg.wait_for_timeout(900)
    ok('Wardrobe opens from the pause menu', pg.evaluate('!!__ui.overlay&&document.body.classList.contains("wardrobe")'))
    pg.click('.wr-row:nth-child(1) .seg .btn:nth-child(2)'); pg.wait_for_timeout(300)
    pg.evaluate("document.querySelectorAll('.wr-row')[2].querySelector('.wr-step button:last-child').click()"); pg.wait_for_timeout(200)   # hair: next
    pg.evaluate("document.querySelectorAll('.wr-row')[5].querySelector('.wr-step button:last-child').click()"); pg.wait_for_timeout(200)   # outfit: next (cycling)
    pg.evaluate("document.querySelectorAll('.wr-row')[1].querySelectorAll('.wr-dot')[1].click()"); pg.wait_for_timeout(600)
    lk = pg.evaluate('__ui.wardrobe.draft'); ok('wardrobe edits the draft', lk['build'] == 'female' and lk['hair'] == 'curls' and lk['outfit'] == 'cycling' and lk['skin_tone'] == 1, lk)
    ok('the rider wears it (rig has the look)', pg.evaluate("(()=>{const r=__srs.player.rigs.walk.rider;return !!r.userData._look&&r.userData._look.includes('female')&&r.userData._extras.length>4})()"))
    ok('turntable camera sees the rider\'s face (the face looks toward the camera)', pg.evaluate("(()=>{const r=__srs.player.rigs.walk.rider,hd=r.userData.head,V=__srs.camera.position.constructor,a=new V(),f=new V(0,0,-1).transformDirection(hd.matrixWorld);hd.getWorldPosition(a);return __srs.camera.position.clone().sub(a).dot(f)>0})()"))
    shot(pg, 'desktop_wardrobe')
    pg.click('.wr-done'); pg.wait_for_timeout(600)
    ok('Done saves the appearance', pg.evaluate("__save.data.appearance.build")=='female' and pg.evaluate("JSON.parse(localStorage.getItem('srs.look.v1')).outfit")=='cycling')
    ok('no page errors (desktop)', not errs, errs)
    # reload (same browser storage): the look persists
    pg.reload(); pg.wait_for_function('window.__srs && window.__srs.ready', timeout=240000); pg.wait_for_timeout(2500)
    ok('look persists across reload', pg.evaluate("(()=>{const r=__srs.player.rigs.walk.rider;pg=0;return r.userData._look&&JSON.parse(r.userData._look.replace(/H$/,'')).build==='female'})()"))
    ctx.close()
    # ------------------------------------------------------------------ phones
    for tag, (w, h) in (('portrait', (390, 844)), ('landscape', (844, 390))):
        ctx, pg, errs = boot(w, h, touch=True)
        pg.tap('#tb-map'); pg.wait_for_timeout(1500); ok(f'{tag}: map chip opens the map', pg.evaluate('__ui.mapOpen'))
        pg.tap('.mp-q'); pg.keyboard.type('unity'); pg.wait_for_timeout(900); shot(pg, f'{tag}_map_search')
        ok(f'{tag}: results list is visible', pg.evaluate("(()=>{const r=document.querySelector('.mp-res').getBoundingClientRect();return r.height>40&&r.bottom<=innerHeight})()"))
        pg.tap('.mp-row'); pg.wait_for_timeout(900); shot(pg, f'{tag}_map_pin')
        ok(f'{tag}: pin card fits the screen', pg.evaluate("(()=>{const r=document.querySelector('.mp-pin').getBoundingClientRect();return r.left>=0&&r.right<=innerWidth&&r.bottom<=innerHeight&&r.top>=0})()"))
        pg.tap('.mp-x'); pg.wait_for_timeout(500)
        pg.evaluate("__ui.photo.enter()"); pg.wait_for_timeout(900); shot(pg, f'{tag}_photo')
        pg.tap('.ph-tools'); pg.wait_for_timeout(400); shot(pg, f'{tag}_photo_tools')
        ok(f'{tag}: photo tool panel on screen', pg.evaluate("(()=>{const r=document.querySelector('.ph-panel').getBoundingClientRect();return r.left>=0&&r.right<=innerWidth+1&&r.bottom<=innerHeight+1&&r.top>=0})()"))
        pg.tap('.ph-done'); pg.wait_for_timeout(500)
        pg.evaluate("__ui.wardrobe.open('pause')"); pg.wait_for_timeout(1000); shot(pg, f'{tag}_wardrobe')
        ok(f'{tag}: wardrobe panel on screen', pg.evaluate("(()=>{const r=document.querySelector('.wr-panel').getBoundingClientRect();return r.left>=0&&r.right<=innerWidth+1&&r.bottom<=innerHeight+1&&r.top>=0})()"))
        pg.tap('.wr-done'); pg.wait_for_timeout(400)
        ok(f'no page errors ({tag})', not errs, errs); ctx.close()
    b.close()
print('FAILS', fails); sys.exit(1 if fails else 0)
