#!/usr/bin/env python3
"""Rasterize the shared focus polygon for the paper map's soft relief edge."""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
META = ROOT / "game/data/heightmap_4m.json"
FOCUS = ROOT / "game/data/focus.json"
OUTPUT = ROOT / "game/data/map_focus_mask.png"
STRIDE = 10  # Must match map_screen.gd's relief downsample.


def main():
    meta = json.loads(META.read_text())
    focus = json.loads(FOCUS.read_text())
    width, height = meta["width"] // STRIDE, meta["height"] // STRIDE
    step = meta["px_m"] * STRIDE
    x0, z0 = meta["top_left_x_m"], meta["top_left_z_m"]
    mask = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(mask)

    def pixels(ring):
        return [((x - x0) / step, (z - z0) / step) for x, z in ring]

    for shape in focus["polygons"]:
        draw.polygon(pixels(shape["outer"]), fill=255)
        for hole in shape.get("holes", []):
            draw.polygon(pixels(hole), fill=0)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=2.5))

    # The focus reaches the heightmap's northern edge near Travelers Rest.
    # Fade the image itself at its edge so no sharp rectangular tile survives.
    values = np.asarray(mask, dtype=np.float32).copy()
    y, x = np.mgrid[:height, :width]
    distance = np.minimum.reduce((x, y, width - 1 - x, height - 1 - y))
    fade = np.clip(distance / 8.0, 0.0, 1.0)
    fade = fade * fade * (3.0 - 2.0 * fade)
    values *= fade
    Image.fromarray(np.rint(values).astype(np.uint8)).save(OUTPUT, optimize=True)
    print(f"{OUTPUT}: {width}x{height}, {len(focus['polygons'])} focus polygons")


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/map_focus_mask.png")  # b36: real data build only with --write (docs/TESTING.md)
    main()
