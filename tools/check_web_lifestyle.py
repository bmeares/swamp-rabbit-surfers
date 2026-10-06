#!/usr/bin/env python3
"""Real browser coverage for lazy interiors, purchases, movement, saves and bridge joins."""
import functools,http.server,threading
from pathlib import Path
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[1]
class Quiet(http.server.SimpleHTTPRequestHandler):
 def log_message(self,*args):pass
server=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Quiet,directory=str(ROOT/'build/b6-web-three')))
threading.Thread(target=server.serve_forever,daemon=True).start()
with sync_playwright() as p:
 browser=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
 page=browser.new_page(viewport={'width':1280,'height':720})
 errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
 page.goto(f'http://127.0.0.1:{server.server_port}/?notitle&at=-321,905&mode=walk&nocars&nocrowd&noevents&pr=.5&radius=340')
 page.wait_for_function('window.__srs?.ready && __srs.story.ready',timeout=120000)
 page.evaluate('__srs.ui.save.addBucks(3000)')
 page.wait_for_function('__srs.story.target?.kind === "lifestyle"')
 page.keyboard.press('f')
 page.get_by_role('button',name='Buy this house',exact=True).click()
 page.wait_for_function('__srs.story.lifestyle.inside')
 assert page.evaluate('__srs.player.mode')=='walk'
 before=page.evaluate('[__srs.player.sim.x,__srs.player.sim.z]')
 page.keyboard.down('w');page.wait_for_function('Math.hypot(__srs.player.sim.x,__srs.player.sim.z-2.8)>.4',timeout=15000);page.keyboard.up('w')
 after=page.evaluate('[__srs.player.sim.x,__srs.player.sim.z]')
 assert sum((a-b)**2 for a,b in zip(after,before))>.1,(before,after)
 page.keyboard.press('f');page.get_by_role('button',name='Interior design',exact=True).click()
 page.get_by_role('button',name='Linen sofa · 90 Rabbit Bucks',exact=True).click()
 page.wait_for_function('__srs.story.lifestyle.room.children.some(o=>o.userData.authored)')
 assert page.evaluate('__srs.story.lifestyle.state.rooms.mchan_5.furniture.length')==1
 page.get_by_role('button',name='Back',exact=True).click()
 page.get_by_role('button',name='Leave building',exact=True).click()
 page.wait_for_function('!__srs.story.lifestyle.inside')
 page.evaluate('(()=>{const v=__srs.story.lifestyle.data.venues.find(v=>v.id==="old_europe");__srs.ui.ctx.teleport(v.x,v.z,0)})()')
 page.wait_for_function('__srs.ready && __srs.story.target?.venue?.id === "old_europe"')
 page.keyboard.press('f');page.wait_for_function('__srs.story.lifestyle.inside');page.keyboard.press('f')
 page.get_by_role('button',name='Coffee · 4 Rabbit Bucks',exact=True).click()
 assert page.evaluate('__srs.player.sim.speedMult')>1
 page.keyboard.press('f');page.get_by_role('button',name='Actions',exact=True).click()
 page.get_by_role('button',name='Read a book',exact=True).click()
 assert page.evaluate('__srs.story.lifestyle.reading && __srs.player.parked')
 assert page.locator('.life-overlay').evaluate('(e)=>e.classList.contains("hidden")')
 page.keyboard.press('Escape')
 assert page.evaluate('!__srs.story.lifestyle.reading && !__srs.player.parked')
 page.evaluate('__srs.story.lifestyle.leave();__srs.ui.ctx.teleport(0,92,0)')
 page.wait_for_function('__srs.landmarks.live.has("liberty_bridge") && __srs.landmarks.live.has("falls_park") && __srs.landmarks.live.has("falls_district")',timeout=30000)
 # Deck collision agrees with the model's complete tilt and heading at both ends and midspan.
 result=page.evaluate('''()=>{const s=__srs, walk=s.world.meta.falls_walks[0], lm=s.landmarks.live.get('liberty_bridge');lm.updateMatrixWorld(true);return [0,80,160].map(i=>{const p=walk.points[i],v=new s.player.pos.constructor(90*Math.sin(-106/180+106/90*i/160),0,90-90*Math.cos(-106/180+106/90*i/160));lm.children[0].localToWorld(v);return {delta:v.distanceTo(new s.player.pos.constructor(...p)),ground:Math.abs(s.world.groundAt(p[0],p[2],p[1]+.1)-p[1])}})}''')
 assert all(r['delta']<.001 and r['ground']<.001 for r in result),result
 assert page.evaluate('(()=>{let okay=true;__srs.landmarks.live.get("falls_park").traverse(o=>{if(o.material?.name==="falls_park.002")okay=okay&&o.material.metalness===0;});return okay})()'), 'Falls terrain imported as metal'
 page.evaluate('(()=>{const p=__srs.world.meta.falls_walks[0].points[80];__srs.ui.ctx.teleport(p[0],p[2],0);__srs.player.sim.y=p[1]+.1;__srs.player.syncPos();__srs.fcam.snap()})()')
 page.wait_for_timeout(800)
 shots=ROOT/'build/b5-check';shots.mkdir(exist_ok=True)
 page.screenshot(path=str(shots/'bridge.png'))
 page.evaluate('__srs.ui.saveNow()');page.reload();page.wait_for_function('window.__srs?.ready && __srs.story.ready',timeout=120000)
 assert page.evaluate('__srs.story.lifestyle.state.owned.includes("mchan_5")')
 assert page.evaluate('__srs.story.lifestyle.state.rooms.mchan_5.furniture.length')==1
 page.evaluate('__srs.ui.toTitle()')
 page.get_by_role('button',name='New Game',exact=True).click()
 page.get_by_role('button',name='Story',exact=True).click()
 page.wait_for_function('__srs.ready && __srs.ui.state === "play"',timeout=30000)
 assert page.evaluate('__srs.player.mode')=='walk'
 assert page.evaluate('__srs.ui.save.bucks()')==20
 assert page.evaluate('Math.hypot(__srs.player.pos.x-__srs.world.meta.start[0],__srs.player.pos.z-__srs.world.meta.start[1])')<1
 assert not errors,errors
 print('WEB LIFESTYLE PASS: home purchase, movement, authored furniture, cafe, reading, exit, persistence; bridge visual/collision <1 mm')
 browser.close()
server.shutdown()
