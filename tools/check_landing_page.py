#!/usr/bin/env python3
"""Check that a real public page can be staged entirely from its channel.
Run with --browser DIR for interactive testing against the local staged files.
No release, remote page, or existing channel is touched.
"""
import argparse
import html.parser
import re
from pathlib import Path
import tempfile

import landing_page as page

VERSION = "2.74.0"
ORIGIN = page.SITE_URL
INSTALLERS = {platform: f"{ORIGIN}update/releases/{VERSION}/swamp_rabbit_surfers-{VERSION}{suffix}"
              for platform, suffix in [("linux", "-linux.tar.gz"), ("windows", "-windows.zip"),
                                      ("macos", "-macos.zip"), ("android", ".apk")]}
STEAM = {"url": f"{ORIGIN}update/releases/{VERSION}/swamp_rabbit_surfers-steam-artwork.zip"}
NOTES = "Build the Falls Park Conference District and skate with friends at Ice on Main."


class Index(html.parser.HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.ids, self.refs, self.images, self.clips = set(), [], set(), []
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            assert attrs["id"] not in self.ids, ("duplicate id", attrs["id"])
            self.ids.add(attrs["id"])
        for key in ("href", "src"):
            if key in attrs:
                self.refs.append(attrs[key])
        for pair in attrs.get("srcset", "").split(","):
            if pair.strip():
                self.refs.append(pair.strip().split()[0])
        if tag == "img":
            assert all(k in attrs for k in ("alt", "width", "height")), attrs
            self.images.add(attrs["src"])
        if tag == "audio":
            assert attrs.get("preload") == "none" and "autoplay" not in attrs
            self.clips.append(attrs["src"])


def stage(dest):
    root = dest.parent
    page.write(root, dest, VERSION, NOTES, INSTALLERS, STEAM)
    text = (dest / "index.html").read_text()
    catalog = Index(text)
    assert {"music", "tour", "download", "controls", "new", "hero-download"} <= catalog.ids
    assert "Five Flowers for You" in text and "Windows on the Reedy" in text
    assert "falls away to their right." in text and "to their left." not in text
    assert "in warm light under the trees." in text and "under a blue sky." not in text
    assert "blue ramp with gold arrows" in text and "blue arrows" not in text
    assert "without opening an online room" in text and "Choose a local game" not in text
    assert "Each new bouquet updates your Pressed flowers frame." in text
    assert "Settings → World → Game updates." in text
    assert "W/A/S/D, release W to coast" in text
    for credit in ("Imagery: SC RFA.", "City of Greenville, SC",
                   "Greenville County GIS", "MRLC NLCD 2021"):
        assert credit in text, credit
    for removed in ("Bike Walk Greenville", "bikewalkgreenville", "Swamp Rabbit Analytics", "swamprabbitanalytics"):
        assert removed.lower() not in text.lower(), removed
    for rendered in (text, page.render(VERSION, "", {}), page.render("2.70.0", "", {})):
        assert not re.search(r'/(?:play|v2|new)\b|three\.js|browser edition|play in (?:your |a )?browser',
                             rendered, re.I), "browser game promoted on the download page"
    for platform in INSTALLERS:
        assert "dl-" + platform in catalog.ids, platform
        assert INSTALLERS[platform] in catalog.refs
    assert page.mac_download(VERSION, INSTALLERS["macos"]) in catalog.refs
    assert VERSION + "-mac1" in text and STEAM["url"] in catalog.refs
    assert 'Install Swamp Rabbit Surfers.desktop' not in text and 'Add a Non-Steam Game' in text
    revised = {key: url.replace(f'releases/{VERSION}/', f'installers/{VERSION}-deck1/')
               for key, url in INSTALLERS.items()}
    revision = page.render(VERSION, "", revised)
    assert page.mac_download(VERSION, INSTALLERS["macos"]) in revision
    for download in (revision, page.render("2.74.1", "", {"linux": "game-linux.tar.gz"})):
        assert 'Install Swamp Rabbit Surfers.desktop' in download
        assert 'href="#steam-setup"' in download and '<details id="steam-setup">' in download
    assert 'dl-linux' not in page.render(VERSION, "", {"linux": None})
    assert 'url=/' in page.desktop_shortcut(VERSION, None, "macos")
    assert NOTES in text
    previous = page.render("2.72.0", "", {})
    for shot in ("one-city", "poinsett", "camperdown"):
        assert f'data-file="{shot}"' in text and f'data-file="{shot}"' not in previous
        for suffix in (".jpg", "-720.jpg"):
            assert (dest / "shots" / (shot + suffix)).stat().st_size
    assert len(catalog.clips) == 2
    for ref in catalog.refs:
        if ref.startswith("#"):
            assert ref[1:] in catalog.ids, ref
        elif not ref.startswith(("https://", "/")):
            assert (dest / ref).stat().st_size, ref
    for alias in ("mac", "mac15", "win"):
        url = page.mac_download(VERSION, INSTALLERS["macos"]) if alias.startswith("mac") else INSTALLERS["windows"]
        assert f'content="0;url={url}"' in (dest / alias / "index.html").read_text()
    assert "&lt;script&gt;" in page.render(VERSION, "<script>", {})
    assert "Five Flowers for You" not in page.render("2.70.0", "", {})
    print(f"Staged {VERSION}, {len(catalog.images)} pictures, {len(catalog.clips)} previews and all four downloads")


def exercise(folder):
    """Serve exact static responses via Playwright routing, with no network."""
    from playwright.sync_api import sync_playwright

    def local(route):
        url = route.request.url
        if not url.startswith(ORIGIN):
            route.abort()
            return
        path = (folder / "site" / (url[len(ORIGIN):] or "index.html")).resolve()
        if not path.is_file() or not path.is_relative_to(folder / "site"):
            raise AssertionError(url)
        route.fulfill(path=path)

    profiles = [(1440, 925, "Windows NT 10.0", "windows"), (1280, 800, "X11; Linux x86_64", "linux"),
                (1024, 768, "Macintosh; Intel Mac OS X", "macos"), (820, 920, "Macintosh", None),
                (768, 1024, "Android", "android"), (390, 844, "iPhone", None),
                (360, 740, "Android", "android"), (320, 620, "Android", "android")]
    with sync_playwright() as pw:
        browser = pw.chromium.launch(headless=True)
        for width, height, ua, suggested in profiles:
            errors, sounds = [], []
            site = browser.new_page(viewport={"width": width, "height": height}, user_agent=ua,
                                    reduced_motion="reduce", has_touch=width <= 820)
            site.set_default_timeout(5000)
            site.route("**/*", local)
            site.on("pageerror", lambda error: errors.append(str(error)))
            site.on("request", lambda req: sounds.append(req.url) if req.url.endswith(".mp3") else None)
            site.goto(ORIGIN)
            site.evaluate("document.fonts.ready")
            site.evaluate("""Promise.all([...document.images].filter(i=>i.getBoundingClientRect().top<innerHeight && i.offsetWidth).map(i=>i.decode()))""")
            assert not sounds, "sound should load on request"
            site.screenshot(path=folder / f"top-{width}.png")
            assert site.evaluate("document.documentElement.scrollWidth <= innerWidth"), f"page scrolls sideways at {width}"
            if suggested:
                assert site.locator(".platforms > li").first.get_attribute("id") == "dl-" + suggested
                assert site.locator("#hero-download").get_attribute("href") == "#dl-" + suggested
            else:
                assert site.locator("#hero-download").get_attribute("href") == "#download"
            for name in ("ONE City Plaza", "By the river", "Poinsett Plaza", "Party Mode",
                         "Camperdown Plaza", "On the trail", "Liberty Bridge"):
                site.locator(".steps-photo button").last.click()
                assert site.locator(".steps-photo span").inner_text() == name
                site.locator(".scene > img").evaluate("image => image.decode()")
            toggle = site.locator("#menu")
            if toggle.is_visible():
                toggle.click()
                assert site.locator("nav").is_visible()
                site.keyboard.press("Escape")
                assert not site.locator("nav").is_visible()
                toggle.click()
            site.locator("nav a").first.click()
            assert site.url.endswith("#tour")
            for choice in site.locator(".ways details").all():
                if not choice.evaluate("item => item.open"):
                    choice.locator("summary").click()
                assert site.locator(".ways details[open]").count() == 1
                choice.locator("img").scroll_into_view_if_needed()
                choice.locator("img").evaluate("image => image.decode()")
            for link in site.locator(".gallery a.print").all():
                link.click()
                site.locator("dialog").wait_for(state="visible")
                site.locator("dialog img").evaluate("image => image.decode()")
                site.keyboard.press("Escape")
                assert not site.locator("dialog").is_visible()
                assert link.evaluate("a=>a===document.activeElement")
            first, second = site.locator(".toggle").all()
            first.click()
            site.wait_for_function("document.querySelector('audio').currentTime > .05")
            assert site.locator(".track.playing").count() == 1
            second.click()
            site.wait_for_function("document.querySelectorAll('audio')[1].currentTime > .05")
            assert site.locator(".track.playing").count() == 1
            assert site.locator(".sleeve span").inner_text() == "Windows on the Reedy"
            second.click()
            site.wait_for_function("[...document.querySelectorAll('audio')].every(a=>a.paused)")
            for help_panel in site.locator(".how summary").all():
                help_panel.click()
                assert site.evaluate("document.documentElement.scrollWidth <= innerWidth"), (width, help_panel.inner_text())
            site.locator(".notes summary").click()
            site.evaluate("window.scrollTo(0,0)")
            site.screenshot(path=folder / f"full-{width}.png", full_page=True)
            assert not errors, errors
            assert not site.locator("#player-error").text_content()
            print(f"  {width}×{height}  {suggested or 'all platforms'}  OK", flush=True)
            site.close()
        plain = browser.new_page(java_script_enabled=False, viewport={"width": 375, "height": 667})
        plain.route("**/*", local)
        plain.goto(ORIGIN)
        assert plain.locator("nav").is_visible() and plain.locator(".track audio").first.is_visible()
        for item in plain.locator(".ways summary").all():
            assert item.is_visible()
        assert plain.locator(".platforms a").first.is_visible()
        browser.close()
    print("Page, links, pictures, audio, keyboard, local installation help and no-script fallback passed")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--browser", type=Path, metavar="DIR", help="keep local test page and screenshots here")
    args = ap.parse_args()
    if args.browser:
        folder = args.browser.resolve()
        folder.mkdir(exist_ok=True, parents=True)
        stage(folder / "site")
        exercise(folder)
    else:
        with tempfile.TemporaryDirectory() as tmp:
            stage(Path(tmp) / "site")


if __name__ == "__main__":
    main()
