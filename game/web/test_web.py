#!/usr/bin/env python3
"""Boot the web build in headless Chromium (software GL by default) and record load time, console, screenshots, fps.

    python3 game/web/test_web.py --url http://127.0.0.1:8060/index.html --out DIR [--secs 120] [--gpu] [--click x,y ...]
Screenshots: DIR/00_boot.png (first frame of the canvas), 01_loaded.png, 02_game.png after the clicks.
"""
import argparse, json, os, time
from playwright.sync_api import sync_playwright

ap = argparse.ArgumentParser()
ap.add_argument("--url", default="http://127.0.0.1:8060/index.html")
ap.add_argument("--out", default="/tmp/webtest")
ap.add_argument("--secs", type=int, default=180, help="max seconds to wait for the title screen")
ap.add_argument("--play", type=int, default=30, help="seconds to sample fps after starting")
ap.add_argument("--click", action="append", default=[], help="x,y canvas click after load (repeatable)")
ap.add_argument("--click-wait", type=int, default=20)
ap.add_argument("--keys", default="", help="comma list of keys to hold 1s each after the clicks")
ap.add_argument("--ready-marker", default="", help="console text that means the title is up")
ap.add_argument("--gpu", action="store_true", help="use the machine GL instead of swiftshader")
ap.add_argument("--size", default="1280x720")
a = ap.parse_args()
os.makedirs(a.out, exist_ok=True)
w, h = map(int, a.size.split("x"))
args = ["--ignore-gpu-blocklist", "--enable-webgl", "--enable-unsafe-swiftshader", "--autoplay-policy=no-user-gesture-required"]
if not a.gpu:
    args += ["--use-angle=swiftshader", "--use-gl=angle", "--disable-gpu-vsync"]
log = []
t0 = time.time()

def shot(pg, name, timeout=90000):
    try:
        pg.screenshot(path=os.path.join(a.out, name), timeout=timeout)
    except Exception as e:
        print("screenshot %s failed: %s" % (name, str(e)[:80]), flush=True)

with sync_playwright() as p:
    b = p.chromium.launch(headless=True, args=args)
    pg = b.new_page(viewport={"width": w, "height": h})
    pg.on("console", lambda m: log.append("%.1f %s %s" % (time.time() - t0, m.type, m.text[:300])))
    pg.on("pageerror", lambda e: log.append("%.1f PAGEERROR %s" % (time.time() - t0, str(e)[:300])))
    pg.on("crash", lambda: log.append("%.1f CRASH" % (time.time() - t0)))
    pg.goto(a.url)
    time.sleep(3)
    shot(pg, "00_boot.png")
    # wait for the title (the game prints "TITLE" style lines; fall back to the timeout), screenshot every 30 s
    end = time.time() + a.secs
    ready = None
    n = 0
    last_shot = time.time()
    while time.time() < end:
        joined = "\n".join(log)
        if a.ready_marker and a.ready_marker in joined:
            ready = time.time() - t0
            break
        if any(" CRASH" in l or "PAGEERROR" in l for l in log[-3:]):
            break
        if time.time() - last_shot > 30:
            n += 1
            shot(pg, "progress_%02d.png" % n)
            last_shot = time.time()
            print("%.0fs log lines %d last: %s" % (time.time() - t0, len(log), log[-1][:120] if log else ""), flush=True)
        time.sleep(2)
    shot(pg, "01_loaded.png")
    print("title ready at %.1fs" % ready if ready else "title NOT signalled within %ds" % a.secs)
    for i, c in enumerate(a.click):
        x, y = map(float, c.split(","))
        pg.mouse.click(x, y)
        time.sleep(a.click_wait)
        shot(pg, "click_%02d.png" % i)
    for k in [k for k in a.keys.split(",") if k]:
        pg.keyboard.down(k); time.sleep(1.0); pg.keyboard.up(k)
    time.sleep(2)
    shot(pg, "02_game.png")
    fps = pg.evaluate("""(secs) => new Promise(res => { let n = 0, t0 = performance.now(), worst = 0, last = t0;
        function f(t){ n++; worst = Math.max(worst, t - last); last = t; if (t - t0 < secs*1000) requestAnimationFrame(f); else res({fps: n/((t-t0)/1000), worst_ms: worst}); }
        requestAnimationFrame(f); })""", a.play)
    print("fps", json.dumps(fps))
    mem = pg.evaluate("() => performance.memory ? performance.memory.usedJSHeapSize/1e6 : -1")
    print("js heap MB", mem)
    shot(pg, "03_after.png")
    b.close()
open(os.path.join(a.out, "console.log"), "w").write("\n".join(log))
print("console lines:", len(log), "errors:", sum(1 for l in log if " error " in l or "PAGEERROR" in l))
