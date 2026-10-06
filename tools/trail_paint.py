#!/usr/bin/env python3
"""Painted Swamp Rabbit Trail mile codes (docs/CHECKPOINT-roads.md).

Writes
  game/world/trail_glyphs.png  one row of 12 white glyphs "0123456789GB" (64 x 128 px cells, road-stencil tall),
                               sampled by game/world/trail.gdshader (mode 1) for the painted codes on the asphalt
  game/world/srt_markers.json  [[code, x, z, dx, dz], ...]: where each official 0.1 mi segment of the SRT starts
                               (Greenville County's facility "location", e.g. "G 374" = Green Line mile 37.4), in
                               Godot metres (data/geo/frame.json TM), dx/dz the unit direction of increasing mileage.

Run: python3 tools/trail_paint.py   (needs Pillow + pyproj; inputs data/geo/srt_official.geojson, frame.json)
"""
import json
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont
import pyproj

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GLYPHS = "0123456789GB"
CELL = (64, 128)


def glyphs():
    font_path = os.path.join(ROOT, "game/ui/fonts/sourcesans3/SourceSans3.ttf")
    font = ImageFont.truetype(font_path, 150)
    try:
        font.set_variation_by_name("Black")
    except Exception:
        try:
            font.set_variation_by_name("Bold")
        except Exception:
            pass
    atlas = Image.new("L", (CELL[0] * len(GLYPHS), CELL[1]), 0)
    for i, ch in enumerate(GLYPHS):
        big = Image.new("L", (160, 200), 0)
        d = ImageDraw.Draw(big)
        box = d.textbbox((0, 0), ch, font=font)
        w, h = box[2] - box[0], box[3] - box[1]
        d.text(((160 - w) / 2 - box[0], (200 - h) / 2 - box[1]), ch, font=font, fill=255)
        box = big.getbbox()
        g = big.crop(box)
        # road-stencil proportions: the glyph fills ~80% of the cell width and ~90% of its (tall) height
        g = g.resize((int(CELL[0] * 0.82), int(CELL[1] * 0.9)), Image.LANCZOS)
        atlas.paste(g, (i * CELL[0] + (CELL[0] - g.width) // 2, (CELL[1] - g.height) // 2))
    atlas = atlas.filter(ImageFilter.GaussianBlur(0.6))
    rgba = Image.merge("RGBA", [Image.new("L", atlas.size, 255)] * 3 + [atlas])
    out = os.path.join(ROOT, "game/world/trail_glyphs.png")
    rgba.save(out)
    print("wrote", out, rgba.size)


def markers():
    frame = json.load(open(os.path.join(ROOT, "data/geo/frame.json")))
    tm = pyproj.Transformer.from_crs("EPSG:4326", frame["projection"], always_xy=True)
    feats = json.load(open(os.path.join(ROOT, "data/geo/srt_official.geojson")))["features"]
    pieces = {}  # (letter, n) -> [[(x, z), ...], ...]
    for f in feats:
        loc = f["properties"].get("location") or ""
        parts = loc.split()
        if len(parts) != 2 or parts[0] not in ("G", "B") or not parts[1].isdigit():
            continue
        pts = []
        for lon, lat in f["geometry"]["coordinates"]:
            e, n = tm.transform(lon, lat)
            pts.append((e, -n))
        pieces.setdefault((parts[0], int(parts[1])), []).append(pts)

    def ends(key):
        return [p for line in pieces.get(key, []) for p in (line[0], line[-1])]

    out = []
    for (letter, n), lines in sorted(pieces.items()):
        prev, nxt = ends((letter, n - 1)), ends((letter, n + 1))
        best = None  # (score, point, direction into the segment)
        for line in lines:
            for k, p in ((0, line[0]), (-1, line[-1])):
                q = line[1] if k == 0 else line[-2]
                if prev:
                    score = min(math.dist(p, r) for r in prev)          # touches the previous 0.1 mi
                elif nxt:
                    score = -min(math.dist(p, r) for r in nxt)          # farthest from the next one
                else:
                    continue
                if best is None or score < best[0]:
                    L = math.dist(p, q) or 1.0
                    best = (score, p, ((q[0] - p[0]) / L, (q[1] - p[1]) / L))
        if best is None or (prev and best[0] > 30.0):
            continue  # an isolated piece, or its start is not where the previous segment ends
        p, d = best[1], best[2]
        out.append(["%s%d" % (letter, n), round(p[0], 2), round(p[1], 2), round(d[0], 4), round(d[1], 4)])
    path = os.path.join(ROOT, "game/world/srt_markers.json")
    with open(path, "w") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("wrote", path, len(out), "markers", out[0][0], "..", out[-1][0])


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/world/srt_markers.json + trail_glyphs.png")  # b36: real data build only with --write (docs/TESTING.md)
    glyphs()
    markers()
