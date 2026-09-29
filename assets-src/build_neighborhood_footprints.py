#!/usr/bin/env python3
"""Home footprints the shipped game/data/buildings.json lacks, for the neighbourhoods whose homes are finished by hand.

Reads the county footprints (data/geo/buildings.geojson), keeps those whose centroid is inside the neighbourhood's
places.json polygon(s) and that no footprint already in game/data/buildings.json covers (>30 % overlap), and writes
game/data/content/nb_footprints.json: {KEY: [{"p": [[x, z], ...], "h": height_m | null}, ...]} in game metres
(data/geo/frame.json TM, x east, z south). world_builder._nb_homes() places house kits on them.

Run: python3 assets-src/build_neighborhood_footprints.py   (needs pyproj + shapely)
"""
import json
from pathlib import Path

from pyproj import Transformer
from shapely import STRtree
from shapely.geometry import Point, Polygon

ROOT = Path(__file__).resolve().parents[1]
KEYS = ["HAYNIE-SIRRINE", "ALTA VISTA"]
FRAME = "+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m"


def main():
    tr = Transformer.from_crs("EPSG:4326", FRAME, always_xy=True)
    places = json.loads((ROOT / "game/data/places.json").read_text())
    rings = {k: [Polygon(r) for n in places["neighborhoods"] if n["key"] == k for r in n["rings"]] for k in KEYS}
    osm = []
    for line in (ROOT / "game/data/buildings.json").read_text().splitlines():
        if line.strip():
            b = json.loads(line)
            if len(b["pts"]) >= 3:
                osm.append(Polygon(b["pts"]).buffer(0))
    tree = STRtree(osm)
    out = {k: [] for k in KEYS}
    feats = json.loads((ROOT / "data/geo/buildings.geojson").read_text())["features"]
    for f in feats:
        g = f["geometry"]
        for poly in ([g["coordinates"]] if g["type"] == "Polygon" else g["coordinates"]):
            ext = poly[0][:-1] if poly[0][0] == poly[0][-1] else poly[0]
            if len(ext) < 3:
                continue
            pts = []
            for lon, lat, *_ in ext:
                e, n = tr.transform(lon, lat)
                pts.append((round(e, 1), round(-n, 1)))
            p = Polygon(pts).buffer(0)
            if p.is_empty:
                continue
            c = p.centroid
            for k in KEYS:
                if any(r.contains(c) for r in rings[k]):
                    if any(osm[i].intersection(p).area > 0.3 * min(p.area, osm[i].area) for i in tree.query(p)):
                        break
                    h = f["properties"].get("height_ft")
                    out[k].append({"p": [list(q) for q in pts], "h": round(h * 0.3048, 1) if h else None})
                    break
    dest = ROOT / "game/data/content/nb_footprints.json"
    dest.write_text(json.dumps(out, separators=(",", ":")))
    print({k: len(v) for k, v in out.items()}, dest)


if __name__ == "__main__":
    main()
