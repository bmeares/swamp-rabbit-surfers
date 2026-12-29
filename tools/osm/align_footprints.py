#!/usr/bin/env python3
"""Align a legacy corridor footprint catalog with the 1:1 road survey.

For workspaces that kept the hand-selected v1 building list after the roads
and terrain moved to v2. A fresh 1:1 catalog has no compressed lots to move.
Run from the repository root, before generating residential and retail infill.
"""

import argparse
import json
import tempfile
from pathlib import Path

import shapely as geo
from pyproj import Transformer

import osm_to_world as osm

HERE = Path(osm.__file__).parent
GAME = HERE.parents[1] / "game/data"
GEO = HERE.parents[1] / "data/geo"
# Greenville County, PLN_BUILD_P. Only resolve ambiguous building=yes lots.
# https://www.gcgis.org/website/Docs/databasedesign_dist.pdf#page=37
USES = {810: "commercial", 811: "apartments", 812: "house", 813: "school",
        814: "parking", 815: "shed", 816: "construction", 818: "church"}


def key(points):
    return tuple(map(tuple, points))


def survey():
    """Index entire v1 rings, retaining OSM order and directed geometry."""
    entries = json.loads((HERE / "cache/overpass_v2.json").read_text())["elements"]
    shapes = {}
    previous = osm.SCALE_1TO1
    try:
        for way in entries:
            if way["type"] != "way" or "building" not in way.get("tags", {}):
                continue
            ring = way.get("geometry", [])[:-1]
            if len(ring) < 3:
                continue
            z = -(sum(p["lat"] for p in ring) / len(ring) - osm.LAT0) * osm.M_LAT
            if z >= osm.BANDS[0][0]:
                continue  # only the former north-south compression bands
            osm.SCALE_1TO1 = False
            legacy = key(osm.project_shape(ring))
            osm.SCALE_1TO1 = True
            projected = osm.project_shape(ring)
            if legacy in shapes and shapes[legacy][0] != projected:
                raise ValueError(f"Conflicting legacy footprint at {legacy[0]}")
            shapes[legacy] = projected, way["id"]
    finally:
        osm.SCALE_1TO1 = previous
    return shapes


def county_index():
    features = [b for b in json.loads((GEO / "buildings.geojson").read_text())["features"]
                if b["properties"].get("source") == "county"]
    tr = Transformer.from_crs(4326, json.loads((GEO / "frame.json").read_text())["projection"], always_xy=True)

    def project(lon, lat):
        x, y = tr.transform(lon, lat)
        return x, -y

    polygons = geo.force_2d([geo.geometry.shape(b["geometry"]) for b in features])
    shapes = geo.transform(polygons, project, interleaved=False)
    return geo.STRtree(shapes), [b["properties"] for b in features]


def align(records, footprints):
    changed = {}
    for i, building in enumerate(records):
        match = footprints.get(key(building["pts"]))
        if match is None:
            continue
        points, way = match
        shape = geo.Polygon(points)
        if not shape.is_valid or shape.area <= 0:
            raise ValueError(f"Check the reprojected ring for way {way}")
        changed[i] = way
        building["pts"] = points
        building["src"] = f"osm/way/{way}"
    if not changed:
        return changed
    tree, props = county_index()
    # An OSM outline and a county parcel can cover different wings. Require
    # a single strong match in both directions for height and use.
    for i in changed:
        building = records[i]
        shape = geo.Polygon(building["pts"])
        matches = []
        for j in tree.query(shape.centroid, predicate="within"):
            polygon = tree.geometries[j]
            if polygon.is_valid and shape.intersection(polygon).area >= .7 * max(shape.area, polygon.area):
                matches.append(j)
        if len(matches) == 1:
            j = matches[0]
            use = props[j].get("feat_code")
            if use in USES and building.get("type") == "yes":
                building["type"] = USES[use]
            height = (props[j].get("height_ft") or 0) * .3048
            if 1.8 <= height <= 80 and not (building.get("height") or building.get("levels")):
                building["height"] = round(height, 2)
    return changed


def verify_ids(records, footprints, visits):
    """A moved house keeps its serial only on its own full, uncompressed ring."""
    projected = {f"osm/way/{way}": key(points) for points, way in footprints.values()}
    seen = set()
    for i, building in enumerate(records):
        source = building.get("src") or ""
        if not source.startswith("osm/way/"):
            continue
        if source in seen:
            raise ValueError(f"Duplicate building ID {source} at lot {i}")
        if projected.get(source) != key(building["pts"]):
            raise ValueError(f"Lot {i} no longer matches the 1:1 ring for {source}")
        seen.add(source)
    if visits:
        doors = [row[2] for row in json.loads(visits.read_text()) if len(row) > 2]
        if len(set(doors)) != len(doors):
            raise ValueError(f"Two visit serials share a building ID in {visits}")
        missing = set(doors).difference(seen)
        if missing:
            raise ValueError(f"Missing {len(missing)} original visit lots, including {min(missing)}")
        print(f"{len(doors)} visit IDs match their original ways")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--data", type=Path, default=GAME, help="Directory with world.json and the two footprint files")
    parser.add_argument("--visits", type=Path, help="Also verify migrated visit IDs against this door catalog")
    parser.add_argument("--report", type=Path, help="Save the old and new locations of matched OSM ways")
    args = parser.parse_args()
    if not json.loads((args.data / "world.json").read_text()).get("scale_1to1"):
        parser.error("The road map is still using v1 compression")
    source = args.data / "buildings.json"
    binary = source.with_suffix(".bin")
    records = [json.loads(s) for s in source.read_text().splitlines() if s.strip()]
    old = [r["pts"] for r in records]
    footprints = survey()
    changed = align(records, footprints)
    verify_ids(records, footprints, args.visits)
    if args.report:
        report = [{"index": i, "way": way, "old": old[i], "new": records[i]["pts"]}
                  for i, way in changed.items()]
        args.report.write_text(json.dumps(report, separators=(",", ":")) + "\n")
    if changed and not args.write:
        raise SystemExit(f"{len(changed)} compressed buildings. Run align_footprints.py --write.")
    with tempfile.TemporaryDirectory(dir=args.data if args.write else None) as tmp:
        output = Path(tmp) / source.name
        osm.BLD_OUT = str(output)
        osm.write_buildings(records)
        packed = output.with_suffix(".bin")
        if changed:
            output.replace(source)
            packed.replace(binary)
        elif not binary.exists() or packed.read_bytes() != binary.read_bytes():
            if not args.write:
                raise SystemExit("Footprint source and packed data differ. Run align_footprints.py --write.")
            packed.replace(binary)
    print(f"{len(records)} lots, {len(changed)} aligned to the 1:1 road map")


if __name__ == "__main__":
    main()
