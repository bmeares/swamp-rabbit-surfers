"""Fit Greenville County residential outlines to the game's original house catalog.

Run python3 tools/bake_residential.py --write (numpy, shapely >= 2.1, pyproj).
Without --write, reproduce and compare the committed, address-free placement list.
Sources: GCGIS database design p.37 (812 only), data/geo/frame.json and
buildings.geojson. Architectural references: NRHP 87000678 photograph set
(Woodside porch rows), Greenville Historic Resources Survey 2017 pp. 47-49,
121-122 (Nicholtown and Eastover). No photos or parcel records are inputs.
"""
import argparse
import json
import math
import zlib
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import shapely as s
from pyproj import Transformer

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'game/data'
GEO = ROOT / 'data/geo'
OUT = DATA / 'content/residential.json'
CATALOG = ROOT / 'game/assets/v2/buildings/house_catalog.json'
LOCAL = {'residential', 'living_street', 'unclassified', 'tertiary'}
DEFAULT = {'craftsman': .32, 'ranch': .35, 'cape_cod': .18, 'split_level': .15}
# Preserve the full grounds, including the play area behind the building.
COMMUNITY = s.box(1985, 480, 2077, 611)


def read(name):
    return json.loads((DATA / (name + '.json')).read_text())


def projected(name, transform, accept=lambda _: True):
    features = json.loads((GEO / (name + '.geojson')).read_text())['features']
    features = [f for f in features if f['geometry'] and accept(f['properties'])]
    geometry = s.transform([s.geometry.shape(f['geometry']) for f in features],
                           transform, interleaved=False)
    return geometry, [f['properties'] for f in features]


def occupied(places, world, transform):
    existing = [json.loads(line)['pts'] for line in (DATA / 'buildings.json').read_text().splitlines() if line.strip()]
    existing.extend(e['p'] for v in read('content/nb_footprints').values() for e in v)
    existing.extend(e['p'] for e in read('content/mill_village'))
    existing.extend(r for p in places['parks'] for r in p['rings'])
    existing.extend(world['parks'] + world['water'] + [read('zoo_boundary')['ring']])
    existing.extend(e['ring'] for e in read('parking_lots'))
    areas = list(s.buffer([s.Polygon(r) for r in existing if len(r) >= 3], 0))
    areas.append(COMMUNITY.buffer(6))
    widths = {'motorway': 14, 'trunk': 12, 'primary': 10, 'secondary': 9,
              'tertiary': 8, 'living_street': 5, 'pedestrian': 4, 'cycleway': 3}
    areas.extend(s.LineString(r['pts']).buffer(widths.get(r['class'], 6) / 2 + .8)
                 for r in world['roads'] if len(r['pts']) > 1)
    for key, margin in [('trail', 8), ('river', 12), ('sidewalks', 1.3)]:
        areas.extend(s.buffer([s.LineString(r) for r in world[key] if len(r) >= 2], margin))
    # The drawn river omits the small tributaries and culverts.
    waterways, _ = projected('water', transform)
    areas.extend(s.buffer(waterways, 4))
    points = list(places['restaurants'].values()) + list(places['hammock_spots'].values())
    points.extend(p['xz'] for p in places['ambient_food'] + places['bcycle'])
    points.extend(p[k] for p in read('content/story_places').values() if isinstance(p, dict)
                  for k in ('xz', 'face_xz') if k in p)
    points.extend(world['churches'])
    places_by_id = read('lifestyle')
    for p in read('landmarks') + places_by_id['homes'] + places_by_id['venues'] + read('content/spots')['spots']:
        points.append([p['x'], p['z']])
    areas.extend(s.buffer(s.points(points), 16))
    areas.extend(s.buffer([s.Point(r['at']) for r in read('content/community_sites')], 25))
    return s.STRtree(areas)


MILL_PLATS = {
    'Woodside Mills': 'WOODSIDE', 'O P Mills': 'MILLS MILL', 'Mills Mill': 'MILLS MILL',
    'Union Bleachery': 'UNION BLEACHERY', 'Poe Mill': 'POE MILL', 'Monaghan': 'MONAGHAN',
    'Abney Mills - Brandon': 'BRANDON', 'Judson Mills Village': 'JUDSON',
    'Judson Mills Village Number 2': 'JUDSON',
}


def neighborhood_index(places, project):
    rings = [(s.Polygon(r).buffer(0), p['key']) for p in places['neighborhoods'] for r in p['rings']]
    # Small overlay districts such as Earle Street take priority over North Main.
    rings.sort(key=lambda item: (item[0].area, item[1]))
    tree = s.STRtree([r for r, _ in rings])
    plats, records = projected('neighborhoods', project, lambda p: p.get('kind') == 'subdivision')
    subdivisions = s.STRtree(plats)
    woodside = next(p for p in read('landmarks') if p['id'] == 'woodside_mill')
    mill = s.Point(woodside['x'], woodside['z'])

    def district(point):
        hits = tree.query(point, predicate='intersects')
        if len(hits):
            return rings[min(hits)][1]
        # Streets cross city and plat boundaries. Prefer actual subdivision
        # membership to proximity, especially for later suburbs near mills.
        ids = subdivisions.query(point, predicate='intersects')
        if len(ids):
            return min((MILL_PLATS[records[i]['name']] for i in ids
                        if records[i]['name'] in MILL_PLATS), default='')
        return 'WOODSIDE' if point.distance(mill) < 850 else ''
    return district


def architecture(key, profiles):
    if key == 'UNION BLEACHERY':
        return profiles['MONAGHAN']['architecture_mix']
    if key in ('HOLLINGSWORTH PARK', 'VERDAE'):
        # Only detached lots qualify. The profile's townhouse rows and
        # mixed-use buildings belong to other county feature classes.
        return {'colonial': .35, 'craftsman': .35, 'foursquare': .2, 'tudor_cottage': .1}
    return profiles.get(key, {}).get('architecture_mix', DEFAULT)


def fit(polygon, road, mix, catalog, height):
    """Orient a surveyed rectangle toward its road and fit the entire porch and roof."""
    rect = polygon.minimum_rotated_rectangle
    c = rect.centroid
    x, z = c.coords[0]
    px, pz = road.interpolate(road.project(c)).coords[0]
    edges = np.diff(s.get_coordinates(rect), axis=0)
    lengths = np.linalg.norm(edges, axis=1)
    if min(lengths) < 4.5 or polygon.area < .45 * rect.area:
        return
    axes = edges / lengths[:, None]
    i = int(np.argmax(axes @ [px - x, pz - z]))
    depth, width = lengths[i], lengths[i - 1]
    fx, fz = axes[i]
    # Seed each parcel independently. A corrected outline in a different
    # subdivision must not repaint or change the style of this house.
    seed = zlib.crc32(f'{x:.1f},{z:.1f}'.encode())
    choices = []
    for style, weight in mix.items():
        md = catalog.get('house_' + style)
        if not md or not weight:
            continue
        lo, hi = md['visual_bounds_godot_m']
        w, d = hi[0] - lo[0], hi[2] - lo[2]
        # Shallow plans sometimes exclude the steps from the survey.
        sx, sz = min(1.16, width / w), min(1.16, max(depth / d, min(.8, (depth + 1.6) / d)))
        if min(sx, sz) < .70:
            continue
        # Prefer close fits and keep the small cottages common on mill streets.
        error = abs(math.log(width / w)) + abs(math.log(depth / d)) + abs(math.log(height / hi[1]))
        choices.append((weight * math.exp(-3 * error), md, sx, sz))
    if not choices:
        return
    pick = (seed / 2**32) * sum(row[0] for row in choices)
    for weight, md, sx, sz in choices:
        pick -= weight
        if pick <= 0:
            break
    name = md['name']
    if seed & 1 and name + '_alt' in catalog:
        name += '_alt'
    lo, hi = md['visual_bounds_godot_m']
    # Center the visual extent in the survey rectangle. Catalog origin is
    # the body center with the porch projecting toward local -Z.
    sx, sz = round(sx, 3), round(sz, 3)
    along = (lo[2] + hi[2]) * sz / 2
    side = (lo[0] + hi[0]) * sx / 2
    x, z = round(x + along * fx + side * fz, 2), round(z + along * fz - side * fx, 2)
    angle = round(math.atan2(fz, fx), 5)
    fx, fz = math.cos(angle), math.sin(angle)

    def point(u, v):
        return x - fz * u * sx - fx * v * sz, z + fx * u * sx - fz * v * sz

    roof = s.Polygon([point(a[0], b[2]) for a, b in [(lo, lo), (hi, lo), (hi, hi), (lo, hi)]])
    if roof.distance(road) < 4.8:
        return
    # The small offset porch on a ranch or shotgun has its own approach.
    step = s.Point(point(md['markers_godot_m']['stairs_entry'][0], lo[2]))
    ray = s.LineString([step, (step.x + fx * 32, step.y + fz * 32)])
    reach = step.distance(ray.intersection(road))
    if not math.isfinite(reach):
        reach = 0
    return [name, x, z, angle, sx, sz, reach], roof


def walk_length(row, catalog, obstacles):
    """Clip the entire walk to the first curb, sidewalk or other mapped obstacle."""
    name, x, z, angle, sx, sz, reach = row
    if not 1.8 <= reach <= 22:
        return 0
    stair = catalog[name]['markers_godot_m']['stairs_entry']
    front = np.array([math.cos(angle), math.sin(angle)])
    side = np.array([-front[1], front[0]])
    start = [x, z] + side * sx * stair[0] - front * sz * stair[2]
    strip = s.LineString([start, start + front * reach]).buffer(.85, cap_style='flat')
    hits = obstacles.query(strip, predicate='intersects')
    if not len(hits):
        return 0
    points = s.get_coordinates(s.intersection(obstacles.geometries[hits], strip))
    length = math.floor(min((points - start) @ front) * 10) / 10
    return length if 1.8 <= length <= 16 else 0


def bake():
    world, places = read('world'), read('places')
    profiles = read('content/profiles')
    catalog = {m['name']: m for m in json.loads(CATALOG.read_text())['modules']}
    projection = json.loads((GEO / 'frame.json').read_text())['projection']
    tm = Transformer.from_crs('EPSG:4326', projection, always_xy=True)

    def project(x, y):
        east, north = tm.transform(x, y)
        return east, -north

    roads = [r for r in world['roads'] if len(r['pts']) > 1 and r['class'] not in {'pedestrian', 'cycleway'}]
    lines = s.STRtree([s.LineString(r['pts']) for r in roads])
    # Keep both sides of a street at the focus boundary. Restrict the
    # extension to the nearest block and to frontages on actual game roads.
    focus = s.union_all([s.Polygon(p['outer'], p['holes']).buffer(0) for p in read('focus')['polygons']])
    region = focus.buffer(32)
    s.prepare(region)
    polys, records = projected('buildings', project, lambda p:
                         p.get('source') == 'county' and p.get('feat_code') == 812
                         and 2.4 <= (p.get('height_ft') or 0) * .3048 <= 11.3)
    areas = s.area(polys)
    mask = (areas >= 45) & (areas <= 320) & s.is_valid(polys) & s.covers(region, polys)
    heights = np.array([r['height_ft'] * .3048 for r in records])[mask]
    polys = polys[mask]
    taken = occupied(places, world, project)
    keep = np.ones(len(polys), dtype=bool)
    keep[taken.query(polys, predicate='intersects')[0]] = False
    polys = polys[keep]
    district = neighborhood_index(places, project)
    candidates = []
    for poly, height, i in zip(polys, heights[keep], lines.nearest(s.centroid(polys))):
        road = roads[i]
        line = lines.geometries[i]
        if not road['name'] or road['class'] not in LOCAL or not 5 <= poly.distance(line) <= 35:
            continue
        key = district(poly.centroid)
        if key in ('DOWNTOWN', 'HAYNIE-SIRRINE', 'ALTA VISTA'):
            continue
        mix = architecture(key, profiles)
        result = fit(poly, line, mix, catalog, height)
        if not result:
            continue
        row, roof = result
        if taken.query(roof, predicate='intersects').size:
            continue
        candidates.append((row, roof, key))
    # Check envelope intersections after fitting, with an order independent
    # of county export order. Runtime checks cover additional authored lots.
    candidates.sort(key=lambda entry: entry[0])
    tree = s.STRtree([roof for _, roof, _ in candidates])
    selected = set()
    result = defaultdict(list)
    for i, (row, roof, key) in enumerate(candidates):
        if selected.intersection(tree.query(roof, predicate='intersects')):
            continue
        selected.add(i)
        row[-1] = walk_length(row, catalog, taken)
        result[key or 'OTHER'].append(row)
    return dict(sorted(result.items()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    data = bake()
    print(sum(map(len, data.values())), 'houses', {k: len(rows) for k, rows in data.items()})
    print(Counter(row[0].removesuffix('_alt') for rows in data.values() for row in rows))
    payload = '{\n' + ',\n'.join(json.dumps(key) + ':[\n' + ',\n'.join(
        json.dumps(row, separators=(',', ':')) for row in rows) + '\n]' for key, rows in data.items()) + '\n}\n'
    if args.write:
        temp = OUT.with_suffix('.tmp')
        temp.write_text(payload)
        temp.replace(OUT)
    elif not OUT.exists() or OUT.read_text() != payload:
        raise SystemExit('Residential placement data is stale')


if __name__ == '__main__':
    main()
