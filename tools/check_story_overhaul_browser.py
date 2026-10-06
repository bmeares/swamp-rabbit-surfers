"""Exercise the new story/store/concert UI in a real browser against a running preview."""
from playwright.sync_api import sync_playwright
import json
with sync_playwright() as p:
 b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
 page=b.new_page(viewport={'width':960,'height':600}); errors=[]
 page.on('pageerror',lambda e: errors.append(str(e)))
 page.goto('http://127.0.0.1:4183/?shot=1&notitle=1&pr=0.5&shadows=0&radius=180&at=36,-210,0&mode=walk&hour=12&gate=1')
 page.wait_for_function('window.__srs?.story?.ready',timeout=180000)
 result=page.evaluate('''async()=>{
 const S=__srs.story,Q=S.quests,L=S.lifestyle,st=S.st;
 st.quests={};st.done=[];st.story_completed=[];S.save.data.progress.owned=[];S.save.data.progress.bucks=10000;
 if(Q.start('q_knox_district'))throw Error('Finale gate');
 const arc=['q_mike_pizza','q_steve_concert','q_shannon_tour','q_tima_daycare','q_mary_parade','q_knox_district'];
 for(const id of arc){if(!Q.start(id))throw Error('Unreachable '+id);while(st.quests[id]){const sp=Q.step(id);if(sp.type==='service'){S.player.setMode(sp.mode);if(id==='q_mary_parade'){const at=S.data.place(sp.place);S.player.sim.x=at.x;S.player.sim.z=at.z;S.player.syncPos();L.paradeTick(100);}L.civic(id);const buttons=[...L.card.querySelectorAll('button')];const step=st.quests[id].step;buttons[(sp.correct+1)%sp.choices.length].click();if(st.quests[id].step!==step)throw Error('Wrong answer advanced');buttons[sp.correct].click();}else Q.advance(id);}}
 if(st.story_completed.length!==6)throw Error('Persistence ledger');
 if(!Q.start(arc[0]))throw Error('Repeat delivery shift');
 L.store();const index=L.data.store.findIndex(i=>i.value==='cargo_bike');const item=L.data.store[index],before=S.save.bucks();L.card.querySelectorAll('button')[index].click();L.card.querySelectorAll('button')[index].click();
 if(S.save.bucks()!==before-item.price)throw Error('Duplicate charge');S.shops.gating.apply(true);if(!S.player.allowed.has('cargo_bike'))throw Error('Vehicle gating');
 L.close();L.startStoryConcert('q_steve_concert');await new Promise(r=>setTimeout(r,500));if(!L.stage||!L.track.src.endsWith('audio/greenville.mp3'))throw Error('Concert asset');
 L.concert.time=L.data.steve_concert.beats[0];L.sing();L.sing();if(L.concert.hits.length!==1)throw Error('Duplicate cue');
 [...L.card.querySelectorAll('button')].at(-1).click();if(L.concert||!L.track.paused)throw Error('Cancel audio');
 S.save.flush();return {chapters:st.story_completed.length,storeItems:L.data.store.length,furniture:L.data.furniture.length};
}''')
 assert not errors, errors
 print('STORY_BROWSER_OVERHAUL PASS',json.dumps(result))
 page.screenshot(path='build/b15-qa/web-overhaul.png');b.close()
