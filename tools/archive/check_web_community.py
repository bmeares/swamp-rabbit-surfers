#!/usr/bin/env python3
"""Exercise real F-key gardening, persistence, map directions and model streaming."""
import functools
import http.server
import pathlib
import threading
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parents[1]

class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args): pass

server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=str(ROOT / 'build/b4-web-three')))
threading.Thread(target=server.serve_forever, daemon=True).start()
url = f'http://127.0.0.1:{server.server_port}/?notitle&at=-315,886&mode=walk&hour=12&nocrowd&nocars&noevents&pr=0.5&radius=340'
shots = ROOT / 'build/community-check'; shots.mkdir(parents=True, exist_ok=True)
with sync_playwright() as p:
    browser = p.chromium.launch(args=['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'])
    page = browser.new_page(viewport={'width': 1280, 'height': 720})
    errors = []; page.on('pageerror', lambda error: errors.append(str(error)))
    page.goto(url)
    page.wait_for_function('window.__srs?.ready && __srs.story.ready', timeout=120000)
    page.wait_for_function('__srs.story.prompt.includes("Plant")', timeout=15000)
    page.keyboard.press('f')
    page.wait_for_function('__srs.story.community.st.plots.plot_1', timeout=5000)
    page.keyboard.press('f')
    page.wait_for_function('__srs.story.community.st.plots.plot_1.watered != null', timeout=5000)
    page.evaluate('__srs.story.community.st.elapsed = __srs.story.community.st.plots.plot_1.watered + 45')
    page.wait_for_function('__srs.story.prompt.includes("Harvest")')
    before = page.evaluate('__srs.ui.save.bucks()')
    page.keyboard.press('f')
    page.wait_for_function('__srs.story.community.st.harvests === 1')
    assert page.evaluate('__srs.ui.save.bucks()') == before + 35
    page.evaluate('__srs.ui.ctx.teleport(-319,905)')
    page.wait_for_function('__srs.story.target?.kind === "community" && __srs.story.target.id === "litter_1"', timeout=10000)
    page.keyboard.press('f')
    page.wait_for_function('__srs.story.community.st.picked.includes("litter_1")')
    assert page.evaluate('__srs.ui.save.bucks()') == before + 45
    assert page.evaluate('__srs.story.minigames.st.progress.community_garden.plot_1')
    assert page.evaluate('__srs.story.minigames.st.progress.mchan_cleanup.litter_1')
    matches = page.evaluate('async () => (await __srs.ui.mapData.md.find("McHan Street Community Garden")).map(p=>p.n)')
    assert 'McHan Street Community Garden' in matches
    page.screenshot(path=str(shots / 'garden.png'))
    page.reload()
    page.wait_for_function('window.__srs?.ready && __srs.story.ready', timeout=120000)
    assert page.evaluate('__srs.story.community.st.harvests') == 1
    assert page.evaluate('__srs.story.community.st.picked.includes("litter_1")')
    page.evaluate('__srs.ui.ctx.teleport(0,92)')
    page.wait_for_function('__srs.landmarks.live.has("liberty_bridge")', timeout=30000)
    assert page.evaluate('!__srs.landmarks.bridge.visible')
    page.screenshot(path=str(shots / 'bridge.png'))
    assert not errors, errors
    print('WEB COMMUNITY PASS: F plants/waters/harvests, bucks, litter, map, save reload, real bridge, no page errors')
    print('Startup milliseconds:', page.evaluate('window.__loadMs'))
    browser.close()
server.shutdown()
