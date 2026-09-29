#!/usr/bin/env python3
"""Project data/geo/parking.geojson (county lots / decks, WGS84) into the game frame for the parked-car scatter
(world_builder._parked_lots): game/data/parking_lots.json = [{"k": "lot"|"garage"|"other", "ring": [[x, z], ...]}], the
outer ring of every polygon whose centroid is within R metres of the Main Street landmark, area 250 m2 or more.
Run: python3 tools/build_parking.py"""
import json, math
from pyproj import Transformer

R = 2200.0
frame = json.load(open('data/geo/frame.json'))
tr = Transformer.from_crs("EPSG:4326", frame['projection'], always_xy=True)
mst = next(l for l in json.load(open('game/data/landmarks.json')) if l['id'] == 'main_street')
out = []
for f in json.load(open('data/geo/parking.geojson'))['features']:
    g = f['geometry']
    polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
    for poly in polys:
        ring = [(round(e, 1), round(-n, 1)) for e, n in (tr.transform(x, y) for x, y in poly[0])]
        cx = sum(p[0] for p in ring) / len(ring)
        cz = sum(p[1] for p in ring) / len(ring)
        if math.hypot(cx - mst['x'], cz - mst['z']) > R:
            continue
        area = abs(sum(ring[i][0] * ring[(i + 1) % len(ring)][1] - ring[(i + 1) % len(ring)][0] * ring[i][1] for i in range(len(ring)))) / 2
        if area < 250.0:
            continue
        out.append({"k": f['properties'].get('kind', 'lot'), "ring": [list(p) for p in ring]})
json.dump(out, open('game/data/parking_lots.json', 'w'), separators=(',', ':'))
print(len(out), "polygons", sum(1 for o in out if o['k'] == 'garage'), "garages")
