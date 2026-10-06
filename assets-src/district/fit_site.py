#!/usr/bin/env python3
"""b36 DISTRICT: fit the Falls Park Conference District site to the game world.

Reads the shipped world data (read only) and writes game/district/district_site.json:
  site_ring      the parcel: the block bounded by Falls St, Vivian St, Calvin St and E Camperdown Way (centre lines,
                 inset to the back of the sidewalk), world xz metres
  acres          its area
  lots           the surface parking polygons (data/parking_lots.json) whose centroid is inside the parcel
  old_buildings  the OSM footprints inside the parcel (the low buildings the plan clears), with a height
  lamps          the OSM lot lamps inside the parcel (not the street lamps on its kerbs)
  webster        Webster St's centre line through the block (it stays a street; the skybridge crosses it)

Real-world references (docs/CHECKPOINT-b36-district.md): WSPA 7News (the block bounded by Falls, Calvin and Vivian
streets; six acres), FOX Carolina 2026-09-23 (Falls St and E Camperdown Way, skybridge, 1,200+ space garage),
City of Greenville project page (the six-acre programme). The massing itself is authored in game/district/district.json.

Run from the repo root:  python3 assets-src/district/fit_site.py
"""
import json
import os
import sys

from shapely.geometry import LineString, Point, Polygon

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GAME = os.path.join(ROOT, "game")

# The block's street centre lines, walked clockwise from Falls St x Vivian St (game/data/world.json road points).
BLOCK = [(165.9, -129.7), (147.1, -78.5), (140.4, -60.2), (134.7, -44.7), (133.1, -40.3), (131.7, -35.0),
         (131.3, -29.8), (134.6, -15.1), (140.0, 3.0), (145.2, 21.1), (157.5, 63.1), (159.5, 69.9), (165.2, 85.3),
         (173.0, 94.1), (181.1, 99.5), (187.2, 103.5), (196.4, 108.6), (209.5, 114.5), (222.2, 119.5), (229.2, 121.7),
         (233.7, 123.0), (239.4, 125.2), (242.1, 119.1), (250.8, 99.9), (260.5, 78.6), (268.6, 60.7), (271.6, 50.5),
         (273.3, 35.0), (275.7, 12.0), (278.6, -14.5), (280.0, -27.9), (298.2, -78.8), (280.0, -85.8), (263.4, -92.2),
         (245.5, -99.1), (231.7, -104.4), (224.0, -107.4), (215.3, -110.7), (173.0, -127.0)]
INSET_M = 6.0  # half a two-lane street (~4 m) plus a 2 m verge; the 4-6 m sidewalks stay the city's


def main():
    block = Polygon(BLOCK)
    site = block.buffer(-INSET_M, join_style=2).simplify(0.6)
    ring = [[round(x, 1), round(z, 1)] for x, z in list(site.exterior.coords)[:-1]]
    acres = site.area / 4046.86
    world = json.load(open(os.path.join(GAME, "data/world.json")))
    lots_in = []
    for i, lot in enumerate(json.load(open(os.path.join(GAME, "data/parking_lots.json")))):
        r = lot["ring"]
        if len(r) < 3:
            continue
        p = Polygon(r)
        if lot["k"] != "garage" and site.contains(p.centroid):
            lots_in.append({"src": i, "k": lot["k"], "ring": [[round(x, 1), round(z, 1)] for x, z in r],
                            "area_m2": round(p.area)})
    old = []
    for line in open(os.path.join(GAME, "data/buildings.json")):
        line = line.strip()
        if not line:
            continue
        try:
            b = json.loads(line)
        except ValueError:
            continue
        pts = b.get("pts") or []
        if len(pts) < 3 or not isinstance(pts[0], list):
            continue
        p = Polygon(pts)
        if site.contains(p.centroid):
            h = b.get("height") or (float(b["levels"]) * 3.4 if b.get("levels") else 7.5)
            old.append({"id": "old_%d" % len(old), "pts": [[round(x, 1), round(z, 1)] for x, z in pts],
                        "height_m": round(float(h), 1), "type": b.get("type", "yes"), "area_m2": round(p.area)})
    core = site.buffer(-2.0)
    lamps = [[round(x, 1), round(z, 1)] for x, z in world["lamps"] if core.contains(Point(x, z))]
    web = None
    for r in world["roads"]:
        if r.get("name") == "Webster Street" and len(r["pts"]) >= 2 and LineString(r["pts"]).intersects(site):
            seg = LineString(r["pts"]).intersection(site)
            web = [[round(x, 1), round(z, 1)] for x, z in seg.coords] if seg.geom_type == "LineString" else None
    out = {
        "version": 1,
        "coordinate_system": "world_xz_m",
        "generated_by": "assets-src/district/fit_site.py",
        "source": "game/data/world.json roads + lamps, game/data/parking_lots.json, game/data/buildings.json",
        "block_centre_lines": [[x, z] for x, z in BLOCK],
        "site_ring": ring,
        "acres": round(acres, 2),
        "block_acres": round(block.area / 4046.86, 2),
        "lots": lots_in,
        "lot_area_m2": sum(l["area_m2"] for l in lots_in),
        "old_buildings": old,
        "lamps": lamps,
        "webster": web,
    }
    path = os.path.join(GAME, "district/district_site.json")
    with open(path, "w") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    print("site %.2f acres (block %.2f), %d lots %d m2, %d old buildings, %d lamps -> %s" % (
        acres, out["block_acres"], len(lots_in), out["lot_area_m2"], len(old), len(lamps), path))
    return 0


if __name__ == "__main__":
    sys.exit(main())
