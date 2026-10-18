#!/usr/bin/env python3
"""Verify recovered Deck branding, centered composition, and reproducible Steam art."""
from pathlib import Path
from PIL import Image, ImageChops, ImageOps
import hashlib
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "assets-src/steam/ingame"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


assert digest(ART / "raw/deck-logo.png") == "7b1b580f1545ea883c4bf8a2fed40dd865ec6feed22d98e6ae0a59d63464a1c2"
assert digest(ART / "portrait.png") == digest(ART / "raw/deck-portrait.png") == "cf4a933aa2735bbb5229774350c2ddbee03cb18b066eb442ef058c3e70cceefe"
assert (ART / "icon.png").read_bytes() == (ROOT / "game/icon.png").read_bytes()
hero = Image.open(ART / "hero.png").convert("RGB")
source = Image.open(ART / "raw/falls-wide.png").convert("RGB")
assert hero.size == (3840, 1240)
assert ImageChops.difference(hero, ImageOps.fit(source, hero.size, Image.Resampling.LANCZOS)).getbbox() is None
wide = Image.open(ART / "wide.png").convert("RGB")
assert wide.size == (920, 430)
changed = ImageChops.difference(wide, ImageOps.fit(source, wide.size, Image.Resampling.LANCZOS)).getbbox()
assert changed is not None
assert abs((changed[0] + changed[2]) / 2 - wide.width / 2) <= 1
assert abs((changed[1] + changed[3]) / 2 - wide.height / 2) <= 1
logo = Image.open(ART / "logo.png")
assert logo.mode == "RGBA" and logo.getchannel("A").getextrema() == (0, 255)
assert json.loads((ART / "logo-position.json").read_text()) == {
    "nVersion": 1, "logoPosition": {"pinnedPosition": "CenterCenter", "nWidthPct": 50, "nHeightPct": 50},
}
manifest = json.loads((ART / "manifest.json").read_text())
for name, checksum in manifest["sha256"].items():
    assert digest(ART / name) == checksum
before = {p: digest(p) for p in ART.glob("*") if p.is_file()}
subprocess.run([sys.executable, str(ROOT / "assets-src/steam/build_ingame.py")], check=True)
assert {p: digest(p) for p in before} == before, "rebuilding artwork must reproduce every output exactly"
print("STEAM_ART PASS original Deck logo/portrait, unchanged icon and title-free hero, centered wide logo, native overlay metadata, reproducible outputs")
