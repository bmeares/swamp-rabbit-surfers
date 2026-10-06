#!/usr/bin/env python3
"""Sample real surface colours per district from the ungraded SC RFA aerial (assets-src/aerial/aerial_2m_core_raw.png,
built by tools/bwg/export_aerial.py from https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}; "Imagery: SC RFA").

Per district (16 Greenville neighbourhoods + two hand circles) it reports the median linear-free sRGB colour of
  roof     the pixel at the centroid of every county building footprint >= 60 m2 (so trees/shadow rarely bleed in),
  asphalt  points every 6 m along road_class <= 6 streets, keeping only low-saturation mid-dark pixels,
  concrete points along sidewalks + the brightest low-saturation quartile of those pixels.
Output: tools/textures/aerial_palette.json (the materials read it through game/world/surface_palette.json copy).
"""
import json, math, sys, os
import numpy as np
from PIL import Image
from shapely.geometry import shape, Point
from shapely.prepared import prep
from pyproj import Transformer

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/data/aerial_2m_core.png")  # b36: real data build only with --write (docs/TESTING.md)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
meta = json.load(open(f"{ROOT}/game/data/aerial_2m_core.json"))
SRC = os.environ.get("AERIAL", "graded")  # graded = the mosaic the game tints its ground with; raw = ungraded RFA
img = np.asarray(Image.open(f"{ROOT}/" + ("game/data/aerial_2m_core.png" if SRC == "graded" else "assets-src/aerial/aerial_2m_core_raw.png")).convert("RGB")).astype(np.float32) / 255.0
X0, Z0, PX = meta["top_left_x_m"], meta["top_left_z_m"], meta["px_m"]
H, W = img.shape[:2]
frame = json.load(open(f"{ROOT}/data/geo/frame.json"))
tf = Transformer.from_crs("EPSG:4326", frame["projection"], always_xy=True)

def to_local(lon, lat):
    e, n = tf.transform(lon, lat)
    return e, -n  # Godot: X east, Z south

def px(x, z):
    i = int((x - X0) / PX); j = int((z - Z0) / PX)
    return (i, j) if 0 <= i < W and 0 <= j < H else None

def sat(c):
    mx, mn = c.max(-1), c.min(-1)
    return (mx - mn) / np.maximum(mx, 1e-3)

def med(cols):
    if len(cols) < 8:
        return None
    return [round(float(v), 3) for v in np.median(np.array(cols), 0)]

districts = {}
for f in json.load(open(f"{ROOT}/data/geo/neighborhoods.geojson"))["features"]:
    if f["properties"]["kind"] == "neighborhood":
        from shapely.ops import transform as shp_transform
        g = shp_transform(lambda x, y, z=None: to_local(x, y), shape(f["geometry"]))
        districts.setdefault(f["properties"]["name"], []).append(g)
from shapely.ops import unary_union
polys = {k: unary_union(v) for k, v in districts.items()}
polys["Falls+Downtown"] = Point(0, 0).buffer(700)
polys["KGMU airport"] = Point(4518, -37).buffer(450)
polys["Core (all)"] = Point(0, 0).buffer(2000)
prepared = {k: prep(v) for k, v in polys.items()}
buck = {k: {"roof": [], "asphalt": [], "concrete": []} for k in polys}

def add(kind, x, z, c):
    for k, pp in prepared.items():
        if pp.contains(Point(x, z)):
            buck[k][kind].append(c)

for f in json.load(open(f"{ROOT}/data/geo/buildings.geojson"))["features"]:
    g = shape(f["geometry"])
    if g.is_empty:
        continue
    cx, cy = g.centroid.x, g.centroid.y
    x, z = to_local(cx, cy)
    p = px(x, z)
    if not p:
        continue
    area = g.area * (111320 * math.cos(math.radians(34.85)) * 111320)
    if area < 60:
        continue
    c = img[p[1], p[0]]
    if sat(c) < 0.35 and 0.12 < c.mean() < 0.85:
        add("roof", x, z, c)

def walk(kind, feats, step, accept):
    for f in feats:
        pts = [to_local(*q[:2]) for q in f["geometry"]["coordinates"]]
        for a, b in zip(pts, pts[1:]):
            d = math.dist(a, b)
            for k in range(int(d // step) + 1):
                t = k * step / max(d, 1e-6)
                x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                p = px(x, z)
                if p:
                    c = img[p[1], p[0]]
                    if accept(c):
                        add(kind, x, z, c)

streets = [f for f in json.load(open(f"{ROOT}/data/geo/streets.geojson"))["features"] if f["geometry"]["type"] == "LineString" and (f["properties"].get("road_class") or 9) <= 6]
walk("asphalt", streets, 6.0, lambda c: sat(c) < 0.3 and 0.08 < c.mean() < 0.6)
sw = [f for f in json.load(open(f"{ROOT}/data/geo/sidewalks.geojson"))["features"] if f["geometry"]["type"] == "LineString"]
walk("concrete", sw, 5.0, lambda c: sat(c) < 0.2 and 0.35 < c.mean() < 0.85)

out = {"source": "SC RFA orthoimagery (ungraded 2 m mosaic), sampled " + "2026-09-28", "attribution": "Imagery: SC RFA", "districts": {}}
for k, b in buck.items():
    row = {}
    for kind, cols in b.items():
        if kind == "concrete" and len(cols) > 40:  # brightest quartile: the pavement, not the verge mixed into a 2 m pixel
            arr = np.array(cols); cols = list(arr[arr.mean(1) >= np.quantile(arr.mean(1), 0.6)])
        row[kind] = med(cols)
        row[kind + "_n"] = len(cols)
    out["districts"][k] = row
json.dump(out, open(f"{ROOT}/tools/textures/aerial_palette_{SRC}.json", "w"), indent=1)
for k, r in out["districts"].items():
    print(f"{k:22s} roof={r['roof']} ({r['roof_n']})  asphalt={r['asphalt']} ({r['asphalt_n']})  concrete={r['concrete']} ({r['concrete_n']})")
