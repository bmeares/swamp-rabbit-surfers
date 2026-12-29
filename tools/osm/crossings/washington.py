"""West Washington Street over the Reedy, SC 6680, OSM 61984134.

SCDOT Bridge Package 31, S-147 layout and typical section, Greenville City
2024 and 2026 Pictometry. Use the 40/70/40 ft spans and two traffic lanes.
We keep the game's 8 m streets and its separate SRT truss. The lateral fit,
pier dimensions and elevations are estimates for that geometry.
"""

import numpy as np
import shapely
from shapely.geometry import LineString, Point
from shapely.ops import substring

from crossings.north_trail import _shapes
from path_grade import key_of, smoothstep

KEY = "-17192,-21879|-17471,-22185"
EAST = "-16456,-20955|-17192,-21879"
WEST = "-17471,-22185|-21299,-25091"
TRAIL = "-18370,-23037|-13105,-24036"
RIVER = "-24986,-35019|-17411,-21574"


def apply(R, world, spans):
    ways = {key_of(p[0], p[-1]): p for r in world["roads"] if r.get("name") == "West Washington Street"
            and r["class"] == "tertiary" and len(p := r["pts"]) > 1}
    a, b = np.array(ways[KEY])
    axis = (b - a) / np.linalg.norm(b - a)
    side = np.array([axis[1], -axis[0]])

    # Station zero is the old southeast end. Offset southwest to leave the
    # mapped truss and the full 4 m trail beside it. The old street came
    # within a metre of the trail all the way to the fork on the far bank.
    def point(station, offset):
        return np.round(a + station * axis + offset * side, 3).tolist()

    start, finish, shift = -8., 37.72, 4.5
    deck = [point(start, shift), point(finish, shift)]
    east = ways[EAST][:2] + [point(-33, 2.4), point(-20, 4.), point(-14, shift), deck[0]]
    west = [deck[1], point(45, shift), point(75, 7.), point(108, 9.2), point(125, 11.3),
            point(154, 16.8), point(192.5, 22.1)]
    ribbons = {KEY: deck, EAST: east, WEST: west + ways[WEST][5:]}
    # No side streets join the moved reach. Fail on a new shared vertex.
    moved = {tuple(q) for q in ways[EAST][2:] + ways[WEST][:5]}
    for r in world["roads"]:
        line = r["pts"]
        if len(line) > 1 and key_of(line[0], line[-1]) in ribbons:
            continue
        if any(tuple(q) in moved for q in line):
            raise ValueError("Resurvey the Washington Street approaches")
    trail, = (LineString(l) for l in world["trail"] if len(l) > 1 and key_of(l[0], l[-1]) == TRAIL)
    river, = (LineString(l) for l in world["river"] if len(l) > 1 and key_of(l[0], l[-1]) == RIVER)
    if min(LineString(l).distance(trail) for l in ribbons.values()) < 6.8:
        raise ValueError("Resurvey Washington Street beside the trail")

    j, i, x, z = R.box(*LineString(east[1:] + west).buffer(40).bounds)
    s = (x - a[0]) * axis[0] + (z - a[1]) * axis[1]
    d = (x - a[0]) * side[0] + (z - a[1]) * side[1]
    old = R.h[j, i]
    pts = shapely.points(x, z)

    # Keep the grid triangles terrain.gd samples to set srt_bridge_9's two
    # pad heights, and leave the building on the southeast bank undisturbed.
    pads = Point(-1735.8, -2213.2).union(Point(-1716., -2190.6))
    hold = _shapes(x, z, pads) | ((s < -55) & (d > 5.8))
    y0, y1 = 7.02, 7.83
    top = y0 + (y1 - y0) * (s - start) / (finish - start)

    # The river bends sharply at the truss. Open the channel under both
    # decks, then return to the existing bed upstream and downstream.
    hit = trail.intersection(river)
    at = river.project(hit)
    reach = substring(river, at - 44, at + 32)
    dr = shapely.distance(reach, pts)
    bed = 3.8 + .007 * (s - 14) - .008 * d
    h = np.minimum(old, bed + .55 * np.maximum(dr - 4., 0.))
    h = np.where(_shapes(x, z, reach), bed, h)
    h = old + (h - old) * smoothstep(-34, -19, d) * (1 - smoothstep(22, 30, d)) * (1 - smoothstep(30, 38, s))

    # Leave a cell diagonal of support at the abutments. Cut the banks
    # under the slab enough to expose both bents.
    edge = np.minimum(s - start, finish - s)
    recess = np.clip(.50 * (edge - 5.7), 0, 2.75)
    h = np.minimum(h, top - recess + .65 * np.maximum(abs(d - shift) - 6.9, 0.) + np.maximum(-edge, 0.))

    def profile(line, width, level, fade, bank):
        shape = LineString(line).buffer(width, cap_style="flat")
        dist = shapely.distance(shape, pts)
        weight = np.where(_shapes(x, z, shape), 1., 1. - smoothstep(1, bank, dist))
        return h + (level - h) * weight * fade

    low = np.interp(s, [-65, -13], [12.42, y0])
    h = profile(east, 4., low, smoothstep(-66, -60, s), 9)
    high = np.interp(s, [42, 52, 69, 90, 109, 128, 154, 180, 207],
                     [7.93, 8.38, 7.85, 7.94, 8.28, 8.85, 9.47, 9.73, 10.])
    h = profile(west, 4., np.where(s < 42, top, high), 1 - smoothstep(165, 193, s), 8)

    # Grade the trail's landings into its fixed pads. The path turns
    # northeast immediately off the southeast end of the 30 m truss.
    t = trail.project(hit)
    se = substring(trail, t + 15, t + 40)
    nw = substring(trail, t - 43, t - 15)
    h = profile(se.coords, 2., np.interp(d, [-30, -11, -4], [6.88, 6.9, 7.05]), smoothstep(-25, -13, d), 5)
    h = profile(nw.coords, 2., np.interp(s, [30., 42., 52.], [7.66, 7.93, 8.44]), 1 - smoothstep(47, 57, s), 5)
    # Keep the 90 cm cap beams above ground. The approach blending
    # would otherwise bury the columns in the banks under the deck.
    h = np.where(edge >= 0., np.minimum(h, top - recess + np.maximum(abs(d - shift) - 4., 0.)), h)
    h = np.where((abs(d - shift) < 7.) & (edge >= 0.), np.minimum(h, top), h)
    R.h[j, i] = np.where(hold, old, h)

    piers = []
    for station in (start + 12.192, finish - 12.192):
        cols = []
        for offset in (-2.6, 2.6):
            p = point(station, shift + offset)
            base = min(R.at(*(p + u * axis + v * side)) for u in (-.7, .7) for v in (-.55, .55))
            cols.append(p + [round(base, 3)])
        height = np.interp(station, [start, finish], [y0, y1])
        piers.append(dict(cols=cols, dir=axis.tolist(), top=round(height, 3)))
    spans[KEY] = dict(way=61984134, hw=4., walk_m=0., thick=.8, paint=1, under=[], piers=piers,
                      y=np.linspace(y0, y1, 13).tolist(), ribbons=ribbons, reroute=True)
