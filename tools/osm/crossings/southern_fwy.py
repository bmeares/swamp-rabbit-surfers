"""I-85 from Ridge Road to Woodruff Road. FHWA SC24 structures 2977, 3287,
3289, 2976 and 8072 with Greenville 2026 Pictometry. Game carriageways and OSM
abutments are kept. Heights fit the approach DEM. Floor levels under the decks
and exact bent stations are estimated from the terrain, aerials and span counts.
"""
import numpy as np
from shapely.geometry import LineString, Point

import path_grade as pg

CELL = 5.7    # a terrain triangle touching a ribbon edge has corners this far out
EASE = 6.     # half window rounding the profile knots
RUN = 9.      # blend back to the existing grade at both ends of a profile
# County rail line under I-85 (data/geo/railroads.geojson). Its bed is a cut in the DEM.
RAIL = [(6569.66, 3360.61), (6554.63, 3329.11), (6542.90, 3298.72), (6534.00, 3271.00), (6528.69, 3254.73)]

# decks: OSM way, end levels, bent stations, approach ways (deck second or later),
#   approach end beyond each joint. Extra branches share the deck's profile.
# lower: ways in order, knots of (metres from the first deck, level). None = existing.
SITES = (
    dict(name="Old Sulphur Springs Road", cls="tertiary", walk=1.7, paint=1, bank=13., decks=(
        (37183321, "76214,27330|76416,27938", (22.2, 22.5), (31.3,),
         (("75919,26474|76214,27330",), ("76437,28026|76416,27938", "76992,29539|76437,28026")), (86., 66.)),
        (None, "76214,27330|76416,27938", (22.2, 22.5), (),
         ((), ("76437,28026|76416,27938", "76437,28026|76992,29539")), (0., 66.))),
         lower=((("77159,26906|65742,32953",), ((-74, None), (-28, 16.2), (40, 16.05), (164, None))),
                (("73899,29489|79891,25169",), ((-166, None), (-50, 16.1), (28, 16.15), (64, None))))),
    dict(name="Ridge Road", cls="tertiary", walk=0., paint=1, bank=9., decks=(
        (37434586, "52827,37842|53138,38402", (31.7, 32.), (12., 31.35, 51.4),
         (("53195,29988|52827,37842",), ("53138,38402|57348,45352",)), (45., 32.)),),
         lower=((("58358,35417|41666,47227",), ((-86, None), (10, 25.7), (62, None))),
                (("34080,49148|55483,36638",), ((-66, None), (-10, 25.75), (36, 25.6), (112, None))))),
    dict(name="", cls="motorway", walk=0., paint=7, bank=9., decks=(
        (37434588, "59291,35101|58594,35340", (17.4, 18.3), (12., 34.8, 58.),
         (("60941,34522|59462,35040", "59462,35040|59291,35101"), ("58594,35340|58358,35417", "58358,35417|41666,47227")),
         (40., 42.)),
        (37434590, "58740,35514|59439,35275", (18.2, 17.3), (16., 39.6, 62.),
         (("57193,36035|58740,35514",), ("59439,35275|59545,35238", "59545,35238|65253,33309")), (44., 54.))),
         lower=((("57680,33872|58449,34760", "58449,34760|59270,35693", "59270,35693|60221,36796"),
                 ((-50, None), (-24, 11.75), (62, None))),
                (("62522,39110|59731,35963", "59731,35963|58933,35033", "58933,35033|57916,33862"),
                 ((-68, None), (-30, 11.1), (20, 11.5), (44, None))))),
    dict(name="", cls="motorway", walk=0., paint=7, bank=9., decks=(
        (37435722, "65742,32953|65195,33138", (7.4, 7.4), (22.6, 38.4),
         (("77159,26906|65742,32953",), ("65195,33138|62054,34173",)), (30., 54.)),
        (37435724, "65253,33309|65806,33123", (7.4, 7.4), (20.1, 35.9),
         (("59545,35238|65253,33309",), ("65806,33123|73899,29489",)), (50., 30.))),
         lower=((RAIL, ((-52, None), (-20, 0.), (20, 0.), (44, None))),)),
    dict(name="Woodruff Road", cls="secondary", walk=1.7, med=1, paint=6, bank=8., decks=(
        (37435726, "89295,17858|90000,18413", (37.84, 37.35), (31.5, 58.),
         (("88630,17384|89295,17858",), ("90000,18413|90366,18591",)), (20., 30.)),
        (655415109, "90091,18311|89397,17799", (37.35, 37.82), (30., 55.8),
         (("90366,18591|90091,18311",), ("89397,17799|89309,17744", "89309,17744|87238,16241")), (30., 20.))),
         lower=((("92509,15703|89622,17866", "89622,17866|88557,18664"),
                 ((-108, None), (-30, 31.2), (12, 31.5), (128, None))),
                (("82163,23536|92509,15935",), ((-114, None), (-20, 31.35), (12, 31.4), (84, None))))),
)


def _chain(roads, keys):
    """Points of consecutive ways, each turned to follow the one before."""
    lines = [pg.clean(roads[k]["pts"]) for k in keys]
    if len(lines) > 1 and lines[0][-1] not in (lines[1][0], lines[1][-1]):
        lines[0].reverse()
    out = lines[0]
    for line in lines[1:]:
        if line[0] != out[-1]:
            line.reverse()
        if line[0] != out[-1]:
            raise ValueError(f"Resurvey the road joints along {keys}")
        out = out + line[1:]
    return out


class _Route:
    """A graded stretch of road: stations from `zero`, a rounded profile and its reach over the raster."""

    def __init__(self, R, pts, zero, hw, knots):
        self.pts, self.hw = pts, hw
        self.zero = LineString(pts).project(Point(zero))
        self.u = [k[0] for k in knots]
        self.y = [R.at(*self.point(u)) if y is None else y for u, y in knots]

    def point(self, u):
        return LineString(self.pts).interpolate(self.zero + u).coords[0]

    def level(self, u):
        return np.mean([np.interp(u + o, self.u, self.y) for o in np.linspace(-EASE, EASE, 13)], axis=0)

    def reach(self, X, Z):
        d, u = pg.nearest_on(*pg.polyline_frame(self.pts), X, Z)
        u = u - self.zero
        self.d, self.s = d, u
        self.target = self.level(u)
        self.on = pg.smoothstep(0, RUN, np.minimum(u - self.u[0], self.u[-1] - u))
        self.near = (np.maximum(d - self.hw, 0) + .05) ** -2.


def _mix(routes, values):
    return sum(r.near * v for r, v in zip(routes, values)) / sum(r.near for r in routes)


def _grade(R, upper, lower, bank):
    """One blend of the approaches, the floor below and the ground around them."""
    ends = np.array([r.point(u) for r in upper + lower for u in np.arange(r.u[0], r.u[-1] + 4, 4)])
    J, I, X, Z = R.box(*(ends.min(0) - 40), *(ends.max(0) + 40))
    for r in upper + lower:
        r.reach(X, Z)
    # Distance from the ground each level must hold: the approaches with a pad inside both joints, the full roads below.
    side = [np.maximum(r.d - r.hw - CELL, 0) for r in upper]
    depth = [np.maximum(np.minimum(r.s, r.span - r.s) - CELL, 0) for r in upper]
    high = np.min([np.hypot(d, s) for d, s in zip(side, depth)], axis=0) + 1e-6
    foot = [np.maximum(r.d - r.hw - CELL, 0) for r in lower]
    low = np.min(foot, axis=0)
    top, floor = (_mix(rs, [r.target for r in rs]) for rs in (upper, lower))
    # Under a deck the fill leaves the joint at 1:1 or steeper, so it clears the slab.
    ground = np.maximum(floor, np.minimum((top * low + floor * high) / (low + high), top - np.min(depth, axis=0)))
    keep = np.max([r.on * (1 - pg.smoothstep(0, bank, d)) for r, d in zip(upper + lower, side + foot)], axis=0)
    R.h[J, I] += (ground - R.h[J, I]) * keep


def _bent(R, route, station, levels, axis, hw):
    """Two columns under the slab, in line with the road or track below."""
    c = np.array(route.point(station))
    step = np.subtract(route.point(station + .5), route.point(station - .5))
    reach = min(hw * .65 / abs(step[0] * axis[1] - step[1] * axis[0]), hw * .85)
    cols = [[round(x, 2), round(z, 2), round(R.at(round(x, 2), round(z, 2)), 3)] for x, z in (c - axis * reach, c + axis * reach)]
    return dict(cols=cols, dir=[float(axis[1]), float(-axis[0])],
                top=float(np.interp(station, [0, route.span], levels)))


def apply(R, world, spans):
    roads = {pg.key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) > 1}
    for site in SITES:
        upper, lower, decks = [], [], []
        hw = pg.ROAD_W[site["cls"]] / 2
        for way, key, levels, bents, (before, after), (back, ahead) in site["decks"]:
            road = roads[key]
            length = LineString(road["pts"]).length
            if (road["class"], road["name"]) != (site["cls"], site["name"]) or not 57 < length < 90:
                raise ValueError(f"Resurvey {site['name'] or 'I-85'} at {key}")
            slope = (levels[1] - levels[0]) / length
            # Hold the deck's own grade through both joints so the triangles there are flat.
            knots = [(-12, levels[0] - 12 * slope), (length + 12, levels[1] + 12 * slope)]
            knots = [(-back, None)] * bool(before) + knots + [(length + ahead, None)] * bool(after)
            route = _Route(R, _chain(roads, (*before, key, *after)), road["pts"][0], hw + site["walk"], knots)
            route.span = length
            upper.append(route)
            if way:
                decks.append((way, key, levels, bents, route))
        first = LineString(roads[site["decks"][0][1]]["pts"])
        for keys, knots in site["lower"]:
            line = keys if keys is RAIL else _chain(roads, keys)
            cross = LineString(line).intersection(first)
            if cross.geom_type != "Point":
                raise ValueError(f"Resurvey the crossing under {site['name'] or 'I-85'}")
            lower.append(_Route(R, line, cross, 5. if keys is RAIL else pg.ROAD_W[roads[keys[0]]["class"]] / 2, knots))
        _grade(R, upper, lower, site["bank"])
        # Mean direction of the roads below, whichever way each is drawn.
        run = np.array([np.subtract(r.point(12), r.point(-12)) for r in lower])
        axis = (run * np.sign(run @ run[0])[:, None]).sum(0)
        axis /= np.hypot(*axis)
        for way, key, levels, bents, route in decks:
            slab = LineString(roads[key]["pts"]).buffer(hw + 5, cap_style="flat")
            under = [k for keys, _ in site["lower"] if keys is not RAIL for k in keys if slab.intersects(LineString(roads[k]["pts"]))]
            spans[key] = dict(way=way, hw=hw, walk_m=site["walk"], thick=.9, paint=site["paint"], y=list(levels),
                              piers=[_bent(R, route, u, levels, axis, hw) for u in bents], under=under)
            if "med" in site:
                spans[key]["med"] = site["med"]
