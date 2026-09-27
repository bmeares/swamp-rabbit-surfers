"""Bake the north-of-TR far tree tier from the checked-in NLCD canopy raster.

Only the compact positions reach the game; the 22 MB raster is already used by
the city builder and should not be decompressed again at launch for the vista.
"""
from __future__ import annotations

import json
import random
import struct
import zlib
from pathlib import Path

from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[2]
src = ROOT / "game/data/canopy_8m"
meta = json.loads(src.with_suffix(".json").read_text())
pixels = zlib.decompress(src.with_suffix(".bin").read_bytes())
assert len(pixels) == meta["cols"] * meta["rows"] * 2
focus_json = json.loads((ROOT / "game/data/focus.json").read_text())
focus = unary_union([Polygon(p["outer"], p.get("holes", [])) for p in focus_json["polygons"]])
reachable = focus.buffer(500.0)


def canopy(x: float, z: float) -> tuple[int, int]:
    i = round((x - meta["top_left_x_m"]) / meta["px_m"])
    j = round((z - meta["top_left_z_m"]) / meta["px_m"])
    if not (0 <= i < meta["cols"] and 0 <= j < meta["rows"]):
        return 0, 0
    k = (j * meta["cols"] + i) * 2
    return pixels[k], pixels[k + 1]


rng = random.Random(27092026)
points: list[tuple[float, float, float, int]] = []
for z0 in range(-17440, -15420, 28):
    for x0 in range(-6900, -3490, 28):
        x = x0 + rng.uniform(-11, 11)
        z = z0 + rng.uniform(-11, 11)
        # Preserve the open pasture view from the northern focus boundary;
        # tree lines still flank it and close again farther into the valley.
        if z > -15600 and abs(x + 5200.0) < 250.0:
            continue
        if reachable.contains(Point(x, z)):
            continue
        cover, kind = canopy(x, z)
        if cover < 28 or rng.random() > min(0.88, (cover - 22) / 78):
            continue
        species = 1 if kind == 42 or (kind == 43 and rng.random() < 0.43) else 0
        scale = rng.uniform(0.82, 1.25)
        points.append((x, z, scale, species))

body = bytearray(b"NVC1") + struct.pack("<I", len(points))
for x, z, scale, species in points:
    body += struct.pack("<fffB", x, z, scale, species)
target = ROOT / "game/data/north_vista_canopy.nvc"
target.write_bytes(zlib.compress(body, 9))
print(f"{target}: {len(points)} NLCD-derived far clumps, {target.stat().st_size} bytes")
