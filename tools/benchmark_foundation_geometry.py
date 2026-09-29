"""Offline lower-bound mesh-work benchmark; Shapely is evidence-only."""

import json
import math
import time
from pathlib import Path

import numpy as np
from shapely import contains_xy
from shapely.geometry import Polygon

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / ".claude/mailbox/game-v3-build/evidence"
BOXES = json.loads((EVIDENCE / "codex-wp4-perimeter-before.json").read_text())["lots"]
HOUSES = json.loads((EVIDENCE / "codex-wp4-all-house-lots.json").read_text())["candidates_span_ge_4m"]
LOTS = BOXES + HOUSES
SIX = {"house_source_1942", "box_(-3, 1)_0", "box_(-1, 0)_1", "box_(2, 1)_2", "box_(19, -8)_6", "box_(-1, 0)_2"}
TILE = (4, -8)


def affected(lot):
    d = lot["perimeter_current_floor_1m"]
    return max(d["max_buried_depth_m"], d["max_exposed_gap_m"]) > 0.5


def build(lots):
    count = {"lots": 0, "perimeter_samples_1m": 0, "skirt_triangles": 0,
             "half_meter_cells": 0, "patch_triangles": 0}
    tic = time.perf_counter()
    for lot in lots:
        poly = Polygon(lot["polygon_xz"])
        if not poly.is_valid or poly.area < 1e-6:
            continue
        count["lots"] += 1
        coords = lot["polygon_xz"]
        # Sample segment endpoints just as the perimeter guard would do.
        vertices = []
        for a, b in zip(coords, coords[1:] + coords[:1]):
            n = max(1, math.ceil(math.dist(a, b)))
            for i in range(n):
                t = i / n
                vertices.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        count["perimeter_samples_1m"] += len(vertices)
        count["skirt_triangles"] += len(vertices) * 2
        patch = poly.buffer(1.5)
        x0, y0, x1, y1 = patch.bounds
        xs = np.arange(x0 + 0.25, x1, 0.5)
        ys = np.arange(y0 + 0.25, y1, 0.5)
        xx, yy = np.meshgrid(xs, ys)
        cells = int(np.count_nonzero(contains_xy(patch, xx, yy)))
        count["half_meter_cells"] += cells
        count["patch_triangles"] += cells * 2
    count["wall_seconds"] = round(time.perf_counter() - tic, 4)
    return count


if __name__ == "__main__":
    six = [lot for lot in LOTS if lot["id"] in SIX]
    dense = [lot for lot in LOTS if affected(lot) and tuple(int(v // 256) for v in lot["centre"]) == TILE]
    report = {
        "schema": 1,
        "meaning": "Python/Shapely/Numpy lower-bound geometry preparation, not Godot Terrain3D streaming or physics cost",
        "cell_m": 0.5,
        "apron_m": 1.5,
        "six_lot_ids": sorted(SIX),
        "dense_tile": list(TILE),
        "six": build(six),
        "dense": build(dense),
    }
    path = EVIDENCE / "codex-wp4-geometry-benchmark.json"
    path.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))
