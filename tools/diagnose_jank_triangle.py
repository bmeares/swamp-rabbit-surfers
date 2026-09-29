"""Classify frozen physical jank against Terrain3D's raster triangle surface."""

import hashlib
import json
import math
import sys
import zlib
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np


def triangle_height(grid, meta, x, z):
    u = (x - meta["top_left_x_m"]) / meta["px_m"]
    v = (z - meta["top_left_z_m"]) / meta["px_m"]
    i = min(max(math.floor(u), 0), meta["width"] - 2)
    j = min(max(math.floor(v), 0), meta["height"] - 2)
    fu, fv = u - i, v - j
    nw, ne = float(grid[j, i]), float(grid[j, i + 1])
    sw, se = float(grid[j + 1, i]), float(grid[j + 1, i + 1])
    if fu >= fv:
        return nw * (1 - fu) + ne * (fu - fv) + se * fv
    return nw * (1 - fv) + sw * (fv - fu) + se * fu


def main():
    source, output = map(Path, sys.argv[1:3])
    project = Path(__file__).resolve().parent.parent
    meta = json.loads((project / "game/data/heightmap_4m.json").read_text())
    raster_file = project / "game/data/heightmap_4m.bin"
    grid = np.frombuffer(zlib.decompress(raster_file.read_bytes()), dtype="<f2").reshape(
        meta["height"], meta["width"]
    )
    source_data = json.loads(source.read_text())
    summary = {
        "schema": 1,
        "complete": False,
        "scope": "classification of frozen outside-Falls retest2 physical offenders",
        "source_report": str(source),
        "source_report_md5": hashlib.md5(source.read_bytes()).hexdigest(),
        "heightmap_sha256": hashlib.sha256(raster_file.read_bytes()).hexdigest(),
        "source_counts": source_data["counts"],
        "terrain_triangle_match": {},
        "other_high": [],
        "non_north_missing_clusters": [],
        "corner_crossing_pose": {
            "role": "steep_corner_close",
            "lot": "box_(-1, 0)_2",
            "eye_xyz": [-86, 12.2, 52],
            "target_xyz": [-110, 12, 35],
            "fov_deg": 65,
            "before_image": "evidence/codex-wp4-foundation-before-10pose/foundation_steep_corner_close.png",
            "note": "Fable classified the broken brick and stair slabs here as WP0 road/sidewalk, separately from foundation.",
        },
    }
    points = source_data["points"]
    for kind in ("fall_through", "high_collider"):
        candidates = [p for p in points if p["retest_result"] == kind]
        terrain = [p for p in candidates if p["collider"].endswith("/Terrain/Terrain3D")]
        residuals = [
            abs(triangle_height(grid, meta, p["x"], p["z"]) - p["collider_y"])
            for p in terrain
        ]
        summary["terrain_triangle_match"][kind] = {
            "all_persistent": len(candidates),
            "terrain3d_contacts": len(terrain),
            "match_within_0_05m": sum(r <= 0.05 for r in residuals),
            "max_residual_m": max(residuals, default=0),
            "median_residual_m": float(np.median(residuals)) if residuals else 0,
            "representative": [
                {
                    "id": p["id"], "x": p["x"], "z": p["z"],
                    "drawn_y": p["expected_y"], "collider_y": p["collider_y"],
                    "triangle_y": triangle_height(grid, meta, p["x"], p["z"]),
                }
                for p in terrain[:4]
            ],
        }
        if kind == "high_collider":
            summary["other_high"] = [p for p in candidates if p not in terrain]
    missing = [
        p for p in points
        if p["retest_result"] == "missing_collider" and p["z"] >= meta["top_left_z_m"]
    ]
    groups = defaultdict(list)
    for p in missing:
        key = (p["type"], p["id"].split("_")[1 if p["type"] == "park" else 0])
        groups[key].append(p)
    for (kind, ident), rows in sorted(groups.items(), key=lambda item: -len(item[1])):
        predicted = [triangle_height(grid, meta, p["x"], p["z"]) for p in rows]
        summary["non_north_missing_clusters"].append({
            "kind": kind,
            "source_id": ident,
            "count": len(rows),
            "x_bounds": [min(p["x"] for p in rows), max(p["x"] for p in rows)],
            "z_bounds": [min(p["z"] for p in rows), max(p["z"] for p in rows)],
            "triangle_minus_drawn_bounds_m": [
                min(h - p["expected_y"] for h, p in zip(predicted, rows)),
                max(h - p["expected_y"] for h, p in zip(predicted, rows)),
            ],
            "first_point": rows[0],
        })
    output.write_text(json.dumps(summary, indent=2) + "\n")
    print("triangle matches:", {
        k: v["match_within_0_05m"] for k, v in summary["terrain_triangle_match"].items()
    })
    print("other high:", len(summary["other_high"]), "remaining non-north missing:", len(missing))


if __name__ == "__main__":
    main()
