"""I-385 east of downtown. FHWA SC24 structures 8554, 4124, 8075, 3885
and Greenville 2026 Pictometry. Retain game carriageways and OSM abutments.
Heights fit the approach DEM. Bent rows are estimated from span counts,
aerial shoulders and actual rendered median gaps, in metres normal to I-385.
"""
import numpy as np
from shapely.geometry import LineString, Point

import path_grade as pg


# Road, OSM ways, lower way keys (eastbound first), freeway bed (y, slope),
# deck parabola (y, slope north, crown coefficient), bent offsets, blend limits S/N/E-W.
_EAST = "56110,-11534|72086,-455"
_SITES = (
    ("Patewood Drive", {37794563: "69261,-2709|69798,-3527"},
     (_EAST, "72234,-599|65834,-6508", "69384,-7137|72421,-781"),
     (29.20, -.015), (35.95, 0., .00018), (-33.5, -11.7, 11.5, 34.), (115, 130, 56)),
    ("North Pleasantburg Drive", {37794568: "41149,-13516|41166,-14414", 244626538: "40925,-14401|40917,-13507"},
     ("40586,-13843|49152,-14151", "41492,-14124|20307,-9536"),
     (33.85, -.005), (42.2, -.018, .00012), (-17., 24.), (91, 124, 111)),
    ("Roper Mountain Road", {148875217: "79733,5877|79256,6609", 477384943: "79370,6676|79852,5934"},
     ("77853,4870|85158,10080", "82764,8565|77988,4704"),
     (40.72, .009), (47.83, .030, .00024), (-24., -2.2, 19.5), (85, 85, 77)),
    ("Haywood Road", {148875893: "60316,-10514|60157,-9618", 298351032: "60314,-9561|60471,-10457"},
     (_EAST, "64346,-7883|56458,-11656"),
     (47.6, -.007), (54.98, .033, .00018), (-30., -2.9, 24.), (85, 85, 77)),
)


def apply(R, world, spans):
    roads = {pg.key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) >= 2}
    for name, ways, under, bed, crown, rows, reach in _SITES:
        decks = [LineString(roads[k]["pts"]) for k in ways.values()]
        lower = [LineString(roads[k]["pts"]) for k in under]
        if any(roads[k]["class"] != "motorway" for k in under[:2]) or (
                len(under) == 3 and roads[under[2]]["name"] != "Frontage Road"):
            raise ValueError(f"Recheck roads below {name}")
        kind = roads[next(iter(ways.values()))]["class"]
        width = pg.ROAD_W[kind] * .5
        for k, line in zip(ways.values(), decks):
            if (roads[k]["name"] != name or roads[k]["class"] != kind or
                    len(line.coords) != (7 if name == "Patewood Drive" else 2) or
                    not 86 < line.length < 99 or
                    not all(line.crosses(route) for route in lower) or k in spans):
                raise ValueError(f"Recheck {name} crossing {k}")
        ends = np.array([[line.coords[0], line.coords[-1]] for line in decks])
        c = ends.mean(axis=(0, 1))
        station = lower[0].project(Point(c))
        east = np.subtract(lower[0].interpolate(station + 1).coords[0],
                           lower[0].interpolate(station - 1).coords[0]) / 2
        normal = np.array([east[1], -east[0]])
        chords = ends[:, 1] - ends[:, 0]
        axis = np.sign(chords @ normal) @ chords
        axis /= np.linalg.norm(axis)
        side = np.array([axis[1], -axis[0]])

        def grade(u):
            return crown[0] + u * (crown[1] - u * crown[2])

        # One continuous cut across both freeway lanes, including Frontage
        # at Patewood. Reserve interpolation room at both lips.
        j, i, x, z = R.box(*(c - 150), *(c + 150))
        q = np.stack((x, z), axis=-1) - c
        s, u = q @ east, q @ axis
        offset = np.max(abs((ends - c) @ side))
        shoulder = offset + width + 8
        bank = 1 - pg.smoothstep(shoulder, shoulder + 14, abs(q @ side))
        # Blend out past the rough crest at Patewood and SC 291.
        limit = np.where(u < 0, reach[0], reach[1])
        approach = bank * pg.smoothstep(0, 23, limit - abs(u))
        # Continue the freeway across its short way splits at Pleasantburg.
        lanes = np.array([line.interpolate(line.project(Point(c))).coords[0] for line in lower[:2]])
        t = q @ normal
        south, north = (lanes - c) @ normal
        dist = np.maximum(south - t, t - north) - 8
        fade = pg.smoothstep(42, reach[2], abs(s))
        if len(under) == 3:
            # Continue east past the skewed DEM ridge and the bend in Frontage.
            frontage = pg.nearest_on(*pg.polyline_frame(roads[under[2]]["pts"]), x, z)[0]
            dist = np.minimum(dist, frontage - 4.5)
            fade = np.where(s > 0, pg.smoothstep(96, 115, s), fade)
        cut = (1 - pg.smoothstep(5.7, 18, dist)) * (1 - fade)
        # Interpolate across the shoulder left between the two protected
        # strips, even where the bridge crosses I-385 at a skew.
        inner = np.min(abs((ends - c) @ axis)) - 5.5
        room = np.maximum(0, dist - 4)
        ramp = room / np.maximum(.01, room + np.maximum(0, inner - abs(u)))
        base = R.h[j, i]
        base += approach * (grade(u) - base)
        weight = np.maximum(cut, approach) * (1 - ramp)
        R.h[j, i] = base + weight * (bed[0] + bed[1] * s - base)

        for (way, k), line in zip(ways.items(), decks):
            pts = roads[k]["pts"]
            xx, zz, us = pg.sample_line(pts)
            profile = grade((np.column_stack((xx, zz)) - c) @ axis)
            profile[0], profile[-1] = R.at(*pts[0]), R.at(*pts[-1])
            piers = []
            t = (np.asarray(pts) - c) @ normal
            order = np.argsort(t)
            cum = pg.polyline_frame(pts)[-1]
            for row in rows:
                step = np.interp(row, t[order], cum[order])
                p = np.array(line.interpolate(step).coords[0])
                cols = [[*a, R.at(*a)] for a in (p - east * width * .60, p + east * width * .60)]
                piers.append(dict(cols=cols, dir=normal.tolist(), top=float(np.interp(step, us, profile))))
            # All three divided pairs run with the median on Godot +orthogonal.
            # OSM records three or four lanes on the divided ways (some
            # are short turn pockets). At game width only three fit.
            divided = len(decks) > 1
            spans[k] = dict(y=profile.tolist(), hw=width, walk_m=1.7, med=int(divided), paint=7 if divided else 1,
                            thick=.95, piers=piers, under=list(under), way=way)
