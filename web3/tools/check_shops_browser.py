#!/usr/bin/env python3
"""Browser check of the shops layer (real page, swiftshader): story gating (?gate=1: on foot until a ride is owned or rented), the Cafe trail stand menu (keys, refusal, purchase, the ride
unlocks), a BCycle rental (F, bike, clock, expiry), a museum visit (+25 once per game day), a permanent food truck menu + purchase, Cafe deliveries (three stops, +150 each),
storefront signs on Main St (drawn, real names), no page errors.   usage: check_shops_browser.py <build dir> [shots dir]"""
import sys, os, threading, http.server, socketserver, json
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
    print(('PASS ' if cond else 'FAIL ') + name + ('  ' + str(info)[:220] if info != '' else ''))
with sync_playwright() as p:
    b = p.chromium.launch(args=ARGS, **LAUNCH); pg = b.new_context(viewport={'width': 1280, 'height': 720}).new_page()
    errs = []; pg.on('response', lambda r: errs.append('http %d %s' % (r.status, r.url[-80:])) if r.status >= 400 else None); pg.on('pageerror', lambda e: errs.append(str(e)[:300])); pg.on('console', lambda m: errs.append('console: ' + m.text[:200]) if m.type == 'error' and 'shader' not in m.text.lower() else None)
    def shot(name):
        if OUT: pg.screenshot(path=os.path.join(OUT, name + '.png'))
    pg.add_init_script('try { localStorage.clear(); } catch (e) {}')   # every load starts from a clean save
    def load(q):
        pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&notitle=1&pr=0.7&shadows=0&radius=420&' + q)
        pg.wait_for_function('window.__srs && window.__srs.ready && window.__srs.story && window.__srs.story.ready && window.__srs.story.shops', timeout=240000)
        pg.evaluate("localStorage.clear()"); pg.wait_for_timeout(1500)
    def tp(x, z, yaw=None):
        pg.evaluate(f'(()=>{{const s=__srs; s.interact.teleport({x},{z}); s.fcam.snap(); {"" if yaw is None else f"s.setCam({yaw},0.16);"} }})()'); pg.wait_for_timeout(900)
    def look(x, z, dist, ang, pitch=0.16):
        pg.evaluate(f'(()=>{{const s=__srs,px={x}+Math.cos({ang})*{dist},pz={z}+Math.sin({ang})*{dist};s.interact.teleport(px,pz);s.setCam(Math.atan2({x}-px,-({z}-pz)),{pitch});}})()'); pg.wait_for_timeout(2500)
    def until(expr, ms=30000):
        try: pg.wait_for_function(expr, timeout=ms); return True
        except Exception: return False
    SH = lambda: pg.evaluate('__srs.story.shops.status()')
    def key(c): pg.keyboard.press(c)

    load('at=-1768,-2200,0&mode=walk&hour=11&gate=1')
    ok('shops layer loaded', pg.evaluate('!!__srs.story.shops && __srs.story.shops.data.bcycle.length') == 14)
    ok('gate armed: on foot only', SH()['allowed'] == ['walk'], SH()['allowed'])
    ok('bike is refused with a hint', pg.evaluate("(()=>{const p=__srs.player; const r=p.selectVehicle('bike'); return [r, p.mode]})()") == [False, 'walk'])
    # ---- the Cafe trail stand
    look(-1768, -2242, 9, 0.6, 0.2); shot('01_cafe_stand')
    tp(-1766.5, -2242); ok('prompt at the stand', until("/Shop at the Swamp Rabbit Cafe/.test(__srs.story.prompt)", 8000), pg.evaluate('__srs.story.prompt'))
    pg.evaluate("__srs.interact.press('KeyF')"); ok('F opens the shop card', until("__srs.story.shops.menu.isOpen && __srs.ui.paused", 6000))
    ok('card lists 4 rides + deliveries', pg.evaluate("document.querySelectorAll('#sh-menu .mn-item').length") == 5)
    shot('02_cafe_menu')
    key('Digit1'); pg.wait_for_timeout(300); ok('the bike is refused while short (20 RB)', pg.evaluate("__srs.story.save.data.progress.owned.length") == 0)
    pg.evaluate("__srs.story.save.addBucks(3000)"); key('Digit1'); pg.wait_for_timeout(300)
    ok('bike bought, owned, allowed', pg.evaluate("__srs.story.save.data.progress.owned.includes('bike') && __srs.player.allowed.has('bike') && __srs.story.save.bucks()") == 2520)
    key('Digit2'); pg.wait_for_timeout(300); ok('e-bike bought after the bike', pg.evaluate("__srs.story.save.data.progress.owned.includes('ebike')"))
    key('Escape'); ok('Esc closes the card', until("!__srs.story.shops.menu.isOpen", 4000))
    ok('the bought bike can be picked', pg.evaluate("__srs.player.selectVehicle('bike')") is True and pg.evaluate("__srs.player.mode") == 'bike')
    ok('an unowned ride is still locked', pg.evaluate("__srs.player.selectVehicle('skates')") is False)
    # ---- Cafe deliveries
    tp(-1766.5, -2242); pg.wait_for_timeout(1500); print('  cafe: prompt', pg.evaluate('__srs.story.prompt'), 'mode', pg.evaluate('__srs.player.mode'), 'pos', pg.evaluate('[__srs.player.pos.x,__srs.player.pos.z]'))
    for _try in range(5):   # a passing resident can take the F first (npc > shops): close whatever opened and press again
        pg.evaluate("__srs.interact.press('KeyF')")
        if until("__srs.story.shops.menu.isOpen", 4000): break
        pg.evaluate("__srs.ui.overlay && __srs.ui.overlay.close && __srs.ui.overlay.close()"); pg.wait_for_timeout(800)
    print('  menu open', pg.evaluate("__srs.story.shops.menu.isOpen"), pg.evaluate("document.querySelectorAll('#sh-menu .mn-item').length")); key('Digit5'); pg.wait_for_timeout(500)
    d = pg.evaluate("__srs.story.shops.delivery.line()"); ok('deliveries started', d is not None and d['t'] == 'Cafe delivery', d)
    ok('the goal shows on the beacon list', pg.evaluate("__srs.story.goals().some(g=>g.delivery)"))
    b0 = pg.evaluate("__srs.story.save.bucks()")
    for i in range(3):
        pg.evaluate("(()=>{const t=__srs.story.shops.delivery.target();__srs.interact.teleport(t.x,t.z);})()"); pg.wait_for_timeout(1500)
    ok('three deliveries paid 450 (plus any park found on the way)', pg.evaluate("__srs.story.save.bucks()") - b0 >= 450 and pg.evaluate("__srs.story.shops.delivery.line()") is None, pg.evaluate("__srs.story.save.bucks()") - b0)
    # ---- BCycle
    load('at=79,-322,0&mode=walk&hour=11&gate=1')
    st = pg.evaluate("__srs.story.shops.bcycle.list.find(b=>b.name=='City Hall')")
    look(st['x'], st['z'], 7, st['yaw'], 0.18); shot('03_bcycle_station')
    ok('station built (docks + bikes)', pg.evaluate("__srs.story.shops.bcycle.nd") >= 1 and pg.evaluate("__srs.story.shops.bcycle.nb") >= 6)
    tp(st['x'] + 2, st['z']); ok('prompt: Rent a BCycle', until("/Rent a BCycle/.test(__srs.story.prompt)", 8000), pg.evaluate('__srs.story.prompt'))
    pg.evaluate("__srs.interact.press('KeyF')"); pg.wait_for_timeout(800)
    r = SH(); ok('rented: bike mode, 5 minute clock', r['rented'] and pg.evaluate('__srs.player.mode') == 'bike' and 295 < r['left'] <= 300, r)
    shot('04_bcycle_rented'); ok('tracker shows the rental', 'bcycle rental' in pg.evaluate("document.body.innerText").lower())
    pg.evaluate("(()=>{const s=__srs.story.shops; s.until = s.time + 0.5;})()"); ok('time up: back on foot', until("!__srs.story.shops.rented && __srs.player.mode==='walk'", 6000), SH())
    # ---- museum visit
    v = pg.evaluate("__srs.story.shops.data.visits.find(x=>x.id=='upcountry_history_museum')")
    look(v['x'], v['z'], 12, 0.8, 0.14); pg.evaluate("(()=>{__srs.story.shops.gating.armed=false})()")
    tp(v['x'] + 2, v['z']); ok('prompt: Visit the museum (+25)', until("/Visit Upcountry History Museum/.test(__srs.story.prompt)", 8000), pg.evaluate('__srs.story.prompt'))
    b0 = pg.evaluate("__srs.story.save.bucks()"); pg.evaluate("__srs.interact.press('KeyF')"); pg.wait_for_timeout(700)
    ok('visit paid +25', pg.evaluate("__srs.story.save.bucks()") - b0 == 25); shot('05_museum_visit')
    pg.evaluate("__srs.interact.press('KeyF')"); pg.wait_for_timeout(500); ok('second visit the same day pays nothing', pg.evaluate("__srs.story.save.bucks()") - b0 == 25)
    # ---- food truck
    load('at=-1063,-705,0&mode=walk&hour=11')
    ok('the Unity Park truck is placed', until("__srs.story.shops.vendors.trucks.some(t=>t.placed)", 30000), pg.evaluate("__srs.story.shops.vendors.trucks.map(t=>t.placed)"))
    t = pg.evaluate("__srs.story.shops.vendors.trucks.find(t=>t.placed)"); look(t['x2'], t['z2'], 9, 0.9, 0.14); shot('06_food_truck')
    tp(t['cx'], t['cz']); ok('prompt: Buy from the truck', until("/^Buy from /.test(__srs.story.prompt)", 8000), pg.evaluate('__srs.story.prompt'))
    pg.evaluate("__srs.interact.press('KeyF')"); ok('the truck menu opens', until("__srs.story.eat.isOpen", 4000)); shot('07_truck_menu')
    b0 = pg.evaluate("__srs.story.save.bucks()"); key('Digit1'); pg.wait_for_timeout(500); ok('bought a truck item (bucks fall, buff on)', pg.evaluate("__srs.story.save.bucks()") < b0 and pg.evaluate("!!__srs.story.eat.buff"))
    # ---- signs on Main St at dusk and by day
    load('at=126,-400,1.31&mode=walk&hour=11')
    ok('signs drawn on Main St', until("__srs.story.shops.signs.drawn >= 8", 20000), pg.evaluate("__srs.story.shops.signs.drawn"))
    look(142.83, -405.73, 12, 3.3, 0.14); shot('08_signs_main_st')
    ok('one draw call for all signs', pg.evaluate("__srs.story.shops.signs.stat.painted") >= 8)
    pg.evaluate("__srs.env.hour = 20.5"); pg.wait_for_timeout(2500); shot('09_signs_dusk')
    # ---- Saturday Market stalls (the events module owns the calendar)
    load('event=saturday_market&at=140,-500,0&mode=walk&hour=9')
    ok('the market is on', until("__srs.events.isActive('saturday_market')", 60000))
    ok('tents placed', until("(()=>{const p=__srs.events.placed.get('saturday_market');return p && p.items.filter(i=>i.kind==='tent_market').length>=6})()", 60000))
    it = pg.evaluate("(()=>{const p=__srs.events.placed.get('saturday_market');const t=p.items.find(i=>i.kind==='tent_market');const c=__srs.story.shops.vendors.constructor;return {x:t.x,z:t.z,yaw:t.yaw}})()")
    import math
    cx, cz = it['x'] + math.sin(it['yaw']) * 2.0, it['z'] + math.cos(it['yaw']) * 2.0
    tp(cx, cz); ok('prompt: Buy from a market stall', until("/^Buy from /.test(__srs.story.prompt)", 10000), pg.evaluate('__srs.story.prompt'))
    look(it['x'], it['z'], 8, math.atan2(it['z'] - cz, it['x'] - cx) + 0.4, 0.16); shot('10_market_stall'); tp(cx, cz)
    pg.evaluate("__srs.interact.press('KeyF')"); ok('the stall menu opens (peaches, boiled peanuts, sweet tea)', until("__srs.story.eat.isOpen && document.querySelectorAll('#st-menu .mn-item').length===3", 4000)); shot('11_market_menu')
    key('Digit1'); pg.wait_for_timeout(400); ok('bought peaches: buff on', pg.evaluate("__srs.story.eat.buff && __srs.story.eat.buff.item") == 'Peaches')
    ok('no page errors', not errs, errs[:8])
    b.close()
print('\nFAILED' if fails else '\nall passed'); sys.exit(1 if fails else 0)
