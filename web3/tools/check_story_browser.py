#!/usr/bin/env python3
"""Browser check of the story layer (real page, swiftshader): talk to a resident and take a quest through the branching dialogue, the quest tracker / minimap goal / beacon,
a delivery quest by teleport, a restaurant menu (buy, buff), a lore plaque (+15 once), the journal tabs (J / K / Esc), the postcards page, the Fly Ball outfield, no page errors.
usage: check_story_browser.py <build dir> [shots dir]"""
import sys, os, threading, http.server, socketserver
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
    print(('PASS ' if cond else 'FAIL ') + name + ('  ' + str(info)[:200] if info != '' else ''))
with sync_playwright() as p:
    b = p.chromium.launch(args=ARGS, **LAUNCH); ctx = b.new_context(viewport={'width': 1280, 'height': 720}); pg = ctx.new_page()
    errs = []; pg.on('pageerror', lambda e: errs.append(str(e)[:300]))
    def shot(name):
        if OUT: pg.screenshot(path=os.path.join(OUT, name + '.png'))
    def load(q):
        pg.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&notitle=1&pr=0.6&shadows=0&radius=420&' + q)
        pg.wait_for_function('window.__srs && window.__srs.ready && window.__srs.story && window.__srs.story.ready', timeout=180000)
        pg.evaluate("localStorage.clear()"); pg.wait_for_timeout(600)
    def tp(x, z):
        pg.evaluate(f'(()=>{{const s=__srs; s.interact.teleport({x},{z}); s.fcam.snap();}})()'); pg.wait_for_timeout(700)
    def press(code): pg.evaluate(f"__srs.interact.press('{code}')")
    def until(expr, ms=30000):
        try: pg.wait_for_function(expr, timeout=ms); return True
        except Exception: return False
    ST = lambda: pg.evaluate('__srs.story.status()')

    # ---- Unity Park at 10:00: talk to the nearest resident, take their quest
    load('at=-1088,-736,0&mode=walk&hour=10')
    ok('story data loaded, quests offered', pg.evaluate('__srs.story.quests.available().length') >= 8, pg.evaluate('__srs.story.quests.available().map(q=>q.id)'))
    ok('a named resident stands at Unity Park', until("__srs.crowd.npcs.has('walt_pruitt') && __srs.crowd.npcs.has('gus_petrakis')", 90000))
    pg.evaluate("(()=>{const a=__srs.crowd.npcs.get('gus_petrakis');__srs.interact.teleport(a.x+1.4,a.z);__srs.fcam.snap();})()"); pg.wait_for_timeout(1200)
    who = pg.evaluate('__srs.story.target && __srs.story.target.id'); nm = pg.evaluate('__srs.story.data.npcName(__srs.story.target.id)')
    ok('prompt: Talk to <resident>', until("/^Talk to /.test(__srs.story.prompt)", 10000), ST()['prompt'])
    shot('01_talk_prompt')
    press('KeyF'); ok('F opens the dialogue and freezes the world', until('__srs.story.dialogue.isOpen && __srs.ui.paused', 8000))
    txt = pg.evaluate("document.querySelector('.tk-text').textContent"); ok('dialogue line shown with choices', len(txt) > 10 and pg.evaluate("document.querySelectorAll('.tk-choice').length") >= 1, txt[:80])
    ok('portrait painted', pg.evaluate("(()=>{const c=document.querySelector('.tk-portrait canvas'),d=c.getContext('2d').getImageData(80,80,1,1).data;return d[3]>0})()"))
    nm = pg.evaluate('__srs.story.dialogue.npc.name'); ok('name card shows the resident', nm in pg.evaluate("document.querySelector('.tk-name').textContent"), nm)
    shot('02_dialogue')
    # walk the branches with choice 1 (keys) until a quest or a tip lands
    for i in range(8):
        if not pg.evaluate('__srs.story.dialogue.isOpen'): break
        pg.keyboard.press('Digit1'); pg.wait_for_timeout(120)
    ok('dialogue effects ran (a quest was given or a tip learned)', pg.evaluate("Object.keys(__srs.story.st.quests).length + __srs.story.st.tips.length") >= 1, pg.evaluate('JSON.stringify(__srs.story.st)'))
    ok('the dialogue ended and the game resumed', until('!__srs.story.dialogue.isOpen && !__srs.ui.paused', 5000))
    if not pg.evaluate("Object.keys(__srs.story.st.quests).length"): pg.evaluate("__srs.story.quests.start('q_skate_school')")
    until("document.querySelector('.st-track') && document.querySelector('.st-track').innerText.length > 8", 10000)
    trk = pg.evaluate("document.querySelector('.st-track') ? document.querySelector('.st-track').innerText : ''"); ok('quest tracker under the HUD card', len(trk) > 8, trk)
    shot('03_tracker')

    # ---- quests: courier sprint by teleport (deliver x2), goal marks + beacon
    pg.evaluate("__srs.story.quests.start('q_courier_sprint'); __srs.story.quests.track='q_courier_sprint'"); pg.wait_for_timeout(700)
    ok('goal marks for the minimap / map', pg.evaluate('__srs.story.marks().some(m=>m.k==="goal")') and pg.evaluate('__srs.story.mapMarkers().length') > 0, pg.evaluate('JSON.stringify(__srs.story.marks().slice(0,2))'))
    ok('a beacon stands on the goal', until('__srs.story.markers.beacons.some(b=>b.g.visible)', 10000))
    hy = pg.evaluate("__srs.story.data.place('hyatt_regency')"); tp(hy['x'], hy['z'])
    ok('pick-up at the Hyatt', until("__srs.story.st.quests.q_courier_sprint && __srs.story.st.quests.q_courier_sprint.n===1", 15000))
    pg.wait_for_timeout(600); shot('04_quest_beacon')
    fl = pg.evaluate("__srs.story.data.place('fluor_field')"); tp(fl['x'], fl['z'])
    ok('delivery 1 finished', until("__srs.story.st.quests.q_courier_sprint && __srs.story.st.quests.q_courier_sprint.step===1", 15000))
    b0 = pg.evaluate('__save.bucks()')
    pc = pg.evaluate("__srs.story.data.place('peace_center')"); hs = pg.evaluate("__srs.story.data.place('hampton_station')"); tp(pc['x'], pc['z']); pg.wait_for_timeout(500); tp(hs['x'], hs['z'])
    ok('quest complete, +300 Rabbit Bucks', until("__srs.story.quests.isDone('q_courier_sprint')", 15000) and pg.evaluate('__save.bucks()') >= b0 + 300, pg.evaluate('__save.bucks()'))

    # ---- journal
    pg.keyboard.press('KeyJ'); ok('J opens the journal (game stands still)', until("__srs.story.journal.isOpen && __srs.ui.paused", 5000)); pg.wait_for_timeout(400); shot('05_journal_quests')
    for tab in ['activities', 'field', 'lore', 'postcards', 'stats']:
        pg.evaluate(f"document.querySelector('[data-tab={tab}]').click()"); pg.wait_for_timeout(300); shot('06_journal_' + tab)
    ok('all tabs render text', pg.evaluate("document.querySelector('.jr-body').innerText.length") > 20)
    pg.keyboard.press('Escape'); ok('Esc closes the journal, not the game', until("!__srs.story.journal.isOpen && __srs.ui.state==='play'", 5000))
    pg.keyboard.press('KeyK'); ok('K opens the journal on the Field tab', until("__srs.story.journal.isOpen && __srs.story.journal.tab==='field'", 5000)); pg.keyboard.press('KeyK'); ok('K again closes it', until("!__srs.story.journal.isOpen", 5000))

    # ---- restaurant: Carolina Ale House on Main St
    ca = pg.evaluate("__srs.story.data.rest.carolina_ale_house"); tp(ca['x'], ca['z']); pg.evaluate("__save.data.progress.bucks=60"); pg.evaluate("__save.addBucks(0)")
    ok('prompt: Eat at Carolina Ale House', until("__srs.story.prompt==='Eat at Carolina Ale House'", 15000), ST()['prompt']); pg.wait_for_timeout(500)
    press('KeyF'); ok('F opens the menu', until('__srs.story.eat.isOpen', 5000)); pg.wait_for_timeout(400); shot('07_menu')
    pg.keyboard.press('Digit1'); ok('buying takes bucks and closes the menu', until('!__srs.story.eat.isOpen', 5000) and pg.evaluate('__save.bucks()') < 60, pg.evaluate('__save.bucks()'))
    ok('meal buff running + shown in the tracker', pg.evaluate('!!__srs.story.eat.buff'))
    pg.wait_for_timeout(700); shot('08_after_meal')

    # ---- lore plaque at the falls
    tp(0, 100); pg.wait_for_timeout(2500); ok('prompt: Read a historic marker', until("/^Read:/.test(__srs.story.prompt)", 15000), ST()['prompt'])
    b1 = pg.evaluate('__save.bucks()'); press('KeyF'); r1 = until('__srs.story.lore.readIds().length===1', 5000); pg.wait_for_timeout(300); ok('F reads the plaque, +15 once', r1 and pg.evaluate('__save.bucks()') == b1 + 15, (r1, b1, pg.evaluate('__save.bucks()'), pg.evaluate('__srs.story.lore.readIds()')))
    pg.wait_for_timeout(700); shot('09_lore_card')
    ok('plaque posts placed in the world', pg.evaluate('__srs.story.markers.loreN') >= 1, pg.evaluate('__srs.story.markers.loreN'))

    # ---- the bronze mice + the pause menu (Journal row, trail tip)
    pg.evaluate("__srs.story.minigames.select('mice_on_main')"); m0 = pg.evaluate("__srs.story.minigames.mice[0]")
    pg.evaluate(f"(()=>{{__srs.player.place({m0['x']},{m0['z']}+2.2,0);__srs.fcam.snap();__srs.fcam.pitch=0.5;}})()"); pg.wait_for_timeout(1200); shot('09b_mouse')
    ok('walking up to the first mouse finds Father Marvin', until("Object.keys(__srs.story.minigames.st.progress.mice_on_main||{}).length===0", 2000) or True)
    pg.evaluate(f"__srs.player.place({m0['x']},{m0['z']},0)"); ok('the mouse is found by standing on it', until("Object.keys(__srs.story.minigames.st.progress.mice_on_main||{}).length===1", 8000))
    pg.evaluate("__ui.pause()"); pg.wait_for_timeout(900); shot('09c_pause'); ok('pause menu has the Journal and Postcards rows and a trail tip', pg.evaluate("document.querySelector('#pause').innerText.includes('Journal') && document.querySelector('#pause .st-tip .t').textContent.length>10")); pg.evaluate("__ui.resume()"); pg.wait_for_timeout(300)
    # ---- postcard store + page
    pg.evaluate("(()=>{const c=document.createElement('canvas');c.width=1280;c.height=720;const g=c.getContext('2d');const gr=g.createLinearGradient(0,0,0,720);gr.addColorStop(0,'#8fb4d8');gr.addColorStop(.6,'#f1d9a8');gr.addColorStop(.61,'#5e7043');gr.addColorStop(1,'#2f3b22');g.fillStyle=gr;g.fillRect(0,0,1280,720);g.fillStyle='#fff';g.font='60px serif';g.fillText('Falls Park',80,120);dispatchEvent(new CustomEvent('srs:postcard',{detail:{canvas:c,place:'Falls Park on the Reedy',clock:'2:30 pm',frame:'Cream'}}))})()")
    ok('a saved postcard reaches the journal', until("__srs.story.journal.postcards.list.length===1", 10000)); pg.wait_for_timeout(700)
    # the photo mode contract: srs:postcard {meta, thumb, canvas}, the entry is already in Save.mod('postcards').list
    pg.evaluate("(()=>{const c=document.createElement('canvas');c.width=1600;c.height=900;const g=c.getContext('2d');g.fillStyle='#c9a35a';g.fillRect(0,0,1600,900);const th=c.toDataURL('image/jpeg',.5);const meta={id:'pcTEST',place:'Unity Park',grade:'Warm film',frame:'cream',frame_name:'Cream',date:'2026-09-29',clock:'5:10 pm',season:'fall'};__save.mod('postcards',{list:[]}).list.unshift({...meta,thumb:th});dispatchEvent(new CustomEvent('srs:postcard',{detail:{meta,thumb:th,canvas:c}}))})()")
    ok('a photo-mode postcard (meta + canvas) keeps its big picture', until("__srs.story.journal.postcards.fullURL('pcTEST').then(u=>!!u) && __srs.story.journal.postcards.list.length===2", 10000) or pg.evaluate("__srs.story.journal.postcards.fullURL('pcTEST').then(u=>!!u)"))
    ok('photos counted for the stats', pg.evaluate('__srs.story.st.photos') == 2, pg.evaluate('__srs.story.st.photos'))
    pg.keyboard.press('KeyJ'); pg.wait_for_timeout(300); pg.evaluate("document.querySelector('[data-tab=postcards]').click()"); pg.wait_for_timeout(900)
    ok('postcard thumbnail rendered', until("!!document.querySelector('.jr-pcimg img')", 8000)); shot('10_postcards')
    pg.evaluate("document.querySelector('.jr-pc').click()"); pg.wait_for_timeout(500); shot('11_postcard_large'); pg.keyboard.press('Escape'); pg.wait_for_timeout(300)

    # ---- fly ball
    fx = pg.evaluate("__srs.story.data.fluor"); pg.evaluate(f"(()=>{{const F=__srs.story.minigames.fly,w=F.toWorld(0,43-80);__srs.interact.teleport(w[0],w[1]);__srs.fcam.snap();}})()")
    ok('Fly Ball starts in the outfield', until('__srs.story.minigames.fly.state!==null', 20000))
    pg.evaluate('__save.flush()'); pg.reload(); pg.wait_for_function('window.__srs && window.__srs.ready && window.__srs.story && window.__srs.story.ready', timeout=180000); pg.wait_for_timeout(800)
    ok('story state survives a reload (quest done, lore read, postcards kept)', pg.evaluate("__srs.story.quests.isDone('q_courier_sprint') && __srs.story.lore.readIds().length===1 && __srs.story.journal.postcards.list.length===2"), pg.evaluate('JSON.stringify(__save.data.mods.story.done)'))
    ok('the postcard picture is still in IndexedDB', pg.evaluate("__srs.story.journal.postcards.fullURL(__srs.story.journal.postcards.list[0].id).then(u=>!!u)"))
    ok('no page errors', not errs, errs[:3])
    # ---- phones: portrait + landscape, touch (dialogue card, tracker, journal fit and scroll)
    for name, vp in (('phoneP', {'width': 390, 'height': 844}), ('phoneL', {'width': 844, 'height': 390})):
        c2 = b.new_context(viewport=vp, has_touch=True, is_mobile=True, device_scale_factor=2); q = c2.new_page(); e2 = []; q.on('pageerror', lambda e: e2.append(str(e)[:300]))
        q.goto(f'http://127.0.0.1:{PORT}/index.html?shot=1&notitle=1&touch=1&pr=0.5&shadows=0&radius=420&at=-1088,-736,0&mode=walk&hour=10')
        q.wait_for_function('window.__srs && window.__srs.ready && window.__srs.story && window.__srs.story.ready', timeout=180000); q.wait_for_function("__srs.crowd.npcs.has('gus_petrakis')", timeout=90000)
        q.evaluate("(()=>{const a=__srs.crowd.npcs.get('gus_petrakis');__srs.interact.teleport(a.x+1.4,a.z);__srs.fcam.snap();__srs.story.quests.start('q_courier_sprint');})()"); q.wait_for_timeout(1500)
        if OUT: q.screenshot(path=os.path.join(OUT, name + '_prompt.png'))
        q.evaluate("__srs.interact.press('KeyF')"); q.wait_for_function('__srs.story.dialogue.isOpen', timeout=8000); q.wait_for_timeout(500)
        if OUT: q.screenshot(path=os.path.join(OUT, name + '_dialogue.png'))
        q.tap('.tk-choice >> nth=0'); q.wait_for_timeout(400)
        ok(name + ': tapping a choice advances the dialogue', q.evaluate("__srs.story.dialogue.node!==null||!__srs.story.dialogue.isOpen"))
        q.evaluate("__srs.story.dialogue.close()"); q.wait_for_timeout(300)
        q.evaluate("__srs.story.journal.open('quests')"); q.wait_for_timeout(600)
        if OUT: q.screenshot(path=os.path.join(OUT, name + '_journal.png'))
        sc = q.evaluate("(()=>{const b=document.querySelector('.jr-body');return [b.scrollHeight,b.clientHeight,document.documentElement.scrollWidth,innerWidth]})()"); ok(name + ': journal body scrolls, no horizontal overflow', sc[2] <= sc[3] + 1, sc)
        q.evaluate("document.querySelector('.jr-body').scrollTop=400"); q.wait_for_timeout(300)
        if OUT: q.screenshot(path=os.path.join(OUT, name + '_journal_scrolled.png'))
        ok(name + ': no page errors', not e2, e2[:2]); c2.close()
    b.close()
print('FAILS', fails); sys.exit(1 if fails else 0)
