"""Woodland Way over the Reedy in Cleveland Park. SC NBI 3312, three 9.1 m
spans from 1960. Greenville 2026 aerials show one deck with a walk upstream.
The slab depth and banks are estimates. Both real bents stand in the channel,
so they are left out for swimmers.
"""
import numpy as np
import path_grade as pg

WAY = 56851160
PTS = [[1441.3, 486.5], [1466.9, 476.3]]
LEVEL = -17.03     # the street and the trail crossing already lie here


def apply(R, world, spans):
    road, = (r for r in world["roads"] if r.get("name") == "Woodland Way" and r["pts"] == PTS)
    # The survey left a 3.5 m dam across the river below the street.
    pg.open_river(R, {"pts": PTS, "auth": {"river": [-34, 30]}}, world)
    xy, seg, length, _ = pg.polyline_frame(PTS)
    axis = seg[0] / length[0]
    trail = min((t for t in world["trail"] if len(t) > 1),
                key=lambda t: np.linalg.norm(np.asarray(t) - xy[1], axis=1).min())
    j, i, x, z = R.box(1415, 450, 1493, 512)
    # Level each landing past the raster cells that touch the joint, across
    # the street and its walk. The trail keeps its own bed.
    clear = pg.smoothstep(2.5, 5, pg.nearest_on(*pg.polyline_frame(trail), x, z)[0])
    for p, out in ((xy[0], -axis), (xy[1], axis)):
        s = (x - p[0])*out[0] + (z - p[1])*out[1]
        north = (x - p[0])*axis[1] - (z - p[1])*axis[0]
        over = np.maximum(0, np.maximum(north - 5.7, -3.2 - north))
        w = pg.smoothstep(-6.5, -4, s) * (1 - pg.smoothstep(5, 13, s)) * (1 - pg.smoothstep(3.5, 9, over))
        R.h[j, i] += w * clear * (LEVEL - R.h[j, i])
    spans[pg.key_of(*PTS)] = {"y": [LEVEL, LEVEL], "hw": pg.ROAD_W[road["class"]] * .5, "walk_m": 2.7,
                              "med": -1, "thick": .55, "piers": [], "under": [], "way": WAY}
