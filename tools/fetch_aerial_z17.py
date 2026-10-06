#!/usr/bin/env python3
"""Fetch the SC RFA z17 aerial tiles that cover the game's focus polygons (+150 m) into the shared tile cache.

Cache: assets-src/aerial/tiles/sc/17/{y}/{x}.jpg (same layout tools/bwg/export_aerial.py writes; gitignored),
a .404 marker for a missing tile. 8 concurrent requests, 6 tries with backoff.
Owner: trees round (build3). Used by tools/build_tree_points.py.
"""
import json, math, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from pyproj import Transformer
from shapely.geometry import Polygon, box
from shapely.ops import unary_union

ROOT = Path(__file__).resolve().parents[1]
TILES = ROOT / 'assets-src' / 'aerial' / 'tiles' / 'sc'
URL = 'https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}'
TM = '+proj=tmerc +lat_0=34.84545 +lon_0=-82.40113 +k=1 +x_0=0 +y_0=0 +ellps=WGS84 +units=m +no_defs'
UA = 'SwampRabbitSurfers-trees/1.0 (+bennett@swamprabbitanalytics.com)'
Z = 17


def tile_of(lon, lat, z=Z):
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n
    return x, y


def focus_tiles(margin_m=150.0):
    f = json.load(open(ROOT / 'game' / 'data' / 'focus.json'))
    to_ll = Transformer.from_crs(TM, 'EPSG:4326', always_xy=True)
    polys = []
    for s in f['polygons']:
        polys.append(Polygon([(p[0], -p[1]) for p in s['outer']]).buffer(margin_m))  # TM (e, n) = (x, -z)
    u = unary_union(polys)
    ll = []
    for g in (u.geoms if hasattr(u, 'geoms') else [u]):
        xs, ys = g.exterior.xy
        lon, lat = to_ll.transform(np.array(xs), np.array(ys))
        ll.append(Polygon(list(zip(lon, lat))))
    ull = unary_union(ll)
    minx, miny, maxx, maxy = ull.bounds
    x0, y1 = tile_of(minx, miny)
    x1, y0 = tile_of(maxx, maxy)
    out = []
    n = 2 ** Z
    for ty in range(int(y0), int(y1) + 1):
        for tx in range(int(x0), int(x1) + 1):
            # tile lon/lat box
            lon0 = tx / n * 360 - 180
            lon1 = (tx + 1) / n * 360 - 180
            lat_a = math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * ty / n))))
            lat_b = math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * (ty + 1) / n))))
            if ull.intersects(box(lon0, lat_b, lon1, lat_a)):
                out.append((tx, ty))
    return out


def fetch(t):
    tx, ty = t
    p = TILES / str(Z) / str(ty) / f'{tx}.jpg'
    if p.exists() or p.with_suffix('.404').exists():
        return 'cache'
    p.parent.mkdir(parents=True, exist_ok=True)
    for i in range(6):
        try:
            req = urllib.request.Request(URL.format(z=Z, y=ty, x=tx), headers={'User-Agent': UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                data = r.read()
            p.write_bytes(data)
            return 'ok'
        except urllib.error.HTTPError as e:
            if e.code == 404:
                p.with_suffix('.404').write_bytes(b'')
                return '404'
            time.sleep(2 ** i)
        except Exception:
            time.sleep(2 ** i)
    return 'fail'


if __name__ == '__main__':
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("aerial tiles under data/ / game/data")  # b36: real data build only with --write (docs/TESTING.md)
    tl = focus_tiles()
    print('tiles', len(tl), flush=True)
    res = {}
    t0 = time.time()
    with ThreadPoolExecutor(8) as ex:
        for i, r in enumerate(ex.map(fetch, tl)):
            res[r] = res.get(r, 0) + 1
            if i % 200 == 0:
                print(i, res, round(time.time() - t0), 's', flush=True)
    print('done', res)
