#!/usr/bin/env python3
"""Read-only interim-snapshot downtown footprint/carriageway overlap census."""
import argparse
import json
import math
from pathlib import Path

from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

WIDTH = {"motorway": 14, "trunk": 12, "primary": 10, "secondary": 9,
         "tertiary": 8, "residential": 6, "unclassified": 6,
         "living_street": 5, "pedestrian": 4, "cycleway": 3}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--game", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    game = args.game
    world = json.loads((game / "data/world.json").read_text())
    catalog = json.loads((game / "assets/v2/downtown/downtown_catalog.json").read_text())
    # Falls Park center from the actual landmark, not a guessed origin.
    falls = next(x for x in json.loads((game / "data/landmarks.json").read_text())
                 if x["id"] == "falls_park")
    center = (falls["x"], falls["z"])
    roads = []
    for i, road in enumerate(world["roads"]):
        pts = road["pts"]
        if len(pts) < 2 or min(math.dist(center, q) for q in pts) > 450:
            continue
        try:
            geom = LineString(pts).buffer(WIDTH.get(road["class"], 6) / 2)
        except ValueError:
            continue
        roads.append((i, road.get("name", ""), road["class"], geom))
    sidewalks = []
    for i, pts in enumerate(world["sidewalks"]):
        if len(pts) < 2 or min(math.dist(center, q) for q in pts) > 450:
            continue
        try:
            sidewalks.append((i, LineString(pts).buffer(0.75)))
        except ValueError:
            continue
    rows = []
    for b in catalog["buildings"]:
        x, _, z = b["position"]
        if math.dist(center, (x, z)) > 400:
            continue
        rings = []
        for ring in b["footprint"]:
            if len(ring) < 3:
                continue
            poly = Polygon(ring)
            if not poly.is_valid:
                poly = poly.buffer(0)
            if poly.area > 0.01:
                rings.append(poly)
        if not rings:
            continue
        fp = unary_union(rings)
        hits = [{"index": i, "street": name, "class": cls,
                 "overlap_m2": round(fp.intersection(geom).area, 3)}
                for i, name, cls, geom in roads if fp.intersects(geom)]
        hits = [h for h in hits if h["overlap_m2"] > 0.5]
        walks = [{"index": i, "overlap_m2": round(fp.intersection(geom).area, 3)}
                 for i, geom in sidewalks if fp.intersects(geom)]
        walks = [h for h in walks if h["overlap_m2"] > 0.5]
        if not hits and not walks:
            continue
        rows.append({"slug": b["slug"], "kind": b["kind"], "position": b["position"],
                     "height_m": b["height_m"], "tile": b["tile"],
                     "under_landmark": b["under_landmark"],
                     "carriageway": sorted(hits, key=lambda x: -x["overlap_m2"]),
                     "sidewalk": sorted(walks, key=lambda x: -x["overlap_m2"])})
    rows.sort(key=lambda x: -max([h["overlap_m2"] for h in x["carriageway"]] or [0]))
    result = {"falls_center": center, "candidate_count": len(rows), "candidates": rows}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2))
    print(f"P19_STATIC candidates={len(rows)} carriageway={sum(bool(r['carriageway']) for r in rows)}")
    for r in rows[:20]:
        print(r["slug"], r["kind"], r["position"], r["height_m"], r["carriageway"][:2], r["sidewalk"][:2])


if __name__ == "__main__":
    main()
