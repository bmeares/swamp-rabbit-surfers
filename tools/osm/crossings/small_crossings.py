"""Small rail and creek crossings that the bare-earth raster cut through their streets.

No street, trail or modeled water runs underneath, so each notch is closed as an
embankment and gets no deck. East Washington Street is a culvert in life (SC NBI
732). The others are short bridges over rails or creeks the game does not draw.
Heights follow the ground on both sides and are estimates.
"""
import math
import numpy as np
from scipy.interpolate import CubicSpline
import path_grade as pg

BANK = 0.6     # fall of the new shoulders, m per m

# Street, OSM way, its first and last point, metres regraded before and after
# it, level width on the (-, +) side of the line. The width takes in the walks
# and, on Millennium and Poinsett, the other carriageway. Then inner knots
# {metres from the first point: height} where one easy curve is not enough.
SITES = [
    ("North Pleasantburg Drive", 37721376, (2379.4, -4907.5), (2340.2, -4938.5), 22, 24, 18, 17, {}),
    ("North Pleasantburg Drive", 37721378, (2251.1, -5004.1), (2195.0, -5027.4), 22, 26, 20, 16, {}),
    ("Millennium Boulevard", 57832721, (7120.4, 3531.6), (7094.0, 3538.7), 54, 88, 26, 12, {}),
    ("Worley Road", 159763239, (930.6, -4448.9), (927.9, -4425.3), 46, 150, 8, 9, {0: 46.1, 24: 46.4, 50: 46.2, 95: 45.0}),
    ("Dallas Road", 1115600409, (6702.3, 5021.5), (6716.2, 5030.0), 22.5, 26, 8, 8, {}),
    ("Queen Street", 58666676, (-1747.0, -767.6), (-1762.8, -810.5), 14, 20, 9, 9, {}),
    ("East Washington Street", 65698550, (1555.5, -470.4), (1578.6, -478.0), 74, 28, 15, 14, {}),
    ("Paddington Avenue", 1131415853, (648.1, -3252.7), (645.6, -3261.4), 16, 38, 8, 11, {}),
    ("McDaniel Avenue", 45286610, (874.6, -138.6), (874.5, -111.9), 20, 17, 9, 14, {}),
    ("Spartanburg Street", 588449633, (1552.8, -1518.2), (1544.8, -1505.7), 20, 24, 8, 10, {}),
    ("Poinsett Highway", 49292216, (-2925.7, -8834.5), (-2926.1, -8793.3), 16, 16, 26, 10, {}),
    ("Pendleton Road", 162135953, (-3014.9, -317.9), (-3046.0, -318.3), 14, 14, 10, 11, {}),
    ("West Washington Street", 61984128, (-1609.8, -2047.2), (-1645.6, -2095.5), 14, 14, 9, 9, {}),
]


def _onward(roads, name, tip, back, reach):
    """The street followed `reach` metres on from the end `tip`, straight ahead where it stops."""
    out, used = [tip], {(back, tip)}
    while reach > 1e-6:
        line = next((p for r in roads if r.get("name") == name and len(r["pts"]) > 1
                     for p in ([tuple(q) for q in r["pts"]], [tuple(q) for q in r["pts"]][::-1])
                     if p[0] == out[-1] and (p[1], p[0]) not in used and (p[0], p[1]) not in used), None)
        prev = out[-2] if len(out) > 1 else back
        if line is None:
            line = [out[-1], tuple(2*a - b for a, b in zip(out[-1], prev))]
            line[1] = tuple(a + (b - a)*reach/math.dist(*line) for a, b in zip(line[0], line[1]))
        used.add((line[1], line[0]))
        for a, b in zip(line, line[1:]):
            d = math.dist(a, b)
            if d < 1e-6:
                continue
            out.append(b if d <= reach else tuple(p + (q - p)*reach/d for p, q in zip(a, b)))
            reach -= d
            if reach <= 1e-6:
                break
    return out[1:]


def apply(R, world, spans):
    for name, way, a, b, before, after, neg, pos, knots in SITES:
        road, = (r for r in world["roads"] if r.get("name") == name
                 and tuple(r["pts"][0]) == a and tuple(r["pts"][-1]) == b)
        pts = [tuple(p) for p in road["pts"]]
        line = _onward(world["roads"], name, a, pts[1], before)[::-1] + pts + _onward(world["roads"], name, b, pts[-2], after)
        _bed(R, world, line, neg, pos, {before + s: y for s, y in knots.items()},
             14 if name == "Millennium Boulevard" else 10,
             keep_junction=name == "East Washington Street", keep_porch=name == "Poinsett Highway")

    # Queen terminates at a crest on Cain. Carry the junction across the
    # falling shoulders on both legs of Cain, including its north walk.
    tip = (-1766.6, -821.6)
    cain, = (r["pts"] for r in world["roads"] if r.get("name") == "Cain Street" and list(tip) in r["pts"])
    k = cain.index(list(tip))

    def leg(p, reach):
        return tuple(a + (b - a)*reach/math.dist(tip, p) for a, b in zip(tip, p))

    _bed(R, world, [leg(cain[k-1], 29), tip, leg(cain[k+1], 32.5)], 9, 9, {29: 26.55}, 14, trim=2.5)

    # The 4 m grid straddles the walk on Pleasantburg and the fixed SRT
    # crossing on East Washington. Tie those two edges into their banks.
    for x, z, y in (
        (2256, -4984, 60.15), (2256, -4980, 59.75), (2260, -4980, 59.55), (2260, -4976, 59.15),
        (1588, -496, -15.35), (1592, -496, -15.63), (1596, -492, -15.17), (1596, -488, -15.01),
        (1600, -476, -15.3), (1600, -472, -15.32),
    ):
        R.h[round((z - R.tlz)/pg.PX), round((x - R.tlx)/pg.PX)] = y


def _bed(R, world, line, neg, pos, knots, ease, trim=0, keep_junction=False, keep_porch=False):
    xy, seg, ln, cum = pg.polyline_frame(line)
    ground = lambda s: R.at(np.interp(s, cum, xy[:, 0]), np.interp(s, cum, xy[:, 1]))
    end = cum[-1]
    at = {0.: ground(0), **knots, end: ground(end)}
    slope = [np.clip((ground(s + 6) - ground(s)) / 6, -.08, .08) for s in (0, end - 6)]
    bed = CubicSpline(list(at), list(at.values()), bc_type=((1, slope[0]), (1, slope[1])))
    wide = max(neg, pos) + 16
    j, i, x, z = R.box(*(xy.min(0) - wide), *(xy.max(0) + wide))
    d, s = pg.nearest_on(xy, seg, ln, cum, x, z)
    k = np.clip(np.searchsorted(cum, s) - 1, 0, len(seg) - 1)
    side = seg[k, 0]*(z - xy[k, 1]) - seg[k, 1]*(x - xy[k, 0])
    over = np.maximum(0, d - np.where(side < 0, neg, pos))
    old = R.h[j, i]
    new = np.clip(old, bed(s) - BANK*over, bed(s) + BANK*over)
    w = pg.smoothstep(trim, ease, np.minimum(s, end - s)) * (1 - pg.smoothstep(12, 16, over))
    for t in world["trail"]:   # the trail keeps its own bed
        t = np.array(t)
        if len(t) > 1 and (t.min(0) < xy.max(0) + wide).all() and (t.max(0) > xy.min(0) - wide).all():
            w = w * pg.smoothstep(7.7, 10, pg.nearest_on(*pg.polyline_frame(t), x, z)[0])
    if keep_porch:  # Preserve the existing northbound shoulder and roadside grade.
        w[(x >= -2912) & (z <= -8824)] = 0
    if keep_junction:  # Keep every cell shared with Cleveland Park Drive.
        w[((x <= 1488) & (z >= -452)) | ((x <= 1492) & (z >= -444))] = 0
    R.h[j, i] = old + w*(new - old)
