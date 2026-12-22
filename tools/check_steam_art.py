#!/usr/bin/env python3
"""Verify recovered Deck branding, independent compositions, and reproducible Steam art."""
from pathlib import Path
from PIL import Image
import hashlib
import json
import subprocess

ROOT = Path(__file__).resolve().parents[1]
from steam_assets import ART_SOURCE as ART, stage
import os
import tempfile


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


# Each shape is framed separately on the actual 3D set. The banner must
# remain title-free for Steam's native overlay.
archive = ART.parent / "ingame"
assert digest(archive / "raw/deck-logo.png") == "7b1b580f1545ea883c4bf8a2fed40dd865ec6feed22d98e6ae0a59d63464a1c2"
assert digest(archive / "raw/deck-portrait.png") == "cf4a933aa2735bbb5229774350c2ddbee03cb18b066eb442ef058c3e70cceefe"
assert digest(ART / "icon.png") == digest(ROOT / "game/icon.png")
assert digest(ART / "logo.png") == digest(archive / "logo.png")
assert digest(ART / "hero.png") == digest(ART / "raw/banner.png")
for file, size in {"portrait": (600,900), "wide": (920,430), "hero": (3840,1240)}.items():
    with Image.open(ART / (file + ".png")) as image:
        assert image.size == size and image.mode == "RGB"
        image.verify()
logo = Image.open(ART / "logo.png")
assert logo.mode == "RGBA" and logo.getchannel("A").getextrema() == (0, 255)
assert json.loads((ART / "logo-position.json").read_text()) == {
    "nVersion": 1, "logoPosition": {"pinnedPosition": "CenterCenter", "nWidthPct": 50, "nHeightPct": 50},
}
manifest = json.loads((ART / "manifest.json").read_text())
for name, checksum in manifest["sha256"].items():
    assert digest(ART / name) == checksum
# Omit --write so CI does not regenerate source files in the working tree.
subprocess.run([os.environ.get("GODOT","godot"), "--headless", "--path", str(ROOT / "game"),
                "-s", str(ROOT / "tools/compose_library.gd")], check=True, timeout=80)
with tempfile.TemporaryDirectory() as path:
    packaged = stage(Path(path))
    for name in ("portrait.png", "wide.png", "hero.png", "logo.png", "icon.png", "logo-position.json"):
        assert digest(packaged / name) == digest(ART / name)
print("STEAM_ART PASS three game cameras, native placement, original Deck lettering, packaged bytes")
