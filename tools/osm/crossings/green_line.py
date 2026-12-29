"""Keith and Hillside over I-385, Pleasantburg over the Green Line.

City of Greenville 2024/2026 orthophotos and FHWA 2024 NBI SC 3890, 4140,
1054. Elevations fit the local approach contours in the 4 m terrain grid.
"""
import numpy as np

from path_grade import key_of, smoothstep


def _line(roads, key, name):
    road = roads[key]
    a, b = np.array(road["pts"], float)
    kind = "primary" if name == "North Pleasantburg Drive" else "tertiary"
    if road["name"] != name or road["class"] != kind or key_of(a, b) != key:
        raise ValueError(f"Resurvey {name} at {key}")
    return a, b


def _bent(R, centre, axis, top):
    # Cap parallel to the lower corridor, even on the skewed freeway bridges.
    cols = []
    for x, z in (centre - 3.3 * axis, centre + 3.3 * axis):
        cols.append([round(x, 3), round(z, 3), round(R.at(x, z), 3)])
    return dict(cols=cols, dir=[axis[1], -axis[0]], top=float(top))


def _freeway(R, roads, spans, key, name, way, under, levels, limits, median):
    a, b = _line(roads, key, name)
    length = np.linalg.norm(b - a)
    along = (b - a) / length
    motorway = ["41492,-14124|20307,-9536", "16552,-9438|35854,-10630"]
    for route, segment in zip(motorway, under):
        road = roads[route]
        pts = road["pts"]
        if road["class"] != "motorway" or not any(
                key_of(*pair) == key_of(*segment) for pair in zip(pts, pts[1:])):
            raise ValueError(f"Resurvey I-385 under {name}")
    axis = np.subtract(under[0][0], under[0][1])
    axis /= np.linalg.norm(axis)
    J, I, X, Z = R.box(*(a - 135), *(a + 135))
    x, z = X - a[0], Z - a[1]
    s = along[0] * x + along[1] * z
    t = along[1] * x - along[0] * z
    v = axis[0] * x + axis[1] * z
    n = axis[0] * z - axis[1] * x

    # Remove both carriageways' DEM humps. The abutment cutoffs are measured
    # across the motorway, including the terrain triangles at the skew joints.
    start, end = limits
    grade = (levels[1] - levels[0]) / length
    if name == "Keith Drive":
        floor = 24.30 + .039 * (v + 9) + .022 * (n - median)
        ramp = np.interp(s, [-76, -30, -8, length + 8, length + 46],
                         [26.6, 29.6, levels[0] - grade * 8, levels[1] + grade * 8, 30.8])
        run, approach = 53., (42, 56)
    else:
        floor = -10.2 - .002 * (v + 16) + .022 * (n - median)
        ramp = np.interp(s, [-68, -10, length + 10, length + 44],
                         [-8.64, levels[0] - grade * 10, levels[1] + grade * 10, -.1])
        run, approach = 40., (60, 73)
    bed = (1 - smoothstep(run, run + 26, abs(v + median * .5))) * (
        1 - smoothstep(0, 10, np.maximum(start - n, n - end)))
    bank = R.h[J, I] * (1 - bed) + floor * bed
    upper = (1 - smoothstep(11, 21, abs(t))) * (1 - smoothstep(*approach, -s)) * (
        1 - smoothstep(26, 43, s - length))
    upper *= (n <= start) | (n >= end)
    R.h[J, I] = bank * (1 - upper) + ramp * upper

    f = median / (axis[0] * (b - a)[1] - axis[1] * (b - a)[0])
    bent = _bent(R, a + f * (b - a), axis, np.interp(f, [0, 1], levels))
    spans[key] = dict(way=way, hw=4., walk_m=1.7, thick=.9, paint=1, y=levels,
                      piers=[bent], under=motorway)


def apply(R, world, spans):
    roads = {key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) > 1}
    _freeway(R, roads, spans, "34706,-9834|34982,-9343", "Keith Drive", 37803189,
             [((3628.2, -1139.2), (3457.4, -943.7)), ((3476.5, -937.5), (3585.4, -1063.0))],
             [30.9, 31.6], (3.7, 47.2), 25.4)
    # Way 1360330768 marks the bike lane on the existing Hillside deck.
    # Giving it another slab would put two concrete rails in the travel lanes.
    _freeway(R, roads, spans, "21323,-9494|20915,-9042", "Hillside Drive", 37803191,
             [((2171.2, -924.2), (2030.7, -953.6)), ((2001.9, -937.6), (2130.1, -911.5))],
             [-4.05, -1.92], (5.3, 48.6), 27.15)

    # Both halves of SC 291 share a grade. Restore the railbed between the
    # approach contours. Keep both rows of supports outside the trail.
    profiles = [("36388,-784|36244,-416", 332287316), ("36372,-386|36508,-745", 359172255)]
    name = "North Pleasantburg Drive"
    a, b = _line(roads, profiles[0][0], name)
    along = (b - a) / np.linalg.norm(b - a)
    trail = (3620.9, -62.1), (3657.4, -52.6)
    if not any(key_of(p, q) == key_of(*trail) for line in world["trail"] for p, q in zip(line, line[1:])):
        raise ValueError("Resurvey the Green Line under Pleasantburg")
    axis = np.subtract(trail[1], trail[0])
    axis /= np.linalg.norm(axis)
    normal = np.array([-axis[1], axis[0]])
    crossing = (trail[0] - a) @ normal
    J, I, X, Z = R.box(*(a - 120), *(a + 120))
    x, z = X - a[0], Z - a[1]
    s = along[0] * x + along[1] * z
    t = along[1] * x - along[0] * z
    n = normal[0] * x + normal[1] * z - crossing
    ramp = np.interp(s, [-104, -8, 47, 96], [21.22, 26.3, 28.5, 29.3])
    upper = (1 - smoothstep(16.5, 20, abs(t - 6.4))) * (1 - smoothstep(84, 106, abs(s + 2)))
    bank = R.h[J, I] * (1 - upper) + ramp * upper
    bed = (1 - smoothstep(7, 14, abs(n))) * (1 - smoothstep(22, 37, abs(t - 6.4)))
    R.h[J, I] = bank * (1 - bed) + (22.77 + .003 * t) * bed

    def level(point):
        return float(26.62 + .04 * ((point - a) @ along))

    for key, way in profiles:
        p, q = _line(roads, key, name)
        piers = []
        for row in (crossing - 6.1, crossing + 6.1):
            centre = p + (q - p) * ((row - (p - a) @ normal) / ((q - p) @ normal))
            piers.append(_bent(R, centre, axis, level(centre)))
        spans[key] = dict(way=way, hw=5., walk_m=1.6, med=1, thick=.9, paint=7,
                          y=[level(p), level(q)], piers=piers, under=[])
