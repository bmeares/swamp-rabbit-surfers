#!/usr/bin/env python3
"""Focused browser regression for animation-only reading and independent save slots."""
import functools, http.server, threading
from pathlib import Path
from playwright.sync_api import sync_playwright
ROOT = Path(__file__).resolve().parents[1]
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args): pass
server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=str(ROOT/'build/b6-web-three')))
threading.Thread(target=server.serve_forever, daemon=True).start()
with sync_playwright() as p:
    browser = p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist'])
    page = browser.new_page(viewport={'width':1280,'height':800})
    errors=[]
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.goto(f'http://127.0.0.1:{server.server_port}/?notitle&at=-321,905&mode=walk&nocars&nocrowd&noevents&pr=.5&radius=340')
    page.wait_for_function('window.__srs?.ready && __srs.story.ready', timeout=120000)
    page.evaluate('__srs.story.lifestyle.activityMenu()')
    page.get_by_role('button',name='Read a book',exact=True).click()
    page.wait_for_function('__srs.story.lifestyle.reading && __srs.player.parked')
    assert page.locator('.life-overlay').evaluate('(e)=>e.classList.contains("hidden")')
    page.wait_for_timeout(500)
    page.keyboard.press('Escape')
    page.wait_for_function('!__srs.story.lifestyle.reading && !__srs.player.parked && !__srs.ui.overlay')
    assert page.evaluate('''()=>{const s=__srs.ui.save;s.newGame(false);s.addBucks(91);s.flush();const first=s.slot;s.newGame(true);if(s.slot===first||s.bucks()!==20||!s.data.freePlay)return false;s.chooseSlot(first);return s.bucks()===111&&!s.data.freePlay;}''')
    assert not errors, errors
    print('B16_BROWSER PASS: reading pose without book text, Escape restores movement, independent Story/Free Play wallets')
    browser.close()
server.shutdown()
