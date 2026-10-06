#!/usr/bin/env python3
"""Check mobile touch gardening, HUD visibility and browser fullscreen."""
import argparse,functools,http.server,threading,time
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
from playwright.sync_api import sync_playwright
ap=argparse.ArgumentParser();ap.add_argument('origin',nargs='?');args=ap.parse_args()
s=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(http.server.SimpleHTTPRequestHandler,directory=str(ROOT / 'build/b6-web-three')))
threading.Thread(target=s.serve_forever,daemon=True).start()
with sync_playwright() as p:
 b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
 page=b.new_page(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
 errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
 origin=args.origin or f'http://127.0.0.1:{s.server_port}'
 page.goto(origin.rstrip('/')+'/?notitle&at=-315,886&mode=walk&nocars&nocrowd&noevents&pr=0.5&radius=340')
 page.wait_for_function('window.__srs?.ready && __srs.story.ready',timeout=120000)
 page.wait_for_function('__srs.story.prompt.includes("Plant")')
 page.locator('#tb-use').tap()
 page.wait_for_function('__srs.story.community.st.plots.plot_1')
 for selector in ['#hud','#compass','#hint','.st-track','#tb-photo']:
  assert not page.locator(selector).is_visible() or page.locator(selector).evaluate('(e)=>getComputedStyle(e).opacity === "0"'),selector
 page.screenshot(path=str(ROOT / 'build/community-check/mobile.png'))
 page.evaluate('__srs.player.setMode("bike")')
 page.wait_for_function('__srs.player.rigs.bike.vehicle', timeout=30000)
 page.screenshot(path=str(ROOT / 'build/community-check/mobile-bike.png'))
 page.locator('#tb-pause').tap()
 page.get_by_role('button',name='Enter fullscreen',exact=True).first.tap()
 page.wait_for_function('!!document.fullscreenElement')
 page.get_by_role('button',name='Exit fullscreen',exact=True).first.tap()
 page.wait_for_function('!document.fullscreenElement')
 page.get_by_role('button',name='Resume',exact=True).tap()
 before = page.evaluate('[__srs.player.pos.x,__srs.player.pos.z]')
 page.evaluate('''() => { window.testPad = { connected:true, mapping:'standard', axes:[0,-1,0,0], buttons:Array.from({length:16},()=>({pressed:false,value:0})) }; navigator.getGamepads = () => [testPad]; }''')
 page.wait_for_timeout(1500)
 after = page.evaluate('[__srs.player.pos.x,__srs.player.pos.z]')
 page.evaluate('navigator.getGamepads = () => []')
 assert sum((a-b)**2 for a,b in zip(after,before)) > .1, (before,after)
 # Reproduce a blocked bicycle with a distant recovery point. It must keep its
 # current position when the stuck event fires instead of snapping back there.
 anchor=page.evaluate('''()=>{const s=__srs,p=s.player;window.testAnchor=[p.sim.x,p.sim.z];window.oldCollide=s.world.collide;s.world.collide=(x,z,r,y,out)=>{out[0]=testAnchor[0];out[1]=testAnchor[1];return out;};p.lastSafe=[p.sim.x+150,p.sim.y,p.sim.z+150,p.sim.heading];p._blockedHint=0;p.sim.blockedS=1.95;p.sim.speed=5;navigator.getGamepads=()=>[testPad];return testAnchor;}''')
 page.wait_for_function('__srs.player._blockedHint>0',timeout=15000)
 blocked=page.evaluate('[__srs.player.pos.x,__srs.player.pos.z]')
 assert sum((a-b)**2 for a,b in zip(anchor,blocked))<1,(anchor,blocked)
 page.evaluate('__srs.world.collide=oldCollide;navigator.getGamepads=()=>[]')
 assert not errors,errors
 print('MOBILE PASS: contextual touch gardening, compact HUD, fullscreen, authored bike, controller movement, blocked travel keeps position; load ms',page.evaluate('window.__loadMs'),flush=True)
 page.close()
 b.close()
s.shutdown()
