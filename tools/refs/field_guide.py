"""Build an offline Greenville reference map and matched Godot camera viewer.

Reads only map geometry, public place names and the curated camera list.
Optional --before / --after directories contain renders, never photo originals.
"""
import argparse
import base64
import json
import os
from collections import defaultdict
from pathlib import Path
import struct
from urllib.parse import quote

import numpy as np
from pyproj import Transformer
from shapely import LineString

import city_routes

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GEO = ROOT / "data/geo"
TILE = 256
ROAD_CLASSES = ("primary", "secondary", "tertiary", "residential", "living_street", "unclassified")


def read(file):
    return json.loads(file.read_text(encoding="utf-8"))


def basis(x, z):
    u, v = x / 10000, z / 10000
    return np.stack([u*0+1, u, v, u*u, u*v, v*v, u**3, u*u*v, u*v*v, v**3], axis=-1)


def geo_coefficients(projection, vertices):
    """Fit the small Greenville grid to a browser-friendly inverse projection."""
    geo = Transformer.from_crs(projection, "EPSG:4326", always_xy=True)

    def latlon(x, z):
        return np.stack(geo.transform(x, -z)[::-1], axis=-1)

    x, z = np.meshgrid(np.linspace(-10000, 10000, 43), np.linspace(-16500, 8000, 43))
    x, z = x.ravel(), z.ravel()
    coeff = np.linalg.lstsq(basis(x, z), latlon(x, z), rcond=None)[0]
    x, z = np.asarray(vertices).T
    error = (basis(x, z) @ coeff - latlon(x, z)) * [111000, 91450]
    if np.linalg.norm(error, axis=1).max() >= .01:
        raise ValueError("Projection no longer accurate to a centimetre on mapped roads")
    return coeff.T.tolist()


def outlines(projection):
    """County outlines only, without attributes. Half-metre coordinates grouped by tile."""
    local = Transformer.from_crs("EPSG:4326", projection, always_xy=True)
    tiles = defaultdict(bytearray)
    count = 0
    for f in read(GEO / "buildings.geojson")["features"]:
        g = f["geometry"]
        if not g or f["properties"].get("source") == "city":
            continue
        for poly in g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]:
            if g["type"] not in ("Polygon", "MultiPolygon") or not poly or len(poly[0]) < 4:
                continue
            lon, lat = np.asarray(poly[0])[:, :2].T
            x, y = local.transform(lon, lat)
            coords = np.column_stack((x, -y))
            if np.array_equal(coords[0], coords[-1]):
                coords = coords[:-1]
            if len(coords) > 9:
                coords = np.asarray(LineString(np.vstack((coords, coords[0]))).simplify(.7).coords)[:-1]
            if len(coords) < 3:
                continue
            i, j = (coords.mean(axis=0) // TILE).astype(int)
            offsets = np.rint((coords - [i*TILE, j*TILE]) * 2).astype("<i2")
            block = tiles[f"{i},{j}"]
            block.extend(struct.pack("<H", len(coords)))
            block.extend(offsets.tobytes())
            count += 1
    print(f"Included {count:,} county footprints")
    return {key: base64.b64encode(b).decode() for key, b in tiles.items()}


def flat(points):
    return [round(v, 1) for p in points for v in p]


def map_data(with_buildings, walks):
    projection = read(GEO / "frame.json")["projection"]
    world = read(city_routes.DATA / "world.json")
    roads = [r for r in world["roads"] if len(r["pts"]) > 1 and r["class"] not in ("cycleway", "pedestrian")]
    roads.extend({"name": name, "class": "footway", "pts": path}
                 for name, lines in walks.items() for path in lines)
    names = sorted({r["name"] for r in roads if r.get("name")})
    ids = {name: i for i, name in enumerate(names)}
    classes = {name: i for i, name in enumerate(ROAD_CLASSES)}
    lines = [[ids.get(r.get("name"), -1), classes.get(r["class"], 6), *flat(r["pts"])] for r in roads]
    places = [[e["name"], e["kind"], *e["xz"]] for e in read(city_routes.DATA / "search_index.json")["entries"]
              if e["kind"] in ("neighborhood", "landmark", "park", "business")]

    def simplify(key, tolerance):
        return [flat(LineString(line).simplify(tolerance).coords) for line in world[key] if len(line) > 1]

    return dict(names=names, roads=lines, places=places,
                proj=geo_coefficients(projection, [p for r in roads for p in r["pts"]]),
                parks=simplify("parks", 2), water=simplify("water", 1.5), river=simplify("river", 1),
                trail=simplify("trail", .65), tile=TILE,
                outlines=outlines(projection) if with_buildings else {})


def capture(folder, name, parent, embed):
    if folder:
        for pattern in ("look_{}.png", "route_{}.jpg"):
            file = folder / pattern.format(name)
            if file.is_file():
                if embed:
                    mime = "png" if file.suffix == ".png" else "jpeg"
                    image = base64.b64encode(file.read_bytes()).decode("ascii")
                    return f"data:image/{mime};base64,{image}"
                return quote(os.path.relpath(file, parent))
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "build/greenville-reference-study/reference-finder.html")
    parser.add_argument("--before", type=Path)
    parser.add_argument("--after", type=Path)
    parser.add_argument("--embed", action="store_true",
                        help="include game captures in the HTML so it can move independently of the image folders")
    parser.add_argument("--no-buildings", action="store_true", help="skip the local county extract")
    args = parser.parse_args()
    catalog = read(HERE / "city_routes.json")
    city_routes.check(catalog)
    for view in catalog["views"]:
        view["look"] = city_routes.look(view)
        for side in ("before", "after"):
            view[side] = capture(getattr(args, side), view["id"], args.out.parent, args.embed)
    use_outlines = not args.no_buildings and (GEO / "buildings.geojson").is_file()
    catalog.update(map_data(use_outlines, catalog.get("walks", {})))
    for name, feature in catalog.get("features", {}).items():
        catalog["places"].append([name, "landmark", *feature["xz"]])
    data = json.dumps(catalog, separators=(",", ":"), ensure_ascii=False).replace("<", r"\u003c")
    template = (HERE / "field_guide.html").read_text(encoding="utf-8")
    # Keep the viewer self-contained when it is opened from disk.
    page = template.replace("/* LOCAL_PHOTO */", (HERE / "photo_location.js").read_text(encoding="utf-8"))
    page = page.replace("/* LOCAL_MAP */ null", data)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(page, encoding="utf-8")
    pairs = sum(1 for v in catalog["views"] if v["before"] and v["after"])
    print(f"{len(catalog['names']):,} streets, {len(catalog['views'])} views, {pairs} pairs · {args.out}")


if __name__ == "__main__":
    main()
