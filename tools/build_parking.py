#!/usr/bin/env python3
"""Project data/geo/parking.geojson (county lots / decks, WGS84) into the game frame for the parked-car scatter
(world_builder._parked_lots): game/data/parking_lots.json = [{"k": "lot"|"garage"|"other", "ring": [[x, z], ...]}], the
outer ring and interior islands of every polygon whose centroid is within R metres of the Main Street landmark, area 250 m2 or more.
Run: python3 tools/build_parking.py --write
For the independent outer survey only (never regenerate the central lot stream):
python3 tools/build_parking.py --corridors --write"""
import json, math
from pyproj import Transformer
from shapely.geometry import Polygon
from shapely import make_valid
from shapely.strtree import STRtree

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("game/data/corridor_parking.json" if "--corridors" in _s.argv else "game/data/parking_lots.json")  # b36: real data build only with --write (docs/TESTING.md)
R = 2200.0
frame = json.load(open('data/geo/frame.json'))
tr = Transformer.from_crs("EPSG:4326", frame['projection'], always_xy=True)
mst = next(l for l in json.load(open('game/data/landmarks.json')) if l['id'] == 'main_street')
if "--corridors" in _s.argv:
    from corridor_parking import generate
    corridors = generate(json.load(open('game/data/parking_lots.json')), mst, R)
    with open('game/data/corridor_parking.json', 'w') as output:
        json.dump(corridors, output, separators=(',', ':'))
    raise SystemExit(0)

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
        holes = [[list((round(e, 1), round(-n, 1))) for e, n in (tr.transform(x, y) for x, y in hole)] for hole in poly[1:]]
        shape = Polygon(ring, holes)
        if not shape.is_valid:
            # Decimetre projection can collapse a narrow island/kerb into a
            # self-intersection. Preserve polygonal pieces rather than dropping
            # the entire lot when Godot cannot triangulate the broken ring.
            repaired = make_valid(shape)
            pieces = [repaired] if repaired.geom_type == 'Polygon' else list(repaired.geoms)
            for piece in pieces:
                if piece.geom_type != 'Polygon' or piece.area < 1.0:
                    continue
                rec = {'k': f['properties'].get('kind', 'lot'), 'ring': [list(p) for p in piece.exterior.coords]}
                if piece.interiors: rec['holes'] = [[list(p) for p in h.coords] for h in piece.interiors]
                out.append(rec)
        else:
            rec = {'k': f['properties'].get('kind', 'lot'), 'ring': [list(p) for p in ring]}
            if holes: rec['holes'] = holes
            out.append(rec)
# Stable source-order ownership removes even small county parcel overlaps.
# Difference keeps holes, so an earlier lot's landscape island does not erase
# later asphalt. This is offline work; the runtime adds no overlap-search cost.
lot_indices = [i for i, rec in enumerate(out) if rec['k'] == 'lot']
shapes = [Polygon(out[i]['ring'], out[i].get('holes', [])) for i in lot_indices]
tree = STRtree(shapes)
owned = []
resolved = {}
for i, shape in enumerate(shapes):
    piece = shape
    for j in sorted(int(j) for j in tree.query(shape) if int(j) < i):
        piece = piece.difference(owned[j])
    owned.append(piece)
    parts = [piece] if piece.geom_type == 'Polygon' else list(piece.geoms)
    resolved[lot_indices[i]] = []
    for part in parts:
        if part.geom_type != 'Polygon' or part.area < 1.0: continue
        rec = {'k': 'lot', 'ring': [list(p) for p in part.exterior.coords]}
        if part.interiors: rec['holes'] = [[list(p) for p in h.coords] for h in part.interiors]
        resolved[lot_indices[i]].append(rec)
out = [part for i, rec in enumerate(out) for part in resolved.get(i, [rec])]
json.dump(out, open('game/data/parking_lots.json', 'w'), separators=(',', ':'))
print(len(out), "polygons", sum(1 for o in out if o['k'] == 'garage'), "garages")
