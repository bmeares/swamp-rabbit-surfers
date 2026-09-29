#!/usr/bin/env python3
"""Build 4 size pass: game/data/aerial_8m.png (19.7 MB) and aerial_2m_core.png (5.2 MB) as 256-colour dithered palette PNGs
(7.7 / ~2 MB; PSNR 37 dB against the RGB original).  Godot's Image importer copies the PNG bytes and the game decodes
them to RGB8 (terrain.gd _aer_img, ui/map_screen.gd), so the loaders are untouched.  The lossless originals come from
tools/bwg/export_aerial.py -- rerun this after it.  Idempotent (skips an already-palette file).
Usage: python3 assets-src/shrink/quantize_aerial.py   (SRS_GAME=... to point at another project copy)"""
import os
from PIL import Image
root = os.environ.get("SRS_GAME") or os.path.join(os.path.dirname(__file__), "..", "..", "game")
for name in ("aerial_8m.png", "aerial_2m_core.png"):
    p = os.path.join(root, "data", name)
    if not os.path.exists(p):
        continue
    im = Image.open(p)
    if im.mode == "P":
        print(name, "already palette"); continue
    before = os.path.getsize(p)
    q = im.convert("RGB").quantize(colors=256, method=Image.MEDIANCUT, dither=Image.FLOYDSTEINBERG)
    q.save(p + ".tmp", format="PNG", optimize=True)
    os.replace(p + ".tmp", p)
    print("%s %.1f MB -> %.1f MB" % (name, before / 1e6, os.path.getsize(p) / 1e6))
