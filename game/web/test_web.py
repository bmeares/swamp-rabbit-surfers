#!/usr/bin/env python3
"""Run a Web export in fresh, headless Chromium contexts. No installed player profile is used.

    python3 game/web/test_web.py --dir build/current-web-godot --out build/web-qa --smoke all
    python3 game/web/test_web.py --url http://127.0.0.1:8060/ --out DIR --click 210,380 --keys w,a

The smoke paths use keyboard and mouse input only. browser_launch.gd reports focus, game
phase and motion so that a screenshot of a stuck loading screen cannot pass the check.
"""
import argparse
from contextlib import contextmanager
from functools import partial
import json
import math
import os
from pathlib import Path
import threading
import time
from urllib.parse import parse_qsl, urlencode, urlsplit

from playwright.sync_api import sync_playwright


@contextmanager
def target(args):
    if not args.dir:
        yield args.url
        return
    from serve import Handler, Server

    os.environ["SERVE_QUIET"] = "1"
    with Server(("127.0.0.1", 0), partial(Handler, directory=str(args.dir))) as server:
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}/index.html"
        finally:
            server.shutdown()
            thread.join()


def smoke_url(url):
    parts = urlsplit(url)
    query = dict(parse_qsl(parts.query))
    query["args"] = ",".join(filter(None, [query.get("args"), "--web-smoke"]))
    return parts._replace(query=urlencode(query)).geturl()


class Probe:
    def __init__(self, page, args, out, log):
        self.page = page
        self.args = args
        self.out = out
        self.log = log
        self.start = time.monotonic()
        self.ready = self.playable = False
        self.state = {}
        self.failure = None
        self.report = {"passed": False, "errors": 0, "warnings": 0}
        page.on("console", lambda message: self.record(message.type, message.text))
        page.on("pageerror", lambda error: self.record("PAGEERROR", str(error)))
        page.on("crash", lambda _: self.record("CRASH", "Chromium renderer crashed"))
        page.on("requestfailed", lambda request: self.record("NETWORK", f"{request.url} {request.failure}"))
        page.on("response", lambda r: self.record("HTTP", f"{r.status} {r.url} {r.headers.get('content-encoding', '')}"))

    def elapsed(self):
        return round(time.monotonic() - self.start, 2)

    def record(self, kind, text):
        print(self.elapsed(), kind, text, file=self.log, flush=True)
        if text.startswith("WEB smoke "):
            self.state = json.loads(text.removeprefix("WEB smoke "))
        if self.args.ready_marker in text:
            self.ready = True
        if "GAMEPLAY ready" in text:
            self.playable = True
        # Godot forwards warnings and their indented stack lines to stderr too.
        if kind == "warning" or text.startswith("WARNING:"):
            self.report["warnings"] += 1
        elif kind == "error" and not text.startswith("   "):
            self.report["errors"] += 1
            if self.args.smoke:
                self.failure = self.failure or text
        if kind in ("PAGEERROR", "CRASH") or text.startswith("ERROR:") or any(s in text for s in (
            "SCRIPT ERROR:", "SHADER ERROR:", "RuntimeError:", "out of memory",
            "STARTUP complete outcome=failed",
        )):
            self.failure = self.failure or text
        if text.startswith(("STARTUP stage=", "GAMEPLAY ready", "WEB first_frame")):
            print(f"{self.elapsed()}s {text}", flush=True)

    def shot(self, name, *, final=False):
        # Reading a full WebGL frame back from SwiftShader can take longer than
        # the input sequence. Keep the observations and failure evidence either way.
        if self.args.smoke and name != "failure":
            if self.args.screenshots == "none" or (self.args.screenshots == "final" and not final):
                return
        self.page.screenshot(path=self.out / (name + ".png"))

    def wait(self, label, predicate, seconds=None):
        deadline = time.monotonic() + (seconds or self.args.secs)
        while not predicate():
            if self.failure:
                raise RuntimeError(self.failure)
            if time.monotonic() >= deadline:
                raise TimeoutError(f"waiting for {label}, last observed state {self.state}")
            self.page.wait_for_timeout(75)
        if self.failure:
            raise RuntimeError(self.failure)

    def hold_until(self, key, label, predicate):
        self.page.keyboard.down(key)
        try:
            self.wait(label, predicate)
        finally:
            self.page.keyboard.up(key)
        self.page.wait_for_timeout(250)

    def select(self, key, focus):
        self.page.keyboard.press(key, delay=100)
        self.wait(f"focus on {focus}", lambda: self.state.get("focus") == focus, 30)

    def boot(self, url):
        self.page.goto(url, wait_until="domcontentloaded", timeout=self.args.secs * 1000)
        self.page.wait_for_timeout(750)
        self.shot("00_boot")
        self.wait("the first rendered frame", lambda: self.ready or self.page.locator("#notice").is_visible())
        notice = self.page.locator("#notice")
        if notice.is_visible():
            raise RuntimeError(notice.inner_text())
        self.report["ready_s"] = self.elapsed()
        self.shot("01_loaded")

    def smoke(self, mode):
        self.wait("Play button", lambda: self.state.get("focus") == "Play", 30)
        if not self.page.evaluate("crossOriginIsolated && !document.fullscreenElement && document.activeElement.id === 'canvas'"):
            raise RuntimeError("expected an isolated tab and a focused game canvas")
        self.select("Enter", "NewGame")
        if mode in ("free", "party"):
            self.select("ArrowDown", "FreePlay")
        if mode == "party":
            self.select("ArrowDown", "PartyMode")
        self.shot("02_choose")
        self.page.keyboard.press("Enter", delay=100)
        if mode == "party":
            self.party()
        else:
            self.city(mode)
        self.shot("05_play")
        before = self.state["position"]
        key = "d" if mode == "party" else "w"
        self.hold_until(key, "two metres of player movement",
                        lambda: self.state.get("input") and math.dist(before, self.state.get("position", before)) >= 2)
        after = self.state["position"]
        self.report.update(key=key, before=before, after=after, distance_m=round(math.dist(before, after), 2))
        self.shot("06_moved", final=mode != "party")
        if mode == "party":
            self.hold_until("Space", "Big Ball kick charging", lambda: self.state.get("charging"))
            self.wait("Big Ball kick released", lambda: self.state.get("kick", 0) > 0, 30)
            self.report["kick_power"] = self.state["kick"]
            self.shot("07_kick", final=True)

    def city(self, mode):
        self.wait("empty slot", lambda: self.state.get("focus") == "Choose", 30)
        if mode == "story":
            self.select("Enter", "Easy")
        self.page.keyboard.press("Enter", delay=100)
        self.wait("wardrobe", lambda: "start" in self.state)
        self.shot("03_wardrobe")
        # Godot lays out controls in viewport units. Playwright uses CSS pixels.
        canvas = self.page.locator("#canvas").bounding_box()
        x, y = self.state["start"]
        width, height = self.state.get("viewport", (1280, 720))
        self.page.mouse.click(canvas["x"] + x * canvas["width"] / width,
                              canvas["y"] + y * canvas["height"] / height, delay=120)
        self.wait("gameplay", lambda: self.playable)
        self.report["gameplay_s"] = self.elapsed()
        if mode == "story":
            self.wait("Story opening", lambda: self.state.get("mode") == "opening")
            self.shot("04_opening")
            self.hold_until("Escape", "end of opening", lambda: self.state.get("mode") == mode)
        self.wait(mode, lambda: self.state.get("mode") == mode and "position" in self.state)
        self.report["vehicle"] = self.state.get("vehicle")
        if mode == "free" and self.report["vehicle"] != "bike":
            raise RuntimeError("Free Play did not start on the bike")

    def party(self):
        self.wait("party lobby", lambda: self.state.get("lobby") == "who")
        if not self.state["joined"]:
            self.hold_until("Enter", "keyboard joined", lambda: self.state.get("joined"))
        self.shot("03_lobby")
        self.hold_until("Enter", "party options", lambda: self.state.get("lobby") == "what")
        self.hold_until("ArrowLeft", "One Game", lambda: self.state.get("choice") == "one")
        self.hold_until("Enter", "game card", lambda: self.state.get("phase") == "card")
        self.wait("Big Ball instructions", lambda: self.state.get("card_ready", True))
        self.shot("04_card")
        self.hold_until("Enter", "countdown", lambda: self.state.get("phase") in ("count", "play"))
        self.wait("Big Ball", lambda: self.state.get("game") == "soccer" and "position" in self.state)
        self.report.update(game=self.state["game"], gameplay_s=self.elapsed())

    def manual(self):
        for i, click in enumerate(self.args.click):
            self.page.mouse.click(*map(float, click.split(",")))
            self.page.wait_for_timeout(self.args.click_wait * 1000)
            self.shot(f"click_{i:02d}")
        for key in filter(None, self.args.keys.split(",")):
            self.page.keyboard.press(key, delay=1000)
        self.shot("02_game")
        if self.args.play:
            self.report["animation_frames"] = self.page.evaluate("""secs => new Promise(resolve => {
                let n = 0, start = performance.now(), worst = 0, previous = start;
                function frame(now) {
                    n++;
                    worst = Math.max(worst, now - previous);
                    previous = now;
                    if (now - start < secs * 1000) requestAnimationFrame(frame);
                    else resolve({fps: n * 1000 / (now - start), worst_ms: worst});
                }
                requestAnimationFrame(frame);
            })""", self.args.play)
        self.shot("03_after")


def run(browser, args, url, mode):
    out = args.out / mode if mode else args.out
    out.mkdir(parents=True, exist_ok=True)
    width, height = map(int, args.size.split("x"))
    page = browser.new_page(viewport={"width": width, "height": height})
    # A Wasm compilation or first render can hold the page's main thread for
    # longer than Playwright's 30 s default, even on a healthy local export.
    page.set_default_timeout(args.secs * 1000)
    if args.dir:
        # Exercise only this local export. Each mode gets new site storage.
        page.route("**/*", lambda route: route.continue_() if urlsplit(route.request.url).netloc == urlsplit(url).netloc
                   else route.abort())
    with (out / "console.log").open("w") as log:
        probe = Probe(page, args, out, log)
        try:
            probe.boot(smoke_url(url) if mode else url)
            if mode:
                probe.smoke(mode)
            else:
                probe.manual()
            if probe.failure:
                raise RuntimeError(probe.failure)
            probe.report["wasm_memory_mib"] = page.evaluate("window.webMemoryMiB?.() || null")
            probe.report["js_heap_mb"] = page.evaluate("performance.memory?.usedJSHeapSize / 1e6 || null")
            probe.report["passed"] = True
        except Exception as error:
            probe.report["failure"] = str(error)
            if not page.is_closed() and probe.failure != "Chromium renderer crashed":
                try:
                    probe.shot("failure")
                except Exception:
                    pass
        finally:
            page.context.close()
            print(mode or "manual", json.dumps(probe.report), flush=True)
            (out / "result.json").write_text(json.dumps(probe.report, indent=2) + "\n")
    return probe.report["passed"]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    source = ap.add_mutually_exclusive_group()
    source.add_argument("--url", default="http://127.0.0.1:8060/index.html")
    source.add_argument("--dir", type=Path, help="serve this Web export on an ephemeral loopback port")
    ap.add_argument("--out", type=Path, default=Path("/tmp/webtest"))
    ap.add_argument("--secs", type=int, default=420, help="maximum seconds per loading step")
    ap.add_argument("--smoke", choices=("story", "free", "party", "all"))
    ap.add_argument("--screenshots", choices=("all", "final", "none"), default="all",
                    help="frames to save for successful smoke tests (default: all)")
    ap.add_argument("--play", type=int, default=30, help="seconds to sample animation frames after manual inputs")
    ap.add_argument("--click", action="append", default=[], help="x,y canvas click after load (repeatable)")
    ap.add_argument("--click-wait", type=int, default=20)
    ap.add_argument("--keys", default="", help="comma list of keys to hold 1s each after the clicks")
    ap.add_argument("--ready-marker", default="WEB first_frame", help="console text that indicates readiness")
    ap.add_argument("--gpu", action="store_true", help="use the machine GL instead of SwiftShader")
    ap.add_argument("--size", default="1280x720")
    args = ap.parse_args()
    flags = ["--ignore-gpu-blocklist", "--enable-webgl", "--enable-precise-memory-info"]
    if not args.gpu:
        flags += ["--enable-unsafe-swiftshader", "--use-angle=swiftshader", "--use-gl=angle", "--disable-gpu-vsync"]
    modes = ["free", "story", "party"] if args.smoke == "all" else [args.smoke]
    with target(args) as url, sync_playwright() as p:
        browser = p.chromium.launch(headless=True, args=flags)
        print(f"Chromium {browser.version} on {url}", flush=True)
        results = [run(browser, args, url, mode) for mode in modes]
        browser.close()
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
