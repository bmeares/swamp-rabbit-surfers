"""Laurens Road over SC 291. 2026 Greenville orthophoto, FHWA NBI SC 4122."""
import numpy as np

from path_grade import key_of, smoothstep


def apply(R, world, spans):
    west, bridge, link, east = ("34731,1970|35107,2220", "35107,2220|35281,2342",
                                "35281,2342|35319,2368", "35319,2368|35606,2572")
    under = ["36036,108|35110,2349", "35190,2384|36372,-386",
             "35110,2349|34715,3130", "34614,3581|35190,2384"]
    roads = {key_of(r["pts"][0], r["pts"][-1]): r for r in world["roads"] if len(r["pts"]) > 1}
    for key in [west, bridge, link, east] + under:
        name = ("Laurens Road" if key not in under else
                "North Pleasantburg Drive" if key in under[:2] else "South Pleasantburg Drive")
        if roads[key]["name"] != name or roads[key]["class"] != "primary":
            raise ValueError(f"Resurvey {name} at {key}")
    a, b = np.array(roads[bridge]["pts"])
    d = (b - a) / np.linalg.norm(b - a)
    side = np.array([d[1], -d[0]])
    low_start, low_next = roads[under[1]]["pts"][:2]
    if low_next != [3582.7, 84.5]:
        raise ValueError("Resurvey North Pleasantburg Drive")
    north = np.subtract(low_next, low_start)
    north /= np.linalg.norm(north)
    if (roads[west]["pts"][-3:-1] != [[3496.7, 212.7], [3503., 216.9]]
            or len(roads[link]["pts"]) != 2):
        raise ValueError("Resurvey Laurens approaches")

    # Work in the two skew road frames. Restore the foot of the cut from
    # the contours on either side. The southern carriageways bend west.
    J, I, X, Z = R.box(3390, 175, 3610, 355)
    s = (X - a[0]) * d[0] + (Z - a[1]) * d[1]
    t = (X - a[0]) * side[0] + (Z - a[1]) * side[1]
    x, z = X - 3518.73, Z - 227.63
    v, e = north[0] * x + north[1] * z, north[0] * z - north[1] * x
    off = e - .066 * np.minimum(v + 10, 0)
    bed = np.interp(v, [-80, -7, 7, 31], [26.55, 28.05, 28.05, 30.21])
    bed += .012 * e * smoothstep(7, 26, v)
    cut = (1 - smoothstep(14.8, 19, -off)) * (off < np.where(v < -12, 15, 13.6))
    cut *= (1 - smoothstep(97, 114, -v - .08 * off)) * (1 - smoothstep(31.9, 35.7, v + .24 * e))
    bank = R.h[J, I] * (1 - cut) + bed * cut
    upper = np.interp(s, [-40, -15, 36.5, 55], [32.969, 33.875, 33.875, 32.07])
    # More space on the west bank for the wider road and survey walks.
    shoulder = np.where(s < 0, np.where(t < 0, 6., 4.), 0.)
    land = (1 - smoothstep(6, 7.5, abs(t) - shoulder)) * (abs(e) >= 14)
    land *= (1 - smoothstep(54, 56, s)) * (1 - smoothstep(35, 42, -s))
    R.h[J, I] = bank * (1 - land) + upper * land

    # One mitred surface over the 21.25 m span and just enough approach
    # pavement to get both joints onto independent terrain triangles.
    # Keep the original graph, including the T at Airport Road.
    w = roads[west]["pts"]
    c, end = np.array(roads[east]["pts"])
    joint = (c + (end - c) * 5 / np.linalg.norm(end - c)).round(4).tolist()
    # Reuse the absorbed 5.2 m link for a short draped lead-in of the
    # same width. Step down from 10 m on flat ground, clear of the walks.
    ribbons = {west: w[:-2], bridge: [w[-2], *roads[bridge]["pts"], c.tolist(), joint],
               link: w[-3:-1], east: [joint, end.tolist()]}
    # The duplicate survey walks would drape over the cut. End the west
    # walks on the bank and keep the southeast walk outside the excavation.
    walks = {key_of(p[0], p[-1]): p for p in world["sidewalks"] if len(p) > 1}
    for key in ("35061,2329|35218,2436", "35285,2236|35130,2141"):
        ribbons[key] = []
    for key, sign, rev in [("35219,2454|34388,1896", -1, -1), ("34350,1917|35061,2329", -1, 1),
                           ("34452,1674|35278,2237", 1, 1), ("35130,2141|34442,1669", 1, -1)]:
        kept = [p for p in walks[key][::rev] if (p - a) @ d < -42]
        kept.append((a - 11*d + (sign*5.9 - .28)*side).round(3).tolist())
        ribbons[key] = kept[::rev]
    se = "34746,3689|35319,2517"
    walk = np.array(walks[se])
    if walk.shape != (5, 2) or not np.array_equal(walk[2], [3527.2, 255.4]):
        raise ValueError("Resurvey the southeast walk")
    shift = 2 * np.array([-north[1], north[0]])
    start = walk[1] + .15 * (walk[2] - walk[1])
    ribbons[se] = np.vstack([walk[:2], start, start + 13*north + shift, walk[2] + shift, walk[3:]]).round(3).tolist()

    # The native two-way pavement is only 5.2 m. Cars otherwise run at
    # ±2.5 m. Ease the west approach in before the first raised walk.
    lanes = {west: [2.8, 17.], bridge: [1.4], link: [1.4], east: [1.4]}
    spans[bridge] = dict(way=71337069, hw=2.6, walk_m=1.7, thick=.9, paint=1,
                         y=[33.875, 33.875], piers=[], under=under, ribbons=ribbons, lanes=lanes)
