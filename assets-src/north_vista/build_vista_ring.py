"""Bake a compact NLCD-backed vista tier outside the complete focus polygon.

The game streams 512 m sectors from this file. It contains only tree impostor
placements and distant roof silhouettes; no world-content roads or buildings.
"""
from __future__ import annotations

import json
import random
import struct
import zlib
from pathlib import Path

import numpy as np
from shapely import contains_xy
from shapely.geometry import Point, Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[2]
focus_json = json.loads((ROOT / "game/data/focus.json").read_text())
focus = unary_union([Polygon(p["outer"], p.get("holes", [])) for p in focus_json["polygons"]])
outer = focus.buffer(1500.0)
# The aircraft can bank back as far as 450 m beyond its return point. Keep
# collider-free scenery another 30 m beyond that entire reachable band.
reachable = focus.buffer(500.0)
playable = focus.buffer(0.5)
meta = json.loads((ROOT / "game/data/canopy_8m.json").read_text())
pixels = np.frombuffer(zlib.decompress((ROOT / "game/data/canopy_8m.bin").read_bytes()), dtype=np.uint8).reshape(meta["rows"], meta["cols"], 2)


def landcover(x: float, z: float) -> tuple[int, int]:
    i = round((x - meta["top_left_x_m"]) / meta["px_m"])
    j = round((z - meta["top_left_z_m"]) / meta["px_m"])
    if 0 <= i < meta["cols"] and 0 <= j < meta["rows"]:
        return int(pixels[j, i, 0]), int(pixels[j, i, 1])
    return 0, 0


rng = random.Random(27092026)
near_rng = random.Random(27092027)
points: list[tuple[float, float, float, int]] = []


def in_ring(x: float, z: float, near: bool = False) -> bool:
    # The special TR pasture/Blue Ridge treatment already covers this sector.
    if -6900.0 < x < -3490.0 and z < -15200.0:
        return False
    point = Point(x, z)
    return outer.contains(point) and (reachable.contains(point) and not playable.contains(point) if near else not reachable.contains(point))


for step, roofs, near in ((12, False, False), (96, True, False), (12, False, True)):
    local_rng = near_rng if near else rng
    xs = np.arange(int(outer.bounds[0] // step) * step, int(outer.bounds[2] // step + 1) * step, step)
    zs = np.arange(int(outer.bounds[1] // step) * step, int(outer.bounds[3] // step + 1) * step, step)
    for z0 in zs:
        mask = contains_xy(outer, xs, float(z0)) & (contains_xy(reachable, xs, float(z0)) & ~contains_xy(focus, xs, float(z0)) if near else ~contains_xy(reachable, xs, float(z0)))
        for x0 in xs[mask]:
            x = float(x0) + local_rng.uniform(-step * 0.28, step * 0.28)
            z = float(z0) + local_rng.uniform(-step * 0.28, step * 0.28)
            if -6900.0 < x < -3490.0 and z < -15200.0:
                continue
            # Jitter is small, but repeat the exact polygon test to avoid an
            # accidental detailed object on the playable side of the edge.
            if not in_ring(x, z, near):
                continue
            cover, kind = landcover(x, z)
            if roofs:
                if kind not in (22, 23, 24) or focus.distance(Polygon.from_bounds(x, z, x + 0.1, z + 0.1)) < 320.0:
                    continue
                if local_rng.random() < (0.24 if kind == 22 else 0.48):
                    points.append((x, z, local_rng.uniform(5.0, 11.0) * (1.3 if kind == 24 else 1.0), 2))
            elif cover >= 6 and local_rng.random() < min(0.95, max(0.08, cover / 80.0)):
                species = 1 if kind == 42 or (kind == 43 and local_rng.random() < 0.42) else 0
                points.append((x, z, local_rng.uniform(0.72, 1.33), species + (3 if near else 0)))

body = bytearray(b"VRG1") + struct.pack("<I", len(points))
for x, z, scale, kind in points:
    body += struct.pack("<fffB", x, z, scale, kind)
target = ROOT / "game/data/vista_ring.vrg"
target.write_bytes(zlib.compress(body, 9))
counts = {k: sum(p[3] == k for p in points) for k in range(5)}
print(f"{target}: {len(points)} points (deciduous/pine/roof {counts}), {target.stat().st_size} compressed bytes")

# Roads in world.json end at the focus crop. Continue only their boundary ends
# for 150 m as a fading tint; the vista strip carries no gameplay collider.
world = json.loads((ROOT / "game/data/world.json").read_text())
widths = {"motorway": 14.0, "trunk": 12.0, "primary": 10.0, "secondary": 9.0,
          "tertiary": 8.0, "residential": 6.0, "unclassified": 6.0,
          "living_street": 5.0, "pedestrian": 4.0, "cycleway": 3.0}
road_ends: list[tuple[float, float, float, float, float]] = []
for road in world["roads"]:
    pts = road.get("pts", [])
    if len(pts) < 2:
        continue
    for end, prior in ((pts[0], pts[1]), (pts[-1], pts[-2])):
        x, z = map(float, end)
        dx, dz = x - prior[0], z - prior[1]
        length = (dx * dx + dz * dz) ** 0.5
        if length < 0.5 or focus.boundary.distance(Point(x, z)) > 8.0:
            continue
        dx, dz = dx / length, dz / length
        if focus.contains(Point(x + dx * 30.0, z + dz * 30.0)):
            continue
        road_ends.append((x, z, dx, dz, widths.get(road.get("class", "residential"), 6.0)))
roads = bytearray(b"VRD1") + struct.pack("<I", len(road_ends))
for entry in road_ends:
    roads += struct.pack("<fffff", *entry)
road_target = ROOT / "game/data/vista_road_fades.vrd"
road_target.write_bytes(zlib.compress(roads, 9))
print(f"{road_target}: {len(road_ends)} focus-edge fades, {road_target.stat().st_size} compressed bytes")
