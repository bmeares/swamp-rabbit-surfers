"""Reedy River road decks. City 2026 aerials and SC NBI 5530, 2975, 1954.
Use the existing street sections. Elevations and bank bents are estimates.
"""
import numpy as np
import path_grade as pg

# Survey geometry, half width, uniformly spaced deck samples, two approaches
# (metres outward, height) and bent stations. The last pair on each approach
# brackets the blend into the dry ground. Omit in-channel bents for swimming.
_DECKS = [
    ("East Faris Road", 56851132, [[2123.2, 1587.7], [2164.9, 1573.5]],
     4.5, [-14.05, -15.22, -16.35, -17.39, -17.96],
     [(31, -10.60), (36, -10.35), (43, -10.26), (85, -7.95), (113, -7.)],
     [(9, -18.25), (16, -18.25)], [10, 34]),
    ("Cleveland Street", 165885989, [[2024.5, 2029.9], [2045.8, 2069.7]],
     4., [-19.85, -20.18, -20.55],
     [(12, -19.7), (32, -18.7), (46, -18.15)],
     [(55, -20.55), (97, -15.98), (112, -15.81), (126, -15.65)], [11, 34]),
    # Both approaches carry the 3+3 shared-turn-lane section in arterial_paint.json.
    ("South Pleasantburg Drive", 417191682,
     [[2964.1, 3904.6], [2957.6, 3915.6], [2952.4, 3923.8],
      [2947.3, 3931.5], [2941., 3941.3], [2934.4, 3950.8]],
     10.8, [-22., -22.05, -21.86, -21.48, -20.95],
     [(32, -21.14), (55, -20.8), (76, -19.9)],
     [(34, -19.55), (83, -16.67), (110, -15.)], [12, 42]),
]


def _landing(R, name, end, p, axis, hw, y, grade, approach, trail):
    radius = approach[-1][0] + 24
    j, i, x, z = R.box(*(p - radius), *(p + radius))
    s = (x - p[0])*axis[0] + (z - p[1])*axis[1]
    v = (x - p[0])*axis[1] - (z - p[1])*axis[0]
    # Carry the deck tangent through every grid triangle touching the joint.
    h = np.interp(s, *zip((-6, y - 6*grade), (5, y + 5*grade), *approach))
    drift = {("East Faris Road", 0): .17, ("South Pleasantburg Drive", 1): .08}
    v += drift.get((name, end), 0.) * np.maximum(0, s)
    wt = (1 - pg.smoothstep(hw + 6, hw + 13, abs(v))) * pg.smoothstep(-10, -5.7, s)
    wt *= 1 - pg.smoothstep(approach[-2][0], approach[-1][0], s)
    if trail:
        dist, _ = pg.nearest_on(*pg.polyline_frame(trail), x, z)
        if name == "Cleveland Street" and end:
            # The side road crosses the SRT 7 m from the junction. Cut the
            # 3 m hump to the trail bed and grade both streets out together.
            # Protect the parallel truss landing and the diverging trail.
            t = v + .16*(s - 33)
            lateral = abs(s - 33 - .16*v)
            side = pg.smoothstep(0, 6, t) * (1 - pg.smoothstep(54, 67, t))
            side *= 1 - pg.smoothstep(8, 16, lateral)
            rise = .102*np.clip(t - 11, 0, 41) * (1 - pg.smoothstep(9, 16, lateral))
            h = np.where(s > 55, h - (h - y)*pg.smoothstep(7.4, 10.4, v), h)
            h = np.where(s < 15, h, np.maximum(h, y + rise))
            wt *= np.where(s < 12, pg.smoothstep(6.4, 8, dist), 1.)
            wt = np.maximum(wt, side)
        else:
            wt *= pg.smoothstep(2.7, 5.4, dist) if name == "East Faris Road" else pg.smoothstep(5, 7.5, dist)
    R.h[j, i] += wt * (h - R.h[j, i])


def apply(R, world, spans):
    for name, way, pts, hw, y, start, finish, stations in _DECKS:
        road, = (r for r in world["roads"] if r.get("name") == name and r["pts"] == pts)
        key = pg.key_of(road["pts"][0], road["pts"][-1])
        pg.open_river(R, {"pts": pts, "auth": {"river": [-40, 40]}}, world)
        if name == "Cleveland Street":
            # open_river skips trail pixels. Continue the channel beneath
            # srt_bridge_4 too, clear of terrain.gd's two truss end pads.
            j, i, x, z = R.box(2034, 2028, 2064, 2058)
            off = abs((x - 2048.53)*.387 + (z - 2042.8)*.922)
            R.h[j, i] = np.minimum(R.h[j, i], -27.75 + 2.2*np.maximum(0, off - 8))
        xy, seg, length, cum = pg.polyline_frame(pts)
        step = cum[-1] / (len(y) - 1)
        # Faris and Cleveland each have one nearby trail, Pleasantburg none.
        nearby = ([q for q in line if np.linalg.norm(q - xy[0]) < 140] for line in world["trail"])
        trail, = [line for line in nearby if line] or [[]]
        _landing(R, name, 0, xy[0], -seg[0]/length[0], hw, y[0], (y[0]-y[1])/step, start, trail)
        _landing(R, name, 1, xy[-1], seg[-1]/length[-1], hw, y[-1], (y[-1]-y[-2])/step, finish, trail)
        piers = []
        for s in stations:
            k = np.searchsorted(cum, s) - 1
            axis = seg[k]/length[k]
            p = xy[k] + axis*(s - cum[k])
            normal = np.array([axis[1], -axis[0]])
            cols = []
            for side in (-.65, .65):
                q = p + normal*hw*side
                # Socket the entire 1.4 x 1.1 m footprint into the sloped bank.
                foot = min(R.at(*(q + a*axis + b*normal)) for a in (-.7, .7) for b in (-.55, .55))
                cols.append([*q, foot])
            piers.append({"cols": cols, "dir": axis.tolist(), "top": np.interp(s, np.arange(len(y))*step, y)})
        rec = {"y": y, "hw": hw, "thick": .9, "piers": piers, "under": [], "walk_m": 0., "way": way}
        if name == "South Pleasantburg Drive":
            rec.update(walk_m=1.5, paint=17)
        spans[key] = rec
