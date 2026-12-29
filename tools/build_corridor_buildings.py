#!/usr/bin/env python3
"""Pack missing county buildings for corridor_buildings.gd. Python, Shapely 2.1+, NumPy, pyproj.

County GIS building FEAT_CODE, BASEELEV and BUILDHGT definitions:
https://www.gcgis.org/website/Docs/databasedesign_dist.pdf#page=37
Frontage references (proportions and materials only):
https://gpats.org/documents/2022-09-DRAFT-LaurensRoad_compressed02.pdf#page=51
https://qbtei.com/cms/uploads/taylors-square-%28greenville-sc%29.pdf
"""
from collections import Counter, defaultdict
from pathlib import Path
import argparse
import json
import math
import struct
import zlib

import numpy as np
import shapely as geo
from osm.focus import features, TM

GAME = Path(__file__).resolve().parents[1] / "game"
OUTPUT = GAME / "data/corridor_buildings.bin"
WIDTH = dict(motorway=14, trunk=12, primary=10, secondary=9, tertiary=8,
             residential=6, unclassified=6, living_street=5, pedestrian=4, cycleway=3)
# Ordered like corridor_fronts.gdshaderinc. Wall colors also select brick,
# cool curtain wall or painted block in building.gdshader and foot.gd.
PALETTE = {
    "strip": ("d6b98e", "c37958", "e2c7a1", "b9634a", "ede4d1"),
    "works": ("abb1ac", "bbb8b0", "aaa39a", "cac8c1"),
    "office": ("879ba9", "a1b5bc", "748e99", "a9b5ba"),
    "flats": ("cc815c", "d4b78c", "af5d45", "e6cbab"),
    "school": ("b95d40", "d39e74", "ab5947"),
    "church": ("e2c597", "b75b45", "ce835b"),
}
TYPES = {810: "business", 811: "flats", 813: "school", 818: "church"}


def read(name):
    return json.loads((GAME / "data" / (name + ".json")).read_text())


def layer(name, accept=lambda p: True):
    def project(x, y):
        e, n = TM.transform(x, y)
        return e, -n
    records = [f for f in features(name) if accept(f["properties"])]
    shapes = geo.from_geojson([json.dumps(f["geometry"]) for f in records])
    return geo.transform(shapes, project, interleaved=False), [f["properties"] for f in records]


def road_widths(roads):
    # Same class and decimetre endpoint key as osm/arterial_paint.py.
    two_way = read("../world/arterial_paint").get("two_way", {})
    for road in roads:
        pts = road["pts"]
        ends = "%d,%d|%d,%d" % tuple(round(x * 10) for x in (*pts[0], *pts[-1]))
        profile = two_way.get(road["class"] + "|" + ends)
        yield road, max(WIDTH[road["class"]], road.get("width_m", 0), profile[3] if profile else 0)


def blocked(world, zones, zoning):
    """The complete ring, including chords after simplification, must clear each obstacle."""
    places = read("places")
    fixed = [geo.box(-1300, -1710, 1320, 1100), geo.box(1980, 470, 2080, 630),
             geo.box(4518, -610, 4632, -478), geo.Polygon(read("zoo_boundary")["ring"])]
    for n in places["neighborhoods"]:
        if n["key"] in ("WOODSIDE", "WEST GREENVILLE", "VILLAGE OF WEST GREENVILLE", "DOWNTOWN", "FURMAN"):
            fixed.extend(geo.Polygon(r) for r in n["rings"])
    fixed.extend(geo.Polygon(r) for p in places["parks"] for r in p["rings"])
    fixed.extend(z for z, code in zip(zones, zoning) if code == "PK")
    fixed.extend(layer("parks")[0])
    fixed.extend(layer("airport")[0])
    fixed.extend(geo.Polygon(r) for key in ("parks", "aprons") for r in world[key])
    fixed.extend(geo.Polygon(b["pts"]) for b in world["aeroway_buildings"])
    fixed.extend(geo.Polygon(r) for b in read("../assets/v2/downtown/downtown_catalog")["buildings"]
                 for r in b["footprint"])
    fixed.extend(geo.Polygon(b["ring"]) for b in read("../assets/v3/north/north_shops")["shops"])
    fixed.extend(geo.Polygon(b["p"]) for group in read("content/nb_footprints").values() for b in group)
    fixed.extend(geo.Polygon(b["p"]) for b in read("content/mill_village"))
    for b in read("content/community_sites"):
        fixed.append(geo.Point(b["at"]).buffer(math.hypot(b["extent"][0], max(b["extent"][1:])) * b["scale"]))
        fixed.extend(geo.Polygon(r) for r in b["wings"])
        fixed.append(geo.LineString([b["step"], b["curb"]]).buffer(2.2))
    for site in read("landmarks"):
        # Includes procedural mill wings, towers, pads and the north-town shop row.
        radius = 235 if "mill" in site["id"] or site["id"] == "union_bleachery" else 115
        fixed.append(geo.Point(site["x"], site["z"]).buffer(radius))
    fixed.extend(geo.Point(p["xz"]).buffer(8) for p in read("content/story_places").values())
    fixed.extend(geo.Polygon(json.loads(line)["pts"]) for line in (GAME / "data/buildings.json").read_text().splitlines())
    yield fixed, 2.0
    # _carve_lakes lowers every DEM vertex inside a shoreline. Keep
    # one full 4 m cell diagonal, including around the supplemental lakes.
    yield [geo.Polygon(r) for r in world["water"]] + [
        geo.Polygon(l["pts"]) for l in read("../interact/lakes")["lakes"]], 6
    yield layer("water")[0], 3
    yield [geo.Point(b["x"], b["z"]) for b in read("content/spots")["spots"]
           + read("lifestyle")["homes"] + read("lifestyle")["venues"]], 10
    yield layer("railroads")[0], 5
    for key, margin in (("sidewalks", 2.4), ("trail", 6), ("river", 18), ("taxiways", 20)):
        yield [geo.LineString(r) for r in world[key]], margin
    by_width = defaultdict(list)
    for road, width in road_widths(world["roads"]):
        by_width[width].append(geo.LineString(road["pts"]))
    for width, lines in by_width.items():
        yield lines, width / 2 + 2.4


def ground():
    # terrain.gd _grid_height splits each pixel along its NW-SE diagonal.
    meta = read("heightmap_4m")
    grid = np.frombuffer(zlib.decompress((GAME / "data/heightmap_4m.bin").read_bytes()),
                         "<f2").reshape(meta["rows"], meta["cols"]).copy()
    for x, z, y in read("path_grade")["edits"]:
        grid[z, x] = y
    origin = np.array([meta["top_left_x_m"], meta["top_left_z_m"]])

    def sample(xz):
        coords = (xz - origin) / meta["px_m"]
        x, z = coords.astype(int).T
        u, v = (coords - coords.astype(int)).T
        return (grid[z, x] * (1 - np.maximum(u, v)) + grid[z+1, x+1] * np.minimum(u, v)
                + grid[z, x+1] * np.maximum(0, u-v) + grid[z+1, x] * np.maximum(0, v-u))
    return sample


def fitted(p, sample, relief_limit=4.0):
    # _box sinks the walls 30 cm below the lowest vertex. Preserve an extra
    # vertex at a dip on a long wall, without subdividing the whole facade.
    xy = geo.get_coordinates(p)[:-1]
    edge = np.roll(xy, -1, axis=0) - xy
    lengths = np.linalg.norm(edge, axis=1)
    if len(xy) > 110 or lengths.min() < .6 or p.minimum_clearance < .32:
        return
    n = np.ceil(lengths * 2).astype(int)
    i = np.repeat(np.arange(len(n)), n)
    t = (np.arange(len(i)) - np.repeat(n.cumsum() - n, n)) / n[i]
    pts = xy[i] + edge[i] * t[:, None]
    walls = sample(pts)
    relief = np.ptp(walls)
    if relief > relief_limit:
        return
    low = walls.argmin()
    if sample(xy).min() - walls[low] > .15:
        xy = np.insert(xy, i[low] + 1, pts[low], axis=0)
    # A full tile of leeway for the collider (300 m from its assigned tile).
    if np.linalg.norm(xy - xy.mean(axis=0), axis=1).max() > 248:
        return
    return xy, relief


def style(prop, zone, parking, distance, area, height):
    kind = TYPES[prop["feat_code"]]
    if kind != "business":
        return kind
    if zone & {"IX", "IG", "I-1", "S-1"} or (area > 3800 and distance > 170 and height < 10):
        return "works"
    if height > 10.5 or zone & {"OD", "O-D"} or (not parking and distance > 120 and height > 7.6):
        return "office"
    return "strip"


def appearance(kind, key, direction):
    # Stable per outline, without consuming the builder RNG. Keep the shader's
    # doors in agreement with foot.gd (in particular no cottages on low shops).
    colors = PALETTE[kind]
    rgb = bytes.fromhex(colors[key % len(colors)])
    for j in range(4096):
        seed = ((key + j * 997) % 4096) / 4096
        x, w = seed * 7.13 % 1, seed * 53.9 % 1
        if kind == "works" and .38 < x < .44:
            break
        if kind in ("flats", "office") and .69 < x < .83 and w > .73:
            break
        if kind not in ("flats", "works", "office") and .612 < x < .648 and (w < .67 if kind == "strip" else w > .73):
            break
    angle = round(math.atan2(direction[1], direction[0]) * 32 / math.tau) % 32
    return rgb, 32 + 32 * list(PALETTE).index(kind) + angle, seed


# GPATS Realizing Laurens Road, pp. 22–24: deep showrooms and shopping
# blocks. Use the local ground raster to check the slope at each foundation.
SHOP_ROADS = {"Laurens Road", "Haywood Road", "Verdae Boulevard",
              "North Pleasantburg Drive", "South Pleasantburg Drive", "Wade Hampton Boulevard"}


def shop_direction(xy, direction, parking, streets):
    # A dealership or strip can also face a parking court on its end.
    # Use the bisector so both walls pass corridor_face's 0.55 threshold.
    edges = np.roll(xy, -1, axis=0) - xy
    lengths = np.linalg.norm(edges, axis=1)
    normals = edges[:, ::-1] * [1, -1] / lengths[:, None]
    facing = normals @ (direction / np.linalg.norm(direction))
    if not np.any(facing >= .65):
        return direction
    main = normals[np.argmax(lengths * (facing >= .65))]
    sides = np.flatnonzero((lengths >= 8) & (np.abs(normals @ main) <= .18))
    if np.any(facing[sides] >= .55):
        return direction  # already a corner frontage
    # Prefer the end open to a cross street over the loading side.
    best, score = direction, math.inf
    for i in sides:
        middle = xy[i] + edges[i] / 2
        court = geo.LineString([middle + depth * normals[i] for depth in (4, 9)])
        if parking.query(court, predicate="covered_by").size:
            distance = court.distance(streets.geometries[streets.nearest(court)])
            if distance < score:
                best, score = main + normals[i], distance
    return best


def generate():
    world = read("world")
    raw, props = layer("buildings", lambda p: p["source"] == "county" and p["feat_code"] in TYPES)
    focus = geo.union_all([geo.Polygon(f["outer"], f["holes"]) for f in read("focus")["polygons"]])
    geo.prepare(focus)
    zones, metadata = layer("zoning")
    zoning = [r["zoning"] for r in metadata]
    zone_index = geo.STRtree(zones)
    parking = geo.STRtree(layer("parking", lambda p: p["kind"] == "lot")[0])
    roads = [r for r in world["roads"] if r["class"] in ("primary", "secondary", "trunk", "tertiary")]
    streets = geo.STRtree([geo.LineString(r["pts"]) for r in roads])
    candidates = np.flatnonzero(geo.covers(focus, raw) & geo.is_valid(raw)
                                & (geo.get_type_id(raw) == 3) & (geo.get_num_interior_rings(raw) == 0)
                                & (geo.area(raw) >= 90))
    # Check BOTH source and final polygon. Never straighten a bend over a path.
    # Close narrow slots where a 35 cm capsule approaching a wall from
    # 1 m away would already overlap its opposite face (check_building_walls).
    shape = geo.buffer(raw[candidates], .75, join_style="mitre")
    shape = geo.buffer(shape, -.75, join_style="mitre")
    ring = geo.orient_polygons(geo.set_precision(geo.simplify(shape, .48), .05))
    shops = geo.STRtree([geo.LineString(r["pts"]) for r in roads if r["name"] in SHOP_ROADS])
    retail = np.array([props[i]["feat_code"] == 810 for i in candidates])
    retail &= geo.distance(ring, shops.geometries[shops.nearest(ring)]) <= 125
    # A sub-60 cm jog used to disqualify an entire showroom. Remove it
    # before testing both the original and final outlines for clearance.
    retry = retail & (geo.minimum_clearance(ring) < .6)
    ring[retry] = geo.orient_polygons(geo.set_precision(geo.simplify(shape[retry], .7), .05))
    clear = geo.covers(focus, ring) & (geo.get_type_id(ring) == 3) & (geo.area(ring) >= 90)
    clear &= (geo.get_num_interior_rings(ring) == 0) & (geo.area(ring) < geo.area(raw[candidates]) * 1.08)
    # The surface pass clips survey rounding errors. A building deep in
    # a shipped lot instead indicates incompatible vintages of the maps.
    lots = geo.STRtree([geo.Polygon(b["ring"]).buffer(0) for b in read("parking_lots")])
    a, b = lots.query(ring, predicate="intersects")
    overlap = geo.area(geo.intersection(ring[a], lots.geometries[b]))
    clear[a[overlap > geo.area(ring[a]) * .02]] = False
    for obstacles, margin in blocked(world, zones, zoning):
        index = geo.STRtree(obstacles)
        for shapes in (raw[candidates], ring):
            clear[index.query(shapes, predicate="dwithin", distance=margin)[0]] = False
    sample = ground()
    other = geo.STRtree(ring)
    taken = set()
    data = bytearray()
    styles, streetside = Counter(), Counter()
    total_area = 0
    for i in sorted(np.flatnonzero(clear), key=lambda j: -ring[j].area):
        p = ring[i]
        if any(j in taken for j in other.query(p, predicate="dwithin", distance=1.6)):
            continue
        prop = props[candidates[i]]
        measured = (prop["height_ft"] or 0) * .3048
        # For measured commercial sites only, permit a taller downhill
        # foundation if at least one full storey clears the high side.
        limit = max(4., min(6.25, measured - 3.4)) if retail[i] else 4.
        fit = fitted(p, sample, limit)
        if fit is None:
            continue
        xy, relief = fit
        zone = {zoning[j] for j in zone_index.query(p.representative_point(), predicate="intersects")}
        r = streets.nearest(p)
        road = streets.geometries[r]
        distance = p.distance(road)
        lot = parking.geometries[parking.nearest(p)]
        near_lot = lot.distance(p) < 23
        # County height starts at the low foundation. _box adds h to the HIGH
        # corner. Subtract relief before passing it to that shared emitter.
        if not measured:
            measured = {810: 6, 811: 9, 813: 7, 818: 8}[prop["feat_code"]]
        kind = style(prop, zone, near_lot, distance, p.area, measured)
        height = max(3.4 if relief > 4 else 4.9, min(measured, 15 if kind == "church" else 36) - relief)
        corner = retail[i] and kind == "strip" and near_lot
        target = lot if not corner and near_lot and distance > 75 else road
        direction = np.diff(geo.get_coordinates(geo.shortest_line(p.centroid, target)), axis=0)[0]
        if np.linalg.norm(direction) < 1:
            direction = np.diff(geo.get_coordinates(geo.shortest_line(p.centroid, road)), axis=0)[0]
        if corner and np.linalg.norm(direction) >= 1:
            direction = shop_direction(xy, direction, parking, streets)
        points = xy.astype("<f4").tobytes()
        rgb, tag, seed = appearance(kind, zlib.crc32(points), direction)
        data.extend(struct.pack("<Iff3sB", len(xy), height, seed, rgb, tag))
        data.extend(points)
        taken.add(i)
        styles[kind] += 1
        total_area += p.area
        if distance <= 180:
            streetside[roads[r]["name"]] += 1
    print(len(taken), "sites,", round(total_area), "m²,", len(data) + 8, "bytes", dict(styles))
    print("Nearest arterial/collector within 180 m:", streetside.most_common(24))
    return struct.pack("<4sI", b"GCB1", len(taken)) + data


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="Replace the packed file (default checks reproducibility)")
    args = parser.parse_args()
    result = generate()
    if args.write:
        OUTPUT.write_bytes(result)
    elif result != OUTPUT.read_bytes():
        raise SystemExit("Stale corridor data, regenerate with --write")
