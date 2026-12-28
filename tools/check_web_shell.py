#!/usr/bin/env python3
"""Exercise the browser loader in isolation with Playwright's local Chromium."""

from io import StringIO
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

from playwright.sync_api import sync_playwright

GAME = Path(__file__).resolve().parents[1] / "game"
sys.path.insert(0, str(GAME / "web"))
from test_web import Probe

SHELL = (GAME / "web/shell.html").read_text()
for token, value in {
    "PROJECT_NAME": "Swamp Rabbit Surfers", "SPLASH": "index.png", "HEAD_INCLUDE": "",
    "URL": "index.js", "CONFIG": '{"args":[]}', "THREADS_ENABLED": "true",
}.items():
    SHELL = SHELL.replace("$GODOT_" + token, value)

ENGINE = """
class Engine {
    static getMissingFeatures() { return []; }
    constructor(config) { window.args = config.args; }
    startGame(callbacks) {
        window.events = callbacks;
        return new Promise((ok, err) => { window.start = ok; window.fail = err; });
    }
}
"""


class SmokeChecks(unittest.TestCase):
    def test_capture_choices_keep_failure_evidence(self):
        for choice, names in [("all", ["play", "kick", "failure"]),
                              ("final", ["kick", "failure"]), ("none", ["failure"])]:
            with self.subTest(screenshots=choice):
                page = Mock()
                probe = Probe(page, SimpleNamespace(smoke="party", screenshots=choice), Path("."), StringIO())
                probe.shot("play")
                probe.shot("kick", final=True)
                probe.shot("failure")
                self.assertEqual([call.kwargs["path"].stem for call in page.screenshot.call_args_list], names)

    def test_console_errors_fail_smoke_even_if_the_game_runs(self):
        args = SimpleNamespace(smoke="free", ready_marker="WEB first_frame")
        probe = Probe(Mock(), args, Path("."), StringIO())
        probe.record("error", "WARNING: engine warning")
        probe.record("error", "   at: engine stack line")
        self.assertIsNone(probe.failure)
        probe.record("error", "Game asset unavailable")
        self.assertEqual(probe.failure, "Game asset unavailable")
        self.assertEqual(probe.report["errors"], 1)
        self.assertEqual(probe.report["warnings"], 1)


class BrowserShell(unittest.TestCase):
    def setUp(self):
        playwright = sync_playwright().start()
        self.addCleanup(playwright.stop)
        browser = playwright.chromium.launch(headless=True)
        self.addCleanup(browser.close)
        self.page = browser.new_page(reduced_motion="reduce")
        self.engine = ENGINE
        self.page.route("**/*", self.respond)
        self.page.goto("http://localhost/?args=--hour=12&perf=1")

    def respond(self, route):
        name = route.request.url.split("?", 1)[0].rsplit("/", 1)[-1]
        if name == "index.png":
            return route.fulfill(path=GAME / "ui/loading/falls_park.png")
        if name == "index.icon.png":
            return route.fulfill(path=GAME / "icon.png")
        if name == "index.js":
            return route.fulfill(body=self.engine, content_type="text/javascript")
        if not name:
            return route.fulfill(body=SHELL, content_type="text/html")
        route.abort()

    def test_progress_and_first_frame(self):
        page = self.page
        page.clock.install()
        page.reload()
        progress = page.get_by_role("progressbar")
        self.assertEqual(page.evaluate("window.args"), ["--", "--hour=12", "--perf"])
        self.assertEqual(progress.count(), 0)
        self.assertEqual(page.evaluate("getComputedStyle(document.querySelector('#phase'), '::before').animationName"), "none")
        page.evaluate("events.onProgress(0, 100)")
        page.clock.fast_forward(180_000)
        self.assertEqual(progress.count(), 0)
        self.assertTrue(page.get_by_role("status").is_visible())
        self.assertFalse(page.get_by_role("alert").is_visible())
        page.evaluate("events.onProgress(4096, 4000000)")
        self.assertEqual(progress.count(), 0)
        self.assertEqual(page.locator("#amount").inner_text(), "<0.1 of 4.0 MB")
        page.evaluate("events.onProgress(2000000, 0)")
        self.assertEqual(progress.count(), 0)
        self.assertIn("2.0 MB", page.locator("#amount").inner_text())
        page.evaluate("events.onProgress(2000000, 4000000)")
        self.assertEqual(progress.evaluate("element => element.position"), .5)
        for w, h in [(1280, 720), (320, 480), (700, 355)]:
            page.set_viewport_size({"width": w, "height": h})
            self.assertTrue(page.locator("#status").evaluate(
                "element => element.scrollWidth <= innerWidth && element.scrollHeight <= innerHeight"))
        page.evaluate("events.onProgress(4000000, 4000000)")
        self.assertEqual(progress.count(), 0)
        page.evaluate("window.start()")
        # A slow first draw is still a valid launch, even after startGame resolves.
        page.clock.fast_forward(180_000)
        self.assertTrue(page.get_by_role("status").is_visible())
        self.assertTrue(page.locator("#canvas").evaluate("element => element.inert"))
        page.evaluate("events.onPrint('WEB first_frame')")
        self.assertFalse(page.locator("#status").is_visible())
        self.assertEqual(page.evaluate("document.activeElement.id"), "canvas")
        page.evaluate("events.onExit(0)")
        self.assertTrue(page.get_by_role("button", name="Play again").is_visible())

    def test_startup_failure_and_retry(self):
        page = self.page
        page.evaluate("window.fail(new Error('Pack download failed'))")
        self.assertIn("Pack download failed", page.get_by_role("alert").inner_text())
        self.assertEqual(page.evaluate("document.activeElement.id"), "retry")
        self.engine = ENGINE.replace("return [];", "return ['WebGL2 - unavailable'];")
        page.get_by_role("button", name="Try again").click()
        page.get_by_role("alert").get_by_text("WebGL 2", exact=False).wait_for(timeout=5000)
        self.assertFalse(page.get_by_role("status").is_visible())

    def test_fatal_script_error_before_first_frame(self):
        page = self.page
        page.evaluate("events.onPrintError('SCRIPT ERROR: Parse Error')")
        page.evaluate("events.onPrint('WEB first_frame')")
        self.assertTrue(page.get_by_role("alert").is_visible())
        self.assertTrue(page.locator("#canvas").evaluate("element => element.inert"))
        self.assertEqual(page.evaluate("document.activeElement.id"), "retry")

    def test_network_and_memory_errors_have_recovery_instructions(self):
        page = self.page
        page.evaluate("window.fail(new TypeError('Failed to fetch'))")
        self.assertIn("Check your connection", page.get_by_role("alert").inner_text())
        page.reload()
        page.evaluate("events.onPrint('WEB first_frame')")
        page.evaluate("window.dispatchEvent(new ErrorEvent('error', {error: new WebAssembly.RuntimeError('OOM')}))")
        alert = page.get_by_role("alert").inner_text()
        self.assertIn("interrupted", alert)
        self.assertIn("Close other tabs", alert)
        self.assertEqual(page.evaluate("document.activeElement.id"), "retry")


if __name__ == "__main__":
    unittest.main(verbosity=2)
