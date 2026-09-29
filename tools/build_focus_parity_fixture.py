#!/usr/bin/env python3
"""Generate independent Shapely expectations for the Godot focus lookup guard."""
import argparse
import json
import random
import sys
from pathlib import Path

from shapely.geometry import MultiPolygon, Point, Polygon, shape

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "osm"))
import focus  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    payload = json.loads((ROOT / "game" / "data" / "focus.json").read_text())
    source = json.loads((ROOT / "data" / "geo" / "focus.geojson").read_text())
    exported = MultiPolygon([Polygon(p["outer"], p["holes"]) for p in payload["polygons"]])
    geographic = focus.project_geom(shape(source["features"][0]["geometry"]))
    assert exported.is_valid and geographic.is_valid
    rng = random.Random(20260927)
    points = [(rng.uniform(-16000, 16000), rng.uniform(-16000, 16000), "random") for _ in range(50000)]
    edges = 0
    for polygon in payload["polygons"]:
        for ring in [polygon["outer"], *polygon["holes"]]:
            for a, b in zip(ring, ring[1:] + ring[:1]):
                dx, dz = b[0] - a[0], b[1] - a[1]
                length = (dx * dx + dz * dz) ** 0.5
                if length < 1e-8:
                    continue
                mid_x, mid_z = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
                nx, nz = -dz / length, dx / length
                points.extend([
                    (mid_x + nx * 0.5, mid_z + nz * 0.5, "edge_plus_50cm"),
                    (mid_x - nx * 0.5, mid_z - nz * 0.5, "edge_minus_50cm"),
                    (a[0], a[1], "vertex"),
                ])
                edges += 1
        for hole in polygon["holes"]:
            q = Polygon(hole).representative_point()
            points.append((q.x, q.y, "hole_interior"))
    rows = []
    for x, z, tag in points:
        p = Point(x, z)
        rows.append([x, z, int(exported.covers(p)), exported.boundary.distance(p),
                     int(geographic.covers(p)), geographic.boundary.distance(p), tag])
    output = {"schema": 1, "seed": 20260927, "random_points": 50000,
              "boundary_edges": edges, "rows": rows}
    Path(args.out).write_text(json.dumps(output, separators=(",", ":")))
    print(f"FOCUS_FIXTURE rows={len(rows)} edges={edges} exported_valid={exported.is_valid} source_valid={geographic.is_valid}")


if __name__ == "__main__":
    main()
