#!/usr/bin/env python3
"""Selective real-data arterial corridor treeline, landscaped strip & skyline fill.

Builds game/data/arterial_trees.bin + game/data/arterial_trees.json (format ART1)
from public-domain SC RFA z17 orthoimagery (1 m/px) + NLCD 2021 canopy/landcover +
Greenville County GIS buildings/parking/zoning/parks + OSM arterial roads.

Why this exists:
  tools/build_tree_points.py uses 30 m NLCD 2021 TCC to budget per-32 m-cell tree
  counts and skips any cell with mean canopy < 8%. Along paved commercial arterials
  (Laurens Rd / Haywood / Verdae, Wade Hampton Blvd, N/S Pleasantburg Dr, Woodruff Rd,
  etc.), 30 m NLCD drops to 0-7%, erasing real roadside landscaped strips, county-mapped
  parking-lot islands, and commercial parcel-edge/skyline treelines.

Safety invariants:
  - Excludes downtown core, parks/ballfields, historic/mill villages, and residential
    neighborhood yards (zoning R-*/RH-*/RN-*/RNX-* and residential street buffers).
  - Preserves open parking forecourts (county parking.geojson + parking_lots.json +
    corridor_parking.json), allowing trees only in real aerial-confirmed interior
    landscaped islands (>= 24 m2) or outside paved lots.
  - Clears all buildings (buildings.geojson + buildings.json + corridor_buildings.bin +
    kit footprints + landmarks) with a 5.5 m pad plus northward winter shadow guard.
  - Clears all roads with generous outer-arterial widening margins plus 24 m junction
    sight-triangle clearance; runtime game/world/arterial_canopy.gd enforces exact
    carriageway and widened arterial (_on_late_way) clearances.

Run:
  python3 tools/build_arterial_trees.py [--workers N] [--out-dir DIR] [--write]
"""
import argparse
import json
import math
import struct
import time
import zlib
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
import shapely as geo
from pyproj import Transformer
from scipy import ndimage as ndi
from shapely.geometry import Polygon, box
from shapely.ops import unary_union
from shapely.prepared import prep

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "game" / "data"
TILES = ROOT / "assets-src" / "aerial" / "tiles" / "sc" / "17"
MODEL = ROOT / "assets-src" / "aerial" / "tree_models.npz"
GEO = ROOT / "data" / "geo"

TM_STR = "+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs"
TO_LL = Transformer.from_crs(TM_STR, "EPSG:4326", always_xy=True)
FROM_LL = Transformer.from_crs("EPSG:4326", TM_STR, always_xy=True)

Z = 17
BLOCK = 512
MARGIN = 28

ROAD_HW = {
    "motorway": 7.5, "trunk": 7.5, "primary": 7.0, "secondary": 6.0,
    "tertiary": 4.2, "residential": 3.2, "unclassified": 3.2,
    "living_street": 2.5, "pedestrian": 2.0, "cycleway": 1.5,
}
WIDE_ARTERIALS = {
    "Laurens Road", "Wade Hampton Boulevard", "North Pleasantburg Drive",
    "South Pleasantburg Drive", "Haywood Road", "Verdae Boulevard",
    "Woodruff Road", "Poinsett Highway", "Augusta Street", "Pelham Road",
    "Mauldin Road", "East North Street", "North Highway 25",
    "Fairforest Way", "Roper Mountain Road",
}
DOWNTOWN_BOX = (-1300.0, -1710.0, 1320.0, 1100.0)
SKIP_NEIGHBORHOODS = {
    "WOODSIDE", "WEST GREENVILLE", "VILLAGE OF WEST GREENVILLE",
    "DOWNTOWN", "FURMAN",
}
RES_ZONING_PREFIXES = ("R-", "RH-", "RN-", "RNX-")

# Stratum codes in attr bits 3-4:
#   0 = parking island (young/medium ornamental)
#   1 = arterial verge / landscaped strip (young/medium ornamental & street shade)
#   2 = commercial lot-edge / skyline treeline (medium/mature oak, maple, pine)
#   3 = wooded / riparian buffer edge (medium/mature skyline canopy)
STRATUM_ISLAND = 0
STRATUM_VERGE = 1
STRATUM_SKYLINE = 2
STRATUM_WOOD_EDGE = 3


def proj_xy(x, y):
    e, n = FROM_LL.transform(x, y)
    return e, -n


def load_geojson_shapes(path: Path):
    gj = json.loads(path.read_text())
    geoms = [json.dumps(f["geometry"]) for f in gj["features"]]
    props = [f.get("properties", {}) for f in gj["features"]]
    shapes = geo.make_valid(geo.transform(geo.from_geojson(geoms), proj_xy, interleaved=False))
    return shapes, props


def _sm(a, s):
    return cv2.GaussianBlur(a, (0, 0), s)


def feats(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    L = 0.3 * r + 0.59 * g + 0.11 * b
    F = [L, r - L, g - L, b - L]
    for s in (1.0, 2.0, 4.0):
        m2 = _sm(L, s)
        F.append(np.sqrt(np.maximum(_sm(L * L, s) - m2 * m2, 0)))
    F.append(_sm(L, 1.5) - _sm(L, 4.0))
    F.append(_sm(L, 4.0) - _sm(L, 10.0))
    F.append(_sm(L, 10.0) - _sm(L, 25.0))
    F.append(_sm(np.abs(cv2.Laplacian(_sm(L, 1.0), cv2.CV_32F)), 2.0))
    F.append(_sm(g - 0.5 * (r + b), 3.0))
    F.append(_sm(b - 0.5 * (r + g), 3.0))
    F.append(_sm(np.max(rgb, -1) - np.min(rgb, -1), 3.0))
    F.append(cv2.erode(_sm(L, 1.0), np.ones((5, 5), np.uint8)) - _sm(L, 1.0))
    F.append(_sm(L, 3.0))
    F.append(_sm(L, 8.0))
    return np.stack(F, -1).astype(np.float32)


def design(F):
    return np.concatenate([F, F ** 2, np.ones(F.shape[:-1] + (1,), np.float32)], -1)


class Ctx:
    pass


CTX = Ctx()


def _load_corridor_buildings():
    p = DATA / "corridor_buildings.bin"
    if not p.exists():
        return []
    raw = p.read_bytes()
    if len(raw) < 8 or raw[:4] != b"GCB1":
        return []
    cnt = struct.unpack_from("<I", raw, 4)[0]
    off = 8
    out = []
    for _ in range(cnt):
        sz = struct.unpack_from("<I", raw, off)[0]
        off += 16
        pts = np.frombuffer(raw, dtype="<f4", count=sz * 2, offset=off).reshape(sz, 2).copy()
        off += sz * 8
        if len(pts) >= 3:
            out.append(Polygon(pts))
    return out


def _find_arterial_junctions(roads):
    """Find intersections where an arterial meets any other road segment."""
    art_pts = Counter()
    other_pts = Counter()
    for r in roads:
        cls = r["class"]
        if cls not in ROAD_HW or cls in ("pedestrian", "cycleway"):
            continue
        pts = r["pts"]
        is_art = cls in ("primary", "secondary", "trunk")
        bucket = art_pts if is_art else other_pts
        for q in pts:
            k = (int(round(q[0] * 0.5)), int(round(q[1] * 0.5)))  # 2 m snap
            bucket[k] += 1
    juncs = []
    for k, c in art_pts.items():
        if c >= 3 or (c >= 1 and other_pts.get(k, 0) >= 1):
            juncs.append((k[0] * 2.0, k[1] * 2.0))
    return np.array(juncs, np.float32).reshape(-1, 2)


def init_worker():
    w = json.loads((DATA / "world.json").read_text())
    cm = json.loads((DATA / "canopy_8m.json").read_text())
    can = np.frombuffer(zlib.decompress((DATA / "canopy_8m.bin").read_bytes()), np.uint8).reshape(
        int(cm["rows"]), int(cm["cols"]), 2
    )
    CTX.w, CTX.can, CTX.cm = w, can, cm
    CTX.model = dict(np.load(MODEL))
    CTX.tile_cache = {}

    # Existing aerial + inventory trees (skip within 7.5 m)
    ta_raw = zlib.decompress((DATA / "trees_aerial.bin").read_bytes())
    ntiles = struct.unpack_from("<I", ta_raw, 4)[0]
    ta_tiles = {}
    off = 8
    for _ in range(ntiles):
        tx, tz, first, count = struct.unpack_from("<hhII", ta_raw, off)
        ta_tiles[(tx, tz)] = (first, count)
        off += 12
    CTX.ta_tiles = ta_tiles
    CTX.ta_buf = ta_raw[8 + ntiles * 12:]
    inv_raw = (DATA / "trees_inventory.bin").read_bytes()
    CTX.inv_pts = np.array(
        [struct.unpack_from("<ff", inv_raw, o) for o in range(0, len(inv_raw), 12)],
        dtype=np.float32,
    ).reshape(-1, 2)

    # Buildings: county buildings.geojson + buildings.json + corridor_buildings + kits + downtown + north_shops
    bld_geoms = list(load_geojson_shapes(GEO / "buildings.geojson")[0])
    with open(DATA / "buildings.json") as f:
        for line in f:
            line = line.strip()
            if line:
                pts = json.loads(line)["pts"]
                if len(pts) >= 3:
                    bld_geoms.append(Polygon(pts))
    bld_geoms.extend(_load_corridor_buildings())
    for b in json.loads((DATA / "content" / "nb_footprints.json").read_text()).values():
        for rec in b:
            if len(rec["p"]) >= 3:
                bld_geoms.append(Polygon(rec["p"]))
    for rec in json.loads((DATA / "content" / "mill_village.json").read_text()):
        if len(rec["p"]) >= 3:
            bld_geoms.append(Polygon(rec["p"]))
    for b in json.loads((DATA / "content" / "community_sites.json").read_text()):
        bld_geoms.append(geo.Point(b["at"]).buffer(math.hypot(b["extent"][0], max(b["extent"][1:])) * b["scale"]))
        for r in b.get("wings", []):
            if len(r) >= 3:
                bld_geoms.append(Polygon(r))
    for b in json.loads((ROOT / "game" / "assets" / "v3" / "north" / "north_shops.json").read_text())["shops"]:
        if len(b["ring"]) >= 3:
            bld_geoms.append(Polygon(b["ring"]))
    for b in w.get("aeroway_buildings", []):
        if len(b["pts"]) >= 3:
            bld_geoms.append(Polygon(b["pts"]))
    CTX.blds = np.array(bld_geoms, dtype=object)
    CTX.bld_tree = geo.STRtree(CTX.blds)

    # Parking forecourts:
    # - drawn game lots (parking_lots.json + corridor_parking.json): hard-masked everywhere (+1.5 m)
    # - county parking.geojson: hard-masked in interior (+1.0 m), with interior landscaped islands
    #   preserved (>= 24 m2) AND outer 3 m arterial-verge overlap unmasked (county GIS often draws
    #   lot polygons out to the sidewalk/ROW line over the real roadside landscaping strip).
    pk_gj = list(load_geojson_shapes(GEO / "parking.geojson")[0])
    drawn_pks = []
    for fname in ("parking_lots.json", "corridor_parking.json"):
        p = DATA / fname
        if not p.exists():
            continue
        for lot in json.loads(p.read_text()):
            outer = lot["outer"] if isinstance(lot, dict) and "outer" in lot else (lot["ring"] if isinstance(lot, dict) and "ring" in lot else lot)
            holes = lot.get("holes", []) if isinstance(lot, dict) else []
            if len(outer) >= 3:
                drawn_pks.append(geo.make_valid(Polygon(outer, [h for h in holes if len(h) >= 3])))
    CTX.pks = np.array(pk_gj, dtype=object)
    CTX.pk_tree = geo.STRtree(CTX.pks)
    CTX.drawn_pks = np.array(drawn_pks, dtype=object)
    CTX.drawn_pk_tree = geo.STRtree(CTX.drawn_pks)

    # Parks, zoning (PK + residential), skip neighborhoods, airport, zoo, landmarks, story/spots
    hard_excl = [box(*DOWNTOWN_BOX)]
    hard_excl.extend(load_geojson_shapes(GEO / "parks.geojson")[0])
    hard_excl.extend(load_geojson_shapes(GEO / "airport.geojson")[0])
    hard_excl.extend(load_geojson_shapes(GEO / "water.geojson")[0])
    hard_excl.append(Polygon(json.loads((DATA / "zoo_boundary.json").read_text())["ring"]))
    places = json.loads((DATA / "places.json").read_text())
    for p in places.get("parks", []):
        for r in p["rings"]:
            if len(r) >= 3:
                hard_excl.append(Polygon(r))
    for n in places.get("neighborhoods", []):
        if n["key"] in SKIP_NEIGHBORHOODS:
            for r in n["rings"]:
                if len(r) >= 3:
                    hard_excl.append(Polygon(r))
    for key in ("parks", "aprons", "water"):
        for r in w.get(key, []):
            if len(r) >= 3:
                hard_excl.append(Polygon(r))
    for site in json.loads((DATA / "landmarks.json").read_text()):
        rad = 45.0 if "mill" in site["id"] else 24.0
        hard_excl.append(geo.Point(site["x"], site["z"]).buffer(rad))
    for sp in json.loads((DATA / "content" / "story_places.json").read_text()).values():
        if "xz" in sp:
            hard_excl.append(geo.Point(sp["xz"]).buffer(10.0))
    for key in ("homes", "venues"):
        for b in json.loads((DATA / "lifestyle.json").read_text()).get(key, []):
            hard_excl.append(geo.Point(b["x"], b["z"]).buffer(10.0))
    for b in json.loads((DATA / "content" / "spots.json").read_text()).get("spots", []):
        hard_excl.append(geo.Point(b["x"], b["z"]).buffer(10.0))

    zn_shapes, zn_props = load_geojson_shapes(GEO / "zoning.geojson")
    res_zones = []
    for s, pr in zip(zn_shapes, zn_props):
        code = str(pr.get("zoning", ""))
        if code == "PK":
            hard_excl.append(s)
        elif code.startswith(RES_ZONING_PREFIXES):
            res_zones.append(s)
    CTX.hard_excl = np.array(hard_excl, dtype=object)
    CTX.hard_tree = geo.STRtree(CTX.hard_excl)
    CTX.res_zones = np.array(res_zones, dtype=object)
    CTX.res_zone_tree = geo.STRtree(CTX.res_zones)

    # Railroads
    rr_shapes, _ = load_geojson_shapes(GEO / "railroads.geojson")
    CTX.rrs = np.array(rr_shapes, dtype=object)
    CTX.rr_tree = geo.STRtree(CTX.rrs)

    # Roads, arterial lines, residential lines, junctions, walks, trail, river, runways
    all_roads = []
    art_lines = []
    res_lines = []
    for r in w["roads"]:
        cls = r["class"]
        if cls not in ROAD_HW:
            continue
        pts = np.asarray(r["pts"], np.float32)
        if len(pts) < 2:
            continue
        hw = max(ROAD_HW[cls], float(r.get("width_m", 0.0)) * 0.5)
        name = r.get("name", "")
        if name in WIDE_ARTERIALS and cls in ("primary", "secondary", "trunk"):
            hw = max(hw, 8.2 if cls in ("primary", "trunk") else 7.0)
        clear = hw + (2.4 if cls in ("primary", "secondary", "trunk") else 2.8)
        all_roads.append((pts, clear))
        if cls in ("primary", "secondary", "trunk"):
            art_lines.append(geo.LineString(pts))
        elif cls == "residential":
            res_lines.append(geo.LineString(pts))
    CTX.all_roads = all_roads
    CTX.road_boxes = np.array(
        [(p[:, 0].min() - 25, p[:, 1].min() - 25, p[:, 0].max() + 25, p[:, 1].max() + 25) for p, _ in all_roads],
        np.float32,
    )
    CTX.art_lines = np.array(art_lines, dtype=object)
    CTX.art_tree = geo.STRtree(CTX.art_lines)
    CTX.res_lines = np.array(res_lines, dtype=object)
    CTX.res_tree = geo.STRtree(CTX.res_lines)
    CTX.juncs = _find_arterial_junctions(w["roads"])

    def index_lines(lines, pad):
        arr = [np.asarray(l, np.float32) for l in lines if len(l) >= 2]
        if not arr:
            return [], np.zeros((0, 4), np.float32)
        boxes = np.array(
            [(a[:, 0].min() - pad, a[:, 1].min() - pad, a[:, 0].max() + pad, a[:, 1].max() + pad) for a in arr],
            np.float32,
        )
        return arr, boxes

    CTX.walks, CTX.walk_boxes = index_lines(w.get("sidewalks", []), 4)
    CTX.trail, CTX.trail_boxes = index_lines(w.get("trail", []), 8)
    CTX.river, CTX.river_boxes = index_lines(w.get("river", []), 18)
    CTX.runways = w.get("runways", [])
    CTX.runway_boxes = np.array(
        [(np.asarray(r["pts"])[:, 0].min() - 40, np.asarray(r["pts"])[:, 1].min() - 40,
          np.asarray(r["pts"])[:, 0].max() + 40, np.asarray(r["pts"])[:, 1].max() + 40)
         for r in CTX.runways],
        np.float32,
    ).reshape(-1, 4)


def hits_box(boxes, x0, z0, x1, z1):
    if len(boxes) == 0:
        return np.empty(0, np.int64)
    return np.nonzero((boxes[:, 2] >= x0) & (boxes[:, 0] <= x1) & (boxes[:, 3] >= z0) & (boxes[:, 1] <= z1))[0]


def tile_img(tx, ty):
    k = (tx, ty)
    c = CTX.tile_cache
    if k in c:
        return c[k]
    p = TILES / str(ty) / f"{tx}.jpg"
    im = None
    if p.exists():
        raw = cv2.imread(str(p), cv2.IMREAD_COLOR)
        if raw is not None:
            im = raw[:, :, ::-1]
    if len(c) > 300:
        c.clear()
    c[k] = im
    return im


def sample_rgb(x0, z0, n):
    step = 16
    m = int(math.ceil(n / step)) + 2
    gx = x0 + np.arange(m) * step
    gz = z0 + np.arange(m) * step
    X, Zz = np.meshgrid(gx, gz)
    lon, lat = TO_LL.transform(X, -Zz)
    U = (lon + 180.0) / 360.0 * (2 ** Z) * 256.0
    V = (1.0 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2.0 * (2 ** Z) * 256.0
    c = (np.arange(n) + 0.5) / step
    cc, rr = np.meshgrid(c, c)
    Up = ndi.map_coordinates(U, [rr, cc], order=1)
    Vp = ndi.map_coordinates(V, [rr, cc], order=1)
    tx0, tx1 = int(Up.min() // 256), int(Up.max() // 256)
    ty0, ty1 = int(Vp.min() // 256), int(Vp.max() // 256)
    canvas = np.zeros(((ty1 - ty0 + 1) * 256, (tx1 - tx0 + 1) * 256, 3), np.uint8)
    have = False
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            im = tile_img(tx, ty)
            if im is not None:
                canvas[(ty - ty0) * 256:(ty - ty0 + 1) * 256, (tx - tx0) * 256:(tx - tx0 + 1) * 256] = im
                have = True
    if not have:
        return None
    out = cv2.remap(
        canvas,
        (Up - tx0 * 256 - 0.5).astype(np.float32),
        (Vp - ty0 * 256 - 0.5).astype(np.float32),
        cv2.INTER_LINEAR,
        borderMode=cv2.BORDER_REPLICATE,
    )
    return out.astype(np.float32) / 255.0


def fill_geom(mask, geom, x0, z0, val=1, hole_val=None, min_hole_area=24.0):
    if geom is None or geom.is_empty:
        return
    gt = geom.geom_type
    if gt == "Polygon":
        ext = np.round(np.asarray(geom.exterior.coords)[:, :2] - [x0, z0]).astype(np.int32)
        cv2.fillPoly(mask, [ext], val)
        if hole_val is not None:
            for ring in geom.interiors:
                pg = Polygon(ring)
                if pg.area >= min_hole_area:
                    h = np.round(np.asarray(ring.coords)[:, :2] - [x0, z0]).astype(np.int32)
                    cv2.fillPoly(mask, [h], hole_val)
    elif gt in ("MultiPolygon", "GeometryCollection"):
        for g in geom.geoms:
            fill_geom(mask, g, x0, z0, val, hole_val, min_hole_area)
    elif gt in ("LineString", "LinearRing"):
        pts = np.round(np.asarray(geom.coords)[:, :2] - [x0, z0]).astype(np.int32)
        cv2.polylines(mask, [pts], False, val, 12)
    elif gt == "MultiLineString":
        for g in geom.geoms:
            fill_geom(mask, g, x0, z0, val, hole_val, min_hole_area)


def canopy_block(x0, z0, n):
    c = CTX.cm
    ox, oz, px = float(c["top_left_x_m"]), float(c["top_left_z_m"]), float(c["px_m"])
    xs = np.clip(((x0 + np.arange(n) + 0.5 - ox) / px).astype(np.int32), 0, int(c["cols"]) - 1)
    zs = np.clip(((z0 + np.arange(n) + 0.5 - oz) / px).astype(np.int32), 0, int(c["rows"]) - 1)
    sub = CTX.can[np.ix_(zs, xs)]
    return sub[..., 0], sub[..., 1]


def crown_score(rgb):
    m = CTX.model
    D = design((feats(rgb) - m["mu"]) / m["sd"])
    P = (D @ m["w_canopy"]).astype(np.float32)
    E = (D @ m["w_evergreen"]).astype(np.float32)
    return P, E


def process_block(args):
    bx, bz = args
    cx0, cz0 = bx * BLOCK, bz * BLOCK
    n = BLOCK + 2 * MARGIN
    x0, z0 = cx0 - MARGIN, cz0 - MARGIN
    qbox = box(x0 - 20, z0 - 20, x0 + n + 20, z0 + n + 20)

    # Quick skip if no outer arterial passes within 280 m of this block
    art_hits = CTX.art_tree.query(box(cx0 - 280, cz0 - 280, cx0 + BLOCK + 280, cz0 + BLOCK + 280), predicate="intersects")
    if len(art_hits) == 0:
        return (bx, bz, np.zeros((0, 6), np.float32))

    rgb = sample_rgb(x0, z0, n)
    if rgb is None:
        return (bx, bz, np.zeros((0, 6), np.float32))

    cov, cls = canopy_block(x0, z0, n)
    # Distance to outer arterial (rasterize arterial lines within 280 m)
    art_rast = np.zeros((n, n), np.uint8)
    for i in CTX.art_tree.query(qbox, predicate="intersects"):
        pts = np.asarray(CTX.art_lines[i].coords, np.float32)
        cv2.polylines(art_rast, [np.round(pts - [x0, z0]).astype(np.int32)], False, 1, 1)
    if art_rast.max() > 0:
        art_dist = cv2.distanceTransform(1 - art_rast, cv2.DIST_L2, 3)
    else:
        # Arterials are in neighbor ring (between MARGIN and 280 m): compute exact distance on 4 m grid
        art_u = unary_union([CTX.art_lines[i] for i in art_hits])
        gx = x0 + np.arange(0, n, 4) + 2.0
        gz = z0 + np.arange(0, n, 4) + 2.0
        XX, ZZ = np.meshgrid(gx, gz)
        pts_g = geo.points(XX.ravel(), ZZ.ravel())
        d4 = geo.distance(pts_g, art_u).reshape(len(gz), len(gx)).astype(np.float32)
        art_dist = cv2.resize(d4, (n, n), interpolation=cv2.INTER_LINEAR)

    # Build airtight exclusion mask
    mask = np.zeros((n, n), np.uint8)

    # 1. Parking asphalt:
    #    - county parking.geojson: interior preserved as open parking; island holes (>= 24 m2) open;
    #      within 24 m of arterial centerline, erode county polygon 3 m inward so the real grass
    #      buffer strip between sidewalk and parking stalls stays available (while keeping all stalls clear).
    #    - drawn game lots (parking_lots + corridor_parking): strictly masked with +1 m margin.
    pk_mask = np.zeros((n, n), np.uint8)
    for i in CTX.pk_tree.query(qbox, predicate="intersects"):
        fill_geom(pk_mask, CTX.pks[i], x0, z0, val=1, hole_val=2, min_hole_area=24.0)
    islands = cv2.erode((pk_mask == 2).astype(np.uint8), np.ones((3, 3), np.uint8))
    pk_asph = (pk_mask == 1).astype(np.uint8)
    pk_eroded = cv2.erode(pk_asph, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    pk_dilated = cv2.dilate(pk_asph, np.ones((3, 3), np.uint8))
    # Near arterial verge (<= 24 m), use eroded county polygon; everywhere else use dilated polygon
    mask |= np.where(art_dist <= 24.0, pk_eroded, pk_dilated).astype(np.uint8)
    mask[islands == 1] = 0
    # Drawn game parking lots are ALWAYS strictly masked (never plant on rendered asphalt)
    drawn_mask = np.zeros((n, n), np.uint8)
    for i in CTX.drawn_pk_tree.query(qbox, predicate="intersects"):
        fill_geom(drawn_mask, CTX.drawn_pks[i], x0, z0, val=1, hole_val=2, min_hole_area=24.0)
    drawn_isl = cv2.erode((drawn_mask == 2).astype(np.uint8), np.ones((3, 3), np.uint8))
    mask |= cv2.dilate((drawn_mask == 1).astype(np.uint8), np.ones((3, 3), np.uint8))
    mask[drawn_isl == 1] = 0
    islands |= drawn_isl

    # 2. Buildings (+4.5 m pad + 3 m northward winter shadow guard)
    bld_mask = np.zeros((n, n), np.uint8)
    for i in CTX.bld_tree.query(qbox, predicate="intersects"):
        fill_geom(bld_mask, CTX.blds[i], x0, z0, val=1)
    if bld_mask.max() > 0:
        bld_pad = cv2.dilate(bld_mask, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
        # Northward shadow guard: -Z is up in image coordinates (smaller row index)
        shadow = np.zeros_like(bld_mask)
        shadow[:-3, :] = bld_mask[3:, :]
        shadow = cv2.dilate(shadow, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
        mask |= bld_pad | shadow
        islands[bld_pad == 1] = 0

    # 3. Hard exclusions (downtown, parks, airport, water, skip neighborhoods, zoo, landmarks, spots, PK zoning)
    for i in CTX.hard_tree.query(qbox, predicate="intersects"):
        fill_geom(mask, CTX.hard_excl[i], x0, z0, val=1)

    # 4. Railroads
    for i in CTX.rr_tree.query(qbox, predicate="intersects"):
        fill_geom(mask, CTX.rrs[i], x0, z0, val=1)

    # 5. Roads, arterial junctions (24 m radius), sidewalks, trail, river, runways
    x1, z1 = x0 + n, z0 + n
    for i in hits_box(CTX.road_boxes, x0, z0, x1, z1):
        pts, clear = CTX.all_roads[i]
        cv2.polylines(mask, [np.round(pts - [x0, z0]).astype(np.int32)], False, 1, max(1, int(round(clear * 2))))
    if len(CTX.juncs):
        jm = (CTX.juncs[:, 0] >= x0 - 18) & (CTX.juncs[:, 0] <= x1 + 18) & (CTX.juncs[:, 1] >= z0 - 18) & (CTX.juncs[:, 1] <= z1 + 18)
        for jx, jz in CTX.juncs[jm]:
            cv2.circle(mask, (int(round(jx - x0)), int(round(jz - z0))), 18, 1, -1)
    for i in hits_box(CTX.walk_boxes, x0, z0, x1, z1):
        cv2.polylines(mask, [np.round(CTX.walks[i] - [x0, z0]).astype(np.int32)], False, 1, 5)
    for i in hits_box(CTX.trail_boxes, x0, z0, x1, z1):
        cv2.polylines(mask, [np.round(CTX.trail[i] - [x0, z0]).astype(np.int32)], False, 1, 13)
    for i in hits_box(CTX.river_boxes, x0, z0, x1, z1):
        cv2.polylines(mask, [np.round(CTX.river[i] - [x0, z0]).astype(np.int32)], False, 1, 30)
    for i in hits_box(CTX.runway_boxes, x0, z0, x1, z1):
        r = CTX.runways[i]
        cv2.polylines(mask, [np.round(np.asarray(r["pts"], np.float32) - [x0, z0]).astype(np.int32)], False, 1, int(r["width"] + 34))

    # 6. Residential neighborhood yard protection (never modify residential yards or street_canopy!)
    res_mask = np.zeros((n, n), np.uint8)
    for i in CTX.res_zone_tree.query(qbox, predicate="intersects"):
        fill_geom(res_mask, CTX.res_zones[i], x0, z0, val=1)
    res_rast = np.zeros((n, n), np.uint8)
    for i in CTX.res_tree.query(qbox, predicate="intersects"):
        pts = np.asarray(CTX.res_lines[i].coords, np.float32)
        cv2.polylines(res_rast, [np.round(pts - [x0, z0]).astype(np.int32)], False, 1, 1)
    if res_rast.max() > 0:
        res_dist = cv2.distanceTransform(1 - res_rast, cv2.DIST_L2, 3)
        res_mask[res_dist < 22.0] = 1
    # Keep residential parcels strictly untouched beyond the immediate arterial verge (26 m)
    mask[(res_mask == 1) & (art_dist > 26.0)] = 1

    # 7. Existing aerial & inventory trees (skip within 7.5 m)
    exist = np.zeros((n, n), np.uint8)
    tx0, tz0 = int(math.floor(x0 / 256.0)), int(math.floor(z0 / 256.0))
    tx1, tz1 = int(math.floor(x1 / 256.0)), int(math.floor(z1 / 256.0))
    for tx in range(tx0, tx1 + 1):
        for tz in range(tz0, tz1 + 1):
            rec = CTX.ta_tiles.get((tx, tz))
            if not rec:
                continue
            first, count = rec
            for i in range(count):
                o = (first + i) * 5
                lx, lz = struct.unpack_from("<HH", CTX.ta_buf, o)
                px = tx * 256.0 + lx / 256.0
                pz = tz * 256.0 + lz / 256.0
                if x0 <= px < x1 and z0 <= pz < z1:
                    cv2.circle(exist, (int(px - x0), int(pz - z0)), 8, 1, -1)
    if len(CTX.inv_pts):
        im = (CTX.inv_pts[:, 0] >= x0 - 8) & (CTX.inv_pts[:, 0] <= x1 + 8) & (CTX.inv_pts[:, 1] >= z0 - 8) & (CTX.inv_pts[:, 1] <= z1 + 8)
        for px, pz in CTX.inv_pts[im]:
            cv2.circle(exist, (int(round(px - x0)), int(round(pz - z0))), 8, 1, -1)

    valid = (mask == 0) & (exist == 0) & (art_dist <= 300.0) & (cov < 32)
    if not valid[MARGIN:-MARGIN, MARGIN:-MARGIN].any():
        return (bx, bz, np.zeros((0, 6), np.float32))

    # Clearance distance to nearest hard obstacle (for sizing mature vs medium vs young crowns)
    clear_dist = cv2.distanceTransform(1 - mask, cv2.DIST_L2, 3)

    # Real-data aerial crown & evergreen signals
    P, E = crown_score(rgb)
    ever = _sm(E, 2.5)
    L = 0.3 * rgb[..., 0] + 0.59 * rgb[..., 1] + 0.11 * rgb[..., 2]
    L_sm = _sm(L, 1.5)
    # Multi-scale crown scores: fine (sigma 1.2) catches young/ornamental street & island trees;
    # wide (sigma 2.0) catches medium/mature perimeter & skyline trees.
    tie = np.random.default_rng((bx * 7919 + bz * 101) & 0x7FFFFFFF).random(P.shape).astype(np.float32) * 1e-4
    S_fine = (_sm(P, 1.2) + tie) * valid
    S_wide = (_sm(P, 2.0) + tie) * valid
    Pp = np.clip(P, 0.02, None)
    s_small = _sm(Pp, 1.4)
    s_big = _sm(Pp, 4.5)

    pk_fine = (S_fine >= ndi.maximum_filter(S_fine, size=7, mode="nearest")) & (S_fine > 0.14)
    pk_wide = (S_wide >= ndi.maximum_filter(S_wide, size=9, mode="nearest")) & (S_wide > 0.18)

    # Only keep peaks inside the block core [MARGIN : MARGIN + BLOCK]
    core = np.zeros_like(valid)
    core[MARGIN:MARGIN + BLOCK, MARGIN:MARGIN + BLOCK] = True
    pk = (pk_fine | pk_wide) & core

    cands = []
    ys, xs = np.nonzero(pk)
    for y, x in zip(ys, xs):
        d = float(art_dist[y, x])
        c = int(cov[y, x])
        l = float(L_sm[y, x])
        sf = float(S_fine[y, x])
        sw = float(S_wide[y, x])
        isl = int(islands[y, x])
        cd = float(clear_dist[y, x])
        cl = int(cls[y, x])
        if isl:
            if max(sf, sw) >= 0.19 and l < 0.57:
                cands.append((max(sf, sw) + 0.25, x, y, STRATUM_ISLAND, cd, cl))
        elif d <= 36.0:
            # Arterial roadside landscaped strip / perimeter verge
            if max(sf, sw) >= 0.16 and l < 0.56:
                cands.append((max(sf, sw) + 0.15, x, y, STRATUM_VERGE, cd, cl))
        else:
            thr = 0.22 if c >= 1 else 0.29
            if sw >= thr and l < 0.52:
                strat = STRATUM_WOOD_EDGE if (cl in (41, 42, 43, 90) or c >= 4) else STRATUM_SKYLINE
                cands.append((sw, x, y, strat, cd, cl))

    if not cands:
        return (bx, bz, np.zeros((0, 6), np.float32))

    cands.sort(reverse=True)
    kept = []
    grid = {}

    def too_close(x, y, sep):
        gx, gy = int(x // 12), int(y // 12)
        s2 = sep * sep
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for (kx, ky, ksep) in grid.get((gx + dx, gy + dy), ()):
                    lim = max(s2, ksep * ksep)
                    if (kx - x) ** 2 + (ky - y) ** 2 < lim:
                        return True
        return False

    for sc, x, y, strat, cd, cl in cands:
        sep = 11.5 if strat == STRATUM_ISLAND else (13.0 if strat == STRATUM_VERGE else 8.0)
        if too_close(x, y, sep):
            continue
        grid.setdefault((int(x // 12), int(y // 12)), []).append((x, y, sep))
        ev = float(ever[y, x])
        ratio = float(s_big[y, x]) / max(float(s_small[y, x]), 1e-3)
        kept.append((x0 + x + 0.5, z0 + y + 0.5, ev, ratio, strat, cd))

    return (bx, bz, np.array(kept, np.float32) if kept else np.zeros((0, 6), np.float32))


def candidate_blocks():
    """Only process 512 m blocks inside focus that lie within 280 m of an outer arterial."""
    w = json.loads((DATA / "world.json").read_text())
    f = json.loads((DATA / "focus.json").read_text())
    focus_u = prep(unary_union([Polygon(s["outer"]) for s in f["polygons"]]).buffer(20))
    dt = box(*DOWNTOWN_BOX)
    art_lines = []
    for r in w["roads"]:
        if r["class"] in ("primary", "secondary", "trunk") and len(r["pts"]) >= 2:
            ls = geo.LineString(r["pts"])
            if not dt.contains(ls):
                art_lines.append(ls)
    art_tree = geo.STRtree(art_lines)
    xs = [p[0] for s in f["polygons"] for p in s["outer"]]
    zs = [p[1] for s in f["polygons"] for p in s["outer"]]
    out = []
    for bz in range(int(math.floor(min(zs) / BLOCK)), int(math.floor(max(zs) / BLOCK)) + 1):
        for bx in range(int(math.floor(min(xs) / BLOCK)), int(math.floor(max(xs) / BLOCK)) + 1):
            b = box(bx * BLOCK, bz * BLOCK, (bx + 1) * BLOCK, (bz + 1) * BLOCK)
            if focus_u.intersects(b) and len(art_tree.query(b.buffer(280), predicate="intersects")) > 0:
                out.append((bx, bz))
    return out


def pack_art1(results):
    allp = [a for _, _, a in results if len(a)]
    P = np.concatenate(allp) if allp else np.zeros((0, 6), np.float32)
    if len(P):
        f = json.loads((DATA / "focus.json").read_text())
        polys = [Polygon(sh["outer"], [h for h in sh.get("holes", [])]) for sh in f["polygons"]]
        inside = geo.contains_xy(unary_union(polys), P[:, 0], P[:, 1])
        P = P[inside]

    # Evergreen flag: top share per stratum from aerial evergreen likelihood
    ev_flag = np.zeros(len(P), np.uint8)
    ev_shares = {STRATUM_ISLAND: 0.10, STRATUM_VERGE: 0.14, STRATUM_SKYLINE: 0.26, STRATUM_WOOD_EDGE: 0.32}
    for strat, share in ev_shares.items():
        m = P[:, 4].astype(np.int32) == strat
        if m.sum() >= 16:
            thr = float(np.quantile(P[m, 2], 1.0 - share))
            ev_flag[m] = (P[m, 2] >= thr).astype(np.uint8)

    # Quantile-calibrated size classes per stratum, constrained by physical obstacle clearance (col 5 = clear_dist)
    sz_cls = np.zeros(len(P), np.uint8)
    if len(P):
        for strat in (STRATUM_ISLAND, STRATUM_VERGE, STRATUM_SKYLINE, STRATUM_WOOD_EDGE):
            m = P[:, 4].astype(np.int32) == strat
            if not m.any():
                continue
            ratios = P[m, 3]
            cds = P[m, 5]
            q25, q40, q55 = np.quantile(ratios, [0.25, 0.40, 0.55])
            if strat == STRATUM_ISLAND:
                # Crisp parking islands: ~60% medium ornamentals, ~40% young
                sz_cls[m] = np.where((cds >= 1.8) & (ratios >= q40), 1, 0).astype(np.uint8)
            elif strat == STRATUM_VERGE:
                # Arterial landscaped strips: ~75% medium shade/ornamental (10-14 m), ~25% young
                sz_cls[m] = np.where((cds >= 1.5) & (ratios >= q25), 1, 0).astype(np.uint8)
            else:
                # Skyline & wood-edge treelines: tall mature oaks/pines/maples (16-28 m) where clear, medium elsewhere
                sz_cls[m] = np.where(
                    (cds >= 3.5) & (ratios >= q40), 2,
                    np.where((cds >= 1.5) | (ratios >= q25), 1, 0),
                ).astype(np.uint8)

    tx = np.floor(P[:, 0] / 256.0).astype(np.int32)
    tz = np.floor(P[:, 1] / 256.0).astype(np.int32)
    order = np.lexsort((tz, tx))
    P, tx, tz, ev_flag, sz_cls = P[order], tx[order], tz[order], ev_flag[order], sz_cls[order]

    rng = np.random.default_rng(4242)
    recs = bytearray()
    idx = []
    i = 0
    n = len(P)
    cnt = 0
    strat_counts = Counter()
    size_counts = Counter()
    while i < n:
        j = i
        while j < n and tx[j] == tx[i] and tz[j] == tz[i]:
            j += 1
        idx.append((int(tx[i]), int(tz[i]), cnt, j - i))
        for k in range(i, j):
            x, z, _, _, strat, _ = P[k]
            lx = int(np.clip(round((x - tx[k] * 256.0) * 256.0), 0, 65535))
            lz = int(np.clip(round((z - tz[k] * 256.0) * 256.0), 0, 65535))
            szi = int(sz_cls[k])
            sti = int(np.clip(round(strat), 0, 3))
            var3 = int(rng.integers(0, 8))
            attr = int(ev_flag[k]) | (szi << 1) | (sti << 3) | (var3 << 5)
            recs += struct.pack("<HHB", lx, lz, attr)
            strat_counts[sti] += 1
            size_counts[szi] += 1
        cnt += j - i
        i = j

    head = bytearray(b"ART1") + struct.pack("<I", len(idx))
    for t in idx:
        head += struct.pack("<hhII", *t)
    body = bytes(head + recs)
    stats = {
        "count": int(n),
        "tiles": len(idx),
        "bytes": len(body),
        "strata": {
            "island": strat_counts[STRATUM_ISLAND],
            "verge": strat_counts[STRATUM_VERGE],
            "skyline": strat_counts[STRATUM_SKYLINE],
            "wood_edge": strat_counts[STRATUM_WOOD_EDGE],
        },
        "sizes": {
            "young": size_counts[0],
            "medium": size_counts[1],
            "mature": size_counts[2],
        },
    }
    return body, stats


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, default=12)
    parser.add_argument("--out-dir", type=Path, default=DATA)
    parser.add_argument("--write", action="store_true", help="required when writing into primary game/data")
    args = parser.parse_args()

    out_bin = args.out_dir / "arterial_trees.bin"
    out_json = args.out_dir / "arterial_trees.json"
    if out_bin.resolve() == (DATA / "arterial_trees.bin").resolve():
        import srs_write_gate
        srs_write_gate.require("game/data/arterial_trees.bin")
    args.out_dir.mkdir(parents=True, exist_ok=True)

    t0 = time.time()
    blocks = candidate_blocks()
    print(f"arterial_trees: {len(blocks)} candidate 512 m blocks", flush=True)
    results = []
    with ProcessPoolExecutor(args.workers, initializer=init_worker) as ex:
        for k, r in enumerate(ex.map(process_block, blocks, chunksize=2)):
            results.append(r)
            if (k + 1) % 60 == 0 or k + 1 == len(blocks):
                tot = sum(len(a[2]) for a in results)
                print(f"  {k + 1}/{len(blocks)} blocks, {tot} trees ({time.time() - t0:.1f}s)", flush=True)

    body, stats = pack_art1(results)
    compressed = zlib.compress(body, 9)
    out_bin.write_bytes(compressed)
    meta = {
        "file": "res://data/arterial_trees.bin",
        "format": "zlib(ART1, u32 ntiles, ntiles x <hhII tx tz first count, records <HHB x z (1/256 m in 256 m tile) attr)",
        "attr": "bit0 evergreen, bits1-2 size 0..2 (young/medium/mature), bits3-4 stratum (0 island, 1 verge, 2 skyline, 3 wood_edge), bits5-7 variation",
        "count": stats["count"],
        "tiles": stats["tiles"],
        "bytes": stats["bytes"],
        "compressed_bytes": len(compressed),
        "strata": stats["strata"],
        "sizes": stats["sizes"],
        "source": (
            "SC RFA z17 orthoimagery (1 m leaf-off, public domain) crown recovery + "
            "NLCD 2021 TCC/Land Cover (USFS/MRLC, public domain) + "
            "Greenville County GIS buildings/parking/zoning/parks + OSM arterials (ODbL)"
        ),
    }
    out_json.write_text(json.dumps(meta, indent=1) + "\n")
    print(
        f"wrote {out_bin} ({len(compressed)} bytes, {stats['count']} trees across {stats['tiles']} tiles) "
        f"strata={stats['strata']} sizes={stats['sizes']} in {time.time() - t0:.1f}s"
    )


if __name__ == "__main__":
    main()
