#!/usr/bin/env python3
"""Targeted v3 focus/export guard; no Godot or regenerated art required."""
import json
import os
import sys

from shapely.geometry import LineString, Point, Polygon, MultiPolygon, shape
from shapely.prepared import prep

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(ROOT, "tools/osm"))
import focus


def main():
    m, payload = focus.build()
    assert m.is_valid and m.area > 1e8
    geographic = json.load(open(os.path.join(ROOT, "data/geo/focus.geojson")))["features"][0]
    assert geographic["properties"]["coordinate_system"] == "EPSG:4326"
    lon_min, lat_min, lon_max, lat_max = shape(geographic["geometry"]).bounds
    assert -83 < lon_min < lon_max < -82 and 34 < lat_min < lat_max < 36
    assert focus.project_geom(shape(geographic["geometry"])).symmetric_difference(m).area < 1
    restored = MultiPolygon([Polygon(p["outer"], p["holes"]) for p in payload["polygons"]])
    assert restored.is_valid and m.symmetric_difference(restored).area < 5000
    city = next(f for f in focus.features("boundaries") if f["properties"].get("kind") == "city_limits")
    tr = next(f for f in focus.features("boundaries") if f["properties"].get("name") == "Travelers Rest")
    paris = next(f for f in focus.features("parks") if f["properties"].get("name") == "Paris Mountain State Park")
    for feat in (city, tr, paris):
        g = focus.project_geom(shape(feat["geometry"]))
        assert m.covers(g.representative_point()), feat["properties"].get("name")
        assert g.difference(m).area < 2000, feat["properties"].get("name")
    for name, lon, lat in (("Liberty Bridge", -82.40113, 34.84545), ("KGMU", -82.35, 34.8483),
                           ("Furman tower", -82.439893, 34.92782), ("Travelers Rest", -82.443, 34.967)):
        assert m.covers(focus._point(lon, lat)), name
    assert not m.covers(focus._point(-82.27, 34.9))
    # A northbound SRT segment outside town and city verifies both corridor
    # sides, with a 2 m allowance for the polygon export's simplification.
    line = next(f for f in focus.features("srt_segments") if f["properties"].get("name") == "Greenville County I Green Line")
    line = focus.project_geom(shape(line["geometry"]))
    q = line.interpolate(0.6, normalized=True)
    a, b = line.interpolate(0.599, normalized=True), line.interpolate(0.601, normalized=True)
    dx, dy = b.x - a.x, b.y - a.y
    length = (dx * dx + dy * dy) ** 0.5
    nx, ny = -dy / length, dx / length
    for sign in (-1, 1):
        assert m.covers(Point(q.x + sign * 498 * nx, q.y + sign * 498 * ny))
        assert not m.covers(Point(q.x + sign * 510 * nx, q.y + sign * 510 * ny))
    print("source focus", round(m.area / 1e6, 2), "km2", len(payload["polygons"]), "polygons")
    path = os.path.join(ROOT, "game/data/world.json")
    world = json.load(open(path))
    if "focus" not in world:
        print("exported world focus pending converter regeneration")
        return
    assert world["focus"] == json.load(open(os.path.join(ROOT, "game/data/focus.json")))
    covered = prep(m.buffer(0.2))
    for key in ("roads", "trail", "sidewalks"):
        for item in world.get(key, []):
            pts = item["pts"] if isinstance(item, dict) else item
            assert all(covered.covers(Point(p)) for p in pts), key
    for key in ("lamps", "signals"):
        assert all(covered.covers(Point(p)) for p in world.get(key, [])), key
    for key in ("buildings",):
        count = 0
        for line in open(os.path.join(ROOT, "game/data/buildings.json")):
            b = json.loads(line)
            assert all(covered.covers(Point(p)) for p in b["pts"]), key
            count += 1
        print(key, count)
    idx = json.load(open(os.path.join(ROOT, "game/data/search_index.json")))
    assert all(m.covers(Point(e["xz"])) for e in idx["entries"])
    assert all(e["source"] and e["name"] for e in idx["entries"])
    assert any(e["kind"] == "address" and e["name"].startswith("205 Cedar Lane") for e in idx["entries"])
    print("export focus", {k: len(world.get(k, [])) for k in ("roads", "trail", "sidewalks", "lamps", "signals")})
    print("search", {k: sum(e["kind"] == k for e in idx["entries"]) for k in sorted({e["kind"] for e in idx["entries"]})})


if __name__ == "__main__":
    main()
