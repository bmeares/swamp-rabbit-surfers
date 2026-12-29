#!/usr/bin/env python3
"""Read-only county provenance, access, geometry and budget checks for native corridor parking."""
import json
from build_corridor_buildings import GAME, road_widths
from corridor_parking import MAX_AREA, MAX_LOTS, access_points, layer, read, reservations, storefronts
import numpy as np
import shapely as geo


def check():
    lots = read('corridor_parking')
    central = read('parking_lots')
    world = read('world')
    mst = next(l for l in read('landmarks') if l['id'] == 'main_street')
    source = geo.STRtree(layer('parking', lambda p: p.get('kind') == 'lot')[0])
    polygons = [geo.Polygon(p['ring'], p.get('holes', [])) for p in lots]
    assert 150 <= len(lots) <= MAX_LOTS and sum(geo.area(polygons)) <= MAX_AREA
    assert all(p['k'] == 'lot' for p in lots) and all(geo.is_valid(polygons))
    assert all(geo.distance(polygons, geo.Point(mst['x'], mst['z'])) > 2200)
    assert all(source.query(p, predicate='covered_by').size for p in polygons)
    pairs = geo.STRtree(polygons).query(polygons, predicate='intersects')
    assert np.all(pairs[0] == pairs[1])
    for group, margin in reservations(world, central):
        assert not geo.STRtree(group).query(polygons, predicate='dwithin', distance=margin).size
    assert not geo.STRtree([shape for shape, _ in storefronts()]).query(polygons, predicate='intersects').size
    roads = [geo.LineString(r['pts']).buffer(width / 2 + .8)
             for r, width in road_widths(world['roads'])]
    paths = [geo.LineString(r).buffer(1.8) for r in world['sidewalks']]
    sites = [geo.Polygon(r) for r in world['water'] + world['parks']]
    sites += [geo.Polygon(json.loads(line)['pts']) for line in (GAME / 'data/buildings.json').read_text().splitlines()]
    assert not geo.STRtree(roads + paths + sites).query(polygons, predicate='intersects').size
    laurens = geo.union_all([geo.LineString(r['pts']) for r in world['roads'] if r['name'] == 'Laurens Road'])
    cars = []
    for row, shape in zip(lots, polygons):
        if len(row['cars']) > 4:
            assert len(row['cars']) <= 8 and shape.area >= 1800 and shape.distance(laurens) <= 42
        for x, z, angle in row['cars']:
            assert np.isfinite(angle) and shape.contains(geo.Point(x, z).buffer(3.2))
            cars.append(geo.Point(x, z))
    places = read('places')
    stops = list(places['restaurants'].values()) + [p['xz'] for p in places['ambient_food']]
    assert not geo.STRtree(geo.points(stops)).query(cars, predicate='dwithin', distance=15).size
    assert not access_points().query(cars, predicate='dwithin', distance=8).size
    # 3.3 m stall spacing with room for centimetre rounding. Check across
    # lots too, including frontages split by driveways.
    a, b = geo.STRtree(cars).query(cars, predicate='dwithin', distance=3.28)
    assert np.all(a == b)
    assert len(cars) >= len(lots)
    assert sum(len(q.interiors) for q in polygons) > 50
    print(f'CORRIDOR PARKING PASS {len(lots)} lots, {len(cars)} candidate cars, {sum(geo.area(polygons)):.0f} m²')


if __name__ == '__main__':
    check()
