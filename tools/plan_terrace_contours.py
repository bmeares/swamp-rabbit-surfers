"""Offline height-band terrace feasibility for the three steep reference lots.

Requires NumPy and Shapely. It does not change runtime data or prove a final
retaining wall: the 4 m raster triangles approximate Terrain3D's bilinear surface.
"""

import json
import math
import zlib
from collections import defaultdict
from pathlib import Path

import numpy as np
from shapely.geometry import Polygon
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / ".claude/mailbox/game-v3-build/evidence"
BOXES = json.loads((EVIDENCE / "codex-wp4-perimeter-before.json").read_text())["lots"]
HOUSES = json.loads((EVIDENCE / "codex-wp4-all-house-lots.json").read_text())["candidates_span_ge_4m"]
LOTS = BOXES + HOUSES
IDS = ["house_source_1942", "box_(7, 5)_1", "box_(-4, 11)_1"]
META = json.loads((ROOT / "game/data/heightmap_4m.json").read_text())
GRID = np.frombuffer(zlib.decompress((ROOT / "game/data/heightmap_4m.bin").read_bytes()),
                     dtype=np.float16).reshape(META["rows"], META["cols"])
PX = float(META["px_m"])
OX = float(META["top_left_x_m"])
OZ = float(META["top_left_z_m"])


def clip_height(vertices, threshold, keep_high):
    out = []
    for a, b in zip(vertices, vertices[1:] + vertices[:1]):
        inside_a = a[2] >= threshold if keep_high else a[2] <= threshold
        inside_b = b[2] >= threshold if keep_high else b[2] <= threshold
        if inside_a:
            out.append(a)
        if inside_a != inside_b:
            t = (threshold - a[2]) / (b[2] - a[2])
            out.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]), threshold))
    return out


def band_polygons(lot):
    footprint = Polygon(lot["polygon_xz"])
    x0, z0, x1, z1 = footprint.bounds
    sample_x, sample_z = np.meshgrid(np.arange(x0, x1, 1.0), np.arange(z0, z1, 1.0))
    from shapely import contains_xy
    inside = contains_xy(footprint, sample_x, sample_z)
    sx, sz = sample_x[inside], sample_z[inside]
    u = np.clip((sx - OX) / PX, 0, META["cols"] - 1.001)
    v = np.clip((sz - OZ) / PX, 0, META["rows"] - 1.001)
    ii, jj = u.astype(int), v.astype(int)
    fu, fv = u - ii, v - jj
    sampled = ((GRID[jj, ii] * (1 - fu) + GRID[jj, ii + 1] * fu) * (1 - fv)
               + (GRID[jj + 1, ii] * (1 - fu) + GRID[jj + 1, ii + 1] * fu) * fv)
    # Source vertex extremes missed a 0.17 m interior low in the 7,017 m²
    # example. A 0.25 m margin on the full 1 m-area sample keeps every cell
    # inside the contour bands despite raster/triangle interpolation drift.
    lo = min(lot["lo_y"], float(sampled.min())) - 0.25
    hi = max(lot["hi_y"], float(sampled.max())) + 0.25
    n = math.ceil((hi - lo) / 2.7)
    levels = [lo + i * (hi - lo) / n for i in range(n + 1)]
    grouped = defaultdict(list)
    i0 = max(0, math.floor((x0 - OX) / PX) - 1)
    i1 = min(META["cols"] - 2, math.ceil((x1 - OX) / PX) + 1)
    j0 = max(0, math.floor((z0 - OZ) / PX) - 1)
    j1 = min(META["rows"] - 2, math.ceil((z1 - OZ) / PX) + 1)
    candidates = 0
    for j in range(j0, j1 + 1):
        z = OZ + j * PX
        for i in range(i0, i1 + 1):
            x = OX + i * PX
            if not footprint.intersects(Polygon([(x, z), (x + PX, z),
                                                  (x + PX, z + PX), (x, z + PX)])):
                continue
            h00, h10 = float(GRID[j, i]), float(GRID[j, i + 1])
            h01, h11 = float(GRID[j + 1, i]), float(GRID[j + 1, i + 1])
            triangles = [[(x, z, h00), (x + PX, z, h10), (x + PX, z + PX, h11)],
                         [(x, z, h00), (x + PX, z + PX, h11), (x, z + PX, h01)]]
            for triangle in triangles:
                candidates += 1
                low, high = min(v[2] for v in triangle), max(v[2] for v in triangle)
                for k in range(n):
                    if high < levels[k] or low > levels[k + 1]:
                        continue
                    part = clip_height(triangle, levels[k], True)
                    if len(part) < 3:
                        continue
                    part = clip_height(part, levels[k + 1], False)
                    if len(part) < 3:
                        continue
                    geom = Polygon([(v[0], v[1]) for v in part]).intersection(footprint)
                    if not geom.is_empty and geom.area > 0.0001:
                        grouped[k].append(geom)
    bands = []
    patches = []
    for k in range(n):
        geom = unary_union(grouped[k]) if grouped[k] else Polygon()
        parts = list(geom.geoms) if geom.geom_type == "MultiPolygon" else ([geom] if not geom.is_empty else [])
        for ci, part in enumerate(parts):
            if part.area >= 0.05:
                representative = part.representative_point()
                patches.append({"lot_id": lot["id"], "band": k, "component": ci,
                                "area_m2": part.area, "pad_y": levels[k + 1] + 0.025,
                                "apron_m": 0.0,
                                "sample_xz": [representative.x, representative.y],
                                "polygon": [[round(x, 4), round(z, 4)] for x, z in list(part.exterior.coords)[:-1]]})
        bands.append({"index": k, "low_m": levels[k], "high_m": levels[k + 1],
                      "pad_y_m": levels[k + 1] + 0.025, "area_m2": geom.area,
                      "component_count": len(parts),
                      "hole_count": sum(len(part.interiors) for part in parts),
                      "components_area_ge_1m2": sum(part.area >= 1.0 for part in parts),
                      "largest_component_m2": max((part.area for part in parts), default=0.0),
                      "geometry_vertices": sum(len(part.exterior.coords) for part in parts)})
    return {"id": lot["id"], "source_area_m2": footprint.area, "source_vertex_span_m": lot["span_m"],
            "sampled_low_m": float(sampled.min()), "sampled_high_m": float(sampled.max()),
            "guarded_low_m": lo, "guarded_high_m": hi, "guarded_span_m": hi - lo,
            "nominal_pad_levels": n, "max_level_rise_m": (hi - lo) / n,
            "raster_triangles_examined": candidates, "bands": bands,
            "band_area_total_m2": sum(b["area_m2"] for b in bands),
            "coverage_area_error_m2": abs(sum(b["area_m2"] for b in bands) - footprint.area),
            "patches": patches}


if __name__ == "__main__":
    rows = [band_polygons(next(lot for lot in LOTS if lot["id"] == lot_id)) for lot_id in IDS]
    geometry = [patch for row in rows for patch in row.pop("patches")]
    (EVIDENCE / "codex-wp4-terrace-contour-polygons.json").write_text(
        json.dumps({"schema": 1, "complete": True, "patches": geometry}, separators=(",", ":")) + "\n")
    out = {"schema": 1, "complete": True,
           "meaning": "Offline 4 m triangulated height-band contour screen; no runtime pad or wall geometry installed",
           "lots": rows}
    path = EVIDENCE / "codex-wp4-terrace-contour-screen.json"
    path.write_text(json.dumps(out, indent=2) + "\n")
    for row in rows:
        print(row["id"], "levels", row["nominal_pad_levels"],
              "components", [b["component_count"] for b in row["bands"]],
              "area_error", row["coverage_area_error_m2"])
