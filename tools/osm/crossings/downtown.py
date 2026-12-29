"""Greenville street crossings. FHWA NBI SC 2024 records 2538/2539, 5066,
3299/3307 and City 2026 Pictometry. Estimated profiles in game metres, before
road lift. Use the game approach widths and allow extra clearance for traffic.
https://www.fhwa.dot.gov/bridge/nbi/2024/delimited/SC24.txt
https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer
"""

import numpy as np
import path_grade as pg
from shapely.geometry import LineString


def _frame(x, z, origin, axis):
    dx, dz = np.array(axis) / np.linalg.norm(axis)
    x, z = x - origin[0], z - origin[1]
    return dx * x + dz * z, dx * z - dz * x


def _blend(h, level, weight):
    h += (level - h) * weight


def _fade(distance, inner, outer):
    return 1 - pg.smoothstep(inner, outer, distance)


def _profile(s, knots):
    return np.interp(s, *zip(*knots))


def apply(R, world, spans):
    roads = {pg.key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) >= 2}

    def add(name, key, way, length, hw, heights, under, walk=1.65, **extra):
        road = roads[key]
        line = LineString(road["pts"])
        assert key not in spans
        assert road["name"] == name and not road.get("bridge") and abs(line.length - length) < 0.01
        assert all(roads[k]["name"] == n and line.crosses(LineString(roads[k]["pts"])) for k, n in under)
        spans[key] = dict(way=way, hw=hw, y=heights, walk_m=walk, thick=0.9, piers=[], under=[k for k, n in under], **extra)
        return line

    # US 29. Each is one span. The historic road_hw shrinks the short ways
    # in isolation; both approaches are a single 10 m two-way road.
    church = "North Church Street"
    park = add(
        church,
        "10471,-11917|10656,-12071",
        41419153,
        24.071,
        5.0,
        [-0.32, -0.92],
        [("4956,-14179|10793,-11877", "East Park Avenue")],
        walk=1.1,
    )
    stone = add(
        church,
        "14109,-15045|14228,-15250",
        41427386,
        23.704,
        5.0,
        [6.9, 6.9],
        [("13639,-15502|14539,-10873", "East Stone Avenue")],
        walk=1.1,
    )
    for deck, axis, top, bottom, bank in (
        (
            park,
            (34.1, 17.9),
            [
                (-62, 0.49),
                (-42, -0.02),
                (-19, -0.62 + 19 * 0.6 / park.length),
                (18, -0.62 - 18 * 0.6 / park.length),
                (40, -2.95),
                (57, -3.33),
            ],
            [(-52, -5.65), (-32, -6.25), (-10, -6.97), (9, -7.21), (44, -8.85), (56, -9.5)],
            6.95,
        ),
        (
            stone,
            (19.5, 18.7),
            [(-54, 4.78), (-40, 5.05), (-16, 6.9), (16, 6.9), (39, 5.12), (52, 5.18)],
            [(-57, 3.79), (-50, 3.37), (-18, 0.44), (-7, -0.5), (7, -1.23), (20, -1.96), (50, -4.98)],
            8.1,
        ),
    ):
        cx, cz = deck.centroid.coords[0]
        J, I, x, z = R.box(cx - 67, cz - 67, cx + 67, cz + 67)
        h = R.h[J, I]
        s, d = _frame(x, z, (cx, cz), np.diff(deck.coords, axis=0)[0])
        u, v = _frame(x, z, (cx, cz), axis)
        # Protect the landing samples on both sides of each skew abutment.
        road = _fade(abs(d), 11, 16) * _fade(abs(s), 45, 65)
        if deck is stone:
            road *= pg.smoothstep(-55, -40, s)
        _blend(h, _profile(s, top), road)
        slot = _fade(abs(v), 12, 17) * _fade(abs(u), 42, 60)
        keep = (abs(v) >= bank) & (abs(s) > 9.5)
        if deck is stone:
            keep &= (abs(v) > 10) | (abs(d) < 7.8)
            slot *= _fade(u, 38, 52)
        slot *= 1 - keep * road
        _blend(h, _profile(u, bottom), slot)
        if deck is stone:
            # Leave the two houses on the low side of Church and their porch pads in place.
            for a, b in ((1413.1, -1486.2), (1443.2, -1526.9)):
                _blend(h, R.h[J, I], _fade(np.hypot(x - a, z - b), 4.6, 5.35))
        R.h[J, I] = h

    # Reginald Cooper White Jr. Bridge. Opposite directions, both medians
    # on the left. Townes and the foot of Central Avenue share the low bed.
    townes = [("2444,-11056|3443,-14565", "Townes Street")]
    academy = "North Academy Street"
    east = add(academy, "2882,-13289|3301,-13284", 117831632, 41.978, 4.25, [], townes, med=1, paint=5)
    west = add(academy, "3364,-13371|2886,-13378", 183589381, 47.925, 4.22, [], townes, med=1, paint=5)
    J, I, x, z = R.box(220, -1384, 386, -1270)
    h = R.h[J, I]
    u, v = _frame(x, z, (310.6, -1334.1), (-17.3, 60.8))
    s = x - 310.0
    d = z + 1334.1 - 0.0026 * s * s
    y = _profile(s, [(-60, 12.84), (-37, 12.16), (-25, 11.58), (-18, 11.58), (16, 10.0), (31, 10.0), (50, 9.42)])
    y = np.where(abs(s) < 20, 11.58 - 1.58 * pg.smoothstep(292, 324, x), y)
    _blend(h, y, _fade(abs(d), 15, 19) * _fade(abs(s), 47, 60))
    _blend(
        h,
        _profile(u, [(-44, 4.5), (-24, 3.96), (-10, 3.94), (10, 4.23), (40, 6.8), (55, 7.3)]),
        _fade(abs(v), 11.6, 14.2) * _fade(abs(u), 32, 52),
    )
    # Preserve the grade into Central, which climbs west from Townes.
    central = -1359.5 + 0.35 * np.clip(286 - x, 0, 42)
    _blend(
        h,
        3.96 + 0.114 * np.clip(306 - x, 0, 68),
        _fade(abs(z - central), 7.5, 9.3) * _fade(abs(x - 282), 46, 58) * pg.smoothstep(7, 10, v),
    )
    R.h[J, I] = h

    # NBI 5066 has three spans, main opening 24.4 m. Shift the west
    # bents out a little to clear the mapped walkway alongside Townes.
    street = LineString(roads[townes[0][0]]["pts"])
    for deck, direction in ((east, 1), (west, -1)):
        rec = spans[pg.key_of(deck.coords[0], deck.coords[-1])]
        xs = [deck.interpolate(f, normalized=True).x for f in np.linspace(0, 1, 33)]
        rec["y"] = (11.58 - 1.58 * pg.smoothstep(292, 326, np.array(xs))).tolist()
        cross = deck.project(deck.intersection(street))
        for offset in (-13.8, 12.2):
            station = cross + direction * offset
            mid = np.array(deck.interpolate(station).coords[0])
            tangent = np.array(deck.interpolate(station + 0.1).coords[0]) - mid
            tangent /= np.linalg.norm(tangent)
            cols = []
            for side in (-2.45, 3.2):
                a, b = mid + side * tangent[::-1] * [-1, 1]
                cols.append([float(a), float(b), R.at(a, b)])
            level = np.interp(station, np.linspace(0, deck.length, len(rec["y"])), rec["y"])
            rec["piers"].append({"u": station, "top": float(level), "dir": tangent.tolist(), "cols": cols})

    # Cleveland and Camperdown span both directions of US 29. The two
    # western approaches split at the same junction. Leave the Church
    # viaduct and its approaches in church_bridge.gd alone.
    lower = [("3409,185|2310,3017", "South Church Street"), ("2883,1834|3409,185", "South Church Street")]
    cleveland = 5.68 - 1.55 * pg.smoothstep(6, 43, np.linspace(0, 49.937, 33))
    camperdown = 5.68 + 1.08 * pg.smoothstep(13, 40, np.linspace(0, 49.258, 33))
    add("Cleveland Street", "2757,1488|3024,1910", 45091885, 49.937, 4.0, cleveland.tolist(), lower, walk=1.35)
    # The Cleveland fork runs through the first two south parapet sections.
    add("East Camperdown Way", "2713,1341|3187,1475", 45091886, 49.258, 4.0, camperdown.tolist(), lower, walk_start=[7.5, 0.0])
    J, I, x, z = R.box(213, 40, 362, 260)
    h = R.h[J, I]
    s, d = _frame(x, z, (296, 148), (-0.345, 0.939))
    # Upper banks, including the short block between the two east ends.
    u, v = _frame(x, z, (271.3, 134.1), (47.4, 13.4))
    m, n = _frame(x, z, (275.7, 148.8), (26.7, 42.2))
    w = np.maximum(_fade(abs(v), 10, 16) * _fade(abs(u - 24), 45, 63), _fade(abs(n), 10, 16) * _fade(abs(m - 25), 48, 63))
    w = np.maximum(w, _fade(abs(d + 26), 9, 14) * _fade(abs(s - 17), 24, 30))
    west_y = _profile(u, [(-28, 4.18), (-8, 5.68), (14, 5.68), (40, 6.76), (54, 6.76), (80, 7.87)])
    east_y = _profile(m, [(-12, 5.68), (6, 5.68), (43, 4.13), (57, 4.13), (82, 2.18)])
    _blend(h, west_y + (east_y - west_y) * np.clip((v - 8) / 32, 0, 1), w)
    # Keep the skewed shoulder below the Cleveland slab.
    _blend(h, 5.68 - 1.55 * pg.smoothstep(5, 39, m), _fade(abs(n), 6.6, 10) * pg.smoothstep(0, 9, m) * _fade(m, 52, 57))
    slot = _fade(abs(d), 14, 16.5)
    # A 4 m grid triangle reaches from the skew cut back to each landing.
    slot[(d > 13.55) & (m < 5.5) & (m > -8) & (abs(n) < 7)] = 0
    slot[(d < -15) & (m > 42)] = 0
    slot[(d < -15) & (u > 43) & (abs(v) < 10)] = 0
    _blend(
        h,
        _profile(s, [(-80, 3.12), (-63, 2.46), (-45, 1.33), (-10, -0.62), (25, -2.14), (60, -3.14), (86, -5.35), (101, -6.3)]),
        slot * _fade(abs(s), 79, 99),
    )
    R.h[J, I] = h

    # Reedy View Drive. The mapped NW street stops at the abutment.
    # Cut only the river core here, outside the Linky Stone garden paths.
    reedy = add("Reedy View Drive", "-3115,-4293|-2982,-4123", 407269311, 21.584, 3.0, [5.53, 5.53], [])
    assert any(LineString(row).crosses(reedy) for row in world["river"] if len(row) > 1)
    J, I, x, z = R.box(-344, -459, -280, -388)
    h = R.h[J, I]
    s, d = _frame(x, z, (-306, -422.5), (13.3, 17.0))
    u, v = _frame(x, z, (-305.8, -422.8), (23.6, -33.4))
    _blend(h, 5.53, _fade(abs(s), 17, 24) * _fade(abs(d), 8, 12))
    _blend(h, 0.95 - 0.015 * u, _fade(abs(v), 4.67, 4.78) * _fade(abs(u), 15, 29))
    # Leave the garden walk (gis_313_0) and its raster neighbours intact.
    keep = (x >= -292) & (z <= -412)
    h[keep] = R.h[J[keep], I[keep]]
    R.h[J, I] = h
