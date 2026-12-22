#!/usr/bin/env python3
"""The grey shapes in the book of neighbors (game/ui/neighbor_album.gd) for people she has not met.

Cut out of the portraits in game/sunday/portraits: tools/sunday_portraits.gd draws all of them before the same round
glow, so whatever is not that glow is the person. White on transparent, one cell each, in the order of their ids.
Run it again when a portrait is added or changed: python3 tools/neighbor_outlines.py
"""
import json, pathlib
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = pathlib.Path(__file__).resolve().parent.parent / "game"
CELL, COLUMNS = 96, 8
IN, OUT = np.array([255, 220, 140.]), np.array([255, 164, 110.])   # make_stamp() in tools/sunday_portraits.gd

def shape(path):
    a = np.asarray(Image.open(path).convert("RGBA")).astype(float)
    n = a.shape[0]
    y, x = np.mgrid[0:n, 0:n] + .5 - n / 2
    d = np.hypot(x, y) / (n / 2)
    glow = IN + (OUT - IN) * np.clip(d * .51, 0, 1)[..., None]
    near = np.abs(a[..., :3] - glow).max(axis=2) < 9
    near |= d > .925                                  # the cream rim belongs to the ground as well
    names, _ = ndimage.label(near)
    ground = names == names[n // 2, 1]                # only what hangs together with the rim: no holes in a yellow hat
    body = ndimage.binary_fill_holes(~ground & (d < .925))
    names, count = ndimage.label(body)                # crumbs of the picture's grain are nobody
    if count > 1: body = names == 1 + np.argmax(ndimage.sum(body, names, range(1, count + 1)))
    big = Image.fromarray((ndimage.gaussian_filter(np.kron(body, np.ones((4, 4))), 5) > .5).astype(np.uint8) * 255)
    return big.resize((CELL, CELL), Image.LANCZOS)

ids = sorted(n["id"] for n in json.loads((ROOT / "data/content/npcs.json").read_text())["npcs"])
rows = -(-len(ids) // COLUMNS)
alpha = Image.new("L", (CELL * COLUMNS, CELL * rows))
for i, who in enumerate(ids):
    alpha.paste(shape(ROOT / f"sunday/portraits/{who}.png"), (i % COLUMNS * CELL, i // COLUMNS * CELL))
sheet = Image.merge("LA", (Image.new("L", alpha.size, 255), alpha))
out = ROOT / "ui/neighbors/outlines.png"
out.parent.mkdir(exist_ok=True)
sheet.save(out, optimize=True)
print(f"{len(ids)} people, {alpha.size[0]} x {alpha.size[1]}, {out.stat().st_size // 1024} KB")
