"""Recover homes on mapped streets near the Swamp Rabbit Café.

Use the county building outlines for gaps in the city's OSM coverage.
No parcel ownership, addresses, photographs or individual records are
embedded. The house style itself is chosen by the game at build time.

Run with python3 tools/bake_mill_village.py --write from the project root.
"""
import argparse
import json
from collections import Counter
from pathlib import Path

from pyproj import Transformer
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

GEO = Path("data/geo")
DATA = Path("game/data")
OUT = DATA / "content" / "mill_village.json"


def bake():
    city = json.loads((DATA / "world.json").read_text())
    region = json.loads((DATA / "focus.json").read_text())
    cafe = next(l for l in json.loads((DATA / "landmarks.json").read_text())
                if l["id"] == "swamp_rabbit_cafe")
    hub = Point(cafe["x"], cafe["z"])
    focus = unary_union([Polygon(l["outer"], l.get("holes", [])).buffer(0)
                         for l in region["polygons"]])
    survey = json.loads((GEO / "frame.json").read_text())
    project = Transformer.from_crs("EPSG:4326", survey["projection"], always_xy=True)

    def game(point):
        east, north = project.transform(*point[:2])
        return east, -north

    streets = []
    for r in city["roads"]:
        if len(r["pts"]) < 2:
            continue
        line = LineString(r["pts"])
        if line.distance(hub) < 640:
            streets.append((line, r))
    trail = unary_union([LineString(c) for c in city["trail"] if len(c) > 1])

    lots = []
    for feature in json.loads((GEO / "buildings.geojson").read_text())["features"]:
        geom = feature["geometry"]
        if not geom or geom["type"] != "Polygon":
            continue
        # Cheap envelope before performing thousands of projections.
        lon, lat = geom["coordinates"][0][0][:2]
        if abs(cafe["lon"] - lon) > .008 or abs(cafe["lat"] - lat) > .006:
            continue
        height = feature["properties"].get("height_ft")
        if not height or not 8 < height < 31:
            continue
        footprint = Polygon([game(point) for point in geom["coordinates"][0]])
        if not 65 < footprint.area < 252 or not 105 < hub.distance(footprint.centroid) < 530:
            continue
        if not footprint.within(focus) or footprint.distance(trail) < 9:
            continue
        line, street = min(streets, key=lambda row: row[0].distance(footprint.centroid))
        if street["class"] not in ("residential", "living_street", "unclassified", "tertiary"):
            continue
        if not street.get("name") or not 5 < line.distance(footprint) < 24:
            continue
        ring = [[round(x, 2), round(z, 2)] for x, z in footprint.exterior.coords[:-1]]
        lots.append({"street": street["name"], "p": ring})
    # Maintain the same insertion order for the procedural detail pass
    # when the county republishes the same features in a different order.
    return sorted(lots, key=lambda row: (row["street"], row["p"]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    args = parser.parse_args()
    lots = bake()
    print(len(lots), "home candidates on", len(Counter(l["street"] for l in lots)), "streets")
    payload = json.dumps(lots, separators=(",", ":")) + "\n"
    if args.write:
        temp = OUT.with_suffix(".tmp")
        temp.write_text(payload)
        temp.replace(OUT)
    elif OUT.read_text() != payload:
        raise SystemExit("The mill village bake is stale")
