"""Select small commercial forecourts outside the original Main Street survey.
Run via build_parking.py. Requires the shipped GCB1 building survey and Shapely 2.1+.
"""
from collections import Counter, defaultdict
import math
import struct

import numpy as np
import shapely as geo

from build_corridor_buildings import GAME, blocked, layer, read

MAX_LOTS = 320
MAX_AREA = 550_000  # m² of terrain-fitted pavement across the whole map


def storefronts():
    data = (GAME / 'data/corridor_buildings.bin').read_bytes()
    magic, count = struct.unpack_from('<4sI', data)
    assert magic == b'GCB1'
    pos = 8
    for _ in range(count):
        n, tag = struct.unpack_from('<I11xB', data, pos)
        pos += 16
        ring = np.frombuffer(data, '<f4', n * 2, pos).reshape(n, 2)
        yield geo.Polygon(ring), tag >> 5 in (1, 3)  # strip or office
        pos += n * 8
    assert pos == len(data)


def reservations(world, central):
    # Reject a whole site near an interaction or a house, including its walk.
    places = read('places')
    points = list(places['hammock_spots'].values()) + [p['xz'] for p in places['bcycle']]
    points += [p[key] for p in read('content/story_places').values() for key in ('xz', 'face_xz') if key in p]
    points += [[p['x'], p['z']] for p in read('content/spots')['spots']
               + read('lifestyle')['homes'] + read('lifestyle')['venues']]
    yield geo.points(points + world['churches']), 14
    catalog = {m['name']: m for m in read('../assets/v2/buildings/house_catalog')['modules']}
    homes = []
    for group in read('content/residential').values():
        for name, x, z, angle, sx, sz, walk in group:
            house = catalog[name]
            front = np.array([math.cos(angle), math.sin(angle)])
            side = np.array([-front[1], front[0]])

            def point(u, v):
                return [x, z] + side * (u * sx) - front * (v * sz)

            lo, hi = house['visual_bounds_godot_m']
            homes.append(geo.Polygon([point(u[0], v[2]) for u, v in
                                      ((lo, lo), (hi, lo), (hi, hi), (lo, hi))]))
            if walk:
                step = house['markers_godot_m']['stairs_entry']
                start = point(step[0], step[2])
                homes.append(geo.LineString([start, start + walk * front]))
    yield homes, 2.5
    yield [geo.Polygon(p['ring']) for p in central], 3
    yield layer('parking', lambda p: p.get('kind') != 'lot')[0], 1
    yield [geo.Polygon(r) for park in places['parks'] for r in park['rings']], 3
    yield layer('parks')[0], 3


def access_points():
    # content.gd moves restaurant markers to the order windows. Some transit
    # records are empty when the stop is intentionally out of service.
    data = read('content/street_access')
    points = [p[:2] for kind in ('restaurants', 'stops', 'hammocks') for p in data[kind].values() if len(p) >= 2]
    points += [p[:2] for p in data['bcycle']]
    points += [s['order'][:2] for s in read('../assets/v3/north/north_shops')['shops']]
    return geo.STRtree(geo.points(points))


def bays(lot, street, stops, access, display=False):
    # One short row facing an actual long edge. Keep an open aisle behind
    # every vehicle and leave the toe of the row clear of corner radii.
    # One longer display row only along the surveyed Laurens forecourts.
    limit = 8 if display else (4 if lot.area > 1500 else 2)
    best = []
    xy = geo.get_coordinates(lot.exterior)
    edges = np.diff(xy, axis=0)
    lengths = np.linalg.norm(edges, axis=1)
    for i in sorted(np.flatnonzero(lengths >= 13),
                    key=lambda j: geo.Point((xy[j] + xy[j+1]) / 2).distance(street)):
        side = edges[i] / lengths[i]
        inward = np.array([-side[1], side[0]])  # oriented CCW
        row = []
        for offset in np.arange(3.5, lengths[i] - 3, 3.3):
            q = xy[i] + side * offset + inward * 4
            if (stops.query(geo.Point(q), predicate='dwithin', distance=16).size
                    or access.query(geo.Point(q), predicate='dwithin', distance=8.1).size):
                continue
            if lot.contains(geo.Point(q).buffer(3.5)) and lot.contains(geo.Point(q + inward * 5).buffer(2)):
                row.append([round(float(v), 2) for v in q] + [round(math.atan2(-inward[1], -inward[0]), 5)])
                if len(row) >= limit:
                    break
        if len(row) >= 2 and len(row) > len(best):
            best = row
            if not display or len(row) == limit:
                break
    return best


def clipped(shapes, groups):
    cuts = defaultdict(list)
    for group, margin in groups:
        tree = geo.STRtree(group)
        for i, j in zip(*tree.query(shapes, predicate='dwithin', distance=margin)):
            cuts[i].append(tree.geometries[j].buffer(margin, quad_segs=3))
    for i, source in enumerate(shapes):
        yield source.difference(geo.union_all(cuts[i]))


def generate(central, mst, radius):
    world = read('world')
    roads = [r for r in world['roads'] if r['class'] in ('primary', 'secondary', 'trunk') and r['name']]
    streets = geo.STRtree([geo.LineString(r['pts']) for r in roads])
    places = read('places')
    stops = geo.STRtree(geo.points(list(places['restaurants'].values()) + [p['xz'] for p in places['ambient_food']]))
    access = access_points()
    buildings = list(storefronts())
    shops = geo.STRtree([p for p, shop in buildings if shop])
    focus = geo.union_all([geo.Polygon(p['outer'], p['holes']) for p in read('focus')['polygons']])
    geo.prepare(focus)
    raw, _ = layer('parking', lambda p: p.get('kind') == 'lot')
    origin = geo.Point(mst['x'], mst['z'])
    # Retain intact compact lots first. Survey the visible portion of
    # larger Laurens forecourts separately with the remaining budget.
    ok = (geo.is_valid(raw) & geo.covers(focus, raw) & (geo.get_type_id(raw) == 3)
          & (geo.distance(raw, origin) > radius + 2) & (geo.area(raw) >= 400))
    raw = raw[ok]
    laurens = geo.union_all([geo.LineString(r['pts']) for r in roads if r['name'] == 'Laurens Road'])
    strip = laurens.buffer(42)
    frontage = raw[geo.intersects(raw, strip)]
    frontage = frontage[geo.distance(frontage, shops.geometries[shops.nearest(frontage)]) <= 35]
    raw = raw[(geo.area(raw) <= 9500) & (geo.get_num_interior_rings(raw) <= 5)]
    near = geo.distance(raw, streets.geometries[streets.nearest(raw)]) <= 36
    near &= geo.distance(raw, shops.geometries[shops.nearest(raw)]) <= 35
    reserved = list(reservations(world, central))
    for obstacles, margin in reserved:
        near[geo.STRtree(obstacles).query(raw, predicate='dwithin', distance=margin)[0]] = False
    raw = raw[near]

    # Share street widths, sidewalk, water, trail and authored exclusions with
    # the shell bake. Clip crossings before choosing a row or drawing a curb.
    zones, props = layer('zoning', lambda p: p['zoning'] == 'PK')
    exclusions = [([p for p, _ in buildings], 1.0), *blocked(world, zones, [p['zoning'] for p in props])]
    candidates = []
    for i, shape in enumerate(clipped(raw, exclusions)):
        source = raw[i]
        if shape.area < source.area * .62 or shape.geom_type != 'Polygon':
            continue
        # Inset before simplifying and rounding to decimetres. Check the
        # final outline (including every island) against the clipped survey.
        p = geo.set_precision(shape.buffer(-.9, join_style='mitre').buffer(.54, join_style='mitre').simplify(.26), .1)
        if (p.geom_type != 'Polygon' or p.area < 350 or p.minimum_clearance < .22
                or geo.get_num_coordinates(p) > 105 or not shape.covers(p)):
            continue
        street = streets.nearest(p)
        distance = p.distance(streets.geometries[street])
        if distance > 38:
            continue
        score = distance + min(20, p.distance(shops.geometries[shops.nearest(p)])) * .5
        candidates.append((score, i, street, geo.orient_polygons(p)))

    # Spread the budget across the city before returning to denser blocks.
    cells = Counter()
    ranked = []
    for score, i, street, p in sorted(candidates):
        cell = (int(p.centroid.x // 280), int(p.centroid.y // 280))
        ranked.append((cells[cell], score, i, street, p))
        cells[cell] += 1
    # GPATS Realizing Laurens Road, pp. 22–24. Large dealership and
    # shopping lots wrap several buildings. Fit just the street edge of
    # omitted lots, preserving islands and the compact lots' first claim.
    occupied = geo.STRtree([p for _, _, _, p in candidates])
    skip = occupied.query(frontage, predicate='intersects')[0]
    band = geo.intersection(np.delete(frontage, skip), strip)
    for i, shape in enumerate(clipped(band, exclusions + reserved)):
        inset = shape.buffer(-1.2, join_style='mitre').buffer(.45, join_style='mitre')
        for part in geo.get_parts(inset):
            p = geo.set_precision(part.simplify(.45), .1)
            if (p.geom_type != 'Polygon' or not 350 <= p.area <= 8000 or p.minimum_clearance < .22
                    or geo.get_num_coordinates(p) > 150 or not shape.covers(p)):
                continue
            street = streets.nearest(p)
            ranked.append((len(candidates), p.distance(laurens), i, street, geo.orient_polygons(p)))
    out, owned = [], []
    names = Counter()
    area = 0
    for _, _, _, street, p in sorted(ranked, key=lambda entry: entry[:4]):
        if area + p.area > MAX_AREA or any(p.intersects(q) for q in owned):
            continue
        display = p.area >= 1800 and p.intersects(strip)
        cars = bays(p, streets.geometries[street], stops, access, display)
        rec = {'k': 'lot', 'ring': list(p.exterior.coords)[:-1], 'cars': cars}
        if p.interiors:
            rec['holes'] = [list(h.coords)[:-1] for h in p.interiors]
        out.append(rec)
        owned.append(p)
        names[roads[street]['name']] += 1
        area += p.area
        if len(out) >= MAX_LOTS:
            break
    print(len(out), 'corridor lots,', round(area), 'm²,', sum(len(p['cars']) for p in out),
          'candidate cars, nearest roads:', names.most_common(18))
    return out
